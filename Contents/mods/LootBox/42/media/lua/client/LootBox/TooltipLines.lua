-- Lines other mods add to an item's tooltip, read without naming any. The game
-- draws its own tooltip from Java, and Java's draw calls never pass through Lua,
-- so any text a Lua call draws on the tooltip while it renders came from a mod.
-- The tooltip is rendered once with drawing held back (the game's own pass is
-- kept to measuring, every draw on the panel is swallowed, and the panel itself
-- is held far off screen, so drawing that goes around both, such as a mod's own
-- draw functions put on the panel, lands nowhere), each piece of text is noted,
-- and the pieces are turned into lines for the card.
local Lines = { CACHE_MS = 500, FAR = -100000 }

local state = { capturing = false, measuring = false, records = nil }
local nativeDone, setMeasure = false, nil

local function trim(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end

-- A drawn piece of text: the first string is the text, the numbers after it are
-- x, y and the colour. A value drawn without text is its number.
local function note(right, ...)
    local records = state.records
    if not records then return end
    local args = { ... }
    local text, from
    for index = 1, #args do
        if type(args[index]) == "string" then text, from = args[index], index + 1; break end
    end
    if not text then
        if type(args[1]) ~= "number" then return end
        text, from, right = tostring(args[1]), 2, true
    end
    local numbers = {}
    for index = from, #args do
        if type(args[index]) == "number" then numbers[#numbers + 1] = args[index] end
    end
    if not numbers[2] or trim(text) == "" then return end
    records[#records + 1] = { text = text, x = numbers[1], y = numbers[2], right = right,
        color = { r = numbers[3] or 1, g = numbers[4] or 1, b = numbers[5] or 1, a = 1 } }
end

-- The game's tooltip object, through the methods Lua sees on its class: while
-- reading, text drawn from Lua is noted on the final pass, other drawing is
-- held back, and the measuring switch Lua sees is kept apart from the real one,
-- which stays on so the game's own Java drawing draws nothing.
local function wrapNative(native)
    if nativeDone or native == nil then return end
    nativeDone = true
    local meta = getmetatable(native)
    local index = type(meta) == "table" and meta.__index
    if type(index) ~= "table" then return end
    for name, original in pairs(index) do
        if type(name) == "string" and name:sub(1, 4) == "Draw" and original ~= nil then
            local text = name:find("Text", 1, true) or name:find("Value", 1, true)
            local right = name:find("Right", 1, true) ~= nil or name:find("Value", 1, true) ~= nil
            index[name] = function(self, ...)
                if not state.capturing then return original(self, ...) end
                if text and not state.measuring then note(right, ...) end
            end
        end
    end
    local set, is = index.setMeasureOnly, index.isMeasureOnly
    if set and is then
        setMeasure = set
        index.setMeasureOnly = function(self, value)
            if state.capturing then state.measuring = value == true; return end
            return set(self, value)
        end
        index.isMeasureOnly = function(self)
            if state.capturing then return state.measuring end
            return is(self)
        end
    end
end

-- Pieces at one height make one line: those drawn from the left are its name,
-- those drawn against the right its value. Lines keep the order they were drawn.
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
        if #pieces == 0 then return nil, nil end
        table.sort(pieces, function(a, b) return a.x < b.x end)
        local parts = {}
        for _, piece in ipairs(pieces) do parts[#parts + 1] = trim(piece.text) end
        local text = trim(table.concat(parts, " "):gsub("%s+", " "))
        return text ~= "" and text or nil, pieces[1].color
    end
    local lines = {}
    for _, group in ipairs(groups) do
        local label, labelColor = words(group.left)
        local value, valueColor = words(group.right)
        if not label then label, labelColor, value, valueColor = value, valueColor, nil, nil end
        if label then lines[#lines + 1] = { label = label, text = value, labelColor = labelColor, valueColor = valueColor } end
    end
    return lines
end

-- Renders the tooltip with drawing held back and returns what other mods drew.
function Lines.capture(tip, inner, ...)
    local records = {}
    wrapNative(tip.tooltip)
    local saved = {}
    local function hold(name, value)
        saved[#saved + 1] = { name, rawget(tip, name) }
        tip[name] = value
    end
    for name, method in pairs(ISUIElement or {}) do
        if type(name) == "string" and type(method) == "function" and name:sub(1, 4) == "draw" then
            local text, right = name:find("Text", 1, true) ~= nil, name:find("Right", 1, true) ~= nil
            hold(name, function(_, ...) if text then note(right, ...) end end)
        end
    end
    -- Off screen, and kept there while the render moves it.
    local setX, setY = tip.setX, tip.setY
    if setX and setY then
        setX(tip, Lines.FAR)
        setY(tip, Lines.FAR)
        hold("setX", function() end)
        hold("setY", function() end)
    end
    hold("getAbsoluteX", function() return Lines.FAR end)
    hold("getAbsoluteY", function() return Lines.FAR end)
    state.capturing, state.measuring, state.records = true, false, records
    if setMeasure and tip.tooltip then setMeasure(tip.tooltip, true) end
    local rendering = tip.lootBoxRendering
    tip.lootBoxRendering = true
    local ok, failure = pcall(inner, tip, ...)
    tip.lootBoxRendering = rendering
    state.capturing, state.measuring, state.records = false, false, nil
    if setMeasure and tip.tooltip then setMeasure(tip.tooltip, false) end
    for index = #saved, 1, -1 do tip[saved[index][1]] = saved[index][2] end
    if not ok then error(failure, 0) end
    return Lines.join(records)
end

-- Whether a read is under way, so LootBox's own lines are not read back as another mod's.
function Lines.active() return state.capturing end

-- A read that went wrong in Java can leave the switch on; each tooltip starts clear.
function Lines.reset()
    if state.capturing then state.capturing, state.measuring, state.records = false, false, nil end
end

-- What other mods add to this item's tooltip, read at most every CACHE_MS.
local known = {}
function Lines.read(tip, inner, playerIndex, ...)
    local now = getTimestampMs()
    if known.item == tip.item and known.player == playerIndex and now >= known.stamp and now - known.stamp < Lines.CACHE_MS then
        return known.lines
    end
    -- Kept before the read, so a tooltip that cannot be read fails once a half second.
    known = { item = tip.item, player = playerIndex, stamp = now, lines = {} }
    known.lines = Lines.capture(tip, inner, ...)
    return known.lines
end

function Lines.forget() known = {} end

return Lines
