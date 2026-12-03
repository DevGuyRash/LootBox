-- The game's own windows and right-clicks: which Escape the game spends, the
-- search box that swallows Escape, the Cancel Action that follows it, and a
-- right-click whose release lands on another tile. The game's UI is doubles
-- shaped after what the lab game showed.
if package then package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path end
next = nil -- Kahlua has none

local f
Keyboard = {KEY_ESCAPE = 1}
function getTimestampMs() return f.now end
function isKeyDown(key) return f.down[key] == true end
function isKeyPressed(key) return f.pressed[key] == true end
KeybindId = {CANCEL_ACTION = "CANCEL_ACTION", MAIN_MENU = "MAIN_MENU"}
local function bound(id) return id == KeybindId.CANCEL_ACTION and f.cancelKey or id == KeybindId.MAIN_MENU and f.menuKey or 0 end
function getCore() return {isKey = function(_, id, key) return bound(id) == key end, getKey = function(_, id) return bound(id) end} end
function getCell() return {getDrag = function(_, index) return f.drag[index] end} end
function getSpecificPlayer() return {isPlayerMoving = function() return f.moving == true end} end
UIManager = {getUI = function()
    return {size = function() return #f.ui end, get = function(_, index) return f.ui[index + 1] end}
end}
local App = {preferences = {}}
function App.preference(key) return App.preferences[key] end
function App.spendEscape(index) f.spent[#f.spent + 1] = index end
function App.escapeRecentlySpent(index) return f.recent[index] == true end
function App.holdKey(index, key) f.held[index] = f.held[index] or {}; f.held[index][key] = true end
function App.heldKeys(index) return f.held[index] or {} end
package.loaded["LootBox/App"] = App
package.loaded["LootBox/Log"] = {guard = function(_, run, ...) return run(...) end}
local events = {}
local function event(name)
    events[name] = {}
    return {Add = function(handler) table.insert(events[name], handler) end}
end
Events = {OnGameStart = event("OnGameStart"), OnObjectRightMouseButtonDown = event("OnObjectRightMouseButtonDown"),
    OnObjectRightMouseButtonUp = event("OnObjectRightMouseButtonUp")}
local function fire(name, ...) for _, handler in ipairs(events[name]) do handler(...) end end

local GameWindows = require "LootBox/GameWindows"

-- A UI element as the game lists it: visible, wanting keys, and maybe consuming Escape.
local function element(visible, wantsKeys, consumesEscape)
    local window = {isKeyConsumed = function(_, key) return consumesEscape and key == Keyboard.KEY_ESCAPE end}
    return {isVisible = function() return visible end, isWantKeyEvents = function() return wantsKeys end,
        getTable = function() return window end}
end
local function window(kind)
    local w = {kind = kind, visible = true, playerNum = 0}
    function w:isVisible() return self.visible end
    function w:isKeyConsumed(key) return key == Keyboard.KEY_ESCAPE end
    function w:onKeyRelease(key) if key == Keyboard.KEY_ESCAPE then self.visible = false; self.closedBy = "escape" end end
    function w:close() self.visible = false; self.closedBy = "close" end
    return w
end
local function box(parent)
    local b = {parent = parent, focused = true}
    function b:unfocus() self.focused = false end
    return b
end

local function fixture()
    f = {now = 100000, down = {}, pressed = {}, cancelKey = Keyboard.KEY_ESCAPE, menuKey = Keyboard.KEY_ESCAPE, drag = {}, ui = {}, spent = {}, recent = {}, held = {}, moving = false}
    App.preferences = {}
    ISEntityUI = {players = {[0] = {windows = {}}}}
    return f
end

local passed = 0
local function test(name, run)
    fixture()
    run()
    passed = passed + 1
    print("PASS " .. name)
end

test("Escape is the game's when a visible window that wants keys consumes it", function()
    assert(GameWindows.takesEscape(0) == false, "Nothing open")
    f.ui = {element(true, false, true), element(false, true, true), element(true, true, false)}
    assert(GameWindows.takesEscape(0) == false, "Hidden, keyless or non-consuming elements do not take Escape")
    f.ui[#f.ui + 1] = element(true, true, true)
    assert(GameWindows.takesEscape(0) == true, "A crafting, building or station window takes it")
end)

test("a placement cursor takes Escape before any window", function()
    f.drag[0] = {}
    assert(GameWindows.takesEscape(0) == true)
    assert(GameWindows.takesEscape(1) == false, "Another player's cursor is theirs")
end)

test("Escape in a crafting window's search box closes that window the way Escape would", function()
    local crafting = window("HandcraftWindow")
    ISEntityUI.players[0].windows.HandcraftWindow = {instance = crafting}
    local panel = {parent = {parent = crafting}}
    local search = box(panel)
    assert(GameWindows.leave(search, Keyboard.KEY_ESCAPE) == true)
    assert(not search.focused and not crafting.visible and crafting.closedBy == "escape")
    assert(#f.spent == 1 and f.spent[1] == 0, "The press counts as spent closing something")
end)

test("a window that does not take Escape itself is closed directly", function()
    local station = window("ForgeWindow")
    station.isKeyConsumed = function() return false end
    ISEntityUI.players[0].windows.ES_Forge = {instance = station}
    assert(GameWindows.leave(box(station), Keyboard.KEY_ESCAPE) == true and station.closedBy == "close")
end)

test("other keys, other windows, hidden windows and the option turned off leave the box alone", function()
    local crafting = window("HandcraftWindow")
    ISEntityUI.players[0].windows.HandcraftWindow = {instance = crafting}
    local search = box(crafting)
    assert(GameWindows.leave(search, 15) == false and search.focused and crafting.visible, "Tab")
    local elsewhere = box({parent = window("SomeModWindow")})
    assert(GameWindows.leave(elsewhere, Keyboard.KEY_ESCAPE) == false and elsewhere.focused, "Not a game crafting window")
    App.preferences.escapeLeavesGameWindows = false
    assert(GameWindows.leave(search, Keyboard.KEY_ESCAPE) == false and search.focused and crafting.visible, "Option off")
    App.preferences.escapeLeavesGameWindows = nil
    crafting.visible = false
    assert(GameWindows.leave(search, Keyboard.KEY_ESCAPE) == false and search.focused, "Already closed")
    assert(#f.spent == 0)
end)

test("Cancel Action is kept back only for an Escape right after one that closed something", function()
    f.down[Keyboard.KEY_ESCAPE], f.pressed[Keyboard.KEY_ESCAPE] = true, true
    assert(GameWindows.keepsAction(0, nil) == false, "A lone Escape cancels as the game intends")
    f.recent[0] = true
    assert(GameWindows.keepsAction(0, nil) == true, "Mashing Escape after closing a window")
    assert(GameWindows.keepsAction(0, true) == false, "A right-click menu's own cancel")
    f.pressed[Keyboard.KEY_ESCAPE] = false
    assert(GameWindows.keepsAction(0, nil) == false, "Escape still held while another Cancel Action key is pressed")
    f.pressed[Keyboard.KEY_ESCAPE], f.cancelKey = true, 45
    assert(GameWindows.keepsAction(0, nil) == false, "Cancel Action bound to another key")
end)

test("a walk keeps going while Escape is spent closing something, and stops otherwise", function()
    local keyboard = {getJoypadBind = function() return -1 end, getPlayerNum = function() return 0 end}
    f.down[Keyboard.KEY_ESCAPE] = true
    assert(GameWindows.holdsCancel(keyboard) == false, "Escape with nothing open stops the walk")
    f.ui = {element(true, true, true)}
    assert(GameWindows.holdsCancel(keyboard) == true, "The press that closes a crafting window")
    f.ui = {}; f.recent[0] = true
    assert(GameWindows.holdsCancel(keyboard) == true, "A press right after it")
    f.recent[0], f.held[0] = false, {[Keyboard.KEY_ESCAPE] = true}
    assert(GameWindows.holdsCancel(keyboard) == true, "The closing press still held after the grace")
    f.cancelKey = 45
    assert(GameWindows.holdsCancel(keyboard) == false, "A held Escape that is not the Cancel Action key keeps nothing back")
    f.cancelKey = Keyboard.KEY_ESCAPE
    f.held[0] = nil; f.recent[0] = true
    f.down[Keyboard.KEY_ESCAPE] = false
    assert(GameWindows.holdsCancel(keyboard) == false, "Another Cancel Action key")
    f.down[Keyboard.KEY_ESCAPE], f.cancelKey = true, 45
    assert(GameWindows.holdsCancel(keyboard) == false, "Escape is not the Cancel Action key")
    f.cancelKey = Keyboard.KEY_ESCAPE
    local pad = {getJoypadBind = function() return 0 end, getPlayerNum = function() return 1 end}
    f.recent[1] = true
    assert(GameWindows.holdsCancel(pad) == false, "A controller player's B button is theirs")
end)

local clicks
local function press(object, moving)
    f.moving = moving
    clicks.rdownObject = object
    clicks.isDoubleClick = false
    clicks.lastRClickTime = f.now
    GameWindows.rightPressed()
end
local function freshClicks()
    clicks = {opened = {}}
    function clicks.doRClick(object, x, y) clicks.opened[#clicks.opened + 1] = {object = object, x = x, y = y} end
    ISObjectClickHandler = clicks
end

test("a right-click released on the next tile while walking opens the menu there", function()
    freshClicks()
    local fence, grass = {name = "fence"}, {name = "grass"}
    press(fence, true)
    f.now = f.now + 200
    assert(GameWindows.rightReleased(grass, 900, 250) == true)
    assert(#clicks.opened == 1 and clicks.opened[1].object == fence and clicks.opened[1].x == 900, "The menu is for what was pressed")
    assert(clicks.rdownObject == nil, "The click is used up")
end)

test("the game's own answer, a drag while standing, a long hold, a double click and the option stay as they were", function()
    freshClicks()
    local fence, grass = {}, {}
    press(fence, true); clicks.rdownObject = nil
    assert(GameWindows.rightReleased(grass, 1, 1) == false, "The game already opened it")
    press(fence, false); f.now = f.now + 200
    assert(GameWindows.rightReleased(grass, 1, 1) == false, "Standing still: dragging off cancels, as in the game")
    press(fence, true); f.now = f.now + 500
    assert(GameWindows.rightReleased(grass, 1, 1) == false, "Held half a second")
    press(fence, true); clicks.isDoubleClick = true
    assert(GameWindows.rightReleased(grass, 1, 1) == false, "Double click")
    press(fence, true); App.preferences.rightClickWhileMoving = false
    assert(GameWindows.rightReleased(grass, 1, 1) == false, "Option off")
    App.preferences.rightClickWhileMoving = nil
    press(fence, true)
    assert(GameWindows.rightReleased(fence, 1, 1) == false, "Same object is the game's to answer")
    assert(#clicks.opened == 0)
end)

test("starting to move between press and release counts as moving", function()
    freshClicks()
    press({}, false)
    f.moving = true
    assert(GameWindows.rightReleased({}, 1, 1) == true and #clicks.opened == 1)
end)

test("installed after the game's files: the search box, Cancel Action and right-clicks chain to what was there", function()
    local seen = {}
    ISTextEntryBox = {onOtherKey = function(_, key) seen[#seen + 1] = key end}
    local cancelled = {}
    CancelAction = function(playerNum, again) cancelled[#cancelled + 1] = {playerNum, again} end
    freshClicks()
    IsoPlayer = {class = "IsoPlayer"}
    local cancelDown = true
    __classmetatables = {IsoPlayer = {__index = {pressedCancelAction = function() return cancelDown end}}}
    GameWindows.install()
    assert(App.gameEscape(0) == false)
    fire("OnGameStart")
    local crafting = window("HandcraftWindow")
    ISEntityUI.players[0].windows.HandcraftWindow = {instance = crafting}
    ISTextEntryBox.onOtherKey(box(crafting), Keyboard.KEY_ESCAPE)
    assert(not crafting.visible and #seen == 0, "Escape closed the window and went no further")
    ISTextEntryBox.onOtherKey(box({}), 28)
    assert(#seen == 1 and seen[1] == 28, "Other keys and boxes reach the handler that was there")
    f.down[Keyboard.KEY_ESCAPE], f.pressed[Keyboard.KEY_ESCAPE], f.recent[0] = true, true, true
    CancelAction(0)
    assert(#cancelled == 0, "Kept back right after a closing Escape")
    CancelAction(0, true)
    assert(#cancelled == 1 and cancelled[1][2] == true, "The right-click path still cancels")
    f.recent[0] = false
    CancelAction(0)
    assert(#cancelled == 2, "A lone Escape cancels")
    local walker = {getJoypadBind = function() return -1 end, getPlayerNum = function() return 0 end}
    local pressedCancel = __classmetatables.IsoPlayer.__index.pressedCancelAction
    f.recent[0] = true
    assert(pressedCancel(walker) == false, "Walks ignore the Escape spent closing a window")
    f.recent[0] = false
    assert(pressedCancel(walker) == true, "A lone Escape stops a walk")
    cancelDown = false
    assert(pressedCancel(walker) == false)
    local fence, grass = {}, {}
    f.moving = true
    clicks.rdownObject, clicks.lastRClickTime, clicks.isDoubleClick = fence, f.now, false
    fire("OnObjectRightMouseButtonDown", fence, 5, 5)
    fire("OnObjectRightMouseButtonUp", grass, 6, 6)
    assert(#clicks.opened == 1 and clicks.opened[1].object == fence)
    fire("OnGameStart")
    ISTextEntryBox.onOtherKey(box({}), 28)
    assert(#seen == 2, "A second game start does not wrap again")
end)

-- The game's right-click menus, shaped after ISContextMenu: one menu per player
-- from get, submenus from getNew, closeAll hiding a menu, its submenus and its
-- parents, and an empty menu still visible. Keys go the way GameKeyboard.update
-- sends them, calling only the handlers an element has. A press: unless eaten, to each visible element that wants keys,
-- topmost first (onKeyPress, then isKeyConsumed); unless consumed or eaten by then,
-- OnKeyStartPressed, where Cancel Action starts. A release: if eaten, nowhere;
-- otherwise to those elements (onKeyRelease, then isKeyConsumed), and unless
-- consumed, OnKeyPressed, where ToggleEscapeMenu opens the pause menu.
local menus
local function menuFixture(joypads)
    menus = {ui = {}, paused = 0, started = {}, released = {}, eaten = {}}
    JoypadState = {players = joypads or {}}
    GameKeyboard = {eatKeyPress = function(code) menus.eaten[code] = true end}
    local Menu = {}
    Menu.__index = Menu
    -- As the game's: once a menu has its Java object, want-key-events lives there and the Lua field is cleared.
    local function new(player)
        local java = {want = false}
        function java:isWantKeyEvents() return self.want end
        local m = setmetatable({player = player, visible = false, rows = 0, children = {}, javaObject = java}, Menu)
        menus.ui[#menus.ui + 1] = m
        return m
    end
    function Menu:isVisible() return self.visible end
    function Menu:isEmpty() return self.rows == 0 end
    function Menu:setWantKeyEvents(want) self.wantKeyEvents = nil; self.javaObject.want = want end
    function Menu:closeAll()
        local function hide(m) m.visible = false; for _, child in ipairs(m.children) do hide(child) end end
        hide(self)
        local parent = self.parent
        while parent do parent.visible = false; parent = parent.parent end
    end
    local roots = {}
    ISContextMenu = Menu
    function ISContextMenu.get(player)
        local root = roots[player] or new(player)
        roots[player], root.visible, root.children, root.rows = root, true, {}, 0
        return root
    end
    function ISContextMenu:getNew(parent)
        local sub = new(parent.player)
        sub.parent, sub.visible, sub.rows = parent, true, 0
        parent.children[#parent.children + 1] = sub
        return sub
    end
    -- As the game's: the pause menu key drops a placement cursor first, else opens the pause menu.
    ToggleEscapeMenu = function(code)
        if not (code == f.menuKey or f.menuKey == 0 and code == Keyboard.KEY_ESCAPE) then return end
        if f.drag[0] ~= nil then f.drag[0] = nil; menus.dropped = (menus.dropped or 0) + 1
        else menus.paused = menus.paused + 1 end
    end
end
-- A game window under the menu that closes on the Escape release, as crafting windows do.
local function windowBelow()
    local w = {visible = true, wantKeyEvents = true}
    function w:isVisible() return self.visible end
    function w:onKeyPress() end
    function w:isKeyConsumed(code) return code == Keyboard.KEY_ESCAPE end
    function w:onKeyRelease(code) if code == Keyboard.KEY_ESCAPE then self.visible = false end end
    table.insert(menus.ui, 1, w)
    return w
end
local function asks(element)
    if element.javaObject then return element.javaObject:isWantKeyEvents() end
    return element.wantKeyEvents == true
end
local function deliver(code, release)
    local listening = {}
    for index = #menus.ui, 1, -1 do
        local element = menus.ui[index]
        if element:isVisible() and asks(element) then listening[#listening + 1] = element end
    end
    for _, element in ipairs(listening) do
        local handler = release and element.onKeyRelease or not release and element.onKeyPress
        if handler then handler(element, code) end
        if element.isKeyConsumed and element:isKeyConsumed(code) then return true end
    end
    return false
end
local function down(code)
    f.pressed[code] = true
    if not menus.eaten[code] and not deliver(code, false) and not menus.eaten[code] then
        menus.started[#menus.started + 1] = code
    end
    f.pressed[code] = false
end
local function up(code)
    if menus.eaten[code] then menus.eaten[code] = nil; return end
    if deliver(code, true) then return end
    menus.released[#menus.released + 1] = code
    ToggleEscapeMenu(code)
end
local function key(code) down(code); up(code) end
local function show(player, rows)
    local menu = ISContextMenu.get(player)
    menu.rows = rows or 2
    return menu
end
local function installMenus()
    GameWindows.menusHooked = nil
    fire("OnGameStart")
end

test("Escape closes an open right-click menu and its submenus and nothing else", function()
    menuFixture()
    installMenus()
    local below = windowBelow()
    local root = show(0)
    local sub = root:getNew(root); sub.rows = 3
    assert(asks(root) and asks(sub), "The player's menu and its submenus ask for keys")
    key(Keyboard.KEY_ESCAPE)
    assert(not root.visible and not sub.visible, "Both closed")
    assert(menus.paused == 0 and #menus.released == 0, "The release reached neither the pause menu nor any key handler")
    assert(#menus.started == 0, "Nor did the press reach Cancel Action")
    assert(below.visible, "The window under the menu stays open")
    assert(#f.spent == 1 and f.spent[1] == 0, "The press counts as spent, so a job keeps going")
    key(Keyboard.KEY_ESCAPE)
    assert(not below.visible and menus.paused == 0, "The next Escape closes the window under it, as before")
    key(Keyboard.KEY_ESCAPE)
    assert(menus.paused == 1, "With nothing open, Escape opens the pause menu as before")
    show(0)
    key(Keyboard.KEY_ESCAPE)
    assert(menus.paused == 1 and #f.spent == 2, "A menu shown again takes Escape again")
end)

test("an empty menu the game leaves showing off screen leaves Escape to the game", function()
    menuFixture()
    installMenus()
    local empty = show(0, 0)
    key(Keyboard.KEY_ESCAPE)
    assert(empty.visible and menus.paused == 1 and #f.spent == 0, "Right-clicking the Floor button shows nothing, so Escape pauses")
    assert(GameWindows.takesEscape(0) == false)
end)

test("the pause menu key as bound closes the menu; Escape counts as spent only when it is Escape", function()
    menuFixture()
    installMenus()
    f.menuKey = 25
    local root = show(0)
    key(Keyboard.KEY_ESCAPE)
    assert(root.visible and menus.paused == 0 and menus.started[1] == Keyboard.KEY_ESCAPE, "Escape is not the pause key here and passes through")
    key(25)
    assert(not root.visible and menus.paused == 0 and #f.spent == 0, "The rebound pause key closes the menu")
    f.menuKey = 0
    show(0)
    key(Keyboard.KEY_ESCAPE)
    assert(menus.paused == 0 and #f.spent == 1, "With the pause key unbound the game uses Escape, and so does the menu")
end)

test("a placement cursor keeps the game's Escape even with a menu open beside it", function()
    menuFixture()
    installMenus()
    local root = show(0)
    f.drag[0] = {}
    key(Keyboard.KEY_ESCAPE)
    assert(root.visible and menus.dropped == 1 and f.drag[0] == nil and menus.paused == 0 and #f.spent == 0,
        "The Escape goes on to the game, which drops the cursor and leaves the menu")
    key(Keyboard.KEY_ESCAPE)
    assert(not root.visible and menus.paused == 0, "With the cursor gone the next Escape closes the menu")
end)

test("a rebound key shared by the pause menu and Cancel Action closes the menu and keeps a walk going while held", function()
    menuFixture()
    installMenus()
    f.menuKey, f.cancelKey = 66, 66
    local root = show(0)
    key(66)
    assert(not root.visible and menus.paused == 0 and #f.spent == 0, "The menu closes; only Escape counts as a spent Escape")
    assert(f.held[0] and f.held[0][66], "The key it took is held for the player")
    local keyboard = {getJoypadBind = function() return -1 end, getPlayerNum = function() return 0 end}
    assert(GameWindows.holdsCancel(keyboard) == true, "Walking does not see that held key as Cancel Action")
    App.holdKey(0, Keyboard.KEY_ESCAPE)
    assert(GameWindows.holdsCancel(keyboard) == true, "An Escape spent closing a search box meanwhile does not replace it")
end)

test("an Escape held before the menu opened is released to the game", function()
    menuFixture()
    installMenus()
    down(Keyboard.KEY_ESCAPE)
    local root = show(0)
    up(Keyboard.KEY_ESCAPE)
    assert(root.visible and menus.paused == 1 and #f.spent == 0, "The menu never saw the press, so the release opens the pause menu as before")
end)

test("with the option off menus are left as the game made them", function()
    menuFixture()
    installMenus()
    App.preferences.escapeClosesMenus = false
    local root = show(0)
    assert(asks(root) == false, "A menu shown with the option off does not ask for keys")
    key(Keyboard.KEY_ESCAPE)
    assert(root.visible and menus.paused == 1 and #f.spent == 0)
    App.preferences.escapeClosesMenus = nil
    assert(asks(show(0)) == true, "Turned on, the same menu asks again")
    App.preferences.escapeClosesMenus = false
    assert(asks(show(0)) == false, "Turned off during play, the menu the game made once stops asking")
    local other = show(0)
    other:setWantKeyEvents(true)
    assert(asks(show(0)) == true, "A menu another mod made ask for keys keeps asking")
end)

test("a menu another mod already made ask for keys is not LootBox's to turn off", function()
    menuFixture()
    local get = ISContextMenu.get
    ISContextMenu.get = function(...) local menu = get(...); menu:setWantKeyEvents(true); return menu end
    installMenus()
    assert(asks(show(0)) == true)
    App.preferences.escapeClosesMenus = false
    assert(asks(show(0)) == true, "The other mod's key events stay on with LootBox's option off")
    App.preferences.escapeClosesMenus = nil
end)

test("other keys, the option off and a controller player's menu leave keys to the game", function()
    menuFixture({[2] = {}})
    installMenus()
    local root = show(0)
    key(17)
    assert(root.visible and menus.started[1] == 17 and menus.released[1] == 17, "Another key reaches the game and the menu stays")
    App.preferences.escapeClosesMenus = false
    key(Keyboard.KEY_ESCAPE)
    assert(root.visible and menus.paused == 1, "Option off: the pause menu opens over the menu, as in the base game")
    App.preferences.escapeClosesMenus = nil
    root.visible = false
    local pad = show(1)
    key(Keyboard.KEY_ESCAPE)
    assert(pad.visible and menus.paused == 2, "A controller player's menu is closed with B, not the keyboard's Escape")
    assert(#f.spent == 0)
end)

test("menu handlers that were there before still get what LootBox does not take", function()
    menuFixture()
    local seen = {}
    function ISContextMenu:onKeyPress(code) seen[#seen + 1] = code end
    function ISContextMenu:isKeyConsumed(code) return code == 30 end
    installMenus()
    local root = show(0)
    key(30)
    assert(seen[1] == 30 and #menus.started == 0, "A key another mod's handler consumes stays with it")
    key(Keyboard.KEY_ESCAPE)
    assert(not root.visible and menus.paused == 0 and #seen == 1, "Escape is LootBox's and goes no further")
    local wrapped = ISContextMenu.get
    fire("OnGameStart")
    assert(ISContextMenu.get == wrapped, "A second game start does not wrap the menu again")
end)

print(passed .. " GameWindows integration cases passed (game UI, cursor and click doubles)")
