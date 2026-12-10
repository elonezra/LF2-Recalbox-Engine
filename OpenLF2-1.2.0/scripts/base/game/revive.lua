-- SPDX-License-Identifier: MIT
-- Local co-op Stage/campaign revival, using a tagged stock milk bottle.
local constants=require("base/game/constants")
local objects=require("base/game/objects")
local revive={}
local none=constants.weapon_holder_codes.none
local function human(v)
    return v and v.human and v.record.kind==constants.record_kinds.character
end
local function remove_bottle(state,index,bottle)
    if bottle.weapon<0 then
        local holder=state.items[bottle.holder]
        if holder and holder.held_item==index then holder.weapon,holder.held_item=none,0 end
    end
    bottle.weapon,bottle.holder=none,0
    objects.remove(state,index)
end
local function teammate(state,target)
    for slot=0,3 do
        local v=state.items[slot]
        if human(v) and v~=target and v.hp>0 and v.team==target.team then return v end
    end
end
function revive.update(state)
    if not state.revive_enabled or state.round_counter~=0 then return end
    local stage_id=state.stage_run.id
    local data=state.revival
    if not data or data.stage_id~=stage_id then
        if data then
            for _,entry in pairs(data.pending) do
                if state.items[entry.index]==entry.bottle then remove_bottle(state,entry.index,entry.bottle) end
            end
        end
        data={stage_id=stage_id,used={},pending={}}
        state.revival=data
    end
    for slot=0,3 do
        local target=state.items[slot]
        local entry=data.pending[slot]
        local eligible=human(target) and target.hp<=0 and not data.used[slot] and teammate(state,target)
        if entry and (not eligible or state.items[entry.index]~=entry.bottle) then
            if state.items[entry.index]==entry.bottle then remove_bottle(state,entry.index,entry.bottle) end
            data.pending[slot]=nil
            entry=nil
        end
        if eligible and not entry and target.record.frame(target.frame).state==constants.frame_states.lying then
            local near,far=state.stage.zboundary[1],state.stage.zboundary[2]
            local right=state.stage_bound>0 and state.stage_bound or state.stage.width
            local x=math.max(15,math.min(right-15,target.x_int+45))
            local z=math.max(near,math.min(far,target.z_int))
            local index=objects.create(state,constants.item_ids.milk,99,0,target.team,x,-65,z,0,0,0,constants.facings.right)
            if index>=0 then
                local bottle=state.items[index]
                bottle.revive_target=slot
                bottle.hp=constants.points.milk_hp
                data.pending[slot]={index=index,bottle=bottle}
            end
        end
    end
end
-- Called only when the normal drink animation is active; no ordinary milk healing.
function revive.use(state,bottle,holder)
    local data=state.revival
    local slot=bottle.revive_target
    local entry=data and data.pending[slot]
    local target=state.items[slot]
    if not entry or entry.bottle~=bottle or state.items[entry.index]~=bottle
        or data.used[slot] or not human(holder) or holder.hp<=0 or not human(target)
        or target.hp>0 or target.team~=holder.team
        or target.record.frame(target.frame).state~=constants.frame_states.lying
        or math.abs(holder.x_int-target.x_int)>65 or math.abs(holder.z_int-target.z_int)>24
        or math.abs(holder.y_int)>10 then return false end
    local standing=constants.character_frames.standing
    if target.record.frame(standing).undefined then return false end
    -- Consume only after all validation, and never heal enemies or spend the same bottle twice.
    data.used[slot],data.pending[slot]=true,nil
    remove_bottle(state,entry.index,bottle)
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
    holder.frame,holder.wait_counter=standing,0
    return true
end
return revive
