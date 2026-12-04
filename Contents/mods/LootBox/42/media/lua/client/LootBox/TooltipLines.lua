-- Lines other mods add to an item's tooltip, read without naming any. The game
-- draws its own tooltip from Java, and Java's calls never pass through Lua, so
-- any text a Lua call draws on the tooltip, or writes into a row of its layout,
-- while it renders came from a mod. The tooltip is rendered once with drawing
-- held back (the game's own pass is kept to measuring, every draw on the panel
-- is swallowed, and the panel is kept where it is), each piece of text is noted,
-- and the pieces are turned into lines for the card.
local Lines = { CACHE_MS = 500, FAR = -100000 }

-- The tooltip object being read, while a read is under way.
local state = { native = nil, measuring = false, records = nil, rows = nil }
local wrapped, setMeasure, isMeasure = false, nil, nil

local function trim(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
local function reading(object) return state.native ~= nil and object == state.native end

local GOOD, BAD = { r = 0.4, g = 0.9, b = 0.4, a = 1 }, { r = 0.9, g = 0.4, b = 0.4, a = 1 }

-- A drawn piece of text: the first string is the text, then x and y, then the
-- colour (a zoom, where the call takes one, comes before the colour).
local function note(name, ...)
    local records = state.records
    if not records then return end
    local args, text, from = { ... }, nil, nil
    for index = 1, #args do
        if type(args[index]) == "string" then text, from = args[index], index + 1; break end
    end
    if not text then
        -- A value drawn as a number (DrawValueRight): signed, coloured good or bad as the game colours it.
        if type(args[1]) ~= "number" or type(args[2]) ~= "number" or type(args[3]) ~= "number" then return end
        local value, plus = args[1], not name:find("NoPlus", 1, true)
        local color = { r = 1, g = 1, b = 1, a = 1 }
        if type(args[4]) == "boolean" then color = ((value > 0) == args[4]) and GOOD or BAD end
        records[#records + 1] = { text = (plus and value > 0 and "+" or "") .. tostring(value), x = args[2], y = args[3],
            right = true, color = color }
        return
    end
    local numbers = {}
    for index = from, #args do
        if type(args[index]) == "number" then numbers[#numbers + 1] = args[index] end
    end
    if not numbers[2] or trim(text) == "" then return end
    local c = name:find("Zoom", 1, true) and 4 or 3
    records[#records + 1] = { text = text, x = numbers[1], y = numbers[2], right = name:find("Right", 1, true) ~= nil,
        color = { r = numbers[c] or 1, g = numbers[c + 1] or 1, b = numbers[c + 2] or 1, a = 1 } }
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
-- its layout rows): for the one being read, text drawn from Lua is noted on the
-- final pass, other drawing is held back, and the measuring switch Lua sees is
-- kept apart from the real one, which stays on so the game's own Java drawing
-- draws nothing. Every other tooltip object is left alone.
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
        local text = name:find("Text", 1, true) or name:find("Value", 1, true)
        return function(self, ...)
            if not reading(self) then return original(self, ...) end
            if text and not state.measuring then note(name, ...) end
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
                local color = type(a) == "number" and type(b) == "number" and { r = a, g = b, b = c or 1, a = 1 } or nil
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

-- Pieces at one height make one line: those drawn from the left are its name,
-- those drawn against the right its value. Lines keep the order they were
-- drawn, and each piece keeps its own colour.
function Lines.join(records)
    local groups = {}
    for _, record in ipairs(records) do
        local group
        for _, candidate in ipairs(groups) do
            if math.abs(candidate.y - record.y) <= 2 then group = candidate; break end
        end
        if not group then
            group = { y = record.y, left = {}, right = {} }
            groups[#groups + 1] = group
        end
        local side = record.right and group.right or group.left
        side[#side + 1] = record
    end
    local function words(pieces)
        table.sort(pieces, function(a, b) return a.x < b.x end)
        local spans, parts = {}, {}
        for _, piece in ipairs(pieces) do
            local text = trim(piece.text)
            if text ~= "" then
                spans[#spans + 1] = { text = text, color = piece.color }
                parts[#parts + 1] = text
            end
        end
        if #spans == 0 then return nil end
        return table.concat(parts, " "), spans
    end
    local lines = {}
    for _, group in ipairs(groups) do
        local label, labelSpans = words(group.left)
        local value, valueSpans = words(group.right)
        if not label then label, labelSpans, value, valueSpans = value, valueSpans, nil, nil end
        if label then
            lines[#lines + 1] = { label = label, text = value, spans = labelSpans,
                labelColor = labelSpans[1].color, valueColor = valueSpans and valueSpans[1].color or nil }
        end
    end
    return lines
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

-- Renders the tooltip with drawing held back and returns what other mods drew.
-- Nothing is read where the game's tooltip object cannot be kept to measuring,
-- since its own drawing would then reach the screen, nor inside another read.
function Lines.capture(tip, inner, ...)
    local native = tip.tooltip
    wrapNative(native)
    if not native or not setMeasure or state.native ~= nil then return {} end
    local records, rows, saved = {}, { byItem = {} }, {}
    local wasMeasuring = isMeasure(native)
    local rendering = tip.lootBoxRendering
    local args = { n = select("#", ...), ... }
    local ok, failure = pcall(function()
        local function hold(name, value)
            saved[#saved + 1] = { name, rawget(tip, name) }
            tip[name] = value
        end
        for name, method in pairs(ISUIElement or {}) do
            if type(name) == "string" and type(method) == "function" and name:sub(1, 4) == "draw" then
                local text = name:find("Text", 1, true) ~= nil
                hold(name, function(_, ...) if text then note(name, ...) end end)
            end
        end
        -- The panel stays where it is and as big: the render's own moves are held back.
        for _, name in ipairs({ "setX", "setY", "setWidth", "setHeight" }) do hold(name, function() end) end
        -- A frame drawn at the panel's place on screen, past its draw methods, lands far off it.
        hold("getAbsoluteX", function() return Lines.FAR end)
        hold("getAbsoluteY", function() return Lines.FAR end)
        state.native, state.measuring, state.records, state.rows = native, false, records, rows
        setMeasure(native, true)
        tip.lootBoxRendering = true
        inner(tip, unpack(args, 1, args.n))
    end)
    state.native, state.measuring, state.records, state.rows = nil, false, nil, nil
    tip.lootBoxRendering = rendering
    pcall(setMeasure, native, wasMeasuring)
    for index = #saved, 1, -1 do tip[saved[index][1]] = saved[index][2] end
    if not ok then error(failure, 0) end
    local lines = Lines.join(records)
    for _, line in ipairs(layoutLines(rows)) do lines[#lines + 1] = line end
    return lines
end

-- Whether a read is under way, so a tooltip drawn inside it, and LootBox's own
-- lines, are left out of it.
function Lines.active() return state.native ~= nil end

-- What other mods add to this tooltip's item, read at most every CACHE_MS, each
-- tooltip on its own.
function Lines.read(tip, inner, playerIndex, ...)
    local now, known = getTimestampMs(), tip.lootBoxLinesRead
    if known and known.item == tip.item and known.player == playerIndex and now >= known.stamp and now - known.stamp < Lines.CACHE_MS then
        return known.lines
    end
    -- Kept before the read, so a tooltip that cannot be read fails once a half second.
    known = { item = tip.item, player = playerIndex, stamp = now, lines = {} }
    tip.lootBoxLinesRead = known
    known.lines = Lines.capture(tip, inner, ...)
    return known.lines
end

return Lines
