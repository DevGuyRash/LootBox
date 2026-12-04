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

-- Drawing calls on the panel whose shape is known: where x and y are, and
-- the width and height (as arguments, or from the text or texture). A call of
-- any other shape (lines, polygons, parts of textures) is not drawn again,
-- rather than drawn somewhere it was not.
local SHAPES = {
    drawText = { x = 2, y = 3, text = 1 }, drawTextRight = { x = 2, y = 3, text = 1, right = true },
    drawTextCentre = { x = 2, y = 3, text = 1, centre = true }, drawTextZoomed = { x = 2, y = 3, text = 1, zoom = 4 },
    drawRect = { x = 1, y = 2, w = 3, h = 4, rect = true }, drawRectStatic = { x = 1, y = 2, w = 3, h = 4, rect = true },
    drawTextureScaled = { x = 2, y = 3, w = 4, h = 5 }, drawTextureScaledAspect = { x = 2, y = 3, w = 4, h = 5 },
    drawTexture = { x = 2, y = 3, texture = 1 }, drawItemIcon = { x = 2, y = 3, w = 5, h = 6 },
}

-- A drawing call on the panel, kept to be made again: its method and its arguments.
local function keep(method, args)
    local calls, shape = state.calls, SHAPES[method]
    if not calls or not shape then return end
    if type(args[shape.x]) ~= "number" or type(args[shape.y]) ~= "number" then return end
    local call = { method = method, args = args, shape = shape }
    if shape.text then
        if type(args[shape.text]) ~= "string" or trim(args[shape.text]) == "" then return end
        call.text = args[shape.text]
        for index = shape.y + 1, args.n do
            local value = args[index]
            if value ~= nil and type(value) ~= "number" and type(value) ~= "boolean" and type(value) ~= "string" then call.font = value end
        end
    end
    calls[#calls + 1] = call
end

-- The game's tooltip object draws as the panel would: the same drawing made on
-- the panel, as ObjectTooltip draws it.
local function keepNative(name, ...)
    local a = pack(...)
    if name == "DrawText" or name == "DrawTextRight" or name == "DrawTextCentre" then
        -- (font, text, x, y, r, g, b, a) on the tooltip object; (text, x, y, r, g, b, a, font) on the panel.
        local method = name == "DrawText" and "drawText" or name == "DrawTextRight" and "drawTextRight" or "drawTextCentre"
        keep(method, pack(a[2], a[3], a[4], a[5] or 1, a[6] or 1, a[7] or 1, a[8] or 1, a[1]))
    elseif name == "DrawValueRight" or name == "DrawValueRightNoPlus" then
        -- ObjectTooltip.DrawValueRight: "+" before a gain, green (0.3, 1, 0.2) unless it goes the bad way,
        -- then red (0.8, 0.3, 0.2); DrawValueRightNoPlus in white.
        local value = a[1]
        if type(value) ~= "number" then return end
        local text, r, g, b = tostring(value), 1, 1, 1
        if name == "DrawValueRight" then
            if value > 0 then text = "+" .. text end
            r, g, b = 0.3, 1, 0.2
            if (value < 0 and a[4]) or (value > 0 and not a[4]) then r, g, b = 0.8, 0.3, 0.2 end
        end
        keep("drawTextRight", pack(text, a[2], a[3], r, g, b, 1, nil))
    elseif name == "DrawProgressBar" then
        -- ObjectTooltip.DrawProgressBar(x, y, w, h, fill, r, g, b, a): a dark frame one pixel round, the
        -- unfilled part in grey and the filled part (w x fill, rounded down), both two pixels short.
        local x, y, w, h, fill = a[1], a[2], a[3], a[4], a[5]
        if type(x) ~= "number" or type(y) ~= "number" or type(w) ~= "number" or type(h) ~= "number" or type(fill) ~= "number" then return end
        fill = math.max(0, math.min(1, fill))
        local filled = math.floor(w * fill)
        keep("drawRect", pack(x - 1, y - 1, w + 2, h, 1, 0.25, 0.25, 0.25))
        if fill ~= 0 and fill ~= 1 then keep("drawRect", pack(x + filled, y, w - filled, h - 2, 1, 0.5, 0.5, 0.5)) end
        keep("drawRect", pack(x, y, filled, h - 2, a[9] or 1, a[6] or 1, a[7] or 1, a[8] or 1))
    elseif name == "DrawTextureScaled" then
        -- (texture, x, y, w, h, alpha)
        keep("drawTextureScaled", pack(a[1], a[2], a[3], a[4], a[5], a[6] or 1, 1, 1, 1))
    elseif name == "DrawTextureScaledAspect" then
        -- (texture, x, y, w, h, r, g, b, a) on the tooltip object; (texture, x, y, w, h, a, r, g, b) on the panel.
        keep("drawTextureScaledAspect", pack(a[1], a[2], a[3], a[4], a[5], a[9] or 1, a[6] or 1, a[7] or 1, a[8] or 1))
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
    local a, shape = call.args, call.shape
    local x, y = a[shape.x], a[shape.y]
    if call.text then
        local zoom = shape.zoom and type(a[shape.zoom]) == "number" and a[shape.zoom] or 1
        local w = K.width(call.text, call.font) * zoom
        local h = getTextManager():getFontHeight(call.font or K.FONT) * zoom
        if shape.right then x = x - w elseif shape.centre then x = x - w / 2 end
        return x, y, w, h
    end
    if shape.texture then
        local texture = a[shape.texture]
        local ok, w, h = pcall(function() return texture:getWidth(), texture:getHeight() end)
        return x, y, ok and w or 0, ok and h or 0
    end
    local w, h = a[shape.w], a[shape.h]
    return x, y, type(w) == "number" and w or 0, type(h) == "number" and h or 0
end

-- The calls as a section for the card. Left out: the mod's own background
-- (a rect behind a whole piece of its text) and borders, since the card has
-- its own; a line that reads as the item's name, which the card already has;
-- and what lies above a line's height over its first text (beside where the
-- game's own rows were), a rect reaching past that being cut there. Nil when
-- no text is left: a mod's section always says something.
function Lines.section(calls, names)
    for _, call in ipairs(calls) do call.x, call.y, call.w, call.h = box(call) end
    -- Text at one height is one line; a line that reads as the item's name goes.
    local lines = {}
    for _, call in ipairs(calls) do
        if call.text then
            local line
            for _, candidate in ipairs(lines) do if math.abs(candidate.y - call.y) <= 2 then line = candidate; break end end
            if not line then line = { y = call.y, calls = {} }; lines[#lines + 1] = line end
            line.calls[#line.calls + 1] = call
        end
    end
    local named = {}
    for _, line in ipairs(lines) do
        table.sort(line.calls, function(a, b) return a.x < b.x end)
        local words = {}
        for _, call in ipairs(line.calls) do words[#words + 1] = trim(call.text) end
        if names[table.concat(words, " ")] then for _, call in ipairs(line.calls) do named[call] = true end end
    end
    local top, texts
    for _, call in ipairs(calls) do
        if call.text and not named[call] then
            top = math.min(top or call.y, call.y)
            texts = texts or {}
            texts[#texts + 1] = call
        end
    end
    if not texts then return nil end
    local function holdsText(call)
        for _, text in ipairs(texts) do
            if call.x <= text.x and call.y <= text.y and call.x + call.w >= text.x + text.w and call.y + call.h >= text.y + text.h then return true end
        end
        return false
    end
    local reach = top - getTextManager():getFontHeight(K.FONT)
    local kept = {}
    for _, call in ipairs(calls) do
        local drop = named[call] or call.method == "drawRectBorder"
            or (call.shape.rect and (call.w <= 0 or call.h <= 0 or holdsText(call)))
            or (call.y + call.h <= reach)
        if not drop and call.shape.rect and call.y < reach then
            -- A rect reaching from above is cut where the section starts.
            local args = { n = call.args.n }
            for index = 1, call.args.n do args[index] = call.args[index] end
            args[call.shape.y], args[call.shape.h] = reach, call.y + call.h - reach
            call.args, call.h, call.y = args, call.y + call.h - reach, reach
        end
        if not drop then kept[#kept + 1] = call end
    end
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
            args[call.shape.x] = args[call.shape.x] - section.x + x
            args[call.shape.y] = args[call.shape.y] - section.y + y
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
    local calls, rows, saved, size = {}, { byItem = {} }, {}, nil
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
        -- The panel stays where it is, with no size (what it was last drawn at is no part of this
        -- read): the render's own moves are held back, and its size is put back afterwards.
        size = { tip.width, tip.height }
        if tip.setWidth and tip.setHeight then tip:setWidth(0); tip:setHeight(0) end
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
    if size and tip.setWidth and tip.setHeight then
        pcall(tip.setWidth, tip, size[1] or 0)
        pcall(tip.setHeight, tip, size[2] or 0)
    end
    if not ok then error(failure, 0) end
    return { drawing = Lines.section(calls, tip.item and namesOf(tip.item) or {}), lines = layoutLines(rows) }
end

-- Whether a read is under way, so a tooltip drawn inside it, and LootBox's own
-- lines, are left out of it.
function Lines.active() return state.native ~= nil end

-- What other mods add to this tooltip's item, read at most every CACHE_MS, each
-- tooltip on its own.
local function shift()
    return isKeyDown ~= nil and Keyboard ~= nil and (isKeyDown(Keyboard.KEY_LSHIFT) or isKeyDown(Keyboard.KEY_RSHIFT)) == true
end

function Lines.read(tip, inner, playerIndex, ...)
    local now, known, all = getTimestampMs(), tip.lootBoxLinesRead, shift()
    if known and known.item == tip.item and known.player == playerIndex and known.all == all
        and now >= known.stamp and now - known.stamp < Lines.CACHE_MS then
        return known.found
    end
    -- Kept before the read, so a tooltip that cannot be read fails once a half second.
    known = { item = tip.item, player = playerIndex, all = all, stamp = now, found = { lines = {} } }
    tip.lootBoxLinesRead = known
    known.found = Lines.capture(tip, inner, ...)
    return known.found
end

return Lines
