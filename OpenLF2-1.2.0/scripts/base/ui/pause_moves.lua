-- SPDX-License-Identifier: MIT
-- Controller-first, read-only pause overlay. No new game assets or native build required.
local constants = require("base/game/constants")
local control = require("base/game/control")
local object_data = require("base/game/object_data")
local catalog = require("base/game/catalog")
local controls = require("base/ui/controls")
local font = require("base/ui/font")
local overlay = {}
local colors = {{60, 172, 255}, {255, 177, 70}, {96, 218, 145}, {196, 145, 255}}
local labels = {[0]="A", [1]="B", [2]="X", [3]="Y", [4]="LB", [5]="RB",
    [6]="VIEW", [7]="MENU", [8]="LS", [9]="RS"}
local key_slots = {attack=5, jump=6, defend=7}

local function pressed(keys, key)
    return keys:find(key, 1, true) ~= nil
end

local function fighter_name(record)
    if type(record.data.name) == "string" and record.data.name ~= "" then return record.data.name end
    for _, fighter in ipairs(catalog.load()) do
        if fighter.id == record.id then return fighter.name end
    end
    return "Fighter " .. record.id
end

local function button(slot, action)
    local settings = controls.current()
    local set = settings and settings.sets[slot + 1]
    local index = key_slots[action]
    if not set then return ({attack="ATT", jump="JUMP", defend="DEF"})[action] end
    if set.device == constants.input_devices.keyboard then
        local label = controls.key_label(set.keys[index])
        return label
    end
    local id = set.buttons[index - 4]
    return labels[id] or ("BTN" .. tostring((id or 0) + 1))
end

local function fit(value, width)
    local s = tostring(value or ""):gsub("[^ -~]", "?")
    if #s > 100 then s = s:sub(1, 100) end
    if font.gdi_width(s) <= width then return s end
    while #s > 0 and font.gdi_width(s .. "...") > width do s = s:sub(1, -2) end
    return s .. "..."
end

local function text(ctx, value, x, y, width, color)
    font.gdi(ctx, fit(value, width), x, y, color or 0xffffff)
end

local function rect(ctx, x, y, w, h, c, alpha)
    ctx.fill(x, y, w, h, c[1], c[2], c[3], alpha)
end

local function panel(ctx, x, y, w, h, accent)
    rect(ctx, x, y, w, h, {7, 17, 40}, 235)
    rect(ctx, x, y, w, 2, accent)
    rect(ctx, x, y+h-2, w, 2, accent)
    rect(ctx, x, y, 2, h, accent)
    rect(ctx, x+w-2, y, 2, h, accent)
end

local function bar(ctx, x, y, w, amount, max, c)
    rect(ctx, x, y, w, 7, {31, 45, 72})
    local filled = math.floor(w * math.max(0, math.min(1, amount / math.max(1, max))))
    if filled > 0 then rect(ctx, x, y, filled, 7, c) end
end

local function available(state, resource)
    local cached = state.resources[resource]
    if cached ~= nil then return cached end
    -- A mod can declare a missing alternate sprite; don't send it to the renderer.
    local ok, data = pcall(engine.read_resource, resource)
    local valid = ok and type(data) == "string" and #data >= 26 and
        (data:sub(1, 2) == "BM" or data:sub(2, 4) == "PNG")
    state.resources[resource] = valid
    return valid
end

local function preview(ctx, state, record, frame, x, y, w, h)
    local resource, source = object_data.picture(record.data, frame, 0)
    if not resource or not source or not available(state, resource) then return false end
    -- The host supports clipping, not arbitrary vertical sprite scaling. Keep original pixels.
    ctx.clip(x, y, w, h)
    ctx.sprite(resource, source, x + math.floor((w-source[3])/2),
        y + math.floor((h-source[4])/2), true)
    ctx.clip()
    return true
end

local function combo(ctx, slot, move, x, y, limit)
    local tokens
    if move.basic == "run" then tokens = {"L/R", "L/R"}
    elseif move.basic == "dash" then tokens = {"L/R", "L/R", button(slot, "attack")}
    elseif move.basic == "air" then tokens = {button(slot, "jump"), button(slot, "attack")}
    elseif move.basic == "guard" then tokens = {button(slot, "defend")}
    else
        tokens = {button(slot, "defend"), move.direction == "jump" and button(slot, "jump") or move.direction,
            button(slot, move.finish)}
    end
    for index, token in ipairs(tokens) do
        local label = fit(token, 38)
        local w = math.max(20, font.gdi_width(label) + 8)
        if x + w > limit then break end
        local color = ({A={37, 112, 68}, B={141, 48, 55}, X={35, 79, 155}, Y={140, 111, 28}})[label] or {39, 62, 98}
        rect(ctx, x, y, w, 18, color)
        font.gdi(ctx, label, x + 4, y+1, 0xffffff)
        x = x + w + 3
        if index < #tokens and x + 10 < limit then
            font.gdi(ctx, ">", x, y+1, 0xb6c9e8)
            x = x + 11
        end
    end
end

local function new_player(value, keys)
    local moves = control.describe_moves(value.record)
    local declared = #moves
    -- Standard engine controls are separate from DAT-declared special transitions.
    moves[#moves+1] = {name="Run", basic="run"}
    moves[#moves+1] = {name="Run attack", basic="dash"}
    moves[#moves+1] = {name="Jump attack", basic="air"}
    moves[#moves+1] = {name="Defend", basic="guard"}
    return {record=value.record, name=fighter_name(value.record), moves=moves,
        declared=declared, selected=1, keys=keys}
end

function overlay.update(screen, held)
    local current = screen.match
    if not current.paused or current.replay or current.random_game or held.network then
        screen.pause_move_state = nil
        return
    end
    local state = screen.pause_move_state
    if not state then
        state = {players={}, resources={}}
        screen.pause_move_state = state
    end
    state.order = {}
    for slot = 0, 3 do
        local value = current.items[slot]
        if value and value.human and value.record.kind == constants.record_kinds.character then
            local keys = held[slot] or ""
            local player = state.players[slot]
            if not player or player.record ~= value.record then
                player = new_player(value, keys)
                state.players[slot] = player
            end
            if pressed(keys, "d") and not pressed(player.keys, "d") then
                player.selected = player.selected % #player.moves + 1
            elseif pressed(keys, "u") and not pressed(player.keys, "u") then
                player.selected = (player.selected - 2) % #player.moves + 1
            end
            player.keys = keys
            state.order[#state.order+1] = slot
        else state.players[slot] = nil end
    end
end

local function draw_player(ctx, state, slot, value, x, y, w, h)
    local player = state.players[slot]
    local accent = colors[slot+1]
    panel(ctx, x, y, w, h, accent)
    local compact = h < 180
    local rows = compact and 2 or 6
    local top = y + (compact and 45 or 63)
    local row_height = compact and 27 or 28
    local first = math.floor((player.selected-1)/rows)*rows+1
    local right = x+w-8
    text(ctx, "PLAYER " .. (slot+1) .. " | " .. player.name, x+9, y+6, w-130)
    text(ctx, "HP", right-108, y+6, 24, 0xe0eaff)
    bar(ctx, right-79, y+9, 76, value.hp, value.max_hp, {215, 53, 65})
    text(ctx, "MP", right-108, y+23, 24, 0xe0eaff)
    bar(ctx, right-79, y+26, 76, value.mp, constants.points.full, {43, 115, 242})
    text(ctx, "MP " .. math.floor(value.mp) .. "/" .. constants.points.full ..
        " | " .. player.declared .. " moves", x+9, y+24, w-130, 0xb6c9e8)
    local art_w = compact and 68 or (w > 500 and 190 or 82)
    local list_right = right - art_w - 5
    local cost_w = 61
    local combo_w = math.min(142, math.floor((list_right-x-cost_w)*0.58))
    for row = 0, rows-1 do
        local index = first+row
        local move = player.moves[index]
        if not move then break end
        local ry = top+row*row_height
        rect(ctx, x+7, ry, list_right-x-7, row_height-3,
            index == player.selected and {37, 63, 101} or {18, 32, 59})
        if index == player.selected then rect(ctx, x+7, ry, 2, row_height-3, accent) end
        combo(ctx, slot, move, x+12, ry+3, x+12+combo_w)
        local name = move.name:gsub("_", " ")
        if not move.basic and not move.common then name = "*" .. name end
        text(ctx, name, x+14+combo_w, ry+4,
            list_right-x-20-combo_w-cost_w, 0xe8efff)
        local cost = move.mp_cost
        local cost_label = cost ~= nil and ("MP " .. tostring(cost)) or "MP --"
        local cost_color = cost == nil and 0x9badc7 or
            (value.mp < cost and 0xff7777 or 0x8bc8ff)
        text(ctx, cost_label, list_right-cost_w, ry+4, cost_w-3, cost_color)
    end
    local selected = player.moves[player.selected]
    local art_x = list_right + 5
    local art_h = math.max(20, h-(top-y)-27)
    rect(ctx, art_x, top, art_w, art_h, {12, 25, 49})
    if not preview(ctx, state, value.record, selected.frame or value.frame, art_x+2, top+2, art_w-4, art_h-4) then
        text(ctx, "No preview", art_x+3, top+5, art_w-6, 0xa5b8d7)
    end
    if not compact then
        text(ctx, "Entry MP | red: low MP | * situational", x+9, y+43, w-18, 0xadc5eb)
    end
    local note = string.format("UP/DOWN: %d/%d", player.selected, #player.moves)
    if selected.frame then
        note = note .. " | Frame " .. selected.frame
        if selected.hp_cost and selected.hp_cost ~= 0 then
            note = note .. " | HP " .. selected.hp_cost
        end
    end
    text(ctx, note, x+9, y+h-19, w-18, 0xb6c9e8)
end

function overlay.draw(screen, ctx)
    local state = screen.pause_move_state
    if not state or #state.order == 0 then return end
    local count = #state.order
    local w = count == 1 and 778 or 386
    local h = count <= 2 and 270 or 132
    for index, slot in ipairs(state.order) do
        local x = 8 + ((index-1)%2)*392
        local y = 5 + math.floor((index-1)/2)*137
        local value = screen.match.items[slot]
        if value and value.record == state.players[slot].record then
            draw_player(ctx, state, slot, value, x, y, w, h)
        end
    end
end

-- Compact read-only combat hints, reusing the pause overlay's real move parser
-- and button renderer. Keep the cache independent of pause browsing.
local live_interval=10*30
local function controller_human(value,slot)
    local settings=controls.current()
    local set=settings and settings.sets[slot+1]
    return value and value.human and value.record.kind==constants.record_kinds.character
        and set and set.device>=constants.input_devices.controller_one
        and set.device<=constants.input_devices.controller_four
end
function overlay.live_update(screen)
    local current=screen.match
    if current.replay or current.random_game then
        screen.live_move_state=nil
        return
    end
    if current.paused or current.round_counter>=100 then return end
    local state=screen.live_move_state
    if not state then
        state={players={},order={}}
        screen.live_move_state=state
    end
    state.order={}
    for slot=0,3 do
        local value=current.items[slot]
        if controller_human(value,slot) then
            local player=state.players[slot]
            if not player or player.record~=value.record then
                local all=new_player(value,"")
                local hints={}
                -- Prioritize executable ordinary-state special transitions.
                for _,move in ipairs(all.moves) do
                    if not move.basic and move.common then hints[#hints+1]=move end
                end
                if #hints==0 then
                    for _,move in ipairs(all.moves) do
                        if move.basic then hints[#hints+1]=move end
                    end
                end
                player={record=value.record,moves=hints,selected=1,ticks=0}
                state.players[slot]=player
            elseif value.hp>0 then
                player.ticks=player.ticks+1
                if #player.moves>0 and player.ticks>=live_interval then
                    player.ticks=0
                    player.selected=player.selected%#player.moves+1
                end
            end
            state.order[#state.order+1]=slot
        else state.players[slot]=nil end
    end
end

function overlay.live_draw(screen,ctx)
    local current,state=screen.match,screen.live_move_state
    if current.paused or current.replay or current.random_game or current.round_counter>=100
        or screen.story_scene or not state or #state.order==0 then return false end
    local count=#state.order
    local height=36
    local y=constants.screen.height-height
    local width=constants.screen.width
    rect(ctx,0,y,width,height,{7,17,35},112)
    for i,slot in ipairs(state.order) do
        local player=state.players[slot]
        local value=current.items[slot]
        local x=math.floor((i-1)*width/count)
        local right=math.floor(i*width/count)
        local w=right-x
        local accent=colors[slot+1]
        rect(ctx,x,y,w,2,accent,145)
        if i>1 then rect(ctx,x,y,1,height,{62,78,102},105) end
        local move=player.moves[player.selected]
        if value and value.record==player.record and move then
            local cost=move.mp_cost
            local cost_label=cost~=nil and ("MP "..cost) or ""
            local cost_width=cost_label~="" and font.gdi_width(cost_label)+8 or 0
            local label="P"..(slot+1).." "..move.name:gsub("_"," ")
            text(ctx,label,x+5,y+1,w-10-cost_width,0xffffff)
            if cost_width>0 then
                text(ctx,cost_label,right-cost_width,y+1,cost_width,
                    value.mp<cost and 0xff7777 or 0x8bc8ff)
            end
            combo(ctx,slot,move,x+5,y+16,right-4)
            -- One thin countdown line, no extra labels or sprites over the arena.
            local remaining=math.floor((w-2)*(live_interval-player.ticks)/live_interval)
            if remaining>0 then rect(ctx,x+1,y+height-2,remaining,2,accent,150) end
        end
    end
    return true
end
return overlay
