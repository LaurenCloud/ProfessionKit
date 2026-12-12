local _, addon = ...
local Demand = {}
addon.AuctionDemand = Demand

local hour, day = 3600, 86400
local observationDays = 7

-- Price levels hold total units, units by earliest expiry, owned units and stacks by auction ID.
function Demand.AddListing(book, price, quantity, earliestExpiry, owned, auctionID)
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

-- Collapse saved price buckets once. The earliest histories only recorded
-- movement, which proves at least one comparison on a day with movement.
local function DailyTotals(bucket)
    if bucket.comparisons then return bucket end
    local units, comparisons = 0, 0
    for _, quantity in pairs(bucket.moved) do units = units + quantity end
    for _, count in pairs(bucket.comparisonPrices or {}) do comparisons = comparisons + count end
    if comparisons == 0 and units > 0 then comparisons = 1 end
    bucket.units, bucket.comparisons = units, comparisons
    bucket.partialFills, bucket.disappeared = 0, 0
    bucket.moved, bucket.comparisonPrices = nil, nil
    return bucket
end

local function RecordDecrease(previous, current, bucket, now, checkpoint)
    local unexpired, currentStock, partialFills = 0, 0, 0
    for _, level in pairs(current) do
        checkpoint()
        currentStock = currentStock + level[1] - (level[3] or 0)
    end
    for price, level in pairs(previous) do
        checkpoint()
        -- Older books have only a count, without a guaranteed expiry time.
        -- For those books only a shrinking stack can establish movement.
        if type(level[2]) == "table" then
            for earliestExpiry, quantity in pairs(level[2]) do
                checkpoint()
                if earliestExpiry > now then unexpired = unexpired + quantity end
            end
        end
        local remaining = current[price]
        local currentStacks = remaining and remaining[4]
        if currentStacks and level[4] then
            for id, previousQuantity in pairs(level[4]) do
                checkpoint()
                local quantity = currentStacks[id]
                local oldQuantity = math.abs(previousQuantity) -- Older saved books used signed stack sizes.
                if quantity and quantity < oldQuantity then partialFills = partialFills + oldQuantity - quantity end
            end
        end
    end
    if unexpired == 0 and partialFills == 0 then return end
    -- Assume every unit currently listed could be a relist. This prevents
    -- a price change during another auction's expiry from counting as sales.
    -- Partial fills survive restocking. Cancellations can still count.
    local disappeared = math.max(0, unexpired - currentStock - partialFills)
    bucket.partialFills = bucket.partialFills + partialFills
    bucket.disappeared = bucket.disappeared + disappeared
    bucket.units = bucket.units + partialFills + disappeared
    bucket.comparisons = bucket.comparisons + 1
end

-- Inactivity and scans without trackable stock leave earlier observations intact.
local function RetainObservationDays(days)
    local dates = {}
    for date, bucket in pairs(days) do
        if DailyTotals(bucket).comparisons > 0 then
            dates[#dates + 1] = date
        else
            days[date] = nil
        end
    end
    table.sort(dates)
    for index = 1, #dates - observationDays do days[dates[index]] = nil end
end

function Demand.Observe(history, book, now, checkpoint)
    local elapsed = history.lastTime and now - history.lastTime
    if elapsed and elapsed < 900 then return end
    if elapsed and elapsed <= 2 * hour then
        local today = math.floor(now / day)
        local bucket = history.days[today] and DailyTotals(history.days[today]) or {units = 0, comparisons = 0, partialFills = 0, disappeared = 0}
        history.days[today] = bucket
        RecordDecrease(history.lastBook, book, bucket, now, checkpoint)
        RetainObservationDays(history.days)
    end
    history.lastTime, history.lastBook = now, book
end

local function Estimate(history, competition)
    local estimate = {comparisons = 0, units = 0, partialFills = 0, disappeared = 0, competition = competition}
    for date, bucket in pairs(history.days) do
        local totals = DailyTotals(bucket)
        if totals.comparisons > 0 then
            estimate.comparisons = estimate.comparisons + totals.comparisons
            estimate.units = estimate.units + totals.units
            estimate.partialFills = estimate.partialFills + totals.partialFills
            estimate.disappeared = estimate.disappeared + totals.disappeared
            estimate.lastDate = math.max(estimate.lastDate or 0, date * day)
        end
    end
    return estimate
end

local function Competition(book, price, checkpoint)
    local units = 0
    for unitPrice, level in pairs(book) do
        if checkpoint then checkpoint() end
        units = units + (unitPrice <= price and level[1] or level[3] or 0)
    end
    return units
end

-- Older completed analyses filtered movement by the ask and omitted unknowns.
-- Rebuild their estimates from this character's history without a new AH scan.
function Demand.Restore(market, marketKey)
    local histories = ProfessionKitDemandHistory and ProfessionKitDemandHistory[marketKey]
    if not histories then return end
    for itemID, history in pairs(histories) do
        local price = market.outputPrices[itemID]
        local saved = market.demand[itemID]
        if price and (not saved or not saved.comparisons) then
            local competition
            if saved then
                competition = saved.competition
            elseif history.lastTime == market.completedAt then
                competition = Competition(history.lastBook, price)
            else
                -- A refresh inside 15 minutes kept the prior book. Use the
                -- completed analysis's buyable stock at the ask in that case.
                local firstTier = market.tiers[itemID][1]
                competition = firstTier and firstTier.price == price and firstTier.units or 0
            end
            market.demand[itemID] = Estimate(history, competition)
        end
    end
end

-- A scan can stop at any checkpoint. Copy only the small daily summaries;
-- the previous listing book is read-only and can be shared until publication.
local function PendingHistory(previous)
    local history = {days = {}}
    if previous then
        history.lastTime, history.lastBook = previous.lastTime, previous.lastBook
        for date, bucket in pairs(previous.days) do
            local copy = {}
            for key, value in pairs(bucket) do copy[key] = value end
            history.days[date] = copy
        end
    end
    return history
end

function Demand.Complete(scan, outputPrices, now, checkpoint)
    local marketKey = scan.marketKey
    local previous = ProfessionKitDemandHistory and ProfessionKitDemandHistory[marketKey] or {}
    local histories = {}
    for itemID, history in pairs(previous) do histories[itemID] = history end
    local estimates = {}
    local pricedOutputs, coveredOutputs = 0, 0
    for itemID, book in pairs(scan.outputBooks) do
        checkpoint()
        local history = PendingHistory(previous[itemID])
        histories[itemID] = history
        Demand.Observe(history, book, now, checkpoint)
        local price = outputPrices[itemID]
        if price then
            pricedOutputs = pricedOutputs + 1
            local estimate = Estimate(history, Competition(book, price, checkpoint))
            if estimate.comparisons >= 2 then coveredOutputs = coveredOutputs + 1 end
            estimates[itemID] = estimate
        end
    end
    ProfessionKitDemandHistory = ProfessionKitDemandHistory or {}
    ProfessionKitDemandHistory[marketKey] = histories
    addon.Diagnostics.Record("auction-demand", {market = marketKey, pricedOutputs = pricedOutputs, outputsWithComparableScans = coveredOutputs, expirySources = scan.expirySources})
    return estimates
end
