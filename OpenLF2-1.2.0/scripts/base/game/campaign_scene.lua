-- SPDX-License-Identifier: MIT
-- Data-only cinematic timeline. No combat state, native dependencies or arbitrary code.
local scene={}
local function int(n,lo,hi)
    return type(n)=="number" and n==math.floor(n) and n>=lo and n<=hi
end
function scene.validate(spec,actor_valid)
    if type(spec)~="table" or type(spec.actors)~="table" or #spec.actors>8
        or type(spec.steps)~="table" or #spec.steps<1 or #spec.steps>80 then
        return nil,"Invalid scene structure"
    end
    local keys={}
    for _,a in ipairs(spec.actors) do
        if type(a)~="table" or type(a.key)~="string" or #a.key>32 or #a.key<1
            or keys[a.key] or not actor_valid(a.speaker)
            or (a.coop_only~=nil and (type(a.coop_only)~="boolean" or (type(a.speaker.role)~="string" or not a.speaker.role:match("^player_[234]$"))))
            or ((a.speaker.role=="player_3" or a.speaker.role=="player_4") and a.coop_only~=true)
            or not int(a.x,0,30000)
            or not int(a.z,0,1000) or (a.facing~="left" and a.facing~="right") then
            return nil,"Invalid cinematic actor"
        end
        keys[a.key]=true
    end
    for _,s in ipairs(spec.steps) do
        if type(s)~="table" then return nil,"Invalid scene step" end
        if s.op=="move" then
            if not keys[s.actor] or not int(s.x,0,30000) or not int(s.z,0,1000)
                or not int(s.frames,1,300) then return nil,"Invalid movement" end
        elseif s.op=="face" then
            if not keys[s.actor] or (s.facing~="left" and s.facing~="right") then return nil,"Invalid facing" end
        elseif s.op=="say" then
            if not keys[s.actor] or type(s.text)~="string" or #s.text<1 or #s.text>240 then
                return nil,"Invalid speech"
            end
        elseif s.op=="camera" then
            if not int(s.x,0,30000) or not int(s.frames,1,300) then return nil,"Invalid camera movement" end
        elseif s.op=="wait" then
            if not int(s.frames,1,300) then return nil,"Invalid wait" end
        else return nil,"Unknown cinematic operation" end
    end
    return true
end
local function clamp(x,lo,hi) return math.max(lo,math.min(hi,x)) end
function scene.create(spec,width,near,far,resolve)
    local state={spec=spec,actors={},order={},index=1,age=0,camera=0,
        width=width,near=near,far=far,done=false}
    for _,a in ipairs(spec.actors) do
        local info=resolve(a.speaker,a.coop_only)
        if info then
            local actor={info=info,x=clamp(a.x,0,width),z=near+(far-near)*a.z/1000,
                facing=a.facing,walking=false,tick=0}
            state.actors[a.key]=actor
            state.order[#state.order+1]=actor
        else assert(a.coop_only,"Required scene actor unavailable") end
    end
    return state
end
local function advance(state)
    state.index,state.age,state.motion,state.speech=state.index+1,0,nil,nil
    if state.index>#state.spec.steps then state.done=true end
end
function scene.update(state,confirm,dialogue)
    if state.done then return true end
    for _,a in ipairs(state.order) do a.tick=a.tick+1 end
    local s=state.spec.steps[state.index]
    local a=s.actor and state.actors[s.actor]
    if s.actor and not a then
        -- Co-op-only actor was omitted for solo play.
        advance(state)
        return state.done
    end
    if s.op=="say" then
        if not state.speech then
            state.speech=dialogue.create({{name=a.info.name,portrait=a.info.portrait,text=s.text}})
        end
        if dialogue.update(state.speech,confirm) then advance(state) end
    elseif s.op=="face" then
        a.facing=s.facing
        advance(state)
    elseif s.op=="move" or s.op=="camera" then
        if not state.motion then
            if a then
                local tx=clamp(s.x,0,state.width)
                state.motion={x=a.x,z=a.z,tx=tx,tz=state.near+(state.far-state.near)*s.z/1000}
                if tx~=a.x then a.facing=tx<a.x and "left" or "right" end
                a.walking=true
            else
                state.motion={x=state.camera,tx=clamp(s.x,0,math.max(0,state.width-794))}
            end
        end
        state.age=state.age+1
        local t=math.min(1,state.age/s.frames)
        local k=state.motion
        if a then
            a.x=k.x+(k.tx-k.x)*t
            a.z=k.z+(k.tz-k.z)*t
        else state.camera=k.x+(k.tx-k.x)*t end
        if t>=1 then
            if a then a.walking=false end
            advance(state)
        end
    elseif s.op=="wait" then
        state.age=state.age+1
        if state.age>=s.frames then advance(state) end
    end
    return state.done
end
return scene
