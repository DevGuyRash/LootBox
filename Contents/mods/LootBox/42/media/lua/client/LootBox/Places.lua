-- What "this room", "this floor" and "this building" mean where the player
-- stands. The game's building records do not always say: two shops can share
-- one record, and a basement is usually a record of its own. A place is
-- instead what can be walked through from where the player is: rooms joined by
-- doors, openings and stairs, read from the game's own room metadata, walls,
-- doors and stairs. Where the world is not loaded, rooms of one record count as
-- joined, as the game groups them.
--
-- Places.around(player) -> {room, floor, building, where} or nil and why.
--   where: "inside", "outside" (in a yard or porch of the building) or "above" (on its roof).
--   Each place is {rooms = {RoomDef}, buildings = {[BuildingDef] = true}, floors = {z, ...}, name, area, count}.
local Log = require "LootBox/Log"
local call = require "LootBox/Safe"
local Sort = require "LootBox/Sort"

local Places = {}
local MAX_BUILDINGS, MAX_ROOMS, CACHE_MS, PROVISIONAL_MS, LOOK_DOWN, CLOSE = 24, 4000, 10000, 1500, 32, 40

-- Work done in the background gives way once its share of a frame is used up.
local deadline
local function pause()
    if deadline and getTimestampMs() >= deadline then coroutine.yield() end
end

local function integer(value) return type(value) == "number" and value == math.floor(value) end

-- The game's own name for a kind of room, the one it gives the keys to such places.
local names = {}
function Places.typeName(raw)
    if type(raw) ~= "string" or raw == "" then return nil end
    if names[raw] == nil then
        local text = getTextOrNull and getTextOrNull("IGUI_" .. raw .. "Key")
        -- A secret place's keys say only "?": that is no name.
        names[raw] = type(text) == "string" and text:find("%a") and text or false
    end
    return names[raw] or nil
end

local function rectsOf(def)
    local result, list = {}, def:getRects()
    for index = 0, list:size() - 1 do
        local rect = list:get(index)
        local x, y, w, h = rect:getX(), rect:getY(), rect:getW(), rect:getH()
        if integer(x) and integer(y) and integer(w) and integer(h) and w > 0 and h > 0 then
            result[#result + 1] = {x = x, y = y, x2 = x + w, y2 = y + h}
        end
    end
    return result
end

-- The building records that share this one's ground or stand on it, as a basement does.
local function stacked(grid, first)
    local found, order, cursor = {[first] = true}, {first}, 1
    local near = ArrayList and ArrayList.new()
    while near and order[cursor] and #order < MAX_BUILDINGS do
        local def = order[cursor]
        cursor = cursor + 1
        near:clear()
        call(grid, "getBuildingsIntersecting", call(def, "getX") - 1, call(def, "getY") - 1, (call(def, "getW") or 0) + 2,
            (call(def, "getH") or 0) + 2, near)
        for index = 0, near:size() - 1 do
            local other = near:get(index)
            if other and not found[other] and #order < MAX_BUILDINGS then found[other] = true; order[#order + 1] = other end
        end
    end
    return order
end

local function bounds(room)
    local x, y, x2, y2
    for _, rect in ipairs(room.rects) do
        x, y = math.min(x or rect.x, rect.x), math.min(y or rect.y, rect.y)
        x2, y2 = math.max(x2 or rect.x2, rect.x2), math.max(y2 or rect.y2, rect.y2)
    end
    return x, y, x2, y2
end

local function collect(defs)
    local rooms = {}
    for _, def in ipairs(defs) do
        pause()
        local list = def:getRooms()
        for index = 0, list:size() - 1 do
            local native = list:get(index)
            local z = native and native:getZ()
            if integer(z) and #rooms < MAX_ROOMS then
                local name = native:getName()
                rooms[#rooms + 1] = {def = native, building = def, z = z, name = type(name) == "string" and name or "",
                    rects = rectsOf(native), area = native:getArea() or 0, index = #rooms + 1}
                local room = rooms[#rooms]
                room.x, room.y, room.x2, room.y2 = bounds(room)
            end
        end
    end
    return rooms
end

-- Union-find over room indexes.
local function sets(count)
    local parent = {}
    for index = 1, count do parent[index] = index end
    local function find(a)
        while parent[a] ~= a do parent[a] = parent[parent[a]]; a = parent[a] end
        return a
    end
    return find, function(a, b) a, b = find(a), find(b); if a ~= b then parent[b] = a end end
end

local function overlaps(p, q) return p.x < q.x2 and q.x < p.x2 and p.y < q.y2 and q.y < p.y2 end

-- What lies between two rooms on one floor, along their shared edges: the shared length, whether
-- one can walk through (door or opening) and whether it is open (no wall at all), and whether some
-- of it is out of sight. It stops looking as soon as the answer cannot change: at an opening, or at
-- a door when an opening would not matter.
local function between(cell, a, b, wantOpen, measureOnly)
    local length, walked, open, unknown, z = 0, false, false, false, a.z
    local function look(x1, y1, x2, y2)
        if measureOnly or open or walked and not wantOpen then return end
        local from, to = cell:getGridSquare(x1, y1, z), cell:getGridSquare(x2, y2, z)
        if not from or not to then unknown = true
        elseif from:isDoorTo(to) then walked = true
        elseif not (from:isWallTo(to) or from:isWindowTo(to)) then walked, open = true, true end
    end
    for _, p in ipairs(a.rects) do
        for _, q in ipairs(b.rects) do
            if overlaps(p, q) then length, walked, open = length + 1, true, true end
            if p.x2 == q.x or q.x2 == p.x then
                local left, right = p.x2 == q.x and p.x2 - 1 or p.x, p.x2 == q.x and q.x or p.x - 1
                for y = math.max(p.y, q.y), math.min(p.y2, q.y2) - 1 do length = length + 1; look(left, y, right, y) end
            end
            if p.y2 == q.y or q.y2 == p.y then
                local top, bottom = p.y2 == q.y and p.y2 - 1 or p.y, p.y2 == q.y and q.y or p.y - 1
                for x = math.max(p.x, q.x), math.min(p.x2, q.x2) - 1 do length = length + 1; look(x, top, x, bottom) end
            end
        end
    end
    return length, walked, open, unknown
end

local function sharesGround(a, b)
    for _, p in ipairs(a.rects) do for _, q in ipairs(b.rects) do if overlaps(p, q) then return true end end end
    return false
end

local function contains(room, x, y)
    for _, rect in ipairs(room.rects) do
        if x >= rect.x and x < rect.x2 and y >= rect.y and y < rect.y2 then return true end
    end
    return false
end

-- Stairs in a loaded room lead to the room beside their top on the floor above. Rooms are
-- matched by the rectangles already read: the game's own lookup can answer for the wrong
-- basement level. Returns the rooms reached, and whether some of the room could not be seen.
local function stairsUp(cell, room, partners, above)
    local reached, unknown = {}, false
    for _, rect in ipairs(room.rects) do
        -- Stairs arrive under a room of the floor above, so only that ground needs looking at.
        local x1, y1, x2, y2 = rect.x2, rect.y2, rect.x - 1, rect.y - 1
        for _, other in ipairs(partners) do
            for _, top in ipairs(other.rects) do
                x1, y1 = math.min(x1, math.max(rect.x, top.x - 1)), math.min(y1, math.max(rect.y, top.y - 1))
                x2, y2 = math.max(x2, math.min(rect.x2 - 1, top.x2)), math.max(y2, math.min(rect.y2 - 1, top.y2))
            end
        end
        -- A flight of stairs is three tiles in a row, so one tile in three finds every flight.
        for x = x1, x2 do for y = y1 + (3 - (x + y1) % 3) % 3, y2, 3 do
            local square = cell:getGridSquare(x, y, room.z)
            if not square then unknown = true
            elseif square:HasStairs() then
                for _, other in ipairs(above) do
                    if not reached[other] and other.x and other.x <= x + 2 and other.x2 >= x - 2 and other.y <= y + 2 and other.y2 >= y - 2 then
                        for dx = -2, 2 do for dy = -2, 2 do
                            if not reached[other] and contains(other, x + dx, y + dy) then reached[other] = true end
                        end end
                    end
                end
            end
        end end
    end
    return reached, unknown
end

-- The rooms one can walk between, as groups, before small sealed-off pieces join their surroundings.
-- Rooms of one floor by 16-tile cells, so a room meets only the rooms near it.
local CELL = 16
local function index(list)
    local cells = {}
    for _, room in ipairs(list) do
        if room.x then
            for cx = math.floor((room.x - 1) / CELL), math.floor(room.x2 / CELL) do
                for cy = math.floor((room.y - 1) / CELL), math.floor(room.y2 / CELL) do
                    local key = cx * 100000 + cy
                    cells[key] = cells[key] or {}
                    table.insert(cells[key], room)
                end
            end
        end
    end
    return function(room, visit)
        local seen = {}
        for cx = math.floor((room.x - 1) / CELL), math.floor(room.x2 / CELL) do
            for cy = math.floor((room.y - 1) / CELL), math.floor(room.y2 / CELL) do
                for _, other in ipairs(cells[cx * 100000 + cy] or {}) do
                    if not seen[other] and other.x <= room.x2 and room.x <= other.x2 and other.y <= room.y2 and room.y <= other.y2 then
                        seen[other] = true
                        visit(other)
                    end
                end
            end
        end
    end
end

-- close(room): whether a room is near enough that the world there should soon be loaded.
-- Returns, with the groups, whether something near was assumed rather than seen.
local function connect(rooms, cell, close)
    local find, join = sets(#rooms)
    local provisional = false
    local byZ, near, open, neighbours = {}, {}, {}, {}
    for _, room in ipairs(rooms) do
        byZ[room.z] = byZ[room.z] or {}
        table.insert(byZ[room.z], room)
        open[room], neighbours[room] = {}, {}
    end
    for z, list in pairs(byZ) do near[z] = index(list) end
    for _, a in ipairs(rooms) do
        pause()
        if a.x then
            near[a.z](a, function(b)
                if b.index <= a.index then return end
                -- Whether it is open matters only between rooms of one kind, which become one room;
                -- rooms already known to be joined need no more than the length of their wall.
                local same = a.name == b.name
                local length, walked, wide, unknown = between(cell, a, b, same, not same and find(a.index) == find(b.index))
                if length == 0 then return end
                neighbours[a][b], neighbours[b][a] = length, length
                -- Out of sight, one record's rooms count as joined, as the game groups them.
                if walked or unknown and a.building == b.building then join(a.index, b.index) end
                if unknown and not walked and (close(a) or close(b)) then provisional = true end
                if wide then open[a][b], open[b][a] = true, true end
            end)
        end
    end
    -- Floors are joined by stairs, or, out of sight, by sharing ground.
    for _, room in ipairs(rooms) do
        pause()
        local above = byZ[room.z + 1]
        if above and room.x then
            local partners, apart = {}, false
            near[room.z + 1](room, function(other)
                if sharesGround(room, other) then
                    partners[#partners + 1] = other
                    neighbours[room][other], neighbours[other][room] = 1, 1
                    apart = apart or find(room.index) ~= find(other.index)
                end
            end)
            -- Stairs can only tell something new about rooms not yet known to be joined.
            if apart then
                local reached, unknown = stairsUp(cell, room, partners, above)
                for other in pairs(reached) do join(room.index, other.index) end
                if unknown then
                    for _, other in ipairs(partners) do join(room.index, other.index) end
                    if close(room) then provisional = true end
                end
            end
        end
    end
    return find, join, open, neighbours, provisional
end

-- A piece without a name of its own, such as a sealed shelf, a garage reached from
-- outside or a basement, belongs with the part it touches most. A piece with one,
-- such as the second shop in one record, stays apart.
local function settle(rooms, find, join, neighbours)
    for _ = 1, 4 do
        local groups, named = {}, {}
        for _, room in ipairs(rooms) do
            local root = find(room.index)
            groups[root] = groups[root] or {}
            table.insert(groups[root], room)
            if Places.typeName(room.name) then named[root] = true end
        end
        local changed = false
        for root, members in pairs(groups) do
            if not named[root] then
                local weight = {}
                for _, room in ipairs(members) do
                    for other, length in pairs(neighbours[room]) do
                        local target = find(other.index)
                        if target ~= root then weight[target] = (weight[target] or 0) + length end
                    end
                end
                local best, most
                for target, length in pairs(weight) do
                    if not most or length > most or length == most and target < best then best, most = target, length end
                end
                if best then join(best, root); changed = true end
            end
        end
        if not changed then return end
    end
end

local function place(rooms)
    local result = {rooms = {}, buildings = {}, floors = {}, area = 0, count = #rooms}
    local floors, byType = {}, {}
    for _, room in ipairs(rooms) do
        result.rooms[#result.rooms + 1] = room.def
        result.buildings[room.building] = true
        result.area = result.area + room.area
        if not floors[room.z] then floors[room.z] = true; result.floors[#result.floors + 1] = room.z end
        local name = Places.typeName(room.name)
        if name then byType[name] = (byType[name] or 0) + room.area end
    end
    Sort(result.floors)
    -- A name only when one kind of room makes up most of what has a name; a mall is no "Office".
    local most, total = nil, 0
    for name, area in pairs(byType) do
        total = total + area
        if not most or area > most or area == most and name < result.name then result.name, most = name, area end
    end
    if most and most * 2 <= total then result.name = nil end
    return result
end

local function nearest(rooms, x, y, z)
    local best, score
    for _, room in ipairs(rooms) do
        for _, rect in ipairs(room.rects) do
            local dx = math.max(rect.x - x, 0, x - rect.x2 + 1)
            local dy = math.max(rect.y - y, 0, y - rect.y2 + 1)
            local value = dx * dx + dy * dy + math.abs(room.z - z) * 100
            if not score or value < score then best, score = room, value end
        end
    end
    return best
end

-- The room the player is in, or the building whose yard or roof they are on.
local function seed(grid, x, y, z)
    local room = call(grid, "getRoomAt", x, y, z)
    if room then return room, "inside" end
    local yard = call(grid, "getEmptyOutsideAt", x, y, z)
    if yard and call(yard, "getBuilding") then return yard, "outside" end
    for drop = 1, LOOK_DOWN do
        room = call(grid, "getRoomAt", x, y, z - drop)
        if room then return room, "above" end
    end
end

-- What the game calls the building on this tile when it names a key found there: a zone such as a
-- police station, a big building by a room in it such as a hospital, or the kind of shop. The raw
-- name and its text, or nil.
local function gameName(square)
    local namer = square and KeyNamer and KeyNamer.getName
    if not namer then return nil end
    local ok, raw = pcall(namer, square)
    local text = ok and Places.typeName(raw)
    if text then return raw, text end
end

-- A loaded tile of a room, for asking the game about it.
local function tileOf(cell, room)
    for _, rect in ipairs(room.rects) do
        for y = rect.y, rect.y2 - 1 do for x = rect.x, rect.x2 - 1 do
            local square = cell:getGridSquare(x, y, room.z)
            if square and square:getRoom() then return square end
        end end
    end
end

local function build(player)
    -- Everything below reads the game directly; one guard around it is far cheaper than one per tile.
    local square = call(player, "getCurrentSquare")
    local grid = getWorld and call(getWorld(), "getMetaGrid")
    if not square or not grid then return nil, "You are not in the world" end
    local x, y, z = square:getX(), square:getY(), square:getZ()
    local start, where = seed(grid, x, y, z)
    local building = start and call(start, "getBuilding")
    if not building then return nil, "Not in or by a building" end
    local rooms = collect(stacked(grid, building))
    local byDef = {}
    for _, room in ipairs(rooms) do byDef[room.def] = room end
    local mine = where == "inside" and byDef[start] or nil
    if not mine then
        local own = {}
        for _, room in ipairs(rooms) do if room.building == building then own[#own + 1] = room end end
        mine = nearest(own, x, y, where == "above" and z - 1 or z)
    end
    if not mine then return nil, "This building has no rooms" end
    local cell = getCell()
    local function close(room)
        return room.x and room.x - CLOSE <= x and x <= room.x2 + CLOSE and room.y - CLOSE <= y and y <= room.y2 + CLOSE
    end
    local find, join, open, neighbours, provisional = connect(rooms, cell, close)
    settle(rooms, find, join, neighbours)
    local root, inside, floor = find(mine.index), {}, {}
    for _, room in ipairs(rooms) do
        if find(room.index) == root then
            inside[#inside + 1] = room
            if room.z == mine.z then floor[#floor + 1] = room end
        end
    end
    -- One room as the player sees it: the same kind of room with nothing between.
    local here, queue, cursor = {[mine] = true}, {mine}, 1
    while queue[cursor] do
        for other in pairs(open[queue[cursor]]) do
            if not here[other] and other.name == mine.name and other.z == mine.z then here[other] = true; queue[#queue + 1] = other end
        end
        cursor = cursor + 1
    end
    local result = {where = where, building = place(inside), floor = place(floor), room = place(queue), z = mine.z,
        provisional = provisional}
    -- The room is named for its own kind. The building takes the name the game gives its keys, where
    -- that name is about this place and not about another shop sharing the game's record.
    result.room.name = Places.typeName(mine.name)
    local raw, text = gameName(where == "inside" and square or tileOf(cell, mine))
    -- A basement's own record has no name of its own; the house above it does. The largest record asked first.
    if not text then
        local area, first = {}, {}
        for _, room in ipairs(inside) do
            if room.building ~= mine.building then
                area[room.building] = (area[room.building] or 0) + room.area
                if not first[room.building] or room.area > first[room.building].area then first[room.building] = room end
            end
        end
        local order = {}
        for record in pairs(area) do order[#order + 1] = record end
        table.sort(order, function(p, q) return area[p] > area[q] end)
        for _, record in ipairs(order) do
            raw, text = gameName(tileOf(cell, first[record]))
            if text then break end
        end
    end
    if text then
        local ours, theirs = false, false
        for _, room in ipairs(rooms) do
            if room.name == raw then
                if find(room.index) == root then ours = true else theirs = true end
            end
        end
        if ours or not theirs then result.building.name = text end
    end
    return result
end

local function guarded(player)
    local ok, value, why = pcall(build, player)
    if ok then return value, why end
    Log.fault(nil, "Places.around", value)
    return nil, "This place could not be read"
end

local cache, warming = {}, {}

-- Where the player is, as the key an answer is kept under: the room, or the tile outside.
local function keyOf(player)
    local square = call(player, "getCurrentSquare")
    local x, y, z = call(square, "getX"), call(square, "getY"), call(square, "getZ")
    if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then return nil end
    local grid = getWorld and call(getWorld(), "getMetaGrid")
    local room = grid and call(grid, "getRoomAt", x, y, z)
    return room and "room:" .. tostring(call(room, "getID")) or x .. ":" .. y .. ":" .. z
end

-- An answer that assumed what lies near the player is read again once the world there has loaded.
local function fresh(player, key, stamp)
    local known = cache[player]
    local life = known and known.value and known.value.provisional and PROVISIONAL_MS or CACHE_MS
    return known and known.key == key and stamp >= known.stamp and stamp - known.stamp < life and known or nil
end

-- Runs the background reading until it is done, or for a share of this frame. Returns whether it is done.
local function step(player, budget)
    local job = warming[player]
    if not job then return true end
    deadline = budget and getTimestampMs() + budget or nil
    local ok, value, why = coroutine.resume(job.thread, player)
    deadline = nil
    if ok and coroutine.status(job.thread) ~= "dead" then return false end
    warming[player] = nil
    if not ok then
        Log.fault(nil, "Places.around", value)
        value, why = nil, "This place could not be read"
    end
    cache[player] = {key = job.key, stamp = getTimestampMs(), value = value, why = why}
    return true
end

-- Walking about one room changes nothing, so the answer is kept per room for a while.
function Places.around(player)
    local key = keyOf(player)
    if not key then return nil, "You are not in the world" end
    local job = warming[player]
    if job and job.key == key then step(player) end
    local known = fresh(player, key, getTimestampMs())
    if known then return known.value, known.why end
    warming[player] = nil
    local value, why = guarded(player)
    cache[player] = {key = key, stamp = getTimestampMs(), value = value, why = why}
    return value, why
end

-- Called every tick: a new room is read in the background, a few milliseconds a frame,
-- so that a menu opened there has its answer ready.
function Places.warm(player, budget)
    local key = keyOf(player)
    if not key then return end
    local job = warming[player]
    if job and job.key ~= key then warming[player], job = nil, nil end
    if not job then
        if fresh(player, key, getTimestampMs()) then return end
        warming[player] = {key = key, thread = coroutine.create(build)}
    end
    step(player, budget or 4)
end

function Places.forget() cache, warming = {}, {} end


-- The rows "Around here" offers, smallest first, each only when it covers more than the one before:
-- {scope, title, tip, place}. Out in the yard or up on the roof there is no room or floor of one's own.
function Places.rows(here)
    local rows, last = {}, 0
    local function add(scope, title, value)
        if not value or value.count <= last then return end
        last = value.count
        rows[#rows + 1] = {scope = scope, title = value.name and title .. " (" .. value.name .. ")" or title, tip = Places.size(value), place = value}
    end
    if here.where == "inside" then
        add("room", "This room", here.room)
        if #here.building.floors > 1 then
            add("floor", "This floor", here.floor)
            -- Which floor it is says more than the kind of room on it.
            if rows[#rows] and rows[#rows].scope == "floor" then
                rows[#rows].title = "This floor (" .. Places.floorName(here.z) .. ")"
            end
        end
    end
    add("building", here.where == "outside" and "The building here" or here.where == "above" and "The building below" or "This building", here.building)
    return rows
end

-- "Basement 2", "Ground floor", "Floor 3".
function Places.floorName(z)
    if z < 0 then return z == -1 and "Basement" or "Basement " .. -z end
    return z == 0 and "Ground floor" or "Floor " .. (z + 1)
end

-- "5 floors and 2 basements, 212 rooms"
function Places.size(value)
    local up, down = 0, 0
    for _, z in ipairs(value.floors) do if z < 0 then down = down + 1 else up = up + 1 end end
    local parts = {}
    if up > 0 then parts[#parts + 1] = up == 1 and "1 floor" or up .. " floors" end
    if down > 0 then parts[#parts + 1] = down == 1 and "a basement" or down .. " basements" end
    return table.concat(parts, " and ") .. ", " .. (value.count == 1 and "1 room" or value.count .. " rooms")
end

return Places
