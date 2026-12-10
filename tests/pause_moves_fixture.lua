-- Standalone Lua 5.1/LuaJIT test; execute from repository root.
package.path = "OpenLF2-1.2.0/scripts/?.lua;" .. package.path
package.preload["base/game/sounds"] = function() return {} end
package.preload["base/game/unlock"] = function() return {flags={characters=0}} end
local control = require("base/game/control")
local function frame(name, state, hits, mp)
    return {name=name, state=state, hits=hits or {}, mp=mp}
end
local frames = {
    [0]=frame("standing",0,{d=110,Fa=235,Ua=999}),
    [110]=frame("defend",7,{Fa=235,Fj=-240,ja=300,Dj=999}),
    [235]=frame("fire_ball",3,{Fa=236,Ua=401}, 1040),
    [236]=frame("follow_up",3),
    [240]=frame("dash",3,nil, -25),
    [300]=frame("transform",3)
}
local moves = control.describe_moves({frames=frames})
assert(#moves==4, "duplicate/dangling/sentinel filtering")
assert(moves[1].field=="Fa" and moves[1].frame==235 and moves[1].common)
assert(#moves[1].sources==2, "dedup retains source frames")
assert(moves[1].mp_cost==40 and moves[1].hp_cost==10)
assert(moves[2].mp_cost==-25 and moves[2].hp_cost==0)
assert(moves[3].mp_cost==nil, "unknown cost is not zero")
assert(moves[2].field=="Fj" and moves[2].frame==240 and moves[2].common)
assert(moves[3].field=="ja" and moves[3].frame==300 and moves[3].common)
assert(moves[4].frame==236 and not moves[4].common)
assert(#control.describe_moves({frames={}})==0)
local function fighter(mp, hp)
    return {record={frames={[235]={mp=1040}}}, frame=0, mp=mp, hp=hp,
        human=true, hp_spent=0, mp_spent=0}
end
local match = {running=true, frame_number=100}
local v = fighter(39, 100)
control.enter_frame(match, v, 235, true)
assert(v.frame==0 and v.mp==39 and v.low_mp_until==124)
v = fighter(40,100)
control.enter_frame(match,v,235,true)
assert(v.frame==235 and v.mp==0 and v.low_mp_until==nil)
v = fighter(39,100)
control.enter_frame(match,v,235)
assert(v.low_mp_until==nil, "normal inputs must not pulse")
v = fighter(39,10)
control.enter_frame(match,v,235,true)
assert(v.low_mp_until==nil, "do not attribute HP failure solely to MP")
v = fighter(39,100)
v.human=false
control.enter_frame(match,v,235,true)
assert(v.low_mp_until==nil, "CPU actions must not pulse")
print("pause move discovery and low MP feedback fixture passed")
