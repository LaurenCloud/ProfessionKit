local _, addon = ...
local auctionEvents = CreateFrame("Frame")
local button, scan, ownQuery, available
local tabs, panel
local buttonLabel = "Refresh profession prices"
local batchSize = 80
local lastResult, browseBusyUntil

local function CollectItems()
    local started = GetTime()
    local targets, categories, keys = {}, {}, {}
    local faction = UnitFactionGroup("player")
    local function Include(itemID)
        if not itemID or itemID <= 0 or targets[itemID] then return end
        local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
        targets[itemID] = true
        if classID and subClassID and (classID == Enum.ItemClass.Weapon or classID == Enum.ItemClass.Armor or classID == Enum.ItemClass.Profession) then
            categories[classID .. "/" .. subClassID] = {classID = classID, subClassID = subClassID}
        else
            keys[#keys + 1] = C_AuctionHouse.MakeItemKey(itemID)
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
    local filters, count = {}, 0
    for _, category in pairs(categories) do filters[#filters + 1] = category end
    for _ in pairs(targets) do count = count + 1 end
    return {targets = targets, count = count, filters = filters, keys = keys, cheapestGear = {}, nextKey = 1,
        verified = {}, found = 0, requests = 0, started = started, deadline = GetTime() + 30}
end

local function Finish(reason)
    if not scan then return end
    local finished = scan
    scan = nil
    for _, recipes in pairs(ProfessionKitRecipeBook) do
        for _, recipe in ipairs(recipes) do
            if finished.verified[recipe.outputID] and not recipe.bound and not recipe.isEnchant and recipe.learned ~= false then
                recipe.auction, recipe.age = addon.Client.AuctionPrice(recipe.outputID)
                addon.Model.PriceRecipe(recipe)
            end
            for _, reagent in ipairs(recipe.reagents or {}) do
                if finished.verified[reagent.id] and not reagent.bound then
                    reagent.auction, reagent.age = addon.Client.AuctionPrice(reagent.id)
                end
            end
        end
    end
    local prefix = reason and (reason .. ". ") or ""
    lastResult = ("%sRefreshed %d of %d profession item prices in %.1fs (%d AH requests)."):format(
        prefix, finished.found, finished.count, GetTime() - finished.started, finished.requests)
    addon.Diagnostics.Record("auction-refresh", {message = lastResult, phase = finished.phase, requested = finished.count,
        verified = finished.found, requests = finished.requests, seconds = GetTime() - finished.started})
    button:SetText(buttonLabel)
    panel.status:SetText(reason and "Refresh stopped" or "Refresh complete")
    panel.summary:SetText(lastResult)
    if panel:IsVisible() then addon.AuctionPanel.RenderMargins(panel) end
    DEFAULT_CHAT_FRAME:AddMessage("|cff6bcbbaProfessionKit:|r " .. lastResult)
    addon.Refresh({["auction-refresh"] = true})
end

local function DatabaseUpdated()
    browseBusyUntil = nil
    if not scan or scan.phase ~= "processing" then return end
    if scan.pageComplete then
        if scan.categorySearch then
            -- An equipment item can have multiple levels and random suffixes across pages.
            -- Recheck its cheapest actual key in the final batches so Auctionator's base-ID price is current.
            for _, cheapest in pairs(scan.cheapestGear) do
                scan.keys[#scan.keys + 1] = cheapest.key
            end
            scan.categorySearch = false
            scan.firstVariant = scan.nextKey
        else
            for itemID, price in pairs(scan.batchPrices) do
                local recorded = Auctionator.API.v1.GetAuctionPriceByItemID("ProfessionKit", itemID)
                if recorded == price and not scan.verified[itemID] then
                    scan.verified[itemID] = true
                    scan.found = scan.found + 1
                end
            end
        end
        scan.phase = "next"
    else
        scan.phase = "more"
    end
    scan.deadline = GetTime() + 30
    panel.summary:SetText(("%d prices confirmed, %d items requested"):format(scan.found, scan.count))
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
        panel.status:SetText(("%s, page %d"):format(scan.stage, scan.page))
        return C_AuctionHouse.RequestMoreBrowseResults
    end
    scan.page = 1
    if scan.nextKey > #scan.keys and #scan.filters > 0 then
        local filters = scan.filters
        scan.filters = {}
        scan.categorySearch = true
        scan.stage = "Checking equipment listings"
        panel.status:SetText(scan.stage .. ", page 1")
        return C_AuctionHouse.SendBrowseQuery, {searchString = "", sorts = {}, filters = {}, itemClassFilters = filters}
    end
    local first = scan.firstVariant or 1
    local batch = math.floor((scan.nextKey - first) / batchSize) + 1
    local total = math.ceil((#scan.keys - first + 1) / batchSize)
    local action = scan.firstVariant and "Verifying equipment prices" or "Checking profession items"
    scan.stage = ("%s, batch %d of %d"):format(action, batch, total)
    panel.status:SetText(scan.stage)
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

local function Advance(active)
    if scan ~= active then return end
    if scan.phase == "next" and scan.nextKey > #scan.keys and #scan.filters == 0 then
        Finish()
        return
    end
    if GetTime() >= scan.deadline then
        Finish("Timed out waiting for the AH or Auctionator")
        return
    end
    if (scan.phase == "next" or scan.phase == "more") and C_AuctionHouse.IsThrottledMessageSystemReady() then
        local query, first, second = NextRequest()
        scan.phase = "results"
        scan.deadline = GetTime() + 30
        scan.requests = scan.requests + 1
        ownQuery = true
        local ok, message
        if second then ok, message = pcall(query, first, second)
        elseif first then ok, message = pcall(query, first)
        else ok, message = pcall(query) end
        ownQuery = false
        if not ok then Finish("AH request failed: " .. tostring(message)); return end
    end
    C_Timer.After(0.1, function() Advance(active) end)
end

local function Click()
    if scan then Finish("Stopped"); return end
    if not available or not AuctionHouseFrame:IsShown() then return end
    if not panel:IsVisible() then tabs:SetSelected("ProfessionKit") end
    if browseBusyUntil and GetTime() < browseBusyUntil then
        panel.status:SetText("Previous search still processing")
        panel.summary:SetText("Try refreshing again in a moment.")
        DEFAULT_CHAT_FRAME:AddMessage("|cff6bcbbaProfessionKit:|r The previous browse request is still processing. Try again in a moment.")
        return
    end
    local state = Auctionator.State or {}
    if (state.IncrementalScanFrameRef and state.IncrementalScanFrameRef.doingFullScan)
        or (state.FullScanFrameRef and state.FullScanFrameRef.inProgress) then
        panel.status:SetText("Wait for Auctionator’s full scan to finish.")
        DEFAULT_CHAT_FRAME:AddMessage("|cff6bcbbaProfessionKit:|r Wait for Auctionator's full scan to finish.")
        return
    end
    scan = CollectItems()
    scan.phase = "next"
    button:SetText("Stop refresh")
    panel.status:SetText("Waiting for the auction house")
    panel.summary:SetText(("0 prices confirmed, %d items requested"):format(scan.count))
    Advance(scan)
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
    button:SetSize(208, 24)
    PlaceHeaderButton()
    local icon = addon.UI.CreateFieldKitIcon(button, 20, "OVERLAY")
    icon:SetPoint("LEFT", button, "LEFT", 5, 0)
    button:SetText(buttonLabel)
    local label = button:GetFontString()
    label:ClearAllPoints()
    label:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    label:SetWidth(button:GetWidth() - 5 - icon:GetWidth() - 4 - 6)
    button:SetScript("OnClick", Click)
    button:SetEnabled(false)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(buttonLabel)
        GameTooltip:AddLine(available and (lastResult or "Look up recipes, materials and products for your professions.") or "Requires Auctionator and auction house browse searches.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Attach()
    if not AuctionHouseFrame or available then return end
    if not button then CreateButton() end
    tabs = LibStub and LibStub("LibAHTab-1-0", true)
    if not (tabs and AuctionHouseFrame.Tabs and #AuctionHouseFrame.Tabs > 0 and Auctionator and Auctionator.API and Auctionator.API.v1 and Auctionator.API.v1.RegisterForDBUpdate
        and C_AuctionHouse and C_AuctionHouse.SearchForItemKeys) then return end
    panel = addon.AuctionPanel.Create()
    tabs:CreateTab("ProfessionKit", panel, "ProfessionKit")
    panel.status:SetText("Profession prices")
    panel.summary:SetText("Refresh to check current auction listings for your professions.")
    panel:SetScript("OnShow", function()
        button:ClearAllPoints()
        button:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -16)
        button:SetFrameLevel(math.max(AuctionHouseFrame:GetFrameLevel() + 8, panel:GetFrameLevel() + 1))
        addon.AuctionPanel.RenderMargins(panel)
    end)
    panel:SetScript("OnHide", function()
        Finish("Stopped")
        PlaceHeaderButton()
    end)
    -- The tab library hides and re-shows even the selected panel on another click.
    tabs:GetButton("ProfessionKit"):SetScript("OnClick", function()
        if not panel:IsVisible() then tabs:SetSelected("ProfessionKit") end
    end)
    Auctionator.API.v1.RegisterForDBUpdate("ProfessionKit", DatabaseUpdated)
    for _, name in ipairs({"SendBrowseQuery", "SearchForItemKeys", "SearchForFavorites", "RequestMoreBrowseResults",
        "SendSearchQuery", "SendSellSearchQuery", "ReplicateItems"}) do
        if C_AuctionHouse[name] then
            local isBrowse = name == "SendBrowseQuery" or name == "SearchForItemKeys" or name == "SearchForFavorites" or name == "RequestMoreBrowseResults"
            hooksecurefunc(C_AuctionHouse, name, function()
                if isBrowse then browseBusyUntil = GetTime() + 30 end
                if scan and not ownQuery then Finish("Another AH search started") end
            end)
        end
    end
    available = true
    button:SetEnabled(true)
end

auctionEvents:SetScript("OnEvent", function(_, event, addedResults)
    if event == "ADDON_LOADED" then
        Attach()
    elseif event == "AUCTION_HOUSE_SHOW" or event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        if event == "AUCTION_HOUSE_SHOW" or addedResults == Enum.PlayerInteractionType.Auctioneer then Attach() end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        browseBusyUntil = nil
        Finish("Auction house closed")
    elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" then
        browseBusyUntil = nil
        Finish("Auction house browse failed")
    elseif event == "BAG_UPDATE_DELAYED" or event == "SKILL_LINES_CHANGED" then
        if panel and panel:IsVisible() and not scan then addon.AuctionPanel.RenderMargins(panel) end
    else
        ReceiveResults(event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" and addedResults or nil)
    end
end)
for _, event in ipairs({"ADDON_LOADED", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_BROWSE_FAILURE",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED"}) do
    auctionEvents:RegisterEvent(event)
end
Attach()
