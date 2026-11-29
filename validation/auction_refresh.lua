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
C_AuctionHouse.SearchForFavorites = function() end
Enum.PlayerInteractionType = {Auctioneer = 21}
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
harness.Check("The logo shortcut moves the scan and its controls into the ProfessionKit tab",
    panel:IsVisible() and AuctionHouseFrame.title == "ProfessionKit" and select(2, button:GetPoint()) == panel
        and panel.status:GetText() == "Waiting for the auction house")
harness.Check("The logo stays visible and the stop-refresh progress label fits during a scan",
    logo:IsVisible() and button:GetText():find("Stop refresh", 1, true) and label:GetUnboundedStringWidth() <= label:GetWidth())
harness.Check("Opening the AH and starting a throttled refresh send no queries", searches == 0)
ready = true
harness.Advance(6)
local message = harness.messages[#harness.messages]
harness.Check("Completion leaves current-skill margins and the scan result visible on the tab",
    panel:IsVisible() and panel.status:GetText() == "Refresh complete" and panel.summary:GetText():find("Refreshed 5 of ", 1, true)
        and panel.rows[1]:IsVisible())
harness.Check("One click batches scoped catalog products, teaching items and alternative reagents",
    sent[2598] == 1 and sent[2770] == 1 and sent[2840] == 1 and sent[987655] == 1 and sent[987650] == 1 and sent[987651] == 1
        and not sent[5997] and not sent[987600] and searches > 3)
harness.Check("Equipment discovery follows pages and requotes the cheapest matching suffix",
    pages == 1 and #lastKeys == 1 and lastKeys[1].itemID == 2572 and lastKeys[1].itemSuffix == 7 and addon.Client.AuctionPrice(2572) == 440)
harness.Check("The tab identifies the equipment pages and the final verification batch",
    seenStages["Checking equipment listings, page 1"] and seenStages["Checking equipment listings, page 2"]
        and seenStages["Verifying equipment prices, batch 1 of 1"])
harness.Check("Completion counts verified prices and preserves an unlisted item's historical quote",
    message:find("Refreshed 5 of ", 1, true) and addon.Client.AuctionPrice(3576) == 130 and button:GetText() == "Refresh profession prices", message)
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
harness.Check("A fresh click after a timeout completes the entire refresh", searches > stopped and harness.messages[#harness.messages]:find("Refreshed 5 of ", 1, true))

local timings = {}
for _, scenario in ipairs({{0.25, 2}, {0.5, 2}, {0.75, 2}, {0.5, 8}}) do
    responseSeconds, equipmentPages = unpack(scenario)
    button:Click()
    harness.Advance(25)
    local entries = ProfessionKitDB.craftDiagnostics.entries
    local completion = entries[#entries]
    harness.Check(("Timed refresh verifies the same quotes with %.2fs replies and %d equipment pages"):format(responseSeconds, equipmentPages),
        completion.kind == "auction-refresh" and completion.details.verified == 5 and completion.details.requests == 12 + equipmentPages
            and completion.details.seconds >= responseSeconds * completion.details.requests and button:GetText() == "Refresh profession prices")
    timings[#timings + 1] = {simulatedResponseSeconds = responseSeconds, equipmentPages = equipmentPages,
        requests = completion.details.requests, simulatedElapsedSeconds = math.floor(completion.details.seconds * 10 + 0.5) / 10}
end
harness.result.auctionRefresh.timingScenarios = timings

AuctionHouseFrame:SetDisplayMode({"Buy"})
local tab = LibStub("LibAHTab-1-0"):GetButton("ProfessionKit")
local before = searches
tab:Click()
harness.Advance(0.3)
harness.Check("Browsing the margin tab sends no queries", panel:IsVisible() and before == searches)
button:Click()
tab:Click()
harness.Check("Clicking the already selected tab keeps the active scan", button:GetText() == "Stop refresh")
AuctionHouseFrame:SetDisplayMode({"Buy"})
local departed = searches
harness.Advance(2)
harness.Check("Returning to Buy stops the scan and restores the header shortcut",
    not panel:IsVisible() and select(2, button:GetPoint()) == AuctionHouseFrame.CloseButton and searches == departed)
tab:Click()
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
harness.Check("Mining at exactly 25 includes the one-craft cash margin and owned ore", copper and copper.margin:GetText() == addon.Model.Money(233))
harness.inventory[2770] = 0
harness.Event("BAG_UPDATE_DELAYED")
copper = VisibleRecipe("Smelt Copper")
harness.Check("Missing ore lowers the displayed margin by its current AH purchase price",
    copper and copper.margin:GetText() == addon.Model.Money(233 - 77) and copper.purchases:GetText() == addon.Model.Money(77))
harness.auctioneerGUID = "Creature-0-1-0-0-8661-0000000001"
harness.Event("BAG_UPDATE_DELAYED")
copper = VisibleRecipe("Smelt Copper")
harness.Check("Gadgetzan deducts the 15% cut from the sale and charges full price for missing ore",
    copper and copper.margin:GetText() == addon.Model.Money(245 - 36 - 77) and panel.marginDescription:GetText():find("15%", 1, true))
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
