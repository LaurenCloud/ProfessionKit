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
    local purchases, auctionMaterialCost = 0, 0
    for _, reagent in ipairs(recipe.reagents) do
        local needed = reagent.required * crafts
        if reagent.bound or not reagent.auction then
            auctionMaterialCost = nil
        elseif auctionMaterialCost then
            auctionMaterialCost = auctionMaterialCost + needed * reagent.auction
        end
        local missing = needed - reagent.owned
        if missing > 0 then
            if reagent.bound or not reagent.auction then return nil, nil end
            purchases = purchases + missing * reagent.auction
        end
    end
    if not recipe.auctionTotal then return nil, purchases end
    local salePrice = recipe.auctionTotal * crafts
    local auctionCut = math.floor(salePrice * auctionCutPercent / 100)
    local proceeds = salePrice - auctionCut
    return proceeds - purchases, purchases, auctionMaterialCost and proceeds - auctionMaterialCost, auctionMaterialCost
end

-- Average attempts per successful skill-up at the native orange, yellow and green difficulties.
local attemptsPerSkillUp = { [0] = 1, [1] = 2, [2] = 5 }

local function EstimateSkill(recipe)
    recipe.skillTargetLabel, recipe.craftsToSkillTarget = nil, nil
    if recipe.canSkillUp == nil or (recipe.canSkillUp and recipe.difficulty == nil and recipe.skillRoom ~= 0) then
        recipe.skillPerCraft, recipe.skillEstimate = nil, nil
        return
    end
    local attempts = attemptsPerSkillUp[recipe.difficulty]
    local room, points = recipe.skillRoom or math.huge, recipe.skillUps or 1
    local gain = recipe.canSkillUp and attempts and points / attempts or 0
    recipe.skillPerCraft = math.min(room, gain)
    recipe.skillEstimate = math.min(room, recipe.available * gain)
    local rank = recipe.skillRank
    if gain == 0 or room <= 0 or not rank then return end

    local thresholds = addon.skillThresholds[recipe.id]
    local gray = recipe.graySkill
    local yellow, green
    if thresholds and thresholds[2] == gray then
        yellow = thresholds[1]
        green = math.floor((yellow + gray) / 2)
        local difficulty = rank < yellow and 0 or rank < green and 1 or rank < gray and 2 or 3
        if difficulty ~= recipe.difficulty then yellow, green = nil, nil end
    end
    -- Green has only one remaining band, so the live gray threshold suffices.
    if not yellow and (recipe.difficulty ~= 2 or not gray or gray <= rank) then return end
    local limit = math.min(rank + room, gray)
    local remainingCrafts, projectedRank = recipe.available, rank
    for difficulty = recipe.difficulty, 2 do
        local boundary = difficulty == 0 and yellow or difficulty == 1 and green or gray
        local target = math.min(limit, boundary)
        if projectedRank < target then
            local attemptsPerGain = attemptsPerSkillUp[difficulty]
            local crafts = math.ceil((target - projectedRank) / points) * attemptsPerGain
            if not recipe.craftsToSkillTarget then
                recipe.craftsToSkillTarget = crafts
                if target < boundary then recipe.skillTargetLabel = "Trained skill cap at " .. target
                elseif target == gray then recipe.skillTargetLabel = "Turns gray at " .. target
                elseif target == green then recipe.skillTargetLabel = "Turns green at " .. target
                else recipe.skillTargetLabel = "Turns yellow at " .. target end
            end
            local used = math.min(remainingCrafts, crafts)
            projectedRank = math.min(limit, projectedRank + used * points / attemptsPerGain)
            remainingCrafts = remainingCrafts - used
            if remainingCrafts == 0 or projectedRank == limit then break end
        end
    end
    recipe.skillEstimate = projectedRank - rank
end

function Model.PriceRecipe(recipe)
    recipe.auctionTotal = recipe.auction and recipe.auction * recipe.outputMin or nil
    recipe.vendorTotal = recipe.vendorSell and recipe.vendorSell * recipe.outputMin or nil
    recipe.batchPrice = recipe.auctionTotal and recipe.auctionTotal * recipe.available or nil
    EstimateSkill(recipe)
end

function Model.OutputBatchTotals(recipe)
    if not recipe or not recipe.learned or recipe.available <= 0 or not recipe.outputID or recipe.isEnchant or recipe.isGathering then return nil end
    return {vendor = recipe.vendorTotal and recipe.vendorTotal * recipe.available, auction = recipe.batchPrice, bound = recipe.bound}
end

function Model.SkillPlanText(recipe)
    if not recipe.skillTargetLabel or not recipe.knownReagents or recipe.unsupported or #recipe.reagents == 0
        or (not recipe.learned and recipe.requiredSkill and recipe.requiredSkill > recipe.skillRank) then return end
    local lines = {recipe.skillTargetLabel}
    for _, reagent in ipairs(recipe.reagents) do
        if not reagent.owned or not reagent.required or reagent.required <= 0 then return end
        local missing = recipe.craftsToSkillTarget * reagent.required - reagent.owned
        if missing > 0 then
            local name = reagent.name or ("Item " .. reagent.id)
            if missing == 1 or name:match(" Bar$") then
                lines[#lines + 1] = "Need " .. missing .. " more " .. name .. (missing > 1 and "s" or "")
            else
                lines[#lines + 1] = name .. " — need " .. missing .. " more"
            end
        end
    end
    if #lines == 1 then lines[2] = "Enough materials in your bags" end
    return table.concat(lines, "\n")
end

local sectionOrder = {Pinned = 1, Recipes = 2, Neck = 3, Cloaks = 4, Chest = 5, Bracers = 6, Gloves = 7,
    Boots = 8, Weapons = 9, ["Two-handed weapons"] = 10, Shields = 11, ["Off-hands"] = 12,
    ["Other enchants"] = 13, ["Other crafts"] = 14, Camping = 15}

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

-- Training rank orders unrelated effects. Within the positions occupied by the same
-- stat, use the actual bonus: Forever has a +16 spell power recipe trained before +12.
local function OrderComparableEnchants(rows)
    local families = {}
    for index, recipe in ipairs(rows) do
        local enchant = addon.equipmentEnchants[recipe.id]
        if enchant then
            local before, amount, after = enchant.effect:match("^(.-)%+(%d+)(.-)$")
            if amount and not (before .. after):find("%d") then
                local stat = (before .. after):match("^%s*(.-)%s*$")
                local family = recipe.section .. "/" .. enchant.section .. "/" .. stat
                families[family] = families[family] or {positions = {}, variants = {}}
                local group = families[family]
                group.positions[#group.positions + 1] = index
                group.variants[#group.variants + 1] = {recipe = recipe, amount = tonumber(amount), index = index}
            end
        end
    end
    for _, group in pairs(families) do
        if #group.variants > 1 then
            table.sort(group.variants, function(left, right)
                if left.amount == right.amount then return left.index < right.index end
                return left.amount > right.amount
            end)
            for index, position in ipairs(group.positions) do rows[position] = group.variants[index].recipe end
        end
    end
end

function Model.Select(recipes, query, sort, pinnedRecipes, showUnlearned, maximumSkill, catalog)
    local rows = {}
    local auctionCutPercent = addon.Client.AuctionCutPercent()
    query = (query or ""):lower()
    for _, recipe in ipairs(recipes) do
        local matches = recipe.name:lower():find(query, 1, true) or recipe.category:lower():find(query, 1, true)
        local enchant = sort == "equipment" and addon.equipmentEnchants[recipe.id]
        if enchant and not matches then
            matches = enchant.section:lower():find(query, 1, true) or enchant.effect:lower():find(query, 1, true)
        end
        local entry = catalog and catalog[recipe.id]
        local requiredSkill = recipe.requiredSkill or (entry and entry.skill)
        local withinSkill = not maximumSkill or (requiredSkill and requiredSkill <= maximumSkill)
        if matches and withinSkill and (recipe.learned or showUnlearned or pinnedRecipes[recipe.id]) then
            recipe.marginPerCraft, recipe.purchasesPerCraft, recipe.auctionMaterialsMarginPerCraft = Model.CraftMargin(recipe, 1, auctionCutPercent)
            if sort == "equipment" then recipe.rankValue = requiredSkill
            else recipe.rankValue = RankValue(recipe, sort) end
            if pinnedRecipes[recipe.id] then recipe.section = "Pinned"
            elseif recipe.isCamping then recipe.section = "Camping"
            elseif sort == "equipment" then
                recipe.section = enchant and enchant.section or (recipe.isEnchant and "Other enchants" or "Other crafts")
            else recipe.section = "Recipes" end
            rows[#rows + 1] = recipe
        end
    end
    table.sort(rows, function(left, right)
        if left.section ~= right.section then return sectionOrder[left.section] < sectionOrder[right.section] end
        if sort ~= "equipment" and not showUnlearned and (left.available > 0) ~= (right.available > 0) then return left.available > 0 end
        local leftScore, rightScore = left.rankValue, right.rankValue
        if sort == "skill" and leftScore == rightScore then
            leftScore, rightScore = left.marginPerCraft, right.marginPerCraft
        end
        if leftScore == rightScore then
            if sort ~= "equipment" and sort ~= "margin" and left.available ~= right.available then return left.available > right.available end
            if left.name == right.name then return left.id < right.id end
            return left.name < right.name
        end
        if leftScore == nil then return false end
        if rightScore == nil then return true end
        return leftScore > rightScore
    end)
    if sort == "equipment" then OrderComparableEnchants(rows) end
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
