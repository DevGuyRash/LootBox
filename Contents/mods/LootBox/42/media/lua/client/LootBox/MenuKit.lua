-- Small tools for working on the game's own context menus after they are
-- built: taking rows out, reaching submenus, and reading what a row acts on.
-- ObjectMenu borrows a world object's menu with them, ItemMenu an item's.
local MenuKit = { PARAMS = 10, DEPTH = 8 }

-- Whether a player's right-click menu is really open. The game leaves an empty
-- menu visible, moved off screen, for example after a player who is not an
-- admin right-clicks the Floor button, and nothing is open then.
function MenuKit.open(playerIndex)
    local menu = getPlayerContextMenu and getPlayerContextMenu(playerIndex)
    return menu ~= nil and menu.isAnyVisible ~= nil and menu:isAnyVisible() == true and not (menu.isEmpty and menu:isEmpty())
end

function MenuKit.remove(menu, index)
    local option = menu.options[index]
    table.remove(menu.options, index)
    if menu.optionPool then table.insert(menu.optionPool, option) end
    menu.numOptions = menu.numOptions - 1
    for i = index, #menu.options do menu.options[i].id = i end
end

function MenuKit.resize(menu)
    if menu.calcHeight then menu:calcHeight() end
    if menu.calcWidth then menu:setWidth(menu:calcWidth()) end
end

function MenuKit.submenu(menu, option)
    return option.subOption and menu:getSubMenu(option.subOption) or nil
end

-- What a row passes to its handler: its target, then param1 to param10.
function MenuKit.args(option)
    local values = { option.target }
    for index = 1, MenuKit.PARAMS do values[index + 1] = option["param" .. index] end
    return values
end

-- Every row of a menu and of its submenus, last first so a visit may remove
-- the row it is given: visit(menu, index, option, depth).
function MenuKit.walk(menu, visit, depth)
    depth = depth or 1
    for index = #menu.options, 1, -1 do
        local option = menu.options[index]
        local child = depth < MenuKit.DEPTH and MenuKit.submenu(menu, option) or nil
        if child then MenuKit.walk(child, visit, depth + 1) end
        visit(menu, index, option, depth)
    end
end

return MenuKit
