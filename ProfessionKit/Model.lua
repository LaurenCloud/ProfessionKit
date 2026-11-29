local _, addon = ...
addon.Model = {}
local Model = addon.Model

function Model.Money(copper, missingPriceText)
    if copper == nil then return missingPriceText or "—" end
    local sign = copper < 0 and "−" or ""
    copper = math.floor(math.abs(copper) + 0.5)
    return sign .. GetMoneyString(copper, true)
end

function Model.Duration(seconds)
    if seconds == nil then return "—" end
    seconds = math.max(0, math.ceil(seconds))
    local hours, minutes = math.floor(seconds / 3600), math.floor(seconds / 60) % 60
    if hours > 0 then return hours .. "h " .. minutes .. "m" end
    if minutes > 0 then return minutes .. "m " .. (seconds % 60) .. "s" end
    return seconds .. "s"
end

function Model.BatchTiming(request, now)
    if not request.castSeconds then return nil, nil end
    local remaining = request.remaining * request.castSeconds
    if request.castEndTime then
        remaining = math.max(0, request.castEndTime - now) + math.max(0, request.remaining - 1) * request.castSeconds
    end
    local elapsed = request.startedAt and math.max(0, now - request.startedAt) or 0
    return elapsed + remaining, remaining
end

Model.difficulties = {
    [0] = { label = "High skill-up chance", color = {1, 0.58, 0.22} },
    [1] = { label = "Medium skill-up chance", color = {1, 0.83, 0.35} },
    [2] = { label = "Low skill-up chance", color = {0.49, 0.79, 0.48} },
    [3] = { label = "No skill-up", color = {0.55, 0.59, 0.65} },
}

function Model.Difficulty(recipe)
    return Model.difficulties[recipe.canSkillUp and recipe.difficulty or 3] or Model.difficulties[3]
end

function Model.CraftMargin(recipe, crafts, auctionCutPercent)
    if not recipe.outputID or recipe.bound or recipe.isEnchant or recipe.isGathering or recipe.unsupported
        or not recipe.knownReagents or (not recipe.learned and #recipe.reagents == 0)
        or crafts < 1 or crafts ~= math.floor(crafts) then return nil, nil end
    local purchases = 0
    for _, reagent in ipairs(recipe.reagents) do
        local needed = reagent.required * crafts
        local missing = needed - reagent.owned
        if missing > 0 then
            if reagent.bound or not reagent.auction then return nil, nil end
            purchases = purchases + missing * reagent.auction
        end
    end
    if not recipe.auctionTotal then return nil, purchases end
    local salePrice = recipe.auctionTotal * crafts
    local auctionCut = math.floor(salePrice * auctionCutPercent / 100)
    return salePrice - auctionCut - purchases, purchases
end

function Model.PriceRecipe(recipe)
    recipe.auctionTotal = recipe.auction and recipe.auction * recipe.outputMin or nil
    recipe.vendorTotal = recipe.vendorSell and recipe.vendorSell * recipe.outputMin or nil
    recipe.batchPrice = recipe.auctionTotal and recipe.auctionTotal * recipe.available or nil
    if recipe.canSkillUp == nil then
        recipe.skillPerCraft, recipe.skillEstimate = nil, nil
        return
    end
    local chance = ({ [0] = 1, [1] = 0.5, [2] = 0.2, [3] = 0 })[recipe.difficulty] or 0
    -- Cap the estimate at the recipe's gray threshold as well as the trained skill cap.
    -- Color alone cannot tell us the exact probability curve; the UI calls this an estimate.
    recipe.skillPerCraft = recipe.canSkillUp and math.min(recipe.skillRoom or math.huge, recipe.skillUps * chance) or 0
    recipe.skillEstimate = recipe.canSkillUp and math.min(recipe.skillRoom or math.huge, recipe.available * recipe.skillUps * chance) or 0
end

local sectionOrder = {Pinned = 1, Recipes = 2, Camping = 3}

local function RankValue(recipe, sort)
    if sort == "margin" then return recipe.marginPerCraft end
    if sort == "auction" then
        if not recipe.outputID or recipe.bound or recipe.isEnchant then return nil end
        if recipe.available == 0 then return recipe.auctionTotal end
        return recipe.batchPrice
    end
    if recipe.available > 0 then return recipe.skillEstimate end
    return recipe.skillPerCraft
end

function Model.Select(recipes, query, sort, pinnedRecipes, showUnlearned, maximumSkill, catalog)
    local rows = {}
    local auctionCutPercent = addon.Client.AuctionCutPercent()
    query = (query or ""):lower()
    for _, recipe in ipairs(recipes) do
        local matches = recipe.name:lower():find(query, 1, true) or recipe.category:lower():find(query, 1, true)
        local entry = catalog and catalog[recipe.id]
        local requiredSkill = recipe.requiredSkill or (entry and entry.skill)
        local withinSkill = not maximumSkill or (requiredSkill and requiredSkill <= maximumSkill)
        if matches and withinSkill and (recipe.learned or showUnlearned or pinnedRecipes[recipe.id]) then
            recipe.marginPerCraft, recipe.purchasesPerCraft = Model.CraftMargin(recipe, 1, auctionCutPercent)
            recipe.rankValue = RankValue(recipe, sort)
            if pinnedRecipes[recipe.id] then recipe.section = "Pinned"
            elseif recipe.isCamping then recipe.section = "Camping"
            else recipe.section = "Recipes" end
            rows[#rows + 1] = recipe
        end
    end
    table.sort(rows, function(left, right)
        if left.section ~= right.section then return sectionOrder[left.section] < sectionOrder[right.section] end
        if not showUnlearned and (left.available > 0) ~= (right.available > 0) then return left.available > 0 end
        local leftScore, rightScore = left.rankValue, right.rankValue
        if sort == "skill" and leftScore == rightScore then
            leftScore, rightScore = left.marginPerCraft, right.marginPerCraft
        end
        if leftScore == rightScore then
            if sort ~= "margin" and left.available ~= right.available then return left.available > right.available end
            if left.name == right.name then return left.id < right.id end
            return left.name < right.name
        end
        if leftScore == nil then return false end
        if rightScore == nil then return true end
        return leftScore > rightScore
    end)
    return rows
end

function Model.MaximumCraftCount(recipe)
    if not recipe then return 0 end
    return math.min(recipe.available, recipe.charges or math.huge, recipe.canCreateMultiple and 99999 or 1)
end

function Model.CraftAllowed(recipe, count, currentProfessionID, selectedProfessionID, inCombat)
    if inCombat then return false, "Crafting is unavailable during combat." end
    if currentProfessionID ~= selectedProfessionID then return false, "Wait for this profession to finish loading." end
    if not recipe or not recipe.learned then return false, "Select a learned recipe." end
    if recipe.unsupported then return false, "This recipe needs the original crafting window." end
    if recipe.disabled then return false, recipe.disabledReason and recipe.disabledReason ~= "" and recipe.disabledReason or "This recipe is currently unavailable." end
    if count < 1 or count ~= math.floor(count) then return false, "Enter a whole number of crafts." end
    if recipe.cooldown and recipe.cooldown > 0 then return false, "Cooldown: " .. Model.Duration(recipe.cooldown) .. " remaining" end
    if recipe.charges == 0 then return false, "No recipe charges available." end
    if not recipe.canCreateMultiple and count > 1 then return false, "This recipe can only be crafted one at a time." end
    if recipe.charges and count > recipe.charges then return false, "Only " .. recipe.charges .. " recipe charges available." end
    if count > recipe.available then return false, "Not enough available materials." end
    for _, requirement in ipairs(recipe.requirements) do
        if not requirement.met then return false, "Requires: " .. requirement.name end
    end
    return true
end
