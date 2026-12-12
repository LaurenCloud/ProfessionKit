-- Drive the auction button with the character's full profession catalogs and a paginated market.
local harness, addon = Harness, ProfessionKitAddon
harness.Event("ADDON_LOADED", "ProfessionKit")
addon.Open(186)
harness.Advance(1)
addon.UI.frame:Hide()
UnitFactionGroup = function() return "Horde" end
Enum.ItemClass = {Weapon = 2, Armor = 4, Profession = 19}
C_Item.GetItemInfoInstant = function(id)
    return id, nil, nil, nil, nil, id == 2572 and 4 or 7, 1
end
harness.Item(2598, "Pattern: Red Linen Robe", 0)
harness.recipes[2657].schematic.reagentSlotSchematics[2] = {required = false, reagents = {{itemID = 987654}, {itemID = 987655}}}
harness.Recipe(999900, 186, "New mining recipe", 987650, 1, 75, 1, {{987651, 2}})
C_TradeSkillUI.GetProfessionSpells = function(professionID) return professionID == 186 and {999900} or {} end
local quotes = {[2770] = 77, [2840] = 245, [2598] = 7750, [987655] = 23}
local ready, full, results, searches, pages = false, true, {}, 0, 0
local sent, lastKeys, callback = {}, {}, nil
AuctionHouseFrame = CreateFrame("Frame", "AuctionHouseFrame", UIParent)
AuctionHouseFrame:SetSize(800, 500)
AuctionHouseFrame:SetPoint("CENTER")
AuctionHouseFrame.Tabs = {CreateFrame("Button", nil, AuctionHouseFrame)}
function AuctionHouseFrame:SetDisplayMode(mode) self.displayMode = mode end
function AuctionHouseFrame:SetTitle(title) self.title = title end
local widgetMethods = getmetatable(AuctionHouseFrame).__index
function widgetMethods:IsObjectType(kind) return self.kind == kind end
function widgetMethods:GetFrameLevel() return self.frameLevel or 1 end
AuctionHouseFrame.GetFrameLevel = function() return 10 end
AuctionHouseFrame.CloseButton = CreateFrame("Button", nil, AuctionHouseFrame)
AuctionHouseFrame.CloseButton.GetFrameLevel = function() return 35 end
AuctionHouseFrame:Hide()
harness.Event("ADDON_LOADED", "Blizzard_AuctionHouseUI")
local button = ProfessionKitAuctionRefreshButton
harness.Check("Loading the native auction frame attaches the refresh button beside Close before the first visit",
    button and button.parent == AuctionHouseFrame and select(2, button:GetPoint()) == AuctionHouseFrame.CloseButton
        and button.frameLevel > AuctionHouseFrame.CloseButton:GetFrameLevel() and not button:IsVisible() and not button.enabled)
C_AuctionHouse = {
    IsThrottledMessageSystemReady = function() return ready end,
    GetBrowseResults = function() return results end,
    HasFullBrowseResults = function() return full end,
    MakeItemKey = function(id, level, suffix)
        return {itemID = id, itemLevel = level or 0, itemSuffix = suffix or 0, battlePetSpeciesID = 0}
    end,
}
Auctionator.API.v1.RegisterForDBUpdate = function(_, observer) callback = observer end

local function Result(id, price, level, suffix)
    return {itemKey = C_AuctionHouse.MakeItemKey(id, level, suffix), minPrice = price, totalQuantity = 3}
end
local receivePage
if AuctionatorDirectory then
    -- Run the installed Auctionator browse observer and minimum-price reducer against an isolated DB.
    local function Load(path) assert(loadfile(AuctionatorDirectory .. "/" .. path))() end
    strmatch = string.match
    time, debugprofilestop = os.time, function() return GetTime() * 1000 end
    GetKeysArray = function(values) local keys = {}; for key in pairs(values) do keys[#keys + 1] = key end; return keys end
    C_Timer.NewTicker = function(_, update)
        local ticker = {Cancel = function(self) self.cancelled = true end}
        local function Tick() if not ticker.cancelled then update(); C_Timer.After(0.01, Tick) end end
        C_Timer.After(0.01, Tick)
        return ticker
    end
    Load("Libs/LibStub/LibStub.lua")
    function PanelTemplates_TabResize(tab) tab:SetSize(90, 24) end
    function PanelTemplates_SelectTab(tab) tab.selected = true end
    function PanelTemplates_DeselectTab(tab) tab.selected = false end
    Load("Libs_ModernAH/LibAHTab/LibAHTab.lua")
    Load("Libs/LibCBOR/LibCBOR.lua")
    Auctionator.Constants = {SCAN_DAY_0 = 0, SummaryBatchSize = 500}
    Auctionator.Config = {Options = {}, Get = function() return 21 end}
    Auctionator.Debug = {Message = function() end}
    Auctionator.IncrementalScan = {Events = {PricesProcessed = "pricesProcessed"}}
    Auctionator.EventBus = {Fire = function(_, _, event) if event == "pricesProcessed" then callback() end end}
    Auctionator.API.InternalVerifyID = function() end
    Auctionator.Utilities = {DBKeyFromItemKey = function(key, done) done({tostring(key.itemID)}) end}
    Load("Source/Database/Mixin.lua")
    Load("Source/API/v1/GetAuctionPrice.lua")
    Load("Source_ModernAH/IncrementalScan/Mixins/Frame.lua")
    Auctionator.Database = setmetatable({}, {__index = Auctionator.DatabaseMixin})
    Auctionator.Database:Init({})
    Auctionator.Database:SetPrice("3576", 130)
    local observer = setmetatable({info = {}, rawScan = {}}, {__index = AuctionatorIncrementalScanFrameMixin})
    receivePage = function(event, rows) observer:OnEvent(event, rows) end
else
    local library = {}
    LibStub = function() return library end
    function library:CreateTab(id, frame)
        self.panel, self.tab = frame, CreateFrame("Button", nil, AuctionHouseFrame)
        frame:Hide()
        hooksecurefunc(AuctionHouseFrame, "SetDisplayMode", function(_, mode) if #mode > 0 then frame:Hide() end end)
    end
    function library:GetButton() return self.tab end
    function library:SetSelected() AuctionHouseFrame:SetTitle("ProfessionKit"); self.panel:Show() end
    receivePage = function(_, rows)
        C_Timer.After(0.02, function()
            for _, row in ipairs(rows) do harness.prices[row.itemKey.itemID] = row.minPrice end
            callback()
        end)
    end
end

-- The AH returns a listing, but the recorded price does not match this scan.
quotes[987650] = 600
local recordedPrice = Auctionator.API.v1.GetAuctionPriceByItemID
Auctionator.API.v1.GetAuctionPriceByItemID = function(caller, itemID)
    if itemID == 987650 then return 500 end
    return recordedPrice(caller, itemID)
end
local responseSeconds, equipmentPages, currentPage = 0.02, 2, 0
local seenStages = {}
local function Deliver(event, rows, complete)
    seenStages[ProfessionKitAuctionPanel.status:GetText()] = true
    searches = searches + 1
    ready = false
    C_Timer.After(responseSeconds, function()
        full = complete
        if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then results = {} end
        for _, row in ipairs(rows) do results[#results + 1] = row end
        harness.Event(event, rows)
        receivePage(event, rows)
        ready = true
    end)
end

C_AuctionHouse.SearchForItemKeys = function(keys)
    assert(#keys <= 80)
    lastKeys = keys
    local rows = {}
    for _, key in ipairs(keys) do
        sent[key.itemID] = (sent[key.itemID] or 0) + 1
        if quotes[key.itemID] then rows[#rows + 1] = Result(key.itemID, quotes[key.itemID]) end
        if key.itemID == 2572 and key.itemLevel == 14 and key.itemSuffix == 7 then rows[#rows + 1] = Result(2572, 440, 14, 7) end
    end
    Deliver("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", rows, true)
end
C_AuctionHouse.SendBrowseQuery = function(query)
    assert(#query.itemClassFilters == 1 and query.itemClassFilters[1].classID == 4)
    currentPage = 1
    Deliver("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", {Result(2572, 950, 14, 2), Result(987600, 10, 12, 2)}, false)
end
C_AuctionHouse.RequestMoreBrowseResults = function()
    pages = pages + 1
    currentPage = currentPage + 1
    local final = currentPage == equipmentPages
    local row = final and Result(2572, 440, 14, 7) or Result(987600, 10, 12, currentPage)
    Deliver("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", {row}, final)
end
-- Detailed searches return cumulative pages. Only two ore are cheap; the
-- other 98 and the account's own bargain must not extend the purchase plan.
local listings = {
    [2840] = {{unitPrice = 245, quantity = 12}},
    [3859] = {{unitPrice = 1000, quantity = 7}},
    [2770] = {{unitPrice = 77, quantity = 2}, {unitPrice = 300, quantity = 98}, {unitPrice = 1, quantity = 50, containsAccountItem = true}},
}
local itemListings = {}
local completeListings = false
local listingRequests = 0
local function DeliverListings(event, argument, complete)
    listingRequests = listingRequests + 1
    searches = searches + 1
    ready = false
    C_Timer.After(responseSeconds, function()
        completeListings = complete
        ready = true
        harness.Event(event, argument)
    end)
end
C_AuctionHouse.GetItemKeyInfo = function() return {} end
C_AuctionHouse.SendSearchQuery = function(key, sorts, separateOwnerItems)
    assert(separateOwnerItems)
    if itemListings[key.itemID] then DeliverListings("ITEM_SEARCH_RESULTS_UPDATED", key, false)
    else DeliverListings("COMMODITY_SEARCH_RESULTS_UPDATED", key.itemID, false) end
end
C_AuctionHouse.HasFullCommoditySearchResults = function() return completeListings end
C_AuctionHouse.RequestMoreCommoditySearchResults = function(id)
    DeliverListings("COMMODITY_SEARCH_RESULTS_ADDED", id, true)
end
C_AuctionHouse.GetNumCommoditySearchResults = function(id) return #(listings[id] or {}) end
C_AuctionHouse.GetCommoditySearchResultInfo = function(id, index) return listings[id][index] end
C_AuctionHouse.HasFullItemSearchResults = function() return completeListings end
C_AuctionHouse.RequestMoreItemSearchResults = function(key)
    DeliverListings("ITEM_SEARCH_RESULTS_ADDED", key, true)
end
C_AuctionHouse.GetNumItemSearchResults = function(key) return #itemListings[key.itemID] end
C_AuctionHouse.GetItemSearchResultInfo = function(key, index) return itemListings[key.itemID][index] end
C_AuctionHouse.SearchForFavorites = function() end
Enum.PlayerInteractionType = {Auctioneer = 21}
local function ObserveMovement(itemID, price, units)
    ProfessionKitDemandHistory = ProfessionKitDemandHistory or {}
    local histories = ProfessionKitDemandHistory["Horde/5"] or {}
    ProfessionKitDemandHistory["Horde/5"] = histories
    local history = {days = {}}
    histories[itemID] = history
    for interval = 3, 0, -1 do
        local book = {}
        addon.AuctionDemand.AddListing(book, price, 10 + math.floor(interval * units / 3), time() + 7200)
        addon.AuctionDemand.Observe(history, book, time() - interval * 1800, function() end)
    end
end
ObserveMovement(2840, 245, 2000)
ObserveMovement(3859, 1000, 100)
ObserveMovement(3575, 398, 100)
AuctionHouseFrame:Show()
harness.Event("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.Auctioneer)
harness.Check("Opening the auctioneer shows and enables the existing button even without an AH show event",
    button == ProfessionKitAuctionRefreshButton and button:IsVisible() and button.enabled and searches == 0)
local label = button:GetFontString()
local _, logo, logoEdge, gap = label:GetPoint()
harness.Check("The idle AH button shows the masked minimap logo to the left of the full label",
    logo.texture == "Interface\\AddOns\\ProfessionKit\\MinimapIcon.tga" and logo.mask and logo:IsVisible()
    and logoEdge == "RIGHT" and gap > 0 and label:GetUnboundedStringWidth() <= label:GetWidth())
button:Click()
harness.Advance(0.3)
local panel = ProfessionKitAuctionPanel
local tab = LibStub("LibAHTab-1-0"):GetButton("ProfessionKit")
harness.Check("The header refresh leaves the current tab open and keeps its stop button beside Close",
    not panel:IsVisible() and AuctionHouseFrame.title ~= "ProfessionKit" and select(2, button:GetPoint()) == AuctionHouseFrame.CloseButton
        and panel.status:GetText() == "Waiting for the auction house")
harness.Check("The logo stays visible and the stop-refresh progress label fits during a scan",
    logo:IsVisible() and button:GetText():find("Stop refresh", 1, true) and label:GetUnboundedStringWidth() <= label:GetWidth())
tab:Click()
harness.Check("Opening ProfessionKit during a price refresh hides the results and disables analysis",
    panel.status:IsVisible() and button:IsVisible() and not panel.perCraftButton:IsVisible() and not panel.batchButton:IsVisible() and not panel.rows[1].search:IsVisible()
        and not panel.range:IsVisible() and not panel.empty:IsVisible() and panel.analysisButton:IsVisible() and not panel.analysisButton:IsEnabled())
AuctionHouseFrame:SetDisplayMode({"Buy"})
harness.Check("Opening the AH and starting a throttled refresh send no queries", searches == 0)
ready = true
harness.Advance(6)
local message = harness.messages[#harness.messages]
local priceRefreshRequests = searches
harness.Check("The header finishes in Buy using browse requests alone and creates no deep market or saved detailed quotes",
    not panel:IsVisible() and listingRequests == 0 and not panel.market and not ProfessionKitAuctionQuotes)
tab:Click()
harness.Check("The first visit opens in Per craft with refreshed prices and an explicit analysis action",
    panel.perCraftButton:GetChecked() and not panel.batchButton:GetChecked() and panel.profitHeader:GetText() == "Margin per craft"
        and panel.summary:GetText():find("5 prices confirmed", 1, true) and panel.analysisButton:IsEnabled() and searches == priceRefreshRequests)
harness.Check("One click batches scoped catalog products, teaching items and alternative reagents",
    sent[2598] == 1 and sent[2770] == 1 and sent[2840] == 1 and sent[987655] == 1 and sent[987650] == 1 and sent[987651] == 1
        and not sent[5997] and not sent[987600] and searches > 3)
harness.Check("Equipment discovery follows pages and requotes the cheapest matching suffix",
    pages == 1 and #lastKeys == 1 and lastKeys[1].itemID == 2572 and lastKeys[1].itemSuffix == 7 and addon.Client.AuctionPrice(2572) == 440)
harness.Check("The tab identifies the equipment pages and the final verification batch",
    seenStages["Checking equipment listings, page 1"] and seenStages["Checking equipment listings, page 2"]
        and seenStages["Verifying equipment prices, batch 1 of 1"])
harness.Check("Completion counts verified prices and preserves an unlisted item's historical quote",
    message:find("5 prices confirmed", 1, true) and addon.Client.AuctionPrice(3576) == 130 and button:GetText() == "Refresh profession prices", message)
local entries = ProfessionKitDB.craftDiagnostics.entries
local coverage = entries[#entries].details
harness.Check("Completed scan separates items without a priced listing from an observed price that did not verify",
    coverage.unconfirmed == 1 and coverage.withoutListing == coverage.requested - 6
    and panel.summary:GetText():find(coverage.withoutListing .. " without a priced listing, 1 unconfirmed", 1, true))
local smelt
for _, recipe in ipairs(ProfessionKitRecipeBook[186]) do if recipe.id == 2657 then smelt = recipe end end
harness.Check("Saved profession materials, product and batch value reflect the scan",
    smelt.auction == 245 and smelt.reagents[1].auction == 77 and smelt.batchPrice == smelt.available * 245)
local details = addon.RecipeSources.Describe({id = 2389, professionID = 197}, "Tailoring")
local patternPrice
for _, row in ipairs(details) do
    if row.label == "Recipe on AH" then patternPrice = row.value end
end
harness.Check("An unlearned pattern displays its refreshed auction price", patternPrice == addon.Model.Money(7750))
harness.result = {}
harness.result.auctionRefresh = {completion = message, requests = searches, verified = 5, variantPages = pages,
    installedAuctionatorObserver = AuctionatorDirectory ~= nil}
button:Click()
C_AuctionHouse.SearchForFavorites()
local interrupted = searches
harness.Advance(1)
harness.Check("Another AH search releases the browse queue and prevents further queries", searches == interrupted and button:GetText() == "Refresh profession prices")
button:Click()
harness.Event("AUCTION_HOUSE_CLOSED")
harness.Advance(1)
harness.Check("Closing the AH cancels callbacks from the previous visit", searches == interrupted + 1 and button:GetText() == "Refresh profession prices")
harness.Event("AUCTION_HOUSE_SHOW")
harness.Advance(0)
button:Click()
button:Click()
local stopped = searches
button:Click()
harness.Advance(0.4)
harness.Check("Stopping mid-request permits its reply to drain before a retry", searches == stopped and button:GetText() == "Refresh profession prices")
ready = false
button:Click()
harness.ResumeAfter(32)
harness.Check("A stalled AH releases the button and reports a timeout", searches == stopped and harness.messages[#harness.messages]:find("Timed out", 1, true))
ready = true
button:Click()
harness.Advance(6)
harness.Check("A fresh click after a timeout completes the entire refresh", searches > stopped and harness.messages[#harness.messages]:find("5 prices confirmed", 1, true))

local timings = {}
for _, scenario in ipairs({{0.25, 2}, {0.5, 2}, {0.75, 2}, {0.5, 8}}) do
    responseSeconds, equipmentPages = unpack(scenario)
    button:Click()
    harness.Advance(25)
    local entries = ProfessionKitDB.craftDiagnostics.entries
    local completion = entries[#entries]
    harness.Check(("Timed refresh verifies the same quotes with %.2fs replies and %d equipment pages"):format(responseSeconds, equipmentPages),
        completion.kind == "auction-refresh" and completion.details.verified == 5 and completion.details.requests == priceRefreshRequests + equipmentPages - 2 and listingRequests == 0
            and completion.details.seconds >= responseSeconds * completion.details.requests and button:GetText() == "Refresh profession prices")
    timings[#timings + 1] = {simulatedResponseSeconds = responseSeconds, equipmentPages = equipmentPages,
        requests = completion.details.requests, simulatedElapsedSeconds = math.floor(completion.details.seconds * 10 + 0.5) / 10}
end
harness.result.auctionRefresh.timingScenarios = timings

AuctionHouseFrame:SetDisplayMode({"Buy"})
local before = searches
tab:Click()
harness.Advance(0.3)
harness.Check("Browsing the margin tab sends no queries", panel:IsVisible() and before == searches)
panel.analysisButton:Click()
tab:Click()
harness.Check("Clicking the selected tab keeps the active analysis and disables the separate header action",
    panel.analysisButton:GetText() == "Stop analysis" and not button:IsEnabled())
AuctionHouseFrame:SetDisplayMode({"Buy"})
local departed = searches
harness.Advance(2)
harness.Check("Returning to Buy stops analysis and enables the header refresh",
    not panel:IsVisible() and select(2, button:GetPoint()) == AuctionHouseFrame.CloseButton and button:IsEnabled() and searches == departed)
tab:Click()
panel.perCraftButton:Click()
harness.professions[2].rank = 1
harness.professions[1].rank = 24
harness.Event("SKILL_LINES_CHANGED")
local function VisibleRecipe(name)
    for _, row in ipairs(panel.rows) do if row:IsVisible() and row.name:GetText() == name then return row end end
end
harness.Check("Mining at 24 excludes Smelt Copper even with a recorded margin", not VisibleRecipe("Smelt Copper"))
harness.professions[1].rank = 25
harness.Event("SKILL_LINES_CHANGED")
-- The previous interrupted refresh discarded its partial batch. Refresh now at this rank.
local beforeModeChange = searches
panel.batchButton:Click()
harness.Check("Selecting Batch pricer before a completed refresh shows the analysis action without querying the AH",
    panel.batchButton:GetChecked() and not panel.perCraftButton:GetChecked() and panel.empty:IsVisible()
        and panel.empty:GetText() == "No saved analysis for this auction house." and panel.analysisButton:GetText() == "Refresh analysis" and not panel.tableFrame:IsVisible() and searches == beforeModeChange)
panel.analysisButton:Click()
harness.Advance(25)
local copper = VisibleRecipe("Smelt Copper")
harness.Check("Refreshing Batch pricer keeps its selection, batch count and shopping summary",
    panel.batchButton:GetChecked() and panel.status:GetText():find("with reagents to buy", 1, true) and panel.craftsHeader:IsVisible()
        and panel.profitHeader:GetText() == "Est. batch profit" and copper and copper.crafts:IsVisible())
local copperCrafts = harness.inventory[2770] + 2
local gross = copperCrafts * 245
harness.Check("Mining at exactly 25 uses bag ore once and adds only two profitable listed units",
    copper and copper.crafts:GetText() == tostring(copperCrafts) and copper.margin:GetText() == addon.Model.Money(gross - math.floor(gross * 0.05) - copperCrafts * 77))
harness.inventory[2770] = 0
harness.Event("BAG_UPDATE_DELAYED")
copper = VisibleRecipe("Smelt Copper")
harness.Check("Two cheap ore yield two profitable crafts even with 98 expensive units and account-owned stock listed",
    copper and copper.crafts:GetText() == "2" and copper.margin:GetText() == addon.Model.Money(490 - 24 - 154) and copper.materialCost:GetText() == addon.Model.Money(154))
harness.auctioneerGUID = "Creature-0-1-0-0-8661-0000000001"
harness.Event("BAG_UPDATE_DELAYED")
copper = VisibleRecipe("Smelt Copper")
harness.Check("Gadgetzan deducts the 15% cut from the sale and charges full price for missing ore",
    copper and copper.margin:GetText() == addon.Model.Money(490 - 73 - 154) and panel.marginDescription:GetText():find("15%", 1, true))
harness.auctioneerGUID = nil
local function AddUnlearned(id, name, requiredSkill, outputMin)
    local recipe = {id = id, name = name, learned = false, requiredSkill = requiredSkill, outputID = 2840,
        outputMin = outputMin, available = 0, knownReagents = true, reagents = {{id = 2770, required = 1}}}
    table.insert(ProfessionKitRecipeBook[186], recipe)
end
AddUnlearned(999120, "At current skill", 25, 100)
AddUnlearned(999121, "Above current skill", 26, 200)
AddUnlearned(999122, "Unknown required skill", nil, 300)
ProfessionKitDB.pinnedRecipes[999121] = true
harness.Event("BAG_UPDATE_DELAYED")
harness.Check("An eligible unlearned recipe can lead the ranking and higher or unknown requirements stay out",
    panel.rows[1].name:GetText() == "At current skill" and panel.rows[1].profession:GetText():find("Unlearned", 1, true)
        and not VisibleRecipe("Above current skill") and not VisibleRecipe("Unknown required skill"))

-- A fresh market for a two-reagent shopping trip.
responseSeconds, equipmentPages = 0.1, 2
harness.Item(3859, "Steel Bar", 10, 0)
harness.Item(3575, "Iron Bar", 5, 1)
harness.Item(3857, "Coal", 1, 0)
harness.Recipe(3569, 186, "Smelt Steel", 3859, 2, 240, 1, {{3575, 1}, {3857, 1}})
harness.professions[1].rank = 200
table.insert(ProfessionKitRecipeBook[186], addon.Client.Recipe(3569, {professionID = 186, skillLevel = 200, maxSkillLevel = 225}))
-- The previous browse price for steel is higher than the detailed buyout.
quotes[3859], quotes[3575], quotes[3857] = 2000, 200, 100
listings[3575] = {{unitPrice = 780, quantity = 80}, {unitPrice = 320, quantity = 3}, {unitPrice = 200, quantity = 1}}
listings[3857] = {{unitPrice = 100, quantity = 4}, {unitPrice = 170, quantity = 9}}
-- An equipment ingredient can return multiple buyouts at the same price, a bid-only auction and owned stock.
harness.Item(999124, "Practice Buckle", 1, 0)
harness.Recipe(999125, 186, "Rework Buckle", 3859, 2, 240, 2, {{999124, 2}})
table.insert(ProfessionKitRecipeBook[186], addon.Client.Recipe(999125, {professionID = 186, skillLevel = 200, maxSkillLevel = 225}))
quotes[999124] = 100
itemListings[999124] = {{buyoutAmount = 100, quantity = 5}, {bidAmount = 1, quantity = 7}, {buyoutAmount = 1, quantity = 50, containsOwnerItem = true}}

local shoppingTerms, temporaryList
AuctionatorTabs_Shopping = CreateFrame("Button", nil, AuctionHouseFrame)
AuctionatorTabs_Shopping:SetScript("OnClick", function() AuctionHouseFrame:SetDisplayMode({"Shopping"}) end)
if AuctionatorDirectory then
    local function Load(path) assert(loadfile(AuctionatorDirectory .. "/" .. path))() end
    strjoin = function(separator, ...) return table.concat({...}, separator) end
    strsplit = function(separator, value)
        local parts = {}
        for part in (value .. separator):gmatch("(.-)" .. separator) do parts[#parts + 1] = part end
        return unpack(parts)
    end
    CreateAndInitFromMixin = function(mixin, ...)
        local object = setmetatable({}, {__index = mixin})
        object:Init(...)
        return object
    end
    AUCTIONATOR_L_TEMPORARY_LOWER_CASE = "temporary"
    Auctionator.Search = {}
    Auctionator.Constants.AdvancedSearchDivider = ";"
    Auctionator.Shopping = {Events = {ListItemChange = "change", ListMetaChange = "meta"}, Tab = {Events = {ListSearchRequested = "find"}}}
    Load("Source/Search/Advanced.lua")
    Load("Source/API/v1/MultiSearch.lua")
    Load("Source/Shopping/Mixins/List.lua")
    Load("Source/Shopping/Mixins/ListManager.lua")
    function Auctionator.EventBus:RegisterSource() return self end
    function Auctionator.EventBus:UnregisterSource() return self end
    local fire = Auctionator.EventBus.Fire
    function Auctionator.EventBus:Fire(source, event, list)
        fire(self, source, event, list)
        if event == "find" then
            temporaryList = list:IsTemporary()
            shoppingTerms = {}
            for index = 1, list:GetItemCount() do
                shoppingTerms[index] = Auctionator.Search.SplitAdvancedSearch(list:GetItemByIndex(index))
            end
        end
        return self
    end
    local lists = {}
    Auctionator.Shopping.ListManager = CreateAndInitFromMixin(AuctionatorShoppingListManagerMixin, function() return lists end, function(value) lists = value end)
else
    Auctionator.API.v1.MultiSearchAdvanced = function(_, terms)
        AuctionatorTabs_Shopping:Click()
        shoppingTerms, temporaryList = terms, true
    end
end

panel.analysisButton:Click()
harness.Advance(15)
local steel = VisibleRecipe("Smelt Steel")
local buckle = VisibleRecipe("Rework Buckle")
harness.Check("Buyout listings supply two crafts of two outputs each, excluding bid-only and owned auctions",
    buckle and buckle.result.crafts == 2 and buckle.result.output == 4 and buckle.result.margin == 3400)
harness.Check("Steel stops before the break-even sixth craft, charging each iron and coal tier once",
    steel and steel.crafts:GetText() == "5" and steel.result.purchases == 1730 and steel.materialCost:GetText() == addon.Model.Money(1930) and steel.margin:GetText() == addon.Model.Money(2820))
harness.Check("Steel profit uses the detailed 10s buyout after its browse quote of 20s",
    steel.result.unitSalePrice == 1000 and steel.result.sale == 5000 and steel.result.auctionCut == 250)
local steelPlan = steel.result
steel.search:Click()
local planEntry = ProfessionKitDB.craftDiagnostics.entries[#ProfessionKitDB.craftDiagnostics.entries]
harness.Check("Opening a batch shopping search records both output quotes and the actual shopping plan for later inspection",
    planEntry.kind == "auction-shopping-plan" and planEntry.details.recipeID == 3569 and planEntry.details.browsePrice == 2000
        and planEntry.details.unitSalePrice == 1000 and addon.Client.OutputPrice(3859) == 1000 and planEntry.details.purchases == 1730
        and planEntry.details.margin == 2820 and #planEntry.details.shortages == 2)
harness.Check("Find reagents opens Shopping with exact quantities and price ceilings in one temporary list",
    not panel:IsVisible() and temporaryList and #shoppingTerms == 2 and shoppingTerms[1].isExact and shoppingTerms[2].isExact
    and shoppingTerms[1].searchString == "Iron Bar" and shoppingTerms[1].quantity == 4 and shoppingTerms[1].maxPrice == 320
    and shoppingTerms[2].searchString == "Coal" and shoppingTerms[2].quantity == 5 and shoppingTerms[2].maxPrice == 170)
harness.result.auctionRefresh.steel = {crafts = steelPlan.crafts, reagentCost = steelPlan.materialCost, purchases = steelPlan.purchases,
    bagValue = steelPlan.bagValue, grossSale = steelPlan.sale, auctionCut = steelPlan.auctionCut,
    estimatedProfit = steelPlan.margin, shoppingTerms = shoppingTerms}

-- A bulk browse can omit both a metal and its ingredients even when all have live listings.
quotes[3857], quotes[3575], quotes[3859] = nil, nil, nil
tab:Click()
panel.analysisButton:Click()
harness.Advance(15)
local recoveredSteel = VisibleRecipe("Smelt Steel")
harness.Check("Missing bulk quotes for Steel, Iron and Coal still yield the five-craft batch at current listing depth",
    recoveredSteel and not panel.market.browsePrices[3859] and not panel.market.browsePrices[3575] and not panel.market.browsePrices[3857]
        and recoveredSteel.result.crafts == steelPlan.crafts and recoveredSteel.result.materialCost == steelPlan.materialCost
        and recoveredSteel.result.margin == steelPlan.margin and recoveredSteel.result.terms[1].quantity == 4 and recoveredSteel.result.terms[2].quantity == 5)
local recovered = {}
for _, itemID in ipairs(ProfessionKitDB.craftDiagnostics.entries[#ProfessionKitDB.craftDiagnostics.entries].details.detailedOnly) do recovered[itemID] = true end
harness.Check("The scan records which missing prices the detailed searches recovered", recovered[3859] and recovered[3575] and recovered[3857])
-- An actually empty coal book cannot be replaced by its historical price.
quotes[3859], quotes[3575] = 2000, 200
listings[3857] = nil
panel.analysisButton:Click()
harness.Advance(15)
harness.Check("An unlisted reagent cannot supply a batch from its historical price", not VisibleRecipe("Smelt Steel"))
harness.inventory[3575], harness.inventory[3857] = 3, 3
harness.Event("BAG_UPDATE_DELAYED")
harness.Check("An unpriced bag reagent cannot create a positive margin", not VisibleRecipe("Smelt Steel"))
quotes[3857] = 100
listings[3857] = {{unitPrice = 100, quantity = 1}}
listings[3575] = {{unitPrice = 900, quantity = 1}}
panel.analysisButton:Click()
harness.Advance(15)
harness.Check("A bag-covered recipe is excluded when replacing its inputs would exceed net proceeds", not VisibleRecipe("Smelt Steel"))
-- Four carried buckles and one listed buckle support two crafts that require two each.
harness.inventory[999124] = 4
itemListings[999124] = {{buyoutAmount = 100, quantity = 1}}
panel.analysisButton:Click()
harness.Advance(15)
buckle = VisibleRecipe("Rework Buckle")
harness.Check("A bag-covered batch values every input and keeps the Find reagents button",
    buckle and buckle.result.crafts == 2 and buckle.result.purchases == 0 and buckle.result.margin == 3400 and buckle.search:IsVisible() and buckle.search.enabled)
buckle.search:Click()
harness.Check("Shopping from a bag-covered batch searches exact ingredients without purchase quantities or ceilings",
    not panel:IsVisible() and #shoppingTerms == 1 and shoppingTerms[1].searchString == "Practice Buckle"
    and shoppingTerms[1].isExact and not shoppingTerms[1].quantity and not shoppingTerms[1].maxPrice)
tab:Click()
itemListings[3859] = {{bidAmount = 2000, quantity = 12}, {buyoutAmount = 5000, quantity = 1, containsOwnerItem = true}}
panel.analysisButton:Click()
harness.Advance(15)
harness.Check("Bid-only and player-only output listings cannot establish a profitable sale price",
    not panel.market.outputPrices[3859] and not VisibleRecipe("Rework Buckle"))

for index = 1, 12 do AddUnlearned(999200 + index, "Extra recipe " .. index, 1, 5) end
harness.Event("BAG_UPDATE_DELAYED")
local firstRecipe = panel.rows[1].result.recipe.id
local beforePaging = searches
panel.next:Click()
harness.Check("Paging reaches additional ranked batches without another AH request",
    panel.page == 2 and panel.rows[1].result.recipe.id ~= firstRecipe and panel.previous.enabled and searches == beforePaging)
panel.previous:Click()
harness.Check("Returning to the first page restores the top batch", panel.rows[1].result.recipe.id == firstRecipe)
panel.analysisButton:Click()
for index = 1, 120 do
    harness.Advance(0.1)
    if panel.status:GetText():find("Checking recipe listings", 1, true) then break end
end
harness.Event("BAG_UPDATE_DELAYED")
harness.Check("Detailed listing progress hides every result even after paging and a bag event",
    panel.status:GetText():find("Checking recipe listings", 1, true) and not panel.rows[1].search:IsVisible() and not panel.batchButton:IsVisible() and not panel.next:IsVisible())
local priorAnalysis = panel.market
C_AuctionHouse.SearchForFavorites()
local cancelled = searches
harness.Advance(3)
harness.Check("A competing search during detailed listings discards the partial market and remaining requests",
    panel.status:GetText() == "Analysis stopped" and panel.market == priorAnalysis and ProfessionKitAuctionAnalysis["Horde/5"] == priorAnalysis
        and searches == cancelled and panel.batchButton:GetChecked() and panel.tableFrame:IsVisible())
panel.perCraftButton:Click()
local preview = panel.rows[1]
shoppingTerms = nil
preview.search:Click()
harness.Check("The recorded-price preview also opens an exact reagent search",
    not panel:IsVisible() and shoppingTerms and shoppingTerms[1].isExact and not shoppingTerms[1].maxPrice)

-- Compare both tab views with the same iron prices and simulated listing depth.
harness.Item(2772, "Iron Ore", 150, 1)
harness.Recipe(3307, 186, "Smelt Iron", 3575, 2, 240, 1, {{2772, 1}})
for index = #ProfessionKitRecipeBook[186], 1, -1 do
    if ProfessionKitRecipeBook[186][index].id == 3307 then table.remove(ProfessionKitRecipeBook[186], index) end
end
table.insert(ProfessionKitRecipeBook[186], addon.Client.Recipe(3307, {professionID = 186, skillLevel = 200, maxSkillLevel = 225}))
quotes[2772], quotes[3575] = 346, 398
listings[2772] = {{unitPrice = 346, quantity = 1}, {unitPrice = 400, quantity = 1600}}
listings[3575] = {{unitPrice = 398, quantity = 3}}
harness.Advance(30)
tab:Click()
panel.batchButton:Click()
panel.analysisButton:Click()
harness.Advance(15)
local function FindResult(name)
    for _, result in ipairs(panel.results) do if result.recipe.name == name then return result end end
end
local iron = FindResult("Smelt Iron")
harness.Check("One carried ore and one cheap ore make two bars for 65c batch profit, excluding 1600 loss-making units",
    iron and iron.crafts == 2 and iron.output == 2 and iron.bagValue == 346 and iron.purchases == 346
    and iron.sale == 796 and iron.auctionCut == 39 and iron.materialCost == 692 and iron.margin == 65)
harness.result.auctionRefresh.smeltIron = {crafts = iron.crafts, outputPrice = iron.unitSalePrice, bagValue = iron.bagValue,
    purchases = iron.purchases, reagentCost = iron.materialCost, grossSale = iron.sale, auctionCut = iron.auctionCut, estimatedProfit = iron.margin}
local completedMarket, completedSearches = panel.market, searches
panel.perCraftButton:Click()
local singleIron = FindResult("Smelt Iron")
harness.Check("Switching to Per craft prices one bar at 33c margin with every input valued and no rescan",
    singleIron and not singleIron.crafts and not singleIron.terms and singleIron.materialCost == 346 and singleIron.margin == 33
        and panel.perCraftButton:GetChecked() and not panel.batchButton:GetChecked() and not panel.craftsHeader:IsVisible()
        and panel.market == completedMarket and searches == completedSearches)
panel.batchButton:Click()
iron = FindResult("Smelt Iron")
harness.Check("Returning to Batch pricer restores two crafts, 65c profit and the shopping quantity from the same scan",
    iron and iron.crafts == 2 and iron.margin == 65 and iron.terms[1].quantity == 1 and panel.market == completedMarket and searches == completedSearches)
local detailedRequests = listingRequests
button:Click()
harness.Advance(25)
harness.Check("The header refresh in Batch pricer preserves the selected view, completed analysis and saved detailed quotes",
    panel.batchButton:GetChecked() and panel.market == completedMarket and ProfessionKitAuctionQuotes[5].items[3575]
        and searches > completedSearches and detailedRequests == listingRequests)
completedSearches = searches
panel.perCraftButton:Click()
harness.Event("AUCTION_HOUSE_CLOSED")
AuctionHouseFrame:SetDisplayMode({"Buy"})
tab:Click()
harness.Check("A new auction-house visit remembers Per craft without starting a scan",
    panel.perCraftButton:GetChecked() and not panel.batchButton:GetChecked() and panel.tableFrame:IsVisible() and panel.market == completedMarket and searches == completedSearches)
panel.batchButton:Click()
harness.Check("Opening a saved batch shows its original time and iron estimate without searching",
    FindResult("Smelt Iron").margin == 65 and panel.analysisTime:GetText():find(date("%b %d, %Y %H:%M", completedMarket.completedAt), 1, true) and searches == completedSearches)
panel.perCraftButton:Click()
iron = FindResult("Smelt Iron")
harness.Check("The recorded one-craft view charges 3s 46c for carried ore and displays 33c profit at a 3s 98c bar ask",
    panel.market == completedMarket and iron and iron.materialCost == 346 and iron.margin == 33)

-- Simulate a Truesilver batch with a gross sale value near 39g across two ore price tiers.
harness.professions[1].rank = 240
harness.Item(7911, "Truesilver Ore", 500, 0)
harness.Item(6037, "Truesilver Bar", 1250, 0)
harness.Recipe(10098, 186, "Smelt Truesilver", 6037, 2, 250, 1, {{7911, 1}})
table.insert(ProfessionKitRecipeBook[186], addon.Client.Recipe(10098, {professionID = 186, skillLevel = 240, maxSkillLevel = 300}))
quotes[6037], quotes[7911] = 3076, 2826
listings[6037] = {{unitPrice = 4239, quantity = 10}}
listings[7911] = {{unitPrice = 2826, quantity = 84}, {unitPrice = 2827, quantity = 8}}
panel.batchButton:Click()
panel.analysisButton:Click()
harness.Advance(20)
local firstPlan = FindResult("Smelt Truesilver")
local initialOrder = {}
for index, result in ipairs(panel.results) do initialOrder[index] = result.recipe.id end
harness.Check("A first analysis gives the full profitable Truesilver batch without a movement warning",
    firstPlan and firstPlan.crafts == 92 and firstPlan.materialCost == 260000 and firstPlan.margin == 110489 and firstPlan.demandState == "unknown")
while not VisibleRecipe("Smelt Truesilver") and panel.next.enabled do panel.next:Click() end
local firstRow = VisibleRecipe("Smelt Truesilver")
firstRow.demandIndicator:Run("OnEnter")
harness.Check("Unknown demand has a dedicated hover target beside profit with the same baseline as cost",
    firstRow.demandIndicator:IsVisible() and firstRow.demandIndicator.mark:GetText() == "?"
        and GameTooltip:IsOwned(firstRow.demandIndicator) and GameTooltip:GetText() == "Demand unknown"
        and select(2, firstRow.demandIndicator:GetPoint()) == firstRow.margin
        and select(5, firstRow.margin:GetPoint()) == select(5, firstRow.materialCost:GetPoint()))
firstRow.demandIndicator:Run("OnLeave")
ObserveMovement(6037, 4000, 900)
panel.analysisButton:Click()
harness.Advance(20)
harness.Check("Movement of cheaper bars covers the full batch even after an increase in the asking price",
    FindResult("Smelt Truesilver").demandState == "covered" and panel.market.demand[6037].units == 900)
ObserveMovement(6037, 4000, 0)
panel.analysisButton:Click()
harness.Advance(20)
while not VisibleRecipe("Smelt Truesilver") and panel.next.enabled do panel.next:Click() end
local flaggedRow = VisibleRecipe("Smelt Truesilver")
local rankUnchanged = #panel.results == #initialOrder
for index, result in ipairs(panel.results) do
    if initialOrder[index] ~= result.recipe.id then rankUnchanged = false end
end
harness.Check("Changing only movement evidence preserves the full ranked recipe order", rankUnchanged)
harness.Check("A low-movement batch displays its full profit and cost with a warning anchored beside the profit",
    flaggedRow and flaggedRow.result.demandState == "lowMovement" and flaggedRow.demandIndicator.mark:GetText() == "!" and flaggedRow.demandIndicator:IsVisible() and select(2, flaggedRow.demandIndicator:GetPoint()) == flaggedRow.margin
        and flaggedRow.crafts:GetText() == "92" and flaggedRow.materialCost:GetText() == addon.Model.Money(firstPlan.materialCost)
        and flaggedRow.margin:GetText() == addon.Model.Money(firstPlan.margin))
local tooltipLines = {}
local addTooltipLine = GameTooltip.AddLine
GameTooltip.AddLine = function(self, text, ...) tooltipLines[#tooltipLines + 1] = text; return addTooltipLine(self, text, ...) end
flaggedRow.demandIndicator:Run("OnEnter")
harness.Check("Hovering the warning explains the selling risk and the full-batch assumption",
    GameTooltip:IsVisible() and GameTooltip:IsOwned(flaggedRow.demandIndicator) and GameTooltip:GetText() == "Low movement"
        and tooltipLines[1]:find("0 units moved across all prices", 1, true) and tooltipLines[2]:find("92 units to 10", 1, true)
        and tooltipLines[3]:find("slow to sell", 1, true) and tooltipLines[#tooltipLines]:find("all 92 units", 1, true))
flaggedRow.demandIndicator:Run("OnLeave")
harness.Check("Leaving the warning closes its tooltip", not GameTooltip:IsVisible())
GameTooltip.AddLine = addTooltipLine
flaggedRow.search:Click()
harness.Check("Shopping from a flagged row uses the full batch quantity and reagent ceiling",
    #shoppingTerms == 1 and shoppingTerms[1].searchString == "Truesilver Ore" and shoppingTerms[1].isExact
        and shoppingTerms[1].quantity == 92 and shoppingTerms[1].maxPrice == 2827)
tab:Click()
panel.perCraftButton:Click()
local thinMarket = FindResult("Smelt Truesilver")
local visibleWarning = false
for _, row in ipairs(panel.rows) do
    if row.demandIndicator:IsVisible() then visibleWarning = true end
end
harness.Check("Switching to Per craft clears batch warnings from every visible row", thinMarket and thinMarket.margin > 0 and not visibleWarning)
panel.batchButton:Click()
ObserveMovement(6037, 4239, 8)
panel.analysisButton:Click()
harness.Advance(20)
local coveredMarket = FindResult("Smelt Truesilver")
harness.Check("Eight moving bars against ten listed bars flag the same 92 crafts and gross sale",
    coveredMarket and coveredMarket.demandState == "lowMovement" and coveredMarket.crafts == firstPlan.crafts and coveredMarket.sale == firstPlan.sale
        and coveredMarket.margin == firstPlan.margin and coveredMarket.terms[1].quantity == 92)
harness.result.auctionRefresh.lowMovement = {recipe = coveredMarket.recipe.name, demandState = coveredMarket.demandState,
    crafts = coveredMarket.crafts, materialCost = coveredMarket.materialCost, estimatedBatchProfit = coveredMarket.margin}
ObserveMovement(6037, 4239, 102)
panel.analysisButton:Click()
harness.Advance(20)
local truesilver = FindResult("Smelt Truesilver")
harness.Check("The 92-ore replay values the bars at the detailed buyout even when the recorded price is lower",
    truesilver and truesilver.demandState == "covered" and truesilver.crafts == 92 and truesilver.purchases == 260000 and truesilver.sale == 389988
        and truesilver.auctionCut == 19499 and truesilver.margin == 110489,
    truesilver and ("crafts %d, gross %d, profit %d"):format(truesilver.crafts, truesilver.sale, truesilver.margin))
listings[7911][3] = {unitPrice = 3000, quantity = 50}
panel.analysisButton:Click()
harness.Advance(20)
local expandedPlan = FindResult("Smelt Truesilver")
harness.Check("An oversized batch gains a warning while all 142 profitable crafts remain in the shopping plan",
    expandedPlan and expandedPlan.demandState == "lowMovement" and expandedPlan.crafts == 142
        and expandedPlan.terms[1].quantity == 142 and expandedPlan.terms[1].maxPrice == 3000 and expandedPlan.margin == 161842)
-- Open the batch view at a second house before collecting any local observations.
harness.Event("AUCTION_HOUSE_CLOSED")
AuctionHouseFrame:SetDisplayMode({"Buy"})
local originalTime = time
local observedAt = time()
time = function() return observedAt end
UnitFactionGroup = function() return "Alliance" end
local beforeOpening = searches
tab:Click()
harness.Check("A house without a saved run never shows the other market or starts a search",
    not panel.market and panel.empty:IsVisible() and panel.analysisTime:GetText() == "" and searches == beforeOpening)
local barListing = {unitPrice = 3097, quantity = 69, timeLeftSeconds = 10000, auctionID = 603700}
listings[6037] = {barListing}
panel.analysisButton:Click()
harness.Advance(20)
harness.Check("A fresh house prices its own batch immediately without a movement warning",
    panel.market.demand[6037].comparisons == 0 and FindResult("Smelt Truesilver").crafts == 92 and FindResult("Smelt Truesilver").demandState == "unknown")
for visit = 1, 3 do
    observedAt = observedAt + 2 * 86400
    barListing.quantity = barListing.quantity - 10
    panel.analysisButton:Click()
    harness.Advance(20)
end
local function TruesilverDays() return ProfessionKitDemandHistory["Alliance/5"][6037].days end
harness.Check("Every-other-day analyses with falling stock contribute zero observed hours and leave demand unknown",
    not next(TruesilverDays()) and panel.market.demand[6037].comparisons == 0 and FindResult("Smelt Truesilver").demandState == "unknown")
for interval = 1, 3 do
    observedAt = observedAt + 1800
    barListing.quantity = barListing.quantity - 5
    panel.analysisButton:Click()
    harness.Advance(20)
    if interval == 1 then harness.Check("One comparable observation leaves demand unknown", FindResult("Smelt Truesilver").demandState == "unknown") end
    if interval == 2 then harness.Check("Two comparisons across one hour can warn about a large batch", FindResult("Smelt Truesilver").demandState == "lowMovement") end
end
local localEstimate = panel.market.demand[6037]
local localPlan = FindResult("Smelt Truesilver")
harness.Check("Three comparisons count the fifteen observed units without extrapolating and keep all 92 profitable crafts",
    localEstimate and localEstimate.units == 15 and localEstimate.partialFills == 15 and localEstimate.disappeared == 0
        and localEstimate.competition == 24 and localPlan.demandState == "lowMovement" and localPlan.crafts == 92)
harness.result.auctionRefresh.demand = {observedMovement = localEstimate.units, demandState = localPlan.demandState,
    existingAtAsk = localEstimate.competition, crafts = localPlan.crafts}
-- A pre-update character saved the movement totals but no comparison counts.
for day, bucket in pairs(TruesilverDays()) do TruesilverDays()[day] = {moved = {[3097] = bucket.units}} end
panel.analysisButton:Click()
harness.Advance(20)
harness.Check("Legacy movement in a single day proves one comparison and repeated clicks add none",
    FindResult("Smelt Truesilver").demandState == "unknown")
observedAt = observedAt + 1800
barListing.quantity = barListing.quantity - 1
panel.analysisButton:Click()
harness.Advance(20)
harness.Check("The next comparable scan uses the saved movement alongside the new observation",
    FindResult("Smelt Truesilver").demandState == "lowMovement" and panel.market.demand[6037].units == 16)
local comparisonDate = date("!%b %d, %Y", observedAt)
observedAt = observedAt + 8 * 86400
barListing.quantity = barListing.quantity - 4
panel.analysisButton:Click()
harness.Advance(20)
harness.Check("Eight days away preserve demand without treating missing stock during the gap as sales",
    FindResult("Smelt Truesilver").demandState == "lowMovement" and panel.market.demand[6037].units == 16 and panel.market.demand[6037].competition == 19)
local function DemandTooltipText()
    while not VisibleRecipe("Smelt Truesilver") and panel.next.enabled do panel.next:Click() end
    local indicator = VisibleRecipe("Smelt Truesilver").demandIndicator
    local lines = {}
    GameTooltip.AddLine = function(self, text, ...) lines[#lines + 1] = text; return addTooltipLine(self, text, ...) end
    indicator:Run("OnEnter")
    indicator:Run("OnLeave")
    GameTooltip.AddLine = addTooltipLine
    return table.concat(lines, " ")
end
harness.Check("The last comparable date remains visible after a break", DemandTooltipText():find(comparisonDate, 1, true) ~= nil)
barListing.unitPrice = 4500
panel.analysisButton:Click()
harness.Advance(20)
local higherPriceTooltip = DemandTooltipText()
harness.Check("A higher ask keeps the low movement warning, item-wide volume and current batch size",
    FindResult("Smelt Truesilver").demandState == "lowMovement" and higherPriceTooltip:find("16 units moved across all prices in 2 comparisons", 1, true)
        and higherPriceTooltip:find("142 units to 19", 1, true) and higherPriceTooltip:find(addon.Model.Money(4500), 1, true))
barListing.unitPrice = 3097
barListing.timeLeftSeconds = 100
listings[6037][2] = {unitPrice = 3097, quantity = 800, timeLeftSeconds = 1800, auctionID = 603701}
listings[6037][3] = {unitPrice = 3100, quantity = 900, auctionID = 603702}
observedAt = observedAt + 86400
panel.analysisButton:Click()
harness.Advance(20)
listings[6037][2], listings[6037][3] = nil, nil
observedAt = observedAt + 1800
panel.analysisButton:Click()
harness.Advance(20)
harness.Check("Disappearing auctions with unknown expiry or expiring exactly at the second scan add no movement or observation day",
    TruesilverDays()[math.floor(observedAt / 86400)] == nil and panel.market.demand[6037].units == 16)
barListing.timeLeftSeconds = 10000
for visit = 1, 7 do
    observedAt = observedAt + 2 * 86400
    panel.analysisButton:Click()
    harness.Advance(20)
    observedAt = observedAt + 1800
    barListing.quantity = barListing.quantity - 1
    panel.analysisButton:Click()
    harness.Advance(20)
    if visit == 6 then
        harness.Check("Returning to the earlier price counts the original movement and six more observation days", panel.market.demand[6037].units == 22)
    end
end
local retainedDates = 0
for _ in pairs(TruesilverDays()) do retainedDates = retainedDates + 1 end
harness.Check("An eighth observation day replaces only the oldest day", retainedDates == 7 and panel.market.demand[6037].units == 7)
harness.result.auctionRefresh.demand.retainedDates = retainedDates
harness.result.auctionRefresh.demand.higherPriceTooltip = higherPriceTooltip
observedAt = observedAt + 1800
listings[6037][2] = {unitPrice = 3040, quantity = 800, timeLeft = 1, auctionID = 603703}
listings[6037][3] = {unitPrice = 3070, quantity = 5, timeLeftSeconds = 3600, auctionID = 603704}
C_AuctionHouse.GetTimeLeftBandInfo = function() return 900, 7200 end
panel.analysisButton:Click()
harness.Advance(20)
observedAt = observedAt + 1800
listings[6037][2], listings[6037][3] = nil, nil
barListing.quantity = barListing.quantity - 2
panel.analysisButton:Click()
harness.Advance(20)
local mixedEstimate = panel.market.demand[6037]
local mixedTooltip = DemandTooltipText()
harness.Check("The shorter end of the expiry band excludes 800 units while preserving partial fills and unexpired losses",
    mixedEstimate.units == 14 and mixedEstimate.partialFills == 9 and mixedEstimate.disappeared == 5
        and mixedTooltip:find("9 units came from partial fills", 1, true) and mixedTooltip:find("5 units disappeared before expiry", 1, true))
harness.result.auctionRefresh.demand.mixedTooltip = mixedTooltip
observedAt = observedAt + 1800
listings[6037][2] = {unitPrice = 3070, quantity = 800, timeLeftSeconds = 60, auctionID = 603705}
panel.analysisButton:Click()
harness.Advance(20)
observedAt = observedAt + 1800
barListing.unitPrice, barListing.auctionID = 4000, 603706
listings[6037][2] = nil
panel.analysisButton:Click()
harness.Advance(20)
harness.Check("Repricing the remaining stock as another stack expires adds no apparent sales", panel.market.demand[6037].units == 14)
-- Exercise a high-volume output through the real paginated search and frame callbacks.
local function BusyMarketWorkflow()
    -- Keep both large snapshots on the same UTC day regardless of the host clock.
    observedAt = (math.floor(observedAt / 86400) + 1) * 86400
    local events
    for _, frame in ipairs(harness.frames) do
        if frame.events and frame.events.COMMODITY_SEARCH_RESULTS_UPDATED then events = frame end
    end
    local count = 50003
    local originalListings = listings[6037]
    local largeBook = {}
    for index = 1, count do
        largeBook[index] = {unitPrice = 4000 + (index * 37) % count, quantity = 3, auctionID = 500000000 + index, timeLeftSeconds = 14000}
    end
    listings[6037] = largeBook
    local originalRead = C_AuctionHouse.GetCommoditySearchResultInfo
    local originalDemand = addon.AuctionDemand.Complete
    local originalProfile = debugprofilestop
    local reads, comparing, simulatedMilliseconds = 0, false, 0
    -- Model slower native reads independently of the hardware running validation.
    debugprofilestop = function() return simulatedMilliseconds end
    C_AuctionHouse.GetCommoditySearchResultInfo = function(itemID, index)
        if itemID == 6037 then
            reads = reads + 1
            simulatedMilliseconds = simulatedMilliseconds + 0.003
        end
        return originalRead(itemID, index)
    end
    addon.AuctionDemand.Complete = function(...)
        comparing = true
        return originalDemand(...)
    end
    local function Start()
        reads, comparing = 0, false
        observedAt = observedAt + 1800
        panel.analysisButton:Click()
    end
    local function Tick()
        harness.Advance(1 / 60)
        events:Run("OnUpdate", 1 / 60)
    end
    local function UntilReading()
        Start()
        for frame = 1, 2000 do
            Tick()
            if reads > 0 then return end
        end
        error("Never received the large listing book")
    end
    local previousMarket = panel.market
    local previousHistory = ProfessionKitDemandHistory["Alliance/5"]
    UntilReading()
    local interruptedReads = reads
    panel.analysisButton:Click()
    harness.Advance(1)
    Tick()
    harness.Check("Stop during a large book cancels its remaining reads and retains the saved analysis",
        interruptedReads > 0 and interruptedReads < count and reads == interruptedReads and not events:GetScript("OnUpdate")
        and panel.market == previousMarket and ProfessionKitDemandHistory["Alliance/5"] == previousHistory)
    UntilReading()
    interruptedReads = reads
    harness.Event("AUCTION_HOUSE_CLOSED")
    AuctionHouseFrame:SetDisplayMode({"Buy"})
    harness.Advance(1)
    Tick()
    harness.Check("Closing the AH during a large book releases the frame callback and does not save partial results",
        reads == interruptedReads and not events:GetScript("OnUpdate") and ProfessionKitAuctionAnalysis["Alliance/5"] == previousMarket)
    harness.Event("AUCTION_HOUSE_SHOW")
    tab:Click()
    UntilReading()
    interruptedReads = reads
    C_AuctionHouse.SendSearchQuery({itemID = 2770}, {}, true)
    harness.Advance(1)
    Tick()
    harness.Check("A competing search stops suspended reads before another auction book can replace them",
        reads == interruptedReads and not events:GetScript("OnUpdate") and panel.market == previousMarket)
    UntilReading()
    local removed = table.remove(largeBook)
    for frame = 1, 500 do
        Tick()
        if not events:GetScript("OnUpdate") then break end
    end
    harness.Check("Changing the number of listings during a read discards the incomplete book",
        panel.summary:GetText():find("Auction listings changed", 1, true) and panel.market == previousMarket
        and ProfessionKitDemandHistory["Alliance/5"] == previousHistory)
    largeBook[count] = removed
    UntilReading()
    local lastListingRequest = listingRequests
    local readFrames, tierFrames, demandFrames, maxReads = 1, 0, 0, reads
    for frame = 1, 3000 do
        local beforeRead = reads
        Tick()
        if reads > beforeRead then
            assert(listingRequests == lastListingRequest, "Next query sent while still reading the book")
            maxReads = math.max(maxReads, reads - beforeRead)
            readFrames = readFrames + 1
        end
        if events:GetScript("OnUpdate") and panel.status:GetText() == "Calculating batches and demand" then
            if comparing then demandFrames = demandFrames + 1 else tierFrames = tierFrames + 1 end
        end
        if panel.analysisButton:GetText() == "Refresh analysis" then break end
    end
    harness.Check("Large listing reads, price sorting and movement calculations all yield across frames",
        reads == count and maxReads <= 1024 and readFrames > 1 and tierFrames > 1 and demandFrames > 1
        and not events:GetScript("OnUpdate") and panel.market ~= previousMarket)
    local tiers = panel.market.tiers[6037]
    local accurate = #tiers == count
    for index, tier in ipairs(tiers) do
        if tier.price ~= 3999 + index or tier.units ~= 3 * index or tier.cost ~= 3 * index * (7999 + index) / 2 then accurate = false end
    end
    harness.Check("Every price tier, cumulative quantity and cumulative cost survives frame boundaries", accurate)
    harness.result.auctionRefresh.busyMarket = {listings = count, readFrames = readFrames, maximumReadsPerFrame = maxReads,
        suspendedTierFrames = tierFrames, suspendedDemandFrames = demandFrames, totalUnits = tiers[count].units, totalCost = tiers[count].cost}
    previousMarket = panel.market
    previousHistory = ProfessionKitDemandHistory["Alliance/5"]
    local previousQuotes = ProfessionKitAuctionQuotes[5]
    for _, listing in ipairs(largeBook) do listing.quantity = 2 end
    Start()
    for frame = 1, 3000 do
        Tick()
        if comparing then break end
    end
    harness.Check("Demand work suspends before publication", comparing and events:GetScript("OnUpdate"))
    panel.analysisButton:Click()
    Tick()
    harness.Check("Canceling a suspended comparison preserves the last completed history, detailed quotes and analysis",
        ProfessionKitDemandHistory["Alliance/5"] == previousHistory and ProfessionKitAuctionQuotes[5] == previousQuotes
        and panel.market == previousMarket and not events:GetScript("OnUpdate"))
    Start()
    for frame = 1, 3000 do
        Tick()
        if panel.analysisButton:GetText() == "Refresh analysis" then break end
    end
    local newDay = TruesilverDays()[math.floor(observedAt / 86400)]
    harness.Check("Retrying the interrupted comparison counts each partial fill once",
        panel.market ~= previousMarket and newDay and newDay.comparisons == 1 and newDay.partialFills == count)
    C_AuctionHouse.GetCommoditySearchResultInfo = originalRead
    addon.AuctionDemand.Complete = originalDemand
    debugprofilestop = originalProfile
    listings[6037] = originalListings
    Start()
    for frame = 1, 3000 do
        Tick()
        if panel.analysisButton:GetText() == "Refresh analysis" then break end
    end
    harness.Check("Returning to a small market finishes the large comparison and releases the worker",
        #panel.market.tiers[6037] == 1 and not events:GetScript("OnUpdate"))
end
BusyMarketWorkflow()
time = originalTime
UnitFactionGroup = function() return "Horde" end
listings[6037] = {{unitPrice = 4239, quantity = 10}}
panel.analysisButton:Click()
harness.Advance(20)
harness.Event("AUCTION_HOUSE_CLOSED")
AuctionHouseFrame:SetDisplayMode({"Buy"})
harness.inventory[7911] = 92
addon.Open(186)
harness.Advance(1)
addon.UI.search:SetText("Smelt Truesilver")
harness.Advance(0.3)
addon.UI.createAll:Click()
local craftRequest = addon.state.craftRequest
harness.Check("Starting the Truesilver batch in the normal profession window shows the same gross total as the shopping plan",
    craftRequest and craftRequest.recipeID == 10098 and craftRequest.outputBatchTotals.auction == truesilver.sale
        and addon.UI.batchTotals.auction:GetText() == addon.Model.Money(truesilver.sale))
harness.result.auctionRefresh.truesilver = {crafts = truesilver.crafts, browsePrice = truesilver.browsePrice,
    unitSalePrice = truesilver.unitSalePrice, purchaseCost = truesilver.purchases, grossSale = truesilver.sale,
    craftingWindowGrossSale = craftRequest.outputBatchTotals.auction, auctionCut = truesilver.auctionCut, margin = truesilver.margin}
