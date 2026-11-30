local available = pcall(require, "ISUI/InventoryWindow/ISInventoryWindowContainerControls")
local Matching = {}
if not available or not ISInventoryWindowControlHandler or not ISInventoryWindowControlHandler.derive
    or not ISInventoryWindowContainerControls or not ISInventoryWindowContainerControls.AddHandler
    or type(ISInventoryWindowContainerControls_HandlerList) ~= "table" then
    function Matching.install() return false end
    return Matching
end

local Act = require "LootBox/Act"
local App = require "LootBox/App"
local Labels = require "LootBox/Labels"
local Log = require "LootBox/Log"
local Sort = require "LootBox/Sort"
local Handler = ISInventoryWindowControlHandler:derive("LootBoxMatchingTransfer")

local modes = {
    displayed = {
        peer = "ISInventoryWindowControlHandler_TransferSameType",
        title = "Match Displayed",
        tooltip = "Put items from all your bags into the open container, if it already holds the same kind.",
    },
    nearby = {
        peer = "ISInventoryWindowControlHandler_TransferSameTypeMultiContainer",
        title = "Match Nearby",
        tooltip = "Put items from all your bags into nearby containers that already hold the same kind.",
    },
}

local function peerPresent(mode)
    for _, class in ipairs(ISInventoryWindowContainerControls_HandlerList) do
        if class.Type == modes[mode].peer then return true end
    end
    return false
end

-- Put Away and Smart Take appear only while they have something to do. Their question costs more,
-- so the answer is kept for a moment because the windows ask every frame.
local function worthwhile(self, count)
    local page = self.lootWindow or self.inventoryWindow
    if page and page.isCollapsed then return false end
    local app = App.get(self.playerNum)
    if not app then return false end
    local stamp, inventory, loot = getTimestampMs(), getPlayerInventory and getPlayerInventory(self.playerNum), getPlayerLoot(self.playerNum)
    local seen = tostring(inventory and inventory.inventoryPane and inventory.inventoryPane.refreshContainerCount) .. ":"
        .. tostring(loot and loot.inventoryPane and loot.inventoryPane.refreshContainerCount)
    local first = self.worthwhile == nil or self.checkedFor ~= self.container
    -- Walking and running jobs change containers constantly; the answer can wait for them.
    if first or (self.checkedSeen ~= seen and stamp - self.checkedAt >= 700 and not Act.moving(self.playerObj)
        and not (app.active and app:active())) then
        self.checkedAt, self.checkedFor, self.checkedSeen = stamp, self.container, seen
        self.worthwhile = Log.guard(self.Type, count, self) == true
    end
    return self.worthwhile
end

local function hidden(self)
    if self.isMouseOver and self.control then self:onMouseOutButton() end
    return false
end

-- What the Match buttons' answer depends on, as far as the windows show it.
local function shown(inventory, loot)
    local mine, theirs = inventory and inventory.inventoryPane, loot and loot.inventoryPane
    return tostring(mine and mine.refreshContainerCount) .. ":" .. tostring(theirs and theirs.refreshContainerCount) .. ":"
        .. tostring(theirs and theirs.inventory) .. ":" .. tostring(loot and loot.backpacks and #loot.backpacks)
end

-- The Match buttons ask a quick question, so they answer within a tenth of a second when the
-- windows change and look again twice a second, walking or not, job or not: something can change
-- without the windows saying so, such as a container's contents arriving from the server. Both
-- buttons share one reading of a moment.
local AGAIN_MS, SOON_MS = 500, 100
local presence = {}
local function present(app, playerNum, key, stamp)
    local known = presence[playerNum]
    if known and known.app == app and known.key == key and stamp >= known.at and stamp - known.at < SOON_MS then return known.value end
    local value = Log.guard("Matching.presence", function() return app.world:matchingPresence() end) or {}
    presence[playerNum] = {app = app, key = key, at = stamp, value = value}
    return value
end

function Handler:shouldBeVisible()
    if getCore():isTutorial() or not peerPresent(self.mode) then return hidden(self) end
    if App.preference("matchingTransferButtons") == false then return hidden(self) end
    local player = self.playerObj
    local loot = getPlayerLoot(self.playerNum)
    if not player or not player:getCurrentSquare() or not loot or not loot.inventoryPane or not loot.inventoryPane.inventory then return hidden(self) end
    if player:getInventory():isEmpty() or self.inventoryWindow.isCollapsed then return hidden(self) end
    if self.mode == "displayed" and loot.inventoryPane.inventory:isEmpty() then return hidden(self) end
    local app = App.get(self.playerNum)
    if not app then return hidden(self) end
    local stamp = getTimestampMs()
    local since = self.answeredAt and stamp - self.answeredAt
    -- Within a tenth of a second nothing is asked, so nothing is worked out either.
    if not since or since < 0 or since >= SOON_MS then
        local key = shown(self.inventoryWindow, loot)
        if not since or since < 0 or since >= AGAIN_MS or key ~= self.answeredFor then
            self.answeredAt, self.answeredFor = stamp, key
            self.answer = present(app, self.playerNum, key, stamp)[self.mode] == true
        end
    end
    if not self.answer then return hidden(self) end
    return true
end

function Handler:getControl()
    local button = self:getButtonControl(modes[self.mode].title)
    local height = getTextManager():getFontHeight(UIFont.Small)
    button.textColor = {r = 0.68, g = 0.86, b = 0.75, a = 1}
    button:setHeight(height + 4)
    button:setTooltip(modes[self.mode].tooltip)
    button:setOnMouseOverFunction(self.onMouseOverButton)
    button:setOnMouseOutFunction(self.onMouseOutButton)
    self.control = button
    return button
end

-- What a click would move, for the highlight while hovering.
function Handler:getItemsToTransfer()
    local app = App.get(self.playerNum)
    if not app then return {}, {} end
    local records, _, err = app.world:matchingRecords(self.mode)
    self.matchingError = err
    local items, selected = {}, {}
    for _, record in ipairs(records or {}) do
        items[#items + 1] = record.item
        selected[record.item] = true
    end
    return items, selected
end

function Handler:onMouseOverButton()
    local stamp = getTimestampMs()
    local loot = getPlayerLoot(self.playerNum)
    local inventoryRevision = self.inventoryWindow.inventoryPane.refreshContainerCount
    local lootRevision = loot and loot.inventoryPane and loot.inventoryPane.refreshContainerCount
    local inventoryContainer = self.inventoryWindow.inventoryPane.inventory
    local lootContainer = loot and loot.inventoryPane and loot.inventoryPane.inventory
    if not self.isMouseOver or not self.highlightStamp or stamp - self.highlightStamp >= 250
        or self.inventoryRevision ~= inventoryRevision or self.lootRevision ~= lootRevision
        or self.inventoryContainer ~= inventoryContainer or self.lootContainer ~= lootContainer then
        local _, selected = self:getItemsToTransfer()
        self.itemsToTransferMap = selected
        self.highlightStamp, self.inventoryRevision, self.lootRevision = stamp, inventoryRevision, lootRevision
        self.inventoryContainer, self.lootContainer = inventoryContainer, lootContainer
    end
    self.isMouseOver = true
    self.inventoryWindow.inventoryPane:setItemsToHighlight(self.control, self.itemsToTransferMap)
end

function Handler:onMouseOutButton()
    self.inventoryWindow.inventoryPane:setItemsToHighlight(self.control, nil)
    self.isMouseOver, self.highlightStamp, self.itemsToTransferMap = false, nil, nil
end

function Handler:perform()
    if isGamePaused() then return end
    local app = App.get(self.playerNum)
    if not app then return end
    local id = Log.intent("toolbar.match-" .. self.mode, modes[self.mode].title, app.player)
    local records, _, err = app.world:matchingRecords(self.mode)
    if not records then Matching.UI.say(self.playerNum, err); Log.warn(id, "REFUSED", "reason", err); return nil, err end
    local types, seen = {}, {}
    for _, record in ipairs(records) do
        local fullType = tostring(record.item:getFullType())
        if not seen[fullType] then types[#types + 1] = fullType; seen[fullType] = true end
    end
    if #types == 0 then
        Log.info(id, "END", "state", "nothing-to-do")
        Matching.UI.say(self.playerNum, "Nothing matches")
        return true
    end
    return Matching.UI.act(self.playerNum, {shortcutIntent = "matching:" .. self.mode, scope = "inventory", includeInventory = false, includeBags = true,
        filter = {all = false, ids = {}, types = types}, sourceLabels = {},
        destination = {kind = "matching", mode = self.mode, labels = {}}}, {interaction = id})
end

function Handler:new()
    return ISInventoryWindowControlHandler.new(self)
end

local Displayed = Handler:derive("LootBoxMatchingTransferDisplayed")
Displayed.mode = "displayed"
local Nearby = Handler:derive("LootBoxMatchingTransferNearby")
Nearby.mode = "nearby"
local Condense = ISInventoryWindowControlHandler:derive("LootBoxCondense")

function Condense:shouldBeVisible()
    if getCore():isTutorial() then return false end
    local peer
    for _, class in ipairs(ISInventoryWindowContainerControls_HandlerList) do
        if class.Type == "ISInventoryWindowControlHandler_TransferAll" then peer = true; break end
    end
    if not peer then return false end
    if App.preference("condenseButton") == false then return false end
    local player = self.playerObj
    return player ~= nil and player:getCurrentSquare() ~= nil and not player:getInventory():isEmpty()
end

function Condense:getControl()
    local mode = App.preference("condenseRebalance") and "Optimize bag contents" or "Pack main inventory, heaviest first"
    local scope = App.preference("condenseUseUnequipped") and "Equipped and unequipped carried bags" or "Equipped bags only"
    local nested = App.preference("condenseNested") and "Nested contents included" or "Nested contents left in place"
    local button = self:getButtonControl("Condense")
    button:setTooltip(mode .. ".\n" .. scope .. ". " .. nested
        .. ".\nThe bags themselves stay where they are.")
    self.control = button
    return button
end

function Condense:perform()
    if isGamePaused() then return end
    Matching.UI.condense(self.playerNum)
end

function Condense:new()
    return ISInventoryWindowControlHandler.new(self)
end

-- Put Away: what is carried and belongs in storage at hand.
local PutAway = Handler:derive("LootBoxPutAway")
local MAX_TIP = 10

function PutAway:shouldBeVisible()
    if getCore():isTutorial() or App.preference("putAwayButton") == false then return hidden(self) end
    local player = self.playerObj
    if not player or not player:getCurrentSquare() or player:getInventory():isEmpty() then return hidden(self) end
    local app = App.get(self.playerNum)
    if not app or Labels.none(app.state.containerLabels) or self.inventoryWindow.isCollapsed then return hidden(self) end
    -- Coming home, or a new label, changes the answer without anything moving in the windows.
    local near = app.world:nearStorage()
    if near ~= self.near then self.near, self.checkedSeen = near, nil end
    if not worthwhile(self, function(handler) return #(handler:getItemsToTransfer()) > 0 end) then return hidden(self) end
    return true
end

function PutAway:getControl()
    local button = self:getButtonControl("Put Away (" .. (self.count or 0) .. ")")
    button:setHeight(getTextManager():getFontHeight(UIFont.Small) + 4)
    button.textColor = {r = 0.93, g = 0.64, b = 0.29, a = 1}
    button:setTooltip(self.tip)
    button:setOnMouseOverFunction(self.onMouseOverButton)
    button:setOnMouseOutFunction(self.onMouseOutButton)
    self.control = button
    return button
end

-- "Nails (8): Kitchen crate", most first.
function PutAway.preview(entries)
    local groups, byText = {}, {}
    for _, entry in ipairs(entries) do
        local text = tostring(entry.item:getDisplayName()) .. "|" .. entry.storage.key
        local known = byText[text]
        if not known then
            known = {name = tostring(entry.item:getDisplayName()), storage = entry.storage, count = 0}
            byText[text] = known
            groups[#groups + 1] = known
        end
        known.count = known.count + 1
    end
    Sort(groups, function(entry) return -entry.count, entry.name end)
    local lines = {"Walk over and put these in their places."}
    for index = 1, math.min(MAX_TIP, #groups) do
        local entry = groups[index]
        lines[#lines + 1] = entry.name .. (entry.count > 1 and " (" .. entry.count .. ")" or "") .. ": " .. entry.storage.name
    end
    if #groups > MAX_TIP then lines[#lines + 1] = "and " .. (#groups - MAX_TIP) .. " more" end
    return table.concat(lines, "\n")
end

function PutAway:getItemsToTransfer()
    local app = App.get(self.playerNum)
    if not app then return {}, {} end
    local entries, items, selected = app.world:putAway(), {}, {}
    self.count, self.tip = #entries, PutAway.preview(entries)
    for index, entry in ipairs(entries) do items[index], selected[entry.item] = entry.item, true end
    return items, selected
end

function PutAway:perform()
    if isGamePaused() then return end
    return Matching.UI.putAway(self.playerNum, "toolbar.put-away")
end

local lootAvailable = pcall(require, "ISUI/LootWindow/ISLootWindowContainerControls")
local SmartTake = ISInventoryWindowControlHandler:derive("LootBoxSmartTake")

function SmartTake:shouldBeVisible()
    if getCore():isTutorial() then return hidden(self) end
    if App.preference("matchingTransferButtons") == false then return hidden(self) end
    local list = self.floor and ISLootWindowContainerControls_FloorHandlerList or ISLootWindowContainerControls_HandlerList
    local present = false
    for _, class in ipairs(list or {}) do if class.Type == self.peer then present = true; break end end
    if not present or not self.playerObj or not self.playerObj:getCurrentSquare()
        or not self.container then return hidden(self) end
    if not worthwhile(self, function(handler)
        local app = App.get(handler.playerNum)
        return app ~= nil and app.world:smartLootAny(handler.mode, handler.container, App.preference("smartTakeAllContainers"))
    end) then return hidden(self) end
    return true
end

function SmartTake:getControl()
    local title = self.mode == "all" and "Smart Take All" or "Smart Take Matching"
    local button = self:getButtonControl(title)
    local height = getTextManager():getFontHeight(UIFont.Small)
    button:setHeight(height + 4)
    button.textColor = {r = 0.68, g = 0.86, b = 0.75, a = 1}
    button:setTooltip((self.mode == "all" and "Take everything from the open containers."
        or "Take what you already carry some of, anywhere in your bags.")
        .. "\nBags with similar items first, then other bags, then main inventory.")
    button:setOnMouseOverFunction(self.onMouseOverButton)
    button:setOnMouseOutFunction(self.onMouseOutButton)
    self.control = button
    return button
end

function SmartTake:getItemsToTransfer()
    local app = App.get(self.playerNum)
    if not app then return {}, {} end
    local records = app.world:smartLootRecords(self.mode, self.container, App.preference("smartTakeAllContainers"))
    local items, selected = {}, {}
    for _, record in ipairs(records or {}) do
        items[#items + 1], selected[record.item] = record.item, true
    end
    return items, selected
end

function SmartTake:onMouseOverButton()
    local stamp = getTimestampMs()
    if not self.isMouseOver or self.highlightContainer ~= self.container
        or not self.highlightStamp or stamp - self.highlightStamp >= 250 then
        local _, selected = self:getItemsToTransfer()
        self.itemsToTransferMap, self.highlightStamp, self.highlightContainer = selected, stamp, self.container
    end
    self.isMouseOver = true
    self.lootWindow.inventoryPane:setItemsToHighlight(self.control, self.itemsToTransferMap)
end

function SmartTake:onMouseOutButton()
    if self.lootWindow and self.lootWindow.inventoryPane then self.lootWindow.inventoryPane:setItemsToHighlight(self.control, nil) end
    self.isMouseOver, self.highlightStamp, self.itemsToTransferMap = false, nil, nil
end

function SmartTake:perform()
    if isGamePaused() then return end
    local app = App.get(self.playerNum)
    if not app then return end
    local allContainers = App.preference("smartTakeAllContainers")
    local id = Log.intent("toolbar.smart-take-" .. self.mode, self.mode == "all" and "Smart Take All" or "Smart Take Matching", app.player,
        "container", Log.container(self.container, app.player), "allContainers", allContainers)
    local records, err, sources = app.world:smartLootRecords(self.mode, self.container, allContainers)
    if not records then Matching.UI.say(self.playerNum, err); Log.warn(id, "REFUSED", "reason", err); return nil, err end
    if #records == 0 then
        Log.info(id, "END", "state", "nothing-to-do")
        Matching.UI.say(self.playerNum, "Nothing to take")
        return true
    end
    local types, seen = {}, {}
    for _, record in ipairs(records) do
        local fullType = tostring(record.item:getFullType())
        if not seen[fullType] then types[#types + 1], seen[fullType] = fullType, true end
    end
    return Matching.UI.act(self.playerNum, {shortcutIntent = "smart:" .. self.mode, scope = allContainers and "lootPane" or "container",
        sourceContainer = not allContainers and self.container or nil, sourceContainers = allContainers and sources or nil,
        includeInventory = false, includeBags = false, excludeUnwanted = true, sourceLabels = {},
        filter = {all = self.mode == "all", ids = {}, types = types}, destination = {kind = "inventory", labels = {}}}, {interaction = id})
end

function SmartTake:new() return ISInventoryWindowControlHandler.new(self) end

local smartClasses = {}
for _, floor in ipairs({false, true}) do
    for _, mode in ipairs({"all", "matching"}) do
        local prefix = floor and "ISLootWindowFloorControlHandler_" or "ISLootWindowObjectControlHandler_"
        local suffix = mode == "all" and "TakeAll" or "TakeSameType"
        local class = SmartTake:derive("LootBoxSmart" .. (floor and "Floor" or "Object") .. suffix)
        class.floor, class.mode, class.peer = floor, mode, prefix .. suffix
        smartClasses[#smartClasses + 1] = class
    end
end

local function installSmartTake()
    if not lootAvailable or not ISLootWindowContainerControls then return end
    for _, class in ipairs(smartClasses) do
        local list = class.floor and ISLootWindowContainerControls_FloorHandlerList or ISLootWindowContainerControls_HandlerList
        local add = class.floor and ISLootWindowContainerControls.AddFloorHandler or ISLootWindowContainerControls.AddHandler
        if type(list) == "table" and type(add) == "function" then
            add(class)
            for index = #list, 1, -1 do if list[index].Type == class.Type then table.remove(list, index) end end
            for index, peer in ipairs(list) do
                if peer.Type == class.peer then table.insert(list, index + 1, class); break end
            end
        end
    end
end

local function insertBefore(class, peer)
    ISInventoryWindowContainerControls.AddHandler(class)
    local list = ISInventoryWindowContainerControls_HandlerList
    for index = #list, 1, -1 do
        if list[index].Type == class.Type then table.remove(list, index) end
    end
    for index, candidate in ipairs(list) do
        if candidate.Type == peer then table.insert(list, index, class); return end
    end
    list[#list + 1] = class
end

local function insertAfter(class, peer)
    ISInventoryWindowContainerControls.AddHandler(class)
    local list = ISInventoryWindowContainerControls_HandlerList
    for index = #list, 1, -1 do
        if list[index].Type == class.Type then table.remove(list, index) end
    end
    for index, candidate in ipairs(list) do
        if candidate.Type == peer then table.insert(list, index + 1, class); return end
    end
    list[#list + 1] = class
end

function Matching.install(ui)
    if Matching.installed then return end
    Matching.installed, Matching.UI = true, ui
    installSmartTake()
    insertBefore(Condense, "ISInventoryWindowControlHandler_TransferAll")
    insertBefore(PutAway, Condense.Type)
    insertAfter(Displayed, modes.displayed.peer)
    insertAfter(Nearby, modes.nearby.peer)
end

Matching.Displayed, Matching.Nearby, Matching.Condense, Matching.PutAway = Displayed, Nearby, Condense, PutAway
Matching.SmartTake, Matching.smartClasses = SmartTake, smartClasses
return Matching
