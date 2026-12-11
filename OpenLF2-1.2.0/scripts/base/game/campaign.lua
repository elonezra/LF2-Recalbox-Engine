-- SPDX-License-Identifier: MIT
-- Pure campaign session state. Combat, rendering and persistence are adapters.
local campaign = {}
local scene = require("base/game/campaign_scene")

local function integer(n)
    return type(n) == "number" and n == math.floor(n)
end

local function reject(message) return nil, message end

campaign.max_players=4
function campaign.player_role(role)
    if type(role)~="string" then return nil end
    local n=role:match("^player_([1-4])$")
    return n and tonumber(n) or nil
end

-- Preserve the exact authored solo/duo values. For larger teams distribute
-- additional enemies round-robin up to the existing 20-enemy wave ceiling.
-- Unique bosses stay unique; their HP scales instead.
function campaign.scaled_wave(wave,players)
    assert(integer(players) and players>=1 and players<=campaign.max_players)
    local result,total={},0
    for i,enemy in ipairs(wave.enemies) do
        local count=players==1 and enemy.solo or enemy.coop
        local hp=enemy.hp or (wave.boss and 500 or 180)
        if players>2 and wave.boss then
            hp=math.min(1000,math.floor(hp*(1+0.25*(players-2))+0.5))
        end
        result[i]={id=enemy.id,count=count,hp=hp,full_mp=enemy.full_mp}
        total=total+count
    end
    if players>2 and not wave.boss then
        local target=math.min(20,math.ceil(total*players/2))
        local i=1
        while total<target do
            result[i].count=result[i].count+1
            total=total+1
            i=i%#result+1
        end
    end
    local props,has_milk={},false
    for _,id in ipairs(wave.props or {}) do
        props[#props+1]=id
        if id==122 then has_milk=true end
    end
    if has_milk then
        for _=3,players do
            if #props<8 then props[#props+1]=122 end
        end
    end
    return result,props
end

-- Validate references using the actual installed catalogs, not authoring hints.
-- maps is the engine's 1-based background list; fighters is catalog.load().
function campaign.validate(definition, maps, fighters)
    if type(definition) ~= "table" or definition.schema_version ~= 1
        or type(definition.id) ~= "string" or type(definition.chapters) ~= "table"
        or #definition.chapters < 1 then return reject("Invalid campaign definition") end
    local by_id, chapter_ids = {}, {}
    for index, fighter in ipairs(fighters) do
        if by_id[fighter.id] then return reject("Duplicate fighter ID: " .. fighter.id) end
        by_id[fighter.id] = {fighter=fighter, index=index}
    end
    local function actor(ref)
        if type(ref) ~= "table" then return false end
        if campaign.player_role(ref.role) then return true end
        local entry = by_id[ref.id]
        if not entry or type(ref.name) ~= "string" then return false end
        local name = ref.name:lower():gsub("_", " ")
        local fighter = entry.fighter
        return fighter.name:lower():gsub("_", " ") == name
            or (fighter.catalog_name and fighter.catalog_name:lower():gsub("_", " ") == name)
    end
    local function dialogue(lines)
        if type(lines) ~= "table" or #lines > 100 then return false end
        for _, line in ipairs(lines) do
            local speaker=line.speaker
            local narrator=type(speaker)=="table" and speaker.role=="narrator" and speaker.id==nil and speaker.name==nil
            if not (narrator or actor(speaker)) or type(line.text) ~= "string"
                or #line.text == 0 or #line.text > 240 then return false end
        end
        return true
    end
    for index, chapter in ipairs(definition.chapters) do
        if type(chapter.id) ~= "string" or chapter_ids[chapter.id]
            or type(chapter.title) ~= "string" then return reject("Invalid chapter identity") end
        chapter_ids[chapter.id] = index
        local map = chapter.map
        if type(map) ~= "table" or not integer(map.resolved_row) or not maps[map.resolved_row]
            or maps[map.resolved_row].id ~= map.resolved_id
            or (map.resolved_path and maps[map.resolved_row].path ~= map.resolved_path) then
            return reject("Unresolved or mismatched map: " .. chapter.title)
        end
        if not dialogue(chapter.intro) or not dialogue(chapter.outro) then
            return reject("Invalid dialogue actor or text: " .. chapter.title)
        end
        if type(chapter.waves) ~= "table" or #chapter.waves < 1 or #chapter.waves > 40 then
            return reject("Invalid waves: " .. chapter.title)
        end
        for _, wave in ipairs(chapter.waves) do
            if wave.scene then
                local valid, problem = scene.validate(wave.scene, actor)
                if not valid then return reject(chapter.title .. ": " .. problem) end
            end
            if wave.allies~=nil then
                if type(wave.allies)~="table" or #wave.allies>4 then return reject("Invalid wave allies") end
                local seen={}
                for _,ally in ipairs(wave.allies) do
                    if type(ally)~="table" or not integer(ally.id) or not actor(ally)
                        or not integer(ally.hp) or ally.hp<1 or ally.hp>1000 or seen[ally.id] then
                        return reject("Invalid or duplicate ally: "..chapter.title)
                    end
                    seen[ally.id]=true
                end
            end
            if wave.props~=nil then
                if type(wave.props)~="table" or #wave.props>8 then return reject("Invalid wave props") end
                local allowed={[100]=true,[101]=true,[121]=true,[122]=true,[123]=true,[150]=true,[151]=true}
                for _,id in ipairs(wave.props) do
                    if not integer(id) or not allowed[id] then return reject("Invalid wave prop") end
                end
            end
            local solo, coop = 0, 0
            if type(wave.enemies) ~= "table" or #wave.enemies == 0 then
                return reject("Empty wave: " .. chapter.title)
            end
            for _, enemy in ipairs(wave.enemies) do
                if not integer(enemy.id) or not actor(enemy)
                    or not integer(enemy.solo) or not integer(enemy.coop)
                    or enemy.solo < 1 or enemy.coop < 1 then return reject("Invalid enemy: " .. chapter.title) end
                if (enemy.hp~=nil and (not integer(enemy.hp) or enemy.hp<1 or enemy.hp>1000))
                    or (enemy.full_mp~=nil and type(enemy.full_mp)~="boolean") then
                    return reject("Invalid enemy tuning")
                end
                solo, coop = solo + enemy.solo, coop + enemy.coop
            end
            if solo > 20 or coop > 20 then return reject("Wave exceeds 20 enemies") end
        end
        local next_chapter = definition.chapters[index+1]
        if chapter.next ~= (next_chapter and next_chapter.id or nil) then
            return reject("Nonlinear chapter link is unsupported in this version")
        end
    end
    return {definition=definition, fighters=by_id}
end

local function chapter(session) return session.definition.chapters[session.chapter] end
local function enter(session, index)
    session.chapter, session.wave, session.phase = index, 1, "intro"
end

function campaign.create(validated, fighter_ids, saved)
    if type(fighter_ids) ~= "table" or #fighter_ids < 1 or #fighter_ids > campaign.max_players then
        return reject("Select one to four players")
    end
    local roster = {}
    for index, id in ipairs(fighter_ids) do
        if not validated.fighters[id] then return reject("Unknown player fighter") end
        roster[index] = id
    end
    local session = {definition=validated.definition, fighters=roster}
    local start = 1
    if saved ~= nil then
        if type(saved) ~= "table" or saved.version ~= 1 or saved.campaign ~= validated.definition.id
            or not integer(saved.chapter) or not validated.definition.chapters[saved.chapter]
            or type(saved.fighters) ~= "table" or #saved.fighters ~= #roster then
            return reject("Invalid campaign checkpoint")
        end
        for i, id in ipairs(roster) do
            if saved.fighters[i] ~= id then return reject("Checkpoint roster changed") end
        end
        start = saved.chapter
    end
    enter(session, start)
    return session
end

function campaign.checkpoint(session)
    local roster = {}
    for i, id in ipairs(session.fighters) do roster[i] = id end
    return {version=1,campaign=session.definition.id,chapter=session.chapter,fighters=roster}
end

function campaign.current(session) return chapter(session) end

-- Explicit transitions. A wave defeat cannot move the chapter forward.
function campaign.advance_dialogue(session)
    if session.phase == "intro" then session.phase = "battle"
    elseif session.phase == "outro" then
        if session.definition.chapters[session.chapter+1] then
            enter(session, session.chapter+1)
        else session.phase = "complete" end
    else return reject("No active dialogue") end
    return session.phase
end

function campaign.wave_options(session)
    if session.phase ~= "battle" then return reject("No active battle") end
    local current = chapter(session)
    local wave = current.waves[session.wave]
    local enemies,props = campaign.scaled_wave(wave,#session.fighters)
    return {map_row=current.map.resolved_row,map_id=current.map.resolved_id,
        enemies=enemies,props=props,boss=wave.boss==true,chapter=session.chapter,wave=session.wave}
end

function campaign.battle_result(session, result)
    if session.phase ~= "battle" then return reject("No active battle") end
    if result == "defeat" then session.phase = "defeat"
    elseif result == "victory" then
        if session.wave < #chapter(session).waves then session.wave = session.wave+1
        else session.phase = "outro" end
    else return reject("Unknown battle result") end
    return session.phase
end

function campaign.defeat_choice(session, choice, confirmed)
    if session.phase ~= "defeat" then return reject("No defeat choice") end
    if choice == "retry_chapter" then enter(session, session.chapter)
    elseif choice == "restart_campaign" and confirmed == true then enter(session, 1)
    elseif choice == "return_to_campaign_menu" and confirmed == true then session.phase = "menu"
    else return reject("Invalid or unconfirmed choice") end
    return session.phase
end
return campaign
