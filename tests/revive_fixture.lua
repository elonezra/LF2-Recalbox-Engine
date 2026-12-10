-- Contact pickup and stationary attack channel fixture.
package.path="OpenLF2-1.2.0/scripts/?.lua;"..package.path
local constants=require("base/game/constants")
package.preload["base/game/objects"]=function()return {
 create=function(state,id,owner,frame,team,x,y,z)
    for index=50,60 do if not state.items[index] then
        state.items[index]={weapon=0,hp=100,team=team,x_int=x,y_int=y,z_int=z}
        return index
    end end
    return -1
 end,
 remove=function(state,index)state.items[index]=nil end
}end
local revive=require("base/game/revive")
local function fighter(hp,team,human,x)
 return {human=human,team=team,hp=hp,max_hp=500,mp=0,frame=hp==0 and 230 or 0,
 x_int=x,y_int=0,z_int=400,weapon=1,record={kind=constants.record_kinds.character,
 frame=function(n)return {state=n==230 and constants.frame_states.lying or constants.frame_states.standing}end}}
end
local a,b=fighter(0,1,true,100),fighter(500,1,true,400)
local state={revive_enabled=true,round_counter=0,frame_number=100,stage_run={id=0},stage_bound=800,
 stage={width=800,zboundary={300,500}},items={[0]=a,[1]=b}}
local function tick(keys)
 local held={[1]=keys or ""}
 local filtered,blocked=revive.filter_input(state,held)
 revive.update(state,held,blocked)
 return filtered
end
tick()
local e=state.revival.pending[0]
assert(e.bottle and e.bottle.revive_target==0)
e.bottle.y_int=0
state.items[2]=fighter(500,1,false,145)
tick();assert(e.carrier==nil)
b.x_int=145
tick();assert(e.carrier==1 and not e.bottle and b.weapon==1)
b.x_int=300
assert(tick("c")[1]=="c" and e.progress==0)
b.x_int=130
for i=1,10 do assert(tick("c")[1]=="") end
assert(e.progress==10)
tick("");assert(e.progress==0)
for i=1,29 do tick("c") end
assert(a.hp==0 and e.progress==29)
tick("c")
assert(a.hp==150 and a.mp==100 and a.blink==90 and b.weapon==1)
assert(state.revival.used[0] and not state.revival.pending[0])
a.hp=0;a.frame=230;tick();assert(not state.revival.pending[0])
state.stage_run.id=1;tick()
e=state.revival.pending[0];e.bottle.y_int=0;b.x_int=145;tick();assert(e.carrier==1)
b.hp=490;tick("c");assert(e.carrier==nil and e.bottle and e.progress==0)
state.revive_enabled=false;state.revival=nil;tick();assert(not state.revival)
print("contact revival fixture passed")
