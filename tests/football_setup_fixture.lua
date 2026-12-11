-- Setup smoke: no actual game assets needed.
local C=require("base/game/constants")
local ids={30,31,33,32,5,7,8,51,34,6,1,37,50,52,68,39}
local fighters={}
for _,id in ipairs(ids) do fighters[#fighters+1]={id=id,name="fighter"..id} end
local entries={{id=150,kind=2,path="data/stone.dat"},{id=121,kind=4,path="data/baseball.dat"}}
package.loaded["base/game/catalog"]={load=function()return fighters end,
backgrounds=function()return {{path="bg/sys/bg.dat"}} end,
objects=function()return {list=entries,by_id={[150]=entries[1],[121]=entries[2]}} end}
package.loaded["base/ui/font"]={}
local S=require("base/ui/football_setup")
local s=S.create()
s.players=4;s.teams={1,2,1,2}
local o=S.match_options(s)
local counts={0,0};local humans=0
for _,slot in pairs(o.slots) do counts[slot.team]=counts[slot.team]+1;if slot.kind=="human" then humans=humans+1 end end
assert(counts[1]==5 and counts[2]==5 and humans==4)
assert(o.football.ball_id==150 and not o.record)
s.mode=2
o=S.match_options(s)
for i=0,3 do assert(o.slots[i].team==1) end
S.result(s,1,{3,0});assert(s.phase=="result")
print("football setup fixture passed")
