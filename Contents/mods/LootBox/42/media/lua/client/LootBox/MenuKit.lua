-- Small tools for working on the game's own context menus after they are
-- built: taking rows out, reaching submenus, and reading what a row acts on.
-- ObjectMenu borrows a world object's menu with them, ItemMenu an item's.
local MenuKit = { PARAMS = 10, DEPTH = 8 }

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
    return { option.target, option.param1, option.param2, option.param3, option.param4, option.param5,
        option.param6, option.param7, option.param8, option.param9, option.param10 }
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
