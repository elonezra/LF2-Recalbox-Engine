-- SPDX-License-Identifier: MIT
-- Local campaign adapter. One chapter is one real Stage match.
local constants=require("base/game/constants")
local catalog=require("base/game/catalog")
local background=require("base/game/background")
local campaign=require("base/game/campaign")
local dialogue=require("base/ui/campaign_dialogue")
local navigation=require("base/ui/input")
local controls=require("base/ui/controls")
local font=require("base/ui/font")
local definitions=require("base/game/campaign_data")
local screen={}

local function portrait(fighter)
    if not fighter or not fighter.portrait then return nil end
    local ok,bytes=pcall(engine.read_resource,fighter.portrait)
    if ok and type(bytes)=="string" and #bytes>=26 and
       (bytes:sub(1,2)=="BM" or bytes:sub(2,4)=="PNG") then return fighter.portrait end
end
local function text(ctx,value,x,y,align)
    font.draw(ctx,tostring(value):gsub("[^ -~]","?"):sub(1,90),x,y,nil,nil,align)
end
local function option(ctx,label,y,selected)
    ctx.fill(160,y,474,34,selected and 40 or 17,selected and 83 or 36,selected and 135 or 67)
    text(ctx,label,397,y+9,"center")
end
local function choice(state,items,input)
    if input=="u" then state.cursor=(state.cursor-2)%#items+1
    elseif input=="d" then state.cursor=state.cursor%#items+1
    elseif input=="c" then return items[state.cursor] end
end
local function page(state,name)
    state.page,state.cursor,state.input,state.block=name,1,navigation.create(),true
end
function screen.fail(state,message)
    state.problem=message
    page(state,"error")
end
local function smoke(maps,fighters)
    local enemy
    for _,fighter in ipairs(fighters) do if fighter.id==30 then enemy=fighter;break end end
    if not enemy then return nil end
    local usable={}
    for row,map in ipairs(maps) do
        local ok,data=pcall(background.load,map.path)
        if ok and data.width and data.width>=constants.screen.width and data.zboundary and
           data.zboundary[1] and data.zboundary[2] and data.zboundary[2]>data.zboundary[1] then
            usable[#usable+1]={resolved_row=row,resolved_id=map.id,resolved_path=map.path}
            if #usable==2 then break end
        end
    end
    if #usable==0 then return nil end
    local function chapter(id,title,map,next_id)
        return {id=id,title=title,map=map,next=next_id,objective="Defeat both waves",
            intro={{speaker={role="player_1"},text="This is a campaign engine test. Defeat both waves."}},
            outro={{speaker={role="player_1"},text="The road is clear. Checkpoint reached."}},
            waves={{enemies={{id=enemy.id,name=enemy.name,solo=1,coop=2}}},
                   {enemies={{id=enemy.id,name=enemy.name,solo=1,coop=2}}}}}
    end
    return {schema_version=1,id="engine-test",title="Campaign Engine Test",
        chapters={chapter("01","Test Chapter 1",usable[1],"02"),
                  chapter("02","Test Chapter 2",usable[2] or usable[1],nil)}}
end
local function read_checkpoint(id)
    local doc=engine.read_settings()
    if type(doc)=="table" and type(doc.campaigns)=="table" then return doc.campaigns[id] end
end
local function save(state,complete)
    local doc,problem=engine.read_settings()
    if problem or (doc~=nil and type(doc)~="table") then state.save_note="Checkpoint not saved";return end
    doc=doc or {}
    doc.version=1
    if type(doc.campaigns)~="table" then doc.campaigns={} end
    local id=state.session.definition.id
    if complete then doc.campaigns[id]=nil else doc.campaigns[id]=campaign.checkpoint(state.session) end
    local ok=engine.write_settings(doc)
    state.save_note=ok and (complete and "Campaign completed" or "Checkpoint saved") or "Checkpoint not saved"
end
local function init_dialogue(state)
    local current=campaign.current(state.session)
    local source=state.session.phase=="intro" and current.intro or current.outro
    local lines={}
    for _,line in ipairs(source) do
        local actor=line.speaker
        local id=actor.id
        if actor.role=="player_1" then id=state.session.fighters[1]
        elseif actor.role=="player_2" then id=state.session.fighters[2] or state.session.fighters[1] end
        local fighter=state.active.fighters[id].fighter
        lines[#lines+1]={name=fighter.name,portrait=portrait(fighter),text=line.text}
    end
    local ok,data=pcall(background.load,state.maps[current.map.resolved_row].path)
    if not ok then screen.fail(state,"Cannot load chapter map");return end
    state.scene,state.scene_view=data,background.create_state(data)
    state.dialogue=dialogue.create(lines)
    page(state,"dialogue")
end
local function start(state,ids,saved)
    local session,problem=campaign.create(state.active,ids,saved)
    if not session then screen.fail(state,problem);return end
    state.session=session
    save(state,false)
    init_dialogue(state)
end
function screen.create()
    local state={maps=catalog.backgrounds(),fighters=catalog.load(),entries={},save_note="",portraits={}}
    local function add(definition)
        local valid,problem=campaign.validate(definition,state.maps,state.fighters)
        state.entries[#state.entries+1]={title=definition.title,validated=valid,problem=problem}
    end
    for _,definition in ipairs(definitions) do add(definition) end
    local sample=smoke(state.maps,state.fighters)
    if sample then add(sample) end
    if #state.entries==0 then state.entries[1]={title="No campaigns installed",problem="Generate campaign data first"} end
    page(state,"list")
    return state
end
function screen.match_options(state)
    local session=state.session
    assert(session.phase=="battle")
    local current=campaign.current(session)
    local slots,phases={},{}
    for index,id in ipairs(session.fighters) do
        slots[index-1]={kind="human",fighter=state.active.fighters[id].index,team=constants.teams.player_one}
    end
    for index,wave in ipairs(current.waves) do
        local entries={}
        for _,enemy in ipairs(wave.enemies) do
            local count=#session.fighters==1 and enemy.solo or enemy.coop
            for _=1,count do
                entries[#entries+1]={id=enemy.id,hp=wave.boss and 500 or 180,
                    times=1,reserve=0,join=0,join_reserve=0,act=0,y=0,x=480,ratio=0,
                    kind=constants.stage_entry_kinds.boss}
            end
        end
        phases[index-1]={bound=constants.screen.width,music="",when_clear_goto_phase=-1,
            entry_count=#entries,entries=entries,scene=wave.scene}
    end
    return {mode=constants.modes.stage,difficulty=constants.difficulties.normal,
        background=current.map.resolved_row-1,stage_level=9,backgrounds=state.maps,
        fighters=state.fighters,slots=slots,campaign_stage={phase_count=#current.waves,phases=phases}}
end
function screen.battle_result(state,result)
    if result=="campaign_victory" then
        state.session.wave=#campaign.current(state.session).waves
        campaign.battle_result(state.session,"victory")
        init_dialogue(state)
    elseif result=="campaign_defeat" then
        campaign.battle_result(state.session,"defeat")
        page(state,"defeat")
    elseif result=="campaign_scene_error" then
        screen.fail(state,"Cannot load cinematic scene")
    else page(state,"list") end
end
function screen.update(state,held,ctx)
    if state.block then
        if not controls.idle(held) then return end
        state.block=false
    end
    local input=navigation.sample(state.input,held)
    local back=input=="b" or input=="f"
    if state.page=="list" then
        if back then ctx.action("title");return end
        local chosen=choice(state,state.entries,input)
        if chosen then
            if not chosen.validated then screen.fail(state,chosen.problem or "Unavailable")
            else
                state.active=chosen.validated
                state.saved=read_checkpoint(state.active.definition.id)
                page(state,"start")
            end
        end
    elseif state.page=="start" then
        if back then page(state,"list");return end
        local picked=choice(state,state.saved and {"Resume checkpoint","New campaign"} or {"New campaign"},input)
        if picked=="Resume checkpoint" then
            if type(state.saved)=="table" then start(state,state.saved.fighters,state.saved)
            else screen.fail(state,"Invalid checkpoint") end
        elseif picked=="New campaign" then state.player_count=1;page(state,"count") end
    elseif state.page=="count" then
        if back then page(state,"start");return end
        if input=="u" or input=="d" then state.player_count=3-state.player_count
        elseif input=="c" then state.picks={};state.pick_slot=1;state.pick_index=1;page(state,"pick") end
    elseif state.page=="pick" then
        if back then page(state,"count");return end
        if input=="l" then state.pick_index=(state.pick_index-2)%#state.fighters+1
        elseif input=="r" then state.pick_index=state.pick_index%#state.fighters+1
        elseif input=="u" then state.pick_index=(state.pick_index-11)%#state.fighters+1
        elseif input=="d" then state.pick_index=(state.pick_index+9)%#state.fighters+1
        elseif input=="c" then
            local fighter=state.fighters[state.pick_index]
            if catalog.selectable(fighter) then
                state.picks[state.pick_slot]=fighter.id
                if state.pick_slot==state.player_count then start(state,state.picks)
                else state.pick_slot=state.pick_slot+1;state.block=true end
            end
        end
    elseif state.page=="dialogue" then
        if dialogue.update(state.dialogue,controls.any(held):find("c",1,true)~=nil) then
            local phase=campaign.advance_dialogue(state.session)
            if phase=="battle" then ctx.action("campaign_battle")
            elseif phase=="intro" then save(state,false);init_dialogue(state)
            elseif phase=="complete" then save(state,true);page(state,"complete") end
        end
    elseif state.page=="defeat" then
        local picked=choice(state,{"Retry chapter","Restart campaign","Return to campaigns"},input)
        if picked=="Retry chapter" then campaign.defeat_choice(state.session,"retry_chapter");init_dialogue(state)
        elseif picked then state.pending_choice=picked;page(state,"confirm") end
    elseif state.page=="confirm" then
        if back then page(state,"defeat")
        elseif input=="c" then
            if state.pending_choice=="Restart campaign" then
                campaign.defeat_choice(state.session,"restart_campaign",true);save(state,false);init_dialogue(state)
            else campaign.defeat_choice(state.session,"return_to_campaign_menu",true);page(state,"list") end
        end
    elseif state.page=="error" or state.page=="complete" then
        if back or input=="c" then page(state,"list") end
    end
end
function screen.draw(state,ctx)
    ctx.viewport(constants.screen.width,constants.screen.height,8,20,43)
    if state.page=="dialogue" then
        background.paint(ctx,state.scene,state.scene_view,0)
        ctx.fill(0,0,794,70,8,20,43,220)
        text(ctx,campaign.current(state.session).title,397,14,"center")
        text(ctx,campaign.current(state.session).objective or "",397,37,"center")
        dialogue.draw(state.dialogue,ctx)
        return
    end
    text(ctx,"LITTLE FIGHTER | CAMPAIGNS",397,44,"center")
    if state.page=="list" then
        local first=math.floor((state.cursor-1)/7)*7+1
        for i=first,math.min(first+6,#state.entries) do option(ctx,state.entries[i].title,132+(i-first)*44,state.cursor==i) end
        text(ctx,"Attack: select   Jump / Defend: back",397,490,"center")
    elseif state.page=="start" then
        text(ctx,state.active.definition.title,397,100,"center")
        if state.saved then option(ctx,"Resume checkpoint",190,state.cursor==1);option(ctx,"New campaign",234,state.cursor==2)
        else option(ctx,"New campaign",190,true) end
    elseif state.page=="count" then
        option(ctx,"1 PLAYER",190,state.player_count==1);option(ctx,"2 PLAYERS",234,state.player_count==2)
    elseif state.page=="pick" then
        local fighter=state.fighters[state.pick_index]
        text(ctx,"SELECT PLAYER "..state.pick_slot,397,105,"center")
        if state.portraits[fighter.id]==nil then state.portraits[fighter.id]=portrait(fighter) or false end
        local art=state.portraits[fighter.id]
        if art then ctx.clip(337,145,120,140);ctx.image(art,337,145,true);ctx.clip() end
        text(ctx,fighter.name,397,300,"center")
        text(ctx,state.pick_index.." / "..#state.fighters,397,325,"center")
        text(ctx,"Left / Right: fighter  Up / Down: +/-10",397,410,"center")
        text(ctx,"Attack: select   Jump / Defend: back",397,436,"center")
    elseif state.page=="defeat" then
        text(ctx,"MISSION FAILED",397,100,"center")
        for i,label in ipairs({"Retry chapter","Restart campaign","Return to campaigns"}) do option(ctx,label,175+(i-1)*44,state.cursor==i) end
    elseif state.page=="confirm" then
        text(ctx,state.pending_choice.."?",397,190,"center")
        text(ctx,"Attack: confirm   Jump / Defend: cancel",397,240,"center")
    elseif state.page=="complete" then
        text(ctx,"CAMPAIGN COMPLETE",397,200,"center");text(ctx,"Attack: return",397,250,"center")
    elseif state.page=="error" then
        text(ctx,state.problem or "Campaign unavailable",397,200,"center");text(ctx,"Attack: return",397,250,"center")
    end
    text(ctx,state.save_note or "",397,516,"center")
end
function screen.describe(state)
    return "page="..state.page..(state.session and (" campaign="..state.session.definition.id.." chapter="..state.session.chapter.." phase="..state.session.phase) or "")
end
return screen
