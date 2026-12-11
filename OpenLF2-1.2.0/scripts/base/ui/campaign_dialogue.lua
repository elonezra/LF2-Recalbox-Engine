-- SPDX-License-Identifier: MIT
-- Read-only dialogue view. Caller owns gameplay freeze and screen routing.
local font = require("base/ui/font")
local dialogue = {}
local function glyphs(text)
    -- UTF-8 character boundaries (does not perform bidi layout).
    local result = {}
    for char in text:gmatch("[^\128-\191][\128-\191]*") do
        result[#result+1] = char
    end
    return result
end
local function reveal(line, count)
    return table.concat(line.characters, "", 1, count)
end
local function start_line(state)
    local line = state.lines[state.index]
    state.age, state.visible = 0, 0
    if not line then state.done = true end
end
function dialogue.create(lines)
    local state = {lines={},index=1,held=true,done=false}
    for _, line in ipairs(lines) do
        state.lines[#state.lines+1] = {
            name=line.name,portrait=line.portrait,text=line.text,narrator=line.narrator,characters=glyphs(line.text)}
    end
    start_line(state)
    return state
end
-- Fresh confirm: reveal remainder, then a separate press advances.
function dialogue.update(state, confirm)
    if state.done then return true end
    local line = state.lines[state.index]
    state.age = state.age+1
    state.visible = math.min(#line.characters, state.visible+1)
    if confirm and not state.held then
        if state.visible < #line.characters then state.visible = #line.characters
        else
            state.index = state.index+1
            start_line(state)
        end
    end
    state.held = confirm == true
    return state.done
end
local function wrap(text, width)
    local lines, current = {}, ""
    for word in text:gmatch("%S+") do
        local proposed = current == "" and word or current .. " " .. word
        if #proposed > width and current ~= "" then
            lines[#lines+1], current = current, word
        else current = proposed end
        while #current > width do
            lines[#lines+1], current = current:sub(1,width), current:sub(width+1)
        end
    end
    if current ~= "" then lines[#lines+1] = current end
    return lines
end
function dialogue.draw(state, ctx)
    if state.done then return end
    local line = state.lines[state.index]
    local progress = math.min(1,state.age/8)
    local y = 376 + math.floor(20*(1-progress))
    local alpha = math.floor(235*progress)
    ctx.fill(12,y,770,148,8,20,43,alpha)
    local r,g,b=110,167,224
    if line.narrator then r,g,b=224,185,104 end
    ctx.fill(12,y,770,2,r,g,b,math.floor(255*progress))
    ctx.fill(12,y+146,770,2,r,g,b,math.floor(255*progress))
    if line.portrait then
        ctx.clip(24,y+10,108,118)
        ctx.image(line.portrait,24+math.floor(12*(1-progress)),y+10,true)
        ctx.clip()
    end
    local x = line.portrait and 145 or 28
    font.draw(ctx,(line.name or "Narrator"):sub(1,65),x,y+10,nil,line.narrator and 0xffdf93 or nil)
    -- English bitmap rendering for now. A separate Unicode/bidi renderer is needed for Hebrew.
    local text = reveal(line,state.visible):gsub("[^ -~]","?")
    local lines = wrap(text,math.floor((764-x)/8))
    for i=1,math.min(5,#lines) do font.draw(ctx,lines[i],x,y+34+(i-1)*16) end
    font.draw(ctx,state.visible < #line.characters and "A: reveal" or "A: continue",
        760,y+128,nil,nil,"right")
end
return dialogue
