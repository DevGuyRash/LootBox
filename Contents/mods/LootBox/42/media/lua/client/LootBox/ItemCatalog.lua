-- Every stat the item card can show. A stat reads the game's own numbers
-- through methods the item has, so it shows on every item that has them; the
-- character-aware ones follow the game's own formulas, worked out from its
-- code (see ItemFormulas). Nothing here names an item.
--
-- A stat:
--   id, group, label        what it is called and where it is shown
--   kind                    which items have it: a kind name or a list
--   value(item, ctx)        its number (or text), nil when the item lacks it
--   pair(item, ctx, others) instead of value: (with the item, without it now)
--   unit                    how the number reads (see format)
--   better                  1 when more is better, -1 when less is, nil when neither
--   neutral                 a value that is not worth a row when both items have it
--   zero                    what an item without the stat counts as when compared
--   compare                 false or fn(item) to omit comparison for this row
--   versus(item, ctx)       a number to set the row against when nothing is replaced
--   bar                     true, a number, or fn(item, ctx): the top of its bar
--   gauge(value, other)     a bar when the value includes its own capacity
--   weight, short           how much a change matters for the summary, and its name there
--   combine                 "sum" (default), "max" or "min" for several replaced items
--   always                  shown even when it did not change
--   list                    value is a list of { text, tone }, one a line
--   health                  its bar is coloured by how full it is
--   signed                  the value is coloured by its sign and better
--   tone(value, item, ctx)  the value's colour otherwise
--   highlightDelta          use the player's good and bad highlight colours
local F = require "LootBox/ItemFormulas"
local Links = require "LootBox/ItemLinks"

local Catalog = { stats = {} }

local function has(object, method) return object ~= nil and type(object) ~= "string" and type(object) ~= "number" and object[method] ~= nil end
Catalog.has = has

-- Calls a method the object has, or gives nil.
local function call(object, method, ...)
    if not has(object, method) then return nil end
    return object[method](object, ...)
end
Catalog.call = call

local function number(value)
    if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then return nil end
    return value
end

-- Kinds -------------------------------------------------------------------

local function weaponKind(item)
    if call(item, "isRanged") then return "firearm" end
    if F.isRod(item) then return "rod" end
    if (number(call(item, "getExplosionPower")) or 0) > 0 or (number(call(item, "getFireRange")) or 0) > 0
        or (number(call(item, "getSmokeRange")) or 0) > 0 then return "explosive" end
    return "melee"
end

local itemClasses = {
    { "clothing", "Clothing" }, { "bag", "InventoryContainer" }, { "food", "Food" }, { "literature", "Literature" },
    { "part", "WeaponPart" }, { "drainable", "DrainableComboItem" }, { "radio", "Radio" },
}
local classForKind = {}
for _, entry in ipairs(itemClasses) do classForKind[entry[1]] = entry[2] end

function Catalog.kindOf(item)
    if not item or not instanceof then return "other" end
    if instanceof(item, "HandWeapon") then return weaponKind(item) end
    for _, entry in ipairs(itemClasses) do
        if instanceof(item, entry[2]) then return entry[1] end
    end
    return "other"
end

function Catalog.is(item, kind)
    if kind == nil then return true end
    if type(kind) == "function" then return kind(item) == true end
    if type(kind) == "table" then
        local mine = Catalog.kindOf(item)
        for _, name in ipairs(kind) do if name == mine then return true end end
        return false
    end
    if not item or not instanceof then return kind == "other" end
    if kind == "other" then return Catalog.kindOf(item) == "other" end
    local class = classForKind[kind]
    if class then return instanceof(item, class) end
    if not instanceof(item, "HandWeapon") then return false end
    if kind == "firearm" then return not not call(item, "isRanged") end
    return weaponKind(item) == kind
end

-- Text -------------------------------------------------------------------

local function trim(text) return (text:gsub("(%.%d-)0+$", "%1"):gsub("%.$", "")) end

-- A number as people read it: whole when large, two figures after the point when small.
function Catalog.number(value)
    local size = math.abs(value)
    if size >= 100 or value == math.floor(value) then return tostring(math.floor(value + 0.5)) end
    if size >= 10 then return trim(string.format("%.1f", value)) end
    return trim(string.format("%.2f", value))
end

-- A span of minutes as a clock reads it: "45 min", "12h 50m".
-- A day and more read in days and whole hours, as the user's mods show them:
-- "4d 23h" for 4 days 23 hours 59 minutes, counted down as AllInfo counts.
function Catalog.days(minutes)
    local hours = math.floor(math.floor(minutes + 1e-6) / 60)
    local d, h = math.floor(hours / 24), hours % 24
    if h == 0 then return d .. (d == 1 and " day" or " days") end
    return d .. "d " .. h .. "h"
end

-- Whole minutes, rounded down as the user's mods count them (AllInfo, Second
-- Nature): 7.5 minutes reads "7 min".
function Catalog.clock(minutes)
    if minutes < 1 then return Catalog.number(minutes) .. " min" end
    local total = math.floor(minutes + 1e-6)
    local h, m = math.floor(total / 60), total % 60
    if h == 0 then return m .. " min" end
    if m == 0 then return h .. "h" end
    return h .. "h " .. m .. "m"
end

local units = {
    tiles = function(v) return Catalog.number(v) .. " tiles" end,
    share = function(v)
        local p = v * 100
        if math.abs(p) >= 10 or p == math.floor(p) then return tostring(math.floor(p + 0.5)) .. "%" end
        return trim(string.format("%.2f", p)) .. "%"
    end,
    percent = function(v) return Catalog.number(v) .. "%" end,
    times = function(v) return "x" .. Catalog.number(v) end,
    hits = function(v) return Catalog.number(v) .. (v == 1 and " hit" or " hits") end,
    minutes = function(v)
        if v >= 24 * 60 then return Catalog.days(v) end
        return Catalog.clock(v)
    end,
    hours = function(v)
        if v >= 24 then return Catalog.days(v * 60) end
        return Catalog.clock(v * 60)
    end,
    days = function(v) return Catalog.number(v) .. (v == 1 and " day" or " days") end,
    seconds = function(v) return Catalog.number(v) .. " s" end,
    weight = function(v) return Catalog.number(v) end,
    whole = function(v) return tostring(math.floor(v + 0.5)) end,
    level = function(v) return tostring(math.floor(v + 0.5)) end,
}

function Catalog.format(value, unit)
    if type(value) ~= "number" then return tostring(value) end
    local format = units[unit]
    return format and format(value) or Catalog.number(value)
end

function Catalog.name(item)
    local name = call(item, "getDisplayName") or call(item, "getName") or "?"
    return tostring(name)
end

-- The game's own words when it has them.
local function text(key, fallback)
    local found = getTextOrNull and getTextOrNull(key) or nil
    return found or fallback
end
Catalog.text = text

-- Units whose change reads better as an amount than as a share: "+8 pellets",
-- "+22 tiles range", not "+800%".
local ABSOLUTE = { whole = true, tiles = true, share = true, percent = true, hits = true, seconds = true,
    level = true, days = true, hours = true, minutes = true }

-- What the summary says about one change: "+38% damage", "2 fewer hits to fell a tree".
function Catalog.phrase(stat, mine, other, gain)
    if stat.phrase then return stat.phrase(mine, other, gain) end
    local short = stat.short or (type(stat.label) == "string" and stat.label:lower()) or tostring(stat.id)
    if type(mine) ~= "number" or type(other) ~= "number" then return short end
    -- A part's numbers are added to the gun's, so their change is an amount too.
    if other ~= 0 and mine ~= 0 and not ABSOLUTE[stat.unit] and not stat.signed then
        local change = (mine - other) / math.abs(other) * 100
        return (change > 0 and "+" or "-") .. tostring(math.floor(math.abs(change) + 0.5)) .. "% " .. short
    end
    local change = mine - other
    return (change > 0 and "+" or "-") .. Catalog.format(math.abs(change), stat.unit) .. " " .. short
end

function Catalog.combine(stat, sofar, value)
    if sofar == nil then return value end
    if type(sofar) ~= "number" or type(value) ~= "number" then return sofar end
    if stat.combine == "max" then return math.max(sofar, value) end
    if stat.combine == "min" then return math.min(sofar, value) end
    if stat.combine == "offset" then return sofar + value - 1 end
    if stat.combine == "product" then return sofar * value end
    return sofar + value
end

-- What the stats are read for: the character, with what it knows cached.
function Catalog.context(chr, item)
    local ctx = { chr = chr, item = item, perks = {} }
    function ctx.perk(name)
        if ctx.perks[name] == nil then
            local perk = Perks and Perks[name] or nil
            ctx.perks[name] = (chr and perk and number(call(chr, "getPerkLevel", perk))) or 0
        end
        return ctx.perks[name]
    end
    return ctx
end

local function add(stat)
    stat.id = stat.id or (#Catalog.stats + 1)
    Catalog.stats[#Catalog.stats + 1] = stat
    return stat
end
Catalog.add = add

local function getter(method, ...)
    local args = { ... }
    return function(item) return number(call(item, method, unpack(args))) end
end
Catalog.getter = getter

local weaponKinds = { "melee", "firearm", "explosive", "rod" }
local fightingKinds = { "melee", "firearm", "explosive" }
-- A rod gets a combat row only while AllInfo shows its combat block for
-- fishing gear (HideFishingCombat off) and that row's own option.
local function meleeOr(option, also)
    return function(item)
        return Catalog.kindOf(item) == "melee" or (F.fishingCombatShown(item, option) and (not also or also(item)))
    end
end
-- AllInfo gives critical damage only to a weapon that can crit.
local function canCrit(item) return (number(call(item, "getCriticalChance")) or 0) > 0 end
local function allInfoMelee(option)
    return function(item) return F.showMeleeCombat(item, option) end
end

local function allInfoValue(option, read)
    return function(item, ctx)
        if F.allInfo(option) then return read(item, ctx) end
    end
end

local function rounded(value, decimals)
    local scale = 10 ^ decimals
    return math.floor(value * scale + 0.5) / scale
end

local function allInfoDelta(decimals, higherIsBetter, suffix)
    return function(mine, other)
        if not F.allInfo("ShowDeltas") then return nil end
        local change = rounded(mine - other, decimals)
        if change == 0 then return nil end
        local good = (change > 0) == higherIsBetter
        return (change > 0 and "+" or "") .. tostring(change) .. suffix, good and 1 or -1
    end
end

-- Melee ------------------------------------------------------------------

local MELEE, TOOL, DURABILITY = "Combat", "Work", "Durability"
-- Rows every weapon has sit with what kind of weapon it is.
local function weaponGroup(item)
    local kind = Catalog.kindOf(item)
    return kind == "firearm" and "Shooting" or kind == "explosive" and "Blast" or MELEE
end

add { id = "skill", group = weaponGroup, kind = fightingKinds, label = "Weapon skill", value = F.weaponSkill }
add { id = "weaponCategory", group = MELEE, kind = allInfoMelee("WpnCategory"), label = "Weapon type",
    value = F.scriptWeaponType, minor = true }
add { id = "yourDamage", group = MELEE, kind = "melee", label = "Your hit power", short = "hit power",
    value = F.yourDamage, better = 1, bar = true, weight = 10 }
add { id = "damage", group = weaponGroup, kind = weaponKinds, label = text("Tooltip_weapon_Damage", "Damage"), short = "weapon damage",
    value = F.damage, text = F.damageText, better = 1, neutral = 0 }
local function critText(value, item, assumption)
    return F.alwaysCrits(item) and "Always" or Catalog.format(value, "share") .. " (" .. assumption .. ")"
end
local function critTone(_, item) return F.alwaysCrits(item) and "good" or nil end
add { id = "critChance", group = MELEE, kind = "melee", label = "Critical chance", short = "crit chance",
    value = F.critChance, unit = "share", better = 1, weight = 4,
    text = function(v, item, ctx) return critText(v, item, "from front, full swing, " .. F.weaponGrip(item, ctx)) end,
    tone = critTone }
add { id = "meleeBaseCrit", group = MELEE, kind = allInfoMelee("WpnCrit"), label = "Base critical chance",
    value = F.baseCrit, unit = "share", neutral = 0, minor = true }
add { id = "scriptCrit", group = MELEE, kind = allInfoMelee("WpnCrit"), label = "Critical chance (AllInfo)",
    value = F.scriptCritChance, text = function(v) return tostring(rounded(v, 1)) .. "%" end,
    diff = allInfoDelta(1, true, "%"), highlightDelta = true, minor = true }
add { id = "critMultiplier", group = MELEE, kind = meleeOr("WpnCritDmg", canCrit), label = "Critical damage", short = "crit damage",
    value = F.critMultiplier, unit = "times", better = 1, weight = 2 }
add { id = "swing", group = MELEE, kind = allInfoMelee("WpnSwing"), label = "Swing", value = F.weaponSwing, minor = true }
add { id = "swingAnimation", group = MELEE, kind = "melee", label = "Swing animation (debug)",
    value = F.weaponSwingAnimation, minor = true }
add { id = "swingSpeed", group = MELEE, kind = "melee", label = "Swing speed", short = "swing speed",
    value = F.swingSpeed, unit = "times", better = 1, weight = 6,
    text = function(v, item) return Catalog.format(v, "times") ..
        (call(item, "isTwoHandWeapon") and " (both hands, rested)" or " (rested)") end }
add { id = "relativeSwingSpeed", group = MELEE, kind = allInfoMelee("WpnSpeed"), label = "Speed vs untrained",
    value = F.swingSpeedRatio, unit = "share", minor = true }
add { id = "reach", group = MELEE, kind = meleeOr("WpnReach"), label = text("Tooltip_weapon_Range", "Range"), short = "reach",
    value = F.weaponReach, unit = "tiles", better = 1, neutral = 0, weight = 4 }
add { id = "targets", group = weaponGroup, kind = fightingKinds,
    label = function(item) return Catalog.is(item, "firearm") and "Max targets per shot" or "Targets per swing" end,
    short = "targets", value = getter("getMaxHitCount"), unit = "whole", better = 1, neutral = 1, weight = 3 }
add { id = "knockback", group = MELEE, kind = "melee", label = "Knockback", short = "knockback",
    value = getter("getPushBackMod"), unit = "times", better = 1, neutral = 1, weight = 1 }
add { id = "knockdown", group = MELEE, kind = "melee", label = "Knockdown", short = "knockdown",
    value = getter("getKnockdownMod"), unit = "times", better = 1, neutral = 1, weight = 1 }
add { id = "endurance", group = MELEE, kind = "melee", label = "Stamina per hit", short = "stamina per hit",
    value = F.endurance, better = -1, weight = 3,
    text = function(v) return string.format("%.2f%%", v * 100) end,
    deltaText = function(change) return (change > 0 and "+" or "-") .. string.format("%.2f%%", math.abs(change) * 100) end }
add { id = "muscleStrain", group = MELEE, kind = "melee", label = "Arm strain per hit", short = "arm strain",
    value = F.muscleStrain, better = -1, weight = 2,
    neutral = 0,
    text = function(v, item, ctx) return string.format("%.2f%% (1 target, %s)", v * 100, F.weaponGrip(item, ctx)) end,
    deltaText = function(change) return (change > 0 and "+" or "-") .. string.format("%.2f%%", math.abs(change) * 100) end }
add { id = "bothHandsStrain", group = MELEE, kind = allInfoMelee("WpnStrain"), label = "Arm strain per hit (AllInfo)",
    value = F.bothHandsStrain, text = function(v) return string.format("%.2f%% (1 target, both hands)", v * 100) end, minor = true }
add { id = "noise", group = MELEE, kind = "melee", label = "Heard from", short = "noise",
    value = getter("getSoundRadius"), unit = "tiles", better = -1, neutral = 0, weight = 2 }

add { id = "treeHits", group = TOOL, kind = "melee", label = "Hits to fell a tree", short = "hits to fell a tree",
    value = F.treeHits, text = F.treeHitsText, better = -1, weight = 5,
    phrase = function(mine, other) return F.fewer(mine, other, "hit", "to fell a tree") end }
add { id = "doorHits", group = TOOL, kind = "melee", label = "Hits to break a door", short = "hits to break a door",
    value = F.doorHits, unit = "whole", better = -1, weight = 3,
    phrase = function(mine, other) return F.fewer(mine, other, "hit", "to break a door") end }

-- A weapon with a head wears its handle and its head apart; the game calls
-- the first its handle then (Tooltip_weapon_HandleCondition).
local function headed(item) return F.headCondition(item) ~= nil end
local function handle(withHead, without) return function(item) return headed(item) and withHead or without end end
add { id = "condition", group = DURABILITY, kind = weaponKinds, short = "condition",
    label = handle(text("Tooltip_weapon_HandleCondition", "Handle condition"), text("Tooltip_weapon_Condition", "Condition")),
    value = F.condition, text = F.conditionText, better = 1, bar = F.conditionMax, always = true, health = true }
add { id = "conditionChance", group = DURABILITY, kind = meleeOr("WpnLoss"), short = "wear per hit",
    label = handle("Handle wear per hit", "Wear per hit"), value = F.wearChance, unit = "share", better = -1, weight = 4 }
add { id = "hitsLeft", group = DURABILITY, kind = meleeOr("WpnHits"), short = "hits left",
    label = handle("Hits until the handle breaks", "Hits until broken"), value = F.hitsLeft, unit = "whole", better = 1, weight = 5 }
add { id = "headCondition", group = DURABILITY, kind = weaponKinds, label = text("Tooltip_weapon_HeadCondition", "Head condition"), short = "head condition",
    value = F.headCondition, text = F.headConditionText, better = 1, always = true, health = true,
    bar = function(item) return F.number(F.call(item, "getHeadConditionMax")) end }
add { id = "headWear", group = DURABILITY, kind = "melee", label = "Head wear per hit", short = "head wear per hit",
    value = F.headWearChance, unit = "share", better = -1, weight = 2 }
add { id = "headHitsLeft", group = DURABILITY, kind = "melee", label = "Hits until head wears out", short = "head hits left",
    value = F.headHitsLeft, unit = "whole", better = 1, weight = 3 }
add { id = "sharpness", group = DURABILITY, kind = weaponKinds, label = text("Tooltip_weapon_Sharpness", "Sharpness"),
    value = F.sharpness, unit = "share", better = 1, bar = 1, weight = 3, health = true }
add { id = "sharpnessCap", group = DURABILITY, kind = allInfoMelee("WpnSharp"), label = "Can sharpen to",
    value = F.sharpnessCap, unit = "share", minor = true }
local function repairCount(v) return v .. (v == 1 and " time" or " times") end
add { id = "repaired", group = DURABILITY, kind = weaponKinds,
    label = function(item)
        if call(item, "hasTimesHeadRepaired") then return text("Tooltip_handle_Repaired", "Handle repaired") end
        return text("Tooltip_weapon_Repaired", "Repaired")
    end,
    value = F.repaired, text = repairCount, better = -1, neutral = 0, minor = true }
add { id = "headRepaired", group = DURABILITY, kind = weaponKinds, label = text("Tooltip_head_Repaired", "Head repaired"),
    value = F.headRepairs, text = repairCount, better = -1, neutral = 0, minor = true }
add { id = "weaponBlood", group = DURABILITY, kind = weaponKinds, label = text("Tooltip_clothing_bloody", "Bloody"),
    value = F.weaponBlood, unit = "share", bar = 1, minor = true }
add { id = "maxExertion", group = weaponGroup, kind = weaponKinds, label = "Max exertion",
    value = function(item) if call(item, "isCantAttackWithLowestEndurance") then return "Unusable" end end,
    tone = function() return "bad" end }
add { id = "maintenanceXP", group = weaponGroup, kind = weaponKinds, label = "Maintenance XP",
    value = function(item)
        if ItemTag and ItemTag.NO_MAINTENANCE_XP and call(item, "hasTag", ItemTag.NO_MAINTENANCE_XP) then return "None" end
    end, minor = true }

-- Firearms ---------------------------------------------------------------

local GUN = "Shooting"

local function gunBase(id, label, option, method, decimals, higherIsBetter, suffix)
    local read = getter(method)
    add { id = id, group = GUN, kind = "firearm", label = label, minor = true,
        pair = function(item, _, others)
            if not F.allInfo(option) then return nil end
            local value = read(item)
            if not value or value <= 0 then return nil end
            local other = others[1]
            return value, Catalog.is(other, "firearm") and read(other) or nil
        end,
        text = function(v) return tostring(rounded(v, decimals)) .. suffix end,
        diff = allInfoDelta(decimals, higherIsBetter, suffix), highlightDelta = true }
end

add { id = "hitChance", group = GUN, kind = "firearm", label = "Hit chance at best range", short = "hit chance",
    value = F.hitChance, unit = "percent", better = 1, weight = 8, bar = 100,
    text = function(v) return Catalog.format(v, "percent") .. " (standing still, calm, well lit)" end }
gunBase("baseHitChance", "Base hit chance", "GunHitChance", "getHitChance", 0, true, "%")
add { id = "gunCrit", group = GUN, kind = "firearm", label = "Critical chance", short = "crit chance",
    value = F.gunCrit, unit = "share", better = 1, weight = 4,
    text = function(v, item) return critText(v, item, "best range, standing still") end, tone = critTone }
gunBase("gunBaseCrit", "Base critical chance", "GunCrit", "getCriticalChance", 1, true, "%")
add { id = "sights", group = GUN, kind = "firearm", label = "Best range", short = "best range",
    value = function(item, ctx) local _, high = F.sightRange(item, ctx); return high end, text = F.sightText, better = 1, weight = 3 }
add { id = "gunRange", group = GUN, kind = "firearm", label = "Your range", short = "range",
    value = F.gunRange, unit = "tiles", better = 1, weight = 5 }
gunBase("gunBaseRange", "Base range", "GunRange", "getMaxRange", 1, true, " tiles")
add { id = "fireMode", group = GUN, kind = weaponKinds, label = text("Tooltip_item_FireMode", "Fire mode"), value = F.fireMode, always = true }
-- What is in it now is not a reason to prefer one gun; what a load holds is.
add { id = "ammo", group = GUN, kind = weaponKinds, label = text("Tooltip_weapon_Ammo", "Ammo"),
    value = F.ammo, text = F.ammoText, always = true, diff = function() return nil, 0 end,
    tone = function(v) return v <= 0 and "warn" or nil end }
add { id = "clipCapacity", group = GUN, kind = "firearm", label = "Clip capacity (AllInfo)", always = true,
    value = allInfoValue("GunClip", function(item)
        local clip = number(call(item, "getClipSize"))
        if not clip or clip <= 0 or clip == call(item, "getMaxAmmo") then return nil end
        local count = number(call(item, "getCurrentAmmoCount"))
        if count then return count .. " / " .. clip end
    end), minor = true }
local function chamberWarning(item)
    return not call(item, "isJammed") and call(item, "haveChamber") and not call(item, "isRoundChambered")
        and (number(call(item, "getCurrentAmmoCount")) or 0) > 0
end
add { id = "chamber", group = GUN, kind = weaponKinds, label = "Chamber", always = true,
    value = function(item)
        if call(item, "isRoundChambered") then return "1 live round" end
        if not chamberWarning(item) then return nil end
        if call(item, "isSpentRoundChambered") then
            return text("Tooltip_weapon_SpentRoundChambered", "Spent round in chamber. Rack it.")
        end
        return text("Tooltip_weapon_NoRoundChambered", "No round in chamber. Rack it.")
    end, tone = function(_, item) if not call(item, "isRoundChambered") then return "bad" end end }
add { id = "jammed", group = GUN, kind = weaponKinds, label = "Action", always = true,
    value = function(item) if call(item, "isJammed") then return text("Tooltip_weapon_Jammed", "Jammed") end end,
    tone = function() return "bad" end }
add { id = "spentRounds", group = GUN, kind = weaponKinds, label = text("Tooltip_weapon_SpentRounds", "Spent rounds"), always = true,
    value = function(item)
        if not call(item, "isJammed") and not chamberWarning(item) then return number(call(item, "getSpentRoundCount")) end
    end,
    neutral = 0, text = F.ammoText, diff = function() return nil, 0 end, tone = function() return "bad" end }
add { id = "magazineState", group = GUN, kind = weaponKinds, label = "Magazine", always = true,
    value = function(item)
        if not F.magazineName(item) then return nil end
        local inserted = call(item, "isContainsClip")
        if inserted == nil then return nil end
        return inserted and "Inserted" or "Missing"
    end, tone = function(v) return v == "Missing" and "bad" or nil end }
add { id = "gunCapacity", group = GUN, kind = "firearm", label = "Rounds per load", short = "rounds per load",
    value = F.gunCapacity, unit = "whole", better = 1, weight = 2 }
add { id = "rounds", group = GUN, kind = weaponKinds, label = "Fires", always = true,
    value = function(item)
        local ammo = F.liveAmmoName(item)
        local magazine = F.magazineName(item)
        local readsAmmo, readsMagazine = has(item, "getAmmoType"), has(item, "getMagazineType")
        if not readsAmmo or not readsMagazine then
            local gun = Links.gun(item)
            if gun then
                if not readsAmmo and gun.rounds then ammo = Links.name(gun.rounds) end
                if not readsMagazine and gun.magazine then magazine = Links.name(gun.magazine) end
            end
        end
        if ammo and magazine then return ammo .. " from a " .. magazine end
        return ammo or magazine
    end }
-- Every part it takes, one a line, those on it first and marked.
add { id = "gunParts", group = GUN, kind = "firearm", label = "Takes", always = true, list = true,
    empty = function(v) return #v == 0 end,
    value = function(item)
        local parts = Links.parts(item)
        if not parts or #parts == 0 then return nil end
        local on, off = {}, {}
        for _, part in ipairs(parts) do
            if part.on then on[#on + 1] = { text = part.name .. " (on)", tone = "good" }
            else off[#off + 1] = { text = part.name } end
        end
        for _, entry in ipairs(off) do on[#on + 1] = entry end
        return on
    end }
add { id = "mountedParts", group = GUN, kind = weaponKinds, label = "Mounted", always = true, list = true,
    value = function(item)
        local parts = call(item, "getAllWeaponParts")
        if not parts or parts:size() == 0 then return nil end
        local rows = {}
        for index = 0, parts:size() - 1 do
            local part = parts:get(index)
            local slot = F.partSlot(part)
            local name = call(part, "getName") or Catalog.name(part)
            local battery = F.partBattery(part)
            local charge = battery and " (" .. Catalog.format(battery, "share") .. " battery)" or ""
            rows[#rows + 1] = { text = (slot and slot .. ": " or "") .. name .. charge }
        end
        return rows
    end }
add { id = "projectiles", group = GUN, kind = "firearm", label = "Pellets per shot", short = "pellets",
    value = getter("getProjectileCount"), unit = "whole", better = 1, neutral = 1, weight = 3 }
add { id = "aimTime", group = GUN, kind = "firearm", label = "Aiming time", short = "aiming time",
    value = F.aimingTime, unit = "seconds", better = -1, weight = 3 }
add { id = "reloadSpeed", group = GUN, kind = "firearm", label = "Your reload speed", short = "reload speed",
    value = F.reloadSpeed, unit = "times", better = 1, weight = 2,
    text = function(v) return Catalog.format(v, "times") .. " (main hand)" end }
local function reloadEstimateText(v) return Catalog.format(v, "seconds") .. " (server animation est., main hand)" end
for _, operation in ipairs({
    { "insertMagazineTime", "Insert magazine", function(item, ctx) return F.magazineTime(item, ctx, 1.5) end },
    { "ejectMagazineTime", "Eject magazine", function(item, ctx) return F.magazineTime(item, ctx, 1.2) end },
    { "loadRoundTime", "Load one round", function(item, ctx) if not F.loadsAllRounds(item) then return F.loadRoundTime(item, ctx) end end },
    { "rackTime", "Rack", F.rackTime },
}) do
    add { id = operation[1], group = GUN, kind = "firearm", label = operation[2], value = operation[3],
        unit = "seconds", better = -1, minor = true, text = reloadEstimateText }
end
add { id = "loadRoundsTime", group = GUN, kind = "firearm", label = F.loadRoundsLabel,
    value = function(item, ctx) if F.loadsAllRounds(item) then return F.loadRoundTime(item, ctx) end end,
    diff = function() return nil, 0 end, minor = true, text = reloadEstimateText }
add { id = "recoil", group = GUN, kind = "firearm", label = "Recoil delay", short = "recoil",
    value = F.recoilDelay, unit = "seconds", better = -1, weight = 2 }
add { id = "jam", group = GUN, kind = "firearm", label = "Jam chance", short = "jam chance",
    value = F.jamChance, unit = "share", better = -1, neutral = 0, weight = 3 }
add { id = "shotWear", group = DURABILITY, kind = "firearm", label = "Wear per shot",
    value = F.shotWear, unit = "share", better = -1 }
-- AllInfo's figure, which counts Maintenance, beside the game's own roll above.
add { id = "gunConditionLoss", group = DURABILITY, kind = "firearm", label = "Condition loss (AllInfo)", minor = true,
    value = function(item, ctx) return F.allInfo("GunLoss") and F.gunConditionLoss(item, ctx) or nil end,
    -- AllInfo.compareTo: the main hand only, and only with ShowDeltas on, even for a gun held in the other hand.
    compare = false,
    versus = function(item, ctx)
        if not F.allInfo("ShowDeltas") or call(ctx.chr, "isPrimaryHandItem", item) == true then return nil end
        local other = call(ctx.chr, "getPrimaryHandItem")
        if other == item or not Catalog.is(other, "firearm") then return nil end
        return F.gunConditionLoss(other, Catalog.context(ctx.chr, other))
    end,
    text = function(v) return tostring(rounded(v, 2)) .. "%" end,
    diff = allInfoDelta(2, false, "%"), highlightDelta = true }
add { id = "gunNoise", group = GUN, kind = "firearm", label = "Heard from outdoors", short = "noise",
    value = F.gunNoise, unit = "tiles", better = -1, weight = 2 }
gunBase("gunBaseNoise", "Base noise radius", "GunNoise", "getSoundRadius", 0, false, " tiles")
add { id = "stopPower", group = GUN, kind = "firearm", label = "Stopping power", short = "stopping power",
    value = getter("getStopPower"), better = 1, neutral = 0, weight = 2 }

-- Rounds, magazines and parts: the guns they go with.
local function notWeapon(item) return not (instanceof and instanceof(item, "HandWeapon")) end
add { id = "ammoCount", group = GUN, kind = notWeapon, label = text("Tooltip_weapon_AmmoCount", "Ammo count"),
    value = F.ammo, text = F.ammoText, always = true, diff = function() return nil, 0 end }
add { id = "liveAmmoType", group = GUN, kind = notWeapon, label = text("ContextMenu_AmmoType", "Ammo type"),
    value = F.liveAmmoName }
add { id = "gunType", group = GUN, label = text("ContextMenu_GunType", "Gun type"), value = function(item)
    local kind = call(item, "getGunTypeString")
    return kind and kind ~= "" and kind or nil
end }
add { id = "magazineRounds", group = GUN, label = "Holds",
    value = function(item)
        if call(item, "getAmmoType") then return nil end
        local rounds = Links.magazineRounds(item)
        return rounds and Links.name(rounds) or nil
    end }
-- The guns a round, magazine or part goes with, one a line, those in your
-- hands first and marked.
add { id = "usedBy", group = GUN, kind = function(item) return not Catalog.is(item, "firearm") end,
    label = "Fits", always = true, list = true, empty = function(v) return #v == 0 end,
    value = function(item, ctx)
        local users
        local mounts = Catalog.is(item, "part") and call(item, "getMountOn")
        if mounts then
            users = {}
            for index = 0, mounts:size() - 1 do users[#users + 1] = Links.name(mounts:get(index)) end
        else users = Links.users(item) end
        if not users then return nil end
        local held = {}
        for _, gun in ipairs(F.heldGuns(ctx and ctx.chr)) do
            if F.fits(item, gun) then held[Links.name(call(gun, "getFullType") or "")] = true end
        end
        local mine, rest = {}, {}
        for _, name in ipairs(users) do
            if held[name] then mine[#mine + 1] = { text = name .. " (yours)", tone = "good" } else rest[#rest + 1] = { text = name } end
        end
        for _, entry in ipairs(rest) do mine[#mine + 1] = entry end
        return mine
    end }

-- Explosives -------------------------------------------------------------

local BLAST = "Blast"
add { id = "explosionPower", group = BLAST, kind = "explosive", label = "Blast power", value = getter("getExplosionPower"), better = 1, neutral = 0 }
add { id = "explosionRange", group = BLAST, kind = "explosive", label = "Blast radius", value = getter("getExplosionRange"), unit = "tiles", better = 1, neutral = 0 }
add { id = "fireRange", group = BLAST, kind = "explosive", label = "Fire radius", value = getter("getFireRange"), unit = "tiles", better = 1, neutral = 0 }
add { id = "smokeRange", group = BLAST, kind = "explosive", label = "Smoke radius", value = getter("getSmokeRange"), unit = "tiles", neutral = 0 }
add { id = "noiseRange", group = BLAST, kind = "explosive", label = "Noise radius", value = getter("getNoiseRange"), unit = "tiles", neutral = 0 }

-- Weapon parts -----------------------------------------------------------

local PART = "On a gun"
add { id = "partSlot", group = PART, kind = "part", label = text("Tooltip_weapon_Type", "Type"), value = F.partSlot, always = true }
add { id = "partBattery", group = PART, kind = "part", label = "Battery remaining",
    value = F.partBattery, unit = "share", bar = 1, health = true }
for _, part in ipairs({
    { "getDamage", "Damage", 1 }, { "getMaxRange", "Range", 1, "tiles" }, { "getHitChance", "Hit chance", 1, "percent" },
    { "getAimingTime", "Aiming time", -1, "seconds", F.partAimingTime }, { "getReloadTime", "Reload time", -1 },
    { "getRecoilDelay", "Recoil delay", -1, "seconds", F.partRecoilDelay },
    { "getClipSize", "Rounds", 1, "whole" }, { "getSpreadModifier", "Spread", -1 }, { "getWeightModifier", "Weight", -1 },
    { "getLowLightBonus", "Low light", 1 }, { "getMaxSightRange", "Sight range", 1, "tiles" }, { "getMinSightRange", "Close sight range", -1, "tiles" },
    { "getAngle", "Arc", 1 },
}) do
    add { id = "part" .. part[1], group = PART, kind = "part", label = part[2], value = part[5] or getter(part[1]), better = part[3],
        unit = part[4], neutral = 0, zero = 0, signed = true, short = part[2]:lower(), weight = 2,
        text = function(v) return (v > 0 and "+" or "") .. Catalog.format(v, part[4]) end }
end

-- Clothing ---------------------------------------------------------------

local WORN, PROTECT = "Wearing", "Protection"

-- Each body part the item covers: bite / scratch, now and with it on. A
-- pair of parts shows its weaker side.
local function defenseText(v) return math.floor(v.bite + 0.5) .. " / " .. math.floor(v.scratch + 0.5) end
local function signed(n) n = math.floor(n + 0.5); return (n > 0 and "+" or n < 0 and "-" or "") .. math.abs(n) end
for _, body in ipairs({
    { "head", "Head", { "Head" } }, { "neck", "Neck", { "Neck" } }, { "torsoUpper", "Upper torso", { "Torso_Upper" } },
    { "torsoLower", "Lower torso", { "Torso_Lower" } }, { "back", "Back", { "Back" } },
    { "upperArms", "Upper arms", { "UpperArm_L", "UpperArm_R" } }, { "forearms", "Forearms", { "ForeArm_L", "ForeArm_R" } },
    { "hands", "Hands", { "Hand_L", "Hand_R" } }, { "groin", "Groin", { "Groin" } },
    { "thighs", "Thighs", { "UpperLeg_L", "UpperLeg_R" } }, { "shins", "Shins", { "LowerLeg_L", "LowerLeg_R" } },
    { "feet", "Feet", { "Foot_L", "Foot_R" } },
}) do
    add { id = "defense_" .. body[1], group = PROTECT .. " (bite / scratch)", kind = "clothing", label = body[2],
        pair = function(item, ctx, others)
            local after, before = nil, nil
            for _, name in ipairs(body[3]) do
                local part = BloodBodyPartType and BloodBodyPartType[name]
                local a, b = F.partDefense(item, ctx, others, part)
                if a then
                    after = after and { bite = math.min(after.bite, a.bite), scratch = math.min(after.scratch, a.scratch) } or a
                    before = before and { bite = math.min(before.bite, b.bite), scratch = math.min(before.scratch, b.scratch) } or b
                end
            end
            return after, before
        end,
        text = defenseText,
        equal = function(a, b) return math.abs(a.bite - b.bite) < 0.5 and math.abs(a.scratch - b.scratch) < 0.5 end,
        diff = function(mine, other)
            local db, ds = mine.bite - other.bite, mine.scratch - other.scratch
            return signed(db) .. " / " .. signed(ds), (db + ds) / 200
        end,
        better = 1, weight = 6,
        phrase = function(mine, other)
            local db, ds = mine.bite - other.bite, mine.scratch - other.scratch
            local word = math.abs(db) >= math.abs(ds) and "bite" or "scratch"
            return signed(math.abs(db) >= math.abs(ds) and db or ds) .. " " .. word .. " on " .. body[2]:lower()
        end }
end
local function truncate(value) return value < 0 and math.ceil(value) or math.floor(value) end
for _, defense in ipairs({
    { "biteDefense", "Bite defense", "getBiteDefense" },
    { "scratchDefense", "Scratch defense", "getScratchDefense" },
    { "bulletDefense", "Bullet defense", "getBulletDefense" },
}) do
    add { id = defense[1], group = "Garment protection", kind = "clothing", label = defense[2], value = getter(defense[3]),
        text = function(value) return truncate(value) .. "%" end,
        deltaText = function(change) return (change > 0 and "+" or "-") .. truncate(math.abs(change)) .. "%" end,
        better = 1, neutral = 0, zero = 0 }
end
add { id = "neck", group = PROTECT, kind = "clothing", label = "Neck protection", value = getter("getNeckProtectionModifier"),
    unit = "times", better = 1, neutral = 1 }
add { id = "corpseSickness", group = PROTECT, kind = "clothing", label = "Corpse sickness defense", value = F.maskDefense,
    unit = "percent", better = 1 }
local function resistancePercent(value) return trim(string.format("%.1f", value * 100)) .. "%" end
add { id = "insulation", group = WORN, kind = "clothing", label = text("Tooltip_item_Insulation", "Insulation"), short = "insulation",
    value = function(item) return F.garmentResistance(item, "getInsulation", "ClothInsulation") end,
    unit = "share", text = resistancePercent, better = 1, weight = 3 }
add { id = "wind", group = WORN, kind = "clothing", label = text("Tooltip_item_Windresist", "Wind resistance"), short = "wind resistance",
    value = function(item) return F.garmentResistance(item, "getWindresistance", "ClothWind") end,
    unit = "share", text = resistancePercent, better = 1, weight = 2 }
add { id = "water", group = WORN, kind = "clothing", label = text("Tooltip_item_Waterresist", "Water resistance"), short = "water resistance",
    value = function(item) return F.garmentResistance(item, "getWaterResistance", "ClothWater") end,
    unit = "share", text = resistancePercent, better = 1, weight = 2 }
local function speedPercent(value)
    local amount = trim(string.format("%.1f", math.abs(value)))
    return (amount == "0" and "" or value < 0 and "-" or "+") .. amount .. "%"
end
add { id = "runSpeed", group = WORN, kind = { "clothing", "bag" }, label = text("Tooltip_RunSpeedModifier", "Run speed"), short = "run speed",
    value = F.wearableRun, unit = "percent", text = speedPercent, deltaText = speedPercent, better = 1, neutral = 0, zero = 0, scale = 100, weight = 5 }
add { id = "combatSpeed", group = WORN, kind = { "clothing", "bag" }, label = text("Tooltip_CombatSpeedModifier", "Combat speed"), short = "combat speed",
    value = F.wearableCombat, unit = "percent", text = speedPercent, deltaText = speedPercent, better = 1, neutral = 0, zero = 0, scale = 100, weight = 5 }
add { id = "discomfort", group = WORN, label = text("Tooltip_item_Discomfort", "Discomfort"), short = "discomfort",
    value = getter("getDiscomfortModifier"), unit = "share", text = resistancePercent,
    better = -1, neutral = 0, zero = 0, signed = true, weight = 2 }
for _, sense in ipairs({
    { "vision", text("Tooltip_item_VisionImpariment", "Vision impairment"), "getVisionModifier" },
    { "hearing", text("Tooltip_item_HearingImpariment", "Hearing impairment"), "getHearingModifier" },
}) do
    add { id = sense[1], group = WORN, label = sense[2], value = getter(sense[3]),
        text = function(value) return Catalog.format((1 - value) * 100, "percent") end,
        tone = function(value) return value < 1 and "bad" or value > 1 and "good" or nil end,
        deltaText = function(change) return speedPercent(-100 * change) end,
        phrase = function(mine, other) return speedPercent((other - mine) * 100) .. " " .. sense[2]:lower() end,
        better = 1, neutral = 1, zero = 1, combine = "product", weight = 3 }
end
-- CombatManager stomps with the worn shoes' power, or half power barefoot, so
-- shoes set against an empty slot compare with 50%.
add { id = "stomp", group = WORN, kind = "clothing", label = "Stomp power", unit = "share", better = 1,
    pair = function(item, ctx, others)
        local mine = F.stompPower(item)
        if not F.isShoe(item) then return mine end
        -- CombatManager reads the SHOES slot itself, not whatever else would come off.
        local worn
        for _, other in ipairs(others) do if F.isShoe(other) then worn = other break end end
        if worn == nil and #others > 0 and ItemBodyLocation then worn = call(ctx.chr, "getWornItem", ItemBodyLocation.SHOES) end
        local before = F.stompAgainst(worn)
        -- A neutral pair set against worn shoes that differ still says what it gives.
        local raw = number(call(item, "getStompPower"))
        if mine == nil and worn ~= nil and before ~= nil and raw ~= nil and raw ~= before then mine = raw end
        return mine, before
    end }
add { id = "fall", group = WORN, kind = "clothing", label = "Chance to trip", value = getter("getChanceToFall"), unit = "percent", better = -1, neutral = 0, zero = 0 }
add { id = "holes", group = DURABILITY, kind = "clothing", label = text("Tooltip_clothing_holes", "Holes"),
    value = getter("getHolesNumber"), unit = "whole", better = -1, neutral = 0 }
add { id = "patches", group = DURABILITY, kind = "clothing", label = "Patches", value = getter("getPatchesNumber"), unit = "whole", neutral = 0 }
add { id = "clothingCondition", group = DURABILITY, kind = { "clothing", "bag" }, label = text("Tooltip_weapon_Condition", "Condition"),
    value = F.wearableCondition,
    text = F.conditionText, better = 1, bar = F.conditionMax, health = true }
for _, state in ipairs({
    { "clothingBlood", text("Tooltip_clothing_bloody", "Bloody"), "getBloodLevel", "bloodLevel" },
    { "clothingDirt", text("Tooltip_clothing_dirty", "Dirty"), "getDirtiness", "dirtyness" },
    { "clothingWetness", text("Tooltip_clothing_wet", "Wet"), "getWetness", "wetness" },
}) do
    add { id = state[1], group = DURABILITY, kind = "clothing", label = state[2], value = getter(state[3]), neutral = 0,
        text = function(value) return math.floor(value + 0.5) .. " / 100" end, bar = 100, minor = true }
    add { id = state[1] .. "Debug", group = "Debug", kind = "clothing", label = state[4],
        value = function(item)
            if F.tooltipDebug() then
                local value = number(call(item, state[3]))
                if value and value ~= 0 then return math.ceil(value) end
            end
        end, minor = true }
end

local BREATHING = "Breathing"
for _, fitting in ipairs({ { "Filter", "Tooltip_NoFilter", "No filter" }, { "Tank", "Tooltip_NoTank", "No tank" } }) do
    local part = fitting[1]
    add { id = part:lower() .. "Fitted", group = BREATHING, kind = "clothing", label = part,
        value = function(item) return F.breathingPart(item, part) end,
        text = function(value) return F.nameOf(value) or text(fitting[2], fitting[3]) end,
        tone = function(value) if value == false then return "bad" end end }
    add { id = part:lower() .. "Charge", group = BREATHING, kind = "clothing", label = part .. " charge",
        value = function(item) return F.breathingCharge(item, part) end,
        unit = "share", bar = 1, health = true, better = 1 }
end
add { id = "filterLife", group = BREATHING, kind = "clothing", label = "Filter life if worn",
    value = function(item, ctx)
        local minutes, corpses, capped = F.filterLife(item, ctx)
        if corpses == 0 then return "Not draining from corpses" end
        if not minutes then return nil end
        local time = minutes == 0 and "0 min" or minutes < 1 and "< 1 min" or Catalog.clock(math.floor(minutes))
        if corpses then return time .. " (" .. corpses .. (capped and "+" or "") .. " corpses)" end
        return time
    end }
add { id = "pillowRest", group = "Sleep", label = "Rest quality", value = F.pillowRest, better = 1, signed = true,
    text = function(value) return "+" .. value .. "% in bed" end }

-- Bags -------------------------------------------------------------------

local CARRY = "Carrying"
add { id = "capacity", group = CARRY, kind = "bag",
    label = function(_, ctx) return ctx.chr and "Your capacity" or "Capacity" end, short = "capacity",
    value = F.capacity, unit = "weight", better = 1, neutral = 0, zero = 0, weight = 8, bar = true }
add { id = "baseCapacity", group = CARRY, kind = "bag", label = "Base capacity",
    value = getter("getCapacity"), unit = "weight", better = 1, minor = true }
add { id = "reduction", group = CARRY, kind = "bag", label = text("Tooltip_container_Weight_Reduction", "Weight reduction"), short = "weight reduction",
    value = getter("getWeightReduction"), unit = "percent", better = 1, neutral = 0, zero = 0, weight = 6 }
add { id = "maxItem", group = CARRY, kind = "bag", label = text("Tooltip_container_Max_Item_Size", "Largest item"),
    value = F.maxItemSize, unit = "weight", better = 1 }
add { id = "carried", group = CARRY, kind = "bag", label = "Weight on you", short = "weight on you",
    value = F.bagCarried, unit = "weight", better = -1, weight = 2 }
add { id = "bagBlood", group = DURABILITY, kind = "bag", label = text("Tooltip_clothing_bloody", "Bloody"),
    value = F.bagBlood, unit = "share", neutral = 0, bar = 1, minor = true }
add { id = "bagContents", group = CARRY, kind = "bag", label = "Contents", value = F.bagContents, list = true,
    equal = function(a, b)
        if #a ~= #b then return false end
        for i, item in ipairs(a) do if item.text ~= b[i].text then return false end end
        return true
    end }
add { id = "lootSenseBagLabel", group = CARRY, kind = "bag", label = "Storage label", value = F.lootSenseBagLabel,
    text = function(v) return v.text end, tone = function(v) return v.tone end,
    equal = function(a, b) return a.text == b.text end }
add { id = "lootSenseBagFavorite", group = CARRY, kind = "bag", label = "Favorite storage", value = F.lootSenseBagFavorite }

-- Food -------------------------------------------------------------------

do
    local EAT, NUTRITION, FRESH, PREP = "Eating", "Nutrition", "Freshness", "Preparation"
    local function food(stat)
        stat.kind = "food"
        add(stat)
    end
    local function fixed(tone) return function() return tone end end
    local function message(key, fallback) return (text(key, fallback):gsub("<br>", " ")) end
    local function wholePoints(value)
        local rounded = math.floor(math.abs(value) + 0.5)
        return value < 0 and -rounded or rounded
    end

    -- Keep the game's visibility even when a small effect rounds to zero.
    for _, effect in ipairs({
        { "hunger", "Tooltip_food_Hunger", "Hunger", F.foodHunger, F.foodPoints, -1 },
        { "thirst", "Tooltip_food_Thirst", "Thirst", getter("getThirstChange"), F.foodPoints, -1 },
        { "foodEndurance", "Tooltip_food_Endurance", "Endurance", getter("getEnduranceChange"), F.foodPoints, 1 },
        { "foodFatigue", "Tooltip_item_Fatigue", "Fatigue", getter("getFatigueChange"), F.foodPoints, -1 },
        { "stress", "Tooltip_food_Stress", "Stress", getter("getStressChange"), F.foodPoints, -1 },
        { "boredom", "Tooltip_food_Boredom", "Boredom", getter("getBoredomChange"), wholePoints, -1 },
        { "unhappiness", "Tooltip_food_Unhappiness", "Unhappiness", getter("getUnhappyChange"), wholePoints, -1 },
        { "sickness", nil, "Sickness", getter("getFoodSicknessChange"), nil, -1 },
        { "pain", nil, "Pain relief", getter("getPainReduction"), nil, 1 },
        { "flu", nil, "Cold relief", getter("getFluReduction"), nil, 1 },
    }) do
        local read, point, better = effect[4], effect[5], effect[6]
        food { id = effect[1], group = EAT, label = effect[2] and text(effect[2], effect[3]) or effect[3], better = better,
            value = function(item, ctx)
                local value = read(item, ctx)
                if value and value ~= 0 then return point and point(value) or value end
            end,
            text = function(value) return (value > 0 and "+" or "") .. Catalog.number(value) end,
            tone = function(value, item, ctx)
                local effectValue = value ~= 0 and value or read(item, ctx)
                if effectValue then return effectValue * better > 0 and "good" or "bad" end
            end,
        }
    end

    local states = {
        Fresh = { "Tooltip_food_Fresh", "good" }, Stale = { "Tooltip_food_Stale", "warn" },
        Rotten = { "Tooltip_food_Rotten", "bad" }, Burnt = { "Tooltip_food_Burnt", "bad" },
        Uncooked = { "Tooltip_food_Uncooked", "dim" }, Cooked = { "Tooltip_food_Cooked", "good" },
        Grilled = { "Tooltip_food_Grilled", "good" }, Toasted = { "Tooltip_food_Toasted", "good" },
    }
    local function stateText(value) return text(states[value][1], value) end
    local function stateTone(value) return states[value][2] end
    food { id = "foodFreshness", group = FRESH, label = "State", value = F.foodFreshness, text = stateText, tone = stateTone }
    food { id = "foodFreshnessBar", group = FRESH, label = "Freshness", minor = true, value = F.foodFreshnessBar,
        bar = 1, health = true, unit = "share" }
    local function foodTime(minutes)
        local estimate = Catalog.format(minutes, "minutes")
        local realTime = F.foodRealTime(minutes)
        return realTime and estimate .. " (" .. realTime .. " real)" or estimate
    end
    food { id = "stale", group = FRESH, label = function(item)
        return call(item, "isFrozen") and "Stale after thawing" or "Stale in"
    end, value = F.staleIn, unit = "hours", text = function(hours) return foodTime(hours * 60) end }
    food { id = "rotten", group = FRESH, label = function(item)
        return call(item, "isFrozen") and "Rotten after thawing" or "Rotten in"
    end, value = F.rottenIn, unit = "hours", text = function(hours) return foodTime(hours * 60) end,
        tone = function(_, item)
            if not call(item, "isFrozen") and F.foodFreshness(item) == "Stale" then return "bad" end
        end }
    food { id = "foodAging", group = FRESH, label = "Aging", value = F.foodAging, tone = fixed("dim") }
    -- Second Nature's own forecast for this item, with the basis it gives:
    -- measured from the item as it ages and cooks, or its first-hover estimate.
    -- LootBox's rows above follow the game's rules instead.
    local function secondTiming(id, label, field, group, tone, minor)
        food { id = id, group = group, label = label .. " (Second Nature)", wrap = true, minor = minor, tone = tone,
            value = function(item, ctx)
                local timing = F.secondNatureTiming(item, ctx)
                return timing and timing[field] or nil
            end }
    end
    secondTiming("secondStale", "Stale in", "stale", FRESH, nil, true)
    secondTiming("secondRotten", "Rotten in", "rotten", FRESH, nil, true)
    secondTiming("secondAging", "Aging", "aging", FRESH, fixed("dim"), true)
    food { id = "foodBaseFresh", group = FRESH, label = "Base time fresh", minor = true,
        value = function(item) return F.foodShelfLife(item, "getOffAge") end, unit = "days" }
    food { id = "foodBaseRot", group = FRESH, label = "Base time to rot", minor = true,
        value = function(item) return F.foodShelfLife(item, "getOffAgeMax") end, unit = "days" }
    food { id = "foodFrozen", group = FRESH, label = "Storage", value = function(item)
        if call(item, "isFrozen") then return text("Tooltip_food_Frozen", "Frozen") end
    end, tone = fixed("accent") }
    food { id = "foodFreezeProgress", group = FRESH, label = function(item)
        if call(item, "isFreezing") then return "Freezing" end
        if call(item, "isThawing") then return "Thawing" end
        return "Freezing progress"
    end, value = F.foodFreezeProgress, text = function(v) return Catalog.format(v, "share") .. " frozen" end, bar = 1 }

    food { id = "foodPreparation", group = PREP, label = "State", value = F.foodPreparation, text = stateText,
        tone = function(value, item)
            local danger = value == "Uncooked" and F.foodRawDanger(item)
            return danger == "raw" and "bad" or danger == "egg" and "warn" or stateTone(value)
        end }
    local function temperature(celsius)
        if Temperature then
            return Temperature.getRoundedDisplayTemperature(celsius) .. Temperature.getTemperaturePostfix()
        end
        return Catalog.number(celsius) .. " C"
    end
    food { id = "foodHeat", group = PREP, label = text("Tooltip_item_Temperature", "Temperature"), minor = true,
        value = function(item)
            local heat = number(call(item, "getHeat"))
            if heat and heat ~= 1 then return heat end
        end, bar = function(item)
            local heat = number(call(item, "getHeat"))
            local fill = F.clamp(math.abs(number(call(item, "getInvHeat")) or 0), 0.25, 1)
            return heat / fill
        end,
        text = function(heat) return heat < 1 and "Chilled" or temperature((heat - 1) * 100) end,
        tone = function(heat) return heat < 1 and "accent" or "warn" end }
    food { id = "foodCookingProgress", group = PREP, label = function(item)
        local _, phase = F.foodCookingProgress(item)
        return phase .. " progress"
    end, value = F.foodCookingProgress, unit = "share", bar = 1,
        tone = function(_, item)
            local _, phase = F.foodCookingProgress(item)
            return phase == "Burning" and "bad" or "good"
        end }
    local function cookText(minutes, item, burning)
        local _, celsius, warmup = F.foodCookEstimate(item, burning)
        if not celsius then return foodTime(minutes) end
        return foodTime(minutes) .. " at " .. temperature(celsius) .. (warmup and " incl. about 4 min warm-up" or "")
    end
    food { id = "cook", group = PREP, label = "Cooked in", unit = "minutes",
        value = function(item) return F.foodCookEstimate(item, false) end,
        text = function(v, item) return cookText(v, item, false) end, wrap = true }
    food { id = "burn", group = PREP, label = "Burnt in", unit = "minutes",
        value = function(item) return F.foodCookEstimate(item, true) end,
        text = function(v, item) return cookText(v, item, true) end, wrap = true,
        tone = function(_, item) if call(item, "isCooked") then return "bad" end end }
    secondTiming("secondCook", "Cooked in", "cook", PREP)
    secondTiming("secondBurn", "Burnt in", "burn", PREP, function(_, item)
        if call(item, "isCooked") then return "bad" end
    end)
    food { id = "foodCookTotal", group = PREP, label = text("Tooltip_food_MinutesToCook", "Minutes to cook"), minor = true,
        value = function(item, ctx)
            if ctx.perk("Cooking") >= 5 and call(item, "isIsCookable") then
                local value = number(call(item, "getMinutesToCook"))
                if value then return F.foodLabelNumber(value) end
            end
        end }

    food { id = "foodFertilized", group = PREP, label = "Egg", value = F.foodFertilized,
        text = function(v)
            local label = text("Tooltip_food_fertilized", "Fertilized")
            return v == true and label or label .. " " .. v
        end }
    for _, detail in ipairs({
        { "foodIngredients", "Ingredients", "getExtraItems" }, { "foodSpices", "Seasoning", "getSpices" },
    }) do
        food { id = detail[1], group = PREP, label = detail[2], wrap = true, minor = true,
            value = function(item) return F.foodContents(item, detail[3]) end }
    end
    -- Food.DoTooltip writes getText("Tooltip_food_" .. milkType): "Cow" for CowMilk.
    food { id = "foodMilkType", group = PREP, label = text("Tooltip_food_MilkType", "Milk type"), minor = true,
        value = function(item)
            local milk = call(item, "getMilkType")
            if milk and milk ~= "" then return text("Tooltip_food_" .. tostring(milk), tostring(milk)) end
        end }
    food { id = "foodDangerRaw", group = EAT, label = "Raw", value = F.foodRawDanger, wrap = true,
        text = function(v)
            if v == "egg" then return message("Tooltip_food_SlightDanger_uncooked", "Can cause illness or nausea if eaten uncooked.") end
            return message("Tooltip_food_Dangerous_uncooked", "Dangerous uncooked.")
        end, tone = fixed("bad") }
    food { id = "foodCookMood", group = EAT, label = "Cooking", wrap = true, tone = fixed("warn"),
        value = function(item)
            if F.foodCookRemovesUnhappiness(item) then return "Removes unhappiness." end
        end }
    food { id = "foodBetterHot", group = EAT, label = "Serving", tone = fixed("warn"),
        value = function(item)
            if (call(item, "isGoodHot") or call(item, "isBadCold")) and (call(item, "getHeat") or 1) < 1.2999999523162842 then
                return message("Tooltip_food_BetterHot", "Better hot.")
            end
        end }
    food { id = "foodMicrowave", group = EAT, label = "Microwave", wrap = true,
        value = function(item)
            if call(item, "isCookedInMicrowave") then return "cooked" end
            if call(item, "isBadInMicrowave") and not call(item, "isCooked") then return "risk" end
        end,
        text = function(v)
            return v == "cooked" and message("Tooltip_food_CookedInMicrowave", "Cooked in microwave.")
                or "Cooking in a microwave adds boredom and unhappiness."
        end, tone = function(v) return v == "risk" and "warn" or "dim" end }
    local function taintedGuidance(oven)
        if oven then return message("Tooltip_item_TaintedWater", "Unsafe for consumption. Sterilize in an oven or over a fire.") end
        return message("Tooltip_item_TaintedWater_Plastic", "Unsafe for consumption. Sterilize in a microwave.")
    end
    -- InventoryItem.DoTooltipEmbedded: metal reads the microwave text, the rest the oven text.
    food { id = "foodTainted", group = EAT, label = "Tainted", wrap = true, tone = fixed("bad"),
        value = function(item)
            if F.foodTainted(item) then return taintedGuidance(call(item, "hasMetal") ~= true) end
        end }
    -- Second Nature's full tooltip replaces the game's and gives the opposite advice.
    food { id = "foodTaintedSecondNature", group = EAT, label = "Tainted (Second Nature)", wrap = true, tone = fixed("bad"),
        value = function(item)
            if F.foodTainted(item) and F.secondNatureFull() then return taintedGuidance(call(item, "hasMetal") == true) end
        end }
    food { id = "foodPoison", group = EAT, label = "Poison", tone = fixed("bad"),
        value = function(item, ctx)
            if call(ctx.chr, "isKnownPoison", item) then return number(call(item, "getPoisonPower")) or "Known" end
        end }

    food { id = "foodLabel", group = NUTRITION, label = "Nutrition label", tone = fixed("warn"),
        value = function(item, ctx)
            local state = F.foodLabel(item, ctx)
            if state == "illiterate" then return text("ContextMenu_Illiterate", "Illiterate") end
            if state == "dark" then return text("ContextMenu_TooDark", "Too dark to read") end
        end }
    for _, nutrient in ipairs({
        { "calories", "Tooltip_food_Calories", "Calories", "getCalories", "NutCalories" },
        { "carbs", "Tooltip_food_Carbs", "Carbohydrates", "getCarbohydrates", "NutCarbs" },
        { "protein", "Tooltip_food_Prots", "Proteins", "getProteins", "NutProteins" },
        { "fat", "Tooltip_food_Fat", "Fat", "getLipids", "NutFat" },
    }) do
        local id, label, read, option = nutrient[1], text(nutrient[2], nutrient[3]), getter(nutrient[4]), nutrient[5]
        food { id = id, group = NUTRITION, label = label, value = function(item, ctx)
            local value = read(item)
            if not value then return nil end
            if F.foodLabel(item, ctx) == "values" then return F.foodLabelNumber(value) end
            if value ~= 0 and F.foodAllInfoNutrition(item, option) then
                local precision = id == "calories" and 1 or 10
                return math.floor(value * precision + 0.5) / precision
            end
        end, text = function(v) return trim(string.format("%.2f", v)) end }
        food { id = id .. "Quality", group = "Nutrition quality", label = label, value = function(item, ctx)
            return F.foodQuality(item, ctx, id, read(item))
        end, text = function(value) return text("Tooltip_NutritionHelper_Level_" .. value, value) end,
            tone = function(_, item, ctx)
                local _, color = F.foodQuality(item, ctx, id, read(item))
                return color
            end }
    end

    local function second(id, label, field, format, tone, group)
        food { id = id, group = group or "If you eat it all", label = label, wrap = true,
            value = function(item, ctx)
                local data = F.secondNatureFood(item, ctx)
                if data then return field(data, item, ctx) end
            end,
            text = format, tone = tone }
    end
    second("foodEnergy", "Energy", function(d) return d.food.calories end,
        function(v) return Catalog.format(v, "whole") .. " kcal" end)
    second("foodStoredEnergy", "Stored energy", function(d)
        if d.before then return Catalog.format(d.before, "whole") .. " to " .. Catalog.format(d.after, "whole") .. " kcal" end
    end)
    local function weightTrend(d)
        if not d.before then return nil end
        if d.after > d.gain then return d.before <= d.gain and "Starts gaining" or "Keeps gaining" end
        if d.after < d.loss then return "Keeps losing" end
        if d.before < d.loss then return "Stops losing" end
        return "Steady"
    end
    second("foodWeightTrend", "Weight", weightTrend, nil, function(value, item, ctx)
        local d = F.secondNatureFood(item, ctx)
        if d.after > d.gain then return d.goal == "more" and "good" or "warn" end
        if d.after < d.loss then return d.goal == "fewer" and "good" or "dim" end
        if value == "Stops losing" then return d.goal == "fewer" and "warn" or "good" end
        return "dim"
    end)
    second("foodStrengthXP", "Strength XP", function(d)
        if d.proteinBonus then return "Reaches the protein bonus" end
        if d.proteinRecovery then return "Ends the low-protein penalty" end
    end, nil, fixed("good"))
    -- Second Nature says the share of energy where the game prints the grams
    -- (a readable label) and the grams where it does not. Its macro colours
    -- fill the bars, as they fill its energy strip.
    for _, macro in ipairs({
        { "carbs", "Carbohydrates", "richCarbs" }, { "fat", "Fat", "richFat" }, { "protein", "Protein", "proteinBonus" },
    }) do
        local kind = macro[1]
        food { id = "foodEnergy" .. kind, group = "Macronutrients", label = macro[2] .. " (Second Nature)", wrap = true,
            value = function(item, ctx)
                local data = F.secondNatureFood(item, ctx)
                if not data then return nil end
                local share = data.food.share and data.food.share[kind]
                local words = (data.labelled and share) and Catalog.format(share * 100, "whole") .. "% of energy"
                    or Catalog.format(data.food[kind], "whole") .. " g"
                return { text = words, share = share, hue = data.hues and data.hues[kind] }
            end,
            text = function(v) return v.text end,
            equal = function(a, b) return a.text == b.text and a.share == b.share end,
            gauge = function(v) if v.share then return { value = v.share, tone = v.hue } end end,
            tone = function(_, item, ctx)
                if F.secondNatureFood(item, ctx)[macro[3]] then return kind == "protein" and "good" or "warn" end
            end }
    end
    local goals = { more = "gaining weight", fewer = "losing weight", protein = "high protein", lowcarb = "low carb", lowfat = "low fat" }
    second("foodDietFit", "Diet goal", function(d)
        local goal = goals[d.goal]
        if goal and math.abs(d.fit) >= 0.15 then return (d.fit > 0 and "Suits " or "Works against ") .. goal end
    end, nil, function(_, item, ctx) return F.secondNatureFood(item, ctx).fit > 0 and "good" or "warn" end)
    second("foodKcalPerHunger", "Calories per hunger point", function(d) return d.density end,
        function(v) return v .. " kcal" end)

    for _, debugRow in ipairs({
        { "Base hunger", "getBaseHunger", F.foodPoints }, { "Age (hours)", "getAge", function(v) return v * 24 end },
        { "Fresh limit (hours)", "getOffAge", function(v) return v * 24 end },
        { "Rot limit (hours)", "getOffAgeMax", function(v) return v * 24 end },
        { "Heat", "getHeat" }, { "Freeze time", "getFreezingTime" }, { "Compost time", "getCompostTime" },
    }) do
        food { id = "foodDebug" .. debugRow[2], group = "Food debug", label = debugRow[1], minor = true,
            value = function(item)
                if not F.foodDebugInfo() then return nil end
                local method = debugRow[2]
                if (method == "getOffAge" or method == "getOffAgeMax") and not F.foodShelfLife(item, "getOffAgeMax") then return nil end
                local value = number(call(item, method))
                if value and debugRow[3] then return debugRow[3](value) end
                return value
            end }
    end
end

-- Fluids -----------------------------------------------------------------

-- The drink effects and the medicine timings are AllInfo's rows: they show
-- only while AllInfo is active and its matching option reads on (F.allInfo).

local LIQUID, FILL, FLUID_DEBUG = "Liquid", "Current fill", "Current fill (debug)"
-- FluidUtil.getAmountFormatted and getFractionFormatted: whole millilitres
-- under a litre, litres to the places the larger number allows from one, and
-- the unit once, written as the translation has it (" L" in English, "L" in
-- Spanish).
local function litreUnit() return text("IGUI_Liter", " L") end
local function millilitreUnit() return text("IGUI_Milliliter", " mL") end
local function fluidAmount(value)
    if value < 1 then return F.fluidMillilitres(value) .. millilitreUnit() end
    return F.fluidLitres(value) .. litreUnit()
end
local function holdsText(v)
    local largest = math.max(v.amount, v.capacity)
    if largest < 1 then
        return F.fluidMillilitres(v.amount) .. " / " .. F.fluidMillilitres(v.capacity) .. millilitreUnit()
    end
    return F.fluidLitres(v.amount, largest) .. " / " .. F.fluidLitres(v.capacity, largest) .. litreUnit()
end

local function sameFluidColor(a, b)
    if a and b then return a.r == b.r and a.g == b.g and a.b == b.b end
    return a == b
end

-- Black and dark liquids need lighter text. The bar uses the live fill colour.
local function fluidTextTone(tone)
    if not tone then return nil end
    local light = 0.2126 * tone.r + 0.7152 * tone.g + 0.0722 * tone.b
    if light >= 0.55 then return tone end
    local mix = (0.55 - light) / (1 - light)
    return { r = tone.r + (1 - tone.r) * mix, g = tone.g + (1 - tone.g) * mix, b = tone.b + (1 - tone.b) * mix }
end

add { id = "fluidContents", group = LIQUID, label = "Contents", list = true,
    value = function(item, ctx)
        local contents = F.fluidContents(item, ctx)
        if not contents then return nil end
        local rows = {}
        for _, part in ipairs(contents) do
            local share = #contents > 1 and " " .. Catalog.format(part.share, "share") or ""
            rows[#rows + 1] = { text = part.name .. share, tone = fluidTextTone(part.tone) }
        end
        return rows
    end,
    equal = function(a, b)
        if #a ~= #b then return false end
        for i, entry in ipairs(a) do
            if entry.text ~= b[i].text or not sameFluidColor(entry.tone, b[i].tone) then return false end
        end
        return true
    end }
add { id = "fluid", group = LIQUID, label = "Holds", value = F.fluidFill,
    text = holdsText,
    equal = function(a, b) return holdsText(a) == holdsText(b) and sameFluidColor(a.tone, b.tone) end,
    gauge = function(v, other)
        if v.capacity <= 0 then return nil end
        local prior = other and other.capacity > 0 and other.amount / other.capacity or nil
        return { value = v.amount / v.capacity, other = prior, tone = v.tone }
    end }
add { id = "fluidTainted", group = LIQUID, label = "Warning",
    value = function(item, ctx)
        if F.fluidTainted(item, ctx) then return text("Tooltip_tainted", "Tainted") end
    end, tone = function() return "bad" end }

local function signedFluid(v)
    return (v > 0 and "+" or "") .. trim(string.format("%.1f", v)) .. "%"
end

for _, spec in ipairs({
    { "DrinkThirst", "getThirstChange", "Thirst", 100 },
    { "DrinkHunger", "getHungerChange", "Hunger", 100 },
    { "DrinkFatigue", "getFatigueChange", "Fatigue", 100 },
    { "DrinkStress", "getStressChange", "Stress", 100 },
    { "DrinkUnhappy", "getUnhappyChange", "Unhappiness", 1 },
    { "DrinkCalories", "getCalories", "Calories", false, " kcal" },
    { "DrinkCarbs", "getCarbohydrates", "Carbohydrates", false, " g" },
    { "DrinkProteins", "getProteins", "Proteins", false, " g" },
    { "DrinkFat", "getLipids", "Fat", false, " g" },
}) do
    local option, getterName, label, scale, suffix = unpack(spec)
    add { id = option, group = FILL, label = label, neutral = 0,
        signed = not not scale, better = scale and -1 or nil,
        value = function(item, ctx)
            local v = F.fluidProperty(item, ctx, getterName)
            if v and v ~= 0 and F.allInfo(option) then return v * (scale or 1) end
        end,
        text = scale and signedFluid or function(v)
            return trim(string.format(suffix == " kcal" and "%.0f" or "%.1f", v)) .. suffix
        end }
end

local function drinkRow(option, get)
    return function(item, ctx)
        local v = get(item, ctx)
        if v ~= nil and F.allInfo(option) then return v end
    end
end

local function fluidPercent(v) return trim(string.format("%.1f", v)) .. "%" end
add { id = "fluidAlcohol", group = FILL, label = "Intoxication (base)",
    value = drinkRow("DrinkAlcohol", F.fluidAlcohol), text = fluidPercent, tone = function() return "bad" end }
add { id = "fluidAlcoholAdjusted", group = FILL, label = "Intoxication (all at once)",
    value = drinkRow("DrinkAlcohol", F.fluidAlcoholAtHunger), text = fluidPercent, tone = function() return "bad" end }
add { id = "fluidPoison", group = FILL, label = "Poison",
    value = drinkRow("DrinkPoison", F.fluidPoison), text = fluidPercent,
    tone = function(v) return v > 0 and "bad" or "good" end }

for _, spec in ipairs({
    { "Thirst", "getThirstChange" }, { "Hunger", "getHungerChange" }, { "Stress", "getStressChange" },
    { "Unhappiness", "getUnhappyChange" }, { "Fatigue", "getFatigueChange" }, { "Calories", "getCalories" },
    { "Carbohydrates", "getCarbohydrates" }, { "Fat", "getLipids" }, { "Proteins", "getProteins" },
    { "Alcohol by volume", "getAlcohol" },
}) do
    local label, getterName = unpack(spec)
    add { id = "fluidDebug" .. getterName, group = FLUID_DEBUG, label = label, minor = true,
        value = function(item, ctx)
            local fluid = F.fluidDebug(item, ctx)
            if not fluid or not fluid:getProperties():hasProperties() then return nil end
            local v = F.fluidProperty(item, ctx, getterName)
            if not v then return nil end
            if getterName == "getAlcohol" then
                local percent = F.fluidAlcoholByVolume(item, ctx)
                return percent and math.floor(percent) .. "%" or nil
            end
            return F.fluidDebugProperty(item, ctx, getterName)
        end }
end
-- FluidContainer.DoTooltip names the amount the poison effect is worked out for.
add { id = "fluidDebugPoison", group = FLUID_DEBUG, minor = true,
    label = function(item, ctx)
        local amount = number(call(F.fluidDebug(item, ctx), "getAmount"))
        return amount and "Poison effect of " .. fluidAmount(amount) or "Poison effect"
    end,
    value = function(item, ctx)
        local fluid = F.fluidDebug(item, ctx)
        if fluid and fluid:isPoisonous() then
            local effect = tostring(fluid:getPoisonEffect())
            return text("Fluid_Poison_" .. effect, effect)
        end
    end }
add { id = "fluidCategories", group = FLUID_DEBUG, label = "Categories", value = F.fluidCategories, wrap = true, minor = true }

-- Reading ----------------------------------------------------------------

local READ = "Reading"

-- AllInfo floors the clock and omits minutes once the estimate reaches a day.
local function readingClock(minutes, item, ctx)
    local total = math.floor(minutes)
    local days, hours, mins = math.floor(total / 1440), math.floor(total / 60) % 24, total % 60
    local parts = {}
    if days > 0 then parts[#parts + 1] = days .. (days == 1 and " day" or " days") end
    if hours > 0 then parts[#parts + 1] = hours .. "h" end
    if mins > 0 and days == 0 then parts[#parts + 1] = mins .. " min" end
    local clock = #parts == 0 and "< 1 min" or table.concat(parts, " ")
    return clock .. " (" .. F.readPosture(item, ctx) .. ")"
end

local function readingListEqual(a, b)
    if #a ~= #b then return false end
    for i, entry in ipairs(a) do
        if entry.text ~= b[i].text then return false end
    end
    return true
end

local function readEffects(method)
    return function(item, ctx) return F.readMood(item, ctx, method) end
end

local function readState(value) return value and "Read" or "Unread" end
local function readStateTone(value) return value and "good" or "dim" end

local function readingSpeedTone(speed)
    if speed == 1 then return nil end
    local core = getCore and getCore()
    local color = call(core, speed > 1 and "getGoodHighlitedColor" or "getBadHighlitedColor")
    if color then return { r = color:getR(), g = color:getG(), b = color:getB() } end
    return speed > 1 and "good" or "bad"
end

add { id = "skillBook", group = READ, kind = "literature", label = "Teaches", value = F.bookSkill }
add { id = "xpBoost", group = READ, kind = "literature", label = "Max book XP boost", value = F.bookMultiplier, unit = "times", minor = true }
add { id = "currentBookBoost", group = READ, kind = "literature", label = "Your XP boost", value = F.currentBookBoost, unit = "times", minor = true }
add { id = "savedBookBoost", group = READ, kind = "literature", label = "XP boost on resuming", value = F.savedBookBoost, unit = "times", minor = true }
add { id = "pages", group = READ, kind = "literature", label = text("Tooltip_literature_Number_of_Pages", "Pages"), value = F.pages, text = F.pagesText }
add { id = "readSpeed", group = READ, kind = "literature", label = "Reading speed", unit = "share", minor = true,
    value = function(item, ctx) if F.readingOption("BookSpeed") then return F.readSpeed(item, ctx) end end,
    tone = readingSpeedTone }
add { id = "readTime", group = READ, kind = "literature", label = "Reading time left", text = readingClock,
    value = function(item, ctx) if F.readingOption("BookTime") then return F.readMinutes(item, ctx) end end }
add { id = "recipes", group = READ, kind = "literature", list = true, value = F.recipeLessons, equal = readingListEqual,
    label = function(item, ctx) return "Recipes (" .. #F.recipeLessons(item, ctx) .. ")" end }
-- Whether the recipes are read is the game's own call (Literature.DoTooltip):
-- the known list, not what the character could already craft by rule.
local function recipeState(status)
    local state = status.read and text("Tooltip_literature_HasBeenRead", "Already read.")
        or text("Tooltip_literature_NotBeenRead", "Unread.")
    if status.granted then
        return state .. " " .. text("Tooltip_literature_AlreadyKnown", "Some recipes known from profession or traits.")
    end
    return state
end
local function recipeStateTone(status) return status.read and "good" or "dim" end
local function sameRecipeState(a, b) return a.read == b.read and a.granted == b.granted end
add { id = "recipeStatus", group = READ, kind = "literature", label = "Recipe status", value = F.recipeStatus,
    text = recipeState, tone = recipeStateTone, equal = sameRecipeState, wrap = true }
add { id = "schematicStatus", group = READ, kind = "literature", label = "Schematic status", value = F.schematicStatus,
    text = recipeState, tone = recipeStateTone, equal = sameRecipeState, wrap = true }
add { id = "recipeReadNote", group = READ, kind = "literature", label = "Recipes", value = F.recipeReadNote, tone = function() return "bad" end }
add { id = "recentlyRead", group = READ, kind = "literature", label = "Status", value = F.recentlyRead }
add { id = "readBoredom", group = READ, kind = "literature", label = text("Tooltip_literature_Boredom_Reduction", "Boredom"),
    value = readEffects("getBoredomChange"), neutral = 0, better = -1, signed = true, text = function(v) return (v > 0 and "+" or "") .. Catalog.number(v) end }
add { id = "readStress", group = READ, kind = "literature", label = text("Tooltip_literature_Stress_Reduction", "Stress"),
    value = readEffects("getStressChange"), better = -1, signed = true, text = function(v) return (v > 0 and "+" or "") .. Catalog.number(v) end }
add { id = "readUnhappy", group = READ, kind = "literature", label = "Unhappiness",
    value = readEffects("getUnhappyChange"), neutral = 0, better = -1, signed = true, text = function(v) return (v > 0 and "+" or "") .. Catalog.number(v) end }
add { id = "mapRead", group = READ, label = "Map", value = F.mapRead, text = readState, tone = readStateTone }
add { id = "printRead", group = READ, kind = "literature", label = "Print", value = F.printRead, text = readState, tone = readStateTone }
add { id = "readMarks", group = READ, label = "Reading marks", list = true, value = F.readMarks, equal = readingListEqual }

-- Recorded media ---------------------------------------------------------

local MEDIA = "Recorded media"
local function mediaValue(field, option)
    return function(item, ctx)
        if not option or F.readingOption(option) then return F.mediaInfo(item, ctx)[field] end
    end
end

add { id = "mediaTitle", group = MEDIA, label = "Title", value = mediaValue("title") }
add { id = "mediaSubtitle", group = MEDIA, label = "Subtitle", value = mediaValue("subtitle"), minor = true }
add { id = "mediaAuthor", group = MEDIA, label = "Author", value = mediaValue("author"), minor = true }
add { id = "mediaStatus", group = MEDIA, label = "Status", value = mediaValue("status") }
add { id = "mediaProgress", group = MEDIA, label = "Lines heard", value = mediaValue("lines", "MediaWatched"),
    tone = function(_, item, ctx) return F.mediaInfo(item, ctx).linesTone end }
add { id = "mediaSkills", group = MEDIA, label = "Teaches", value = F.mediaTeaches, minor = true }
add { id = "mediaXP", group = MEDIA, label = "Base XP left", list = true, equal = readingListEqual, value = mediaValue("xp", "MediaXp") }
add { id = "mediaRecipes", group = MEDIA, label = "Recipes left", list = true, equal = readingListEqual, value = mediaValue("recipes", "MediaRecipes") }

add { id = "shelfOwnership", group = function(item) return call(item, "isRecordedMedia") and MEDIA or READ end,
    label = "Shelf Aware!", value = F.shelfOwnership, text = function(v) return v.text end, tone = function(v) return v.tone end,
    equal = function(a, b) return a.text == b.text and a.tone == b.tone end }

-- Light, power, uses ------------------------------------------------------

local USE = "Use"
local function powerCompare(option)
    return function(item)
        if not instanceof(item, "DrainableComboItem") and not instanceof(item, "Radio") then return true end
        return F.allInfo("ShowDeltas") and F.allInfo(option)
    end
end
-- AllInfo's PowerLeft writes charge in whole percents (AllInfo.pct and
-- deltaPct to 0 places), and no change at all when it rounds to nothing.
-- Without it the card keeps its own share format.
local function wholePercent(v)
    if not F.allInfo("PowerLeft") then return Catalog.format(v, "share") end
    return math.floor(v * 100 + 0.5) .. "%"
end
local function wholePercentChange(change)
    if not F.allInfo("PowerLeft") then return (change > 0 and "+" or "-") .. Catalog.format(math.abs(change), "share") end
    local d = math.floor(change * 100 + 0.5)
    if d == 0 then return nil end
    return (d > 0 and "+" or "-") .. math.abs(d) .. "%"
end
add { id = "charge", group = USE, kind = "drainable", label = text("IGUI_invpanel_Remaining", "Remaining"),
    value = F.drainableCharge, text = wholePercent, deltaText = wholePercentChange, better = 1, bar = F.drainableBar,
    health = true, compare = powerCompare("PowerLeft"), versus = F.heldCharge }
add { id = "uses", group = USE, kind = "drainable", label = "Uses left", compare = false,
    value = F.uses, text = F.usesText, better = 1, bar = F.usesMax, health = true }
add { id = "lightDistance", group = USE, label = "Light reach", short = "light reach",
    value = F.light, unit = "tiles", better = 1, neutral = 0, weight = 4, compare = powerCompare("LightDistance") }
add { id = "lightStrength", group = USE, label = "Brightness",
    value = F.lightStrength, better = 1, neutral = 0, compare = powerCompare("LightStrength") }
add { id = "lightHours", group = USE, kind = "drainable", label = function(item) return F.lightReach(item) and "Light lasts" or "Lasts while in use" end,
    value = F.lightHours, unit = "hours", better = 1, compare = powerCompare("PowerLife") }
add { id = "beam", group = USE, label = "Beam width",
    value = F.beam, text = function(v) return type(v) == "number" and math.floor(v + 0.5) .. " degrees" or v end,
    better = 1, compare = powerCompare("LightBeam") }
add { id = "radioHours", group = USE, kind = "radio", label = "Battery lasts", value = F.radioHours, unit = "hours",
    better = 1, compare = powerCompare("PowerLife") }
add { id = "radioRange", group = USE, kind = "radio", label = "Talks to", value = F.radioRange, unit = "tiles", better = 1 }
add { id = "battery", group = USE, kind = "radio", label = "Battery", value = F.battery, text = wholePercent,
    deltaText = wholePercentChange, better = 1, bar = 1, health = true, compare = powerCompare("PowerLeft") }
add { id = "remote", group = USE, kind = function(item) return (number(call(item, "getRemoteRange")) or 0) > 0 end, label = "Remote range",
    value = getter("getRemoteRange"), unit = "tiles", better = 1 }

-- Medicine ---------------------------------------------------------------

local HEAL = "Medical"
add { id = "bandage", group = HEAL, label = "Bandage power", value = getter("getBandagePower"), better = 1, neutral = 0 }
add { id = "disinfect", group = HEAL, label = "Disinfects", value = getter("getAlcoholPower"), better = 1, neutral = 0 }
add { id = "infection", group = HEAL, label = "Fights infection", value = getter("getReduceInfectionPower"), better = 1, neutral = 0 }

local function medicineTime(v)
    if v < 1 then return "< 1 min" end
    if v < 1440 then return Catalog.clock(math.floor(v)) end
    local days, hours = math.floor(v / 1440), math.floor(v / 60) % 24
    return days .. (days == 1 and " day" or " days") .. (hours > 0 and (" " .. hours .. "h") or "")
end

add { id = "medicineDuration", group = HEAL, label = "Duration per dose", unit = "minutes", text = medicineTime,
    value = function(item, ctx)
        local duration = F.medicineDuration(item, ctx)
        if duration and F.allInfo("MedDuration") then return duration end
    end }
add { id = "medicineWait", group = HEAL, label = "First dose takes effect in", unit = "minutes", text = medicineTime,
    value = function(item, ctx)
        local wait = F.medicineWait(item, ctx)
        if wait and F.allInfo("MedWait") then return wait end
    end }
add { id = "medicineEffect", group = HEAL, label = "Effect per dose", wrap = true,
    value = function(item)
        if F.antibioticPower(item) and F.allInfo("MedEffect") then return "Holds zombie fever" end
        local rate, stat = F.medicineRate(item)
        if rate and F.allInfo("MedEffect") then
            return (rate > 0 and "+" or "") .. trim(string.format("%.2f", rate)) .. " " .. stat .. " / game min"
        end
    end }

local painFreeze = { "PainFreeze", "Wound pain stops being recalculated while it lasts" }
local sleepCancels = { "SleepCancels", "Sleeping cancels the effect" }
local drunkHalf = { "DrunkHalf", "Half the strength above 10 intoxication" }
local medicineDetails = {
    Pills = { painFreeze, { "DrunkThird", "A third of the strength above 10 intoxication" } },
    PillsBeta = { { "BetaIncoming", "Incoming panic falls by 30% per pill, down to zero" }, drunkHalf, sleepCancels },
    PillsAntiDep = { { "FirstDoseOnly", "Only the first dose has to wait" }, drunkHalf },
    PillsSleepingTablets = { sleepCancels, { "Overdose", "Overdose: 10 pills cost 40 health, 11 cost 80, 12 kill", "bad" },
        { "DrunkDouble", "Each pill counts double above 10 intoxication" } },
    Antibiotics = { { "AntibioticFreeze", "Holds the fever without curing it" },
        { "NoStacking", "A second dose resets the clock" } },
}
add { id = "medicineDetails", group = HEAL, label = "Details", list = true, minor = true,
    value = function(item)
        local details = medicineDetails[F.antibioticPower(item) and "Antibiotics" or F.medicineType(item)]
        if not details or not F.allInfo("MedicineDetail") then return nil end
        local rows = {}
        for _, detail in ipairs(details) do
            rows[#rows + 1] = { text = text("UI_AllInfo_med_" .. detail[1], detail[2]):gsub("%%%%", "%%"), tone = detail[3] }
        end
        return rows
    end }
add { id = "caffeineFatigue", group = HEAL, label = "Fatigue per dose", value = F.caffeineFatigue,
    neutral = 0, signed = true, better = -1, text = signedFluid }
add { id = "caffeineStress", group = HEAL, label = "Stress per dose",
    value = function(item)
        if F.medicineType(item) ~= "PillsVitamins" then return nil end
        local stress = number(call(item, "getStressChange"))
        return stress and stress * 100 or nil
    end, neutral = 0, signed = true, better = -1, text = signedFluid }

-- Fishing ----------------------------------------------------------------

local FISH = text("Tooltip_fishing_info", "Fishing")
local function preciseShare(v) return Catalog.format(v * 100, "percent") end
add { id = "rodCoefficient", group = FISH, label = "Rod tension", value = allInfoValue("RodTension", F.rod), unit = "times", better = 1 }
add { id = "fishTension", group = FISH, label = "Holds high tension", short = "line strength",
    value = F.rodTension, better = 1, weight = 5, text = function(v) return math.floor(v + 0.5) .. " ticks" end }
add { id = "rodBreaks", group = FISH, label = "Breaks into", value = allInfoValue("RodBreaks", F.rodBreakProduct) }
add { id = "fishLine", group = FISH, label = text("Tooltip_fishing_line", "Line"),
    value = F.rodLine, always = true }
add { id = "fishLineCondition", group = FISH,
    label = text("Tooltip_fishing_line_Condition", "Line condition"), value = F.rodLineCondition, unit = "share", better = 1, bar = 1, health = true }
add { id = "rodLineWear", group = FISH, label = "Fitted line wear per tug", value = allInfoValue("GearLine", F.rodLineWear),
    text = function(v) return tostring(rounded(v * 100, 1)) .. "%" end }
add { id = "fishHook", group = FISH, label = text("Tooltip_fishing_hook", "Hook"),
    value = F.rodHook, always = true }
add { id = "rodHookChance", group = FISH, label = "Fitted hook bite chance", value = allInfoValue("GearHook", F.rodHookChance),
    text = function(v) return "x" .. rounded(v, 2) end }
add { id = "fishBait", group = FISH, label = text("Tooltip_fishing_bait", "Bait"),
    value = F.rodBait, always = true }
add { id = "lure", group = FISH, label = "As bait", value = F.lureText }
add { id = "tackle", group = FISH, label = "On a rod", value = F.tackleText }
add { id = "lineWear", group = FISH, label = "Line wear per tug", value = allInfoValue("GearLine", F.looseLineWear),
    text = function(v) return tostring(rounded(v * 100, 1)) .. "%" end }
add { id = "hookChance", group = FISH, label = "Hook bite chance", value = allInfoValue("GearHook", F.looseHookChance),
    text = function(v) return "x" .. rounded(v, 2) end }
add { id = "fishingLure", group = FISH, label = "Fishing lure", value = function(item)
    if call(item, "isFishingLure") then return "Yes" end
end, minor = true }

local function sameList(a, b)
    if #a ~= #b then return false end
    for index, entry in ipairs(a) do if entry.text ~= b[index].text then return false end end
    return true
end
add { id = "baitFor", group = FISH, label = "Bait for", wrap = true, value = F.bestBaitFish }
add { id = "baitTargets", group = FISH, label = "Bait by habitat", list = true, equal = sameList, value = F.baitTargets }
add { id = "trapPrey", group = "Trapping", kind = "food", label = "Attracts", value = F.trapPrey, wrap = true }

-- Growing ----------------------------------------------------------------

local GROW = "Growing"
add { id = "growDays", group = GROW, label = "Grows in", value = F.growDays, unit = "days" }
add { id = "growStage", group = GROW, label = "Growth stage", value = F.seedStageHours, unit = "hours" }
add { id = "sow", group = GROW, label = "Sow in", value = F.sowMonths, wrap = true }
add { id = "plantWater", group = GROW, label = "Needs water", value = F.plantWater, unit = "percent" }

-- Everything -------------------------------------------------------------

local ITEM = "Item"
local function stockWeightText(value)
    return trim(string.format("%.2f", truncate((value + 0.005) * 100) / 100))
end

-- The stack under the pointer, as the game's tooltip shows it when the pane
-- hands it over (ObjectTooltip.getWeightOfStack, shown above 0, at least 0.01).
add { id = "stackWeight", group = ITEM, label = text("Tooltip_item_StackWeight", "Stack encumbrance"), minor = true,
    value = function(_, ctx)
        local v = ctx.stackWeight
        if type(v) == "number" and v > 0 then return math.max(v, 0.01) end
    end, unit = "weight", text = stockWeightText }
add { id = "inventoryOrigin", group = ITEM, label = "Inventory source", value = F.inventoryOrigin, wrap = true, minor = true, compare = false }
add { id = "weight", group = ITEM, label = text("Tooltip_item_Weight", "Weight"), short = "weight",
    value = F.weight, unit = "weight", better = -1, weight = 1, minor = true,
    text = function(v, item)
        local shown, other, state = F.tooltipWeight(item, v)
        if not other then return stockWeightText(shown) end
        local first = call(item, "getCleanString", shown) or stockWeightText(shown)
        local second = call(item, "getCleanString", other) or stockWeightText(other)
        return first .. " (" .. second .. " " .. text("Tooltip_item_" .. state, state:lower()) .. ")"
    end }
add { id = "burnTime", group = ITEM, label = "Burns for", unit = "minutes", minor = true,
    value = function(item)
        local burn = F.fuel(item)
        if burn and burn ~= F.fuelPotential(item) then return burn end
    end }
add { id = "fuelPotential", group = ITEM, label = "Fuel potential", value = F.fuelPotential, unit = "minutes" }

add { id = "category", group = ITEM, label = "Category", value = F.itemCategory, minor = true }
add { id = "extraItems", group = ITEM, label = "Ingredients", wrap = true,
    value = function(item) if not instanceof(item, "Food") then return F.foodContents(item, "getExtraItems") end end }
add { id = "itemTooltip", group = ITEM, label = "Details", value = F.tooltipText, wrap = true }
add { id = "itemMod", group = ITEM, label = "Mod", value = F.itemModName, minor = true, wrap = true,
    tone = function() return { r = 0.39, g = 0.58, b = 0.93, a = 1 } end }
add { id = "itemOverrides", group = ITEM, label = "Overridden definitions", value = F.itemOverrides, list = true,
    equal = sameList, minor = true }
add { id = "lootSenseTag", group = ITEM, label = "LootSense tag", value = F.lootSenseTag,
    text = function(value) return value.text end, tone = function(value) return value.tone end,
    equal = function(a, b) return a.text == b.text end }
add { id = "researchable", group = "Crafting", label = "Researchable", value = F.researchable,
    text = function(v) return v .. (v == 1 and " recipe" or " recipes") end, tone = function() return "good" end }

local function notice(id, group, label, predicate, tone)
    add { id = id, group = group, label = label, value = function(item, ctx)
        if predicate(item, ctx) then return "Yes" end
    end, tone = function() return tone end }
end
notice("favoriteInput", "Crafting", "Favorite recipe input", F.favoriteInput, "good")
notice("noRecipes", "Crafting", "Excluded from recipes", function(item, ctx)
    return ctx.chr and call(item, "isNoRecipes", ctx.chr)
end, "bad")
notice("unwanted", ITEM, "Unwanted", function(item, ctx)
    return ctx.chr and call(item, "isUnwanted", ctx.chr)
end, "bad")
notice("noSprint", USE, "Cannot sprint while equipped", function(item)
    return call(item, "isEquippedNoSprint")
end, "bad")

add { id = "forageFocus", group = "Foraging", label = "Search focus", value = F.forageFocus, wrap = true }
add { id = "remoteID", group = USE, label = "Remote controller ID", value = F.remoteID, unit = "whole" }
add { id = "wetCooldown", group = ITEM, label = "Wetness", value = F.itemWetness, unit = "share", bar = 1 }
add { id = "fatigueEffect", group = USE, kind = function(item) return not instanceof(item, "Food") end,
    label = text("Tooltip_item_Fatigue", "Fatigue"), value = getter("getFatigueChange"), unit = "share", neutral = 0, signed = true, better = -1,
    text = function(v) return (v > 0 and "+" or "") .. preciseShare(v) end }
add { id = "genericCondition", group = DURABILITY, kind = function(item) return not instanceof(item, "InventoryContainer") end,
    label = function(item)
        return call(item, "hasHeadCondition") and text("Tooltip_weapon_HandleCondition", "Handle condition")
            or text("Tooltip_weapon_Condition", "Condition")
    end,
    value = F.genericCondition, text = F.conditionText, better = 1, bar = F.conditionMax, health = true }
add { id = "genericSharpness", group = DURABILITY, label = text("Tooltip_weapon_Sharpness", "Sharpness"),
    value = F.genericSharpness, unit = "share", better = 1, bar = 1, health = true }
local function genericRepair(item) return not instanceof(item, "HandWeapon") end
add { id = "genericRepaired", group = DURABILITY, kind = genericRepair, label = function(item)
    return call(item, "hasTimesHeadRepaired") and "Handle repairs" or "Repaired"
end, value = F.repaired, unit = "whole", neutral = 0, minor = true }
add { id = "genericHeadRepaired", group = DURABILITY, kind = genericRepair, label = "Head repairs", value = function(item)
    if call(item, "hasTimesHeadRepaired") then return number(call(item, "getTimesHeadRepaired")) end
end, unit = "whole", neutral = 0, minor = true }
add { id = "partCapacity", group = ITEM, label = "Capacity", value = F.partCapacity, text = function(v, item)
    local amount = number(call(item, "getItemCapacity"))
    if amount and amount > -1 then return Catalog.number(amount) .. " / " .. Catalog.number(v) end
    return Catalog.number(v)
end }
add { id = "attributes", group = ITEM, label = "Attributes", value = F.attributes, list = true, equal = sameList }
add { id = "material", group = DURABILITY, label = "Material", value = F.durabilityMaterial }
add { id = "hitPoints", group = DURABILITY, label = "Hit points", value = F.durabilityHitPoints }
add { id = "compass", group = USE, label = "Compass", value = F.compass, wrap = true }
add { id = "clock", group = "Clock", label = "Current time", value = F.clockTime, always = true }
add { id = "alarm", group = "Clock", label = "Alarm time", value = F.alarmTime }
add { id = "animalType", group = "Animal", label = "Type", value = F.animalType }
add { id = "animalSex", group = "Animal", label = "Sex", value = F.animalSex }
add { id = "animalAge", group = "Animal", label = "Age", value = F.animalAge }
add { id = "animalHealth", group = "Animal", label = "Health", value = F.animalHealth }
add { id = "animalAppearance", group = "Animal", label = "Appearance", value = F.animalAppearance, wrap = true }
add { id = "animalStress", group = "Animal", label = "Stress", value = F.animalStress, unit = "whole" }
add { id = "animalAcceptance", group = "Animal", label = "Acceptance", value = F.animalAcceptance, unit = "whole" }

add { id = "itemReport", group = "Debug", label = "Item report", value = F.itemReport, minor = true }
add { id = "lootCategory", group = "Debug", label = "Loot category", value = F.lootCategory, minor = true }
for _, method in ipairs({ "getActualWeight", "getWeight", "getEquippedWeight", "getUnequippedWeight", "getContentsWeight" }) do
    add { id = method, group = "Debug", label = method .. "()", unit = "weight", text = stockWeightText, minor = true,
        value = function(item) if F.tooltipDebug() then return number(call(item, method)) end end }
end
for _, field in ipairs({ { "Key ID", "getKeyId" }, { "Item ID", "getID" }, { "Dictionary ID", "getRegistry_id" } }) do
    add { id = field[2], group = "Debug", label = field[1], unit = "whole", minor = true,
        value = function(item)
            if not F.tooltipDebug() then return nil end
            if field[2] ~= "getKeyId" or instanceof(item, "Key") or call(item, "getType") == "Doorknob" then
                return number(call(item, field[2]))
            end
        end }
end
add { id = "clothingDefinition", group = "Debug", label = "Clothing item", minor = true,
    value = function(item) if F.tooltipDebug() then return F.clothingDefinition(item) end end }

function Catalog.notes(item, ctx) return F.notes(item, ctx) end

return Catalog
