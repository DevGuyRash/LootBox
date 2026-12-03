-- What an item would replace on a character, found the way the game decides
-- it: a worn item goes where its body location says and takes off what is
-- there and what that location excludes (WornItems.setItem); a held item is
-- set against what the hands hold of the same kind.
local Catalog = require "LootBox/ItemCatalog"
local F = require "LootBox/ItemFormulas"

local Slots = {}

-- What one swaps in the hands.
Slots.HELD = { melee = true, firearm = true, explosive = true, rod = true }

local function has(object, method) return object ~= nil and type(object) ~= "string" and object[method] ~= nil end

-- Where the item is worn, or nil: clothing names a body location, a bag the
-- place it can be equipped.
function Slots.location(item)
    local location = has(item, "getBodyLocation") and item:getBodyLocation() or nil
    if location ~= nil and tostring(location) ~= "" then return location end
    if not has(item, "canBeEquipped") then return nil end
    location = item:canBeEquipped()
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

local function wornItems(chr)
    return chr and has(chr, "getWornItems") and chr:getWornItems() or nil
end

local function wornAt(worn, index)
    local entry = worn:get(index)
    local item = entry and entry:getItem()
    return item, item and entry:getLocation()
end

-- Every worn item: { item, location }.
function Slots.worn(chr)
    local result, worn = {}, wornItems(chr)
    for index = 0, (worn and worn:size() or 0) - 1 do
        local item, location = wornAt(worn, index)
        if item then result[#result + 1] = { item = item, location = location } end
    end
    return result
end

-- The worn items wearing this one would take off.
function Slots.displaced(item, chr, location)
    if location == nil then location = Slots.location(item) end
    local result = {}
    if location == nil or not chr then return result end
    local group = has(chr, "getBodyLocationGroup") and chr:getBodyLocationGroup() or nil
    local multi = group and group:isMultiItem(location) or false
    local worn = wornItems(chr)
    for index = 0, (worn and worn:size() or 0) - 1 do
        local other, at = wornAt(worn, index)
        if other and other ~= item and ((sameLocation(at, location) and not multi) or (group and group:isExclusive(location, at))) then
            result[#result + 1] = other
        end
    end
    return result
end

-- The gun in the character's hands a weapon part would go on, and the part
-- in that slot now (WeaponPart.getMountOn, HandWeapon.getWeaponPart).
function Slots.gunFor(part, chr)
    if not chr or not Catalog.is(part, "part") then return nil end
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

function Slots.sameDrainablePurpose(item, other)
    if not instanceof(other, "DrainableComboItem") then return false end
    if F.lightReach(item) and F.lightReach(other) then return true end
    local fullType = Catalog.call(item, "getFullType")
    return fullType ~= nil and fullType == Catalog.call(other, "getFullType")
end

local function powerTarget(item, kind, chr)
    if not F.allInfo("ShowDeltas") then return nil end
    local held = chr:getPrimaryHandItem()
    if not held or held == item then return nil end
    if kind == "radio" then
        if not F.allInfo("PowerLeft") and not F.allInfo("PowerLife") then return nil end
        if F.battery(item) ~= nil and F.battery(held) ~= nil then return held end
    elseif Slots.sameDrainablePurpose(item, held) then
        if F.allInfo("PowerLeft") and F.drainableCharge(item) ~= nil and F.drainableCharge(held) ~= nil then return held end
        if F.allInfo("PowerLife") and F.lightHours(item) and F.lightHours(held) then return held end
        if F.lightReach(item) and F.lightReach(held)
            and (F.allInfo("LightDistance") or F.allInfo("LightStrength") or F.allInfo("LightBeam")) then return held end
    end
end

-- What the item would replace, best guess first; empty when nothing.
function Slots.replaced(item, chr)
    if not chr then return {} end
    local kind = Catalog.kindOf(item)
    -- A part goes on the gun in hand whether or not the part is held too.
    if kind == "part" then
        local _, current = Slots.gunFor(item, chr)
        return current and { current } or {}
    end
    if Slots.carried(item, chr) then return {} end
    if kind == "drainable" or kind == "radio" then
        local held = powerTarget(item, kind, chr)
        return held and { held } or {}
    end
    local location = Slots.location(item)
    if location ~= nil and kind ~= "melee" and kind ~= "firearm" then
        return Slots.displaced(item, chr, location)
    end
    local result = {}
    if not Slots.HELD[kind] then return result end
    -- Either hand may be empty, so both are looked at by name.
    for _, held in ipairs({ chr:getPrimaryHandItem() or false, chr:getSecondaryHandItem() or false }) do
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
    if not chr then return false end
    if Slots.gunFor(item, chr) ~= nil then return true end
    if Slots.carried(item, chr) or Slots.location(item) == nil then return false end
    local kind = Catalog.kindOf(item)
    return kind ~= "melee" and kind ~= "firearm" and kind ~= "drainable" and kind ~= "radio"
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
