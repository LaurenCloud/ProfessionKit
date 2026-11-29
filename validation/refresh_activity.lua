-- Replay idle spell traffic, an unsuccessful cache request and the later arrival of a real quote.
local harness, addon = Harness, ProfessionKitAddon
local UI = addon.UI
harness.Event("ADDON_LOADED", "ProfessionKit")
addon.Open(186)
harness.Advance(2)
UI.priceSort:Click()
local reads, details, requests = 0, 0, 0
local read, detail = addon.Client.Read, UI.Detail
addon.Client.Read = function(...) reads = reads + 1; return read(...) end
UI.Detail = function(...) details = details + 1; return detail(...) end
for second = 1, 5 do
    harness.Event("ITEM_DATA_LOAD_RESULT", 999999, true)
    harness.Event("SPELL_UPDATE_COOLDOWN")
    harness.Event("SPELL_TEXT_UPDATE")
    harness.Advance(1)
    for _, frame in ipairs(harness.frames) do
        if frame.events and frame.events.TRADE_SKILL_SHOW then frame:Run("OnUpdate", 1) end
    end
end
harness.Check("Five seconds of unrelated item and spell traffic leave the sorted list and selection at rest", reads == 0 and details == 0)
harness.items[2840].uncached = true
harness.prices[2840] = 1
C_Item.RequestLoadItemDataByID = function(itemID)
    requests = requests + 1
    C_Timer.After(0.01, function() harness.Event("ITEM_DATA_LOAD_RESULT", itemID, false) end)
end
harness.Event("BAG_UPDATE_DELAYED")
harness.Advance(2)
harness.Check("One failed item shared by recipes settles after one request and the original bag scan", requests == 1 and reads == 1)
harness.items[2840].uncached = false
harness.prices[2840] = 100000
harness.Event("ITEM_DATA_LOAD_RESULT", 2840, true)
harness.Event("ITEM_DATA_LOAD_RESULT", 2840, true)
harness.Advance(1)
harness.Check("Recovered item data refreshes its price and ranking once", reads == 2 and UI.rows[1].id == 2657)
SlashCmdList.PROFESSIONKIT("report")
local changes = ProfessionKitDB.diagnostic.refresh.orderChanges
local change = changes[#changes]
harness.Check("A live order change can be traced to its event and first changed row", change and change.reasons.ITEM_DATA_LOAD_RESULT
    and change.current == "Smelt Copper" and change.row == 1 and change.sort == "auction"
    and change.incomingBefore.auctionTotal < change.incomingAfter.auctionTotal and change.displacedAfter.id == change.displacedBefore.id)
-- Replay two separate frames, inspecting the intermediate order while the top output's item info is unavailable.
harness.items[2840].uncached = true
harness.Event("TRADE_SKILL_LIST_UPDATE")
harness.Advance(0.2)
harness.Check("A list update with a temporary item-cache miss keeps the leading recipe and its quote",
    UI.rows[1].id == 2657 and UI.rows[1].auction == 100000)
harness.items[2840].uncached = false
harness.Event("ITEM_DATA_LOAD_RESULT", 2840, true)
harness.Advance(0.2)
SlashCmdList.PROFESSIONKIT("report")
harness.Check("Item delivery after the list update leaves the order steady", UI.rows[1].id == 2657 and #ProfessionKitDB.diagnostic.refresh.orderChanges == #changes)
local selected, count = addon.state.selected, #UI.rows
harness.ready = false
harness.Event("TRADE_SKILL_DATA_SOURCE_CHANGED")
harness.Advance(0.3)
harness.Check("A temporary source handoff preserves the list and selection with crafting disabled",
    #UI.rows == count and addon.state.selected == selected and not UI.create.enabled)
harness.ready = true
harness.Event("TRADE_SKILL_DATA_SOURCE_CHANGED")
harness.Advance(0.3)
harness.Check("The same selection can craft again once the live source returns", addon.state.selected == selected and UI.create.enabled)

-- Copper is both a product and an ingredient. Observe the client calls across bag and recipe changes.
harness.recipes[2659].info.learned = false
addon.Refresh()
local function BronzeRecipe()
    for _, recipe in ipairs(addon.state.recipes) do if recipe.id == 2659 then return recipe end end
end
local hiddenBronze = BronzeRecipe()
harness.Check("Hidden unlearned recipes retain ingredient IDs without fetching their item details",
    hiddenBronze.reagents[1].id == 2840 and hiddenBronze.reagents[1].name == nil and hiddenBronze.reagents[1].owned == nil)
UI.showUnlearned:Click()
UI.skillSlider:SetValue(#UI.skillSlider.stops + 1)
local schematicReads, copperQuotes, copperCounts = 0, 0, 0
local getSchematic, getPrice, getCount = C_TradeSkillUI.GetRecipeSchematic, Auctionator.API.v1.GetAuctionPriceByItemID, C_Item.GetItemCount
C_TradeSkillUI.GetRecipeSchematic = function(id, ...)
    if id == 2659 then schematicReads = schematicReads + 1 end
    return getSchematic(id, ...)
end
Auctionator.API.v1.GetAuctionPriceByItemID = function(caller, id)
    if id == 2840 then copperQuotes = copperQuotes + 1 end
    return getPrice(caller, id)
end
C_Item.GetItemCount = function(id, ...)
    if id == 2840 then copperCounts = copperCounts + 1 end
    return getCount(id, ...)
end
harness.prices[2840], harness.inventory[2840] = nil, 0
harness.Event("BAG_UPDATE_DELAYED")
harness.Advance(0.3)
local copper = BronzeRecipe().reagents[1]
harness.Check("One bag refresh shares even a missing quote and reuses the known unlearned schematic",
    schematicReads == 0 and copperQuotes == 1 and copperCounts == 1 and copper.owned == 0 and copper.auction == nil)
harness.prices[2840], harness.inventory[2840] = 900, 12
harness.Event("BAG_UPDATE_DELAYED")
harness.Advance(0.3)
harness.Check("The next refresh sees new inventory and a newly available quote",
    schematicReads == 0 and copperQuotes == 2 and copperCounts == 2 and copper.owned == 12 and copper.auction == 900)
harness.recipes[2659].schematic.reagentSlotSchematics[1].quantityRequired = 4
harness.Event("BAG_UPDATE_DELAYED")
harness.Event("TRADE_SKILL_DETAILS_UPDATE")
harness.Advance(0.3)
harness.Check("A coalesced recipe change reloads the definition even alongside a bag update", schematicReads == 1 and BronzeRecipe().reagents[1].required == 4)
harness.recipes[2659].info.learned = true
harness.Event("BAG_UPDATE_DELAYED")
harness.Advance(0.3)
harness.Check("A newly learned recipe gets its live schematic even on a bag-only refresh", schematicReads == 2 and BronzeRecipe().learned)

-- The reported Engineering pair were both unlearned. Give two unlearned Mining recipes the same skill score.
for _, recipeID in ipairs({2657, 3304}) do
    local info = harness.recipes[recipeID].info
    info.learned, info.relativeDifficulty, info.canSkillUp = false, 0, true
end
if not UI.showUnlearned:GetChecked() then UI.showUnlearned:Click() end
UI.skillSlider:SetValue(#UI.skillSlider.stops + 1)
UI.skillSort:Click()
harness.prices[2840], harness.prices[3576] = 15000, 11000
addon.Refresh()
local function CopperRanksAboveTin()
    for _, row in ipairs(UI.rows) do
        if row.id == 2657 then return true end
        if row.id == 3304 then return false end
    end
end
harness.Check("Margin breaks the tie between two unlearned recipes in skill order", CopperRanksAboveTin())
harness.items[2840].uncached = true
harness.Event("TRADE_SKILL_LIST_UPDATE")
harness.Advance(0.2)
harness.Check("The skill-sort margin tie-break survives a missing output item between events", CopperRanksAboveTin())
harness.items[2840].uncached = false
harness.Event("ITEM_DATA_LOAD_RESULT", 2840, true)
harness.Advance(0.2)
harness.Check("Delivery of the same output preserves the skill-sort tie-break", CopperRanksAboveTin())
harness.prices[2840] = 100
harness.Event("TRADE_SKILL_LIST_UPDATE")
harness.Advance(0.2)
harness.Check("A genuine quote change still reorders the two unlearned recipes", CopperRanksAboveTin() == false)

-- Replay unchanged list updates and a brief empty result while a long list is visible.
if UI.showUnlearned:GetChecked() then UI.showUnlearned:Click() end
addon.Open(197); harness.Advance(2)
UI.recipeButtons[2]:Click()
local selectedID, rowCount, height = addon.state.selected, #UI.rows, UI.frame:GetHeight()
local scaleWrites, heightWrites, backdropWrites, anchorClears = 0, 0, 0, 0
local setScale, setHeight = UI.frame.SetScale, UI.frame.SetHeight
UI.frame.SetScale = function(self, value) scaleWrites = scaleWrites + 1; setScale(self, value) end
UI.frame.SetHeight = function(self, value) heightWrites = heightWrites + 1; setHeight(self, value) end
for _, frame in ipairs(harness.frames) do
    if frame.Active then
        local setBackdrop = frame.SetBackdrop
        frame.SetBackdrop = function(self, value) backdropWrites = backdropWrites + 1; setBackdrop(self, value) end
    end
end
local firstButton = UI.recipeButtons[1]
local clear = firstButton.ClearAllPoints
firstButton.ClearAllPoints = function(self) anchorClears = anchorClears + 1; clear(self) end
for update = 1, 8 do
    harness.Event("TRADE_SKILL_LIST_UPDATE"); harness.Advance(0.25)
end
harness.Check("Eight identical live refreshes preserve the window geometry, selection artwork and tile anchors",
    scaleWrites == 0 and heightWrites == 0 and backdropWrites == 0 and anchorClears == 0 and addon.state.selected == selectedID)
UI.list:Run("OnMouseWheel", -1); UI.list:Run("OnMouseWheel", 1)
harness.Check("Scrolling moves the tiles without resizing or rescaling the window", anchorClears > 0 and scaleWrites == 0 and heightWrites == 0)
local getRecipes = C_TradeSkillUI.GetAllRecipeIDs
C_TradeSkillUI.GetAllRecipeIDs = function() return {} end
harness.Event("TRADE_SKILL_LIST_UPDATE"); harness.Advance(0.2)
harness.Check("A transient empty result keeps the visible window and the player's selection steady",
    #UI.rows == rowCount and addon.state.selected == selectedID and UI.frame:GetHeight() == height)
C_TradeSkillUI.GetAllRecipeIDs = getRecipes
harness.Advance(0.4)
harness.Check("Recipe data can return without a second client event or a window resize",
    #UI.rows == rowCount and addon.state.selected == selectedID and scaleWrites == 0 and heightWrites == 0)
C_TradeSkillUI.GetAllRecipeIDs = function() return {} end
harness.Event("TRADE_SKILL_LIST_UPDATE"); harness.Advance(1)
harness.Check("A confirmed empty profession clears the list and releases the old selection", #UI.rows == 0 and addon.state.selected == nil)
C_TradeSkillUI.GetAllRecipeIDs = getRecipes
