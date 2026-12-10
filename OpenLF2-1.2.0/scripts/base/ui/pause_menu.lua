-- SPDX-License-Identifier: MIT
-- Local pause menu. Left/right selects commands; each player keeps up/down for move lists.
local constants = require("base/game/constants")
local controls = require("base/ui/controls")
local font = require("base/ui/font")
local menu = {}
local function pressed(keys,key) return keys:find(key,1,true) ~= nil end
local entries = {"RESUME","MOVES","RESTART","BACK TO MENU"}
local function supported(screen,held)
    local m = screen.match
    if not m.paused or m.replay or m.random_game or held.network or not screen.start_options
       or screen.start_options.network or m.round_counter >= 101 then return false end
    return m.mode == constants.modes.versus or m.mode == constants.modes.stage
        or m.mode == constants.modes.battle
end
local function owner(screen)
    for slot=0,3 do
        local fighter = screen.match.items[slot]
        if fighter and fighter.human then return slot end
    end
end
function menu.update(screen,held)
    if not supported(screen,held) then screen.pause_menu_state=nil; return end
    local slot=owner(screen)
    if slot==nil then screen.pause_menu_state=nil; return end
    local keys=held[slot] or ""
    local state=screen.pause_menu_state
    if not state or state.owner~=slot then
        state={owner=slot,selection=1,keys=keys}
        screen.pause_menu_state=state
        return
    end
    local old=state.keys
    state.keys=keys
    local function fresh(key) return pressed(keys,key) and not pressed(old,key) end
    if pressed(held.functions or "","1") then return end
    if state.confirm then
        if fresh("b") or fresh("f") then state.confirm=nil
        elseif fresh("c") then
            return state.confirm=="restart" and "pause_restart" or "pause_leave"
        end
    elseif state.moves then
        if fresh("b") or fresh("f") then state.moves=false end
    elseif fresh("l") then state.selection=(state.selection-2)%#entries+1; state.problem=nil
    elseif fresh("r") then state.selection=state.selection%#entries+1; state.problem=nil
    elseif fresh("b") or fresh("f") then return "pause_resume"
    elseif fresh("c") then
        if state.selection==1 then return "pause_resume"
        elseif state.selection==2 then state.moves=true
        elseif state.selection==3 then state.confirm="restart"
        else state.confirm="leave" end
    end
end
function menu.draw(screen,ctx)
    local state=screen.pause_menu_state
    if not state then return end
    local confirm=controls.action_label(state.owner,"attack")
    local cancel=controls.action_label(state.owner,"jump") .. "/" .. controls.action_label(state.owner,"defend")
    ctx.fill(12,300,770,112,8,18,39,240)
    ctx.fill(12,300,770,2,80,152,222)
    font.draw(ctx,"PAUSE",397,309,nil,nil,"center")
    if state.confirm then
        local campaign=screen.match.stage_run and screen.match.stage_run.custom
        local label=state.confirm=="restart" and (campaign and "Restart this chapter?" or "Restart this fight?") or "Return to menu?"
        font.draw(ctx,label,397,341,nil,nil,"center")
        font.gdi(ctx,confirm..": Confirm     "..cancel..": Cancel",397,379,0xffffff,nil,"center")
    elseif state.moves then
        font.draw(ctx,"MOVE LIST",397,341,nil,nil,"center")
        font.gdi(ctx,"Each player: Up / Down to browse    "..cancel..": Back",397,379,0xffffff,nil,"center")
    else
        for i,label in ipairs(entries) do
            local x=22+(i-1)*188
            local selected=state.selection==i
            ctx.fill(x,335,184,32,selected and 40 or 17,selected and 86 or 36,selected and 140 or 66)
            if selected then ctx.fill(x,365,184,2,110,194,255) end
            font.draw(ctx,label,x+92,344,nil,nil,"center")
        end
        font.gdi(ctx,"P"..(state.owner+1).." Left/Right: menu    "..confirm..": Select    "..cancel..": Resume",
            397,379,0xffffff,nil,"center")
    end
    if state.problem then font.gdi(ctx,state.problem,397,426,0xff8080,nil,"center") end
end
return menu
