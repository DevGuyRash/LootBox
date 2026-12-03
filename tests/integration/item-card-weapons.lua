-- The real item card with doubles for the game's inventory and character APIs.
if package then package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path end
next = nil

local f
local function list(values)
    return { size = function() return #values end, get = function(_, index) return values[index + 1] end }
end

function getTextOrNull(key) return f and f.text[key] end
function getItemNameFromFullType(fullType) return fullType:gsub("^Base%.", "") end
function getSpecificPlayer(index) if index == 0 then return f.chr end end
function getCore() return { getScreenWidth = function() return 1000 end, getScreenHeight = function() return 800 end } end
function getTimestampMs() return f.now end
function isKeyDown() return f.shift end
function getSandboxOptions()
    return { getOptionByName = function(_, name)
        if f.sandbox[name] == nil then return nil end
        return { getValue = function() return f.sandbox[name] end }
    end }
end
function instanceof(object, class) return type(object) == "table" and object.classes and object.classes[class] == true end
Perks = setmetatable({}, { __index = function(_, name) return name end })
WeaponCategory = setmetatable({}, { __index = function(_, name) return name end })
MoodleType = { PANIC = "panic" }
ItemTag = { USES_BATTERY = "battery", HIDE_REMAINING = "hide", NO_MAINTENANCE_XP = "noXP",
    RELOAD_FAST_MAGAZINES = "magazines", RELOAD_FAST_SHELLS = "shells", RELOAD_FAST_BULLETS = "bullets",
    FISHING_ROD = "rod", FISHING_NET = "net" }
ItemBodyLocation = { AMMO_STRAP = "ammo strap" }
WeaponReloadType = { SHOTGUN = "shotgun", REVOLVER = "revolver",
    BOLT_ACTION_NO_MAG = "bolt", DOUBLE_BARREL_SHOTGUN = "double", HANDGUN = "handgun" }
Keyboard = { KEY_LSHIFT = 42, KEY_RSHIFT = 54 }
package.loaded["LootBox/Log"] = { guard = function(_, run, ...) return run(...) end }
package.loaded["LootBox/App"] = { preference = function() return true end }
package.loaded["LootBox/UIKit"] = {
    LINE = 10, FONT = "small", colors = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, a = 1 } end }),
    width = function(text) return #tostring(text) * 6 end,
    fit = function(text) return text end,
    wrap = function(text) return { text } end,
}

local function obj(class, fields)
    local item = { classes = { InventoryItem = true, [class] = true } }
    for key, value in pairs(fields) do
        if type(value) == "function" then item[key] = value else item[key] = function() return value end end
    end
    return item
end

local function tags(...)
    local set = {}
    for _, tag in ipairs({ ... }) do set[tag] = true end
    return function(_, tag) return set[tag] == true end
end

local function ammo(fullType)
    return { getItemKey = function() return fullType end }
end
AmmoType = { SHOTGUN_SHELLS = ammo("Base.ShotgunShells") }

for _, name in ipairs({ "ItemFormulas", "ItemLinks", "ItemCatalog", "ItemSlots", "ItemStats", "ItemCard" }) do
    package.loaded["LootBox/" .. name] = nil
end
local Stats = require "LootBox/ItemStats"
local Card = require "LootBox/ItemCard"

local function fixture()
    f = { now = 100000, text = {}, perks = {}, sandbox = {}, panic = 0, equipped = {}, worn = {} }
    local chr = {}
    function chr:getPerkLevel(perk) return f.perks[perk] or 0 end
    function chr:getPrimaryHandItem() return f.primary end
    function chr:getSecondaryHandItem() return f.secondary end
    function chr:getMoodles() return { getMoodleLevel = function(_, moodle) if moodle == MoodleType.PANIC then return f.panic end end } end
    function chr:getVehicle() return f.vehicle end
    function chr:hasEquippedTag(tag) return f.equipped[tag] == true end
    function chr:hasWornTag(tag) return f.worn[tag] == true end
    function chr:getWornItem(location) if location == ItemBodyLocation.AMMO_STRAP then return f.strap end end
    f.chr = chr
    AllInfo = nil
    Fishing = nil
    Card.forget()
end

local function row(model, label)
    for _, group in ipairs(model.groups) do
        for _, r in ipairs(group.rows) do if r.label == label then return r end end
    end
end

local function expect(model, label, value)
    local found = row(model, label)
    assert(found and found.text == value, label .. ": expected " .. value .. ", got " .. (found and found.text or "no row"))
    return found
end

local function card(item, opts) return Stats.card(item, f.chr, opts) end
local passed = 0
local function test(name, run)
    fixture()
    run()
    passed = passed + 1
    print("PASS " .. name)
end

test("unindexed ammo holders use the count, caliber and declared guns of the hovered instance", function()
    local current, caliber = 6, ammo("Other.NineMillimeter")
    local magazine = obj("InventoryItem", {
        getFullType = "Other.Magazine", getMaxAmmo = 15, getCurrentAmmoCount = function() return current end,
        getAmmoType = function() return caliber end, getGunTypeString = "Carbine, Pistol",
    })
    local initial = Card.model(magazine, 0)
    expect(initial, "Ammo count", "6/15")
    expect(initial, "Ammo type", "Other.NineMillimeter")
    expect(initial, "Gun type", "Carbine, Pistol")
    current, caliber = 0, ammo("Other.TrainingRound")
    f.now = f.now + Card.CACHE_MS
    local empty = Card.model(magazine, 0)
    expect(empty, "Ammo count", "0/15")
    expect(empty, "Ammo type", "Other.TrainingRound")
    -- InventoryItem tests count and caliber independently.
    local case = obj("InventoryItem", { getMaxAmmo = 20, getCurrentAmmoCount = 0 })
    expect(card(case), "Ammo count", "0/20")
    local bottle = obj("InventoryItem", { getMaxAmmo = 0, getAmmoType = caliber })
    expect(card(bottle), "Ammo type", "Other.TrainingRound")
    assert(not row(card(bottle), "Ammo count"))
end)

test("a loaded chamber remains visible with no magazine and rack warnings follow the stock gates", function()
    local loaded, chambered, spent, inserted, jammed = 0, true, false, false, false
    local pistol = obj("HandWeapon", {
        isRanged = true, getMaxAmmo = 15, getMagazineType = "Base.9mmClip", haveChamber = true,
        getAmmoType = ammo("Base.Bullets9mm"), getCurrentAmmoCount = function() return loaded end,
        isRoundChambered = function() return chambered end, isSpentRoundChambered = function() return spent end,
        isContainsClip = function() return inserted end, isJammed = function() return jammed end,
    })
    local model = card(pistol)
    expect(model, "Ammo", "0/15")
    expect(model, "Chamber", "1 live round")
    expect(model, "Fires", "Bullets9mm from a 9mmClip")
    assert(expect(model, "Magazine", "Missing").valueTone == "bad")
    chambered = false
    assert(not row(card(pistol), "Chamber"), "No rack warning when there is nothing to feed")
    loaded, inserted = 4, true
    model = card(pistol)
    expect(model, "Ammo", "4/15")
    expect(model, "Magazine", "Inserted")
    assert(expect(model, "Chamber", "No round in chamber. Rack it.").valueTone == "bad")
    spent = true
    expect(card(pistol), "Chamber", "Spent round in chamber. Rack it.")
    jammed = true
    model = card(pistol)
    assert(expect(model, "Action", "Jammed").valueTone == "bad")
    assert(not row(model, "Chamber"), "The jam warning takes precedence over the rack warning")

    local revolver = obj("HandWeapon", { isRanged = true, getMaxAmmo = 6, getCurrentAmmoCount = 2, getSpentRoundCount = 3 })
    model = card(revolver)
    expect(model, "Ammo", "2/6")
    expect(model, "Spent rounds", "3/6")
    assert(not row(model, "Chamber") and not row(model, "Magazine"))
end)

test("firearm getter values and effective values stay separate from the wear roll and jam state", function()
    f.perks = { Aiming = 3, Strength = 6, Maintenance = 10 }
    f.sandbox.FirearmNoiseMultiplier = 0.5
    local condition = 10
    local gun = obj("HandWeapon", {
        isRanged = true, isMelee = false, getConditionMax = 10, getConditionLowerChance = 200,
        getCondition = function() return condition end, getJamGunChance = 1,
        getMaxRange = function(_, chr) return chr and 15 + chr:getPerkLevel("Aiming") / 2 or 15 end,
        getHitChance = 50, getAimingPerkHitChanceModifier = 4, getMinSightRange = 2, getMaxSightRange = 6,
        getCriticalChance = 20, getAimingPerkCritModifier = 6, getSoundRadius = 100, getMaxHitCount = 9,
    })
    local model = card(gun)
    expect(model, "Base range", "15 tiles")
    expect(model, "Your range", "16.5 tiles")
    expect(model, "Base hit chance", "50%")
    -- At best range, 50 + 4 x 3 + 15; roll 0..99 with an inclusive upper bound.
    expect(model, "Hit chance at best range", "78% (standing still, calm, well lit)")
    expect(model, "Base critical chance", "20%")
    expect(model, "Critical chance", "53% (best range, standing still)") -- 20 + 6 x 3 + 15
    expect(model, "Base noise radius", "100 tiles")
    expect(model, "Heard from outdoors", "50 tiles")
    expect(model, "Max targets per shot", "9")
    -- CombatManager calls damageCheck with no Maintenance adjustment: 1 in 200.
    expect(model, "Wear per shot", "0.5%")
    -- Rand.Next(0) returns zero, which makes Rand.NextBool(0) true on every shot.
    gun.getConditionLowerChance = function() return 0 end
    expect(card(gun), "Wear per shot", "100%")
    expect(model, "Jam chance", "1%")
    assert(not row(model, "Action"))
    f.sandbox.FirearmJamMultiplier = 200
    expect(card(gun), "Jam chance", "100%")
    condition = 0
    model = card(gun)
    assert(not row(model, "Jam chance") and model.notes[1].text == "Broken")
end)

test("the game's reload events use panic, matching gear and driving, with a different rack speed", function()
    f.perks.Reloading, f.panic = 4, 3
    f.worn.magazines = true
    f.vehicle = { getDriver = function() return f.chr end }
    f.primary = obj("InventoryItem", { getDisplayName = "Unrelated held item" })
    local pistol = obj("HandWeapon", { isRanged = true, getMagazineType = "Base.9mmClip", getAmmoType = ammo("Base.Bullets9mm") })
    -- Reload: (.8 + .4 - .15) x 1.15 x .8 = .966. The loaded gun is taken to be in the main hand.
    -- Insert 1.5/.966 = 1.55, eject 1.2/.966 = 1.24. Rack uses (.8 + .16) x 1.15 x .8 = .8832.
    local model = card(pistol)
    expect(model, "Insert magazine", "1.55 s (est., main hand)")
    expect(model, "Eject magazine", "1.24 s (est., main hand)")
    expect(model, "Rack", "1.36 s (est., main hand)")
    assert(not row(model, "Load one round"))
    f.vehicle.getDriver = function() return f.primary end
    expect(card(pistol), "Insert magazine", "1.24 s (est., main hand)") -- 1.5 / 1.2075 as passenger

    local shotgun = obj("HandWeapon", {
        isRanged = true, getWeaponReloadType = WeaponReloadType.SHOTGUN, getAmmoType = AmmoType.SHOTGUN_SHELLS,
    })
    expect(card(shotgun), "Load one round", "0.79 s (est., main hand)") -- .833 / 1.05 without a shell strap
    f.strap = obj("Clothing", { getClothingItem = {}, getClothingItemName = "AmmoStrap_Shells" })
    expect(card(shotgun), "Load one round", "0.69 s (est., main hand)") -- .833 / 1.2075
    expect(card(shotgun), "Rack", "0.54 s (est., main hand)") -- .6 / 1.104
    f.strap, f.worn.magazines, f.worn.shells = nil, false, true
    expect(card(shotgun), "Load one round", "0.79 s (est., main hand)") -- Worn shells alone do not enter the strap branch.
    f.equipped.shells = true
    expect(card(shotgun), "Load one round", "0.69 s (est., main hand)")
end)

test("direct-feed action timing comes from the weapon's reload type", function()
    f.perks.Reloading = 2 -- .8 + .2 = 1, so each game-supplied time reads directly.
    for _, case in ipairs({
        { WeaponReloadType.REVOLVER, "0.95 s" }, { WeaponReloadType.BOLT_ACTION_NO_MAG, "0.59 s" },
        { WeaponReloadType.DOUBLE_BARREL_SHOTGUN, "2.5 s" }, { WeaponReloadType.HANDGUN, "1 s" },
    }) do
        local gun = obj("HandWeapon", { isRanged = true, getWeaponReloadType = case[1], getAmmoType = ammo("Base.Round") })
        expect(card(gun), "Load one round", case[2] .. " (est., main hand)")
    end
end)

test("a headed weapon keeps its repairs, zero sharpness cap, warnings and one-target estimates", function()
    f.text.Tooltip_AllInfo_Swing_Bat = "Swung"
    f.perks = { LongBlade = 6, SmallBlunt = 4, Strength = 5, Maintenance = 1 }
    local weapon = obj("HandWeapon", {
        isOfWeaponCategory = tags("LONG_BLADE", "SMALL_BLUNT"),
        getPerk = obj("Perk", { getName = "Long Blade" }), getCriticalChance = 30,
        getScriptItem = obj("Script", { getSwingAnim = "Bat" }), getSwingAnim = "Heavy",
        getMaxRange = function(_, chr) return chr and 1.8 or 1.5 end, getMaxHitCount = 3,
        isTwoHandWeapon = true, isUseEndurance = true, getWeight = 3, getEnduranceMod = 1,
        muscleStrainMod = function() return 0.55 end, getBaseSpeed = 1,
        hasHeadCondition = true, getHeadCondition = 0, getHeadConditionMax = 10, getHeadConditionLowerChance = 60,
        getCondition = 8, getConditionMax = 10, getConditionLowerChance = 0,
        hasSharpness = true, getSharpness = 0, getMaxSharpness = 0,
        getHaveBeenRepaired = 2, hasTimesHeadRepaired = true, getTimesHeadRepaired = 1,
        getBloodLevel = 0.125, isCantAttackWithLowestEndurance = true, hasTag = tags(ItemTag.NO_MAINTENANCE_XP),
    })
    local getPerkLevel = f.chr.getPerkLevel
    function f.chr:getPerkLevel(perk)
        if perk == weapon:getPerk() then return 6 end
        return getPerkLevel(self, perk)
    end
    f.primary = weapon
    local model = card(weapon)
    expect(model, "Weapon type", "Long Blade (yours: 6)")
    expect(model, "Range", "1.8 tiles")
    expect(model, "Swing", "Swung")
    expect(model, "Targets per swing", "3")
    expect(model, "Base critical chance", "30%")
    -- Crit chooses the last matching category, Small Blunt. One hand reduces 30 to 20, then skill adds 12.
    expect(model, "Critical chance", "32% (from front, full swing, one hand)")
    -- One-hand strain: (3 x .15 x .3 + 3 / 1.5 / 10) x 8 x .55 x .65 x 2.5 = 2.39525.
    expect(model, "Arm strain per hit", "2.40% (1 target, one hand)")
    -- (0.8 + 0.03 x (6 + 4 - 1)) / 0.8 = 1.3375.
    expect(model, "Speed vs untrained", "134%")
    expect(model, "Head condition", "0/10")
    expect(model, "Sharpness", "0%")
    expect(model, "Can sharpen to", "0%")
    expect(model, "Handle repaired", "2 times")
    expect(model, "Head repaired", "1 time")
    expect(model, "Bloody", "13%")
    assert(expect(model, "Max exertion", "Unusable").valueTone == "bad")
    expect(model, "Maintenance XP", "None")
    -- Base 0 + Maintenance 1 + floor((6 + 4 - 1) / 2) = 5, so the handle lasts 8 x 5.
    expect(model, "Handle wear per hit", "20%")
    expect(model, "Hits until the handle breaks", "40")
    expect(model, "Hits until head wears out", "0")
    f.secondary = weapon
    -- Two-hand strain: 0.135 x 8 x .55 x .5 x .65 x 2.5 = 0.482625.
    expect(card(weapon), "Arm strain per hit", "0.48% (1 target, both hands)")
end)

test("stock weapon rows apply outside the melee kind and AllInfo can reveal fishing combat rows", function()
    Fishing = { rods = { ["Base.FishingRod"] = 1 } }
    local rod = obj("HandWeapon", {
        getFullType = "Base.FishingRod",
        getCondition = 4, getConditionMax = 8, hasHeadCondition = true, getHeadCondition = 2, getHeadConditionMax = 4,
        hasTag = tags(ItemTag.FISHING_ROD), getMinDamage = 0.3, getMaxDamage = 0.5,
        getCriticalChance = 10, getFireMode = "Single",
    })
    local model = card(rod)
    expect(model, "Head condition", "2/4")
    expect(model, "Damage", "0.3-0.5")
    expect(model, "Fire mode", "Single")
    assert(not row(model, "Critical chance"))
    AllInfo = { enabled = function(option) assert(option == "HideFishingCombat"); return false end }
    expect(card(rod), "Base critical chance", "10%")
    AllInfo.enabled = function() error("provider unavailable") end
    assert(not row(card(rod), "Critical chance"))
end)

test("mounted slots and live battery charge come from the parts on the gun", function()
    f.text.Tooltip_weapon_Scope = "Sight"
    local charge = 0.35
    local sight = obj("WeaponPart", {
        getFullType = "Other.Sight", getName = "Mounted test sight", getPartType = "Scope", hasTag = tags(ItemTag.USES_BATTERY),
        getCurrentUsesFloat = function() return charge end, getMountOn = list({ "Other.HiddenPistol", "Base.Pistol" }),
    })
    local hidden = obj("WeaponPart", {
        getName = "Hidden charge", getPartType = "Laser", hasTag = tags(ItemTag.USES_BATTERY, ItemTag.HIDE_REMAINING),
        getCurrentUsesFloat = 0.4,
    })
    local pistol = obj("HandWeapon", {
        isRanged = true, getCondition = 8, getConditionMax = 10, getAllWeaponParts = list({ sight, hidden }),
    })
    local mounted = row(card(pistol), "Mounted")
    assert(#mounted.items == 2 and mounted.items[1].text == "Sight: Mounted test sight (35% battery)")
    assert(mounted.items[2].text == "Laser: Hidden charge" and not row(card(pistol), "Takes"))
    charge = 0
    assert(row(card(pistol), "Mounted").items[1].text == "Sight: Mounted test sight (0% battery)")
    expect(card(sight), "Battery remaining", "0%")
    expect(card(sight), "Fits", "Other.HiddenPistol, Pistol")
    assert(not row(card(hidden), "Battery remaining"))
end)

test("unchanged base stats fold while live readiness stays visible", function()
    local function pistol(loaded)
        return obj("HandWeapon", {
            isRanged = true, getDisplayName = "M9", getMaxRange = 15, getMaxAmmo = 15, getCurrentAmmoCount = loaded,
            getMagazineType = "Base.9mmClip", isContainsClip = true, haveChamber = true, isRoundChambered = true,
        })
    end
    f.primary = pistol(8)
    local hovered = pistol(4)
    local model = Card.model(hovered, 0)
    assert(model.folded > 0 and not row(model, "Base range"))
    assert(expect(model, "Ammo", "4/15").delta == nil)
    expect(model, "Chamber", "1 live round")
    f.shift = true
    expect(Card.model(hovered, 0), "Base range", "15 tiles")
end)

print(passed .. " weapon card cases passed")
