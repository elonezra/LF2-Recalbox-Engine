-- LuaJIT or Lua 5.1, from repository root.
package.path = "OpenLF2-1.2.0/scripts/?.lua;" .. package.path
package.preload["base/ui/font"] = function() return {} end
package.preload["base/ui/controls"] = function() return {} end
local menu = require("base/ui/pause_menu")
local constants = require("base/game/constants")
local screen = {match={paused=true,mode=constants.modes.versus,round_counter=0,
    items={[0]={human=true},[1]={human=true}}},start_options={}}
local function key(k,p2,functions)
    return menu.update(screen,{[0]=k or "",[1]=p2 or "",functions=functions or ""})
end
assert(key("c")==nil) -- opening press cannot trigger
assert(key("c")==nil)
key("")
key("r")
assert(screen.pause_menu_state.selection==2)
key("")
key("c")
assert(screen.pause_menu_state.moves)
key("")
key("f")
assert(not screen.pause_menu_state.moves)
key("")
key("r")
assert(screen.pause_menu_state.selection==3)
key("")
key("c")
assert(screen.pause_menu_state.confirm=="restart")
assert(key("c")==nil)
key("")
key("b")
assert(not screen.pause_menu_state.confirm)
key("")
key("c")
key("")
assert(key("c")=="pause_restart")
key("")
key("f")
key("")
key("r")
key("")
key("c")
key("")
assert(key("c")=="pause_leave")
key("")
key("f")
key("")
key("r")
key("")
assert(key("c")=="pause_resume")
screen.match.paused=false
key("")
assert(not screen.pause_menu_state)
screen.match.paused=true
key("")
assert(key("","c")==nil) -- P2 cannot control P1 menu
screen.start_options.network=true
key("")
assert(not screen.pause_menu_state)
print("pause menu fixture passed")
