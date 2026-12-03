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
function getGameTime() return obj({}, { getHour = 6, getMinutes = 29 }) end
function getSandboxOptions()
    return { isUnstableScriptNameSpam = function() return f.report end, getOptionByName = function(_, key)
        if f.options[key] ~= nil then return { getValue = function() return f.options[key] end } end
    end }
end
function getActivatedMods()
    return { contains = function(_, mod) return f.active[mod] == true end }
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
local function allInfo(...)
    f.active["\\AllInfo"] = true
    for _, option in ipairs({ ... }) do f.options[option] = true end
    AllInfo = { enabled = function(option) return f.options[option] == true end }
end
local passed = 0
local function test(name, run)
    f = { words = {}, options = {}, levels = {}, active = {} }
    f.core = obj({}, { getOptionShowItemModInfo = function() return f.showMod end, getScreenWidth = 1200, getScreenHeight = 800 })
    f.chr = obj({ "IsoPlayer" }, {
        getPerkLevel = function(_, perk) return f.levels[perk] or 0 end,
        getPrimaryHandItem = function() return f.primary end,
        getSecondaryHandItem = function() return f.secondary end,
    })
    Fishing, AllInfo, TrapAnimals, ISCampingMenu, farming_vegetableconf, LootSense = nil, nil, nil, nil, nil, nil
    AnimalContextMenu, AutoMindful, NeatInventory, campingFuelType = nil, nil, nil, nil
    getNumClassFields, getClassField, getClassFieldVal = nil, nil, nil
    package.loaded["AutoMindful/Options"] = nil
    Card.forget()
    run()
    passed = passed + 1
    print("PASS " .. name)
end

test("an empty lantern draws its optics, charge and comparison beside the tooltip", function()
    allInfo("PowerLeft", "PowerLife", "LightDistance", "LightStrength", "LightBeam", "ShowDeltas")
    f.primary = obj({ "DrainableComboItem" }, {
        getFullType = "Base.HandTorch", getDisplayName = "Hand torch", getCurrentUsesFloat = 0.6, getUseDelta = 0.006, getCurrentUses = 100, getMaxUses = 166,
        canBeActivated = true, getLightDistance = 15, getLightStrength = 1.8, isTorchCone = true, getTorchDot = 0.5,
    })
    local empty = obj({ "InventoryItem", "DrainableComboItem" }, {
        getFullType = "Base.Lantern_HurricaneLit", getDisplayName = "Lantern", canEmitLight = false, canBeActivated = false,
        getCurrentUsesFloat = 0, getUseDelta = 0.007000000216066837, getCurrentUses = 0, getMaxUses = 142,
        getLightDistance = 15, getLightStrength = 1.5, isTorchCone = false,
    })
    local model = card(empty)
    assert(model.vs == "vs Hand torch" and not row(model, "Light reach"))
    local charge = shows(model, "Remaining", "0%")
    assert(charge.delta == "-60%" and charge.bar.value == 0 and near(charge.bar.other, 0.6))
    assert(not row(model, "Light lasts"))
    shows(model, "Brightness", "1.5")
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
    assert(not drawn["Light lasts"] and not drawn["Light reach"])
    f.shift = true
    Card.show(tip, 0)
    assert(drawn["Light reach"] and drawn["15 tiles"])
    for option, label in pairs({ LightDistance = "Light reach", LightStrength = "Brightness", LightBeam = "Beam width" }) do
        f.options[option] = false
        assert(not row(card(empty, true), label), option)
        f.options[option] = true
    end
    -- Stock still draws the raw charge as a bar when AllInfo's PowerLeft is off, but without AllInfo's comparison.
    f.options.PowerLeft = false
    local stock = shows(card(empty, true), "Remaining", "0%")
    assert(stock.delta == nil and stock.bar.value == 0 and stock.bar.other == nil)
end)

test("raw drainable charge differs from the use count and follows the AllInfo options", function()
    allInfo("PowerLeft", "PowerLife")
    local battery = obj({ "DrainableComboItem" }, {
        getCurrentUsesFloat = 0.9599999785423279, getCurrentUses = 3, getMaxUses = 3, getUseDelta = 0.3199999928474426,
        canBeActivated = true, getLightDistance = 0,
    })
    local model = card(battery)
    -- DrainableComboItem.update spends one use each ten minutes. 0.96 / 0.32 = 3.
    assert(near(shows(model, "Remaining", "96%").bar.value, 0.96))
    shows(model, "Uses left", "3/3")
    shows(model, "Lasts while in use", "30 min")
    function battery:hasTag(tag) return tag == ItemTag.HIDE_REMAINING end
    model = card(battery)
    -- InventoryItem.DoTooltip draws no bar for it; AllInfo's PowerLeft gives the number alone.
    assert(shows(model, "Remaining", "96%").bar == nil, "no bar on a HIDE_REMAINING item")
    assert(not row(model, "Uses left"))
    shows(model, "Lasts while in use", "30 min")
    -- Without AllInfo's PowerLeft the stock rule stands: a tagged item draws no charge bar.
    f.options.PowerLeft = false
    assert(not row(card(battery), "Remaining"))
    f.options.PowerLife = false
    assert(card(battery) == nil)
    -- An untagged one draws its raw charge as a bar, with AllInfo absent or its PowerLeft off: three uses of
    -- 0.32 are 96% full, not the full 3/3 of the use count.
    battery.hasTag = nil
    local stock = shows(card(battery), "Remaining", "96%")
    assert(near(stock.bar.value, 0.96) and stock.delta == nil)
    assert(near(shows(card(battery), "Uses left", "3/3").bar.value, 1))
    f.active, AllInfo = {}, nil
    stock = shows(card(battery), "Remaining", "96%")
    assert(near(stock.bar.value, 0.96))
    -- Without AllInfo the card keeps its own share format: two places under 10%.
    battery.getCurrentUsesFloat = function() return 0.0625 end
    shows(card(battery), "Remaining", "6.25%")
end)

test("tape and pills do not compare to a held flashlight, while lights compare raw fill", function()
    allInfo("PowerLeft", "PowerLife", "ShowDeltas")
    local function drainable(kind, name, count, delta, max, reach)
        return obj({ "InventoryItem", "DrainableComboItem" }, {
            getFullType = "Base." .. kind, getDisplayName = name, getCurrentUses = count, getMaxUses = max,
            getCurrentUsesFloat = count * delta, getUseDelta = delta, getLightDistance = reach,
            canBeActivated = reach > 0, canEmitLight = reach > 0 and count > 0,
        })
    end
    f.primary = drainable("HandTorch", "Flashlight", 100, 0.006000000052154064, 166, 15)
    local tape = drainable("DuctTape", "Duct Tape", 3, 0.25, 4, 0)
    local pills = drainable("Pills", "Painkillers", 8, 0.10000000149011612, 9, 0)
    -- AllInfo sets the charge alone against whatever drainable is in the main hand: tape at 3 x 0.25 = 75%
    -- against the flashlight's 100 x 0.006 = 60% is +15, painkillers at 8 x 0.1 = 80% are +20. Nothing is
    -- replaced: no "vs" line, no use-count or light rows compared.
    for _, case in ipairs({ { tape, "75%", "+15%", 0.6 }, { pills, "80%", "+20%", 0.6 } }) do
        local model = card(case[1])
        assert(not model.vs and not row(model, "Uses left").delta)
        local charge = shows(model, "Remaining", case[2])
        assert(charge.delta == case[3] and charge.tone == "good" and near(charge.bar.other, case[4]))
    end
    -- AllInfo.pct and deltaPct write whole percents: 6.25% against 5% reads 6% and +1%, and a change that
    -- rounds to nothing (5.3% against 5%) is not written at all.
    f.primary = drainable("Battery", "Battery", 1, 0.05, 20, 0)
    local quarter = shows(card(drainable("Glue", "Glue", 1, 0.0625, 16, 0)), "Remaining", "6%")
    assert(quarter.delta == "+1%", "delta " .. tostring(quarter.delta))
    local tiny = shows(card(drainable("Glue", "Glue", 1, 0.053, 19, 0)), "Remaining", "5%")
    assert(tiny.delta == nil and tiny.tone == nil, "no change at whole-percent precision")
    f.primary = obj({ "InventoryItem" }, { getDisplayName = "Axe" })
    assert(shows(card(tape), "Remaining", "75%").delta == nil)
    f.primary = drainable("HandTorch", "Flashlight", 100, 0.006000000052154064, 166, 15)
    f.options.PowerLeft = false
    local raw = shows(card(tape), "Remaining", "75%")
    assert(raw.delta == nil and raw.bar.other == nil)
    f.options.PowerLeft, f.options.ShowDeltas = true, false
    raw = shows(card(tape), "Remaining", "75%")
    assert(raw.delta == nil and raw.bar.other == nil)
    f.options.ShowDeltas = true
    -- Two lights compared through the replaced slot: 60.3% against 60% rounds to no change and no colour.
    local close = shows(card(drainable("HandTorch", "Flashlight", 100.5, 0.006000000052154064, 166, 15)), "Remaining", "60%")
    assert(close.delta == nil and close.tone == nil, "no colour without a change")
    local heavy = drainable("Torch", "Heavy-duty Flashlight", 50, 0.007000000216066837, 142, 25)
    local model = card(heavy)
    assert(model.vs == "vs Flashlight")
    assert(shows(model, "Remaining", "35%").delta == "-25%")
    assert(shows(model, "Uses left", "50/142").delta == nil)
    f.options.PowerLeft = false
    assert(shows(card(heavy), "Remaining", "35%").delta == nil)
    f.options.ShowDeltas = false
    assert(card(heavy).vs == nil)
end)

test("a battery radio compares a primary battery radio and uses its one minute clock", function()
    allInfo("PowerLeft", "PowerLife", "ShowDeltas")
    local function radio(name, battery, power)
        return obj({ "Radio" }, { getDisplayName = name,
            getDeviceData = obj({}, { getIsBatteryPowered = battery, getPower = power, getUseDelta = 0.005 }) })
    end
    f.primary, f.secondary = radio("Television", false, 0), radio("Walkie-talkie", true, 0.3)
    local candidate = radio("Radio", true, 0.45)
    assert(card(candidate).vs == nil)
    f.primary, f.secondary = f.secondary, f.primary
    local model = card(candidate)
    assert(model.vs == "vs Walkie-talkie")
    -- DeviceData.update spends 0.005 per game minute. 0.45 / 0.005 = 90 minutes.
    assert(shows(model, "Battery", "45%").delta == "+15%")
    assert(shows(model, "Battery lasts", "1h 30m").delta == "+30 min")
    f.options.PowerLeft = false
    model = card(candidate)
    assert(shows(model, "Battery", "45%").delta == nil)
    assert(shows(model, "Battery lasts", "1h 30m").delta == "+30 min")
    f.options.PowerLife = false
    assert(card(candidate).vs == nil)
end)

test("a rod keeps its tension estimate and stock fittings with AllInfo options off", function()
    allInfo("RodTension", "RodBreaks", "GearLine", "GearHook")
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
    shows(model, "Hook", "Unrecognized")
    shows(model, "Fitted hook bite chance", "x0")
    for option, label in pairs({ RodTension = "Rod tension", RodBreaks = "Breaks into", GearLine = "Fitted line wear per tug",
        GearHook = "Fitted hook bite chance" }) do
        f.options[option] = false
        assert(not row(card(rod), label), option)
        f.options[option] = true
    end
    data.fishing_HookType, data.fishing_LineType = nil, nil
    model = card(rod)
    shows(model, "Hook", "None")
    shows(model, "Holds high tension", "175 ticks")
    assert(not row(model, "Fitted line wear per tug") and not row(model, "Fitted hook bite chance"))
    assert(data.fishing_HookType == nil and data.fishing_LineType == nil)
    local loose = card(obj({}, { getFullType = "Base.Tackle" }))
    shows(loose, "Line wear per tug", "12.5%")
    shows(loose, "Hook bite chance", "x1.2")
    shows(loose, "On a rod", "line, frays after about 8 tugs")
end)

test("bait ranks AllInfo species separately from Second Nature's habitat lines", function()
    allInfo("BaitFor", "TrapAttracts")
    f.levels.Fishing = 3
    local bait = "Base.Worm"
    Fishing = { lure = { All = { [bait] = true } }, fishes = {
        { itemType = "Base.Catfish", maxWeight = 2, isRiver = true, lure = { [bait] = 1 } },
        { itemType = "Base.Bass", maxWeight = 2.2, isRiver = true, isPredator = true, lure = { [bait] = 3 } },
        { itemType = "Base.Panfish", maxWeight = 1, isLake = true, lure = { [bait] = 4 } },
        { itemType = "Base.LargePike", maxWeight = 9, isRiver = true, isLake = true, lure = { [bait] = 100 } },
        { itemType = "Base.Aperch", maxWeight = 9, isRiver = true, lure = { [bait] = 4 } },
    } }
    TrapAnimals = { { type = "bird", baits = { [bait] = 25 } }, { type = "rabbit", baits = {} } }
    local food = obj({ "Food" }, { getFullType = bait, isCooked = false })
    local mode, equalHabitat = "label", false
    package.loaded["AutoMindful/Options"] = { foodHover = function() return mode end }
    AutoMindful = { FoodHover = { bait = function(player, item)
        assert(player == f.chr and item == food)
        if item:isCooked() then return { { text = "Cooked, so it is no longer fishing bait." } } end
        if equalHabitat then return { { text = "While reeling at Fishing 3" }, { text = "Bass 100% (reel)" } } end
        -- At 2.2 kg the river weights are 3:1, lake has one eligible fish.
        return { { text = "While reeling at Fishing 3" }, { text = "Rivers: Bass 75% (reel), Catfish 25%" },
            { text = "Lakes: Panfish 100%" } }
    end } }
    local model = card(food)
    -- AllInfo includes the two heavy fish, ordering the tied 4s by item type.
    shows(model, "Bait for", "LargePike | Aperch | Panfish")
    shows(model, "As bait", "used up on 80% of catches")
    shows(model, "Attracts", "Bird")
    assert(not row(model, "Bait by habitat"))
    f.active["\\SecondNature"] = true
    local habitats = row(card(food), "Bait by habitat")
    assert(#habitats.items == 3 and habitats.items[2].text == "Rivers: Bass 75% (reel), Catfish 25%"
        and habitats.items[3].text == "Lakes: Panfish 100%")
    equalHabitat = true
    habitats = row(card(food), "Bait by habitat")
    assert(#habitats.items == 2 and habitats.items[2].text == "Bass 100% (reel)")
    function food:isCooked() return true end
    model = card(food)
    shows(model, "As bait", "Cooked, no longer fishing bait")
    shows(model, "Bait by habitat", "Cooked, so it is no longer fishing bait.")
    mode, f.options.TrapAttracts, f.options.BaitFor = "off", false, false
    model = card(food)
    assert(not row(model, "Bait by habitat") and not row(model, "Bait for") and not row(model, "Attracts"))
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
    f.options.PlantGrowingSeasons, f.levels.Farming = false, 0
    AllInfo = { enabled = function(option) return option == "SeedGrow" or option == "SeedMonths" end }
    f.active.AllInfo = true
    model = card(seed)
    shows(model, "Growth stage", "1 day")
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
    allInfo("FuelBurn")
    ISCampingMenu = { isValidFuel = function(item) return not item:isFavorite() end }
    local book = obj({ "Literature" }, { getActualWeight = 1, isFavorite = true, hasTag = function(_, tag) return tag == ItemTag.IS_FIRE_FUEL end })
    -- ISCampingMenu.getFuelDurationForItemInHours uses a quarter-hour per weight for literature.
    local model = card(book)
    shows(model, "Fuel potential", "15 min")
    assert(not row(model, "Burns for"))
    local legacy = obj({ "Literature" }, { getType = "GraphPaper", getFullType = "Base.GraphPaper", getActualWeight = 0.10000000149011612 })
    campingFuelType = { GraphPaper = 5 / 60 }
    -- Untagged graph paper gets the five-minute table value. Weight at the
    -- literature ratio would give only 1.5 minutes.
    shows(card(legacy), "Fuel potential", "5 min")
    f.options.FuelBurn = false
    assert(card(legacy) == nil and card(book) == nil)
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
    assert(shows(model, "Tiredness", "-12.5%").valueTone == "good")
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
    local tag = shows(card(item), "LootSense tag", "[K] Tag: Keep")
    assert(tag.valueTone.r == 0.4 and tag.valueTone.g == 1 and tag.valueTone.b == 0.5)
    LootSense.API.getItemTag = function() error("Unavailable") end
    assert(not row(card(item), "LootSense tag"))
    LootSense = nil
    assert(not row(card(item), "LootSense tag"))
end)

test("a bag label and favorite come from its inventory snapshot and use the label palette", function()
    local inside = obj({}, {})
    local bag = obj({ "InventoryItem", "InventoryContainer" }, { getInventory = inside, getCapacity = 15 })
    local reads = 0
    LootSense = { API = {
        getContainerSnapshot = function(container)
            assert(container == inside)
            reads = reads + 1
            return { label = "Medical", favorite = true }
        end,
        getLabelColor = function(label)
            assert(label == "Medical")
            return { r = 1, g = 0.45, b = 0.45 }
        end,
    } }
    assert(not row(card(bag), "Storage label") and reads == 0)
    f.active["\\LootSenseStorage"] = true
    local model = card(bag)
    local label = shows(model, "Storage label", "Medical")
    assert(label.valueTone.r == 1 and label.valueTone.g == 0.45 and label.valueTone.b == 0.45)
    shows(model, "Favorite storage", "Yes")
    assert(reads == 1)
    LootSense.API.getContainerSnapshot = function() error("Unavailable") end
    model = card(bag)
    assert(not row(model, "Storage label") and not row(model, "Favorite storage"))
end)

test("stock title and weight account for equipped, fake equipped, attached and animal items", function()
    local item = obj({ "InventoryItem", "DrainableComboItem" }, {
        getFullType = "Base.Inhaler", getDisplayName = "Inhaler", getCurrentUses = 0, getMaxUses = 25,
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

test("the card model reads the current localized NeatUI source and native stack weight", function()
    local light = obj({ "InventoryItem", "DrainableComboItem" }, { getCurrentUses = 3, getMaxUses = 4 })
    local hover = { stackWeight = 0.004, where = "Dans : Caisse, Réfrigérateur" }
    NeatInventory = { enabled = true }
    assert(not row(Stats.card(light, f.chr, hover), "Inventory source"))
    f.active["\\NeatUI_Inventory"] = true
    local model = Stats.card(light, f.chr, hover)
    shows(model, "Inventory source", "Dans : Caisse, Réfrigérateur")
    shows(model, "Stack encumbrance", "0.01")
    hover.stackWeight = 20.125
    -- The stock layout rounds to hundredths, even above ten units.
    shows(Stats.card(light, f.chr, hover), "Stack encumbrance", "20.13")
    NeatInventory.enabled = false
    assert(not row(Stats.card(light, f.chr, hover), "Inventory source"))
end)

test("generic modifier and extra-item rows apply outside the clothing and food classes", function()
    local item = obj({ "InventoryItem" }, { getVisionModifier = 0.75, getHearingModifier = 0.800000011920929,
        getDiscomfortModifier = -0.125, getExtraItems = list({ "Base.Screwdriver", "Base.Screws", "Base.Screws" }) })
    local model = card(item)
    assert(shows(model, "Vision impairment", "25%").valueTone == "bad")
    shows(model, "Hearing impairment", "20%")
    assert(shows(model, "Discomfort", "-12.5%").valueTone == "good")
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
            { Tiredness = "-12.5%", Repaired = "2" } },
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
