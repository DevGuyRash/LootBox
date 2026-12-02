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
    function i:getID() return self.id end
    function i:getContainer() return self.container end
    function i:getWorldItem() return self.world end
    function i:getAge() return self.age or 0 end
    function i:setAge(v) self.age = v end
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
    function c:AddItem(i)
        self.items[#self.items + 1] = i
        i.container = self
        if self.kind == "LootBoxSpotted" then i.inSpotted = true end
        return i
    end
    function c:Remove(i) for k, v in ipairs(self.items) do if v == i then table.remove(self.items, k) return end end end
    function c:isInCharacterInventory() return self.carried == true end
    function c:getMaxWeight() return 50 end
    function c:getItems() return list(self.items) end
    function c:isInCharacterInventory() return self.carried == true end
    function c:isItemAllowed() return true end
    function c:isInCharacterInventory() return self.carried == true end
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
AdjacentFreeTileFinder = { Find = function(square)
    local t = tile(square.x - 1, square.y)
    t.next = square
    return t
end }
-- A tile: free unless walled in; a wall stands between two tiles when f.walls names either side.
function tile(x, y)
    local t = { x = x, y = y, z = 0 }
    function t:getX() return self.x end
    function t:getY() return self.y end
    function t:getZ() return self.z end
    function t:isFree() return not (f.walls and f.walls[self.x .. "," .. self.y] == "solid") end
    function t:getWorldObjects() return list(self.x == 100 and self.y == 100 and f.ground or nil) end
    function t:isBlockedTo(other)
        local w = f.walls or {}
        return w[self.x .. "," .. self.y .. ">" .. other.x .. "," .. other.y] or w[other.x .. "," .. other.y .. ">" .. self.x .. "," .. self.y] or false
    end
    return t
end
function getCell() return { getGridSquare = function(_, x, y) return tile(x, y) end,
    getDrag = function() return f.drag end, setDrag = function(_, drag) f.drag = drag end } end
HaloTextHelper = { addBadText = function(_, text) f.said = text end }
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
ISInventoryTransferAction = { setAllowMissingItems = function() end, setOnComplete = function() end, new = function(_, character, i, source, destination)
    return { Type = "ISInventoryTransferAction", item = i, source = source, destination = destination,
        setOnComplete = function(self, fn) self.onComplete = fn end, setAllowMissingItems = function() end }
end }
-- A context menu as the game's: rows with a handler, a target and params,
-- submenus, and rows added on top.
local function contextMenu()
    local menu = { options = {}, numOptions = 1, subs = {} }
    function menu:addOption(name, target, onSelect, p1, p2, p3)
        local o = { name = name, target = target, onSelect = onSelect, param1 = p1, param2 = p2, param3 = p3, id = self.numOptions }
        self.options[#self.options + 1] = o
        self.numOptions = self.numOptions + 1
        return o
    end
    function menu:addOptionOnTop(name, target, onSelect, p1)
        local o = self:addOption(name, target, onSelect, p1)
        table.remove(self.options)
        table.insert(self.options, 1, o)
        return o
    end
    function menu:getSubMenu(id) return self.subs[id] end
    function menu:calcHeight() end
    function menu:calcWidth() return 0 end
    function menu:setWidth() end
    return menu
end
-- The game's own item menu, as far as these rows go: a row on the selected
-- items (as the pane passes them), one on a single item in a list, a submenu,
-- and another mod's row on the container the items lie in.
-- As the game's rows do with an item the player does not carry: move it into
-- the inventory first, then queue what the row is for, naming the item.
local function inHand(player, item)
    if item.container ~= f.main then
        ISTimedActionQueue.add(ISInventoryTransferAction:new(getSpecificPlayer(player), item, item.container, f.main))
    end
end
local function actual(items)
    local result = {}
    for _, entry in ipairs(items) do
        if type(entry) == "table" and entry.items then
            for i = 2, #entry.items do result[#result + 1] = entry.items[i] end
        else result[#result + 1] = entry end
    end
    return result
end
-- A game object that stands for an item, like ISFluidContainer (userdata in the game).
function wrapper(item) return setmetatable({}, { __index = { getOwner = function() return item end } }) end
local function gameMenu(player, isInPlayerInventory, items)
    f.gameMenus = (f.gameMenus or 0) + 1
    local menu = contextMenu()
    local first = items[1]
    if type(first) == "table" and first.items then first = first.items[1] end
    -- Eat the first item; the eating itself is an action that names it.
    menu:addOption("Eat", items, function(chosen, who)
        local item = actual(chosen)[1]
        local from = item.container
        -- As the game with a mask on: take it off first, wear it again after.
        if f.mask then ISTimedActionQueue.add({ Type = "TakeOffMask", character = getSpecificPlayer(who), mask = f.mask }) end
        inHand(who, item)
        local queued = ISTimedActionQueue.add({ Type = "ISEatFoodAction", character = getSpecificPlayer(who), item = item })
        -- As the game: what is left goes back where it came from.
        if from ~= f.main then
            local back = ISInventoryTransferAction:new(getSpecificPlayer(who), item, f.main, from)
            back:setAllowMissingItems(true)
            ISTimedActionQueue.add(back)
        end
        if queued then
            f.ate = { item = item, who = who }
            f.eats = f.eats or {}
            f.eats[#f.eats + 1] = item
        end
    end, player)
    -- Use all: every item taken in hand, then one action naming each.
    menu:addOption("Use all", items, function(chosen, who)
        for _, item in ipairs(actual(chosen)) do
            inHand(who, item)
            if ISTimedActionQueue.add({ Type = "UseAction", character = getSpecificPlayer(who), item = item }) then
                f.used = f.used or {}
                f.used[#f.used + 1] = item
            end
        end
    end, player)
    -- Mark unwanted: changes the items themselves, queueing nothing.
    menu:addOption("Mark unwanted", items, function(chosen) for _, item in ipairs(actual(chosen)) do item.unwanted = true end end)
    -- Attach to a hotbar slot.
    menu:addOption("Attach", items, function(chosen, who) ISHotbar.attachItem(f.hotbar, actual(chosen)[1], "Belt", 1) end, player)
    -- A row that keeps its item to itself and acts on it: take it in hand, read it.
    menu:addOption("Read it", nil, function()
        inHand(player, first)
        if ISTimedActionQueue.add({ Type = "ReadAction", character = getSpecificPlayer(player), item = first }) then f.read = first end
    end)
    -- Placing several items not carried is a submenu row that is gone once they are carried (as the game's).
    if not isInPlayerInventory then
        menu:addOption("Place One", items, function(chosen, who) getCell():setDrag({ item = actual(chosen)[1] }, who) end, player)
    end
    -- The fluid panel: an action holding a wrapper of the item, as the game's.
    menu:addOption("Fluid info", items, function(chosen, who)
        local item = actual(chosen)[1]
        if ISTimedActionQueue.add({ Type = "ISFluidPanelAction", character = getSpecificPlayer(who), fluid = wrapper(item) }) then f.fluidOf = item end
    end, player)
    -- Rename: opens a window on the item.
    menu:addOption("Rename", items, function(chosen) f.renaming = window(actual(chosen)[1]) end)
    -- Place Item: starts a placing cursor with the item.
    menu:addOption("Place it", nil, function() getCell():setDrag({ item = first }, player) end)
    -- A row made to work on the items as they are (as LootBox's Select amount).
    local pick = menu:addOption("Highlight", nil, function() f.highlighted = first; getCell():setDrag(nil, player) end)
    pick.lootBoxOnCopies = true
    -- A grab that also queues something of its own, not about the item.
    menu:addOption("Grab and wave", items, function(chosen, who)
        inHand(who, actual(chosen)[1])
        ISTimedActionQueue.add({ Type = "Wave", character = getSpecificPlayer(who) })
    end, player)
    -- Grab one: only a move, of the first item.
    menu:addOption("Grab one", items, function(chosen, who) inHand(who, actual(chosen)[1]) end, player)
    local more = menu:addOption("More")
    local sub = contextMenu()
    more.subOption = 7
    menu.subs[7] = sub
    -- Inspect: take it in hand, then open a window on it once that is done.
    sub:addOption("Inspect", player, function(who, listed)
        local item = listed:get(0)
        if item.container ~= f.main then
            local action = ISInventoryTransferAction:new(getSpecificPlayer(who), item, item.container, f.main)
            action:setOnComplete(function() f.inspected = item end)
            ISTimedActionQueue.add(action)
        else f.inspected = item end
    end, list({ first }))
    menu:addOption("Label this container", first.container or f.labelTarget, function() f.labelled = true end)
    -- A row that keeps what it acts on to itself, as LootBox's own rows do.
    menu:addOption("Keep this one", nil, function()
        if lootBoxKeep(first) then return end
        f.kept = { item = first, carried = isInPlayerInventory }
    end)
    menu:addOption("Header")
    return menu
end
ISInventoryPaneContextMenu = {
    createMenu = function(player, isInPlayerInventory, items)
        if f.paused then return nil end
        if f.buildFails and not isInPlayerInventory then error("a mod's menu code failed on the copy") end
        if type(items[1]) == "table" and not items[1].items and not items[1].fullType then return "the game's menu" end
        for _, entry in ipairs(items) do
            local one = type(entry) == "table" and entry.items and entry.items[1] or entry
            if one.inSpotted and not isInPlayerInventory then return gameMenu(player, isInPlayerInventory, items) end
            if isInPlayerInventory and one.container == f.main and f.realMenus then f.rebuilt = (f.rebuilt or 0) + 1; return gameMenu(player, isInPlayerInventory, items) end
        end
        return "the game's menu"
    end,
    getContainers = function() return list({ f.main, f.crate, f.spotted }) end,
}
ISRecipeTooltip = { getContainers = function(self) self.containerList = list({ f.main, f.spotted }) end }
VehicleUtils = { getContainers = function() return { f.main, f.spotted, f.crate } end }
ISContextMenu = { get = function() return contextMenu() end }
ISHotbar = { attachItem = function(self, item) self.attached = item end }
local handlers = {}
Events = setmetatable({}, { __index = function(t, name) local e = { Add = function(fn) handlers[name] = fn end }; rawset(t, name, e); return e end })
package.loaded["LootBox/Log"] = { guard = function(_, run, ...) return run(...) end, trace = function() end, fault = function(_, site, err) if not f.quietFaults then error(tostring(site) .. ": " .. tostring(err)) end end }

function getPlayerContextMenu() return { isAnyVisible = function() return f.menuOpen == true end } end
ISMouseDrag = {}
-- LootBox's own per-item rows, as App answers them: asking first whether the item is a copy being tried.
local App = {}
package.loaded["LootBox/App"] = App
function lootBoxKeep(item)
    if App.standIn and App.standIn(item, lootBoxKeep) then return true end
    f.keptIds = f.keptIds or {}
    f.keptIds[#f.keptIds + 1] = item
end
-- A window, as ISUIElement's: shown once added.
ISUIElement = { addToUIManager = function(self) f.windows = f.windows or {}; f.windows[self] = true end,
    removeFromUIManager = function(self) if f.windows then f.windows[self] = nil end end }
function window(item)
    local w = setmetatable({ Type = "ISTextBox", item = item }, { __index = ISUIElement })
    w:addToUIManager()
    return w
end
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
        function player:getCurrentSquare()
            local here = tile(math.floor(self:getX()), math.floor(self:getY()))
            function here:canReachTo() return true end
            return here
        end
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

test("each forage category uses its own recognition perk and threshold", function()
    forageSystem.catDefs.Other = { identifyCategoryPerk = "Woodwork", identifyCategoryLevel = 6 }
    function f.player:getPerkLevel(perk) return perk == "Woodwork" and 7 or 3 end
    spot(find("junk", 101, 100, 0, "Base.Nails", 1, "Junk"), false)
    spot(find("mushroom", 102, 100, 0, "Base.MushroomGeneric1", 1, "Mushrooms"), false)
    spot(find("other", 103, 100, 0, "Base.Twigs", 1, "Other"), false)
    assert(ids(Spotted.finds(f.player)) == "junk,other")
    forageSystem.catDefs.Other = nil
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
    assert(#f.queue.queue == 2 and f.queue.queue[1].Type == "ISWalkToTimedAction" and f.queue.queue[1].square.x == 103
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
    assert(#q == 3 and q[1].Type == "ISForageAction" and q[2].Type == "ISWalkToTimedAction" and q[2].square.x == 114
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

test("a find behind a wall is reached from a free side, or the player is told it cannot be", function()
    spot(find("stone", 101, 100, 0, "Base.Stone", 1))
    refresh()
    local copy = f.buttons[1].inventory.items[1]
    -- The player stands one tile away, but a wall runs between.
    f.walls = { ["101,100>100,100"] = true }
    local action = ISInventoryTransferAction:new(f.player, copy, f.buttons[1].inventory, f.main)
    ISTimedActionQueue.add(action)
    local q = f.queue.queue
    assert(q[1].Type == "ISWalkToTimedAction" and not (q[1].square.x == 100 and q[1].square.y == 100), "Walks round to an open side")
    assert(not q[1].square:isBlockedTo(tile(101, 100)))
    f.queue.queue = {}
    f.now = f.now + 5000
    -- Walled in on every side.
    f.walls = {}
    for dx = -1, 1 do for dy = -1, 1 do
        if dx ~= 0 or dy ~= 0 then f.walls[(101 + dx) .. "," .. (100 + dy) .. ">101,100"] = true end
    end end
    local refused = ISInventoryTransferAction:new(f.player, copy, f.buttons[1].inventory, f.main)
    assert(refused.ignoreAction == true and f.said == "Cannot reach that find")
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

local function row(menu, name)
    for _, o in ipairs(menu.options) do if o.name == name then return o end end
    for _, sub in pairs(menu.subs) do for _, o in ipairs(sub.options) do if o.name == name then return o end end end
end
local function choose(menu, name) local o = row(menu, name); o.onSelect(o.target, o.param1, o.param2) end
local function forages()
    local ids = {}
    for _, a in ipairs(f.queue.queue) do if a.Type == "ISForageAction" then ids[#ids + 1] = a.iconID end end
    table.sort(ids)
    return table.concat(ids, ",")
end

test("a copy's menu is the game's own under two rows of its own, without rows on the list itself", function()
    spot(find("nails", 103, 100, 0, "Base.Nails", 3))
    spot(find("stone", 105, 100, 0, "Base.Stone", 1))
    refresh()
    local list = f.buttons[1].inventory
    local nails = {}
    for _, i in ipairs(list.items) do if i.fullType == "Base.Nails" then nails[#nails + 1] = i end end
    -- The game passes a stack as a table whose first item repeats.
    local menu = ISInventoryPaneContextMenu.createMenu(0, false, { { items = { nails[1], nails[1], nails[2], nails[3] } } }, 10, 10)
    local names = {}
    for _, o in ipairs(menu.options) do names[#names + 1] = o.name end
    assert(table.concat(names, ",") == "Pick up Nails,Pick up everything spotted,Eat,Use all,Mark unwanted,Attach,Read it,Place One,Fluid info,Rename,Place it,Highlight,Grab and wave,Grab one,More,Keep this one,Header", table.concat(names, ","))
    assert(menu.subs[7].options[1].name == "Inspect", "Submenus are kept")
    menu.options[2].onSelect(menu.options[2].target, menu.options[2].param1)
    assert(forages() == "nails,stone", "One forage action for each find")
    assert(ISInventoryPaneContextMenu.createMenu(0, false, { item("Base.Hammer") }, 10, 10) == "the game's menu")
    assert(ISInventoryPaneContextMenu.createMenu(0, true, { nails[1] }, 10, 10) == "the game's menu")
    f.paused = true
    assert(ISInventoryPaneContextMenu.createMenu(0, false, { nails[1] }, 10, 10) == nil, "No menu while paused, as the game")
end)

-- The pick-up lands: the forage actions leave the queue and the game's items
-- are carried (the record's own items, as in single player).
local function land(record)
    local q = f.queue.queue
    for i = #q, 1, -1 do if q[i].iconID == record.id or q[i].Type == "ISWalkToTimedAction" then table.remove(q, i) end end
    for i = 0, record.itemList:size() - 1 do f.main:AddItem(record.itemList:get(i)) end
    f.zone.forageIcons[record.id] = nil
end

-- Two finds of one kind shown as one stack, as the game groups them.
local function twoFinds()
    local a = find("a", 103, 100, 0, "Base.Twigs", 2)
    local b = find("b", 107, 100, 0, "Base.Twigs", 3)
    spot(a); spot(b)
    refresh()
    local copies = f.buttons[1].inventory.items
    local stack = { copies[1] }
    for _, c in ipairs(copies) do stack[#stack + 1] = c end
    return a, b, ISInventoryPaneContextMenu.createMenu(0, false, { { items = stack } }, 10, 10)
end

test("a row that only moves things picks up only the finds it moves, and nothing more happens", function()
    local a, b, menu = twoFinds()
    choose(menu, "Grab one")
    assert(forages() == "a", "Grab one on a stack of two finds picks up the first find only")
    land(a)
    for _ = 1, 3 do f.now = f.now + 2000; Spotted.tick() end
    assert(forages() == "" and f.zone.forageIcons.b, "The second find stays where it is")
end)

test("a row that acts on what it took picks up only that find, then does it with the real item", function()
    local a, b, menu = twoFinds()
    choose(menu, "Eat")
    assert(f.ate == nil, "Nothing is eaten before the find is picked up")
    assert(forages() == "a", "Only the find of the first item")
    Spotted.tick()
    assert(f.ate == nil, "Still picking up")
    land(a)
    Spotted.tick()
    assert(f.ate and f.ate.item == a.itemList:get(0) and f.ate.who == 0)
    assert(f.zone.forageIcons.b, "The other find stays")
end)

test("a row that acts on every item picks up every find, then acts on each real item", function()
    local a, b, menu = twoFinds()
    choose(menu, "Use all")
    assert(forages() == "a,b" and f.used == nil)
    land(a); land(b)
    Spotted.tick()
    assert(f.used and #f.used == 5)
    for _, u in ipairs(f.used) do assert(not u.inSpotted, "Only real items") end
end)

test("a row that wanted something after the move does it once the real item is there", function()
    local stone = find("stone", 103, 100, 0, "Base.Stone", 1)
    spot(stone)
    refresh()
    local copy = f.buttons[1].inventory.items[1]
    local menu = ISInventoryPaneContextMenu.createMenu(0, false, { copy }, 10, 10)
    choose(menu, "Inspect")
    assert(f.inspected == nil and forages() == "stone")
    land(stone)
    Spotted.tick()
    assert(f.inspected == stone.itemList:get(0))
end)

test("what a row queues besides acting on copies happens once, after the pick-up", function()
    f.mask = {}
    local stone = find("stone", 103, 100, 0, "Base.Stone", 1)
    spot(stone)
    refresh()
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { f.buttons[1].inventory.items[1] }, 10, 10), "Eat")
    local masks = 0
    for _, a in ipairs(f.queue.queue) do if a.Type == "TakeOffMask" then masks = masks + 1 end end
    assert(masks == 0, "Held while the row waits to be run again")
    land(stone)
    Spotted.tick()
    for _, a in ipairs(f.queue.queue) do if a.Type == "TakeOffMask" then masks = masks + 1 end end
    assert(masks == 1 and f.ate and f.ate.item == stone.itemList:get(0))
end)

test("a row that only moves things gets what else it queued back at once", function()
    local stone = find("stone", 103, 100, 0, "Base.Stone", 1)
    spot(stone)
    refresh()
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { f.buttons[1].inventory.items[1] }, 10, 10), "Grab and wave")
    local waves = 0
    for _, a in ipairs(f.queue.queue) do if a.Type == "Wave" then waves = waves + 1 end end
    assert(forages() == "stone" and waves == 1)
    land(stone)
    for _ = 1, 3 do f.now = f.now + 2000; Spotted.tick() end
    waves = 0
    for _, a in ipairs(f.queue.queue) do if a.Type == "Wave" then waves = waves + 1 end end
    assert(waves == 1, "Not run again")
end)

test("attaching a copy to a hotbar slot attaches the real item once picked up", function()
    f.hotbar = { chr = f.player }
    local stone = find("stone", 103, 100, 0, "Base.Stone", 1)
    spot(stone)
    refresh()
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { f.buttons[1].inventory.items[1] }, 10, 10), "Attach")
    assert(f.hotbar.attached == nil and forages() == "stone")
    land(stone)
    Spotted.tick()
    assert(f.hotbar.attached == stone.itemList:get(0))
end)

test("a row that changes nothing that can be seen is done on the copies and picks nothing up", function()
    -- The game's Mark unwanted is for every item of the kind.
    local stone = find("stone", 103, 100, 0, "Base.Stone", 1)
    spot(stone)
    refresh()
    local copy = f.buttons[1].inventory.items[1]
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { copy }, 10, 10), "Mark unwanted")
    assert(forages() == "" and copy.unwanted == true)
end)

test("a row that keeps its item to itself and queues an action on it is chosen again on the real item", function()
    f.realMenus = true
    local stone = find("stone", 103, 100, 0, "Base.Stone", 1)
    spot(stone)
    refresh()
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { f.buttons[1].inventory.items[1] }, 10, 10), "Read it")
    assert(f.read == nil and forages() == "stone")
    land(stone)
    Spotted.tick()
    assert(f.rebuilt == 1 and f.read == stone.itemList:get(0))
end)

test("a cursor opened on a copy is closed, and opened again with the real item once picked up", function()
    f.realMenus = true
    local stone = find("stone", 103, 100, 0, "Base.Stone", 1)
    spot(stone)
    refresh()
    local copy = f.buttons[1].inventory.items[1]
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { copy }, 10, 10), "Place it")
    assert(f.drag == nil and forages() == "stone", "No cursor holding a copy")
    land(stone)
    Spotted.tick()
    assert(f.drag and f.drag.item == stone.itemList:get(0))
end)

test("a cursor from a row that is gone once the item is carried still opens with the real item", function()
    local stone = find("stone", 103, 100, 0, "Base.Stone", 1)
    spot(stone)
    refresh()
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { f.buttons[1].inventory.items[1] }, 10, 10), "Place One")
    assert(f.drag == nil and forages() == "stone")
    land(stone)
    Spotted.tick()
    assert(f.drag and f.drag.item == stone.itemList:get(0))
end)

test("an action holding a wrapper of a copy waits for the real item", function()
    local bottle = find("bottle", 103, 100, 0, "Base.WaterBottle", 1)
    spot(bottle)
    refresh()
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { f.buttons[1].inventory.items[1] }, 10, 10), "Fluid info")
    assert(f.fluidOf == nil and forages() == "bottle")
    land(bottle)
    Spotted.tick()
    assert(f.fluidOf == bottle.itemList:get(0))
end)

test("one queued action can hold several copies through the same item list", function()
    spot(find("stones", 103, 100, 0, "Base.Stone", 2))
    refresh()
    local copies = f.buttons[1].inventory.items
    local trial = Spotted.trial(function()
        ISTimedActionQueue.add({ items = { wrapper(copies[2]), copies[1], copies[2] } })
    end, 0)
    assert(#f.queue.queue == 0 and #trial.held == 2)
    assert(trial.held[1] == copies[2] and trial.held[2] == copies[1])
end)

test("a window opened on a copy is closed, and opened again on the real item once picked up", function()
    local stone = find("stone", 103, 100, 0, "Base.Stone", 1)
    spot(stone)
    refresh()
    local copy = f.buttons[1].inventory.items[1]
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { copy }, 10, 10), "Rename")
    assert(forages() == "stone" and not f.windows[f.renaming], "The window on the copy is gone")
    land(stone)
    Spotted.tick()
    assert(f.renaming.item == stone.itemList:get(0) and f.windows[f.renaming])
end)

test("one of LootBox's own rows is done on the real item even when its menu would look different", function()
    -- Nothing in the game's menu for the real stone has the copy's row path.
    local stone = find("stone", 103, 100, 0, "Base.Stone", 1)
    spot(stone)
    refresh()
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { f.buttons[1].inventory.items[1] }, 10, 10), "Keep this one")
    land(stone)
    Spotted.tick()
    assert(f.keptIds and f.keptIds[1] == stone.itemList:get(0) and (f.rebuilt or 0) == 0, "Done directly, no menu made again")
end)

test("a row made to work on copies as they are is left to do so", function()
    local stone = find("stone", 103, 100, 0, "Base.Stone", 1)
    spot(stone)
    refresh()
    local copy = f.buttons[1].inventory.items[1]
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { copy }, 10, 10), "Highlight")
    assert(f.highlighted == copy and forages() == "")
end)

test("in single player the row gets the find's own items, not another of its kind that arrived first", function()
    local fresh = find("fresh", 103, 100, 0, "Base.BerryGeneric1", 1)
    local rotten = find("rotten", 106, 100, 0, "Base.BerryGeneric1", 1)
    rotten.itemList:get(0).age = 30
    spot(fresh); spot(rotten)
    refresh()
    local freshCopy, rottenCopy
    for _, c in ipairs(f.buttons[1].inventory.items) do if c.age == 30 then rottenCopy = c else freshCopy = c end end
    assert(rottenCopy and freshCopy, "Copies show their own find's age")
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { freshCopy }, 10, 10), "Eat")
    -- The other find's berry lands first, then this one.
    f.main:AddItem(rotten.itemList:get(0)); f.zone.forageIcons.rotten = nil
    Spotted.tick()
    land(fresh)
    Spotted.tick()
    assert(f.ate and f.ate.item == fresh.itemList:get(0), "The fresh one")
end)

test("in multiplayer two waiting rows never get the same new item", function()
    f.client = true
    local a = find("a", 103, 100, 0, "Base.Stone", 1)
    local b = find("b", 104, 100, 0, "Base.Stone", 1)
    spot(a); spot(b)
    Spotted.finds(f.player)
    refresh()
    for _, c in ipairs(f.buttons[1].inventory.items) do
        choose(ISInventoryPaneContextMenu.createMenu(0, false, { c }, 10, 10), "Eat")
    end
    -- The server makes two new stones, and both finds leave the records.
    f.queue.queue = {}
    f.zone.forageIcons.a, f.zone.forageIcons.b = nil, nil
    f.main:AddItem(instanceItem("Base.Stone")); f.main:AddItem(instanceItem("Base.Stone"))
    Spotted.tick()
    assert(f.eats and #f.eats == 2 and f.eats[1] ~= f.eats[2], "One new stone each")
end)

test("multiplayer matches each kind in selection order across carried and ground arrivals", function()
    f.client = true
    spot(find("stones", 103, 100, 0, "Base.Stone", 2))
    spot(find("twigs", 104, 100, 0, "Base.Twigs", 1))
    refresh()
    local copies = f.buttons[1].inventory.items
    f.main:AddItem(instanceItem("Base.Stone"))
    local result
    Spotted.realize(0, { copies[2], copies[3], copies[1] }, function(real) result = real end)
    f.queue.queue = {}
    f.zone.forageIcons.stones, f.zone.forageIcons.twigs = nil, nil
    local twig = f.main:AddItem(instanceItem("Base.Twigs"))
    local carried = f.main:AddItem(instanceItem("Base.Stone"))
    Spotted.tick()
    assert(Spotted.waiting() and result == nil, "The second stone has not arrived")
    local dropped = instanceItem("Base.Stone")
    f.ground = { { getItem = function() return dropped end } }
    Spotted.tick()
    assert(result[copies[2]] == carried and result[copies[3]] == twig and result[copies[1]] == dropped)
end)

test("a menu the game cannot build on copies still offers the pick-up rows", function()
    spot(find("stone", 103, 100, 0, "Base.Stone", 1))
    refresh()
    local copy = f.buttons[1].inventory.items[1]
    f.buildFails, f.quietFaults = true, true
    local menu = ISInventoryPaneContextMenu.createMenu(0, false, { copy }, 10, 10)
    assert(menu and menu.options[1].name == "Pick up Stone")
end)

test("a row chosen again on the real item waits while another menu is open, for half a minute at most", function()
    -- "Read it" keeps its item to itself, so it is chosen again on the game's menu for the real item.
    f.realMenus = true
    local stone = find("stone", 103, 100, 0, "Base.Stone", 1)
    spot(stone)
    refresh()
    local copy = f.buttons[1].inventory.items[1]
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { copy }, 10, 10), "Read it")
    land(stone)
    f.menuOpen = true
    Spotted.tick()
    Spotted.tick()
    assert(f.read == nil and (f.rebuilt or 0) == 0, "Nothing closes the open menu")
    f.menuOpen = false
    Spotted.tick()
    assert(f.read == stone.itemList:get(0))
    -- Again, with the other menu staying open.
    f.read, f.rebuilt = nil, nil
    local other = find("other", 104, 100, 0, "Base.Stone", 1)
    spot(other)
    refresh()
    local copy2
    for _, c in ipairs(f.buttons[1].inventory.items) do if c.fullType == "Base.Stone" then copy2 = c end end
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { copy2 }, 10, 10), "Read it")
    land(other)
    f.menuOpen = true
    Spotted.tick()
    f.now = f.now + 31000
    Spotted.tick()
    f.menuOpen = false
    Spotted.tick()
    assert(f.read == nil and f.said == "Read it: not done, another menu stayed open")
end)

test("a pick-up that does not happen does nothing more, and says so", function()
    local stone = find("stone", 103, 100, 0, "Base.Stone", 1)
    spot(stone)
    refresh()
    local copy = f.buttons[1].inventory.items[1]
    choose(ISInventoryPaneContextMenu.createMenu(0, false, { copy }, 10, 10), "Eat")
    f.queue.queue = {} -- the player walked off and cancelled it; the find is still there
    f.main:AddItem(instanceItem("Base.Stone")) -- another stone arrives at the same moment
    Spotted.tick()
    f.now = f.now + 4000
    Spotted.tick()
    assert(f.ate == nil)
    assert(f.said == "Eat: not done, the find was not picked up", "The player is told")
    f.main:AddItem(stone.itemList:get(0)) -- the stone picked up later, some other way
    Spotted.tick()
    assert(f.ate == nil, "Given up, not done later")
end)

test("in single player a find dropped for being too heavy still counts, wherever it was dropped", function()
    local a, b, menu = twoFinds()
    choose(menu, "Use all")
    -- The first find's twigs were dropped there; the player walked on to the second.
    for i = 0, a.itemList:size() - 1 do a.itemList:get(i).world = {} end
    land(a)
    for i = 0, a.itemList:size() - 1 do f.main:Remove(a.itemList:get(i)); a.itemList:get(i).container = nil end
    land(b)
    Spotted.tick()
    assert(f.used and #f.used == 5)
end)

test("a refresh between two pick-ups still hands the row only real items", function()
    local a, b, menu = twoFinds()
    choose(menu, "Use all")
    -- The first lands and the window redraws, letting go of its copies, before the second.
    local q = f.queue.queue
    for i = #q, 1, -1 do if q[i].iconID == "a" then table.remove(q, i) end end
    for i = 0, a.itemList:size() - 1 do f.main:AddItem(a.itemList:get(i)) end
    f.zone.forageIcons.a = nil
    Spotted.tick()
    refresh()
    land(b)
    Spotted.tick()
    assert(f.used and #f.used == 5)
    for _, u in ipairs(f.used) do assert(not u.inSpotted, "Only real items") end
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

test("finds in overlapping zones expire independently when the player changes zones", function()
    f.client = true
    forageData.Big = { id = "Big", forageIcons = {} }
    spot(find("stone", 103, 100, 0, "Base.Stone", 1))
    spot(find("twigs", 104, 100, 0, "Base.Twigs", 1))
    Spotted.pool(f.player, "Big", { twigs = {} })
    f.nearZones = { Forest1 = true, Big = false }
    refresh()
    f.now = f.now + 40000
    refresh()
    f.nearZones = { Forest1 = false, Big = true }
    f.now = f.now + 10000
    refresh()
    f.now = f.now + 50000
    refresh()
    assert(types(f.buttons[1].inventory) == "Base.Twigs")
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

test("walking between two finds replaces the list even when its size stays the same", function()
    spot(find("west", 83, 100, 0, "Base.Stone", 1))
    spot(find("east", 123, 100, 0, "Base.Twigs", 1))
    refresh()
    assert(types(f.buttons[1].inventory) == "Base.Stone")
    f.px, f.now = 106.5, f.now + 1000
    Spotted.tick()
    assert(f.loot.refreshes == 1)
    f.now = f.now + 1000
    Spotted.tick()
    assert(f.loot.refreshes == 1)
    refresh()
    assert(types(f.buttons[1].inventory) == "Base.Twigs")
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
