-- The game's own item menu for items that stand in for others until something
-- makes the real ones (a spotted find is a copy until it is picked up). Every
-- row the game and other mods add is kept; choosing one first makes the real
-- items, then does what the row does, with the real items in place of the
-- stand-ins. Nothing is chosen per kind of item or per row. A row that names
-- something that must never be acted on (the stand-ins' own list) is removed.
local Log = require "LootBox/Log"
local MenuKit = require "LootBox/MenuKit"

local ItemMenu = { DEPTH = 3, REPLAY_MS = 30000 }

local function pack(...) return { n = select("#", ...), ... } end

-- Plain tables and the game's lists are looked into; objects with methods of
-- their own (windows, the player) are passed on as they are.
local function plain(value) return type(value) == "table" and getmetatable(value) == nil end
local function list(value)
    return value ~= nil and type(value) ~= "table" and type(value) ~= "string" and type(value) ~= "number"
        and type(value) ~= "boolean" and type(value) ~= "function" and instanceof and instanceof(value, "ArrayList") == true
end

-- Calls visit(value) on a value and on what it holds, a few levels deep. A
-- stand-in is not looked into: what it holds is not what the row acts on.
local function each(value, visit, depth, seen, leaf)
    if value == nil then return end
    visit(value)
    if depth >= ItemMenu.DEPTH or leaf(value) then return end
    if plain(value) then
        if seen[value] then return end
        seen[value] = true
        for _, inner in pairs(value) do each(inner, visit, depth + 1, seen, leaf) end
    elseif list(value) then
        for index = 0, value:size() - 1 do each(value:get(index), visit, depth + 1, seen, leaf) end
    end
end

local function mentions(value, test, leaf)
    local found = false
    each(value, function(inner) if not found and test(inner) then found = true end end, 0, {}, leaf)
    return found
end

-- The same value with every stand-in replaced by its real item, copying only
-- the tables and lists that hold one; nil when a stand-in has no real item.
local function substitute(value, isStandIn, real, depth, done)
    if isStandIn(value) then return real[value] end
    if depth >= ItemMenu.DEPTH then return value end
    if (plain(value) or list(value)) and not mentions(value, isStandIn, isStandIn) then return value end
    if plain(value) then
        if done[value] then return done[value] end
        local result = {}
        done[value] = result
        for key, inner in pairs(value) do
            local replaced = substitute(inner, isStandIn, real, depth + 1, done)
            if replaced == nil and inner ~= nil then return nil end
            result[key] = replaced
        end
        return result
    elseif list(value) then
        local result = ArrayList.new()
        for index = 0, value:size() - 1 do
            local inner = value:get(index)
            local replaced = substitute(inner, isStandIn, real, depth + 1, done)
            if replaced == nil and inner ~= nil then return nil end
            result:add(replaced)
        end
        return result
    end
    return value
end

-- The stand-ins a row's arguments hold, each once.
function ItemMenu.standIns(args, isStandIn)
    local result, seen = {}, {}
    for index = 1, args.n or #args do
        each(args[index], function(value)
            if isStandIn(value) and not seen[value] then seen[value] = true; result[#result + 1] = value end
        end, 0, {}, isStandIn)
    end
    return result
end

-- The row's arguments with the real items in place; nil when one is missing.
function ItemMenu.substitute(args, isStandIn, real)
    local result, done = { n = args.n }, {}
    for index = 1, args.n do
        local value = args[index]
        local replaced = substitute(value, isStandIn, real, 0, done)
        if replaced == nil and value ~= nil then return nil end
        result[index] = replaced
    end
    return result
end

-- The row reached by the same names from the top of a menu.
local function find(menu, path, depth)
    depth = depth or 1
    for _, option in ipairs(menu.options) do
        if option.name == path[depth] then
            if depth == #path then return option end
            local child = MenuKit.submenu(menu, option)
            if child then
                local found = find(child, path, depth + 1)
                if found then return found end
            end
        end
    end
end

-- opts:
--   build()            the game's menu for the stand-ins, or nil
--   selection          the stand-ins the menu was opened on
--   rebuild(real)      the game's menu for the real items, for rows that keep
--                      what they act on to themselves; it is not shown
--   isStandIn(value)
--   forbidden(value)   true for what no row may name
--   realize(standIns, done)  makes the real items, then done(real) with
--                      real[standIn] = item, or done(nil) when it did not
--   interaction        the log interaction, if any
function ItemMenu.borrow(opts)
    local context = opts.build()
    if not context then return nil end
    local touched, removed, wrapped = {}, 0, 0
    -- The names leading to each row, for finding the same row again.
    local paths = {}
    local function name(menu, prefix, depth)
        for _, option in ipairs(menu.options) do
            local path = {}
            for i = 1, #prefix do path[i] = prefix[i] end
            path[#path + 1] = option.name
            paths[option] = path
            local child = depth < MenuKit.DEPTH and MenuKit.submenu(menu, option) or nil
            if child then name(child, path, depth + 1) end
        end
    end
    name(context, {}, 1)
    MenuKit.walk(context, function(menu, index, option)
        local values = MenuKit.args(option)
        for i = 1, MenuKit.PARAMS + 1 do
            if mentions(values[i], opts.forbidden, opts.isStandIn) then
                MenuKit.remove(menu, index)
                touched[menu], removed = true, removed + 1
                return
            end
        end
        local handler = option.onSelect
        if type(handler) ~= "function" then return end
        wrapped = wrapped + 1
        local path = paths[option]
        -- The game reuses row tables when it builds a menu again, so the name is kept now.
        local label = tostring(option.name)
        local function failed(why)
            Log.trace(opts.interaction, "ITEM-MENU", "row", label, "result", why)
            if opts.say then opts.say(label .. ": " .. why) end
        end
        option.onSelect = function(...)
            local args = pack(...)
            local standIns = ItemMenu.standIns(args, opts.isStandIn)
            if #standIns == 0 then
                -- What the row acts on is its own business: pick up what the
                -- menu was opened on, then choose the same row on the real items.
                if not opts.rebuild or not opts.selection or #opts.selection == 0 then return handler(...) end
                local started
                local function replay(real)
                    started = started or getTimestampMs()
                    if opts.idle and not opts.idle() then
                        if getTimestampMs() - started > ItemMenu.REPLAY_MS then return failed("not done, another menu stayed open") end
                        if opts.later then opts.later(function() replay(real) end) end
                        return
                    end
                    local again = opts.rebuild(real)
                    if not again then return failed("not offered now") end
                    local same = path and find(again, path)
                    if again.hideAndChildren then again:hideAndChildren() end
                    if not same or type(same.onSelect) ~= "function" or same.notAvailable or same.isDisabled then
                        return failed("not offered now")
                    end
                    Log.guard("ItemMenu.row", same.onSelect, same.target, same.param1, same.param2, same.param3, same.param4,
                        same.param5, same.param6, same.param7, same.param8, same.param9, same.param10)
                end
                return opts.realize(opts.selection, function(real)
                    if real then replay(real) else failed("not done, the find was not picked up") end
                end)
            end
            -- Which items were stand-ins is fixed at the click: one may stop
            -- being known as such before the last real item arrives.
            local chosen = {}
            for _, item in ipairs(standIns) do chosen[item] = true end
            local function wasStandIn(value) return chosen[value] == true end
            opts.realize(standIns, function(real)
                if not real then return failed("not done, the find was not picked up") end
                local replaced = ItemMenu.substitute(args, wasStandIn, real)
                if not replaced then return failed("not done, an item did not arrive") end
                Log.guard("ItemMenu.row", handler, unpack(replaced, 1, replaced.n))
            end)
        end
    end)
    for menu in pairs(touched) do MenuKit.resize(menu) end
    Log.trace(opts.interaction, "ITEM-MENU", "rows", wrapped, "removed", removed)
    return context
end

return ItemMenu
