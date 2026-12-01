-- What an item would replace on a character, found the way the game decides
-- it: a worn item goes where its body location says and takes off what is
-- there and what that location excludes (WornItems.setItem); a held item is
-- set against what the hands hold of the same kind.
local Catalog = require "LootBox/ItemCatalog"
local F = require "LootBox/ItemFormulas"

local Slots = {}

-- What one swaps in the hands: other things held (a torch, tape, food) are
-- not set against each other.
Slots.HELD = { melee = true, firearm = true, explosive = true, rod = true }

local function has(object, method) return object ~= nil and type(object) ~= "string" and object[method] ~= nil end

-- Where the item is worn, or nil: clothing names a body location, a bag the
-- place it can be equipped.
function Slots.location(item)
    local location = has(item, "getBodyLocation") and item:getBodyLocation() or nil
    if location ~= nil and tostring(location) == "" then location = nil end
    if location == nil and has(item, "canBeEquipped") then location = item:canBeEquipped() end
    if location ~= nil and tostring(location) == "" then location = nil end
    return location
end

local function sameLocation(a, b) return a ~= nil and b ~= nil and (a == b or tostring(a) == tostring(b)) end

-- True when the character has the item on: worn, or in a hand.
function Slots.carried(item, chr)
    if not chr or not item then return false end
    if has(chr, "isEquipped") and chr:isEquipped(item) then return true end
    if has(chr, "isEquippedClothing") and chr:isEquippedClothing(item) then return true end
    return chr:getPrimaryHandItem() == item or chr:getSecondaryHandItem() == item
end

-- Every worn item: { item, location }.
function Slots.worn(chr)
    local result = {}
    local worn = chr and has(chr, "getWornItems") and chr:getWornItems() or nil
    if not worn then return result end
    for index = 0, worn:size() - 1 do
        local entry = worn:get(index)
        if entry and entry:getItem() then result[#result + 1] = { item = entry:getItem(), location = entry:getLocation() } end
    end
    return result
end

-- The worn items wearing this one would take off.
function Slots.displaced(item, chr)
    local location = Slots.location(item)
    local result = {}
    if location == nil or not chr then return result end
    local group = has(chr, "getBodyLocationGroup") and chr:getBodyLocationGroup() or nil
    local multi = group and group:isMultiItem(location) or false
    for _, entry in ipairs(Slots.worn(chr)) do
        local here = sameLocation(entry.location, location)
        if entry.item ~= item and ((here and not multi) or (group and group:isExclusive(location, entry.location))) then
            result[#result + 1] = entry.item
        end
    end
    return result
end

-- The gun in the character's hands a weapon part would go on, and the part
-- in that slot now (WeaponPart.getMountOn, HandWeapon.getWeaponPart).
function Slots.gunFor(part, chr)
    if not chr or Catalog.kindOf(part) ~= "part" then return nil end
    for _, gun in ipairs(F.heldGuns(chr)) do
        if F.fits(part, gun) then
            local slot = Catalog.call(part, "getPartType")
            local current = slot and Catalog.call(gun, "getWeaponPart", slot) or nil
            if current == part then return nil end
            return gun, current
        end
    end
    return nil
end

-- Where the item is set against what it would replace, when that is not
-- obvious: "on your M16".
function Slots.where(item, chr)
    local gun = Slots.gunFor(item, chr)
    return gun and "on your " .. Catalog.name(gun) or nil
end

-- What the item would replace, best guess first; empty when nothing.
function Slots.replaced(item, chr)
    if not chr then return {} end
    -- A part goes on the gun in hand whether or not the part is held too.
    if Catalog.kindOf(item) == "part" then
        local _, current = Slots.gunFor(item, chr)
        return current and { current } or {}
    end
    if Slots.carried(item, chr) then return {} end
    if Slots.location(item) ~= nil and Catalog.kindOf(item) ~= "melee" and Catalog.kindOf(item) ~= "firearm" then
        return Slots.displaced(item, chr)
    end
    local kind = Catalog.kindOf(item)
    local result = {}
    if not Slots.HELD[kind] then return result end
    -- Either hand may be empty, so both are looked at by name.
    local primary, secondary = chr:getPrimaryHandItem(), chr:getSecondaryHandItem()
    for _, held in ipairs({ primary or false, secondary or false }) do
        if held and held ~= item and Catalog.kindOf(held) == kind then
            result[1] = held
            break
        end
    end
    return result
end

-- True when the item is compared even with nothing in its place: what is worn
-- changes what protects you whether or not something comes off, and a part
-- changes the gun in your hands whether or not its slot is filled.
function Slots.compares(item, chr)
    if chr ~= nil and Slots.gunFor(item, chr) ~= nil then return true end
    return chr ~= nil and not Slots.carried(item, chr) and Slots.location(item) ~= nil
        and Catalog.kindOf(item) ~= "melee" and Catalog.kindOf(item) ~= "firearm"
end

function Slots.names(items)
    local names = {}
    for index, item in ipairs(items) do
        if index > 2 then names[#names + 1] = "+" .. (#items - 2); break end
        names[#names + 1] = Catalog.name(item)
    end
    return table.concat(names, ", ")
end

return Slots
