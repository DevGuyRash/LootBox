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
local MAX_BUILDINGS, MAX_ROOMS, CACHE_MS, PROVISIONAL_MS, LOOK_DOWN, CLOSE = 24, 4000, 30000, 1500, 32, 40

-- Work done in the background gives way once its share of a frame is used up.
local deadline
local function pause()
    if deadline and getTimestampMs() >= deadline then coroutine.yield() end
end

local function integer(value) return type(value) == "number" and value == math.floor(value) end

-- A missing tile is out of sight only where the ground under it is too; over loaded ground it is
-- open air, or earth below a basement.
local function unseen(cell, x, y) return cell:getGridSquare(x, y, 0) == nil end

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
    local minX, minY, maxX, maxY
    for index = 0, list:size() - 1 do
        local rect = list:get(index)
        local x, y, w, h = rect:getX(), rect:getY(), rect:getW(), rect:getH()
        if integer(x) and integer(y) and integer(w) and integer(h) and w > 0 and h > 0 then
            local x2, y2 = x + w, y + h
            result[#result + 1] = {x = x, y = y, x2 = x2, y2 = y2}
            minX, minY = math.min(minX or x, x), math.min(minY or y, y)
            maxX, maxY = math.max(maxX or x2, x2), math.max(maxY or y2, y2)
        end
    end
    return result, minX, minY, maxX, maxY
end

-- The building records that share this one's ground or stand on it, as a basement does.
-- Also returns, for each record whose neighbours were all found, the list of them.
local function stacked(grid, first)
    local found, order, cursor, expanded = {[first] = true}, {first}, 1, {}
    local near = ArrayList and ArrayList.new()
    while near and order[cursor] and #order < MAX_BUILDINGS do
        local def = order[cursor]
        cursor = cursor + 1
        near:clear()
        call(grid, "getBuildingsIntersecting", call(def, "getX") - 1, call(def, "getY") - 1, (call(def, "getW") or 0) + 2,
            (call(def, "getH") or 0) + 2, near)
        local whole, touching = true, {}
        for index = 0, near:size() - 1 do
            local other = near:get(index)
            if other and other ~= def then touching[#touching + 1] = other end
            if other and not found[other] then
                if #order < MAX_BUILDINGS then found[other] = true; order[#order + 1] = other else whole = false end
            end
        end
        expanded[def] = whole and touching
    end
    return order, expanded
end

-- Also returns the records all of whose rooms were read.
local function collect(defs)
    local rooms, full = {}, {}
    for _, def in ipairs(defs) do
        pause()
        local list = def:getRooms()
        local count = list:size()
        full[def] = #rooms + count <= MAX_ROOMS
        for index = 0, count - 1 do
            if #rooms >= MAX_ROOMS then break end
            local native = list:get(index)
            local z = native and native:getZ()
            if integer(z) then
                local name = native:getName()
                local rects, x, y, x2, y2 = rectsOf(native)
                rooms[#rooms + 1] = {def = native, building = def, z = z, name = type(name) == "string" and name or "",
                    rects = rects, x = x, y = y, x2 = x2, y2 = y2, area = native:getArea() or 0, index = #rooms + 1}
            end
        end
    end
    return rooms, full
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
    local function edge(x1, y1, x2, y2, dx, dy, span)
        if span <= 0 then return end
        length = length + span
        if measureOnly or open or walked and not wantOpen then return end
        for _ = 1, span do
            local from = cell:getGridSquare(x1, y1, z)
            local to = from and cell:getGridSquare(x2, y2, z)
            if not to then unknown = unknown or z == 0 or unseen(cell, x1, y1) or unseen(cell, x2, y2)
            elseif from:isDoorTo(to) then
                walked = true
                if not wantOpen then return end
            elseif not (from:isWallTo(to) or from:isWindowTo(to)) then
                walked, open = true, true
                return
            end
            x1, y1, x2, y2 = x1 + dx, y1 + dy, x2 + dx, y2 + dy
        end
    end
    for _, p in ipairs(a.rects) do
        for _, q in ipairs(b.rects) do
            if overlaps(p, q) then length, walked, open = length + 1, true, true end
            if p.x2 == q.x or q.x2 == p.x then
                local left, right = p.x2 == q.x and p.x2 - 1 or p.x, p.x2 == q.x and q.x or p.x - 1
                local y = math.max(p.y, q.y)
                edge(left, y, right, y, 0, 1, math.min(p.y2, q.y2) - y)
            end
            if p.y2 == q.y or q.y2 == p.y then
                local top, bottom = p.y2 == q.y and p.y2 - 1 or p.y, p.y2 == q.y and q.y or p.y - 1
                local x = math.max(p.x, q.x)
                edge(x, top, x, bottom, 1, 0, math.min(p.x2, q.x2) - x)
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

-- Where a flight of stairs arrives on the floor above: the tile beyond its top. North stairs climb
-- toward lower y and west stairs toward lower x. Nil when the game does not say which way they go,
-- and nil with true when part of the flight is out of sight.
local function landing(cell, x, y, z, square)
    local dx, dy = 0, 0
    if square.HasStairsNorth and square:HasStairsNorth() then dy = -1
    elseif square.HasStairsWest and square:HasStairsWest() then dx = -1
    else return nil end
    for _ = 1, 3 do
        local step = cell:getGridSquare(x + dx, y + dy, z)
        if not step then
            if z == 0 or unseen(cell, x + dx, y + dy) then return nil, nil, true end
            break
        end
        if not (dy ~= 0 and step:HasStairsNorth() or dx ~= 0 and step:HasStairsWest()) then break end
        x, y = x + dx, y + dy
    end
    return x + dx, y + dy
end

-- Stairs in a loaded room lead to the room above that holds their landing. Rooms are matched by the
-- rectangles already read: the game's own lookup can answer for the wrong basement level. Only the
-- ground within a flight's length of a room above is looked at. Returns the rooms reached, and
-- whether some of that ground could not be seen.
local function stairsUp(cell, room, nearby)
    local reached, unknown = {}, false
    for _, rect in ipairs(room.rects) do
        local x1, y1, x2, y2 = rect.x2, rect.y2, rect.x - 1, rect.y - 1
        for _, other in ipairs(nearby) do
            for _, top in ipairs(other.rects) do
                x1, y1 = math.min(x1, math.max(rect.x, top.x - 4)), math.min(y1, math.max(rect.y, top.y - 4))
                x2, y2 = math.max(x2, math.min(rect.x2 - 1, top.x2 + 3)), math.max(y2, math.min(rect.y2 - 1, top.y2 + 3))
            end
        end
        -- A flight is three tiles in a row, so one tile in three finds every flight.
        for x = x1, x2 do
            for y = y1 + (3 - (x + y1) % 3) % 3, y2, 3 do
                pause()
                local square = cell:getGridSquare(x, y, room.z)
                if not square then unknown = unknown or room.z == 0 or unseen(cell, x, y)
                elseif square:HasStairs() then
                    local lx, ly, hidden = landing(cell, x, y, room.z, square)
                    unknown = unknown or hidden == true
                    for _, other in ipairs(nearby) do
                        if not reached[other] and not hidden then
                            if lx then reached[other] = contains(other, lx, ly) or nil
                            else
                                for dx = -1, 1 do for dy = -1, 1 do
                                    if contains(other, x + dx, y + dy) then reached[other] = true end
                                end end
                            end
                        end
                    end
                end
            end
        end
    end
    return reached, unknown
end

-- The rooms one can walk between, as groups, before small sealed-off pieces join their surroundings.
-- Rooms of one floor by 16-tile cells, so a room meets only the rooms near it.
local CELL, empty = 16, {}
local function index(list)
    local cells, seen, query = {}, {}, 0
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
    return function(room, after, visit)
        query = query + 1
        for cx = math.floor((room.x - 1) / CELL), math.floor(room.x2 / CELL) do
            for cy = math.floor((room.y - 1) / CELL), math.floor(room.y2 / CELL) do
                for _, other in ipairs(cells[cx * 100000 + cy] or empty) do
                    if other.index > after and seen[other.index] ~= query then
                        seen[other.index] = query
                        if other.x <= room.x2 and room.x <= other.x2 and other.y <= room.y2 and room.y <= other.y2 then visit(other) end
                    end
                end
            end
        end
    end
end

-- Returns, with the groups, the rooms whose joins were assumed rather than seen.
local function connect(rooms, cell)
    local find, join = sets(#rooms)
    local assumed = {}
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
            near[a.z](a, a.index, function(b)
                -- Whether it is open matters only between rooms of one kind, which become one room;
                -- rooms already known to be joined need no more than the length of their wall.
                local same = a.name == b.name
                local length, walked, wide, unknown = between(cell, a, b, same, not same and find(a.index) == find(b.index))
                if length == 0 then return end
                -- Only rooms of one record settle into each other across a floor.
                if a.building == b.building then neighbours[a][b], neighbours[b][a] = length, length end
                -- Out of sight, one record's rooms count as joined, as the game groups them.
                if walked or unknown and a.building == b.building then join(a.index, b.index) end
                if unknown and not walked then assumed[#assumed + 1], assumed[#assumed + 2] = a, b end
                if wide then open[a][b], open[b][a] = true, true end
            end)
        end
    end
    -- Floors are joined by stairs, or, out of sight, by sharing ground.
    for _, room in ipairs(rooms) do
        pause()
        if byZ[room.z + 1] and room.x then
            local nearby, partners, apart = {}, {}, false
            near[room.z + 1](room, 0, function(other)
                nearby[#nearby + 1] = other
                apart = apart or find(room.index) ~= find(other.index)
                if sharesGround(room, other) then
                    partners[#partners + 1] = other
                    if room.building == other.building then neighbours[room][other], neighbours[other][room] = 1, 1 end
                end
            end)
            -- Stairs can only tell something new about rooms not yet known to be joined.
            if apart then
                local reached, unknown = stairsUp(cell, room, nearby)
                for other in pairs(reached) do join(room.index, other.index) end
                if unknown then
                    for _, other in ipairs(partners) do join(room.index, other.index) end
                    assumed[#assumed + 1] = room
                end
            end
        end
    end
    return find, join, open, neighbours, assumed
end

-- A piece of one record without a name of its own, such as a sealed shelf or a garage reached from
-- outside, belongs with the part of that record it touches most. A piece with one, such as the
-- second shop in one record, stays apart.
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
                    pause()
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

-- Groups of one record with the same named kinds are one place even when each is reached from
-- outside, as a motel's units or a row of storage units are. A gun store and a garden store in one
-- record stay apart, even when each has an office behind it.
local function kindred(rooms, find, join)
    local kinds, root = {}, {}
    for _, room in ipairs(rooms) do
        root[room] = find(room.index)
        local name = Places.typeName(room.name)
        if name then
            kinds[root[room]] = kinds[root[room]] or {}
            kinds[root[room]][name] = true
        end
    end
    local signature = {}
    for group, names in pairs(kinds) do
        local list = {}
        for name in pairs(names) do list[#list + 1] = name end
        signature[group] = table.concat(Sort(list), "|")
    end
    local first = {}
    for _, room in ipairs(rooms) do
        local key = signature[root[room]]
        if key then
            first[room.building] = first[room.building] or {}
            local seen = first[room.building][key]
            if seen then join(seen, room.index) else first[room.building][key] = room.index end
        end
    end
end

-- The game's own list of rooms that name a whole building when a key is found in it, as their
-- place in that list: a hospital room, a motel room, a warehouse.
local big
local function bigRooms()
    if big then return big end
    local list, found = KeyNamer and KeyNamer.bigBuildingRooms, {}
    local count = list and call(list, "size") or 0
    for index = 0, count - 1 do
        local raw = call(list, "get", index)
        if type(raw) == "string" and not found[raw] then found[raw] = index + 1 end
    end
    if count > 0 then big = found end
    return found
end

-- A place's name. A kind of room names it when most of its named rooms are of that kind and there
-- are three of them or named rooms are a quarter of the place, as in a gun store or a motel; one
-- office in a police station says little. Otherwise a kind on the game's list of rooms that name
-- whole buildings does when it is a third of the named rooms, as wards make a hospital of all its
-- offices, but one stockroom does not make a mall a warehouse. Otherwise see answer().
local function place(rooms)
    local result = {rooms = {}, buildings = {}, floors = {}, area = 0, count = #rooms}
    local floors, count, area, whole = {}, {}, {}, nil
    local bigKinds = bigRooms()
    local named = 0
    for _, room in ipairs(rooms) do
        result.rooms[#result.rooms + 1] = room.def
        result.buildings[room.building] = true
        result.area = result.area + room.area
        if not floors[room.z] then floors[room.z] = true; result.floors[#result.floors + 1] = room.z end
        local name = Places.typeName(room.name)
        if name then
            named = named + 1
            count[name], area[name] = (count[name] or 0) + 1, (area[name] or 0) + room.area
            local rank = bigKinds[room.name]
            if rank then whole = whole or {}; whole[name] = rank end
        end
    end
    Sort(result.floors)
    local best
    for name, n in pairs(count) do
        if not best or n > count[best] or n == count[best] and (area[name] > area[best] or area[name] == area[best] and name < best) then
            best = name
        end
    end
    if best and count[best] * 2 > named and (count[best] >= 3 or named * 4 >= #rooms) then result.name = best
    else
        -- The earliest such kind in the game's list that is a real part of the place: a third of its named rooms.
        local rank
        for name, order in pairs(whole or {}) do
            if count[name] * 3 >= named and (not rank or order < rank) then result.name, rank = name, order end
        end
    end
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

-- The room the player is in, or the building whose yard or roof they are on. The player's own tile
-- knows its room; the map's lookup can answer for another level of a deep basement.
local function seed(grid, square, x, y, z)
    local own = call(call(square, "getRoom"), "getRoomDef")
    if own and call(own, "getZ") == z then return own, "inside" end
    local room = call(grid, "getRoomAt", x, y, z)
    if room then return room, "inside" end
    local yard = call(grid, "getEmptyOutsideAt", x, y, z)
    if yard and call(yard, "getBuilding") then return yard, "outside" end
    -- A roof stands on a building; ground over a basement does not.
    for level = z - 1, math.max(0, z - LOOK_DOWN), -1 do
        room = call(grid, "getRoomAt", x, y, level)
        if room then return room, "above" end
    end
end

-- What the game calls the building on this tile when it names a key found there, as raw name and
-- text: a zone such as a police station, a home, or the kind of shop. Nil when it says nothing.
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

-- The record under this tile and where it falls within it, or nil and why.
local function locate(square)
    local x, y, z = call(square, "getX"), call(square, "getY"), call(square, "getZ")
    local grid = getWorld and call(getWorld(), "getMetaGrid")
    if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" or not grid then return nil, "You are not in the world" end
    local start, where = seed(grid, square, x, y, z)
    local record = start and call(start, "getBuilding")
    if not record then return nil, "Not in or by a building" end
    return record, where, grid, x, y, z, start
end

-- How the rooms of the records stacked with this one connect. This is the costly part, the same
-- wherever in those records the player stands, so it is kept for all of them.
local function graphOf(grid, record)
    local defs, expanded = stacked(grid, record)
    local rooms, full = collect(defs)
    -- Kept for the records read in full, whose neighbours were all read too; the rest are only its edge.
    local byDef, records = {}, {[record] = true}
    for _, room in ipairs(rooms) do byDef[room.def] = room end
    for _, def in ipairs(defs) do
        local whole = expanded[def] and full[def]
        for _, other in ipairs(whole and expanded[def] or {}) do whole = whole and full[other] end
        if whole then records[def] = true end
    end
    local find, join, open, neighbours, guesses = connect(rooms, getCell())
    local assumed, seen = {}, {}
    for _, room in ipairs(guesses) do if not seen[room] then seen[room] = true; assumed[#assumed + 1] = room end end
    settle(rooms, find, join, neighbours)
    kindred(rooms, find, join)
    return {rooms = rooms, byDef = byDef, records = records, find = find, open = open, assumed = assumed}
end

local guessed

-- The room, floor and building of one spot, from the graph of its records.
local function answer(graph, here)
    local rooms, find = graph.rooms, graph.find
    local mine = here.where == "inside" and graph.byDef[here.start] or nil
    if not mine then
        local own = {}
        for _, room in ipairs(rooms) do if room.building == here.record then own[#own + 1] = room end end
        mine = nearest(own, here.x, here.y, here.where == "above" and here.z - 1 or here.z)
    end
    if not mine then return nil, "This building has no rooms" end
    local root, inside, floor = find(mine.index), {}, {}
    for _, room in ipairs(rooms) do
        if find(room.index) == root then
            inside[#inside + 1] = room
            if room.z == mine.z then floor[#floor + 1] = room end
        end
    end
    -- One room as the player sees it: the same kind of room with nothing between.
    local seen, queue, cursor = {[mine] = true}, {mine}, 1
    while queue[cursor] do
        for other in pairs(graph.open[queue[cursor]]) do
            if not seen[other] and other.name == mine.name and other.z == mine.z then seen[other] = true; queue[#queue + 1] = other end
        end
        cursor = cursor + 1
    end
    local result = {where = here.where, building = place(inside), floor = place(floor), room = place(queue), z = mine.z,
        provisional = guessed(graph, here.x, here.y)}
    result.room.name = Places.typeName(mine.name)
    if result.building.name then return result end
    -- Otherwise the place takes the name the game gives a key found there: a zone such as a police
    -- station or a mall, or a home. A basement's own record says nothing; the house above it does,
    -- the largest record first.
    local cell = getCell()
    local raw, text = gameName(here.where == "inside" and here.square or tileOf(cell, mine))
    if not text then
        local area, first, order = {}, {}, {}
        for _, room in ipairs(inside) do
            if room.building ~= mine.building then
                if not area[room.building] then order[#order + 1] = room.building end
                area[room.building] = (area[room.building] or 0) + room.area
                if not first[room.building] or room.area > first[room.building].area then first[room.building] = room end
            end
        end
        Sort(order, function(record) return -area[record] end)
        for _, record in ipairs(order) do
            raw, text = gameName(tileOf(cell, first[record]))
            if text then break end
        end
    end
    -- The game names a key by any room of its record; a shop next door is not this place.
    for _, room in ipairs(rooms) do
        if text and room.name == raw and find(room.index) ~= root and result.building.buildings[room.building] then text = nil end
    end
    result.building.name = text
    return result
end

local graphs, answers, warming = {}, {}, {}

-- Whether the graph assumed how rooms near this spot connect; there the world soon loads and can say.
guessed = function(graph, x, y)
    if #graph.assumed == 0 then return false end
    if graph.spotX == x and graph.spotY == y then return graph.near end
    local near = false
    for _, room in ipairs(graph.assumed) do
        if room.x and room.x - CLOSE <= x and x <= room.x2 + CLOSE and room.y - CLOSE <= y and y <= room.y2 + CLOSE then near = true; break end
    end
    graph.spotX, graph.spotY, graph.near = x, y, near
    return near
end

local function fresh(record, stamp, x, y)
    local known = graphs[record]
    local life = known and (guessed(known.graph, x, y) and PROVISIONAL_MS or CACHE_MS)
    return known and stamp >= known.stamp and stamp - known.stamp < life and known.graph or nil
end

local function keep(graph)
    local stamp = getTimestampMs()
    for record, known in pairs(graphs) do
        if stamp - known.stamp >= CACHE_MS or stamp < known.stamp then graphs[record] = nil end
    end
    for record in pairs(graph.records) do graphs[record] = {stamp = stamp, graph = graph} end
end

-- Runs the background reading until it is done, or for a share of this frame.
local function step(player, budget)
    local job = warming[player]
    if not job then return end
    deadline = budget and getTimestampMs() + budget or nil
    local ok, graph = coroutine.resume(job.thread)
    deadline = nil
    if ok and coroutine.status(job.thread) ~= "dead" then return end
    warming[player] = nil
    if ok and graph then keep(graph) else Log.fault(nil, "Places.graph", graph) end
end

-- Where the player is. Walking about the same records changes nothing costly, so each room's answer
-- is ready at once while their graph lasts: half a minute, or a moment where it assumed what lay
-- unseen near the player.
function Places.around(player)
    local square = call(player, "getCurrentSquare")
    local record, where, grid, x, y, z, start = locate(square)
    if not record then return nil, where end
    local graph = fresh(record, getTimestampMs(), x, y)
    if not graph and warming[player] and warming[player].record == record then
        step(player)
        graph = fresh(record, getTimestampMs(), x, y)
    end
    if not graph then
        warming[player] = nil
        local ok, value = pcall(graphOf, grid, record)
        if not ok then Log.fault(nil, "Places.graph", value); return nil, "This place could not be read" end
        keep(value)
        graph = value
    end
    local known = answers[player]
    -- A room's number is a long a Lua number cannot hold exactly, and its text can.
    local id = where == "inside" and (call(start, "getIDString") or call(start, "getID"))
    local key = id and "room:" .. tostring(id) or where .. ":" .. x .. ":" .. y .. ":" .. z
    if known and known.graph == graph and known.key == key then return known.value, known.why end
    local here = {square = square, x = x, y = y, z = z, start = start, where = where, record = record}
    local ok, value, reason = pcall(answer, graph, here)
    if not ok then Log.fault(nil, "Places.around", value); value, reason = nil, "This place could not be read" end
    answers[player] = {graph = graph, key = key, value = value, why = reason}
    return value, reason
end

-- Called every tick: the records around the player are read in the background, a few milliseconds
-- a frame, so that a menu opened there has its answer ready.
-- Asked every frame; a player still on the tile where the graph was found
-- ready is asked again only after half a second.
local settled = {}
function Places.warm(player, budget)
    local now, square = getTimestampMs(), player and player:getCurrentSquare()
    local last = settled[player]
    if not warming[player] and last and last.square == square and now - last.at < 500 and now >= last.at then return end
    local record, _, grid, x, y = locate(square)
    if not record or fresh(record, now, x, y) then
        settled[player] = {square = square, at = now}
        return
    end
    settled[player] = nil
    local job = warming[player]
    if not job or job.record ~= record then
        job = {record = record, thread = coroutine.create(function() return graphOf(grid, record) end)}
        warming[player] = job
    end
    step(player, budget or 4)
end

function Places.forget() graphs, answers, warming, settled, big = {}, {}, {}, {}, nil end


-- The rows "Around here" offers, smallest first, each only when it covers more than the one before:
-- {scope, title, tip, place}. Out in the yard or up on the roof there is no room or floor of one's own.
function Places.rows(here)
    local rows, last = {}, 0
    local function add(scope, title, value)
        if not value or value.count <= last then return end
        last = value.count
        -- A room of several of the game's rooms is one space; its size in floors says nothing.
        local tip = scope ~= "room" and Places.size(value) or value.count > 1 and value.count .. " rooms open to each other" or nil
        rows[#rows + 1] = {scope = scope, title = value.name and title .. " (" .. value.name .. ")" or title, tip = tip, place = value}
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
