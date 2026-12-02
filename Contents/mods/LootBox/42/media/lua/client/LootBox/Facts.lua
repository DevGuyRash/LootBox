-- Cheap questions for menus and pages, available as World methods. They read
-- loaded objects and saved state only: no discover(), no disk, no search of the
-- loaded world, and nothing is remembered or changed.
--
-- world:hasStorageLabels()              -> boolean, any container has a label
-- world:storageAccepts(descriptor)      -> boolean, some labelled container takes this item
-- world:rememberedVehicleLoaded()       -> boolean
-- world:isRememberedVehicle(vehicle)    -> boolean
-- world:containerFacts(container)       -> {kind, items, takeable, explored, locked, owned, used, capacity,
--                                           types = {fullType = count}, categories = {native or custom id = count}, truncated}
--                                          kind: main, bag, fixture, vehicle, corpse, floor or bin.
--                                          items counts everything; takeable, types and categories leave out
--                                          protected and unwanted items. Bags inside are not opened.
-- world:countMatching(container, filter)       -> number of takeable items the filter {ids, types, all} selects
-- world:countCarried(fullType, exclude)        -> number of unprotected carried items; nil fullType counts every type
-- world:countCarriedCategory(id, exclude)      -> the same for a native or custom category
-- world:countCarriedFilter(filter)             -> the same for a filter
--                                          exclude leaves out what lies inside that container.
-- world:placeFacts(place)              -> {containers, groundItems, truncated, unloaded} for a place from Places
-- world:deletionAllowed()               -> boolean, false where a server forbids emptying cans
-- world:knownBins(near)                 -> list of {key, point, capacity, away}, nearest first; away is in tiles from
--                                          the player or from near, whichever is closer
-- world:binDistance(near)               -> away of the nearest can close enough to use, or nil when nothing can be thrown away

local Log = require "LootBox/Log"
local call = require "LootBox/Safe"
local Sort = require "LootBox/Sort"

local MAX_ITEMS, MAX_SQUARES, SNAPSHOT_MS = 400, 150, 50
local Facts = {BIN_RANGE = 150}

local function size(list) return call(list, "size") or 0 end

local function inVehicle(container) return call(container, "getVehiclePart") ~= nil end

local function kindOf(self, container)
    if container == call(self.player, "getInventory") then return "main" end
    if call(container, "getType") == "floor" then return "floor" end
    if call(container, "getContainingItem") then return "bag" end
    if inVehicle(container) then return "vehicle" end
    if instanceof and instanceof(call(container, "getParent"), "IsoDeadBody") then return "corpse" end
    return self:isTrash(container) and "bin" or "fixture"
end

local function storageLabel(key, labels) return #labels > 0 and key:sub(1, 7) ~= "player:" end

function Facts:hasStorageLabels()
    for key, labels in pairs(self.state.containerLabels) do if storageLabel(key, labels) then return true end end
    return false
end

function Facts:storageAccepts(descriptor)
    local tried = {}
    for key, labels in pairs(self.state.containerLabels) do
        if storageLabel(key, labels) then
            for _, id in ipairs(labels) do
                if not tried[id] then
                    tried[id] = true
                    if self.graph and self.graph:matches(id, descriptor) then return true end
                end
            end
        end
    end
    return false
end

function Facts:rememberedVehicleLoaded()
    local remembered = self.state.vehicle
    if type(remembered) ~= "table" then return false end
    local square = getCell():getGridSquare(remembered.x, remembered.y, remembered.z)
    for _, vehicle in ipairs({getVehicleById and getVehicleById(remembered.id) or false,
        self.vehicles[tostring(remembered.id)] or false, call(square, "getVehicleContainer") or false}) do
        if vehicle and self:isRememberedVehicle(vehicle) and call(vehicle, "isRemovedFromWorld") ~= true and call(vehicle, "getSquare") then return true end
    end
    return false
end

function Facts:isRememberedVehicle(vehicle)
    local remembered = self.state.vehicle
    return type(remembered) == "table" and remembered.keyId ~= nil and vehicle ~= nil and call(vehicle, "getKeyId") == remembered.keyId
        and call(vehicle, "getScriptName") == remembered.script
end

local function eachTakeable(self, list, visit)
    for index = 0, math.min(size(list), MAX_ITEMS) - 1 do
        local item = call(list, "get", index)
        if item and not self:protected(item) then visit(item) end
    end
end

function Facts:containerFacts(container)
    local list = call(container, "getItems")
    local count = size(list)
    local result = {kind = kindOf(self, container), items = count, takeable = 0, types = {}, categories = {},
        explored = call(container, "isExplored") ~= false, locked = call(container, "isLockedToCharacter", self.player) == true,
        owned = self:owns(container), used = call(container, "getCapacityWeight") or 0,
        capacity = call(container, "getEffectiveCapacity", self.player) or 0, truncated = count > MAX_ITEMS}
    local custom = {}
    eachTakeable(self, list, function(item)
        if call(item, "isUnwanted", self.player) == true then return end
        local descriptor = self:describe(item)
        local key = descriptor.fullType .. "|" .. tostring(descriptor.categoryId) .. "|" .. table.concat(descriptor.labels, "|")
        custom[key] = custom[key] or self.graph and self.graph:customMatches(descriptor) or {}
        result.takeable = result.takeable + 1
        result.types[descriptor.fullType] = (result.types[descriptor.fullType] or 0) + 1
        result.categories[descriptor.categoryId] = (result.categories[descriptor.categoryId] or 0) + 1
        for _, id in ipairs(custom[key]) do result.categories[id] = (result.categories[id] or 0) + 1 end
    end)
    return result
end

function Facts:countMatching(container, filter)
    local total = 0
    eachTakeable(self, call(container, "getItems"), function(item)
        if call(item, "isUnwanted", self.player) ~= true
            and (filter.all or self.graph and self.graph:matchesFilter(filter, self:describe(item))) then total = total + 1 end
    end)
    return total
end

-- One menu asks many of these questions at once, so a snapshot answers them all for a moment.
local function carriedSnapshot(self)
    local stamp = getTimestampMs and getTimestampMs()
    local snapshot = self.carriedSnapshot
    if stamp and snapshot and stamp >= snapshot.stamp and stamp - snapshot.stamp < SNAPSHOT_MS then return snapshot end
    local entries, seen, cursor = {}, {}, 1
    local pending = {{container = call(self.player, "getInventory"), within = {}}}
    while pending[cursor] do
        local container, within = pending[cursor].container, {}
        cursor = cursor + 1
        for outer in pairs(pending[cursor - 1].within) do within[outer] = true end
        within[container] = true
        local list = not seen[container] and call(container, "getItems")
        seen[container] = true
        for index = 0, (list and size(list) or 0) - 1 do
            local item = call(list, "get", index)
            if item and not self:protected(item) then entries[#entries + 1] = {descriptor = self:describe(item), within = within} end
            local inside = call(item, "getInventory")
            if inside then pending[#pending + 1] = {container = inside, within = within} end
        end
    end
    snapshot = {stamp = stamp, entries = entries, containers = seen}
    if stamp then self.carriedSnapshot = snapshot end
    return snapshot
end

local function countCarried(self, exclude, matches)
    local total = 0
    for _, entry in ipairs(carriedSnapshot(self).entries) do
        if not (exclude and entry.within[exclude]) and matches(entry.descriptor) then total = total + 1 end
    end
    return total
end

function Facts:countCarried(fullType, exclude)
    local snapshot = carriedSnapshot(self)
    if exclude and not snapshot.containers[exclude] then exclude = nil end
    if fullType == nil and not exclude then return #snapshot.entries end
    if not snapshot.types or snapshot.exclude ~= exclude then
        local types, count = {}, 0
        for _, entry in ipairs(snapshot.entries) do
            if not exclude or not entry.within[exclude] then
                local kind = entry.descriptor.fullType
                types[kind] = (types[kind] or 0) + 1
                count = count + 1
            end
        end
        snapshot.types, snapshot.count, snapshot.exclude = types, count, exclude
    end
    if fullType == nil then return snapshot.count end
    return snapshot.types[fullType] or 0
end

function Facts:countCarriedCategory(id, exclude)
    return countCarried(self, exclude, function(descriptor)
        if self.graph then return self.graph:matches(id, descriptor) end
        return descriptor.categoryId == id
    end)
end

function Facts:countCarriedFilter(filter)
    if filter.all == true then return #carriedSnapshot(self).entries end
    return countCarried(self, nil, function(descriptor)
        return self.graph ~= nil and self.graph:matchesFilter(filter, descriptor)
    end)
end

-- One pcall around the whole room: a guarded call per tile would cost more than the answer is worth.
local function readRoom(room, result)
    local squares = room:getSquares()
    local count = squares:size()
    result.truncated = result.truncated or count > MAX_SQUARES
    local function add(container)
        if container and (not container:isExplored() or not container:getItems():isEmpty()) then
            result.containers = result.containers + 1
        end
    end
    for index = 0, math.min(count, MAX_SQUARES) - 1 do
        local tile = squares:get(index)
        local objects, corpses = tile:getObjects(), tile:getStaticMovingObjects()
        for slot = 0, objects:size() - 1 do
            local object = objects:get(slot)
            for compartment = 0, object:getContainerCount() - 1 do add(object:getContainerByIndex(compartment)) end
        end
        for slot = 0, corpses:size() - 1 do add(call(corpses:get(slot), "getContainer")) end
        result.groundItems = result.groundItems + tile:getWorldObjects():size()
    end
    return count
end

-- What the loaded part of a place from Places holds; unloaded says some of it is out of sight.
function Facts:placeFacts(place)
    local result = {containers = 0, groundItems = 0, truncated = false, unloaded = false}
    for _, def in ipairs(place.rooms) do
        local room = call(def, "getIsoRoom")
        if room then
            local ok, read = pcall(readRoom, room, result)
            if not ok then Log.fault(nil, "Facts.placeFacts", read)
            -- The game can make a room before its tiles have loaded.
            elseif type(read) == "number" and read < (call(def, "getArea") or 0) then result.unloaded = true end
        else result.unloaded = true end
    end
    return result
end

local function squarePoint(square)
    if square then return {x = square:getX(), y = square:getY(), z = square:getZ()} end
end

function Facts.binPoint(key)
    local x, y, z = tostring(key):match("^(%-?%d+):(%-?%d+):(%-?%d+)$")
    return x and {x = tonumber(x), y = tonumber(y), z = tonumber(z)} or nil
end

function Facts.awayText(away)
    local tiles = math.max(1, math.floor(away + 0.5))
    return tiles == 1 and "1 tile away" or tiles .. " tiles away"
end

function Facts:deletionAllowed()
    return not isClient() or getServerOptions():getBoolean("TrashDeleteAll") == true
end

local function eachBin(self, near, visit)
    local here = squarePoint(call(self.player, "getCurrentSquare"))
    local function apart(from, point)
        return from and math.sqrt((from.x - point.x) ^ 2 + (from.y - point.y) ^ 2) or math.huge
    end
    for key, capacity in pairs(self.state.trash) do
        local point = Facts.binPoint(key)
        visit(key, point, capacity, math.min(apart(here, point), apart(near, point)))
    end
end

function Facts:knownBins(near)
    local result = {}
    eachBin(self, near, function(key, point, capacity, away)
        result[#result + 1] = {key = key, point = point, capacity = capacity, away = away}
    end)
    return Sort(result, function(bin) return bin.away, bin.key end)
end

function Facts:binDistance(near)
    local nearest
    if not self:deletionAllowed() then return nil end
    eachBin(self, near, function(_, _, _, away)
        if away <= Facts.BIN_RANGE and (not nearest or away < nearest) then nearest = away end
    end)
    return nearest
end

return Facts
