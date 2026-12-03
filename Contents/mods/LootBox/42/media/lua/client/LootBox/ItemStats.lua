-- What an item does for one character, stat by stat, and how that changes from
-- what it would replace. Each stat in ItemCatalog reads the game's own numbers
-- through the methods the item has, so any item with those methods gets the
-- row, modded ones included; nothing here names an item. ItemSlots finds what
-- an item would replace; ItemCard draws the result.
local Catalog = require "LootBox/ItemCatalog"
local Slots = require "LootBox/ItemSlots"

local Stats = { SUMMARY = 3, EPSILON = 1e-6, LIST = 6 }

local function matches(item, kind, itemKind)
    if type(kind) == "string" then return kind == itemKind end
    if type(kind) == "table" then
        for _, name in ipairs(kind) do if name == itemKind then return true end end
        return false
    end
    return Catalog.is(item, kind)
end

-- Reads a stat, or nil when the item lacks what it needs or the game refuses.
local function read(stat, item, ctx, itemKind)
    if not stat.value or stat.kind and not matches(item, stat.kind, itemKind) then return nil end
    local ok, value = pcall(stat.value, item, ctx)
    if not ok or value == nil then return nil end
    if type(value) == "number" and value ~= value then return nil end
    return value
end

local function same(a, b, stat)
    if stat and stat.equal and a ~= nil and b ~= nil then return stat.equal(a, b) end
    if type(a) == "number" and type(b) == "number" then return math.abs(a - b) <= Stats.EPSILON * math.max(1, math.abs(a), math.abs(b)) end
    return a == b
end

local function neutral(stat, value)
    if value == nil then return true end
    if stat.empty then return stat.empty(value) end
    if stat.neutral == nil then return false end
    return same(value, stat.neutral)
end

-- Fills values with what the item has; several items are combined into one.
local function readStats(item, ctx, itemKind, values, combine)
    for _, stat in ipairs(Catalog.stats) do
        local value = read(stat, item, ctx, itemKind)
        if value ~= nil then
            if combine then values[stat] = Catalog.combine(stat, values[stat], value) else values[stat] = value end
        end
    end
end

local function text(stat, value, item, ctx)
    if value == nil then return "-" end
    if stat.text then return stat.text(value, item, ctx) end
    if stat.list and type(value) == "table" then
        local words = {}
        for _, entry in ipairs(value) do words[#words + 1] = entry.text end
        return table.concat(words, ", ")
    end
    return Catalog.format(value, stat.unit)
end

-- The colour of a value on its own: how worn a worn thing is, and whether a
-- signed change helps or hurts.
local function valueTone(stat, value, item, ctx)
    if stat.tone then return stat.tone(value, item, ctx) end
    if stat.signed and stat.better and type(value) == "number" and value ~= 0 then
        return value * stat.better > 0 and "good" or "bad"
    end
    return nil
end

-- How full a bar is reads as health for what wears out or runs down, in the
-- player's own good and bad colours blended as the game blends its condition
-- bars (ColorInfo.interp from Core.getBadHighlitedColor to getGoodHighlitedColor).
function Stats.level(share)
    local core = getCore and getCore() or nil
    local good = core and core.getGoodHighlitedColor and core:getGoodHighlitedColor() or nil
    local bad = core and core.getBadHighlitedColor and core:getBadHighlitedColor() or nil
    if not good or not bad then return share >= 0.5 and "good" or "bad" end
    local t = math.max(0, math.min(1, share))
    local function mix(a, b) return a + (b - a) * t end
    return { r = mix(bad:getR(), good:getR()), g = mix(bad:getG(), good:getG()), b = mix(bad:getB(), good:getB()), a = 1 }
end

-- Two numbers that a row writes the same way have no change between them. Each is written as the row writes
-- it for its own item: the hovered one with the hovered item, the compared one with the compared item.
-- With no compared item (an empty slot, or several items combined) the baseline is written with the hovered
-- item, but only if the row's text answers to the value: a text that reads the same for any number (a damage
-- range, "Always") is about the item, not the value, and is judged on the numbers.
function Stats.readsSame(stat, a, b, item, ctx, other)
    if stat.diff or type(a) ~= "number" or type(b) ~= "number" then return false end
    if not stat.text then return Catalog.format(a, stat.unit) == Catalog.format(b, stat.unit) end
    local ok, same = pcall(function()
        if other then return text(stat, a, item, ctx) == text(stat, b, other.item, other.ctx) end
        if text(stat, b, item, ctx) == text(stat, b * 2 + 1, item, ctx) then return false end
        return text(stat, a, item, ctx) == text(stat, b, item, ctx)
    end)
    return ok and same
end

-- The change to show and how much better it is, as a signed share.
local function difference(stat, mine, other, item, ctx, against)
    if stat.diff and mine ~= nil and other ~= nil then
        local label, gain = stat.diff(mine, other)
        return label, gain or 0
    end
    if type(mine) ~= "number" or type(other) ~= "number" then return nil, 0 end
    local change = mine - other
    local label
    if Stats.readsSame(stat, mine, other, item, ctx, against) then return nil, 0 end
    if not same(mine, other) then
        if stat.deltaText then
            label = stat.deltaText(change, mine, other)
        else
            local size = Catalog.size(change, stat.unit)
            if not size then return nil, 0 end
            label = (change > 0 and "+" or "-") .. size
        end
        -- A change that reads as nothing is none.
        if Catalog.readsZero(label) then return nil, 0 end
    end
    if not stat.better then return label, 0 end
    local base = math.max(math.abs(other), math.abs(mine), stat.scale or 0, Stats.EPSILON)
    return label, stat.better * change / base
end

local function bar(stat, mine, other, item, ctx)
    if stat.gauge then return stat.gauge(mine, other) end
    if not stat.bar or type(mine) ~= "number" then return nil end
    local top = type(stat.bar) == "function" and stat.bar(item, ctx) or stat.bar
    if top == true then top = math.max(mine, type(other) == "number" and other or 0) end
    if type(top) ~= "number" or top <= 0 then return nil end
    local share = mine / top
    return { value = share, other = type(other) == "number" and other / top or nil, tone = stat.health and Stats.level(share) or nil }
end

-- opts: { all = show unchanged rows too, against = item to compare with }
-- Returns the card model ItemCard draws, or nil when there is nothing to say.
function Stats.card(item, chr, opts)
    opts = opts or {}
    local ctx = Catalog.context(chr, item)
    ctx.stackWeight = opts.stackWeight
    local targets = opts.against ~= nil and { opts.against } or Slots.replaced(item, chr)
    local others = {}
    for _, target in ipairs(targets) do
        if target ~= item then others[#others + 1] = target end
    end
    -- What it would replace is read as one: the sum or the best of each stat.
    local mine, theirs = {}, {}
    local itemKind = Catalog.kindOf(item)
    readStats(item, ctx, itemKind, mine)
    local compared = #others > 0 or (opts.against == nil and Slots.compares(item, chr))
    local against
    if compared then
        for _, other in ipairs(others) do
            local otherCtx = Catalog.context(chr, other)
            readStats(other, otherCtx, Catalog.kindOf(other), theirs, true)
            if #others == 1 then against = { item = other, ctx = otherCtx } end
        end
    end
    -- Stats about the character as a whole (a body part's protection) say
    -- what it is now and what it would be with this item on.
    for _, stat in ipairs(Catalog.stats) do
        if stat.pair and matches(item, stat.kind, itemKind) then
            local ok, after, before = pcall(stat.pair, item, ctx, others)
            if ok then mine[stat], theirs[stat] = after, compared and before or nil end
        end
    end
    local groups, byName, changes, folded, major = {}, {}, {}, 0, false
    for _, stat in ipairs(Catalog.stats) do
        local value, other = mine[stat], theirs[stat]
        local shown = not neutral(stat, value) or (compared and not neutral(stat, other) and matches(item, stat.kind, itemKind))
        if shown and value == nil and stat.zero ~= nil then value = stat.zero end
        if shown and value ~= nil then
            local otherValue = other == nil and stat.zero or other
            local changed = compared and not same(value, otherValue, stat) and not Stats.readsSame(stat, value, otherValue, item, ctx, against)
            -- Standing in for the game's tooltip, which writes every line, the card folds nothing.
            if compared and not changed and not opts.all and not opts.standalone and not stat.always then
                folded = folded + 1
            else
                local label = type(stat.label) == "function" and stat.label(item, ctx) or stat.label
                local row = { label = label, text = text(stat, value, item, ctx), wrap = stat.wrap, valueTone = valueTone(stat, value, item, ctx) }
                if stat.list and type(value) == "table" then
                    -- A long list shows its first few until Shift is held.
                    local items = value
                    if #items > Stats.LIST and not opts.all and not opts.standalone then
                        items = {}
                        for index = 1, Stats.LIST - 1 do items[index] = value[index] end
                        folded = folded + #value - #items
                        items[#items + 1] = { text = "+" .. (#value - #items) .. " more", tone = "faint" }
                    end
                    row.items = items
                end
                if compared then
                    local g
                    row.delta, g = difference(stat, value, otherValue, item, ctx, against)
                    row.tone = g > Stats.EPSILON and "good" or g < -Stats.EPSILON and "bad" or nil
                    if row.delta and (stat.weight or 0) > 0 and g ~= 0 then
                        changes[#changes + 1] = { stat = stat, gain = g, weight = stat.weight, mine = value, other = otherValue }
                    end
                end
                row.bar = bar(stat, value, compared and otherValue or nil, item, ctx)
                if not stat.minor then major = true end
                local name = type(stat.group) == "function" and stat.group(item) or stat.group
                local group = byName[name]
                if not group then
                    group = { name = name, rows = {} }
                    byName[name] = group
                    groups[#groups + 1] = group
                end
                group.rows[#group.rows + 1] = row
            end
        end
    end
    local notes = Catalog.notes(item, ctx)
    -- A card with nothing to say is not drawn.
    if not major and #notes == 0 and folded == 0 then return nil end
    -- The few changes that matter most, the biggest first.
    table.sort(changes, function(a, b)
        local x, y = math.abs(a.gain) * a.weight, math.abs(b.gain) * b.weight
        if x ~= y then return x > y end
        return tostring(a.stat.id) < tostring(b.stat.id)
    end)
    local summary = {}
    for _, change in ipairs(changes) do
        if #summary >= Stats.SUMMARY then break end
        local phrase = Catalog.phrase(change.stat, change.mine, change.other, change.gain)
        -- A change that rounds to nothing is not one of the biggest.
        if phrase then summary[#summary + 1] = { text = phrase, tone = change.gain > 0 and "good" or "bad" } end
    end
    local vs = nil
    if compared then
        local where = opts.against == nil and Slots.where(item, chr) or nil
        vs = (#others > 0 and "vs " .. Slots.names(others) or where and "vs nothing" or "vs nothing there now") .. (where and " " .. where or "")
    end
    local title = chr and Catalog.call(item, "getName", chr) or Catalog.call(item, "getName")
    return { title = title and tostring(title) or Catalog.name(item), vs = vs, summary = summary, notes = notes, groups = groups,
        folded = folded, compared = compared }
end

return Stats
