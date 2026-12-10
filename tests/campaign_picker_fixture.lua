-- Run from repo root with LuaJIT. Fake catalog, real shared selection logic.
package.path="OpenLF2-1.2.0/scripts/?.lua;"..package.path
local roster={}
for i=1,395 do roster[i]={id=i,name=string.format("Fighter%03d",396-i),portrait="pe/rface"} end
package.preload["base/game/catalog"]=function() return {
 load=function()return roster end,backgrounds=function()return {} end,selectable=function()return true end} end
package.preload["base/game/background"]=function()return {} end
package.preload["base/ui/font"]=function()return {gdi_width=function(s)return #s*8 end} end
package.preload["base/i18n/i18n"]=function()return {} end
package.preload["base/game/sounds"]=function()return {direct=function()end,flush=function()return {} end} end
package.preload["base/ui/controls"]=function()return {menu_label=function(_,a)return ({attack="A",jump="B",defend="X"})[a] end} end
package.preload["base/game/music"]=function()return {} end
engine={random=function()return 0 end}
local picker=require("base/ui/character_select")
local ctx={}
local function press(s,p1,p2)
 return picker.update_campaign(s,{[0]=p1 or "",[1]=p2 or ""},ctx)
end
local s=picker.create_campaign(1)
assert(#s.browser.entries==396 and s.browser.position==2)
assert(s.browser.entries[2]==395)
press(s,"c");assert(not s.campaign_ids) -- held entry cannot choose
press(s,"");press(s,"f");assert(s.browser.position==42)
press(s,"");press(s,"d");assert(s.browser.position==46)
press(s,"");local ids=press(s,"c");assert(#ids==1 and ids[1]==351)
local two=picker.create_campaign(2)
press(two,"");press(two,"c");assert(two.browser.owner==1)
press(two,"c","");assert(not two.campaign_ids)
press(two,"","");press(two,"","r")
press(two,"","");local duo=press(two,"","c")
assert(#duo==2 and duo[1]==395 and duo[2]==394)
local cancel=picker.create_campaign(2)
press(cancel,"");press(cancel,"c");press(cancel,"")
press(cancel,"b");assert(cancel.browser.owner==0)
press(cancel,"");local _,back=press(cancel,"b");assert(back)
print("campaign picker fixture passed")
