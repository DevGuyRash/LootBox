-- Finds spotted while searching, listed in the loot window.
-- A find is no item until the game's own forage action picks it up, so the
-- window shows copies of what the game holds for it, and every transfer out
-- of that list becomes the forage action: walk there, pick it up. Nothing can
-- be put into the list, crafted from it or used from it.
local Log = require "LootBox/Log"
local Items = require "LootBox/Items"
local ItemMenu = require "LootBox/ItemMenu"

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
local state, takeAll
local originalOf = {} -- copy -> the record's own item it copies
local retired = {} -- copies let go while a row chosen on them still waits
local walking -- forage action -> the walk that goes just before it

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
-- The zone the server keeps a find under, which can differ from the zone the
-- client files it under where zones overlap.
local function keepNear(s, id, zones, x, y, nearby)
    local pool = s.poolZone[id]
    local zone = pool and zones[pool.zone] or zones[s.zoneOf[id]]
    if not zone then return end
    local near = nearby[zone]
    if near == nil then
        near = (forageSystem and forageSystem.zoneIntersects
            and forageSystem.zoneIntersects(zone, x - NEAR, y - NEAR, 0, NEAR * 2, NEAR * 2)) == true
        nearby[zone] = near
    end
    if near then s.near[id] = now() end
end

local function recognisedBySkill(player, record, levels)
    local category = forageSystem and forageSystem.catDefs and forageSystem.catDefs[record.catName]
    local name = category and category.identifyCategoryPerk
    if not name then return false end
    local level = levels[name]
    if level == nil then
        local perk = Perks.FromString(name)
        level = perk ~= nil and player:getPerkLevel(perk)
        levels[name] = level
    end
    return level and level >= (category.identifyCategoryLevel or math.huge)
end

-- What the player spotted and recognised and is still there, on this floor
-- and within range.
local function collectFinds(player)
    local m = manager(player)
    if not m or type(m.seenIcons) ~= "table" or type(m.forageIcons) ~= "table" then return {} end
    if player:isDead() or player:getVehicle() then return {} end
    local s = state(player:getPlayerNum())
    for id, icon in pairs(m.forageIcons) do if m.seenIcons[id] then note(icon) end end
    local zones = forageData
    local x, y, z, nearby, levels
    local result = {}
    -- (Kahlua has no weak tables, so what is gone is let go here.)
    for id, zoneId in pairs(s.zoneOf) do
        local zone = m.seenIcons[id] and type(zones) == "table" and zones[zoneId]
        local record = zone and type(zone.forageIcons) == "table" and zone.forageIcons[id]
        local list = record and record.itemList
        local icon = m.forageIcons[id]
        if record and not x then
            x, y, z = player:getX(), player:getY(), math.floor(player:getZ())
            if isClient and isClient() then nearby = {} end
        end
        if record and nearby then
            local last = s.near[id]
            if not last or now() - last > GRACE_MS then
                record = nil
                s.dropped[id] = zoneId
            else keepNear(s, id, zones, x, y, nearby) end
        end
        if not record then
            s.zoneOf[id], s.known[id], s.near[id], s.poolZone[id] = nil, nil, nil, nil
        elseif list and math.floor(record.z or 0) == z and not (icon and icon.isBeingRemoved) then
            local dx, dy = (record.x or 0) + 0.5 - x, (record.y or 0) + 0.5 - y
            local away = math.sqrt(dx * dx + dy * dy)
            if away <= Spotted.RANGE and list:size() > 0 then
                local known = s.known[id]
                if not known then
                    levels = levels or {}
                    known = recognisedBySkill(player, record, levels)
                end
                if known then result[#result + 1] = { id = id, record = record, zone = zone, away = away } end
            end
        end
    end
    return result
end

local function nearer(a, b)
    if a.away ~= b.away then return a.away < b.away end
    return tostring(a.id) < tostring(b.id)
end

local function nearestFirst(finds)
    if #finds > 1 then table.sort(finds, nearer) end
    return finds
end

function Spotted.finds(player)
    return nearestFirst(collectFinds(player))
end

local function sameFinds(finds, copies)
    for _, find in ipairs(finds) do if not copies[find.id] then return false end end
    local count = 0
    for _ in pairs(copies) do count = count + 1 end
    return #finds == count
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

-- What a find's items can differ in (forageSystem sets them when it makes
-- them), mirrored so the menu and tooltip show this one.
local MIRRORED = { { "getPoisonPower", "setPoisonPower" }, { "getPoisonDetectionLevel", "setPoisonDetectionLevel" },
    { "getAge", "setAge" }, { "getCondition", "setCondition" }, { "getCurrentUses", "setCurrentUses" },
    { "isRotten", "setRotten" }, { "isBurnt", "setBurnt" } }
local function copy(original)
    local item = instanceItem(original:getFullType())
    if not item then return nil end
    for _, pair in ipairs(MIRRORED) do
        local get, set = original[pair[1]], item[pair[2]]
        if type(get) == "function" and type(set) == "function" then
            local ok, value = pcall(get, original)
            if ok and value ~= nil then pcall(set, item, value) end
        end
    end
    return item
end

-- Bring the list in line with what is spotted now; a find keeps its copies
-- while it lasts, so a selection in the window survives a refresh.
function Spotted.sync(playerIndex, player)
    local s = state(playerIndex)
    local finds = collectFinds(player)
    if sameFinds(finds, s.copies) then return s.container, #finds end
    local current = {}
    for _, find in ipairs(finds) do current[find.id] = find end
    for id, items in pairs(s.copies) do
        if not current[id] then
            for _, item in ipairs(items) do
                s.container:Remove(item)
                retired[item] = true
                findOf[item], originalOf[item] = nil, nil
            end
            s.copies[id] = nil
            asked[id] = nil
        end
    end
    for _, find in ipairs(nearestFirst(finds)) do
        if not s.copies[find.id] then
            local items, list = {}, find.record.itemList
            for i = 0, list:size() - 1 do
                local original = list:get(i)
                local item = copy(original)
                if item then
                    findOf[item], originalOf[item] = find.id, original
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

-- A row being tried on copies (see ItemMenu): what it moves, what it meant
-- to do with copies, and whether it wanted something after a move.
local trying
local function enlist(list, item)
    for _, known in ipairs(list) do if known == item then return end end
    list[#list + 1] = item
end

-- Whether a find's forage action is in the player's queue now.
local function inQueue(character, id)
    local queue = character and ISTimedActionQueue.getTimedActionQueue(character)
    for _, action in ipairs(queue and queue.queue or {}) do
        if action.Type == "ISForageAction" and action.iconID == id then return true end
    end
    return false
end

-- Windows a row opens while it is tried (the game adds them to the screen
-- only on the next frame, so they are caught as they are added). Menus and
-- tooltips are not windows of the row.
local NOT_WINDOWS = { ISContextMenu = true, ISToolTip = true, ISToolTipInv = true }

function Spotted.trial(run, playerIndex)
    local outer = trying
    local did = { picked = {}, held = {}, replay = {}, calls = {}, followUp = false, others = {}, windows = {} }
    local cell = getCell and getCell()
    local dragBefore = cell and playerIndex and cell:getDrag(playerIndex) or nil
    trying = did
    local ok, err = pcall(run)
    trying = outer
    if not ok then
        Log.fault(nil, "Spotted.trial", err)
        did.failed = true
    end
    -- A copy counts as picked up only when its find is in the queue now.
    local character = playerIndex and getSpecificPlayer(playerIndex)
    local picked = {}
    for _, copy in ipairs(did.picked) do
        local id = findOf[copy]
        if id and inQueue(character, id) then picked[#picked + 1] = copy end
    end
    did.picked = picked
    -- A window or a placing cursor opened on a copy would act on the copy.
    local drag = cell and playerIndex and cell:getDrag(playerIndex) or nil
    did.opened = #did.windows > 0 or (drag ~= nil and drag ~= dragBefore)
    function did.undoView()
        for _, window in ipairs(did.windows) do
            pcall(function()
                if JoypadState and getJoypadFocus and playerIndex and getJoypadFocus(playerIndex) == window then setJoypadFocus(playerIndex, nil) end
                if window.removeFromUIManager then window:removeFromUIManager() end
                if window.setVisible then window:setVisible(false) end
            end)
        end
        if drag ~= nil and drag ~= dragBefore then pcall(function() cell:setDrag(nil, playerIndex) end) end
    end
    -- What else the row queued waits to see whether the row is run again;
    -- a row that only moved things gets it back now, in order.
    function did.release() for _, action in ipairs(did.others) do ISTimedActionQueue.add(action) end end
    return did
end

-- One of LootBox's own rows about this very item, run on a copy: it is done
-- on the real item instead, by run(real).
function Spotted.standIn(item, run)
    if not trying or not (findOf[item] or retired[item]) then return false end
    enlist(trying.replay, item)
    if run then
        trying.calls[item] = trying.calls[item] or {}
        table.insert(trying.calls[item], run)
    end
    return true
end

-- What replaces a transfer may be given a follow-up for the copy; there is
-- none to run on a copy, so the row is run again once the real item is there.
local function noFollowUp() if trying then trying.followUp = true end end
-- What replaces a transfer is handled by callers as a transfer (the game's own
-- eating puts an item back where it came from and calls setAllowMissingItems
-- on that transfer), so every transfer method answers, doing nothing.
local function nothing() end
local function transferLike(action)
    for key, value in pairs(ISInventoryTransferAction or {}) do
        if type(value) == "function" and key ~= "new" and key ~= "getExtraLogData" and action[key] == nil then action[key] = nothing end
    end
    action.setOnComplete = noFollowUp
    return action
end
local function ignore(character)
    return transferLike(setmetatable({ ignoreAction = true, character = character, Type = "LootBoxSpottedIgnored" },
        { __index = ISBaseTimedAction }))
end

local function queued(character, id)
    local queue = ISTimedActionQueue.getTimedActionQueue(character)
    for _, action in ipairs(queue and queue.queue or {}) do
        if action.Type == "ISForageAction" and action.iconID == id then return true end
    end
    return asked[id] ~= nil and now() - asked[id] < ASK_MS and now() >= asked[id]
end

-- Where the player can stand to pick a find up: a free tile next to it with
-- nothing between, as the game's forage action requires.
local function standable(square, beside)
    return beside ~= nil and beside:isFree(false) and not square:isBlockedTo(beside) and not beside:isBlockedTo(square)
end

-- The walk to a find, or false when already beside it with nothing queued
-- first (as the game's own walkAdj judges, and with nothing between), or nil
-- when there is nowhere beside it to stand. It goes into the queue with the
-- forage action, just before it.
local function walk(character, square)
    local queue = ISTimedActionQueue.getTimedActionQueue(character)
    local here = character:getCurrentSquare()
    if (not queue or #queue.queue == 0) and here then
        local dx, dy = math.abs(square:getX() + 0.5 - character:getX()), math.abs(square:getY() + 0.5 - character:getY())
        if dx <= 1.6 and dy <= 1.6 and here:canReachTo(square) and not square:isBlockedTo(here) then return false end
    end
    local adjacent = AdjacentFreeTileFinder.Find(square, character)
    if not standable(square, adjacent) then
        adjacent = nil
        local cell, best = getCell and getCell(), math.huge
        for dx = -1, 1 do
            for dy = -1, 1 do
                local beside = cell and (dx ~= 0 or dy ~= 0) and cell:getGridSquare(square:getX() + dx, square:getY() + dy, square:getZ())
                if beside and standable(square, beside) then
                    local far = (beside:getX() + 0.5 - character:getX()) ^ 2 + (beside:getY() + 0.5 - character:getY()) ^ 2
                    if far < best then adjacent, best = beside, far end
                end
            end
        end
    end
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
    local action = Spotted.forage(character, item, destination)
    -- A copy counts as taken when its find is (or already was) on its way.
    if trying and id and (not action.ignoreAction or queued(character, id)) then enlist(trying.picked, item) end
    return action
end

function Spotted.forage(character, item, destination)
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
    if walkThere == nil then
        if HaloTextHelper and HaloTextHelper.addBadText then HaloTextHelper.addBadText(character, "Cannot reach that find") end
        return ignore(character)
    end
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
    local action = transferLike(ISForageAction:new(character, id, data, target, icon.itemType))
    action.lootBoxSpotted = true
    if walkThere then
        walking = walking or {}
        walking[action] = walkThere
    end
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

-- Picking up for a menu row ------------------------------------------------

-- A row chosen on copies waits here until its finds are picked up, then gets
-- the real items. In single player the game hands over the very items the
-- find's record holds, which each copy copies. In multiplayer the server makes
-- them anew: new items of each copy's kind, carried or on the player's own
-- tile, that no other waiting row has claimed.
local pending, claimed, deferred = {}, {}, {}
local SETTLE_MS, LIMIT_MS = 3000, 120000

function Spotted.waiting() return #pending > 0 end

function Spotted.realize(playerIndex, copies, done)
    local character = getSpecificPlayer(playerIndex)
    if not character then return done(nil) end
    local ids, firsts, zones, originals, s = {}, {}, {}, {}, state(playerIndex)
    for _, copy in ipairs(copies) do
        local id = findOf[copy]
        -- A copy whose find is gone stands for nothing that can still be picked up.
        if not id then return done(nil) end
        originals[copy] = originalOf[copy]
        if not ids[id] then ids[id], zones[id] = true, s.zoneOf[id]; firsts[#firsts + 1] = copy end
    end
    if #firsts == 0 then return done(nil) end
    local known
    if isClient and isClient() then
        known = {}
        local function remember(item) known[item:getID()] = true end
        Items.eachCarried(character, remember)
        Items.eachNearby(character, remember)
    end
    takeAll(playerIndex, firsts)
    pending[#pending + 1] = { player = character, ids = ids, zones = zones, copies = copies, originals = originals,
        known = known, done = done, since = now() }
end

-- Claims last until no row waits, so two rows never get the same item.
local function finish(follow, real) follow.done(real) end

-- The very item, now the player's: carried, or dropped on the ground where
-- the game puts what is too heavy (at whichever find it was picked up).
local function arrived(player, item)
    local holder = item.getContainer and item:getContainer()
    if holder and holder:isInCharacterInventory(player) then return true end
    return item.getWorldItem ~= nil and item:getWorldItem() ~= nil
end

-- true once the follow-up is settled, given its items or given up.
local function settle(follow)
    if now() - follow.since >= LIMIT_MS or now() < follow.since then
        Log.trace(nil, "SPOTTED", "follow-up", "too late", "copies", #follow.copies)
        finish(follow, nil)
        return true
    end
    local queue = ISTimedActionQueue.getTimedActionQueue(follow.player)
    for _, action in ipairs(queue and queue.queue or {}) do
        -- Still walking there or picking up (the walk is queued with its pick-up).
        if action.Type == "ISForageAction" and follow.ids[action.iconID] then follow.idle = nil; return false end
    end
    -- A pick-up happened only where the game took the find off its records; a
    -- cancelled one leaves it there, and nothing that arrives stands in for it.
    for id in pairs(follow.ids) do
        local zone = follow.zones[id] and type(forageData) == "table" and forageData[follow.zones[id]]
        if zone and type(zone.forageIcons) == "table" and zone.forageIcons[id] then
            Log.trace(nil, "SPOTTED", "follow-up", "not picked up", "copies", #follow.copies)
            finish(follow, nil)
            return true
        end
    end
    local real
    if not follow.known then
        real = follow.originals
        for _, copy in ipairs(follow.copies) do
            local item = real[copy]
            if not item or not arrived(follow.player, item) then real = nil; break end
        end
    else
        real = {}
        local needed, used, remaining = {}, {}, #follow.copies
        -- The first copy of a kind gets the first new item of that kind.
        for i = remaining, 1, -1 do
            local copy = follow.copies[i]
            local kind = copy:getFullType()
            needed[kind] = needed[kind] or {}
            table.insert(needed[kind], copy)
        end
        local function consider(item)
            if not claimed[item] and not used[item] and not follow.known[item:getID()] then
                local copies = needed[item:getFullType()]
                if copies and #copies > 0 then
                    real[table.remove(copies)] = item
                    used[item] = true
                    remaining = remaining - 1
                    return remaining == 0
                end
            end
        end
        Items.eachCarried(follow.player, consider)
        if remaining > 0 then Items.eachNearby(follow.player, consider) end
        if remaining == 0 then
            for item in pairs(used) do claimed[item] = true end
        else real = nil end
    end
    if real then finish(follow, real); return true end
    follow.idle = follow.idle or now()
    if now() - follow.idle >= SETTLE_MS then
        Log.trace(nil, "SPOTTED", "follow-up", "no real items", "copies", #follow.copies)
        finish(follow, nil)
        return true
    end
    return false
end

function Spotted.settlePending()
    if #deferred > 0 then
        local waiting = deferred
        deferred = {}
        for _, run in ipairs(waiting) do Log.guard("Spotted.deferred", run) end
    end
    if #pending == 0 then return end
    for index = #pending, 1, -1 do
        local ok, finished = pcall(settle, pending[index])
        if not ok then Log.fault(nil, "Spotted.settle", finished) end
        if not ok or finished then table.remove(pending, index) end
    end
    -- A copy stays a copy for as long as anything holds it.
    if #pending == 0 then for item in pairs(claimed) do claimed[item] = nil end end
end

-- The items of one or more finds get the game's own menu for them, every row
-- of it picking the finds up first, under two rows of their own: pick them up,
-- or everything spotted.
function Spotted.menu(playerIndex, items, x, y, build, original)
    local ok, context = pcall(ItemMenu.borrow, {
        build = build or function() return ISContextMenu.get(playerIndex, x, y) end,
        trial = function(run) return Spotted.trial(run, playerIndex) end,
        selection = items,
        -- The game's menu for the real items, where they are now.
        rebuild = original and function(real, copies)
            local character = getSpecificPlayer(playerIndex)
            local list, carried, seen = {}, true, {}
            for _, copy in ipairs(copies) do
                local item = real[copy]
                if item and not seen[item] then
                    seen[item] = true
                    list[#list + 1] = item
                    local holder = item:getContainer()
                    if not holder or not character or not holder:isInCharacterInventory(character) then carried = false end
                end
            end
            if #list == 0 then return nil end
            return original(playerIndex, carried, list, x, y)
        end or nil,
        -- A menu made again closes the one on screen, so that waits for none.
        idle = function()
            local open = getPlayerContextMenu and getPlayerContextMenu(playerIndex)
            return not (open and open.isAnyVisible and open:isAnyVisible()) and not (ISMouseDrag and ISMouseDrag.dragging)
        end,
        later = function(run) deferred[#deferred + 1] = run end,
        say = function(text)
            local character = getSpecificPlayer(playerIndex)
            if character and HaloTextHelper and HaloTextHelper.addBadText then HaloTextHelper.addBadText(character, text) end
        end,
        isStandIn = function(value) return findOf[value] ~= nil end,
        forbidden = function(value) return Spotted.owns(value) end,
        realize = function(copies, done) Spotted.realize(playerIndex, copies, done) end,
    })
    if not ok then
        Log.fault(nil, "Spotted.menu", context)
        context = ISContextMenu.get(playerIndex, x, y)
    end
    if not context then return nil end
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
    if others then
        local all = context:addOptionOnTop("Pick up everything spotted", playerIndex, takeAll, every)
        all.iconTexture = icon
    end
    local option = context:addOptionOnTop(count == 1 and ("Pick up " .. name) or ("Pick up these " .. count .. " finds"), playerIndex, takeAll, items)
    option.iconTexture = icon
    return context
end

local function menu(original)
    return function(player, isInPlayerInventory, items, x, y, ...)
        if not isInPlayerInventory then
            local spotted = spottedItems(items)
            if #spotted > 0 then
                local rest = pack(...)
                return Spotted.menu(player, spotted, x, y, function()
                    return original(player, isInPlayerInventory, items, x, y, unpack(rest, 1, rest.n))
                end, original)
            end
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
-- The item a game object stands for, if it has a getOwner (a fluid container's
-- wrapper). Asked without calling what is not there: the game prints a stack
-- trace for every failed call, even one that is caught.
local function getOwnerMethod(value) return value.getOwner end

function Spotted.ownerOf(value)
    local kind = type(value)
    if value == nil or kind == "string" or kind == "number" or kind == "boolean" or kind == "function" then return nil end
    if kind == "table" and getmetatable(value) == nil then return nil end
    local ok, get = pcall(getOwnerMethod, value)
    if not ok or get == nil then return nil end
    local done, owner = pcall(get, value)
    return done and owner or nil
end

local function holdCopy(value)
    if findOf[value] == nil and not retired[value] then
        -- A fluid container's wrapper names the item that owns it.
        value = Spotted.ownerOf(value)
        if value == nil or (findOf[value] == nil and not retired[value]) then return false end
    end
    if trying then enlist(trying.held, value) end
    return true
end

local function namesCopy(action)
    if type(action) ~= "table" then return false end
    -- Nothing to look for while there are no copies at all.
    local any = false
    for _ in pairs(findOf) do any = true; break end
    if not any then for _ in pairs(retired) do any = true; break end end
    if not any then return false end
    local found = false
    for _, value in pairs(action) do
        if holdCopy(value) then
            if not trying then return true end
            found = true
        elseif type(value) == "table" then
            for _, inner in ipairs(value) do
                if holdCopy(inner) then
                    if not trying then return true end
                    found = true
                end
            end
        end
    end
    return found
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
    local finds = collectFinds(player)
    if sameFinds(finds, s.copies) then return false end
    local ids = {}
    for _, find in ipairs(nearestFirst(finds)) do ids[#ids + 1] = tostring(find.id) end
    local wanted = table.concat(ids, ",")
    -- Asked once for a given set: a window that does not rebuild its list is
    -- not asked again every half second.
    if s.asked == wanted then return false end
    s.asked = wanted
    return true
end

function Spotted.tick()
    Spotted.settlePending()
    -- A forage action is queued in the same call that makes it; one that was
    -- not by now never will be, so its walk is let go.
    walking = nil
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
                local x, y, nearby
                for id in pairs(s.zoneOf) do
                    if s.near[id] and now() - s.near[id] <= GRACE_MS then
                        if not nearby then x, y, nearby = player:getX(), player:getY(), {} end
                        keepNear(s, id, forageData, x, y, nearby)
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
    -- While a row is tried on copies, everything else it queues waits too.
    local function waits(action)
        if not trying or type(action) ~= "table" or action.lootBoxSpotted or action.ignoreAction then return false end
        trying.others[#trying.others + 1] = action
        return true
    end
    ISTimedActionQueue.add = function(action, ...)
        if namesCopy(action) then return nil end
        if waits(action) then return nil end
        local walkThere = walking and type(action) == "table" and walking[action]
        if walkThere then walking[action] = nil; add(walkThere) end
        return add(action, ...)
    end
    if addAfter then
        ISTimedActionQueue.addAfter = function(previous, action, ...)
            if namesCopy(action) then return nil end
            if waits(action) then return nil end
            -- After something a tried row's own queue holds back: picking up comes first.
            if trying then
                for _, kept in ipairs(trying.others) do
                    if kept == previous then return ISTimedActionQueue.add(action, ...) end
                end
            end
            local walkThere = walking and type(action) == "table" and walking[action]
            if walkThere then
                walking[action] = nil
                if not addAfter(previous, walkThere) then return nil end
                return addAfter(walkThere, action, ...)
            end
            return addAfter(previous, action, ...)
        end
    end
    -- Windows opened while a row is tried on copies.
    if ISUIElement and ISUIElement.addToUIManager then
        local addToUIManager = ISUIElement.addToUIManager
        ISUIElement.addToUIManager = function(self, ...)
            if trying and type(self) == "table" and not NOT_WINDOWS[self.Type] then
                for _, known in ipairs(trying.windows) do if known == self then return addToUIManager(self, ...) end end
                trying.windows[#trying.windows + 1] = self
            end
            return addToUIManager(self, ...)
        end
    end
    -- A hotbar slot would first take off what is there; a copy is just picked up.
    if ISHotbar and ISHotbar.attachItem then
        local attachItem = ISHotbar.attachItem
        ISHotbar.attachItem = function(self, item, ...)
            if findOf[item] and self.chr then
                -- Tried on a copy: attach it once it is the real item.
                if trying then return enlist(trying.held, item) end
                return takeAll(self.chr:getPlayerNum(), { item })
            end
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
    -- LootBox's own rows about one item ask first whether it is a copy being tried.
    require("LootBox/App").standIn = Spotted.standIn
    Events.OnTick.Add(function() Log.guard("Spotted.tick", Spotted.tick) end)
end

return Spotted
