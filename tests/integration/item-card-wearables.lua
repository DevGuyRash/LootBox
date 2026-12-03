-- Item cards drawn on inventory tooltips, with the game objects doubled.
if package then package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path end
next = nil

local f
local function list(values)
    return { size = function() return #values end, get = function(_, index) return values[index + 1] end }
end
local function obj(classes, fields)
    local o = { classes = {} }
    for _, class in ipairs(classes) do o.classes[class] = true end
    for key, value in pairs(fields or {}) do
        if type(value) == "function" then o[key] = value else o[key] = function() return value end end
    end
    return o
end
function instanceof(object, class) return type(object) == "table" and object.classes ~= nil and object.classes[class] == true end
function getTimestampMs() return f.now end
function getTextOrNull() return nil end
function getSpecificPlayer() return f.chr end
function getItemNameFromFullType(fullType) assert(type(fullType) == "string" and fullType:find(".", 1, true), "fullType must contain \".\" i.e. module.type"); return f.names[fullType] end
function getCore() return { getScreenWidth = function() return 1400 end, getScreenHeight = function() return 900 end } end
function getGameTime() return { getMinutesPerDay = function() return 60 end } end
function getScriptManager() return { getItem = function(_, name) return f.scripts[name] end } end
function getDebug() return f.debug end
function getDebugOptions() return { getBoolean = function(_, key) return key == "Tooltip.Info" and f.tooltipInfo end } end
function isKeyDown(key) return key == Keyboard.KEY_LSHIFT and f.shift end
Keyboard = { KEY_LSHIFT = 42, KEY_RSHIFT = 54 }
ItemBodyLocation = { SHOES = "base:shoes" }
ItemTag = setmetatable({}, { __index = function(_, name) return name end })
BloodBodyPartType = { Torso_Upper = "Torso_Upper" }
-- Default sandbox impact, defines.lua's FoodSicknessDecrease and the cap
-- from FliesSound. BodyDamage subtracts five before applying the rate.
local function corpseRate(count) return math.max(0, math.min(count, 25) - 5) * (0.0015 * 0.07) end
BodyDamage = { getSicknessFromCorpsesRate = corpseRate }
package.loaded["LootBox/Log"] = { guard = function(_, run, ...) return run(...) end }
-- These cases look at the card beside the tooltip, where unchanged rows fold until Shift.
package.loaded["LootBox/App"] = { preference = function(key) return key ~= "itemCardOnly" end }
package.loaded["LootBox/UIKit"] = {
    LINE = 10, FONT = "small", colors = setmetatable({}, { __index = function()
        return { r = 1, g = 1, b = 1, a = 1 }
    end }),
    width = function(text) return #text * 6 end,
    fit = function(text) return text end,
    wrap = function(text) return { text } end,
}
local Card = require "LootBox/ItemCard"

local function fixture()
    f = { now = 100000, worn = {}, corpses = 0, names = {}, scripts = {} }
    f.chr = {
        getPrimaryHandItem = function() return nil end,
        getSecondaryHandItem = function() return nil end,
        getWornItems = function() return list(f.worn) end,
        getWornItem = function(_, location)
            for _, worn in ipairs(f.worn) do if worn.getLocation() == location then return worn.getItem() end end
        end,
        getBodyLocationGroup = function() return {
            isMultiItem = function() return false end,
            isExclusive = function(_, a, b)
                return (a == "base:jacket" and b == "base:jacket_hat") or (a == ItemBodyLocation.SHOES and b == "base:socks")
                    or (a == "base:socks" and b == ItemBodyLocation.SHOES)
            end,
        } end,
        getBodyDamage = function() return { GetBaseCorpseSickness = function() return corpseRate(f.corpses) end } end,
    }
    Card.forget()
end
local function wear(item, location)
    f.worn[#f.worn + 1] = { getItem = function() return item end, getLocation = function() return location or item:getBodyLocation() end }
end
local function clothing(fields)
    return obj({ "InventoryItem", "Clothing" }, fields)
end
local function tags(...)
    local marked = {}
    for _, tag in ipairs({ ... }) do marked[tag] = true end
    return function(_, tag) return marked[tag] == true end
end
local function hover(item)
    local tip = { item = item, width = 200, height = 100, backgroundColor = { r = 0, g = 0, b = 0, a = 0.8 },
        borderColor = { r = 1, g = 1, b = 1, a = 1 } }
    local drawn = {}
    function tip:isVisible() return true end
    function tip:getAbsoluteX() return 100 end
    function tip:getAbsoluteY() return 100 end
    function tip:drawRect() end
    function tip:drawRectBorder() end
    function tip:drawText(text) drawn[text] = true end
    tip.drawTextRight = tip.drawText
    Card.show(tip, 0)
    return drawn
end
local function row(item, label)
    local model = Card.model(item, 0)
    for _, group in ipairs(model and model.groups or {}) do
        for _, entry in ipairs(group.rows) do
            if entry.label == label then return entry, group.name end
        end
    end
end
local function expect(item, label, value)
    local entry, group = row(item, label)
    assert(entry and entry.text == value, label .. " expected " .. value .. ", got " .. (entry and entry.text or "no row"))
    return entry, group
end
local passed = 0
local function test(name, run)
    fixture()
    run()
    passed = passed + 1
    print("PASS " .. name)
end

test("garment ratings appear beside layered body protection and unchanged rows fold", function()
    local torso = BloodBodyPartType.Torso_Upper
    local function jacket(location, ratings, bite, scratch)
        return clothing { getDisplayName = location, getBodyLocation = location, getCoveredParts = list({ torso }),
            getBiteDefense = ratings[1], getScratchDefense = ratings[2], getBulletDefense = ratings[3],
            getDefForPart = function(_, part, bites)
                if part == torso then return bites and bite or scratch end
                return 0
            end,
            getCondition = 8, getConditionMax = 10, getInsulation = 0.375, getWindresistance = 0, getWaterResistance = 0 }
    end
    wear(jacket("base:jacket_hat", { 20, 50, 15 }, 20, 50))
    wear(jacket("base:shirt", { 10, 20, 0 }, 10, 20))
    local coat = jacket("base:jacket", { 45.8, 50, 0 }, 35, 40)
    local drawn = hover(coat)
    -- The old jacket comes off. The shirt stays, so the torso now has
    -- 20 + 10 / 50 + 20 and would have 35 + 10 / 40 + 20 after the swap.
    assert(drawn["Garment protection"] and drawn["45%"] and drawn["Upper torso"] and drawn["45 / 60"])
    local bite, group = expect(coat, "Bite defense", "45%")
    assert(group == "Garment protection" and bite.delta == "+25%" and bite.tone == "good")
    assert(expect(coat, "Bullet defense", "0%").delta == "-15%")
    assert(expect(coat, "Upper torso", "45 / 60").delta == "+15 / -10")
    assert(not drawn["Scratch defense"] and not drawn["Condition"] and not drawn["Wind resistance"])
    f.shift = true
    drawn = hover(coat)
    assert(drawn["8/10"] and drawn["38%"] and drawn["0%"])
    expect(coat, "Scratch defense", "50%")
    assert(not row(coat, "Wind resistance") and not row(coat, "Water resistance"))
end)

test("footwear shows live state, signed speed and stomp power, and only applicable zeroes", function()
    local boots = clothing { getDisplayName = "Army Boots", getBodyLocation = ItemBodyLocation.SHOES,
        getRunSpeedModifier = 0.9, getCombatSpeedModifier = 1.04, getStompPower = 2.5,
        getVisionModifier = 0.75, getHearingModifier = 0.6, getBloodLevel = 25.2,
        getDirtiness = 36, getWetness = 70, getHolesNumber = 2, getCondition = 19, getConditionMax = 30 }
    expect(boots, "Stomp power", "250%")
    local drawn = hover(boots)
    assert(drawn["-10%"] and drawn["+4%"] and drawn["250%"] and drawn["Holes"])
    assert(drawn["25/100"] and drawn["36/100"] and drawn["70/100"])
    expect(boots, "Vision impairment", "25%")
    expect(boots, "Hearing impairment", "40%")
    expect(boots, "Holes", "2")
    assert(not drawn["bloodLevel"])
    f.debug, f.tooltipInfo, f.shift = true, true, true
    expect(boots, "bloodLevel", "26")

    local plain = clothing { getBodyLocation = "base:shirt", getStompPower = 1, getHolesNumber = 0,
        getRunSpeedModifier = 1, getCombatSpeedModifier = 1, getVisionModifier = 1, getHearingModifier = 1,
        getBloodLevel = 0, getDirtiness = 0, getWetness = 0, getInsulation = 0 }
    drawn = hover(plain)
    assert(drawn["0%"] and not drawn["Run speed"] and not drawn["Combat speed"] and not drawn["Stomp power"])
    assert(not drawn["Holes"] and not drawn["Bloody"] and not drawn["Dirty"] and not drawn["Wet"])
    -- A plain pair of shoes says what it stomps with too: CombatManager reads the SHOES slot.
    local wraps = clothing { getBodyLocation = ItemBodyLocation.SHOES, getStompPower = 1 }
    expect(wraps, "Stomp power", "100%")
    -- With no shoes worn CombatManager stomps at half power, so the boots add 250 - 50 = 200 points.
    local barefoot = expect(boots, "Stomp power", "250%")
    assert(barefoot.delta == "+200%", "barefoot stomp change " .. tostring(barefoot.delta))
    -- Socks a mod makes exclusive with shoes come off too, but CombatManager reads the empty SHOES slot.
    local socks = clothing { getBodyLocation = "base:socks", getStompPower = 1 }
    wear(socks)
    f.now = f.now + 500
    local overSocks = expect(boots, "Stomp power", "250%")
    assert(overSocks.delta == "+200%", "stomp over socks " .. tostring(overSocks.delta))
    -- Set against something that is not a shoe, the boots still face the shoes in the SHOES slot: 250 - 100.
    local Stats = require "LootBox/ItemStats"
    f.worn = {}
    wear(wraps)
    local function stompRow(model)
        for _, group in ipairs(model.groups) do for _, r in ipairs(group.rows) do if r.label == "Stomp power" then return r end end end
    end
    local againstHat = stompRow(Stats.card(boots, f.chr, { against = clothing { getBodyLocation = "base:hat" } }))
    assert(againstHat and againstHat.delta == "+150%", "against a hat " .. tostring(againstHat and againstHat.delta))
    f.worn, f.now = {}, f.now + 500
    -- Wraps put on over the boots lose the stomp: 100% against 250%.
    wear(boots)
    local change = expect(wraps, "Stomp power", "100%")
    assert(change.delta == "-150%", "stomp change " .. tostring(change.delta))
end)

test("cosmetic garments and zero wind and water follow the game's tooltip", function()
    local glasses = clothing { isCosmetic = true, getCondition = 10, getConditionMax = 10,
        getInsulation = 0.125, getWindresistance = 0, getWaterResistance = 0, getVisionModifier = 0.75 }
    assert(not row(glasses, "Condition") and not row(glasses, "Insulation"))
    assert(not row(glasses, "Wind resistance") and not row(glasses, "Water resistance"))
    -- A worn cosmetic shows its condition, and so does one the script marks.
    local worn = clothing { isCosmetic = true, getCondition = 6, getConditionMax = 10 }
    expect(worn, "Condition", "6/10")
    local marked = clothing { isCosmetic = true, getCondition = 10, getConditionMax = 10, hasTag = tags("SHOW_CONDITION") }
    expect(marked, "Condition", "10/10")
    -- Ordinary clothing shows its insulation even at nothing, and wind and water only above it.
    local shirt = clothing { getInsulation = 0.125, getWindresistance = 0, getWaterResistance = 0.5, getVisionModifier = 0.75 }
    expect(shirt, "Insulation", "13%")
    expect(shirt, "Water resistance", "50%")
    assert(not row(shirt, "Wind resistance"))
    local bare = clothing { getInsulation = 0, getWindresistance = 0.25, getVisionModifier = 0.75 }
    expect(bare, "Insulation", "0%")
    expect(bare, "Wind resistance", "25%")
end)

test("a rating and its change are written by the same rule", function()
    local function vest(insulation)
        return clothing { getBodyLocation = "base:jacket", getInsulation = insulation, getCondition = 10, getConditionMax = 10 }
    end
    wear(vest(0.25))
    -- 37.5 and 25 are 38% and 25% (a tie goes up); the change is 12.5, which the same rule writes as 13%.
    local row = expect(vest(0.375), "Insulation", "38%")
    assert(row.delta == "+13%", tostring(row.delta))
end)

test("a bag uses effective capacity and its own fluid-inclusive load, and previews direct contents", function()
    local function content(name, display)
        return obj({ "InventoryItem" }, { getName = name, getDisplayName = display or name })
    end
    local inside = obj({}, { getItems = list({
        content("Hammer"), content("Saw"), content("Water Bottle"), content("Bandage"), content("Pen"),
        content("Rope"), content("Hammer"), content("Inhaler (Empty)", "Inhaler"), content("Inhaler"),
    }), getContentsWeight = 4 })
    local script = obj({}, { getLoadedScriptBodies = list({
        "base/container.txt", "item Bag_Schoolbag { RunSpeedModifier = 0.97, CombatSpeedModifier = 0.95f, }",
        "override/container.txt", "item Bag_Schoolbag { /* CombatSpeedModifier = 0.2, */ runspeedmodifier = 0.9, "
            .. "component FluidContainer { Capacity = 6, RunSpeedModifier = 0.5, } }",
    }) })
    local pack = obj({ "InventoryItem", "InventoryContainer" }, { getDisplayName = "School Bag",
        getCapacity = 18, getEffectiveCapacity = function(_, chr) assert(chr == f.chr); return 20 end,
        getItemContainer = inside, getInventory = inside, getContentsWeight = 10, getScriptItem = script,
        getBloodClothingType = list({ "Bag" }), getBloodLevel = 0.45 })
    local drawn = hover(pack)
    -- The outer weight includes 6 units of fluid. A -10% script penalty
    -- times (1 + 10 / 20 / 2) is -12.5%, written -13%. Combat has no fill term.
    assert(drawn["-13%"] and drawn["-5%"] and drawn["45%"])
    expect(pack, "Your capacity", "20")
    expect(pack, "Base capacity", "18")
    local contents = row(pack, "Contents")
    assert(contents.items[1].text == "Inhaler" and contents.items[2].text == "Inhaler (Empty)" and contents.items[3].text == "Hammer")
    assert(drawn["+3 more"] and not drawn["Water Bottle"])
    f.shift = true
    drawn = hover(pack)
    assert(drawn["Water Bottle"] and drawn["Saw"] and not drawn["+3 more"])
    assert(#row(pack, "Contents").items == 8)
end)

test("a replacement bag folds the same contents and shows a changed preview", function()
    local function bag(name, contents)
        local item = obj({ "InventoryItem" }, { getName = contents })
        local inside = obj({}, { getItems = list({ item }) })
        return obj({ "InventoryItem", "InventoryContainer" }, { getDisplayName = name,
            getCapacity = 15, getEffectiveCapacity = 15, canBeEquipped = "base:back", getItemContainer = inside })
    end
    wear(bag("School Bag", "Hammer"), "base:back")
    local same = bag("Duffel Bag", "Hammer")
    local drawn = hover(same)
    assert(drawn["vs School Bag"] and not drawn["Contents"] and not drawn["Hammer"])
    f.shift = true
    drawn = hover(same)
    assert(drawn["Contents"] and drawn["Hammer"])
    f.shift = false
    drawn = hover(bag("Duffel Bag", "Saw"))
    assert(drawn["Contents"] and drawn["Saw"])
end)

test("fitted filter charge, remaining life and corpse count refresh without draining the filter", function()
    f.names["Base.GasmaskFilter"] = "Gas Mask Filter"
    f.scripts["Base.GasmaskFilter"] = obj({}, { getUseDelta = 0.01 })
    local charge = 0.01
    local mask = clothing { getDisplayName = "Gas Mask", hasTag = tags("GAS_MASK"), hasFilter = true,
        getFilterType = "Base.GasmaskFilter", getUsedDelta = function() return charge end,
        getCorpseSicknessDefense = function() return charge > 0 and 100 or 25 end }
    f.corpses = 8
    local drawn = hover(mask)
    -- (8 - 5) x 0.0015 x 0.07 = 0.000315 base sickness. Each game minute
    -- drains 0.000315 x 0.3 x 0.01 x 120 = 0.0001134. 0.01 lasts 88.18 min.
    assert(drawn["Gas Mask Filter"] and drawn["1%"] and drawn["1h 28m (8 corpses)"])
    expect(mask, "Corpse sickness defense", "100%")
    f.corpses, f.now = 5, f.now + 500
    assert(hover(mask)["Not draining from corpses"])
    f.corpses, f.now = 8, f.now + 500
    charge = 0
    expect(mask, "Filter charge", "0%")
    expect(mask, "Filter life if worn", "0 min (8 corpses)")
    expect(mask, "Corpse sickness defense", "25%")
    f.corpses, f.now = 32, f.now + 500
    charge = 0.04
    -- The game caps the rate at 25 bodies: 0.04 / 0.000756 = 52.91 min.
    assert(hover(mask)["52 min (25+ corpses)"])
    -- The same duration reads as every other: 0.1701 / 0.0001134 is 1500 minutes, a day and an hour.
    charge, f.corpses, f.now = 0.1701, 8, f.now + 500
    assert(hover(mask)["1d 1h (8 corpses)"])
    charge = 0.04
    function mask:getCorpseSicknessDefense() return 0 end
    f.now = f.now + 500
    expect(mask, "Filter", "Gas Mask Filter")
    expect(mask, "Filter charge", "4%")
    assert(not row(mask, "Filter life if worn") and not row(mask, "Corpse sickness defense"))
end)

test("breathing gear distinguishes a missing fitting from an installed empty tank", function()
    local mask = clothing { hasTag = tags("RESPIRATOR_NO_FILTER"), getUsedDelta = 0 }
    local empty = clothing { hasTag = tags("SCBANO_TANK"), getUsedDelta = 0 }
    f.names["Base.SCBATank"] = "SCBA Air Tank"
    local tank = clothing { hasTag = tags("SCBA"), hasTank = true, getTankType = "Base.SCBATank", getUsedDelta = 0 }
    assert(hover(mask)["No filter"] and expect(mask, "Filter", "No filter").valueTone == "bad")
    assert(not row(mask, "Filter charge") and not row(mask, "Filter life if worn"))
    assert(hover(empty)["No tank"] and not row(empty, "Tank charge"))
    assert(hover(tank)["SCBA Air Tank"])
    expect(tank, "Tank charge", "0%")
    assert(not row(tank, "Filter life if worn"))
end)

test("a pillow is worth five points of rest quality on a bed", function()
    local cushion = obj({ "InventoryItem" }, { getDisplayName = "Crafted Pillow", hasTag = tags("PILLOW") })
    -- Average bed recovery rises from 1.00 to 1.05 in updateStats_Sleeping.
    assert(hover(cushion)["+5% in bed"])
    assert(expect(cushion, "Rest quality", "+5% in bed").valueTone == "good")
end)

print("PASS item-card-wearables (" .. passed .. " cases)")
