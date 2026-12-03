-- A food hovered through the real item card. The game's items, character and
-- optional mods' public API boundaries are doubles.
if package then package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path end
next = nil -- Kahlua has none

local f
local function list(values)
    local l = {}
    function l:size() return #values end
    function l:get(index) return values[index + 1] end
    function l:contains(value)
        for _, entry in ipairs(values) do if entry == value then return true end end
        return false
    end
    return l
end

function getTimestampMs() return f.now end
function getTextOrNull(key) return f and f.text and f.text[key] or nil end
function getSpecificPlayer(index) if index == 0 then return f.chr end end
function getPlayer() return f.nutritionPlayer or f.chr end
function getItemNameFromFullType(fullType) assert(type(fullType) == "string" and fullType:find(".", 1, true), "fullType must contain \".\" i.e. module.type"); return (fullType:gsub("^Base%.", "")) end
function getCore() return { getScreenWidth = function() return 1200 end, getScreenHeight = function() return 900 end } end
function getGameTime() return { getWorldAgeHours = function() return f.worldHour end } end
function getSandboxOptions()
    return { getElecShutModifier = function() return f.shutDay end, getOptionByName = function(_, key)
        return { getValue = function() return f.sandbox[key] end }
    end }
end
function getActivatedMods() return list(f.mods) end
function getDebug() return f.debug == true end
function getDebugOptions() return { getBoolean = function(_, key) return key == "Tooltip.Info" and f.debugInfo end } end
function instanceof(item, class) return item.classes and item.classes[class] == true end
function isKeyDown() return false end
Keyboard = { KEY_LSHIFT = 42 }
ItemTag = setmetatable({}, { __index = function(_, key) return key end })
Perks = setmetatable({}, { __index = function(_, key) return key end })
CharacterTrait = setmetatable({}, { __index = function(_, key) return key end })

local red = { r = 1, g = 0, b = 0 }
local green = { r = 0, g = 1, b = 0 }
local neutral = { r = 1, g = 1, b = 1 }
package.loaded["LootBox/Log"] = { guard = function(_, run, ...) return run(...) end }
package.loaded["LootBox/App"] = { preference = function() return true end }
package.loaded["LootBox/UIKit"] = {
    LINE = 10, FONT = "small",
    colors = setmetatable({ bad = red, good = green }, { __index = function() return neutral end }),
    width = function(s) return #tostring(s) * 6 end,
    fit = function(s) return s end,
    wrap = function(s) return { s } end,
}
local Card = require "LootBox/ItemCard"
local Stats = require "LootBox/ItemStats"
local F = require "LootBox/ItemFormulas"

local function food(fields)
    local item = { classes = { InventoryItem = true, Food = true }, IsFood = function() return true end }
    for key, value in pairs(fields) do
        if type(value) == "function" then item[key] = value else item[key] = function() return value end end
    end
    return item
end

local function fixture()
    f = { now = 1000, traits = {}, perks = {}, mods = {}, sandbox = {}, worldHour = 100, shutDay = -1, text = {} }
    f.chr = {
        getPrimaryHandItem = function() return nil end, getSecondaryHandItem = function() return nil end,
        getPerkLevel = function(_, perk) return f.perks[perk] or 0 end,
        hasTrait = function(_, trait) return f.traits[trait] == true end,
        tooDarkToRead = function() return f.dark == true end,
        isKnownPoison = function(_, item) return item == f.knownPoison end,
    }
    AllInfo, NH_Calculations, NH_ModOptions, AutoMindful, Temperature = nil, nil, nil, nil, nil
    Card.forget()
end

local function model(item)
    f.now = f.now + 501
    return Card.model(item, 0)
end

local function row(card, label, groupName)
    for _, group in ipairs(card and card.groups or {}) do
        if not groupName or groupName == group.name then
            for _, entry in ipairs(group.rows) do if entry.label == label then return entry end end
        end
    end
end

local function reads(card, label, expected, tone, groupName)
    local r = row(card, label, groupName)
    assert(r, "missing " .. label)
    assert(r.text == expected, label .. " = " .. r.text .. ", expected " .. expected)
    if tone then assert(r.valueTone == tone, "wrong color for " .. label) end
    return r
end

local function near(a, b) return math.abs(a - b) <= 0.000001 end
local count = 0
local function test(name, run)
    fixture()
    run()
    count = count + 1
    print("PASS " .. name)
end

test("a hover draws the food warnings and exact hunger points with their card tones", function()
    local egg = food({ getDisplayName = "Egg", getHungerChange = -0.07999999821186066, isbDangerousUncooked = true,
        hasTag = function(_, tag) return tag == ItemTag.EGG end, isIsCookable = true })
    local drawn = {}
    local tip = { item = egg, width = 230, height = 100,
        backgroundColor = { r = 0, g = 0, b = 0, a = 0.8 }, borderColor = { r = 1, g = 1, b = 1, a = 1 } }
    function tip:isVisible() return true end
    function tip:getAbsoluteX() return 60 end
    function tip:getAbsoluteY() return 60 end
    function tip:drawRect() end
    function tip:drawRectBorder() end
    function tip:drawText(s, _, _, r, g, b) drawn[s] = { r, g, b } end
    tip.drawTextRight = tip.drawText
    Card.show(tip, 0)
    -- Food.DoTooltip multiplies the Java float by 100 before truncating: exactly -8.
    assert(drawn["-8"] and drawn["-8"][2] == 1)
    -- Food.DoTooltip sets this egg line with 1, 0, 0 (javap: fconst_1, fconst_0, fconst_0): red, as
    -- the "Dangerous uncooked" line is in the player's bad colour.
    local warning = drawn["Can cause illness or nausea if eaten uncooked."]
    assert(warning and warning[1] == 1 and warning[2] == 0 and warning[3] == 0, "the egg warning is red")
    assert(drawn["Uncooked"])

    egg.hasTag = function(_, tag) return tag == ItemTag.HIDE_HUNGER_CHANGE end
    local c = model(egg)
    assert(not row(c, "Hunger"))
    reads(c, "Raw", "Dangerous uncooked.", "bad")
end)

test("freshness follows the grid, keeps the cold-storage rate while thawed, and stops in a freezer", function()
    local coldSource = false
    local freezer = {
        isFreezer = function() return true end, isPowered = function() return false end,
        getSourceGrid = function() return { haveElectricity = function() return coldSource end } end,
    }
    local apple = food({ getAge = 1, getOffAge = 2, getOffAgeMax = 4,
        getOutermostContainer = freezer, getContainer = {}, isFrozen = false })
    f.sandbox.FoodRotSpeed, f.sandbox.FridgeFactor = 3, 3
    f.worldHour, f.shutDay = 23, 1
    local c = model(apple)
    reads(c, "State", "Fresh", "good", "Freshness")
    reads(c, "Freshness", "75%")
    -- 1 day and 3 days at one-fifth the normal rate. Appliance power is false.
    reads(c, "Stale in", "5 days")
    reads(c, "Rotten in", "15 days")
    reads(c, "Base time fresh", "2 days")
    reads(c, "Base time to rot", "4 days")

    f.worldHour = 24
    c = model(apple)
    reads(c, "Stale in", "1 day")
    reads(c, "Rotten in", "3 days")
    apple.getAge = function() return 2 end
    c = model(apple)
    reads(c, "State", "Stale", "warn", "Freshness")
    reads(c, "Rotten in", "2 days", "bad")

    coldSource = true
    apple.isFrozen = function() return true end
    apple.isThawing = function() return true end
    apple.getFreezingTime = function() return 60 end
    c = model(apple)
    reads(c, "Storage", "Frozen")
    reads(c, "Aging", "Paused while frozen")
    reads(c, "Rotten after thawing", "10 days")
    assert(near(reads(c, "Thawing", "60% frozen").bar.value, 0.6))

    f.sandbox.FridgeFactor = 6
    c = model(apple)
    reads(c, "Aging", "Stopped here even after thawing")
    assert(not row(c, "Rotten after thawing"))
    apple.isFrozen = function() return false end
    apple.isThawing = function() return false end
    apple.isFreezing = function() return true end
    reads(model(apple), "Aging", "Stopped here")
    reads(model(apple), "Freezing", "60% frozen")
end)

test("the one-billion-day cutoff preserves long-lived food and marks actual rot", function()
    local foodItem = food({ getAge = 0, getOffAge = 10000, getOffAgeMax = 1000000000,
        isFrozen = true, getFreezingTime = 100 })
    local c = model(foodItem)
    reads(c, "Stale after thawing", "10000 days")
    assert(not row(c, "Rotten after thawing") and not row(c, "Freezing progress"))
    foodItem.getAge = function() return 8 end
    foodItem.getOffAge = function() return 2 end
    foodItem.getOffAgeMax = function() return 8 end
    foodItem.isBurnt = function() return true end
    c = model(foodItem)
    -- Food.getName writes Burnt in place of any age word, Rotten too.
    assert(not row(c, "State", "Freshness"), "no age word beside Burnt")
    reads(c, "State", "Burnt", "bad", "Preparation")
    foodItem.getAge = function() return 1 end
    c = model(foodItem)
    reads(c, "State", "Burnt", "bad", "Preparation")
    assert(not row(c, "State", "Freshness"))
    -- Food.getName writes Stale only from the fresh limit on: with no fresh limit (1,000,000,000) and a rot
    -- limit of 8, a day-old food has no age word, and at 8 days it is Rotten.
    foodItem.isBurnt = function() return false end
    foodItem.getOffAge = function() return 1000000000 end
    assert(not row(model(foodItem), "State", "Freshness"), "not Stale before the fresh limit")
    foodItem.getAge = function() return 8 end
    reads(model(foodItem), "State", "Rotten", "bad", "Freshness")
end)

test("cooking uses live heat, the current appliance, strict thresholds and separate progress", function()
    local heat = 1
    local container = { getTemperature = function() return heat end, getType = function() return "microwave" end }
    local steak = food({ isIsCookable = true, getMinutesToCook = 20, getMinutesToBurn = 50, getCookingTime = 5,
        getHeat = function() return heat end, getOutermostContainer = container })
    local c = model(steak)
    -- Cold microwave estimate at its 130 C ceiling: 15 / (2.3 / 1.5) takes 10 ticks.
    reads(c, "Cooked in", "10 min at 130 C")
    assert(not row(c, "Cooking progress") and not row(c, "Burnt in") and not row(c, "Minutes to cook"))

    heat = 2.5
    f.perks.Cooking = 5
    c = model(steak)
    steak.getInvHeat = function() return 0.75 end
    c = model(steak)
    assert(near(reads(c, "Temperature", "150 C").bar.value, 0.75))
    assert(near(reads(c, "Cooking progress", "25%", "good").bar.value, 0.25))
    -- Starting from 5, nine float32 additions of float32(2.5 / 1.5)
    -- leave 19.999998..., so the 10th crosses 20.
    reads(c, "Cooked in", "10 min at 150 C")
    reads(c, "Minutes to cook", "20")

    steak.isCooked = function() return true end
    steak.getCookingTime = function() return 35 end
    steak.hasTag = function(_, tag) return tag == ItemTag.GRILLED or tag == ItemTag.TOASTABLE end
    c = model(steak)
    reads(c, "State", "Grilled", "good", "Preparation")
    -- Starting from 35, the same nine additions end at 50.000011....
    reads(c, "Burnt in", "9 min at 150 C", "bad")
    assert(near(reads(c, "Burning progress", "50%", "bad").bar.value, 0.5))
    assert(not row(c, "Cooked in"))
    steak.hasTag = function(_, tag) return tag == ItemTag.TOASTABLE end
    heat = 1.600000023841858
    c = model(steak)
    reads(c, "State", "Toasted", "good", "Preparation")
    -- Food.update compares the heat with the float 1.6f, so nothing counts down to burning yet; Food.DoTooltip
    -- widens the same float to a double and compares with 1.6d (javap: f2d, ldc2_w 1.6d, dcmpl), so the
    -- bar shows: (35 - 20) / (50 - 20) = 50%.
    assert(not row(c, "Burnt in"))
    reads(c, "Burning progress", "50%", "bad")
    steak.isBurnt = function() return true end
    reads(model(steak), "State", "Burnt", "bad", "Preparation")
end)

test("optional cooking time hints keep their own settings and temperature units", function()
    local fire = { getTemperature = function() return 3 end }
    local bacon = food({ isIsCookable = true, getHeat = 2, getCookingTime = 10, getMinutesToCook = 20,
        getMinutesToBurn = 40, getOutermostContainer = fire })
    AutoMindful = { FoodHover = {} }
    AllInfo = { enabled = function(key) return key == "CookingWarmUp" or key == "FoodCooking" or key == "FoodBurning" end }
    f.mods = { "AllInfo", "SecondNature" }
    package.loaded["AutoMindful/Options"] = { foodHover = function() return "off" end, foodTooltip = function() return "full" end }
    package.loaded["AutoMindful/Clock"] = {
        realSeconds = function(minutes) return minutes * 2.5 end,
        real = function(seconds) return math.floor(seconds + 0.5) .. "s" end,
    }
    Temperature = {
        getRoundedDisplayTemperature = function(celsius) return math.floor(celsius * 9 / 5 + 32 + 0.5) end,
        getTemperaturePostfix = function() return " F" end,
    }
    local c = model(bacon)
    -- At 200 C (392 F) there are two cook units per game minute. Strictly
    -- passing 20 from 10 takes six ticks, plus four for warm-up.
    -- A one-hour real day takes 2.5 real seconds per game minute.
    reads(c, "Cooked in", "10 min (25s real) at 392 F incl. about 4 min warm-up")
    assert(not row(c, "Burnt in"))
    reads(c, "Temperature", "212 F")

    -- BreadSlices becomes Toast on the third 2-unit tick; the original has
    -- no burn countdown. Toast has zero cooking units and burns past 20.
    local bread = food({ isIsCookable = true, getHeat = 3, getCookingTime = 0, getMinutesToCook = 4,
        getMinutesToBurn = 120, getOutermostContainer = fire, getReplaceOnCooked = list({ "Base.Toast" }) })
    c = model(bread)
    reads(c, "Cooked in", "3 min (8s real) at 392 F")
    assert(not row(c, "Burnt in"), "bread slices are replaced before their burn threshold")
    local toast = food({ isIsCookable = true, getHeat = 3, getCookingTime = 0, getMinutesToCook = 0,
        getMinutesToBurn = 20, getOutermostContainer = fire })
    c = model(toast)
    assert(not row(c, "Cooked in"), "toast has no cooking stage")
    reads(c, "Burnt in", "11 min (28s real) at 392 F")

    f.mods = {}
    c = model(bacon)
    reads(c, "Cooked in", "6 min at 392 F")
    assert(not row(c, "Burnt in"))
end)

test("LootBox's own countdowns ignore AllInfo's food switches; only the warm-up allowance follows its switch", function()
    -- A steak heated to 3 in an oven still at 2: it is below the oven's heat, so AllInfo's allowance applies.
    local steak = food({ getAge = 1, getOffAge = 2, getOffAgeMax = 4, isIsCookable = true, getHeat = 2,
        getCookingTime = 10, getMinutesToCook = 20, getMinutesToBurn = 40,
        getOutermostContainer = { getTemperature = function() return 3 end } })
    local options = {}
    f.mods = { "\\AllInfo" }
    AllInfo = { enabled = function(key) return options[key] == true end }
    local function stale() return row(model(steak), "Stale in") end
    local function rots() return row(model(steak), "Rotten in") end
    local function cooks() return row(model(steak), "Cooked in") end
    local function burns() return row(model(steak), "Burnt in") end
    -- Every AllInfo food switch reads off, and LootBox's forecasts that came before AllInfo still show.
    assert(stale().text == "1 day" and rots().text == "3 days")
    -- 10 to past 20 at 3 / 1.5 = 2 a minute takes 6 ticks; no warm-up without CookingWarmUp.
    assert(cooks().text == "6 min at 200 C")
    options.FoodStale, options.FoodRots, options.FoodCooking, options.FoodBurning = true, true, true, true
    assert(stale().text == "1 day" and rots().text == "3 days" and cooks().text == "6 min at 200 C")
    options.FoodStale, options.FoodRots, options.FoodCooking, options.FoodBurning = false, false, false, false
    assert(stale().text == "1 day" and rots().text == "3 days" and cooks().text == "6 min at 200 C")
    options.CookingWarmUp = true
    assert(cooks().text == "10 min at 200 C incl. about 4 min warm-up")
    steak.isCooked = function() return true end
    steak.getCookingTime = function() return 36 end
    -- 36 to past 40 takes 3 ticks, plus the warm-up.
    assert(burns().text == "7 min at 200 C incl. about 4 min warm-up" and not cooks())
    -- Without AllInfo, or with a provider that fails, nothing of its own is lost or added.
    AllInfo.enabled = function() error("settings unavailable") end
    assert(stale() and rots() and burns().text == "3 min at 200 C")
    f.mods = {}
    assert(stale() and rots() and burns().text == "3 min at 200 C")
    reads(model(steak), "State", "Fresh", "good", "Freshness")
end)

test("Second Nature timing uses its sample and keeps a hot cooked roast's cooling warning", function()
    f.mods = { "\\SecondNature" }
    local mode, sample, frozen = "full", {}, false
    local roast = food({ getAge = 1, getOffAge = 2, getOffAgeMax = 4, getID = 17, isCooked = true,
        isIsCookable = true, getHeat = 2.5, getCookingTime = 35, getMinutesToCook = 20, getMinutesToBurn = 50,
        isFrozen = function() return frozen end, getOutermostContainer = { getTemperature = function() return 1 end } })
    AutoMindful = { FoodHover = { sample = function(item, hours)
        assert(item:getID() == 17 and hours == 100)
        return sample
    end } }
    package.loaded["AutoMindful/Options"] = {
        foodTooltip = function() return mode end, foodHover = function() return "off" end,
    }
    package.loaded["AutoMindful/Clock"] = { parts = function(minutes)
        -- Clock.parts rounds in-game minutes and uses 60 real minutes per game day.
        if minutes >= 1440 then return math.floor(minutes / 1440) .. "d", math.floor(minutes / 1440) .. "h" end
        return math.floor(minutes + 0.5) .. "m", math.floor(minutes * 2.5 + 0.5) .. "s"
    end }
    local function timing() return F.secondNatureTiming(roast, { chr = f.chr }) end
    local first = timing()
    -- Unsampled: one aging day in 24 hours. 15 cook units at 2.5 / 1.5 take 9 min.
    assert(first.stale == "1d (1h real) (about, before sampling)")
    assert(first.burn == "9m (23s real) (at current heat). Take it off the heat.")
    assert(first.burningProgress == 0.5 and not row(model(roast), "Burnt in"))
    -- The card shows it under Second Nature's name, next to LootBox's own game-rule rows.
    -- The roast has left the oven (container heat 1), so only Second Nature counts down to burning.
    local c = model(roast)
    reads(c, "Stale in (Second Nature)", "1d (1h real) (about, before sampling)", nil, "Freshness")
    reads(c, "Rotten in (Second Nature)", "3d (3h real) (about, before sampling)", nil, "Freshness")
    reads(c, "Burnt in (Second Nature)", "9m (23s real) (at current heat). Take it off the heat.", "bad", "Preparation")
    assert(not row(c, "Cooked in (Second Nature)") and not row(c, "Burnt in"))
    sample.ageRate, sample.cookRate = 1 / 48, 1.25
    c = model(roast)
    reads(c, "Stale in (Second Nature)", "2d (2h real) (measured)")
    reads(c, "Burnt in (Second Nature)", "12m (30s real) (measured). Take it off the heat.", "bad")
    local updated = timing()
    assert(updated.stale == "2d (2h real) (measured)" and updated.rotten == "6d (6h real) (measured)")
    assert(updated.burn == "12m (30s real) (measured). Take it off the heat.")
    sample.ageRate = 0
    assert(timing().aging == "Not ageing here.")
    frozen = true
    assert(timing().aging == "Not ageing while frozen." and not timing().burn)
    c = model(roast)
    reads(c, "Aging (Second Nature)", "Not ageing while frozen.", "dim", "Freshness")

    -- FoodHover.fullLines compares the heat with the Lua number 1.6, so a Java float of 1.6
    -- (1.600000023841858) already counts as heating for it, as for Food.DoTooltip's double test.
    frozen, sample.ageRate, sample.cookRate = false, nil, nil
    local temp = 1.600000023841858
    local steak = food({ getAge = 1, getOffAge = 2, getOffAgeMax = 4, getID = 17, isIsCookable = true,
        getHeat = function() return temp end, getCookingTime = 5, getMinutesToCook = 20, getMinutesToBurn = 50,
        isFrozen = function() return frozen end, getOutermostContainer = { getTemperature = function() return 1 end } })
    c = model(steak)
    -- 15 units left at 1.600000024 / 1.5 a minute is 14.06 min, real 14.06 x 2.5 = 35 s.
    reads(c, "Cooked in (Second Nature)", "14m (35s real) (at current heat)", nil, "Preparation")
    -- Food.DoTooltip compares the heat as a double with 1.6d, so the float 1.6 shows progress: 5 / 20 = 25%.
    reads(c, "Cooking progress", "25%", "good")
    -- Below that heat, or frozen, it only says how long a hot oven would take: 15 / 2 = 7.5.
    temp = 1.2
    reads(model(steak), "Cooked in (Second Nature)", "About 8m (19s real) in a hot oven")
    temp, frozen = 2.5, true
    reads(model(steak), "Cooked in (Second Nature)", "About 8m (19s real) in a hot oven")
    assert(not row(model(steak), "Burnt in (Second Nature)"))
    mode = "below"
    assert(not timing())
    mode = "full"
    AutoMindful.FoodHover.sample = function() error("sample unavailable") end
    assert(not timing())
end)

test("burnt food keeps its age word in Second Nature's full tooltip and loses it in stock", function()
    local burnt = food({ getAge = 3, getOffAge = 2, getOffAgeMax = 4, isBurnt = true })
    -- Stock leaves Fresh and Stale off burnt food (Food.DoTooltip tests burnt first).
    local c = model(burnt)
    assert(not row(c, "State", "Freshness"))
    reads(c, "State", "Burnt", "bad", "Preparation")
    -- FoodHover.state adds the age word first (age >= rots Rotten, age >= fresh Stale, else Fresh), then Burnt:
    -- a steak aged 3 days with a 2 day fresh limit and a 4 day rot limit reads "Stale, Burnt".
    f.mods = { "\\SecondNature" }
    local mode = "full"
    AutoMindful = { FoodHover = {} }
    package.loaded["AutoMindful/Options"] = { foodHover = function() return "off" end, foodTooltip = function() return mode end }
    c = model(burnt)
    reads(c, "State", "Stale", "warn", "Freshness")
    reads(c, "State", "Burnt", "bad", "Preparation")
    burnt.getAge = function() return 1 end
    reads(model(burnt), "State", "Fresh", "good", "Freshness")
    burnt.getAge = function() return 4 end
    reads(model(burnt), "State", "Rotten", "bad", "Freshness")
    -- FoodHover.state counts food as perishable only with a rot limit above 0 and under 1,000,000.
    burnt.getAge, burnt.getOffAgeMax = function() return 3 end, function() return 1000000 end
    assert(not row(model(burnt), "State", "Freshness"), "no age word for food that never rots")
    -- Where Second Nature gives no age word the game's stands: a day old with a fresh limit of 5 is Fresh.
    burnt.isBurnt = function() return false end
    burnt.getAge, burnt.getOffAge = function() return 1 end, function() return 5 end
    reads(model(burnt), "State", "Fresh", "good", "Freshness")
    burnt.isBurnt, burnt.getOffAge = function() return true end, function() return 2 end
    burnt.getOffAgeMax = function() return 4 end
    -- Below the full tooltip Second Nature shows no state line, so the stock rule is back.
    mode = "below"
    burnt.getAge = function() return 3 end
    assert(not row(model(burnt), "State", "Freshness"))
end)

test("practical food warnings and contents update independently", function()
    local version, bodies = 1, list({ "Base", "item Stew { RemoveUnhappinessWhenCooked = true, }",
        "Other", "item Stew { Nested { RemoveUnhappinessWhenCooked = false, } a=2, }" })
    local stew = food({ getFullType = "Base.Stew", getScriptItem = {
        getLoadedScriptBodies = function() return bodies end, getScriptVersion = function() return version end,
    }, isGoodHot = true, getHeat = 1, isBadInMicrowave = true, isTainted = true, hasMetal = true,
        getPoisonPower = 20, getMilkType = "SheepMilk", getExtraItems = list({ "Base.Carrot", "Base.Mutton", "Base.Carrot" }),
        getSpices = list({ "Base.Salt" }) })
    -- The game's own words (media/lua/shared/Translate/EN/Tooltip.json).
    f.text.Tooltip_food_SheepMilk = "Sheep"
    f.text.Tooltip_item_TaintedWater = "Unsafe for consumption.<br>Sterilize in an oven or over a fire."
    f.text.Tooltip_item_TaintedWater_Plastic = "Unsafe for consumption.<br>Sterilize in a microwave."
    local c = model(stew)
    reads(c, "Cooking", "Removes unhappiness.", "warn")
    reads(c, "Serving", "Better hot.")
    reads(c, "Microwave", "Cooking in a microwave adds boredom and unhappiness.", "warn")
    reads(c, "Ingredients", "Carrot x2, Mutton")
    reads(c, "Seasoning", "Salt")
    reads(c, "Milk type", "Sheep")
    assert(not row(c, "Poison") and not row(c, "Tainted"))
    f.knownPoison, f.sandbox.EnableTaintedWaterText = stew, true
    version, bodies = 2, list({ "Base", bodies:get(1), "Other", "item Stew { RemoveUnhappinessWhenCooked = false, }" })
    stew.isCookedInMicrowave = function() return true end
    c = model(stew)
    assert(not row(c, "Cooking"))
    reads(c, "Microwave", "Cooked in microwave.")
    reads(c, "Poison", "20", "bad")
    -- InventoryItem.DoTooltipEmbedded (javap: hasMetal, ifne to Tooltip_item_TaintedWater_Plastic):
    -- metal gets the microwave text and anything else the oven text.
    local oven = "Unsafe for consumption. Sterilize in an oven or over a fire."
    local microwave = "Unsafe for consumption. Sterilize in a microwave."
    reads(c, "Tainted", microwave, "bad")
    assert(not row(c, "Tainted (Second Nature)"))
    stew.hasMetal = function() return false end
    reads(model(stew), "Tainted", oven, "bad")

    -- Second Nature's full tooltip replaces the game's and gives the opposite advice. It shows
    -- only while the mod is loaded and its food tooltip is on "full", under its own name.
    local mode = "full"
    AutoMindful = { FoodHover = {} }
    package.loaded["AutoMindful/Options"] = { foodTooltip = function() return mode end, foodHover = function() return "off" end }
    c = model(stew)
    assert(not row(c, "Tainted (Second Nature)"), "the mod is not loaded")
    f.mods = { "\\SecondNature" }
    c = model(stew)
    reads(c, "Tainted", oven, "bad")
    reads(c, "Tainted (Second Nature)", microwave, "bad")
    stew.hasMetal = function() return true end
    c = model(stew)
    reads(c, "Tainted", microwave, "bad")
    reads(c, "Tainted (Second Nature)", oven, "bad")
    mode = "below"
    c = model(stew)
    assert(not row(c, "Tainted (Second Nature)"))
    reads(c, "Tainted", microwave, "bad")

    -- A milk the game has no word for keeps its id.
    stew.getMilkType = function() return "GoatMilk" end
    reads(model(stew), "Milk type", "GoatMilk")
end)

test("fertilization, fatigue and food diagnostics use their own stock gates", function()
    local egg = food({ isFertilized = true, getFertilizedTime = 10, getTimeToHatch = 40, getAge = 5,
        getOffAge = 1, getOffAgeMax = 4, getFatigueChange = -0.07999999821186066, getStressChange = 0.077,
        getThirstChange = -0.045, getEnduranceChange = 0.035, getBoredomChange = -3.5, getUnhappyChange = 2.4,
        getBaseHunger = -0.07999999821186066, getHeat = 1, getCompostTime = 0, getFreezingTime = 0 })
    local c = model(egg)
    reads(c, "State", "Fresh", "good", "Freshness")
    assert(not row(c, "Egg") and not row(c, "Base hunger"))
    reads(c, "Fatigue", "-8", "good")
    reads(c, "Stress", "+7", "bad")
    reads(c, "Thirst", "-4", "good")
    reads(c, "Endurance", "+3", "good")
    reads(c, "Boredom", "-4", "good")
    reads(c, "Unhappiness", "+2", "bad")
    egg.getFertilizedTime = function() return 11 end
    reads(model(egg), "Egg", "Fertilized")
    f.debug = true
    c = model(egg)
    reads(c, "Egg", "Fertilized 11 / 40")
    assert(not row(c, "Base hunger"))
    f.debugInfo = true
    c = model(egg)
    reads(c, "Base hunger", "-8")
    reads(c, "Age (hours)", "120")
    reads(c, "Rot limit (hours)", "96")
    reads(c, "Compost time", "0")
end)

test("stock label visibility includes zero nutrients; only enabled AllInfo options bypass it for loose food", function()
    local label = {}
    local beans = food({ isPackaged = true, getModData = label, getHungerChange = -0.2, getCalories = 95.126,
        getCarbohydrates = 13.875, getLipids = 0, getProteins = 4.444 })
    local c = model(beans)
    -- Stock adds 0.005, multiplies by 100, truncates and divides by 100.
    reads(c, "Calories", "95.13", nil, "Nutrition")
    reads(c, "Carbohydrates", "13.88", nil, "Nutrition")
    reads(c, "Fat", "0", nil, "Nutrition")
    label.NoLabel = false
    assert(not row(model(beans), "Calories"))
    f.dark = true
    reads(model(beans), "Nutrition label", "Too dark to read")
    f.traits.ILLITERATE = true
    reads(model(beans), "Nutrition label", "Illiterate")
    f.traits.NUTRITIONIST2 = true
    reads(model(beans), "Proteins", "4.44")
    f.traits, f.dark = {}, false
    beans.isPackaged = function() return false end
    AllInfo = { enabled = function(key) return key == "NutCalories" end }
    assert(not row(model(beans), "Calories"))
    f.mods = { "AllInfo" }
    c = model(beans)
    reads(c, "Calories", "95")
    assert(not row(c, "Carbohydrates"))
end)

test("NutritionHelper rates the same amounts by weight and uses its installed palette and settings", function()
    local plate = food({ isPackaged = false, getCalories = 400, getCarbohydrates = 15, getLipids = 12, getProteins = 4,
        getHungerChange = -0.2 })
    local palette = { ok = { r = 46/255, g = 115/255, b = 56/255 }, warn = { r = 128/255, g = 107/255, b = 46/255 },
        danger = { r = 122/255, g = 51/255, b = 51/255 } }
    local weight, enabled = "underweight", true
    f.nutritionPlayer = { getPerkLevel = function(_, perk) return f.perks[perk] or 0 end }
    NH_Calculations = {
        canSeeNutritionInfo = function(player) return player:getPerkLevel(Perks.Cooking) >= 4 end,
        getWeightState = function(player) return player == f.nutritionPlayer and weight or "overweight" end,
        isUnderweightState = function(state) return state == "underweight" end,
        getColorMap = function() return palette end,
    }
    NH_ModOptions = { config = { foodTooltips = true }, getOptionValue = function() return enabled end }
    f.perks.Cooking = 4
    assert(not row(model(plate), "Calories", "Nutrition quality"))
    f.mods = { "\\NutritionHelper" }
    local c = model(plate)
    assert(reads(c, "Calories", "High", nil, "Nutrition quality").valueTone == palette.ok)
    assert(reads(c, "Carbohydrates", "Medium", nil, "Nutrition quality").valueTone == palette.warn)
    assert(reads(c, "Fat", "Low", nil, "Nutrition quality").valueTone == palette.danger)
    assert(reads(c, "Proteins", "Low", nil, "Nutrition quality").valueTone.r == 0.6)
    weight = "overweight"
    assert(reads(model(plate), "Calories", "High", nil, "Nutrition quality").valueTone == palette.danger)
    f.perks.Cooking = 3
    assert(not row(model(plate), "Calories", "Nutrition quality"))
    plate.isPackaged = function() return true end
    assert(reads(model(plate), "Fat", "Low", nil, "Nutrition quality").valueTone == palette.ok)
    enabled = false
    assert(not row(model(plate), "Calories", "Nutrition quality"))
    enabled = true
    NH_Calculations.getColorMap = function() return nil end
    local withoutPalette = model(plate)
    reads(withoutPalette, "Calories", "400", nil, "Nutrition")
    for _, group in ipairs(withoutPalette.groups) do assert(group.name ~= "Nutrition quality") end
    NH_Calculations.getColorMap = function() error("unavailable palette") end
    reads(model(plate), "Calories", "400", nil, "Nutrition")
    assert(not row(model(plate), "Calories", "Nutrition quality"))
end)

test("Second Nature's whole-item preview is separate from label visibility and respects its mode", function()
    local meal = food({ getHungerChange = -0.25, getCalories = 600, getCarbohydrates = 50, getLipids = 20, getProteins = 30 })
    local mode, readable = "always", false
    local hues = { carbs = { r = 0.50, g = 0.66, b = 0.92, a = 1 }, fat = { r = 0.40, g = 0.80, b = 0.80, a = 1 },
        protein = { r = 0.76, g = 0.60, b = 0.94, a = 1 } }
    AutoMindful = { FoodHover = { readable = function() return readable end, hues = hues } }
    f.mods = { "SecondNature" }
    package.loaded["AutoMindful/Options"] = { foodHover = function() return mode end, foodTooltip = function() return "below" end }
    package.loaded["AutoMindful/Diet"] = {
        goal = function() return "lowcarb" end, fit = function() return -0.5 end,
    }
    -- 50 x 4, 20 x 9, 30 x 4 = 500 macro kcal; 40%, 36%, 24%.
    local input = { calories = 600, carbs = 50, fat = 20, protein = 30, hunger = 0.25,
        share = { carbs = 0.40, fat = 0.36, protein = 0.24 } }
    local live = { calories = 900, gainLine = 1000, lossLine = 0, carbs = 360, fat = 50, protein = 25 }
    package.loaded["AutoMindful/Nutrition"] = {
        food = function() return input end, read = function() return live end,
        rules = { calories = { low = -2200, high = 3700 }, protein = { bonus = 50, bonusTop = 300, penalty = -300 },
            gain = { rich = 400 } },
    }
    local c = model(meal)
    local preview = F.secondNatureFood(meal, { chr = f.chr })
    assert(preview.labelled == false and preview.hues == hues)
    assert(not row(c, "Calories", "Nutrition"))
    reads(c, "Stored energy", "900 to 1500 kcal")
    reads(c, "Weight", "Starts gaining", "warn")
    reads(c, "Strength XP", "Reaches the protein bonus", "good")
    -- FoodHover.foodLines: an unreadable label gets the grams, and the energy strip in each macro's hue.
    local carbs = reads(c, "Carbohydrates (Second Nature)", "50 g", "warn", "Macronutrients")
    local fat = reads(c, "Fat (Second Nature)", "20 g", nil, "Macronutrients")
    local protein = reads(c, "Protein (Second Nature)", "30 g", "good", "Macronutrients")
    assert(near(carbs.bar.value, 0.40) and carbs.bar.tone == hues.carbs)
    assert(near(fat.bar.value, 0.36) and fat.bar.tone == hues.fat)
    assert(near(protein.bar.value, 0.24) and protein.bar.tone == hues.protein)
    assert(not row(c, "Carbohydrates", "Macronutrients") and not row(c, "Fat", "Macronutrients"))
    reads(c, "Diet goal", "Works against low carb", "warn")
    reads(c, "Calories per hunger point", "24 kcal")

    live.calories, live.protein, live.proteinEffect = 3600, -310, "penalty"
    meal.hasTag = function(_, tag) return tag == ItemTag.HIDE_HUNGER_CHANGE end
    c = model(meal)
    reads(c, "Stored energy", "3600 to 3700 kcal")
    reads(c, "Strength XP", "Ends the low-protein penalty")
    assert(not row(c, "Calories per hunger point"))
    meal.hasTag = function() return false end
    mode = "label"
    assert(not row(model(meal), "Stored energy"))
    meal.isPackaged = function() return true end
    readable = true
    assert(F.secondNatureFood(meal, { chr = f.chr }).labelled == true)
    -- A readable label prints the grams itself, so Second Nature says the share of energy.
    c = model(meal)
    reads(c, "Carbohydrates (Second Nature)", "40% of energy", "warn", "Macronutrients")
    reads(c, "Fat (Second Nature)", "36% of energy", nil, "Macronutrients")
    -- The protein bonus no longer applies (the live protein is far below it), so no colour.
    reads(c, "Protein (Second Nature)", "24% of energy", nil, "Macronutrients")
    assert(near(row(c, "Fat (Second Nature)").bar.value, 0.36))
    -- Without a share Second Nature has only the grams, and no strip.
    input.share = nil
    c = model(meal)
    carbs = reads(c, "Carbohydrates (Second Nature)", "50 g", "warn", "Macronutrients")
    assert(carbs.bar == nil)
    mode = "off"
    assert(not row(model(meal), "Stored energy"))
end)

test("equal food comparisons keep the same Shift rule as the other card rows", function()
    local a = food({ getDisplayName = "Apple", getHungerChange = -0.2, getAge = 1, getOffAge = 2, getOffAgeMax = 4 })
    local b = food({ getDisplayName = "Apple", getHungerChange = -0.2, getAge = 0, getOffAge = 2, getOffAgeMax = 4 })
    local c = Stats.card(a, f.chr, { against = b })
    assert(c.folded > 0 and not row(c, "Hunger"))
    assert(reads(c, "Stale in", "1 day").delta == "-1 day", "one day less before going stale")
    reads(Stats.card(a, f.chr, { against = b, all = true }), "Hunger", "-20")
    b.getHungerChange = function() return -0.24 end
    c = Stats.card(a, f.chr, { against = b })
    assert(reads(c, "Hunger", "-20").delta == "+4", "-20 minus -24 is four hunger points")
end)

print(count .. " food card cases passed")
