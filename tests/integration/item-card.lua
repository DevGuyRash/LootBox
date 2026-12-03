-- The item card beside an item's tooltip: what the item does for this
-- character, against what it would replace. Items, the character, worn items,
-- tooltips and the game's item scripts are doubles written from the game's own
-- sources; ItemCard, ItemStats, ItemCatalog, ItemFormulas, ItemSlots and
-- ItemLinks are real. Every expected number is worked out by hand from the
-- game's formula named beside it.
if package then package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path end
next = nil -- Kahlua has none

local f
local function list(values)
    local l = { values = values or {} }
    function l:size() return #self.values end
    function l:get(index) return self.values[index + 1] end
    function l:add(value) self.values[#self.values + 1] = value end
    return l
end
function getTimestampMs() return f.now end
function getTextOrNull() return nil end
function getText(key) return key end
function getSpecificPlayer(index) return f.players[index] end
function getItemNameFromFullType(fullType) assert(type(fullType) == "string" and fullType:find(".", 1, true), "fullType must contain \".\" i.e. module.type"); return (fullType:gsub("^Base%.", "")) end
-- The player's good and bad highlight colours (Core.getGoodHighlitedColor, getBadHighlitedColor).
local function colorInfo(r, g, b) return { getR = function() return r end, getG = function() return g end, getB = function() return b end } end
function getCore() return { getScreenWidth = function() return f.screenW end, getScreenHeight = function() return f.screenH end,
    getGoodHighlitedColor = function() return colorInfo(0, 1, 0.2) end, getBadHighlitedColor = function() return colorInfo(1, 0, 0) end } end
local function blend(color, r, g, b)
    local function close(x, y) return math.abs(x - y) <= 1e-6 end
    return type(color) == "table" and close(color.r, r) and close(color.g, g) and close(color.b, b)
end
function getSandboxOptions()
    return { getOptionByName = function(_, name)
        if f.sandbox[name] == nil then return nil end
        return { getValue = function() return f.sandbox[name] end }
    end }
end
function isKeyDown(key) return f.keys[key] == true end
Keyboard = { KEY_LSHIFT = 42, KEY_RSHIFT = 54 }
Perks = setmetatable({}, { __index = function(_, name) return name end })
CharacterTrait = setmetatable({}, { __index = function(_, name) return name end })
WeaponCategory = setmetatable({}, { __index = function(_, name) return name end })
ItemTag = { CHOP_TREE = "chop_tree" }
ItemType = { WEAPON = "weapon", WEAPON_PART = "weaponpart" }
BloodBodyPartType = setmetatable({}, { __index = function(_, name) return name end })
Events = { OnGameStart = { Add = function(fn) Events.OnGameStart.fn = fn end } }
package.loaded["LootBox/Log"] = { guard = function(_, run, ...) return run(...) end }
package.loaded["LootBox/App"] = { preference = function(key) return f.preferences[key] ~= false end }
package.loaded["LootBox/UIKit"] = {
    LINE = 10, FONT = "small", colors = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, a = 1 } end }),
    width = function(text) return #tostring(text) * 6 end,
    fit = function(text) return text end,
    wrap = function(text, width)
        local lines, line = {}, ""
        for word in tostring(text):gmatch("%S+") do
            local candidate = line == "" and word or line .. " " .. word
            if line ~= "" and #candidate * 6 > width then lines[#lines + 1], line = line, word else line = candidate end
        end
        lines[#lines + 1] = line
        return lines
    end,
}

-- An object of the given classes whose methods return the given values; a
-- function value is the method itself.
function instanceof(object, class) return type(object) == "table" and object.classes ~= nil and object.classes[class] == true end
local function obj(classes, fields)
    local o = { classes = {} }
    for _, class in ipairs(classes) do o.classes[class] = true end
    for key, value in pairs(fields or {}) do
        if type(value) == "function" then o[key] = value else o[key] = function() return value end end
    end
    return o
end
local function weapon(fields)
    fields.isRanged = fields.isRanged or false
    return obj({ "InventoryItem", "HandWeapon" }, fields)
end
local function categories(...)
    local set = {}
    for _, name in ipairs({ ... }) do set[name] = true end
    return function(_, category) return set[category] == true end
end
local function tags(...)
    local set = {}
    for _, name in ipairs({ ... }) do set[name] = true end
    return function(_, tag) return set[tag] == true end
end

local function fixture()
    f = { now = 100000, preferences = {}, keys = {}, sandbox = {}, perks = {}, traits = {}, worn = {}, screenW = 1000, screenH = 800 }
    local chr = { modData = { Fishing_IsFirstFishing = true } }
    function chr:getPerkLevel(perk) return f.perks[perk] or 0 end
    function chr:hasTrait(trait) return f.traits[trait] == true end
    function chr:getPrimaryHandItem() return f.primary end
    function chr:getSecondaryHandItem() return f.secondary end
    function chr:isEquipped(item) return item == f.primary or item == f.secondary end
    function chr:getHittingMod() return f.hitting or 1 end
    function chr:getFatigueMod() return 1 end
    function chr:getModData() return self.modData end
    function chr:getAlreadyReadPages() return f.readPages or 0 end
    function chr:isRecipeKnown(recipe) return recipe == "known" end
    -- WornItems.setItem takes off what is at the same place, unless that
    -- place holds several, and what that place excludes.
    function chr:getWornItems()
        local entries = {}
        for _, w in ipairs(f.worn) do entries[#entries + 1] = { getItem = function() return w.item end, getLocation = function() return w.location end } end
        return list(entries)
    end
    function chr:getBodyLocationGroup()
        return {
            isMultiItem = function(_, location) return location == "Necklace" end,
            isExclusive = function(_, a, b) return (a == "Jacket" and b == "JacketHat") or (a == "JacketHat" and b == "Jacket") end,
        }
    end
    f.chr = chr
    f.players = { [0] = chr }
    Fishing = nil
    SkillBook = nil
    farming_vegetableconf = nil
    ScriptManager = nil
    package.loaded["LootBox/ItemLinks"] = nil
end

for _, name in ipairs({ "LootBox/ItemFormulas", "LootBox/ItemLinks", "LootBox/ItemCatalog", "LootBox/ItemSlots", "LootBox/ItemStats", "LootBox/ItemCard" }) do
    package.loaded[name] = nil
end
local Stats = require "LootBox/ItemStats"
local Card = require "LootBox/ItemCard"
local Links = require "LootBox/ItemLinks"
local F = require "LootBox/ItemFormulas"

local function row(model, label)
    for _, group in ipairs(model.groups) do
        for _, r in ipairs(group.rows) do if r.label == label then return r, group end end
    end
    return nil
end
local function near(a, b, tolerance) return math.abs(a - b) <= (tolerance or 1e-6) end
local function ctx() return { chr = f.chr, perk = function(name) return f.perks[name] or 0 end } end

local passed = 0
local function test(name, run) fixture(); Links.reset(); Card.forget(); run(); passed = passed + 1; print("PASS " .. name) end

-- A firefighter axe and a baseball bat with the script numbers the game ships.
local function axe(extra)
    local fields = { getDisplayName = "Firefighter Axe", getFullType = "Base.Axe", getMinDamage = 0.8, getMaxDamage = 2,
        getCriticalChance = 20, getCriticalDamageMultiplier = 5, getBaseSpeed = 1, getConditionMax = 13, getCondition = 13,
        getConditionLowerChance = 35, getTreeDamage = 35, getDoorDamage = 35, getActualWeight = 3, getWeight = 3,
        getMaxRange = 1.2, getEnduranceMod = 1, isOfWeaponCategory = categories("AXE"), hasTag = tags("chop_tree"),
        getDamageMod = 1.1, getFatigueMod = 1 }
    for key, value in pairs(extra or {}) do fields[key] = value end
    return weapon(fields)
end
local function bat()
    return weapon({ getDisplayName = "Baseball Bat", getFullType = "Base.BaseballBat", getMinDamage = 0.8, getMaxDamage = 1.1,
        getCriticalChance = 40, getCriticalDamageMultiplier = 2, getBaseSpeed = 1, getConditionMax = 15, getCondition = 15,
        getConditionLowerChance = 20, getTreeDamage = 1, getDoorDamage = 5, getActualWeight = 2, getWeight = 2,
        getMaxRange = 1.25, getEnduranceMod = 1, isOfWeaponCategory = categories("BLUNT"), hasTag = tags(),
        getDamageMod = 1, getFatigueMod = 1 })
end

test("an axe is set against the bat in hand, by what the game works out for this character", function()
    f.perks = { Axe = 4, Blunt = 2, Strength = 6, Fitness = 5, Maintenance = 2 }
    f.hitting = 1.05 -- getHittingMod at Strength 6
    f.primary = bat()
    local model = Stats.card(axe(), f.chr, {})
    assert(model.vs == "vs Baseball Bat", tostring(model.vs))
    -- CombatManager.getDamage and processHitDamage: average 1.4, x1.1 skill, x1.05 Strength,
    -- x(0.3 + 0.1 x level 4), x(1 + 0.32 x (5 - 1)) for a 32% crit (20 + 3 x 4) of x5.
    local damage = row(model, "Your hit power")
    assert(damage.text == "2.58" and damage.tone == "good", damage.text)
    assert(row(model, "Critical chance").text == "32% (from front, full swing, one hand)")
    -- IsoTree.WeaponHit: 160 -> 125 -> 90 -> 55 -> 20 -> -15; the largest tree's 560 takes 16.
    assert(row(model, "Hits to fell a tree").text == "5 (largest 16)")
    -- IsoDoor.WeaponHit at Strength 6 (x1.15): int(80.5) + a tenth of int(241.5) = 104.1 a hit, so 500 takes 5.
    assert(row(model, "Hits to break a door").text == "5")
    -- damageCheck: one in 35 + Maintenance 2 + half of level 4 = 1/39 = 2.564%; 13 condition left.
    assert(row(model, "Wear per hit").text == "2.56%")
    assert(row(model, "Hits until broken").text == "507")
    -- calculateCombatSpeed: 0.8, x0.8 for an axe, +0.12 and +0.1, x1.15.
    assert(row(model, "Swing speed").text == "x0.99 (rested)")
    assert(model.summary[1].text:find("hit power") and model.summary[1].tone == "good", model.summary[1].text)
end)

test("a two-handed weapon with a heavy swing swings 1.2 times faster after the limits, as the game has it", function()
    f.perks = { Blunt = 1, Fitness = 0 }
    local sledge = weapon({ getBaseSpeed = 0.8, isTwoHandWeapon = true, getSwingAnim = "Heavy", isOfWeaponCategory = categories("BLUNT") })
    -- 0.64 + 0 x 0.03, x1.15 = 0.736, raised to 0.8, then x1.2.
    assert(near(F.swingSpeed(sledge, ctx()), 0.96))
end)

test("the sandbox's zombie toughness moves crit chance by 6", function()
    f.perks = { Axe = 4 }
    f.sandbox["ZombieLore.Toughness"] = 1
    assert(near(F.critChance(axe(), ctx()), 0.26))
    f.sandbox["ZombieLore.Toughness"] = 3
    assert(near(F.critChance(axe(), ctx()), 0.38))
end)

test("a strap or pouch worn for the gun's kind of ammo reloads it faster", function()
    ItemTag.RELOAD_FAST_MAGAZINES = "reloadfastmagazines"
    AmmoType = { SHOTGUN_SHELLS = "shells" }
    ItemBodyLocation = { AMMO_STRAP = "AmmoStrap" }
    f.perks.Reloading = 2
    local pistol = weapon({ isRanged = true, getMagazineType = "Base.9mmClip" })
    local shotgun = weapon({ isRanged = true, getAmmoType = "shells" })
    assert(near(F.reloadSpeed(pistol, ctx()), 1.0))
    f.chr.hasWornTag = function(_, tag) return tag == "reloadfastmagazines" end
    assert(near(F.reloadSpeed(pistol, ctx()), 1.15))
    -- Magazine pouches do nothing for a shotgun; a shell strap does.
    assert(near(F.reloadSpeed(shotgun, ctx()), 1.0))
    f.chr.getWornItem = function() return obj({}, { getClothingItem = {}, getClothingItemName = "AmmoStrap_Shells" }) end
    assert(near(F.reloadSpeed(shotgun, ctx()), 1.15))
    ItemTag.RELOAD_FAST_MAGAZINES, AmmoType, ItemBodyLocation = nil, nil, nil
end)

test("other things held are not set against each other: a torch against duct tape", function()
    f.primary = obj({ "InventoryItem", "DrainableComboItem" }, { getDisplayName = "Flashlight", getCurrentUses = 30, getMaxUses = 30 })
    local tape = obj({ "InventoryItem", "DrainableComboItem" }, { getDisplayName = "Duct Tape", getCurrentUses = 10, getMaxUses = 10, getCurrentUsesFloat = 1 })
    local model = Stats.card(tape, f.chr, {})
    assert(model.vs == nil and #model.summary == 0)
end)

test("the weapon level counts as the game does: one below the skill for anything but an axe", function()
    f.perks = { Axe = 4, Blunt = 2 }
    assert(F.weaponLevel(axe(), ctx()) == 4)
    assert(F.weaponLevel(bat(), ctx()) == 1)
    f.perks = { Blunt = 0 }
    assert(F.weaponLevel(bat(), ctx()) == 0)
    f.perks = { Axe = 10, Blunt = 10 }
    assert(F.weaponLevel(weapon({ isOfWeaponCategory = categories("AXE", "BLUNT") }), ctx()) == 10)
end)

test("only what the game lets chop a tree shows tree hits, and an Axe Man chops faster", function()
    f.perks = { Axe = 4 }
    assert(F.treeHits(bat(), ctx()) == nil)
    f.traits.AXEMAN = true
    -- 52.5 a hit: 160 -> 107 -> 54 -> 1 -> -51.
    assert(F.treeHits(axe(), ctx()) == 4)
end)

test("what is held is compared with nothing, and says so", function()
    local held = axe()
    f.primary = held
    local model = Stats.card(held, f.chr, {})
    assert(model.vs == nil and not model.compared)
    assert(model.notes[1].text == "You have this on")
end)

test("unchanged rows fold away until Shift is held", function()
    f.primary = axe()
    local model = Stats.card(axe(), f.chr, {})
    assert(model.folded > 0 and row(model, "Critical chance") == nil)
    local all = Stats.card(axe(), f.chr, { all = true })
    assert(all.folded == 0 and row(all, "Critical chance") ~= nil)
end)

test("a gun's hit chance, crit and jam follow the game's formulas for this character", function()
    f.perks = { Aiming = 3, Strength = 6 }
    local gun = weapon({ isRanged = true, getDisplayName = "M9 Pistol", getFullType = "Base.Pistol", getHitChance = 40,
        getAimingPerkHitChanceModifier = 5, getCriticalChance = 20, getAimingPerkCritModifier = 3, getMinSightRange = 2,
        getMaxSightRange = 6, getMaxRange = function(_, chr) return chr and 16.5 or 15 end, getJamGunChance = 1,
        getConditionMax = 10, getCondition = 10, getMinDamage = 0.6, getMaxDamage = 1, getMaxAmmo = 15,
        getCurrentAmmoCount = 4, isRoundChambered = true, getSoundRadius = 50 })
    -- calculateHitChanceData: 40 + 5 x 3 + the sights' best 15 = 70, rolled as 0..99 <= 70.
    assert(F.hitChance(gun, ctx()) == 71)
    f.traits.MARKSMAN = true
    assert(F.hitChance(gun, ctx()) == 91)
    f.traits.MARKSMAN = nil
    -- calculateCritChance: 20 + 3 x 3 + 15.
    assert(near(F.gunCrit(gun, ctx()), 0.44))
    -- checkJam: 1 by the sandbox, steady hands at Aiming 3 and Strength 6.
    assert(near(F.jamChance(gun, ctx()), 0.01))
    -- Half worn: + (10 - 5) / (8 x 5 / 10) = 1.25 more.
    gun.getCondition = function() return 5 end
    assert(near(F.jamChance(gun, ctx()), 0.0225))
    -- A revolver (no jam chance of its own) never jams, however worn and unsteady.
    f.perks = { Aiming = 0, Strength = 0 }
    local revolver = weapon({ isRanged = true, getJamGunChance = 0, getConditionMax = 10, getCondition = 5 })
    assert(F.jamChance(revolver, ctx()) == 0)
    -- Unsteady hands add 0.5 unless the gun has its spent rounds taken out by hand.
    gun.getCondition = function() return 10 end
    assert(near(F.jamChance(gun, ctx()), 0.015))
    gun.isManuallyRemoveSpentRounds = function() return true end
    assert(near(F.jamChance(gun, ctx()), 0.01))
    f.perks = { Aiming = 3, Strength = 6 }
    -- Sights reach (1 + 3/30) further and (1 - 3/30) closer with Aiming 3.
    local low, high = F.sightRange(gun, ctx())
    assert(near(low, 1.8) and near(high, 6.6))
    assert(F.gunRange(gun, ctx()) == 16.5)
    assert(F.ammoText(F.ammo(gun), gun) == "4/15")
end)

-- The scripts of a pistol that takes a magazine, a revolver loaded by hand,
-- the magazine, the rounds and a part, as ScriptManager gives them.
local function scripts()
    local defs = {
        { full = "Base.Pistol", type = "weapon", ranged = true, magazine = "Base.9mmClip" },
        { full = "Base.Revolver", type = "weapon", ranged = true, ammo = "Base.Bullets38" },
        { full = "Base.9mmClip", type = "normal", ammo = "Base.Bullets9mm" },
        { full = "Base.GunLight", type = "weaponpart", mounts = { "Base.Pistol", "Base.Revolver" } },
        { full = "Base.OldGun", type = "weapon", ranged = true, ammo = "Base.Bullets9mm", hidden = true },
    }
    local items, made = {}, {}
    for _, d in ipairs(defs) do
        items[#items + 1] = obj({}, { getFullName = d.full, getObsolete = false, isHidden = d.hidden == true,
            isItemType = function(_, t) return d.type == t end, isRanged = d.ranged == true,
            getAmmoType = d.ammo and obj({}, { getItemKey = d.ammo }) or function() return nil end })
        made[d.full] = obj({}, { getMagazineType = function() return d.magazine end,
            getMountOn = function() return list(d.mounts or {}) end })
    end
    ScriptManager = { instance = { getAllItems = function() return list(items) end } }
    function instanceItem(fullType) return made[fullType] end
end

test("a gun says what it fires through its magazine and every part it takes; each of those names the guns", function()
    scripts()
    local light = obj({ "InventoryItem", "WeaponPart" }, { getFullType = "Base.GunLight" })
    local pistol = weapon({ isRanged = true, getDisplayName = "M9 Pistol", getFullType = "Base.Pistol",
        getAllWeaponParts = function() return list({ light }) end })
    local model = Stats.card(pistol, f.chr, {})
    assert(row(model, "Fires").text == "Bullets9mm from a 9mmClip", row(model, "Fires").text)
    local takes = row(model, "Takes")
    assert(takes.text == "GunLight (on)" and takes.items[1].tone == "good")
    local revolver = weapon({ isRanged = true, getFullType = "Base.Revolver" })
    assert(row(Stats.card(revolver, f.chr, {}), "Fires").text == "Bullets38")
    local clip = obj({ "InventoryItem" }, { getFullType = "Base.9mmClip", getDisplayName = "M9 Magazine" })
    local clipCard = Stats.card(clip, f.chr, {})
    assert(row(clipCard, "Holds").text == "Bullets9mm" and row(clipCard, "Fits").text == "Pistol")
    -- A hidden script is not offered as a gun the rounds fit.
    local rounds = obj({ "InventoryItem" }, { getFullType = "Base.Bullets9mm" })
    assert(row(Stats.card(rounds, f.chr, {}), "Fits").text == "Pistol")
    assert(row(Stats.card(light, f.chr, {}), "Fits").text == "Pistol, Revolver")
    -- Held, the gun the part or rounds fit is named.
    f.primary = pistol
    local note = Stats.card(rounds, f.chr, {}).notes[1]
    assert(note.text == "Fits your M9 Pistol" and note.tone == "good")
    -- A converted live gun no longer fits the original cartridge or magazine
    -- in hand, even though the catalog still lists the original model.
    pistol.getAmmoType = function() return obj({}, { getItemKey = "Other.ConvertedRound" }) end
    pistol.getMagazineType = function() return nil end
    assert(row(Stats.card(pistol, f.chr, {}), "Fires").text == "Other.ConvertedRound")
    local originalRounds = Stats.card(rounds, f.chr, {})
    assert(row(originalRounds, "Fits").text == "Pistol" and #originalRounds.notes == 0)
    assert(#Stats.card(clip, f.chr, {}).notes == 0)
end)

-- Clothing whose getDefForPart answers per body part, as Clothing.getDefForPart does.
local function clothing(name, location, parts)
    local covered = {}
    for part in pairs(parts) do covered[#covered + 1] = part end
    return obj({ "InventoryItem", "Clothing" }, { getDisplayName = name, getFullType = "Base." .. name, getBodyLocation = location,
        getCoveredParts = function() return list(covered) end,
        getDefForPart = function(_, part, bite) local d = parts[part]; return d and (bite and d[1] or d[2]) or 0 end })
end

test("a coat says what each body part's bite and scratch become, with the layers it keeps and without what it takes off", function()
    local shirt = clothing("Shirt", "JacketHat", { Torso_Upper = { 10, 20 } })
    local vest = clothing("Vest", "TorsoExtraVest", { Torso_Upper = { 20, 30 } })
    f.worn = { { item = shirt, location = "JacketHat" }, { item = vest, location = "TorsoExtraVest" } }
    local coat = clothing("Coat", "Jacket", { Torso_Upper = { 30, 50 }, UpperArm_L = { 30, 50 }, UpperArm_R = { 20, 50 } })
    local model = Stats.card(coat, f.chr, {})
    assert(model.vs == "vs Shirt", tostring(model.vs))
    -- Now 10 + 20 bite and 20 + 30 scratch; with the coat 20 + 30 and 30 + 50.
    local torso = row(model, "Upper torso")
    assert(torso.text == "50 / 80" and torso.delta == "+20 / +30" and torso.tone == "good", torso.text .. " " .. tostring(torso.delta))
    -- A pair of parts shows its weaker side.
    assert(row(model, "Upper arms").text == "20 / 50")
    -- The layers add up to at most 100.
    local plate = clothing("Plate", "Jacket", { Torso_Upper = { 90, 90 } })
    assert(row(Stats.card(plate, f.chr, {}), "Upper torso").text == "100 / 100")
end)

test("shorts in place of trousers show the shin protection they take away", function()
    local trousers = clothing("Trousers", "Jacket", { UpperLeg_L = { 5, 10 }, UpperLeg_R = { 5, 10 }, LowerLeg_L = { 5, 10 }, LowerLeg_R = { 5, 10 } })
    f.worn = { { item = trousers, location = "Jacket" } }
    local shorts = clothing("Shorts", "JacketHat", { UpperLeg_L = { 5, 10 }, UpperLeg_R = { 5, 10 } })
    local model = Stats.card(shorts, f.chr, {})
    local shins = row(model, "Shins")
    assert(shins and shins.text == "0 / 0" and shins.delta == "-5 / -10" and shins.tone == "bad")
end)

test("a coat compares its insulation and vision with both layers it displaces", function()
    local function layer(name, location, insulation, vision)
        return obj({ "InventoryItem", "Clothing" }, { getDisplayName = name, getBodyLocation = location,
            getInsulation = insulation, getVisionModifier = vision })
    end
    f.worn = { { item = layer("Old coat", "Jacket", 0.2, 0.5), location = "Jacket" },
        { item = layer("Hood", "JacketHat", 0.1, 0.8), location = "JacketHat" } }
    local model = Card.model(layer("New coat", "Jacket", 0.7, 0.9), 0)
    assert(model.vs == "vs Old coat, Hood")
    assert(row(model, "Insulation").delta == "+40%")
    -- The two displaced layers retain 0.5 x 0.8 = 40% vision. The new
    -- coat retains 90%, so impairment drops from 60% to 10%.
    assert(row(model, "Vision impairment").delta == "-50%" and row(model, "Vision impairment").tone == "good")
end)

test("a hovering clothing card picks up changes in coverage and worn layers on its next refresh", function()
    local coat = clothing("Coat", "Jacket", { Neck = { 5, 10 }, Torso_Upper = { 20, 30 } })
    local covered = { "Torso_Upper", "Torso_Upper" }
    coat.getCoveredParts = function() return list(covered) end
    local vest = clothing("Vest", "Vest", { Torso_Upper = { 10, 20 } })
    f.worn = { { item = vest, location = "Vest" } }
    local first = Card.model(coat, 0)
    assert(row(first, "Upper torso").text == "30 / 50" and not row(first, "Neck"))
    covered = { "Neck" }
    f.worn = { { item = clothing("Scarf", "Scarf", { Neck = { 15, 25 } }), location = "Scarf" } }
    f.now = f.now + Card.CACHE_MS
    local refreshed = Card.model(coat, 0)
    assert(row(refreshed, "Neck").text == "20 / 35" and not row(refreshed, "Upper torso"))
    -- The same item hovered in another stack is a new card at once, inside the cache time.
    local here = Card.model(coat, 0, 2)
    assert(Card.model(coat, 0, 2) == here, "Unchanged hover: the card is reused")
    assert(Card.model(coat, 0, 3) ~= here, "Another stack weight")
end)

test("a weapon is set against the one in the other hand when the main hand is empty", function()
    f.secondary = bat()
    assert(Stats.card(axe(), f.chr, {}).vs == "vs Baseball Bat")
end)

test("a worn place that holds several takes nothing off, and a bag is set against the bag on the back", function()
    local Slots = require "LootBox/ItemSlots"
    local chain = obj({ "InventoryItem" }, { getBodyLocation = "Necklace" })
    f.worn = { { item = obj({ "InventoryItem" }, {}), location = "Necklace" } }
    assert(#Slots.displaced(chain, f.chr) == 0)
    local old = obj({ "InventoryItem", "InventoryContainer" }, { getDisplayName = "Schoolbag", getCapacity = 15, getEffectiveCapacity = 15 })
    f.worn = { { item = old, location = "Back" } }
    -- A bag fills more slowly than it runs: 0.9 counts half again when full; half full is 1 - 0.1 x 1.25.
    -- A bag's run speed is only in its script, as the game loaded it.
    local script = obj({}, { getFullName = "Base.Pack", getLoadedScriptBodies = function()
        return list({ "container.txt", "{ DisplayCategory = Bag, RunSpeedModifier = 0.9, CombatSpeedModifier = 0.95, Capacity = 20, }" }) end })
    local pack = obj({ "InventoryItem", "InventoryContainer" }, { getDisplayName = "Pack", canBeEquipped = "Back", getCapacity = 20,
        getEffectiveCapacity = 20, getContentsWeight = 10, getScriptItem = script })
    local model = Stats.card(pack, f.chr, {})
    assert(model.vs == "vs Schoolbag")
    assert(row(model, "Your capacity").text == "20" and row(model, "Your capacity").delta == "+5")
    assert(near(F.bagRunSpeed(pack, ctx()), 0.875))
    assert(row(model, "Combat speed").text == "-5%")
end)

test("food says when it goes stale and rotten at its current location, after thawing if frozen", function()
    f.sandbox.FoodRotSpeed, f.sandbox.FridgeFactor = 3, 3
    local apple = obj({ "InventoryItem", "Food" }, { getAge = 1, getOffAge = 5, getOffAgeMax = 8, isFrozen = false })
    assert(F.staleIn(apple) == 96 and F.rottenIn(apple) == 168)
    local fridge = obj({}, { isFridge = true, getSourceGrid = obj({}, { haveElectricity = true }) })
    apple.getContainer = function() return fridge end
    -- Food.updateAge: square electricity in a fridge at the middle setting ages food at 0.2.
    assert(near(F.staleIn(apple), 480))
    apple.isFrozen = function() return true end
    assert(row(Stats.card(apple, f.chr, {}), "Stale after thawing").text == "20 days")
    -- Tinned food that never spoils says nothing.
    local tin = obj({ "InventoryItem", "Food" }, { getAge = 0, getOffAge = 1000000000, getOffAgeMax = 1000000000 })
    assert(F.staleIn(tin) == nil)
end)

test("a skill book says what it teaches, its XP boost, the time left to read it, and when it is too hard", function()
    SkillBook = { Carpentry = { perk = "Woodwork", maxMultiplier1 = 3, maxMultiplier2 = 5 } }
    f.sandbox.MinutesPerPage = 2
    f.readPages = 20
    local book = obj({ "InventoryItem", "Literature" }, { getSkillTrained = "Carpentry", getLvlSkillTrained = 1, getMaxLevelTrained = 2,
        getNumberOfPages = 220, getFullType = "Base.BookCarpentry1" })
    assert(F.bookMultiplier(book) == 3)
    -- 200 pages left at 2 minutes per page, with the 0.8 game-clock conversion.
    assert(near(F.readMinutes(book, ctx()), 320))
    f.traits.FAST_READER = true
    assert(near(F.readMinutes(book, ctx()), 224))
    local advanced = obj({ "InventoryItem", "Literature" }, { getSkillTrained = "Carpentry", getLvlSkillTrained = 3, getMaxLevelTrained = 4,
        getNumberOfPages = 260 })
    assert(F.bookMultiplier(advanced) == 5)
    assert(F.bookNote(advanced, ctx()).text == "Too hard for you yet: needs level 2")
end)

test("a fishing rod says how long its line holds, its line, hook and bait, and bait says how fast it is used up", function()
    Fishing = { rods = { ["Base.FishingRod"] = 1 }, line = { ["Base.FishingLine"] = 0.2 / 15 },
        hook = { ["Base.FishingHook"] = 1.2 }, lure = { Worms = { ["Base.Worm"] = {} }, ArtificalLure = { ["Base.JigLure"] = {} } } }
    f.perks.Fishing = 3
    local rod = weapon({ getFullType = "Base.FishingRod", getModData = { fishing_HookType = "Base.FishingHook", fishing_LineCondition = 0.5 } })
    -- FishingRod:updateLine: (120 + 10 x 3) x 1; not a first cast.
    assert(F.rodTension(rod, ctx()) == 150)
    f.chr.modData.Fishing_IsFirstFishing = nil
    assert(F.rodTension(rod, ctx()) == 450)
    assert(F.rodLine(rod) == "FishingLine" and F.rodLineCondition(rod) == 0.5)
    assert(F.rodHook(rod) == "FishingHook")
    -- FishingRod:consumeLure: a roll of 20 beats level 3 sixteen times in twenty; a lure goes once in 120.
    assert(F.lureText(obj({}, { getFullType = "Base.Worm" }), ctx()) == "used up on 80% of catches")
    -- 1 / 120 is 0.8333%, which the card writes to two places under 10%.
    assert(F.lureText(obj({}, { getFullType = "Base.JigLure" }), ctx()) == "used up on 0.83% of catches")
    local bare = weapon({ getFullType = "Base.FishingRod", getModData = {} })
    local found = false
    for _, note in ipairs(F.notes(bare, ctx())) do if note.text == "No hook: nothing will bite" then found = true end end
    assert(found)
end)

test("seeds say how long they grow only when the game would tell this character", function()
    farming_vegetableconf = { props = { Carrots = { seedName = "Base.CarrotSeed", timeToGrow = 432, harvestLevel = 1, waterLvl = 35,
        seasonRecipe = "carrot season" } } }
    function calcNextTimeFactor() return 1 end
    local seed = obj({ "InventoryItem" }, { getFullType = "Base.CarrotSeed" })
    assert(Stats.card(seed, f.chr, {}) == nil)
    f.perks.Farming = 6
    local model = Stats.card(seed, f.chr, {})
    assert(row(model, "Grows in").text == "18 days")
    assert(row(model, "Needs water").text == "35%")
end)

test("a torch says how long its light lasts and how wide its beam is", function()
    local torch = obj({ "InventoryItem", "DrainableComboItem" }, { canEmitLight = true, getLightDistance = 15, getLightStrength = 1.8,
        getCurrentUses = 30, getMaxUses = 166, isUseWhileEquiped = true, isTorchCone = true, getTorchDot = 0.5 })
    -- One use per ten game minutes; a dot of 0.5 is 60 degrees either side.
    assert(F.lightHours(torch) == 5)
    assert(near(F.beam(torch), 120))
end)

-- A tooltip double that records what is drawn on it.
local function tooltip(item, x, y, width, height)
    local tip = { item = item, width = width or 200, height = height or 100, drawn = {}, texts = {},
        backgroundColor = { r = 0, g = 0, b = 0, a = 0.8 }, borderColor = { r = 1, g = 1, b = 1, a = 1 } }
    function tip:isVisible() return true end
    function tip:getAbsoluteX() return x or 100 end
    function tip:getAbsoluteY() return y or 100 end
    function tip:drawRect(rx, ry, w, h) self.drawn[#self.drawn + 1] = { x = rx, y = ry, w = w, h = h } end
    function tip:drawRectBorder() end
    function tip:drawText(text) self.texts[#self.texts + 1] = text end
    function tip:drawTextRight(text) self.texts[#self.texts + 1] = text end
    return tip
end
local function shows(tip, text)
    for _, t in ipairs(tip.texts) do if t == text then return true end end
    return false
end

test("the card is drawn beside the tooltip on the side with room, never for a menu's tooltip or when turned off", function()
    f.primary = bat()
    local tip = tooltip(axe(), 100, 100)
    Card.show(tip, 0)
    assert(tip.drawn[1].x == tip.width + Card.GAP and tip.drawn[1].y == 0)
    assert(shows(tip, "Firefighter Axe") and shows(tip, "vs Baseball Bat"))
    -- Against the right edge it goes above the tooltip when there is room,
    -- away from the window under the cursor, and only then to the left.
    local above = tooltip(axe(), 900, 700)
    Card.show(above, 0)
    assert(above.drawn[1].y < 0 and 900 + above.drawn[1].x + above.drawn[1].w <= f.screenW)
    local edge = tooltip(axe(), 900, 100)
    Card.show(edge, 0)
    assert(edge.drawn[1].x < 0)
    -- Near the bottom it moves up to stay on screen.
    local low = tooltip(axe(), 100, 790)
    Card.show(low, 0)
    assert(790 + low.drawn[1].y + low.drawn[1].h <= f.screenH)
    local menu = tooltip(axe())
    menu.contextMenu = {}
    Card.show(menu, 0)
    assert(#menu.drawn == 0)
    f.preferences.itemCard = false
    local off = tooltip(axe())
    Card.show(off, 0)
    assert(#off.drawn == 0)
end)

test("the card stands in for the tooltip only where it has every line the tooltip would", function()
    local tip = tooltip(axe())
    assert(Card.replaces(tip, 0), "on by default, with a card drawn")
    -- A durability component's material and hit points have no Lua reading outside debug,
    -- so the game's tooltip keeps them (Durability.DoTooltip draws them for every such item).
    local bottle = axe()
    bottle.getDurabilityComponent = function() return {} end
    assert(Card.covers(axe()) and not Card.covers(bottle))
    assert(not Card.replaces(tooltip(bottle), 0))
    local menu = tooltip(axe())
    menu.contextMenu = {}
    assert(not Card.replaces(menu, 0), "no card on a menu's tooltip, so the game's stays")
    f.preferences.itemCardOnly = false
    assert(not Card.replaces(tooltip(axe()), 0), "off: the card goes beside the tooltip")
    f.preferences.itemCardOnly, f.preferences.itemCard = nil, false
    assert(not Card.replaces(tooltip(axe()), 0), "no card at all: the game's tooltip")
end)

test("standing in for the tooltip, a compared card folds nothing, since the tooltip wrote every line", function()
    f.primary = bat()
    -- Beside the tooltip, rows that read the same as the bat's fold until Shift.
    f.preferences.itemCardOnly = false
    local beside = Stats.card(axe(), f.chr, { standalone = false })
    assert(beside.folded and beside.folded > 0, "some rows read the same as the bat's")
    local standing = Stats.card(axe(), f.chr, { standalone = true })
    assert(not standing.folded or standing.folded == 0, "nothing folds when the card is the only tooltip")
    -- Nor is a long list cut: the game's tooltip lists every recipe a magazine teaches.
    local names = {}
    for i = 1, 9 do names[i] = "Gun" .. i end
    local users = Links.users
    Links.users = function() return names end
    local round = obj({ "InventoryItem" }, { getFullType = "Base.Round" })
    assert(#row(Stats.card(round, f.chr, { standalone = true }), "Fits").items == 9)
    assert(#row(Stats.card(round, f.chr, {}), "Fits").items == 6, "beside the tooltip it shows its first few")
    Links.users = users
    -- The card the tooltip shows is built the way the setting says.
    f.preferences.itemCardOnly = nil
    f.now = f.now + Card.CACHE_MS
    local model = Card.model(axe(), 0, nil, true)
    assert(not model.folded or model.folded == 0)
end)

test("a card standing in for a controller's tooltip hangs above its window, as the tooltip did", function()
    local tip = tooltip(axe(), 100, 500, 0, 0)
    tip.lootBoxUp = true
    local layout = { width = 200, height = 120 }
    local x, y = Card.place(tip, layout)
    assert(y == -120 - Card.GAP and x == 0, "above the anchor, not over the window below it")
    tip.lootBoxUp = nil
    x, y = Card.place(tip, layout)
    assert(x == Card.GAP and y == 0, "otherwise to the right first")
end)

test("a card standing in beside the pointer keeps off it, even in the corner of the screen", function()
    -- The pointer at (952, 752) on a 1000 x 800 screen: the stand-in sits 24 past it with the 48-pixel square
    -- around the pointer kept clear. No room to the right, so the card goes above that square.
    local tip = tooltip(axe(), 976, 776, 0, 0)
    tip.lootBoxLeft, tip.lootBoxAbove, tip.lootBoxRight, tip.lootBoxBelow = -48, -48, 0, 0
    local x, y = Card.place(tip, { width = 200, height = 120 })
    local left, top = 976 + x, 776 + y
    assert(top + 120 <= 752 - 24, "the card ends above the square around the pointer")
    assert(left >= 0 and left + 200 <= 1000 and top >= 0)
end)

test("holding Shift draws the folded rows, and the card is made again only when something changes", function()
    f.preferences.itemCardOnly = false -- beside the tooltip, where unchanged rows fold
    f.primary = axe()
    local hovered = axe()
    local tip = tooltip(hovered)
    Card.show(tip, 0)
    assert(shows(tip, "Shift: " .. Stats.card(hovered, f.chr, {}).folded .. " more"))
    local first = Card.model(hovered, 0)
    assert(Card.model(hovered, 0) == first)
    f.keys[Keyboard.KEY_LSHIFT] = true
    local all = Card.model(hovered, 0)
    assert(all ~= first and all.folded == 0)
    f.keys[Keyboard.KEY_LSHIFT] = nil
    f.now = f.now + Card.CACHE_MS
    assert(Card.model(hovered, 0) ~= all)
end)

test("a rebuilt card reads the current kind of the same weapon", function()
    local power = 10
    local item = axe({ getExplosionPower = function() return power end })
    local armed = Card.model(item, 0)
    assert(row(armed, "Blast power") and not row(armed, "Hits to fell a tree"))
    power = 0
    f.now = f.now + Card.CACHE_MS
    local disarmed = Card.model(item, 0)
    assert(not row(disarmed, "Blast power") and row(disarmed, "Hits to fell a tree"))
end)

test("the card never covers the tooltip or a box another mod drew beside it while there is room elsewhere", function()
    local w0, h0 = f.screenW, f.screenH
    local function overlaps(ax, ay, aw, ah, bx, by, bw, bh) return ax < bx + bw and bx < ax + aw and ay < by + bh and by < ay + ah end
    -- 1200x900: a 300x200 tooltip at (700, 650), a 450x80 box above it, a 400x160 card. No room on the right.
    f.screenW, f.screenH = 1200, 900
    local tip = tooltip(nil, 700, 650, 300, 200)
    tip.lootBoxAbove, tip.lootBoxLeft, tip.lootBoxRight = -80, 0, 450
    local x, y = Card.place(tip, { width = 400, height = 160 })
    assert(not overlaps(x, y, 400, 160, 0, -80, 450, 80), "Clear of the box above: " .. x .. "," .. y)
    assert(not overlaps(x, y, 400, 160, 0, 0, 300, 200), "Clear of the tooltip")
    assert(700 + x >= 0 and 650 + y >= 0 and 700 + x + 400 <= 1200 and 650 + y + 160 <= 900, "On screen")
    -- 640x480: a tooltip at (25, 100) with a box under it; only below both is free.
    f.screenW, f.screenH = 640, 480
    tip = tooltip(nil, 25, 100, 300, 120)
    tip.lootBoxBelow, tip.lootBoxRight = 164, 300
    x, y = Card.place(tip, { width = 400, height = 200 })
    assert(y >= 164 + Card.GAP and not overlaps(x, y, 400, 200, 0, 0, 300, 164), "Below the tooltip and the box: " .. x .. "," .. y)
    f.screenW, f.screenH = w0, h0
end)

test("a name too long for the card wraps inside it", function()
    local K = require "LootBox/UIKit"
    local name = string.rep("Very Long Custom Bag Name ", 8)
    local model = { title = name, vs = "vs ALICE Pack", summary = {}, notes = {}, folded = 0,
        groups = { { name = "Bag", rows = { { label = "Capacity", text = "28" } } } } }
    local layout = Card.layout(model, 900, 1200)
    assert(#layout.title > 1 and layout.twoLineHead, "Wrapped, with the comparison on a line of its own")
    for _, line in ipairs(layout.title) do assert(K.width(line) <= layout.inner, line) end
    assert(layout.head >= #layout.title * K.LINE + K.LINE, "The height counts every title line")
end)

test("a value written under its name still draws its bar", function()
    local model = { title = "Stew", summary = {}, notes = {}, folded = 0, groups = { { name = "Nutrition", rows = {
        { label = "Carbohydrates", text = "40% of energy", wrap = true, bar = { value = 0.4, tone = "accent" } } } } } }
    local layout = Card.layout(model)
    local tip = tooltip(nil, 100, 100)
    Card.draw(tip, model, layout)
    local filled = false
    for _, rect in ipairs(tip.drawn) do
        if rect.h == Card.BAR and math.abs(rect.w - layout.inner * 0.4) < 1 then filled = true end
    end
    assert(filled, "The bar is drawn at 40% of the card's inner width")
end)

test("a type without its module, as a mask's fitted filter reports it, is named without the game's lookup throwing", function()
    local F = require "LootBox/ItemFormulas"
    assert(F.nameOf("GasmaskFilter") == "GasmaskFilter")
    assert(F.nameOf("Base.GasmaskFilter") == "GasmaskFilter")
    assert(F.nameOf(false) == nil and F.nameOf(nil) == nil and F.nameOf("") == nil)
end)

test("the card goes past a box another mod drew beside the tooltip that reaches further right", function()
    local tip = tooltip(nil, 100, 100)
    local layout = { width = 200, height = 100 }
    local x = Card.place(tip, layout)
    tip.lootBoxRight = tip.width + 60
    local past = Card.place(tip, layout)
    assert(past == x + 60, x .. " then " .. past)
end)

test("a list too long for the screen is cut at its width, and the card says how many lines it hides", function()
    local names = {}
    for i = 1, 160 do names[i] = { text = "Item " .. i } end
    local model = { title = "Big Bag", summary = {}, notes = {}, folded = 0,
        groups = { { name = "Bag", rows = { { label = "Contents", text = "", items = names } } } } }
    local width, height = 640 - Card.GAP * 2, 480 - Card.GAP * 2
    local layout = Card.layout(model, height, width)
    assert(layout.width <= width and layout.height <= height, layout.width .. "x" .. layout.height)
    local shown = 0
    for _, column in ipairs(layout.columns) do for _, unit in ipairs(column) do if unit.line then shown = shown + 1 end end end
    assert(layout.hidden > 0 and shown + layout.hidden == 160, shown .. " + " .. layout.hidden)
    -- The foot line saying so has room: the height counts it and stays on screen.
    local K = require "LootBox/UIKit"
    local tallest = 0
    for _, column in ipairs(layout.columns) do
        local used = 0
        for _, unit in ipairs(column) do used = used + unit.height end
        tallest = math.max(tallest, used)
    end
    assert(layout.height <= height and layout.foot == K.LINE, "Foot line counted")
    local tip = tooltip(nil, 100, 100)
    Card.draw(tip, model, layout)
    assert(shows(tip, layout.hidden .. " more lines than fit on screen"))
    -- With room for every column nothing is cut and nothing is said.
    local roomy = Card.layout(model, height)
    assert(roomy.hidden == 0)
end)

test("a card taller than the screen goes on in a further column, every row on screen", function()
    local rows = {}
    for i = 1, 60 do rows[i] = { label = "Row " .. i, text = tostring(i) } end
    local model = { title = "Long", summary = {}, notes = {}, groups = { { name = "First", rows = rows } }, folded = 0 }
    local layout = Card.layout(model, 400)
    assert(#layout.columns >= 2 and layout.height <= 400, layout.height)
    assert(layout.width == layout.column * #layout.columns)
    local count = 0
    for _, column in ipairs(layout.columns) do for _, unit in ipairs(column) do if unit.row then count = count + 1 end end end
    assert(count == 60)
    -- A group's name never ends a column.
    for _, column in ipairs(layout.columns) do assert(not column[#column].group) end
    local tip = tooltip(nil, 100, 100)
    Card.draw(tip, model, layout)
    assert(shows(tip, "Row 60"))
end)

test("a value too wide for its column is written under its name, so labels keep their room", function()
    local model = { title = "Gun", summary = {}, notes = {}, folded = 0, groups = { { name = "Shooting", rows = {
        { label = "Range", text = "15 tiles" }, { label = "Fires", text = "9x19mm Round from a M9 Magazine and then some more words" } } } } }
    local layout = Card.layout(model)
    assert(layout.lines[model.groups[1].rows[2]] ~= nil and layout.value == 6 * #"15 tiles")
end)

test("stock Screws gets a card with its encumbrance, the one line the game's tooltip always has", function()
    local screws = obj({ "InventoryItem" }, {
        getName = "Screws", getFullType = "Base.Screws", getDisplayCategory = "Material", getActualWeight = 0.05,
    })
    -- The card can stand in for the tooltip, so even a plain item's card says what it weighs, unfolded.
    local model = Stats.card(screws, f.chr, {})
    local weight
    for _, group in ipairs(model and model.groups or {}) do
        for _, r in ipairs(group.rows) do if r.text == "0.05" then weight = r end end
    end
    assert(weight, "the encumbrance row shows without Shift")
end)

test("a hammer's handle and head wear apart: each has its condition, its wear per hit and the hits it lasts", function()
    f.perks = { SmallBlunt = 2, Maintenance = 1 }
    local hammer = weapon({ getDisplayName = "Club Hammer", getMinDamage = 0.5, getMaxDamage = 1, getConditionMax = 10, getCondition = 8,
        getConditionLowerChance = 35, getHeadConditionMax = 10, getHeadCondition = 3, getHeadConditionLowerChance = 60,
        isOfWeaponCategory = categories("SMALL_BLUNT"), getCriticalChance = 20, getBaseSpeed = 1 })
    local model = Stats.card(hammer, f.chr, {})
    -- damageCheck: one in 35 + Maintenance 1 + half of level 1 (rounded down to 0) = 36 (2.78%); head one in 61 (1.64%).
    local handle = row(model, "Handle condition")
    -- ColorInfo.interp from bad to good at 0.8: red 1 - 0.8, green 0.8, blue 0.2 x 0.8.
    assert(handle and handle.text == "8/10" and blend(handle.bar.tone, 0.2, 0.8, 0.16))
    assert(row(model, "Handle wear per hit").text == "2.78%" and row(model, "Hits until the handle breaks").text == "288")
    local head = row(model, "Head condition")
    assert(head.text == "3/10" and blend(head.bar.tone, 0.7, 0.3, 0.06) and near(head.bar.value, 0.3))
    assert(row(model, "Head wear per hit").text == "1.64%" and row(model, "Hits until head wears out").text == "183")
    assert(row(model, "Condition") == nil, "One condition row, called the handle's")
    -- A weapon without a head keeps the plain names.
    assert(row(Stats.card(bat(), f.chr, {}), "Condition") ~= nil)
end)

test("a weapon that always knocks down always crits, as the game rolls it, and a dull blade still crits at the floor", function()
    local sledge = weapon({ getCriticalChance = 20, isAlwaysKnockdown = true, getMinDamage = 2, getMaxDamage = 3, isOfWeaponCategory = categories("BLUNT"),
        getSwingAnim = "Heavy" })
    local crit = row(Stats.card(sledge, f.chr, {}), "Critical chance")
    assert(row(Stats.card(sledge, f.chr, {}), "Swing") == nil and row(Stats.card(sledge, f.chr, {}), "Swing animation (debug)") == nil)
    assert(crit.text == "Always" and crit.valueTone == "good")
    -- HandWeapon.getCriticalChance is the weapon's times its sharpness: 10 x 0 = 0, and calculateCritChance keeps it at 10 at least.
    local dull = weapon({ getCriticalChance = 0, getMinDamage = 0.3, getMaxDamage = 0.5, isOfWeaponCategory = categories("SMALL_BLADE") })
    assert(row(Stats.card(dull, f.chr, {}), "Critical chance").text == "10% (from front, full swing, one hand)")
end)

test("arm strain per hit follows addCombatMuscleStrain, halved for each arm of a two-handed weapon", function()
    f.perks = { Strength = 5 }
    local knife = weapon({ getWeight = 0.3, getEnduranceMod = 1, getStrainModifier = 1, getMinDamage = 0.3, getMaxDamage = 0.57 })
    -- 0.3 x 0.15 x 1 x 0.3 x 4 x 2 = 0.108, x (15 - 5) / 10, x0.65 x2.5 = 0.1755 of 100.
    assert(near(F.muscleStrain(knife, ctx()), 0.001755))
    assert(row(Stats.card(knife, f.chr, {}), "Arm strain per hit").text == "0.18% (1 target, one hand)")
    -- Strength 9, skill 4 in its perk, a 1.5 strain modifier, two-handed: 6 x 0.15 x 0.3 x 8 = 2.16, x0.6, x0.7 x1.5, x0.5, x1.625.
    f.perks = { Strength = 9, Blunt = 4 }
    local sledge = weapon({ getWeight = 6, getEnduranceMod = 1, getStrainModifier = 1.5, isTwoHandWeapon = true, getPerk = "Blunt" })
    assert(near(F.muscleStrain(sledge, ctx()), 2.16 * 0.6 * 0.7 * 1.5 * 0.5 * 1.625 / 100))
    -- The game's own HandWeapon.muscleStrainMod is used when the weapon has it.
    sledge.muscleStrainMod = function() return 0.5 end
    assert(near(F.muscleStrain(sledge, ctx()), 2.16 * 0.6 * 0.5 * 0.5 * 1.625 / 100))
    -- A two-hander held in one hand: (3 x 0.045 + 3 / 1.5 / 10) x 8 = 2.68, not halved, x1.625 = 4.355.
    f.perks = { Strength = 5 }
    local axe2 = weapon({ getWeight = 3, getEnduranceMod = 1, getStrainModifier = 1, isTwoHandWeapon = true })
    f.primary, f.secondary = axe2, obj({ "InventoryItem" }, {})
    assert(near(F.muscleStrain(axe2, ctx()), 0.04355))
    f.secondary = axe2
    -- In both hands: 3 x 0.045 x 8 = 1.08, halved, x1.625.
    assert(near(F.muscleStrain(axe2, ctx()), 1.08 * 0.5 * 1.625 / 100))
    f.sandbox.MuscleStrainFactor = 0
    assert(F.muscleStrain(sledge, ctx()) == nil, "Turned off in the sandbox, there is none")
end)

test("a gun's aim and recoil read in seconds, its load by what a magazine holds, and an empty magazine well says so", function()
    f.perks = { Aiming = 3 }
    local function list2(...) return list({ ... }) end
    local rifle = weapon({ isRanged = true, getDisplayName = "M16", getAimingTime = 24, getRecoilDelay = function() return 11 end,
        getMaxAmmo = 30, getCurrentAmmoCount = 0, isRoundChambered = false, getMagazineType = "Base.556Clip", isContainsClip = false,
        getFireMode = "Auto", getFireModePossibilities = list2("Auto", "Single"), getConditionMax = 10, getCondition = 10 })
    -- 24 counted down at 30 a second, 1.15 times faster at Aiming 3: 0.696 s; recoil 11 / 30.
    assert(near(F.aimingTime(rifle, ctx()), 24 / 30 / 1.15) and row(Stats.card(rifle, f.chr, {}), "Aiming time").text == "0.7 s")
    assert(row(Stats.card(rifle, f.chr, {}), "Recoil delay").text == "0.37 s")
    local model = Stats.card(rifle, f.chr, {})
    local ammo = row(model, "Ammo")
    assert(ammo.text == "0/30" and ammo.valueTone == "warn")
    assert(row(model, "Magazine").text == "Missing" and row(model, "Magazine").valueTone == "bad")
    assert(row(model, "Rounds per load").text == "30")
    assert(row(model, "Fire mode").text == "Auto (or Single)")
    -- Against a revolver in hand, rounds loaded now are no reason; what a load holds is.
    f.primary = weapon({ isRanged = true, getDisplayName = "Revolver", getMaxAmmo = 6, getCurrentAmmoCount = 5, isRoundChambered = false })
    local against = Stats.card(rifle, f.chr, {})
    assert(row(against, "Ammo").delta == nil and row(against, "Rounds per load").delta == "+24")
end)

test("a part is set against the part in its slot on the gun in your hands", function()
    scripts()
    local function part(name, slot, sight)
        return obj({ "InventoryItem", "WeaponPart" }, { getDisplayName = name, getFullType = "Base." .. name, getPartType = slot,
            getMaxSightRange = sight, getMountOn = function() return list({ "Base.Pistol" }) end })
    end
    local red, scope = part("RedDot", "Scope", 4), part("x4Scope", "Scope", 16)
    local pistol = weapon({ isRanged = true, getDisplayName = "M9 Pistol", getFullType = "Base.Pistol",
        getWeaponPart = function(_, slot) return slot == "Scope" and red or nil end })
    f.primary = pistol
    local model = Stats.card(scope, f.chr, {})
    assert(model.vs == "vs RedDot on your M9 Pistol", tostring(model.vs))
    local sight = row(model, "Sight range")
    assert(sight.text == "+16 tiles" and sight.delta == "+12 tiles" and sight.valueTone == "good")
    -- A part's change is an amount added to the gun, not a share of the other part's.
    local said = {}
    for _, chip in ipairs(model.summary) do said[chip.text] = chip.tone end
    assert(said["+12 tiles sight range"] == "good")
    assert(row(model, "Type").text == "Scope")
    -- Holding the new part in the other hand still sets it against the one fitted.
    f.secondary = scope
    assert(Stats.card(scope, f.chr, {}).vs == "vs RedDot on your M9 Pistol")
    f.secondary = nil
    -- An empty slot is set against nothing on that gun.
    pistol.getWeaponPart = function() return nil end
    assert(Stats.card(scope, f.chr, {}).vs == "vs nothing on your M9 Pistol")
    -- A gain under a hundredth keeps its sign inside the bound: 1/256 of weight reads "< +0.01", never "+< 0.01".
    scope.getWeightModifier = function() return 0.00390625 end
    local weight = row(Stats.card(scope, f.chr, { all = true }), "Weight")
    assert(weight and weight.text == "< +0.01", tostring(weight and weight.text))
end)

test("lists are one entry a line, what is yours first, and a long one shows its first few until Shift", function()
    local names = {}
    for i = 1, 9 do names[i] = "Gun" .. i end
    local users = Links.users
    Links.users = function() return names end
    local round = obj({ "InventoryItem" }, { getFullType = "Base.Round" })
    f.primary = weapon({ isRanged = true, getFullType = "Base.Gun7", getAmmoType = "Base.Round" })
    local fits = row(Stats.card(round, f.chr, {}), "Fits")
    -- Stats.LIST is 6: five names and a line for the four more.
    assert(#fits.items == 6 and fits.items[1].text == "Gun7 (yours)" and fits.items[1].tone == "good")
    assert(fits.items[6].text == "+4 more" and Stats.card(round, f.chr, {}).folded == 4)
    assert(#row(Stats.card(round, f.chr, { all = true }), "Fits").items == 9)
    -- Beside the tooltip the drawn card cuts it too; standing in for the tooltip it lists all nine.
    f.preferences.itemCardOnly = false
    local tip = tooltip(round)
    Card.show(tip, 0)
    assert(shows(tip, "Gun7 (yours)") and shows(tip, "+4 more"))
    f.preferences.itemCardOnly = nil
    f.now = f.now + Card.CACHE_MS
    local alone = tooltip(round)
    Card.show(alone, 0)
    assert(shows(alone, "Gun9") and not shows(alone, "+4 more"))
    Links.users = users
end)

test("weight says what it weighs where it would be carried, durations read as a clock, and counts change by amounts", function()
    local torch = obj({ "InventoryItem", "DrainableComboItem" }, { getDisplayName = "Flashlight", canEmitLight = true, getLightDistance = 25,
        getCurrentUses = 77, getMaxUses = 142, getCurrentUsesFloat = 77 / 142, isUseWhileEquiped = true, getUnequippedWeight = 1, getAttachedSlot = 2, getHotbarEquippedWeight = 0.7 })
    local model = Stats.card(torch, f.chr, { all = true })
    -- 77 uses at one per ten minutes: 770 minutes.
    assert(row(model, "Light lasts").text == "12h 50m", row(model, "Light lasts").text)
    -- As the game's tooltip words it for an item on a belt: what it weighs there, then off it.
    assert(row(model, "Weight").text == "0.7 (1 unattached)")
    -- 77 of 142 is 0.542: a little more good than bad.
    assert(blend(row(model, "Remaining").bar.tone, 1 - 77 / 142, 77 / 142, 0.2 * 77 / 142))
    local knife = weapon({ getUnequippedWeight = 0.3, getEquippedWeight = 0.09, getAttachedSlot = -1, getMinDamage = 1, getMaxDamage = 1 })
    assert(row(Stats.card(knife, f.chr, {}), "Weight").text == "0.3 (0.09 equipped)")
    -- Food, nails and the like weigh the same anywhere, so the game gives one figure.
    local apple = obj({ "InventoryItem", "Food" }, { getUnequippedWeight = 0.2, getEquippedWeight = 0.06, getAttachedSlot = -1, getHungerChange = -0.1 })
    assert(row(Stats.card(apple, f.chr, { all = true }), "Weight").text == "0.2")
    -- Under a minute is "< 1 min", one rule for every duration; nothing left is "0 min".
    local Catalog = require "LootBox/ItemCatalog"
    assert(Catalog.clock(0.3) == "< 1 min" and Catalog.clock(0) == "0 min" and Catalog.format(0.3, "minutes") == "< 1 min")
    -- One rule for every percentage: whole from 10%, two places under it, and a zero never carries a sign.
    assert(Catalog.format(37.5, "percent") == "38%" and Catalog.format(142.857, "percent") == "143%")
    assert(Catalog.format(6.249, "percent") == "6.25%" and Catalog.format(9.5, "percent") == "9.5%")
    assert(Catalog.format(0.004, "percent") == "0%" and Catalog.format(-0.004, "percent") == "0%")
    assert(Catalog.format(0.004, "signedPercent") == "0%" and Catalog.format(-0.004, "signedPercent") == "0%")
    assert(Catalog.format(3, "signedPercent") == "+3%" and Catalog.format(-3, "signedPercent") == "-3%")
    assert(Catalog.format(0.125, "share") == "13%" and Catalog.format(0.0625, "share") == "6.25%")
    -- A change in wear events or in a multiplier is a bare number: "+4", not "+about 4 wear events".
    assert(Catalog.format(4, "wears") == "about 4 wear events" and Catalog.size(4, "wears") == "4")
    assert(Catalog.size(-1.5, "times") == "1.5" and Catalog.size(0.001, "times") == nil)
    -- Shelf life and growing time in days go through the same clock.
    assert(Catalog.format(1.5, "days") == "1d 12h" and Catalog.format(4, "days") == "4 days" and Catalog.format(1, "days") == "1 day")
    -- Days begin in one place for minutes and hours alike.
    assert(Catalog.format(24 * 60, "minutes") == "1 day" and Catalog.format(24, "hours") == "1 day")
    assert(Catalog.format(23 * 60 + 59, "minutes") == "23h 59m" and Catalog.format(23.99, "hours") == "23h 59m")
    -- A day and an hour, whichever row writes it.
    assert(Catalog.format(25, "hours") == "1d 1h" and Catalog.format(25 * 60, "minutes") == "1d 1h")
    f.primary = weapon({ isRanged = true, getDisplayName = "Revolver", getProjectileCount = 1 })
    local shotgun = weapon({ isRanged = true, getDisplayName = "Shotgun", getProjectileCount = 9 })
    local summary = Stats.card(shotgun, f.chr, {}).summary
    assert(summary[1].text == "+8 pellets", summary[1].text)
end)

test("food and part values are coloured by whether they help", function()
    local apple = obj({ "InventoryItem", "Food" }, { getHungerChange = -0.1, getFoodSicknessChange = 5, getCalories = 95, isPackaged = true })
    local model = Stats.card(apple, f.chr, {})
    assert(row(model, "Hunger").text == "-10" and row(model, "Hunger").valueTone == "good")
    assert(row(model, "Sickness").valueTone == "bad" and row(model, "Calories").valueTone == nil)
    local scope = obj({ "InventoryItem", "WeaponPart" }, { getAimingTime = 10, getRecoilDelay = 3, getMaxSightRange = 16 })
    local part = Stats.card(scope, f.chr, {})
    -- In the gun's own seconds: 10 counted down at 30 a second, 3 likewise.
    assert(row(part, "Aiming time").text == "+0.33 s" and row(part, "Aiming time").valueTone == "bad")
    assert(row(part, "Recoil delay").text == "+0.1 s" and row(part, "Sight range").valueTone == "good")
end)

test("a long list goes on in the next column line by line, and a long name wraps rather than being cut", function()
    local items = {}
    for i = 1, 100 do items[i] = { text = "Gun " .. i } end
    items[1] = { text = string.rep("Long", 20) .. " Rifle", tone = "good" }
    local model = { title = "Round", summary = {}, notes = {}, folded = 0, groups = { { name = "Shooting", rows = {
        { label = "Fits", text = "", items = items } } } } }
    local layout = Card.layout(model, 400)
    assert(layout.height <= 400 and #layout.columns >= 2, layout.height)
    -- Neither the group's name nor the list's name ends a column.
    for _, column in ipairs(layout.columns) do assert(not column[#column].group and not column[#column].label) end
    local lines = 0
    for _, column in ipairs(layout.columns) do for _, unit in ipairs(column) do if unit.line then lines = lines + 1 end end end
    -- 84 characters at 6 px in a 420 px card less padding and indent wrap onto two lines.
    assert(lines == 101 and layout.lines[model.groups[1].rows[1]][1].tone == "good", lines)
    assert(layout.column == Card.MAX)
end)

test("the stack under the pointer and long durations read as the game's tooltip shows them", function()
    local Catalog = require "LootBox/ItemCatalog"
    -- ObjectTooltip.getWeightOfStack: shown above 0, never below 0.01.
    assert(row(Stats.card(axe(), f.chr, { stackWeight = 12 }), "Stack encumbrance").text == "12")
    assert(row(Stats.card(axe(), f.chr, { stackWeight = 0.001 }), "Stack encumbrance").text == "0.01")
    assert(row(Stats.card(axe(), f.chr, { stackWeight = 0 }), "Stack encumbrance") == nil)
    assert(row(Stats.card(axe(), f.chr, {}), "Stack encumbrance") == nil)
    -- 4 days 23 hours, whole days, and under a day in hours.
    assert(Catalog.format((4 * 24 + 23) * 60, "minutes") == "4d 23h")
    assert(Catalog.format(5 * 24 * 60, "minutes") == "5 days")
    assert(Catalog.format((4 * 24 + 23) * 60 + 30, "minutes") == "4d 23h", "Whole hours, never rounded into the next day")
    assert(Catalog.format(49, "hours") == "2d 1h")
    assert(Catalog.format(47, "hours") == "1d 23h", "From a day on, days and whole hours")
    assert(Catalog.format(23, "hours") == "23h")
    -- The hours are floored: 47 hours 59 minutes 40 seconds is still one day and 23 hours.
    assert(Catalog.format(47 * 60 + 59 + 40 / 60, "minutes") == "1d 23h", "Counted down, not into the next day")
    -- Rounded down, as a countdown goes: 7.5 minutes reads 7.
    assert(Catalog.format(7.5, "minutes") == "7 min")
    assert(Catalog.format(12 * 60 + 50.9, "minutes") == "12h 50m")
    assert(Catalog.format(30, "minutes") == "30 min")
    -- The pane hands the game's tooltip the stack weight; the card reads it from there.
    local seen
    local model = Card.model
    Card.model = function(item, index, stack) seen = stack; return nil end
    local tip = { item = axe(), tooltip = { getWeightOfStack = function() return 6 end } }
    function tip:isVisible() return true end
    Card.show(tip, 0)
    Card.model = model
    assert(seen == 6, tostring(seen))
end)

test("the summary writes a relative change by the card's percent rule and leaves out a change that reads as nothing", function()
    local Catalog = require "LootBox/ItemCatalog"
    local power, vision, wait
    for _, stat in ipairs(Catalog.stats) do
        if stat.id == "yourDamage" then power = stat elseif stat.id == "vision" then vision = stat
        elseif stat.id == "medicineWait" then wait = stat end
    end
    -- 6.24% more is written to two places under 10%; 0.004% reads nothing at all.
    assert(Catalog.phrase(power, 1.0624, 1, 0.06) == "+6.24% hit power")
    assert(Catalog.phrase(power, 1, 1.5, -0.33) == "-33% hit power")
    assert(Catalog.phrase(power, 1.00004, 1, 0.00004) == nil)
    -- A custom phrase is held to the same zero: 0.99996 against 1 retained vision is 0.004%.
    assert(Catalog.phrase(vision, 0.99996, 1, 0.00004) == nil)
    assert(Catalog.phrase(vision, 0.5, 1, 0.5) == "+50% vision impairment")
    -- A change under a minute is no size on a clock, and a whole one is.
    assert(Catalog.phrase(wait, 0.9, 0.2, 1) == nil and Catalog.phrase(wait, 90, 30, 1) == "+1h first dose takes effect in")
    -- The card's summary: the vision change is nothing, the insulation change is 25 points, and the card keeps
    -- the one entry (an empty summary would make this loop prove nothing).
    local function layer(name, insulation, vision)
        return obj({ "InventoryItem", "Clothing" }, { getDisplayName = name, getBodyLocation = "Jacket",
            getInsulation = insulation, getVisionModifier = vision })
    end
    f.worn = { { item = layer("Old coat", 0.25, 1), location = "Jacket" } }
    local model = Card.model(layer("New coat", 0.5, 0.99996), 0)
    assert(#model.summary == 1 and model.summary[1].text == "+25% insulation", #model.summary)
    -- Both values write 0.004% and 0% as "0%", so the vision row is unchanged and folds away until Shift.
    assert(row(model, "Vision impairment") == nil, "an unchanged row is folded")
    assert(model.folded >= 1)
    f.keys[Keyboard.KEY_LSHIFT] = true
    f.now = f.now + Card.CACHE_MS
    local shown = row(Card.model(layer("New coat", 0.5, 0.99996), 0), "Vision impairment")
    f.keys[Keyboard.KEY_LSHIFT] = nil
    assert(shown and shown.delta == nil and shown.tone == nil)
end)

test("a jacket with nothing in its slot folds a vision that reads the same as none, and a small amount is never written as nothing", function()
    local Catalog = require "LootBox/ItemCatalog"
    local function jacket(vision)
        return obj({ "InventoryItem", "Clothing" }, { getDisplayName = "Bare", getBodyLocation = "Jacket",
            getInsulation = 0.5, getVisionModifier = vision })
    end
    -- Retained vision 0.99996 reads 0.004% impairment, "0%", as the baseline of 1 does.
    f.worn = {}
    local model = Card.model(jacket(0.99996), 0)
    assert(model.vs ~= nil and row(model, "Insulation") ~= nil)
    assert(row(model, "Vision impairment") == nil, "reads the same as no impairment, so it folds")
    f.keys[Keyboard.KEY_LSHIFT] = true
    f.now = f.now + Card.CACHE_MS
    local shown = row(Card.model(jacket(0.99996), 0), "Vision impairment")
    f.keys[Keyboard.KEY_LSHIFT] = nil
    assert(shown and shown.valueTone == nil and shown.delta == nil and shown.tone == nil, "no red for a 0%")
    -- Real impairment still shows, and is red.
    f.now = f.now + Card.CACHE_MS
    local real = row(Card.model(jacket(0.9), 0), "Vision impairment")
    assert(real and real.text == "10%" and real.valueTone == "bad")
    -- A positive amount under a hundredth says so; zero is zero, and such a change is no change.
    assert(Catalog.number(0.0039) == "< 0.01" and Catalog.number(-0.0039) == "> -0.01" and Catalog.number(0) == "0")
    assert(Catalog.number(0.004) ~= "0" and Catalog.number(0.05) == "0.05" and Catalog.size(0.0039) == nil)
    -- Only what would round to nothing reads as under a hundredth; 1/128 rounds to 0.01 like any other number.
    assert(Catalog.number(0.0078125) == "0.01" and Catalog.number(-0.0078125) == "-0.01")
    assert(Catalog.signed(0.5) == "+0.5" and Catalog.signed(0.0039) == "< +0.01" and Catalog.signed(-0.0039) == "> -0.01")
    assert(Catalog.signed(0.002, "tiles") == "< +0.01 tiles" and Catalog.signed(0) == "0")
    -- Two places at any size where a row asks for them.
    assert(Catalog.format(12.25, "hundredths") == "12.25" and Catalog.signed(11.25, "hundredths") == "+11.25")
    assert(Catalog.format(0.004, "hundredths") == "< 0.01" and Catalog.format(0, "hundredths") == "0")
end)

test("a summary slot left by a phrase that reads as nothing goes to the next change", function()
    local Catalog = require "LootBox/ItemCatalog"
    -- Two stats of our own: the heavier one's phrase reads as nothing, the lighter one's does not. The card must
    -- skip the first and fill the slot with the second, not stop at the first it leaves out.
    local added = {}
    local function stat(id, weight, phrase)
        added[#added + 1] = Catalog.add { id = id, group = "Test", label = id, unit = "whole", better = 1, weight = weight,
            phrase = phrase, value = function(item) local method = item[id]; return method and method(item) end }
    end
    stat("zzFirst", 10, function() return nil end)
    stat("zzSecond", 5, function() return "+5 second" end)
    stat("zzThird", 3, function() return "+3 third" end)
    stat("zzFourth", 1, function() return "+1 fourth" end)
    local function thing(a, b, c, d)
        return obj({ "InventoryItem" }, { getDisplayName = "Thing", zzFirst = a, zzSecond = b, zzThird = c, zzFourth = d })
    end
    local model = Stats.card(thing(10, 10, 10, 10), f.chr, { against = thing(5, 5, 5, 5) })
    for _, entry in ipairs(added) do
        for index, candidate in ipairs(Catalog.stats) do if candidate == entry then table.remove(Catalog.stats, index) break end end
    end
    -- Three entries, the heaviest's empty phrase left out: taking the first three changes and then dropping
    -- the empty one would leave two.
    assert(#model.summary == 3 and model.summary[1].text == "+5 second" and model.summary[2].text == "+3 third"
        and model.summary[3].text == "+1 fourth", #model.summary .. " entries")
end)

print(passed .. " item card cases passed")
