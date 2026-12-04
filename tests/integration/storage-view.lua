-- Labels on container titles, icons and tooltips, the line under an item's tooltip, and the marker.
-- Windows, buttons, tooltips and the world's answers are doubles; Describe and Labels are real.
if package then package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path end
next = nil -- Kahlua has none

local f
function getTimestampMs() return f.now end
function instanceof(object, class) return type(object) == "table" and object.class == class end
function getTextOrNull() return nil end
function getItemNameFromFullType(value) return (value:gsub("^Base%.", "")) end
function getSpecificPlayer(index) return f.players[index] end
function getCore() return {getScreenWidth = function() return 1000 end, getScreenHeight = function() return 600 end} end
Events = {}
for _, name in ipairs({"OnRefreshInventoryWindowContainers", "OnGameStart"}) do Events[name] = {Add = function(fn) Events[name].fn = fn end} end
Events.OnTick = {handlers = {}}
function Events.OnTick.Add(fn) table.insert(Events.OnTick.handlers, fn) end
function Events.OnTick.Remove(fn)
    for index, handler in ipairs(Events.OnTick.handlers) do if handler == fn then table.remove(Events.OnTick.handlers, index); return end end
end
local function tick()
    local now = {}
    for index, handler in ipairs(Events.OnTick.handlers) do now[index] = handler end
    for _, handler in ipairs(now) do handler() end
end
package.loaded["LootBox/Log"] = {guard = function(_, run, ...) return run(...) end}
package.loaded["LootBox/UIKit"] = {LINE = 10, FONT = "small", colors = setmetatable({}, {__index = function() return {r = 1, g = 1, b = 1, a = 1} end}),
    width = function(text) return #text * 10 end, fit = function(text, width) return text:sub(1, math.floor(width / 10)) end}
package.loaded["LootBox/App"] = {
    get = function(index) return f.apps[index] end, peek = function(index) return f.apps[index] end,
    category = function() end, preference = function(key) return f.preferences[key] ~= false end,
}
local function marker() return {
    addPlayerHomingPoint = function(_, player, x, y) f.marks[#f.marks + 1] = {player = player, x = x, y = y}; return f.marks[#f.marks] end,
    removePlayerHomingPoint = function(_, _, mark) mark.gone = true end} end
function getWorldMarkers() return f.markers end
ISToolTipInv = {render = function(tip) tip.rendered = (tip.rendered or 0) + 1 end}
-- The item card beside the tooltip has its own suite; here it only records being asked.
package.loaded["LootBox/ItemCard"] = {show = function(tip, owner)
        tip.cards = (tip.cards or 0) + 1; tip.cardOwner = owner
        if tip.cardFails then return nil end -- as Log.guard returns when drawing throws
        return true
    end,
    replaces = function(tip) return tip.cardReplaces == true end, mayReplace = function(tip) return tip.cardReplaces == true end,
    forget = function() end, install = function() end}
-- Reading other mods' lines has its own suite; here it only records being asked, with what the card is given.
package.loaded["LootBox/TooltipLines"] = {reset = function() end, active = function() return false end,
    read = function(tip) tip.linesRead = (tip.linesRead or 0) + 1; return {{label = "Theirs"}} end}
function getMouseX() return 200 end
function getMouseY() return 150 end
local View = require "LootBox/StorageView"
View.install()
Events.OnGameStart.fn()

local function container(kind, fields)
    local c = {kind = kind}
    for key, value in pairs(fields or {}) do c[key] = value end
    function c:getType() return self.kind end
    function c:getContainingItem() return self.item end
    function c:getParent() return self.parent end
    function c:getVehiclePart() end
    return c
end
local function fixture()
    f = {now = 100000, marks = {}, preferences = {}, labels = {}, details = {}}
    f.markers = marker()
    f.main = container("main")
    local square = {getX = function() return f.x or 0 end, getY = function() return 0 end, getZ = function() return 0 end}
    local player = {getInventory = function() return f.main end, getCurrentSquare = function() return square end}
    f.players = {[0] = player}
    local world = {graph = {matchesFilter = function() return f.wanted == true end}}
    function world:pass(run) return run() end
    function world:givenName(c) return f.details[c] and f.details[c].name end
    function world:owns(c) return c == f.main end
    function world:home() return f.home, f.placed, f.full end
    function world:describe() return {} end
    f.app = {player = player, world = world}
    function f.app:labels(c) return f.labels[c] or {} end
    function f.app:storageDetails(c) return f.details[c] or {} end
    function f.app:isKept() return f.kept == true end
    function f.app:isTypeKept() return false end
    function f.app:getChecklist() return {ids = {}, types = {}} end
    f.apps = {[0] = f.app}
    f.page = {player = 0, width = 600, backpacks = {}}
end
local function icon(c, name)
    local button = {inventory = c, name = name, tooltip = name, height = 40, draws = 0}
    function button:render() self.draws = self.draws + 1 end
    function button:drawRect() self.marked = true end
    f.page.backpacks[#f.page.backpacks + 1] = button
    return button
end
local function refresh(phase) Events.OnRefreshInventoryWindowContainers.fn(f.page, phase or "buttonsAdded") end
local function item(where)
    return {class = "InventoryItem", getContainer = function() return where or f.main end, getFullType = function() return "Base.Nails" end}
end
local passed = 0
local function test(name, run) fixture(); run(); passed = passed + 1; print("PASS " .. name) end

test("a labelled container says what belongs in it, in its title, tooltip and icon", function()
    local crate, plain = container("crate"), container("crate")
    f.labels[crate], f.details[crate] = {"type:Base.Nails", "native:Tool", "rest:"}, {name = "Workshop", order = "last"}
    local a, b, main = icon(crate, "Crate"), icon(plain, "Crate"), icon(f.main, "Inventory")
    refresh("end")
    assert(a.name == "Crate", "Only once the icons are there and before the window reads their names")
    refresh()
    assert(a.name == "Workshop: Nails, Tool +1" and b.name == "Crate" and main.name == "Inventory")
    assert(a.tooltip == "Workshop\nBelongs here: Nails, Tool, Anything else\nFilled when others are full")
    a:render(); b:render()
    assert(a.marked and not b.marked and a.draws == 1)
end)

test("an icon used again for another container loses the mark, and is wrapped once", function()
    local crate, plain = container("crate"), container("crate")
    f.labels[crate] = {"native:Tool"}
    local button = icon(crate, "Crate")
    refresh(); refresh()
    button:render()
    assert(button.draws == 1)
    button.inventory, button.name, button.marked = plain, "Crate", nil
    refresh()
    button:render()
    assert(not button.marked and button.name == "Crate")
end)

test("the window that shows a labelled bag says what belongs in it", function()
    local bag = container("bag", {item = {}})
    f.labels[bag] = {"native:Food"}
    f.page.title, f.page.inventoryPane = "Duffel", {inventory = bag}
    refresh("end")
    assert(f.page.title == "Duffel: Food")
end)

test("a bag keeps its own name, which the game compares, and a long title is cut", function()
    local bag, crate = container("bag", {item = {}}), container("crate")
    f.labels[bag], f.labels[crate] = {"native:Food"}, {"native:AVeryLongCategoryNameThatWouldRunOverTheButtons", "native:Tool"}
    local a, b = icon(bag, "Duffel"), icon(crate, "Crate")
    refresh()
    assert(a.name == "Duffel" and a.tooltip == "Duffel\nBelongs here: Food" and #b.name == 30)
end)

test("turned off, nothing is changed", function()
    local crate = container("crate")
    f.labels[crate], f.preferences.storageTitles = {"native:Tool"}, false
    local button = icon(crate, "Crate")
    refresh()
    assert(button.name == "Crate" and button.tooltip == "Crate" and not button.lootBoxLabelled)
end)

test("an item's tooltip says where it goes, that it is in its place, or that its place is full", function()
    f.home = {name = "Pantry", tiles = 12, container = {}}
    assert(View.lines(item())[1].text == "Goes to Pantry (12 tiles away)")
    f.home = {name = "Pantry", tiles = 1, container = {}}
    assert(View.lines(item())[1].text == "Goes to Pantry")
    f.home, f.full = nil, {name = "Pantry"}
    assert(View.lines(item())[1].text == "Goes to Pantry, which is full")
    f.full, f.placed = nil, true
    assert(View.lines(item())[1].text == "In its place")
    f.placed, f.kept = nil, true
    local lines = View.lines(item())
    assert(#lines == 1 and lines[1].text == "Keep")
    f.kept, f.wanted = nil, true
    assert(#View.lines(item()) == 0 and View.lines(item(container("crate")))[1].text == "On your loot list")
    f.preferences.storageTips, f.kept = false, true
    assert(#View.lines(item()) == 0)
end)

test("each player's tooltip answers from their own storage, and not at every frame", function()
    local asked, one = 0, item()
    function f.app.world:home() asked = asked + 1; return f.home end
    for _ = 1, 20 do View.lines(one, 0) end
    assert(asked == 1)
    assert(#View.lines(one, 1) == 0 and asked == 1, "A player without a session has no storage")
end)

test("lines are drawn under the tooltip, above it at the bottom of the screen, and not over a menu", function()
    f.home = {name = "Pantry", tiles = 1, container = {}}
    local tip = {item = item(), width = 100, height = 50, y = 100, boxes = {}, backgroundColor = {}, borderColor = {}}
    function tip:isVisible() return true end
    function tip:getAbsoluteX() return 10 end
    function tip:getAbsoluteY() return self.y end
    function tip:drawRect(x, y) self.boxes[#self.boxes + 1] = y end
    function tip:drawRectBorder() end
    function tip:drawText(text) self.text = text end
    ISContextMenu = {instance = {visibleCheck = false}}
    ISToolTipInv.render(tip)
    assert(tip.rendered == 1 and tip.boxes[1] == 50 and tip.text == "Goes to Pantry")
    assert(tip.cards == 1, "the item card is drawn with every tooltip")
    tip.y = 580
    ISToolTipInv.render(tip)
    assert(tip.boxes[2] == -18)
    ISContextMenu.instance.visibleCheck = true
    ISToolTipInv.render(tip)
    assert(#tip.boxes == 2)
    Events.OnGameStart.fn()
    ISContextMenu.instance.visibleCheck = false
    ISToolTipInv.render(tip)
    assert(#tip.boxes == 3, "The tooltip is wrapped once")
    tip.contextMenu = {}
    ISToolTipInv.render(tip)
    assert(#tip.boxes == 3, "A menu's own tooltip is left alone")
    tip.contextMenu, tip.y, tip.anchorBottomLeft = nil, 300, {}
    ISToolTipInv.render(tip)
    assert(tip.boxes[4] == -18, "A controller's tooltip hangs over the window")
    tip.anchorBottomLeft = nil
    -- Whose card it is, however the window that owns the tooltip names its player.
    local function owned(owner) tip.owner = owner; ISToolTipInv.render(tip); return tip.cardOwner end
    assert(owned(nil) == 0, "No owner: the first player")
    assert(owned({player = 1}) == 1, "An inventory pane keeps the player's number")
    assert(owned({playerNum = 2}) == 2, "The hotbar and equipped-item panel keep playerNum")
    local playerObject = {getPlayerNum = function() return 3 end}
    assert(owned({player = playerObject}) == 3, "The crafting window's item list keeps the player itself")
    assert(owned({player = {}, playerNum = 1}) == 1, "An unusable player field falls back to playerNum")
    assert(owned({player = {}}) == 0, "Anything else: the first player")
    tip.tooltip = {getCharacter = function() return playerObject end}
    assert(owned({image = true}) == 3, "An owner naming no player: the character the game's tooltip was given")
    tip.tooltip = nil
    if newproxy then -- Lua 5.1 only: a real userdata, as the game's player objects are
        local java = newproxy(true)
        getmetatable(java).__index = {getPlayerNum = function() return 2 end}
        assert(owned({player = java}) == 2, "A player object that is userdata")
    end
    tip.owner = nil
end)

test("where the card stands in for the tooltip, the tooltip is not drawn and the card goes where it would have been", function()
    f.home = {name = "Pantry", tiles = 1, container = {}}
    local tip = {item = item(), width = 100, height = 50, x = 0, y = 0, boxes = {}, backgroundColor = {}, borderColor = {},
        followMouse = true, cardReplaces = true}
    function tip:isVisible() return true end
    function tip:getX() return self.x end
    function tip:getY() return self.y end
    function tip:setX(v) self.x = v end
    function tip:setY(v) self.y = v end
    function tip:setWidth(v) self.width = v end
    function tip:setHeight(v) self.height = v end
    function tip:getAbsoluteX() return self.x end
    function tip:getAbsoluteY() return self.y end
    function tip:drawRect(x, y) self.boxes[#self.boxes + 1] = y end
    function tip:drawRectBorder() end
    function tip:drawText(text) self.text = text end
    ISContextMenu = {instance = {visibleCheck = false}}
    ISToolTipInv.render(tip)
    -- ISToolTipInv.render puts its tooltip 24 past the pointer and keeps it off the 48-pixel square around the pointer
    -- (adjustPositionToAvoidOverlap with x - 48, y - 48). The stand-in takes that spot with no size, so nothing sits
    -- under the pointer to take the hover, and tells the card to keep off the square.
    assert(not tip.rendered, "the game's tooltip is not drawn")
    assert(tip.linesRead == 1 and tip.lootBoxLines[1].label == "Theirs", "what other mods add is read for the card")
    assert(tip.cards == 1 and tip.x == 224 and tip.y == 174 and tip.width == 0 and tip.height == 0 and not tip.lootBoxUp)
    assert(tip.lootBoxLeft == -48 and tip.lootBoxAbove == -48)
    assert(tip.text == "Goes to Pantry", "LootBox's own lines still show")
    -- A tooltip its owner placed stays where it was put.
    tip.followMouse, tip.x, tip.y = false, 40, 60
    ISToolTipInv.render(tip)
    assert(tip.x == 40 and tip.y == 60 and tip.width == 0 and not tip.rendered and not tip.lootBoxUp)
    -- A controller's tooltip hangs above its window from the anchor; the card is told to hang too.
    tip.anchorBottomLeft = {x = 300, y = 400}
    ISToolTipInv.render(tip)
    assert(tip.x == 300 and tip.y == 400 and tip.lootBoxUp == true and not tip.rendered)
    tip.anchorBottomLeft, tip.followMouse = nil, true
    -- A card that fails to draw leaves the game's tooltip, not nothing.
    tip.cardFails = true
    ISToolTipInv.render(tip)
    assert(tip.rendered == 1, "the tooltip draws when the card cannot")
    tip.cardFails = nil
    -- Where the card cannot stand in, the game's tooltip draws as before, with the card beside it.
    local reads = tip.linesRead
    tip.cardReplaces, tip.width, tip.height = false, 100, 50
    ISToolTipInv.render(tip)
    assert(tip.rendered == 2 and not tip.lootBoxUp)
    assert(tip.linesRead == reads and tip.lootBoxLines == nil, "beside the tooltip, which shows them, they are neither read nor added")
end)

test("NeatUI draws the lines itself, unless another mod draws that tooltip without it", function()
    f.home = {name = "Pantry", tiles = 1, container = {}}
    View.hooked, NeatInventory = nil, {enabled = true, Tooltip = {extraLines = function() return {{text = "Worn"}} end}}
    local neat = true
    ISToolTipInv.render = function(tip) if neat then tip.lines = NeatInventory.Tooltip.extraLines(tip) end end
    View.hookTooltip()
    local tip = {item = item(), width = 100, height = 50, boxes = 0, backgroundColor = {}, borderColor = {}}
    function tip:isVisible() return true end
    function tip:getAbsoluteX() return 10 end
    function tip:getAbsoluteY() return 100 end
    function tip:drawRect() self.boxes = self.boxes + 1 end
    function tip:drawRectBorder() end
    function tip:drawText() end
    ISContextMenu = {}
    ISToolTipInv.render(tip)
    assert(#tip.lines == 2 and tip.lines[2].text == "Goes to Pantry" and tip.boxes == 0)
    neat = false
    ISToolTipInv.render(tip)
    assert(tip.boxes == 1)
    NeatInventory = nil
end)

test("show me marks the way, outlines what is loaded, and stops on arrival or after a while", function()
    local object = {}
    function object:setOutlineHighlight(_, on) self.on = on end
    function object:setOutlineHighlightCol() end
    local storage = {name = "Pantry", tiles = 12, point = {x = 12, y = 0, z = 1}, container = container("crate", {parent = object})}
    local ok, text = View.show(0, storage)
    assert(ok and text == "Pantry (12 tiles away), upstairs" and f.marks[1].x == 12 and object.on)
    View.tick()
    assert(not f.marks[1].gone)
    storage.point.z, f.x = 0, 11
    View.tick()
    assert(f.marks[1].gone and object.on, "The outline stays a moment to tell it from its neighbours")
    f.now = f.now + 5000
    View.tick()
    assert(not object.on)
    f.x = 0
    View.show(0, storage)
    View.show(0, storage)
    assert(f.marks[2].gone and not f.marks[3].gone, "One marker at a time")
    f.now = f.now + 20000
    View.tick()
    assert(f.marks[3].gone)
    ok, text = View.show(0, {name = "Pack", carried = true})
    assert(ok and text == "You are carrying Pack" and #f.marks == 3)
    assert(View.show(0, {name = "Truck", tiles = math.huge}) == nil)
end)

test("a mod that wraps the tooltip after LootBox and draws some itself still gets the card, once", function()
    f.home = nil
    local base = ISToolTipInv.render
    local tip = {item = item(), width = 100, height = 50, boxes = {}, backgroundColor = {}, borderColor = {}}
    function tip:isVisible() return true end
    function tip:getAbsoluteX() return 10 end
    function tip:getAbsoluteY() return 100 end
    function tip:drawRect() end
    function tip:drawRectBorder() end
    function tip:drawText() end
    ISContextMenu = {instance = {visibleCheck = false}}
    -- As a mod's own tooltip: drawn by the mod, without calling what it wraps.
    local wrapped = ISToolTipInv.render
    ISToolTipInv.render = function(self, ...) if self.full then self.fullDrawn = true; return end return wrapped(self, ...) end
    tip.full = true
    ISToolTipInv.render(tip)
    assert(tip.fullDrawn and (tip.cards or 0) == 0, "Before the first tick the mod's own tooltip hides the card")
    tick()
    ISToolTipInv.render(tip)
    assert(tip.cards == 1, "After it LootBox wraps outside the mod and draws the card")
    tip.full, tip.cards = nil, 0
    ISToolTipInv.render(tip)
    assert(tip.cards == 1, "A tooltip the mod passes on gets one card, not one per LootBox layer")
    assert(#Events.OnTick.handlers == 0, "The first tick looks once")
    Events.OnGameStart.fn()
    tick()
    local again = ISToolTipInv.render
    Events.OnGameStart.fn(); tick()
    assert(ISToolTipInv.render == again, "Already outermost: not wrapped again")
    ISToolTipInv.render = base
end)

test("LootBox's lines go past a box another mod draws below the tooltip, and the card past one wider than it", function()
    f.home = {name = "Pantry", tiles = 1, container = {}}
    local base = ISToolTipInv.render
    local tip = {item = item(), width = 100, height = 50, boxes = {}, backgroundColor = {}, borderColor = {}}
    function tip:isVisible() return true end
    function tip:getAbsoluteX() return 10 end
    function tip:getAbsoluteY() return 100 end
    function tip:drawRect(x, y) self.boxes[#self.boxes + 1] = y end
    function tip:drawRectBorder() end
    function tip:drawText() end
    ISContextMenu = {instance = {visibleCheck = false}}
    -- As a mod's supplement: its own box under the tooltip, 40 tall and 160 wide, without growing the tooltip.
    local wrapped = ISToolTipInv.render
    ISToolTipInv.render = function(self, ...) wrapped(self, ...); self:drawRect(0, self.height, 160, 40) end
    Events.OnGameStart.fn(); tick()
    ISToolTipInv.render(tip)
    assert(tip.boxes[1] == 50 and tip.boxes[2] == 90, "The mod's box at 50, LootBox's beneath it at 90: " .. table.concat(tip.boxes, ","))
    assert(tip.lootBoxRight == 160, "The card is told the mod's box reaches 160 to the right")
    assert(rawget(tip, "drawRect") ~= nil and tip.boxes[3] == nil)
    ISToolTipInv.render = base
end)

test("boxes are measured against the tooltip's final size, which can change while it renders", function()
    f.home = {name = "Pantry", tiles = 1, container = {}}
    local base = ISToolTipInv.render
    local tip = {item = item(), width = 100, height = 50, boxes = {}, backgroundColor = {}, borderColor = {}}
    function tip:isVisible() return true end
    function tip:getAbsoluteX() return 10 end
    function tip:getAbsoluteY() return 100 end
    function tip:drawRect(x, y) self.boxes[#self.boxes + 1] = y end
    function tip:drawRectBorder() end
    function tip:drawText() end
    ISContextMenu = {instance = {visibleCheck = false}}
    -- The game resizes the tooltip for its new item while it renders.
    local size = {100, 100}
    local wrapped = ISToolTipInv.render
    ISToolTipInv.render = function(self, ...) self.width, self.height = size[1], size[2]; return wrapped(self, ...) end
    Events.OnGameStart.fn(); tick()
    ISToolTipInv.render(tip)
    assert(tip.boxes[#tip.boxes] == 100, "Grown from 50 to 100: LootBox's lines start under it, at " .. tostring(tip.boxes[#tip.boxes]))
    -- A reused tooltip that shrinks and then has a box drawn under it by another mod.
    local inner = ISToolTipInv.render
    ISToolTipInv.render = function(self, ...) inner(self, ...); self:drawRect(0, self.height, 160, 40) end
    Events.OnGameStart.fn(); tick()
    size = {120, 50}
    tip.boxes = {}
    ISToolTipInv.render(tip)
    assert(tip.boxes[#tip.boxes] == 90, "Shrunk to 50 with a 40-tall box under it: LootBox's lines at 90, not " .. tostring(tip.boxes[#tip.boxes]))
    ISToolTipInv.render = base
end)

print(passed .. " storage view cases passed")
