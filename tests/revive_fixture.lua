-- Pure revival mechanic fixture: tagged object, ownership, distance and limits.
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
  x_int=x,y_int=0,z_int=400,weapon=0,record={kind=constants.record_kinds.character,
  frame=function(n)return {state=n==230 and constants.frame_states.lying or constants.frame_states.standing}end}}
end
local a,b=fighter(0,1,true,100),fighter(500,1,true,400)
local state={revive_enabled=true,round_counter=0,frame_number=100,stage_run={id=0},stage_bound=800,
 stage={width=800,zboundary={300,500}},items={[0]=a,[1]=b}}
revive.update(state)
local entry=state.revival.pending[0];assert(entry and entry.bottle.revive_target==0)
revive.update(state);assert(state.revival.pending[0]==entry)
assert(not revive.use(state,entry.bottle,b))
b.x_int=130
local enemy=fighter(500,2,true,130)
assert(not revive.use(state,entry.bottle,enemy))
local cpu=fighter(500,1,false,130)
assert(not revive.use(state,entry.bottle,cpu))
b.held_item=entry.index;b.weapon=constants.record_kinds.drink
entry.bottle.weapon=-b.weapon;entry.bottle.holder=1
assert(revive.use(state,entry.bottle,b))
assert(a.hp==150 and a.dark_hp==150 and a.mp==100 and a.blink==90 and a.frame==0)
assert(b.weapon==0 and not state.items[entry.index])
assert(not revive.use(state,entry.bottle,b))
a.hp=0;a.frame=230
revive.update(state);assert(not state.revival.pending[0])
state.stage_run.id=1;revive.update(state);assert(state.revival.pending[0])
state.revive_enabled=false;state.revival=nil;revive.update(state);assert(not state.revival)
print("revival fixture passed")
