-- SPDX-License-Identifier: MIT
-- Render isolated cinematic actors with original game assets.
local scene=require("base/game/campaign_scene")
local dialogue=require("base/ui/campaign_dialogue")
local background=require("base/game/background")
local object_data=require("base/game/object_data")
local constants=require("base/game/constants")
local font=require("base/ui/font")
local view={}
local function portrait(fighter)
    if not fighter.portrait then return nil end
    local ok,bytes=pcall(engine.read_resource,fighter.portrait)
    if ok and type(bytes)=="string" and #bytes>=26 and
        (bytes:sub(1,2)=="BM" or bytes:sub(2,4)=="PNG") then return fighter.portrait end
end
function view.create(spec,options,match)
    local by_id={}
    for _,f in ipairs(options.fighters) do by_id[f.id]=f end
    local function resolve(ref,coop_only)
        local fighter
        if ref.role then
            local index=tonumber(ref.role:match("^player_([1-4])$"))
            assert(index,"Unknown cinematic player role")
            index=index-1
            if (coop_only or index>=2) and not options.slots[index] then return nil end
            local slot=options.slots[index] or options.slots[0]
            fighter=slot and options.fighters[slot.fighter]
        else fighter=by_id[ref.id] end
        assert(fighter,"Cinematic fighter missing")
        return {name=fighter.name,portrait=portrait(fighter),data=object_data.load(fighter.path)}
    end
    local near,far=match.stage.zboundary[1],match.stage.zboundary[2]
    -- Old stories only author P1/P2. Include P3/P4 without changing the
    -- authored timeline, dialogue, or saved chapter IDs.
    local extended={actors={},steps=spec.steps}
    local present,keys={},{}
    local lead
    for _,a in ipairs(spec.actors) do
        extended.actors[#extended.actors+1]=a
        keys[a.key]=true
        if a.speaker.role then present[a.speaker.role]=true end
        if a.speaker.role=="player_1" then lead=a end
    end
    for n=3,4 do
        local role="player_"..n
        if options.slots[n-1] and not present[role] then
            local key="extra_player_"..n
            while keys[key] do key=key.."_" end
            keys[key]=true
            extended.actors[#extended.actors+1]={key=key,speaker={role=role},coop_only=true,
                x=math.max(25,(lead and lead.x or 120)-25*(n-2)),
                z=n==3 and 250 or 820,facing=lead and lead.facing or "right"}
        end
    end
    local state=scene.create(extended,match.stage.width or 794,near,far,resolve)
    state.background=background.create_state(match.stage)
    return state
end
function view.update(state,held)
    local confirm=false
    for slot=0,3 do
        if (held[slot] or ""):find("c",1,true) then confirm=true end
    end
    return scene.update(state,confirm,dialogue)
end
local function draw_actor(ctx,a,camera)
    local data=a.info.data
    local start=a.walking and constants.character_frames.walking or constants.character_frames.standing
    local id=start+math.floor(a.tick/6)%4
    local frame=data.frames[id]
    local expected=a.walking and constants.frame_states.walking or constants.frame_states.standing
    if not frame or frame.undefined or frame.state~=expected then id=start;frame=data.frames[id] end
    if not frame or frame.undefined or frame.state~=expected then id=0;frame=data.frames[0] end
    if not frame or frame.undefined then return end
    local resource,src=object_data.picture(data,id,0)
    if not resource then return end
    local left=a.facing=="left"
    local x=left and (a.x+frame.center_x-src[3]-camera) or (a.x-frame.center_x-camera)
    ctx.sprite(resource,src,math.floor(x),math.floor(a.z-frame.center_y),true,left)
end
function view.draw(state,ctx,stage)
    -- The parent match screen owns the viewport; the host allows only one per frame.
    local camera=math.floor(state.camera)
    background.paint(ctx,stage,state.background,camera)
    local order={}
    for i,a in ipairs(state.order) do order[i]=a end
    table.sort(order,function(a,b) return a.z<b.z end)
    ctx.clip(0,0,794,550)
    for _,a in ipairs(order) do draw_actor(ctx,a,camera) end
    ctx.clip()
    ctx.fill(0,0,794,32,0,0,0,220)
    font.gdi(ctx,"STORY SCENE",397,8,0xffffff,nil,"center")
    if state.speech then dialogue.draw(state.speech,ctx) end
end
return view
