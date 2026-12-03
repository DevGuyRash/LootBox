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
--   bar                     true, a number, or fn(item, ctx): the top of its bar
--   gauge(value, other)     a bar when the value includes its own capacity
--   weight, short           how much a change matters for the summary, and its name there
--   combine                 "sum" (default), "max" or "min" for several replaced items
--   always                  shown even when it did not change
--   list                    value is a list of { text, tone }, one a line
--   health                  its bar is coloured by how full it is
--   signed                  the value is coloured by its sign and better
--   tone(value, item, ctx)  the value's colour otherwise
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
    if F.rod(item) then return "rod" end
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
function Catalog.clock(minutes)
    if minutes < 1 then return Catalog.number(minutes) .. " min" end
    local total = math.floor(minutes + 0.5)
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
        return trim(string.format("%.1f", p)) .. "%"
    end,
    percent = function(v) return Catalog.number(v) .. "%" end,
    times = function(v) return "x" .. Catalog.number(v) end,
    hits = function(v) return Catalog.number(v) .. (v == 1 and " hit" or " hits") end,
    minutes = function(v)
        if v >= 48 * 60 then return Catalog.number(v / 1440) .. " days" end
        return Catalog.clock(v)
    end,
    hours = function(v)
        if v >= 48 then return Catalog.number(v / 24) .. " days" end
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

local weaponKinds = { "melee", "firearm", "explosive" }

-- Melee ------------------------------------------------------------------

local MELEE, TOOL, DURABILITY = "Combat", "Work", "Durability"
-- Rows every weapon has sit with what kind of weapon it is.
local function weaponGroup(item)
    local kind = Catalog.kindOf(item)
    return kind == "firearm" and "Shooting" or kind == "explosive" and "Blast" or MELEE
end

add { id = "skill", group = weaponGroup, kind = weaponKinds, label = "Skill", value = F.weaponSkill }
add { id = "yourDamage", group = MELEE, kind = "melee", label = "Your hit power", short = "hit power",
    value = F.yourDamage, better = 1, bar = true, weight = 10 }
add { id = "damage", group = weaponGroup, kind = weaponKinds, label = text("Tooltip_weapon_Damage", "Damage"), short = "weapon damage",
    value = F.damage, text = F.damageText, better = 1, neutral = 0 }
add { id = "critChance", group = MELEE, kind = "melee", label = "Critical chance", short = "crit chance",
    value = F.critChance, unit = "share", better = 1, weight = 4,
    -- A weapon that always knocks down always crits (IsoPlayer.calculateCritChance).
    text = function(v, item) return F.alwaysCrits(item) and "Always" or Catalog.format(v, "share") end,
    tone = function(_, item) return F.alwaysCrits(item) and "good" or nil end }
add { id = "critMultiplier", group = MELEE, kind = "melee", label = "Critical damage", short = "crit damage",
    value = F.critMultiplier, unit = "times", better = 1, weight = 2 }
-- The weapon's swing, as the game names its animation (getSwingAnim).
add { id = "swing", group = MELEE, kind = "melee", label = "Swing", value = function(item)
    local swing = call(item, "getSwingAnim")
    return swing and swing ~= "" and tostring(swing) or nil
end }
add { id = "swingSpeed", group = MELEE, kind = "melee", label = "Swing speed", short = "swing speed",
    value = F.swingSpeed, unit = "times", better = 1, weight = 6 }
add { id = "reach", group = MELEE, kind = "melee", label = text("Tooltip_weapon_Range", "Range"), short = "reach",
    value = getter("getMaxRange"), unit = "tiles", better = 1, weight = 4 }
add { id = "targets", group = MELEE, kind = "melee", label = "Targets per swing", short = "targets",
    value = getter("getMaxHitCount"), unit = "whole", better = 1, neutral = 1, weight = 3 }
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
    text = function(v) return string.format("%.2f%%", v * 100) end,
    deltaText = function(change) return (change > 0 and "+" or "-") .. string.format("%.2f%%", math.abs(change) * 100) end }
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
add { id = "condition", group = DURABILITY, kind = { "melee", "firearm", "explosive", "rod" }, short = "condition",
    label = handle(text("Tooltip_weapon_HandleCondition", "Handle condition"), text("Tooltip_weapon_Condition", "Condition")),
    value = F.condition, text = F.conditionText, better = 1, bar = F.conditionMax, always = true, health = true }
add { id = "conditionChance", group = DURABILITY, kind = "melee", short = "wear per hit",
    label = handle("Handle wear per hit", "Wear per hit"), value = F.wearChance, unit = "share", better = -1, weight = 4 }
add { id = "hitsLeft", group = DURABILITY, kind = "melee", short = "hits left",
    label = handle("Hits until the handle breaks", "Hits until broken"), value = F.hitsLeft, unit = "whole", better = 1, weight = 5 }
add { id = "headCondition", group = DURABILITY, kind = "melee", label = text("Tooltip_weapon_HeadCondition", "Head condition"), short = "head condition",
    value = F.headCondition, text = F.headConditionText, better = 1, always = true, health = true,
    bar = function(item) return F.number(F.call(item, "getHeadConditionMax")) end }
add { id = "headWear", group = DURABILITY, kind = "melee", label = "Head wear per hit", short = "head wear per hit",
    value = F.headWearChance, unit = "share", better = -1, weight = 2 }
add { id = "headHitsLeft", group = DURABILITY, kind = "melee", label = "Hits until the head breaks", short = "head hits left",
    value = F.headHitsLeft, unit = "whole", better = 1, weight = 3 }
add { id = "sharpness", group = DURABILITY, kind = "melee", label = text("Tooltip_weapon_Sharpness", "Sharpness"),
    value = F.sharpness, unit = "share", better = 1, bar = 1, weight = 3, health = true }
add { id = "repaired", group = DURABILITY, kind = weaponKinds, label = text("Tooltip_weapon_Repaired", "Repaired"),
    value = F.repaired, text = function(v) return v .. (v == 1 and " time" or " times") end, better = -1, neutral = 0 }

-- Firearms ---------------------------------------------------------------

local GUN = "Shooting"

add { id = "hitChance", group = GUN, kind = "firearm", label = "Hit chance at best range", short = "hit chance",
    value = F.hitChance, unit = "percent", better = 1, weight = 8, bar = 100 }
add { id = "gunCrit", group = GUN, kind = "firearm", label = "Critical chance", short = "crit chance",
    value = F.gunCrit, unit = "share", better = 1, weight = 4 }
add { id = "sights", group = GUN, kind = "firearm", label = "Best range", short = "best range",
    value = function(item, ctx) local _, high = F.sightRange(item, ctx); return high end, text = F.sightText, better = 1, weight = 3 }
add { id = "gunRange", group = GUN, kind = "firearm", label = text("Tooltip_weapon_Range", "Range"), short = "range",
    value = F.gunRange, unit = "tiles", better = 1, weight = 5 }
add { id = "fireMode", group = GUN, kind = "firearm", label = text("Tooltip_item_FireMode", "Fire mode"), value = F.fireMode, always = true }
-- What is in it now is not a reason to prefer one gun; what a load holds is.
add { id = "ammo", group = GUN, kind = "firearm", label = text("Tooltip_weapon_Ammo", "Ammo"),
    value = F.ammo, text = F.ammoText, always = true, diff = function() return nil, 0 end,
    tone = function(v, item) return F.needsMagazine(item) and "bad" or v <= 0 and "warn" or nil end }
add { id = "gunCapacity", group = GUN, kind = "firearm", label = "Rounds per load", short = "rounds per load",
    value = F.gunCapacity, unit = "whole", better = 1, weight = 2 }
add { id = "rounds", group = GUN, kind = "firearm", label = "Fires", always = true,
    value = function(item)
        local gun = Links.gun(item)
        if not gun or not gun.rounds then return nil end
        return Links.name(gun.rounds) .. (gun.magazine and " from a " .. Links.name(gun.magazine) or "")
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
add { id = "projectiles", group = GUN, kind = "firearm", label = "Pellets per shot", short = "pellets",
    value = getter("getProjectileCount"), unit = "whole", better = 1, neutral = 1, weight = 3 }
add { id = "aimTime", group = GUN, kind = "firearm", label = "Aiming time", short = "aiming time",
    value = F.aimingTime, unit = "seconds", better = -1, weight = 3 }
add { id = "reloadSpeed", group = GUN, kind = "firearm", label = "Your reload speed", short = "reload speed",
    value = F.reloadSpeed, unit = "times", better = 1, weight = 2 }
add { id = "recoil", group = GUN, kind = "firearm", label = "Recoil delay", short = "recoil",
    value = F.recoilDelay, unit = "seconds", better = -1, weight = 2 }
add { id = "jam", group = GUN, kind = "firearm", label = "Jam chance", short = "jam chance",
    value = F.jamChance, unit = "share", better = -1, neutral = 0, weight = 3 }
add { id = "gunNoise", group = GUN, kind = "firearm", label = "Heard from", short = "noise",
    value = F.gunNoise, unit = "tiles", better = -1, weight = 2 }
add { id = "stopPower", group = GUN, kind = "firearm", label = "Stopping power", short = "stopping power",
    value = getter("getStopPower"), better = 1, neutral = 0, weight = 2 }

-- Rounds, magazines and parts: the guns they go with.
add { id = "magazineRounds", group = GUN, label = "Holds",
    value = function(item) local rounds = Links.magazineRounds(item); return rounds and Links.name(rounds) or nil end }
-- The guns a round, magazine or part goes with, one a line, those in your
-- hands first and marked.
add { id = "usedBy", group = GUN, kind = function(item) return not Catalog.is(item, "firearm") end,
    label = "Fits", always = true, list = true, empty = function(v) return #v == 0 end,
    value = function(item, ctx)
        local users = Links.users(item)
        if not users then return nil end
        local held = {}
        for _, gun in ipairs(F.heldGuns(ctx and ctx.chr)) do held[Links.name(call(gun, "getFullType") or "")] = true end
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
add { id = "bulletDefense", group = PROTECT .. " (bite / scratch)", kind = "clothing", label = "Bullet defense",
    value = getter("getBulletDefense"), unit = "percent", better = 1, neutral = 0, zero = 0 }
add { id = "neck", group = PROTECT, kind = "clothing", label = "Neck protection", value = getter("getNeckProtectionModifier"),
    unit = "times", better = 1, neutral = 1 }
add { id = "corpseSickness", group = PROTECT, kind = "clothing", label = "Corpse sickness defense", value = getter("getCorpseSicknessDefense"),
    unit = "percent", better = 1, neutral = 0, zero = 0 }
add { id = "insulation", group = WORN, kind = "clothing", label = text("Tooltip_item_Insulation", "Insulation"), short = "insulation",
    value = getter("getInsulation"), unit = "share", better = 1, neutral = 0, zero = 0, weight = 3 }
add { id = "wind", group = WORN, kind = "clothing", label = text("Tooltip_item_Windresist", "Wind resistance"), short = "wind resistance",
    value = getter("getWindresistance"), unit = "share", better = 1, neutral = 0, zero = 0, weight = 2 }
add { id = "water", group = WORN, kind = "clothing", label = text("Tooltip_item_Waterresist", "Water resistance"), short = "water resistance",
    value = getter("getWaterResistance"), unit = "share", better = 1, neutral = 0, zero = 0, weight = 2 }
add { id = "runSpeed", group = WORN, kind = "bag", label = text("Tooltip_RunSpeedModifier", "Run speed"), short = "run speed",
    value = F.bagRunSpeed, unit = "times", better = 1, neutral = 1, zero = 1, combine = "offset", weight = 5 }
add { id = "combatSpeed", group = WORN, kind = { "clothing", "bag" }, label = text("Tooltip_CombatSpeedModifier", "Combat speed"), short = "combat speed",
    value = function(item) return number(call(item, "getCombatSpeedModifier")) or F.scriptNumber(item, "CombatSpeedModifier") end, unit = "times", better = 1, neutral = 1, zero = 1, combine = "offset", weight = 5 }
add { id = "discomfort", group = WORN, kind = { "clothing", "bag" }, label = text("Tooltip_item_Discomfort", "Discomfort"), short = "discomfort",
    value = getter("getDiscomfortModifier"), unit = "share", better = -1, neutral = 0, zero = 0, weight = 2 }
add { id = "vision", group = WORN, kind = { "clothing", "bag" }, label = text("Tooltip_item_VisionImpariment", "Vision impairment"), short = "vision impairment",
    value = getter("getVisionModifier"), unit = "times", better = 1, neutral = 1, zero = 1, combine = "product", weight = 3 }
add { id = "hearing", group = WORN, kind = { "clothing", "bag" }, label = text("Tooltip_item_HearingImpariment", "Hearing impairment"), short = "hearing",
    value = getter("getHearingModifier"), unit = "times", better = 1, neutral = 1, zero = 1, combine = "product", weight = 3 }
add { id = "stomp", group = WORN, kind = "clothing", label = "Stomp power", value = getter("getStompPower"), unit = "times", better = 1, neutral = 1 }
add { id = "fall", group = WORN, kind = "clothing", label = "Chance to trip", value = getter("getChanceToFall"), unit = "percent", better = -1, neutral = 0, zero = 0 }
add { id = "holes", group = DURABILITY, kind = "clothing", label = text("Tooltip_clothing_holes", "Holes"),
    value = getter("getHolesNumber"), unit = "whole", better = -1, neutral = 0 }
add { id = "patches", group = DURABILITY, kind = "clothing", label = "Patches", value = getter("getPatchesNumber"), unit = "whole", neutral = 0 }
add { id = "clothingCondition", group = DURABILITY, kind = { "clothing", "bag" }, label = text("Tooltip_weapon_Condition", "Condition"),
    value = F.condition, text = F.conditionText, better = 1, bar = F.conditionMax, health = true }

-- Bags -------------------------------------------------------------------

local CARRY = "Carrying"
add { id = "capacity", group = CARRY, kind = "bag", label = text("Tooltip_container_Capacity", "Capacity"), short = "capacity",
    value = F.capacity, unit = "weight", better = 1, weight = 8, bar = true }
add { id = "reduction", group = CARRY, kind = "bag", label = text("Tooltip_container_Weight_Reduction", "Weight reduction"), short = "weight reduction",
    value = getter("getWeightReduction"), unit = "percent", better = 1, neutral = 0, zero = 0, weight = 6 }
add { id = "maxItem", group = CARRY, kind = "bag", label = text("Tooltip_container_Max_Item_Size", "Largest item"),
    value = F.maxItemSize, unit = "weight", better = 1 }
add { id = "carried", group = CARRY, kind = "bag", label = "Weight on you", short = "weight on you",
    value = F.bagCarried, unit = "weight", better = -1, weight = 2 }

-- Food -------------------------------------------------------------------

local EAT, NUTRITION, FRESH = "Eating", "Nutrition", "Freshness"
-- Each effect on the body, coloured by whether it helps: less hunger, thirst,
-- stress, boredom, unhappiness and sickness, more endurance and relief.
for _, effect in ipairs({
    { "hunger", "Tooltip_food_Hunger", "Hunger", F.hunger, nil, -1 },
    { "thirst", "Tooltip_food_Thirst", "Thirst", getter("getThirstChange"), 100, -1 },
    { "foodEndurance", "Tooltip_food_Endurance", "Endurance", getter("getEnduranceChange"), 100, 1 },
    { "stress", "Tooltip_food_Stress", "Stress", getter("getStressChange"), 100, -1 },
    { "boredom", "Tooltip_food_Boredom", "Boredom", getter("getBoredomChange"), nil, -1 },
    { "unhappiness", "Tooltip_food_Unhappiness", "Unhappiness", getter("getUnhappyChange"), nil, -1 },
    { "sickness", nil, "Sickness", getter("getFoodSicknessChange"), nil, -1 },
    { "pain", nil, "Pain relief", getter("getPainReduction"), nil, 1 },
    { "flu", nil, "Cold relief", getter("getFluReduction"), nil, 1 },
}) do
    local scale = effect[5] or 1
    add { id = effect[1], group = EAT, kind = "food", label = effect[2] and text(effect[2], effect[3]) or effect[3], neutral = 0,
        better = effect[6], signed = true,
        value = function(item, ctx)
            local value = effect[4](item, ctx)
            return value and value * scale or nil
        end,
        text = function(v) return (v > 0 and "+" or "") .. Catalog.number(v) end }
end
add { id = "calories", group = NUTRITION, kind = "food", label = text("Tooltip_food_Calories", "Calories"), value = getter("getCalories"), unit = "whole", neutral = 0 }
add { id = "carbs", group = NUTRITION, kind = "food", label = text("Tooltip_food_Carbs", "Carbohydrates"), value = getter("getCarbohydrates"), neutral = 0 }
add { id = "fat", group = NUTRITION, kind = "food", label = text("Tooltip_food_Fat", "Fat"), value = getter("getLipids"), neutral = 0 }
add { id = "protein", group = NUTRITION, kind = "food", label = text("Tooltip_food_Prots", "Proteins"), value = getter("getProteins"), neutral = 0 }
add { id = "stale", group = FRESH, kind = "food", label = text("Tooltip_food_Stale", "Stale") .. " in", value = F.staleIn, unit = "hours" }
add { id = "rotten", group = FRESH, kind = "food", label = text("Tooltip_food_Rotten", "Rotten") .. " in", value = F.rottenIn, unit = "hours" }
add { id = "cook", group = FRESH, kind = "food", label = "Cooked in", value = F.cookIn, unit = "minutes" }
add { id = "burn", group = FRESH, kind = "food", label = text("Tooltip_food_Burnt", "Burnt") .. " in", value = F.burnIn, unit = "minutes" }

-- Fluids -----------------------------------------------------------------

-- These rows use the game's data. AllInfo can hide its matching rows.
local function allInfoShows(option, fallback)
    if not AllInfo then return fallback end
    local ok, enabled = pcall(function() return AllInfo.enabled(option) end)
    if ok then return enabled == true end
    return fallback
end

local LIQUID, FILL, FLUID_DEBUG = "Liquid", "Current fill", "Current fill (debug)"
local function fluidLitres(value)
    return trim(string.format("%.3f", value))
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
    text = function(v)
        return fluidLitres(v.amount) .. " / " .. fluidLitres(v.capacity) .. " L"
    end,
    equal = function(a, b)
        return fluidLitres(a.amount) == fluidLitres(b.amount) and fluidLitres(a.capacity) == fluidLitres(b.capacity)
            and sameFluidColor(a.tone, b.tone)
    end,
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
            if v and v ~= 0 and allInfoShows(option, true) then return v * (scale or 1) end
        end,
        text = scale and signedFluid or function(v)
            return trim(string.format(suffix == " kcal" and "%.0f" or "%.1f", v)) .. suffix
        end }
end

local function drinkRow(option, get)
    return function(item, ctx)
        local v = get(item, ctx)
        if v ~= nil and allInfoShows(option, true) then return v end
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
            if getterName == "getAlcohol" then return math.floor(v / fluid:getAmount() * 100) .. "%" end
            return trim(string.format("%.3f", v))
        end }
end
add { id = "fluidDebugPoison", group = FLUID_DEBUG, label = "Poison effect", minor = true,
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
add { id = "skillBook", group = READ, kind = "literature", label = "Teaches", value = F.bookSkill }
add { id = "xpBoost", group = READ, kind = "literature", label = "XP while learning", value = F.bookMultiplier, unit = "times" }
add { id = "pages", group = READ, kind = "literature", label = text("Tooltip_literature_Number_of_Pages", "Pages"), value = F.pages, text = F.pagesText }
add { id = "readTime", group = READ, kind = "literature", label = "Time to finish", value = F.readMinutes, unit = "minutes" }
add { id = "recipes", group = READ, kind = "literature", label = "Recipes", value = F.recipes, text = F.recipesText }
add { id = "readBoredom", group = READ, kind = "literature", label = text("Tooltip_literature_Boredom_Reduction", "Boredom"),
    value = getter("getBoredomChange"), neutral = 0, better = -1, signed = true, text = function(v) return (v > 0 and "+" or "") .. Catalog.number(v) end }
add { id = "readStress", group = READ, kind = "literature", label = text("Tooltip_literature_Stress_Reduction", "Stress"),
    value = getter("getStressChange"), neutral = 0, better = -1, signed = true, text = function(v) return (v > 0 and "+" or "") .. Catalog.number(v) end }
add { id = "readUnhappy", group = READ, kind = "literature", label = "Unhappiness",
    value = getter("getUnhappyChange"), neutral = 0, better = -1, signed = true, text = function(v) return (v > 0 and "+" or "") .. Catalog.number(v) end }

-- Light, power, uses ------------------------------------------------------

local USE = "Use"
add { id = "uses", group = USE, kind = function(item) return F.uses(item) ~= nil end, label = "Uses left",
    value = F.uses, text = F.usesText, better = 1, bar = F.usesMax, health = true }
add { id = "lightDistance", group = USE, kind = function(item) return F.light(item) ~= nil end, label = "Light reach", short = "light reach",
    value = F.light, unit = "tiles", better = 1, neutral = 0, weight = 4 }
add { id = "lightStrength", group = USE, kind = function(item) return F.light(item) ~= nil end, label = "Brightness",
    value = F.lightStrength, better = 1, neutral = 0 }
add { id = "lightHours", group = USE, kind = function(item) return F.lightHours(item) ~= nil end, label = "Light lasts",
    value = F.lightHours, unit = "hours", better = 1 }
add { id = "beam", group = USE, kind = function(item) return F.beam(item) ~= nil end, label = "Beam width",
    value = F.beam, text = function(v) return math.floor(v + 0.5) .. " degrees" end, better = 1 }
add { id = "radioHours", group = USE, kind = "radio", label = "Battery lasts", value = F.radioHours, unit = "hours", better = 1 }
add { id = "radioRange", group = USE, kind = "radio", label = "Talks to", value = F.radioRange, unit = "tiles", better = 1 }
add { id = "battery", group = USE, kind = function(item) return F.battery(item) ~= nil end, label = "Battery", value = F.battery, unit = "share", better = 1, bar = 1, health = true }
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
        if duration and allInfoShows("MedDuration", true) then return duration end
    end }
add { id = "medicineWait", group = HEAL, label = "First dose takes effect in", unit = "minutes", text = medicineTime,
    value = function(item, ctx)
        local wait = F.medicineWait(item, ctx)
        if wait and allInfoShows("MedWait", true) then return wait end
    end }
add { id = "medicineEffect", group = HEAL, label = "Effect per dose", wrap = true,
    value = function(item)
        if F.antibioticPower(item) and allInfoShows("MedEffect", true) then return "Holds zombie fever" end
        local rate, stat = F.medicineRate(item)
        if rate and allInfoShows("MedEffect", true) then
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
        if not details or not allInfoShows("MedicineDetail", false) then return nil end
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
add { id = "fishTension", group = FISH, kind = function(item) return F.rod(item) ~= nil end, label = "Holds high tension", short = "line strength",
    value = F.rodTension, better = 1, weight = 5, text = function(v) return math.floor(v + 0.5) .. " ticks" end }
add { id = "fishLine", group = FISH, kind = function(item) return F.rod(item) ~= nil end, label = text("Tooltip_fishing_line", "Line"),
    value = F.rodLine, always = true }
add { id = "fishLineCondition", group = FISH, kind = function(item) return F.rodLineCondition(item) ~= nil end,
    label = text("Tooltip_fishing_line_Condition", "Line condition"), value = F.rodLineCondition, unit = "share", better = 1, bar = 1, health = true }
add { id = "fishHook", group = FISH, kind = function(item) return F.rod(item) ~= nil end, label = text("Tooltip_fishing_hook", "Hook"),
    value = F.rodHook, always = true }
add { id = "fishBait", group = FISH, kind = function(item) return F.rod(item) ~= nil end, label = text("Tooltip_fishing_bait", "Bait"),
    value = F.rodBait, always = true }
add { id = "lure", group = FISH, kind = function(item) return F.lure(item) ~= nil end, label = "As bait", value = F.lureText }
add { id = "tackle", group = FISH, kind = function(item) return F.tackle(item) ~= nil end, label = "On a rod", value = F.tackleText }

-- Growing ----------------------------------------------------------------

local GROW = "Growing"
add { id = "growDays", group = GROW, label = "Grows in", value = F.growDays, unit = "days" }
add { id = "sow", group = GROW, label = "Sow in", value = F.sowMonths }
add { id = "plantWater", group = GROW, label = "Needs water", value = F.plantWater, unit = "percent" }

-- Everything -------------------------------------------------------------

local ITEM = "Item"
-- Off the body, and what it weighs where it would be carried.
add { id = "weight", group = ITEM, label = text("Tooltip_item_Weight", "Weight"), short = "weight",
    value = F.weight, unit = "weight", better = -1, weight = 1, minor = true,
    text = function(v, item)
        local carried, where = F.carriedWeight(item)
        if not carried or Catalog.number(carried) == Catalog.number(v) then return Catalog.number(v) end
        -- In the game's own words: "0.7 (1 unattached)", "1 (0.3 equipped)".
        if where == "attached" then return Catalog.number(carried) .. " (" .. Catalog.number(v) .. " " .. text("Tooltip_item_Unattached", "unattached") .. ")" end
        return Catalog.number(v) .. " (" .. Catalog.number(carried) .. " " .. text("Tooltip_item_Equipped", "equipped") .. ")"
    end }
add { id = "burnTime", group = ITEM, kind = function(item) return F.fuel(item) ~= nil end, label = "Burns for",
    value = F.fuel, unit = "minutes", minor = true }
function Catalog.notes(item, ctx) return F.notes(item, ctx) end

return Catalog
