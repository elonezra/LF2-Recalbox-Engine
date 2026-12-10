-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 OpenLF2 contributors

local constants = require("base/game/constants")
local character_frames = constants.character_frames
local i18n = require("base/i18n/i18n")
local record_kinds = constants.record_kinds
local objects = require("base/game/objects")
local sounds = require("base/game/sounds")
local speed = require("base/game/speed")
local music = require("base/game/music")
local stage = {}

local function cdiv(a, b)
    local q = a / b
    if q >= 0 then return math.floor(q) end
    return math.ceil(q)
end
local function trunc(value)
    if value >= 0 then return math.floor(value) end
    return math.ceil(value)
end
local function random(range) return engine.random(range) end
local function cmod(a, b) return a - cdiv(a, b) * b end
local menu_sheet, menu_sheet2 = "pe/menu_clip3", "pe/menu_clip2"
local frames = {
    [24] = {328, 401, 132, 41}, [25] = {488, 400, 176, 41}, [36] = {722, 124, 29, 40},
    [37] = {12, 552, 386, 40},
    [27] = {662, 9, 29, 40}, [28] = {692, 9, 29, 40}, [29] = {722, 9, 29, 40}, [30] = {752, 9, 29, 40},
    [31] = {662, 66, 29, 40}, [32] = {692, 66, 29, 40}, [33] = {722, 66, 29, 40}, [34] = {752, 66, 29, 40},
    [35] = {662, 124, 29, 40},
}
local survival_frame = {0, 403, 469, 41}

local random_fighters = {constants.fighter_ids.deep, constants.fighter_ids.john,
    constants.fighter_ids.henry, constants.fighter_ids.rudolf, constants.fighter_ids.louis,
    constants.fighter_ids.davis, constants.fighter_ids.dennis, constants.fighter_ids.woody,
    constants.fighter_ids.freeze, constants.fighter_ids.firen}
local random_index = -1

function stage.random_list()
    return {unpack(random_fighters)}, random_index
end
function stage.set_random_list(fighters, index)
    for position = 1, constants.stage_random_fighters.count do random_fighters[position] = fighters[position] end
    random_index = index
end

local list
local function stage_list()
    if not list then list = engine.read_stage_data("data/ultimate-stage.txt").stages end
    return list
end

local empty_phase = {bound = -1, music = "", when_clear_goto_phase = -1, entry_count = 0, entries = {}}
local function stage_data(run)
    return run.custom or stage_list()[run.id] or {phase_count = -1, phases = {}}
end
local function phase_data(run, index) return stage_data(run).phases[index] or empty_phase end

function stage.create(level)
    return {id = level, phase = -1, phase_done = 0, boss_alive = 0, last_phase = 0, go = 70,
        shutter = 0, result = 0, survival = -1, survival_blink = 0, runtime = {}, marked = {},
        next_group = false, ending = false}
end

local function spawn(state, run, entry, runtime, slot)
    local index = constants.first_spawned_slot
    while state.items[index] or run.marked[index] do
        index = index + 1
        if index >= constants.item_slots then
            runtime.ids[slot] = -1
            return
        end
    end
    local health, id = entry.hp, entry.id
    if state.difficulty == constants.difficulties.crazy then
        if id ~= constants.record_ids.criminal then health = trunc(health * constants.stage_health.crazy_multiplier) end
    elseif state.difficulty == constants.difficulties.easy then
        if id ~= constants.record_ids.criminal then health = trunc(health * constants.stage_health.easy_multiplier) end
    end
    if id == constants.stage_record_selectors.random_fighter then
        if random_index == constants.stage_random_fighters.count or random_index == -1 then
            for _ = 1, constants.stage_random_fighters.shuffle_swaps do
                local a, b = random(constants.stage_random_fighters.count), random(constants.stage_random_fighters.count)
                random_fighters[a + 1], random_fighters[b + 1] = random_fighters[b + 1], random_fighters[a + 1]
            end
            random_index = 0
        end
        id = random_fighters[random_index + 1]
        random_index = random_index + 1
    elseif id == constants.stage_record_selectors.random_stage_enemy then
        id = random(2) + constants.fighter_ids.bandit
    elseif id == constants.stage_record_selectors.random_stage_enemy_with_rare then
        if random(constants.stage_spawn.rare_enemy_denominator) == 0 then
            id = constants.fighter_ids.mark
            health = health * constants.stage_spawn.rare_enemy_hp_multiplier
        else
            id = random(2) + constants.fighter_ids.bandit
        end
    end
    if not objects.record(state, id) then
        runtime.ids[slot] = -1
        return
    end
    runtime.ids[slot] = index
    local value = objects.place(state, index, id)
    value.x, value.y, value.z = 350.0, 0.0, 300.0
    local near, far = state.stage.zboundary[1] or 0, state.stage.zboundary[2] or 0
    value.z_int = random(far - near) + near
    if entry.x ~= constants.stage_spawn.random_side_x then
        value.x_int = random(constants.stage_spawn.x_random_range) + entry.x
    elseif random(2) == 0 then
        value.x_int = random(constants.stage_spawn.x_random_range) + constants.stage_spawn.outside_margin + state.stage_bound
    else
        value.x_int = -constants.stage_spawn.outside_margin - random(constants.stage_spawn.x_random_range)
    end
    value.lives, value.join_hp, value.join_lives = entry.reserve, entry.join, entry.join_reserve
    value.x, value.z = value.x_int, value.z_int
    value.mp = constants.points.full
    value.dark_hp, value.hp, value.max_hp = health, health, health
    value.owner = index
    local kind = value.record.kind
    if kind ~= record_kinds.character and kind ~= record_kinds.prisoner then
        value.blink, value.team = 0, constants.teams.independent
        value.y_int = -300
        value.y = value.y_int
    else
        value.blink = constants.blink.spawn_frames
        value.facing = value.x_int > state.stage_bound - constants.screen.width and constants.facings.left or constants.facings.right
        value.frame = entry.act
        value.team = constants.teams.enemies
        value.y_int = entry.y
        value.y = value.y_int
        value.vy = 0.0
    end
    if run.custom and kind==record_kinds.character and entry.full_mp then value.campaign_full_mp=true end
    if run.custom and entry.campaign_prop then
        local n=run.campaign_prop_count or 0
        run.campaign_prop_count=n+1
        value.x_int=190+n%4*75
        value.z_int=near+math.floor((far-near)*(n%2==0 and 0.25 or 0.75))
        value.x,value.z=value.x_int,value.z_int
        value.vx,value.vz=0,0
    end
    if value.record.id == constants.item_ids.milk then value.hp = constants.points.milk_hp end
    runtime.count = runtime.count + 1
end

local function next_stage(state, run)
    run.id = run.id + 1
    run.go, run.result, run.last_phase, run.phase, run.survival = 70, 0, 0, -1, -1
    run.runtime = {}
    state.camera_step, state.camera = 0, 0
    local near, far = state.stage.zboundary[1] or 0, state.stage.zboundary[2] or 0
    for index = 0, constants.item_slots - 1 do
        local value = state.items[index]
        if value and value.record.kind == record_kinds.character then
            value.x_int = random(30) + 50
            value.x = value.x_int
            value.dark_hp = value.dark_hp + (state.difficulty + 2) * 50
            if value.dark_hp > value.max_hp then value.dark_hp = value.max_hp end
            value.hp = value.dark_hp
            value.mp = constants.points.full
            if value.frame >= character_frames.running and value.frame <= character_frames.running + 2 then value.frame = character_frames.standing end
            if value.frame >= character_frames.heavy_running and value.frame <= character_frames.heavy_running + 2 then value.frame = character_frames.heavy_walking end
            value.z_int = random(far - near) + near
            value.z = value.z_int
        end
    end
    for index = 0, constants.item_slots - 1 do
        local value = state.items[index]
        if value then value.order_x, value.order_z = constants.no_order, constants.no_order end
    end
    local counts = {}
    for index = constants.first_spawned_slot, constants.item_slots - 1 do
        local value = state.items[index]
        if value then
            if value.record.kind > record_kinds.character and value.weapon >= 0 then
                objects.remove(state, index)
            elseif value.follow >= 0 and value.follow < 20 then
                if (counts[value.follow] or 0) < 2 then counts[value.follow] = (counts[value.follow] or 0) + 1
                else objects.remove(state, index) end
            end
        else
            -- Empty slots still count toward their last follower group.
            local stale = state.removed and state.removed[index]
            if stale and stale.follow >= 0 and stale.follow < 20 and (counts[stale.follow] or 0) < 2 then
                counts[stale.follow] = (counts[stale.follow] or 0) + 1
            end
        end
    end
end

-- Black shutter bars: eleven 794-wide bars 43 px apart from y 135.
local function shutter(display, height)
    for y = 135, 564, 43 do display[#display + 1] = {"fill", 0, y, constants.screen.width, height} end
end

-- New phase: counters, bounds, revival in survival, and the first wave of every entry.
local function start_phase(state, run)
    local phase = run.phase
    local group = cdiv(run.id, 10)
    run.phase_done, run.boss_alive, run.last_phase = 0, 0, 0
    run.survival = run.survival + 1
    if group == constants.stage_groups.survival then run.survival_blink = 1 end
    local goto_phase = phase >= 0 and phase_data(run, phase).when_clear_goto_phase or -1
    if phase < 0 or goto_phase == -1 then run.phase = phase + 1 else run.phase = goto_phase end
    local data = phase_data(run, run.phase)
    if data.music ~= "" then music.play(data.music) end
    state.camera_limit = data.bound - constants.screen.width
    state.stage_bound = data.bound
    if group == constants.stage_groups.survival then
        for index = 0, constants.first_spawned_slot - 1 do
            local value = state.items[index]
            if value and value.hp <= 0 then
                if value.dark_hp < 5 then value.dark_hp = 5 end
                value.hp, value.mp = 5, constants.points.full
                value.x_int, value.x = 100, 100.0
            end
        end
    end
    local characters = 0
    for index = 0, constants.first_spawned_slot - 1 do
        local value = state.items[index]
        if value and value.record.kind == record_kinds.character then
            characters = characters + 1
            if value.record.id == constants.fighter_ids.firzen then characters = characters + 1 end
            if value.record.id == constants.fighter_ids.julian then characters = characters + 2 end
        end
    end
    if state.difficulty == constants.difficulties.crazy then characters = trunc(characters * 1.5 + 1.0) end
    run.runtime[run.phase] = {}
    for position, entry in ipairs(data.entries) do
        local runtime = {count = 0, ids = {}}
        run.runtime[run.phase][position] = runtime
        if entry.id >= 0 then
            if entry.ratio <= 0.0 then
                runtime.total, runtime.parallel = entry.times, 1
            else
                local scaled = characters * entry.ratio
                runtime.total = trunc(entry.times * scaled)
                runtime.parallel = math.min(trunc(scaled), 40)
            end
            for slot = 0, runtime.parallel - 1 do spawn(state, run, entry, runtime, slot) end
        end
    end
end

-- Authored allied fighters use ordinary AI and physics, but are not wave enemies.
-- Once joined (or represented by a human), the ID is remembered for this chapter.
function stage.join_campaign_allies(state,run,allies)
    run.joined_allies=run.joined_allies or {}
    for _,spec in ipairs(allies or {}) do
        if not run.joined_allies[spec.id] then
            local leader, represented
            for slot=0,3 do
                local v=state.items[slot]
                if v and v.human then
                    if v.record.id==spec.id then represented=true end
                    if v.hp>0 and not leader then leader=v end
                end
            end
            if represented then
                run.joined_allies[spec.id]=true
            elseif leader then
                local index=constants.first_spawned_slot
                while index<constants.item_slots and state.items[index] do index=index+1 end
                if index>=constants.item_slots then error("No free campaign ally slot") end
                local v=objects.place(state,index,spec.id)
                if not v or v.record.kind~=record_kinds.character then error("Cannot load campaign ally "..spec.id) end
                local near,far=state.stage.zboundary[1],state.stage.zboundary[2]
                local count=0
                for _ in pairs(run.joined_allies) do count=count+1 end
                local right=state.stage_bound>0 and state.stage_bound or state.stage.width
                v.x_int=math.floor(math.max(15,math.min(right-15,leader.x_int+55+count*42)))
                v.z_int=math.floor(math.max(near,math.min(far,leader.z_int+(count%2==0 and 18 or -18))))
                v.y_int=0
                v.x,v.y,v.z=v.x_int,0,v.z_int
                v.vx,v.vy,v.vz=0,0,0
                v.team,v.owner,v.human=constants.teams.player_one,index,false
                v.hp,v.dark_hp,v.max_hp,v.mp=spec.hp,spec.hp,spec.hp,constants.points.full
                v.frame,v.facing,v.blink=0,constants.facings.right,constants.blink.spawn_frames
                v.campaign_ally_name=spec.name
                run.joined_allies[spec.id]=true
                for other=0,constants.item_slots-1 do
                    local existing=state.items[other]
                    if existing and existing.pair_rest then existing.pair_rest[index]=0 end
                end
            end
        end
    end
end

-- Separate teams at each custom campaign wave boundary, preserving stats.
function stage.campaign_formation(state)
    local near,far=state.stage.zboundary[1],state.stage.zboundary[2]
    local width=math.min(state.stage_bound,constants.screen.width)
    local friends,enemies={},{}
    for index=0,constants.item_slots-1 do
        local v=state.items[index]
        if v and v.record.kind==record_kinds.character then
            if v.team==constants.teams.enemies then
                if v.hp>0 then enemies[#enemies+1]=v end
            elseif v.human or v.campaign_ally_name then
                friends[#friends+1]=v
            end
        end
    end
    local function place(v,x,z,facing)
        v.x_int,v.z_int=math.floor(x),math.floor(z)
        v.x,v.z=v.x_int,v.z_int
        v.y,v.y_int=0,0
        v.vx,v.vy,v.vz=0,0,0
        v.facing=facing
        v.order_x,v.order_z=constants.no_order,constants.no_order
        v.follow_order,v.last_target=0,-1
    end
    for i,v in ipairs(friends) do
        local x=100+math.floor((i-1)/2)*45
        local z=near+(far-near)*(i%2==1 and 0.35 or 0.65)
        place(v,math.min(width*0.32,x),z,constants.facings.right)
    end
    local rows=math.ceil(#enemies/3)
    for i,v in ipairs(enemies) do
        local column=(i-1)%3
        local row=math.floor((i-1)/3)
        place(v,width-255+column*75,near+(far-near)*(row+1)/(rows+1),constants.facings.left)
    end
    state.camera,state.camera_step=0,0
end

-- Campaign phases are finite authored waves, not stock Stage corridors.
-- Count living enemies, not lingering corpses, and never enter stock GO/shutter logic.
local function custom_update(state, run)
    local display = {}
    if run.result ~= 0 or run.custom_error then return display end
    run.marked = {}
    if run.phase == -1 or run.phase_done == 1 then
        if run.phase+1 >= run.custom.phase_count then
            run.result = 1
            return display
        end
        run.campaign_prop_count=0
        local ok, problem = pcall(start_phase, state, run)
        if not ok then
            run.custom_error = tostring(problem)
            return display
        end
        for _, runtime in ipairs(run.runtime[run.phase] or {}) do
            if runtime.count ~= runtime.total then
                run.custom_error = "Campaign enemy spawn incomplete"
                return display
            end
        end
        local joined, problem=pcall(stage.join_campaign_allies,state,run,phase_data(run,run.phase).allies)
        if not joined then run.custom_error=tostring(problem);return display end
        stage.campaign_formation(state)
        run.phase_done = 0
        run.go = run.custom.classic_go and 45 or 0
    end
    if run.custom.classic_go and run.go>0 then
        if math.floor(run.go/6)%2==0 then
            display[#display+1]={"text","GO  >>",685,150,0x65ff65}
        end
        run.go=run.go-1
    end
    local alive = false
    for index = constants.first_spawned_slot, constants.item_slots - 1 do
        local value = state.items[index]
        if value and value.hp > 0 and value.record.kind == record_kinds.character
            and value.team == constants.teams.enemies then alive=true; break end
    end
    if not alive then
        run.phase_done = 1
        if run.phase+1 >= run.custom.phase_count then run.result = 1 end
    end
    stage.status(state, run, display)
    return display
end

function stage.update(state, run)
    if run.custom then return custom_update(state,run) end
    local display = {}
    run.marked = {}
    local group = cdiv(run.id, 10)
    if run.result > 2 then
        if run.result == 3 then
            state.round_counter = 0
            if run.shutter >= 0 and run.shutter < 21 then
                if run.shutter < 10 then shutter(display, cdiv(run.shutter * 43, 10))
                else display[#display + 1] = {"fill", 0, 109, constants.screen.width, 440} end
                run.shutter = run.shutter + 1
                if run.shutter == 21 then
                    if group == constants.stage_groups.final_story then
                        -- After the last group the original shows the ending (state 300).
                        run.ending = true
                    else
                        run.id = (group * 5 + 5) * 2
                        run.next_group = true
                    end
                    state.round_counter = constants.round_counters.finished
                    return display
                end
            end
        end
        return display
    end
    if not run.custom and run.phase == -1 and run.id % 10 == 0 then random_index = -1 end
    local data = stage_data(run)
    local phase = run.phase
    if (phase < data.phase_count - 1 or (phase > -1 and phase_data(run, phase).when_clear_goto_phase ~= -1))
       and (phase == -1 or run.phase_done == 1) then
        start_phase(state, run)
    end
    run.phase_done, run.boss_alive = 1, 0
    if run.phase >= 0 then
        local entries = phase_data(run, run.phase).entries
        local runtimes = run.runtime[run.phase] or {}
        for position, entry in ipairs(entries) do
            local runtime = runtimes[position]
            if runtime and entry.id >= 0 and entry.kind > constants.stage_entry_kinds.soldier then
                for slot = 0, (runtime.parallel or 0) - 1 do
                    local id = runtime.ids[slot] or -1
                    if id >= 0 then
                        run.marked[id] = true
                        local value = state.items[id]
                        if value and value.team == constants.teams.enemies and value.record.kind == record_kinds.character then run.boss_alive = 1 end
                    end
                end
            end
        end
        for pass = 0, 1 do
            for position, entry in ipairs(entries) do
                local runtime = runtimes[position]
                if runtime and entry.id >= 0 then
                    for slot = 0, (runtime.parallel or 0) - 1 do
                        local id = runtime.ids[slot] or -1
                        if id >= 0 and not state.items[id] then
                            if pass == 0 then
                                -- Soldiers stop coming once no boss is left.
                                if entry.kind == constants.stage_entry_kinds.soldier then
                                    if run.boss_alive == 0 or runtime.total <= runtime.count then
                                        runtime.ids[slot] = -1
                                        runtime.count = runtime.total
                                    end
                                elseif runtime.total <= runtime.count then
                                    runtime.ids[slot] = -1
                                    runtime.count = runtime.total
                                end
                            elseif runtime.count < runtime.total then
                                spawn(state, run, entry, runtime, slot)
                                run.phase_done = 0
                            end
                        end
                    end
                end
            end
        end
    end
    local enemies_left = false
    for index = constants.first_spawned_slot, constants.item_slots - 1 do
        local value = state.items[index]
        if value and value.record.kind == record_kinds.character and value.team == constants.teams.enemies then enemies_left = true break end
    end
    local target
    if enemies_left then
        run.phase_done = 0
    end
    if not enemies_left and run.phase_done == 1 and run.go == 0 then
        if run.last_phase ~= 0 then
            target = "last_check"
        else
            run.go = 169
            if run.phase == data.phase_count - 1 then
                run.last_phase = 1
                state.stage_bound = 0
            end
            target = "clear"
        end
    else
        if run.go > 0 and run.go < 100 then
            if group < constants.stage_groups.survival then
                display[#display + 1] = {"sprite", menu_sheet, frames[25], 265, 299}
                display[#display + 1] = {"sprite", menu_sheet, frames[36], 490, 299}
                display[#display + 1] = {"sprite", menu_sheet, frames[group + 27], 460, 299}
                display[#display + 1] = {"sprite", menu_sheet, frames[run.id % 10 + 27], 520, 299}
            else
                display[#display + 1] = {"sprite", menu_sheet2, survival_frame, 165, 299}
            end
            run.go = run.go - 1
        end
        target = (run.go > 100 and run.go < 300) and "clear" or "last_check"
    end
    if target == "clear" then
        if run.phase >= 0 and run.phase < 99 and run.last_phase ~= 1
           and phase_data(run, run.phase).bound == phase_data(run, run.phase + 1).bound then
            run.go = 0
        end
        if cmod(cdiv(run.go, 10), 2) == 1 then
            if cmod(run.go, 10) == 0 and run.go < 200 then sounds.direct(state, "ok") end
            display[#display + 1] = {"sprite", menu_sheet, frames[24], 660, 299}
        end
        run.go = run.go - 1
        if run.go == 101 or run.go == 201 then
            if run.last_phase ~= 1 then run.go = 0
            else
                run.go = 280
                target = "final"
            end
        end
        if target ~= "final" then target = "last_check" end
    end
    if target == "last_check" then target = run.last_phase == 1 and "final" or "shutter_out" end
    if target == "final" then
        if run.shutter ~= 0 then
            target = "shutter_out"
        else
            local next_exists = not run.custom and stage_list()[run.id + 1] ~= nil
            if run.id % 10 ~= 9 and next_exists then
                local bound = phase_data(run, run.phase).bound
                local all_done = true
                for index = 0, constants.first_spawned_slot - 1 do
                    local value = state.items[index]
                    if value and value.record.kind == record_kinds.character and value.hp > 0 and value.x_int < bound then all_done = false end
                end
                if all_done then
                    run.shutter = 1
                    target = "shutter_in"
                else
                    target = "items"
                end
            else
                if state.round_counter == 1 then
                    -- Normal speed returns and the music stops.
                    sounds.direct(state, "pass")
                    speed.fast = false
                    music.stop()
                end
                if state.round_counter < 90 then
                    display[#display + 1] = {"sprite", menu_sheet, frames[37], 215, 298}
                end
                if run.result == 0 then run.result = 1 end
                run.last_phase, run.go, run.shutter = 0, 0, 0
                target = "items"
            end
        end
    end
    if target == "shutter_out" then
        if run.shutter >= 11 and run.shutter <= 20 then
            shutter(display, cdiv((21 - run.shutter) * 43, 10))
            run.shutter = run.shutter + 1
            if run.shutter == 21 then run.shutter = 0 end
        elseif run.shutter > 0 and run.shutter < 11 then
            target = "shutter_in"
        end
    end
    if target == "shutter_in" then
        shutter(display, cdiv(run.shutter * 43, 10))
        run.shutter = run.shutter + 1
        if run.shutter == 11 then next_stage(state, run) end
    end
    stage.status(state, run, display)
    return display
end

function stage.status(state, run, display)
    local any_alive = false
    for index = 0, constants.first_spawned_slot - 1 do
        local value = state.items[index]
        if value and value.record.kind == record_kinds.character and value.hp > 0 and value.team ~= constants.teams.enemies then any_alive = true break end
    end
    local men_a, hp_a, men_b, hp_b, reserve = 0, 0, 0, 0, 0
    for index = 0, constants.item_slots - 1 do
        local value = state.items[index]
        if value and value.record.kind == record_kinds.character then
            if value.team ~= constants.teams.enemies then
                if value.hp > 0 then
                    hp_a = hp_a + value.hp
                    men_a = men_a + 1
                end
                local lives = value.lives
                if lives >= 2 and any_alive then
                    reserve = reserve + lives - 1
                elseif (any_alive and lives < 0) or (not any_alive and lives >= 2) then
                    value.lives = -value.lives
                end
            elseif value.hp > 0 then
                hp_b = hp_b + value.hp
                men_b = men_b + 1
            end
        end
    end
    if run.custom then
        display[#display + 1] = {"text", string.format("WAVE %d/%d", math.max(1,run.phase+1),
            run.custom.phase_count), 350, 110, 0xc8c8c8}
    elseif run.id < constants.stage_levels.survival_start then
        display[#display + 1] = {"text", string.format("%s %d-%d", i18n.tr("STAGE"), cdiv(run.id, 10) + 1, run.id % 10 + 1),
            360, 110, 0xc8c8c8}
    elseif run.survival >= 0 then
        if run.survival_blink > 0 then run.survival_blink = run.survival_blink + 1 end
        if run.survival_blink > 69 then run.survival_blink = 0 end
        local color = (run.survival_blink ~= 0 and cdiv(run.survival_blink, 10) % 2 ~= 1) and 0xc85a5a or 0xc8c8c8
        display[#display + 1] = {"text", i18n.tr("Survival Stage:") .. " " .. run.survival, 340, 110, color}
    end
    local left = string.format("%s %3d      %s %4d", i18n.tr("Man:"), men_a, i18n.tr("HP:"), hp_a)
    if reserve ~= 0 then left = left .. string.format("     %s %3d", i18n.tr("Reserve:"), reserve) end
    display[#display + 1] = {"text", left, 10, 110, 0xff7878}
    display[#display + 1] = {"text", string.format("%s %3d      %s %4d", i18n.tr("Man:"), men_b, i18n.tr("HP:"), hp_b), 645, 110, 0xff00ff}
end

function stage.round_counter(state, run)
    local alive = false
    for index = 0, constants.item_slots - 1 do
        local value = state.items[index]
        if value and value.hp > 0 and value.record.kind == record_kinds.character
           and value.team > constants.teams.independent
           and value.team < constants.teams.active_end_exclusive
           and value.team ~= constants.teams.enemies then
            alive = true
        end
    end
    if not alive or run.result > 0 then
        state.round_counter = state.round_counter + 1
        if run.result < 1 and state.round_counter == 80 then
            sounds.direct(state, "finish")
            speed.fast = false
            music.stop()
        end
    end
end

function stage.round_keys(state, run)
    for index = 0, 7 do
        local value = state.items[index]
        -- `exit_edge`: any player's fresh attack or jump press, or a controller's south button (see base/game/match).
        if (value and (value.keys.attack or value.keys.jump)) or (index == 0 and state.exit_edge) then
            if state.random_game or run.result ~= 1 then
                if run.result == 2 or run.result == 0 then
                    run.id = cdiv(run.id, 10) * 10
                    state.round_counter = constants.round_counters.finished
                end
            else
                run.result = 3
            end
        end
    end
end
return stage
