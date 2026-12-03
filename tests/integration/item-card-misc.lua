-- The real card model, with stock and optional mod APIs doubled at the boundary.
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

function getTextOrNull(key) return f and f.words[key] or nil end
function getText(key) return f.words[key] or key end
function getItemNameFromFullType(key) return (key:gsub("^Base%.", "")) end
function getCore()
    return obj({}, { getOptionShowItemModInfo = f.showMod, getScreenWidth = 1200, getScreenHeight = 800 })
end
function getSpecificPlayer(index) if index == 0 then return f.chr end end
function getTimestampMs() return 1000 end
function isKeyDown(key) return key == Keyboard.KEY_LSHIFT and f.shift == true end
Keyboard = { KEY_LSHIFT = 42, KEY_RSHIFT = 54 }
function getGameTime() return obj({}, { getHour = 6, getMinutes = 29 }) end
function getSandboxOptions()
    return { getOptionByName = function(_, key)
        if f.options[key] ~= nil then return { getValue = function() return f.options[key] end } end
    end }
end
function getActivatedMods()
    return { contains = function(_, mod) return f.active[mod] == true end }
end
function getDebugOptions()
    return { getBoolean = function(_, option) return option == "Tooltip.Attributes" and f.debug end }
end
function getDebug() return f.debug == true end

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
    f = { words = {}, options = {}, levels = {}, active = {} }
    f.chr = obj({ "IsoPlayer" }, {
        getPerkLevel = function(_, perk) return f.levels[perk] or 0 end,
        getPrimaryHandItem = function() return f.primary end,
        getSecondaryHandItem = function() return f.secondary end,
        isAnimalCheat = function() return f.cheat == true end,
    })
    Fishing, AllInfo, AutoMindful, TrapAnimals, ISCampingMenu, farming_vegetableconf, LootSense = nil, nil, nil, nil, nil, nil, nil
    AnimalContextMenu = nil
    Card.forget()
    run()
    passed = passed + 1
    print("PASS " .. name)
end

test("an empty lantern draws its optics, charge and comparison beside the tooltip", function()
    f.secondary = obj({ "DrainableComboItem" }, {
        getDisplayName = "Hand torch", getCurrentUsesFloat = 0.6, getUseDelta = 0.006, getCurrentUses = 100, getMaxUses = 166,
        canBeActivated = true, getLightDistance = 15, getLightStrength = 1.8, isTorchCone = true, getTorchDot = 0.5,
    })
    local empty = obj({ "InventoryItem", "DrainableComboItem" }, {
        getDisplayName = "Lantern", canEmitLight = false, canBeActivated = true,
        getCurrentUsesFloat = 0, getUseDelta = 0.006, getCurrentUses = 0, getMaxUses = 166,
        getLightDistance = 15, getLightStrength = 1.1, isTorchCone = false,
    })
    local model = card(empty)
    assert(model.vs == "vs Hand torch" and not row(model, "Light reach"))
    local charge = shows(model, "Remaining", "0%")
    assert(charge.delta == "-60%" and charge.bar.value == 0 and near(charge.bar.other, 0.6))
    shows(model, "Light lasts", "0 min")
    shows(model, "Brightness", "1.1")
    assert(shows(model, "Beam width", "All directions").delta == nil)
    shows(card(empty, true), "Light reach", "15 tiles")
    local drawn = {}
    local tip = obj({}, {
        isVisible = true, getAbsoluteX = 100, getAbsoluteY = 100,
        drawRect = function() end, drawRectBorder = function() end,
        drawText = function(_, value) drawn[value] = true end,
        drawTextRight = function(_, value) drawn[value] = true end,
    })
    tip.item, tip.width, tip.height = empty, 200, 100
    tip.backgroundColor = { r = 0, g = 0, b = 0, a = 0.8 }
    tip.borderColor = { r = 0, g = 0, b = 0, a = 1 }
    Card.show(tip, 0)
    assert(drawn["vs Hand torch"] and drawn["All directions"] and drawn["-60%"])
    assert(drawn["0 min"] and not drawn["Light reach"])
    f.shift = true
    Card.show(tip, 0)
    assert(drawn["Light reach"] and drawn["15 tiles"])
end)

test("raw drainable charge differs from a full count and the hide tag suppresses both", function()
    local battery = obj({ "DrainableComboItem" }, {
        getCurrentUsesFloat = 0.96, getCurrentUses = 3, getMaxUses = 3, getUseDelta = 0.32,
        canBeActivated = true, getLightDistance = 0,
    })
    local model = card(battery)
    -- DrainableComboItem.update spends one use each ten minutes. 0.96 / 0.32 = 3.
    assert(near(shows(model, "Remaining", "96%").bar.value, 0.96))
    shows(model, "Uses left", "3/3")
    shows(model, "Lasts while in use", "30 min")
    function battery:hasTag(tag) return tag == ItemTag.HIDE_REMAINING end
    model = card(battery)
    assert(not row(model, "Remaining") and not row(model, "Uses left"))
    shows(model, "Lasts while in use", "30 min")
end)

test("a battery radio skips a held mains set and uses the one minute clock", function()
    local function radio(name, battery, power)
        return obj({ "Radio" }, { getDisplayName = name,
            getDeviceData = obj({}, { getIsBatteryPowered = battery, getPower = power, getUseDelta = 0.005 }) })
    end
    f.primary, f.secondary = radio("Television", false, 0), radio("Walkie-talkie", true, 0.3)
    local model = card(radio("Radio", true, 0.45))
    assert(model.vs == "vs Walkie-talkie")
    -- DeviceData.update spends 0.005 per game minute. 0.45 / 0.005 = 90 minutes.
    assert(shows(model, "Battery", "45%").delta == "+15%")
    assert(shows(model, "Battery lasts", "1h 30m").delta == "+30 min")
end)

test("a rod carries both tension numbers and reads fitted and loose tackle", function()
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
    shows(model, "Fitted line wear per tug", "12.5%")
    assert(near(row(model, "Line condition").bar.value, 0.625))
    shows(model, "Hook", "Unrecognized (bites x0)")
    data.fishing_HookType, data.fishing_LineType = nil, nil
    model = card(rod)
    shows(model, "Hook", "None (bites x0)")
    shows(model, "Fitted line wear per tug", "4%")
    assert(data.fishing_HookType == nil and data.fishing_LineType == nil)
    local loose = card(obj({}, { getFullType = "Base.Tackle" }))
    shows(loose, "Line wear per tug", "12.5%")
    shows(loose, "Hook bite chance", "x1.2")
    shows(loose, "On a rod", "line, frays after about 8 tugs")
end)

test("bait catch shares use habitat, skill and reeling, while trap compatibility stays independent", function()
    f.levels.Fishing = 3
    local bait = "Base.Worm"
    local worm = { chanceModifier = 1, amountOfFoodHunger = -1 }
    Fishing = { lure = { All = { [bait] = worm }, Worms = { [bait] = worm } } }
    local mode = "label"
    package.loaded["AutoMindful/Options"] = { foodHover = function() return mode end }
    AutoMindful = { FoodHover = {
        isBait = function(item) return Fishing.lure.Worms[item:getFullType()] ~= nil end,
        catches = function(item, level, water)
            assert(item:getFullType() == bait and level == 3)
            if water == "river" then
                return { { name = "Bass", share = 0.75, predator = true }, { name = "Catfish", share = 0.25 } }
            end
            assert(water == "lake")
            return { { name = "Panfish", share = 1 } }
        end,
    } }
    TrapAnimals = { { type = "bird", baits = { [bait] = 25 } }, { type = "rabbit", baits = {} } }
    local food = obj({ "Food" }, { getFullType = bait, isCooked = false })
    local model = card(food)
    assert(not row(model, "Bait for river fish") and not row(model, "Attracts"))
    shows(model, "As bait", "used up on 80% of catches")
    f.active["\\SecondNature"], f.active["\\AllInfo"] = true, true
    AllInfo = { enabled = function(option) return option == "TrapAttracts" end }
    model = card(food)
    -- With the skill gate's maximum 2.2 kg, river weights are 3:1, lake has one fish.
    shows(model, "Bait for river fish", "While reeling at Fishing 3, Bass 75% (reel only), Catfish 25%")
    shows(model, "Bait for lake fish", "While reeling at Fishing 3, Panfish 100%")
    shows(model, "As bait", "used up on 80% of catches")
    shows(model, "Attracts", "Bird")
    mode = "off"
    model = card(food)
    assert(not row(model, "Bait for river fish") and not row(model, "Bait for lake fish"))
    shows(model, "Attracts", "Bird")
    shows(model, "As bait", "used up on 80% of catches")
    mode = "always"
    AllInfo.enabled = function() return false end
    model = card(food)
    assert(row(model, "Bait for river fish") and not row(model, "Attracts"))
    function food:isCooked() return true end
    model = card(food)
    shows(model, "As bait", "Cooked, no longer fishing bait")
    assert(not row(model, "Bait for river fish") and not row(model, "Bait for lake fish"))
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
    shows(model, "Growth stage", "24h")
    shows(model, "Grows in", "4 days")
    shows(model, "Sow in", "April, May, August")
    shows(model, "Best months", "May")
    shows(model, "Risky months", "August")
    f.options.PlantGrowingSeasons, f.levels.Farming = false, 0
    AllInfo = { enabled = function(option) return option == "SeedGrow" or option == "SeedMonths" end }
    f.active.AllInfo = true
    model = card(seed)
    shows(model, "Growth stage", "24h")
    shows(model, "Sow in", "April, May, August")
    assert(not row(model, "Best months") and not row(model, "Grows in"))
    AllInfo.enabled = function(option) return option == "SeedMonths" end
    model = card(seed)
    shows(model, "Sow in", "April, May, August")
    assert(not row(model, "Growth stage"))
    AllInfo.enabled = function() return false end
    assert(card(seed) == nil)
end)

test("a favorite book keeps its burn potential while the action is unavailable", function()
    ISCampingMenu = { isValidFuel = function(item) return not item:isFavorite() end }
    local book = obj({ "Literature" }, { getActualWeight = 1, isFavorite = true, hasTag = function(_, tag) return tag == ItemTag.IS_FIRE_FUEL end })
    -- ISCampingMenu.getFuelDurationForItemInHours uses a quarter-hour per weight for literature.
    local model = card(book)
    shows(model, "Fuel potential", "15 min")
    assert(not row(model, "Burns for"))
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
    f.levels.Husbandry = 3
    local owner = obj({ "IsoPlayer" }, { getDir = "NW" })
    local container = obj({}, { getParent = owner })
    local animal = obj({}, { getAnimalType = "hen", isFemale = true, isHeld = true, getStress = 23.6,
        getAcceptanceLevel = function(_, player) assert(player == owner); return 36.1 end,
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
    model = card(item)
    shows(model, "Age", "200 days")
    shows(model, "Health", "91%")
    shows(model, "Appearance", "Thin (2)")
    shows(model, "Stress", "24")
    shows(model, "Acceptance", "36")
    AnimalContextMenu.cheat, f.cheat = false, true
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
    assert(shows(model, "Fatigue", "-12.5%").valueTone == "good")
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
    shows(model, "Capacity", "8 / 32")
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
    }
    local component = { material = "Wood", currentHitPoints = 12.5 }
    function getNumClassFields(object) assert(object == component); return 2 end
    function getClassField(object, index)
        assert(object == component)
        return obj({}, { getName = index == 0 and "material" or "currentHitPoints" })
    end
    function getClassFieldVal(object, field) return object[field:getName()] end
    local item = obj({}, { getAttributes = { size = function() return 3 end, getAttribute = function(_, index) return attributes[index + 1] end },
        getDurabilityComponent = component })
    local model = card(item)
    shows(model, "Attributes", "Adhesion 40%, Grade Fine")
    assert(not row(model, "Material") and not row(model, "Hit points"))
    f.debug = true
    model = card(item)
    shows(model, "Attributes", "Adhesion 40, Adhesion 40%, Grade Fine, Hidden data 12")
    shows(model, "Material", "Wood")
    shows(model, "Hit points", "12.5")
end)

test("LootSense uses the active provider and its palette and tolerates an API error", function()
    local item = obj({}, { getCategory = "Item" })
    LootSense = { API = { getItemTag = function(theItem) assert(theItem == item); return "Keep" end },
        Constants = { TAGS = { Keep = { prefix = "[K]", color = { r = 0.4, g = 1, b = 0.5 } } } } }
    assert(not row(card(item), "LootSense tag"))
    f.active.LootSenseStorage = true
    local tag = shows(card(item), "LootSense tag", "[K] Keep")
    assert(tag.valueTone.r == 0.4 and tag.valueTone.g == 1 and tag.valueTone.b == 0.5)
    LootSense.API.getItemTag = function() error("Unavailable") end
    assert(not row(card(item), "LootSense tag"))
    LootSense = nil
    assert(not row(card(item), "LootSense tag"))
end)

print(passed .. " misc item card cases passed")
