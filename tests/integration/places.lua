package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path

-- Places reads the game's room records, walls, doors and stairs. These cases build small maps from
-- explicit doubles: a wall stands between tiles of different rooms unless a door or an opening is
-- declared there, and only the loaded part of a map has tiles. Expected places are worked out by hand.
local clock = 0
getTimestampMs = function() return clock end
local texts = {IGUI_gunstoreKey = "Gun Store", IGUI_gardenstoreKey = "Garden Store", IGUI_groceryKey = "Grocery",
    IGUI_officeKey = "Office", IGUI_hospitalroomKey = "Hospital", IGUI_cafeteriaKey = "Cafeteria",
    IGUI_ResidentialKey = "Residence", IGUI_SecretBaseKey = "?", IGUI_ArmyKey = "Army", IGUI_motelroomKey = "Motel",
    IGUI_PoliceKey = "Police Station"}
getTextOrNull = function(key) return texts[key] end
ArrayList = {new = function()
    local values = {}
    return {clear = function() for index = #values, 1, -1 do values[index] = nil end end,
        add = function(_, value) values[#values + 1] = value end,
        size = function() return #values end, get = function(_, index) return values[index + 1] end}
end}

local Places = require "LootBox/Places"
local passed = 0

local function list(values) return {size = function() return #values end, get = function(_, index) return values[index + 1] end} end

local function map()
    local m = {records = {}, rooms = {}, doors = {}, openings = {}, stairs = {}, yards = {}, reads = 0}
    local function edge(x1, y1, x2, y2, z)
        local a, b = x1 .. ":" .. y1, x2 .. ":" .. y2
        if a > b then a, b = b, a end
        return a .. "|" .. b .. "|" .. z
    end
    local function inside(rect, x, y) return x >= rect[1] and x < rect[1] + rect[3] and y >= rect[2] and y < rect[2] + rect[4] end
    m.tiles = {}
    function m.roomAt(x, y, z) return m.tiles[x .. ":" .. y .. ":" .. z] end
    function m.record()
        local record = {rooms = {}}
        function record:getRooms() m.reads = m.reads + 1; return list(self.rooms) end
        local function extent()
            local x, y, x2, y2
            for _, room in ipairs(record.rooms) do for _, rect in ipairs(room.rects) do
                x, y = math.min(x or rect[1], rect[1]), math.min(y or rect[2], rect[2])
                x2, y2 = math.max(x2 or rect[1] + rect[3], rect[1] + rect[3]), math.max(y2 or rect[2] + rect[4], rect[2] + rect[4])
            end end
            return x, y, x2, y2
        end
        function record:getX() return (extent()) end
        function record:getY() local _, y = extent(); return y end
        function record:getW() local x, _, x2 = extent(); return x2 - x end
        function record:getH() local _, y, _, y2 = extent(); return y2 - y end
        m.records[#m.records + 1] = record
        return record
    end
    -- rects: {x, y, w, h}, ...
    function m.room(record, name, z, ...)
        local room = {name = name, z = z, rects = {...}, record = record, id = #m.rooms + 1}
        function room:getName() return self.name end
        function room:getZ() return self.z end
        function room:getID() return m.sameNumbers and 11258999068426240 or self.id end
        function room:getIDString() return "room-" .. self.id end
        function room:getBuilding() return self.record end
        function room:getArea() local area = 0; for _, rect in ipairs(self.rects) do area = area + rect[3] * rect[4] end; return area end
        function room:getRects()
            local rects = {}
            for _, rect in ipairs(self.rects) do
                rects[#rects + 1] = {getX = function() return rect[1] end, getY = function() return rect[2] end,
                    getW = function() return rect[3] end, getH = function() return rect[4] end,
                    getX2 = function() return rect[1] + rect[3] end, getY2 = function() return rect[2] + rect[4] end}
            end
            return list(rects)
        end
        function room:getIsoRoom() return {getRoomDef = function() return room end} end
        record.rooms[#record.rooms + 1] = room
        m.rooms[#m.rooms + 1] = room
        for _, rect in ipairs(room.rects) do
            for y = rect[2], rect[2] + rect[4] - 1 do for x = rect[1], rect[1] + rect[3] - 1 do
                local key = x .. ":" .. y .. ":" .. z
                m.tiles[key] = m.tiles[key] or room
            end end
        end
        return room
    end
    function m.door(x1, y1, x2, y2, z) m.doors[edge(x1, y1, x2, y2, z or 0)] = true end
    -- No wall anywhere between these two rooms.
    function m.opening(a, b) m.openings[a] = m.openings[a] or {}; m.openings[a][b] = true
        m.openings[b] = m.openings[b] or {}; m.openings[b][a] = true end
    -- A flight climbing north, from y2 up to y1: it arrives at y1 - 1 on the floor above.
    function m.flight(x, y1, y2, z) for y = y1, y2 do m.stairs[x .. ":" .. y .. ":" .. z] = true end end
    function m.yard(record, z, x, y, w, h) m.yards[#m.yards + 1] = {record = record, z = z, rect = {x, y, w, h}} end
    function m.square(x, y, z)
        if m.loaded and not m.loaded(x, y, z) then return nil end
        local square = {x = x, y = y, z = z}
        function square:getX() return self.x end
        function square:getY() return self.y end
        function square:getZ() return self.z end
        function square:getRoom()
            local room = m.roomAt(self.x, self.y, self.z)
            return room and room:getIsoRoom()
        end
        function square:isDoorTo(other) return m.doors[edge(self.x, self.y, other.x, other.y, self.z)] == true end
        function square:isWallTo(other)
            local a, b = m.roomAt(self.x, self.y, self.z), m.roomAt(other.x, other.y, other.z)
            return a ~= b and not (a and b and m.openings[a] and m.openings[a][b])
        end
        function square:isWindowTo() return false end
        function square:HasStairs() return m.stairs[self.x .. ":" .. self.y .. ":" .. self.z] == true end
        function square:HasStairsNorth() return self:HasStairs() end
        function square:HasStairsWest() return false end
        return square
    end
    local grid = {}
    function grid:getRoomAt(x, y, z) return m.roomAt(x, y, z) end
    function grid:getEmptyOutsideAt(x, y, z)
        for _, yard in ipairs(m.yards) do
            if yard.z == z and inside(yard.rect, x, y) then return {getBuilding = function() return yard.record end} end
        end
    end
    function grid:getBuildingsIntersecting(x, y, w, h, out)
        for _, record in ipairs(m.records) do
            local rx, ry = record:getX(), record:getY()
            if rx < x + w and x < rx + record:getW() and ry < y + h and y < ry + record:getH() then out:add(record) end
        end
    end
    getWorld = function() return {getMetaGrid = function() return grid end} end
    getCell = function() return {getGridSquare = function(_, x, y, z) m.lookups = (m.lookups or 0) + 1; return m.square(x, y, z) end} end
    -- The game names a key by what it finds on the tile; each case says what that is. Its list of
    -- rooms that name a whole building is the game's own, in part.
    local whole = ArrayList.new(); whole:add("hospitalroom"); whole:add("motelroom")
    KeyNamer = {getName = function(square) return m.keyName and m.keyName(square) end, bigBuildingRooms = whole}
    function m.player(x, y, z)
        local player = {}
        function player:getCurrentSquare() return m.square(x, y, z) end
        return player
    end
    Places.forget()
    return m
end

local function test(name, run)
    run()
    passed = passed + 1
    print("PASS " .. name)
end

local function count(value) return value.count end
local function names(value)
    local result = {}
    for _, room in ipairs(value.rooms) do result[#result + 1] = room:getName() end
    table.sort(result)
    return table.concat(result, ",")
end
local function records(value) local n = 0; for _ in pairs(value.buildings) do n = n + 1 end; return n end
local function equal(actual, expected, message)
    assert(actual == expected, (message or "Values differ") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

-- The Fallas Lake case: one game record holds a gun store (with its storage behind a door) and a
-- garden store, side by side with only a wall between them.
local function twoShops()
    local m = map()
    local record = m.record()
    m.gun = m.room(record, "gunstore", 0, {0, 0, 4, 4})
    m.storage = m.room(record, "storage", 0, {4, 0, 2, 4})
    m.garden = m.room(record, "gardenstore", 0, {6, 0, 4, 4})
    m.yardShop = m.room(record, "gardenstore", 0, {6, 4, 4, 2})
    m.door(3, 1, 4, 1)
    m.opening(m.garden, m.yardShop)
    m.keyName = function(square) local room = m.roomAt(square.x, square.y, square.z); return room and room.name end
    return m
end

test("two shops in one record, with a wall between them, are two buildings", function()
    local m = twoShops()
    local here = assert(Places.around(m.player(1, 1, 0)))
    equal(here.where, "inside")
    equal(names(here.building), "gunstore,storage", "The storage behind the door belongs to the gun store")
    equal(here.building.name, "Gun Store")
    equal(names(here.room), "gunstore")
    equal(here.provisional, false)
    Places.forget()
    local there = assert(Places.around(m.player(7, 1, 0)))
    equal(names(there.building), "gardenstore,gardenstore")
    equal(names(there.room), "gardenstore,gardenstore", "Rooms of one kind with nothing between are one room")
    equal(there.building.name, "Garden Store")
end)

test("a sealed room belongs to the shop along its longer wall", function()
    local m = map()
    local record = m.record()
    m.room(record, "gunstore", 0, {0, 0, 3, 2})
    m.room(record, "storage", 0, {3, 0, 6, 5})
    m.room(record, "gardenstore", 0, {3, 5, 6, 2}, {13, 5, 1, 2})
    local here = assert(Places.around(m.player(3, 0, 0)))
    equal(names(here.building), "gardenstore,storage", "Six tiles adjoin the garden store and two adjoin the gun store")
end)

test("a wall not yet loaded joins a record's rooms for a moment, then the answer is read again", function()
    local m = twoShops()
    m.loaded = function(x) return x < 5 end
    local player = m.player(1, 1, 0)
    local here = assert(Places.around(player))
    equal(count(here.building), 4, "Out of sight, the game's record is the best guess")
    equal(here.provisional, true)
    clock = clock + 1000
    assert(Places.around(player) == here, "An answer is kept while the player stays in one room")
    m.loaded = nil
    clock = clock + 1000
    local later = assert(Places.around(player))
    equal(names(later.building), "gunstore,storage")
    equal(later.provisional, false)
    clock = clock + 29000
    assert(Places.around(player) == later, "A settled answer lasts half a minute")
    clock = clock + 1001
    assert(Places.around(player) ~= later, "and is then read again")
end)

test("the game's name for another shop in the record is not this building's name", function()
    local m = twoShops()
    m.keyName = function() return "gardenstore" end
    local here = assert(Places.around(m.player(1, 1, 0)))
    equal(here.building.name, "Gun Store", "The kind of room that makes up the place names it")
end)

test("a basement record under a house is one building with it, named for the house", function()
    local m = map()
    local house, cellar = m.record(), m.record()
    m.room(house, "kitchen", 0, {0, 0, 4, 4})
    m.room(house, "bedroom", 0, {4, 0, 3, 4})
    m.door(3, 1, 4, 1)
    m.room(cellar, "storage", -1, {0, 0, 4, 4})
    m.flight(1, 1, 3, -1)
    m.keyName = function(square)
        local room = m.roomAt(square.x, square.y, square.z)
        return room and room.record == house and "Residential" or nil
    end
    local here = assert(Places.around(m.player(1, 1, -1)))
    equal(names(here.building), "bedroom,kitchen,storage")
    equal(records(here.building), 2)
    equal(table.concat(here.building.floors, ","), "-1,0")
    equal(names(here.floor), "storage")
    equal(here.building.name, "Residence")
    local rows = Places.rows(here)
    equal(#rows, 2)
    equal(rows[1].title, "This room")
    equal(rows[2].title, "This building (Residence)")
    equal(rows[2].tip, "1 floor and a basement, 3 rooms")
end)

test("a flat on its own record over a shop, with no way between, is another building", function()
    local m = map()
    local shop, flat = m.record(), m.record()
    m.room(shop, "grocery", 0, {0, 0, 6, 6})
    m.room(flat, "kitchen", 1, {0, 0, 3, 6}); m.room(flat, "bedroom", 1, {3, 0, 3, 6}); m.door(2, 2, 3, 2, 1)
    local here = assert(Places.around(m.player(1, 1, 1)))
    equal(names(here.building), "bedroom,kitchen")
    Places.forget()
    equal(names(assert(Places.around(m.player(1, 1, 0))).building), "grocery")
end)

test("a motel's units, each reached from outside, are one motel", function()
    local m = map()
    local record = m.record()
    for unit = 0, 2 do m.room(record, "motelroom", 0, {unit * 4, 0, 4, 4}) end
    m.room(record, "bathroom", 0, {0, 4, 4, 2}); m.door(1, 3, 1, 4)
    local here = assert(Places.around(m.player(5, 1, 0)))
    equal(names(here.room), "motelroom")
    equal(names(here.building), "bathroom,motelroom,motelroom,motelroom")
    equal(here.building.name, "Motel")
end)

test("a shop with one big storeroom of a kind that names whole buildings is still the shop", function()
    local m = map()
    local record = m.record()
    for index = 0, 2 do m.room(record, "gardenstore", 0, {index * 3, 0, 3, 3}) end
    m.opening(m.rooms[1], m.rooms[2]); m.opening(m.rooms[2], m.rooms[3])
    m.room(record, "motelroom", 0, {0, 3, 9, 9}); m.door(1, 2, 1, 3)
    equal(assert(Places.around(m.player(1, 1, 0))).building.name, "Garden Store", "Three of its four named rooms; the 81-tile room is one")
end)

test("two shops in one record, each with an office behind it, are still two buildings", function()
    local m = map()
    local record = m.record()
    m.room(record, "gunstore", 0, {0, 0, 4, 4}); m.room(record, "office", 0, {0, 4, 4, 8}); m.door(1, 3, 1, 4)
    m.room(record, "gardenstore", 0, {4, 0, 4, 4}); m.room(record, "office", 0, {4, 4, 4, 8}); m.door(5, 3, 5, 4)
    equal(names(assert(Places.around(m.player(1, 1, 0))).building), "gunstore,office")
end)

test("what was assumed far away is read again once the player comes near it", function()
    local m = map()
    local record = m.record()
    m.room(record, "office", 0, {0, 0, 4, 4})
    m.room(record, "hall", 0, {4, 0, 96, 4}); m.door(3, 1, 4, 1)
    m.room(record, "gunstore", 0, {100, 0, 4, 4}); m.door(99, 1, 100, 1)
    m.room(record, "gardenstore", 0, {104, 0, 4, 4})
    m.loaded = function(x) return x < 104 end
    local spot = {x = 1, y = 1}
    local player = {getCurrentSquare = function() return m.square(spot.x, spot.y, 0) end}
    local far = assert(Places.around(player))
    equal(count(far.building), 4, "The shop next door is out of sight, so the record joins it")
    equal(far.provisional, false, "Nothing near the player was assumed")
    spot.x = 101
    local near = assert(Places.around(player))
    equal(near.provisional, true, "Now the assumption is near")
    m.loaded = nil
    clock = clock + 1600
    equal(names(assert(Places.around(player)).building), "gunstore,hall,office")
end)

test("a gun store in a military zone is a gun store, and a home is named as the game names it", function()
    local m = twoShops()
    m.keyName = function() return "Army" end
    equal(assert(Places.around(m.player(1, 1, 0))).building.name, "Gun Store", "Its rooms say what it is")
    local h = map()
    local house = h.record()
    h.room(house, "kitchen", 0, {0, 0, 4, 4})
    h.keyName = function() return "Residential" end
    equal(assert(Places.around(h.player(1, 1, 0))).building.name, "Residence", "Nothing in it has a name of its own")
    h.keyName = function() return "SecretBase" end
    Places.forget()
    equal(assert(Places.around(h.player(1, 1, 0))).building.name, nil, "A key that says only \"?\" names nothing")
end)

test("a police station with one office among its rooms is named for its zone", function()
    local m = map()
    local record = m.record()
    m.room(record, "office", 0, {0, 0, 4, 4})
    for index = 1, 9 do
        m.room(record, "policestorage", 0, {index * 4, 0, 4, 4})
        m.door(index * 4 - 1, 1, index * 4, 1)
    end
    m.keyName = function() return "Police" end
    equal(assert(Places.around(m.player(1, 1, 0))).building.name, "Police Station", "One named room in ten says little")
end)

test("one stockroom of a kind that names whole buildings does not name a mall", function()
    local m = map()
    local record = m.record()
    for index, kind in ipairs({"gunstore", "gardenstore", "grocery", "office", "cafeteria", "motelroom"}) do
        m.room(record, kind, 0, {index * 4, 0, 4, 4})
        m.room(record, "hall", 0, {index * 4, 4, 4, 2}); m.door(index * 4 + 1, 3, index * 4 + 1, 4)
        if index > 1 then m.opening(m.rooms[#m.rooms], m.rooms[#m.rooms - 2]) end
    end
    m.keyName = function() return "Police" end
    equal(assert(Places.around(m.player(5, 1, 0))).building.name, "Police Station", "Six shops, one each: the place's own name is the zone's")
end)

test("open air above loaded ground is not out of sight", function()
    local m = map()
    local record = m.record()
    m.room(record, "grocery", 1, {0, 0, 6, 6})
    m.room(record, "office", 2, {0, 0, 6, 6})
    m.loaded = function(x, y, z) return not (z == 1 and x == 5) end
    local here = assert(Places.around(m.player(1, 1, 1)))
    equal(names(here.building), "grocery", "No stairs, and nothing unseen to assume them")
    equal(here.provisional, false)
end)

test("a huge record read to the limit leaves its small neighbour its own answer", function()
    local m = map()
    local huge, small = m.record(), m.record()
    for index = 0, 3999 do m.room(huge, "storage", 0, {index, 0, 1, 1}) end
    m.room(small, "kitchen", -1, {0, 0, 3, 3})
    local spot = {x = 1, y = 0, z = 0}
    local player = {getCurrentSquare = function() return m.square(spot.x, spot.y, spot.z) end}
    assert(Places.around(player))
    spot.x, spot.y, spot.z = 1, 1, -1
    local below, why = Places.around(player)
    assert(below, why)
    equal(names(below.room), "kitchen")
end)

test("named floors are one building only where stairs lead between them", function()
    local m = map()
    local record = m.record()
    m.room(record, "grocery", 0, {0, 0, 6, 6})
    m.room(record, "office", 1, {0, 0, 6, 6})
    m.keyName = function(square) local room = m.roomAt(square.x, square.y, square.z); return room and room.name end
    local apart = assert(Places.around(m.player(1, 1, 0)))
    equal(names(apart.building), "grocery", "An office upstairs with no way up is another place")
    equal(#Places.rows(apart), 1)
    Places.forget()
    m.flight(2, 2, 4, 0)
    local joined = assert(Places.around(m.player(1, 1, 0)))
    equal(names(joined.building), "grocery,office")
    equal(names(joined.floor), "grocery")
    equal(joined.building.name, "Grocery", "One grocery and one office: neither is most of it, so the game's name for a key found here")
    local rows = Places.rows(joined)
    equal(#rows, 2)
    equal(rows[1].title, "This room (Grocery)")
    equal(rows[2].title, "This building (Grocery)")
    equal(rows[2].tip, "2 floors, 2 rooms")
end)

test("stairs join the room they arrive in, not a sealed shop beside them", function()
    local m = map()
    local record = m.record()
    m.room(record, "grocery", 0, {0, 0, 8, 6})
    m.room(record, "office", 1, {0, 0, 4, 6})
    m.room(record, "gardenstore", 1, {4, 0, 4, 6})
    m.flight(3, 2, 4, 0)
    local here = assert(Places.around(m.player(1, 1, 0)))
    equal(names(here.building), "grocery,office", "The landing at 3,1 is in the office; the shop a tile away is walled off")
end)

test("a flight is found wherever it starts below the room it climbs to", function()
    local m = map()
    local record = m.record()
    m.room(record, "grocery", 0, {0, 0, 6, 8})
    m.room(record, "office", 1, {0, 0, 6, 2})
    -- Of this flight's tiles only its foot, at 2,4, is one of every third looked at.
    m.flight(2, 2, 4, 0)
    local here = assert(Places.around(m.player(5, 6, 0)))
    equal(names(here.building), "grocery,office")
end)

test("two records divided by a wall stay two buildings, named rooms or not", function()
    local m = map()
    local west, east = m.record(), m.record()
    m.room(west, "kitchen", 0, {0, 0, 4, 4}); m.room(west, "bedroom", 0, {0, 4, 4, 4}); m.door(1, 3, 1, 4)
    m.room(east, "kitchen", 0, {4, 0, 4, 4}); m.room(east, "bedroom", 0, {4, 4, 4, 4}); m.door(5, 3, 5, 4)
    local here = assert(Places.around(m.player(1, 1, 0)))
    equal(names(here.building), "bedroom,kitchen")
    equal(records(here.building), 1)
end)

test("rooms whose numbers are too long for Lua are still told apart", function()
    local m = twoShops()
    m.sameNumbers = true
    local walking = {}
    local player = {getCurrentSquare = function() return m.square(walking.x, walking.y, 0) end}
    walking.x, walking.y = 1, 1
    equal(assert(Places.around(player)).room.name, "Gun Store")
    walking.x, walking.y = 7, 1
    equal(assert(Places.around(player)).room.name, "Garden Store", "Another room is another answer")
end)

test("a room is the rooms of its kind that are open to it, and a door makes another", function()
    local m = map()
    local record = m.record()
    local west, middle = m.room(record, "hall", 0, {0, 0, 4, 2}), m.room(record, "hall", 0, {4, 0, 4, 2})
    m.room(record, "hall", 0, {8, 0, 4, 2})
    m.room(record, "office", 0, {0, 2, 12, 4})
    m.opening(west, middle)
    m.door(7, 0, 8, 0)
    m.door(1, 1, 1, 2)
    local here = assert(Places.around(m.player(1, 0, 0)))
    equal(names(here.room), "hall,hall")
    equal(names(here.building), "hall,hall,hall,office")
    equal(here.building.name, "Office")
    local rows = Places.rows(here)
    equal(#rows, 2)
    equal(rows[1].title, "This room")
    equal(rows[1].tip, "2 rooms open to each other")
    equal(rows[2].title, "This building (Office)")
end)

test("in the yard or on the roof the building is offered, but no room or floor", function()
    local m = map()
    local house = m.record()
    m.room(house, "kitchen", 0, {0, 0, 4, 4})
    m.room(house, "bedroom", 0, {0, 4, 4, 4})
    m.door(1, 3, 1, 4)
    m.yard(house, 0, 4, 0, 3, 8)
    m.keyName = function(square) local room = m.roomAt(square.x, square.y, square.z); return room and room.record == house and "Residential" or nil end
    local yard = assert(Places.around(m.player(5, 1, 0)))
    equal(yard.where, "outside")
    local rows = Places.rows(yard)
    equal(#rows, 1)
    equal(rows[1].scope, "building")
    equal(rows[1].title, "The building here (Residence)")
    Places.forget()
    local roof = assert(Places.around(m.player(1, 1, 1)))
    equal(roof.where, "above")
    rows = Places.rows(roof)
    equal(#rows, 1)
    equal(rows[1].title, "The building below (Residence)")
    equal(rows[1].tip, "1 floor, 2 rooms")
    Places.forget()
    local nowhere, why = Places.around(m.player(40, 40, 0))
    equal(nowhere, nil)
    equal(why, "Not in or by a building")
    local cellar = m.record()
    m.room(cellar, "storage", -1, {40, 40, 3, 3})
    Places.forget()
    equal(Places.around(m.player(41, 41, 0)), nil, "Ground over a basement is not its roof")
end)

test("a hospital's cafeteria is in the hospital, though most of it is not wards", function()
    local m = map()
    local record = m.record()
    m.room(record, "hospitalroom", 0, {0, 0, 6, 6})
    m.room(record, "cafeteria", 0, {6, 0, 4, 6})
    m.room(record, "office", 0, {0, 6, 10, 3})
    m.door(5, 1, 6, 1)
    m.door(1, 5, 1, 6)
    local here = assert(Places.around(m.player(7, 1, 0)))
    equal(here.room.name, "Cafeteria")
    equal(here.building.name, "Hospital", "One room of each kind; the ward is largest, and wards name whole buildings")
    m.room(record, "office", 0, {0, 9, 10, 4}); m.door(1, 8, 1, 9)
    m.room(record, "office", 0, {0, 13, 10, 4}); m.door(1, 12, 1, 13)
    Places.forget()
    equal(assert(Places.around(m.player(7, 1, 0))).building.name, "Office", "Three of its five named rooms are offices")
end)

test("reading a big building in the background gives way each frame and leaves the answer ready", function()
    local m = map()
    local record = m.record()
    for index = 0, 59 do
        m.room(record, "office", 0, {index * 2, 0, 2, 2})
        if index > 0 then m.door(index * 2 - 1, 0, index * 2, 0) end
    end
    local player = m.player(1, 1, 0)
    local ticking = function() clock = clock + 1; return clock end
    getTimestampMs = ticking
    local frames, busy = 0, 0
    repeat
        frames = frames + 1
        local before = m.lookups or 0
        Places.warm(player, 4)
        if (m.lookups or 0) > before then busy = busy + 1 end
        assert(frames < 500, "The background reading did not finish")
    until (m.lookups or 0) == before
    assert(busy > 1, "The reading gave way at least once")
    local reads, lookups = m.reads, m.lookups
    local here = assert(Places.around(player))
    equal(m.reads, reads, "The answer was ready, nothing was read again")
    equal(m.lookups, lookups)
    equal(here.room.count, 1, "Offices behind doors are rooms of their own")
    equal(here.building.count, 60)
    getTimestampMs = function() return clock end
end)

test("a 20-floor tower of 500 rooms is one building, read once however far one walks in it", function()
    local m = map()
    local record = m.record()
    for z = 0, 19 do
        for i = 0, 4 do for j = 0, 4 do
            m.room(record, "office", z, {i * 4, j * 4, 4, 4})
            if i < 4 then m.door(i * 4 + 3, j * 4 + 1, i * 4 + 4, j * 4 + 1, z) end
            if j < 4 then m.door(i * 4 + 1, j * 4 + 3, i * 4 + 1, j * 4 + 4, z) end
        end end
        if z < 19 then m.flight(1, 1, 3, z) end
    end
    local spot = {x = 1, y = 1, z = 0}
    local player = {getCurrentSquare = function() return m.square(spot.x, spot.y, spot.z) end}
    local here = assert(Places.around(player))
    equal(here.building.count, 500)
    equal(#here.building.floors, 20)
    equal(here.floor.count, 25)
    equal(here.room.count, 1)
    local reads = m.reads
    spot.x, spot.y, spot.z = 13, 13, 7
    local there = assert(Places.around(player))
    equal(m.reads, reads, "The rooms were not read again")
    equal(there.z, 7)
    equal(there.floor.count, 25)
    equal(Places.rows(there)[2].title, "This floor (Floor 8)")
end)

test("floors and sizes read as a player would say them", function()
    equal(Places.floorName(-1), "Basement")
    equal(Places.floorName(-3), "Basement 3")
    equal(Places.floorName(0), "Ground floor")
    equal(Places.floorName(4), "Floor 5")
    equal(Places.size({floors = {-2, -1, 0, 1, 2}, count = 212}), "3 floors and 2 basements, 212 rooms")
    equal(Places.size({floors = {0}, count = 1}), "1 floor, 1 room")
    local floor = {floors = {2}, count = 9, rooms = {}, buildings = {}}
    local building = {floors = {0, 1, 2}, count = 30, rooms = {}, buildings = {}, name = "Hotel"}
    local rows = Places.rows({where = "inside", z = 2, room = {floors = {2}, count = 1}, floor = floor, building = building})
    equal(#rows, 3)
    equal(rows[2].title, "This floor (Floor 3)")
    equal(rows[3].title, "This building (Hotel)")
end)

print(passed .. " place cases passed (explicit room-record, tile and key-name doubles)")
