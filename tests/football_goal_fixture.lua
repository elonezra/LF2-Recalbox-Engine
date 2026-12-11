-- Run with the same Lua package.path as the existing game fixtures.
local F=require("base/game/football")
local g={x=60,zmin=100,zmax=150,height=90}
assert(F.crossing({x=100,y=-20,z=125},{x=0,y=-30,z=125},g,1))
assert(not F.crossing({x=0,y=0,z=125},{x=100,y=0,z=125},g,1))
assert(not F.crossing({x=100,y=-120,z=125},{x=0,y=-120,z=125},g,1))
assert(not F.crossing({x=100,y=0,z=180},{x=0,y=0,z=180},g,1))
assert(F.crossing({x=0,y=0,z=100},{x=100,y=0,z=150},g,2))
assert(not F.crossing({x=60,y=0,z=125},{x=60,y=0,z=125},g,2))
print("football swept goal fixture passed")
