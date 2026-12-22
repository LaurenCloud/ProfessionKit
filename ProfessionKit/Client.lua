local addonName, addon = ...
addon.Client = {}
local Client = addon.Client

-- Share one optional, versioned view across recipe sources and trainers.
local questieProvider, questieDatabase
function Client.QuestieDatabase()
    if type(GetLibQuestieDB) ~= "function" then return end
    if questieProvider ~= GetLibQuestieDB then
        questieProvider, questieDatabase = GetLibQuestieDB, nil
        local success, database = pcall(questieProvider, 6, addonName)
        if success and type(database) == "table" then questieDatabase = database end
    end
    return questieDatabase
end

function Client.ItemName(itemID)
    local name = C_Item.GetItemInfo(itemID)
    if name then return name end
    local database = Client.QuestieDatabase()
    if database and database.Item then
        local success, value = pcall(database.Item.Get, itemID, "name")
        if success and value then return value end
    end
    Client.RequestMissingItem(itemID)
end

local neutralAuctioneers = {
    [8661] = true,  -- Beardo, Gadgetzan
    [9857] = true,  -- Grizzlin, Everlook
    [9858] = true,  -- Kresky, Booty Bay
    [15677] = true, -- Graves, Booty Bay
    [15681] = true, -- O'reely, Booty Bay
}

function Client.AuctionCutPercent()
    local auctioneerGUID = UnitGUID("npc")
    local auctioneerID = auctioneerGUID and tonumber(auctioneerGUID:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    return neutralAuctioneers[auctioneerID] and 15 or 5
end
local Model = addon.Model

function Client.Professions()
    local rows = {}
    local slots = { GetProfessions() }
    -- Primary professions, Cooking, Fishing, First Aid, then other skill slots.
    for _, index in ipairs({1, 2, 5, 4, 6, 3, 7}) do
        if slots[index] then
            local name, icon, rank, maximum, _, _, skillLine, modifier = GetProfessionInfo(slots[index])
            if name and skillLine and skillLine ~= 3012 then
                rows[#rows + 1] = { id = skillLine, name = name, icon = icon, rank = rank, maximum = maximum, bonus = modifier or 0 }
            end
        end
    end
    return rows
end

function Client.OpenInfo()
    local api = C_TradeSkillUI
    if not api.IsTradeSkillReady() or (api.IsDataSourceChanging and api.IsDataSourceChanging()) then return nil end
    if api.IsTradeSkillLinked and api.IsTradeSkillLinked() then return nil end
    local profession = api.GetBaseProfessionInfo()
    if not profession or not profession.professionID or profession.professionID == 0 then return nil end
    return profession
end

function Client.ProfessionSkill(professionID)
    local current = Client.OpenInfo()
    if current and current.professionID == professionID then return current end
    for _, profession in ipairs(Client.Professions()) do
        if profession.id == professionID then
            return {professionID = professionID, skillLevel = profession.rank, maxSkillLevel = profession.maximum}
        end
    end
end

-- Only share scalar observations during one synchronous UI refresh. Item tables are
-- recipe-specific, and a hardware click must always read the bags again.
local refreshItems

function Client.WithRefreshItems(refresh, ...)
    local previous = refreshItems
    refreshItems = {owned = {}, prices = {}, ages = {}, auctionCutPercent = Client.AuctionCutPercent()}
    local ok, result = pcall(refresh, ...)
    refreshItems = previous
    if not ok then error(result, 0) end
    return result
end

function Client.BagCount(itemID)
    local owned = refreshItems and refreshItems.owned
    if owned and owned[itemID] ~= nil then return owned[itemID] end
    local count = C_Item.GetItemCount(itemID, false, false, false) or 0
    if owned then owned[itemID] = count end
    return count
end

local function AuctionatorPrice(itemID)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not api or not api.GetAuctionPriceByItemID then return end
    local success, price = pcall(api.GetAuctionPriceByItemID, "ProfessionKit", itemID)
    if not success or type(price) ~= "number" or price <= 0 then return end
    if api.GetAuctionAgeByItemID then
        local valid, age = pcall(api.GetAuctionAgeByItemID, "ProfessionKit", itemID)
        if valid and type(age) == "number" then return price, age end
    end
    return price
end

function Client.SaveAuctionQuotes(auctionCutPercent, outputPrices, targets, observedAt)
    ProfessionKitAuctionQuotes = ProfessionKitAuctionQuotes or {}
    local market = ProfessionKitAuctionQuotes[auctionCutPercent] or {items = {}}
    for itemID in pairs(targets) do
        local price = outputPrices[itemID]
        market.items[itemID] = price and {price = price, recordedPrice = AuctionatorPrice(itemID), observedAt = observedAt} or nil
    end
    ProfessionKitAuctionQuotes[auctionCutPercent] = market
end

function Client.OutputPrice(itemID)
    local recorded, age = Client.AuctionPrice(itemID)
    local market = ProfessionKitAuctionQuotes and ProfessionKitAuctionQuotes[refreshItems and refreshItems.auctionCutPercent or Client.AuctionCutPercent()]
    local quote = market and market.items[itemID]
    if not quote then return recorded, age end
    local daysSinceScan = math.max(0, math.floor((time() - (quote.observedAt or market.observedAt)) / 86400))
    -- Auctionator may still have the browse price that preceded the detailed search.
    -- A changed database price or a more recent day supersedes that completed scan.
    if recorded and (recorded ~= quote.recordedPrice or (age and age < daysSinceScan)) then
        market.items[itemID] = nil
        return recorded, age
    end
    return quote.price, daysSinceScan
end

function Client.AuctionPrice(itemID)
    if not refreshItems then return AuctionatorPrice(itemID) end
    local price = refreshItems.prices[itemID]
    if price ~= nil then return price or nil, refreshItems.ages[itemID] end
    local observed, age = AuctionatorPrice(itemID)
    refreshItems.prices[itemID], refreshItems.ages[itemID] = observed or false, age
    return observed, age
end

local missingItemData = {}
local knownItemInfo = {}

function Client.RequestMissingItem(itemID)
    if missingItemData[itemID] ~= nil then return end
    missingItemData[itemID] = "pending"
    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
end

function Client.ItemDataLoaded(itemID, success)
    if not itemID or not missingItemData[itemID] or missingItemData[itemID] == "delivered" then return false end
    if success == false then
        missingItemData[itemID] = "failed"
        return false
    end
    missingItemData[itemID] = "delivered"
    return true
end

function Client.RetryMissingItems()
    for itemID, status in pairs(missingItemData) do
        if status ~= "pending" then missingItemData[itemID] = nil end
    end
end

function Client.Item(itemID, record, priceLookup)
    if not itemID or itemID == 0 then return {} end
    local name, link, _, _, _, _, _, _, _, icon, sell, _, _, bind = C_Item.GetItemInfo(itemID)
    local known = knownItemInfo[itemID]
    if name then
        if not known then known = {}; knownItemInfo[itemID] = known end
        known.name, known.link, known.icon, known.sell, known.bind = name, link, icon, sell, bind
        if missingItemData[itemID] == "delivered" then missingItemData[itemID] = nil end
    else
        Client.RequestMissingItem(itemID)
        -- A cache miss can temporarily hide the bind type, which would discard a valid Auctionator quote.
        if known then name, link, icon, sell, bind = known.name, known.link, known.icon, known.sell, known.bind end
    end
    record = record or {}
    if not name and record.cached then
        name, link, icon, sell = record.name, record.link, record.icon, record.vendorSell
        bind = record.bound and 1 or 0
    end
    record.name, record.link, record.icon = name or ("Item " .. itemID), link or ("item:" .. itemID), icon
    record.vendorSell, record.bound, record.cached = sell, bind == 1, name ~= nil
    record.auction, record.age = nil, nil
    if record.cached and not record.bound then
        record.auction, record.age = (priceLookup or Client.AuctionPrice)(itemID)
    end
    local vendor = ProfessionKitDB and ProfessionKitDB.vendorPrices and ProfessionKitDB.vendorPrices[itemID]
    record.vendorBuy = vendor and vendor.price or nil
    return record
end

local function PlainNumber(value)
    if issecretvalue and issecretvalue(value) then return nil end
    if type(value) == "number" and value == value and value ~= math.huge then return value end
end

function Client.Cooldown(recipeID)
    -- The profession API returns remaining seconds, not a start timestamp. A
    -- recharging recipe can still be used while it has charges left.
    local remaining, charges, maximumCharges
    if C_TradeSkillUI.GetRecipeCooldown then
        local seconds, _, available, maximum = C_TradeSkillUI.GetRecipeCooldown(recipeID)
        remaining, charges, maximumCharges = PlainNumber(seconds), PlainNumber(available), PlainNumber(maximum)
    end
    if maximumCharges and maximumCharges > 0 and charges then
        return charges > 0 and 0 or math.max(0, remaining or 0), math.max(0, charges)
    end
    if remaining and remaining > 0 then return remaining, nil end
    local chargeInfo = C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(recipeID)
    if chargeInfo and PlainNumber(chargeInfo.currentCharges) and PlainNumber(chargeInfo.maxCharges) and chargeInfo.maxCharges > 0 then
        local start, duration = PlainNumber(chargeInfo.cooldownStartTime), PlainNumber(chargeInfo.cooldownDuration)
        remaining = start and duration and math.max(0, start + duration - GetTime()) or 0
        return chargeInfo.currentCharges > 0 and 0 or remaining, chargeInfo.currentCharges
    end
    local cooldown = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(recipeID)
    if cooldown then
        local start, duration = PlainNumber(cooldown.startTime), PlainNumber(cooldown.duration)
        local global = C_Spell.GetSpellCooldown(61304)
        local globalStart = global and PlainNumber(global.startTime)
        local globalDuration = global and PlainNumber(global.duration)
        -- Compare the actual GCD interval; isOnGCD is only reliable inside its event.
        local onlyGlobal = start and duration and globalStart and globalDuration and duration > 0
            and math.abs(start - globalStart) < 0.01 and math.abs(duration - globalDuration) < 0.01
        if start and duration and not onlyGlobal then return math.max(0, start + duration - GetTime()), nil end
    end
    return 0, nil
end

function Client.SetRecipeSkill(recipe, info, profession)
    recipe.difficulty = info.relativeDifficulty
    recipe.canSkillUp = info.canSkillUp == true
    recipe.skillUps = math.max(1, info.numSkillUps or 1)
    recipe.skillRank = profession and profession.skillLevel
    recipe.graySkill = info.maxTrivialLevel
    recipe.skillRoom = profession and profession.maxSkillLevel and profession.skillLevel and math.max(0, profession.maxSkillLevel - profession.skillLevel) or nil
    if profession and profession.skillLevel and info.maxTrivialLevel and info.maxTrivialLevel > 0 then
        recipe.skillRoom = math.min(recipe.skillRoom or math.huge, math.max(0, info.maxTrivialLevel - profession.skillLevel))
    end
end

-- A required item can occupy several slots. Pool the requirements before spending the contents of a bag stack.
local function AddReagent(recipe, byItemID, itemID, required)
    local reagent = byItemID[itemID]
    if not reagent then
        -- Keep the ingredient list for offline browsing and AH searches. Hidden
        -- unlearned recipes do not need item data, quotes or inventory yet.
        reagent = recipe.learned and Client.Item(itemID) or {}
        reagent.id, reagent.required = itemID, 0
        if recipe.learned then reagent.owned = Client.BagCount(itemID) end
        byItemID[itemID] = reagent
        recipe.reagents[#recipe.reagents + 1] = reagent
    end
    reagent.required = reagent.required + required
end

function Client.ReadReagents(recipe, schematic)
    recipe.reagents = {}
    recipe.knownReagents = schematic ~= nil and type(schematic.reagentSlotSchematics) == "table"
    local byItemID = {}
    for _, slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
        if slot.required then
            local options = slot.reagents or {}
            if slot.reagentType ~= Enum.CraftingReagentType.Basic or #options ~= 1 or not options[1].itemID then
                recipe.knownReagents = false
                if recipe.learned then recipe.unsupported = true end
            else
                AddReagent(recipe, byItemID, options[1].itemID, slot.quantityRequired or 1)
            end
        end
    end
    if recipe.learned then
        for _, reagent in ipairs(recipe.reagents) do
            if reagent.required > 0 then recipe.available = math.min(recipe.available, math.floor(reagent.owned / reagent.required)) end
        end
    end
    -- An unlearned schematic can have its product before the server supplies its materials.
    if not recipe.learned and #recipe.reagents == 0 then recipe.knownReagents = false end
end

function Client.Recipe(recipeID, profession)
    local api = C_TradeSkillUI
    local info = api.GetRecipeInfo(recipeID)
    if not info or info.isDummyRecipe then return nil end
    if not info.learned then
        if info.learned ~= false then return nil end
        profession = profession or Client.OpenInfo()
        return addon.RecipeSources.Row(recipeID, info, profession and profession.professionID, profession)
    end
    local schematic = api.GetRecipeSchematic(recipeID, false)
    if not schematic then return nil end
    local itemID = schematic.outputItemID
    local output = Client.Item(itemID, nil, Client.OutputPrice)
    local category = info.categoryID and api.GetCategoryInfo(info.categoryID)
    local spell = C_Spell.GetSpellInfo(recipeID)
    local recipeTypes = Enum.TradeskillRecipeType or {}
    local isEnchant = schematic.recipeType == recipeTypes.Enchant and recipeTypes.Enchant ~= nil or info.isEnchantingRecipe == true
    local isGathering = info.isGatheringRecipe == true or (recipeTypes.Gathering ~= nil and schematic.recipeType == recipeTypes.Gathering)
    local cooldown, charges = Client.Cooldown(recipeID)
    local recipe = {
        id = recipeID, name = info.name or "Loading recipe…", learned = info.learned,
        icon = info.icon or output.icon, category = category and category.name or "Recipes",
        isCamping = category ~= nil and category.name == "Camping",
        available = math.max(0, api.GetCraftableCount(recipeID) or 0),
        outputID = itemID, outputName = output.name or info.name, outputLink = output.link,
        outputMin = schematic.quantityMin or 1, outputMax = schematic.quantityMax or schematic.quantityMin or 1,
        auction = output.auction, age = output.age, bound = output.bound,
        vendorSell = output.vendorSell, reagents = {}, requirements = api.GetRecipeRequirements(recipeID) or {},
        cooldown = cooldown, charges = charges,
        isEnchant = isEnchant, isGathering = isGathering,
        canCreateMultiple = info.canCreateMultiple ~= false and not isEnchant and not isGathering
            and not (api.HasNoReagentCost and api.HasNoReagentCost(recipeID)),
        disabled = info.disabled == true or info.craftable == false, disabledReason = info.disabledReason,
        description = isEnchant and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(recipeID) or nil,
        castSeconds = spell and type(spell.castTime) == "number" and spell.castTime > 0 and spell.castTime / 1000 or nil,
        unsupported = isGathering or info.isSalvageRecipe == true or info.isRecraft == true
            or (not isEnchant and (not itemID or itemID == 0))
            or (isEnchant and (not api.CraftEnchant or not api.GetEnchantItems)),
    }
    profession = profession or Client.OpenInfo()
    Client.SetRecipeSkill(recipe, info, profession)
    if recipe.available == math.huge then recipe.available = 1 end
    if isEnchant then
        recipe.outputName, recipe.auction, recipe.age, recipe.vendorSell = recipe.name, nil, nil, nil
    end
    Client.ReadReagents(recipe, schematic)
    Model.PriceRecipe(recipe)
    return recipe
end

local function RefreshReagentValues(recipe)
    local availableFromBags
    for _, reagent in ipairs(recipe.reagents) do
        reagent.owned = Client.BagCount(reagent.id)
        if reagent.required > 0 then
            availableFromBags = math.min(availableFromBags or math.huge, math.floor(reagent.owned / reagent.required))
        end
        if not reagent.bound then reagent.auction, reagent.age = Client.AuctionPrice(reagent.id) end
    end
    if recipe.knownReagents and availableFromBags then recipe.available = availableFromBags end
end

function Client.LoadUnlearnedReagentItems(recipe)
    for _, reagent in ipairs(recipe.reagents) do
        Client.Item(reagent.id, reagent)
        reagent.owned = Client.BagCount(reagent.id)
    end
end

function Client.Read(professionID, previousRows)
    local current = Client.OpenInfo()
    if not current or current.professionID ~= professionID then return nil end
    local recipes, seen = {}, {}
    local child = C_TradeSkillUI.GetChildProfessionInfo and C_TradeSkillUI.GetChildProfessionInfo()
    local skillLine = child and child.professionID and child.professionID > 0 and child.professionID or professionID
    local recipeIDs = C_TradeSkillUI.GetAllRecipeIDs()
    if not recipeIDs then return nil end
    local unlearned = {}
    for _, row in ipairs(previousRows or {}) do
        if row.professionID == professionID and not row.learned and row.knownReagents then unlearned[row.id] = row end
    end
    for _, recipeID in ipairs(recipeIDs) do
        if not C_TradeSkillUI.IsRecipeInSkillLine or C_TradeSkillUI.IsRecipeInSkillLine(recipeID, skillLine) then
            local recipe = unlearned[recipeID]
            local info = recipe and C_TradeSkillUI.GetRecipeInfo(recipeID)
            if info and info.learned == false and not info.isDummyRecipe then
                if info.canSkillUp ~= nil then Client.SetRecipeSkill(recipe, info, current) end
            else
                recipe = Client.Recipe(recipeID, current)
            end
            if recipe and not seen[recipe.id] then
                seen[recipe.id] = true
                recipes[#recipes + 1] = recipe
            end
        end
    end
    if #recipes > 0 then
        local previousBook = ProfessionKitRecipeBook[professionID]
        local saved = {}
        for index, recipe in ipairs(recipes) do
            local entry = previousBook and previousBook[index]
            if entry and entry.id == recipe.id and entry.reagents == recipe.reagents and recipe == unlearned[recipe.id] then
                -- This snapshot already shares the refreshed ingredients. Keep UI sort
                -- fields out of the saved book and update the native skill information.
                entry.difficulty, entry.canSkillUp = recipe.difficulty, recipe.canSkillUp
                entry.skillRoom, entry.skillUps = recipe.skillRoom, recipe.skillUps
                entry.skillRank, entry.graySkill = recipe.skillRank, recipe.graySkill
            else
                entry = {}
                for key, value in pairs(recipe) do
                    if key ~= "requirements" then entry[key] = value end
                end
                -- Station proximity is meaningful only in the live profession.
                entry.requirements = {}
            end
            saved[index] = entry
        end
        ProfessionKitRecipeBook[professionID] = saved
    end
    return recipes
end

-- Some clients expose recipe IDs across professions. A source-scoped client
-- can still display the character's last visit without opening a trade skill.
function Client.Browse(professionID)
    local saved = ProfessionKitRecipeBook[professionID]
    if saved then
        local profession = Client.ProfessionSkill(professionID)
        for _, recipe in ipairs(saved) do
            if profession and recipe.skillRank ~= profession.skillLevel then
                local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, recipe.id)
                if ok and info and info.canSkillUp ~= nil then
                    Client.SetRecipeSkill(recipe, info, profession)
                elseif recipe.skillRank then
                    -- The stored difficulty belongs to a different rank. Wait for a fresh native reading.
                    recipe.skillRank, recipe.difficulty, recipe.canSkillUp = nil, nil, nil
                end
            end
            if recipe.knownReagents == nil then
                local ok, schematic = pcall(C_TradeSkillUI.GetRecipeSchematic, recipe.id, false)
                if ok and schematic and schematic.reagentSlotSchematics then
                    Client.ReadReagents(recipe, schematic)
                elseif recipe.learned and not recipe.unsupported and #recipe.reagents > 0 then
                    -- Older snapshots retained individual slots. Pool repeated items before pricing them.
                    local previous, byItemID = recipe.reagents, {}
                    recipe.reagents, recipe.knownReagents = {}, true
                    for _, reagent in ipairs(previous) do
                        AddReagent(recipe, byItemID, reagent.id, reagent.required)
                    end
                end
            end
            if recipe.learned then RefreshReagentValues(recipe) end
            if recipe.learned and recipe.outputID and not recipe.isEnchant and not recipe.bound then
                recipe.auction, recipe.age = Client.OutputPrice(recipe.outputID)
            end
            if recipe.learned and recipe.outputMin then Model.PriceRecipe(recipe) end
        end
        return saved
    end
    local recipes = {}
    local api = C_TradeSkillUI
    if not api.IsRecipeInSkillLine then return recipes end
    local skill = Client.ProfessionSkill(professionID)
    if not skill then return recipes end
    local seen = {}
    local function ReadCandidates(spells)
        for _, recipeID in ipairs(spells or {}) do
            if not seen[recipeID] then
                seen[recipeID] = true
                local checked, matches = pcall(api.IsRecipeInSkillLine, recipeID, professionID)
                if checked and matches then
                    local success, recipe = pcall(Client.Recipe, recipeID, skill)
                    if success and recipe then recipes[#recipes + 1] = recipe end
                end
            end
        end
    end
    if api.GetProfessionSpells then
        local success, spells = pcall(api.GetProfessionSpells, professionID)
        if success then ReadCandidates(spells) end
    end
    -- The browser can open before the client has any trade-skill session.
    local success, recipeIDs = pcall(api.GetAllRecipeIDs)
    if success then ReadCandidates(recipeIDs) end
    return recipes
end

function Client.RecordVendor()
    for index = 1, GetMerchantNumItems() do
        local link = GetMerchantItemLink(index)
        local info = C_MerchantFrame.GetItemInfo(index)
        local price, stack, extended = info and info.price, info and info.stackCount, info and info.hasExtendedCost
        local itemID = link and tonumber(link:match("item:(%d+)"))
        if itemID and price and stack and stack > 0 and not extended then
            ProfessionKitDB.vendorPrices[itemID] = { price = price / stack, observed = time() }
        end
    end
end
