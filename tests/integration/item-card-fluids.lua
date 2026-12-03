-- The real card reads game-shaped doubles. Values come from the installed
-- fluid scripts, FluidContainer, IsoGameCharacter, BodyDamage and GameTime.
if package then package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path end
next = nil

local f
local function list(values)
    return { size = function() return #values end, get = function(_, index) return values[index + 1] end }
end
function getTimestampMs() return f.now end
function getTextOrNull(key) return f and f.words and f.words[key] or nil end
function getText(key) return key end
function getSpecificPlayer(index) if index == 0 then return f.chr end end
function getCore()
    return { getScreenWidth = function() return 1000 end, getScreenHeight = function() return 800 end,
        getDebug = function() return f.debug end }
end
function getSandboxOptions()
    return {
        getDayLengthMinutes = function() return 60 end, -- the game counts from GameTime, which the tests move on their own
        getOptionByName = function(_, name)
            if name == "EnableTaintedWaterText" then return { getValue = function() return f.revealTaint end } end
        end,
    }
end
function isKeyDown() return false end
function getGameTime() return { getMinutesPerDay = function() return f.day end } end
Keyboard = { KEY_LSHIFT = 42, KEY_RSHIFT = 54 }
CharacterTrait = { IRON_GUT = "IronGut", WEAK_STOMACH = "WeakStomach" }
CharacterStat = { HUNGER = "Hunger", INTOXICATION = "Intoxication" }
FluidType = { Water = "Water", TaintedWater = "TaintedWater", Bleach = "Bleach" }
function instanceof(object, class)
    return type(object) == "table" and object.classes ~= nil and object.classes[class] == true
end
package.loaded["LootBox/Log"] = { guard = function(_, run, ...) return run(...) end }
package.loaded["LootBox/App"] = { preference = function() return true end }
package.loaded["LootBox/UIKit"] = {
    LINE = 10, FONT = "small",
    colors = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, a = 1 } end }),
    width = function(s) return #tostring(s) * 6 end,
    fit = function(s) return s end,
    wrap = function(s) return { s } end,
}

local function obj(classes, fields)
    local o = { classes = {} }
    for _, class in ipairs(classes) do o.classes[class] = true end
    for key, value in pairs(fields) do
        if type(value) == "function" then o[key] = value else o[key] = function() return value end end
    end
    return o
end

local function color(r, g, b) return obj({}, { getR = r, getG = g, getB = b }) end
local function category(name) return obj({}, { getName = name }) end
local beverage, alcoholic = category("Beverage"), category("Alcoholic")
FluidCategory = { getList = function() return list({ beverage, alcoholic }) end }

local function liquid(kind, name, shade, poisonous)
    return obj({}, { getFluidType = kind, getTranslatedName = name, getColor = shade, isPoisonous = poisonous == true,
        isCategory = function(_, cat) return cat == beverage or kind == "Beer" and cat == alcoholic end })
end

local function vessel(capacity, amount, parts, props, opts)
    opts = opts or {}
    local properties = obj({}, props)
    local container = obj({}, {
        getAmount = amount, getCapacity = capacity, isEmpty = amount == 0, getProperties = properties,
        getColor = opts.color or color(0.4, 0.5, 0.9),
        isTainted = opts.tainted == true, isPoisonous = opts.poisonous == true,
        isTaintedStatusKnown = function() return opts.known == true and f.revealTaint or opts.primary == FluidType.Bleach end,
        isPrimaryFluidType = function(_, kind) return opts.primary == kind end,
        getPoisonEffect = function()
            return setmetatable(obj({}, { getLevel = opts.level or 0 }), { __tostring = function() return "Medium" end })
        end,
        createFluidSample = function()
            f.samples = f.samples + 1
            return obj({}, {
                size = #parts,
                getFluid = function(_, i) return parts[i + 1][1] end,
                getPercentage = function(_, i) return parts[i + 1][2] end,
                release = function() f.released = f.released + 1 end,
            })
        end,
    })
    local fields = { getDisplayName = "Water bottle", getFullType = "Base.WaterBottle" }
    if opts.world then
        fields.getWorldItem = obj({ "IsoWorldInventoryObject" }, { getFluidContainer = container })
        fields.getFluidContainerFromSelfOrWorldItem = function(self) return self:getWorldItem():getFluidContainer() end
    else
        fields.getFluidContainerFromSelfOrWorldItem = container
        fields.getFluidContainer = container
    end
    return obj({ "InventoryItem" }, fields)
end

local function pills(kind, fields)
    fields = fields or {}
    fields.getType, fields.getFullType, fields.getDisplayName = kind, "Base." .. kind, kind
    fields.getCurrentUses, fields.getMaxUses = 3, 10
    return obj({ "InventoryItem", "DrainableComboItem" }, fields)
end

local Card = require "LootBox/ItemCard"
local Stats = require "LootBox/ItemStats"
local function fixture()
    f = { now = 100, day = 60, hunger = 0, drunk = 0, samples = 0, released = 0 }
    f.chr = obj({}, {
        hasTrait = function(_, trait) return f.trait == trait end,
        getPrimaryHandItem = function() return nil end,
        getSecondaryHandItem = function() return nil end,
        getDepressEffect = function() return f.depress or 0 end,
        getSleepingPillsTaken = function() return f.taken or 0 end,
        isGodMod = function() return f.god == true end,
        getBodyDamage = obj({}, { getOverallBodyHealth = function() return f.health or 100 end, getDrunkIncreaseValue = 400, getInfectionGrowthRate = function() return f.growth or 0.001 end }),
        getStats = obj({}, { get = function(_, stat)
            if stat == "Hunger" then return f.hunger end
            if stat == "Intoxication" then return f.drunk end
            error("Unknown stat " .. tostring(stat))
        end }),
    })
    Card.forget()
end

local function row(model, groupName, label)
    for _, group in ipairs(model.groups) do
        if group.name == groupName then
            for _, r in ipairs(group.rows) do if r.label == label then return r end end
        end
    end
end
local function expect(model, group, label, value, tone)
    local r = assert(row(model, group, label), "Missing " .. label)
    assert(r.text == value, label .. " displayed " .. r.text .. ", expected " .. value)
    if tone then assert(r.valueTone == tone, label .. " has the wrong colour") end
    return r
end
local function tooltip(item)
    local tip = { item = item, width = 200, height = 100, texts = {}, rects = {},
        backgroundColor = { r = 0, g = 0, b = 0, a = 0.8 }, borderColor = { r = 1, g = 1, b = 1, a = 1 } }
    function tip:isVisible() return true end
    function tip:getAbsoluteX() return 100 end
    function tip:getAbsoluteY() return 100 end
    function tip:drawRect(x, y, w, h, a, r, g, b) self.rects[#self.rects + 1] = { w = w, h = h, a = a, r = r, g = g, b = b } end
    function tip:drawRectBorder() end
    function tip:drawText(s, x, y, r, g, b) self.texts[s] = { r = r, g = g, b = b } end
    tip.drawTextRight = tip.drawText
    return tip
end

local passed = 0
local function test(name, run)
    fixture()
    run()
    passed = passed + 1
    print("PASS " .. name)
end

test("the hover draws a world vessel's translated mixture shares and live colours", function()
    local milk = liquid("CowMilk", "Cow's Milk", color(1, 1, 1))
    local liqueur = liquid("CoffeeLiqueur", "Coffee Liqueur", color(0, 0, 0))
    -- Half-litre of drink in a one-litre bottle. The sample contains 0.3 L
    -- black coffee liqueur and 0.2 L white milk, so the live blend is 40% white.
    local item = vessel(1, 0.5, { { milk, 0.4 }, { liqueur, 0.6 } }, {},
        { world = true, color = color(0.4, 0.4, 0.4) })
    local tip = tooltip(item)
    Card.show(tip, 0)
    assert(tip.texts["0.5 / 1 L"])
    local dark = assert(tip.texts["Coffee Liqueur 60%"])
    assert(dark.r >= 0.5 and dark.r == dark.g and dark.g == dark.b, "Black fluid text must be visible")
    assert(tip.texts["Cow's Milk 40%"].r == 1)
    local fill
    for index, rect in ipairs(tip.rects) do
        if rect.h == Card.BAR and rect.r == 0.4 and rect.g == 0.4 and rect.b == 0.4 then
            assert(rect.w * 2 == tip.rects[index - 1].w)
            fill = rect
        end
    end
    assert(fill and f.samples == 1 and f.released == 1)
end)

test("the model reports full-fill effects, nutrients and base versus hunger-adjusted intoxication", function()
    local beer = liquid("Beer", "Beer", color(1, 0.8, 0))
    local milk = liquid("CowMilk", "Cow's Milk", color(1, 1, 1))
    local coffee = liquid("Coffee", "Coffee", color(0.6, 0.3, 0.2))
    -- 0.4 L beer + 0.2 L milk + 0.2 L coffee. From the scripts per litre:
    -- thirst -8 -10 -6, hunger -4 -10 -2, fatigue -2, stress -4,
    -- unhappiness -4 -10, kcal 200 +123 +2, carbs 14.4 +9.2,
    -- protein 1.6 +6.6 +0.2, fat 4.4, alcohol 0.4 x 0.05 = 0.02.
    local item = vessel(1, 0.8, { { beer, 0.5 }, { milk, 0.25 }, { coffee, 0.25 } },
        { getThirstChange = -0.24, getHungerChange = -0.16, getFatigueChange = -0.02, getStressChange = -0.04,
            getUnhappyChange = -14, getCalories = 325, getCarbohydrates = 23.6, getProteins = 8.4,
            getLipids = 4.4, getAlcohol = 0.02, hasProperties = true })
    f.hunger = 0.85
    local model = Stats.card(item, f.chr)
    for label, value in pairs({ Thirst = "-24%", Hunger = "-16%", Fatigue = "-2%", Stress = "-4%", Unhappiness = "-14%" }) do
        expect(model, "Current fill", label, value, "good")
    end
    for label, value in pairs({ Calories = "325 kcal", Carbohydrates = "23.6 g", Proteins = "8.4 g", Fat = "4.4 g" }) do
        expect(model, "Current fill", label, value)
    end
    -- The game applies hunger first. 0.85 - 0.16 = 0.69. The base 0.02 x
    -- 400 = 8 grows by 25%. At 0.99 - 0.16 = 0.83 it grows by 10% instead.
    expect(model, "Current fill", "Intoxication (base)", "8%", "bad")
    expect(model, "Current fill", "Intoxication (all at once)", "10%", "bad")
    f.hunger = 0.99
    expect(Stats.card(item, f.chr), "Current fill", "Intoxication (all at once)", "8.8%", "bad")
    f.hunger = 0.75
    assert(not row(Stats.card(item, f.chr), "Current fill", "Intoxication (all at once)"))
    -- Stock debug scales the alcohol by volume: 0.02 L / 0.8 L = 2.5%
    -- truncated to 2%. The categories are sorted and deduplicated.
    assert(not row(model, "Current fill (debug)", "Alcohol by volume"))
    f.debug = true
    model = Stats.card(item, f.chr)
    expect(model, "Current fill (debug)", "Alcohol by volume", "2%")
    expect(model, "Current fill (debug)", "Categories", "Alcoholic, Beverage")
    -- FluidContainer.doToolTipProp: DecimalFormat("#.##") on the stored value.
    expect(model, "Current fill (debug)", "Thirst", "-0.24")
    expect(model, "Current fill (debug)", "Calories", "325")
    local fine = vessel(1, 0.8, { { beer, 1 } }, { getThirstChange = -0.2468, hasProperties = true })
    expect(Stats.card(fine, f.chr), "Current fill (debug)", "Thirst", "-0.25")
end)

test("debug alcohol by volume is cut to a whole number in float arithmetic and the poison effect names its amount", function()
    f.debug = true
    local beer = liquid("Beer", "Beer", color(1, 0.8, 0))
    -- FluidContainer.doToolTipProp (javap: fdiv, ldc 100.0f, fmul, f2i, i2f, then
    -- DecimalFormat "#.##" and a percent sign). Run in Java: 0.02375f / 0.5f x 100f
    -- is 4.75, which f2i cuts to 4, so the stock debug line reads "4%".
    local pint = vessel(1, 0.5, { { beer, 1 } }, { getAlcohol = 0.023749999701976776, hasProperties = true })
    expect(Stats.card(pint, f.chr), "Current fill (debug)", "Alcohol by volume", "4%")
    -- Run in Java: 0.00075f / 0.025f x 100f in floats is exactly 3.0 and reads 3.
    -- The same sum in doubles gives 2.9999999, which a double calculation would cut to 2.
    local shot = vessel(0.05, 0.02500000037252903, { { beer, 1 } }, { getAlcohol = 7.50000006519258e-4, hasProperties = true })
    expect(Stats.card(shot, f.chr), "Current fill (debug)", "Alcohol by volume", "3%")
    -- The poison effect belongs to the amount held: Fluid_Poison, Fluid_Effect, Fluid_Per, then the amount.
    local water = liquid(FluidType.Water, "Water", color(0.5, 0.8, 1))
    local poisoned = vessel(1, 0.5, { { water, 1 } }, { getPoison = 8, hasProperties = true },
        { poisonous = true, level = 2 })
    expect(Stats.card(poisoned, f.chr), "Current fill (debug)", "Poison effect of 500 mL", "Medium")
    assert(not row(Stats.card(poisoned, f.chr), "Current fill (debug)", "Poison effect"))
end)

test("the debug property lines repeat FluidContainer.DoTooltip's float steps before DecimalFormat #.##", function()
    f.debug = true
    local water = liquid(FluidType.Water, "Water", color(0.5, 0.8, 1))
    -- Run in Java (float amount 0.17f, property -0.085f): -0.085f / 1000f * (0.17f * 1000f) / 0.17f is
    -- just under -0.085, which "#.##" writes as -0.08; the stored value itself would round to -0.09.
    local plain = vessel(1, 0.17000000178813934, { { water, 1 } },
        { getThirstChange = -0.08500000089406967, hasProperties = true })
    expect(Stats.card(plain, f.chr), "Current fill (debug)", "Thirst", "-0.08")
    -- DecimalFormat rounds a tie to the even hundredth (run in Java: 0.125 reads 0.12, 0.375 reads 0.38) and
    -- writes a tiny negative as -0.
    local ties = vessel(1, 1, { { water, 1 } }, { getThirstChange = 0.125, getHungerChange = 0.375,
        getStressChange = -0.004000000189989805, getFatigueChange = 0.13500000536441803, hasProperties = true })
    local model = Stats.card(ties, f.chr)
    expect(model, "Current fill (debug)", "Thirst", "0.12")
    expect(model, "Current fill (debug)", "Hunger", "0.38")
    expect(model, "Current fill (debug)", "Stress", "-0")
    expect(model, "Current fill (debug)", "Fatigue", "0.14")
end)

test("under a litre the fill and the poison label read in whole millilitres as FluidUtil does", function()
    local water = liquid(FluidType.Water, "Water", color(0.5, 0.8, 1))
    -- FluidUtil.getFractionFormatted: the larger of the two under 1 L gives Math.round(x * 1000f) for each, one unit.
    expect(Stats.card(vessel(0.5, 0.125, { { water, 1 } }, {}), f.chr), "Liquid", "Holds", "125 / 500 mL")
    -- 0.0625 L is exactly 62.5 mL, which Math.round takes up to 63.
    expect(Stats.card(vessel(0.5, 0.0625, { { water, 1 } }, {}), f.chr), "Liquid", "Holds", "63 / 500 mL")
    -- From one litre up it is litres, to the places FluidUtil's DecimalFormat allows for the larger number
    -- ("#.##" from 1 L, "#.#" from 10 L, "#" from 1000 L), a tie going to the even digit.
    expect(Stats.card(vessel(1, 0.5, { { water, 1 } }, {}), f.chr), "Liquid", "Holds", "0.5 / 1 L")
    expect(Stats.card(vessel(20, 12.345, { { water, 1 } }, {}), f.chr), "Liquid", "Holds", "12.3 / 20 L")
    expect(Stats.card(vessel(1.5, 1.125, { { water, 1 } }, {}), f.chr), "Liquid", "Holds", "1.12 / 1.5 L")
    expect(Stats.card(vessel(1500, 1234.5, { { water, 1 } }, {}), f.chr), "Liquid", "Holds", "1234 / 1500 L")
    -- The poison effect names its amount through FluidUtil.getAmountFormatted: millilitres under one litre too.
    f.debug = true
    local poisoned = vessel(1, 0.0625, { { water, 1 } }, { getPoison = 8, hasProperties = true },
        { poisonous = true, level = 2 })
    expect(Stats.card(poisoned, f.chr), "Current fill (debug)", "Poison effect of 63 mL", "Medium")
    -- The unit is written as the translation has it: the Spanish one has no space, and
    -- FluidUtil appends it as it is ("63 / 500mL").
    f.words = { IGUI_Milliliter = "mL", IGUI_Liter = "L" }
    expect(Stats.card(vessel(0.5, 0.125, { { water, 1 } }, {}), f.chr), "Liquid", "Holds", "125 / 500mL")
    expect(Stats.card(vessel(1.5, 1.234, { { water, 1 } }, {}), f.chr), "Liquid", "Holds", "1.23 / 1.5L")
end)

test("empty vessels have only their capacity and a pour refreshes the card", function()
    local empty = vessel(20, 0, {}, {})
    local model = Stats.card(empty, f.chr)
    expect(model, "Liquid", "Holds", "0 / 20 L")
    assert(not row(model, "Liquid", "Contents") and f.samples == 0)
    local water = liquid(FluidType.Water, "Water", color(0.5, 0.8, 1))
    local filled = vessel(20, 10, { { water, 1 } }, { getThirstChange = -5 })
    local current = empty:getFluidContainer()
    empty.getFluidContainerFromSelfOrWorldItem = function() return current end
    expect(Card.model(empty, 0), "Liquid", "Holds", "0 / 20 L")
    current = filled:getFluidContainer()
    f.now = f.now + Card.CACHE_MS
    model = Card.model(empty, 0)
    expect(model, "Liquid", "Holds", "10 / 20 L")
    expect(model, "Liquid", "Contents", "Water")
    expect(model, "Current fill", "Thirst", "-500%", "good")
end)

test("tainted water stays hidden under the sandbox rule and poison reflects the drinker's traits", function()
    local water = liquid(FluidType.Water, "Water", color(0.5, 0.8, 1))
    local tainted = liquid(FluidType.TaintedWater, "Water", color(0.5, 0.8, 1), true)
    local item = vessel(2, 2, { { water, 0.5 }, { tainted, 0.5 } }, { getPoison = 8 },
        { tainted = true, poisonous = true, known = true, level = 2 })
    local hidden = Stats.card(item, f.chr)
    expect(hidden, "Liquid", "Contents", "Water")
    assert(not row(hidden, "Current fill", "Poison") and not row(hidden, "Liquid", "Warning"))
    f.revealTaint = true
    local visible = Stats.card(item, f.chr)
    expect(visible, "Liquid", "Warning", "Tainted", "bad")
    -- The game scales 8 by 0.75 before applying traits.
    expect(visible, "Current fill", "Poison", "6%", "bad")
    f.trait = CharacterTrait.IRON_GUT
    expect(Stats.card(item, f.chr), "Current fill", "Poison", "0%", "good")
    f.trait = CharacterTrait.WEAK_STOMACH
    expect(Stats.card(item, f.chr), "Current fill", "Poison", "7.2%", "bad")
    local dilute = vessel(2, 2, { { water, 0.99 }, { tainted, 0.01 } }, { getPoison = 0.16 },
        { tainted = true, poisonous = true })
    local diluteModel = Stats.card(dilute, f.chr)
    assert(not row(diluteModel, "Liquid", "Warning") and not row(diluteModel, "Current fill", "Poison"))
    local milk = liquid("CowMilk", "Cow's Milk", color(1, 1, 1))
    local mixture = vessel(4, 4, { { tainted, 0.25 }, { milk, 0.5 }, { water, 0.25 } }, {},
        { tainted = true, poisonous = true, known = true, level = 2 })
    expect(Stats.card(mixture, f.chr), "Liquid", "Contents", "Cow's Milk 50%, Water 25%, Water 25%")
    f.revealTaint = false
    expect(Stats.card(mixture, f.chr), "Liquid", "Contents", "Cow's Milk 50%, Water 50%")
end)

test("primary bleach stays visible and Iron Gut halves known non-bleach poison only", function()
    local water = liquid(FluidType.Water, "Water", color(0.5, 0.8, 1))
    local bleach = liquid(FluidType.Bleach, "Bleach", color(0.9, 0.9, 1), true)
    local pure = vessel(2, 1, { { bleach, 1 } }, { getPoison = 20 },
        { primary = FluidType.Bleach, poisonous = true, level = 2 })
    f.trait = CharacterTrait.IRON_GUT
    local model = Stats.card(pure, f.chr)
    expect(model, "Liquid", "Warning", "Tainted", "bad")
    expect(model, "Current fill", "Poison", "20%", "bad")
    -- The hazard warning is visible whatever the sandbox says. The
    -- numeric poison row follows isTaintedStatusKnown, which differs here.
    local mixed = vessel(2, 2, { { water, 0.8 }, { bleach, 0.2 } }, { getPoison = 8 },
        { primary = FluidType.Water, poisonous = true, known = true, level = 2 })
    model = Stats.card(mixed, f.chr)
    expect(model, "Liquid", "Warning", "Tainted", "bad")
    assert(not row(model, "Current fill", "Poison"))
    f.revealTaint = true
    expect(Stats.card(mixed, f.chr), "Current fill", "Poison", "4%", "bad")
    f.trait = CharacterTrait.WEAK_STOMACH
    expect(Stats.card(mixed, f.chr), "Current fill", "Poison", "16%", "bad")
end)

test("unchanged contents and drink effects fold until all rows are requested", function()
    local water = liquid(FluidType.Water, "Water", color(0.5, 0.8, 1))
    local a = vessel(1, 0.5, { { water, 1 } }, { getThirstChange = -0.25 })
    local b = vessel(1, 0.5, { { water, 1 } }, { getThirstChange = -0.25 })
    local folded = Stats.card(a, f.chr, { against = b })
    assert(folded.folded == 3 and not row(folded, "Liquid", "Contents"))
    local all = Stats.card(a, f.chr, { against = b, all = true })
    expect(all, "Liquid", "Contents", "Water")
    expect(all, "Current fill", "Thirst", "-25%")
    local bigger = vessel(2, 0.5, { { water, 1 } }, { getThirstChange = -0.25 })
    local holds = expect(Stats.card(a, f.chr, { against = bigger }), "Liquid", "Holds", "0.5 / 1 L")
    assert(holds.bar.value == 0.5 and holds.bar.other == 0.25)
end)

test("each pill describes one dose on the thirty-FPS clock", function()
    -- A 60-minute day means 75 thirty-FPS units per game minute. Pain lasts
    -- 5400 / 75 = 72 min and drops 0.023333333 x 75 = 1.75 points per minute.
    -- For the other three, 6600 / 75 = 88 min. The active rates are -45 panic,
    -- -2.25 unhappiness and +1.25 fatigue (0.0016667 x 0.1 x 75 x 100).
    for _, spec in ipairs({
        { "Pills", "1h 12m", "-1.75 Pain / game min" },
        { "PillsBeta", "1h 28m", "-45 Panic / game min" },
        { "PillsAntiDep", "1h 28m", "-2.25 Unhappiness / game min" },
        { "PillsSleepingTablets", "1h 28m", "+1.25 Fatigue / game min" },
    }) do
        local model = Stats.card(pills(spec[1]), f.chr)
        expect(model, "Medical", "Duration per dose", spec[2])
        expect(model, "Medical", "Effect per dose", spec[3])
    end
    local antiDep = pills("PillsAntiDep")
    -- 10000 / 75 = 133.333... minutes, floored as a countdown goes.
    expect(Stats.card(antiDep, f.chr), "Medical", "First dose takes effect in", "2h 13m")
    f.depress = 100
    assert(not row(Stats.card(antiDep, f.chr), "Medical", "First dose takes effect in"))
    f.day = 120
    local fastClock = Stats.card(pills("Pills"), f.chr)
    expect(fastClock, "Medical", "Duration per dose", "36 min")
    expect(fastClock, "Medical", "Effect per dose", "-3.5 Pain / game min")
    -- A seven-hour day: -0.023333333 x 1.25 x 420 = -12.25 a game minute, both places kept above 10.
    f.day = 420
    expect(Stats.card(pills("Pills"), f.chr), "Medical", "Effect per dose", "-12.25 Pain / game min")
end)

test("antibiotics hold fever on the infection clock and keep infection power visible", function()
    local item = obj({ "InventoryItem", "Food" }, { getFullType = "Base.Antibiotics", getReduceInfectionPower = 50 })
    local model = Stats.card(item, f.chr)
    -- 50 points / (0.001 x 120 x 60) = 6.944... game hours, or 6h 56m.
    expect(model, "Medical", "Duration per dose", "6h 56m")
    expect(model, "Medical", "Effect per dose", "Holds zombie fever")
    expect(model, "Medical", "Fights infection", "50")
    f.growth = 0.002
    -- At twice the growth rate the same dose lasts 208.333... game minutes.
    expect(Stats.card(item, f.chr), "Medical", "Duration per dose", "3h 28m")
end)

test("the card draws a medicine's dose rows", function()
    local tip = tooltip(pills("PillsSleepingTablets"))
    Card.show(tip, 0)
    assert(tip.texts["Duration per dose"] and tip.texts["+1.25 Fatigue / game min"])
    assert(not tip.texts["Details"], "No prose about the pills")
end)

test("a beta blocker's cut to incoming panic halves above 10 intoxication, as JustTookPill calls BetaBlockers", function()
    -- JustTookPill passes 0.30 to BetaBlockers, and 0.15 above 10 intoxication; it is a cut to the panic that comes in.
    expect(Stats.card(pills("PillsBeta"), f.chr), "Medical", "Cut to incoming panic", "30%")
    f.drunk = 10
    expect(Stats.card(pills("PillsBeta"), f.chr), "Medical", "Cut to incoming panic", "30%")
    f.drunk = 11
    expect(Stats.card(pills("PillsBeta"), f.chr), "Medical", "Cut to incoming panic", "15%")
    assert(not row(Stats.card(pills("Pills"), f.chr), "Medical", "Cut to incoming panic"))
end)

test("a sleeping tablet says what the next dose costs, and sleeping ends it and a beta blocker", function()
    -- BodyDamage.getDamageFromPills is a penalty that grows with the count (40 at 10, 80 at 11, 100 from 12), so a
    -- dose costs the rise in it. JustTookPill's count + 1 gets one more from setSleepingPillsTaken above 10 intoxication.
    local tablets = pills("PillsSleepingTablets")
    local function cost(taken, drunk, god)
        f.taken, f.drunk, f.god = taken, drunk, god
        local found = row(Stats.card(tablets, f.chr), "Medical", "Health cost of the next dose")
        return found and found.text
    end
    -- Sober: to the 10th is 40 from nothing, to the 11th is 80 - 40, to the 12th is 100 - 80, and after that nothing.
    for _, case in ipairs({ { 8, 0, nil }, { 9, 0, "40" }, { 10, 0, "40" }, { 11, 0, "20" }, { 12, 0, nil }, { 15, 0, nil } }) do
        assert(cost(case[1], case[2]) == case[3], "sober after " .. case[1] .. " is " .. tostring(cost(case[1], case[2])))
    end
    -- Above 10 intoxication a dose counts two: 7 -> 9 is nothing, 8 -> 10 is 40, 9 -> 11 is 80, 10 -> 12 is 100 - 40.
    for _, case in ipairs({ { 7, 11, nil }, { 8, 11, "40" }, { 9, 11, "80" }, { 10, 11, "60" }, { 11, 11, "20" } }) do
        assert(cost(case[1], case[2]) == case[3], "drunk after " .. case[1] .. " is " .. tostring(cost(case[1], case[2])))
    end
    assert(cost(9, 10) == "40" and cost(8, 10) == nil, "10 intoxication is not above 10")
    -- It never costs more than the health left.
    f.health = 30
    assert(cost(9, 11) == "30" and cost(10, 0) == "30")
    -- A lethal remainder is not written as nothing.
    f.health = 0.4
    assert(cost(9, 0) == "0.4", tostring(cost(9, 0)))
    -- Nor is a remainder under a hundredth.
    f.health = 0.00390625
    assert(cost(9, 0) == "< 0.01", tostring(cost(9, 0)))
    f.health = 0.0078125
    assert(cost(9, 0) == "0.01", tostring(cost(9, 0)))
    f.health = nil
    -- In god mode the setter resets the count to 0, so there is no cost to give.
    assert(cost(9, 0, true) == nil and cost(9, 11, true) == nil)
    f.taken, f.drunk, f.god = nil, nil, nil
    -- IsoGameCharacter.updateInternal zeroes sleepingTabletEffect and betaEffect while asleep, and nothing else here.
    expect(Stats.card(tablets, f.chr), "Medical", "Sleeping ends the effect", "Yes")
    expect(Stats.card(pills("PillsBeta"), f.chr), "Medical", "Sleeping ends the effect", "Yes")
    assert(not row(Stats.card(pills("Pills"), f.chr), "Medical", "Sleeping ends the effect"))
    assert(not row(Stats.card(pills("PillsAntiDep"), f.chr), "Medical", "Sleeping ends the effect"))
    assert(not row(Stats.card(pills("PillsBeta"), f.chr), "Medical", "Health cost of the next dose"))
end)

test("painkillers and antibiotics say the two things BodyDamage does with them", function()
    -- BodyDamage.update: while a painkiller's effect (painEffect) lasts, pain is not worked out from the wounds.
    expect(Stats.card(pills("Pills"), f.chr), "Medical", "Wound pain", "Not worked out while it lasts")
    assert(not row(Stats.card(pills("PillsBeta"), f.chr), "Medical", "Wound pain"))
    -- BodyDamage.JustAteFood sets (not adds) the infection-reduction power to the new dose's.
    local antibiotics = obj({ "InventoryItem", "Food" }, { getFullType = "Base.Antibiotics", getReduceInfectionPower = 50 })
    expect(Stats.card(antibiotics, f.chr), "Medical", "Another dose", "Replaces the power left")
    assert(not row(Stats.card(pills("Pills"), f.chr), "Medical", "Another dose"))
end)

test("caffeine tablets report an instant dose and intoxication halves fatigue relief", function()
    local caffeine = pills("PillsVitamins", { getFatigueChange = -0.04, getStressChange = 0.01 })
    f.drunk = 10
    local model = Stats.card(caffeine, f.chr)
    expect(model, "Medical", "Fatigue per dose", "-4%", "good")
    expect(model, "Medical", "Stress per dose", "+1%", "bad")
    assert(not row(model, "Medical", "Duration per dose"))
    f.drunk = 11
    expect(Stats.card(caffeine, f.chr), "Medical", "Fatigue per dose", "-2%", "good")
    -- One fatigue number: the generic row for the same getFatigueChange gives way to the dose row.
    for _, drunk in ipairs({ 0, 11 }) do
        f.drunk = drunk
        local model = Stats.card(caffeine, f.chr)
        for _, group in ipairs(model.groups) do
            for _, entry in ipairs(group.rows) do assert(entry.label ~= "Fatigue", "a second fatigue row in " .. group.name) end
        end
    end
end)

print("OK " .. passed .. " fluid and medicine item card tests")
