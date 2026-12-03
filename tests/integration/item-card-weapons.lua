-- The real item card with doubles for the game's inventory and character APIs.
if package then package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path end
next = nil

local f
local function list(values)
    return { size = function() return #values end, get = function(_, index) return values[index + 1] end }
end

function getTextOrNull(key) return f and f.text[key] end
function getItemNameFromFullType(fullType)
    assert(fullType:find(".", 1, true), "Game translation needs a module.type ID")
    return fullType:gsub("^Base%.", "")
end
function getSpecificPlayer(index) if index == 0 then return f.chr end end
local function color(r, g, b)
    return { getR = function() return r end, getG = function() return g end, getB = function() return b end }
end
function getCore()
    return {
        getScreenWidth = function() return 1000 end, getScreenHeight = function() return 800 end,
        getGoodHighlitedColor = function() return color(0.125, 0.75, 0.25) end,
        getBadHighlitedColor = function() return color(0.875, 0.25, 0.125) end,
    }
end
function getDebug() return f.debug end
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
ItemTag = { USES_BATTERY = "battery", HIDE_REMAINING = "hide", NO_MAINTENANCE_XP = "noXP", FISHING_SPEAR = "spear",
    RELOAD_FAST_MAGAZINES = "magazines", RELOAD_FAST_SHELLS = "shells", RELOAD_FAST_BULLETS = "bullets",
    FISHING_ROD = "rod", FISHING_NET = "net", FISHING_SPEAR = "spear" }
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
    Fishing = nil
    ISReloadWeaponAction = nil
    getScriptManager = nil
    Card.forget()
end

local function row(model, label)
    for _, group in ipairs(model and model.groups or {}) do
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
        getSpentRoundCount = 1,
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
    assert(not row(model, "Spent rounds"))
    spent = true
    expect(card(pistol), "Chamber", "Spent round in chamber. Rack it.")
    jammed = true
    model = card(pistol)
    assert(expect(model, "Action", "Jammed").valueTone == "bad")
    assert(not row(model, "Chamber"), "The jam warning takes precedence over the rack warning")
    assert(not row(model, "Spent rounds"))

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
    expect(model, "Your range", "16.5 tiles")
    expect(model, "Base hit chance", "50%")
    -- At best range, 50 + 4 x 3 + 15; roll 0..99 with an inclusive upper bound.
    expect(model, "Hit chance at best range", "78% (standing still, calm, well lit)")
    expect(model, "Base critical chance", "20%")
    expect(model, "Critical chance", "53% (best range, standing still)") -- 20 + 6 x 3 + 15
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

test("a gun's base hit and crit chance are set against the gun it replaces by the card's own comparison", function()
    local function gun(range, hit, crit, noise)
        return obj("HandWeapon", { isRanged = true, getMaxRange = range, getHitChance = hit,
            getCriticalChance = crit, getSoundRadius = noise })
    end
    f.primary = gun(15, 45, 20, 100)
    local hovered = gun(15.5, 50, 25, 120)
    local model = card(hovered)
    assert(expect(model, "Base hit chance", "50%").delta == "+5%")
    local crit = expect(model, "Base critical chance", "25%")
    assert(crit.delta == "+5%" and crit.tone == "good")
    -- The range and the noise are the "Your range" and "Heard from outdoors" rows, not repeated.
    assert(not row(model, "Base range") and not row(model, "Base noise radius"))
    -- Equal numbers fold away until Shift is held.
    local close = gun(15, 45, 20, 100)
    assert(not row(card(close), "Base hit chance") and expect(card(close, { all = true }), "Base hit chance", "45%").delta == nil)
end)

test("damage and sight ranges keep their changes when their text reads the weapon's own endpoints", function()
    local function melee(low, high, crit, always)
        return obj("HandWeapon", { getMinDamage = low, getMaxDamage = high, getCriticalChance = crit,
            isAlwaysKnockdown = always or false, getBaseSpeed = 1 })
    end
    f.primary = melee(1.5, 3, 20)
    -- 1-2 against 1.5-3: the middles are 1.5 and 2.25, 0.75 less.
    local model = card(melee(1, 2, 20, true))
    local damage = expect(model, "Damage", "1-2")
    assert(damage.delta == "-0.75" and damage.tone == "bad", tostring(damage.delta))
    -- A weapon that always crits is 100 against 20: 80 more.
    local crit = row(model, "Critical chance")
    assert(crit.text == "Always" and crit.delta == "+80%" and crit.tone == "good", tostring(crit.delta))
    local function gun(low, high)
        return obj("HandWeapon", { isRanged = true, getMinSightRange = low, getMaxSightRange = high })
    end
    f.primary = gun(2, 8)
    local sights = expect(card(gun(2, 6)), "Best range", "2-6 tiles")
    assert(sights.delta == "-2 tiles" and sights.tone == "bad", tostring(sights.delta))
end)

test("two swing speeds that read alike but are written with their own grips are not folded together", function()
    -- calculateCombatSpeed with no skills: 0.8 x base speed, x1.15. 0.9996 gives 0.91963 and 1.0054 gives 0.92497,
    -- both "x0.92" to two places, but one weapon is swung in both hands and the other in one.
    local function swung(base, twoHanded)
        return obj("HandWeapon", { getBaseSpeed = base, isTwoHandWeapon = twoHanded, getMinDamage = 1, getMaxDamage = 1 })
    end
    f.primary = swung(1.0054, false)
    local row = expect(card(swung(0.9996, true)), "Swing speed", "x0.92 (both hands, rested)")
    -- Each is written for its own weapon, so the change stays: 0.00534 reads 0.01, and less speed is worse.
    assert(row.delta == "-0.01" and row.tone == "bad", tostring(row.delta))
end)

test("a change that both rows write the same way is not a change", function()
    local function gun(range)
        return obj("HandWeapon", { isRanged = true, getMaxRange = range })
    end
    f.primary = gun(15)
    -- Two ranges that both read 15 tiles: no "+0.03 tiles" in green.
    -- Written the same, they count as unchanged and fold until Shift; shown, they carry no change.
    assert(not row(card(gun(15.03125)), "Your range"), "unchanged rows fold")
    local reach = expect(card(gun(15.03125), { all = true }), "Your range", "15 tiles")
    assert(reach.delta == nil and reach.tone == nil, tostring(reach.delta))
    reach = expect(card(gun(15.5)), "Your range", "15.5 tiles")
    assert(reach.delta == "+0.5 tiles" and reach.tone == "good")
end)

test("the game's reload events use panic, matching gear and driving, with a different rack speed", function()
    f.perks.Reloading, f.panic = 4, 3
    f.worn.magazines = true
    f.vehicle = { getDriver = function() return f.chr end }
    f.primary = obj("InventoryItem", { getDisplayName = "Unrelated held item" })
    ISReloadWeaponAction = { canRack = function(gun) return gun:isJammed() end }
    local pistol = obj("HandWeapon", { isRanged = true, getMagazineType = "Base.9mmClip", getAmmoType = ammo("Base.Bullets9mm"), isJammed = true })
    -- Reload: (.8 + .4 - .15) x 1.15 x .8 = .966. The loaded gun is taken to be in the main hand.
    -- Insert 1.5/.966 = 1.55, eject 1.2/.966 = 1.24. Rack uses (.8 + .16) x 1.15 x .8 = .8832.
    local model = card(pistol)
    expect(model, "Insert magazine", "1.55 s (server animation est., main hand)")
    expect(model, "Eject magazine", "1.24 s (server animation est., main hand)")
    expect(model, "Rack", "1.36 s (server animation est., main hand)")
    assert(not row(model, "Load one round"))
    f.vehicle.getDriver = function() return f.primary end
    expect(card(pistol), "Insert magazine", "1.24 s (server animation est., main hand)") -- 1.5 / 1.2075 as passenger

    local shotgun = obj("HandWeapon", {
        isRanged = true, getWeaponReloadType = WeaponReloadType.SHOTGUN, getAmmoType = AmmoType.SHOTGUN_SHELLS, isJammed = true,
    })
    expect(card(shotgun), "Load one round", "0.79 s (server animation est., main hand)") -- .833 / 1.05 without a shell strap
    f.strap = obj("Clothing", { getClothingItem = {}, getClothingItemName = "AmmoStrap_Shells" })
    expect(card(shotgun), "Load one round", "0.69 s (server animation est., main hand)") -- .833 / 1.2075
    expect(card(shotgun), "Rack", "0.54 s (server animation est., main hand)") -- .6 / 1.104
    f.strap, f.worn.magazines, f.worn.shells = nil, false, true
    expect(card(shotgun), "Load one round", "0.79 s (server animation est., main hand)") -- Worn shells alone do not enter the strap branch.
    f.equipped.shells = true
    expect(card(shotgun), "Load one round", "0.69 s (server animation est., main hand)")
end)

test("direct-feed action timing comes from the weapon's reload type", function()
    f.perks.Reloading = 2 -- .8 + .2 = 1, so each game-supplied time reads directly.
    for _, case in ipairs({
        { WeaponReloadType.REVOLVER, "0.95 s" }, { WeaponReloadType.BOLT_ACTION_NO_MAG, "0.59 s" },
        { WeaponReloadType.HANDGUN, "1 s" },
    }) do
        local gun = obj("HandWeapon", { isRanged = true, getWeaponReloadType = case[1], getAmmoType = ammo("Base.Round") })
        expect(card(gun), "Load one round", case[2] .. " (server animation est., main hand)")
    end
end)

test("one reload event loads both barrels or all available rounds on any bulk-load script", function()
    f.perks.Reloading = 2
    local loaded, spent = 0, 0
    local double = obj("HandWeapon", { isRanged = true, getAmmoType = AmmoType.SHOTGUN_SHELLS, getMaxAmmo = 2,
        getCurrentAmmoCount = function() return loaded end, getSpentRoundCount = function() return spent end,
        getWeaponReloadType = WeaponReloadType.DOUBLE_BARREL_SHOTGUN, isInsertAllBulletsReload = true })
    -- canRack's no-chamber branches for this gun accept a live or spent shell.
    -- The fixture leaves the engine predicate at its own boundary.
    ISReloadWeaponAction = { canRack = function(gun)
        assert(gun == double)
        return gun:getCurrentAmmoCount() > 0 or gun:getSpentRoundCount() > 0
    end }
    local function refresh()
        f.now = f.now + Card.CACHE_MS
        return Card.model(double, 0)
    end
    local model = refresh()
    expect(model, "Load up to two shells", "2.5 s (server animation est., main hand)")
    assert(not row(model, "Load one round"))
    assert(not row(model, "Rack"))
    spent = 1
    expect(refresh(), "Rack", "1.36 s (server animation est., main hand)") -- 1.2 / (.8 + 2 x .04)
    loaded, spent = 1, 0
    expect(refresh(), "Rack", "1.36 s (server animation est., main hand)")
    loaded = 0
    assert(not row(refresh(), "Rack"))
    ISReloadWeaponAction = nil
    local cylinder = obj("HandWeapon", { isRanged = true, getAmmoType = ammo("Base.Bullets38"), getMaxAmmo = 6,
        getWeaponReloadType = WeaponReloadType.REVOLVER, isInsertAllBulletsReload = true })
    f.primary = double
    assert(expect(card(cylinder), "Load all available rounds", "0.95 s (server animation est., main hand)").delta == nil)
    assert(not row(card(cylinder), "Load one round"))
end)

test("a headed weapon keeps its repairs, zero sharpness cap, warnings and one-target estimates", function()
    f.perks = { LongBlade = 6, SmallBlunt = 4, Strength = 5, Maintenance = 1 }
    local weapon = obj("HandWeapon", {
        isOfWeaponCategory = tags("LONG_BLADE", "SMALL_BLUNT"),
        getPerk = obj("Perk", { getName = "Long Blade" }), getCriticalChance = 30,
        getSwingAnim = "Heavy",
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
    expect(model, "Weapon skill", "Long Blade (yours: 6)")
    expect(model, "Range", "1.8 tiles")
    assert(not row(model, "Swing animation (debug)"), "Only the game's debug tooltip names the animation")
    f.debug = true
    expect(card(weapon), "Swing animation (debug)", "Heavy")
    f.debug = false
    expect(model, "Targets per swing", "3")
    expect(model, "Base critical chance", "30%")
    -- Crit chooses the last matching category, Small Blunt. One hand reduces 30 to 20, then skill adds 12.
    expect(model, "Critical chance", "32% (from front, full swing, one hand)")
    -- One-hand strain: (3 x .15 x .3 + 3 / 1.5 / 10) x 8 x .55 x .65 x 2.5 = 2.39525.
    expect(model, "Arm strain per hit", "2.4% (1 target, one hand)")
    -- With both hands on it instead: .135 x 8 x .55 x .5 x .65 x 2.5 = .482625.
    expect(model, "Arm strain with both hands", "0.48% (1 target, both hands)")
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
    assert(not row(card(weapon), "Arm strain with both hands"), "Already in both hands")
end)

test("a weapon's skill is the game's own, and its base crit reads as the roll's does", function()
    local spear = obj("Perk", { getName = "Spear" })
    Perks.Spear = spear
    f.perks[spear], f.perks.LongBlade, f.perks.SmallBlunt = 6, 2, 1
    f.sandbox["ZombieLore.Toughness"] = 1
    local weapon = obj("HandWeapon", {
        isOfWeaponCategory = tags("LONG_BLADE", "SPEAR", "SMALL_BLUNT"),
        getPerk = obj("Perk", { getName = "Long Blade" }), getCriticalChance = 12.5,
        getBaseSpeed = 1,
    })
    local model = card(weapon)
    -- The skill row is the one the game names with getPerk; there is no second opinion on the weapon's type.
    expect(model, "Weapon skill", "Long Blade (yours: 0)")
    assert(not row(model, "Weapon type"))
    -- The same raw chance reads the same on a gun and a melee weapon.
    expect(model, "Base critical chance", "13%")
    local gun = obj("HandWeapon", { isRanged = true, getCriticalChance = 12.5 })
    expect(card(gun), "Base critical chance", "13%")
    Perks.Spear = nil
end)

test("a fishing rod gets the game's weapon rows and none of the combat rows; a net or spear that is a melee weapon keeps them all", function()
    local combatRows = { "Critical damage", "Range", "Wear per hit", "Hits until broken", "Critical chance", "Your hit power",
        "Knockback", "Stamina per hit", "Heard from", "Targets per swing", "Weapon skill", "Base critical chance" }
    local function weapon(tag, fullType)
        return obj("HandWeapon", {
            getFullType = fullType or "Base.Thing", hasTag = tags(tag), getMinDamage = 0.5, getMaxDamage = 1, getCriticalChance = 20,
            getCriticalDamageMultiplier = 2, getMaxRange = 1.2, getPushBackMod = 2, getSoundRadius = 5, getBaseSpeed = 1,
            getConditionLowerChance = 20, getCondition = 6, getConditionMax = 10, getTreeDamage = 2, getEnduranceMod = 1,
            getMaxHitCount = 2, getPerk = obj("Perk", { getName = "Blunt" }), isTwoHandWeapon = false,
            getFireMode = "Single",
            getScriptItem = obj("Script", { containsWeaponCategory = tags("BLUNT") }),
        })
    end
    local function has(model, labels, want, what)
        for _, label in ipairs(labels) do
            assert((row(model, label) ~= nil) == want, what .. (want and " lacks " or " drew ") .. label)
        end
    end
    -- A plain club shows them all, so the double really would draw each one.
    has(card(weapon("none"), { all = true }), combatRows, true, "club")
    -- A rod, by its tag or by the game's fishing table, is not fought with.
    Fishing = { rods = { ["Other.TableRod"] = 1 } }
    for _, rod in ipairs({ weapon(ItemTag.FISHING_ROD), weapon("none", "Other.TableRod") }) do
        local model = card(rod, { all = true })
        has(model, combatRows, false, "rod")
        expect(model, "Damage", "0.5-1")
        expect(model, "Condition", "6/10")
        expect(model, "Fire mode", "Single")
    end
    -- A melee weapon tagged as a net, or a spear, is a weapon first and keeps every row.
    has(card(weapon(ItemTag.FISHING_NET), { all = true }), combatRows, true, "net")
    has(card(weapon(ItemTag.FISHING_SPEAR), { all = true }), combatRows, true, "spear")
end)

test("a firearm's wear per shot is the game's own shot roll, without Maintenance", function()
    f.perks = { Maintenance = 10 }
    local function gun(chance, condition)
        return obj("HandWeapon", { isRanged = true, isMelee = false, getConditionLowerChance = chance,
            getCondition = condition, getConditionMax = 15 })
    end
    -- The stock M9's chance is 200. CombatManager rolls a shot without Maintenance: 1 / 200 = 0.5%.
    expect(card(gun(200, 15)), "Wear per shot", "0.5%")
    -- A held gun with chance 100 wears 1% a shot: the hovered one wears less.
    f.primary = gun(100, 15)
    local change = expect(card(gun(200, 14)), "Wear per shot", "0.5%")
    assert(change.delta == "-0.5%" and change.tone == "good", "delta " .. tostring(change.delta))
    -- A chance of 0 rolls every shot (Rand.Next(0) is zero).
    f.primary = nil
    expect(card(gun(0, 15)), "Wear per shot", "100%")
end)

test("each HandWeapon archetype draws exactly one handle and head repair row", function()
    for _, case in ipairs({ {}, { isRanged = true }, { getExplosionPower = 1 }, { hasTag = tags(ItemTag.FISHING_ROD) } }) do
        case.hasTimesHeadRepaired, case.getTimesHeadRepaired, case.getHaveBeenRepaired = true, 1, 2
        case.getMinDamage, case.getMaxDamage = 0.3, 0.5
        local model = card(obj("HandWeapon", case), { all = true })
        expect(model, "Handle repaired", "2 times")
        expect(model, "Head repaired", "1 time")
        assert(not row(model, "Handle repairs") and not row(model, "Head repairs"))
        local seen = {}
        for _, group in ipairs(model.groups) do
            for _, entry in ipairs(group.rows) do
                assert(not seen[entry.label], "Repeated row " .. entry.label)
                seen[entry.label] = true
            end
        end
    end
end)

test("the stock literal default hook is read without changing rod data, and the fitted tackle has its own rows", function()
    f.perks.Fishing = 2
    function f.chr:getModData() return { Fishing_IsFirstFishing = true } end
    Fishing = { rods = { ["Base.FishingRod"] = 1.25 }, breakRodReplacement = { ["Base.FishingRod"] = "Base.BrokenFishingRod" },
        line = { ["Base.FishingLine"] = 0.2 / 15, ["Other.Tackle"] = 0.125 },
        hook = { ["Base.FishingHook"] = 1.2, ["Other.Tackle"] = 0.8 } }
    local hook = obj("Script", { getDisplayName = "Fishing Hook" })
    local line = obj("Script", { getDisplayName = "Fishing Line" })
    local scripts = { FishingHook = hook, ["Base.FishingHook"] = hook, FishingLine = line, ["Base.FishingLine"] = line }
    function getScriptManager() return { FindItem = function(_, id) return scripts[id] end } end
    local data = {}
    local rod = obj("HandWeapon", { getFullType = "Base.FishingRod", getModData = data, hasTag = tags(ItemTag.FISHING_ROD) })
    local function hookWarning(model)
        for _, note in ipairs(model.notes) do
            if note.text == "This hook will not attract fish" then return note.tone end
        end
    end
    local model = card(rod)
    expect(model, "Hook", "Fishing Hook")
    expect(model, "Line", "Fishing Line")
    expect(model, "Fitted hook bite multiplier", "x0") -- Stock seeds FishingHook, absent from the literal-key table.
    assert(data.fishing_HookType == nil)
    -- With no line type saved the game uses Base.FishingLine (FishingRod:getLineTypeCoeff). A new line loses
    -- 0.2 / 15 a wear as FishingRod:damageLine subtracts it: in doubles it is still above 0 after 75 and gone on the 76th.
    expect(model, "Fitted line wears out after", "about 76 wear events")
    assert(hookWarning(model) == "bad")
    data.fishing_HookType, data.fishing_LineType = "FishingHook", "FishingLine"
    model = card(rod)
    expect(model, "Hook", "Fishing Hook")
    expect(model, "Line", "Fishing Line")
    expect(model, "Fitted hook bite multiplier", "x0")
    assert(not row(model, "Fitted line wears out after"))
    data.fishing_HookType, data.fishing_LineType, data.fishing_LineCondition = "Base.FishingHook", "Base.FishingLine", 0.625
    model = card(rod)
    expect(model, "Fitted hook bite multiplier", "x1.2")
    assert(not hookWarning(model))
    -- At a condition of 0.625 the line has ceil(0.625 / (0.2 / 15)) = ceil(46.875) = 47 wear events left.
    expect(model, "Fitted line wears out after", "about 47 wear events")
    assert(row(model, "Line condition").bar.value == 0.625)
    expect(model, "Rod tension", "x1.25")
    expect(model, "Holds high tension", "175 ticks")
    expect(model, "Breaks into", "BrokenFishingRod")
    local tackle = obj("InventoryItem", { getFullType = "Other.Tackle" })
    -- Loose tackle says it once, in the "On a rod" row: a line wearing 0.125 a wear lasts 8, a hook bites x1.2.
    expect(card(tackle), "On a rod", "line, wears out after about 8 wear events")
    expect(card(obj("InventoryItem", { getFullType = "Base.FishingHook" })), "On a rod", "hook, bites x1.2")
    data.fishing_HookType = "FishingHook"
    model = card(rod)
    assert(hookWarning(model) == "bad")
    expect(model, "Holds high tension", "175 ticks")
    expect(model, "Hook", "Fishing Hook")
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
            isRanged = true, getDisplayName = "M9", getHitChance = 50, getMaxAmmo = 15, getCurrentAmmoCount = loaded,
            getMagazineType = "Base.9mmClip", isContainsClip = true, haveChamber = true, isRoundChambered = true,
        })
    end
    f.primary = pistol(8)
    local hovered = pistol(4)
    local model = Card.model(hovered, 0)
    assert(model.folded > 0 and not row(model, "Base hit chance"))
    assert(expect(model, "Ammo", "4/15").delta == nil)
    expect(model, "Chamber", "1 live round")
    f.shift = true
    expect(Card.model(hovered, 0), "Base hit chance", "50%")
end)

print(passed .. " weapon card cases passed")
