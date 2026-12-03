-- The real card model, with the game's APIs doubled at the boundary.
if package then package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path end
next = nil

local f
local function list(values)
    return { size = function() return #values end, get = function(_, index) return values[index + 1] end }
end

function instanceof(object, class) return type(object) == "table" and object.classes and object.classes[class] == true end
local function obj(classes, fields)
    local o = { classes = {} }
    for _, class in ipairs(classes) do o.classes[class] = true end
    for key, value in pairs(fields or {}) do
        if type(value) == "function" then o[key] = value else o[key] = function() return value end end
    end
    return o
end

function getTextOrNull(key)
    if key == "Tooltip_item_Fatigue" then return "Tiredness" end
    if key == "Tooltip_food_Fatigue" then return "Food fatigue" end
    return f and f.words[key] or nil
end
function getText(key) return f.words[key] or key end
function getItemNameFromFullType(key) assert(type(key) == "string" and key:find(".", 1, true), "fullType must contain \".\" i.e. module.type"); return (key:gsub("^Base%.", "")) end
function getCore()
    return f.core
end
function getSpecificPlayer(index) if index == 0 then return f.chr end end
function getTimestampMs() return 1000 end
function isKeyDown(key) return key == Keyboard.KEY_LSHIFT and f.shift == true end
Keyboard = { KEY_LSHIFT = 42, KEY_RSHIFT = 54 }
function getGameTime() return obj({}, { getHour = 6, getMinutes = 29, getMinutesPerDay = function() return f.day or 60 end }) end
function getSandboxOptions()
    return { isUnstableScriptNameSpam = function() return f.report end, getDayLengthMinutes = function() return 60 end, -- the clock is GameTime's, which the tests move on their own
        getOptionByName = function(_, key)
        if f.options[key] ~= nil then return { getValue = function() return f.options[key] end } end
    end }
end
function getDebugOptions()
    return { getBoolean = function(_, option) return (option == "Tooltip.Attributes" or option == "Tooltip.Info" and f.tooltipInfo) and f.debug end }
end
function getDebug() return f.debug == true end
function isAdmin() return f.admin == true end
function getPlayer() return f.stockPlayer end

ItemTag = { HIDE_REMAINING = "hide", COMPASS = "compass", SHOW_CONDITION = "show", IS_FIRE_FUEL = "fire", FISHING_ROD = "rod" }
Perks = { Fishing = "Fishing", Farming = "Farming", Husbandry = "Husbandry" }
local Stats = require "LootBox/ItemStats"
package.loaded["LootBox/App"] = { preference = function() return true end }
package.loaded["LootBox/Log"] = {}
package.loaded["LootBox/UIKit"] = {
    LINE = 10, FONT = "small", colors = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, a = 1 } end }),
    width = function(text) return #tostring(text) * 6 end,
    fit = function(text) return text end,
    wrap = function(text) return { text } end,
}
local Card = require "LootBox/ItemCard"

local function row(model, label)
    for _, group in ipairs(model and model.groups or {}) do
        for _, entry in ipairs(group.rows) do if entry.label == label then return entry end end
    end
end
local function shows(model, label, expected)
    local found = assert(row(model, label), "Missing " .. label)
    assert(found.text == expected, label .. " expected " .. expected .. ", got " .. found.text)
    return found
end
local function near(a, b) return math.abs(a - b) < 0.000001 end
local function card(item, all) return Stats.card(item, f.chr, { all = all }) end
local passed = 0
local function test(name, run)
    f = { words = {}, options = {}, levels = {} }
    f.core = obj({}, { getOptionShowItemModInfo = function() return f.showMod end, getScreenWidth = 1200, getScreenHeight = 800 })
    f.chr = obj({ "IsoPlayer" }, {
        getPerkLevel = function(_, perk) return f.levels[perk] or 0 end,
        getPrimaryHandItem = function() return f.primary end,
        getSecondaryHandItem = function() return f.secondary end,
    })
    Fishing, TrapAnimals, ISCampingMenu, farming_vegetableconf = nil, nil, nil, nil
    AnimalContextMenu, campingFuelType = nil, nil
    getNumClassFields, getClassField, getClassFieldVal = nil, nil, nil
    Card.forget()
    run()
    passed = passed + 1
    print("PASS " .. name)
end

test("a working torch draws its optics and charge; an empty lantern only its charge, and nothing is compared", function()
    -- A flashlight in the main hand: other things held are not set against each other.
    f.primary = obj({ "DrainableComboItem" }, {
        getFullType = "Base.HandTorch", getDisplayName = "Hand torch", getCurrentUsesFloat = 0.6, getUseDelta = 0.006, getCurrentUses = 100, getMaxUses = 166,
        canBeActivated = true, getLightDistance = 15, getLightStrength = 1.8, isTorchCone = true, getTorchDot = 0.5,
    })
    local torch = obj({ "InventoryItem", "DrainableComboItem" }, {
        getFullType = "Base.HandTorch", getDisplayName = "Hand torch", getCurrentUsesFloat = 0.6, getUseDelta = 0.006, getCurrentUses = 100, getMaxUses = 166,
        canBeActivated = true, getLightDistance = 15, getLightStrength = 1.8, isTorchCone = true, getTorchDot = 0.5,
    })
    local model = card(torch)
    assert(model.vs == nil)
    assert(near(shows(model, "Remaining", "60%").bar.value, 0.6) and shows(model, "Remaining", "60%").delta == nil)
    shows(model, "Light reach", "15 tiles")
    shows(model, "Brightness", "1.8")
    -- acos(0.5) is 60 degrees each side of the aim.
    shows(model, "Beam width", "120 degrees")
    -- One use each ten game minutes: 100 uses last 1000 minutes.
    shows(model, "Light lasts", "16h 40m")
    local lantern = obj({ "InventoryItem", "DrainableComboItem" }, {
        getFullType = "Base.Lantern_HurricaneLit", getDisplayName = "Lantern", canEmitLight = false, canBeActivated = false,
        getCurrentUsesFloat = 0, getUseDelta = 0.007000000216066837, getCurrentUses = 0, getMaxUses = 142,
        getLightDistance = 15, getLightStrength = 1.5, isTorchCone = false,
    })
    model = card(lantern, true)
    assert(model.vs == nil)
    local charge = shows(model, "Remaining", "0%")
    assert(charge.delta == nil and charge.bar.value == 0 and charge.bar.other == nil)
    for _, label in ipairs({ "Light reach", "Brightness", "Beam width", "Light lasts", "Lasts while in use" }) do
        assert(not row(model, label), "A light that cannot shine has no " .. label)
    end
    -- Lit, a lantern with no cone shines all round.
    lantern.canEmitLight = function() return true end
    shows(card(lantern, true), "Beam width", "All directions")
end)

test("a light's hours follow the game's drains: by ten minutes in a hand, by the game clock's ticks always, by neither when neither is set", function()
    local function light(fields)
        fields.canEmitLight, fields.getLightDistance, fields.getMaxUses = true, 5, 333
        fields.getCurrentUses, fields.getCurrentUsesFloat, fields.getUseDelta = 333, 0.999, 0.003
        return obj({ "InventoryItem", "DrainableComboItem" }, fields)
    end
    -- DrainableComboItem.update: UseWhileEquipped spends a use each ten game minutes in a hand: 333 uses, 3330 minutes, which reads 2d 7h.
    shows(card(light({ isUseWhileEquiped = true, isUseWhileUnequiped = false })), "Light lasts", "2d 7h")
    -- A lit candle (UseWhileUnequipped, ticksPerEquipUse 30) adds the game multiplier to its ticks each update, and the
    -- clock moves a game minute in 2 x 60 of them on a 60 minute day: 120 / 30 = 4 uses a minute, 333 / 4 = 83.25 minutes.
    local candle = light({ isUseWhileEquiped = true, isUseWhileUnequiped = true, getTicksPerEquipUse = 30 })
    shows(card(candle), "Light lasts", "1h 23m")
    -- In a hand the ten minute drain is added: 333 / 4.1 = 81.2 minutes.
    f.primary = candle
    shows(card(candle), "Light lasts", "1h 21m")
    f.primary = nil
    -- The game clock runs on GameTime, not the sandbox setting (which stays 60): on a 120 minute day a game
    -- minute holds 240 ticks, 8 uses a minute, 333 / 8 = 41.6 minutes.
    f.day = 120
    shows(card(candle), "Light lasts", "41 min")
    f.day = 60
    -- With neither flag the game spends nothing, so there is no time to give.
    assert(not row(card(light({ isUseWhileEquiped = false, isUseWhileUnequiped = false }), true), "Light lasts"))
end)

test("a cooked bait attracts nothing to a trap, as ISTrapMenu does not offer it", function()
    TrapAnimals = { { type = "bird", baits = { ["Base.Worm"] = 25 } } }
    local function worm(fields)
        fields.getFullType = "Base.Worm"
        return obj({ "Food" }, fields)
    end
    shows(card(worm({ isCooked = false })), "Attracts", "Bird")
    assert(not row(card(worm({ isCooked = true, getHungerChange = -0.2 })), "Attracts"))
    assert(not row(card(worm({ isCooked = false, haveExtraItems = true, getHungerChange = -0.2 })), "Attracts"))
    assert(not row(card(worm({ isCooked = false, getCustomMenuOption = "Drink", getHungerChange = -0.2 })), "Attracts"))
end)

test("raw drainable charge differs from the use count and follows the tag that hides it", function()
    local battery = obj({ "DrainableComboItem" }, {
        getCurrentUsesFloat = 0.9599999785423279, getCurrentUses = 3, getMaxUses = 3, getUseDelta = 0.3199999928474426,
        canBeActivated = true, getLightDistance = 0,
    })
    local model = card(battery)
    -- DrainableComboItem.update spends one use each ten minutes. 0.96 / 0.32 = 3.
    assert(near(shows(model, "Remaining", "96%").bar.value, 0.96))
    assert(near(shows(model, "Remaining", "96%").bar.value, 0.96) and not row(model, "Uses left"), "One row for the one fraction")
    -- Nothing that is not a light says how long it lasts: DrainableComboItem.update drains an activated
    -- one only while a drain flag is set, and the card does not guess at flags.
    assert(not row(model, "Lasts while in use") and not row(model, "Light lasts"))
    -- InventoryItem.DoTooltip draws no charge on a HIDE_REMAINING item, and the card leaves out what would give it away.
    function battery:hasTag(tag) return tag == ItemTag.HIDE_REMAINING end
    assert(card(battery) == nil)
    battery.hasTag = nil
    -- The card's own share format keeps two places under 10%.
    battery.getCurrentUsesFloat = function() return 0.0625 end
    shows(card(battery), "Remaining", "6.25%")
end)

test("tape, pills and a second light are not set against a held flashlight", function()
    local function drainable(kind, name, count, delta, max, reach)
        return obj({ "InventoryItem", "DrainableComboItem" }, {
            getFullType = "Base." .. kind, getDisplayName = name, getCurrentUses = count, getMaxUses = max,
            getCurrentUsesFloat = count * delta, getUseDelta = delta, getLightDistance = reach,
            canBeActivated = reach > 0, canEmitLight = reach > 0 and count > 0,
        })
    end
    f.primary = drainable("HandTorch", "Flashlight", 100, 0.006000000052154064, 166, 15)
    -- Tape at 3 x 0.25 = 75% and painkillers at 8 x 0.1 = 80%.
    for _, case in ipairs({ { drainable("DuctTape", "Duct Tape", 3, 0.25, 4, 0), "75%" },
        { drainable("Pills", "Painkillers", 8, 0.10000000149011612, 9, 0), "80%" } }) do
        local model = card(case[1])
        assert(not model.vs)
        local charge = shows(model, "Remaining", case[2])
        assert(charge.delta == nil and charge.bar.other == nil)
    end
    local heavy = card(drainable("Torch", "Heavy-duty Flashlight", 50, 0.007000000216066837, 142, 25))
    assert(heavy.vs == nil and shows(heavy, "Remaining", "35%").delta == nil)
end)

test("a battery radio shows its battery and its one minute clock, and is not set against a held radio", function()
    local function radio(name, battery, power)
        return obj({ "Radio" }, { getDisplayName = name,
            getDeviceData = obj({}, { getIsBatteryPowered = battery, getPower = power, getUseDelta = 0.005 }) })
    end
    f.primary, f.secondary = radio("Walkie-talkie", true, 0.3), radio("Television", false, 0)
    local model = card(radio("Radio", true, 0.45))
    assert(model.vs == nil)
    -- DeviceData.update spends 0.005 per game minute. 0.45 / 0.005 = 90 minutes.
    local battery = shows(model, "Battery", "45%")
    assert(battery.delta == nil and battery.bar.other == nil)
    shows(model, "Battery lasts", "1h 30m")
end)

test("a rod shows its tension, breakage and fitted tackle", function()
    f.levels.Fishing = 2
    function f.chr:getModData() return { Fishing_IsFirstFishing = true } end
    Fishing = { rods = { ["Base.FishingRod"] = 1.25 }, breakRodReplacement = { ["Base.FishingRod"] = "Base.BrokenRod" },
        line = { ["Base.FishingLine"] = 0.04, ["Base.Tackle"] = 0.125 }, hook = { ["Base.Tackle"] = 1.2 } }
    local data = { fishing_LineType = "Base.Tackle", fishing_LineCondition = 0.625, fishing_HookType = "Base.Unrecognized" }
    local rod = obj({ "HandWeapon" }, { getFullType = "Base.FishingRod", getModData = data })
    local model = card(rod)
    shows(model, "Rod tension", "x1.25")
    -- FishingRod:updateLine: (120 + 2 x 10) x 1.25 = 175 ticks.
    shows(model, "Holds high tension", "175 ticks")
    shows(model, "Breaks into", "BrokenRod")
    -- FishingRod:damageLine takes 0.125 off a condition of 0.625 each wear, and the line goes at 0: 5 wear events.
    shows(model, "Fitted line wears out after", "about 5 wear events")
    data.fishing_LineCondition = 0.125
    shows(card(rod), "Fitted line wears out after", "about 1 wear event")
    data.fishing_LineCondition = nil
    -- No condition saved yet means a new line: 1 / 0.125 = 8.
    shows(card(rod), "Fitted line wears out after", "about 8 wear events")
    data.fishing_LineCondition = 0.625
    assert(near(row(model, "Line condition").bar.value, 0.625))
    shows(model, "Hook", "Unrecognized")
    shows(model, "Fitted hook bite multiplier", "x0")
    data.fishing_HookType, data.fishing_LineType, data.fishing_LineCondition = nil, nil, nil
    model = card(rod)
    shows(model, "Hook", "None")
    shows(model, "Holds high tension", "175 ticks")
    -- FishingRod:getLineTypeCoeff falls back to Base.FishingLine: a new one at 0.04 a wear is 25 wear events.
    shows(model, "Fitted line wears out after", "about 25 wear events")
    assert(not row(model, "Fitted hook bite multiplier"))
    assert(data.fishing_HookType == nil and data.fishing_LineType == nil)
    shows(card(obj({}, { getFullType = "Base.Tackle" })), "On a rod", "line, wears out after about 8 wear events")
end)

test("a bait says how much of the catch it is used up on and what it attracts in a trap", function()
    f.levels.Fishing = 3
    local bait = "Base.Worm"
    Fishing = { lure = { All = { [bait] = true } }, fishes = {
        { itemType = "Base.Bass", maxWeight = 2.2, isRiver = true, isPredator = true, lure = { [bait] = 3 } } } }
    TrapAnimals = { { type = "bird", baits = { [bait] = 25 } }, { type = "rabbit", baits = {} } }
    local food = obj({ "Food" }, { getFullType = bait, isCooked = false })
    local model = card(food)
    shows(model, "As bait", "used up on 80% of catches")
    shows(model, "Attracts", "Bird")
    -- The game's habitat, skill and reel limits decide which fish take it, so the card names none.
    assert(not row(model, "Bait for"))
    function food:isCooked() return true end
    model = card(food)
    shows(model, "As bait", "Cooked, no longer fishing bait")
end)

test("seed stage and harvest are distinct, with the stock season gate", function()
    f.levels.Farming = 6
    f.options.FarmingSpeedNew, f.options.PlantGrowingSeasons = 2, true
    function calcNextTimeFactor() return 0.5 end
    f.words.Farming_Month_4, f.words.Farming_Month_5, f.words.Farming_Month_8 = "April", "May", "August"
    farming_vegetableconf = { props = { Crop = { seedName = "Base.CropSeed", timeToGrow = 48, harvestLevel = 4,
        waterLvl = 35, sowMonth = { 4, 5, 8 }, bestMonth = { 5 }, riskMonth = { 8 } } } }
    local seed = obj({}, { getFullType = "Base.CropSeed" })
    local model = card(seed)
    -- 48 hours / 2 = one day per stage, four stages = four days to harvest.
    shows(model, "Growth stage", "1 day")
    shows(model, "Grows in", "4 days")
    shows(model, "Sow in", "April, May, August")
    -- The best and risky months come from the sow action (ISFarmingMenu.plantInfo), not an item tooltip.
    assert(not row(model, "Best months") and not row(model, "Risky months"))
    -- Without the sandbox's growing seasons there are no months to give.
    f.options.PlantGrowingSeasons = false
    model = card(seed)
    shows(model, "Growth stage", "1 day")
    assert(not row(model, "Sow in"))
    -- Below Farming 6 and without the season recipe the game shows nothing of the plant.
    f.levels.Farming = 0
    assert(card(seed) == nil)
end)

test("what burns says the minutes the game's camping rule gives and nothing for what it will not burn", function()
    -- ISCampingMenu.getFuelDurationForItemInHours: the smaller of the table value and weight x ratio, a quarter
    -- of an hour a unit of weight for literature; getFuelDurationForItem is that in minutes.
    local function minutes(item, table)
        local value = table or math.huge
        return math.min(value, item:getActualWeight() * 0.25) * 60
    end
    ISCampingMenu = { isValidFuel = function(item) return not item:isFavorite() end, getFuelDurationForItem = function(item)
        return minutes(item, item.listed)
    end }
    local paper = obj({ "Literature" }, { getActualWeight = 0.10000000149011612, isFavorite = false, getTooltip = "Graph" })
    paper.listed = 5 / 60
    -- Graph paper's table value is 5 minutes, but 0.1 of weight at the literature ratio is 1.5 minutes.
    shows(card(paper), "Burns for", "1 min")
    local book = obj({ "Literature" }, { getActualWeight = 1, isFavorite = true, getTooltip = "Book" })
    assert(not row(card(book), "Burns for"), "A favourite is not burnt")
    book.isFavorite = function() return false end
    shows(card(book), "Burns for", "15 min")
    assert(not row(card(book), "Fuel potential"))
end)

test("both clock classes use ten-minute display buckets and only show a set alarm", function()
    for _, class in ipairs({ "AlarmClock", "AlarmClockClothing" }) do
        local clock = obj({ class }, { isAlarmSet = true, getHour = 7, getMinute = 0 })
        local model = card(clock)
        shows(model, "Current time", "6:20")
        shows(model, "Alarm time", "7:00")
        function clock:isAlarmSet() return false end
        assert(not row(card(clock), "Alarm time"))
    end
end)

test("animal text uses Husbandry and cheat gates, and compass heading uses the carrying player", function()
    f.words.IGUI_AnimalType_hen, f.words.Tooltip_compass_8 = "Hen", "Compass heading: Northwest."
    f.stockPlayer = obj({ "IsoPlayer" }, { getPerkLevel = function(_, perk) assert(perk == Perks.Husbandry); return 3 end })
    local owner = obj({ "IsoPlayer" }, { getDir = "NW" })
    local holder = obj({ "IsoPlayer" }, {})
    local container = obj({}, { getParent = owner })
    local animal = obj({}, { getAnimalType = "hen", isFemale = true, isHeld = true, getStress = 23.6,
        getAcceptanceLevel = function(_, player) assert(player == holder); return 36.1 end,
        getAgeText = function(_, cheat, level) assert(level == 3); return cheat and "200 days" or "Adult" end,
        getHealthText = function(_, cheat, level) assert(level == 3); return cheat and "91%" or "Healthy" end,
        getAppearanceText = function(_, cheat) return cheat and "Thin (2)" or "Thin" end })
    local item = obj({ "AnimalInventoryItem" }, { getAnimal = animal, getOutermostContainer = container })
    local model = card(item)
    shows(model, "Type", "Hen")
    shows(model, "Sex", "Female")
    shows(model, "Age", "Adult")
    shows(model, "Health", "Healthy")
    shows(model, "Appearance", "Thin")
    assert(not row(model, "Stress") and not row(model, "Acceptance"))
    AnimalContextMenu = { cheat = true }
    shows(card(item), "Age", "Adult")
    f.debug, f.core.animalCheat, animal.heldBy = true, true, holder
    function getNumClassFields(object) assert(object == animal or object == f.core); return 1 end
    function getClassField(object) return obj({}, { getName = object == animal and "heldBy" or "animalCheat" }) end
    function getClassFieldVal(object, field) return object[field:getName()] end
    model = card(item)
    shows(model, "Age", "200 days")
    shows(model, "Health", "91%")
    shows(model, "Appearance", "Thin (2)")
    shows(model, "Stress", "24")
    shows(model, "Acceptance", "36")
    animal.heldBy = nil
    assert(not row(card(item), "Acceptance"))
    f.core.animalCheat = false
    model = card(item)
    shows(model, "Age", "Adult")
    assert(not row(model, "Stress") and not row(model, "Acceptance"))
    local compass = obj({}, { isInPlayerInventory = true, getOutermostContainer = container,
        hasTag = function(_, tag) return tag == ItemTag.COMPASS end })
    shows(card(compass), "Compass", "Compass heading: Northwest.")
    function compass:isInPlayerInventory() return false end
    assert(not row(card(compass), "Compass"))
end)

test("general metadata uses player flags, translations and the stock capacity and wetness calculations", function()
    f.words.IGUI_ItemCat_VehicleMaintenance = "Vehicle maintenance"
    f.words.IGUI_SearchMode_Categories_Crops, f.words.Tooltip_Custom = "Crops", "Keeps tools dry"
    local forage = { iterator = function()
        local read = false
        return { hasNext = function() return not read end, next = function() read = true; return "Crops" end }
    end }
    local script = obj({}, { getForageFocusCategories = forage,
        getResearchableRecipes = function(_, player) assert(player == f.chr); return list({ "one", "two" }) end,
        isFavouriteRecipeInput = function(_, player) return player == f.chr end })
    local item = obj({}, {
        getScriptItem = script, getDisplayCategory = "VehicleMaintenance", getCategory = "Item",
        getTooltip = "Tooltip_Custom", getRemoteControlID = 421, getFatigueChange = -0.125,
        isEquippedNoSprint = true, isWet = true, getWetCooldown = 2400, isNoRecipes = true, isUnwanted = true,
        getConditionMax = 100, getCondition = 25, getMaxCapacity = 80, getItemCapacity = 8, isConditionAffectsCapacity = true,
        hasSharpness = true, getSharpness = 0.3, hasHeadCondition = true,
        getHaveBeenRepaired = 2, hasTimesHeadRepaired = true, getTimesHeadRepaired = 3,
        isVanilla = false, getModName = "Modded parts",
    })
    local model = card(item)
    shows(model, "Category", "Vehicle maintenance")
    shows(model, "Details", "Keeps tools dry")
    shows(model, "Search focus", "Crops")
    shows(model, "Remote controller ID", "421")
    assert(shows(model, "Tiredness", "-13%").valueTone == "good") -- 12.5 is a tie, written up from 10%
    assert(near(shows(model, "Wetness", "24%").bar.value, 0.24))
    assert(shows(model, "Cannot sprint while equipped", "Yes").valueTone == "bad")
    shows(model, "Researchable", "2 recipes")
    shows(model, "Favorite recipe input", "Yes")
    shows(model, "Excluded from recipes", "Yes")
    shows(model, "Unwanted", "Yes")
    shows(model, "Handle condition", "25/100")
    shows(model, "Sharpness", "30%")
    shows(model, "Handle repairs", "2")
    shows(model, "Head repairs", "3")
    -- VehiclePart.getNumberByCondition: 80 x (25 + 20 x 75 / 100) / 100 = 32.
    shows(model, "Capacity", "8/32")
    assert(not row(model, "Mod"))
    f.showMod = true
    shows(card(item), "Mod", "Modded parts")
    function item:isVanilla() return true end
    function item:getRemoteControlID() return -1 end
    model = card(item)
    assert(not row(model, "Mod") and not row(model, "Remote controller ID"))
end)

test("native component rows follow the attribute visibility and normalized bar values", function()
    local attributes = {
        obj({}, { getNameUI = "Adhesion", stringValue = "40", isDisplayAsBar = true, getDisplayAsBarUnit = 0.4 }),
        obj({}, { getNameUI = "Hidden data", stringValue = "12", isHiddenUI = true }),
        obj({}, { getNameUI = "Grade", stringValue = "Fine" }),
        obj({}, { getNameUI = "Grip", stringValue = "6", isDisplayAsBar = true, getDisplayAsBarUnit = 0.0624 }),
    }
    local component = { material = "Wood", currentHitPoints = 12.5 }
    function getNumClassFields(object) assert(object == component); return 2 end
    function getClassField(object, index)
        assert(object == component)
        return obj({}, { getName = index == 0 and "material" or "currentHitPoints" })
    end
    function getClassFieldVal(object, field) return object[field:getName()] end
    local item = obj({}, { getAttributes = { size = function() return 4 end, getAttribute = function(_, index) return attributes[index + 1] end },
        getDurabilityComponent = component })
    local model = card(item)
    -- A fill of 0.0624 is 6.24%: under 10% the card writes two places, as it does for every percentage.
    shows(model, "Attributes", "Adhesion 40%, Grade Fine, Grip 6.24%")
    assert(not row(model, "Material") and not row(model, "Hit points"))
    f.debug = true
    model = card(item)
    shows(model, "Attributes", "Adhesion 40, Adhesion 40%, Grade Fine, Grip 6, Grip 6.24%, Hidden data 12")
    shows(model, "Material", "Wood")
    shows(model, "Hit points", "12.5")
end)

test("stock title and weight account for equipped, fake equipped, attached and animal items", function()
    local item = obj({ "InventoryItem", "DrainableComboItem" }, {
        getFullType = "Base.Inhaler", getDisplayName = "Inhaler", getCurrentUses = 0, getMaxUses = 25, getCurrentUsesFloat = 0,
        getName = function(_, player) assert(player == f.chr); return "Inhaler (Empty)" end,
        getUnequippedWeight = 0.5, getEquippedWeight = 0.15, getHotbarEquippedWeight = 0.35, getAttachedSlot = 0,
    })
    local model = card(item)
    assert(model.title == "Inhaler (Empty)")
    shows(model, "Weight", "0.35 (0.5 unattached)")
    function item:isFakeEquipped() return true end
    shows(card(item), "Weight", "0.15 (0.5 unequipped)")
    local other = obj({ "InventoryItem", "DrainableComboItem" }, {
        getFullType = "Base.Inhaler", getUnequippedWeight = 0.3, getEquippedWeight = 0.09, isEquipped = true,
    })
    model = Stats.card(item, f.chr, { against = other })
    assert(shows(model, "Weight", "0.15 (0.5 unequipped)").delta == "+0.2")
    function item:isFakeEquipped() return false end
    function item:isEquipped() return true end
    shows(card(item), "Weight", "0.15 (0.5 unequipped)")
    function item:isEquipped() return false end
    function item:getAttachedSlot() return -1 end
    shows(card(item), "Weight", "0.5 (0.15 equipped)")
    local rabbit = obj({ "InventoryItem", "AnimalInventoryItem" }, {
        getAnimal = obj({}, { getAnimalType = "rabbit" }), getWeight = 3.2,
        getUnequippedWeight = 1, getHotbarEquippedWeight = 0.7, getAttachedSlot = 0,
    })
    shows(card(rabbit), "Weight", "3.2")
    local light = obj({ "InventoryItem" }, { getItemCapacity = 1, getMaxCapacity = 1, getUnequippedWeight = 0.001 })
    shows(card(light), "Weight", "0.01")
    local ordinary = obj({ "InventoryItem" }, {
        getFullType = "Base.Screws", getTooltip = "Held item", getUnequippedWeight = 0.05,
        isEquipped = true, getEquippedWeight = 0.015000000596046448,
    })
    shows(card(ordinary), "Weight", "0.05")
    function ordinary:getAttachedSlot() return 0 end
    function ordinary:getHotbarEquippedWeight() return 0.035 end
    shows(card(ordinary), "Weight", "0.04 (0.05 unattached)")
end)

test("the card model reads the native stack weight", function()
    local light = obj({ "InventoryItem", "DrainableComboItem" }, { getCurrentUses = 3, getMaxUses = 4, getCurrentUsesFloat = 0.75 })
    local hover = { stackWeight = 0.004 }
    shows(Stats.card(light, f.chr, hover), "Stack encumbrance", "0.01")
    hover.stackWeight = 20.125
    -- The stock layout rounds to hundredths, even above ten units.
    shows(Stats.card(light, f.chr, hover), "Stack encumbrance", "20.13")
    assert(not row(Stats.card(light, f.chr, {}), "Stack encumbrance"))
end)

test("generic modifier and extra-item rows apply outside the clothing and food classes", function()
    local item = obj({ "InventoryItem" }, { getVisionModifier = 0.75, getHearingModifier = 0.800000011920929,
        getDiscomfortModifier = -0.125, getExtraItems = list({ "Base.Screwdriver", "Base.Screws", "Base.Screws" }) })
    local model = card(item)
    assert(shows(model, "Vision impairment", "25%").valueTone == "bad")
    shows(model, "Hearing impairment", "20%")
    assert(shows(model, "Discomfort", "-13%").valueTone == "good")
    shows(model, "Ingredients", "Screwdriver, Screws x2")
end)

test("general diagnostics respect report mode, debug options, admin and mod provenance", function()
    f.words.Sandbox_MechanicsLootNew = "Mechanics"
    local clothing = { mame = "ClothingDefinition" }
    function getNumClassFields(object) assert(object == clothing); return 1 end
    function getClassField() return obj({}, { getName = "mame" }) end
    function getClassFieldVal(object, field) return object[field:getName()] end
    function getModInfoByID(id)
        assert(id == "\\Prior")
        return obj({}, { getName = "Previous Mod" })
    end
    local item = obj({ "InventoryItem", "Key" }, {
        getFullType = "Base.Key1", getType = "Key1", getTooltip = "Door key", getLootType = "Mechanics",
        getActualWeight = 0.1, getWeight = 0.2, getEquippedWeight = 0.3, getUnequippedWeight = 0.4, getContentsWeight = 0.5,
        getKeyId = 616, getID = 9001, getRegistry_id = 243, getClothingItem = clothing, isVanilla = false,
        getModName = "Current Mod", getModID = "\\Current", getScriptItem = obj({}, {
            getLoadedScriptBodies = list({ "pz-vanilla", "item Key1 {}", "\\Prior", "item Key1 {}", "\\Prior", "item Key1 {}",
                "\\Current", "item Key1 {}" }),
        }),
    })
    local model = card(item)
    assert(not row(model, "Loot category") and not row(model, "Key ID") and not row(model, "Item report"))
    f.admin, f.report, f.showMod = true, true, true
    model = card(item)
    shows(model, "Loot category", "Mechanics")
    shows(model, "Item report", "Base.Key1")
    shows(model, "Mod", "Current Mod")
    shows(model, "Overridden definitions", "Project Zomboid, Previous Mod")
    assert(not row(model, "Key ID") and not row(model, "getActualWeight()"))
    f.admin, f.debug = false, true
    assert(not row(card(item), "Loot category") and not row(card(item), "Key ID"))
    f.tooltipInfo = true
    model = card(item)
    for label, expected in pairs({ ["Key ID"] = "616", ["Item ID"] = "9001", ["Dictionary ID"] = "243",
        ["Clothing item"] = "ClothingDefinition", ["Loot category"] = "Mechanics", ["getActualWeight()"] = "0.1",
        ["getWeight()"] = "0.2", ["getEquippedWeight()"] = "0.3", ["getUnequippedWeight()"] = "0.4", ["getContentsWeight()"] = "0.5" }) do
        shows(model, label, expected)
    end
    local ordinary = obj({ "InventoryItem" }, { getType = "Hammer", getTooltip = "Tool", getKeyId = -1 })
    assert(not row(card(ordinary), "Key ID"))
    local knob = obj({ "InventoryItem" }, { getType = "Doorknob", getTooltip = "Fitting", getKeyId = 617 })
    shows(card(knob), "Key ID", "617")
    assert(card(obj({ "InventoryItem" }, { getID = 42, getLootType = "Mechanics" })) == nil)
end)

test("food, rod and generic item cards print fatigue and repairs once", function()
    Fishing = { rods = { ["Base.FishingRod"] = 1 } }
    local cases = {
        { obj({ "InventoryItem", "Food" }, { getFatigueChange = -0.125 }), { Tiredness = "-12" } },
        { obj({ "InventoryItem", "HandWeapon" }, { getFullType = "Base.FishingRod", getHaveBeenRepaired = 2,
            hasTimesHeadRepaired = true, getTimesHeadRepaired = 3 }), { ["Handle repaired"] = "2 times", ["Head repaired"] = "3 times" } },
        { obj({ "InventoryItem" }, { getTooltip = "Tool", getFatigueChange = -0.125, getHaveBeenRepaired = 2 }),
            { Tiredness = "-13%", Repaired = "2" } },
    }
    for _, case in ipairs(cases) do
        local model = card(case[1], true)
        local seen = {}
        for _, group in ipairs(model.groups) do
            for _, entry in ipairs(group.rows) do
                assert(not seen[entry.label], "Repeated row: " .. entry.label)
                seen[entry.label] = true
            end
        end
        for label, expected in pairs(case[2]) do shows(model, label, expected) end
    end
    local rod = card(cases[2][1], true)
    assert(not row(rod, "Handle repairs") and not row(rod, "Head repairs"))
end)

print(passed .. " misc item card cases passed")
