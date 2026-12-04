-- What other mods add to an item's tooltip, read without naming any. The game
-- draws its own tooltip from Java, and Java's calls never pass through Lua, so
-- anything a Lua call draws on the tooltip, or writes into a row of its layout,
-- while it renders came from a mod. The tooltip is rendered once with drawing
-- held back (the game's own pass is kept to measuring, every draw on the panel
-- is swallowed, and the panel is kept where it is), each drawing call is noted
-- as it was made, and the card draws them again in a section of its own, so a
-- mod's bars, swatches, colours and layout come through as the mod drew them.
local K = require "LootBox/UIKit"

local Lines = { CACHE_MS = 500, FAR = -100000 }

-- The tooltip object being read, while a read is under way.
local state = { native = nil, measuring = false, calls = nil, rows = nil }
local wrapped, setMeasure, isMeasure = false, nil, nil

local function trim(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
local function reading(object) return state.native ~= nil and object == state.native end

local GOOD, BAD = { r = 0.4, g = 0.9, b = 0.4 }, { r = 0.9, g = 0.4, b = 0.4 }

local function pack(...) return { n = select("#", ...), ... } end

-- A drawing call on the panel, kept to be made again: its method, its
-- arguments, and which of them are x and y (the first two numbers).
local function keep(method, args)
    local calls = state.calls
    if not calls then return end
    local call = { method = method, args = args }
    for index = 1, args.n do
        if type(args[index]) == "number" then
            if not call.xi then call.xi = index elseif not call.yi then call.yi = index; break end
        end
    end
    if not call.yi then return end
    for index = 1, args.n do
        if type(args[index]) == "string" then call.text = args[index]; break end
    end
    if call.text then
        for index = call.yi + 1, args.n do
            local value = args[index]
            if value ~= nil and type(value) ~= "number" and type(value) ~= "boolean" and type(value) ~= "string" then call.font = value end
        end
        if trim(call.text) == "" then return end
    end
    calls[#calls + 1] = call
end

-- The game's tooltip object draws as the panel would: the same call made on the panel.
local function keepNative(name, ...)
    local a = pack(...)
    if name == "DrawText" or name == "DrawTextRight" or name == "DrawTextCentre" then
        -- (font, text, x, y, r, g, b, a) on the tooltip object; (text, x, y, r, g, b, a, font) on the panel.
        local method = name == "DrawText" and "drawText" or name == "DrawTextRight" and "drawTextRight" or "drawTextCentre"
        keep(method, pack(a[2], a[3], a[4], a[5] or 1, a[6] or 1, a[7] or 1, a[8] or 1, a[1]))
    elseif name == "DrawValueRight" or name == "DrawValueRightNoPlus" then
        -- A number, signed and coloured good or bad as the game draws it.
        local value = a[1]
        if type(value) ~= "number" then return end
        local plus = name == "DrawValueRight" and value > 0
        local color = { r = 1, g = 1, b = 1 }
        if type(a[4]) == "boolean" then color = ((value > 0) == a[4]) and GOOD or BAD end
        keep("drawTextRight", pack((plus and "+" or "") .. tostring(value), a[2], a[3], color.r, color.g, color.b, 1, nil))
    elseif name == "DrawProgressBar" then
        -- (x, y, w, h, fill, r, g, b, a): a dim track and the filled part.
        local x, y, w, h, fill = a[1], a[2], a[3], a[4], a[5]
        if type(x) ~= "number" or type(w) ~= "number" or type(fill) ~= "number" then return end
        keep("drawRect", pack(x, y, w, h, 0.35, 0.3, 0.3, 0.3))
        keep("drawRect", pack(x, y, math.floor(w * math.max(0, math.min(1, fill)) + 0.5), h, a[9] or 1, a[6] or 1, a[7] or 1, a[8] or 1))
    elseif name == "DrawTextureScaled" or name == "DrawTextureScaledAspect" then
        local method = name == "DrawTextureScaled" and "drawTextureScaled" or "drawTextureScaledAspect"
        keep(method, pack(a[1], a[2], a[3], a[4], a[5], a[6] or 1, 1, 1, 1))
    end
end

-- A row a mod writes into the tooltip's layout from Lua, in the order begun.
local function row(item)
    local rows = state.rows
    local found = rows.byItem[item]
    if not found then
        found = {}
        rows.byItem[item] = found
        rows[#rows + 1] = found
    end
    return found
end

local function wrapMethods(index, wrap)
    if type(index) ~= "table" then return end
    local names = {}
    for name in pairs(index) do if type(name) == "string" then names[#names + 1] = name end end
    for _, name in ipairs(names) do
        local replacement = wrap(name, index[name])
        if replacement then index[name] = replacement end
    end
end

-- The game's tooltip object, through the methods Lua sees on its class (and on
-- its layout rows): for the one being read, what is drawn from Lua is noted on
-- the final pass, and the measuring switch Lua sees is kept apart from the real
-- one, which stays on so the game's own Java drawing draws nothing. Every other
-- tooltip object is left alone.
local function wrapNative(native)
    if wrapped or native == nil then return end
    wrapped = true
    local meta = getmetatable(native)
    local index = type(meta) == "table" and meta.__index
    if type(index) ~= "table" or not index.setMeasureOnly or not index.isMeasureOnly then return end
    -- The layout's rows, found through one taken and given back.
    local itemIndex
    pcall(function()
        local layout = native:beginLayout()
        local itemMeta = getmetatable(layout:addItem())
        itemIndex = type(itemMeta) == "table" and itemMeta.__index or nil
        native:endLayout(layout)
    end)
    wrapMethods(index, function(name, original)
        if name:sub(1, 4) ~= "Draw" then return nil end
        return function(self, ...)
            if not reading(self) then return original(self, ...) end
            if not state.measuring then keepNative(name, ...) end
        end
    end)
    local set, is = index.setMeasureOnly, index.isMeasureOnly
    setMeasure, isMeasure = set, is
    index.setMeasureOnly = function(self, value)
        if reading(self) then state.measuring = value == true; return end
        return set(self, value)
    end
    index.isMeasureOnly = function(self)
        if reading(self) then return state.measuring end
        return is(self)
    end
    wrapMethods(itemIndex, function(name, original)
        if name ~= "setLabel" and name ~= "setValue" and name ~= "setValueRight" and name ~= "setValueRightNoPlus" then return nil end
        return function(self, value, a, b, c, ...)
            if state.rows then
                local found = row(self)
                local color = type(a) == "number" and type(b) == "number" and { r = a, g = b, b = c or 1 } or nil
                if name == "setLabel" then
                    found.label, found.labelColor = tostring(value), color
                elseif name == "setValue" then
                    found.value, found.valueColor = tostring(value), color
                else
                    local plus = name == "setValueRight" and type(value) == "number" and value > 0
                    found.value = (plus and "+" or "") .. tostring(value)
                    if type(a) == "boolean" and type(value) == "number" then found.valueColor = ((value > 0) == a) and GOOD or BAD end
                end
            end
            return original(self, value, a, b, c, ...)
        end
    end)
end

-- Where a call drew: left, top, width and height.
local function box(call)
    local a = call.args
    local x, y = a[call.xi], a[call.yi]
    if call.text then
        local w, h = K.width(call.text, call.font), getTextManager():getFontHeight(call.font or K.FONT)
        if call.method:find("Right", 1, true) then x = x - w elseif call.method:find("Centre", 1, true) then x = x - w / 2 end
        return x, y, w, h
    end
    local w, h = a[call.xi + 2], a[call.xi + 3]
    return x, y, type(w) == "number" and w or 0, type(h) == "number" and h or 0
end

-- The calls as a section for the card: the mod's own background (a box behind
-- every piece of text) and borders left out, since the card has its own, and
-- the item's name, which the card already has. The section starts at its first
-- piece of text: a bar or line reaching higher (beside where the game's own rows
-- were) is cut there. Nil when nothing is left.
function Lines.section(calls, names)
    local texts, kept = nil, {}
    for _, call in ipairs(calls) do
        call.x, call.y, call.w, call.h = box(call)
        if call.text then
            if not names[trim(call.text)] then
                if not texts then texts = { x = call.x, y = call.y, r = call.x + call.w, b = call.y + call.h } end
                texts.x, texts.y = math.min(texts.x, call.x), math.min(texts.y, call.y)
                texts.r, texts.b = math.max(texts.r, call.x + call.w), math.max(texts.b, call.y + call.h)
            end
        end
    end
    for _, call in ipairs(calls) do
        local background = not call.text and call.method == "drawRect" and texts ~= nil
            and call.x <= texts.x and call.y <= texts.y and call.x + call.w >= texts.r and call.y + call.h >= texts.b
        local drop = call.method == "drawRectBorder" or background or (call.text and names[trim(call.text)])
            or (not call.text and (call.w <= 0 or call.h <= 0) and call.method:find("Rect", 1, true))
        if not drop and texts and not call.text and call.y < texts.y then
            -- Cut at the first text: what lies wholly above it goes, a rect reaching past it is shortened.
            if call.y + call.h <= texts.y or not call.method:find("Rect", 1, true) then drop = true
            else
                local args = { n = call.args.n }
                for index = 1, call.args.n do args[index] = call.args[index] end
                args[call.yi], args[call.xi + 3] = texts.y, call.y + call.h - texts.y
                call.args, call.h, call.y = args, call.y + call.h - texts.y, texts.y
            end
        end
        if not drop then kept[#kept + 1] = call end
    end
    if #kept == 0 then return nil end
    local x, y, r, b = kept[1].x, kept[1].y, kept[1].x + kept[1].w, kept[1].y + kept[1].h
    for _, call in ipairs(kept) do
        x, y = math.min(x, call.x), math.min(y, call.y)
        r, b = math.max(r, call.x + call.w), math.max(b, call.y + call.h)
    end
    return { calls = kept, x = x, y = y, w = math.ceil(r - x), h = math.ceil(b - y) }
end

-- Draws a section again with its top left at x, y on the panel.
function Lines.replay(tip, section, x, y)
    for _, call in ipairs(section.calls) do
        local draw = tip[call.method]
        if draw then
            local args = {}
            for index = 1, call.args.n do args[index] = call.args[index] end
            args[call.xi] = args[call.xi] - section.x + x
            args[call.yi] = args[call.yi] - section.y + y
            draw(tip, unpack(args, 1, call.args.n))
        end
    end
end

-- Rows written into the layout, as lines.
local function layoutLines(rows)
    local lines = {}
    for _, found in ipairs(rows) do
        local label = found.label and trim((found.label:gsub(":%s*$", ""))) or nil
        local value = found.value and trim(found.value) or nil
        if label == "" then label = nil end
        if value == "" then value = nil end
        if label or value then
            lines[#lines + 1] = { label = label or value, text = label and value or nil,
                labelColor = label and found.labelColor or found.valueColor, valueColor = label and found.valueColor or nil }
        end
    end
    return lines
end

local function namesOf(item)
    local names = {}
    for _, method in ipairs({ "getDisplayName", "getName" }) do
        local ok, name = pcall(function() return item[method](item) end)
        if ok and name then names[trim(tostring(name))] = true end
    end
    return names
end

-- Renders the tooltip with drawing held back and returns what other mods drew:
-- { drawing = a section for the card, or nil; lines = rows written into its layout }.
-- Nothing is read where the game's tooltip object cannot be kept to measuring,
-- since its own drawing would then reach the screen, nor inside another read.
function Lines.capture(tip, inner, ...)
    local native = tip.tooltip
    wrapNative(native)
    if not native or not setMeasure or state.native ~= nil then return { lines = {} } end
    local calls, rows, saved = {}, { byItem = {} }, {}
    local wasMeasuring = isMeasure(native)
    local rendering = tip.lootBoxRendering
    local args = pack(...)
    local ok, failure = pcall(function()
        local function hold(name, value)
            saved[#saved + 1] = { name, rawget(tip, name) }
            tip[name] = value
        end
        for name, method in pairs(ISUIElement or {}) do
            if type(name) == "string" and type(method) == "function" and name:sub(1, 4) == "draw" then
                hold(name, function(_, ...) keep(name, pack(...)) end)
            end
        end
        -- The panel stays where it is and as big: the render's own moves are held back.
        for _, name in ipairs({ "setX", "setY", "setWidth", "setHeight" }) do hold(name, function() end) end
        -- A frame drawn at the panel's place on screen, past its draw methods, lands far off it.
        hold("getAbsoluteX", function() return Lines.FAR end)
        hold("getAbsoluteY", function() return Lines.FAR end)
        state.native, state.measuring, state.calls, state.rows = native, false, calls, rows
        setMeasure(native, true)
        tip.lootBoxRendering = true
        inner(tip, unpack(args, 1, args.n))
    end)
    state.native, state.measuring, state.calls, state.rows = nil, false, nil, nil
    tip.lootBoxRendering = rendering
    pcall(setMeasure, native, wasMeasuring)
    for index = #saved, 1, -1 do tip[saved[index][1]] = saved[index][2] end
    if not ok then error(failure, 0) end
    return { drawing = Lines.section(calls, tip.item and namesOf(tip.item) or {}), lines = layoutLines(rows) }
end

-- Whether a read is under way, so a tooltip drawn inside it, and LootBox's own
-- lines, are left out of it.
function Lines.active() return state.native ~= nil end

-- What other mods add to this tooltip's item, read at most every CACHE_MS, each
-- tooltip on its own.
function Lines.read(tip, inner, playerIndex, ...)
    local now, known = getTimestampMs(), tip.lootBoxLinesRead
    if known and known.item == tip.item and known.player == playerIndex and now >= known.stamp and now - known.stamp < Lines.CACHE_MS then
        return known.found
    end
    -- Kept before the read, so a tooltip that cannot be read fails once a half second.
    known = { item = tip.item, player = playerIndex, stamp = now, found = { lines = {} } }
    tip.lootBoxLinesRead = known
    known.found = Lines.capture(tip, inner, ...)
    return known.found
end

return Lines
