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
AuctionHouseFrame.CloseButton:SetSize(26, 26)
AuctionHouseFrame.CloseButton:SetPoint("TOPRIGHT", -3, -3)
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
    Auctionator.IncrementalScan, Auctionator.FullScan = {}, {}
    Load("Source_ModernAH/IncrementalScan/Events.lua")
    Load("Source_ModernAH/FullScan/Events.lua")
    Load("Source_ModernAH/Tabs/Auctionator/Mixins/ScanButton.lua")
    local fullScanObserver
    Auctionator.EventBus = {
        Register = function(_, listener) fullScanObserver = listener end,
        Fire = function(_, _, event, value)
            if event == Auctionator.IncrementalScan.Events.PricesProcessed then callback()
            elseif fullScanObserver and event ~= "find" then fullScanObserver:ReceiveEvent(event, value) end
        end,
    }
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
    observer.state = {}
    Auctionator.State = {IncrementalScanFrameRef = observer}
    AuctionatorConfigFrame = CreateFrame("Frame", nil, AuctionHouseFrame)
    AuctionatorConfigFrame.ScanButton = CreateFrame("Button", nil, AuctionatorConfigFrame)
    AuctionatorConfigFrame.ScanButton:SetScript("OnClick", AuctionatorScanButtonMixin.OnClick)
    AuctionatorConfigFrame:Hide()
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
local listingRequests = 0
C_AuctionHouse.SendSearchQuery = function() listingRequests = listingRequests + 1 end
C_AuctionHouse.SearchForFavorites = function() end
Enum.PlayerInteractionType = {Auctioneer = 21}
AuctionHouseFrame:Show()
harness.Event("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.Auctioneer)
harness.Check("Opening the auctioneer shows and enables the existing button even without an AH show event",
    button == ProfessionKitAuctionRefreshButton and button:IsVisible() and button.enabled and searches == 0)
local fullScanButton = ProfessionKitFullScanButton
if AuctionatorDirectory then
    local requested
    Auctionator.AH = {SendBrowseQuery = function(query) requested = query end, HasFullBrowseResults = function() return true end}
    AUCTIONATOR_L_FINISHED_PROCESSING = "Processed %d prices"
    Auctionator.Utilities.Message = function() end
    Auctionator.Config.Options.REPLICATE_SCAN = "replicate"
    local originalGet = Auctionator.Config.Get
    Auctionator.Config.Get = function(option) if option == "replicate" then return false end return originalGet(option) end
    fullScanButton:Click()
    harness.Check("The header uses Auctionator's configured full scan before ProfessionKit opens and blocks competing requests",
        requested and requested.searchString == "" and #requested.itemClassFilters == 0
            and Auctionator.State.IncrementalScanFrameRef.doingFullScan and not button:IsEnabled() and not fullScanButton:IsEnabled())
    receivePage("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", {})
    harness.Advance(0.3)
    harness.Check("Auctionator completion restores the two price scans without collecting listing evidence",
        button:IsEnabled() and fullScanButton:IsEnabled() and fullScanButton:GetText() == "Auctionator full scan" and not ProfessionKitAuctionAnalysis)
    Auctionator.Config.Get = originalGet
end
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
    logo:IsVisible() and button:GetText():find("Stop scan", 1, true) and label:GetUnboundedStringWidth() <= label:GetWidth())
tab:Click()
harness.Check("Opening ProfessionKit during a professions scan shows progress and hides shopping",
    panel.status:IsVisible() and button:IsVisible() and not panel.rows[1].search:IsVisible() and not panel.resultsFrame:IsVisible())
AuctionHouseFrame:SetDisplayMode({"Buy"})
harness.Check("Opening the AH and starting a throttled refresh send no queries", searches == 0)
ready = true
harness.Advance(6)
local message = harness.messages[#harness.messages]
local priceRefreshRequests = searches
harness.Check("The header finishes in Buy using browse requests alone and creates no deep market or saved detailed quotes",
    not panel:IsVisible() and listingRequests == 0 and not panel.market and not ProfessionKitAuctionQuotes)
tab:Click()
harness.Check("The first visit opens the recipe list directly with no pricing modes or analysis action",
    not panel.perCraftButton and not panel.batchButton and not panel.analysisButton and panel.rows[1].search:GetText() == "Find reagents"
        and panel.summary:GetText():find("5 prices confirmed", 1, true) and searches == priceRefreshRequests)
local firstRow = panel.rows[1]
firstRow:Run("OnEnter")
harness.Check("The recipe and its icon show the normal output item tooltip without a search",
    GameTooltip:IsOwned(firstRow) and GameTooltip.hyperlink == firstRow.result.recipe.outputLink and GameTooltip.hyperlink and searches == priceRefreshRequests)
firstRow:Run("OnLeave")
harness.Check("Leaving an output icon clears the item tooltip", not GameTooltip:IsVisible())
harness.Check("One click batches scoped catalog products, teaching items and alternative reagents",
    sent[2598] == 1 and sent[2770] == 1 and sent[2840] == 1 and sent[987655] == 1 and sent[987650] == 1 and sent[987651] == 1
        and not sent[5997] and not sent[987600] and searches > 3)
harness.Check("Equipment discovery follows pages and requotes the cheapest matching suffix",
    pages == 1 and #lastKeys == 1 and lastKeys[1].itemID == 2572 and lastKeys[1].itemSuffix == 7 and addon.Client.AuctionPrice(2572) == 440)
harness.Check("The tab identifies the equipment pages and the final verification batch",
    seenStages["Checking equipment listings, page 1"] and seenStages["Checking equipment listings, page 2"]
        and seenStages["Verifying equipment prices, batch 1 of 1"])
harness.Check("Completion counts verified prices and preserves an unlisted item's historical quote",
    message:find("5 prices confirmed", 1, true) and addon.Client.AuctionPrice(3576) == 130 and button:GetText() == "Professions scan", message)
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
harness.Check("Another AH search releases the browse queue and prevents further queries", searches == interrupted and button:GetText() == "Professions scan")
button:Click()
harness.Event("AUCTION_HOUSE_CLOSED")
harness.Advance(1)
harness.Check("Closing the AH cancels callbacks from the previous visit", searches == interrupted + 1 and button:GetText() == "Professions scan")
harness.Event("AUCTION_HOUSE_SHOW")
harness.Advance(0)
button:Click()
button:Click()
local stopped = searches
button:Click()
harness.Advance(0.4)
harness.Check("Stopping mid-request permits its reply to drain before a retry", searches == stopped and button:GetText() == "Professions scan")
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
            and completion.details.seconds >= responseSeconds * completion.details.requests and button:GetText() == "Professions scan")
    timings[#timings + 1] = {simulatedResponseSeconds = responseSeconds, equipmentPages = equipmentPages,
        requests = completion.details.requests, simulatedElapsedSeconds = math.floor(completion.details.seconds * 10 + 0.5) / 10}
end
harness.result.auctionRefresh.timingScenarios = timings

AuctionHouseFrame:SetDisplayMode({"Buy"})
local before = searches
tab:Click()
harness.Advance(0.3)
harness.Check("Browsing the margin tab sends no queries", panel:IsVisible() and before == searches)
harness.professions[2].rank = 1
harness.professions[1].rank = 24
harness.Event("SKILL_LINES_CHANGED")
local function VisibleRecipe(name)
    for _, row in ipairs(panel.rows) do if row:IsVisible() and row.name:GetText() == name then return row end end
end
harness.Check("Mining at 24 excludes Smelt Copper even with a recorded margin", not VisibleRecipe("Smelt Copper"))
harness.professions[1].rank = 25
harness.Event("SKILL_LINES_CHANGED")
local copper = VisibleRecipe("Smelt Copper")
harness.Check("One craft charges only missing reagents and applies the faction cut",
    copper and copper.result.purchases == 0 and copper.result.margin == 233)
harness.inventory[2770] = 0
harness.auctioneerGUID = "Creature-0-1-0-0-8661-0000000001"
harness.Event("BAG_UPDATE_DELAYED")
copper = VisibleRecipe("Smelt Copper")
harness.Check("Missing ore and the neutral cut update the list without querying",
    copper and copper.result.purchases == 77 and copper.result.margin == 245 - 36 - 77 and searches == before)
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

-- Remove the synthetic skill boundary cases for the shopping replay.
for index = 1, 3 do table.remove(ProfessionKitRecipeBook[186]) end
ProfessionKitDB.pinnedRecipes[999121] = nil

-- A fresh market for a two-reagent shopping trip.
responseSeconds, equipmentPages = 0.1, 2
harness.Item(3859, "Steel Bar", 10, 0)
harness.Item(3575, "Iron Bar", 5, 1)
harness.Item(3857, "Coal", 1, 0)
harness.Recipe(3569, 186, "Smelt Steel", 3859, 2, 240, 1, {{3575, 1}, {3857, 1}})
harness.professions[1].rank = 200
table.insert(ProfessionKitRecipeBook[186], addon.Client.Recipe(3569, {professionID = 186, skillLevel = 200, maxSkillLevel = 225}))
quotes[3859], quotes[3575], quotes[3857] = 2000, 200, 100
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

button:Click()
harness.Advance(8)
local steel = VisibleRecipe("Smelt Steel")
harness.Check("A recipe with one carried and one missing ingredient has an enabled shopping button",
    steel and steel.search:IsEnabled() and steel.result.purchases == 100 and steel.result.margin == 1800)
harness.Snapshot("professionkit-auction")
steel.search:Click()
harness.Check("Find reagents opens one temporary Shopping search for all exact ingredients without quantity or price limits",
    not panel:IsVisible() and temporaryList and #shoppingTerms == 2
    and shoppingTerms[1].searchString == "Iron Bar" and shoppingTerms[2].searchString == "Coal"
    and shoppingTerms[1].isExact and shoppingTerms[2].isExact and not shoppingTerms[1].quantity and not shoppingTerms[2].quantity
    and not shoppingTerms[1].maxPrice and not shoppingTerms[2].maxPrice)
harness.result.auctionRefresh.shoppingTerms = shoppingTerms
tab:Click()
local previousRequests = searches
for index = 1, 9 do AddUnlearned(999200 + index, "Mining recipe " .. index, 25, 30 + index) end
harness.Event("BAG_UPDATE_DELAYED")
firstRow:Run("OnEnter")
local previousLink = GameTooltip.hyperlink
panel.next:Click()
harness.Check("Paging updates the hovered item without a listing search",
    panel.page == 2 and GameTooltip.hyperlink ~= previousLink and GameTooltip.hyperlink == (firstRow.result.recipe.outputLink or "item:" .. firstRow.result.recipe.outputID)
    and searches == previousRequests and listingRequests == 0)
firstRow:Run("OnLeave")
panel.previous:Click()
harness.Check("Reopening the first page preserves the recipe list and never creates an analysis",
    panel.page == 1 and not ProfessionKitAuctionAnalysis and not ProfessionKitDemandHistory and not ProfessionKitAuctionQuotes)
