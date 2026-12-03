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
local function Fnum(value) return (string.format("%.1f", value):gsub("%.0$", "")) end
local function clamp(value, low, high) return math.max(low, math.min(high, value)) end
F.call, F.number, F.clamp = call, number, clamp

local function fullType(item) return call(item, "getFullType") end
local function nameOf(fullTypeName)
    if not fullTypeName then return nil end
    local name = getItemNameFromFullType and getItemNameFromFullType(fullTypeName) or nil
    return name or tostring(fullTypeName):gsub("^.-%.", "")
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
-- What it weighs where it would be carried, as the game's tooltip has it
-- (InventoryItem.DoTooltip): on a belt or holster at the hotbar's share
-- (getHotbarEquippedWeight); for what is equipped, a weapon, clothing, a
-- drainable, a walkie-talkie or a key ring, at the equipped share
-- (getEquippedWeight); nothing else, which weighs the same anywhere.
function F.carriedWeight(item)
    local slot = number(call(item, "getAttachedSlot"))
    if slot and slot > -1 then return number(call(item, "getHotbarEquippedWeight")), "attached" end
    local equips = call(item, "isEquipped") == true or instanceof(item, "HandWeapon") or instanceof(item, "Clothing")
        or instanceof(item, "DrainableComboItem") or tostring(fullType(item) or ""):find("Walkie", 1, true) ~= nil
        or call(item, "isKeyRing") == true
    if not equips then return nil end
    return number(call(item, "getEquippedWeight")), "equipped"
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
function F.usesMax(item) return number(call(item, "getMaxUses")) end
function F.usesText(value, item)
    local max = F.usesMax(item)
    return max and (math.floor(value + 0.5) .. "/" .. math.floor(max + 0.5)) or tostring(math.floor(value + 0.5))
end

-- How far a light reaches, for items that give light.
function F.light(item)
    if not instanceof(item, "DrainableComboItem") and has(item, "canEmitLight") and not item:canEmitLight() then return nil end
    local distance = number(call(item, "getLightDistance"))
    if not distance or distance <= 0 then return nil end
    return distance
end
function F.lightStrength(item)
    if not F.light(item) then return nil end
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

function F.fluidCapacity(item)
    local fluid = call(item, "getFluidContainerFromSelfOrWorldItem") or call(item, "getFluidContainer")
    if not fluid then return nil end
    return number(call(fluid, "getCapacity"))
end
function F.fluidText(value, item)
    local fluid = call(item, "getFluidContainerFromSelfOrWorldItem") or call(item, "getFluidContainer")
    local amount = fluid and number(call(fluid, "getAmount")) or 0
    return string.format("%.2f / %.2f L", amount, value):gsub("%.?0+ ", " "):gsub("%.?0+ L$", " L")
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

function F.rodLine(item)
    if not F.isRod(item) then return nil end
    local data = modData(item)
    return nameOf(data and data.fishing_LineType or "Base.FishingLine")
end

-- The line's condition (FishingRod:damageLine), from 1 when new.
function F.rodLineCondition(item)
    if not F.isRod(item) then return nil end
    local data = modData(item)
    return clamp(number(data and data.fishing_LineCondition) or 1, 0, 1)
end

function F.rodHook(item)
    if not F.isRod(item) then return nil end
    local data = modData(item)
    local hook = data and data.fishing_HookType
    if not hook then return "None (bites x0)" end
    local hooks = fishing() and fishing().hook
    local coeff = hooks and hooks[hook] or 0
    return nameOf(hook) .. " (bites x" .. coeff .. ")"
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
    return string.format("used up on %d%% of catches", math.floor(eaten(fullType(item), ctx) * 100 + 0.5))
end

-- Line and hooks put on a rod (Fishing.line, Fishing.hook).
function F.tackle(item)
    local data, kind = fishing(), fullType(item)
    if not data or not kind then return nil end
    if data.line and data.line[kind] then return "line" end
    if data.hook and data.hook[kind] then return "hook" end
    return nil
end
function F.tackleText(item)
    local kind = F.tackle(item)
    if kind == "line" then
        local wear = fishing().line[fullType(item)]
        if wear <= 0 then return nil end
        return string.format("line, frays after about %d tugs", math.floor(1 / wear + 0.5))
    elseif kind == "hook" then
        return "hook, bites x" .. fishing().hook[fullType(item)]
    end
    return nil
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

local function allInfoShows(option)
    local enabled = AllInfo and AllInfo.enabled
    if type(enabled) ~= "function" then return false end
    local ok, shown = pcall(enabled, option)
    return ok and shown == true
end

function F.sowMonths(item, ctx)
    local prop = seasonPlant(item, ctx)
    if prop then return monthText(prop.sowMonth) end
    -- AllInfo's inventory row also shows the seed packet's months before you know its season.
    prop = allInfoShows("SeedMonths") and F.seed(item)
    if prop and prop.sowMonth and #prop.sowMonth > 0 then return monthText(prop.sowMonth) end
end

function F.plantWater(item, ctx)
    local prop = cardPlant(item, ctx)
    return prop and number(prop.waterLvl) or nil
end

-- Books (ISReadABook, SkillBook) ---------------------------------------------

local function trait(chr, name)
    local id = CharacterTrait and CharacterTrait[name]
    return chr ~= nil and id ~= nil and call(chr, "hasTrait", id) == true
end
F.trait = trait

local function book(item)
    local skill = call(item, "getSkillTrained")
    local entry = skill and type(SkillBook) == "table" and SkillBook[skill] or nil
    if not entry or (number(call(item, "getNumberOfPages")) or 0) <= 0 then return nil end
    return entry, skill
end

local function perkName(perk, fallback)
    local name = perk and call(perk, "getName")
    return name and tostring(name) or tostring(fallback)
end

-- "Carpentry 3-4"
function F.bookSkill(item)
    local entry, skill = book(item)
    if not entry then return nil end
    local low, high = number(call(item, "getLvlSkillTrained")), number(call(item, "getMaxLevelTrained"))
    local name = perkName(entry.perk, skill)
    if not low then return name end
    return name .. " " .. low .. (high and high ~= low and "-" .. high or "")
end

-- The XP multiplier the whole book gives (ISReadABook:new picks it by the
-- book's first level), reached as the pages are read.
function F.bookMultiplier(item)
    local entry = book(item)
    if not entry then return nil end
    local level = number(call(item, "getLvlSkillTrained"))
    local index = level and ({ [1] = 1, [3] = 2, [5] = 3, [7] = 4, [9] = 5 })[level]
    return index and number(entry["maxMultiplier" .. index]) or nil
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

-- Game minutes left to read it (ISReadABook:getDuration): pages times the
-- sandbox's minutes per page, faster for a Fast Reader or in reading glasses.
function F.readMinutes(item, ctx)
    local total = number(call(item, "getNumberOfPages"))
    if not total or total <= 0 then return nil end
    local left = total - (F.pages(item, ctx) or 0)
    if left <= 0 then return nil end
    local option = getSandboxOptions and getSandboxOptions():getOptionByName("MinutesPerPage")
    local perPage = option and number(option:getValue()) or 2
    if perPage < 0 then perPage = 2 end
    local time = left * perPage
    local chr = ctx and ctx.chr
    if trait(chr, "FAST_READER") then time = time * 0.7 end
    if trait(chr, "SLOW_READER") then time = time * 1.3 end
    local worn = chr and call(chr, "getWornItems")
    local eyes = worn and ItemBodyLocation and ItemBodyLocation.EYES and call(worn, "getItem", ItemBodyLocation.EYES)
    if eyes and call(eyes, "getType") == "Glasses_Reading" then time = time * 0.9 end
    return time
end

-- Recipes a magazine teaches, and how many of them are new.
function F.recipes(item, ctx)
    local list = call(item, "getLearnedRecipes")
    if not list or list:size() == 0 then return nil end
    local chr, fresh = ctx and ctx.chr, 0
    for index = 0, list:size() - 1 do
        local recipe = list:get(index)
        if not (chr and (call(chr, "isRecipeKnown", recipe) or call(chr, "isRecipeActuallyKnown", recipe))) then fresh = fresh + 1 end
    end
    return list:size(), fresh
end
function F.recipesText(value, item, ctx)
    local _, fresh = F.recipes(item, ctx)
    return value .. (fresh and fresh > 0 and " (" .. fresh .. " new)" or ", all known")
end

-- What stops this character reading the book now (ISReadABook:isValid).
function F.bookNote(item, ctx)
    local entry = book(item)
    local chr = ctx and ctx.chr
    if not entry or not chr then return nil end
    if trait(chr, "ILLITERATE") then return { text = "You can't read", tone = "bad" } end
    local level = number(call(chr, "getPerkLevel", entry.perk)) or 0
    local low, high = number(call(item, "getLvlSkillTrained")) or 0, number(call(item, "getMaxLevelTrained")) or 10
    if low > level + 1 then return { text = "Too hard for you yet: needs level " .. (low - 1), tone = "warn" } end
    if high < level + 1 then return { text = "Too easy for you: you are past it", tone = "dim" } end
    return nil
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
-- toughness, kept within 10 to 90. Sneaking up adds more; that is not counted.
local CRIT = { { "AXE", "Axe" }, { "LONG_BLADE", "LongBlade" }, { "SPEAR", "Spear" }, { "SMALL_BLADE", "SmallBlade" }, { "SMALL_BLUNT", "SmallBlunt" } }
local function sandbox(name)
    local option = getSandboxOptions and getSandboxOptions():getOptionByName(name)
    return option and number(option:getValue()) or nil
end
F.sandbox = sandbox
function F.alwaysCrits(item) return isMelee(item) and call(item, "isAlwaysKnockdown") == true end
function F.critChance(item, ctx)
    local base = get(item, "getCriticalChance")
    if not base then return nil end
    if not isMelee(item) then return clamp(base, 0, 100) / 100 end
    if call(item, "isAlwaysKnockdown") then return 1 end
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
    local base = get(item, "getBaseSpeed")
    if not base then return nil end
    local speed = 0.8 * base
    if category(item, "AXE") and not trait(ctx.chr, "AXEMAN") then speed = speed * 0.8 end
    speed = speed + 0.03 * F.weaponLevel(item, ctx) + 0.02 * ctx.perk("Fitness")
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
function F.muscleStrain(item, ctx)
    if not isMelee(item) or call(item, "isUseEndurance") == false then return nil end
    local factor = sandbox("MuscleStrainFactor") or 1
    local weight = get(item, "getWeight")
    if factor <= 0 or not weight then return nil end
    local chr = ctx.chr
    local twoHanded = call(item, "isTwoHandWeapon") == true
    local oneHanded = twoHanded and chr and ((chr:getPrimaryHandItem() == item) ~= (chr:getSecondaryHandItem() == item))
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
F.hitsToZero = hitsToZero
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
    if not chance or chance <= 0 then return nil end
    local odds = math.floor(chance + ctx.perk("Maintenance") + math.floor(F.weaponLevel(item, ctx) / 2))
    return math.max(1, odds)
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
    if call(item, "hasSharpness") == false then return nil end
    local max = get(item, "getMaxSharpness")
    if not max or max <= 0 then return nil end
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
function F.sightText(value, item, ctx)
    local low, high = F.sightRange(item, ctx)
    return Fnum(low) .. "-" .. Fnum(high) .. " tiles"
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
    return (ctx.chr and get(item, "getMaxRange", ctx.chr)) or get(item, "getMaxRange")
end

function F.gunDamage(item)
    if not isGun(item) then return nil end
    return F.damage(item)
end

-- Rounds in it, the chambered one included, of what it holds.
function F.ammo(item)
    if not isGun(item) then return nil end
    local max = get(item, "getMaxAmmo")
    if not max or max <= 0 then return nil end
    return (get(item, "getCurrentAmmoCount") or 0) + (call(item, "isRoundChambered") and 1 or 0)
end
-- A gun fed from a magazine with none in it (HandWeapon.isContainsClip).
function F.needsMagazine(item)
    return isGun(item) and (call(item, "getMagazineType") or "") ~= "" and call(item, "isContainsClip") == false
end
function F.ammoText(value, item)
    if F.needsMagazine(item) then return getTextOrNull and getTextOrNull("Tooltip_weapon_NoClip") or "No magazine" end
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
    if not isGun(item) then return nil end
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
    if not time then return nil end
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

-- Reloading speed (ISReloadWeaponAction.setReloadSpeed): 0.8 plus 0.1 per
-- Reloading level, 15% faster with what is worn for this kind of gun: a
-- shell strap or pouch for shotguns, magazine pouches for magazines, a
-- bullet strap for the rest.
function F.reloadSpeed(item, ctx)
    if not isGun(item) then return nil end
    local speed = 0.8 + 0.1 * ctx.perk("Reloading")
    local chr = ctx.chr
    local function tagged(name)
        local tag = ItemTag and ItemTag[name]
        return tag ~= nil and chr ~= nil and (call(chr, "hasEquippedTag", tag) or call(chr, "hasWornTag", tag)) == true
    end
    local strap = chr and ItemBodyLocation and ItemBodyLocation.AMMO_STRAP and call(chr, "getWornItem", ItemBodyLocation.AMMO_STRAP)
    local strapName = strap and call(strap, "getClothingItemName")
    local shells = AmmoType and AmmoType.SHOTGUN_SHELLS and call(item, "getAmmoType") == AmmoType.SHOTGUN_SHELLS
    local magazine = not shells and (call(item, "getMagazineType") or "") ~= ""
    local fast
    if magazine then fast = tagged("RELOAD_FAST_MAGAZINES")
    elseif shells then fast = tagged("RELOAD_FAST_SHELLS") or strapName == "AmmoStrap_Shells"
    else fast = tagged("RELOAD_FAST_BULLETS") or strapName == "AmmoStrap_Bullets" end
    if fast then speed = speed * 1.15 end
    return speed
end

-- Chance to jam as the next round chambers (HandWeapon.checkJam): its own
-- chance by the sandbox, more when worn, and 0.5 more unless Aiming and
-- Strength are high enough to handle the recoil.
function F.jamChance(item, ctx)
    if not isGun(item) then return nil end
    local chance = get(item, "getJamGunChance") or 0
    local max, condition = get(item, "getConditionMax"), get(item, "getCondition")
    if not max or not condition or condition <= 0 then return nil end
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

-- Clothing (IsoGameCharacter.getBodyPartClothingDefense, Clothing.getDefForPart) --

function F.covers(item, part)
    local parts = call(item, "getCoveredParts")
    if not parts then return false end
    for i = 0, parts:size() - 1 do if parts:get(i) == part then return true end end
    return false
end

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
-- A number an item's script sets that no method returns, read from the
-- script's own text as the game loaded it.
local scripted = {}
function F.scriptNumber(item, key)
    local script = call(item, "getScriptItem")
    local name = script and call(script, "getFullName")
    if not script or not name then return nil end
    scripted[name] = scripted[name] or {}
    local cached = scripted[name][key]
    if cached ~= nil then return cached or nil end
    local found = false
    local bodies = call(script, "getLoadedScriptBodies")
    for i = 0, (bodies and bodies:size() or 0) - 1 do
        local body = tostring(bodies:get(i))
        local value = body:match("[%s{,]" .. key .. "%s*=%s*([%-%d%.]+)")
        if value and tonumber(value) then found = tonumber(value) end
    end
    scripted[name][key] = found
    return found or nil
end

-- A bag slows a run more the fuller it is: its modifier counts half again
-- when full (IsoGameCharacter.calcRunSpeedModByBag).
function F.bagRunSpeed(item, ctx)
    if not instanceof(item, "InventoryContainer") then return nil end
    local mod = F.scriptNumber(item, "RunSpeedModifier")
    if not mod or mod == 1 then return nil end
    local inside = call(item, "getInventory")
    local contents = inside and get(inside, "getContentsWeight") or 0
    local capacity = F.capacity(item, ctx) or 0
    local fill = capacity > 0 and contents / capacity or 0
    return 1 + (mod - 1) * (1 + fill / 2)
end

-- Food (Food.updateAge, Food.update) -------------------------------------------

local ROT = { [1] = 1.7, [2] = 1.4, [3] = 1.0, [4] = 0.7, [5] = 0.4 }
local FRIDGE = { [1] = 0.4, [2] = 0.3, [3] = 0.2, [4] = 0.1, [5] = 0.03, [6] = 0 }
local NEVER = 10000

-- How fast it ages where it is: the sandbox's rot speed, slowed in a powered
-- fridge and stopped when frozen.
local function ageRate(item)
    if call(item, "isFrozen") then return 0 end
    local rate = ROT[sandbox("FoodRotSpeed") or 3] or 1
    local container = call(item, "getOutermostContainer") or call(item, "getContainer")
    local cold = container and (call(container, "isFridge") or call(container, "isFreezer"))
    if cold and call(container, "isPowered") then rate = rate * (FRIDGE[sandbox("FridgeFactor") or 3] or 0.2) end
    return rate
end

local function daysUntil(item, limit)
    if not instanceof(item, "Food") then return nil end
    local age, mark = get(item, "getAge"), get(item, limit)
    if not age or not mark or mark >= NEVER or age >= mark then return nil end
    local rate = ageRate(item)
    if rate <= 0 then return nil end
    return (mark - age) / rate * 24
end
function F.staleIn(item) return daysUntil(item, "getOffAge") end
function F.rottenIn(item) return daysUntil(item, "getOffAgeMax") end

-- Cooking minutes left on typical heat (one a minute at an oven's 1.5).
function F.cookIn(item)
    if not instanceof(item, "Food") or not call(item, "isCookable") or call(item, "isCooked") then return nil end
    local need, done = get(item, "getMinutesToCook"), get(item, "getCookingTime") or 0
    if not need or need <= 0 or done >= need then return nil end
    return need - done
end
function F.burnIn(item)
    if not instanceof(item, "Food") or not call(item, "isCookable") or not call(item, "isCooked") or call(item, "isBurnt") then return nil end
    local burn, done = get(item, "getMinutesToBurn"), get(item, "getCookingTime") or 0
    if not burn or burn <= 0 or done >= burn then return nil end
    return burn - done
end
function F.hunger(item) local v = get(item, "getHungerChange") or get(item, "getBaseHunger"); return v and v * 100 or nil end

-- Weapon parts ----------------------------------------------------------------

-- The slot a part goes in, in the game's words (Tooltip_weapon_Scope and the like).
function F.partSlot(item)
    if not instanceof(item, "WeaponPart") then return nil end
    local slot = call(item, "getPartType")
    if not slot or slot == "" then return nil end
    return getTextOrNull and getTextOrNull("Tooltip_weapon_" .. slot) or slot
end

-- Light (DrainableComboItem.update, TorchInfo) ---------------------------------

-- Hours left at one use per ten game minutes while active in a hand or attached.
function F.lightHours(item)
    if not instanceof(item, "DrainableComboItem") then return nil end
    local activates = call(item, "canBeActivated")
    if activates == false or (activates == nil and not F.light(item)) then return nil end
    local charge, delta = get(item, "getCurrentUsesFloat"), get(item, "getUseDelta")
    if delta and delta <= 0 then return nil end
    local uses = charge and delta and charge / delta or get(item, "getCurrentUses")
    return uses and uses / 6 or nil
end
-- How wide a torch's beam is, from its cone.
function F.beam(item)
    if not F.light(item) then return nil end
    if not call(item, "isTorchCone") then return "All directions" end
    local dot = get(item, "getTorchDot")
    if not dot or dot <= -1 or dot >= 1 then return nil end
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

function F.drainableCharge(item)
    if not instanceof(item, "DrainableComboItem") or itemTag(item, "HIDE_REMAINING") then return nil end
    return get(item, "getCurrentUsesFloat")
end

function F.rodBreakProduct(item)
    local data = fishing()
    return data and data.breakRodReplacement and nameOf(data.breakRodReplacement[fullType(item)]) or nil
end

function F.rodLineWear(item)
    if not F.isRod(item) then return nil end
    local data, config = modData(item), fishing()
    local line = data and data.fishing_LineType or "Base.FishingLine"
    return config and config.line and number(config.line[line]) or nil
end

function F.looseLineWear(item)
    local data = fishing()
    return data and data.line and number(data.line[fullType(item)]) or nil
end

function F.looseHookChance(item)
    local data = fishing()
    return data and data.hook and number(data.hook[fullType(item)]) or nil
end

local function catchList(fishes, bait, limit, habitat)
    local eligible, total = {}, 0
    for _, fish in ipairs(fishes) do
        local weight = fish.lure and number(fish.lure[bait])
        if fish[habitat] and weight and weight > 0 and (not limit or not fish.maxWeight or fish.maxWeight <= limit) then
            eligible[#eligible + 1] = { name = nameOf(fish.itemType), weight = weight, predator = fish.isPredator }
            total = total + weight
        end
    end
    table.sort(eligible, function(a, b)
        if a.weight ~= b.weight then return a.weight > b.weight end
        return a.name < b.name
    end)
    return eligible, total
end

-- Fish.generateFish draws from the weights for this water and Fishing level.
function F.baitTargets(item, ctx, habitat)
    local config = fishing()
    if not config or not config.fishes or not F.lure(item) then return nil end
    if instanceof(item, "Food") and call(item, "isCooked") then return nil end
    local level = skill(ctx, "Fishing")
    local limit = config.Utils and config.Utils.skillSizeLimit and config.Utils.skillSizeLimit[level]
    local rows = { { text = "While reeling at Fishing " .. level, tone = "dim" } }
    local fish, total = catchList(config.fishes, fullType(item), limit, habitat)
    for _, candidate in ipairs(fish) do
        local share = math.floor(candidate.weight / total * 100 + 0.5)
        rows[#rows + 1] = { text = candidate.name .. " " .. share .. "%" .. (candidate.predator and " (reel only)" or "") }
    end
    if #fish == 0 then rows[#rows + 1] = { text = "None at your level", tone = "warn" } end
    return rows
end

function F.trapPrey(item)
    if not TrapAnimals or not instanceof(item, "Food") then return nil end
    local kind, names = fullType(item), {}
    for _, animal in ipairs(TrapAnimals) do
        if animal.baits and animal.baits[kind] then
            local key = animal.type == "squirrel" and "IGUI_ItemCat_Squirrel"
                or animal.type == "bird" and "UI_AllInfo_trap_animal_bird" or "IGUI_Animal_Group_" .. animal.type
            local fallback = animal.type:sub(1, 1):upper() .. animal.type:sub(2)
            names[#names + 1] = localized(key, fallback)
        end
    end
    return #names > 0 and table.concat(names, ", ") or nil
end

function F.seedStageHours(item, ctx)
    local prop = cardPlant(item, ctx) or allInfoShows("SeedGrow") and F.seed(item)
    local hours = prop and number(prop.timeToGrow)
    if not hours or hours <= 0 then return nil end
    local option = getSandboxOptions and call(getSandboxOptions(), "getOptionByName", "FarmingSpeedNew")
    local speed = get(option, "getValue")
    return speed and speed > 0 and hours / speed or hours
end

function F.bestMonths(item, ctx)
    local prop = seasonPlant(item, ctx)
    return prop and monthText(prop.bestMonth) or nil
end

function F.riskyMonths(item, ctx)
    local prop = seasonPlant(item, ctx)
    return prop and monthText(prop.riskMonth) or nil
end

function F.fuelPotential(item)
    local category, kind = call(item, "getCategory"), call(item, "getType")
    local ratio = get(item, "getFireFuelRatio") or 0
    local byCategory = campingFuelCategory and campingFuelCategory[category]
    local byType = campingFuelType and campingFuelType[kind]
    if not itemTag(item, "IS_FIRE_FUEL") and ratio <= 0 and (byCategory or 0) == 0 and (byType or 0) == 0 then return nil end
    local helper = ISCampingMenu and ISCampingMenu.getFuelDurationForItem
    if helper then
        local ok, minutes = pcall(helper, item)
        if ok and number(minutes) then return minutes > 0 and minutes or nil end
    end
    -- The camping tables can be absent on a client. Use any available cap.
    if ratio <= 0 then
        local light = instanceof(item, "Clothing") or instanceof(item, "Literature")
            or instanceof(item, "InventoryContainer") or call(item, "IsMap")
        ratio = light and 0.25 or 2 / 3
    end
    local weight = get(item, "getActualWeight")
    if not weight then return nil end
    local hours = weight * ratio
    local cap = (campingLightFireCategory and campingLightFireCategory[category]) or byCategory
        or (campingLightFireType and campingLightFireType[kind]) or byType
    if cap then hours = math.min(hours, cap) end
    return hours > 0 and hours * 60 or nil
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

local function animalCheat(ctx)
    if AnimalContextMenu then return AnimalContextMenu.cheat == true end
    return call(ctx and ctx.chr, "isAnimalCheat") == true
end

function F.animalAge(item, ctx)
    local animal = call(item, "getAnimal")
    if animal then return call(animal, "getAgeText", animalCheat(ctx), skill(ctx, "Husbandry")) end
end

function F.animalHealth(item, ctx)
    local animal = call(item, "getAnimal")
    if animal then return call(animal, "getHealthText", animalCheat(ctx), skill(ctx, "Husbandry")) end
end

function F.animalAppearance(item, ctx)
    local animal = call(item, "getAnimal")
    if animal then return call(animal, "getAppearanceText", animalCheat(ctx)) end
end

function F.animalStress(item, ctx)
    local animal = call(item, "getAnimal")
    if animal and animalCheat(ctx) then return get(animal, "getStress") end
end

function F.animalAcceptance(item, ctx)
    local animal = call(item, "getAnimal")
    if not animal or not animalCheat(ctx) or not call(animal, "isHeld") then return nil end
    local owner = call(call(item, "getOutermostContainer"), "getParent")
    if owner and instanceof(owner, "IsoPlayer") then return get(animal, "getAcceptanceLevel", owner) end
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
                rows[#rows + 1] = { text = name .. " " .. Fnum(fill * 100) .. "%" }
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
    -- This build exposes debug field inspection, but no Durability methods.
    if not (getDebug and getDebug() and getNumClassFields and getClassField and getClassFieldVal) then return nil end
    for index = 0, getNumClassFields(component) - 1 do
        local field = getClassField(component, index)
        if field:getName() == fieldName then return getClassFieldVal(component, field) end
    end
end

function F.durabilityMaterial(item)
    local material = durabilityValue(item, "getMaterial", "material")
    return material and tostring(material) or nil
end

function F.durabilityHitPoints(item)
    return number(durabilityValue(item, "getCurrentHitPoints", "currentHitPoints"))
end

function F.itemModName(item)
    local core = getCore and getCore()
    if call(core, "getOptionShowItemModInfo") and call(item, "isVanilla") == false then return call(item, "getModName") end
end

function F.lootSenseTag(item)
    local api = LootSense and LootSense.API
    if not (api and api.getItemTag) then return nil end
    local ok, value = pcall(function()
        local mods = getActivatedMods and getActivatedMods()
        if mods and not mods:contains("LootSenseStorage") and not mods:contains("\\LootSenseStorage") then return nil end
        local tag = api.getItemTag(item)
        if type(tag) ~= "string" or tag == "" then return nil end
        local tags = LootSense.Constants and LootSense.Constants.TAGS
        local entry = tags and tags[tag]
        local color = entry and entry.color
        return { text = entry and entry.prefix and entry.prefix .. " " .. tag or tag,
            tone = color and { r = color.r, g = color.g, b = color.b, a = 1 } or nil }
    end)
    return ok and value or nil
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

local function ammoKey(item)
    local ammo = call(item, "getAmmoType")
    return ammo and (call(ammo, "getItemKey") or tostring(ammo)) or nil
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
    local linked = Links.gun(gun)
    if linked and (linked.rounds == kind or linked.magazine == kind) then return true end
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
        local data = modData(item)
        if not (data and data.fishing_HookType) then add("No hook: nothing will bite", "bad") end
    end
    local bookNote = F.bookNote(item, ctx)
    if bookNote then notes[#notes + 1] = bookNote end
    return notes
end

return F
