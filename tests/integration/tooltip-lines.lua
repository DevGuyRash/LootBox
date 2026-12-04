-- Reading what other mods add to an item's tooltip without naming any: each
-- drawing call a Lua call makes on the tooltip while it renders is kept as it was
-- made, and rows written into its layout are read; the game's own Java drawing is
-- kept to measuring; nothing reaches the screen while reading; the card draws the
-- calls again in a section of its own; and everything is as it was afterwards.
package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path

local screen = {}
local f = { now = 1000 }
function getTimestampMs() return f.now end
-- Text is 6 pixels a character and 10 high, in any font.
function getTextManager() return { getFontHeight = function() return 10 end, MeasureStringX = function(_, _, t) return #t * 6 end } end
package.loaded["LootBox/UIKit"] = { LINE = 10, FONT = "small", colors = {}, width = function(t) return #tostring(t or "") * 6 end,
    fit = function(t) return t end, wrap = function(t) return { t } end }

-- The game's panel. ISUIElement.setX keeps a top-level panel on screen, as the game's
-- does, so a panel cannot be hidden by moving it off screen.
ISUIElement = {}
local function onScreen(kind) return function(self, a) screen[#screen + 1] = kind .. ":" .. tostring(a) end end
ISUIElement.drawText = onScreen("text")
ISUIElement.drawTextRight = onScreen("text-right")
ISUIElement.drawTextZoomed = onScreen("text-zoomed")
ISUIElement.drawRect = onScreen("rect")
ISUIElement.drawRectBorder = onScreen("border")
function ISUIElement.setX(self, v) self.x = math.max(0, v) end
function ISUIElement.setY(self, v) self.y = math.max(0, v) end
function ISUIElement.setWidth(self, v) self.width = v end
function ISUIElement.setHeight(self, v) self.height = v end

-- The game's tooltip objects, as Lua sees them: methods on their class, shared by every
-- tooltip object, which Lua calls reach and Java's own calls do not. Java's draws are
-- skipped while that object is measuring. A layout's rows have methods of their own.
local itemMethods = {}
function itemMethods.setLabel(self, text) self.label = text end
function itemMethods.setValue(self, text) self.value = text end
function itemMethods.setValueRight(self, value) self.value = value end
function itemMethods.setValueRightNoPlus(self, value) self.value = value end
local layoutMethods = {}
function layoutMethods.addItem(self)
    local item = setmetatable({}, { __index = itemMethods })
    self.items[#self.items + 1] = item
    return item
end
-- Layout.render draws its rows from Java, through no Lua-visible method.
function layoutMethods.render(self, x, y, native)
    for _, item in ipairs(self.items) do if not native.measuring then screen[#screen + 1] = "java-row:" .. tostring(item.label) end end
end
local methods = {
    DrawText = function(self, font, text) if not self.measuring then screen[#screen + 1] = "java:" .. text end end,
    DrawTextRight = function(self, font, text) if not self.measuring then screen[#screen + 1] = "java:" .. text end end,
    DrawValueRight = function(self, value) if not self.measuring then screen[#screen + 1] = "java:" .. value end end,
    DrawProgressBar = function(self) if not self.measuring then screen[#screen + 1] = "bar" end end,
    setMeasureOnly = function(self, value) self.measuring = value end,
    isMeasureOnly = function(self) return self.measuring end,
    beginLayout = function() return setmetatable({ items = {} }, { __index = layoutMethods }) end,
    endLayout = function() end,
}
local function newNative() return setmetatable({ measuring = false }, { __index = methods }) end
-- A font is a game object (UIFont), not text.
local FONT = setmetatable({}, { __tostring = function() return "UIFont.Small" end })

local function javaDraw(native, text) if not native.measuring then screen[#screen + 1] = "java:" .. text end end

local function newTip(x, y)
    local item = { getDisplayName = function() return "Apple" end, getName = function() return "Apple (Fresh)" end }
    local tip = setmetatable({ item = item, tooltip = newNative(), x = x or 300, y = y or 200, width = 0, height = 0 },
        { __index = ISUIElement })
    function tip:getAbsoluteX() return self.x end
    function tip:getAbsoluteY() return self.y end
    return tip
end

-- A render as the game's (it moves and sizes the panel, measures, then draws), and a
-- mod that draws a box of its own as a food mod might: background, border, the item's
-- name, a coloured line a word at a time, a three-part bar, and more through the
-- tooltip object and the layout.
local function render(tip)
    local native = tip.tooltip
    tip:setX(24); tip:setY(24); tip:setWidth(200); tip:setHeight(100)
    native:setMeasureOnly(true)
    javaDraw(native, "Apple")
    if not native:isMeasureOnly() then native:DrawText(FONT, "never while measuring", 5, 1, 1, 1, 1, 1) end
    native:setMeasureOnly(false)
    tip:drawRect(0, 0, 0, 0, 0.5, 0, 0, 0)           -- the game's own background, at the held size
    javaDraw(native, "Apple")
    tip:drawRect(0, 0, 220, 120, 0.85, 0, 0, 0)      -- the mod's background, behind all its text
    tip:drawRect(2, 4, 2, 86, 1, 1, 0.5, 0)          -- an accent bar from above its first text to its foot
    tip:drawRect(120, 2, 40, 4, 1, 1, 1, 1)          -- a mark wholly above its first text
    tip:drawRectBorder(0, 0, 220, 120, 1, 0.4, 0.4, 0.4)
    tip:drawText("Apple", 8, 8, 1, 1, 1, 1, FONT)
    tip:drawText("Stale", 8, 24, 1, 0.6, 0, 1, FONT)
    tip:drawText("in 4d", 40, 24, 1, 1, 1, 1, FONT)
    tip:drawRect(8, 42, 50, 6, 1, 0.2, 0.6, 1)       -- carbs
    tip:drawRect(58, 42, 20, 6, 1, 1, 0.8, 0.2)      -- fat
    tip:drawRect(78, 42, 10, 6, 1, 1, 0.3, 0.3)      -- protein
    native:DrawText(FONT, "Mod rating", 8, 56, 0.5, 1, 0.5, 1)
    native:DrawTextRight(FONT, "12%", 200, 56, 1, 0.2, 0.2, 1)
    native:DrawValueRight(5, 200, 70, true)
    native:DrawProgressBar(8, 86, 100, 4, 0.5, 0, 1, 0, 1)
    local layout = native:beginLayout()
    local row = layout:addItem()
    row:setLabel("Protein quality:", 1, 1, 0.8, 1)
    row:setValue("High", 0.4, 1, 0.4, 1)
    layout:render(5, 130, native)
    native:endLayout(layout)
    tip.seenX = tip:getAbsoluteX()
end

local Lines = require "LootBox/TooltipLines"
local passed = 0
local function test(name, run)
    screen, f.now = {}, f.now + 10000
    run()
    passed = passed + 1
    print("PASS " .. name)
end

local function texts(section)
    local found = {}
    for _, call in ipairs(section.calls) do if call.text then found[#found + 1] = call.text end end
    return table.concat(found, "|")
end

test("what a mod draws is kept as it drew it, without its background, border or the item's name", function()
    local tip = newTip()
    local found = Lines.capture(tip, render)
    assert(#screen == 0, "nothing drawn while reading: " .. table.concat(screen, ", "))
    local section = found.drawing
    assert(section, "a section to draw")
    assert(texts(section) == "Stale|in 4d|Mod rating|12%|+5", texts(section))
    local rects = 0
    for _, call in ipairs(section.calls) do
        assert(call.method ~= "drawRectBorder", "the mod's border is the card's to draw")
        if call.method == "drawRect" then
            rects = rects + 1
            assert(call.args[3] < 220, "the mod's background is left out")
            assert(call.args[3] > 0, "nothing of no size")
        end
    end
    -- The accent bar, the three-part bar and the progress bar's track and fill; not the mark above the text.
    assert(rects == 6, rects)
    -- The accent bar starts where the text does (24), not where it was drawn from (4): 86 - 20 high.
    local accent = section.calls[1]
    assert(accent.method == "drawRect" and accent.args[2] == 24 and accent.args[4] == 66, accent.args[2] .. "," .. accent.args[4])
    -- Text keeps its colour and font: "Stale" in orange.
    local stale = section.calls[2]
    assert(stale.method == "drawText" and stale.args[4] == 1 and stale.args[5] == 0.6 and stale.args[8] == FONT)
    -- The tooltip object's text is drawn as the panel draws text, colour and font kept.
    local rating
    for _, call in ipairs(section.calls) do if call.text == "Mod rating" then rating = call end end
    assert(rating.method == "drawText" and rating.args[2] == 8 and rating.args[3] == 56 and rating.args[5] == 1 and rating.args[8] == FONT)
    -- DrawValueRight(5, x, y, true) is drawn by the game as "+5" in its good colour, against the right.
    local plus = section.calls[#section.calls - 2]
    assert(plus.text == "+5" and plus.method == "drawTextRight" and plus.args[5] > plus.args[4])
    -- Where it all sits: from the accent bar (2) and the first word (24) to the right edge of "12%" (200) and the feet (90).
    assert(section.x == 2 and section.y == 24 and section.w == 198 and section.h == 66, section.x .. "," .. section.y .. "," .. section.w .. "," .. section.h)
    -- A row written into the layout from Lua, which the layout then draws from Java: read from what was written.
    assert(#found.lines == 1 and found.lines[1].label == "Protein quality" and found.lines[1].text == "High")
    assert(tip.seenX == Lines.FAR, "a frame drawn at the panel's place on screen lands far off it")
end)

test("the card draws the section again where it puts it, every call shifted alike", function()
    local tip = newTip()
    local section = Lines.capture(tip, render).drawing
    local drawn = {}
    local panel = {}
    for _, name in ipairs({ "drawText", "drawTextRight", "drawRect", "drawTextureScaled" }) do
        panel[name] = function(_, ...) drawn[#drawn + 1] = { name = name, args = { ... } } end
    end
    Lines.replay(panel, section, 100, 300)
    assert(#drawn == #section.calls)
    -- The section's corner is (2, 24). "Stale" at (8, 24) goes to (106, 300); the bar at (8, 42) to (106, 318).
    assert(drawn[2].name == "drawText" and drawn[2].args[1] == "Stale" and drawn[2].args[2] == 106 and drawn[2].args[3] == 300)
    assert(drawn[4].name == "drawRect" and drawn[4].args[1] == 106 and drawn[4].args[2] == 318 and drawn[4].args[3] == 50)
    assert(drawn[2].args[5] == 0.6 and drawn[2].args[8] == FONT, "colour and font as drawn")
end)

test("afterwards the panel is where its owner put it and draws as before", function()
    local tip = newTip(300, 200)
    Lines.capture(tip, render)
    assert(tip.x == 300 and tip.y == 200 and tip.width == 0, "the render's moves were held back")
    assert(rawget(tip, "drawText") == nil and rawget(tip, "setX") == nil, "the panel's own methods are back")
    assert(tip:getAbsoluteX() == 300 and tip.tooltip.measuring == false and not Lines.active())
    render(tip)
    local drawn = table.concat(screen, ", ")
    assert(drawn:find("java:Apple", 1, true) and drawn:find("java:Mod rating", 1, true) and drawn:find("text:Stale", 1, true))
    assert(drawn:find("java-row:Protein quality:", 1, true) and not drawn:find("never while measuring", 1, true))
end)

test("another tooltip object drawing during a read draws as it always does", function()
    local tip, other = newTip(), newNative()
    local found = Lines.capture(tip, function(t)
        render(t)
        other:DrawText(FONT, "another tooltip's line", 5, 5, 1, 1, 1, 1)
    end)
    assert(not texts(found.drawing):find("another", 1, true))
    assert(screen[1] == "java:another tooltip's line", tostring(screen[1]))
end)

test("a read inside a read reads nothing and leaves the first whole", function()
    local tip, inner = newTip(), newTip()
    local nested
    local found = Lines.capture(tip, function(t)
        t:drawText("Before", 6, 10, 1, 1, 1, 1)
        nested = Lines.capture(inner, render)
        t:drawText("After", 6, 30, 1, 1, 1, 1)
    end)
    assert(nested.drawing == nil and texts(found.drawing) == "Before|After")
end)

test("a render that fails leaves the panel and the tooltip object as they were, and says so", function()
    local tip = newTip()
    tip.tooltip.measuring = true
    local ok = pcall(Lines.capture, tip, function(t) t:drawText("half", 1, 1, 1, 1, 1); error("broken") end)
    assert(not ok and not Lines.active() and rawget(tip, "drawText") == nil and rawget(tip, "setX") == nil)
    assert(tip.tooltip.measuring == true, "its measuring switch is as it was")
end)

test("each tooltip is read at most every half second, two tooltips at once each on their own", function()
    local a, b, renders = newTip(), newTip(), 0
    local function counted(t) renders = renders + 1; render(t) end
    -- Ten frames of both tooltips within 300 ms: one read each.
    for frame = 1, 10 do
        Lines.read(a, counted, 0)
        Lines.read(b, counted, 1)
        f.now = f.now + 30
    end
    assert(renders == 2, renders)
    f.now = f.now + 500
    Lines.read(a, counted, 0)
    assert(renders == 3)
    a.item = newTip().item
    Lines.read(a, counted, 0)
    assert(renders == 4, "another item is read at once")
end)

test("where the tooltip object cannot be kept to measuring, nothing is read and nothing rendered", function()
    package.loaded["LootBox/TooltipLines"] = nil
    local Fresh = require "LootBox/TooltipLines"
    local tip = newTip()
    tip.tooltip = setmetatable({}, { __index = { DrawText = methods.DrawText } })
    local rendered = false
    local found = Fresh.capture(tip, function() rendered = true end)
    assert(found.drawing == nil and #found.lines == 0 and not rendered)
    package.loaded["LootBox/TooltipLines"] = Lines
end)

test("the card puts the section under its own rows, widened to fit it, and the layout's rows as lines", function()
    package.loaded["LootBox/App"] = { preference = function() return true end }
    package.loaded["LootBox/Log"] = { guard = function(_, run, ...) return run(...) end }
    package.loaded["LootBox/ItemStats"] = {}
    package.loaded["LootBox/ItemCatalog"] = { call = function(item, method) return item[method] end }
    package.loaded["LootBox/ItemFormulas"] = {}
    local Card = require "LootBox/ItemCard"
    local model = { title = "Apple (Fresh)", groups = { { name = "Eating", rows = { { label = "Hunger", text = "-16" } } } } }
    local section = { calls = {}, x = 0, y = 0, w = 600, h = 80 }
    Card.withLines(model, { drawing = section, lines = {
        { label = "Apple" }, { label = "Hunger", text = "-16" }, { label = "Protein quality", text = "High" } } },
        { getDisplayName = "Apple" })
    local group = model.groups[2]
    assert(group and group.name == "From other mods" and #group.rows == 2)
    assert(group.rows[1].drawing == section and group.rows[2].label == "Protein quality")
    local layout = Card.layout(model)
    assert(layout.width >= 600 + 16, "the card is as wide as what the mod drew: " .. layout.width)
    local drawings = 0
    for _, column in ipairs(layout.columns) do
        for _, unit in ipairs(column) do if unit.drawing == section then drawings = drawings + 1; assert(unit.height == 82) end end
    end
    assert(drawings == 1)
    local plain = { title = "Rag", groups = {} }
    Card.withLines(plain, { lines = { { label = "Rag" } } })
    assert(#plain.groups == 0, "nothing new: no group")
end)

print(passed .. " tooltip line cases passed")
