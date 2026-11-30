-- Spotted finds in the loot window. The search manager, the zone records, the
-- forage and transfer actions, the action queue, menus and windows are doubles
-- written from the game's own sources; Spotted is real.
if package then package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path end
next = nil -- Kahlua has none

local f
local function list(values)
    local l = { values = values or {} }
    function l:size() return #self.values end
    function l:get(index) return self.values[index + 1] end
    function l:add(value) self.values[#self.values + 1] = value end
    return l
end
ArrayList = { new = function() return list() end }
function getTimestampMs() return f.now end
function instanceof(object, class)
    return type(object) == "table" and (class == "InventoryItem" and object.fullType ~= nil or class == "Food" and object.food == true)
end
local nextId = 0
local function item(fullType, food)
    nextId = nextId + 1
    local i = { id = nextId, fullType = fullType, food = food, poison = 0, detection = 0 }
    function i:getFullType() return self.fullType end
    function i:getDisplayName() return (self.fullType:gsub("^Base%.", "")) end
    function i:getPoisonPower() return self.poison end
    function i:setPoisonPower(v) self.poison = v end
    function i:getPoisonDetectionLevel() return self.detection end
    function i:setPoisonDetectionLevel(v) self.detection = v end
    return i
end
function instanceItem(fullType) return item(fullType, fullType:find("Berry") ~= nil) end
local function container(kind, carried)
    local c = { kind = kind, items = {}, carried = carried }
    function c:AddItem(i) self.items[#self.items + 1] = i; return i end
    function c:Remove(i) for k, v in ipairs(self.items) do if v == i then table.remove(self.items, k) return end end end
    function c:getMaxWeight() return 50 end
    function c:isInCharacterInventory() return self.carried == true end
    function c:isItemAllowed() return true end
    function c:setExplored(on) self.explored = on end
    return c
end
ItemContainer = { new = function(kind) return container(kind) end }
function getTexture(name) return name end
function getSpecificPlayer(index) return f.players[index] end
function getPlayerLoot(index) return f.loot end
Perks = { FromString = function(name) return name end }
forageSystem = { zoneIntersects = function(zone)
    if f.nearZones and f.nearZones[zone.id] ~= nil then return f.nearZones[zone.id] end
    return f.nearZone ~= false
end, catDefs = { Junk = { identifyCategoryPerk = "PlantScavenging", identifyCategoryLevel = 0 },
    Mushrooms = { identifyCategoryPerk = "PlantScavenging", identifyCategoryLevel = 6 } } }
ISSearchManager = { getManager = function(player) return player.manager end,
    spotIcon = function(self, icon) self.seenIcons[icon.iconID] = icon.iconID end,
    removeIcon = function(self, icon) self.forageIcons[icon.iconID] = nil end }
ISForageIcon = { new = function(_, m, record, zone)
    f.remade = (f.remade or 0) + 1
    return { iconID = record.id, iconClass = "forageIcon", zoneData = zone, player = m.index, itemList = record.itemList, itemType = record.itemType,
        itemObj = record.itemList:get(0), getGridSquare = function() return tile(record.x, record.y) end }
end }
ISForageAction = { new = function(_, character, id, data, target, itemType)
    return { Type = "ISForageAction", character = character, iconID = id, data = data, target = target, itemType = itemType }
end }
ISBaseTimedAction = {} -- the game's has no setOnComplete
function isClient() return f.client == true end
ISWalkToTimedAction = { new = function(_, character, square) return { Type = "ISWalkToTimedAction", character = character, square = square } end }
AdjacentFreeTileFinder = { Find = function(square) return { next = square } end }
function tile(x, y) return { x = x, y = y, getX = function() return x end, getY = function() return y end } end
ISTimedActionQueue = {
    getTimedActionQueue = function() return f.queue end,
    add = function(action) if not action.ignoreAction then f.queue.queue[#f.queue.queue + 1] = action end return f.queue end,
    addAfter = function(previous, action)
        for i, v in ipairs(f.queue.queue) do
            if v == previous then table.insert(f.queue.queue, i + 1, action) return f.queue, action end
        end
        return nil
    end,
}
ISInventoryTransferAction = { new = function(_, character, i, source, destination)
    return { Type = "ISInventoryTransferAction", item = i, source = source, destination = destination }
end }
ISInventoryPaneContextMenu = {
    createMenu = function() return "the game's menu" end,
    getContainers = function() return list({ f.main, f.crate, f.spotted }) end,
}
ISRecipeTooltip = { getContainers = function(self) self.containerList = list({ f.main, f.spotted }) end }
VehicleUtils = { getContainers = function() return { f.main, f.spotted, f.crate } end }
ISContextMenu = { get = function()
    local menu = { options = {} }
    function menu:addOption(name, target, fn, a) local o = { name = name, target = target, fn = fn, a = a }; self.options[#self.options + 1] = o; return o end
    return menu
end }
ISHotbar = { attachItem = function(self, item) self.attached = item end }
local handlers = {}
Events = setmetatable({}, { __index = function(t, name) local e = { Add = function(fn) handlers[name] = fn end }; rawset(t, name, e); return e end })
package.loaded["LootBox/Log"] = { guard = function(_, run, ...) return run(...) end }

local Spotted = require "LootBox/Spotted"
Spotted.install()
handlers.OnGameStart()

-- A find as the game keeps it: a zone record with the items it gives once spotted.
local function find(id, x, y, z, fullType, count, category)
    local items = {}
    for _ = 1, count do items[#items + 1] = instanceItem(fullType) end
    local record = { id = id, x = x, y = y, z = z or 0, itemType = fullType, catName = category or "Junk", itemList = list(items) }
    f.zone.forageIcons[id] = record
    return record
end
-- Its marker while search mode is on.
local function marker(record, identified, m)
    m = m or f.manager
    -- As after its first vision check: 2 tiles away, recognised within 5.
    m.forageIcons[record.id] = { iconID = record.id, iconClass = "forageIcon", zoneData = f.zone, identified = identified, player = m.index,
        distanceToPlayer = 2, identifyDistance = 5, onSquareDistance = 1.5, manager = m,
        itemList = record.itemList, itemType = record.itemType, itemObj = record.itemList:get(0),
        getGridSquare = function() return tile(record.x, record.y) end }
end
local function spot(record, identified, m)
    m = m or f.manager
    m.seenIcons[record.id] = record.id
    marker(record, identified ~= false, m)
end
local clock = 100000
local function fixture()
    clock = clock + 10000000 -- each case well after the last, whatever it waited
    f = { now = clock, walks = {}, queue = { queue = {} } }
    f.zone = { id = "Forest1", forageIcons = {} }
    forageData = { Forest1 = f.zone }
    f.manager = { index = 0, seenIcons = {}, forageIcons = {}, isSearchMode = true }
    f.main, f.crate = container("main", true), container("crate")
    f.bag = container("bag", true)
    f.perk = 3
    local function person(index, m)
        local player = { manager = m }
        function player:getPlayerNum() return index end
        function player:getX() return f.px or 100.5 end
        function player:getY() return 100.5 end
        function player:getZ() return 0 end
        function player:getCurrentSquare() return { canReachTo = function() return true end } end
        function player:isDead() return false end
        function player:getVehicle() return nil end
        function player:getInventory() return f.main end
        function player:getPerkLevel() return f.perk end
        return player
    end
    f.player = person(0, f.manager)
    f.second = person(1, { index = 1, seenIcons = {}, forageIcons = {}, isSearchMode = false })
    f.players = { [0] = f.player, [1] = f.second }
    f.buttons = {}
    f.page = { player = 0, onCharacter = false }
    function f.page:addContainerButton(c, texture, name, tip)
        local b = { inventory = c, texture = texture, name = name, tooltip = tip }
        f.buttons[#f.buttons + 1] = b
        return b
    end
    f.loot = { refreshes = 0, refreshBackpacks = function(self) self.refreshes = self.refreshes + 1 end }
    -- A new game run starts with no list for this player.
    Spotted.byPlayer = {}
end
local function refresh() f.buttons = {}; handlers.OnRefreshInventoryWindowContainers(f.page, "buttonsAdded") end
local function ids(finds) local r = {} for _, x in ipairs(finds) do r[#r + 1] = x.id end return table.concat(r, ",") end
local function types(c) local r = {} for _, i in ipairs(c.items) do r[#r + 1] = i.fullType end table.sort(r); return table.concat(r, ",") end

local passed = 0
local function test(name, run) fixture(); run(); passed = passed + 1; print("PASS " .. name) end

test("only what was spotted and recognised, still there, on this floor and within 20 tiles, nearest first", function()
    spot(find("near", 103, 100, 0, "Base.Stone", 1))       -- 3 tiles
    spot(find("far", 110, 100, 0, "Base.Nails", 3))        -- 10 tiles
    find("unspotted", 101, 100, 0, "Base.Twigs", 2)        -- never spotted
    marker(f.zone.forageIcons.unspotted, true)
    spot(find("away", 125, 100, 0, "Base.Rock", 1))        -- 25 tiles
    spot(find("upstairs", 101, 100, 1, "Base.Plank", 1))   -- another floor
    spot(find("unknown", 102, 100, 0, "Base.MushroomGeneric1", 2, "Mushrooms"), false) -- not recognised at level 3
    assert(ids(Spotted.finds(f.player)) == "near,far")
    f.perk = 6
    assert(ids(Spotted.finds(f.player)) == "unknown,near,far", "Recognised by skill as the game does")
end)

test("finds stay listed when search mode wipes its markers, and go when the game takes them away", function()
    spot(find("a", 104, 100, 0, "Base.Stone", 1))
    spot(find("b", 105, 100, 0, "Base.Nails", 2))
    Spotted.finds(f.player)
    f.manager.forageIcons, f.manager.isSearchMode = {}, false
    assert(ids(Spotted.finds(f.player)) == "a,b")
    f.zone.forageIcons.a = nil
    assert(ids(Spotted.finds(f.player)) == "b")
    f.manager.seenIcons.b = nil
    assert(ids(Spotted.finds(f.player)) == "")
end)

test("the loot window gets one Spotted section of copies, only while something is spotted", function()
    refresh()
    assert(#f.buttons == 0, "Nothing spotted, no section")
    local berries = find("berries", 103, 100, 0, "Base.BerryGeneric1", 3)
    berries.itemList:get(0).poison = 5
    berries.itemList:get(0).detection = 2
    spot(berries)
    spot(find("nails", 104, 100, 0, "Base.Nails", 2))
    refresh()
    assert(#f.buttons == 1 and f.buttons[1].name == "Spotted" and f.buttons[1].texture == "media/ui/Search_Icon_On.png")
    local list = f.buttons[1].inventory
    assert(Spotted.owns(list) and types(list) == "Base.BerryGeneric1,Base.BerryGeneric1,Base.BerryGeneric1,Base.Nails,Base.Nails")
    for _, copy in ipairs(list.items) do
        for i = 0, berries.itemList:size() - 1 do assert(copy ~= berries.itemList:get(i), "The game's own items stay where they are") end
    end
    local poisoned = 0
    for _, copy in ipairs(list.items) do if copy.poison == 5 and copy.detection == 2 then poisoned = poisoned + 1 end end
    assert(poisoned == 1, "A copy carries the same poison facts")
    local first = list.items[1]
    refresh()
    assert(list.items[1] == first and #list.items == 5, "Copies last while their find does")
    f.zone.forageIcons.nails = nil
    refresh()
    assert(types(list) == "Base.BerryGeneric1,Base.BerryGeneric1,Base.BerryGeneric1")
    f.page.onCharacter = true
    refresh()
    assert(#f.buttons == 0, "Never in the inventory window")
end)

test("taking a copy walks there and runs the game's forage action for the whole find, once", function()
    local nails = find("nails", 104, 100, 0, "Base.Nails", 3)
    spot(nails)
    refresh()
    local list = f.buttons[1].inventory
    local first = ISInventoryTransferAction:new(f.player, list.items[1], list, f.main)
    assert(first.Type == "ISForageAction" and first.iconID == "nails" and first.target == f.main and first.itemType == "Base.Nails")
    assert(#first.data == 3 and first.data[1].type == "Base.Nails")
    ISTimedActionQueue.add(first)
    assert(#f.queue.queue == 2 and f.queue.queue[1].Type == "ISWalkToTimedAction" and f.queue.queue[1].square.next.x == 104
        and f.queue.queue[2] == first, "Walks there first")
    local second = ISInventoryTransferAction:new(f.player, list.items[2], list, f.main)
    assert(second.ignoreAction == true, "The rest of the find comes with the first")
    ISTimedActionQueue.add(second)
    assert(#f.queue.queue == 2)
    second:setOnComplete(function() end)
    first:setOnComplete(function() error("no follow-up for a copy") end)
end)

test("a find goes into the bag it was dropped on, otherwise the main inventory", function()
    spot(find("stone", 103, 100, 0, "Base.Stone", 1))
    spot(find("rock", 106, 100, 0, "Base.Rock", 1))
    refresh()
    local list = f.buttons[1].inventory
    local stone, rock
    for _, i in ipairs(list.items) do if i.fullType == "Base.Stone" then stone = i else rock = i end end
    assert(ISInventoryTransferAction:new(f.player, stone, list, f.bag).target == f.bag)
    assert(ISInventoryTransferAction:new(f.player, rock, list, f.crate).target == f.main, "Finds are carried, as the game's pick-up does")
end)

test("after something queued first, it walks to the find whatever the distance now", function()
    spot(find("a", 101, 100, 0, "Base.Stone", 1))
    spot(find("b", 115, 100, 0, "Base.Rock", 1))
    refresh()
    local list = f.buttons[1].inventory
    ISTimedActionQueue.add(ISInventoryTransferAction:new(f.player, list.items[1], list, f.main))
    ISTimedActionQueue.add(ISInventoryTransferAction:new(f.player, list.items[2], list, f.main))
    local q = f.queue.queue
    -- The first find is a tile away with nothing queued, so no walk, as the game's walkAdj judges.
    assert(#q == 3 and q[1].Type == "ISForageAction" and q[2].Type == "ISWalkToTimedAction" and q[2].square.next.x == 115
        and q[3].Type == "ISForageAction" and q[3].iconID == "b")
end)

test("a forage action inserted after the current action keeps its walk just before it", function()
    spot(find("stone", 108, 100, 0, "Base.Stone", 1))
    refresh()
    local list = f.buttons[1].inventory
    local current, later = { Type = "Current" }, { Type = "Later" }
    f.queue.queue = { current, later }
    local action = ISInventoryTransferAction:new(f.player, list.items[1], list, f.main)
    ISTimedActionQueue.addAfter(current, action)
    local q = f.queue.queue
    assert(#q == 4 and q[1] == current and q[2].Type == "ISWalkToTimedAction" and q[3] == action and q[4] == later)
end)

test("a find whose marker search mode wiped gets it back to be picked up", function()
    spot(find("stone", 103, 100, 0, "Base.Stone", 2))
    refresh()
    local list = f.buttons[1].inventory
    f.manager.forageIcons, f.manager.isSearchMode = {}, false
    local action = ISInventoryTransferAction:new(f.player, list.items[1], list, f.main)
    assert(f.remade == 1 and f.manager.forageIcons.stone and action.Type == "ISForageAction" and #action.data == 2)
end)

test("nothing can be put into the list, and other transfers are the game's", function()
    spot(find("stone", 103, 100, 0, "Base.Stone", 1))
    refresh()
    local list = f.buttons[1].inventory
    local mine = item("Base.Hammer")
    assert(ISInventoryTransferAction:new(f.player, mine, f.main, list).ignoreAction == true)
    local plain = ISInventoryTransferAction:new(f.player, mine, f.main, f.crate)
    assert(plain.Type == "ISInventoryTransferAction" and plain.destination == f.crate)
end)

test("a copy's menu only picks up, and other menus are the game's", function()
    spot(find("nails", 103, 100, 0, "Base.Nails", 3))
    spot(find("stone", 105, 100, 0, "Base.Stone", 1))
    refresh()
    local list = f.buttons[1].inventory
    local nails = {}
    for _, i in ipairs(list.items) do if i.fullType == "Base.Nails" then nails[#nails + 1] = i end end
    -- The game passes a stack as a table whose first item repeats.
    local menu = ISInventoryPaneContextMenu.createMenu(0, false, { { items = { nails[1], nails[1], nails[2], nails[3] } } }, 10, 10)
    assert(#menu.options == 2 and menu.options[1].name == "Pick up Nails" and menu.options[2].name == "Pick up everything spotted")
    menu.options[2].fn(menu.options[2].target, menu.options[2].a)
    local forage = 0
    for _, a in ipairs(f.queue.queue) do if a.Type == "ISForageAction" then forage = forage + 1 end end
    assert(forage == 2, "One forage action for each find")
    assert(ISInventoryPaneContextMenu.createMenu(0, false, { item("Base.Hammer") }, 10, 10) == "the game's menu")
    assert(ISInventoryPaneContextMenu.createMenu(0, true, { nails[1] }, 10, 10) == "the game's menu")
end)

test("crafting, building and vehicle lists never see the list", function()
    spot(find("stone", 103, 100, 0, "Base.Stone", 1))
    refresh()
    f.spotted = f.buttons[1].inventory
    local seen = ISInventoryPaneContextMenu.getContainers(f.player)
    assert(seen:size() == 2 and seen:get(0) == f.main and seen:get(1) == f.crate)
    local tip = {}
    ISRecipeTooltip.getContainers(tip)
    assert(tip.containerList:size() == 1 and tip.containerList:get(0) == f.main)
    local parts = VehicleUtils.getContainers(0)
    assert(#parts == 2 and parts[1] == f.main and parts[2] == f.crate)
end)

test("split-screen players each have their own list and their own recognition", function()
    local nails = find("nails", 103, 100, 0, "Base.Nails", 2)
    local mushrooms = find("mushrooms", 104, 100, 0, "Base.MushroomGeneric1", 1, "Mushrooms")
    spot(nails)
    spot(mushrooms)
    Spotted.finds(f.player)
    f.manager.forageIcons, f.manager.isSearchMode = {}, false
    assert(ids(Spotted.finds(f.second)) == "", "Player 2 spotted nothing")
    assert(ids(Spotted.finds(f.player)) == "nails,mushrooms", "Player 2 looking does not take player 1's finds away")
    spot(mushrooms, false, f.second.manager)
    assert(ids(Spotted.finds(f.second)) == "", "Player 1 recognising a find does not recognise it for player 2")
end)

test("a game action that follows the pick-up and names a copy is left out", function()
    spot(find("shirt", 103, 100, 0, "Base.Tshirt_DefaultTEXTURE", 1))
    refresh()
    local list = f.buttons[1].inventory
    local copy = list.items[1]
    -- As the game's shift double-click on clothing does: a transfer, then wear it.
    ISTimedActionQueue.add(ISInventoryTransferAction:new(f.player, copy, list, f.main))
    ISTimedActionQueue.add({ Type = "ISWearClothing", character = f.player, item = copy })
    assert(#f.queue.queue == 2 and f.queue.queue[1].Type == "ISWalkToTimedAction" and f.queue.queue[2].Type == "ISForageAction")
    assert(ISTimedActionQueue.addAfter(f.queue.queue[2], { Type = "ISAttachItemHotbar", item = copy }) == nil)
    ISTimedActionQueue.add({ Type = "ISWearClothing", character = f.player, item = item("Base.Shirt") })
    assert(#f.queue.queue == 3, "Other actions are the game's")
end)

test("a marker search mode just made again is not yet proof the find was recognised", function()
    local mushrooms = find("mushrooms", 104, 100, 0, "Base.MushroomGeneric1", 1, "Mushrooms")
    spot(mushrooms)
    -- The game makes every new marker recognised at distance 0 until its vision check runs.
    f.manager.forageIcons.mushrooms.distanceToPlayer, f.manager.forageIcons.mushrooms.identifyDistance = 0, 0
    assert(ids(Spotted.finds(f.player)) == "")
    f.manager.forageIcons.mushrooms.distanceToPlayer, f.manager.forageIcons.mushrooms.identifyDistance = 9, 5
    assert(ids(Spotted.finds(f.player)) == "", "Too far to recognise, as the game decides")
end)

test("in multiplayer a find is let go once the server has dropped it", function()
    f.client = true
    spot(find("stone", 103, 100, 0, "Base.Stone", 1))
    assert(ids(Spotted.finds(f.player)) == "stone")
    -- Search mode off, and the player walks away from the zone.
    f.manager.forageIcons, f.manager.isSearchMode = {}, false
    f.nearZone, f.now = false, f.now + 50000
    assert(ids(Spotted.finds(f.player)) == "stone", "The server keeps it a minute after the player leaves")
    f.now = f.now + 10000
    f.nearZone = true
    assert(ids(Spotted.finds(f.player)) == "", "Coming back does not bring back what the server dropped")
    f.manager.isSearchMode = true
    spot(find("fresh", 104, 100, 0, "Base.Twigs", 2))
    assert(ids(Spotted.finds(f.player)) == "fresh", "What the server's new list holds is listed again")
end)

test("in multiplayer a find's freshness follows the zone the server keeps it under", function()
    f.client = true
    f.big = { id = "Big", forageIcons = {} }
    forageData.Big = f.big
    spot(find("stone", 103, 100, 0, "Base.Stone", 1))
    Spotted.pool(f.player, "Big", { stone = { x = 103, y = 100 } })
    Spotted.finds(f.player)
    f.manager.forageIcons, f.manager.isSearchMode = {}, false
    f.nearZones = { Forest1 = true, Big = false }
    for _ = 1, 2 do f.now = f.now + 40000; Spotted.tick() end
    assert(ids(Spotted.finds(f.player)) == "", "Near the client's zone but not the server's: the server dropped it")
end)

test("in multiplayer a marker still on screen does not keep a find the server dropped", function()
    f.client = true
    f.big = { id = "Big", forageIcons = {} }
    forageData.Big = f.big
    spot(find("stone", 103, 100, 0, "Base.Stone", 1))
    Spotted.pool(f.player, "Big", { stone = { x = 103, y = 100 } })
    Spotted.finds(f.player)
    f.nearZones = { Forest1 = true, Big = false }
    for _ = 1, 2 do f.now = f.now + 40000; Spotted.tick(); Spotted.finds(f.player) end
    assert(ids(Spotted.finds(f.player)) == "", "Search mode on, marker present, server zone far: dropped")
    assert(ids(Spotted.finds(f.player)) == "", "and it stays dropped")
    Spotted.pool(f.player, "Big", { stone = { x = 103, y = 100 } })
    assert(ids(Spotted.finds(f.player)) == "stone", "unless the server's list still holds it")
end)

test("in multiplayer standing near the find for minutes keeps it", function()
    f.client = true
    spot(find("stone", 103, 100, 0, "Base.Stone", 1))
    assert(ids(Spotted.finds(f.player)) == "stone")
    for _ = 1, 4 do f.now = f.now + 40000; Spotted.tick() end
    assert(ids(Spotted.finds(f.player)) == "stone")
end)

test("copies never reach the radio's boxes or a hotbar slot, and the icon has a menu of its own", function()
    spot(find("battery", 103, 100, 0, "Base.Battery", 1))
    refresh()
    local button = f.buttons[1]
    local copy = button.inventory.items[1]
    assert(button.inventory.explored == true and button.onRightMouseDown() == true and button.lootBoxLabelled == false)
    assert(ISTimedActionQueue.add({ Type = "ISDeviceBatteryAction", character = f.player, secondaryItem = copy }) == nil)
    assert(ISTimedActionQueue.add({ Type = "Other", character = f.player, items = { copy } }) == nil)
    assert(#f.queue.queue == 0)
    local hotbar = { chr = f.player }
    ISHotbar.attachItem(hotbar, copy, "Belt", 1)
    assert(not hotbar.attached and #f.queue.queue == 2 and f.queue.queue[2].Type == "ISForageAction", "Picked up, the slot left alone")
    local mine = item("Base.Hammer")
    ISHotbar.attachItem(hotbar, mine, "Belt", 1)
    assert(hotbar.attached == mine)
end)

test("walking out of range redraws the list even when the window itself does not", function()
    spot(find("stone", 103, 100, 0, "Base.Stone", 1))
    refresh()
    f.manager.forageIcons, f.manager.isSearchMode = {}, false
    f.now = f.now + 1000
    Spotted.tick()
    assert(f.loot.refreshes == 0, "Nothing changed")
    f.px, f.now = 130.5, f.now + 1000
    Spotted.tick()
    assert(f.loot.refreshes == 1, "The find is now 26 tiles away")
    f.now = f.now + 1000
    Spotted.tick()
    assert(f.loot.refreshes == 1, "A window that has not rebuilt its list is not asked again")
    refresh()
    assert(#f.buttons == 0)
end)

test("spotting or losing a find redraws the loot window once on the next tick", function()
    local record = find("stone", 103, 100, 0, "Base.Stone", 1)
    marker(record, true)
    refresh()
    ISSearchManager.spotIcon(f.manager, { iconID = "track", iconClass = "worldObject" })
    ISSearchManager.removeIcon(f.manager, { iconID = "elsewhere", iconClass = "forageIcon" })
    Spotted.tick()
    assert(f.loot.refreshes == 0, "Markers that are not listed finds change nothing")
    ISSearchManager.spotIcon(f.manager, f.manager.forageIcons.stone)
    ISSearchManager.removeIcon(f.manager, f.manager.forageIcons.stone)
    Spotted.tick()
    Spotted.tick()
    assert(f.loot.refreshes == 1)
end)

print(passed .. " spotted cases passed")
