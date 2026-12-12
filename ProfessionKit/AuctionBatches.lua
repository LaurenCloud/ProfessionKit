local _, addon = ...
local Batches = {}
addon.AuctionBatches = Batches

function Batches.Recipes(visit)
    for _, profession in ipairs(addon.Client.Professions()) do
        local recipes = addon.Client.Browse(profession.id)
        for _, recipe in ipairs(addon.RecipeSources.WithCatalog(recipes, profession.id, profession.rank)) do
            visit(recipe, profession)
        end
    end
end

local function Eligible(recipe)
    return recipe.outputID and recipe.knownReagents and #recipe.reagents > 0 and not
        (recipe.bound or recipe.isEnchant or recipe.isGathering or recipe.unsupported)
end

-- Read each product and material book once, even when recipes share items.
function Batches.ListingKeys(scan)
    local keys = {}
    local function Include(itemID)
        if scan.quantities[itemID] then return true end
        local variants = scan.listedKeys[itemID]
        if variants then
            for _, key in pairs(variants) do keys[#keys + 1] = key end
        elseif scan.baseKeys[itemID] then
            -- A bulk browse can omit a traded commodity. Read its current book directly.
            keys[#keys + 1] = scan.baseKeys[itemID]
        else
            return false -- Equipment searches need an actual level/suffix key.
        end
        scan.quantities[itemID] = {}
        return true
    end
    Batches.Recipes(function(recipe)
        if not Eligible(recipe) or not Include(recipe.outputID) then return end
        scan.outputBooks[recipe.outputID] = scan.outputBooks[recipe.outputID] or {}
        for _, reagent in ipairs(recipe.reagents) do
            if not reagent.bound then Include(reagent.id) end
        end
    end)
    table.sort(keys, function(left, right) return left.itemID < right.itemID end)
    return keys
end

function Batches.ReadListings(scan, key, commodity, checkpoint)
    local search = C_AuctionHouse
    local quantities, outputBook = scan.quantities[key.itemID], scan.outputBooks[key.itemID]
    local count, read, argument
    if commodity then
        count, read, argument = search.GetNumCommoditySearchResults, search.GetCommoditySearchResultInfo, key.itemID
    else
        count, read, argument = search.GetNumItemSearchResults, search.GetItemSearchResultInfo, key
    end
    local listingCount = count(argument)
    for index = 1, listingCount do
        checkpoint()
        local listing = read(argument, index)
        if listing then
            local price = listing.buyoutAmount
            if commodity then price = listing.unitPrice end
            local quantity = listing.quantity
            if price and price > 0 and quantity and quantity > 0 then
                scan.lowestAsks[key.itemID] = math.min(price, scan.lowestAsks[key.itemID] or price)
                local owned = listing.containsOwnerItem or listing.containsAccountItem or (listing.numOwnerItems or 0) > 0
                if outputBook then
                    local minimumRemaining = listing.timeLeftSeconds
                    if not minimumRemaining and listing.timeLeft and search.GetTimeLeftBandInfo then
                        minimumRemaining = search.GetTimeLeftBandInfo(listing.timeLeft)
                    end
                    if not owned then
                        local source = listing.timeLeftSeconds and "seconds" or minimumRemaining and "timeBand" or "unknown"
                        scan.expirySources[source] = scan.expirySources[source] + 1
                    end
                    local earliestExpiry = minimumRemaining and scan.listingStartedAt + minimumRemaining
                    addon.AuctionDemand.AddListing(outputBook, price, quantity, earliestExpiry, owned, commodity and listing.auctionID)
                end
                if not owned then
                    quantities[price] = (quantities[price] or 0) + quantity
                end
            end
        end
    end
    return count(argument) == listingCount
end

-- Native table.sort cannot yield. Sort small runs of numeric prices, then
-- merge them in Lua so even one item with thousands of prices can pause.
local function SortedPrices(quantities, checkpoint)
    local runSize = 256
    local prices, run = {}, {}
    local function AppendRun()
        table.sort(run)
        for _, price in ipairs(run) do prices[#prices + 1] = price end
        run = {}
    end
    for price in pairs(quantities) do
        checkpoint()
        run[#run + 1] = price
        if #run == runSize then AppendRun() end
    end
    if #prices == 0 then table.sort(run); return run end
    if #run > 0 then AppendRun() end

    local buffer = {}
    while runSize < #prices do
        for first = 1, #prices, 2 * runSize do
            local middle = first + runSize
            local last = math.min(middle + runSize - 1, #prices)
            local left, right = first, middle
            for index = first, last do
                checkpoint()
                if right > last or (left < middle and prices[left] < prices[right]) then
                    buffer[index] = prices[left]
                    left = left + 1
                else
                    buffer[index] = prices[right]
                    right = right + 1
                end
            end
        end
        prices, buffer = buffer, prices
        runSize = runSize * 2
    end
    return prices
end

function Batches.PriceTiers(quantities, checkpoint)
    local prices = SortedPrices(quantities, checkpoint)
    local tiers = {}
    local units, cost = 0, 0
    for index, price in ipairs(prices) do
        checkpoint()
        local quantity = quantities[price]
        units, cost = units + quantity, cost + quantity * price
        tiers[index] = {price = price, units = units, cost = cost}
    end
    return tiers
end

-- Find the last unit we would buy. Earlier tiers are taken in full.
local function PurchaseCost(tiers, quantity)
    local low, high = 1, #tiers
    while low < high do
        local middle = math.floor((low + high) / 2)
        if tiers[middle].units < quantity then low = middle + 1 else high = middle end
    end
    local tier = tiers[low]
    return tier.cost - (tier.units - quantity) * tier.price, tier.price
end

function Batches.Plan(recipe, market, auctionCutPercent, pendingNames)
    local unitSalePrice = market.outputPrices[recipe.outputID]
    if not unitSalePrice or not Eligible(recipe) then return end
    local maximum = math.huge -- Eligible recipes have at least one required reagent.
    for _, reagent in ipairs(recipe.reagents) do
        if reagent.required <= 0 then return end
        local tiers = market.tiers[reagent.id]
        if reagent.bound or not tiers or not tiers[1] then return end
        local last = tiers[#tiers]
        maximum = math.min(maximum, math.floor((reagent.owned + last.units) / reagent.required))
    end
    local function Cost(crafts, terms)
        local purchases, bagValue = 0, 0
        for _, reagent in ipairs(recipe.reagents) do
            local tiers = market.tiers[reagent.id]
            local required = crafts * reagent.required
            local fromBags = math.min(required, reagent.owned)
            bagValue = bagValue + fromBags * tiers[1].price
            local quantity = required - fromBags
            if quantity > 0 then
                local cost, ceiling = PurchaseCost(tiers, quantity)
                purchases = purchases + cost
                if terms then
                    local name = reagent.name
                    if not name or name == "Item " .. reagent.id then
                        name = C_Item.GetItemInfo(reagent.id)
                        if not name then
                            pendingNames[reagent.id] = true
                            addon.Client.RequestMissingItem(reagent.id)
                        end
                    end
                    terms[#terms + 1] = {searchString = name or ("Item " .. reagent.id), isExact = true, quantity = quantity, maxPrice = ceiling}
                end
            end
        end
        return purchases + bagValue, purchases, bagValue
    end
    -- Each successive craft costs at least as much as the previous one. Earlier
    -- bargains must never subsidize another craft that loses money on its own.
    local gross = unitSalePrice * (recipe.outputMin or 1)
    local low, high = 0, maximum
    while low < high do
        local middle = math.ceil((low + high) / 2)
        local additionalCost = Cost(middle) - Cost(middle - 1)
        if additionalCost * 100 < gross * (100 - auctionCutPercent) then low = middle else high = middle - 1 end
    end
    if low == 0 then return end
    local terms = {}
    local materialCost, purchases, bagValue = Cost(low, terms)
    local sale = low * gross
    local auctionCut = math.floor(sale * auctionCutPercent / 100)
    local output = low * (recipe.outputMin or 1)
    local demand = market.demand[recipe.outputID]
    local demandState = "unknown"
    if demand and demand.comparisons >= 2 then
        demandState = demand.units < demand.competition + output and "lowMovement" or "covered"
    end
    return {crafts = low, output = output, purchases = purchases,
        sale = sale, auctionCut = auctionCut, materialCost = materialCost, bagValue = bagValue,
        unitSalePrice = unitSalePrice, browsePrice = market.browsePrices[recipe.outputID],
        margin = sale - auctionCut - materialCost, demandState = demandState, demand = demand, terms = terms}
end
