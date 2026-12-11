-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 OpenLF2 contributors

local constants = require("base/game/constants")
local option_rows = constants.match_option_rows
local slot_phases = constants.character_slot_phases
local menus = constants.character_menus
local catalog = require("base/game/catalog")
local background = require("base/game/background")
local font = require("base/ui/font")
local i18n = require("base/i18n/i18n")
local sounds = require("base/game/sounds")
local controls = require("base/ui/controls")
local music = require("base/game/music")
local selection = {}
local idle_countdown = 150
local computer_phase, computer_team_phase, computer_done = slot_phases.computer_fighter, slot_phases.computer_team, slot_phases.computer_ready

local function origin(slot)
    return (slot % 4) * 153, math.floor(slot / 4) * 212
end
local function pressed(keys, key) return keys:find(key, 1, true) ~= nil end
local function image(state, path, x, y) state.display[#state.display + 1] = {"image", path, x, y} end
local white, computer_red, option_blue = 0xffffff, 0xff9b9b, 0x9b9bff
local music_title, music_hint = 0x5a77d8, 0x223fa0
local count_greyed, count_box = 0x5068c0, 0x2f479f
-- Red and green step up by 30 every 6th of the counter, from (25, 70); blue stays full.
local function blink_color(state)
    local step = state.blink % 6
    return (step * 30 + 0x19) * 65536 + (step * 30 + 0x46) * 256 + 0xff
end
local function text(state, value, x, y, color, background, align)
    state.display[#state.display + 1] = {"text", value, x, y, color, background, align}
end
-- The name field below a slot. Translated text is centered in its black area; the original's bitmap text
-- starts at a fixed column, padded with spaces.
local function slot_text(state, value, col, row, color, y, offset)
    local x = i18n.active() and col + 207
    if x then text(state, i18n.tr(value):match("^%s*(.-)$"), x, y or row + 219, color, nil, "center")
    else text(state, value, col + (offset or 177), y or row + 219, color) end
end
local function sprite(state, path, rectangle, x, y, keyed)
    state.display[#state.display + 1] = {"sprite", path, rectangle, x, y, keyed}
end
local function fill(state, x, y, width, height, gray)
    state.display[#state.display + 1] = {"fill", x, y, width, height, gray}
end

function selection.create(options)
    local previous = options.previous or {}
    local mode = assert(constants.modes[options.mode], "unknown character menu mode")
    local slots = {}
    for slot = 0, 7 do
        -- Teams persist between visits except where the mode prescribes them.
        local team = previous.slots and previous.slots[slot].team or 0
        if mode == constants.modes.stage then team = constants.teams.player_one
        elseif mode == constants.modes.battle then team = math.floor(slot / 4) + 1 end
        slots[slot] = {phase = slot_phases.empty, fighter = 0, team = team, latched = true, ready = false}
    end
    -- Option values are globals in the original and keep their values between visits.
    local options = previous.options or {row = option_rows.reroll, background = constants.background_rows.random, random_background = true,
        difficulty = 0, music = 0, stage_level = 0}
    return {mode = mode, fighters = catalog.load(), backgrounds = catalog.backgrounds(),
        slots = slots, menu = menus.human_slots, last_menu = menus.human_slots, options = options,
        countdown = idle_countdown, computers = previous.computers or -100,
        order = {}, cursor = 0, previous_random = false, blink = 0, display = {}}
end

local function pick_fighter(state)
    local candidates = {}
    for index, fighter in ipairs(state.fighters) do
        if catalog.selectable(fighter) then
            local taken = false
            for slot = 0, 7 do
                if state.slots[slot].fighter == index then taken = true end
            end
            if not taken then candidates[#candidates + 1] = index end
        end
    end
    -- The original would read an uninitialized candidate here.
    assert(#candidates > 0, "no fighter left for a random pick")
    return candidates[engine.random(#candidates) + 1]
end
local function resolve_random(state)
    for index = 0, 7 do state.slots[index].was_random = state.slots[index].fighter == 0 end
    for index = 0, 7 do
        local slot = state.slots[index]
        if slot.was_random then slot.fighter = pick_fighter(state) end
    end
end

-- Fighter 0 is Random; others index the catalog in file order.
local function next_fighter(state, slot) slot.fighter = catalog.step(state.fighters, slot.fighter, 1) end
local function previous_fighter(state, slot) slot.fighter = catalog.step(state.fighters, slot.fighter, -1) end

local function draw_fighter(state, slot, col, row, color)
    local fighter = state.fighters[slot.fighter]
    image(state, fighter and fighter.portrait or "pe/rface", col + 147, row + 94)
    slot_text(state, fighter and fighter.name or " Random", col, row, color, row + 241)
end
local function draw_team(state, slot, col, row, color)
    if slot.team == constants.teams.independent then slot_text(state, "Independent", col, row, color, row + 263, 167)
    else slot_text(state, "Team " .. slot.team, col, row, color, row + 263, 187) end
end

-- The last slot to pick a team may not join the side every other ready slot is on.
local function avoided_team(state, current)
    local avoid = -1
    for index = 0, 7 do
        local other = state.slots[index]
        if index ~= current and other.phase % 10 == slot_phases.ready then
            if other.team == constants.teams.independent then avoid = -2
            elseif avoid == -1 then avoid = other.team
            elseif avoid >= 0 and other.team ~= avoid then avoid = -2 end
        end
    end
    return avoid
end
local function normalize_team(state, slot, avoid)
    while slot.team == avoid or (state.mode == constants.modes.battle
           and (slot.team == constants.teams.independent or slot.team >= constants.teams.player_three)) do
        slot.team = (slot.team + 1) % 5
    end
end
local function previous_team(state, slot, avoid)
    repeat
        slot.team = slot.team - 1
        if slot.team < 0 then slot.team = constants.teams.player_four end
    until slot.team ~= avoid and not (state.mode == constants.modes.battle
        and (slot.team == constants.teams.independent or slot.team > constants.teams.player_two))
end

-- A key press acts once per latch; returns whether the action should run now.
local function trigger(slot, allowed)
    local run = not slot.latched and allowed ~= false
    slot.latched = true
    return run
end

local function empty_slot(state, index, slot, keys, col, row, all_empty)
    if state.countdown == idle_countdown then
        image(state, state.blink % 5 < 3 and "pe/cma" or "pe/cma2", col + 147, row + 120)
    elseif state.countdown >= 0 then
        image(state, "pe/cm" .. (math.floor(state.countdown / 30) + 1), col + 181, row + 125)
    end
    if pressed(keys, "c") then
        if trigger(slot, state.last_menu == menus.human_slots) then
            slot.phase = slot_phases.choosing_fighter
            sounds.direct(state, "join")
        end
    elseif pressed(keys, "b") and all_empty then
        if trigger(slot) then
            state.leave = true
            sounds.direct(state, "cancel")
        end
    else
        slot.latched = false
    end
end

-- Shared alphabetic browser: ordinary character selection and Campaign use identical roster/navigation.
local function browser_count(state)
    local count=0
    for _ in pairs(state.browsers or {}) do count=count+1 end
    return count
end
local function open_browser(state,index)
    local slot=state.slots[index]
    local entries,sorted={0},{}
    for i,fighter in ipairs(state.fighters) do
        if catalog.selectable(fighter) then sorted[#sorted+1]=i end
    end
    table.sort(sorted,function(a,b)
        local an,bn=state.fighters[a].name:lower(),state.fighters[b].name:lower()
        if an==bn then return a<b end
        return an<bn
    end)
    local position=1
    for _,i in ipairs(sorted) do
        entries[#entries+1]=i
        if i==slot.fighter then position=#entries end
    end
    if state.campaign_count and slot.fighter==0 and #entries>1 then position=2 end
    state.browsers=state.browsers or {}
    state.browsers[index]={owner=index,entries=entries,position=position,latched=true,ready=false}
end

local function fighter_slot(state, index, slot, keys)
    if pressed(keys, "r") then
        if trigger(slot) then next_fighter(state, slot) end
    elseif pressed(keys, "l") then
        if trigger(slot) then previous_fighter(state, slot) end
    elseif pressed(keys, "u") or pressed(keys, "d") then
        if trigger(slot) then
            local step = pressed(keys, "u") and -1 or 1
            for _ = 1, 20 do slot.fighter = catalog.step(state.fighters, slot.fighter, step) end
        end
    elseif pressed(keys, "c") then
        if trigger(slot) then
            slot.phase = state.mode == constants.modes.stage and slot_phases.ready or slot_phases.choosing_team
            sounds.direct(state, "join")
        end
    elseif pressed(keys, "b") then
        if trigger(slot) then
            slot.phase = slot_phases.empty
            sounds.direct(state, "cancel")
        end
    elseif pressed(keys, "f") then
        if trigger(slot, browser_count(state)<4) then
            open_browser(state,index)
        end
    else
        slot.latched = false
    end
end

local function team_slot(state, index, slot, keys, col, row)
    local avoid = -1
    local ready = 0
    for other = 0, 7 do
        if state.slots[other].phase == slot_phases.ready then ready = ready + 1 end
    end
    if ready == 7 and (state.mode == constants.modes.versus or state.mode == constants.modes.battle) then
        avoid = avoided_team(state, index)
    end
    normalize_team(state, slot, avoid)
    draw_team(state, slot, col, row, blink_color(state))
    if state.mode == constants.modes.championship then
        -- Championship: Independent, with attack forced on; right/left still take priority.
        slot.team = constants.teams.independent
        slot.latched = false
        keys = keys .. "c"
    end
    if pressed(keys, "r") then
        if trigger(slot) then
            repeat
                repeat slot.team = (slot.team + 1) % 5 until slot.team ~= avoid
            until not (state.mode == constants.modes.battle
                and (slot.team == constants.teams.independent or slot.team > constants.teams.player_two))
        end
    elseif pressed(keys, "l") then
        if trigger(slot) then previous_team(state, slot, avoid) end
    elseif pressed(keys, "c") then
        if trigger(slot) then
            slot.phase = slot_phases.ready
            sounds.direct(state, "join")
        end
    elseif pressed(keys, "b") then
        if trigger(slot) then
            slot.phase = slot_phases.choosing_fighter
            sounds.direct(state, "cancel")
        end
    else
        slot.latched = false
    end
end

local function ready_slot(state, slot, keys)
    if state.menu ~= menus.human_slots then return false end
    if not pressed(keys, "b") then
        slot.latched = false
    elseif state.countdown == idle_countdown then
        if trigger(slot) then
            slot.phase = state.mode == constants.modes.stage and slot_phases.choosing_fighter or slot_phases.choosing_team
            sounds.direct(state, "cancel")
        end
    elseif trigger(slot) then
        return true
    end
    return false
end

local function slots_pass(state, held)
    local all_empty = false
    if state.menu == menus.human_slots then
        all_empty = true
        for index = 0, 7 do
            if state.slots[index].phase ~= slot_phases.empty then all_empty = false end
        end
    end
    local ready_count, idle_count, skip = 0, 0, false
    for index = 0, 7 do
        local slot = state.slots[index]
        local keys = held[index] or ""
        local col, row = origin(index)
        if slot.phase < slot_phases.choosing_fighter then
            -- "Join?" blinks while the join screen runs; afterwards the empty slot shows dashes.
            if state.menu == menus.human_slots then slot_text(state, "   Join?", col, row, blink_color(state))
            else slot_text(state, "     ----", col, row, white) end
        elseif slot.phase < computer_phase then slot_text(state, controls.name(index), col, row, white)
        else slot_text(state, "Computer", col, row, computer_red) end
        if slot.phase == slot_phases.empty and state.menu == menus.human_slots then empty_slot(state, index, slot, keys, col, row, all_empty) end
        if slot.phase == slot_phases.choosing_fighter then
            draw_fighter(state, slot, col, row, blink_color(state))
            fighter_slot(state, index, slot, keys)
        end
        if slot.phase == slot_phases.choosing_team then
            draw_fighter(state, slot, col, row, white)
            team_slot(state, index, slot, keys, col, row)
        end
        slot.ready = false
        if slot.phase == slot_phases.ready then
            draw_fighter(state, slot, col, row, white)
            draw_team(state, slot, col, row, white)
            if ready_slot(state, slot, keys) then skip = true end
            if slot.phase == slot_phases.ready then
                ready_count = ready_count + 1
                slot.ready = true
            end
        end
        if slot.phase == slot_phases.empty or slot.phase == slot_phases.ready then idle_count = idle_count + 1 end
    end
    local previous = state.countdown
    if ready_count < 1 or idle_count ~= 8 then
        state.countdown = idle_countdown
    else
        state.countdown = state.countdown - 1
        if skip then state.countdown = previous - 31 end
        if ready_count == 8 then state.countdown = 0 end
    end
end

local function computer_count_menu(state, previous_menu)
    image(state, "pe/cmc", 218, 215)
    local free, sides, teams = 0, 0, {}
    for index = 0, 7 do
        local slot = state.slots[index]
        if not slot.ready then free = free + 1
        elseif slot.team == constants.teams.independent or not teams[slot.team] then
            teams[slot.team] = true
            sides = sides + 1
        end
    end
    if free == 0 then state.menu = menus.options end
    local minimum = (sides < 2 and state.mode ~= constants.modes.stage) and 1 or 0
    if state.computers == -100 or state.computers < minimum or free < state.computers then
        state.computers = minimum
    end
    local accept = previous_menu == menus.computer_count
    for index = 0, 7 do
        local slot = state.slots[index]
        if slot.ready then
            local keys = state.held[index] or ""
            local auto = state.mode == constants.modes.championship or state.mode == constants.modes.team_championship
            if pressed(keys, "r") then
                if trigger(slot, accept) then
                    state.computers = state.computers + 1
                    if free < state.computers then state.computers = minimum end
                end
            elseif pressed(keys, "l") then
                if trigger(slot, accept) then
                    state.computers = state.computers - 1
                    if state.computers < minimum then state.computers = free end
                end
            elseif pressed(keys, "c") or auto then
                if auto then
                    slot.latched = false
                    state.computers = free
                end
                if trigger(slot, accept) then
                    if not auto then sounds.direct(state, "ok") end
                    state.menu = menus.computer_slots
                    state.order, state.cursor = {}, 0
                    if state.computers == 0 then
                        state.options.row = option_rows.reroll
                        resolve_random(state)
                        state.menu = menus.options
                    else
                        for other = 0, 7 do
                            if not state.slots[other].ready and #state.order < state.computers then
                                state.order[#state.order + 1] = other
                                state.slots[other].phase = computer_phase
                            end
                        end
                    end
                    break
                end
            else
                slot.latched = false
            end
        end
    end
    for number = 0, 7 do
        local x = 280 + number * 30
        -- Digits the choice cannot reach (below the minimum, or more than the free slots) are greyed.
        local unavailable = number < minimum or free < number
        text(state, tostring(number), x + 6, 286, unavailable and count_greyed or white, count_box)
        if state.computers == number then
            fill(state, x, 283, 21, 1, 255)
            fill(state, x, 283, 1, 21, 255)
            fill(state, x, 303, 21, 1, 255)
            fill(state, x + 20, 283, 1, 21, 255)
        end
    end
end

-- Menu 2: ready human slots choose each computer's fighter, then its team.
local function computer_keys(state, previous_menu)
    local actions = {}
    if state.menu ~= menus.computer_slots then return actions end
    local accept = previous_menu == menus.computer_slots
    for index = 0, 7 do
        local slot = state.slots[index]
        if slot.ready then
            local keys = state.held[index] or ""
            if pressed(keys, "u") then actions.random = trigger(slot, accept) or actions.random
            elseif pressed(keys, "d") then slot.latched = true
            elseif pressed(keys, "r") then actions.next = trigger(slot, accept) or actions.next
            elseif pressed(keys, "l") then actions.previous = trigger(slot, accept) or actions.previous
            elseif pressed(keys, "c") then actions.confirm = trigger(slot, accept) or actions.confirm
            elseif pressed(keys, "b") then actions.back = trigger(slot, accept) or actions.back
            else slot.latched = false end
        end
    end
    return actions
end

local function advance_computer(state)
    local current = state.slots[state.order[state.cursor + 1]]
    current.phase = computer_done
    state.previous_random = current.fighter == 0
    state.cursor = state.cursor + 1
    if state.cursor < state.computers then
        state.slots[state.order[state.cursor + 1]].phase = computer_phase
        return false
    end
    resolve_random(state)
    state.options.row = option_rows.reroll
    state.menu = menus.options
    return true
end

local function computer_menu(state, previous_menu)
    local actions = computer_keys(state, previous_menu)
    for position = 1, state.computers do
        local index = state.order[position]
        local slot = state.slots[index]
        local col, row = origin(index)
        if slot.phase > computer_phase then draw_fighter(state, slot, col, row, computer_red) end
        if slot.phase > computer_team_phase then draw_team(state, slot, col, row, computer_red) end
    end
    local index = state.order[state.cursor + 1]
    local slot = index and state.slots[index]
    if slot and slot.phase == computer_phase then
        local col, row = origin(index)
        draw_fighter(state, slot, col, row, blink_color(state))
        if actions.next then next_fighter(state, slot) end
        if actions.previous then previous_fighter(state, slot) end
        if actions.random then slot.fighter = 0 end
        if state.previous_random then
            slot.fighter = 0
            state.previous_random = false
        end
        if actions.confirm then
            actions.confirm = false
            sounds.direct(state, "join")
            slot.phase = computer_team_phase
            if state.mode == constants.modes.stage and advance_computer(state) then return end
        end
        if actions.back then
            actions.back = false
            sounds.direct(state, "cancel")
            if state.cursor == 0 then
                state.menu = menus.computer_count
                for other = 0, 7 do
                    if state.slots[other].phase == computer_phase then state.slots[other].phase = slot_phases.empty end
                end
            else
                state.cursor = state.cursor - 1
                local previous = state.slots[state.order[state.cursor + 1]]
                previous.phase = (state.mode == constants.modes.stage or state.mode == constants.modes.championship)
                    and computer_phase or computer_team_phase
            end
        end
    end
    index = state.order[state.cursor + 1]
    slot = index and state.slots[index]
    if slot and slot.phase == computer_team_phase then
        local col, row = origin(index)
        local avoid = -1
        if state.cursor == state.computers - 1 and (state.mode == constants.modes.versus or state.mode == constants.modes.battle) then
            avoid = avoided_team(state, index)
        end
        normalize_team(state, slot, avoid)
        draw_team(state, slot, col, row)
        if actions.next then
            slot.team = (slot.team + 1) % 5
            if slot.team == avoid then slot.team = (slot.team + 1) % 5 end
        end
        if actions.previous then previous_team(state, slot, avoid) end
        if state.mode == constants.modes.championship then
            slot.team = constants.teams.independent
            actions.confirm = true
        end
        if actions.confirm then
            sounds.direct(state, "join")
            if advance_computer(state) then return end
        end
        if actions.back then
            sounds.direct(state, "cancel")
            slot.phase = computer_phase
            state.previous_random = false
        end
    end
end

local options_sheet = "pe/menu_clip3"
local option_highlights = {
    [0] = {{407, 183, 126, 21}, 92, 16}, {{379, 206, 186, 21}, 64, 39}, {{355, 231, 235, 21}, 40, 64},
    {{330, 254, 279, 22}, 15, 87}, {{352, 278, 228, 22}, 37, 111}, {{416, 304, 111, 19}, 101, 137},
}
local difficulties = {[constants.difficulties.easy] = "Easy", [constants.difficulties.normal] = "Normal",
    [constants.difficulties.difficult] = "Difficult", [constants.difficulties.crazy] = "CRAZY!"}
local music_names = {[0] = "Random", "Main Theme", "Stage 1", "Stage 2", "Stage 3", "Stage 4",
    "Stage 5", "Boss", "Final Boss"}
local function background_name(state, row)
    if row == constants.background_rows.lee_on_road then return "Lee On Road" end
    if row == constants.background_rows.random then return "Random" end
    local entry = state.backgrounds[row + 1]
    return entry and background.load(entry.path).name or ""
end

local function music_option(state, left, right)
    local options = state.options
    local index = options.music
    local label
    if state.mode == constants.modes.stage then
        if left or right then index = index == -1 and 0 or -1 end
        label = index == -1 and "OFF" or "ON"
    else
        if right then index = index + 1 end
        if index > 8 then index = -1 end
        if left then index = index - 1 end
        if index < -1 then index = 8 end
        if index == 0 then options.track = engine.random(8) + 1
        elseif index > 0 then options.track = index
        else options.track = nil end
        music.selected = options.track and music.tracks[options.track] or nil
        label = index == -1 and "OFF" or music_names[index]
    end
    options.music = index
    if index == -1 then
        music.enabled = false
        music.stop()
    else
        music.enabled = true
    end
    text(state, i18n.tr("Music: %s", i18n.tr(label)), 603, 3, music_title)
    text(state, i18n.tr("(Press Left/Right to change)"), 603, 20, music_hint)
end

local function options_menu(state, previous_menu, context)
    local options = state.options
    sprite(state, options_sheet, {348, 0, 304, 156}, 3, 3, false)
    sprite(state, options_sheet, {348, 156, 304, 10}, 3, 159, true)
    local highlight = option_highlights[options.row]
    sprite(state, options_sheet, highlight[1], highlight[2], highlight[3], false)
    if options.random_background then options.background = constants.background_rows.random end
    if state.mode == constants.modes.stage then
        options.stage_level = options.stage_level - options.stage_level % 10
        sprite(state, options_sheet, {330, 363, 279, 22}, 15, 87, false)
        if options.row == option_rows.background then sprite(state, options_sheet, {330, 332, 279, 22}, 15, 87, false) end
        local level = math.floor(options.stage_level / 10)
        if level < 5 then text(state, tostring(level + 1), 194, 91, option_blue)
        else text(state, "Survival", 174, 91, option_blue) end
    else
        text(state, background_name(state, options.background), 174, 91, option_blue)
    end
    text(state, difficulties[options.difficulty] or "", 174, 115, option_blue)

    local keys = {}
    local accept = previous_menu == menus.options
    for index = 0, 7 do
        local slot = state.slots[index]
        if slot.ready then
            local held = state.held[index] or ""
            local key
            for _, candidate in ipairs({"u", "d", "r", "l", "c"}) do
                if pressed(held, candidate) then key = candidate; break end
            end
            if key then
                keys[key] = trigger(slot, accept) or keys[key]
            else
                -- Jump neither acts nor releases the latch here.
                slot.latched = pressed(held, "b")
            end
        end
    end
    if keys.u then
        options.row = options.row - 1
        if options.row < 0 then options.row = option_rows.exit end
    end
    if keys.d then options.row = (options.row + 1) % (option_rows.exit + 1) end
    music_option(state, keys.l, keys.r)
    if not keys.c then return end
    sounds.direct(state, "ok")
    if options.row == option_rows.start then
        if state.mode == constants.modes.versus then music.play_selected() end
        -- The flow reads selection.match_options(state) to build the match.
        context.action("start_match")
    elseif options.row == option_rows.difficulty then
        options.difficulty = options.difficulty - 1
        local unlocked = require("base/game/unlock").flags.characters
        if (options.difficulty < constants.difficulties.difficult and unlocked == 0)
           or options.difficulty < constants.difficulties.crazy then
            options.difficulty = constants.difficulties.easy
        end
    elseif options.row == option_rows.exit then
        context.action("title")
    elseif options.row == option_rows.reselect then
        for index = 0, 7 do
            local slot = state.slots[index]
            slot.phase = slot_phases.empty
            slot.latched = true
            if slot.was_random then slot.fighter = 0 end
        end
        state.countdown = idle_countdown
        state.menu = menus.human_slots
    elseif options.row == option_rows.background then
        if state.mode == constants.modes.stage then
            options.stage_level = (options.stage_level + 10) % 60
        else
            options.random_background = false
            if options.background == constants.background_rows.random then options.background = constants.background_rows.lee_on_road
            elseif options.background == constants.background_rows.lee_on_road then options.background = 0
            else
                options.background = options.background + 1
                if options.background == #state.backgrounds then
                    options.background = constants.background_rows.random
                    options.random_background = true
                end
            end
        end
    elseif options.row == option_rows.reroll then
        for index = 0, 7 do
            local slot = state.slots[index]
            if slot.was_random then slot.fighter = pick_fighter(state) end
        end
    end
end

function selection.reset_all(state)
    for index = 0, 7 do
        local slot = state.slots[index]
        slot.phase = slot_phases.empty
        slot.latched = true
        if slot.was_random then slot.fighter = 0 end
    end
    state.countdown = idle_countdown
    state.browsers = nil
    state.menu, state.last_menu = menus.human_slots, menus.human_slots
    state.display = {}
    return state
end

function selection.resume_options(state, outcome)
    if outcome and outcome.stage_level then state.options.stage_level = outcome.stage_level end
    for index = 0, 7 do state.slots[index].latched = true end
    state.menu, state.last_menu = menus.options, menus.options
    state.display = {}
    return state
end

-- Match setup for base/game/match: human slots are joined (1-10), computers 11 and up.
function selection.match_options(state)
    local slots = {}
    for index = 0, 7 do
        local slot = state.slots[index]
        if slot.phase >= slot_phases.choosing_fighter and slot.phase <= slot_phases.computer_fighter - 1 then
            slots[index] = {kind = "human", fighter = slot.fighter, team = slot.team}
        elseif slot.phase >= slot_phases.computer_fighter then
            slots[index] = {kind = "computer", fighter = slot.fighter, team = slot.team}
        end
    end
    return {mode = state.mode, difficulty = state.options.difficulty, background = state.options.background,
        stage_level = state.options.stage_level,
        fighters = state.fighters, backgrounds = state.backgrounds, slots = slots}
end

-- Independent browser cursors. A single player keeps the original full-size view.
local browser_columns, browser_rows = 4, 10
local browser_page_size = browser_columns * browser_rows
local function browser_name(state, index)
    local fighter = state.fighters[index]
    return fighter and fighter.name or "Random"
end
local function fit_name(value, width)
    local name = value
    while #name > 100 or font.gdi_width(name) > width do
        local shorter = name:gsub("[^\128-\191][\128-\191]*$", "")
        if shorter == name then return "..." end
        name = shorter
    end
    if name == value then return name end
    while #name > 0 and font.gdi_width(name .. "...") > width do
        local shorter = name:gsub("[^\128-\191][\128-\191]*$", "")
        if shorter == name then return "..." end
        name = shorter
    end
    return name .. "..."
end
local function browser_layout(count)
    if count<=1 then return 4,10
    elseif count==2 then return 2,10
    else return 2,4 end
end
-- Independent directional repeat at the game's 30 Hz menu tick.
-- Confirm, back and page remain edge-triggered, including during a held direction.
local browser_repeat_delay,browser_repeat_interval=12,3
local function update_browser(state,browser,held,columns,rows)
    local keys=held[browser.owner] or ""
    if browser.latched then
        if keys=="" then browser.latched=false end
        return
    end
    local previous=browser.previous_keys or ""
    browser.previous_keys=keys
    local function fresh(key)
        return pressed(keys,key) and not pressed(previous,key)
    end
    if browser.ready then
        browser.direction,browser.direction_ticks=nil,0
        if fresh("b") then browser.ready=false end
        return
    end
    local direction,delta
    if pressed(keys,"r") then direction,delta="r",1
    elseif pressed(keys,"l") then direction,delta="l",-1
    elseif pressed(keys,"u") then direction,delta="u",-columns
    elseif pressed(keys,"d") then direction,delta="d",columns end
    local move=false
    if direction then
        if browser.direction~=direction then
            browser.direction,browser.direction_ticks=direction,1
            move=true
        else
            browser.direction_ticks=browser.direction_ticks+1
            local ticks=browser.direction_ticks
            move=ticks>=browser_repeat_delay+1 and (ticks-browser_repeat_delay-1)%browser_repeat_interval==0
        end
    else
        browser.direction,browser.direction_ticks=nil,0
    end
    local count=#browser.entries
    local page_size=columns*rows
    if fresh("c") or fresh("b") then
        local selected=fresh("c")
        if selected then
            browser.ready=true
            sounds.direct(state,"join")
        else sounds.direct(state,"cancel") end
        return selected and "selected" or "cancel"
    elseif fresh("f") then
        local page=math.floor((browser.position-1)/page_size)
        local pages=math.ceil(count/page_size)
        local offset=(browser.position-1)%page_size
        browser.position=math.min(((page+1)%pages)*page_size+offset+1,count)
    elseif move then
        browser.position=(browser.position-1+delta)%count+1
    end
end
local function draw_single_browser(state,browser)
    local count = #browser.entries
    local page = math.floor((browser.position - 1) / browser_page_size)
    local first = page * browser_page_size + 1
    fill(state, 0, 0, constants.screen.width, constants.screen.height, 14)
    fill(state, 12, 12, 770, 68, 32)
    text(state, state.campaign_count and "CAMPAIGN | FIGHTER BROWSER" or "FIGHTER BROWSER", 24, 20, white)
    text(state, "Player " .. (browser.owner + 1) .. "  |  A-Z  |  " .. (count - 1) .. " fighters", 24, 44, option_blue)
    text(state, string.format("Page %d / %d", page + 1, math.ceil(count / browser_page_size)), 765, 44, white, nil, "right")
    for offset = 0, browser_page_size - 1 do
        local position = first + offset
        if position > count then break end
        local x = 16 + (offset % browser_columns) * 151
        local y = 90 + math.floor(offset / browser_columns) * 36
        local active = position == browser.position
        fill(state, x, y, 147, 32, active and 92 or 38)
        if active then fill(state, x, y, 3, 32, 255) end
        text(state, fit_name(browser_name(state, browser.entries[position]), 134), x + 7, y + 8, active and white or 0xd0d0d0)
    end
    fill(state, 626, 90, 156, 356, 28)
    local index = browser.entries[browser.position]
    local fighter = state.fighters[index]
    text(state, "PREVIEW", 704, 102, option_blue, nil, "center")
    image(state, fighter and fighter.portrait or "pe/rface", 644, 133)
    text(state, fit_name(browser_name(state, index), 140), 704, 270, white, nil, "center")
    text(state, fighter and ("ID " .. fighter.id) or "Random fighter", 704, 294, white, nil, "center")
    text(state, string.format("%d / %d", browser.position, count), 704, 322, option_blue, nil, "center")
    if state.campaign_count then
        text(state, "Team of "..state.campaign_count, 704, 382, option_blue, nil, "center")
        text(state, "Pick "..(browser.owner+1).." / "..state.campaign_count,704,404,white,nil,"center")
    else text(state, "Other players: X to join", 704, 404, 0xc0c0c0, nil, "center") end
    fill(state, 12, 462, 770, 74, 32)
    local slot = browser.owner
    text(state, "D-Pad: Navigate    " .. controls.menu_label(slot,"defend") .. ": Next page", 24, 474, white)
    text(state, controls.menu_label(slot,"attack") .. ": Use fighter    " ..
        controls.menu_label(slot,"jump") .. ": Cancel", 24, 502, white)
end

local player_colors={0x85c9ff,0xffc16d,0x96e6a7,0xe8adff}
local function draw_browser(state)
    local owners={}
    for index=0,7 do
        if state.browsers and state.browsers[index] then owners[#owners+1]=index end
    end
    if #owners==1 then draw_single_browser(state,state.browsers[owners[1]]); return end
    if #owners==0 then return end
    local columns,rows=browser_layout(#owners)
    local size=columns*rows
    local tall=#owners==2
    local panel_h=tall and 476 or 233
    fill(state,0,0,794,550,14)
    text(state,state.campaign_count and "CAMPAIGN | CHOOSE YOUR FIGHTERS" or "FIGHTER BROWSER | LOCAL PLAYERS",
        397,9,white,nil,"center")
    for i,owner in ipairs(owners) do
        local browser=state.browsers[owner]
        local x=10+((i-1)%2)*390
        local y=35+math.floor((i-1)/2)*(panel_h+5)
        local color=player_colors[(owner%4)+1]
        local page=math.floor((browser.position-1)/size)
        local first=page*size+1
        fill(state,x,y,384,panel_h,26)
        text(state,"P"..(owner+1)..(browser.ready and " | READY" or " | SELECT"),x+10,y+7,color)
        text(state,string.format("%d / %d",page+1,math.ceil(#browser.entries/size)),x+374,y+7,white,nil,"right")
        local row_h=tall and 29 or 23
        for offset=0,size-1 do
            local pos=first+offset
            if pos>#browser.entries then break end
            local cx=x+8+(offset%columns)*185
            local cy=y+34+math.floor(offset/columns)*row_h
            local active=pos==browser.position
            fill(state,cx,cy,180,row_h-3,active and 83 or 40)
            text(state,fit_name(browser_name(state,browser.entries[pos]),166),cx+7,cy+4,active and color or 0xd0d0d0)
        end
        local index=browser.entries[browser.position]
        local fighter=state.fighters[index]
        local py=y+34+rows*row_h+8
        local ph=tall and 126 or 70
        state.display[#state.display+1]={"clipped_image",fighter and fighter.portrait or "pe/rface",x+10,py,112,ph}
        text(state,fit_name(browser_name(state,index),239),x+133,py+7,white)
        text(state,browser.ready and ("READY | "..controls.menu_label(owner,"jump")..": change")
            or ("ID "..(fighter and fighter.id or "Random")),x+133,py+30,color)
        if tall then
            text(state,controls.menu_label(owner,"attack")..": select  "..controls.menu_label(owner,"defend")..": page",
                x+133,py+61,white)
            text(state,controls.menu_label(owner,"jump")..": back",x+133,py+85,white)
        end
    end
    text(state,"D-Pad: Navigate   A: Select   X: Next page   B: Back / Change",397,525,white,nil,"center")
end

-- All browsing players are independent, and confirmations are committed together.
-- Ordinary matches retain the original fighter/team confirmation after the browser.
local function update_browsers(state,held)
    local columns,rows=browser_layout(browser_count(state))
    for index=0,7 do
        local browser=state.browsers and state.browsers[index]
        if browser then
            local result=update_browser(state,browser,held,columns,rows)
            if result=="cancel" then
                if state.campaign_count then state.campaign_cancelled=true
                else
                    state.browsers[index]=nil
                    state.slots[index].latched=true
                    state.slots[index].browser_opt_out=true
                end
            end
        end
    end
    if state.campaign_cancelled then return end
    local count=browser_count(state)
    if count==0 then state.browsers=nil;return end
    for _,browser in pairs(state.browsers) do if not browser.ready then return end end
    -- Apply concrete choices before resolving any Random choice.
    for index=0,7 do
        local browser=state.browsers[index]
        if browser then state.slots[index].fighter=browser.entries[browser.position] end
    end
    if state.campaign_count then
        local ids={}
        for index=0,state.campaign_count-1 do
            local slot=state.slots[index]
            if slot.fighter==0 then slot.fighter=pick_fighter(state) end
            local fighter=state.fighters[slot.fighter]
            assert(fighter and catalog.selectable(fighter),"Invalid campaign fighter")
            ids[#ids+1]=fighter.id
        end
        state.campaign_ids=ids
    end
    for index=0,7 do state.slots[index].latched=true end
    state.browsers=nil
end

function selection.create_campaign(count)
    assert(type(count)=="number" and count==math.floor(count) and count>=1 and count<=4,"Invalid campaign player count")
    local state=selection.create({mode="stage"})
    state.campaign_count=count
    for index=0,count-1 do open_browser(state,index) end
    draw_browser(state)
    return state
end

function selection.update_campaign(state,held,context)
    update_browsers(state,held)
    state.display={}
    if state.browsers and not state.campaign_cancelled then draw_browser(state) end
    for _,sound in ipairs(sounds.flush(state)) do context.sound(sound.resource,sound.volume,sound.pan) end
    return state.campaign_ids,state.campaign_cancelled
end

-- Expand to every joined player who is still choosing a fighter. A single X
-- opens a shared selection session, rather than requiring a simultaneous chord.
local function include_joined_browsers(state)
    if not state.browsers or state.menu~=menus.human_slots then return end
    for index=0,7 do
        if browser_count(state)>=4 then break end
        local slot=state.slots[index]
        if not state.browsers[index] and slot.phase==slot_phases.choosing_fighter
            and not slot.browser_opt_out then
            open_browser(state,index)
        end
    end
end

-- A or X on an empty slot joins directly into the open browser.
local function join_browsers(state,held)
    for index=0,7 do
        if not state.browsers[index] then
            local slot=state.slots[index]
            local keys=held[index] or ""
            if keys=="" then slot.latched=false
            elseif slot.phase==slot_phases.empty and (pressed(keys,"c") or pressed(keys,"f")) then
                if trigger(slot,browser_count(state)<4) then
                    slot.phase=slot_phases.choosing_fighter
                    slot.browser_opt_out=nil
                    open_browser(state,index)
                    sounds.direct(state,"join")
                end
            elseif slot.phase==slot_phases.choosing_fighter and pressed(keys,"f") then
                if trigger(slot,browser_count(state)<4) then
                    slot.browser_opt_out=nil
                    open_browser(state,index)
                end
            end
        end
    end
    include_joined_browsers(state)
end

function selection.update(state, held, context)
    state.display = {}
    state.held = held
    state.leave = false
    state.blink = (state.blink + 1) % 30
    if state.browsers then
        join_browsers(state,held)
        update_browsers(state,held)
        if state.browsers then draw_browser(state)
        else
            fill(state, 0, 0, constants.screen.width, constants.screen.height, 0)
            image(state, "pe/charmenu", 40, 33)
        end
        for _, sound in ipairs(sounds.flush(state)) do context.sound(sound.resource, sound.volume, sound.pan) end
        return
    end
    local previous_menu = state.menu
    fill(state, 0, 0, constants.screen.width, constants.screen.height, 0)
    image(state, "pe/charmenu", 40, 33)
    slots_pass(state, held)
    if state.browsers then
        -- Fresh overlay session: include every already joined fighter slot.
        for index=0,7 do state.slots[index].browser_opt_out=nil end
        include_joined_browsers(state)
        state.display = {}
        draw_browser(state)
        for _, sound in ipairs(sounds.flush(state)) do context.sound(sound.resource, sound.volume, sound.pan) end
        return
    end
    if state.menu == menus.human_slots then
        local prompts = {}
        for slot = 0, 3 do
            if state.slots[slot].phase == slot_phases.choosing_fighter then
                prompts[#prompts+1] = "P" .. (slot+1) .. " " .. controls.menu_label(slot,"defend")
            end
        end
        if #prompts == 0 then prompts[1] = controls.menu_label(0,"defend") end
        text(state, table.concat(prompts," / ") .. ": A-Z fighter browser",
            397, 522, white, nil, "center")
    end
    state.last_menu = state.menu
    if state.menu == menus.computer_count then computer_count_menu(state, previous_menu) end
    if state.menu == menus.computer_slots or state.menu == menus.options then computer_menu(state, previous_menu) end
    if state.countdown < 1 and state.menu == menus.human_slots then state.menu = menus.computer_count end
    if state.leave then context.action("title") end
    if state.menu == menus.options and state.mode ~= constants.modes.battle then
        options_menu(state, previous_menu, context)
    elseif state.menu == menus.options and previous_menu ~= menus.options then
        context.action("battle_setup")
    end
    for _, sound in ipairs(sounds.flush(state)) do context.sound(sound.resource, sound.volume, sound.pan) end
end

function selection.draw(state, context)
    context.viewport(constants.screen.width, constants.screen.height, 0, 0, 0)
    for _, command in ipairs(state.display) do
        if command[1] == "image" then context.image(command[2], command[3], command[4], false)
        elseif command[1] == "clipped_image" then
            context.clip(command[3],command[4],command[5],command[6])
            context.image(command[2],command[3],command[4],false)
            context.clip()
        elseif command[1] == "sprite" then
            context.sprite(command[2], command[3], command[4], command[5], command[6])
        elseif command[1] == "text" then font.gdi(context, command[2], command[3], command[4], command[5], command[6], command[7])
        elseif command[1] == "fill" then
            context.fill(command[2], command[3], command[4], command[5], command[6], command[6], command[6])
        end
    end
end
-- Headless traces: menu, countdown and each slot's phase:fighter:team.
function selection.describe(state)
    local slots = {}
    for index = 0, 7 do
        local slot = state.slots[index]
        slots[#slots + 1] = string.format("%d:%d:%d", slot.phase, slot.fighter, slot.team)
    end
    local result=string.format("menu=%d countdown=%d slots=%s", state.menu, state.countdown, table.concat(slots, ","))
    if state.browsers then
        local active={}
        for index=0,7 do
            local b=state.browsers[index]
            if b then active[#active+1]=string.format("P%d:%d:%s",index+1,b.position,b.ready and "ready" or "select") end
        end
        result=result.." browsers="..table.concat(active,",")
    end
    return result
end
return selection
