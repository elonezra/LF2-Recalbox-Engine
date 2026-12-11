-- SPDX-License-Identifier: MIT
-- Experimental local football objective. Native weapon physics remains authoritative.
local C=require("base/game/constants")
local objects=require("base/game/objects")
local F={}
local K=C.record_kinds
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function pos(v,x,y,z)
    v.x,v.y,v.z=x,y,z
    v.x_int,v.y_int,v.z_int=math.floor(x),math.floor(y),math.floor(z)
end
local function point(v) return {x=v.x,y=v.y,z=v.z} end
local function unlink(state,b)
    if b and b.weapon<0 then
        local h=state.items[b.holder]
        if h and h.held_item==state.football.ball_slot then h.weapon,h.held_item=0,0 end
        b.weapon,b.holder=0,0
    end
end
function F.crossing(a,b,g,side)
    local dx=b.x-a.x
    if side==1 and not (a.x>g.x and b.x<=g.x) then return false end
    if side==2 and not (a.x<g.x and b.x>=g.x) then return false end
    if dx==0 then return false end
    local t=(g.x-a.x)/dx
    local z=a.z+(b.z-a.z)*t
    local y=a.y+(b.y-a.y)*t
    return z>=g.zmin and z<=g.zmax and y>=-g.height and y<=5
end
local function spawn(state)
    local f=state.football
    local slot=objects.free_slot(state)
    assert(slot>=0,"football: no free object slot")
    local b=assert(objects.place(state,slot,f.ball_id),"football: missing ball record")
    pos(b,f.width/2,0,f.mid)
    b.vx,b.vy,b.vz=0,0,0
    b.drop_counter=math.max(10000,b.drop_counter or 0)
    b.football_ball=true
    f.ball_slot,f.ball,f.previous=slot,b,point(b)
    return b
end
local function reset(state)
    local f=state.football
    unlink(state,f.ball)
    for i=20,C.item_slots-1 do if state.items[i] then objects.remove(state,i) end end
    local count={0,0}
    for _,i in ipairs(f.roster) do
        local v=state.items[i]
        if v then
            local side=v.team
            count[side]=count[side]+1
            local n=count[side]
            local x=side==1 and f.width*(n==1 and .12 or .34) or f.width*(n==1 and .88 or .66)
            local z=f.near+(f.far-f.near)*(n==1 and .5 or (n-1)/5)
            pos(v,x,0,z)
            v.vx,v.vy,v.vz=0,0,0
            v.impulse_x,v.impulse_y,v.impulse_z=0,0,0
            v.frame,v.wait_counter,v.weapon,v.held_item=0,0,0,0
            v.hit_lag,v.fall_damage,v.hit_count=0,0,0
            v.catching,v.caught_by,v.catch_timer=0,0,0
            v.pair_rest=engine.new_array(C.item_slots)
            for k in pairs(v.keys) do v.keys[k]=false;v.previous_keys[k]=false end
            v.hp,v.dark_hp=v.max_hp,v.max_hp
            v.facing=side==1 and C.facings.right or C.facings.left
            v.blink=30
            f.ko[i]=nil
        end
    end
    spawn(state)
end
function F.start(state,spec)
    local width=state.stage.width
    local near,far=state.stage.zboundary[1],state.stage.zboundary[2]
    assert(width>=C.screen.width and far>near,"football: invalid field")
    local id=assert(spec.ball_id,"football: explicit verified item ID required")
    local r=assert(objects.record(state,id),"football: unknown ball ID")
    assert(r.kind==K.light_item or r.kind==K.heavy_item or r.kind==K.baseball,
        "football: choose a native pickup/throw item, not an attack projectile")
    local f={width=width,near=near,far=far,mid=(near+far)/2,ball_id=id,
        score={0,0},ticks=0,limit=spec.ticks or 5400,target=spec.goals or 3,
        ko={},roster={},members={},winner=nil,names=spec.names or {"BLUE","RED"},goal_notice=0}
    local half=(far-near)*.23
    f.left={x=60,zmin=f.mid-half,zmax=f.mid+half,height=90}
    f.right={x=width-60,zmin=f.mid-half,zmax=f.mid+half,height=90}
    local counts={0,0}
    for i=0,19 do
        local v=state.items[i]
        if v and v.record.kind==K.character then
            assert(v.team==1 or v.team==2,"football: only teams 1 and 2")
            counts[v.team]=counts[v.team]+1
            f.roster[#f.roster+1]=i
            f.members[i]=v
        end
    end
    assert(counts[1]>=1 and counts[2]>=1 and counts[1]<=5 and counts[2]<=5,"football: 1-5 per side")
    state.football=f
    reset(state)
    return f
end
function F.ball(state)
    local f=state.football
    if f and state.items[f.ball_slot]==f.ball then return f.ball end
end
function F.protect(state)
    local f=state.football
    for _,i in ipairs(f.roster) do
        local v=state.items[i]
        if not v and f.members[i] then
            -- Fusion or a custom self-removal cannot permanently eliminate a registered player.
            v=f.members[i];state.items[i]=v
            v.frame,v.wait_counter,v.weapon,v.held_item=0,0,0,0
            pos(v,v.team==1 and f.width*.25 or f.width*.75,0,f.mid)
            v.vx,v.vy,v.vz=0,0,0
            v.hp,v.dark_hp=v.max_hp,v.max_hp
            v.blink=45
        end
        if v then
            if v.hp<=0 then
                v.hp,v.dark_hp=1,math.max(1,v.dark_hp)
                if not f.ko[i] then
                    f.ko[i]=75
                    local fs=v.record.frame(v.frame).state
                    if fs~=C.frame_states.falling and fs~=C.frame_states.lying then
                        v.frame=C.character_frames.falling+6;v.wait_counter=0
                        v.vy=math.min(v.vy,-3)
                    end
                end
                local b=F.ball(state)
                if b and b.weapon<0 and b.holder==i then
                    unlink(state,b)
                    b.vx,b.vy,b.vz=v.impulse_x/3,-5,v.impulse_z/3
                end
            end
        end
    end
    local b=F.ball(state)
    if b then b.hp=math.max(1,b.hp); b.drop_counter=math.max(10000,b.drop_counter or 0) end
end
function F.blocked(state,i) return state.football.ko[i]~=nil end
function F.ai(state,i,v)
    for k in pairs(v.keys) do v.previous_keys[k]=v.keys[k];v.keys[k]=false end
    if F.blocked(state,i) then return end
    local f=state.football
    local b=F.ball(state)
    if not b then return end
    local holder=b.weapon<0 and state.items[b.holder] or nil
    local goal=v.team==1 and f.right or f.left
    local tx,tz=b.x,b.z
    if holder==v then tx,tz=goal.x,f.mid
    elseif holder and holder.team==v.team then
        tx=clamp(holder.x+(v.team==1 and 100 or -100),80,f.width-80)
        tz=clamp(holder.z+(i%2==0 and 30 or -30),f.near,f.far)
    end
    local dx,dz=tx-v.x,tz-v.z
    v.keys.left=dx< -12;v.keys.right=dx>12
    v.keys.up=dz< -8;v.keys.down=dz>8
    -- Fresh attack taps: native pickup, tackle or throw. Do not seek unrelated enemies.
    if math.abs(dx)<40 and math.abs(dz)<18 and (not holder or holder==v or holder.team~=v.team) then
        v.keys.attack=state.frame_number%12<4
    end
end
function F.step(state)
    local f=state.football
    F.protect(state)
    for i,n in pairs(f.ko) do
        local v=state.items[i]
        if v then
            if n<=1 and v.y>=-1 then
                v.hp,v.dark_hp=v.max_hp,v.max_hp
                v.frame,v.wait_counter,v.blink=0,0,45
                v.vx,v.vy,v.vz=0,0,0
                v.catching,v.caught_by,v.catch_timer=0,0,0
                f.ko[i]=nil
            else f.ko[i]=math.max(1,n-1) end
        end
    end
    local b=F.ball(state)
    if not b then b=spawn(state) end
    local now=point(b)
    local side=F.crossing(f.previous,now,f.left,1) and 2 or
        (F.crossing(f.previous,now,f.right,2) and 1 or nil)
    f.ticks=f.ticks+1
    f.goal_notice=math.max(0,f.goal_notice-1)
    if side then
        f.goal_notice=60
        f.score[side]=f.score[side]+1
        reset(state)
    else
        if b.weapon>=0 then
            if b.x<20 or b.x>f.width-20 then
                b.x=clamp(b.x,20,f.width-20); b.x_int=math.floor(b.x);b.vx=-b.vx*.7
            end
        end
        f.previous=point(b)
    end
    if f.score[1]>=f.target or f.score[2]>=f.target or f.ticks>=f.limit then
        f.winner=f.score[1]==f.score[2] and -1 or (f.score[1]>f.score[2] and 1 or 2)
        state.winner=f.winner
        state.finished=true
    end
end
return F
