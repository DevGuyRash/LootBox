-- The game's own windows and the world under the cursor. An Escape the game
-- spends closing something never stops a job; Escape leaves a crafting, building
-- or station window even from its search box; the pause menu key closes a
-- right-click menu rather than opening the pause menu over it; and a right-click opens its menu
-- while the view follows a moving player.
local App = require "LootBox/App"
local Log = require "LootBox/Log"

local GameWindows = {}

-- The game hands a key to the topmost visible element that wants keys and
-- consumes it. A placement cursor takes Escape before any window does.
function GameWindows.takesEscape(playerIndex)
    local cell = getCell and getCell()
    if cell and cell:getDrag(playerIndex) ~= nil then return true end
    local ui = UIManager and UIManager.getUI and UIManager.getUI()
    if not ui then return false end
    for index = ui:size() - 1, 0, -1 do
        local element = ui:get(index)
        if element:isVisible() and element:isWantKeyEvents() then
            local window = element:getTable()
            if window and window.isKeyConsumed and window:isKeyConsumed(Keyboard.KEY_ESCAPE) then return true end
        end
    end
    return false
end

-- Crafting, building and station windows are the ones the game opens through ISEntityUI.
function GameWindows.windowOf(element)
    local open = {}
    for _, player in pairs(ISEntityUI and ISEntityUI.players or {}) do
        for _, slot in pairs(player.windows or {}) do
            if slot.instance then open[slot.instance] = true end
        end
    end
    local node, depth = element, 0
    while node and depth < 64 do
        if open[node] then return node end
        node, depth = node.parent, depth + 1
    end
end

-- A focused text box swallows every key, Escape included, and the game only
-- offers it to the box. Leave the box and close its window the way Escape would.
function GameWindows.leave(box, key)
    if key ~= Keyboard.KEY_ESCAPE or App.preference("escapeLeavesGameWindows") == false then return false end
    local window = GameWindows.windowOf(box)
    if not window or not window:isVisible() then return false end
    App.spendEscape(window.playerNum or 0)
    box:unfocus()
    if window.isKeyConsumed and window.onKeyRelease and window:isKeyConsumed(Keyboard.KEY_ESCAPE) then
        window:onKeyRelease(Keyboard.KEY_ESCAPE)
    else
        window:close()
    end
    return true
end

-- The game closes a right-click menu with the controller's B button, but the menu
-- never asks for keys, so the pause menu key goes on to the pause menu, which opens
-- over it. An open menu with rows takes that key the way the game's windows take
-- theirs: on the press it closes itself, its submenus and its parents as B does,
-- and eats the key so its release never reaches the pause menu. An Escape counts
-- as spent so a job keeps going. An empty menu, which the game leaves showing off
-- screen, is left alone. The game offers keys only to visible menus, and asks
-- whether the press was consumed after onKeyPress has closed the menu; only a
-- press made this frame counts, so a release of a press the menu never saw goes on.
local function pauseKey(key)
    local core = getCore()
    return core:isKey(KeybindId.MAIN_MENU, key) or core:getKey(KeybindId.MAIN_MENU) == 0 and key == Keyboard.KEY_ESCAPE
end
function GameWindows.menuConsumes(menu, key)
    if App.preference("escapeClosesMenus") == false or menu:isEmpty() or not pauseKey(key) or not isKeyPressed(key) then return false end
    local player, cell = menu.player or 0, getCell and getCell()
    -- The game's Escape first drops a placement cursor; a menu open beside one leaves it that.
    if cell and cell:getDrag(player) ~= nil then return false end
    return not (JoypadState and JoypadState.players and JoypadState.players[player + 1])
end
function GameWindows.menuKeyPress(menu, key)
    if not GameWindows.menuConsumes(menu, key) then return false end
    if key == Keyboard.KEY_ESCAPE then App.spendEscape(menu.player or 0) else App.holdKey(menu.player or 0, key) end
    menu:closeAll()
    if GameKeyboard and GameKeyboard.eatKeyPress then GameKeyboard.eatKeyPress(key) end
    return true
end
-- Every menu the game shows comes from these two: the player's menu and its
-- submenus. Only a menu LootBox made ask for keys is set back when the option is
-- off; the player's menu is made once, so turning it off takes effect here too,
-- and a menu another mod made ask for keys keeps asking.
-- Once a menu has its Java object the game keeps want-key-events there and
-- clears the Lua field, so ask the Java object.
local function asksForKeys(menu)
    local java = menu.javaObject
    if java and java.isWantKeyEvents then return java:isWantKeyEvents() == true end
    return menu.wantKeyEvents == true
end
function GameWindows.wantsKeys(menu)
    if not menu then return menu end
    if App.preference("escapeClosesMenus") ~= false then
        if not asksForKeys(menu) then
            menu.lootBoxKeys = true
            menu:setWantKeyEvents(true)
        end
    elseif menu.lootBoxKeys then
        menu.lootBoxKeys = nil
        menu:setWantKeyEvents(false)
    end
    return menu
end

-- Escape is also the game's Cancel Action key. The press that closes a window
-- never reaches it, but the presses right after it would stop whatever the player
-- is doing. The key path calls CancelAction(playerNum) alone; a right-click menu
-- passes a second argument and is left alone. Only a press of Escape this very
-- frame, while Escape is the Cancel Action key, counts: another Cancel Action key
-- pressed while Escape is held still cancels.
function GameWindows.keepsAction(playerNum, addPreviousToRetrigger)
    return addPreviousToRetrigger == nil and isKeyPressed(Keyboard.KEY_ESCAPE)
        and getCore():isKey(KeybindId.CANCEL_ACTION, Keyboard.KEY_ESCAPE)
        and App.escapeRecentlySpent(playerNum or 0)
end

-- Walking and pathing actions ask the player itself whether Cancel Action is
-- down, which reads the raw key, so even the press that closes a window would
-- stop a walk to a station and the craft queued after it. While Escape is the
-- Cancel Action key and is being spent closing something, or is still held after
-- it, the answer is no.
function GameWindows.holdsCancel(player)
    if player and player.getJoypadBind and player:getJoypadBind() ~= -1 then return false end
    local index = player and player.getPlayerNum and player:getPlayerNum() or 0
    -- A key that closed something, also bound to Cancel Action, still held.
    for key in pairs(App.heldKeys(index)) do
        if getCore():isKey(KeybindId.CANCEL_ACTION, key) then return true end
    end
    if not isKeyDown(Keyboard.KEY_ESCAPE) or not getCore():isKey(KeybindId.CANCEL_ACTION, Keyboard.KEY_ESCAPE) then return false end
    return App.escapeRecentlySpent(index) or GameWindows.takesEscape(index)
end

-- The game opens a world menu only when press and release land on the same
-- object. While the player moves the view scrolls under a still cursor, so the
-- release often lands on the next tile and the click is lost. Runs after the
-- game's own handler, only for a click that handler left unanswered, and opens
-- the menu for what was under the cursor when the button went down.
local pressedWhileMoving = false
local function moving()
    local player = getSpecificPlayer and getSpecificPlayer(0)
    return player ~= nil and player:isPlayerMoving()
end
function GameWindows.rightPressed()
    pressedWhileMoving = moving()
end
function GameWindows.rightReleased(object, x, y)
    local clicks = ISObjectClickHandler
    if not clicks or object == nil or App.preference("rightClickWhileMoving") == false then return false end
    local pressed = clicks.rdownObject
    if pressed == nil or pressed == object or clicks.isDoubleClick then return false end
    if getTimestampMs() - (clicks.lastRClickTime or 0) >= 500 then return false end
    if not (pressedWhileMoving or moving()) then return false end
    clicks.rdownObject = nil
    clicks.doRClick(pressed, x, y)
    return true
end

function GameWindows.install()
    if GameWindows.installed then return end
    GameWindows.installed = true
    App.gameEscape = function(playerIndex) return Log.guard("GameWindows.escape", GameWindows.takesEscape, playerIndex) == true end
    -- After every file has loaded, so these follow the game's own handlers.
    Events.OnGameStart.Add(function()
        if ISTextEntryBox and not GameWindows.textHooked then
            GameWindows.textHooked = true
            local before = ISTextEntryBox.onOtherKey
            ISTextEntryBox.onOtherKey = function(box, key)
                if Log.guard("GameWindows.leave", GameWindows.leave, box, key) then return end
                if before then return before(box, key) end
            end
        end
        if CancelAction and not GameWindows.cancelHooked then
            GameWindows.cancelHooked = true
            local cancel = CancelAction
            CancelAction = function(playerNum, addPreviousToRetrigger, ...)
                if Log.guard("GameWindows.keepsAction", GameWindows.keepsAction, playerNum, addPreviousToRetrigger) then return end
                return cancel(playerNum, addPreviousToRetrigger, ...)
            end
        end
        local players = __classmetatables and IsoPlayer and __classmetatables[IsoPlayer.class]
        local methods = players and players.__index
        if methods and methods.pressedCancelAction and not GameWindows.walkHooked then
            GameWindows.walkHooked = true
            local pressed = methods.pressedCancelAction
            methods.pressedCancelAction = function(player, ...)
                local result = pressed(player, ...)
                if result and Log.guard("GameWindows.holdsCancel", GameWindows.holdsCancel, player) then return false end
                return result
            end
        end
        if ISContextMenu and not GameWindows.menusHooked then
            GameWindows.menusHooked = true
            local get, getNew = ISContextMenu.get, ISContextMenu.getNew
            ISContextMenu.get = function(...)
                local menu = get(...)
                Log.guard("GameWindows.wantsKeys", GameWindows.wantsKeys, menu)
                return menu
            end
            ISContextMenu.getNew = function(...)
                local menu = getNew(...)
                Log.guard("GameWindows.wantsKeys", GameWindows.wantsKeys, menu)
                return menu
            end
            local press, consumed = ISContextMenu.onKeyPress, ISContextMenu.isKeyConsumed
            ISContextMenu.onKeyPress = function(menu, key, ...)
                if Log.guard("GameWindows.menuKeyPress", GameWindows.menuKeyPress, menu, key) then return end
                if press then return press(menu, key, ...) end
            end
            ISContextMenu.isKeyConsumed = function(menu, key, ...)
                if Log.guard("GameWindows.menuConsumes", GameWindows.menuConsumes, menu, key) then return true end
                if consumed then return consumed(menu, key, ...) end
                return false
            end
        end
        if not GameWindows.clicksHooked then
            GameWindows.clicksHooked = true
            Events.OnObjectRightMouseButtonDown.Add(function() Log.guard("GameWindows.rightPressed", GameWindows.rightPressed) end)
            Events.OnObjectRightMouseButtonUp.Add(function(object, x, y) Log.guard("GameWindows.rightReleased", GameWindows.rightReleased, object, x, y) end)
        end
    end)
end

return GameWindows
