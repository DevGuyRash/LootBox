-- Reading what other mods add to an item's tooltip without naming any: a Lua call
-- that draws text on the tooltip while it renders is noted, the game's own Java
-- drawing is kept to measuring, and nothing reaches the screen while reading.
package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path

local screen, real = {}, { measuring = false }
local f = { now = 1000 }
function getTimestampMs() return f.now end

-- The game's panel: its draw methods put things on the screen.
ISUIElement = {}
-- What the panel draws lands where the panel is: off screen when it is far to the left.
function ISUIElement.drawText(self, text, x, y)
    if (self.x or 0) + x > -1000 then screen[#screen + 1] = "panel:" .. text end
end
function ISUIElement.setX(self, v) self.x = v end
function ISUIElement.setY(self, v) self.y = v end
function ISUIElement.drawTextRight(_, text, x, y) screen[#screen + 1] = "panel-right:" .. text end
function ISUIElement.drawRect() screen[#screen + 1] = "rect" end

-- The game's tooltip object, as Lua sees it: methods on its class, which Lua calls
-- reach and Java's own calls do not. Java's draws are skipped while measuring.
local javaDraw = function(text) if not real.measuring then screen[#screen + 1] = "java:" .. text end end
local methods = {
    DrawText = function(_, font, text, x, y, r, g, b, a) javaDraw(text) end,
    DrawTextRight = function(_, font, text, x, y, r, g, b, a) javaDraw(text) end,
    DrawProgressBar = function() if not real.measuring then screen[#screen + 1] = "bar" end end,
    setMeasureOnly = function(_, value) real.measuring = value end,
    isMeasureOnly = function() return real.measuring end,
}
local native = setmetatable({}, { __index = methods })
-- A font is a game object (UIFont), not text.
local FONT = setmetatable({}, { __tostring = function() return "UIFont.Small" end })

-- What the game's own tooltip draws, from Java, bypassing the Lua-visible methods.
local function gameTooltip() javaDraw("Encumbrance 0.2"); javaDraw("Apple") end

local function newTip()
    local tip = setmetatable({ item = {}, tooltip = native, x = 10, y = 20 }, { __index = ISUIElement })
    function tip:getAbsoluteX() return 10 end
    function tip:getAbsoluteY() return 20 end
    return tip
end

-- A render as the game's, with mods drawing after it: one through the tooltip
-- object, one on the panel, one word by word.
local function render(tip)
    tip.tooltip:setMeasureOnly(true)
    gameTooltip()
    -- A mod that checks the switch draws nothing while measuring.
    if not tip.tooltip:isMeasureOnly() then tip.tooltip:DrawText(FONT, "never while measuring", 5, 1, 1, 1, 1, 1) end
    tip.tooltip:setMeasureOnly(false)
    tip:drawRect(0, 0, 100, 100)
    gameTooltip()
    tip.tooltip:DrawText(FONT, "Mod rating", 5, 40, 0.5, 1, 0.5, 1)
    tip.tooltip:DrawTextRight(FONT, "12%", 150, 40, 1, 0.2, 0.2, 1)
    tip.tooltip:DrawProgressBar(5, 50, 100, 4, 0.5, 1, 1, 1, 1)
    tip:drawText("Owned by you", 6, 60, 1, 0, 0, 1)
    tip:drawText("Fresh", 6, 80, 0, 1, 0, 1)
    tip:drawText("for", 40, 81, 0, 1, 0, 1)
    tip:drawText("3 days", 60, 80, 0, 1, 0, 1)
    tip.seenX = tip:getAbsoluteX()
    -- A mod that puts its own draw function on the panel, going around anything held there,
    -- after moving the panel where it wants it.
    tip:setX(300)
    tip.drawText = function(self, ...) return ISUIElement.drawText(self, ...) end
    tip:drawText("Drawn around the hold", 6, 100, 1, 1, 1, 1)
    tip.drawText = nil
end

local Lines = require "LootBox/TooltipLines"
local passed = 0
local function test(name, run)
    screen, real.measuring, f.now = {}, false, f.now + 10000
    Lines.forget()
    run()
    passed = passed + 1
    print("PASS " .. name)
end

test("what mods draw is read as lines, and nothing reaches the screen while reading", function()
    local tip = newTip()
    local lines = Lines.capture(tip, render)
    assert(#screen == 0, "nothing drawn while reading: " .. table.concat(screen, ", "))
    assert(#lines == 3, #lines)
    assert(lines[1].label == "Mod rating" and lines[1].text == "12%" and lines[1].labelColor.g == 1 and lines[1].valueColor.r == 1)
    assert(lines[2].label == "Owned by you" and lines[2].text == nil and lines[2].labelColor.r == 1)
    -- A sentence drawn a word at a time (a pixel off) is one line, in reading order.
    assert(lines[3].label == "Fresh for 3 days", lines[3].label)
    -- Anything drawn at the panel's place on screen is drawn far off it, and the panel stays there while the
    -- render tries to move it, so even drawing that goes around the hold reaches nothing on screen.
    assert(tip.seenX == Lines.FAR)
    assert(rawget(tip, "setX") == nil and rawget(tip, "drawText") == nil, "the panel's own methods are back")
end)

test("after reading, the tooltip and its object draw as before", function()
    local tip = newTip()
    Lines.capture(tip, render)
    assert(rawget(tip, "drawText") == nil and rawget(tip, "getAbsoluteX")() == 10, "the panel's own methods are back")
    tip:setX(10)
    assert(real.measuring == false and not Lines.active())
    render(tip)
    local drawn = table.concat(screen, ", ")
    assert(drawn:find("java:Apple", 1, true) and drawn:find("java:Mod rating", 1, true) and drawn:find("panel:Owned by you", 1, true))
    assert(not drawn:find("never while measuring", 1, true), "a mod that checks the switch still sees it")
end)

test("a render that fails leaves the tooltip as it was and says so", function()
    local tip = newTip()
    local ok = pcall(Lines.capture, tip, function(t) t:drawText("half", 1, 1, 1, 1, 1); error("broken") end)
    assert(not ok and not Lines.active() and rawget(tip, "drawText") == nil and real.measuring == false)
end)

test("an item's lines are read at most every half second", function()
    local tip, renders = newTip(), 0
    local function counted(t) renders = renders + 1; render(t) end
    local first = Lines.read(tip, counted, 0)
    assert(Lines.read(tip, counted, 0) == first and renders == 1)
    f.now = f.now + Lines.CACHE_MS
    Lines.read(tip, counted, 0)
    assert(renders == 2)
    tip.item = {}
    Lines.read(tip, counted, 0)
    assert(renders == 3, "another item is read at once")
end)

test("the card leaves out what it already says and the item's name, and keeps each line's colour", function()
    package.loaded["LootBox/App"] = { preference = function() return true end }
    package.loaded["LootBox/Log"] = { guard = function(_, run, ...) return run(...) end }
    package.loaded["LootBox/UIKit"] = { LINE = 10, FONT = "small", colors = {}, width = function(t) return #tostring(t or "") * 6 end,
        fit = function(t) return t end, wrap = function(t) return { t } end }
    package.loaded["LootBox/ItemStats"] = {}
    package.loaded["LootBox/ItemCatalog"] = {}
    package.loaded["LootBox/ItemFormulas"] = {}
    local Card = require "LootBox/ItemCard"
    package.loaded["LootBox/ItemCatalog"].call = function(item, method) return item[method] end
    local model = { title = "Apple (Fresh)", groups = { { name = "Eating", rows = { { label = "Hunger", text = "-16" } } } } }
    Card.withLines(model, {
        { label = "Apple" }, { label = "Apple (Fresh)" }, { label = "Hunger", text = "-16" },
        { label = "Mod rating", text = "12%", valueColor = { r = 1, g = 0, b = 0 } },
        { label = "Owned by you", labelColor = { r = 0, g = 1, b = 0 } },
        { label = "Owned by you", labelColor = { r = 0, g = 1, b = 0 } },
    }, { getDisplayName = "Apple" })
    local group = model.groups[2]
    assert(group and group.name == "From other mods" and #group.rows == 2)
    assert(group.rows[1].label == "Mod rating" and group.rows[1].text == "12%" and group.rows[1].valueTone.r == 1)
    assert(group.rows[2].plain and group.rows[2].text == "Owned by you" and group.rows[2].valueTone.g == 1)
    -- Laid out, each line of another mod's is one line on the card, never drawn again as a row.
    local layout = Card.layout(model)
    local count = 0
    for _, column in ipairs(layout.columns) do
        for _, unit in ipairs(column) do
            if (unit.line and unit.line.text == "Owned by you") or (unit.row and unit.row.text == "Owned by you") then count = count + 1 end
        end
    end
    assert(count == 1, "drawn " .. count .. " times")
    -- Nothing new: no group.
    local plain = { title = "Rag", groups = {} }
    Card.withLines(plain, { { label = "Rag" } })
    assert(#plain.groups == 0)
end)

print(passed .. " tooltip line cases passed")
