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
KeybindId = {CANCEL_ACTION = "CANCEL_ACTION"}
function getCore() return {isKey = function(_, id, key) return id == KeybindId.CANCEL_ACTION and key == f.cancelKey end} end
function getCell() return {getDrag = function(_, index) return f.drag[index] end} end
function getSpecificPlayer() return {isPlayerMoving = function() return f.moving == true end} end
UIManager = {getUI = function()
    return {size = function() return #f.ui end, get = function(_, index) return f.ui[index + 1] end}
end}
local App = {preferences = {}}
function App.preference(key) return App.preferences[key] end
function App.spendEscape(index) f.spent[#f.spent + 1] = index end
function App.escapeRecentlySpent(index) return f.recent[index] == true end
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
    f = {now = 100000, down = {}, pressed = {}, cancelKey = Keyboard.KEY_ESCAPE, drag = {}, ui = {}, spent = {}, recent = {}, moving = false}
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

print(passed .. " GameWindows integration cases passed (game UI, cursor and click doubles)")
