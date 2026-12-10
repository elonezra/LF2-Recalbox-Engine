-- SPDX-License-Identifier: MIT
-- Tagged physical drop, automatic contact collection, independent carried potion.
local constants=require("base/game/constants")
local objects=require("base/game/objects")
local revive={}
local HOLD=30
local function human(v)
    return v and v.human and v.record.kind==constants.record_kinds.character
end
local function alive(v) return human(v) and v.hp>0 end
local function eligible_holder(v)
    if not alive(v) or math.abs(v.y_int)>10 then return false end
    local s=v.record.frame(v.frame).state
    local f=constants.frame_states
    return s~=f.falling and s~=f.caught and s~=f.lying and s~=f.injured
        and s~=f.frozen and s~=f.burning and s~=f.broken_defend
end
local function near(a,b,x,z)
    return math.abs(a.x_int-b.x_int)<=x and math.abs(a.z_int-b.z_int)<=z
end
local function teammate(state,target)
    for slot=0,3 do
        local v=state.items[slot]
        if alive(v) and v~=target and v.team==target.team then return true end
    end
end
local function remove_ground(state,e)
    if e.index and state.items[e.index]==e.bottle then objects.remove(state,e.index) end
    e.index,e.bottle=nil,nil
end
local function drop(state,e,target,x,z,y)
    local low,high=state.stage.zboundary[1],state.stage.zboundary[2]
    local right=state.stage_bound>0 and state.stage_bound or state.stage.width
    local index=objects.create(state,constants.item_ids.milk,99,0,target.team,
        math.max(15,math.min(right-15,x)),y,math.max(low,math.min(high,z)),0,0,0,constants.facings.right)
    if index<0 then return false end
    local bottle=state.items[index]
    bottle.revive_target=e.target
    bottle.hp=constants.points.milk_hp
    e.index,e.bottle=index,bottle
    return true
end
local function valid_target(state,slot)
    local target=state.items[slot]
    return human(target) and target.hp<=0 and teammate(state,target) and target or nil
end
local function channel(state,e,held)
    local holder=e.carrier~=nil and state.items[e.carrier]
    local target=valid_target(state,e.target)
    if not target or not eligible_holder(holder) or target.team~=holder.team
        or not near(holder,target,65,24)
        or target.record.frame(target.frame).state~=constants.frame_states.lying then return false end
    local keys=held[e.carrier] or ""
    return keys:find("c",1,true)~=nil and not keys:find("[udlrbf]")
end
-- Reserve only stationary Attack close to the intended fallen ally.
-- No changes to ordinary combat input elsewhere, and no engine weapon slot required.
function revive.filter_input(state,held)
    if not state.revive_enabled or state.round_counter~=0 or not state.revival then return held,nil end
    local view,blocked
    for _,e in pairs(state.revival.pending) do
        if channel(state,e,held) then
            if not view then
                view,blocked={},{}
                for k,v in pairs(held) do view[k]=v end
            end
            view[e.carrier]=(held[e.carrier] or ""):gsub("c","")
            blocked[e.carrier]=true
        end
    end
    return view or held,blocked
end
local function finish(state,data,e,target)
    local standing=constants.character_frames.standing
    if target.record.frame(standing).undefined then return false end
    data.used[e.target],data.pending[e.target]=true,nil
    remove_ground(state,e)
    target.hp=math.max(1,math.floor(target.max_hp*0.30))
    target.dark_hp=target.hp
    target.mp=math.floor(constants.points.full*0.20)
    target.frame,target.previous_frame,target.state_frame=standing,standing,standing
    target.wait_counter,target.fall_damage,target.hit_lag,target.timer_b0=0,0,0,0
    target.vx,target.vy,target.vz=0,0,0
    target.impulse_x,target.impulse_y,target.impulse_z=0,0,0
    target.y,target.y_int=0,0
    target.blink=90
    target.revive_flash_until=state.frame_number+60
    return true
end
function revive.update(state,held,blocked)
    if not state.revive_enabled or state.round_counter~=0 then return end
    held=held or {}
    local data=state.revival
    local stage_id=state.stage_run.id
    if not data or data.stage_id~=stage_id then
        if data then for _,e in pairs(data.pending) do remove_ground(state,e) end end
        data={stage_id=stage_id,used={},pending={}}
        state.revival=data
    end
    local occupied={}
    for slot=0,3 do
        local v=state.items[slot]
        if human(v) then v.revive_carry_target,v.revive_progress=nil,nil end
        local e=data.pending[slot]
        if e and e.carrier~=nil then occupied[e.carrier]=true end
    end
    for slot=0,3 do
        local target=valid_target(state,slot)
        local e=data.pending[slot]
        if not target or data.used[slot] then
            if e then
                remove_ground(state,e)
                if e.carrier~=nil then occupied[e.carrier]=nil end
                data.pending[slot]=nil
            end
        elseif not e and target.record.frame(target.frame).state==constants.frame_states.lying then
            e={target=slot,progress=0}
            data.pending[slot]=e
            drop(state,e,target,target.x_int+45,target.z_int,-65)
        end
        if e and data.pending[slot]==e then
            if e.carrier~=nil then
                local holder=state.items[e.carrier]
                if not alive(holder) or holder.team~=target.team or holder.hp<e.last_hp
                    or holder.record.frame(holder.frame).state==constants.frame_states.falling then
                    local x,z=holder and holder.x_int or target.x_int,holder and holder.z_int or target.z_int
                    occupied[e.carrier]=nil
                    e.carrier,e.progress,e.cooldown=nil,0,20
                    drop(state,e,target,x,z,-25)
                else
                    e.last_hp=holder.hp
                    if blocked and blocked[e.carrier] and channel(state,e,held) then
                        e.progress=e.progress+1
                        if e.progress>=HOLD then
                            if finish(state,data,e,target) then occupied[e.carrier]=nil
                            else e.progress=0 end
                        end
                    else e.progress=0 end
                    if data.pending[slot]==e then
                        holder.revive_carry_target=slot
                        holder.revive_progress=e.progress
                    end
                end
            else
                if e.index and state.items[e.index]~=e.bottle then e.index,e.bottle=nil,nil end
                if not e.index then drop(state,e,target,target.x_int+45,target.z_int,-65) end
                if (e.cooldown or 0)>0 then e.cooldown=e.cooldown-1
                elseif e.bottle and math.abs(e.bottle.y_int)<=12 then
                    for carrier=0,3 do
                        local v=state.items[carrier]
                        if not occupied[carrier] and eligible_holder(v) and v.team==target.team
                            and near(v,e.bottle,28,20) then
                            remove_ground(state,e)
                            e.carrier,e.last_hp,e.progress=carrier,v.hp,0
                            occupied[carrier]=true
                            v.revive_carry_target,v.revive_progress=slot,0
                            break
                        end
                    end
                end
            end
        end
    end
end
return revive
