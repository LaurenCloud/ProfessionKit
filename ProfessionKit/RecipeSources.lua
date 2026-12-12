local _, addon = ...
local Sources = {}
addon.RecipeSources = Sources
local pendingSpells = {}
local nativeSources = {}

function Sources.Entry(professionID, recipeID)
    local catalog = addon.recipeCatalog[professionID]
    return catalog and catalog[recipeID]
end

-- Unlearned recipes may expose only a catalog product and yield.
local function ReadRecipeData(row, info, profession, entry)
    local hasSchematic, schematic = pcall(C_TradeSkillUI.GetRecipeSchematic, row.id, false)
    if not hasSchematic then schematic = nil end
    addon.Client.ReadReagents(row, schematic)
    row.isGathering = info and info.isGatheringRecipe or false
    row.unsupported = info and (info.isSalvageRecipe or info.isRecraft) or false
    local outputID = schematic and schematic.outputItemID
    if not outputID or outputID == 0 then outputID = entry and entry.creates end
    local enchantType = Enum.TradeskillRecipeType and Enum.TradeskillRecipeType.Enchant
    if (info and info.isEnchantingRecipe) or (schematic and enchantType and schematic.recipeType == enchantType) then outputID = nil end
    local count = entry and entry.count
    local minimum = type(count) == "table" and count[1] or count or 1
    local maximum = type(count) == "table" and count[2] or minimum
    row.outputID = outputID
    row.outputMin, row.outputMax = minimum, maximum
    if schematic and outputID and schematic.outputItemID == outputID and schematic.quantityMin and schematic.quantityMin > 0 then
        row.outputMin = schematic.quantityMin
        row.outputMax = math.max(row.outputMin, schematic.quantityMax or row.outputMin)
    end
    if info and info.canSkillUp ~= nil then addon.Client.SetRecipeSkill(row, info, profession) end
end

function Sources.Row(recipeID, info, professionID, profession)
    local entry = Sources.Entry(professionID, recipeID)
    if entry and entry.faction and entry.faction ~= UnitFactionGroup("player") then return nil end
    local spell = C_Spell.GetSpellInfo(recipeID)
    local name = info and info.name or spell and spell.name
    if not name then
        if pendingSpells[recipeID] == nil and C_Spell.RequestLoadSpellData then
            pendingSpells[recipeID] = true
            C_Spell.RequestLoadSpellData(recipeID)
        end
        return nil
    end
    local category = info and info.categoryID and C_TradeSkillUI.GetCategoryInfo(info.categoryID)
    local row = {id = recipeID, professionID = professionID, name = name, outputName = name,
        icon = info and info.icon or spell and spell.iconID, learned = false, available = 0,
        category = category and category.name or "Recipes", isCamping = category and category.name == "Camping",
        requiredSkill = entry and entry.skill, sourceText = nativeSources[recipeID], nativeSourceType = info and info.sourceType,
        reagents = {}, requirements = {}}
    ReadRecipeData(row, info, profession, entry)
    return row
end

function Sources.SpellLoaded(recipeID)
    if pendingSpells[recipeID] then
        pendingSpells[recipeID] = false
        return true
    end
end

function Sources.WithCatalog(recipes, professionID, currentRank)
    local showUnlearned = currentRank ~= nil or addon.state.showUnlearned
    if not showUnlearned and not next(ProfessionKitDB.pinnedRecipes) then return recipes end
    local catalog = addon.recipeCatalog[professionID]
    local profession = addon.Client.ProfessionSkill(professionID)
    local result, seen = {}, {}
    for _, recipe in ipairs(recipes) do
        local entry = catalog and catalog[recipe.id]
        local requiredSkill = recipe.requiredSkill or (entry and entry.skill)
        if not currentRank or (requiredSkill and requiredSkill <= currentRank) or (not requiredSkill and recipe.learned) then
            result[#result + 1] = recipe
        end
        seen[recipe.id] = true
    end
    if catalog and C_SpellBook and C_SpellBook.IsSpellKnown then
        local faction = UnitFactionGroup("player")
        for id in pairs(showUnlearned and catalog or ProfessionKitDB.pinnedRecipes) do
            local entry = catalog[id]
            if entry and not seen[id] and (not currentRank or (entry.skill and entry.skill <= currentRank))
                and (not entry.faction or entry.faction == faction) and not C_SpellBook.IsSpellKnown(id, Enum.SpellBookSpellBank.Player) then
                local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, id)
                local row = Sources.Row(id, ok and info or nil, professionID, profession)
                if row then result[#result + 1] = row end
            end
        end
    end
    for _, row in ipairs(result) do
        if not row.learned and (showUnlearned or ProfessionKitDB.pinnedRecipes[row.id]) then
            -- Older character snapshots only retained acquisition details.
            if not row.outputMin or row.knownReagents == nil then
                local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, row.id)
                ReadRecipeData(row, ok and info or nil, profession, Sources.Entry(professionID, row.id))
            end
            addon.Client.LoadUnlearnedReagentItems(row)
            local output = addon.Client.Item(row.outputID, nil, addon.Client.OutputPrice)
            row.outputName, row.outputLink = output.name or row.name, output.link
            row.auction, row.age, row.bound, row.vendorSell = output.auction, output.age, output.bound, output.vendorSell
            addon.Model.PriceRecipe(row)
        end
    end
    return result
end

local function DatabaseValue(database, id, field)
    if database and database.Get then
        local success, value = pcall(database.Get, id, field)
        if success then return value end
    end
end

local methodNames = {trainer = "Profession trainer", vendor = "Vendor", quest = "Quest reward", drop = "Drop",
    crafted = "Crafted", discovery = "Discovered while crafting", world_object = "World object"}

local merchantFavorCurrencyID = 3402
local merchantFavorIcon

function Sources.MerchantFavorPrice(entry)
    if not entry or not entry.merchantFavor then return nil end
    if not merchantFavorIcon and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        local currency = C_CurrencyInfo.GetCurrencyInfo(merchantFavorCurrencyID)
        if currency and currency.iconFileID and currency.iconFileID > 0 then merchantFavorIcon = currency.iconFileID end
    end
    local texture = merchantFavorIcon or "Interface\\Icons\\Racial_Dwarf_FindTreasure"
    return "|T" .. texture .. ":14:14|t " .. entry.merchantFavor .. " Merchant's Favor"
end

local commerceFaction = {[2586] = "Alliance", [2587] = "Horde"}

function Sources.Describe(recipe, professionName)
    local entry = Sources.Entry(recipe.professionID, recipe.id) or {}
    local rows, added = {}, {}
    local function Add(label, value)
        if not value or value == "" or added[value] then return end
        added[value] = true
        local previous = rows[#rows]
        if previous and previous.label == label then
            previous.value = previous.value .. "\n" .. value
        else
            rows[#rows + 1] = {label = label, value = value}
        end
    end
    local sourceText = nativeSources[recipe.id] or recipe.sourceText
    if not sourceText and C_TradeSkillUI.GetRecipeSourceText then
        local success, text = pcall(C_TradeSkillUI.GetRecipeSourceText, recipe.id)
        if success and type(text) == "string" and text:find("%S") then
            sourceText = text
            nativeSources[recipe.id] = text
            recipe.sourceText = text
        end
    end
    local detailedMethods, trainer, dropped = {}, false, false
    for _, method in ipairs(entry.source or {}) do
        if method == "trainer" then trainer = true end
        if method == "drop" then dropped = true end
    end
    local dropOnly = dropped and #entry.source == 1 and not entry.autoLearned
    local heading = dropOnly and "Recipe drop" or "Where to learn"
    local merchantPrice = Sources.MerchantFavorPrice(entry)
    if merchantPrice then heading = "Recipe costs " .. merchantPrice end
    local nativeMethod = recipe.nativeSourceType and _G["BATTLE_PET_SOURCE_" .. recipe.nativeSourceType]
    local query, mapLabel, itemName
    if entry.teach then
        itemName = C_Item.GetItemInfo(entry.teach) or DatabaseValue(ItemDB or LibQuestieDB and LibQuestieDB.Item, entry.teach, "name")
        if itemName then
            query = itemName
        else
            addon.Client.RequestMissingItem(entry.teach)
            query = "where to learn " .. recipe.name
        end
    end
    local npcDatabase = NpcDB or LibQuestieDB and LibQuestieDB.Npc
    if dropped and entry.teach then
        local drops = DatabaseValue(ItemDB or LibQuestieDB and LibQuestieDB.Item, entry.teach, "npcDrops")
        if type(drops) == "number" then drops = {drops} end
        local names = {}
        for _, npcID in ipairs(drops or {}) do
            local name = DatabaseValue(npcDatabase, npcID, "name")
            if name then names[#names + 1] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:14:14|t " .. name end
            if #names == 3 then break end
        end
        if #names > 0 then
            Add("Drops from", table.concat(names, "\n") .. (#drops > #names and "\nand others" or ""))
            detailedMethods.drop = true
        end
    end
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    for _, group in ipairs({"vendors", "quests"}) do
        for _, location in ipairs(entry[group] or {}) do
            if not location.faction or location.faction == faction then
                local isQuest = group == "quests"
                local id = isQuest and location.id or location.npc
                local database = npcDatabase
                if isQuest then database = QuestDB or LibQuestieDB and LibQuestieDB.Quest end
                local name = DatabaseValue(database, id, "name")
                local zoneID = location.area or (location.areas and location.areas[1])
                local zone = zoneID and zoneID > 0 and C_Map and C_Map.GetAreaInfo(zoneID)
                if name or zone or isQuest then
                    local label = name or (isQuest and ("Quest #" .. id) or "Vendor")
                    local sourceLabel = isQuest and "Quest" or "Sold by"
                    if merchantPrice and not isQuest and location.faction then sourceLabel = location.faction .. " vendor" end
                    Add(sourceLabel, label .. (zone and (", " .. zone) or ""))
                    detailedMethods[isQuest and "quest" or "vendor"] = true
                    if merchantPrice and not isQuest and name then
                        query, mapLabel = name, "Find vendor on map"
                    elseif not query then
                        query = isQuest and ("quest #" .. id) or name
                    end
                end
            end
        end
    end
    local methods = {}
    for _, method in ipairs(entry.source or {}) do
        if not detailedMethods[method] and not dropOnly then methods[#methods + 1] = methodNames[method] or method end
    end
    if #methods > 0 then Add(#rows > 0 and "Also from" or "Source", table.concat(methods, " / ")) end
    if entry.autoLearned then Add("Source", "Learned automatically") end
    if #rows == 0 and not dropOnly then Add("Source", sourceText or nativeMethod or "No acquisition source recorded.") end
    if entry.reputation then
        local standings = {}
        for index = 1, #entry.reputation, 3 do
            local factionID, rank = entry.reputation[index], entry.reputation[index + 1]
            if not faction or not commerceFaction[factionID] or commerceFaction[factionID] == faction then
                local factionInfo = C_Reputation and C_Reputation.GetFactionDataByID(factionID)
                local standing = _G["FACTION_STANDING_LABEL" .. rank] or ("Rank " .. rank)
                standings[#standings + 1] = standing .. " with " .. (factionInfo and factionInfo.name or entry.reputation[index + 2])
            end
        end
        Add(merchantPrice and "Vendor rep" or "Reputation", table.concat(standings, " or "))
    elseif merchantPrice then
        Add("Vendor rep", "No rank listed")
    end
    if entry.skill then Add("Skill to learn", professionName .. " " .. entry.skill) end
    if entry.side and entry.side ~= faction then Add("Faction", entry.side) end
    if sourceText then Add("Details", sourceText) end
    if itemName then
        Add("Learn from", itemName)
        if not entry.bound then Add("Recipe on AH", addon.Model.Money(addon.Client.AuctionPrice(entry.teach), "?")) end
    end
    if not query and trainer then
        query, mapLabel = professionName .. " trainer", "Find trainers on map"
    end
    if not query and not entry.autoLearned and (sourceText or entry.teach) then query = "where to learn " .. recipe.name end
    return rows, query, mapLabel or "Find on map", heading
end
