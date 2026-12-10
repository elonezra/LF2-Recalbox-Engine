-- Direct revive logic fixture. No assets required.
package.path="OpenLF2-1.2.0/scripts/?.lua;"..package.path
local constants=require("base/game/constants")
for _,name in ipairs({"object_data","background","control","physics","animation","camera","combat","ai","objects","grab","weapons","frame_rules","sounds","stage","battle","catalog","recording","unlock"}) do
 package.preload["base/game/"..name]=function()return {}end
end
local match=require("base/game/match")
local fs=constants.frame_states
local frames={[0]={state=fs.standing},[230]={state=fs.lying}}
local record={kind=constants.record_kinds.character,frames=frames,frame=function(n)return frames[n] or {undefined=true}end}
local function fighter(hp,frame,x)
 return {human=true,record=record,hp=hp,dark_hp=hp,max_hp=500,mp=0,team=1,frame=frame,x_int=x,y_int=0,z_int=400,
 keys={},previous_keys={},sequences={},key_history={},hit_lag=0,hit_this_frame=false}
end
local a,b=fighter(500,0,100),fighter(0,230,130)
local state={stage_run={custom={},result=0,phase_done=0},round_counter=0,items={[0]=a,[1]=b},frame_number=0}
local function tick(keys,damage)
 local held={[0]=keys or ""}
 local filtered,intents=match.revive_prepare(state,held)
 if damage then a.hp=a.hp-damage end
 state.frame_number=state.frame_number+1
 match.revive_update(state,intents)
 return filtered
end
assert(tick("")[0]=="" and b.revive_hint)
for i=1,20 do assert(tick("c")[0]=="") end
assert(b.revive_progress==20 and b.hp==0)
tick("");assert(not b.revive_progress)
for i=1,10 do tick("c") end
tick("c",1);assert(not b.revive_progress)
for i=1,89 do tick("c") end
assert(b.hp==0 and b.revive_progress==89)
tick("c")
assert(b.hp==150 and b.mp==100 and b.frame==0 and b.blink==90)
-- Repeated revives in the same wave and chapter, no cooldown.
for repeat_index=1,3 do
 b.hp=0;b.frame=230
 assert(tick("c")[0]=="" and b.revive_progress==1)
 for i=2,89 do tick("c") end
 assert(b.hp==0 and b.revive_progress==89)
 tick("c")
 assert(b.hp==150 and b.mp==100 and b.frame==0)
end
b.hp=0;b.frame=230
tick("c");tick("cr");assert(not b.revive_progress)
local _,intents=match.revive_prepare(state,{[0]="c"})
a.x_int=a.x_int+1
match.revive_update(state,intents)
assert(not b.revive_progress)
a.x_int=500
assert(tick("c")[0]=="c" and not b.revive_hint)
a.x_int=100;b.team=2
assert(tick("c")[0]=="c")
b.team=1;tick("c");match.revive_cancel(state)
assert(not b.revive_progress)
state.stage_run.phase_done=1
assert(tick("c")[0]=="c")
print("direct co-op revive fixture passed")
