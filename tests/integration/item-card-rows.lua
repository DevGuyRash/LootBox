-- No item card shows the same label twice. One fully populated card per item
-- archetype the other item card suites build (food, drink, book, medicine,
-- weapon, clothing, bag, fishing rod, drainable), with every optional mod
-- loaded and every AllInfo option on, drawn with Shift held and set against a
-- like item. The game's items, the character and the mods' public APIs are
-- doubles; the card itself is real.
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
function getTextOrNull() return nil end
function getText(key) return key end
function getRecipeDisplayName(recipe) return recipe end
function getItemNameFromFullType(fullType) assert(type(fullType) == "string" and fullType:find(".", 1, true), "fullType must contain \".\" i.e. module.type"); return (fullType:gsub("^Base%.", "")) end
function getTimestampMs() return f.now end
function getSpecificPlayer(index) if index == 0 then return f.chr end end
function getPlayer() return f.chr end
function getActivatedMods()
    return { contains = function(_, id)
        for _, active in ipairs(f.mods) do if active == id then return true end end
        return false
    end }
end
function getGameTime() return obj({}, { getWorldAgeHours = 100, getMinutesPerDay = 60, getHour = 6, getMinutes = 29 }) end
function getSandboxOptions()
    return { getDayLengthMinutes = function() return 60 end, getElecShutModifier = function() return -1 end,
        getOptionByName = function(_, name)
            if name == "EnableTaintedWaterText" then return { getValue = function() return true end } end
        end }
end
local function colorInfo(r, g, b) return obj({}, { getR = r, getG = g, getB = b }) end
function getCore()
    return obj({}, { getScreenWidth = 1400, getScreenHeight = 900, getDebug = true,
        getGoodHighlitedColor = colorInfo(0, 1, 0.2), getBadHighlitedColor = colorInfo(1, 0, 0),
        getOptionShowItemModInfo = true })
end
function getDebug() return true end
function getDebugOptions() return { getBoolean = function() return true end } end
function isKeyDown() return true end
Keyboard = { KEY_LSHIFT = 42, KEY_RSHIFT = 54 }
Perks = setmetatable({}, { __index = function(_, name) return name end })
CharacterTrait = { FAST_READER = "FastReader", SLOW_READER = "SlowReader", ILLITERATE = "Illiterate",
    NUTRITIONIST = "Nutritionist", NUTRITIONIST2 = "Nutritionist2" }
CharacterStat = { HUNGER = "Hunger", INTOXICATION = "Intoxication" }
FluidType = { Water = "Water", TaintedWater = "TaintedWater", Bleach = "Bleach" }
WeaponCategory = setmetatable({}, { __index = function(_, name) return name end })
ItemTag = setmetatable({}, { __index = function(_, name) return name end })
ItemBodyLocation = { EYES = "Eyes" }
BloodBodyPartType = setmetatable({}, { __index = function(_, name) return name end })
BodyDamage = { getSicknessFromCorpsesRate = function() return 0 end }
package.loaded["LootBox/Log"] = { guard = function(_, run, ...) return run(...) end }
package.loaded["LootBox/App"] = { preference = function() return true end }
package.loaded["LootBox/UIKit"] = {
    LINE = 10, FONT = "small", colors = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, a = 1 } end }),
    width = function(text) return #tostring(text) * 6 end,
    fit = function(text) return text end,
    wrap = function(text) return { text } end,
}
Events = { OnGameStart = { Add = function() end } }

local Stats = require "LootBox/ItemStats"

-- The mods the user runs, as far as the card reads them: every option is on.
local function mods()
    f.mods = { "\\AllInfo", "\\SecondNature", "\\NutritionHelper" }
    AllInfo = { enabled = function() return true end }
    local hues = { carbs = { r = 0.50, g = 0.66, b = 0.92, a = 1 }, fat = { r = 0.40, g = 0.80, b = 0.80, a = 1 },
        protein = { r = 0.76, g = 0.60, b = 0.94, a = 1 } }
    AutoMindful = { FoodHover = { hues = hues, readable = function() return true end,
        sample = function() return { ageRate = 1 / 24, cookRate = 1.25 } end } }
    package.loaded["AutoMindful/Options"] = { foodHover = function() return "always" end, foodTooltip = function() return "full" end }
    package.loaded["AutoMindful/Clock"] = {
        parts = function(minutes) return math.floor(minutes + 0.5) .. "m", math.floor(minutes * 2.5 + 0.5) .. "s" end,
        realSeconds = function(minutes) return minutes * 2.5 end,
        real = function(seconds) return math.floor(seconds + 0.5) .. "s" end,
    }
    package.loaded["AutoMindful/Diet"] = { goal = function() return "lowcarb" end, fit = function() return -0.5 end }
    package.loaded["AutoMindful/Nutrition"] = {
        food = function() return { calories = 600, carbs = 50, fat = 20, protein = 30, hunger = 0.25,
            share = { carbs = 0.40, fat = 0.36, protein = 0.24 } } end,
        read = function() return { calories = 900, gainLine = 1000, lossLine = 0, carbs = 360, fat = 50, protein = 25 } end,
        rules = { calories = { low = -2200, high = 3700 }, protein = { bonus = 50, bonusTop = 300, penalty = -300 },
            gain = { rich = 400 } },
    }
    local palette = { ok = { r = 0.2, g = 0.5, b = 0.2 }, warn = { r = 0.5, g = 0.4, b = 0.2 }, danger = { r = 0.5, g = 0.2, b = 0.2 } }
    NH_Calculations = { canSeeNutritionInfo = function() return true end, getWeightState = function() return "normal" end,
        isUnderweightState = function() return false end, getColorMap = function() return palette end }
    NH_ModOptions = { config = { foodTooltips = true }, getOptionValue = function() return true end }
    Fishing = { rods = { ["Base.FishingRod"] = 1.25 }, breakRodReplacement = { ["Base.FishingRod"] = "Base.BrokenRod" },
        line = { ["Base.FishingLine"] = 0.04 }, hook = { ["Base.Tackle"] = 1.2 } }
    SkillBook = { Reloading = { perk = "Reloading", maxMultiplier3 = 8 } }
    CharacterProfessionDefinition = { getCharacterProfessionDefinition = function()
        return obj({}, { isGrantedRecipe = function(_, recipe) return recipe == "Wire" end })
    end }
    CharacterTraitDefinition = { getCharacterTraitDefinition = function() return obj({}, { isGrantedRecipe = false }) end }
end

local function character()
    f.worn = {}
    return obj({ "IsoPlayer" }, {
        getPerkLevel = 5, hasTrait = false, tooDarkToRead = false, isSitting = false, isTimedActionInstant = false,
        getPrimaryHandItem = function() return f.primary end, getSecondaryHandItem = function() return f.secondary end,
        getHittingMod = 1, getFatigueMod = 1, getAlreadyReadPages = 40, getModData = { Fishing_IsFirstFishing = true },
        isKnownPoison = true, isLiteratureRead = false, isRecipeActuallyKnown = false,
        getKnownRecipes = function() return list({ "Wire", "Hammer" }) end,
        getDescriptor = obj({}, { getCharacterProfession = "Electrician" }),
        getCharacterTraits = obj({}, { getKnownTraits = list({}) }),
        getWornItems = function() return list(f.worn) end,
        getBodyLocationGroup = obj({}, { isMultiItem = false, isExclusive = false }),
        getXp = obj({}, { getMultiplier = 1 }),
        getStats = obj({}, { get = function(_, stat) return stat == "Hunger" and 0.85 or 0 end }),
        getBodyDamage = obj({}, { getDrunkIncreaseValue = 400, getInfectionGrowthRate = 0.001,
            GetBaseCorpseSickness = 0 }),
        getDepressEffect = 0, getVehicle = nil,
    })
end

-- A fluid container the way FluidContainer shows it.
local function liquid(kind, name, shade, poisonous)
    return obj({}, { getFluidType = kind, getTranslatedName = name, getColor = shade, isPoisonous = poisonous == true,
        isCategory = false })
end
local function vessel(amount, parts, props)
    local properties = obj({}, props)
    local sample = obj({}, { size = #parts, getFluid = function(_, i) return parts[i + 1][1] end,
        getPercentage = function(_, i) return parts[i + 1][2] end, release = function() end })
    local container = obj({}, {
        getAmount = amount, getCapacity = 1, isEmpty = false, getProperties = properties,
        getColor = colorInfo(0.4, 0.5, 0.9), isTainted = true, isPoisonous = true, isTaintedStatusKnown = true,
        isPrimaryFluidType = false,
        getPoisonEffect = setmetatable(obj({}, { getLevel = 2 }), { __tostring = function() return "Medium" end }),
        createFluidSample = sample,
    })
    return obj({ "InventoryItem" }, { getDisplayName = "Water bottle", getFullType = "Base.WaterBottle",
        getFluidContainerFromSelfOrWorldItem = container, getFluidContainer = container })
end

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
            getOutermostContainer = obj({}, { getTemperature = 1 }), getTooltip = nil,
        })
    end
    return roast(2.5), roast(1.5)
end

archetypes.drink = function()
    local beer = liquid("Beer", "Beer", colorInfo(1, 0.8, 0))
    local water = liquid(FluidType.TaintedWater, "Water", colorInfo(0.5, 0.8, 1), true)
    local function bottle(amount)
        return vessel(amount, { { beer, 0.5 }, { water, 0.5 } }, {
            getThirstChange = -0.24, getHungerChange = -0.16, getFatigueChange = -0.02, getStressChange = -0.04,
            getUnhappyChange = -14, getCalories = 325, getCarbohydrates = 23.6, getProteins = 8.4, getLipids = 4.4,
            getAlcohol = 0.02, getPoison = 8, hasProperties = true })
    end
    return bottle(0.8), bottle(0.4)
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
    return book(300), book(200)
end

archetypes.medicine = function()
    local function pills(uses)
        return obj({ "InventoryItem", "DrainableComboItem" }, { getType = "PillsBeta", getFullType = "Base.PillsBeta",
            getDisplayName = "Beta blockers", getCurrentUses = uses, getMaxUses = 10 })
    end
    return pills(3), pills(5)
end

archetypes.weapon = function()
    local function axe(damage)
        return obj({ "InventoryItem", "HandWeapon" }, {
            getDisplayName = "Fire axe", getFullType = "Base.Axe", isRanged = false, getMinDamage = damage, getMaxDamage = 2,
            getCriticalChance = 20, getCriticalDamageMultiplier = 5, getBaseSpeed = 1, getConditionMax = 13,
            getCondition = 11, getConditionLowerChance = 35, getTreeDamage = 35, getDoorDamage = 35, getActualWeight = 3,
            getWeight = 3, getMaxRange = 1.2, getEnduranceMod = 1, getMaxHitCount = 2, getSoundRadius = 30,
            isOfWeaponCategory = function(_, category) return category == "AXE" end, hasTag = tags("chop_tree"),
            getDamageMod = 1.1, getFatigueMod = 1, getHaveBeenRepaired = 1, getPushBackMod = 1.2,
            getKnockdownMod = 1, isTwoHandWeapon = true,
        })
    end
    return axe(0.8), axe(0.6)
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
        })
    end
    return jacket(20), jacket(35)
end

archetypes.bag = function()
    local function bag(name, contents)
        local inside = obj({}, { getItems = list({ obj({ "InventoryItem" }, { getName = contents }) }) })
        return obj({ "InventoryItem", "InventoryContainer" }, { getDisplayName = name, getCapacity = 18,
            getEffectiveCapacity = 20, canBeEquipped = "base:back", getItemContainer = inside, getInventory = inside,
            getContentsWeight = 10, getWeightReduction = 20, getBloodLevel = 0.45 })
    end
    return bag("School bag", "Hammer"), bag("Duffel bag", "Saw")
end

archetypes.rod = function()
    local function rod(condition)
        return obj({ "InventoryItem", "HandWeapon" }, { getFullType = "Base.FishingRod", getDisplayName = "Fishing rod",
            isRanged = false, getConditionMax = 10, getCondition = condition,
            getModData = { fishing_LineType = "Base.FishingLine", fishing_LineCondition = 0.625,
                fishing_HookType = "Base.Tackle" } })
    end
    return rod(10), rod(7)
end

archetypes.drainable = function()
    local function torch(uses)
        return obj({ "InventoryItem", "DrainableComboItem" }, { getFullType = "Base.HandTorch", getDisplayName = "Hand torch",
            getCurrentUsesFloat = 0.6, getUseDelta = 0.006, getCurrentUses = uses, getMaxUses = 166, canBeActivated = true,
            getLightDistance = 15, getLightStrength = 1.8, isTorchCone = true, getTorchDot = 0.5, getType = "HandTorch" })
    end
    return torch(100), torch(60)
end

-- The pairs of groups in which one label may repeat because the rows describe
-- different things: the freshness state against the preparation state, a
-- nutrient's amount against its NutritionHelper rating, and the live drink
-- effects against the same properties in the debug lines.
local allowed = {
    ["Freshness|Preparation"] = true, ["Nutrition|Nutrition quality"] = true,
    ["Current fill|Current fill (debug)"] = true,
}

local function duplicates(model)
    local found, seen = {}, {}
    for _, group in ipairs(model.groups) do
        for _, row in ipairs(group.rows) do
            local label = tostring(row.label)
            for _, earlier in ipairs(seen[label] or {}) do
                local a, b = earlier, group.name
                if a == b then
                    found[#found + 1] = label .. " twice in " .. a
                elseif not allowed[a .. "|" .. b] and not allowed[b .. "|" .. a] then
                    found[#found + 1] = label .. " in " .. a .. " and " .. b
                end
            end
            seen[label] = seen[label] or {}
            seen[label][#seen[label] + 1] = group.name
        end
    end
    return found
end

local function labels(model)
    local seen = {}
    for _, group in ipairs(model.groups) do
        for _, row in ipairs(group.rows) do seen[tostring(row.label)] = true end
    end
    return seen
end

-- Rows each archetype's card must have, so that an empty card cannot pass.
local expected = {
    food = { "Hunger", "Fatigue", "Tainted", "Tainted (Second Nature)", "Stale in", "Stale in (Second Nature)",
        "Burnt in (Second Nature)", "Milk type", "Calories", "Carbohydrates (Second Nature)", "Poison" },
    drink = { "Contents", "Holds", "Thirst", "Intoxication (base)", "Alcohol by volume", "Poison effect of 800 mL" },
    book = { "Teaches", "Reading speed", "Reading time left", "Recipes (4)", "Recipe status", "Schematic status" },
    medicine = { "Uses left", "Duration per dose", "Effect per dose", "Details" },
    weapon = { "Your hit power", "Damage", "Condition", "Repaired", "Weight" },
    clothing = { "Bite defense", "Condition", "Run speed", "Bloody" },
    bag = { "Your capacity", "Weight reduction", "Contents" },
    rod = { "Condition", "Rod tension", "Line", "Hook" },
    drainable = { "Remaining", "Uses left", "Light reach", "Light lasts" },
}

local count = 0
local names = { "food", "drink", "book", "medicine", "weapon", "clothing", "bag", "rod", "drainable" }
for _, name in ipairs(names) do
    f = { now = 100000, mods = {}, primary = nil }
    mods()
    f.chr = character()
    local Card = require "LootBox/ItemCard"
    Card.forget()
    local item, like = archetypes[name]()
    for _, opts in ipairs({ { all = true }, { all = true, against = like }, {} }) do
        local model = Stats.card(item, f.chr, opts)
        assert(model, name .. " has no card")
        local rows = 0
        for _, group in ipairs(model.groups) do rows = rows + #group.rows end
        assert(rows >= 3, name .. " card is nearly empty (" .. rows .. " rows)")
        if opts.all and not opts.against then
            local shown = labels(model)
            for _, label in ipairs(expected[name]) do assert(shown[label], name .. " card lacks " .. label) end
        end
        local repeated = duplicates(model)
        assert(#repeated == 0, name .. " card repeats a label: " .. table.concat(repeated, "; "))
    end
    count = count + 1
    print("PASS the " .. name .. " card shows no label twice")
end
print(count .. " item card archetypes checked")
