-- The numbers behind the item card that the game works out rather than
-- stores: each follows the game's own code for the same thing (named beside
-- it), with this character's skills and traits. Where the game rolls dice the
-- card says what to expect on average.
local Links = require "LootBox/ItemLinks"
local F = {}

local function has(object, method) return object ~= nil and type(object) ~= "string" and type(object) ~= "number" and object[method] ~= nil end
local function call(object, method, ...)
    if not has(object, method) then return nil end
    return object[method](object, ...)
end
local function number(value)
    if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then return nil end
    return value
end
-- Every percentage the card writes: whole from 10%, up to two places under it, never a signed zero.
function F.percentText(value)
    local size = math.abs(value)
    local text
    if size >= 10 then
        text = tostring(math.floor(size + 0.5))
    else
        text = (string.format("%.2f", size):gsub("(%.%d-)0+$", "%1"):gsub("%.$", ""))
    end
    if value < 0 and text ~= "0" then text = "-" .. text end
    return text .. "%"
end
local function clamp(value, low, high) return math.max(low, math.min(high, value)) end
F.call, F.number, F.clamp = call, number, clamp

local function fullType(item) return call(item, "getFullType") end
-- The game's lookup throws, and logs the error even when caught, for a type
-- without its module, as a mask's fitted filter reports it ("GasmaskFilter").
local function nameOf(fullTypeName)
    if type(fullTypeName) ~= "string" or fullTypeName == "" then return nil end
    local full = fullTypeName:find(".", 1, true) and fullTypeName or "Base." .. fullTypeName
    local name = getItemNameFromFullType and getItemNameFromFullType(full) or nil
    return name or (full:gsub("^.-%.", ""))
end
F.nameOf = nameOf

local function itemTag(item, name)
    local tag = ItemTag and ItemTag[name]
    return tag ~= nil and call(item, "hasTag", tag) == true
end

-- "2 fewer hits to fell a tree"
function F.fewer(mine, other, unit, what)
    local change = math.floor(math.abs(mine - other) + 0.5)
    local plural = change == 1 and unit or unit .. "s"
    return change .. " " .. (mine < other and "fewer" or "more") .. " " .. plural .. " " .. what
end

-- Everything ---------------------------------------------------------------

-- What it weighs off the body, contents included (InventoryItem.getUnequippedWeight).
function F.weight(item)
    return number(call(item, "getUnequippedWeight")) or number(call(item, "getActualWeight")) or number(call(item, "getWeight"))
end
-- InventoryItem.DoTooltipEmbedded orders the displayed weights separately
-- from the off-body value used for comparisons.
function F.tooltipWeight(item, off)
    local slot = number(call(item, "getAttachedSlot"))
    local attached = slot and slot > -1 and number(call(item, "getHotbarEquippedWeight")) or nil
    local equips = instanceof(item, "HandWeapon") or instanceof(item, "Clothing")
        or instanceof(item, "DrainableComboItem") or tostring(fullType(item) or ""):find("Walkie", 1, true) ~= nil
        or call(item, "isKeyRing") == true
    if equips then
        local on = number(call(item, "getEquippedWeight"))
        if on and (call(item, "isEquipped") or call(item, "isFakeEquipped")) then return on, off, "Unequipped" end
        if attached then return attached, off, "Unattached" end
        if on then return off, on, "Equipped" end
    elseif instanceof(item, "AnimalInventoryItem") then
        return number(call(item, "getWeight")) or off
    elseif attached then
        return attached, off, "Unattached"
    end
    return off > 0 and math.max(off, 0.01) or off
end

function F.condition(item)
    local max = number(call(item, "getConditionMax"))
    if not max or max <= 0 then return nil end
    return number(call(item, "getCondition"))
end
function F.conditionMax(item) return number(call(item, "getConditionMax")) end
function F.conditionText(value, item)
    return math.floor(value + 0.5) .. "/" .. math.floor((F.conditionMax(item) or value) + 0.5)
end

function F.repaired(item)
    local times = number(call(item, "getHaveBeenRepaired")) or number(call(item, "getTimesRepaired"))
    return times
end

-- Uses left on anything the game counts in uses: a lighter, a battery, a roll of tape.
function F.uses(item)
    if not instanceof(item, "DrainableComboItem") or itemTag(item, "HIDE_REMAINING") then return nil end
    local current = number(call(item, "getCurrentUses"))
    if current == nil then
        local float, delta = number(call(item, "getCurrentUsesFloat")), number(call(item, "getUseDelta"))
        if float and delta and delta > 0 then current = math.floor(float / delta + 0.5) end
    end
    return current
end

-- The day's length in real minutes as the game's clock runs on it: GameTime.update, ISReadABook, the
-- medicine timers and the gas mask drain all count from GameTime.getMinutesPerDay, which can differ
-- from the sandbox setting (the tutorial sets it on its own), so the setting is not read.
local function dayMinutes()
    local day = number(call(getGameTime and getGameTime(), "getMinutesPerDay"))
    if day and day > 0 then return day end
end

function F.lightReach(item)
    local distance = number(call(item, "getLightDistance"))
    if not distance or distance <= 0 then return nil end
    return distance
end

local function emittingLight(item)
    if call(item, "canEmitLight") == false then return nil end
    return F.lightReach(item)
end

-- The light estimates describe working lights.
function F.light(item) return emittingLight(item) end
function F.lightStrength(item)
    if not emittingLight(item) then return nil end
    return number(call(item, "getLightStrength"))
end

-- A device's own battery, for those that run on one.
function F.battery(item)
    if instanceof(item, "Radio") then
        local data = call(item, "getDeviceData")
        if data and call(data, "getIsBatteryPowered") then return number(call(data, "getPower")) end
        return nil
    end
    return nil
end

-- Fishing (shared/Fishing) ---------------------------------------------------

local function fishing() return type(Fishing) == "table" and Fishing or nil end

-- A rod's coefficient, for rods the game knows (Fishing.rods).
function F.rod(item)
    local data = fishing()
    local kind = fullType(item)
    if not data or not data.rods or not kind then return nil end
    return data.rods[kind]
end

function F.isRod(item)
    return F.rod(item) ~= nil or itemTag(item, "FISHING_ROD")
end

local function skill(ctx, name) return ctx and ctx.perk and ctx.perk(name) or 0 end

-- How long the line holds under high tension before the fish gets away or
-- the line snaps (FishingRod:updateLine): (120 + 10 per Fishing level) times
-- the rod's coefficient, three times that on a first ever cast.
function F.rodTension(item, ctx)
    local coeff = F.rod(item)
    if not coeff then return nil end
    local limit = (120 + skill(ctx, "Fishing") * 10) * coeff
    local chr = ctx and ctx.chr
    local data = chr and call(chr, "getModData")
    if data and data.Fishing_IsFirstFishing == nil then limit = limit * 3 end
    return limit
end

local function modData(item) return call(item, "getModData") end

local function rodPartName(part, stock)
    if not part then return nil end
    local manager = getScriptManager and getScriptManager()
    if has(manager, "FindItem") then return call(call(manager, "FindItem", part), "getDisplayName") end
    if part == stock then return nameOf("Base." .. stock) end
    return part:find(".", 1, true) and nameOf(part) or part
end

function F.rodLine(item)
    if not F.isRod(item) then return nil end
    local data = modData(item)
    return rodPartName(data and data.fishing_LineType or "FishingLine", "FishingLine") or "None"
end

-- The line's condition (FishingRod:damageLine), from 1 when new.
function F.rodLineCondition(item)
    if not F.isRod(item) then return nil end
    local data = modData(item)
    return clamp(number(data and data.fishing_LineCondition) or 1, 0, 1)
end

local function rodHookType(item)
    local data = modData(item)
    if data and data.fishing_HookType ~= nil then return data.fishing_HookType end
    -- HandWeapon.DoTooltip seeds the unqualified ID. The bite roll looks up
    -- that literal key, so the default can have a name and a zero multiplier.
    if itemTag(item, "FISHING_ROD") then return "FishingHook" end
end

function F.rodHook(item)
    if F.isRod(item) then return rodPartName(rodHookType(item), "FishingHook") or "None" end
end

local function hookCoefficient(hook)
    local config = fishing()
    if config and config.hook then return config.hook[hook] or 0 end
end

function F.rodHookChance(item)
    if not F.rod(item) then return nil end
    local hook = rodHookType(item)
    if not hook then return nil end
    return hookCoefficient(hook)
end

function F.rodBait(item)
    if not F.isRod(item) then return nil end
    local data = modData(item)
    return data and data.fishing_Lure and nameOf(data.fishing_Lure) or "None"
end

-- How likely a catch uses bait up (FishingRod:consumeLure): one in 30 per
-- Fishing level plus one for a lure, otherwise when a roll of 20 beats the level.
local function eaten(kind, ctx)
    local level = skill(ctx, "Fishing")
    if fishing().lure.ArtificalLure and fishing().lure.ArtificalLure[kind] then return 1 / (30 * (level + 1)) end
    return clamp((19 - level) / 20, 0, 1)
end

function F.lure(item)
    local data, kind = fishing(), fullType(item)
    if not data or not kind or not data.lure then return nil end
    if data.lure.All then return data.lure.All[kind] end
    for _, group in pairs(data.lure) do
        if type(group) == "table" and group[kind] then return group[kind] end
    end
    return nil
end
function F.lureText(item, ctx)
    if not F.lure(item) then return nil end
    if instanceof(item, "Food") and call(item, "isCooked") then return "Cooked, no longer fishing bait" end
    return "used up on " .. F.percentText(eaten(fullType(item), ctx) * 100) .. " of catches"
end

-- Line and hooks put on a rod (Fishing.line, Fishing.hook).
function F.tackle(item)
    local data, kind = fishing(), fullType(item)
    if not data or not kind then return nil end
    if data.line and data.line[kind] then return "line" end
    if data.hook and data.hook[kind] then return "hook" end
    return nil
end
-- How many more wear events a line lasts: FishingRod:damageLine takes the line type's wear off its
-- condition (1 when new) and the line goes at 0 or less, counted as the game does it. (A high tension
-- update applies wear only one time in ten, so they are events of wear, not pulls on the line.)
function F.lineWears(wear, condition)
    if not wear or wear <= 0 or not condition or condition <= 0 then return nil end
    local wears = 0
    while condition > 0 and wears < 100000 do
        condition = condition - wear
        wears = wears + 1
    end
    return wears
end
-- What a loose line or hook does on a rod: its kind and the number that goes with it.
function F.tackleValue(item)
    local kind = F.tackle(item)
    if kind == "line" then return kind, F.lineWears(fishing().line[fullType(item)], 1) end
    if kind == "hook" then return kind, fishing().hook[fullType(item)] end
end

-- Seeds (farming_vegetableconf, ISFarmingMenu.plantInfo) ---------------------

-- The plant a seed grows, shown when the game would show it: the season is
-- known or Farming is high enough (ISFarmingMenu.canPlow).
function F.seed(item)
    local conf = type(farming_vegetableconf) == "table" and farming_vegetableconf.props or nil
    if not conf then return nil end
    local kind = fullType(item)
    if not kind then return nil end
    for name, prop in pairs(conf) do
        if type(prop) == "table" and prop.seedName == kind then return prop, name end
    end
    return nil
end
function F.plant(item, ctx)
    local prop, name = F.seed(item)
    if not prop then return nil end
    local chr = ctx and ctx.chr
    local known = chr and prop.seasonRecipe and call(chr, "isRecipeActuallyKnown", prop.seasonRecipe)
    if not (ISFarmingMenu and ISFarmingMenu.cheat) and not known and skill(ctx, "Farming") < 6 then return nil end
    return prop, name
end

local function cardPlant(item, ctx)
    if not ctx or ctx.item ~= item then return F.plant(item, ctx) end
    if ctx.plant == nil then ctx.plant = F.plant(item, ctx) or false end
    return ctx.plant or nil
end

function F.growDays(item, ctx)
    local prop = cardPlant(item, ctx)
    if not prop or not prop.timeToGrow then return nil end
    local factor = calcNextTimeFactor and calcNextTimeFactor() or 1
    return math.floor((prop.timeToGrow * (prop.harvestLevel or 1)) / 24 * factor)
end

local function seasonPlant(item, ctx)
    local prop = cardPlant(item, ctx)
    if not prop or not prop.sowMonth then return nil end
    local option = getSandboxOptions and getSandboxOptions():getOptionByName("PlantGrowingSeasons")
    if option and option:getValue() ~= true then return nil end
    return prop
end

local function monthText(values)
    local months = {}
    for _, month in ipairs(values or {}) do months[#months + 1] = getText("Farming_Month_" .. month) end
    if #months == 0 then return getTextOrNull and getTextOrNull("Farming_Tooltip_None") or "None" end
    return table.concat(months, ", ")
end

function F.sowMonths(item, ctx)
    local prop = seasonPlant(item, ctx)
    if prop then return monthText(prop.sowMonth) end
end

function F.plantWater(item, ctx)
    local prop = cardPlant(item, ctx)
    return prop and number(prop.waterLvl) or nil
end

-- Reading (ISReadABook, Literature, SkillBook) --------------------------------

local function trait(chr, name)
    local id = CharacterTrait and CharacterTrait[name]
    return chr ~= nil and id ~= nil and call(chr, "hasTrait", id) == true
end

local function book(item)
    local skill = call(item, "getSkillTrained")
    local entry = skill and type(SkillBook) == "table" and SkillBook[skill] or nil
    return entry, skill
end

local function perkName(perk, fallback)
    local name = perk and call(perk, "getName")
    return name and tostring(name) or tostring(fallback)
end

-- "Carpentry 3-4"
function F.bookSkill(item)
    local entry, skill = book(item)
    local low, high = number(call(item, "getLvlSkillTrained")), number(call(item, "getMaxLevelTrained"))
    local name = perkName(entry and entry.perk, skill or "Skill")
    if not low or low == -1 then return entry and name or nil end
    return name .. " " .. low .. (high and high ~= -1 and high ~= low and "-" .. high or "")
end

-- The XP multiplier the whole book gives (ISReadABook:new picks it by the
-- book's first level), reached as the pages are read.
function F.bookMultiplier(item)
    local entry = book(item)
    if not entry then return nil end
    local level = number(call(item, "getLvlSkillTrained"))
    if not level or level == -1 then return nil end
    local index = ({ [1] = 1, [3] = 2, [5] = 3, [7] = 4, [9] = 5 })[level]
    return index and number(entry["maxMultiplier" .. index]) or 1
end

function F.pages(item, ctx)
    local total = number(call(item, "getNumberOfPages"))
    if not total or total <= 0 then return nil end
    local chr = ctx and ctx.chr
    local read = chr and number(call(chr, "getAlreadyReadPages", fullType(item))) or number(call(item, "getAlreadyReadPages")) or 0
    return clamp(read, 0, total)
end
function F.pagesText(value, item)
    return math.floor(value) .. "/" .. math.floor(number(call(item, "getNumberOfPages")) or value) .. " read"
end

local function readingTag(item, name)
    local tag = ItemTag and ItemTag[name]
    return tag and call(item, "hasTag", tag) == true
end

local function readingText(key, fallback)
    return (getTextOrNull and getTextOrNull(key)) or fallback
end

local function readingData(item)
    if call(item, "hasModData") ~= false then return modData(item) end
    return nil
end

-- The level band matches the Read menu. A bound of -1 is unset.
local function bookLevelNote(item, chr)
    local entry = book(item)
    local level = entry and entry.perk and number(call(chr, "getPerkLevel", entry.perk))
    if not level then return nil end
    local low = number(call(item, "getLvlSkillTrained"))
    local high = number(call(item, "getMaxLevelTrained"))
    if low and low ~= -1 and low > level + 1 then
        return { text = "Too hard for you yet: needs level " .. (low - 1), tone = "bad" }
    end
    if high and high ~= -1 and high <= level then
        return { text = "Nothing left to learn from it", tone = "bad" }
    end
    return nil
end

-- The note, speed and time share one reading eligibility check.
function F.bookNote(item, ctx)
    if not instanceof(item, "Literature") then return nil end
    local chr = ctx and ctx.chr
    local illiterate = trait(chr, "ILLITERATE")
    local pictures = readingTag(item, "PICTURE") or (illiterate and readingTag(item, "PICTUREBOOK"))
    if call(chr, "tooDarkToRead") then
        local message = pictures and readingText("ContextMenu_TooDarkToSee", "Too dark to see")
            or readingText("ContextMenu_TooDark", "Too dark to read")
        return { text = message, tone = "bad" }
    end
    if illiterate and not pictures then
        return { text = readingText("ContextMenu_Illiterate", "You can't read"), tone = "bad" }
    end
    local levelNote = bookLevelNote(item, chr)
    if levelNote then return levelNote end
    local read, total = F.pages(item, ctx), number(call(item, "getNumberOfPages"))
    if read and read == total then return { text = "Finished reading", tone = "good" } end
    return nil
end

local function readFactor(chr)
    local factor = 1
    if trait(chr, "FAST_READER") then factor = factor * 0.7 end
    if trait(chr, "SLOW_READER") then factor = factor * 1.3 end
    local worn = call(chr, "getWornItems")
    local eyes = ItemBodyLocation and ItemBodyLocation.EYES and call(worn, "getItem", ItemBodyLocation.EYES)
    if call(eyes, "getType") == "Glasses_Reading" then factor = factor * 0.9 end
    if call(chr, "isSitting") then factor = factor * 0.9 end
    return factor
end

function F.readSpeed(item, ctx)
    if F.pages(item, ctx) == nil or F.bookNote(item, ctx) then return nil end
    return 1 / readFactor(ctx and ctx.chr)
end

-- ISReadABook allocates ticks for the whole book, then starts at the saved page.
function F.readMinutes(item, ctx)
    local read = F.pages(item, ctx)
    if read == nil or F.bookNote(item, ctx) then return nil end
    local total = call(item, "getNumberOfPages")
    local chr = ctx and ctx.chr
    local day = dayMinutes()
    local instant = call(chr, "isTimedActionInstant")
    if instant then return day and day > 0 and 0.4 / day or nil end
    local factor = readFactor(chr)
    if readingTag(item, "FAST_READ") then
        if not day or day <= 0 then return nil end
        local ticks = math.max(50 * factor, 1)
        return ticks * ((total - read) / total) * 0.4 / day
    end
    local perPage = F.sandbox("MinutesPerPage") or 2
    if perPage < 0 then perPage = 2 end
    if day and day > 0 and total * perPage * day * 2 * factor < 1 then
        return ((total - read) / total) * 0.4 / day
    end
    -- The day length cancels out of the action's tick count and the game clock.
    if perPage > 0 then return (total - read) * perPage * 0.8 * factor end
    return nil
end

function F.readPosture(item, ctx)
    local chr = ctx and ctx.chr
    if call(chr, "isTimedActionInstant") then return "instant action" end
    local sitting = call(chr, "isSitting")
    return sitting and "sitting" or "standing"
end

function F.currentBookBoost(item, ctx)
    local entry = book(item)
    local chr = ctx and ctx.chr
    if not entry or not entry.perk or not chr then return nil end
    local multiplier = number(call(call(chr, "getXp"), "getMultiplier", entry.perk))
    return multiplier and math.max(multiplier, 1) or nil
end

-- The action raises the current boost in tenths of the book's maximum.
function F.savedBookBoost(item, ctx)
    local limit, read = F.bookMultiplier(item), F.pages(item, ctx)
    local chr = ctx and ctx.chr
    if not chr or not limit or not read or trait(chr, "ILLITERATE") or F.bookNote(item, ctx) then return nil end
    local boost = math.floor((read / call(item, "getNumberOfPages") * 100) / 10) * (limit / 10)
    if boost > (F.currentBookBoost(item, ctx) or 1) then return boost end
    return nil
end

local function recipeName(recipe)
    return (getRecipeDisplayName and getRecipeDisplayName(recipe)) or recipe
end

-- Profession and trait grants are also stored in the known-recipe list.
local function recipeGrants(chr)
    local grants = {}
    local profession = call(call(chr, "getDescriptor"), "getCharacterProfession")
    if profession and CharacterProfessionDefinition then
        grants[1] = CharacterProfessionDefinition.getCharacterProfessionDefinition(profession)
    end
    local traits = call(call(chr, "getCharacterTraits"), "getKnownTraits")
    if traits and CharacterTraitDefinition then
        for i = 0, traits:size() - 1 do
            local definition = CharacterTraitDefinition.getCharacterTraitDefinition(traits:get(i))
            if definition then grants[#grants + 1] = definition end
        end
    end
    return grants
end

local function schematicRecipe(item)
    local data = readingData(item)
    local recipe = data and rawget(data, "learnedRecipe")
    if type(recipe) == "string" and recipe ~= "" then return recipe end
end

local function grantedRecipe(grants, recipe)
    for _, grant in ipairs(grants) do
        if call(grant, "isGrantedRecipe", recipe) then return true end
    end
    return false
end

function F.recipeLessons(item, ctx)
    if ctx.recipeLessons ~= nil then return ctx.recipeLessons or nil end
    local chr = ctx.chr
    if trait(chr, "ILLITERATE") then return nil end
    local recipes, schematic = call(item, "getLearnedRecipes"), schematicRecipe(item)
    local count = recipes and recipes:size() or 0
    if count == 0 and not schematic then
        ctx.recipeLessons = false
        return nil
    end
    local known = call(chr, "getKnownRecipes")
    local rows = {}
    if count > 0 then rows.read = call(known, "containsAll", recipes) end
    if schematic then
        rows.schematic = recipeName(schematic)
        rows.schematicRead = call(known, "contains", schematic)
    end
    local grants = (rows.read or rows.schematicRead) and recipeGrants(chr)
    for i = 0, count - 1 do
        local recipe = recipes:get(i)
        rows[#rows + 1] = { text = recipeName(recipe) }
        if rows.read and not rows.granted then rows.granted = grantedRecipe(grants, recipe) end
    end
    if rows.schematicRead then
        rows.schematicGranted = grantedRecipe(grants, schematic)
    end
    if schematic then rows[#rows + 1] = { text = rows.schematic } end
    ctx.recipeLessons = rows
    return rows
end

-- What Literature.DoTooltip prints under the recipes. A publication counts as
-- read when the known list holds every one of its recipes, and the notice that
-- a profession or trait grants some comes only after that. An instance
-- schematic (modData.learnedRecipe) is judged on its own recipe.
function F.recipeStatus(item, ctx)
    local rows = F.recipeLessons(item, ctx)
    if rows and rows.read ~= nil then return { read = rows.read == true, granted = rows.granted == true } end
end

function F.schematicStatus(item, ctx)
    local rows = F.recipeLessons(item, ctx)
    if rows and rows.schematic and rows.schematicRead ~= nil then
        return { read = rows.schematicRead == true, granted = rows.schematicGranted == true }
    end
end

function F.recipeReadNote(item, ctx)
    if not trait(ctx and ctx.chr, "ILLITERATE") then return nil end
    local recipes = call(item, "getLearnedRecipes")
    if (recipes and recipes:size() > 0) or schematicRecipe(item) then
        return readingText("ContextMenu_Illiterate", "You can't read")
    end
    return nil
end

local function readTitle(item, ctx)
    local data = readingData(item)
    local title = data and data.literatureTitle
    return title and call(ctx and ctx.chr, "isLiteratureRead", title)
end

function F.recentlyRead(item, ctx)
    if not readTitle(item, ctx) then return nil end
    if readingTag(item, "PICTURE") then return readingText("ContextMenu_RecentlySeen", "Recently seen") end
    return readingText("ContextMenu_RecentlyRead", "Recently read")
end

function F.readMood(item, ctx, method)
    if readTitle(item, ctx) then return nil end
    local value = number(call(item, method))
    if not value or value == 0 then return nil end
    if method == "getStressChange" then
        -- Literature.DoTooltip multiplies in float precision before truncating.
        local magnitude = math.abs(value) * 100
        local power = 2 ^ math.floor(math.log(magnitude) / math.log(2))
        if power > magnitude then power = power / 2 end
        local step = power / 2 ^ 23
        local scaled = magnitude / step
        local mantissa = math.floor(scaled)
        local remainder = scaled - mantissa
        if remainder > 0.5 or remainder == 0.5 and mantissa % 2 == 1 then mantissa = mantissa + 1 end
        local points = math.floor(mantissa * step)
        return value < 0 and -points or points
    end
    return value
end

function F.mapRead(item, ctx)
    if instanceof(item, "MapItem") then return call(ctx and ctx.chr, "hasReadMap", item) end
    return nil
end

function F.printRead(item, ctx)
    local data = readingData(item)
    local printMedia = data and data.printMedia
    if type(printMedia) ~= "table" then return nil end
    local chr = ctx and ctx.chr
    -- The action saves the ID. The inventory tick also checks the title.
    if printMedia.id and call(chr, "isPrintMediaRead", printMedia.id) then return true end
    if printMedia.title then return call(chr, "isPrintMediaRead", printMedia.title) end
    if printMedia.id and has(chr, "isPrintMediaRead") then return false end
    return nil
end

-- Recorded media (InventoryItem, ISRadioInteractions) ------------------------

local MEDIA_PERKS = {
    SPR = "Sprinting", LFT = "Lightfoot", NIM = "Nimble", SNE = "Sneak",
    BAA = "Axe", BUA = "Blunt", CRP = "Woodwork", COO = "Cooking", FRM = "Farming",
    DOC = "Doctor", ELC = "Electricity", MTL = "MetalWelding", FKN = "FlintKnapping",
    CRV = "Carving", AIM = "Aiming", REL = "Reloading", FIS = "Fishing", TRA = "Trapping",
    FOR = "PlantScavenging", TAI = "Tailoring", MEC = "Mechanics", CMB = "Combat",
    SPE = "Spear", SBU = "SmallBlunt", LBA = "LongBlade", SBA = "SmallBlade",
    MAS = "Masonry", POT = "Pottery", BLA = "Blacksmith", GLA = "Glassmaking",
    HUS = "Husbandry", BUT = "Butchering", TRK = "Tracking",
}

-- The codes of one line exactly as ISRadioInteractions.interact reads them, nothing trimmed: a code
-- of more than four characters is three letters, an operator and, for all but RCP, what tonumber makes
-- of the rest (so a fraction counts), negated by "-". A skill gives experience for a positive amount,
-- whatever the other operator; RCP gives the recipe named after the "RCP" and its operator.
local function radioCodes(line)
    local found, cooling = {}, {}
    for code in string.gmatch(call(line, "getCodes") or "", "[^,]+") do
        if #code > 4 then
            local kind, op, rest = code:sub(1, 3), code:sub(4, 4), code:sub(5)
            if kind == "RCP" then
                found[#found + 1] = { recipe = rest }
            else
                local amount = tonumber(rest)
                if amount and op == "-" then amount = -amount end
                -- Each kind of code starts a cooldown when it is applied, so only the first of a kind in a
                -- line counts, whatever its amount.
                if amount and MEDIA_PERKS[kind] and not cooling[kind] then
                    cooling[kind] = true
                    if amount > 0 then found[#found + 1] = { field = MEDIA_PERKS[kind], amount = amount } end
                end
            end
        end
    end
    return found
end

local function mediaLessons(data, chr, count)
    local heard, xp, recipes, teaches = 0, {}, {}, {}
    local hasHistory = has(chr, "isKnownMediaLine")
    -- ISRadioInteractions records a line's GUID the first time it meets it and skips a later line with the
    -- same GUID before reading its codes, so the lines met earlier in this tape count as met.
    local met = {}
    for i = 0, count - 1 do
        local line = call(data, "getLine", i)
        local guid = call(line, "getTextGuid")
        local keyed = guid ~= nil and guid ~= ""
        local known = hasHistory and keyed and call(chr, "isKnownMediaLine", guid)
        if known then heard = heard + 1 end
        -- A repeat of a line met earlier, heard or not, is skipped whole.
        if not keyed or not met[guid] then
            if keyed then met[guid] = true end
            for _, entry in ipairs(radioCodes(line)) do
                -- What a tape teaches is in every line, heard or not; what is left is in the unheard ones.
                if entry.field then
                    teaches[entry.field] = true
                    if not known then xp[entry.field] = (xp[entry.field] or 0) + entry.amount * 50 end
                elseif not known and entry.recipe ~= "" and not call(chr, "isRecipeActuallyKnown", entry.recipe) then
                    recipes[#recipes + 1] = { text = recipeName(entry.recipe), tone = "good" }
                end
            end
        end
    end
    local cutoff = number(SandboxVars and SandboxVars.LevelForMediaXPCutoff) or F.sandbox("LevelForMediaXPCutoff")
    local skills = {}
    for field, amount in pairs(xp) do
        local perk = Perks and Perks[field]
        local level = perk and number(call(chr, "getPerkLevel", perk))
        if perk then
            local capped = cutoff and level and level >= cutoff
            local value = capped and "no more XP" or "+" .. amount .. " XP"
            skills[#skills + 1] = { text = perkName(perk, field) .. ": " .. value, tone = capped and "bad" or "good" }
        end
    end
    local function byText(a, b) return a.text < b.text end
    table.sort(skills, byText)
    table.sort(recipes, byText)
    local names = {}
    for field in pairs(teaches) do
        local perk = Perks and Perks[field]
        -- Each skill is named once: under the experience left, or here when none of it is left.
        if perk and not xp[field] then names[#names + 1] = perkName(perk, field) end
    end
    table.sort(names)
    return hasHistory and heard or nil, #skills > 0 and skills or nil, #recipes > 0 and recipes or nil,
        #names > 0 and table.concat(names, ", ") or nil
end

function F.mediaInfo(item, ctx)
    if ctx.mediaInfo then return ctx.mediaInfo end
    local info = {}
    local data = call(item, "getMediaData")
    if call(item, "isRecordedMedia") then
        local chr = ctx.chr
        info.title = call(data, "getTranslatedTitle")
        if info.title then info.subtitle = call(data, "getTranslatedSubTitle") end
        info.author = call(data, "getTranslatedAuthor")
        -- The game says each that is true, so a tape both seen and heard says both.
        local said = {}
        if chr and call(item, "hasBeenSeen", chr) then said[#said + 1] = readingText("ContextMenu_Watched", "Already watched") end
        if chr and call(item, "hasBeenHeard", chr) then said[#said + 1] = readingText("ContextMenu_Heard", "Already heard") end
        if #said > 0 then info.status = table.concat(said, ", ") end
    end
    local count = number(call(data, "getLineCount"))
    if count and count > 0 then
        local heard
        heard, info.xp, info.recipes, info.teaches = mediaLessons(data, ctx.chr, count)
        if heard then
            info.lines = heard .. "/" .. count
            info.linesTone = heard == count and "good" or "bad"
        end
    end
    ctx.mediaInfo = info
    return info
end

-- Melee (IsoGameCharacter, CombatManager, HandWeapon) -------------------------

local function get(item, method, ...) return number(call(item, method, ...)) end
local function isMelee(item) return instanceof(item, "HandWeapon") and not call(item, "isRanged") end

local function category(item, name)
    local value = WeaponCategory and WeaponCategory[name]
    return value ~= nil and call(item, "isOfWeaponCategory", value) == true
end

-- The weapon's skill level as the game counts it (IsoGameCharacter.getWeaponLevel):
-- it starts at -1, Axe sets it, every other category adds its level, at most
-- 10 and never below 0. The game reads the item in hand; this reads the item.
local LEVEL = { { "AXE", "Axe" }, { "SPEAR", "Spear" }, { "SMALL_BLADE", "SmallBlade" }, { "LONG_BLADE", "LongBlade" },
    { "BLUNT", "Blunt" }, { "SMALL_BLUNT", "SmallBlunt" } }
function F.weaponLevel(item, ctx)
    if ctx and ctx.item == item and ctx.weaponLevel ~= nil then return ctx.weaponLevel end
    local level = -1
    for index, entry in ipairs(LEVEL) do
        if category(item, entry[1]) then
            local perk = ctx.perk(entry[2])
            level = index == 1 and perk or level + perk
        end
    end
    level = clamp(level, 0, 10)
    if ctx and ctx.item == item then ctx.weaponLevel = level end
    return level
end

-- The crit chance the game rolls on a frontal swing (IsoPlayer.calculateCritChance):
-- the weapon's (already scaled by sharpness), plus 3 per level of its skill
-- (Blunt unless a later category names another), with the sandbox zombies'
-- toughness, kept within 10 to 90. Assumes a full swing from the front.
local CRIT = { { "AXE", "Axe" }, { "LONG_BLADE", "LongBlade" }, { "SPEAR", "Spear" }, { "SMALL_BLADE", "SmallBlade" }, { "SMALL_BLUNT", "SmallBlunt" } }
local function sandbox(name)
    local option = getSandboxOptions and getSandboxOptions():getOptionByName(name)
    return option and number(option:getValue()) or nil
end
F.sandbox = sandbox
function F.alwaysCrits(item) return call(item, "isAlwaysKnockdown") == true end
function F.critChance(item, ctx)
    local base = get(item, "getCriticalChance")
    if not base then return nil end
    if not isMelee(item) then return clamp(base, 0, 100) / 100 end
    if call(item, "isAlwaysKnockdown") then return 1 end
    if call(item, "isTwoHandWeapon") and F.weaponGrip(item, ctx) == "one hand" then base = base - base / 3 end
    local skill = ctx.perk("Blunt")
    for _, entry in ipairs(CRIT) do if category(item, entry[1]) then skill = ctx.perk(entry[2]) end end
    local chance = base + skill * 3
    local toughness = sandbox("ZombieLore.Toughness")
    if toughness == 1 then chance = chance - 6 elseif toughness == 3 then chance = chance + 6 end
    return math.floor(clamp(chance, 10, 90)) / 100
end

-- A critical hit's multiplier, never below 2 (IsoGameCharacter.processHitDamage).
function F.critMultiplier(item)
    local value = get(item, "getCriticalDamageMultiplier")
    return value and math.max(2, value) or nil
end

-- What the hands bring to a hit: the skill bonus for Blunt, Axe and Spear
-- weapons, Strength, and being underweight (CombatManager.getDamage).
local function hands(item, ctx)
    local chr = ctx.chr
    local mod = chr and get(item, "getDamageMod", chr) or 1
    local hitting = chr and get(chr, "getHittingMod") or 1
    local traits = chr and call(chr, "getCharacterTraits")
    local reduction = traits and get(traits, "getTraitDamageDealtReductionModifier") or 1
    return mod * hitting * reduction
end

-- Average damage of one swing for this character, crits included: the
-- weapon's average, times the hands, times 0.3 + 0.1 per weapon level
-- (applyWeaponLevelDamageModifier), times the expected crit.
function F.yourDamage(item, ctx)
    if not isMelee(item) then return nil end
    local low, high = get(item, "getMinDamage"), get(item, "getMaxDamage")
    if not low or not high then return nil end
    local level = F.weaponLevel(item, ctx)
    local chance, multiplier = F.critChance(item, ctx) or 0, F.critMultiplier(item) or 2
    return (low + high) / 2 * hands(item, ctx) * (0.3 + 0.1 * clamp(level, 0, 10)) * (1 + chance * (multiplier - 1))
end

function F.damage(item)
    local low, high = get(item, "getMinDamage"), get(item, "getMaxDamage")
    if not low or not high then return nil end
    return (low + high) / 2
end
function F.damageText(value, item)
    local low, high = get(item, "getMinDamage"), get(item, "getMaxDamage")
    local function short(v) return (string.format("%.2f", v):gsub("%.?0+$", "")) end
    if low and high and math.abs(high - low) > 0.005 then return short(low) .. "-" .. short(high) end
    return short(value)
end

-- Swing speed (IsoGameCharacter.calculateCombatSpeed) without what passes:
-- 0.8 of the weapon's speed, 0.8 of that with an axe unless an Axe Man,
-- 0.03 per weapon level and 0.02 per Fitness level, times 1.15 (the middle of
-- its 1.1 to 1.2 roll), kept within 0.8 to 1.6, then 1.2 times that for a
-- two-handed weapon with a heavy swing (WeaponType.HEAVY).
function F.swingSpeed(item, ctx)
    if not isMelee(item) then return nil end
    local speed = F.swingSpeedBeforeRoll(item, ctx)
    if not speed then return nil end
    speed = clamp(speed * 1.15, 0.8, 1.6)
    if call(item, "isTwoHandWeapon") and call(item, "getSwingAnim") == "Heavy" then speed = speed * 1.2 end
    return speed
end

-- Stamina one swing that lands costs, as a share of the bar
-- (CombatManager.processWeaponEndurance plus applyMeleeEnduranceLoss).
function F.endurance(item, ctx)
    if not isMelee(item) or call(item, "isUseEndurance") == false then return nil end
    local weight = get(item, "getWeight") or 0
    local effective = math.max(1, weight)
    local chr = ctx.chr
    local mods = (chr and get(item, "getFatigueMod", chr) or 1) * (chr and get(chr, "getFatigueMod") or 1) * (get(item, "getEnduranceMod") or 1) * 0.3
    local swing = 0.04 * (effective * 0.18 * mods)
    if trait(chr, "ASTHMATIC") then swing = swing * 1.2 end
    local hit = 0.04 * (weight * 0.28 * mods)
    return swing + hit
end

-- Arm stiffness one swing that lands on one target adds, out of the 100 a body
-- part can take (IsoGameCharacter.addCombatMuscleStrain, addArmMuscleStrain,
-- BodyPart.addStiffness): the weapon's weight x 0.15 x its endurance mod x 0.3,
-- x4, x(targets + 1), x(15 - Strength) / 10, x the weapon's strain
-- (HandWeapon.muscleStrainMod: 1 - 0.075 per level of its skill, times its
-- strain modifier), x0.65, x2.5 and the sandbox's muscle strain factor. A
-- two-handed weapon in both hands strains each arm half as much; in one hand
-- it adds its weight / 1.5 / 10 before the x4 and is not halved. One not in
-- hand is counted as the game equips it, in both hands.
function F.muscleStrain(item, ctx, bothHands)
    if not isMelee(item) or call(item, "isUseEndurance") == false then return nil end
    local factor = sandbox("MuscleStrainFactor") or 1
    local weight = get(item, "getWeight")
    if factor <= 0 or not weight then return nil end
    local chr = ctx.chr
    local twoHanded = call(item, "isTwoHandWeapon") == true
    local oneHanded = twoHanded and not bothHands and F.weaponGrip(item, ctx) == "one hand"
    local strain = weight * 0.15 * (get(item, "getEnduranceMod") or 1) * 0.3 + (oneHanded and weight / 1.5 / 10 or 0)
    strain = strain * 4 * 2 * (15 - ctx.perk("Strength")) / 10
    local mod = chr and get(item, "muscleStrainMod", chr)
    if not mod then
        local perk = call(item, "getPerk")
        local skill = perk and chr and get(chr, "getPerkLevel", perk) or 0
        mod = (1 - 0.075 * skill) * (get(item, "getStrainModifier") or 1)
    end
    strain = strain * mod
    if twoHanded and not oneHanded then strain = strain * 0.5 end
    return strain * 0.65 * 2.5 * factor / 100
end

function F.bothHandsStrain(item, ctx)
    if not ctx.chr or not call(item, "isUseEndurance") or not call(item, "isTwoHandWeapon")
        or F.weaponGrip(item, ctx) ~= "one hand" then return nil end
    local strain = F.muscleStrain(item, ctx, true)
    return strain and strain > 0 and strain or nil
end

-- Hits a tree takes (IsoTree.WeaponHit): its health drops by the tree damage,
-- half again with an axe for an Axe Man, cut to a whole number each hit.
-- Health is 40 for the smallest trees up to 560 for the largest; a middling
-- tree has 160.
F.TREE = { small = 40, middle = 160, large = 560 }
local function hitsToZero(health, damage)
    if not damage or damage <= 0 then return nil end
    local hits = 0
    while health > 0 and hits < 10000 do
        health = math.floor(health - damage + 0.0000001)
        if health < 0 then health = math.ceil(health) end
        hits = hits + 1
    end
    return hits
end
-- Only what the game lets chop a tree (ISChopTreeAction: the ChopTree tag).
function F.treeDamage(item, ctx)
    if not (ItemTag and ItemTag.CHOP_TREE and call(item, "hasTag", ItemTag.CHOP_TREE)) then return nil end
    local damage = get(item, "getTreeDamage")
    if not damage or damage <= 0 then return nil end
    if trait(ctx.chr, "AXEMAN") and category(item, "AXE") then damage = damage * 1.5 end
    return damage
end
function F.treeHits(item, ctx) return hitsToZero(F.TREE.middle, F.treeDamage(item, ctx)) end
function F.treeHitsText(value, item, ctx)
    local large = hitsToZero(F.TREE.large, F.treeDamage(item, ctx))
    return math.floor(value) .. (large and " (largest " .. large .. ")" or "")
end

-- Hits a closed wooden door takes (IsoDoor.WeaponHit): twice the door damage
-- by Strength each hit, with one in ten adding six times more. A weak wooden
-- door has 500 health.
F.DOOR = 500
local STRENGTH = { [0] = 0.5, 0.63, 0.76, 0.89, 1.02, 1.0, 1.15, 1.27, 1.3, 1.45, 1.7 }
function F.doorHits(item, ctx)
    local damage = get(item, "getDoorDamage")
    if not damage or damage <= 0 then return nil end
    local f = STRENGTH[clamp(ctx.perk("Strength"), 0, 10)] or 1
    local each = math.floor(damage * 2 * f) + 0.1 * math.floor(damage * 6 * f)
    if each <= 0 then return nil end
    return math.ceil(F.DOOR / each)
end

-- One point of wear is a one in (the weapon's chance + Maintenance + half
-- the weapon level) roll each hit (InventoryItem.damageCheck, getMaintenanceMod).
local function wearOdds(chance, ctx, item)
    if not chance then return nil end
    local odds = math.floor(chance + ctx.perk("Maintenance") + math.floor(F.weaponLevel(item, ctx) / 2))
    return odds > 0 and odds or nil
end
function F.wearChance(item, ctx)
    if not isMelee(item) then return nil end
    local odds = wearOdds(get(item, "getConditionLowerChance"), ctx, item)
    return odds and 1 / odds or nil
end
function F.hitsLeft(item, ctx)
    if not isMelee(item) then return nil end
    local odds, condition = wearOdds(get(item, "getConditionLowerChance"), ctx, item), F.condition(item)
    if not odds or not condition then return nil end
    return condition * odds
end
function F.headCondition(item)
    if call(item, "hasHeadCondition") == false then return nil end
    local max = get(item, "getHeadConditionMax")
    if not max or max <= 0 then return nil end
    return get(item, "getHeadCondition")
end
function F.headConditionText(value, item) return math.floor(value + 0.5) .. "/" .. math.floor((get(item, "getHeadConditionMax") or value) + 0.5) end
function F.headWearChance(item, ctx)
    if not F.headCondition(item) then return nil end
    local odds = wearOdds(get(item, "getHeadConditionLowerChance"), ctx, item)
    return odds and 1 / odds or nil
end
function F.headHitsLeft(item, ctx)
    local condition = F.headCondition(item)
    local odds = condition and wearOdds(get(item, "getHeadConditionLowerChance"), ctx, item)
    return odds and condition * odds or nil
end
function F.sharpness(item)
    if not call(item, "hasSharpness") then return nil end
    return get(item, "getSharpness")
end

-- Firearms (CombatManager.calculateHitChanceData, HandWeapon) ----------------

local function isGun(item) return instanceof(item, "HandWeapon") and call(item, "isRanged") == true end

-- The range its sights work best at, with Aiming and Eagle Eyed.
function F.sightRange(item, ctx)
    if ctx and ctx.item == item and ctx.sightLow ~= nil then return ctx.sightLow, ctx.sightHigh end
    if not isGun(item) then return nil end
    local sight = call(item, "getActiveSight")
    local low = get(sight, "getMinSightRange") or get(item, "getMinSightRange")
    local high = get(sight, "getMaxSightRange") or get(item, "getMaxSightRange")
    if not low or not high or high <= 0 then return nil end
    local aiming = ctx.perk("Aiming")
    high = high * (1 + aiming / 30) * (trait(ctx.chr, "EAGLE_EYED") and 1.2 or 1)
    low = low * (1 - aiming / 30)
    if trait(ctx.chr, "SHORT_SIGHTED") and not call(ctx.chr, "isWearingGlasses") then high = low end
    if ctx.item == item then ctx.sightLow, ctx.sightHigh = low, high end
    return low, high
end
-- Hit chance at the middle of its best range, standing, calm and in good
-- light: the weapon's (at most 95) plus its Aiming bonus per level, 20 for a
-- Marksman, and the sights' best 15. What changes moment to moment (moving,
-- moodles, wind, dark, distance) is left out.
function F.hitChance(item, ctx)
    if not isGun(item) then return nil end
    local base = get(item, "getHitChance")
    if not base then return nil end
    local chance = math.min(base, 95) + (get(item, "getAimingPerkHitChanceModifier") or 0) * ctx.perk("Aiming")
    if trait(ctx.chr, "MARKSMAN") then chance = chance + 20 end
    if F.sightRange(item, ctx) then chance = chance + 15 end
    return math.min(100, math.floor(clamp(chance, 5, 100)) + 1)
end

-- Ranged crit chance at the same best range (IsoPlayer.calculateCritChance).
function F.gunCrit(item, ctx)
    local base = get(item, "getCriticalChance")
    if not base then return nil end
    if F.alwaysCrits(item) then return 1 end
    local chance = base + (get(item, "getAimingPerkCritModifier") or 0) * ctx.perk("Aiming")
    if F.sightRange(item, ctx) then chance = chance + 15 end
    if trait(ctx.chr, "MARKSMAN") then chance = chance + 10 end
    local toughness = sandbox("ZombieLore.Toughness")
    if toughness == 1 then chance = chance - 6 elseif toughness == 3 then chance = chance + 6 end
    return math.floor(clamp(chance, 10, 90)) / 100
end

-- How far it reaches for this character (HandWeapon.getMaxRange(chr)).
function F.gunRange(item, ctx)
    if not isGun(item) then return nil end
    return F.weaponReach(item, ctx)
end

-- Rounds in the feed. The chamber has its own row.
function F.ammo(item)
    local max = get(item, "getMaxAmmo")
    if not max or max <= 0 then return nil end
    return get(item, "getCurrentAmmoCount")
end
function F.ammoText(value, item)
    return math.floor(value) .. "/" .. math.floor(get(item, "getMaxAmmo") or value)
end
-- How many rounds a full load holds: the magazine's for a gun that takes one.
function F.gunCapacity(item)
    if not isGun(item) then return nil end
    local max = get(item, "getMaxAmmo")
    return max and max > 0 and max or nil
end
-- Its fire mode now, then the others it can be switched to
-- (ISInventoryPaneContextMenu.doChangeFireModeMenu, ContextMenu_FireMode_*).
function F.fireMode(item)
    local mode = call(item, "getFireMode")
    if not mode or mode == "" then return nil end
    local function word(name) return getTextOrNull and getTextOrNull("ContextMenu_FireMode_" .. name) or name end
    local others, modes = {}, call(item, "getFireModePossibilities")
    for i = 0, (modes and modes:size() or 0) - 1 do
        local other = modes:get(i)
        if other ~= mode then others[#others + 1] = word(other) end
    end
    return word(mode) .. (#others > 0 and " (or " .. table.concat(others, ", ") .. ")" or "")
end

-- The aiming and recoil delays count down by 0.625 x GameTime.getMultiplier
-- each frame (IsoGameCharacter.updateAimingDelay and its recoil countdown),
-- and getMultiplier is 1.6 a frame at 30 frames a second
-- (getThirtyFPSMultiplier is getMultiplier / 1.6): 30 a second at normal speed.
F.DELAY_PER_SECOND = 0.625 * 1.6 * 30

-- Seconds to steady the aim: the weapon's aiming time, shorter for the
-- Dextrous and longer for All Thumbs (resetAimingDelay), over how fast Aiming
-- and Marksman steady it (updateAimingDelay).
local function aimRate(ctx) return F.DELAY_PER_SECOND * (1 + 0.05 * ctx.perk("Aiming") + (trait(ctx.chr, "MARKSMAN") and 0.1 or 0)) end
local function aimTrait(ctx) return trait(ctx.chr, "DEXTROUS") and 0.8 or trait(ctx.chr, "ALL_THUMBS") and 1.2 or 1 end
function F.aimingTime(item, ctx)
    if not isGun(item) then return nil end
    local time = get(item, "getAimingTime")
    if not time or time <= 0 then return nil end
    return time * aimTrait(ctx) / aimRate(ctx)
end
-- What a part adds to a gun's aiming time, in the same seconds for this character.
function F.partAimingTime(item, ctx)
    if not instanceof(item, "WeaponPart") then return nil end
    local time = get(item, "getAimingTime")
    return time and time * aimTrait(ctx) / aimRate(ctx) or nil
end
-- What a part adds to a gun's recoil delay, in seconds before the gun's own
-- Aiming and Strength scaling (HandWeapon.getRecoilDelay(chr)).
function F.partRecoilDelay(item)
    if not instanceof(item, "WeaponPart") then return nil end
    local delay = get(item, "getRecoilDelay")
    return delay and delay / F.DELAY_PER_SECOND or nil
end

-- Seconds before the next shot for this character (HandWeapon.getRecoilDelay(chr)).
function F.recoilDelay(item, ctx)
    if not isGun(item) then return nil end
    local delay = (ctx.chr and get(item, "getRecoilDelay", ctx.chr)) or get(item, "getRecoilDelay")
    return delay and delay / F.DELAY_PER_SECOND or nil
end

-- ISReloadWeaponAction.setReloadSpeed, with this gun in the main hand.
function F.reloadSpeed(item, ctx, rack)
    if not isGun(item) then return nil end
    local chr = ctx.chr
    local moodles = call(chr, "getMoodles")
    local panic = not rack and MoodleType and MoodleType.PANIC and get(moodles, "getMoodleLevel", MoodleType.PANIC) or 0
    local speed = 0.8 + (rack and 0.04 or 0.10) * ctx.perk("Reloading") - 0.05 * panic
    local function tagged(method, name)
        local tag = ItemTag and ItemTag[name]
        return tag and call(chr, method, tag)
    end
    local strap = chr and ItemBodyLocation and ItemBodyLocation.AMMO_STRAP and call(chr, "getWornItem", ItemBodyLocation.AMMO_STRAP)
    local fastShells = tagged("hasEquippedTag", "RELOAD_FAST_SHELLS")
    local fastBullets = tagged("hasEquippedTag", "RELOAD_FAST_BULLETS")
    local fastMagazines = tagged("hasEquippedTag", "RELOAD_FAST_MAGAZINES") or tagged("hasWornTag", "RELOAD_FAST_MAGAZINES")
    if fastShells or fastBullets or fastMagazines or call(strap, "getClothingItem") then
        local strapName = call(strap, "getClothingItemName")
        local shells = AmmoType and AmmoType.SHOTGUN_SHELLS and call(item, "getAmmoType") == AmmoType.SHOTGUN_SHELLS
        local fast
        if shells then fast = fastShells or tagged("hasWornTag", "RELOAD_FAST_SHELLS") or strapName == "AmmoStrap_Shells"
        elseif call(item, "getMagazineType") then fast = fastMagazines
        else fast = fastBullets or tagged("hasWornTag", "RELOAD_FAST_BULLETS") or strapName == "AmmoStrap_Bullets" end
        if fast then speed = speed * 1.15 end
    end
    local vehicle = call(chr, "getVehicle")
    if vehicle and call(vehicle, "getDriver") == chr then speed = speed * 0.8 end
    return speed
end

-- Chance to jam as the next round chambers (HandWeapon.checkJam): its own
-- chance by the sandbox, more when worn, and 0.5 more unless Aiming and
-- Strength are high enough to handle the recoil.
function F.jamChance(item, ctx)
    if not isGun(item) then return nil end
    local chance = get(item, "getJamGunChance") or 0
    local max, condition = get(item, "getConditionMax"), get(item, "getCondition")
    if call(item, "isBroken") or not max or max <= 0 or not condition or condition <= 0 then return nil end
    local own = chance * (sandbox("FirearmJamMultiplier") or 1)
    -- A gun that cannot jam never does, however worn.
    if own <= 0 then return 0 end
    local aiming, strength = ctx.perk("Aiming"), ctx.perk("Strength")
    local steady = call(item, "isManuallyRemoveSpentRounds") or ((aiming >= 3 or strength >= 5) and (aiming >= 5 or strength >= 3))
    local total = own + (steady and 0 or 0.5) + (max - condition) / (8 * condition / max)
    return clamp(total * 0.01, 0, 1)
end

-- How far a shot is heard outdoors, by the sandbox's firearm noise.
function F.gunNoise(item)
    if not isGun(item) then return nil end
    local radius = get(item, "getSoundRadius")
    return radius and radius * (sandbox("FirearmNoiseMultiplier") or 1) or nil
end

-- Weapon tooltip and reload details -------------------------------------------

function F.weaponReach(item, ctx)
    return (ctx.chr and get(item, "getMaxRange", ctx.chr)) or get(item, "getMaxRange")
end

function F.weaponGrip(item, ctx)
    local chr = ctx.chr
    if not call(item, "isTwoHandWeapon") then return "one hand" end
    local primary = call(chr, "getPrimaryHandItem") == item
    local secondary = call(chr, "getSecondaryHandItem") == item
    return primary ~= secondary and "one hand" or "both hands"
end

function F.swingSpeedBeforeRoll(item, ctx)
    local base = get(item, "getBaseSpeed")
    if not base or base <= 0 then return nil end
    local speed = 0.8 * base
    if category(item, "AXE") then
        speed = speed * (get(ctx.chr, "getChopTreeSpeed") or (trait(ctx.chr, "AXEMAN") and 1 or 0.8))
    end
    return speed + 0.03 * F.weaponLevel(item, ctx) + 0.02 * ctx.perk("Fitness")
end

function F.swingSpeedRatio(item, ctx)
    if not ctx.chr then return nil end
    local speed = F.swingSpeedBeforeRoll(item, ctx)
    if not speed then return nil end
    local floor = 0.8 * get(item, "getBaseSpeed") * (category(item, "AXE") and 0.8 or 1)
    return speed / floor
end

function F.weaponBlood(item)
    local blood = get(item, "getBloodLevel")
    return blood and blood > 0 and blood or nil
end

function F.sharpnessCap(item)
    if not call(item, "hasSharpness") then return nil end
    local cap = get(item, "getMaxSharpness")
    return cap and cap < 1 and cap or nil
end

function F.headRepairs(item)
    if not call(item, "hasTimesHeadRepaired") then return nil end
    return get(item, "getTimesHeadRepaired")
end

function F.weaponSwingAnimation(item)
    if not (getDebug and getDebug()) then return nil end
    local swing = call(item, "getSwingAnim")
    return swing and swing ~= "" and swing or nil
end

local function ammoKey(item)
    local ammo = call(item, "getAmmoType")
    return ammo and (call(ammo, "getItemKey") or tostring(ammo)) or nil
end
function F.liveAmmoName(item) return nameOf(ammoKey(item)) end

local function magazineType(item)
    local magazine = call(item, "getMagazineType")
    return magazine and magazine ~= "" and magazine or nil
end
function F.magazineName(item) return nameOf(magazineType(item)) end

-- CombatManager calls damageCheck with the Maintenance bonus disabled for
-- shots. A dry trigger pull does not count as a shot.
function F.shotWear(item)
    if call(item, "isMelee") or call(item, "isBareHands") then return nil end
    local odds = get(item, "getConditionLowerChance")
    -- Rand.Next returns zero when the bound is zero or less.
    return odds and 1 / math.max(1, odds) or nil
end

local function reloadType(item, name)
    return WeaponReloadType and WeaponReloadType[name] ~= nil and call(item, "getWeaponReloadType") == WeaponReloadType[name]
end

-- The game times these events in milliseconds at speed 1 on the server.
-- Local actions finish on animation events. Use the same server times for
-- this estimate, assuming the hovered gun is in the main hand.
function F.loadsAllRounds(item) return call(item, "isInsertAllBulletsReload") == true end

function F.loadRoundsLabel(item)
    if get(item, "getMaxAmmo") == 2 and AmmoType and call(item, "getAmmoType") == AmmoType.SHOTGUN_SHELLS then
        return "Load up to two shells"
    end
    return "Load all available rounds"
end

function F.loadRoundTime(item, ctx)
    if magazineType(item) or not call(item, "getAmmoType") then return nil end
    local seconds = 1
    if reloadType(item, "SHOTGUN") then seconds = 0.833
    elseif reloadType(item, "REVOLVER") then seconds = 0.95
    elseif reloadType(item, "BOLT_ACTION_NO_MAG") then seconds = 0.59
    elseif reloadType(item, "DOUBLE_BARREL_SHOTGUN") then seconds = 2.5 end
    return seconds / F.reloadSpeed(item, ctx)
end

function F.magazineTime(item, ctx, seconds)
    if not magazineType(item) then return nil end
    return seconds / F.reloadSpeed(item, ctx)
end

function F.rackTime(item, ctx)
    if not ISReloadWeaponAction or not ISReloadWeaponAction.canRack or not ISReloadWeaponAction.canRack(item) then return nil end
    local seconds = reloadType(item, "SHOTGUN") and 0.6 or 1.2
    return seconds / F.reloadSpeed(item, ctx, true)
end

-- Clothing (IsoGameCharacter.getBodyPartClothingDefense, Clothing.getDefForPart) --

local function covers(item, part, coverage)
    local set = coverage[item]
    if not set then
        set = {}
        local parts = call(item, "getCoveredParts")
        for i = 0, (parts and parts:size() or 0) - 1 do
            local covered = parts:get(i)
            if covered then set[covered] = true end
        end
        coverage[item] = set
    end
    return set[part] == true
end

local function wornClothing(chr)
    local result = {}
    local worn = chr and call(chr, "getWornItems")
    for i = 0, (worn and worn:size() or 0) - 1 do
        local entry = worn:get(i)
        local item = entry and entry:getItem()
        if item and instanceof(item, "Clothing") then result[#result + 1] = item end
    end
    return result
end

local function clothingComparison(item, ctx, others)
    local comparison = ctx and ctx.clothingComparison
    if comparison and comparison.item == item and comparison.others == others then return comparison end
    local skip = { [item] = true }
    if others then
        for _, other in ipairs(others) do skip[other] = true end
    end
    comparison = { item = item, others = others, skip = skip, coverage = {} }
    if ctx and ctx.item == item then ctx.clothingComparison = comparison end
    return comparison
end

-- A part's bite and scratch protection now and with this item on in place
-- of what it would take off: every layer covering the part adds up, at most
-- 100. A part only what comes off covers shows what is lost there.
function F.partDefense(item, ctx, others, part)
    if not part or not instanceof(item, "Clothing") then return nil end
    local comparison = clothingComparison(item, ctx, others)
    local mine = covers(item, part, comparison.coverage)
    local touched = mine
    if not mine and others then
        for _, other in ipairs(others) do
            if instanceof(other, "Clothing") and covers(other, part, comparison.coverage) then touched = true; break end
        end
    end
    if not touched then return nil end
    comparison.worn = comparison.worn or wornClothing(ctx.chr)
    local bite, scratch, keptBite, keptScratch = 0, 0, 0, 0
    for _, worn in ipairs(comparison.worn) do
        if covers(worn, part, comparison.coverage) then
            local layerBite = get(worn, "getDefForPart", part, true, false) or 0
            local layerScratch = get(worn, "getDefForPart", part, false, false) or 0
            bite, scratch = bite + layerBite, scratch + layerScratch
            if not comparison.skip[worn] then keptBite, keptScratch = keptBite + layerBite, keptScratch + layerScratch end
        end
    end
    local before = { bite = math.min(100, bite), scratch = math.min(100, scratch) }
    local after = {
        bite = math.min(100, keptBite + (mine and get(item, "getDefForPart", part, true, false) or 0)),
        scratch = math.min(100, keptScratch + (mine and get(item, "getDefForPart", part, false, false) or 0)),
    }
    return after, before
end

-- Wearables -----------------------------------------------------------------

function F.isShoe(item)
    return ItemBodyLocation ~= nil and call(item, "getBodyLocation") == ItemBodyLocation.SHOES
end

-- The stomp the replaced shoes give, or CombatManager's 0.5 with none worn.
function F.stompAgainst(worn)
    if worn == nil then return 0.5 end
    return number(call(worn, "getStompPower"))
end

function F.stompPower(item)
    local power = get(item, "getStompPower")
    if power == nil then return nil end
    -- Only shoes are what CombatManager stomps with, so a plain pair says so too.
    if power ~= 1 or F.isShoe(item) then return power end
end

function F.garmentResistance(item, method)
    local value = get(item, method)
    if value == nil then return nil end
    if not call(item, "isCosmetic") and (method == "getInsulation" or value > 0) then return value end
end

function F.wearableCondition(item)
    local value = F.condition(item)
    if not value then return nil end
    if instanceof(item, "Clothing") then
        if not call(item, "isCosmetic") then return value end
        if value < F.conditionMax(item) or itemTag(item, "SHOW_CONDITION") or (get(item, "getMechanicType") or 0) > 0 then
            return value
        end
    else
        return value
    end
end

local function wearableTag(item, key)
    local tag = ItemTag and ItemTag[key]
    return tag ~= nil and call(item, "hasTag", tag) == true
end

-- Clothing.DoTooltip distinguishes an empty fitting from ordinary clothing.
function F.breathingPart(item, part)
    if part == "Filter" then
        if wearableTag(item, "GAS_MASK") or wearableTag(item, "RESPIRATOR") or wearableTag(item, "IMPROVISED_GAS_MASK") then
            return call(item, "hasFilter") and call(item, "getFilterType") or false
        end
        if wearableTag(item, "GAS_MASK_NO_FILTER") or wearableTag(item, "RESPIRATOR_NO_FILTER") then return false end
    else
        if wearableTag(item, "SCBA") then
            return call(item, "hasTank") and call(item, "getTankType") or false
        end
        if wearableTag(item, "SCBANO_TANK") then return false end
    end
end

function F.breathingCharge(item, part)
    local stock = F.breathingPart(item, part)
    local extra = part == "Filter" and (get(item, "getCorpseSicknessDefense") or 0) > 0 and call(item, "hasFilter")
    if stock or extra then return get(item, "getUsedDelta") end
end

-- The charge worn at this exposure (Clothing.drainGasMask, defines.lua).
function F.filterLife(item, ctx)
    if (get(item, "getCorpseSicknessDefense") or 0) <= 0 then return nil end
    if not call(item, "hasFilter") then return nil end
    local charge = get(item, "getUsedDelta")
    if charge == nil then return nil end
    local body = call(ctx.chr, "getBodyDamage")
    local base = get(body, "GetBaseCorpseSickness")
    if not base then return nil end
    if base <= 0 then return nil, 0 end
    local filter = call(item, "getFilterType")
    if not filter then return nil end
    local manager = getScriptManager and getScriptManager()
    local script = call(manager, "getItem", filter)
    local use = get(script, "getUseDelta")
    local day = dayMinutes()
    if not use or use <= 0 or not day then return nil end

    -- The game counts from six bodies and caps the rate at its maximum count.
    local corpses, capped
    if BodyDamage and BodyDamage.getSicknessFromCorpsesRate then
        local ok, rate = pcall(BodyDamage.getSicknessFromCorpsesRate, 6)
        if ok and number(rate) and rate > 0 then
            corpses = 5 + math.floor(base / rate + 0.5)
            local more, nextRate = pcall(BodyDamage.getSicknessFromCorpsesRate, corpses + 1)
            capped = more and number(nextRate) and nextRate <= base
        end
    end
    return charge / (base * 0.3 * use * 2 * day), corpses, capped
end

function F.pillowRest(item)
    if wearableTag(item, "PILLOW") then return 5 end
end

-- Bags (InventoryContainer) ---------------------------------------------------

-- What it holds for this character: Organized and Disorganized change it.
function F.capacity(item, ctx)
    if not instanceof(item, "InventoryContainer") then return nil end
    return (ctx.chr and get(item, "getEffectiveCapacity", ctx.chr)) or get(item, "getCapacity")
end
function F.maxItemSize(item) local v = get(item, "getMaxItemSize"); return v and v > 0 and v or nil end
-- What it and what is in it weigh on you when worn (getEquippedWeight).
function F.bagCarried(item)
    if not instanceof(item, "InventoryContainer") then return nil end
    return get(item, "getEquippedWeight")
end
-- The bag speed fields have no Lua getter. Loaded script bodies come in
-- source/body pairs, oldest first. The last assignment to a field wins.
local scripted = setmetatable({}, { __mode = "k" })
function F.scriptNumber(item, key)
    local script = call(item, "getScriptItem")
    if not script then return nil end
    scripted[script] = scripted[script] or {}
    local cached = scripted[script][key]
    if cached ~= nil then return cached or nil end
    local found = false
    local bodies = call(script, "getLoadedScriptBodies")
    local field = "^%s*" .. key:lower() .. "%s*=%s*(%S+)%s*$"
    for i = (bodies and bodies:size() or 0) - 1, 1, -2 do
        local body = tostring(bodies:get(i)):lower():gsub("/%*.-%*/", ""):match("%b{}")
        if body then
            -- Item.Load treats nested blocks separately from item fields.
            body = body:sub(2, -2):gsub("%b{}", ",")
            for entry in body:gmatch("([^,]*),") do
                local value = entry:match(field)
                if value then found = tonumber((value:gsub("[fd]$", ""))) or found end
            end
        end
        if found then break end
    end
    scripted[script][key] = found
    return found or nil
end

-- A bag slows a run more the fuller it is: its modifier counts half again
-- when full (IsoGameCharacter.calcRunSpeedModByBag).
function F.bagRunSpeed(item, ctx)
    local mod = F.scriptNumber(item, "RunSpeedModifier")
    if not mod or mod == 1 then return nil end
    local contents = get(item, "getContentsWeight")
    if not contents then return nil end
    local capacity = F.capacity(item, ctx) or 0
    local fill = capacity > 0 and contents / capacity or 0
    return 1 + (mod - 1) * (1 + fill / 2)
end

function F.wearableRun(item, ctx)
    local mod
    if instanceof(item, "InventoryContainer") then mod = F.bagRunSpeed(item, ctx)
    else mod = get(item, "getRunSpeedModifier") end
    return mod and (mod - 1) * 100 or nil
end

function F.wearableCombat(item)
    local mod
    if instanceof(item, "InventoryContainer") then mod = F.scriptNumber(item, "CombatSpeedModifier")
    else mod = get(item, "getCombatSpeedModifier") end
    return mod and (mod - 1) * 100 or nil
end

function F.bagBlood(item)
    if call(item, "getBloodClothingType") then return get(item, "getBloodLevel") end
end

-- InventoryContainer.DoTooltip previews the direct contents, newest first,
-- showing each name once. The card has room for the rest with Shift.
function F.bagContents(item)
    local items = call(call(item, "getItemContainer"), "getItems")
    local names, seen = {}, {}
    for i = (items and items:size() or 0) - 1, 0, -1 do
        local entry = items:get(i)
        local name = call(entry, "getName") or call(entry, "getDisplayName")
        if name and not seen[name] then
            seen[name] = true
            names[#names + 1] = { text = name }
        end
    end
    if #names > 0 then return names end
end

-- Food -------------------------------------------------------------------

local ROT = { 1.7, 1.4, 1, 0.7, 0.4 }
local FRIDGE = { 0.4, 0.3, 0.2, 0.1, 0.03, 0 }
local NEVER_SPOILS = 1000000000
local COOK_HEAT = 1.600000023841858 -- Food.update compares to a Java float.
local TIP_HEAT = 1.6 -- Food.DoTooltip widens the heat to a double and compares to 1.6d.

local function foodTag(item, name)
    local tag = ItemTag and ItemTag[name]
    return tag ~= nil and call(item, "hasTag", tag) == true
end

local function foodContainer(item)
    return call(item, "getOutermostContainer") or call(item, "getContainer")
end

function F.foodFreshness(item)
    if call(item, "isFertilized") then return "Fresh" end
    local age, fresh, rotten = get(item, "getAge"), get(item, "getOffAge"), get(item, "getOffAgeMax")
    if not age or not fresh or not rotten then return nil end
    -- Food.getName writes Burnt in place of any age word.
    if call(item, "isBurnt") then return nil end
    if fresh < NEVER_SPOILS and age < fresh then return "Fresh" end
    if rotten < NEVER_SPOILS and age >= rotten then return "Rotten" end
    if rotten < NEVER_SPOILS and age >= fresh then return "Stale" end
end

function F.foodFreshnessBar(item)
    local age, fresh, rotten = get(item, "getAge"), get(item, "getOffAge"), get(item, "getOffAgeMax")
    if not age or not fresh or not rotten or rotten >= NEVER_SPOILS or rotten <= 0 then return nil end
    if call(item, "isFertilized") then return 1 end
    if age >= rotten then return 0 end
    if fresh > 0 and age < fresh then return 0.5 + 0.5 * clamp(1 - age / fresh, 0, 1) end
    return 0.05 + 0.45 * clamp(1 - (age - fresh) / math.max(1, rotten - fresh), 0, 1)
end

function F.foodPreparation(item)
    if call(item, "isBurnt") then return "Burnt" end
    if foodTag(item, "HIDE_COOKED") then return nil end
    if call(item, "isCooked") then
        if foodTag(item, "GRILLED") then return "Grilled" end
        if foodTag(item, "TOASTABLE") then return "Toasted" end
        return "Cooked"
    end
    if call(item, "isIsCookable") and not foodTag(item, "HIDE_UNCOOKED") then return "Uncooked" end
end

-- Food.updateAge uses square electricity and the grid clock. Food.isFreezing
-- and Food.isThawing use the appliance's power instead.
local function foodCooling(container)
    if not call(container, "isFridge") and not call(container, "isFreezer") then return false end
    if call(call(container, "getSourceGrid"), "haveElectricity") then return true end
    local shutDay = getSandboxOptions and get(getSandboxOptions(), "getElecShutModifier")
    local worldHour = getGameTime and get(getGameTime(), "getWorldAgeHours")
    return shutDay and shutDay > -1 and worldHour and worldHour < shutDay * 24
end

local function foodAgeRate(item)
    local rot = ROT[sandbox("FoodRotSpeed") or 3] or 1
    if foodCooling(foodContainer(item)) then return rot * (FRIDGE[sandbox("FridgeFactor") or 3] or 0.2) end
    return rot
end

function F.foodShelfLife(item, method)
    local days = get(item, method)
    if days and days >= 0 and days < NEVER_SPOILS then return days end
end

local function foodHoursUntil(item, method)
    if call(item, "isFertilized") then return nil end
    local days, age = F.foodShelfLife(item, method), get(item, "getAge")
    if not days or not age or age >= days then return nil end
    local rate = foodAgeRate(item)
    if rate > 0 then return (days - age) * 24 / rate end
end
function F.staleIn(item) return foodHoursUntil(item, "getOffAge") end
function F.rottenIn(item) return foodHoursUntil(item, "getOffAgeMax") end

function F.foodAging(item)
    local age = get(item, "getAge")
    local limit = F.foodShelfLife(item, "getOffAgeMax") or F.foodShelfLife(item, "getOffAge")
    if not age or not limit or age >= limit or call(item, "isFertilized") then return nil end
    if foodAgeRate(item) == 0 then
        return call(item, "isFrozen") and "Stopped here even after thawing" or "Stopped here"
    end
    if call(item, "isFrozen") then return "Paused while frozen" end
end

function F.foodFreezeProgress(item)
    local progress = get(item, "getFreezingTime")
    if progress and progress > 0 and progress < 100 then return progress / 100 end
end

function F.foodCookable(item)
    return call(item, "isIsCookable") and not call(item, "isFrozen") and not call(item, "isBurnt")
end

function F.foodCookingProgress(item)
    if not F.foodCookable(item) or (get(item, "getHeat") or 0) <= TIP_HEAT then return nil end
    local time, cook, burn = get(item, "getCookingTime"), get(item, "getMinutesToCook"), get(item, "getMinutesToBurn")
    if not time or not cook or not burn then return nil end
    if time > cook and burn > cook then return clamp((time - cook) / (burn - cook), 0, 1), "Burning" end
    if cook > 0 then return clamp(time / cook, 0, 1), "Cooking" end
    if burn > 0 then return clamp(time / burn, 0, 1), "Burning" end
end

-- Java rounds each float operation to the nearest value, ties to even.
local LOG_2 = math.log(2)
local function foodFloat(value)
    if value == 0 then return 0 end
    local a = math.abs(value)
    local exponent = math.floor(math.log(a) / LOG_2)
    if 2 ^ exponent > a then exponent = exponent - 1
    elseif 2 ^ (exponent + 1) <= a then exponent = exponent + 1 end
    local step = 2 ^ math.max(-149, exponent - 23)
    local scaled = a / step
    local rounded = math.floor(scaled)
    if scaled - rounded > 0.5 or (scaled - rounded == 0.5 and rounded % 2 == 1) then rounded = rounded + 1 end
    return (value < 0 and -1 or 1) * rounded * step
end

local APPLIANCE_C = { microwave = 130, barbecue = 80, barbecuepropane = 80,
    fireplace = 80, woodstove = 80, brazier = 80, campfire = 80 }

-- Food.update adds a Java float each minute and acts only past the limit.
-- Bound the calculation for modded food with exceptionally long cook times.
local function minutesUntilCookLimit(done, goal, heat)
    local rate = foodFloat(foodFloat(heat) / 1.5)
    local estimate = math.max(1, math.floor((goal - done) / rate) + 1)
    for minute = 1, 256 do
        local progress = foodFloat(done + rate)
        if progress > goal then return minute end
        if progress == done then return nil end
        done = progress
    end
    return estimate
end

-- Estimate at constant heat; a cold container slows the item as it cools.
function F.foodCookEstimate(item, burning)
    if not F.foodCookable(item) then return nil end
    local cook, burn, done = get(item, "getMinutesToCook"), get(item, "getMinutesToBurn"), get(item, "getCookingTime")
    if not cook or not burn or not done then return nil end
    local cooked = call(item, "isCooked")
    -- Food.update swaps items such as bread slices before it checks for burning.
    local replaces = not cooked and call(item, "getReplaceOnCooked") ~= nil and not call(item, "isRotten")
    local burnsFirst = (cook <= 0 or burn <= cook) and not cooked
    if burning and replaces then return nil end
    if not burning and (cooked or not replaces and (burnsFirst or cook <= 0)) then return nil end
    local container = foodContainer(item)
    local ambient = get(container, "getTemperature") or 1
    if burning and not burnsFirst and (not cooked or ambient <= COOK_HEAT) then return nil end

    local target = ambient
    if target <= COOK_HEAT then
        local dial = get(call(container, "getParent"), "getMaxTemperature")
        local celsius = dial and dial > 60 and dial or APPLIANCE_C[call(container, "getType")] or 200
        target = 1 + celsius / 100
    end
    target = math.min(3, target)
    local minutes = minutesUntilCookLimit(done, burning and burn or math.min(cook, burn), target)
    if not minutes then return nil end
    return minutes, (target - 1) * 100
end

local function truncate(value) return value < 0 and math.ceil(value) or math.floor(value) end

function F.foodPoints(value)
    return truncate(foodFloat(foodFloat(value) * 100))
end

local HALF_CENT = foodFloat(0.005)
function F.foodLabelNumber(value)
    return truncate(foodFloat(foodFloat(foodFloat(value) + HALF_CENT) * 100)) / 100
end

function F.foodHunger(item)
    if not foodTag(item, "HIDE_HUNGER_CHANGE") then return get(item, "getHungerChange") end
end

local function foodDebug()
    return getDebug and getDebug() == true
end

function F.foodDebugInfo()
    return foodDebug() and getDebugOptions and call(getDebugOptions(), "getBoolean", "Tooltip.Info") == true
end

function F.foodFertilized(item)
    if not call(item, "isFertilized") then return nil end
    local elapsed, hatch = get(item, "getFertilizedTime"), get(item, "getTimeToHatch")
    if not elapsed or not hatch then return nil end
    if foodDebug() then return elapsed .. " / " .. hatch end
    if elapsed > 0 and hatch / elapsed < 4 then return true end
end

function F.foodRawDanger(item)
    if call(item, "isCooked") or call(item, "isBurnt") or not call(item, "isbDangerousUncooked") then return nil end
    return foodTag(item, "EGG") and "egg" or "raw"
end

-- Item.DoParam reads the last comma-terminated flag at item scope. The
-- loaded script bodies are available to Lua even though the flag has no getter.
local function cookingMoodFlag(body, flag)
    local depth, start = 0, 1
    local base = body:find("{", 1, true) and 1 or 0
    for i = 1, #body do
        local char = body:sub(i, i)
        if char == "{" then
            depth, start = depth + 1, i + 1
        elseif char == "}" then
            depth, start = depth - 1, i + 1
        elseif char == "," then
            if depth == base then
                local key, value = body:sub(start, i - 1):match("^%s*([^=]-)%s*=%s*(.-)%s*$")
                if key and key:lower() == "removeunhappinesswhencooked" then flag = value:lower() == "true" end
            end
            start = i + 1
        end
    end
    return flag
end

local cookingMood = {}
function F.foodCookRemovesUnhappiness(item)
    if call(item, "isCooked") or call(item, "isBurnt") then return nil end
    local script = call(item, "getScriptItem")
    if not script then return nil end
    local key, version = fullType(item), call(script, "getScriptVersion")
    local saved = key and cookingMood[key]
    if saved and saved.script == script and saved.version == version then return saved.flag end
    local bodies, flag = call(script, "getLoadedScriptBodies"), false
    for i = 1, bodies and bodies:size() - 1 or -1, 2 do
        flag = cookingMoodFlag(bodies:get(i), flag)
    end
    if key then cookingMood[key] = { script = script, version = version, flag = flag } end
    return flag
end

function F.foodContents(item, method)
    local items = call(item, method)
    local order, counts = {}, {}
    for i = 0, items and items:size() - 1 or -1 do
        local name = nameOf(items:get(i))
        if name then
            if not counts[name] then order[#order + 1], counts[name] = name, 0 end
            counts[name] = counts[name] + 1
        end
    end
    for i, name in ipairs(order) do
        if counts[name] > 1 then order[i] = name .. " x" .. counts[name] end
    end
    if #order > 0 then return table.concat(order, ", ") end
end

function F.foodTainted(item)
    local options = getSandboxOptions and getSandboxOptions()
    local option = call(options, "getOptionByName", "EnableTaintedWaterText")
    return call(item, "isTainted") and call(option, "getValue") == true
end

function F.foodLabel(item, ctx)
    local chr = ctx.chr
    if F.foodDebugInfo() or trait(chr, "NUTRITIONIST") or trait(chr, "NUTRITIONIST2") then return "values" end
    if not chr or not call(item, "isPackaged") then return nil end
    if trait(chr, "ILLITERATE") then return "illiterate" end
    if call(chr, "tooDarkToRead") then return "dark" end
    local data = call(item, "getModData")
    if not data or rawget(data, "NoLabel") == nil then return "values" end
end

-- Weapon parts ----------------------------------------------------------------

-- The slot a part goes in, in the game's words (Tooltip_weapon_Scope and the like).
function F.partSlot(item)
    if not instanceof(item, "WeaponPart") then return nil end
    local slot = call(item, "getPartType")
    if not slot or slot == "" then return nil end
    return getTextOrNull and getTextOrNull("Tooltip_weapon_" .. slot) or slot
end

-- WeaponPart.DoBatteryTooltip also reads this from the mounted part itself.
function F.partBattery(item)
    if not ItemTag or not ItemTag.USES_BATTERY or not call(item, "hasTag", ItemTag.USES_BATTERY) then return nil end
    if ItemTag.HIDE_REMAINING and call(item, "hasTag", ItemTag.HIDE_REMAINING) then return nil end
    return get(item, "getCurrentUsesFloat")
end

-- Light (DrainableComboItem.update, TorchInfo) ---------------------------------

-- Hours of light left, by the game's two drains for a lit light (DrainableComboItem.update, read with
-- javap), each only if its flag is set. UseWhileEquipped spends a use every ten game minutes, only
-- while the item is in a hand or attached; a light with only that flag is lit in a hand, so it is
-- taken to be held. UseWhileUnequipped adds the game's multiplier (GameTime.getMultiplier) toward
-- ticksPerEquipUse each update, held or not, and GameTime.update moves the clock a game minute in
-- 2 x the day's minutes of that multiplier, so it spends 2 x day / ticksPerEquipUse uses a minute.
-- A light with neither flag spends nothing.
local function inHand(item, ctx)
    local chr = ctx and ctx.chr
    return call(chr, "getPrimaryHandItem") == item or call(chr, "getSecondaryHandItem") == item
        or call(chr, "isAttachedItem", item) == true
end

function F.lightHours(item, ctx)
    if not instanceof(item, "DrainableComboItem") or not emittingLight(item) then return nil end
    local uses = F.uses(item)
    if not uses then return nil end
    local perMinute = 0
    local equipped, unequipped = call(item, "isUseWhileEquiped") ~= false, call(item, "isUseWhileUnequiped") == true
    if unequipped then
        local day, ticks = dayMinutes(), number(call(item, "getTicksPerEquipUse")) or 30
        if not day or ticks <= 0 then return nil end
        perMinute = 2 * day / ticks
    end
    if equipped and (not unequipped or inHand(item, ctx)) then perMinute = perMinute + 0.1 end
    if perMinute <= 0 then return nil end
    return uses / perMinute / 60
end
-- How wide a light's beam is, from its cone; all round where it has none.
function F.beam(item)
    if not emittingLight(item) then return nil end
    local dot = call(item, "isTorchCone") and get(item, "getTorchDot")
    if not dot or dot <= -1 or dot >= 1 then return "All directions" end
    return math.deg(math.acos(dot)) * 2
end
-- Hours a radio's battery lasts while on (power drains by its use delta each minute).
function F.radioHours(item)
    if not instanceof(item, "Radio") then return nil end
    local data = call(item, "getDeviceData")
    if not data or not call(data, "getIsBatteryPowered") then return nil end
    local power, delta = get(data, "getPower"), get(data, "getUseDelta")
    if not power or not delta or delta <= 0 then return nil end
    return power / (delta * 60)
end
function F.radioRange(item)
    local data = call(item, "getDeviceData")
    return data and call(data, "getIsTwoWay") and get(data, "getTransmitRange") or nil
end

-- The skill a weapon uses and trains, with this character's level in it.
function F.weaponSkill(item, ctx)
    local perk = call(item, "getPerk")
    if not perk then return nil end
    local name = call(perk, "getName") or tostring(perk)
    local level = ctx and ctx.chr and number(call(ctx.chr, "getPerkLevel", perk))
    return tostring(name) .. (level and " (yours: " .. level .. ")" or "")
end

-- How long it keeps a fire going, by the game's own fuel rules (ISCampingMenu).
function F.fuel(item)
    local menu = ISCampingMenu
    if not menu or not menu.isValidFuel or not menu.getFuelDurationForItem then return nil end
    local ok, valid = pcall(menu.isValidFuel, item)
    if ok and valid then
        local measured, minutes = pcall(menu.getFuelDurationForItem, item)
        if measured and number(minutes) and minutes > 0 then return minutes end
    end
end

-- Misc item details ----------------------------------------------------------

local function localized(key, fallback)
    return getTextOrNull and getTextOrNull(key) or fallback
end

-- The charge the stock tooltip draws as a bar (InventoryItem.DoTooltip),
-- which it leaves off an item that hides it.
function F.drainableCharge(item)
    if not instanceof(item, "DrainableComboItem") or itemTag(item, "HIDE_REMAINING") then return nil end
    return get(item, "getCurrentUsesFloat")
end

function F.rodBreakProduct(item)
    if not F.rod(item) then return nil end
    local config = fishing()
    local replacements = config and config.breakRodReplacement
    return replacements and nameOf(replacements[fullType(item)]) or nil
end

-- The line wear events left in the line on this rod, from its live condition.
function F.rodLineWears(item)
    if not F.rod(item) then return nil end
    local data, config = modData(item), fishing()
    local line = data and data.fishing_LineType or "Base.FishingLine"
    return F.lineWears(config and config.line and number(config.line[line]), F.rodLineCondition(item))
end

function F.trapPrey(item)
    -- ISTrapMenu's bait test: food that is not cooked, has nothing added and is not a drink.
    if not TrapAnimals or not instanceof(item, "Food") or call(item, "isCooked") or call(item, "haveExtraItems")
        or call(item, "getCustomMenuOption") == "Drink" then return nil end
    local kind, names = fullType(item), {}
    for _, animal in ipairs(TrapAnimals) do
        if animal.baits and animal.baits[kind] then
            local key = animal.type == "squirrel" and "IGUI_ItemCat_Squirrel" or "IGUI_Animal_Group_" .. animal.type
            local fallback = animal.type:sub(1, 1):upper() .. animal.type:sub(2)
            names[#names + 1] = localized(key, fallback)
        end
    end
    return #names > 0 and table.concat(names, ", ") or nil
end

function F.seedStageHours(item, ctx)
    local prop = cardPlant(item, ctx)
    local hours = prop and number(prop.timeToGrow)
    if not hours or hours <= 0 then return nil end
    local option = getSandboxOptions and call(getSandboxOptions(), "getOptionByName", "FarmingSpeedNew")
    local speed = get(option, "getValue")
    return speed and speed > 0 and hours / speed or hours
end

local function timeText(hour, minute)
    if hour and minute then return string.format("%d:%02d", hour, minute) end
end

function F.clockTime(item)
    if not (instanceof(item, "AlarmClock") or instanceof(item, "AlarmClockClothing")) then return nil end
    local clock = getGameTime and getGameTime()
    local minutes = get(clock, "getMinutes")
    return minutes and timeText(get(clock, "getHour"), math.floor(minutes / 10) * 10) or nil
end

function F.alarmTime(item)
    if call(item, "isAlarmSet") then return timeText(get(item, "getHour"), get(item, "getMinute")) end
end

function F.animalType(item)
    local kind = call(call(item, "getAnimal"), "getAnimalType")
    return kind and localized("IGUI_AnimalType_" .. kind, kind) or nil
end

function F.animalSex(item)
    local female = call(call(item, "getAnimal"), "isFemale")
    if female == nil then return nil end
    return female and localized("IGUI_Animal_Female", "Female") or localized("IGUI_Animal_Male", "Male")
end

local function debugField(object, fieldName)
    if not (object and getDebug and getDebug() and getNumClassFields and getClassField and getClassFieldVal) then return nil end
    for index = 0, getNumClassFields(object) - 1 do
        local field = getClassField(object, index)
        if field:getName() == fieldName then return getClassFieldVal(object, field) end
    end
end

local function animalCheat(ctx)
    if ctx.animalCheat == nil then
        ctx.animalCheat = debugField(getCore and getCore(), "animalCheat") == true
    end
    return ctx.animalCheat
end

local function husbandry(ctx)
    local player = getPlayer and getPlayer()
    if player and Perks and Perks.Husbandry then return get(player, "getPerkLevel", Perks.Husbandry) or 0 end
    return skill(ctx, "Husbandry")
end

function F.animalAge(item, ctx)
    local animal = call(item, "getAnimal")
    if animal then return call(animal, "getAgeText", animalCheat(ctx), husbandry(ctx)) end
end

function F.animalHealth(item, ctx)
    local animal = call(item, "getAnimal")
    if animal then return call(animal, "getHealthText", animalCheat(ctx), husbandry(ctx)) end
end

function F.animalAppearance(item, ctx)
    local animal = call(item, "getAnimal")
    if animal then return call(animal, "getAppearanceText", animalCheat(ctx)) end
end

function F.animalStress(item, ctx)
    local animal = call(item, "getAnimal")
    if not animal or not animalCheat(ctx) then return nil end
    local stress = get(animal, "getStress")
    if stress then return math.floor(stress + 0.5) end
end

function F.animalAcceptance(item, ctx)
    local animal = call(item, "getAnimal")
    if not animal or not animalCheat(ctx) then return nil end
    local holder = debugField(animal, "heldBy")
    local acceptance = holder and get(animal, "getAcceptanceLevel", holder)
    if acceptance then return math.floor(acceptance + 0.5) end
end

local compassKeys = { N = 9, NW = 8, W = 7, SW = 4, S = 1, SE = 2, E = 3, NE = 6 }
local compassNames = { N = "North", NW = "Northwest", W = "West", SW = "Southwest", S = "South",
    SE = "Southeast", E = "East", NE = "Northeast" }
function F.compass(item)
    if not itemTag(item, "COMPASS") or not call(item, "isInPlayerInventory") then return nil end
    local owner = call(call(item, "getOutermostContainer"), "getParent")
    local direction = tostring(call(owner, "getDir"))
    local key = compassKeys[direction]
    return key and localized("Tooltip_compass_" .. key, "Compass heading: " .. compassNames[direction] .. ".") or nil
end

function F.itemCategory(item)
    local name = call(item, "getDisplayCategory") or call(item, "getCategory")
    if not name or name == "" then return nil end
    return localized("IGUI_ItemCat_" .. name, name)
end

function F.researchable(item, ctx)
    if not ctx.chr then return nil end
    local recipes = call(call(item, "getScriptItem"), "getResearchableRecipes", ctx.chr)
    local count = get(recipes, "size")
    return count and count > 0 and count or nil
end

function F.favoriteInput(item, ctx)
    return ctx.chr and call(call(item, "getScriptItem"), "isFavouriteRecipeInput", ctx.chr) or nil
end

function F.forageFocus(item)
    local categories = call(call(item, "getScriptItem"), "getForageFocusCategories")
    local iterator = call(categories, "iterator")
    local names = {}
    while call(iterator, "hasNext") do
        local name = iterator:next()
        names[#names + 1] = localized("IGUI_SearchMode_Categories_" .. name, name)
    end
    table.sort(names)
    return #names > 0 and table.concat(names, ", ") or nil
end

function F.tooltipText(item)
    local key = call(item, "getTooltip")
    if key and key ~= "" then return getText and getText(key) or key end
end

function F.remoteID(item)
    local id = get(item, "getRemoteControlID")
    return id ~= -1 and id or nil
end

function F.itemWetness(item)
    if not call(item, "isWet") then return nil end
    local cooldown = get(item, "getWetCooldown")
    return cooldown and cooldown / 10000 or nil
end

function F.genericCondition(item)
    if instanceof(item, "HandWeapon") or instanceof(item, "Clothing") then return nil end
    local condition = F.condition(item)
    if not condition then return nil end
    if condition < F.conditionMax(item) or (get(item, "getMechanicType") or 0) > 0 or itemTag(item, "SHOW_CONDITION") then
        return condition
    end
end

function F.genericSharpness(item)
    if not instanceof(item, "HandWeapon") and call(item, "hasSharpness") then return get(item, "getSharpness") end
end

function F.partCapacity(item)
    local capacity = get(item, "getMaxCapacity")
    if not capacity or capacity <= 0 then return nil end
    if not call(item, "isConditionAffectsCapacity") then return capacity end
    local condition = get(item, "getCondition")
    if not condition then return nil end
    if VehiclePart and VehiclePart.getNumberByCondition then return VehiclePart.getNumberByCondition(capacity, condition, 5) end
    -- VehiclePart.getNumberByCondition takes a raw condition out of 100.
    return math.floor(math.max(5, capacity * (condition + 20 * (100 - condition) / 100) / 100) * 100 + 0.5) / 100
end

function F.attributes(item)
    local attributes = call(item, "getAttributes")
    if not attributes then return nil end
    local debug = getDebugOptions and call(getDebugOptions(), "getBoolean", "Tooltip.Attributes")
    local rows = {}
    for index = 0, (get(attributes, "size") or 0) - 1 do
        local attribute = call(attributes, "getAttribute", index)
        if attribute and (debug or not call(attribute, "isHiddenUI")) then
            local name = call(attribute, "getNameUI")
            local value = call(attribute, "stringValue")
            local fill = call(attribute, "isDisplayAsBar") and get(attribute, "getDisplayAsBarUnit")
            if name and fill then
                rows[#rows + 1] = { text = name .. " " .. F.percentText(fill * 100) }
            end
            if name and value and (not fill or debug) then rows[#rows + 1] = { text = name .. " " .. value } end
        end
    end
    table.sort(rows, function(a, b) return a.text < b.text end)
    return #rows > 0 and rows or nil
end

local function durabilityValue(item, method, fieldName)
    local component = call(item, "getDurabilityComponent")
    if not component then return nil end
    local ok, value = pcall(call, component, method)
    if ok and value ~= nil then return value end
    return debugField(component, fieldName)
end

function F.durabilityMaterial(item)
    local material = durabilityValue(item, "getMaterial", "material")
    return material and (call(material, "name") or tostring(material)) or nil
end

function F.durabilityHitPoints(item)
    return number(durabilityValue(item, "getCurrentHitPoints", "currentHitPoints"))
end

local function showModInfo(item)
    local core = getCore and getCore()
    return call(core, "getOptionShowItemModInfo") and call(item, "isVanilla") == false
end

function F.itemModName(item)
    if showModInfo(item) then return call(item, "getModName") end
end

-- ScriptBucket records the mod IDs in the same order that InitLoadPP
-- registers each definition with the world dictionary.
function F.itemOverrides(item)
    if not showModInfo(item) then return nil end
    local bodies = call(call(item, "getScriptItem"), "getLoadedScriptBodies")
    local size = get(bodies, "size") or 0
    if size < 4 or size % 2 ~= 0 or bodies:get(size - 2) ~= call(item, "getModID") then return nil end
    local seen, names = {}, {}
    for index = 0, size - 4, 2 do
        local mod = bodies:get(index)
        if mod and mod ~= bodies:get(index + 2) and not seen[mod] then
            seen[mod] = true
            local info = mod ~= "pz-vanilla" and getModInfoByID and getModInfoByID(mod)
            local name = mod == "pz-vanilla" and "Project Zomboid" or call(info, "getName") or "Unknown mod"
            names[#names + 1] = { text = name }
        end
    end
    return #names > 0 and names or nil
end

function F.tooltipDebug()
    return getDebug and getDebug() and getDebugOptions and call(getDebugOptions(), "getBoolean", "Tooltip.Info") == true
end

function F.itemReport(item)
    if getSandboxOptions and call(getSandboxOptions(), "isUnstableScriptNameSpam") then return fullType(item) end
end

function F.clothingDefinition(item)
    return debugField(call(item, "getClothingItem"), "mame")
end

function F.lootCategory(item)
    if not F.tooltipDebug() and not (isAdmin and isAdmin()) then return nil end
    local loot = call(item, "getLootType")
    if loot then return localized("Sandbox_" .. loot .. "LootNew", loot) end
end

-- Notes ----------------------------------------------------------------------

-- The guns in the character's hands.
local function heldGuns(chr)
    local guns = {}
    if not chr then return guns end
    for _, held in ipairs({ chr:getPrimaryHandItem() or false, chr:getSecondaryHandItem() or false }) do
        if held and instanceof(held, "HandWeapon") and call(held, "isRanged") then guns[#guns + 1] = held end
    end
    return guns
end

local function contains(list, value)
    if not list or value == nil then return false end
    for index = 0, list:size() - 1 do if list:get(index) == value then return true end end
    return false
end

-- What fits a gun in the character's hands: its rounds, its magazine, a part
-- it takes (HandWeapon.getAmmoType, getMagazineType, WeaponPart.getMountOn).
local function fits(item, gun)
    local kind = fullType(item)
    if not kind or item == gun then return false end
    if ammoKey(gun) == kind then return true end
    if call(gun, "getMagazineType") == kind then return true end
    local readsAmmo, readsMagazine = has(gun, "getAmmoType"), has(gun, "getMagazineType")
    if not readsAmmo or not readsMagazine then
        local linked = Links.gun(gun)
        if linked and ((not readsAmmo and linked.rounds == kind) or (not readsMagazine and linked.magazine == kind)) then return true end
    end
    if instanceof(item, "WeaponPart") then
        local mounts = call(item, "getMountOn")
        return contains(mounts, call(gun, "getFullType")) or contains(mounts, call(gun, "getType"))
    end
    return false
end

F.heldGuns, F.fits = heldGuns, fits

function F.notes(item, ctx)
    local notes, chr = {}, ctx and ctx.chr
    local function add(text, tone) notes[#notes + 1] = { text = text, tone = tone } end
    if chr and (call(chr, "isEquipped", item) or chr:getPrimaryHandItem() == item or chr:getSecondaryHandItem() == item) then
        add("You have this on", "dim")
    end
    local max = number(call(item, "getConditionMax"))
    if max and max > 0 and (number(call(item, "getCondition")) or 1) <= 0 then add(getTextOrNull and getTextOrNull("Tooltip_Clothing_broken") or "Broken", "bad") end
    if instanceof(item, "HandWeapon") then
        if call(item, "isRequiresEquippedBothHands") then add("Needs both hands", "warn")
        elseif call(item, "isTwoHandWeapon") then add(getTextOrNull and getTextOrNull("Tooltip_item_TwoHandWeapon") or "Weaker in one hand", "dim") end
    end
    for _, gun in ipairs(heldGuns(chr)) do
        if fits(item, gun) then add("Fits your " .. tostring(call(gun, "getDisplayName") or "gun"), "good"); break end
    end
    if F.isRod(item) then
        local hook = rodHookType(item)
        if not hook then
            add("No hook: nothing will bite", "bad")
        elseif hookCoefficient(hook) == 0 then
            add("This hook will not attract fish", "bad")
        end
    end
    local bookNote = F.bookNote(item, ctx)
    if bookNote then notes[#notes + 1] = bookNote end
    return notes
end

-- Fluids (FluidContainer.DoTooltip and IsoGameCharacter.DrinkFluid) ---------

function F.fluid(item, ctx)
    if ctx.fluid == nil then
        ctx.fluid = call(item, "getFluidContainerFromSelfOrWorldItem") or call(item, "getFluidContainer")
            or call(call(item, "getWorldItem"), "getFluidContainer") or false
    end
    return ctx.fluid or nil
end

local function fluidColor(color)
    local r, g, b = call(color, "getR"), call(color, "getG"), call(color, "getB")
    if r and g and b then return { r = r, g = g, b = b, a = 1 } end
end

local function fluidParts(sample)
    local parts = {}
    for index = 0, sample:size() - 1 do
        local fluid = sample:getFluid(index)
        parts[#parts + 1] = { name = fluid:getTranslatedName(), share = sample:getPercentage(index),
            tone = fluidColor(fluid:getColor()), fluid = fluid, order = index }
    end
    return parts
end

local function taintTextEnabled()
    local options = getSandboxOptions and getSandboxOptions()
    local option = call(options, "getOptionByName", "EnableTaintedWaterText")
    return call(option, "getValue") == true
end

local function liquidParts(item, ctx)
    if ctx.liquidParts == nil then
        local fluid = F.fluid(item, ctx)
        if not fluid or fluid:isEmpty() then
            ctx.liquidParts = false
        elseif has(fluid, "createFluidSample") then
            local sample = fluid:createFluidSample()
            local ok, parts = pcall(fluidParts, sample)
            sample:release()
            ctx.liquidParts = ok and parts or false
        end
    end
    return ctx.liquidParts or nil
end

function F.fluidContents(item, ctx)
    if ctx.fluidContents ~= nil then return ctx.fluidContents end
    local parts = liquidParts(item, ctx)
    if not parts or #parts == 0 then return nil end
    local first, second = parts[1], parts[2]
    if #parts == 1 or (#parts == 2 and first.name == second.name) then
        ctx.fluidContents = { { name = first.name, share = 1, tone = first.tone } }
        return ctx.fluidContents
    end
    table.sort(parts, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.order < b.order
    end)
    local mergeNames, contents = not taintTextEnabled(), {}
    for _, part in ipairs(parts) do
        local last = contents[#contents]
        if mergeNames and last and last.name == part.name then
            last.share = last.share + part.share
        else
            contents[#contents + 1] = { name = part.name, share = part.share, tone = part.tone }
        end
    end
    ctx.fluidContents = contents
    return contents
end

function F.fluidFill(item, ctx)
    local fluid = F.fluid(item, ctx)
    local amount, capacity = number(call(fluid, "getAmount")), number(call(fluid, "getCapacity"))
    if not amount or not capacity then return nil end
    local tone = fluidColor(call(fluid, "getColor"))
    return { amount = amount, capacity = capacity, tone = tone }
end

-- The stock red warning also covers non-water poisons with an active effect.
function F.fluidTainted(item, ctx)
    local fluid = F.fluid(item, ctx)
    if not fluid or not call(fluid, "isPoisonous") then return nil end
    local effect = call(fluid, "getPoisonEffect")
    if (number(call(effect, "getLevel")) or 0) <= 0 then return nil end
    if call(fluid, "isTainted") and taintTextEnabled() then return true end
    local taintedWater = FluidType and FluidType.TaintedWater
    for _, part in ipairs(liquidParts(item, ctx) or {}) do
        if part.fluid:getFluidType() ~= taintedWater and part.fluid:isPoisonous() then return true end
    end
end

function F.fluidProperty(item, ctx, getter)
    if ctx.fluidProperties == nil then
        local fluid = F.fluid(item, ctx)
        ctx.fluidProperties = fluid and not fluid:isEmpty() and fluid:getProperties() or false
    end
    return ctx.fluidProperties and number(call(ctx.fluidProperties, getter)) or nil
end

function F.fluidPoison(item, ctx)
    local fluid = F.fluid(item, ctx)
    if not call(fluid, "isTaintedStatusKnown") then return nil end
    local poison = F.fluidProperty(item, ctx, "getPoison")
    if not poison or poison <= 0 then return nil end
    local tainted = fluid:isTainted()
    if tainted then poison = poison * 0.75 end
    if trait(ctx.chr, "IRON_GUT") then
        if tainted then return 0 end
        if not fluid:isPrimaryFluidType("Bleach") then return poison / 2 end
    elseif trait(ctx.chr, "WEAK_STOMACH") then
        return poison * (tainted and 1.2 or 2)
    end
    return poison
end

-- BodyDamage.JustDrankBoozeFluid runs after the hunger change for each sip.
function F.fluidAlcohol(item, ctx)
    local alcohol = F.fluidProperty(item, ctx, "getAlcohol")
    if not alcohol or alcohol <= 0 then return nil end
    local body = call(ctx.chr, "getBodyDamage")
    return alcohol * (number(call(body, "getDrunkIncreaseValue")) or 400)
end

function F.fluidAlcoholAtHunger(item, ctx)
    local base = F.fluidAlcohol(item, ctx)
    if not base then return nil end
    local stats = call(ctx.chr, "getStats")
    local hunger = CharacterStat and number(call(stats, "get", CharacterStat.HUNGER))
    if not hunger then return nil end
    hunger = clamp(hunger + (F.fluidProperty(item, ctx, "getHungerChange") or 0), 0, 1)
    if hunger > 0.8 then return base * 1.1 end
    if hunger > 0.6 then return base * 1.25 end
end

-- FluidContainer.doToolTipProp: alcohol per litre in floats, times 100, cut to
-- a whole number (f2i) before it is written.
function F.fluidAlcoholByVolume(item, ctx)
    local amount = number(call(F.fluid(item, ctx), "getAmount"))
    local alcohol = F.fluidProperty(item, ctx, "getAlcohol")
    if not amount or amount == 0 or not alcohol then return nil end
    return truncate(foodFloat(foodFloat(alcohol / amount) * 100))
end

-- DecimalFormat("#", "#.#" or "#.##"): up to that many places, a tie going
-- to the even one, trailing zeros dropped.
local function decimal(value, places)
    local scale = 10 ^ places
    local scaled = math.abs(value) * scale
    local whole = math.floor(scaled)
    local rest = scaled - whole
    if rest > 0.5 or (rest == 0.5 and whole % 2 == 1) then whole = whole + 1 end
    local text = tostring(math.floor(whole / scale))
    local part = whole % scale
    if part > 0 then text = text .. "." .. (string.format("%0" .. places .. "d", part):gsub("0+$", "")) end
    return (value < 0 and "-" or "") .. text
end
local function hundredths(value) return decimal(value, 2) end

-- FluidContainer.DoTooltip hands doToolTipProp (property / 1000f) * (amount *
-- 1000f), which divides by the amount again: each step rounds to a float,
-- then DecimalFormat("#.##") writes it.
function F.fluidDebugProperty(item, ctx, getter)
    local amount = number(call(F.fluid(item, ctx), "getAmount"))
    local property = F.fluidProperty(item, ctx, getter)
    if not amount or amount == 0 or not property then return nil end
    amount = foodFloat(amount)
    local given = foodFloat(foodFloat(foodFloat(property) / 1000) * foodFloat(amount * 1000))
    return hundredths(foodFloat(given / amount))
end

-- FluidUtil.getAmountFormatted and getFractionFormatted write under a litre
-- in whole millilitres (Math.round of the float times 1000f).
function F.fluidMillilitres(litres)
    return math.floor(foodFloat(foodFloat(litres) * 1000) + 0.5)
end

-- From a litre, FluidUtil picks its DecimalFormat by the larger number shown:
-- "#" from 1000 L, "#.#" from 10 L, "#.##" from 1 L.
function F.fluidLitres(litres, largest)
    largest = foodFloat(largest or litres)
    local places = largest >= 1000 and 0 or largest >= 10 and 1 or 2
    return decimal(foodFloat(litres), places)
end

function F.fluidDebug(item, ctx)
    local fluid = F.fluid(item, ctx)
    local core = getCore and getCore()
    return call(core, "getDebug") and fluid and not fluid:isEmpty() and fluid or nil
end

function F.fluidCategories(item, ctx)
    if not F.fluidDebug(item, ctx) then return nil end
    local all = FluidCategory and FluidCategory.getList()
    if not all then return nil end
    local names = {}
    local parts = liquidParts(item, ctx) or {}
    for index = 0, all:size() - 1 do
        local category = all:get(index)
        for _, part in ipairs(parts) do
            if part.fluid:isCategory(category) then
                names[#names + 1] = category:getName()
                break
            end
        end
    end
    if #names == 0 then return nil end
    table.sort(names)
    return table.concat(names, ", ")
end

-- Medicine (BodyDamage.JustTookPill, IsoGameCharacter and GameTime) ----------

local PILLS = {
    Pills = { duration = 5400, rate = -0.023333333, stat = "Pain" },
    PillsBeta = { duration = 6600, rate = -0.6, stat = "Panic" },
    PillsAntiDep = { duration = 6600, rate = -0.03, stat = "Unhappiness" },
    PillsSleepingTablets = { duration = 6600, rate = 0.0016666667 * 0.1 * 100, stat = "Fatigue" },
}

function F.medicineType(item)
    if not instanceof(item, "DrainableComboItem") then return nil end
    return call(item, "getType")
end

-- BodyDamage.update: while a painkiller's effect lasts, pain is not worked out from the wounds.
function F.painkillerHoldsWounds(item) return F.medicineType(item) == "Pills" end

function F.antibioticPower(item)
    local power = instanceof(item, "Food") and number(call(item, "getReduceInfectionPower"))
    if power and power > 0 then return power end
end

function F.medicineDuration(item, ctx)
    local pill, power = PILLS[F.medicineType(item)], F.antibioticPower(item)
    if not pill and not power then return nil end
    local day = dayMinutes()
    if not day then return nil end
    if pill then return pill.duration * 0.8 / day end
    -- Infection power drains on the full game multiplier.
    local body = call(ctx.chr, "getBodyDamage")
    local growth = number(call(body, "getInfectionGrowthRate")) or 0.001
    if growth > 0 then return power / (growth * 120 * day) * 60 end
end

function F.medicineWait(item, ctx)
    if F.medicineType(item) ~= "PillsAntiDep" or (number(call(ctx.chr, "getDepressEffect")) or 0) > 0 then return nil end
    local day = dayMinutes()
    return day and 10000 * 0.8 / day or nil
end

function F.medicineRate(item)
    local pill = PILLS[F.medicineType(item)]
    if not pill then return nil end
    local day = dayMinutes()
    if day then return pill.rate * 1.25 * day, pill.stat end
end

-- JustTookPill halves what a pill does above 10 intoxication.
local function drunkOver10(ctx)
    local stats = call(ctx.chr, "getStats")
    local drunk = CharacterStat and number(call(stats, "get", CharacterStat.INTOXICATION))
    return drunk ~= nil and drunk > 10
end

function F.caffeineFatigue(item, ctx)
    if F.medicineType(item) ~= "PillsVitamins" then return nil end
    local fatigue = number(call(item, "getFatigueChange"))
    if not fatigue then return nil end
    return fatigue * (drunkOver10(ctx) and 50 or 100)
end

-- What the next sleeping tablet costs in health. JustTookPill passes the count + 1 to
-- IsoPlayer.setSleepingPillsTaken, which adds one more above 10 intoxication and, in god mode, resets it
-- to 0 instead. BodyDamage.getDamageFromPills is a penalty on the overall health that grows with the
-- count (40 at 10, 80 at 11, 100 from 12) and calculateOverallHealth caps the total at 100, so a dose
-- costs the rise in that penalty, and never more than the health left.
local function overdosePenalty(count) return count >= 12 and 100 or count == 11 and 80 or count == 10 and 40 or 0 end

function F.overdoseCost(item, ctx)
    if F.medicineType(item) ~= "PillsSleepingTablets" or call(ctx.chr, "isGodMod") == true then return nil end
    local taken = number(call(ctx.chr, "getSleepingPillsTaken"))
    if not taken then return nil end
    local cost = overdosePenalty(taken + 1 + (drunkOver10(ctx) and 1 or 0)) - overdosePenalty(taken)
    local left = number(call(call(ctx.chr, "getBodyDamage"), "getOverallBodyHealth"))
    if left then cost = math.min(cost, math.max(left, 0)) end
    return cost > 0 and cost or nil
end

-- IsoGameCharacter.updateInternal clears the sleeping-tablet and beta-blocker effects while asleep.
function F.endsOnSleep(item)
    local kind = F.medicineType(item)
    return kind == "PillsSleepingTablets" or kind == "PillsBeta"
end

-- What a beta blocker takes off incoming panic (BetaBlockers: 0.30, or 0.15 above 10 intoxication), in percent.
function F.betaPanicCut(item, ctx)
    if F.medicineType(item) ~= "PillsBeta" then return nil end
    return drunkOver10(ctx) and 15 or 30
end

return F
