-- Labels where the player is already looking: container titles, icons and
-- tooltips, "Goes to Kitchen crate" on an item, and a marker that leads there.
local App = require "LootBox/App"
local Describe = require "LootBox/Describe"
local Facts = require "LootBox/Facts"
local ItemCard = require "LootBox/ItemCard"
local TooltipLines = require "LootBox/TooltipLines"
local K = require "LootBox/UIKit"
local Labels = require "LootBox/Labels"
local Log = require "LootBox/Log"
local Spotted = require "LootBox/Spotted"

local View = { shown = {} }
local LINES_MS, SHOW_MS, NEAR_MS, MARK = 500, 20000, 5000, 8
local orders = { first = "Filled before others", last = "Filled when others are full" }

-- Containers ---------------------------------------------------------------

local function describe(app, container)
    if container:getType() == "floor" or container == app.player:getInventory() then return nil end
    local labels, details = app:labels(container), app:storageDetails(container)
    if #labels == 0 and not details.name and not details.order then return nil end
    return labels, details
end

-- "Crate: Nails, Tools +2"
function View.title(name, labels)
    return #labels > 0 and name .. ": " .. Describe.labels(labels, App.category, 2) or name
end

local function drawMark(button)
    if not button.lootBoxLabelled then return end
    local c = K.colors.accent
    button:drawRect(3, button.height - MARK - 3, MARK, MARK, 1, 0, 0, 0)
    button:drawRect(4, button.height - MARK - 2, MARK - 2, MARK - 2, 1, c.r, c.g, c.b)
end

-- The window names its icons anew at every refresh, so this starts from its own text.
local function decorate(page, button, app, titles)
    local container = button.inventory
    if Spotted.owns(container) then return end
    local labels, details = nil, nil
    if container then labels, details = describe(app, container) end
    button.lootBoxLabelled = titles and labels ~= nil and #labels > 0
    if not labels or not titles then return end
    local given = app.world:givenName(container)
    local name = given or button.name or Describe.container(container)
    -- The game compares a bag's icon with the bag's own name.
    if not container:getContainingItem() then button.name = K.fit(View.title(name, labels), math.max(80, page.width * 0.5)) end
    local tip = { given or button.tooltip or name }
    if #labels > 0 then tip[#tip + 1] = "Belongs here: " .. Describe.labels(labels, App.category, 8) end
    if details.order then tip[#tip + 1] = orders[details.order] end
    button.tooltip = table.concat(tip, "\n")
    if not button.lootBoxMark then
        button.lootBoxMark = true
        local render = button.render
        function button:render(...)
            render(self, ...)
            drawMark(self)
        end
    end
end

-- A bag keeps its own name on its icon, so only the window that shows it can say more.
local function titleBag(page, app)
    local container = page.inventoryPane and page.inventoryPane.inventory
    if not page.title or not container or not container:getContainingItem() or not App.preference("storageTitles") then return end
    local labels = app:labels(container)
    if #labels > 0 then page.title = K.fit(View.title(page.title, labels), math.max(80, page.width * 0.5)) end
end

-- Once every icon is there and before the window, or another mod, reads their names.
function View.refreshContainers(page, phase)
    if phase == "end" then
        local app = App.peek(page.player)
        if app then titleBag(page, app) end
        return
    end
    if phase ~= "buttonsAdded" then return end
    local app = App.get(page.player)
    if not app then return end
    local titles = App.preference("storageTitles")
    app.world:pass(function()
        for _, button in ipairs(page.backpacks or {}) do decorate(page, button, app, titles) end
    end)
end

-- Labels change what the windows say, so they are drawn again.
function View.refresh(playerIndex)
    for _, page in ipairs({ getPlayerInventory(playerIndex) or false, getPlayerLoot(playerIndex) or false }) do
        if page and page.refreshBackpacks then page:refreshBackpacks() end
    end
end

-- Items --------------------------------------------------------------------

function View.where(storage)
    if storage.carried then return storage.name .. " (carried)" end
    if storage.tiles == math.huge or storage.container and storage.tiles <= 2 then return storage.name end
    return storage.name .. " (" .. Facts.awayText(storage.tiles) .. ")"
end

local function lines(app, item)
    local result = {}
    local function add(text, tone) result[#result + 1] = { text = text, color = K.colors[tone] } end
    local inside = item.getInventory and item:getInventory()
    if inside then
        local labels = app:labels(inside)
        if #labels > 0 then add("Belongs inside: " .. Describe.labels(labels, App.category, 4), "accent") end
    end
    local home, placed, full = app.world:home(item)
    if home then add("Goes to " .. View.where(home), "accent")
    elseif full then add("Goes to " .. full.name .. ", which is full", "warn")
    elseif placed then add("In its place", "good") end
    if app:isKept(item) or app:isTypeKept(tostring(item:getFullType())) then add("Keep", "info") end
    if not app.world:owns(item:getContainer()) and app.world.graph
        and app.world.graph:matchesFilter(app:getChecklist(), app.world:describe(item)) then add("On your loot list", "info") end
    return result
end

local known = {}
function View.lines(item, playerIndex)
    if not item or not instanceof(item, "InventoryItem") or App.preference("storageTips") == false then return {} end
    local stamp = getTimestampMs()
    playerIndex = playerIndex or 0
    if known.item == item and known.player == playerIndex and stamp >= known.stamp and stamp - known.stamp < LINES_MS then return known.lines end
    known = { item = item, player = playerIndex, stamp = stamp, lines = {} }
    local app = App.peek(playerIndex)
    if app then known.lines = Log.guard("StorageView.lines", lines, app, item) or {} end
    return known.lines
end

-- Whose tooltip it is. Inventory panes keep the player's number in owner.player,
-- the hotbar and the equipped-item panel in owner.playerNum, and the crafting
-- window's item list, fluid bars and trading keep the player itself in owner.player.
local function playerIndex(value)
    local kind = type(value)
    if kind == "number" then return value end
    if (kind == "userdata" or kind == "table") and value.getPlayerNum then return value:getPlayerNum() end
end
-- An owner that names no player (a crafting output image drawn by another mod) leaves the
-- character the game's tooltip was given.
local function ownerOf(tip)
    local owner, native = tip.owner, tip.tooltip
    return owner and (playerIndex(owner.player) or playerIndex(owner.playerNum))
        or native and native.getCharacter and playerIndex(native:getCharacter()) or 0
end

local function drawBelow(tip)
    if tip.contextMenu then return end
    local shown = tip.item and tip:isVisible() and not (ISContextMenu.instance and ISContextMenu.instance.visibleCheck) and View.lines(tip.item, ownerOf(tip)) or {}
    if #shown == 0 then return end
    local width, height = tip.width, #shown * K.LINE + 8
    for _, line in ipairs(shown) do width = math.max(width, K.width(line.text) + 16) end
    -- Past any box another mod drew below or above the tooltip.
    local below, above = tip.lootBoxBelow or tip.height, tip.lootBoxAbove or 0
    local y = below
    -- A controller's tooltip hangs over the window it belongs to.
    if tip.anchorBottomLeft and not tip.followMouse or tip:getAbsoluteY() + y + height > getCore():getScreenHeight() then y = above - height end
    if tip:getAbsoluteY() + y < 0 then y = below end
    local x = math.min(0, getCore():getScreenWidth() - tip:getAbsoluteX() - width)
    local b, e = tip.backgroundColor, tip.borderColor
    tip:drawRect(x, y, width, height, b.a, b.r, b.g, b.b)
    tip:drawRectBorder(x, y, width, height, e.a, e.r, e.g, e.b)
    -- The card goes past these lines too.
    if y >= 0 then tip.lootBoxBelow = math.max(tip.lootBoxBelow or tip.height, y + height)
    else tip.lootBoxAbove = math.min(tip.lootBoxAbove or 0, y) end
    tip.lootBoxLeft, tip.lootBoxRight = math.min(tip.lootBoxLeft or 0, x), math.max(tip.lootBoxRight or tip.width, x + width)
    for index, line in ipairs(shown) do
        tip:drawText(line.text, x + 8, y + 4 + (index - 1) * K.LINE, line.color.r, line.color.g, line.color.b, 1, K.FONT)
    end
end

-- How far boxes drawn outside the tooltip reach: below, above, left and right
-- of it, against its final size. Boxes inside it are its own.
function View.measure(tip, boxes)
    local width, height = tip.width or 0, tip.height or 0
    local below, above, left, right = height, 0, 0, width
    for _, box in ipairs(boxes) do
        local x, y, w, h = box[1], box[2], box[3], box[4]
        local outside = y >= height or y + h <= 0 or x >= width or x + w <= 0
        if outside then
            if y >= height then below = math.max(below, y + h) end
            if y + h <= 0 then above = math.min(above, y) end
            left, right = math.min(left, x), math.max(right, x + w)
        end
    end
    tip.lootBoxBelow, tip.lootBoxAbove, tip.lootBoxLeft, tip.lootBoxRight = below, above, left, right
end

-- Where the game puts its tooltip (ISToolTipInv.render), for the card to stand in,
-- with no size: a panel under the pointer would take the hover from the window.
-- Beside the pointer, the card keeps off the square the game keeps its tooltip off
-- (24 each way around the pointer), so it never covers it. Hanging above its
-- window (a controller's), the card hangs too.
function View.standIn(tip)
    local x, y, clear = getMouseX() + 24, getMouseY() + 24, 48
    if not tip.followMouse then
        x, y, clear = tip:getX(), tip:getY(), 0
        if tip.anchorBottomLeft then x, y = tip.anchorBottomLeft.x, tip.anchorBottomLeft.y end
    end
    tip:setX(x)
    tip:setY(y)
    tip:setWidth(0)
    tip:setHeight(0)
    tip.lootBoxBelow, tip.lootBoxAbove, tip.lootBoxLeft, tip.lootBoxRight = 0, -clear, -clear, 0
    tip.lootBoxUp = not tip.followMouse and tip.anchorBottomLeft ~= nil
end

-- Tooltip replacements load after LootBox, so this waits until the game starts,
-- and looks again on the first tick. A mod that wraps the tooltip at game start
-- after LootBox and draws some tooltips itself without calling what it wraps
-- would otherwise hide the card, so LootBox wraps again outside it. Only the
-- outermost LootBox layer draws, after everything inside it.
local function hookTooltip()
    if not ISToolTipInv or ISToolTipInv.render == View.wrapper then return end
    local neat = not View.neatHooked and NeatInventory and NeatInventory.enabled and NeatInventory.Tooltip
    if neat and type(neat.extraLines) == "function" then
        View.neatHooked = true
        local extra = neat.extraLines
        function neat.extraLines(tip, ...)
            local result = extra(tip, ...)
            -- Not while other mods' lines are read, or LootBox's would be read back as theirs.
            if TooltipLines.active() then return result end
            tip.lootBoxDrawn = true
            for _, line in ipairs(tip.contextMenu == nil and View.lines(tip.item, ownerOf(tip)) or {}) do result[#result + 1] = line end
            return result
        end
    end
    -- Another mod may draw some tooltips itself, without NeatUI's lines.
    local inner = ISToolTipInv.render
    local function render(self, ...)
        -- A tooltip drawn inside a read of another's is drawn as it is, and read for nothing.
        if self.lootBoxRendering or TooltipLines.active() then return inner(self, ...) end
        -- In place of the tooltip: the card and LootBox's lines go where it would have
        -- been, and nothing else draws it.
        -- If the card fails to draw, the tooltip draws after all.
        local owner, linesDrawn = ownerOf(self), false
        -- What other mods add to the tooltip goes on the card that stands in for it.
        self.lootBoxLines = nil
        if Log.guard("ItemCard.mayReplace", ItemCard.mayReplace, self) == true then
            self.lootBoxLines = Log.guard("TooltipLines.read", TooltipLines.read, self, inner, owner, ...)
        end
        if Log.guard("ItemCard.replaces", ItemCard.replaces, self, owner) == true then
            View.standIn(self)
            Log.guard("StorageView.tooltip", drawBelow, self)
            if Log.guard("ItemCard.tooltip", ItemCard.show, self, owner) == true then return end
            linesDrawn = true
        end
        self.lootBoxUp, self.lootBoxLines = nil, nil
        self.lootBoxRendering, self.lootBoxDrawn = true, nil
        -- Another mod may draw its own box beside the tooltip, which the tooltip's
        -- size does not count. Every box drawn while it renders is noted, then
        -- set against the tooltip's final size, so LootBox's lines and card go
        -- past such boxes rather than over them.
        local own = rawget(self, "drawRect")
        local boxes = {}
        self.drawRect = function(tip, x, y, w, h, ...)
            if type(x) == "number" and type(y) == "number" and type(w) == "number" and type(h) == "number" then
                boxes[#boxes + 1] = { x, y, w, h }
            end
            return (own or ISToolTipInv.drawRect or ISUIElement.drawRect)(tip, x, y, w, h, ...)
        end
        local ok, failure = pcall(inner, self, ...)
        self.drawRect = own
        View.measure(self, boxes)
        self.lootBoxRendering = nil
        if not ok then error(failure, 0) end
        if not self.lootBoxDrawn and not linesDrawn then Log.guard("StorageView.tooltip", drawBelow, self) end
        Log.guard("ItemCard.tooltip", ItemCard.show, self, ownerOf(self))
    end
    View.wrapper = render
    ISToolTipInv.render = render
end

-- Show me ------------------------------------------------------------------

local function unmark(playerIndex)
    local shown = View.shown[playerIndex]
    if not shown then return end
    View.shown[playerIndex] = nil
    if shown.marker then getWorldMarkers():removePlayerHomingPoint(shown.player, shown.marker) end
    if shown.object then shown.object:setOutlineHighlight(playerIndex, false) end
end

-- storage comes from world:storages(). Returns what to tell the player.
function View.show(playerIndex, storage)
    unmark(playerIndex)
    local player = getSpecificPlayer(playerIndex)
    if storage.carried then return true, "You are carrying " .. storage.name end
    local point = storage.point
    if not player or not point then return nil, "Where " .. storage.name .. " is now is not known" end
    local c = K.colors.accent
    local shown = { player = player, point = point, since = getTimestampMs(),
        marker = getWorldMarkers():addPlayerHomingPoint(player, point.x, point.y, c.r, c.g, c.b, 1) }
    local parent = storage.container and storage.container:getParent()
    if parent and not instanceof(parent, "IsoPlayer") and parent.setOutlineHighlight then
        shown.object = parent
        parent:setOutlineHighlight(playerIndex, true)
        parent:setOutlineHighlightCol(playerIndex, c.r, c.g, c.b, 1)
    end
    View.shown[playerIndex] = shown
    local floors = point.z - player:getCurrentSquare():getZ()
    return true, View.where(storage) .. (floors > 0 and ", upstairs" or floors < 0 and ", downstairs" or "")
end

function View.tick()
    for playerIndex, shown in pairs(View.shown) do
        local square = getSpecificPlayer(playerIndex) == shown.player and shown.player:getCurrentSquare()
        local near = square and square:getZ() == shown.point.z
            and math.abs(square:getX() - shown.point.x) <= 1 and math.abs(square:getY() - shown.point.y) <= 1
        local now = getTimestampMs()
        -- Once there, the outline alone still tells it from its neighbours for a moment.
        if square and near and shown.marker then
            getWorldMarkers():removePlayerHomingPoint(shown.player, shown.marker)
            shown.marker, shown.till = nil, now + NEAR_MS
        end
        if not square or now >= (shown.till or shown.since + SHOW_MS) or now < shown.since then
            unmark(playerIndex)
            return
        end
    end
end

function View.closeAll()
    View.shown, known = {}, {}
    ItemCard.forget()
end

function View.install()
    Events.OnRefreshInventoryWindowContainers.Add(function(page, phase) Log.guard("StorageView.containers", View.refreshContainers, page, phase) end)
    local function settle()
        Events.OnTick.Remove(settle)
        hookTooltip()
    end
    Events.OnGameStart.Add(function()
        hookTooltip()
        if Events.OnTick then Events.OnTick.Add(settle) end
    end)
    ItemCard.install()
end

View.hookTooltip = hookTooltip
return View
