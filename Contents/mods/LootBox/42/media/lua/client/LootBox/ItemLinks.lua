-- Which guns, magazines, rounds and gun parts go together, both ways, read
-- once from the game's item scripts: a gun names its rounds (AmmoType) or its
-- magazine (MagazineType), a magazine its rounds, and a part the guns it
-- mounts on (MountOn, the list WeaponPart.canAttach checks). Modded items are
-- in the same scripts, so they are linked the same way.
local Links = {}

local index = nil

local function has(object, method) return object ~= nil and type(object) ~= "string" and object[method] ~= nil end

local function ammoKey(source)
    local ammo = has(source, "getAmmoType") and source:getAmmoType() or nil
    if ammo == nil then return nil end
    return has(ammo, "getItemKey") and ammo:getItemKey() or tostring(ammo)
end

local function push(map, key, value)
    if key == nil or value == nil then return end
    local list = map[key]
    if not list then list = {}; map[key] = list end
    for _, existing in ipairs(list) do if existing == value then return end end
    list[#list + 1] = value
end

-- The game's own way to make an item from Lua (instanceItem).
local function create(fullType)
    if instanceItem then return instanceItem(fullType) end
    if InventoryItemFactory and InventoryItemFactory.CreateItem then return InventoryItemFactory.CreateItem(fullType) end
    return nil
end

-- Reads every script once. Guns and parts keep their magazine and mounts on
-- the item rather than the script, so one of each is made to read them.
function Links.build()
    index = { guns = {}, magazineAmmo = {}, ammoGuns = {}, magazineGuns = {}, gunParts = {}, partGuns = {} }
    local manager = ScriptManager and ScriptManager.instance
    local all = manager and manager:getAllItems()
    if not all or not ItemType then return index end
    for i = 0, all:size() - 1 do
        local script = all:get(i)
        if script and not script:getObsolete() and not script:isHidden() then
            if script:isItemType(ItemType.WEAPON) and script:isRanged() then
                local full = script:getFullName()
                local gun = create(full)
                local magazine = gun and has(gun, "getMagazineType") and gun:getMagazineType() or nil
                if magazine == "" then magazine = nil end
                index.guns[full] = { ammo = ammoKey(script), magazine = magazine }
            elseif script:isItemType(ItemType.WEAPON_PART) then
                local full = script:getFullName()
                local part = create(full)
                local mounts = part and has(part, "getMountOn") and part:getMountOn() or nil
                for m = 0, (mounts and mounts:size() or 0) - 1 do
                    local gun = mounts:get(m)
                    push(index.partGuns, full, gun)
                    push(index.gunParts, gun, full)
                end
            else
                local ammo = ammoKey(script)
                if ammo then index.magazineAmmo[script:getFullName()] = ammo end
            end
        end
    end
    for gun, info in pairs(index.guns) do
        if info.magazine then push(index.magazineGuns, info.magazine, gun) end
        local ammo = info.ammo or (info.magazine and index.magazineAmmo[info.magazine])
        info.rounds = ammo
        push(index.ammoGuns, ammo, gun)
    end
    local names = {}
    local function byName(a, b)
        names[a] = names[a] or Links.name(a)
        names[b] = names[b] or Links.name(b)
        return names[a] < names[b]
    end
    for _, map in ipairs({ index.ammoGuns, index.magazineGuns, index.gunParts, index.partGuns }) do
        for _, list in pairs(map) do table.sort(list, byName) end
    end
    return index
end

function Links.index() return index or Links.build() end
function Links.reset() index = nil end

function Links.name(fullType)
    local name = getItemNameFromFullType and getItemNameFromFullType(fullType) or nil
    return tostring(name or tostring(fullType):gsub("^.-%.", ""))
end

local function names(list)
    local result = {}
    for _, fullType in ipairs(list or {}) do result[#result + 1] = Links.name(fullType) end
    return result
end

local function fullTypeOf(item) return has(item, "getFullType") and item:getFullType() or nil end

-- A gun: the rounds it fires and the magazine it takes.
function Links.gun(item)
    local info = Links.index().guns[fullTypeOf(item)]
    if not info then return nil end
    return { rounds = info.rounds, magazine = info.magazine }
end

-- A gun's parts: { name, on = true when it has that part now }.
function Links.parts(item)
    local list = Links.index().gunParts[fullTypeOf(item)]
    if not list then return nil end
    local onIt = {}
    if has(item, "getAllWeaponParts") then
        local parts = item:getAllWeaponParts()
        for i = 0, (parts and parts:size() or 0) - 1 do onIt[parts:get(i):getFullType()] = true end
    end
    local result = {}
    for _, part in ipairs(list) do result[#result + 1] = { name = Links.name(part), on = onIt[part] == true } end
    return result
end

-- Guns a round, a magazine or a part goes with.
function Links.users(item)
    local full, links = fullTypeOf(item), Links.index()
    if not full then return nil end
    return links.ammoGuns[full] and names(links.ammoGuns[full]) or links.magazineGuns[full] and names(links.magazineGuns[full])
        or links.partGuns[full] and names(links.partGuns[full]) or nil
end

-- The rounds a magazine holds.
function Links.magazineRounds(item)
    local full = fullTypeOf(item)
    if not full or not Links.index().magazineGuns[full] then return nil end
    return Links.index().magazineAmmo[full]
end

return Links
