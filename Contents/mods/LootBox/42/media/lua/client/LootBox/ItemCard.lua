-- The item card: what an item does for this character, beside the game's own
-- tooltip, and how that changes from what it would replace. ItemStats says
-- what to show; this only draws it, on the tooltip, so it is the same with the
-- game's tooltip and with a replacement for it.
local App = require "LootBox/App"
local K = require "LootBox/UIKit"
local Log = require "LootBox/Log"
local Stats = require "LootBox/ItemStats"
local Catalog = require "LootBox/ItemCatalog"
local F = require "LootBox/ItemFormulas"
local TooltipLines = require "LootBox/TooltipLines"

local Card = { MIN = 220, MAX = 420, VALUE = 170, GAP = 4, BAR = 3, CACHE_MS = 500 }

local PAD, COLUMN = 8, 10

-- A colour by name, or one the model worked out itself.
local function tone(name)
    if type(name) == "table" then return name end
    return K.colors[name or "text"] or K.colors.text
end

local function text(tip, value, x, y, color, alpha)
    tip:drawText(value, x, y, color.r, color.g, color.b, alpha or 1, K.FONT)
end

local function right(tip, value, x, y, color)
    tip:drawTextRight(value, x, y, color.r, color.g, color.b, 1, K.FONT)
end

-- The words of the summary, each with its tone, broken into lines that fit.
local function chips(summary, width)
    local lines, line, used = {}, {}, 0
    local space = K.width("   ")
    for _, chip in ipairs(summary or {}) do
        local size = K.width(chip.text)
        if #line > 0 and used + space + size > width then lines[#lines + 1], line, used = line, {}, 0 end
        line[#line + 1] = { text = chip.text, tone = chip.tone, x = used > 0 and used + space or 0 }
        used = (used > 0 and used + space or 0) + size
    end
    if #line > 0 then lines[#lines + 1] = line end
    return lines
end

local function rowHeight(row) return K.LINE + (row.bar and Card.BAR + 2 or 0) end

-- Sizes every part once, so drawing only places them. A card taller than
-- maxHeight goes on in a further column, beside the first, so every row stays
-- on screen, a long list split between columns line by line; a group's name
-- or a list's name is never left at the foot of a column. Columns that would
-- go past maxWidth are left out, and the card says how many lines that hides.
function Card.layout(model, maxHeight, maxWidth)
    -- What another mod drew is drawn whole or not at all: not where it would not fit on screen.
    local function fits(drawing)
        return (not maxWidth or drawing.w + PAD * 2 <= maxWidth) and (not maxHeight or drawing.h + PAD * 2 + K.LINE * 3 <= maxHeight)
    end
    local label, value, delta, entry, drawn = 0, 0, 0, 0, 0
    for _, group in ipairs(model.groups) do
        for _, row in ipairs(group.rows) do
            if row.drawing then
                if fits(row.drawing) then drawn = math.max(drawn, row.drawing.w) end
            else
                label = math.max(label, K.width(row.label))
                -- A value too wide for its column is written under its name instead.
                local wide = K.width(row.text) > Card.VALUE
                if not row.wrap and not row.items and not wide then value = math.max(value, K.width(row.text)) end
                if row.delta then delta = math.max(delta, K.width(row.delta)) end
                for _, item in ipairs(row.items or {}) do entry = math.max(entry, K.width(item.text) + COLUMN) end
            end
        end
    end
    local columns = math.max(label + COLUMN + value + (delta > 0 and COLUMN + delta or 0), entry)
    local head = K.width(model.title) + (model.vs and COLUMN + K.width(model.vs) or 0)
    -- What another mod drew keeps its own width, so the card widens for it.
    local width = math.max(Card.MIN, math.min(Card.MAX, math.max(columns, head) + PAD * 2), drawn + PAD * 2)
    local inner = width - PAD * 2
    local layout = { column = width, inner = inner, label = label, value = value, delta = delta,
        chips = chips(model.summary, inner), notes = {}, lines = {} }
    for _, note in ipairs(model.notes or {}) do
        for _, line in ipairs(K.wrap(note.text, inner)) do layout.notes[#layout.notes + 1] = { text = line, tone = note.tone } end
    end
    -- A name too long for the card wraps; what it is set against then goes on a line of its own.
    layout.title = K.wrap(model.title, inner)
    layout.twoLineHead = model.vs ~= nil and (head + PAD * 2 > width or #layout.title > 1)
    local top = #layout.title * K.LINE + (layout.twoLineHead and K.LINE or 0) + #layout.chips * K.LINE + (#layout.chips > 0 and 2 or 0) + #layout.notes * K.LINE
    layout.head = top
    local foot = model.folded and model.folded > 0 and K.LINE or 0
    -- Every group name, row and line in order, then dealt into columns. A
    -- list is one entry a line and a long value wraps under its name, each
    -- line its own unit, wrapped again when wider than the column.
    local units = {}
    for _, group in ipairs(model.groups) do
        units[#units + 1] = { group = group, height = K.LINE + 2, keep = true }
        for _, row in ipairs(group.rows) do
            local lines = nil
            if row.drawing then
                lines = nil
            elseif row.items then
                lines = {}
                for _, item in ipairs(row.items) do
                    for _, line in ipairs(K.wrap(item.text, inner - COLUMN)) do lines[#lines + 1] = { text = line, tone = item.tone } end
                end
            elseif row.plain then
                -- A line of its own, as another mod wrote it, and nothing else: each word in its
                -- own colour where it fits on one line, else wrapped in the colour it starts with.
                lines = {}
                if row.spans and #row.spans > 1 and K.width(row.text) <= inner then
                    lines[1] = { text = row.text, tone = row.valueTone, flush = true, spans = row.spans }
                else
                    for _, line in ipairs(K.wrap(row.text, inner)) do lines[#lines + 1] = { text = line, tone = row.valueTone, flush = true } end
                end
            elseif row.wrap or K.width(row.text) > Card.VALUE then
                lines = {}
                for _, line in ipairs(K.wrap(row.text, inner - COLUMN)) do lines[#lines + 1] = { text = line, tone = row.valueTone } end
            end
            if row.drawing then
                if fits(row.drawing) then units[#units + 1] = { drawing = row.drawing, height = row.drawing.h + 2 } end
            elseif lines and row.plain then
                for _, line in ipairs(lines) do units[#units + 1] = { line = line, height = K.LINE } end
            elseif lines then
                layout.lines[row] = lines
                units[#units + 1] = { label = row, height = K.LINE, keep = true }
                for _, line in ipairs(lines) do units[#units + 1] = { line = line, height = K.LINE } end
                -- A wrapped value keeps its bar, under its lines.
                if row.bar then units[#units + 1] = { bar = row, height = Card.BAR + 2 } end
            else
                units[#units + 1] = { row = row, height = rowHeight(row) }
            end
        end
    end
    -- What must start a column with the unit after it: a name and what it names.
    local function needed(index)
        local unit = units[index]
        if not unit then return 0 end
        return unit.height + (unit.keep and needed(index + 1) or 0)
    end
    local fit = maxWidth and math.max(1, math.floor(maxWidth / width)) or math.huge
    local function deal(footHeight)
        local limit = maxHeight and maxHeight - PAD * 2 - top - footHeight or math.huge
        local dealt, current, used = {}, {}, 0
        for index, unit in ipairs(units) do
            if #current > 0 and used + needed(index) > limit then
                dealt[#dealt + 1], current, used = current, {}, 0
            end
            current[#current + 1] = unit
            used = used + unit.height
        end
        if #current > 0 then dealt[#dealt + 1] = current end
        local hidden = 0
        while #dealt > fit do
            for _, unit in ipairs(table.remove(dealt)) do if unit.line or unit.row or unit.drawing then hidden = hidden + 1 end end
        end
        return dealt, hidden
    end
    local dealt, hidden = deal(foot)
    -- Saying what is hidden takes the foot line too.
    if hidden > 0 and foot == 0 then foot = K.LINE; dealt, hidden = deal(foot) end
    local tallest = 0
    for _, column in ipairs(dealt) do
        local used = 0
        for _, unit in ipairs(column) do used = used + unit.height end
        tallest = math.max(tallest, used)
    end
    layout.columns, layout.hidden, layout.foot = dealt, hidden, foot
    layout.width = width * math.max(1, #dealt)
    layout.height = PAD * 2 + top + tallest + foot
    return layout
end

-- A bar for how much of the most either item has: filled for this item, an
-- outline where the item it would replace stands.
local function bar(tip, row, x, y, width)
    local fill, line = tone(row.bar.tone or row.tone or "accent"), K.colors.line
    tip:drawRect(x, y, width, Card.BAR, line.a, line.r, line.g, line.b)
    local mine = math.max(0, math.min(1, row.bar.value or 0))
    if mine > 0 then tip:drawRect(x, y, math.max(1, width * mine), Card.BAR, 0.85, fill.r, fill.g, fill.b) end
    local other = row.bar.other
    if other then
        local at = x + math.floor(width * math.max(0, math.min(1, other)))
        local t = K.colors.text
        tip:drawRect(math.min(at, x + width - 2), y - 2, 2, Card.BAR + 4, 0.9, t.r, t.g, t.b)
    end
end

-- Where the card goes: beside everything already drawn around the tooltip
-- (the tooltip, a box another mod drew next to it, LootBox's lines), away from
-- the cursor and the window it hovers: to the right, else above, else to the
-- left, else below, whichever first fits on screen. Without room anywhere it is
-- kept on screen to the right.
function Card.place(tip, layout)
    local screenW, screenH = getCore():getScreenWidth(), getCore():getScreenHeight()
    local ax, ay = tip:getAbsoluteX(), tip:getAbsoluteY()
    local w, h = layout.width, layout.height
    local left, right = math.min(0, tip.lootBoxLeft or 0), math.max(tip.width, tip.lootBoxRight or 0)
    local top, bottom = math.min(0, tip.lootBoxAbove or 0), math.max(tip.height, tip.lootBoxBelow or 0)
    local function clampX(x) return math.max(-ax, math.min(screenW - ax - w, x)) end
    local function clampY(y) return math.max(-ay, math.min(screenH - ay - h, y)) end
    local function fits(x, y) return ax + x >= 0 and ay + y >= 0 and ax + x + w <= screenW and ay + y + h <= screenH end
    local spots = {
        { right + Card.GAP, clampY(0) },
        { clampX(0), top - h - Card.GAP },
        { left - w - Card.GAP, clampY(0) },
        { clampX(0), bottom + Card.GAP },
    }
    -- Standing in for a tooltip that hangs above its window (a controller's), the card hangs above it too.
    if tip.lootBoxUp then table.insert(spots, 1, table.remove(spots, 2)) end
    for _, spot in ipairs(spots) do
        if fits(spot[1], spot[2]) then return spot[1], spot[2] end
    end
    return clampX(right + Card.GAP), clampY(0)
end

function Card.draw(tip, model, layout)
    layout = layout or Card.layout(model)
    local x, y = Card.place(tip, layout)
    local b, e = tip.backgroundColor, tip.borderColor
    tip:drawRect(x, y, layout.width, layout.height, math.max(b.a, 0.95), b.r, b.g, b.b)
    tip:drawRectBorder(x, y, layout.width, layout.height, e.a, e.r, e.g, e.b)
    local left, edge = x + PAD, x + layout.column - PAD
    local top = y + PAD
    for index, line in ipairs(layout.title or { model.title }) do
        if index > 1 then top = top + K.LINE end
        text(tip, line, left, top, K.colors.accent)
    end
    if model.vs then
        if layout.twoLineHead then top = top + K.LINE; text(tip, model.vs, left, top, K.colors.dim)
        else right(tip, model.vs, edge, top, K.colors.dim) end
    end
    top = top + K.LINE
    for _, line in ipairs(layout.chips) do
        for _, chip in ipairs(line) do text(tip, chip.text, left + chip.x, top, tone(chip.tone)) end
        top = top + K.LINE
    end
    if #layout.chips > 0 then top = top + 2 end
    for _, note in ipairs(layout.notes) do
        text(tip, note.text, left, top, tone(note.tone or "dim"))
        top = top + K.LINE
    end
    local bottom = top
    for index, column in ipairs(layout.columns) do
        local cx = left + (index - 1) * layout.column
        local cedge = cx + layout.inner
        local valueRight = layout.delta > 0 and cedge - layout.delta - COLUMN or cedge
        local cy = top
        for _, unit in ipairs(column) do
            if unit.group then
                local line, name = K.colors.line, unit.group.name
                text(tip, name, cx, cy + 2, K.colors.dim)
                local after = cx + K.width(name) + 6
                if after < cedge then tip:drawRect(after, cy + 2 + math.floor(K.LINE / 2), cedge - after, 1, line.a, line.r, line.g, line.b) end
            elseif unit.label then
                local row = unit.label
                text(tip, K.fit(row.label, layout.inner - (row.delta and layout.delta + COLUMN or 0)), cx, cy, K.colors.dim)
                -- A value written under its name keeps its change beside the name.
                if row.delta then right(tip, row.delta, cedge, cy, tone(row.tone or "dim")) end
            elseif unit.line then
                local indent = unit.line.flush and 0 or COLUMN
                if unit.line.spans then
                    local at, space = cx + indent, K.width(" ")
                    for _, span in ipairs(unit.line.spans) do
                        text(tip, span.text, at, cy, tone(span.color))
                        at = at + K.width(span.text) + space
                    end
                else
                    text(tip, K.fit(unit.line.text, layout.inner - indent), cx + indent, cy, tone(unit.line.tone))
                end
            elseif unit.drawing then
                TooltipLines.replay(tip, unit.drawing, cx, cy)
            elseif unit.bar then
                bar(tip, unit.bar, cx, cy, layout.inner)
            else
                local row = unit.row
                text(tip, K.fit(row.label, valueRight - cx - layout.value - COLUMN), cx, cy, K.colors.dim)
                right(tip, row.text, valueRight, cy, row.valueTone and tone(row.valueTone) or K.colors.text)
                if row.delta then right(tip, row.delta, cedge, cy, tone(row.tone or "dim")) end
                if row.bar then bar(tip, row, cx, cy + K.LINE, layout.inner) end
            end
            cy = cy + unit.height
        end
        bottom = math.max(bottom, cy)
    end
    local foot = {}
    if model.folded and model.folded > 0 then foot[#foot + 1] = "Shift: " .. model.folded .. " more" end
    if layout.hidden and layout.hidden > 0 then
        foot[#foot + 1] = layout.hidden .. (layout.hidden == 1 and " more line" or " more lines") .. " than fit on screen"
    end
    if #foot > 0 then text(tip, K.fit(table.concat(foot, ", "), layout.width - PAD * 2), left, bottom, K.colors.faint) end
    return x, y
end

local function shift()
    return isKeyDown ~= nil and Keyboard ~= nil and (isKeyDown(Keyboard.KEY_LSHIFT) or isKeyDown(Keyboard.KEY_RSHIFT)) == true
end

-- The card for what a tooltip shows, made again at most every CACHE_MS or
-- when the item, the hands or Shift change.
local known = {}
-- What other mods add to the tooltip, under the card's own rows: what they drew,
-- drawn again as they drew it, and rows they wrote into its layout, but for a
-- row that says what the card already says, or the item's name.
function Card.withLines(model, found, item)
    if not model or not found then return model end
    local said = { [model.title] = true }
    for _, method in ipairs({ "getDisplayName", "getName" }) do
        local name = item and Catalog.call(item, method)
        if name then said[tostring(name)] = true end
    end
    for _, group in ipairs(model.groups) do
        for _, row in ipairs(group.rows) do said[tostring(row.label) .. "\0" .. tostring(row.text)] = true end
    end
    local rows = {}
    if found.drawing then rows[1] = { drawing = found.drawing } end
    for _, line in ipairs(found.lines or {}) do
        local key = line.label .. "\0" .. tostring(line.text)
        if not said[line.label] and not said[key] then
            said[key] = true
            if line.text then
                rows[#rows + 1] = { label = line.label, text = line.text, valueTone = line.valueColor }
            else
                rows[#rows + 1] = { plain = true, label = line.label, text = line.label, valueTone = line.labelColor }
            end
        end
    end
    if #rows > 0 then model.groups[#model.groups + 1] = { name = "From other mods", rows = rows } end
    return model
end

function Card.model(item, playerIndex, stackWeight, standalone, lines)
    local chr = getSpecificPlayer(playerIndex)
    if not chr then return nil end
    local all, now = shift(), getTimestampMs()
    local primary, secondary = chr:getPrimaryHandItem(), chr:getSecondaryHandItem()
    if known.item == item and known.player == playerIndex and known.all == all and known.primary == primary
        and known.secondary == secondary and known.stack == stackWeight and known.standalone == standalone and known.lines == lines
        and now >= known.stamp and now - known.stamp < Card.CACHE_MS then
        return known.model, known.layout
    end
    -- Kept before it is made, so an item the card cannot read fails once a
    -- half second rather than every frame.
    known = { item = item, player = playerIndex, all = all, primary = primary, secondary = secondary, stack = stackWeight,
        standalone = standalone, lines = lines, stamp = now }
    local model = Card.withLines(Stats.card(item, chr, { all = all, stackWeight = stackWeight, standalone = standalone }), lines, item)
    known.model = model
    known.layout = model and Card.layout(model, getCore():getScreenHeight() - Card.GAP * 2, getCore():getScreenWidth() - Card.GAP * 2) or nil
    return known.model, known.layout
end

-- A tooltip the card is drawn on: an item's, with no right-click menu in front of it.
local function cardFor(tip, playerIndex)
    if tip.contextMenu or not tip.item or not tip:isVisible() or App.preference("itemCard") == false then return nil end
    if ISContextMenu and ISContextMenu.instance and ISContextMenu.instance.visibleCheck then return nil end
    if not instanceof(tip.item, "InventoryItem") then return nil end
    -- The pane hands the game's tooltip the weight of the stack under the pointer.
    local native = tip.tooltip
    local stack = native and native.getWeightOfStack and native:getWeightOfStack() or nil
    return Card.model(tip.item, playerIndex, stack, App.preference("itemCardOnly") ~= false, tip.lootBoxLines)
end

-- True once the card is drawn.
function Card.show(tip, playerIndex)
    local model, layout = cardFor(tip, playerIndex)
    if not model then return false end
    Card.draw(tip, model, layout)
    return true
end

-- Every line the game's tooltip has for this item is on the card, but for what the
-- Lua API cannot read: a durability component's material and hit points, outside debug.
function Card.covers(item)
    return Catalog.call(item, "getDurabilityComponent") == nil or F.durabilityHitPoints(item) ~= nil
end

-- Whether the card stands in for the game's tooltip on this one: the player wants
-- only the card, it is drawn here, and it has every line the tooltip would.
function Card.replaces(tip, playerIndex)
    if App.preference("itemCardOnly") == false or not tip.item or not Card.covers(tip.item) then return false end
    return cardFor(tip, playerIndex) ~= nil
end

-- Whether to read other mods' lines for this tooltip: only where the card may stand in for it.
function Card.mayReplace(tip)
    if App.preference("itemCardOnly") == false or App.preference("itemCard") == false then return false end
    if tip.contextMenu or not tip.item or not instanceof(tip.item, "InventoryItem") then return false end
    if ISContextMenu and ISContextMenu.instance and ISContextMenu.instance.visibleCheck then return false end
    return Card.covers(tip.item)
end

function Card.forget() known = {} end

-- Which guns, magazines, rounds and parts go together is read once, as the
-- game starts, rather than on the first hover.
function Card.install()
    Events.OnGameStart.Add(function() Log.guard("ItemLinks.build", require("LootBox/ItemLinks").build) end)
end

return Card
