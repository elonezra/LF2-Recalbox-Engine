-- Shared browser regression, synthetic 395-fighter catalog.
package.path="OpenLF2-1.2.0/scripts/?.lua;"..package.path
local roster={}
for i=1,395 do roster[i]={id=i,name=string.format("Fighter%03d",396-i),portrait="pe/rface"} end
package.preload["base/game/catalog"]=function() return {
 load=function()return roster end,backgrounds=function()return {} end,selectable=function()return true end} end
package.preload["base/game/background"]=function()return {} end
package.preload["base/ui/font"]=function()return {gdi_width=function(s)return #s*8 end} end
package.preload["base/i18n/i18n"]=function()return {active=function()return false end} end
package.preload["base/game/sounds"]=function()return {direct=function()end,flush=function()return {} end} end
package.preload["base/ui/controls"]=function()return {
 name=function(i)return "P"..(i+1) end,
 menu_label=function(_,a)return ({attack="A",jump="B",defend="X"})[a] end} end
package.preload["base/game/music"]=function()return {} end
engine={random=function()return 0 end}
local picker=require("base/ui/character_select")
local constants=require("base/game/constants")
local ctx={action=function()error("unexpected route")end}
local function input(p1,p2,p3,p4)
 return {[0]=p1 or "",[1]=p2 or "",[2]=p3 or "",[3]=p4 or "",[4]="",[5]="",[6]="",[7]=""}
end
local function press(s,p1,p2)
 return picker.update_campaign(s,input(p1,p2),ctx)
end
local s=picker.create_campaign(1)
assert(#s.browsers[0].entries==396 and s.browsers[0].position==2)
press(s,"c");assert(not s.campaign_ids)
press(s,"");press(s,"f");assert(s.browsers[0].position==42)
press(s,"");press(s,"d");assert(s.browsers[0].position==46)
press(s,"");local ids=press(s,"c");assert(#ids==1 and ids[1]==351)
local two=picker.create_campaign(2)
assert(two.browsers[0] and two.browsers[1])
press(two,"","");press(two,"f","r")
assert(two.browsers[0].position==22 and two.browsers[1].position==3)
press(two,"","");press(two,"c","d")
assert(two.browsers[0].ready and two.browsers[1].position==5 and not two.campaign_ids)
press(two,"","");press(two,"b","f")
assert(not two.browsers[0].ready and two.browsers[1].position==25)
press(two,"","");local duo=press(two,"c","c")
assert(#duo==2 and duo[1]==375 and duo[2]==372)
local cancel=picker.create_campaign(2)
press(cancel,"","");local _,back=press(cancel,"","b");assert(back)
local regular=picker.create({mode="versus"})
local function ordinary(p1,p2,p3,p4)picker.update(regular,input(p1,p2,p3,p4),ctx)end
ordinary();ordinary("c","c");ordinary();ordinary("f","")
assert(regular.browsers[0] and regular.browsers[1]) -- only P1 presses X; both already joined
ordinary();ordinary("r","f")
assert(regular.browsers[0].position==2 and regular.browsers[1].position==21)
ordinary();ordinary("c","r")
assert(regular.browsers[0].ready and regular.browsers[1].position==22)
ordinary();ordinary("","c")
assert(not regular.browsers and regular.slots[0].fighter==395 and regular.slots[1].fighter==375)
ordinary();ordinary("f")
assert(regular.browsers[0] and regular.browsers[1])
ordinary();ordinary("b","")
assert(not regular.browsers[0] and regular.browsers[1])
ordinary();assert(not regular.browsers[0]) -- opt-out must not immediately reopen
ordinary("f","");assert(regular.browsers[0] and regular.browsers[1])
ordinary();ordinary("b","c");assert(not regular.browsers)
local late=picker.create({mode="versus"})
local function join(p1,p2)picker.update(late,input(p1,p2),ctx)end
join();join("c","");join();join("f","");join();join("","f")
assert(late.browsers[0] and late.browsers[1]) -- unjoined P2 can use X directly
join();join("r","d")
assert(late.browsers[0].position==2 and late.browsers[1].position==3)
assert(picker.describe(late):find("browsers=P1:2:select,P2:3:select",1,true))
-- First press moves immediately, then after 12 ticks, every 3 ticks.
-- Test each direction with a fresh browser to avoid page/layout dependencies.
for _,case in ipairs({{"r",1},{"l",-1},{"u",-4},{"d",4}}) do
    local repeat_state=picker.create_campaign(1)
    press(repeat_state,"")
    local b=repeat_state.browsers[0]
    b.position=100
    press(repeat_state,case[1]);assert(b.position==100+case[2])
    for _=1,11 do press(repeat_state,case[1]) end
    assert(b.position==100+case[2])
    press(repeat_state,case[1]);assert(b.position==100+2*case[2])
    for _=1,3 do press(repeat_state,case[1]) end
    assert(b.position==100+3*case[2])
    press(repeat_state,"");press(repeat_state,case[1])
    assert(b.position==100+4*case[2])
end
local concurrent=picker.create_campaign(2)
press(concurrent,"","")
for _=1,16 do press(concurrent,"d","r") end
assert(concurrent.browsers[0].position==8 and concurrent.browsers[1].position==5)
press(concurrent,"d","f")
local page=concurrent.browsers[1].position
for _=1,20 do press(concurrent,"d","f") end
assert(concurrent.browsers[1].position==page)
assert(concurrent.browsers[0].position~=8)
press(concurrent,"d","c")
assert(concurrent.browsers[1].ready)
for _=1,20 do press(concurrent,"d","c") end
assert(concurrent.browsers[1].ready and concurrent.browsers[1].position==page)
for n=3,4 do
    local party=picker.create_campaign(n)
    for i=0,n-1 do assert(party.browsers[i]) end
    picker.update_campaign(party,input(),ctx)
    local result=picker.update_campaign(party,input("c","c","c",n==4 and "c" or ""),ctx)
    assert(result and #result==n)
end
print("shared multiplayer picker fixture passed")
