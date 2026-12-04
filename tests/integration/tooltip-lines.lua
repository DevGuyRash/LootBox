-- Reading what other mods add to an item's tooltip without naming any: a Lua call
-- that draws text on the tooltip, or writes a row into its layout, while it
-- renders is noted; the game's own Java drawing is kept to measuring; nothing
-- reaches the screen while reading; and everything is as it was afterwards.
package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path

local screen = {}
local f = { now = 1000 }
function getTimestampMs() return f.now end

-- The game's panel. ISUIElement.setX keeps a top-level panel on screen, as the game's
-- does, so a panel cannot be hidden by moving it off screen.
ISUIElement = {}
function ISUIElement.drawText(self, text) screen[#screen + 1] = "panel:" .. text end
function ISUIElement.drawTextRight(self, text) screen[#screen + 1] = "panel-right:" .. text end
function ISUIElement.drawTextZoomed(self, text) screen[#screen + 1] = "panel-zoomed:" .. text end
function ISUIElement.drawRect() screen[#screen + 1] = "rect" end
function ISUIElement.setX(self, v) self.x = math.max(0, v) end
function ISUIElement.setY(self, v) self.y = math.max(0, v) end
function ISUIElement.setWidth(self, v) self.width = v end
function ISUIElement.setHeight(self, v) self.height = v end
function ISUIElement.getX(self) return self.x end
function ISUIElement.getY(self) return self.y end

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
    local tip = setmetatable({ item = {}, tooltip = newNative(), x = x or 300, y = y or 200, width = 0, height = 0 },
        { __index = ISUIElement })
    function tip:getAbsoluteX() return self.x end
    function tip:getAbsoluteY() return self.y end
    return tip
end

-- A render as the game's (it moves and sizes the panel, measures, then draws), with
-- mods adding to it in every way a mod can from Lua.
local function render(tip)
    local native = tip.tooltip
    tip:setX(24); tip:setY(24); tip:setWidth(200); tip:setHeight(100)
    native:setMeasureOnly(true)
    javaDraw(native, "Apple")
    if not native:isMeasureOnly() then native:DrawText(FONT, "never while measuring", 5, 1, 1, 1, 1, 1) end
    native:setMeasureOnly(false)
    tip:drawRect(0, 0, 100, 100)
    javaDraw(native, "Apple")
    native:DrawText(FONT, "Mod rating", 5, 40, 0.5, 1, 0.5, 1)
    native:DrawTextRight(FONT, "12%", 150, 40, 1, 0.2, 0.2, 1)
    native:DrawValueRight(5, 150, 50, true)
    native:DrawProgressBar(5, 60, 100, 4, 0.5, 1, 1, 1, 1)
    tip:drawText("Owned by you", 6, 70, 1, 0, 0, 1)
    tip:drawTextZoomed("Big", 6, 90, 2, 0, 1, 0, 1, FONT)
    tip:drawText("Fresh", 6, 110, 0, 1, 0, 1)
    tip:drawText("for", 40, 111, 1, 1, 1, 1)
    tip:drawText("3 days", 60, 110, 0, 1, 0, 1)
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

test("what mods draw or write into the layout is read as lines, and nothing reaches the screen while reading", function()
    local tip = newTip()
    local lines = Lines.capture(tip, render)
    assert(#screen == 0, "nothing drawn while reading: " .. table.concat(screen, ", "))
    local byLabel = {}
    for _, line in ipairs(lines) do byLabel[line.label] = line end
    assert(#lines == 6, #lines)
    assert(byLabel["Mod rating"].text == "12%" and byLabel["Mod rating"].labelColor.g == 1 and byLabel["Mod rating"].valueColor.r == 1)
    -- DrawValueRight(5, x, y, true) is drawn by the game as "+5" in its good colour.
    assert(byLabel["+5"] and byLabel["+5"].labelColor.g > byLabel["+5"].labelColor.r)
    assert(byLabel["Owned by you"].text == nil and byLabel["Owned by you"].labelColor.r == 1)
    -- drawTextZoomed takes a zoom before the colour: green, not the zoom read as red.
    assert(byLabel["Big"].labelColor.r == 0 and byLabel["Big"].labelColor.g == 1)
    -- A sentence drawn a word at a time (a pixel off) is one line, each word in its own colour.
    local fresh = byLabel["Fresh for 3 days"]
    assert(fresh and #fresh.spans == 3 and fresh.spans[1].color.g == 1 and fresh.spans[2].color.r == 1)
    -- A row written into the layout from Lua, which the layout then draws from Java: read from what was written.
    assert(byLabel["Protein quality"].text == "High" and byLabel["Protein quality"].valueColor.g == 1)
    assert(tip.seenX == Lines.FAR, "a frame drawn at the panel's place on screen lands far off it")
end)

test("afterwards the panel is where its owner put it and draws as before", function()
    local tip = newTip(300, 200)
    Lines.capture(tip, render)
    assert(tip.x == 300 and tip.y == 200 and tip.width == 0, "the render's moves were held back")
    assert(rawget(tip, "drawText") == nil and rawget(tip, "setX") == nil, "the panel's own methods are back")
    assert(tip:getAbsoluteX() == 300 and tip.tooltip.measuring == false and not Lines.active())
    render(tip)
    local drawn = table.concat(screen, ", ")
    assert(drawn:find("java:Apple", 1, true) and drawn:find("java:Mod rating", 1, true) and drawn:find("panel:Owned by you", 1, true))
    assert(drawn:find("java-row:Protein quality:", 1, true) and not drawn:find("never while measuring", 1, true))
end)

test("another tooltip object drawing during a read draws as it always does", function()
    local tip, other = newTip(), newNative()
    local lines = Lines.capture(tip, function(t)
        render(t)
        other:DrawText(FONT, "another tooltip's line", 5, 5, 1, 1, 1, 1)
    end)
    for _, line in ipairs(lines) do assert(line.label ~= "another tooltip's line") end
    assert(screen[1] == "java:another tooltip's line", tostring(screen[1]))
end)

test("a read inside a read reads nothing and leaves the first whole", function()
    local tip, inner = newTip(), newTip()
    local nested
    local lines = Lines.capture(tip, function(t)
        t:drawText("Before", 6, 10, 1, 1, 1, 1)
        nested = Lines.capture(inner, render)
        t:drawText("After", 6, 30, 1, 1, 1, 1)
    end)
    assert(#nested == 0 and #lines == 2 and lines[1].label == "Before" and lines[2].label == "After")
end)

test("a render that fails leaves the panel and the tooltip object as they were, and says so", function()
    local tip = newTip()
    tip.tooltip.measuring = true
    local ok = pcall(Lines.capture, tip, function(t) t:drawText("half", 1, 1, 1, 1, 1); error("broken") end)
    assert(not ok and not Lines.active() and rawget(tip, "drawText") == nil and rawget(tip, "setX") == nil)
    assert(tip.tooltip.measuring == true, "its measuring switch is as it was")
end)

test("each tooltip's lines are read at most every half second, two tooltips at once each on their own", function()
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
    a.item = {}
    Lines.read(a, counted, 0)
    assert(renders == 4, "another item is read at once")
end)

test("where the tooltip object cannot be kept to measuring, nothing is read and nothing rendered", function()
    package.loaded["LootBox/TooltipLines"] = nil
    local Fresh = require "LootBox/TooltipLines"
    local tip = newTip()
    tip.tooltip = setmetatable({}, { __index = { DrawText = methods.DrawText } })
    local rendered = false
    local lines = Fresh.capture(tip, function() rendered = true end)
    assert(#lines == 0 and not rendered)
    package.loaded["LootBox/TooltipLines"] = Lines
end)

test("the card leaves out what it already says and the item's name, and keeps each line's colours", function()
    package.loaded["LootBox/App"] = { preference = function() return true end }
    package.loaded["LootBox/Log"] = { guard = function(_, run, ...) return run(...) end }
    package.loaded["LootBox/UIKit"] = { LINE = 10, FONT = "small", colors = {}, width = function(t) return #tostring(t or "") * 6 end,
        fit = function(t) return t end, wrap = function(t) return { t } end }
    package.loaded["LootBox/ItemStats"] = {}
    package.loaded["LootBox/ItemCatalog"] = { call = function(item, method) return item[method] end }
    package.loaded["LootBox/ItemFormulas"] = {}
    local Card = require "LootBox/ItemCard"
    local model = { title = "Apple (Fresh)", groups = { { name = "Eating", rows = { { label = "Hunger", text = "-16" } } } } }
    local green, white = { r = 0, g = 1, b = 0 }, { r = 1, g = 1, b = 1 }
    Card.withLines(model, {
        { label = "Apple" }, { label = "Apple (Fresh)" }, { label = "Hunger", text = "-16" },
        { label = "Mod rating", text = "12%", valueColor = { r = 1, g = 0, b = 0 } },
        { label = "Fresh for 3 days", labelColor = green,
            spans = { { text = "Fresh", color = green }, { text = "for", color = white }, { text = "3 days", color = green } } },
    }, { getDisplayName = "Apple" })
    local group = model.groups[2]
    assert(group and group.name == "From other mods" and #group.rows == 2)
    assert(group.rows[1].label == "Mod rating" and group.rows[1].text == "12%" and group.rows[1].valueTone.r == 1)
    assert(group.rows[2].plain and group.rows[2].text == "Fresh for 3 days")
    -- Laid out, each line of another mod's is one line on the card, never drawn again as a row, its words in their colours.
    local layout = Card.layout(model)
    local found, rows = nil, 0
    for _, column in ipairs(layout.columns) do
        for _, unit in ipairs(column) do
            if unit.line and unit.line.text == "Fresh for 3 days" then found = unit.line end
            if unit.row and unit.row.text == "Fresh for 3 days" then rows = rows + 1 end
        end
    end
    assert(found and rows == 0 and found.spans[2].color == white)
    local plain = { title = "Rag", groups = {} }
    Card.withLines(plain, { { label = "Rag" } })
    assert(#plain.groups == 0, "nothing new: no group")
end)

print(passed .. " tooltip line cases passed")
