-- Reading and recorded media through the item card, with game and mod doubles.
if package then package.path = "Contents/mods/LootBox/42/media/lua/client/?.lua;" .. package.path end
next = nil

local f
local function list(values)
    return {
        size = function() return #values end,
        get = function(_, i) return values[i + 1] end,
        contains = function(_, value)
            for _, candidate in ipairs(values) do if candidate == value then return true end end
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

function instanceof(o, class) return type(o) == "table" and o.classes and o.classes[class] == true end
function getTextOrNull() return nil end
function getRecipeDisplayName(recipe) return f.recipeNames[recipe] or recipe end
function getSpecificPlayer(index) return f.players[index] end
function getActivatedMods() return list(f.mods) end
function getTimestampMs() return f.now end
function getGameTime() return obj({}, { getMinutesPerDay = f.day }) end
function getSandboxOptions()
    return { getOptionByName = function(_, name)
        if f.sandbox[name] ~= nil then return obj({}, { getValue = f.sandbox[name] }) end
    end }
end
function getCore()
    return obj({}, {
        getScreenWidth = 1000, getScreenHeight = 800,
        getGoodHighlitedColor = obj({}, { getR = 0, getG = 1, getB = 0.2 }),
        getBadHighlitedColor = obj({}, { getR = 1, getG = 0, getB = 0 }),
    })
end
function isKeyDown(key) return f.keys[key] == true end
Keyboard = { KEY_LSHIFT = 42, KEY_RSHIFT = 54 }
CharacterTrait = { FAST_READER = "FastReader", SLOW_READER = "SlowReader", ILLITERATE = "Illiterate" }
ItemTag = { FAST_READ = "fastread", PICTURE = "picture", PICTUREBOOK = "picturebook" }
ItemBodyLocation = { EYES = "Eyes" }
Perks = {
    Reloading = obj({}, { getName = "Reloading" }),
    Woodwork = obj({}, { getName = "Carpentry" }),
    Cooking = obj({}, { getName = "Cooking" }),
    Combat = obj({}, { getName = "Combat" }),
}
package.loaded["LootBox/Log"] = { guard = function(_, run, ...) return run(...) end }
package.loaded["LootBox/App"] = { preference = function() return true end }
local white = { r = 1, g = 1, b = 1 }
package.loaded["LootBox/UIKit"] = {
    LINE = 10, FONT = "small", colors = setmetatable({}, { __index = function() return white end }),
    width = function(text) return #tostring(text) * 6 end,
    fit = function(text) return text end,
    wrap = function(text) return { text } end,
}

local Card = require "LootBox/ItemCard"
local Stats = require "LootBox/ItemStats"
local F = require "LootBox/ItemFormulas"

local function fixture()
    ShelfAware, NeatInventory, AllInfo, SandboxVars = nil, nil, nil, nil
    CharacterProfessionDefinition, CharacterTraitDefinition = nil, nil
    SkillBook = {
        Reloading = { perk = Perks.Reloading, maxMultiplier3 = 8 },
        Carpentry = { perk = Perks.Woodwork, maxMultiplier1 = 3 },
    }
    f = { now = 100000, day = 60, sandbox = {}, perks = {}, traits = {}, pages = {}, keys = {},
        titles = {}, prints = {}, lines = {}, known = {}, recipeNames = {}, knownByRule = {}, mods = {} }
    local chr = obj({}, {
        getPerkLevel = function(_, perk) return f.perks[perk] or 0 end,
        hasTrait = function(_, trait) return f.traits[trait] == true end,
        getWornItems = function() return obj({}, { getItem = function(_, slot)
            if slot == ItemBodyLocation.EYES then return f.glasses end
        end }) end,
        isSitting = function() return f.sitting == true end,
        isTimedActionInstant = function() return f.instant == true end,
        tooDarkToRead = function() return f.dark == true end,
        getAlreadyReadPages = function(_, itemType) return f.pages[itemType] or 0 end,
        getXp = function() return obj({}, { getMultiplier = function(_, perk)
            if perk == Perks.Reloading then return f.boost or 0 end
            return 0
        end }) end,
        getKnownRecipes = function() return list(f.known) end,
        isRecipeActuallyKnown = function(_, recipe) return list(f.known):contains(recipe) or f.knownByRule[recipe] == true end,
        isLiteratureRead = function(_, title) return f.titles[title] == true end,
        hasReadMap = function(_, map) return f.prints[map:getMediaId()] == true end,
        isPrintMediaRead = function(_, id) return f.prints[id] == true end,
        isKnownMediaLine = function(_, guid) return f.lines[guid] == true end,
    })
    function chr:getPrimaryHandItem() end
    function chr:getSecondaryHandItem() end
    f.chr, f.players = chr, { [0] = chr }
    Card.forget()
end

local function literature(fields)
    if fields.getNumberOfPages == nil then fields.getNumberOfPages = -1 end
    return obj({ "InventoryItem", "Literature" }, fields)
end
local function reloading()
    return literature({ getDisplayName = "Reloading III", getFullType = "Base.BookReloading3",
        getSkillTrained = "Reloading", getLvlSkillTrained = 5, getMaxLevelTrained = 6, getNumberOfPages = 300 })
end
local function tags(...)
    local set = {}
    for _, tag in ipairs({ ... }) do set[tag] = true end
    return function(_, tag) return set[tag] == true end
end

local function card(item, opts) return assert(Stats.card(item, f.chr, opts)) end
local function row(model, label)
    for _, group in ipairs(model.groups) do
        for _, r in ipairs(group.rows) do if r.label == label then return r end end
    end
end
local function value(model, label, expected)
    local r = assert(row(model, label), "Missing row " .. label)
    assert(r.text == expected, label .. ": expected " .. expected .. ", got " .. r.text)
    return r
end
local function note(model, expected, tone)
    for _, entry in ipairs(model.notes) do
        if entry.text == expected and entry.tone == tone then return end
    end
    error("Missing note " .. expected)
end
local function tooltip(item)
    local tip = { item = item, width = 220, height = 160, texts = {},
        backgroundColor = { r = 0, g = 0, b = 0, a = 1 }, borderColor = { r = 1, g = 1, b = 1, a = 1 } }
    function tip:isVisible() return true end
    function tip:getAbsoluteX() return 100 end
    function tip:getAbsoluteY() return 100 end
    function tip:drawRect() end
    function tip:drawRectBorder() end
    function tip:drawText(text, _, _, r, g, b) self.texts[text] = { r, g, b } end
    tip.drawTextRight = tip.drawText
    Card.show(tip, 0)
    return tip.texts
end
local function color(rgb, r, g, b)
    assert(rgb and rgb[1] == r and rgb[2] == g and rgb[3] == b)
end
local passed = 0
local function test(name, run) fixture(); run(); passed = passed + 1; print("PASS " .. name) end
local function near(a, b) assert(a and math.abs(a - b) < 1e-9) end

local function allInfo(enabled)
    f.mods = { "\\AllInfo" }
    AllInfo = { enabled = enabled or function() return true end }
end

test("Reloading III draws 77% in red and floors the timer at two minutes", function()
    allInfo()
    f.perks[Perks.Reloading], f.pages["Base.BookReloading3"] = 4, 252
    f.sandbox.MinutesPerPage, f.traits.SlowReader = 0.05, true
    -- ISReadABook and AllInfo: 48 x 0.05 x 1.3 x 0.8 = 2.496, 100 / 1.3 = 76.923%.
    local drawn = tooltip(reloading())
    assert(drawn["Reading time left"] and drawn["2 min (standing)"] and drawn["252/300 read"])
    color(drawn["77%"], 1, 0, 0)
end)

test("reading uses the character's seat, worn glasses and trait and leaves 100% neutral", function()
    allInfo()
    local item = reloading()
    f.perks[Perks.Reloading], f.pages["Base.BookReloading3"] = 5, 240
    f.sandbox.MinutesPerPage = 0.1
    local neutral = value(card(item), "Reading speed", "100%")
    assert(neutral.valueTone == nil)
    f.sitting, f.traits.FastReader = true, true
    f.glasses = obj({}, { getType = "Glasses_Reading" })
    -- 0.7 x 0.9 x 0.9 = 0.567. 60 x 0.1 x 0.8 x 0.567 = 2.7216 minutes.
    local drawn = tooltip(item)
    assert(drawn["2 min (sitting)"])
    color(drawn["176%"], 0, 1, 0.2)
    -- 60 x 31 x 0.8 x 0.567 = 843.696 minutes.
    f.sandbox.MinutesPerPage = 31
    value(card(item), "Reading time left", "14h 3 min (sitting)")
    local fourth = literature({ getFullType = "Base.BookReloading4", getNumberOfPages = 340,
        getSkillTrained = "Reloading", getLvlSkillTrained = 7, getMaxLevelTrained = 8 })
    f.sitting, f.traits.FastReader, f.glasses = false, false, nil
    f.day, f.sandbox.MinutesPerPage = 15, 0.125
    f.perks[Perks.Reloading], f.pages["Base.BookReloading4"] = 6, 70
    -- 270 remaining pages at 1/8 minute per page x 0.8 is exactly 27 minutes.
    value(card(fourth), "Reading time left", "27 min (standing)")
end)

test("one reading gate hides both speed and time and handles both level bounds and completion", function()
    allInfo()
    local item = reloading()
    local function blocked(message, tone)
        local model = card(item)
        note(model, message, tone)
        assert(not row(model, "Reading time left") and not row(model, "Reading speed"))
    end
    f.perks[Perks.Reloading] = 3
    blocked("Too hard for you yet: needs level 4", "bad")
    f.perks[Perks.Reloading] = 6
    blocked("Nothing left to learn from it", "bad")
    f.perks[Perks.Reloading], f.pages["Base.BookReloading3"] = 5, 300
    blocked("Finished reading", "good")
    f.pages["Base.BookReloading3"] = 0
    item.getLvlSkillTrained, item.getMaxLevelTrained = function() return -1 end, function() return -1 end
    assert(row(card(item), "Reading time left"))
    f.dark = true
    blocked("Too dark to read", "bad")
end)

test("reading speed needs AllInfo and BookSpeed while the LootBox timer runs independently", function()
    local item = reloading()
    f.perks[Perks.Reloading], f.pages["Base.BookReloading3"] = 4, 252
    f.sandbox.MinutesPerPage = 0.1
    local function timerWithoutSpeed()
        local model = card(item)
        value(model, "Reading time left", "3 min (standing)")
        assert(not row(model, "Reading speed"))
    end
    timerWithoutSpeed()
    allInfo(function(option) return option == "BookSpeed" end)
    value(card(item), "Reading speed", "100%")
    value(card(item), "Reading time left", "3 min (standing)")
    AllInfo.enabled = function(option) return option == "BookTime" end
    timerWithoutSpeed()
    AllInfo.enabled = function() error("settings unavailable") end
    timerWithoutSpeed()
end)

test("picture exceptions allow viewing but darkness blocks viewing too", function()
    f.traits.Illiterate = true
    local item = literature({ getNumberOfPages = 20, getFullType = "Base.Book",
        getUnhappyChange = -5 })
    local model = card(item)
    note(model, "You can't read", "bad")
    assert(not row(model, "Reading time left") and not row(model, "Reading speed"))
    for _, tag in ipairs({ ItemTag.PICTUREBOOK, ItemTag.PICTURE }) do
        f.dark, item.hasTag = false, tags(tag)
        assert(row(card(item), "Reading time left"))
        f.dark = true
        note(card(item), "Too dark to see", "bad")
    end
end)

test("fast and instant reads use action ticks, with the minimum applied before saved pages", function()
    local item = literature({ getNumberOfPages = 100, getFullType = "Base.FastBook", hasTag = tags(ItemTag.FAST_READ) })
    f.pages["Base.FastBook"], f.traits.FastReader, f.sitting = 25, true, true
    local ctx = { chr = f.chr }
    -- 50 ticks x 0.7 x 0.9 x 0.75 x 0.4 / 60 = 0.1575 game minutes.
    near(F.readMinutes(item, ctx), 0.1575)
    value(card(item), "Reading time left", "< 1 min (sitting)")
    f.day = 120
    near(F.readMinutes(item, ctx), 0.07875)
    item.hasTag, f.sandbox.MinutesPerPage = tags(), 0
    -- The full action lasts one tick. Three quarters remain, or 0.0025 game minutes.
    near(F.readMinutes(item, ctx), 0.0025)
    f.instant = true
    -- The instant branch returns one tick before creating a start page.
    near(F.readMinutes(item, ctx), 1 / 300)
    value(card(item), "Reading time left", "< 1 min (instant action)")
end)

test("book limits, live boost and saved-page boost are distinct", function()
    f.perks[Perks.Reloading], f.pages["Base.BookReloading3"] = 4, 208
    f.boost = 4
    local model = card(reloading())
    value(model, "Teaches", "Reloading 5-6")
    value(model, "Max book XP boost", "x8")
    value(model, "Your XP boost", "x4")
    -- 208 of 300 pages has crossed six 10% steps, each worth 8/10.
    value(model, "XP boost on resuming", "x4.8")
    f.boost = 5.6
    model = card(reloading())
    value(model, "Your XP boost", "x5.6")
    assert(not row(model, "XP boost on resuming"))
    f.pages["Base.BookReloading3"] = 300
    assert(not row(card(reloading()), "XP boost on resuming"))
    local modded = literature({ getSkillTrained = "Knapping", getLvlSkillTrained = 2, getMaxLevelTrained = 4 })
    value(card(modded), "Teaches", "Knapping 2-4")
end)

test("literature mood effects use title history and the game's stress points", function()
    local function photo()
        return literature({ getModData = { literatureTitle = "A Summer Picnic" }, hasTag = tags(ItemTag.PICTURE),
            getBoredomChange = -15, getUnhappyChange = -5, getStressChange = -0.03999999910593033 })
    end
    local model = card(photo())
    value(model, "Boredom", "-15")
    value(model, "Unhappiness", "-5")
    -- Float32(-0.04) times 100 rounds to -4 in Literature.DoTooltip.
    value(model, "Stress", "-4")
    f.titles["A Summer Picnic"] = true
    model = card(photo())
    value(model, "Status", "Recently seen")
    assert(not row(model, "Boredom") and not row(model, "Stress") and not row(model, "Unhappiness"))
    local other = literature({ getModData = { literatureTitle = "A Winter Walk" }, getBoredomChange = -7 })
    value(card(other), "Boredom", "-7")
    f.titles["A Winter Walk"] = true
    value(card(other), "Status", "Recently read")
    local faint = literature({ getStressChange = -0.5 / 100 })
    -- Stock tests the raw stress change before converting to whole points.
    value(card(faint), "Stress", "0")
end)

test("a publication is read only when all of its recipes are listed as known", function()
    f.known = { "Wire", "Hammer", "Herbalist" }
    f.knownByRule.Automatic = true
    f.recipeNames.Wire, f.recipeNames.Hammer = "Wire a Lamp", "Make a Hammer"
    f.chr.getDescriptor = function() return obj({}, { getCharacterProfession = "Electrician" }) end
    f.chr.getCharacterTraits = function() return obj({}, { getKnownTraits = list({ "Herbalist" }) }) end
    -- Match the Java definition lookup, whose list contains grants by recipe name.
    CharacterProfessionDefinition = { getCharacterProfessionDefinition = function(profession)
        if profession == "Electrician" then
            return obj({}, { isGrantedRecipe = function(_, recipe) return recipe == "Wire" end })
        end
    end }
    CharacterTraitDefinition = { getCharacterTraitDefinition = function(trait)
        if trait == "Herbalist" then
            return obj({}, { isGrantedRecipe = function(_, recipe) return recipe == "Herbalist" end })
        end
    end }
    local function magazine()
        return literature({ getLearnedRecipes = list({ "Wire", "Hammer", "Herbalist", "Automatic", "Sew" }) })
    end
    local item, other = magazine(), magazine()
    local recipes = assert(row(card(item), "Recipes (5)")).items
    assert(recipes[1].text == "Wire a Lamp" and recipes[2].text == "Make a Hammer")
    assert(recipes[3].text == "Herbalist" and recipes[4].text == "Automatic" and recipes[5].text == "Sew")
    local lessons = F.recipeLessons(item, { chr = f.chr })
    assert(lessons.read == false and not lessons.granted)
    -- Literature.DoTooltip: getKnownRecipes():containsAll(learned recipes) decides the line under them.
    -- Automatic is only craftable by rule, so the card cannot call the publication read, nor count it as new.
    local status = value(card(item), "Recipe status", "Unread.")
    assert(status.valueTone == "dim")
    assert(row(card(item), "Recipes (5)") and not row(card(item), "Recipes (5, 1 new)"))
    f.known = { "Wire", "Hammer", "Herbalist", "Sew" }
    lessons = F.recipeLessons(item, { chr = f.chr })
    assert(lessons.read == false and not lessons.granted, "rule-known Automatic is absent from the game's list")
    value(card(item), "Recipe status", "Unread.")
    f.known = { "Wire", "Hammer", "Herbalist", "Automatic", "Sew" }
    lessons = F.recipeLessons(item, { chr = f.chr })
    assert(lessons.read == true and lessons.granted == true)
    -- Read, and the profession (Wire) and trait (Herbalist) grant some: the game adds its notice after it.
    status = value(card(item), "Recipe status", "Already read. Some recipes known from profession or traits.")
    assert(status.valueTone == "good")
    CharacterProfessionDefinition = { getCharacterProfessionDefinition = function() return obj({}, { isGrantedRecipe = false }) end }
    CharacterTraitDefinition = { getCharacterTraitDefinition = function() return obj({}, { isGrantedRecipe = false }) end }
    value(card(item), "Recipe status", "Already read.")
    local folded = card(item, { against = other })
    assert(folded.folded >= 1 and not row(folded, "Recipes (5)"))
    assert(row(card(item, { against = other, all = true }), "Recipes (5)"))
end)

test("instance schematics use mod data and the known list independently of publication recipes", function()
    local item = literature({ getModData = { learnedRecipe = "Sew" }, hasTag = tags(ItemTag.PICTUREBOOK) })
    setmetatable(item, { __index = function(_, key) assert(key ~= "getTeachedRecipes", "not a stock Literature method") end })
    f.knownByRule.Sew = true
    local lessons = F.recipeLessons(item, { chr = f.chr })
    assert(lessons.schematic == "Sew" and lessons.schematicRead == false)
    local listRow = assert(row(card(item), "Recipes (1)"))
    assert(#listRow.items == 1 and listRow.items[1].text == "Sew")
    -- Craftable by rule is not read: the game asks the known list for the schematic's recipe.
    value(card(item), "Schematic status", "Unread.")
    assert(not row(card(item), "Recipe status"), "an instance schematic has no publication recipes")
    f.known = { "Sew" }
    lessons = F.recipeLessons(item, { chr = f.chr })
    assert(lessons.schematicRead == true and not lessons.schematicGranted)
    value(card(item), "Schematic status", "Already read.")
    -- A profession that grants Sew adds the game's notice, but only once the schematic is read.
    f.chr.getDescriptor = function() return obj({}, { getCharacterProfession = "Tailor" }) end
    CharacterProfessionDefinition = { getCharacterProfessionDefinition = function()
        return obj({}, { isGrantedRecipe = function(_, recipe) return recipe == "Sew" end })
    end }
    value(card(item), "Schematic status", "Already read. Some recipes known from profession or traits.")
    f.known = {}
    value(card(item), "Schematic status", "Unread.")
    f.known = { "Sew" }
    f.chr.getDescriptor, CharacterProfessionDefinition = nil, nil
    item.getLearnedRecipes = function() return list({ "Wire" }) end
    lessons = F.recipeLessons(item, { chr = f.chr })
    assert(lessons.read == false and lessons.schematicRead == true)
    -- Both are judged apart, each under its own label.
    local both = card(item)
    value(both, "Recipe status", "Unread.")
    value(both, "Schematic status", "Already read.")
    f.traits.Illiterate = true
    local model = card(item)
    value(model, "Recipes", "You can't read")
    assert(not row(model, "Schematic") and #model.notes == 0)
end)

test("map and print read states follow the character's record", function()
    local map = obj({ "InventoryItem", "MapItem" }, { getMediaId = "Map_Riverside" })
    local flier = literature({ getModData = { printMedia = { id = "Print_1", title = "Local Flyer" } } })
    value(card(map), "Map", "Unread")
    value(card(flier), "Print", "Unread")
    f.prints.Map_Riverside, f.prints.Print_1 = true, true
    value(card(map), "Map", "Read")
    value(card(flier), "Print", "Read")
    f.prints.Print_1, f.prints["Local Flyer"] = nil, true
    value(card(flier), "Print", "Read")
end)

local function recording(fields)
    local lines = {
        obj({}, { getTextGuid = "line-1", getCodes = "CRP+9,RCP=ReadRecipe" }),
        obj({}, { getTextGuid = "line-2", getCodes = " CRP+1,COO+2,RCP=Zebra,RCP=Known,STS+2" }),
        obj({}, { getTextGuid = "line-3", getCodes = "CRP+2,CRP-3,CMB+1,RCP=Apple" }),
        obj({}, { getTextGuid = "line-4", getCodes = "" }),
    }
    fields = fields or {}
    fields.isRecordedMedia = true
    fields.getMediaData = obj({}, {
        getId = "woodcraft-2", getTranslatedTitle = "Woodcraft", getTranslatedSubTitle = "Episode 2",
        getTranslatedAuthor = "The Woodcraft Host", getLineCount = 4,
        getLine = function(_, i) return lines[i + 1] end,
    })
    return obj({ "InventoryItem" }, fields)
end

test("recorded media shows metadata, line progress and the remaining lessons", function()
    local item = recording({ hasBeenSeen = function() return f.lines["line-4"] == true end })
    f.lines["line-1"], f.known = true, { "Known" }
    SandboxVars = { LevelForMediaXPCutoff = 3 }
    f.perks[Perks.Cooking], f.perks[Perks.Woodwork] = 3, 2
    local model = card(item)
    value(model, "Title", "Woodcraft")
    value(model, "Subtitle", "Episode 2")
    value(model, "Author", "The Woodcraft Host")
    assert(not row(model, "Lines heard") and not row(model, "Base XP left") and not row(model, "Recipes left"))
    allInfo()
    model = card(item)
    assert(value(model, "Lines heard", "1 / 4").valueTone == "bad")
    assert(not row(model, "Status"))
    local xp = assert(row(model, "Base XP left")).items
    -- Line 1 is heard. Lines 2 and 3 offer 50 + 100 Carpentry XP.
    assert(#xp == 3 and xp[1].text == "Carpentry: +150 XP" and xp[1].tone == "good")
    -- ISRadioInteractions maps CMB to Combat and pays 50 XP for one unit.
    assert(xp[2].text == "Combat: +50 XP" and xp[2].tone == "good")
    assert(xp[3].text == "Cooking: no more XP" and xp[3].tone == "bad")
    local recipes = assert(row(model, "Recipes left")).items
    assert(#recipes == 2 and recipes[1].text == "Apple" and recipes[2].text == "Zebra")
    for i = 2, 4 do f.lines["line-" .. i] = true end
    model = card(item)
    value(model, "Status", "Already watched")
    assert(value(model, "Lines heard", "4 / 4").valueTone == "good")
    assert(not row(model, "Recipes left") and not row(model, "Base XP left"))
    value(card(recording({ hasBeenHeard = true })), "Status", "Already heard")
end)

test("optional marks, skill names and AllInfo switches use the loaded mods' settings", function()
    local item = recording()
    local enabled, state, marked = true, "target", true
    NeatInventory = {
        Reading = { enabled = function() return enabled end, state = function(candidate, player)
            assert(candidate == item and player == f.chr)
            return state, marked
        end },
        Media = { skillText = function(candidate)
            if enabled and candidate == item then return "Carpentry, Cooking" end
        end },
        Color = { good = { r = 0.45, g = 0.80, b = 0.40 }, accentSoft = { r = 0.95, g = 0.70, b = 0.40 },
            caution = { r = 0.95, g = 0.65, b = 0.20 }, cursor = { r = 0.45, g = 0.75, b = 1 } },
    }
    assert(not row(card(item), "Reading marks") and not row(card(item), "Teaches"))
    f.mods = { "\\NeatUI_Inventory" }
    local model = card(item)
    value(model, "Teaches", "Carpentry, Cooking")
    local marks = assert(row(model, "Reading marks")).items
    assert(marks[1].text == "Useful now" and marks[2].text == "Marked")
    local drawn = tooltip(item)
    color(drawn["Useful now"], 0.45, 0.80, 0.40)
    color(drawn["Marked"], 0.95, 0.70, 0.40)
    state, marked = "partly", false
    local mark = row(card(item), "Reading marks").items[1]
    assert(mark.text == "Partly read" and mark.tone.g == 0.65)
    state = "unread"
    mark = row(card(item), "Reading marks").items[1]
    assert(mark.text == "Unread" and mark.tone.b == 1)
    enabled = false
    allInfo(function(id) return id ~= "MediaXp" end)
    f.mods[2] = "\\NeatUI_Inventory"
    model = card(item)
    assert(not row(model, "Reading marks") and not row(model, "Teaches") and not row(model, "Base XP left"))
    assert(row(model, "Lines heard") and row(model, "Recipes left"))
    AllInfo.enabled = function() error("settings unavailable") end
    model = card(item)
    assert(not row(model, "Lines heard") and not row(model, "Base XP left") and not row(model, "Recipes left"))
    value(model, "Title", "Woodcraft")
end)

test("Shelf Aware tracks the registry key with the installed text, priority and palette", function()
    f.mods = { "\\PinyosShelfAware" }
    local item = recording()
    local data = { settings = { lootTooltip = true }, registry = {} }
    local uni = { byKey = { ["media:woodcraft-2"] = true, ["Base.BookReloading3"] = true } }
    ShelfAware = {
        getData = function(player) assert(player == f.chr); return data end,
        getUniverse = function() return uni end,
        keyOfItem = function(candidate, universe)
            local key = candidate.getFullType and candidate:getFullType() or "media:" .. candidate:getMediaData():getId()
            if universe.byKey[key] then return key end
        end,
        Logic = { rank = function(rec)
            return rec and (rec.atBase and 3 or rec.onHand and 2 or rec.seen and 1) or 0
        end },
        L = function(key, a, b)
            if key == "tip_base_fmt" then return "already at your base - " .. a end
            if key == "tip_out_fmt" then return "seen elsewhere (" .. a .. "," .. b .. ")" end
            return ({ tip_base = "already at your base", tip_missing = "not collected yet",
                tip_hand = "in your inventory", tip_locked_suffix = " (locked)" })[key]
        end,
    }
    local key = "media:woodcraft-2"
    color(tooltip(item)["not collected yet"], 0.56, 0.55, 0.47)
    data.registry[key] = { seen = true, lastSeen = { x = 123, y = 456 } }
    f.now = f.now + 600
    color(tooltip(item)["seen elsewhere (123,456)"], 0.85, 0.64, 0.26)
    data.registry[key].onHand = true
    f.now = f.now + 600
    color(tooltip(item)["in your inventory"], 0.44, 0.66, 0.79)
    data.registry[key].atBase, data.registry[key].locked = true, true
    data.registry[key].lastSeen.baseName = "Garage"
    f.now = f.now + 600
    color(tooltip(item)["already at your base - Garage (locked)"], 0.51, 0.69, 0.42)
    data.registry["Base.BookReloading3"] = { onHand = true }
    color(tooltip(reloading())["in your inventory"], 0.44, 0.66, 0.79)
    data.settings.lootTooltip = false
    assert(not row(card(item), "Shelf Aware!"))
    data.settings.lootTooltip = true
    ShelfAware.keyOfItem = function() error("API unavailable") end
    assert(not row(card(item), "Shelf Aware!"))
    value(card(item), "Title", "Woodcraft")
    ShelfAware = nil
    assert(not row(card(item), "Shelf Aware!"))
end)

print("Reading item card: " .. passed .. " passed")
