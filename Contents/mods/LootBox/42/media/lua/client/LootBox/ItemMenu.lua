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

-- Stop at the first visit that returns true: a test only needs to know that something matches,
-- while a visit that returns nothing, as a collector does, sees every value down to ItemMenu.DEPTH. A stand-in is not looked into: what it holds is
-- not what the row acts on.
local function each(value, visit, depth, seen, leaf)
    if value == nil then return end
    if visit(value) then return true end
    if depth >= ItemMenu.DEPTH or leaf(value) then return end
    if plain(value) then
        if seen[value] then return end
        seen[value] = true
        for _, inner in pairs(value) do
            if each(inner, visit, depth + 1, seen, leaf) then return true end
        end
    elseif list(value) then
        for index = 0, value:size() - 1 do
            if each(value:get(index), visit, depth + 1, seen, leaf) then return true end
        end
    end
end

local function mentions(value, test, leaf)
    return value ~= nil and each(value, test, 0, {}, leaf)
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
--   isStandIn(value)
--   forbidden(value)   true for what no row may name
--   trial(run)         runs a row on the stand-ins and reports what it did:
--                      { picked = stand-ins it moved out (each becomes the
--                      making of its real item), held = stand-ins named by
--                      actions that were held back, followUp = true when
--                      something was to happen after a move, replay =
--                      stand-ins a row that keeps its item to itself acted on }
--   realize(standIns, done)  makes the real items, then done(real) with
--                      real[standIn] = item, or done(nil) when it did not
--   rebuild(real, standIns)  the game's menu for those real items; not shown
--   idle(), later(run), say(text), interaction
--
-- A row is first run on the stand-ins. Moving one out is how the game takes
-- an item in hand, and each move already makes exactly that stand-in's real
-- item, so a row that only moves things is done then, having made only what
-- it touched. A row that also meant to act on what it moved (eat it, wear
-- it) has that held back, and is run again on the real items once they are
-- there. A row that keeps what it acts on to itself is chosen again, by its
-- path of names, on the game's menu for the real items.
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
        local function replay(real, standIns, started)
            started = started or getTimestampMs()
            if opts.idle and not opts.idle() then
                if getTimestampMs() - started > ItemMenu.REPLAY_MS then return failed("not done, another menu stayed open") end
                if opts.later then opts.later(function() replay(real, standIns, started) end) end
                return
            end
            local again = opts.rebuild and opts.rebuild(real, standIns)
            if not again then return failed("not offered now") end
            local same = path and find(again, path)
            if again.hideAndChildren then again:hideAndChildren() end
            if not same or type(same.onSelect) ~= "function" or same.notAvailable or same.isDisabled then
                return failed("not offered now")
            end
            Log.guard("ItemMenu.row", same.onSelect, same.target, same.param1, same.param2, same.param3, same.param4,
                same.param5, same.param6, same.param7, same.param8, same.param9, same.param10)
        end
        local onCopies = option.lootBoxOnCopies == true
        option.onSelect = function(...)
            local args = pack(...)
            local did = opts.trial(function() return handler(unpack(args, 1, args.n)) end)
            local function release() if did.release then did.release() end end
            if did.failed then return failed("not done, it went wrong on a find; anything already on its way is still picked up") end
            -- A row made to work on stand-ins as they are.
            if onCopies then release(); return end
            local given = ItemMenu.standIns(args, opts.isStandIn)
            -- Picks up those stand-ins, then chooses the same row on the game's
            -- menu for the real items: for rows that keep what they act on to
            -- themselves, or that opened a window or a cursor on a stand-in.
            local function replayOn(standIns)
                if #standIns == 0 then return failed("not offered now") end
                opts.realize(standIns, function(real)
                    if real then replay(real, standIns) else failed("not done, the find was not picked up") end
                end)
            end
            -- A window or cursor opened on a stand-in is closed, and the row is
            -- run again on the real items (its menu may look different then).
            if did.opened then
                if did.undoView then did.undoView() end
                if #given == 0 then
                    local touched = {}
                    for _, list in ipairs({ did.picked, did.held, did.replay }) do for _, item in ipairs(list) do touched[#touched + 1] = item end end
                    return replayOn(#touched > 0 and touched or opts.selection or {})
                end
                did.held, did.picked, did.followUp = given, {}, true
            end
            -- LootBox's own rows about one item say what to do with the real one.
            if #did.replay > 0 and did.calls then
                local direct = true
                for _, item in ipairs(did.replay) do if not did.calls[item] then direct = false end end
                if direct then
                    return opts.realize(did.replay, function(real)
                        if not real then return failed("not done, the find was not picked up") end
                        for _, item in ipairs(did.replay) do
                            for _, run in ipairs(did.calls[item]) do Log.guard("ItemMenu.row", run, real[item]) end
                        end
                    end)
                end
            end
            if #did.replay > 0 then return replayOn(did.replay) end
            if #did.held == 0 and not did.followUp then release(); return end
            -- Which items were stand-ins is fixed now: one may stop being
            -- known as such before the last real item arrives. Only those the
            -- row touched are made real; the rest it leaves alone again.
            local chosen, needed, reachable = {}, {}, {}
            for _, item in ipairs(given) do reachable[item] = true end
            local whole = true
            for _, list in ipairs({ did.picked, did.held }) do
                for _, item in ipairs(list) do
                    if not chosen[item] then
                        chosen[item] = true
                        needed[#needed + 1] = item
                        if not reachable[item] then whole = false end
                    end
                end
            end
            if #needed == 0 then return failed("not done, it acts on nothing it can pick up") end
            -- A stand-in the row keeps to itself cannot be swapped in its arguments.
            if not whole then return replayOn(needed) end
            local function wasStandIn(value) return chosen[value] == true end
            opts.realize(needed, function(real)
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
