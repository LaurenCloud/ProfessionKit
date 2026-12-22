local _, addon = ...
local auctionEvents = CreateFrame("Frame")
local button, fullScanButton, scan, ownQuery, available
local panel
local buttonLabel = "Professions scan"
local fullScanLabel = "Auctionator full scan"
local batchSize = 80
local lastResult, browseBusyUntil, visit

local function MarketKey(auctionCutPercent)
    return UnitFactionGroup("player") .. "/" .. auctionCutPercent
end

-- One owner of the AH request queue, even when a separate tab requests a
-- subset of recipes. The requesting addon owns its analysis and persistence.
local companion
local Auction = {
    AuctionCutPercent = addon.Client.AuctionCutPercent, AuctionPrice = addon.Client.AuctionPrice,
    WithRefreshItems = addon.Client.WithRefreshItems, RequestMissingItem = addon.Client.RequestMissingItem,
    BagCount = addon.Client.BagCount, Recipes = addon.AuctionPanel.Recipes, PriceTiers = addon.AuctionListings.PriceTiers,
    CraftMargin = addon.Model.CraftMargin, Money = addon.Model.Money, Duration = addon.Model.Duration,
    Record = addon.Diagnostics.Record, MarketKey = MarketKey,
}
ProfessionKitAuction = Auction

function Auction.RegisterTab(callbacks)
    companion = callbacks
    if available then companion.Attach(LibStub("LibAHTab-1-0")) end
end

local function Progress(text)
    if not scan.recipes then panel.status:SetText(text) end
    scan.progress = text
    if companion then companion.Progress(text) end
end

local function SetBusy(scope, recipes, automatic)
    panel.busy = scope ~= nil
    button:SetEnabled(not scope or scope == "prices" or automatic == true)
    button:SetText(automatic and "Stop refresh" or scope == "prices" and "Stop scan" or buttonLabel)
    fullScanButton:SetEnabled(not scope)
    fullScanButton:SetText(scope == "auctionator" and "Scanning..." or fullScanLabel)
    if scope == "prices" then
        panel.resultsFrame:Hide()
    elseif panel:IsVisible() then
        addon.AuctionPanel.RenderMargins(panel)
    end
    if companion then companion.ScanState(scope, recipes, automatic, lastResult) end
end

local function CollectItems(recipes)
    local started = GetTime()
    local targets, categories, keys, baseKeys = {}, {}, {}, {}
    local faction = UnitFactionGroup("player")
    local function Include(itemID)
        if not itemID or itemID <= 0 or targets[itemID] then return end
        local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
        targets[itemID] = true
        if classID and subClassID and (classID == Enum.ItemClass.Weapon or classID == Enum.ItemClass.Armor or classID == Enum.ItemClass.Profession) then
            categories[classID .. "/" .. subClassID] = {classID = classID, subClassID = subClassID}
        else
            local key = C_AuctionHouse.MakeItemKey(itemID)
            if not recipes then keys[#keys + 1] = key end
            baseKeys[itemID] = key
        end
    end

    local checked = {}
    local function IncludeSchematic(recipeID)
        if checked[recipeID] then return end
        checked[recipeID] = true
        local ok, schematic = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
        if not ok or not schematic then return end
        Include(schematic.outputItemID)
        for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
            for _, reagent in ipairs(slot.reagents or {}) do Include(reagent.itemID) end
        end
    end

    if recipes then
        -- Ordinary commodities need only their listing query. Equipment still
        -- needs a category lookup to discover actual item keys.
        for _, recipe in ipairs(recipes) do
            Include(recipe.outputID)
            for _, reagent in ipairs(recipe.reagents) do Include(reagent.id) end
        end
    else
        for _, profession in ipairs(addon.Client.Professions()) do
            if C_TradeSkillUI.GetProfessionSpells then
                local ok, spells = pcall(C_TradeSkillUI.GetProfessionSpells, profession.id)
                if ok then
                    for _, recipeID in ipairs(spells or {}) do IncludeSchematic(recipeID) end
                end
            end
            for recipeID, entry in pairs(addon.recipeCatalog[profession.id] or {}) do
                if not entry.faction or entry.faction == faction then
                    Include(entry.creates)
                    if not entry.bound then Include(entry.teach) end
                    IncludeSchematic(recipeID)
                end
            end
            for _, recipe in ipairs(ProfessionKitRecipeBook[profession.id] or {}) do
                if not recipe.bound and not recipe.isEnchant then Include(recipe.outputID) end
                for _, reagent in ipairs(recipe.reagents or {}) do Include(reagent.id) end
                IncludeSchematic(recipe.id)
            end
        end
    end
    local filters, count = {}, 0
    for _, category in pairs(categories) do filters[#filters + 1] = category end
    for _ in pairs(targets) do count = count + 1 end
    return {targets = targets, count = count, filters = filters, keys = keys, cheapestGear = {}, nextKey = 1, auctionCutPercent = addon.Client.AuctionCutPercent(),
        baseKeys = baseKeys, verified = {}, listedKeys = {}, quantities = {}, recipes = recipes, outputBooks = {},
        expirySources = {seconds = 0, timeBand = 0, unknown = 0},
        found = 0, requests = 0, started = started, deadline = GetTime() + 30}
end

local function Finish(reason, completedMarket)
    if not scan then return end
    local finished = scan
    scan = nil
    auctionEvents:SetScript("OnUpdate", nil)
    local outputPrices = completedMarket and completedMarket.outputPrices or {}
    if completedMarket then
        addon.Client.SaveAuctionQuotes(finished.auctionCutPercent, outputPrices, finished.targets, completedMarket.completedAt)
        companion.Save(finished, completedMarket)
    end
    for _, recipes in pairs(ProfessionKitRecipeBook) do
        for _, recipe in ipairs(recipes) do
            if (finished.verified[recipe.outputID] or (completedMarket and finished.targets[recipe.outputID]))
                and not recipe.bound and not recipe.isEnchant and recipe.learned ~= false then
                recipe.auction, recipe.age = addon.Client.OutputPrice(recipe.outputID)
                addon.Model.PriceRecipe(recipe)
            end
            for _, reagent in ipairs(recipe.reagents or {}) do
                if finished.verified[reagent.id] and not reagent.bound then
                    reagent.auction, reagent.age = addon.Client.AuctionPrice(reagent.id)
                end
            end
        end
    end
    local elapsed = GetTime() - finished.started
    local withoutListing, unconfirmed
    if reason then
        lastResult = ("%s. Stopped after %.1fs."):format(reason, elapsed)
    elseif finished.recipes then
        for _ in pairs(outputPrices) do finished.found = finished.found + 1 end
        withoutListing = finished.count - finished.found
        lastResult = ("%d %s refreshed in %.1fs. %d of %d items have buyouts."):format(
            #finished.recipes, #finished.recipes == 1 and "market" or "markets", elapsed, finished.found, finished.count)
    else
        local listed = 0
        for _ in pairs(finished.listedKeys) do listed = listed + 1 end
        withoutListing, unconfirmed = finished.count - listed, listed - finished.found
        lastResult = ("%d items checked in %.1fs. %d prices confirmed, %d without a priced listing, %d unconfirmed."):format(
            finished.count, elapsed, finished.found, withoutListing, unconfirmed)
    end
    SetBusy()
    if finished.recipes then
        if reason and not finished.automatic then companion.Message(reason .. ". Previous prices kept.") end
    else
        panel.summary:SetText(lastResult)
        if reason then panel.status:SetText("Refresh stopped") end
    end
    addon.Diagnostics.Record("auction-refresh", {message = lastResult, scope = finished.scope, automatic = finished.automatic,
        phase = finished.phase, requested = finished.count, verified = finished.found,
        withoutListing = withoutListing, unconfirmed = unconfirmed, requests = finished.requests, seconds = elapsed})
    if not finished.automatic then DEFAULT_CHAT_FRAME:AddMessage("|cff6bcbbaProfessionKit:|r " .. lastResult) end
    addon.Refresh({["auction-refresh"] = true})
end

-- Small books finish immediately. Resume larger ones once per rendered frame,
-- independently of the slower timer that polls the auction house for readiness.
local sliceMilliseconds = 1.5
local function RunListingWork(active, work, complete)
    local worker = coroutine.create(work)
    local steps, deadline, lastFrame
    local function Checkpoint()
        steps = steps + 1
        if steps % 64 ~= 0 then return end
        if steps >= 8192 or (deadline and debugprofilestop() >= deadline) then coroutine.yield() end
    end
    local function Resume()
        if scan ~= active or lastFrame == GetTime() then return end
        lastFrame = GetTime()
        steps = 0
        deadline = debugprofilestop and debugprofilestop() + sliceMilliseconds
        local success, result = coroutine.resume(worker, Checkpoint)
        if scan ~= active then return end
        if not success then
            Finish("Could not process auction listings")
            error(result, 0)
        elseif coroutine.status(worker) == "dead" then
            auctionEvents:SetScript("OnUpdate", nil)
            complete(result)
        end
    end
    auctionEvents:SetScript("OnUpdate", Resume)
    Resume()
end

local function CompleteListings(active)
    active.phase = "calculating"
    Progress("Comparing listings")
    local completedAt = time()
    RunListingWork(active, function(checkpoint)
        local tiers, outputPrices = {}, {}
        for itemID, quantities in pairs(active.quantities) do
            checkpoint()
            tiers[itemID] = addon.AuctionListings.PriceTiers(quantities, checkpoint)
            if tiers[itemID][1] then outputPrices[itemID] = tiers[itemID][1].price end
        end
        local demand = companion.Analyze(active, outputPrices, completedAt, checkpoint)
        return {completedAt = completedAt, outputPrices = outputPrices, tiers = tiers, demand = demand}
    end, function(market)
        Finish(nil, market)
    end)
end

local function DatabaseUpdated()
    browseBusyUntil = nil
    if not scan or scan.phase ~= "processing" then return end
    if scan.pageComplete then
        if scan.categorySearch then
            -- An equipment item can have multiple levels and random suffixes across pages.
            -- Recheck its cheapest actual key in the final batches so Auctionator's base-ID price is current.
            for _, cheapest in pairs(not scan.recipes and scan.cheapestGear or {}) do
                scan.keys[#scan.keys + 1] = cheapest.key
            end
            scan.categorySearch = false
            scan.firstVariant = scan.nextKey
        else
            for itemID, price in pairs(scan.batchPrices) do
                local recorded = Auctionator.API.v1.GetAuctionPriceByItemID("ProfessionKit", itemID)
                if recorded == price and not scan.verified[itemID] then
                    scan.verified[itemID] = recorded
                    scan.found = scan.found + 1
                end
            end
        end
        scan.phase = "next"
    else
        scan.phase = "more"
    end
    scan.deadline = GetTime() + 30
    if not scan.recipes then panel.summary:SetText(("%d prices confirmed, %d items requested"):format(scan.found, scan.count)) end
end

local function ReceiveResults(addedResults)
    if not scan or scan.phase ~= "results" then return end
    for _, row in ipairs(addedResults or C_AuctionHouse.GetBrowseResults() or {}) do
        local key = row.itemKey
        local itemID = key and key.itemID
        if not scan.categorySearch and itemID and not scan.batchItems[itemID] then
            Finish("Another browse search took over")
            return
        end
        if scan.targets[itemID] and row.totalQuantity > 0 and row.minPrice > 0 then
            local keys = scan.listedKeys[itemID] or {}
            scan.listedKeys[itemID] = keys
            keys[("%d/%d/%d"):format(key.itemLevel or 0, key.itemSuffix or 0, key.battlePetSpeciesID or 0)] = key
            if scan.categorySearch then
                local cheapest = scan.cheapestGear[itemID]
                if not cheapest or row.minPrice < cheapest.price then
                    scan.cheapestGear[itemID] = {key = key, price = row.minPrice}
                end
            else
                scan.batchPrices[itemID] = math.min(scan.batchPrices[itemID] or row.minPrice, row.minPrice)
            end
        end
    end
    scan.pageComplete = C_AuctionHouse.HasFullBrowseResults()
    scan.phase = "processing"
    scan.deadline = GetTime() + 30
end

local function NextRequest()
    if scan.phase == "more" then
        scan.page = scan.page + 1
        Progress(("%s, page %d"):format(scan.stage, scan.page))
        return C_AuctionHouse.RequestMoreBrowseResults
    end
    scan.page = 1
    if scan.nextKey > #scan.keys and #scan.filters > 0 then
        local filters = scan.filters
        scan.filters = {}
        scan.categorySearch = true
        scan.stage = "Checking equipment listings"
        Progress(scan.stage .. ", page 1")
        return C_AuctionHouse.SendBrowseQuery, {searchString = "", sorts = {}, filters = {}, itemClassFilters = filters}
    end
    local first = scan.firstVariant or 1
    local batch = math.floor((scan.nextKey - first) / batchSize) + 1
    local total = math.ceil((#scan.keys - first + 1) / batchSize)
    local action = scan.firstVariant and "Verifying equipment prices" or "Checking profession items"
    scan.stage = ("%s, batch %d of %d"):format(action, batch, total)
    Progress(scan.stage)
    local keys = {}
    scan.batchItems, scan.batchPrices = {}, {}
    for index = scan.nextKey, math.min(scan.nextKey + batchSize - 1, #scan.keys) do
        local key = scan.keys[index]
        keys[#keys + 1] = key
        scan.batchItems[key.itemID] = true
    end
    scan.nextKey = scan.nextKey + #keys
    return C_AuctionHouse.SearchForItemKeys, keys, {}
end

local function ReceiveListings(result)
    if not scan or scan.phase ~= "listings" then return end
    local key = scan.listingKeys[scan.listingIndex]
    local commodity = type(result) == "number"
    if commodity then
        if result ~= key.itemID then return end
        if not C_AuctionHouse.HasFullCommoditySearchResults(result) then scan.phase = "moreCommodity"; return end
    else
        if not result or result.itemID ~= key.itemID or result.itemLevel ~= key.itemLevel
            or result.itemSuffix ~= key.itemSuffix or result.battlePetSpeciesID ~= key.battlePetSpeciesID then return end
        if not C_AuctionHouse.HasFullItemSearchResults(result) then scan.phase = "moreItem"; return end
    end
    local active = scan
    active.phase = "readingListings"
    RunListingWork(active, function(checkpoint)
        return addon.AuctionListings.ReadListings(active, key, commodity, checkpoint)
    end, function(unchanged)
        if not unchanged then Finish("Auction listings changed while reading"); return end
        active.listingIndex = active.listingIndex + 1
        active.phase = "nextListing"
        active.deadline = GetTime() + 30
    end)
end

local function Advance(active)
    if scan ~= active then return end
    if scan.phase == "readingListings" then
        C_Timer.After(0.1, function() Advance(active) end)
        return
    end
    if scan.phase == "next" and scan.nextKey > #scan.keys and #scan.filters == 0 then
        if not scan.recipes then Finish(); return end
        scan.listingKeys = addon.AuctionListings.Keys(scan)
        scan.listingIndex, scan.phase = 1, "nextListing"
    end
    if scan.phase == "nextListing" and scan.listingIndex > #scan.listingKeys then CompleteListings(active); return end
    if GetTime() >= scan.deadline then
        Finish("Timed out waiting for the AH or Auctionator")
        return
    end
    local query, first, second, third
    if C_AuctionHouse.IsThrottledMessageSystemReady() then
        if scan.phase == "next" or scan.phase == "more" then
            query, first, second = NextRequest()
            scan.phase = "results"
        elseif scan.phase == "nextListing" or scan.phase == "moreCommodity" or scan.phase == "moreItem" then
            local key = scan.listingKeys[scan.listingIndex]
            Progress(("Refreshing recipe listings, %d of %d"):format(scan.listingIndex, #scan.listingKeys))
            if scan.phase == "moreCommodity" then
                query, first = C_AuctionHouse.RequestMoreCommoditySearchResults, key.itemID
            elseif scan.phase == "moreItem" then
                query, first = C_AuctionHouse.RequestMoreItemSearchResults, key
            elseif GetTime() >= (scan.nextListingTime or 0) and C_AuctionHouse.GetItemKeyInfo(key) then
                query, first, second, third = C_AuctionHouse.SendSearchQuery, key, {}, true
                scan.listingStartedAt = time()
                scan.nextListingTime = GetTime() + 0.65
            end
            if query then scan.phase = "listings" end
        end
    end
    if query then
        scan.deadline = GetTime() + 30
        scan.requests = scan.requests + 1
        ownQuery = true
        local ok, message
        if third then ok, message = pcall(query, first, second, third)
        elseif second then ok, message = pcall(query, first, second)
        elseif first then ok, message = pcall(query, first)
        else ok, message = pcall(query) end
        ownQuery = false
        if not ok then Finish("AH request failed: " .. tostring(message)); return end
        -- RequestMore can report that the full book is already loaded without another event.
        if scan == active and scan.phase == "listings" and message == true
            and (query == C_AuctionHouse.RequestMoreCommoditySearchResults or query == C_AuctionHouse.RequestMoreItemSearchResults) then
            ReceiveListings(first)
        end
    end
    C_Timer.After(0.1, function() Advance(active) end)
end

local function StartScan(scope, recipes, automatic)
    if visit then visit.pending = false end
    if scan then
        if scan.scope == scope or (scan.automatic and scope == "prices") then Finish("Stopped") end
        return
    end
    if not available or not AuctionHouseFrame:IsShown() or panel.busy then return end
    local state = Auctionator.State or {}
    local warning
    if browseBusyUntil and GetTime() < browseBusyUntil then
        warning = "The previous browse request is still processing. Try again in a moment."
    elseif (state.IncrementalScanFrameRef and state.IncrementalScanFrameRef.doingFullScan)
        or (state.FullScanFrameRef and state.FullScanFrameRef.inProgress) then
        warning = "Wait for Auctionator's full scan to finish."
    end
    if warning then
        if automatic then return end
        if recipes then companion.Message(warning) else panel.summary:SetText(warning) end
        DEFAULT_CHAT_FRAME:AddMessage("|cff6bcbbaProfessionKit:|r " .. warning)
        return
    end
    if scope == "auctionator" then
        local native = AuctionatorConfigFrame and AuctionatorConfigFrame.ScanButton
        if native and native:IsEnabled() then
            native:Click()
        else
            DEFAULT_CHAT_FRAME:AddMessage("ProfessionKit: Auctionator's full scan is unavailable.")
        end
        return
    end
    scan = CollectItems(recipes)
    scan.marketKey = MarketKey(scan.auctionCutPercent)
    scan.scope, scan.automatic, scan.phase = scope, automatic, "next"
    SetBusy(scope, recipes, automatic)
    Progress("Waiting for the auction house")
    if not recipes then panel.summary:SetText(("0 prices confirmed, %d items requested"):format(scan.count)) end
    Advance(scan)
end

function Auction.RefreshListings(scope, recipes, automatic)
    if companion and not scan and #recipes > 0 then StartScan(scope, recipes, automatic) end
end

function Auction.StopListings()
    if scan and scan.recipes then Finish("Stopped") end
end

local function PlaceHeaderButton()
    button:ClearAllPoints()
    local closeButton = AuctionHouseFrame.CloseButton
    if closeButton then
        button:SetPoint("RIGHT", closeButton, "LEFT", -4, 0)
        button:SetFrameLevel(math.max(AuctionHouseFrame:GetFrameLevel() + 8, closeButton:GetFrameLevel() + 1))
    else
        button:SetPoint("TOPRIGHT", AuctionHouseFrame, "TOPRIGHT", -40, -1)
        button:SetFrameLevel(AuctionHouseFrame:GetFrameLevel() + 8)
    end
end

local function CreateButton()
    button = CreateFrame("Button", "ProfessionKitAuctionRefreshButton", AuctionHouseFrame, "UIPanelButtonTemplate")
    button:SetSize(149, 24)
    PlaceHeaderButton()
    local icon = addon.UI.CreateFieldKitIcon(button, 20, "OVERLAY")
    icon:SetPoint("LEFT", button, "LEFT", 5, 0)
    button:SetText(buttonLabel)
    local label = button:GetFontString()
    label:ClearAllPoints()
    label:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    label:SetWidth(button:GetWidth() - 5 - icon:GetWidth() - 4 - 6)
    button:SetScript("OnClick", function() StartScan("prices") end)
    button:SetEnabled(false)
    fullScanButton = CreateFrame("Button", "ProfessionKitFullScanButton", AuctionHouseFrame, "UIPanelButtonTemplate")
    fullScanButton:SetSize(145, 24)
    fullScanButton:SetPoint("RIGHT", button, "LEFT", -3, 0)
    fullScanButton:SetFrameLevel(button:GetFrameLevel())
    fullScanButton:SetText(fullScanLabel)
    fullScanButton:SetEnabled(false)
    fullScanButton:SetScript("OnClick", function() StartScan("auctionator") end)
    fullScanButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(fullScanLabel)
        GameTooltip:AddLine("Run Auctionator's full auction house price scan. This does not check market quantities or track sales.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    fullScanButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(scan and scan.automatic and "Refreshing watched recipes" or buttonLabel)
        if scan and scan.automatic then
            GameTooltip:AddLine("Stop the automatic refresh for this visit.", 1, 1, 1)
        else
            GameTooltip:AddLine(available and "Update recorded prices for your professions’ materials, products and recipes." or "Requires Auctionator.", 1, 1, 1, true)
        end
        if scan or lastResult then GameTooltip:AddLine(scan and scan.progress or lastResult, 1, 0.82, 0.2, true) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function ObserveFullScans()
    local bus = Auctionator.EventBus
    local full = Auctionator.FullScan and Auctionator.FullScan.Events
    local incremental = Auctionator.IncrementalScan and Auctionator.IncrementalScan.Events
    if not (bus and bus.Register and full and incremental) then return end
    local observer = {}
    function observer:ReceiveEvent(event, value)
        if event == full.ScanStart or event == incremental.ScanStart then
            if visit then visit.pending = false end
            if scan then Finish("Auctionator started a full scan") end
            SetBusy("auctionator")
        elseif event == full.ScanProgress or event == incremental.ScanProgress then
            if type(value) == "number" then fullScanButton:SetText(("Scanning %d%%"):format(math.floor(value * 100))) end
        elseif panel.busy and not scan then
            browseBusyUntil = nil
            SetBusy()
        end
    end
    bus:Register(observer, {full.ScanStart, full.ScanProgress, full.ScanComplete, full.ScanFailed,
        incremental.ScanStart, incremental.ScanProgress, incremental.ScanComplete, incremental.ScanFailed})
end

local function Attach()
    if not AuctionHouseFrame or available then return end
    if not button then CreateButton() end
    local tabs = LibStub and LibStub("LibAHTab-1-0", true)
    if not (tabs and AuctionHouseFrame.Tabs and #AuctionHouseFrame.Tabs > 0 and Auctionator and Auctionator.API and Auctionator.API.v1 and Auctionator.API.v1.RegisterForDBUpdate
        and C_AuctionHouse and C_AuctionHouse.SearchForItemKeys) then return end
    panel = addon.AuctionPanel.Create()
    tabs:CreateTab("ProfessionKit", panel, "ProfessionKit")
    panel.status:SetText("Profession prices")
    panel.summary:SetText("")
    panel:SetScript("OnShow", function()
        if not scan or scan.recipes then addon.AuctionPanel.RenderMargins(panel) end
    end)
    -- The tab library hides and re-shows even the selected panel on another click.
    tabs:GetButton("ProfessionKit"):SetScript("OnClick", function()
        if not panel:IsVisible() then tabs:SetSelected("ProfessionKit") end
    end)
    Auctionator.API.v1.RegisterForDBUpdate("ProfessionKit", DatabaseUpdated)
    for _, name in ipairs({"SendBrowseQuery", "SearchForItemKeys", "SearchForFavorites", "RequestMoreBrowseResults",
        "SendSearchQuery", "SendSellSearchQuery", "RefreshCommoditySearchResults", "RefreshItemSearchResults",
        "RequestMoreCommoditySearchResults", "RequestMoreItemSearchResults", "ReplicateItems"}) do
        if C_AuctionHouse[name] then
            local isBrowse = name == "SendBrowseQuery" or name == "SearchForItemKeys" or name == "SearchForFavorites" or name == "RequestMoreBrowseResults"
            hooksecurefunc(C_AuctionHouse, name, function()
                if isBrowse then browseBusyUntil = GetTime() + 30 end
                if not ownQuery then
                    if visit then visit.pending = false end
                    if scan then Finish("Another AH search started") end
                end
            end)
        end
    end
    available = true
    button:SetEnabled(true)
    fullScanButton:SetEnabled(true)
    ObserveFullScans()
    if companion then companion.Attach(tabs) end
end

-- Both opening events can fire for the same interaction. Tie the delayed
-- check to that visit so a fast close/reopen cannot revive an old request.
local function OpenAuctionHouse()
    Attach()
    if visit or not available then return end
    local current = {pending = true}
    visit = current
    if companion and not panel.busy then
        companion.Open(function() return visit == current and current.pending and AuctionHouseFrame:IsVisible() end)
    end
end

auctionEvents:SetScript("OnEvent", function(_, event, addedResults)
    if event == "ADDON_LOADED" then
        Attach()
    elseif event == "AUCTION_HOUSE_SHOW" or event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        if event == "AUCTION_HOUSE_SHOW" or addedResults == Enum.PlayerInteractionType.Auctioneer then OpenAuctionHouse() end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        visit, browseBusyUntil = nil, nil
        Finish("Auction house closed")
        if panel then
            panel.page = 1
            panel.status:SetText("Profession prices")
            panel.summary:SetText("")
            if panel.busy then SetBusy() end
        end
    elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" then
        browseBusyUntil = nil
        Finish("Auction house browse failed")
    elseif event == "BAG_UPDATE_DELAYED" or event == "SKILL_LINES_CHANGED" then
        if panel and panel:IsVisible() and not scan then addon.AuctionPanel.RenderMargins(panel) end
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "COMMODITY_SEARCH_RESULTS_ADDED"
        or event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
        ReceiveListings(addedResults)
    else
        ReceiveResults(event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" and addedResults or nil)
    end
end)
for _, event in ipairs({"ADDON_LOADED", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_BROWSE_FAILURE",
    "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_ADDED", "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED"}) do
    auctionEvents:RegisterEvent(event)
end
Attach()
