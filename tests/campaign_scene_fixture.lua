-- Run with LuaJIT from repository root.
package.path="OpenLF2-1.2.0/scripts/?.lua;"..package.path
local scene=require("base/game/campaign_scene")
local spec={actors={{key="a",speaker={id=2,name="John"},x=0,z=500,facing="right"}},
    steps={{op="move",actor="a",x=100,z=1000,frames=4},
           {op="face",actor="a",facing="left"},{op="camera",x=400,frames=2},
           {op="say",actor="a",text="Hello"},{op="wait",frames=2}}}
assert(scene.validate(spec,function(a)return a.id==2 end))
local d={create=function(lines)return {lines=lines} end,update=function(s,c)return c end}
local s=scene.create(spec,1000,300,500,function()return {name="John"} end)
for i=1,4 do assert(not scene.update(s,false,d)) end
assert(s.actors.a.x==100 and s.actors.a.z==500 and not s.actors.a.walking)
scene.update(s,false,d);assert(s.actors.a.facing=="left")
scene.update(s,false,d);scene.update(s,false,d);assert(s.camera==206)
scene.update(s,false,d);assert(s.speech and s.index==4)
scene.update(s,true,d);assert(s.index==5)
assert(not scene.update(s,false,d))
assert(scene.update(s,false,d))
spec.steps[1].actor="missing";assert(not scene.validate(spec,function()return true end))
local duo={actors={{key="p2",speaker={role="player_2"},x=50,z=500,facing="right",coop_only=true}},
    steps={{op="move",actor="p2",x=100,z=500,frames=4},{op="say",actor="p2",text="Together!"}}}
assert(scene.validate(duo,function(a)return a.role=="player_2" end))
local solo=scene.create(duo,1000,300,500,function()return nil end)
assert(#solo.order==0 and not scene.update(solo,false,d))
assert(scene.update(solo,false,d))
local coop=scene.create(duo,1000,300,500,function()return {name="Partner"} end)
assert(#coop.order==1)
for i=1,4 do assert(not scene.update(coop,false,d)) end
assert(coop.actors.p2.x==100)
assert(scene.update(coop,true,d))
print("campaign scene fixture passed")
