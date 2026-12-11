-- Run at repo root with LuaJIT; verify combat HUD independent of host assets.
package.path="OpenLF2-1.2.0/scripts/?.lua;"..package.path
local constants=require("base/game/constants")
package.preload["base/game/control"]=function()return {describe_moves=function(record)
 return {{name="First",common=true,direction="UP",finish="attack",mp_cost=25},
 {name="Second",common=true,direction="DOWN",finish="jump",mp_cost=50},
 {name="Situational",common=false,direction="L/R",finish="attack"}}
end}end
package.preload["base/game/object_data"]=function()return {}end
package.preload["base/game/catalog"]=function()return {load=function()return {}end}end
local settings={sets={}}
for i=1,4 do settings.sets[i]={device=i,buttons={2,0,1}} end
package.preload["base/ui/controls"]=function()return {current=function()return settings end}end
local labels={}
package.preload["base/ui/font"]=function()return {gdi_width=function(s)return #s*8 end,
 gdi=function(_,s,x,y)assert(x>=0 and y>=514 and y<550);labels[#labels+1]=s end}end
local overlay=require("base/ui/pause_moves")
local function fighter(name,human)
 return {human=human,hp=100,mp=20,record={id=1,kind=constants.record_kinds.character,data={name=name}}}
end
local screen={match={items={[0]=fighter("One",true),[1]=fighter("Two",true),[2]=fighter("CPU",false)},round_counter=0}}
local background_alpha
local ctx={fill=function(x,y,w,h,r,g,b,a)
 assert(x>=0 and y>=514 and x+w<=794 and y+h<=550)
 if x==0 and y==514 and w==794 and h==36 then background_alpha=a end
end}
overlay.live_update(screen)
local state=screen.live_move_state
assert(#state.order==2 and #state.players[0].moves==2)
assert(overlay.live_draw(screen,ctx))
assert(labels[1]=="P1 First")
assert(background_alpha==112)
for i=1,299 do overlay.live_update(screen) end
assert(state.players[0].selected==1)
screen.match.paused=true
for i=1,50 do overlay.live_update(screen) end
assert(state.players[0].ticks==299 and not overlay.live_draw(screen,ctx))
screen.match.paused=false
overlay.live_update(screen)
assert(state.players[0].selected==2 and state.players[1].selected==2)
screen.story_scene={}
assert(not overlay.live_draw(screen,ctx))
screen.story_scene=nil
screen.match.items[0]=fighter("Transformed",true)
overlay.live_update(screen)
assert(state.players[0].selected==1 and state.players[1].selected==2)
screen.match.items[2]=fighter("Three",true)
screen.match.items[3]=fighter("Four",true)
overlay.live_update(screen)
assert(#state.order==4 and overlay.live_draw(screen,ctx))
settings.sets[1].device=constants.input_devices.keyboard
overlay.live_update(screen)
assert(#state.order==3 and not state.players[0])
settings.sets[1].device=constants.input_devices.controller_one
overlay.live_update(screen)
assert(#state.order==4 and state.players[0])
screen.match.replay=true
overlay.live_update(screen)
assert(not overlay.live_draw(screen,ctx))
print("live combo strip fixture passed")
