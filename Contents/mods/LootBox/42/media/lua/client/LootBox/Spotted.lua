-- Finds spotted while searching, listed in the loot window.
-- A find is no item until the game's own forage action picks it up, so the
-- window shows copies of what the game holds for it, and every transfer out
-- of that list becomes the forage action: walk there, pick it up. Nothing can
-- be put into the list, crafted from it or used from it.
local Log = require "LootBox/Log"

local Spotted = { RANGE = 20, TITLE = "Spotted", byPlayer = {} }
Spotted.TIP = "What you spotted while searching and recognised. Taking it walks there and picks it up, all of one find at once."

local lists = setmetatable({}, { __mode = "k" }) -- our containers
local findOf = setmetatable({}, { __mode = "k" }) -- copy -> find ID
local asked = {} -- find ID -> when its forage action was made
local ASK_MS = 1500

function Spotted.owns(container) return container ~= nil and lists[container] == true end

local function manager(player)
    return player and ISSearchManager and ISSearchManager.getManager and ISSearchManager.getManager(player) or nil
end

local function now() return getTimestampMs and getTimestampMs() or 0 end
local function pack(...) return { n = select("#", ...), ... } end

-- Search mode puts a marker on each find while it is on and wipes the markers
-- when it goes off; the finds stay in the game's zone records, and so does
-- its list of what the player spotted. A spotted find's record holds the
-- items it gives. Where it is and whether it was recognised are noted here
-- while its marker is around.
local state, namesCopy, takeAll
local walking = {} -- forage action -> the walk that goes just before it

local function note(icon)
    if not icon or icon.iconClass ~= "forageIcon" or not icon.iconID or type(icon.player) ~= "number" then return end
    local s = state(icon.player)
    if s.dropped[icon.iconID] then return end
    if icon.zoneData and icon.zoneData.id then
        s.zoneOf[icon.iconID] = icon.zoneData.id
        -- First marked while searching: the server's list for the player holds it
        -- now. From then on only that list and being near its zone keep it.
        if not s.near[icon.iconID] and icon.manager and icon.manager.isSearchMode then s.near[icon.iconID] = now() end
    end
    -- A marker is made recognised (at distance 0) until its first vision check,
    -- so only the game's own rule, on a measured distance, counts.
    local away = icon.distanceToPlayer
    if icon.identified == true and type(away) == "number" and away > 0
        and away <= math.max(icon.identifyDistance or 0, icon.onSquareDistance or 0) then
        s.known[icon.iconID] = true
    end
end

-- A server keeps a player's finds in a zone while the player stays within
-- 25 tiles of it and drops them a minute after; past that the client's record
-- is one the server no longer honours.
local NEAR, GRACE_MS = 25, 55000
local function nearZone(zone, x, y)
    return zone ~= nil and forageSystem and forageSystem.zoneIntersects
        and forageSystem.zoneIntersects(zone, x - NEAR, y - NEAR, 0, NEAR * 2, NEAR * 2) == true
end

-- The zone the server keeps a find under, which can differ from the zone the
-- client files it under where zones overlap.
local function serverZone(s, id)
    local zones = type(forageData) == "table" and forageData or {}
    local pool = s.poolZone[id]
    return pool and pool.zone and zones[pool.zone] or s.zoneOf[id] and zones[s.zoneOf[id]] or nil
end

local function recognised(player, s, id, record)
    if s.known[id] then return true end
    local category = forageSystem and forageSystem.catDefs and forageSystem.catDefs[record.catName]
    if not category or not category.identifyCategoryPerk then return false end
    local perk = Perks.FromString(category.identifyCategoryPerk)
    return perk ~= nil and player:getPerkLevel(perk) >= (category.identifyCategoryLevel or math.huge)
end

-- What the player spotted and recognised and is still there, on this floor
-- and within range, nearest first.
function Spotted.finds(player)
    local m = manager(player)
    if not m or type(m.seenIcons) ~= "table" or type(m.forageIcons) ~= "table" then return {} end
    if player:isDead() or player:getVehicle() then return {} end
    local s = state(player:getPlayerNum())
    for id, icon in pairs(m.forageIcons) do if m.seenIcons[id] then note(icon) end end
    local zones = forageData
    local x, y, z = player:getX(), player:getY(), math.floor(player:getZ())
    local result = {}
    -- (Kahlua has no weak tables, so what is gone is let go here.)
    for id, zoneId in pairs(s.zoneOf) do
        local zone = m.seenIcons[id] and type(zones) == "table" and zones[zoneId]
        local record = zone and type(zone.forageIcons) == "table" and zone.forageIcons[id]
        local list = record and record.itemList
        local icon = m.forageIcons[id]
        if record and isClient and isClient() then
            local last = s.near[id]
            if not last or now() - last > GRACE_MS then
                record = nil
                s.dropped[id] = zoneId
            elseif nearZone(serverZone(s, id), x, y) then s.near[id] = now() end
        end
        if not record then
            s.zoneOf[id], s.known[id], s.near[id], s.poolZone[id] = nil, nil, nil, nil
        elseif list and list:size() > 0 and math.floor(record.z or 0) == z and not (icon and icon.isBeingRemoved)
            and recognised(player, s, id, record) then
            local dx, dy = (record.x or 0) + 0.5 - x, (record.y or 0) + 0.5 - y
            local away = math.sqrt(dx * dx + dy * dy)
            if away <= Spotted.RANGE then result[#result + 1] = { id = id, record = record, zone = zone, away = away } end
        end
    end
    table.sort(result, function(a, b)
        if a.away ~= b.away then return a.away < b.away end
        return tostring(a.id) < tostring(b.id)
    end)
    return result
end

-- Each player has a list of their own, as each has a search manager.
function state(playerIndex)
    local s = Spotted.byPlayer[playerIndex]
    if not s then
        s = { container = ItemContainer.new("LootBoxSpotted", nil, nil), copies = {}, zoneOf = {}, known = {}, near = {}, poolZone = {}, dropped = {} }
        -- Explored as the game's own floor list is, so nothing tries to fill it.
        s.container:setExplored(true)
        lists[s.container] = true
        Spotted.byPlayer[playerIndex] = s
    end
    return s
end

local function copy(original)
    local item = instanceItem(original:getFullType())
    if item and instanceof(original, "Food") and instanceof(item, "Food") then
        -- The same poison facts the game's own pick-up carries.
        item:setPoisonPower(original:getPoisonPower())
        item:setPoisonDetectionLevel(original:getPoisonDetectionLevel())
    end
    return item
end

-- Bring the list in line with what is spotted now; a find keeps its copies
-- while it lasts, so a selection in the window survives a refresh.
function Spotted.sync(playerIndex, player)
    local s = state(playerIndex)
    local finds, current = Spotted.finds(player), {}
    for _, find in ipairs(finds) do current[find.id] = find end
    for id, items in pairs(s.copies) do
        if not current[id] then
            for _, item in ipairs(items) do s.container:Remove(item); findOf[item] = nil end
            s.copies[id] = nil
            asked[id] = nil
        end
    end
    for _, find in ipairs(finds) do
        if not s.copies[find.id] then
            local items, list = {}, find.record.itemList
            for i = 0, list:size() - 1 do
                local item = copy(list:get(i))
                if item then
                    findOf[item] = find.id
                    items[#items + 1] = item
                    s.container:AddItem(item)
                end
            end
            s.copies[find.id] = items
        end
    end
    return s.container, #finds
end

function Spotted.refreshContainers(page, phase)
    if phase ~= "buttonsAdded" or page.onCharacter then return end
    local player = getSpecificPlayer(page.player)
    if not player then return end
    local container, count = Spotted.sync(page.player, player)
    if count == 0 then return end
    local button = page:addContainerButton(container, getTexture("media/ui/Search_Icon_On.png"), Spotted.TITLE, Spotted.TIP)
    button.capacity = container:getMaxWeight()
    -- The game's own icon menu renames a container on a tile; this list has none.
    button.onRightMouseDown = function() return true end
    button.lootBoxLabelled = false
end

-- Taking -----------------------------------------------------------------------

-- What replaces a transfer may be given a follow-up for the copy; there is
-- none to run, since the find arrives as the game's own items.
local function noFollowUp() end
local Ignore = { setOnComplete = noFollowUp }
local function ignore(character)
    return setmetatable({ ignoreAction = true, character = character, Type = "LootBoxSpottedIgnored" },
        { __index = function(_, key) return Ignore[key] or (ISBaseTimedAction and ISBaseTimedAction[key]) end })
end

local function queued(character, id)
    local queue = ISTimedActionQueue.getTimedActionQueue(character)
    for _, action in ipairs(queue and queue.queue or {}) do
        if action.Type == "ISForageAction" and action.iconID == id then return true end
    end
    return asked[id] ~= nil and now() - asked[id] < ASK_MS and now() >= asked[id]
end

-- The walk to a find, or false when already beside it with nothing queued
-- first (as the game's own walkAdj judges), or nil when it cannot be reached.
-- It goes into the queue with the forage action, just before it.
local function walk(character, square)
    local queue = ISTimedActionQueue.getTimedActionQueue(character)
    local here = character:getCurrentSquare()
    if (not queue or #queue.queue == 0) and here then
        local dx, dy = math.abs(square:getX() + 0.5 - character:getX()), math.abs(square:getY() + 0.5 - character:getY())
        if dx <= 1.6 and dy <= 1.6 and here:canReachTo(square) then return false end
    end
    local adjacent = AdjacentFreeTileFinder.Find(square, character)
    return adjacent and ISWalkToTimedAction:new(character, adjacent) or nil
end

-- The game's forage action needs the find's marker, so one wiped when search
-- mode went off is made again from the find's record, as search mode does.
local function marker(m, s, id)
    if m.forageIcons[id] then return m.forageIcons[id] end
    local zone = s.zoneOf[id] and type(forageData) == "table" and forageData[s.zoneOf[id]]
    local record = zone and type(zone.forageIcons) == "table" and zone.forageIcons[id]
    if not record or not record.itemList then return nil end
    local icon = ISForageIcon:new(m, record, zone)
    m.forageIcons[id] = icon
    return icon
end

-- The forage action for the find this copy stands for, after a walk there,
-- or an action the queue ignores when there is nothing (more) to do.
function Spotted.take(character, item, destination)
    local id = findOf[item]
    local m = manager(character)
    if not id or not m or type(m.forageIcons) ~= "table" or queued(character, id) then return ignore(character) end
    local icon = marker(m, state(character:getPlayerNum()), id)
    if not icon or not icon.itemList then return ignore(character) end
    local square = icon:getGridSquare()
    local target = destination
    if not target or Spotted.owns(target) or not target:isInCharacterInventory(character) then target = character:getInventory() end
    if not square or not target:isItemAllowed(icon.itemObj) then return ignore(character) end
    local walkThere = walk(character, square)
    if walkThere == nil then return ignore(character) end
    local data = {}
    for i = 0, icon.itemList:size() - 1 do
        local found = icon.itemList:get(i)
        local entry = { type = found:getFullType() }
        if instanceof(found, "Food") then
            entry.poisonPower = found:getPoisonPower()
            entry.poisonDetectionLevel = found:getPoisonDetectionLevel()
        end
        data[#data + 1] = entry
    end
    asked[id] = now()
    local action = ISForageAction:new(character, id, data, target, icon.itemType)
    action.setOnComplete = noFollowUp
    if walkThere then walking[action] = walkThere end
    return action
end

local function transfer(original)
    return function(self, character, item, source, destination, ...)
        if Spotted.owns(source) then return Spotted.take(character, item, destination) end
        if Spotted.owns(destination) then return ignore(character) end
        return original(self, character, item, source, destination, ...)
    end
end

-- Menus --------------------------------------------------------------------

local function spottedItems(items)
    local result, seen = {}, {}
    local function add(item)
        if findOf[item] and not seen[item] then seen[item] = true; result[#result + 1] = item end
    end
    for _, entry in ipairs(items or {}) do
        if type(entry) == "table" and entry.items then
            for i = 1, #entry.items do add(entry.items[i]) end
        else
            add(entry)
        end
    end
    return result
end

function takeAll(playerIndex, items)
    local character = getSpecificPlayer(playerIndex)
    if not character then return end
    local s = state(playerIndex)
    for _, item in ipairs(items) do
        ISTimedActionQueue.add(ISInventoryTransferAction:new(character, item, s.container, character:getInventory()))
    end
end

-- The items of one or more finds get one menu: pick them up, or everything spotted.
function Spotted.menu(playerIndex, items, x, y)
    local context = ISContextMenu.get(playerIndex, x, y)
    local finds, every = {}, {}
    for _, item in ipairs(items) do finds[findOf[item]] = true end
    local s = state(playerIndex)
    local others = false
    for id, copies in pairs(s.copies) do
        if copies[1] then
            every[#every + 1] = copies[1]
            if not finds[id] then others = true end
        end
    end
    table.sort(every, function(a, b) return tostring(findOf[a]) < tostring(findOf[b]) end)
    local name = items[1]:getDisplayName()
    local count = 0
    for _ in pairs(finds) do count = count + 1 end
    local icon = getTexture("media/ui/Search_Icon_On.png")
    local option = context:addOption(count == 1 and ("Pick up " .. name) or ("Pick up these " .. count .. " finds"), playerIndex, takeAll, items)
    option.iconTexture = icon
    if others then
        local all = context:addOption("Pick up everything spotted", playerIndex, takeAll, every)
        all.iconTexture = icon
    end
    return context
end

local function menu(original)
    return function(player, isInPlayerInventory, items, x, y, ...)
        if not isInPlayerInventory then
            local spotted = spottedItems(items)
            if #spotted > 0 then return Spotted.menu(player, spotted, x, y) end
        end
        return original(player, isInPlayerInventory, items, x, y, ...)
    end
end

-- Lists of containers -----------------------------------------------------

local function withoutList(list)
    if not list or not list.size then return list end
    local found = false
    for i = 0, list:size() - 1 do if lists[list:get(i)] then found = true; break end end
    if not found then return list end
    local kept = ArrayList.new()
    for i = 0, list:size() - 1 do
        local container = list:get(i)
        if not lists[container] then kept:add(container) end
    end
    return kept
end

local function withoutTable(containers)
    if type(containers) ~= "table" then return containers end
    for i = #containers, 1, -1 do if lists[containers[i]] then table.remove(containers, i) end end
    return containers
end

-- Whether a game action names a copy in any of its fields (the item, a second
-- item, a list of items), as the radio's battery and headphone boxes do.
function namesCopy(action)
    if type(action) ~= "table" then return false end
    for _, value in pairs(action) do
        if findOf[value] then return true end
        if type(value) == "table" then
            for _, inner in ipairs(value) do if findOf[inner] then return true end end
        end
    end
    return false
end

-- A refresh the moment something is spotted or picked up, at most once a tick.
local dirty = false
local function changed() dirty = true end
local nextNote, nextLook = 0, 0

-- Whether the finds in range are no longer the ones the list shows. Not every
-- inventory window redraws the loot list as the player walks, so the list
-- looks for itself.
local function moved(index, s)
    local player = getSpecificPlayer(index)
    if not player then return false end
    local shown, count = {}, 0
    for id in pairs(s.copies) do shown[id] = true; count = count + 1 end
    local finds, ids = Spotted.finds(player), {}
    for _, find in ipairs(finds) do ids[#ids + 1] = tostring(find.id) end
    local wanted = table.concat(ids, ",")
    local differs = #finds ~= count
    for _, find in ipairs(finds) do if not shown[find.id] then differs = true end end
    -- Asked once for a given set: a window that does not rebuild its list is
    -- not asked again every half second.
    if not differs or s.asked == wanted then return false end
    s.asked = wanted
    return true
end

function Spotted.tick()
    -- A forage action is queued in the same call that makes it; one that was
    -- not by now never will be, so its walk is let go.
    for action in pairs(walking) do walking[action] = nil end
    if now() >= nextLook then
        nextLook = now() + 500
        for index, s in pairs(Spotted.byPlayer) do if moved(index, s) then dirty = true end end
    end
    -- While searching, what is recognised can change as the player comes closer.
    if now() >= nextNote then
        nextNote = now() + 1000
        for index, s in pairs(Spotted.byPlayer) do
            local player = getSpecificPlayer(index)
            local m = manager(player)
            -- Server lists and dropped finds older than the server keeps them are let go.
            for id, pool in pairs(s.poolZone) do
                if not s.zoneOf[id] and now() - pool.at > GRACE_MS * 2 then s.poolZone[id] = nil end
            end
            -- A dropped find is remembered while the client still has its record.
            for id, zoneId in pairs(s.dropped) do
                local zone = type(forageData) == "table" and forageData[zoneId]
                if not (zone and type(zone.forageIcons) == "table" and zone.forageIcons[id]) then s.dropped[id] = nil end
            end
            -- Where the player has been, as the server judges it.
            if player and isClient and isClient() and type(forageData) == "table" then
                for id in pairs(s.zoneOf) do
                    local zone = serverZone(s, id)
                    if zone and s.near[id] and now() - s.near[id] <= GRACE_MS and nearZone(zone, player:getX(), player:getY()) then
                        s.near[id] = now()
                    end
                end
            end
            if m and m.isSearchMode and type(m.forageIcons) == "table" and type(m.seenIcons) == "table" then
                local known = s.known
                for id, icon in pairs(m.forageIcons) do
                    if m.seenIcons[id] and not known[id] and icon.identified == true then
                        note(icon)
                        if known[id] then dirty = true end
                    end
                end
            end
        end
    end
    if not dirty then return end
    dirty = false
    for index in pairs(Spotted.byPlayer) do
        local loot = getPlayerLoot and getPlayerLoot(index)
        if loot and loot.refreshBackpacks then loot:refreshBackpacks() end
    end
end

local function after(class, name, run)
    local original = class and class[name]
    if type(original) ~= "function" then return end
    class[name] = function(...)
        local result = pack(original(...))
        Log.guard("Spotted." .. name, run, ...)
        return unpack(result, 1, result.n)
    end
end

function Spotted.hook()
    if Spotted.hooked then return end
    Spotted.hooked = true
    if ISInventoryTransferAction then ISInventoryTransferAction.new = transfer(ISInventoryTransferAction.new) end
    if ISInventoryPaneContextMenu then
        ISInventoryPaneContextMenu.createMenu = menu(ISInventoryPaneContextMenu.createMenu)
        local getContainers = ISInventoryPaneContextMenu.getContainers
        ISInventoryPaneContextMenu.getContainers = function(...) return withoutList(getContainers(...)) end
    end
    -- The recipe tooltip keeps a list of its own; the game names it ISRecipeTooltip.
    if ISRecipeTooltip and ISRecipeTooltip.getContainers then
        local getContainers = ISRecipeTooltip.getContainers
        ISRecipeTooltip.getContainers = function(self, ...)
            local result = getContainers(self, ...)
            self.containerList = withoutList(self.containerList)
            return result
        end
    end
    if VehicleUtils and VehicleUtils.getContainers then
        local getContainers = VehicleUtils.getContainers
        VehicleUtils.getContainers = function(...) return withoutTable(getContainers(...)) end
    end
    -- A game action that follows a pick-up and names a copy (wearing, equipping,
    -- a hotbar slot) would act on an item that never reaches the player: the
    -- find arrives as the game's own items, so that action is left out.
    local add, addAfter = ISTimedActionQueue.add, ISTimedActionQueue.addAfter
    ISTimedActionQueue.add = function(action, ...)
        if namesCopy(action) then return nil end
        local walkThere = type(action) == "table" and walking[action]
        if walkThere then walking[action] = nil; add(walkThere) end
        return add(action, ...)
    end
    if addAfter then
        ISTimedActionQueue.addAfter = function(previous, action, ...)
            if namesCopy(action) then return nil end
            local walkThere = type(action) == "table" and walking[action]
            if walkThere then
                walking[action] = nil
                if not addAfter(previous, walkThere) then return nil end
                return addAfter(walkThere, action, ...)
            end
            return addAfter(previous, action, ...)
        end
    end
    -- A hotbar slot would first take off what is there; a copy is just picked up.
    if ISHotbar and ISHotbar.attachItem then
        local attachItem = ISHotbar.attachItem
        ISHotbar.attachItem = function(self, item, ...)
            if findOf[item] and self.chr then return takeAll(self.chr:getPlayerNum(), { item }) end
            return attachItem(self, item, ...)
        end
    end
    after(ISSearchManager, "spotIcon", function(_, icon)
        if icon and icon.iconClass == "forageIcon" then note(icon); changed() end
    end)
    after(ISSearchManager, "removeIcon", function(_, icon)
        for _, s in pairs(Spotted.byPlayer) do if icon and s.copies[icon.iconID] then changed() return end end
    end)
end

-- Each list of finds the server sends keeps those finds fresh on the server.
function Spotted.pool(player, zoneId, icons)
    if not player or type(icons) ~= "table" then return end
    local s = state(player:getPlayerNum())
    for id, pool in pairs(s.poolZone) do
        if pool.zone == zoneId and not icons[id] and not s.zoneOf[id] then s.poolZone[id] = nil end
    end
    for id in pairs(icons) do
        s.poolZone[id] = { zone = zoneId, at = now() }
        s.dropped[id] = nil -- the server still holds it
        if s.zoneOf[id] then s.near[id] = now() end
    end
end

function Spotted.install()
    if Spotted.installed then return end
    Spotted.installed = true
    if Events.OnForagePool then Events.OnForagePool.Add(function(...) Log.guard("Spotted.pool", Spotted.pool, ...) end) end
    Events.OnRefreshInventoryWindowContainers.Add(function(page, phase) Log.guard("Spotted.containers", Spotted.refreshContainers, page, phase) end)
    Events.OnGameStart.Add(Spotted.hook)
    Events.OnTick.Add(function() Log.guard("Spotted.tick", Spotted.tick) end)
end

return Spotted
