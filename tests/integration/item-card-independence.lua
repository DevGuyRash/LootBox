-- The card reads only the game. For one item of each kind (food, melee, gun,
-- clothing and shoes, light, radio, fluid container, book, recorded media,
-- seed, rod) the card built while six other tooltip mods are loaded, listed as
-- active and set to show everything is the card built with none of them: every
-- row, value, colour, comparison and drawn line. The game's items and the
-- character are doubles; the card itself is real.
if package then package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path end
next = nil -- Kahlua has none

local f
local function list(values)
    return {
        size = function() return #values end,
        get = function(_, index) return values[index + 1] end,
        contains = function(_, value)
            for _, entry in ipairs(values) do if entry == value then return true end end
            return false
        end,
        containsAll = function(self, entries)
            for index = 0, entries:size() - 1 do
                if not self:contains(entries:get(index)) then return false end
            end
            return true
        end,
    }
end
local function obj(classes, fields)
    local o = { classes = {} }
    for _, class in ipairs(classes) do o.classes[class] = true end
    for key, value in pairs(fields or {}) do
        if type(value) == "function" then o[key] = value else o[key] = function() return value end end
    end
    return o
end
local function tags(...)
    local set = {}
    for _, name in ipairs({ ... }) do set[name] = true end
    return function(_, tag) return set[tag] == true end
end

function instanceof(object, class) return type(object) == "table" and object.classes ~= nil and object.classes[class] == true end
-- A mod's own text keys exist only while it is loaded: with it they answer, without it they are missing,
-- so a lookup of one that the card makes either way shows as a difference.
local MOD_KEYS = { "Tooltip_AllInfo_", "UI_AllInfo_", "IGUI_AllInfo_", "Tooltip_NutritionHelper_", "UI_NutritionHelper_",
    "LootSense_", "UI_SecondNature_", "Tooltip_SecondNature_", "AutoMindful_", "NInv_", "UI_NeatInventory_", "ShelfAware_" }
local function modKey(key)
    if not (f and f.mods) then return false end
    for _, prefix in ipairs(MOD_KEYS) do
        if key:sub(1, #prefix) == prefix then return true end
    end
    return false
end
function getTextOrNull(key) if modKey(key) then return "Another mod's words for " .. key end end
function getText(key) if modKey(key) then return "Another mod's words for " .. key end return key end
function getRecipeDisplayName(recipe) return recipe end
function getItemNameFromFullType(fullType) assert(type(fullType) == "string" and fullType:find(".", 1, true), "fullType must contain \".\" i.e. module.type"); return (fullType:gsub("^Base%.", "")) end
function getTimestampMs() return f.now end
function getSpecificPlayer(index) if index == 0 then return f.chr end end
function getPlayer() return f.chr end
function getActivatedMods()
    return { contains = function(_, id) return f.mods ~= nil and f.mods[id] == true end }
end
function getGameTime() return obj({}, { getWorldAgeHours = 100, getMinutesPerDay = 60, getHour = 6, getMinutes = 29 }) end
function getSandboxOptions()
    return { getDayLengthMinutes = function() return 60 end, getElecShutModifier = function() return -1 end,
        getOptionByName = function(_, name)
            if name == "EnableTaintedWaterText" then return { getValue = function() return true end } end
            if name == "PlantGrowingSeasons" then return { getValue = function() return true end } end
        end }
end
local function colorInfo(r, g, b) return obj({}, { getR = r, getG = g, getB = b }) end
function getCore()
    return obj({}, { getScreenWidth = 1400, getScreenHeight = 900, getDebug = false,
        getGoodHighlitedColor = colorInfo(0, 1, 0.2), getBadHighlitedColor = colorInfo(1, 0, 0),
        getOptionShowItemModInfo = true })
end
function getDebug() return false end
function getDebugOptions() return { getBoolean = function() return false end } end
function isKeyDown() return true end
function calcNextTimeFactor() return 0.5 end
Keyboard = { KEY_LSHIFT = 42, KEY_RSHIFT = 54 }
Perks = setmetatable({}, { __index = function(_, name) return name end })
CharacterTrait = { FAST_READER = "FastReader", SLOW_READER = "SlowReader", ILLITERATE = "Illiterate",
    NUTRITIONIST = "Nutritionist", NUTRITIONIST2 = "Nutritionist2" }
CharacterStat = { HUNGER = "Hunger", INTOXICATION = "Intoxication" }
FluidType = { Water = "Water", TaintedWater = "TaintedWater", Bleach = "Bleach" }
WeaponCategory = setmetatable({}, { __index = function(_, name) return name end })
ItemTag = setmetatable({}, { __index = function(_, name) return name end })
ItemBodyLocation = { EYES = "Eyes", SHOES = "base:shoes", AMMO_STRAP = "ammo strap" }
BloodBodyPartType = setmetatable({}, { __index = function(_, name) return name end })
BodyDamage = { getSicknessFromCorpsesRate = function() return 0 end }
WeaponReloadType = { SHOTGUN = "shotgun", HANDGUN = "handgun" }
AmmoType = { SHOTGUN_SHELLS = { getItemKey = function() return "Base.ShotgunShells" end } }
package.loaded["LootBox/Log"] = { guard = function(_, run, ...) return run(...) end }
package.loaded["LootBox/App"] = { preference = function() return true end }
package.loaded["LootBox/UIKit"] = {
    LINE = 10, FONT = "small", colors = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, a = 1 } end }),
    width = function(text) return #tostring(text) * 6 end,
    fit = function(text) return text end,
    wrap = function(text) return { text } end,
}
Events = { OnGameStart = { Add = function() end } }

-- The card's modules are loaded after the environment is set up and again for each one, so a read
-- made when a module loads is seen too.
local Stats, Card
local function load()
    for _, name in ipairs({ "ItemFormulas", "ItemLinks", "ItemCatalog", "ItemSlots", "ItemStats", "ItemCard" }) do
        package.loaded["LootBox/" .. name] = nil
    end
    Stats, Card = require "LootBox/ItemStats", require "LootBox/ItemCard"
end

-- The six mods, as far as they could be read: present, active, every option on.
local function install(on)
    f.mods = on and {} or nil
    local names = { "AllInfo", "SecondNature", "NutritionHelper", "PinyosShelfAware", "LootSenseStorage", "NeatUI_Inventory" }
    if on then
        for _, name in ipairs(names) do f.mods[name], f.mods["\\" .. name] = true, true end
    end
    AllInfo = on and { enabled = function() return true end, compareTo = function() return nil end } or nil
    local hues = { carbs = { r = 0.50, g = 0.66, b = 0.92, a = 1 }, fat = { r = 0.40, g = 0.80, b = 0.80, a = 1 },
        protein = { r = 0.76, g = 0.60, b = 0.94, a = 1 } }
    AutoMindful = on and { FoodHover = { hues = hues, readable = function() return true end,
        sample = function() return { ageRate = 1 / 24, cookRate = 1.25 } end,
        bait = function() return { { text = "Rivers: Bass 75% (reel), Catfish 25%" } } end } } or nil
    package.loaded["AutoMindful/Options"] = on and { foodHover = function() return "always" end, foodTooltip = function() return "full" end } or nil
    package.loaded["AutoMindful/Clock"] = on and {
        parts = function(minutes) return math.floor(minutes + 0.5) .. "m", math.floor(minutes * 2.5 + 0.5) .. "s" end,
        realSeconds = function(minutes) return minutes * 2.5 end,
        real = function(seconds) return math.floor(seconds + 0.5) .. "s" end,
    } or nil
    package.loaded["AutoMindful/Diet"] = on and { goal = function() return "lowcarb" end, fit = function() return -0.5 end } or nil
    package.loaded["AutoMindful/Nutrition"] = on and {
        food = function() return { calories = 600, carbs = 50, fat = 20, protein = 30, hunger = 0.25,
            share = { carbs = 0.40, fat = 0.36, protein = 0.24 } } end,
        read = function() return { calories = 900, gainLine = 1000, lossLine = 0, carbs = 360, fat = 50, protein = 25 } end,
        rules = { calories = { low = -2200, high = 3700 }, protein = { bonus = 50, bonusTop = 300, penalty = -300 },
            gain = { rich = 400 } },
    } or nil
    local palette = { ok = { r = 0.2, g = 0.5, b = 0.2 }, warn = { r = 0.5, g = 0.4, b = 0.2 }, danger = { r = 0.5, g = 0.2, b = 0.2 } }
    NH_Calculations = on and { canSeeNutritionInfo = function() return true end, getWeightState = function() return "normal" end,
        isUnderweightState = function() return false end, getColorMap = function() return palette end } or nil
    NH_ModOptions = on and { config = { foodTooltips = true }, getOptionValue = function() return true end } or nil
    ShelfAware = on and {
        getData = function() return { settings = { lootTooltip = true }, registry = {} } end,
        getUniverse = function() return {} end, keyOfItem = function() return "key" end,
        Logic = { rank = function() return 0 end }, L = function(key) return key end,
    } or nil
    LootSense = on and {
        API = { getItemTag = function() return "Keep" end,
            getContainerSnapshot = function() return { label = "Medical", favorite = true } end,
            getLabelColor = function() return { r = 1, g = 0.45, b = 0.45 } end },
        Constants = { TAGS = { Keep = { prefix = "[K]", color = { r = 0.4, g = 1, b = 0.5 } } } },
    } or nil
    NeatInventory = on and {
        enabled = true,
        Reading = { enabled = function() return true end, state = function() return "target", true end },
        Media = { skillText = function() return "Carpentry, Cooking" end },
        Color = { good = { r = 0.45, g = 0.80, b = 0.40 }, accentSoft = { r = 0.95, g = 0.70, b = 0.40 },
            caution = { r = 0.95, g = 0.65, b = 0.20 }, cursor = { r = 0.45, g = 0.75, b = 1 } },
    } or nil
end

local function game()
    Fishing = { rods = { ["Base.FishingRod"] = 1.25 }, breakRodReplacement = { ["Base.FishingRod"] = "Base.BrokenRod" },
        line = { ["Base.FishingLine"] = 0.04, ["Base.Tackle"] = 0.125 }, hook = { ["Base.Tackle"] = 1.2 },
        lure = { All = { ["Base.Worm"] = true } }, fishes = {
            { itemType = "Base.Bass", maxWeight = 2.2, lure = { ["Base.Worm"] = 3 } },
            { itemType = "Base.Panfish", maxWeight = 1, lure = { ["Base.Worm"] = 4 } } } }
    TrapAnimals = { { type = "bird", baits = { ["Base.Worm"] = 25 } } }
    SkillBook = { Reloading = { perk = "Reloading", maxMultiplier3 = 8 } }
    CharacterProfessionDefinition = { getCharacterProfessionDefinition = function()
        return obj({}, { isGrantedRecipe = function(_, recipe) return recipe == "Wire" end })
    end }
    CharacterTraitDefinition = { getCharacterTraitDefinition = function() return obj({}, { isGrantedRecipe = false }) end }
    farming_vegetableconf = { props = { Crop = { seedName = "Base.CropSeed", timeToGrow = 48, harvestLevel = 4,
        waterLvl = 35, sowMonth = { 4, 5, 8 } } } }
    campingFuelType = { Log = 2 }
end

local function character()
    f.worn = {}
    return obj({ "IsoPlayer" }, {
        getPerkLevel = function(_, perk) return perk == "Farming" and 6 or 5 end,
        hasTrait = false, tooDarkToRead = false, isSitting = false, isTimedActionInstant = false,
        getPrimaryHandItem = function() return f.primary end, getSecondaryHandItem = function() return nil end,
        getHittingMod = 1, getFatigueMod = 1, getAlreadyReadPages = 40, getModData = { Fishing_IsFirstFishing = true },
        isKnownPoison = true, isLiteratureRead = false, isRecipeActuallyKnown = false,
        getKnownRecipes = function() return list({ "Wire", "Hammer" }) end,
        getDescriptor = obj({}, { getCharacterProfession = "Electrician" }),
        getCharacterTraits = obj({}, { getKnownTraits = list({}) }),
        getWornItems = function() return list(f.worn) end,
        getBodyLocationGroup = obj({}, { isMultiItem = false, isExclusive = false }),
        getXp = obj({}, { getMultiplier = 1 }),
        getStats = obj({}, { get = function(_, stat) return stat == "Hunger" and 0.85 or 0 end }),
        getBodyDamage = obj({}, { getDrunkIncreaseValue = 400, getInfectionGrowthRate = 0.001, GetBaseCorpseSickness = 0 }),
        getDepressEffect = 0, getVehicle = nil, isKnownMediaLine = function(_, guid) return guid == "line-1" end,
    })
end

local function liquid(kind, name, shade, poisonous)
    return obj({}, { getFluidType = kind, getTranslatedName = name, getColor = shade, isPoisonous = poisonous == true,
        isCategory = false })
end
local function vessel(amount, parts, props)
    local sample = obj({}, { size = #parts, getFluid = function(_, i) return parts[i + 1][1] end,
        getPercentage = function(_, i) return parts[i + 1][2] end, release = function() end })
    local container = obj({}, {
        getAmount = amount, getCapacity = 1, isEmpty = false, getProperties = obj({}, props),
        getColor = colorInfo(0.4, 0.5, 0.9), isTainted = true, isPoisonous = true, isTaintedStatusKnown = true,
        isPrimaryFluidType = false,
        getPoisonEffect = setmetatable(obj({}, { getLevel = 2 }), { __tostring = function() return "Medium" end }),
        createFluidSample = sample,
    })
    return obj({ "InventoryItem" }, { getDisplayName = "Water bottle", getFullType = "Base.WaterBottle",
        getFluidContainerFromSelfOrWorldItem = container, getFluidContainer = container })
end

-- Each returns the item, one like it to set it against, and what is in the hand.
local archetypes = {}

archetypes.food = function()
    local function roast(heat)
        return obj({ "InventoryItem", "Food" }, {
            getDisplayName = "Roast", getFullType = "Base.Roast", IsFood = true, getID = 17,
            getHungerChange = -0.25, getThirstChange = -0.1, getEnduranceChange = 0.1, getFatigueChange = -0.05,
            getStressChange = -0.04, getBoredomChange = -5, getUnhappyChange = -10,
            getAge = 1, getOffAge = 2, getOffAgeMax = 4, getBaseHunger = -0.25, getHeat = heat, getFreezingTime = 0,
            getCompostTime = 0, isCooked = true, isIsCookable = true, getCookingTime = 35, getMinutesToCook = 20,
            getMinutesToBurn = 50, isFrozen = false, isPackaged = true, getModData = {},
            getCalories = 450, getCarbohydrates = 30, getLipids = 18, getProteins = 25,
            getMilkType = "CowMilk", isTainted = true, hasMetal = true, getPoisonPower = 20,
            isGoodHot = true, isBadInMicrowave = true, isCookedInMicrowave = false, isbDangerousUncooked = false,
            getExtraItems = list({ "Base.Carrot" }), getSpices = list({ "Base.Salt" }),
            getOutermostContainer = obj({}, { getTemperature = 3 }),
        })
    end
    return roast(2), roast(1.5), obj({ "InventoryItem" }, { getDisplayName = "Hammer" })
end

archetypes.bait = function()
    return obj({ "InventoryItem", "Food" }, { getDisplayName = "Worm", getFullType = "Base.Worm", IsFood = true,
        isCooked = false, getHungerChange = -0.05, getModData = {} })
end

archetypes.melee = function()
    local function axe(damage)
        return obj({ "InventoryItem", "HandWeapon" }, {
            getDisplayName = "Fire axe", getFullType = "Base.Axe", isRanged = false, getMinDamage = damage, getMaxDamage = 2,
            getCriticalChance = 20, getCriticalDamageMultiplier = 5, getBaseSpeed = 1, getConditionMax = 13,
            getCondition = 11, getConditionLowerChance = 35, getTreeDamage = 35, getDoorDamage = 35, getActualWeight = 3,
            getWeight = 3, getMaxRange = 1.2, getEnduranceMod = 1, getMaxHitCount = 2, getSoundRadius = 30,
            isOfWeaponCategory = function(_, category) return category == "AXE" end, hasTag = tags("CHOP_TREE"),
            getScriptItem = obj({}, { containsWeaponCategory = function(_, category) return category == "AXE" end,
                getSwingAnim = "Bat" }),
            getSwingAnim = "Heavy", getDamageMod = 1.1, getFatigueMod = 1, getHaveBeenRepaired = 1, getPushBackMod = 1.2,
            getKnockdownMod = 1, isTwoHandWeapon = true, getWeightReduction = 0, getPerk = obj({}, { getName = "Axe" }), hasSharpness = true, getSharpness = 0.5,
            getMaxSharpness = 0.75,
        })
    end
    return axe(0.8), axe(0.6), axe(0.7)
end

archetypes.gun = function()
    local function gun(range, hit, crit, noise)
        return obj({ "InventoryItem", "HandWeapon" }, {
            getDisplayName = "M9", getFullType = "Base.Pistol", isRanged = true, getMaxRange = range, getHitChance = hit,
            getCriticalChance = crit, getSoundRadius = noise, getMaxAmmo = 15, getClipSize = 17,
            getCurrentAmmoCount = 8, getMagazineType = "Base.9mmClip", isContainsClip = true, haveChamber = true,
            isRoundChambered = true, getAmmoType = { getItemKey = function() return "Base.Bullets9mm" end },
            getConditionMax = 15, getCondition = 14, getConditionLowerChance = 200, getJamGunChance = 1,
            getAimingTime = 15, getMinSightRange = 2, getMaxSightRange = 6, getAimingPerkHitChanceModifier = 4,
            getAimingPerkCritModifier = 6, getMaxHitCount = 1,
        })
    end
    return gun(15.5, 50, 25, 120), gun(15, 45, 20, 100), gun(15, 45, 20, 100)
end

archetypes.clothing = function()
    local torso = BloodBodyPartType.Torso_Upper
    local function jacket(bite)
        return obj({ "InventoryItem", "Clothing" }, {
            getDisplayName = "Jacket", getBodyLocation = "base:jacket", getCoveredParts = list({ torso }),
            getBiteDefense = bite, getScratchDefense = 50, getBulletDefense = 15,
            getDefForPart = function(_, _, bites) return bites and bite or 50 end,
            getCondition = 8, getConditionMax = 10, getInsulation = 0.375, getWindresistance = 0.2, getWaterResistance = 0.1,
            getBloodLevel = 40, getDirtiness = 20, getWetness = 10, getHolesNumber = 1, getPatchesNumber = 1,
            getRunSpeedModifier = 0.95, getCombatSpeedModifier = 0.95, getDiscomfortModifier = 0.1, getChanceToFall = 5,
            getCorpseSicknessDefense = 0, isCosmetic = false,
        })
    end
    return jacket(20), jacket(35), nil
end

archetypes.shoes = function()
    local function shoes(power, name)
        return obj({ "InventoryItem", "Clothing" }, {
            getDisplayName = name, getBodyLocation = ItemBodyLocation.SHOES, getStompPower = power,
            getRunSpeedModifier = 0.9, getCombatSpeedModifier = 1.04, getInsulation = 0.2,
            getCondition = 19, getConditionMax = 30, getHolesNumber = 0, isCosmetic = false,
        })
    end
    return shoes(2.5, "Army boots"), shoes(1, "Plain shoes"), nil
end

archetypes.light = function()
    local function torch(uses)
        return obj({ "InventoryItem", "DrainableComboItem" }, { getFullType = "Base.HandTorch", getDisplayName = "Hand torch",
            getCurrentUsesFloat = 0.6, getUseDelta = 0.006, getCurrentUses = uses, getMaxUses = 166, canBeActivated = true,
            getLightDistance = 15, getLightStrength = 1.8, isTorchCone = true, getTorchDot = 0.5, getType = "HandTorch" })
    end
    return torch(100), torch(60), torch(80)
end

archetypes.lantern = function()
    local function lantern(uses, emits)
        return obj({ "InventoryItem", "DrainableComboItem" }, { getFullType = "Base.Lantern", getDisplayName = "Lantern",
            canEmitLight = emits, getCurrentUsesFloat = uses * 0.007, getUseDelta = 0.007, getCurrentUses = uses,
            getMaxUses = 142, getLightDistance = 15, getLightStrength = 1.5, isTorchCone = false, canBeActivated = false })
    end
    return lantern(0, false), lantern(50, true), lantern(100, true)
end

archetypes.radio = function()
    local function radio(name, power)
        return obj({ "InventoryItem", "Radio" }, { getDisplayName = name, getFullType = "Base.Radio",
            getDeviceData = obj({}, { getIsBatteryPowered = true, getPower = power, getUseDelta = 0.005,
                getIsTwoWay = true, getTransmitRange = 100 }) })
    end
    return radio("Radio", 0.45), radio("Walkie-talkie", 0.3), radio("Handheld radio", 0.3)
end

archetypes.fluid = function()
    local beer = liquid("Beer", "Beer", colorInfo(1, 0.8, 0))
    local water = liquid(FluidType.TaintedWater, "Water", colorInfo(0.5, 0.8, 1), true)
    local function bottle(amount)
        return vessel(amount, { { beer, 0.5 }, { water, 0.5 } }, {
            getThirstChange = -0.24, getHungerChange = -0.16, getFatigueChange = -0.02, getStressChange = -0.04,
            getUnhappyChange = -14, getCalories = 325, getCarbohydrates = 23.6, getProteins = 8.4, getLipids = 4.4,
            getAlcohol = 0.02, getPoison = 8, hasProperties = true })
    end
    return bottle(0.8), bottle(0.4), nil
end

archetypes.book = function()
    local function book(pages)
        return obj({ "InventoryItem", "Literature" }, {
            getDisplayName = "Reloading III", getFullType = "Base.BookReloading3", getSkillTrained = "Reloading",
            getLvlSkillTrained = 5, getMaxLevelTrained = 6, getNumberOfPages = pages,
            getLearnedRecipes = list({ "Wire", "Hammer", "Sew" }),
            getModData = { learnedRecipe = "Sew", literatureTitle = "Reloading III" },
            getBoredomChange = -5, getStressChange = -0.04, getUnhappyChange = -3,
        })
    end
    return book(300), book(200), nil
end

archetypes.media = function()
    local lines = {
        obj({}, { getTextGuid = "line-1", getCodes = "CRP+9,RCP=ReadRecipe" }),
        obj({}, { getTextGuid = "line-2", getCodes = " CRP+1,COO+2,RCP=Zebra,STS+2" }),
    }
    local function tape()
        return obj({ "InventoryItem" }, { isRecordedMedia = true, hasBeenSeen = false, hasBeenHeard = true,
            getDisplayName = "Woodcraft tape", getMediaData = obj({}, {
                getId = "woodcraft-2", getTranslatedTitle = "Woodcraft", getTranslatedSubTitle = "Episode 2",
                getTranslatedAuthor = "The Woodcraft Host", getLineCount = 2,
                getLine = function(_, i) return lines[i + 1] end }) })
    end
    return tape(), tape(), nil
end

archetypes.heardTape = function()
    local function tape()
        return obj({ "InventoryItem" }, { isRecordedMedia = true, getDisplayName = "Old tape", getMediaData = obj({}, {
            getTranslatedTitle = "Old", getLineCount = 1,
            getLine = function() return obj({}, { getTextGuid = "line-1", getCodes = "CRP+9" }) end }) })
    end
    return tape(), tape(), nil
end

archetypes.bag = function()
    local function bag(name, contents)
        local inside = obj({}, { getItems = list({ obj({ "InventoryItem" }, { getName = contents }) }) })
        return obj({ "InventoryItem", "InventoryContainer" }, { getDisplayName = name, getCapacity = 18,
            getEffectiveCapacity = 20, canBeEquipped = "base:back", getItemContainer = inside, getInventory = inside,
            getContentsWeight = 10, getWeightReduction = 20, getBloodLevel = 0.45, getBloodClothingType = list({ "Bag" }) })
    end
    return bag("School bag", "Hammer"), bag("Duffel bag", "Saw"), nil
end

archetypes.part = function()
    local function part(range)
        return obj({ "InventoryItem", "WeaponPart" }, { getDisplayName = "Red dot", getFullType = "Base.RedDot",
            getPartType = "Scope", getMountOn = list({ "Base.Pistol" }), getMaxRange = range })
    end
    return part(3), part(2), nil
end

archetypes.ammo = function()
    local function magazine(count)
        return obj({ "InventoryItem" }, { getFullType = "Other.Magazine", getDisplayName = "Magazine", getMaxAmmo = 15,
            getCurrentAmmoCount = count, getAmmoType = { getItemKey = function() return "Base.Bullets9mm" end },
            getGunTypeString = "Carbine, Pistol" })
    end
    return magazine(6), magazine(9), nil
end

archetypes.seed = function()
    local function seed() return obj({ "InventoryItem" }, { getFullType = "Base.CropSeed", getDisplayName = "Crop seeds" }) end
    return seed(), seed(), nil
end

archetypes.rod = function()
    local function rod(condition)
        return obj({ "InventoryItem", "HandWeapon" }, { getFullType = "Base.FishingRod", getDisplayName = "Fishing rod",
            isRanged = false, getConditionMax = 10, getCondition = condition, hasTag = tags("FISHING_ROD"),
            getCriticalChance = 10, getMaxRange = 1.2, getMinDamage = 0.3, getMaxDamage = 0.5,
            getModData = { fishing_LineType = "Base.FishingLine", fishing_LineCondition = 0.625,
                fishing_HookType = "Base.Tackle" } })
    end
    return rod(10), rod(7), nil
end

archetypes.medicine = function()
    local function pills(uses)
        return obj({ "InventoryItem", "DrainableComboItem" }, { getType = "PillsBeta", getFullType = "Base.PillsBeta",
            getDisplayName = "Beta blockers", getCurrentUses = uses, getMaxUses = 10 })
    end
    return pills(3), pills(5), nil
end

local names = { "food", "bait", "melee", "gun", "clothing", "shoes", "light", "lantern", "radio", "fluid", "book", "media",
    "heardTape", "bag", "part", "ammo", "seed", "rod", "medicine" }

-- Every leaf of a value with the path to it, so a difference can be named.
local function flatten(value, path, out)
    local kind = type(value)
    if kind == "table" then
        local keys = {}
        for key in pairs(value) do keys[#keys + 1] = key end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        if #keys == 0 then out[#out + 1] = path .. " = {}" end
        for _, key in ipairs(keys) do flatten(value[key], path .. "." .. tostring(key), out) end
    elseif kind == "number" then
        out[#out + 1] = path .. " = " .. string.format("%.9g", value)
    elseif kind ~= "function" then
        out[#out + 1] = path .. " = " .. tostring(value)
    end
    return out
end

local function tooltip(item)
    local tip = { item = item, width = 220, height = 160, texts = {}, rects = 0,
        tooltip = { getWeightOfStack = function() return 3 end },
        backgroundColor = { r = 0, g = 0, b = 0, a = 1 }, borderColor = { r = 1, g = 1, b = 1, a = 1 } }
    function tip:isVisible() return true end
    function tip:getAbsoluteX() return 400 end
    function tip:getAbsoluteY() return 300 end
    function tip:drawRect() self.rects = self.rects + 1 end
    function tip:drawRectBorder() end
    function tip:drawText(text, _, _, r, g, b) self.texts[#self.texts + 1] = { text = text, r = r, g = g, b = b } end
    tip.drawTextRight = tip.drawText
    return tip
end

-- The card for each item as the card model and as drawn, with the mods or without.
local function build(on)
    f = { now = 100000, primary = nil }
    install(on)
    game()
    load()
    f.chr = character()
    ISContextMenu = {}
    local result, labels = {}, {}
    for _, name in ipairs(names) do
        local item, like, held = archetypes[name]()
        f.primary = held
        for _, mode in ipairs({ "all", "plain", "against" }) do
            local opts = mode == "all" and { all = true } or mode == "against" and { all = true, against = like } or {}
            if mode ~= "against" or like then
                f.now = f.now + 1000
                Card.forget()
                local model = Stats.card(item, f.chr, opts)
                result[name .. " " .. mode] = flatten(model, "model", {})
                if mode == "all" then
                    labels[name] = {}
                    for _, group in ipairs(model.groups) do
                        for _, row in ipairs(group.rows) do labels[name][tostring(row.label)] = true end
                    end
                end
            end
        end
        local tip = tooltip(item)
        -- Neat Inventory's combined view hands its source line to the tooltip.
        if on then tip.ninvWhere = "In: Backpack, Crate" end
        f.now = f.now + 1000
        Card.forget()
        Card.show(tip, 0)
        result[name .. " drawn"] = flatten(tip.texts, "drawn", {})
        result[name .. " drawn"][#result[name .. " drawn"] + 1] = "boxes = " .. tip.rects
        f.primary = nil
    end
    return result, labels
end

local function differences(plain, mods)
    local found = {}
    for _, name in ipairs(names) do
        for _, mode in ipairs({ "all", "plain", "against", "drawn" }) do
            local key = name .. " " .. mode
            local a, b = plain[key], mods[key]
            if a or b then
                a, b = a or {}, b or {}
                for index = 1, math.max(#a, #b) do
                    if a[index] ~= b[index] then
                        found[#found + 1] = key .. " line " .. index .. ": without the mods \"" .. tostring(a[index])
                            .. "\", with them \"" .. tostring(b[index]) .. "\""
                        break
                    end
                end
            end
        end
    end
    return found
end

-- Rows each item must have, from what its double has to give, so that a row failing the same way
-- in both builds cannot pass.
local expected = {
    food = { "Hunger", "Thirst", "Stale in", "Rotten in", "Calories", "Milk type", "Tainted", "Poison", "Ingredients" },
    bait = { "Hunger", "As bait", "Attracts" },
    melee = { "Weapon skill", "Your hit power", "Damage", "Critical chance", "Base critical chance", "Speed vs untrained",
        "Condition", "Sharpness", "Hits to fell a tree" },
    gun = { "Hit chance at best range", "Base hit chance", "Your range", "Ammo", "Chamber", "Magazine", "Fires",
        "Wear per shot", "Heard from outdoors" },
    clothing = { "Bite defense", "Insulation", "Condition", "Run speed", "Bloody" },
    shoes = { "Stomp power", "Run speed", "Condition" },
    light = { "Remaining", "Light reach", "Brightness", "Beam width", "Light lasts" },
    lantern = { "Remaining" },
    radio = { "Battery", "Battery lasts", "Talks to" },
    fluid = { "Contents", "Holds", "Thirst", "Intoxication (base)", "Poison", "Warning" },
    book = { "Teaches", "Max book XP boost", "Reading speed", "Reading time left", "Recipes (4)" },
    media = { "Title", "Author", "Base XP left", "Lines heard", "Status" },
    heardTape = { "Title", "Teaches", "Lines heard" },
    bag = { "Your capacity", "Weight reduction", "Contents", "Bloody" },
    part = { "Type", "Fits", "Range" },
    ammo = { "Ammo count", "Ammo type", "Gun type" },
    seed = { "Grows in", "Growth stage", "Sow in", "Needs water" },
    rod = { "Condition", "Holds high tension", "Line", "Hook", "Rod tension", "Fitted line frays after" },
    medicine = { "Duration per dose", "Effect per dose" },
}
local function expects(labels, which)
    local missing = {}
    for _, name in ipairs(names) do
        for _, label in ipairs(expected[name]) do
            if not labels[name][label] then missing[#missing + 1] = name .. ": " .. label end
        end
    end
    assert(#missing == 0, "cards lack rows " .. which .. ": " .. table.concat(missing, "; "))
end

-- Every global the card reads while it is built that the suite has not defined. A game global the suite
-- leaves out is listed; a name that is not (one mod's, or a seventh's) fails the suite without being named here.
local GAME_GLOBALS = {}
for _, name in ipairs({
    "ISCampingMenu", "ISFarmingMenu", "ISReloadWeaponAction", "MoodleType", "SandboxVars", "ScriptManager",
    "Temperature", "getScriptManager", "isAdmin",
}) do GAME_GLOBALS[name] = true end

local undefinedReads
local function watch()
    undefinedReads = {}
    setmetatable(_G, { __index = function(_, name) undefinedReads[name] = true end })
end
local function unwatch() setmetatable(_G, nil) end

local without, plain
watch()
without, plain = build(false)
unwatch()
local foreign = {}
for name in pairs(undefinedReads) do
    if not GAME_GLOBALS[name] then foreign[#foreign + 1] = name end
end
table.sort(foreign)
if #foreign > 0 then error("the card reads globals that no game defines here: " .. table.concat(foreign, ", "), 0) end
expects(plain, "without the mods")
local count = 0
for _, lines in pairs(without) do
    assert(#lines >= 3, "a card with nearly nothing in it would pass trivially")
    count = count + 1
end
local with, loaded = build(true)
expects(loaded, "with the mods")
local found = differences(without, with)
if #found > 0 then error(#found .. " cards differ when other tooltip mods are present; first: " .. found[1], 0) end
print("PASS the card is the same with six other tooltip mods loaded and active as with none (" .. count .. " cards checked)")
