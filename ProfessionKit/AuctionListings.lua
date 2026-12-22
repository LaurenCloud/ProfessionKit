local _, addon = ...
local Listings = {}
addon.AuctionListings = Listings

-- Only the separate Markets tab requests individual books. Ordinary items
-- use a base key. Equipment needs the levels and suffixes found by browsing.
function Listings.Keys(scan)
    local keys = {}
    for itemID in pairs(scan.targets) do
        local variants = scan.listedKeys[itemID]
        if variants then
            for _, key in pairs(variants) do keys[#keys + 1] = key end
        elseif scan.baseKeys[itemID] then
            keys[#keys + 1] = scan.baseKeys[itemID]
        end
        scan.quantities[itemID] = {}
    end
    for _, recipe in ipairs(scan.recipes) do scan.outputBooks[recipe.outputID] = {} end
    table.sort(keys, function(left, right) return left.itemID < right.itemID end)
    return keys
end

-- Price levels hold total units, units by earliest expiry, owned units and stacks by auction ID.
local function AddListing(book, price, quantity, earliestExpiry, owned, auctionID)
    local level = book[price]
    if not level then level = {0, {}}; book[price] = level end
    level[1] = level[1] + quantity
    if owned then level[3] = (level[3] or 0) + quantity; return end
    if earliestExpiry then level[2][earliestExpiry] = (level[2][earliestExpiry] or 0) + quantity end
    if auctionID then
        level[4] = level[4] or {}
        level[4][auctionID] = quantity
    end
end

function Listings.ReadListings(scan, key, commodity, checkpoint)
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
                    AddListing(outputBook, price, quantity, earliestExpiry, owned, commodity and listing.auctionID)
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

function Listings.PriceTiers(quantities, checkpoint)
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
