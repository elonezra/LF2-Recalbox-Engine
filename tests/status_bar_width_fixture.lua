-- Status bar width regression. Load real screen with dependency stubs.
package.path="OpenLF2-1.2.0/scripts/?.lua;"..package.path
for _,name in ipairs({"game/match","game/background","game/object_data","ui/font","i18n/i18n",
 "game/sounds","game/rumble","ui/controls","game/options","ui/pause_moves","ui/pause_menu",
 "ui/campaign_scene_view","game/speed"}) do
 package.preload["base/"..name]=function()return {}end
end
local screen=require("base/ui/match_screen")
for _,pair in ipairs({{-100,0},{0,0},{1,0},{250,62},{499,123},{500,124},
 {501,124},{1000,124},{1e12,124},{math.huge,124},{0/0,0}}) do
 assert(screen.status_bar_width(pair[1])==pair[2],tostring(pair[1]))
end
assert(screen.status_bar_width(nil)==0)
print("status bar width fixture passed")
