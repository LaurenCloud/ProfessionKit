local harness, addon = Harness, ProfessionKitAddon
local UI = addon.UI
local function Check(...) harness.Check(...) end
local function Select(recipeID)
    addon.state.selected = recipeID
    UI.RefreshList()
end

harness.Event("ADDON_LOADED", "ProfessionKit")
Check("Original-window replacement is enabled by default", ProfessionKitDB.replaceNative == true)
addon.Open(197)
Check("Loading window cannot craft", not UI.create.enabled)
harness.Advance(1)
Check("Opens Tailoring after delayed data", UI.frame:IsShown() and addon.state.professionID == 197 and #addon.state.recipes == 13)
Check("Custom window preserves live trade-skill session", harness.ready and harness.closeCount == 0 and not ProfessionsFrame:IsShown())
Check("Five professions survive nil GetProfessions slots", #addon.Client.Professions() == 5)
Check("Profession tabs show current level and the open Tailoring header includes its cap",
    UI.professionButtons[1].rank:GetText() == "Level 65" and UI.professionButtons[2].rank:GetText() == "Level 55"
    and UI.rank:GetText() == "Level 55 / 150" and UI.rank:GetUnboundedStringWidth() <= UI.rank:GetWidth())
Check("Skill-ups considers craftable batch size", UI.rows[1].name == "Heavy Linen Gloves" and UI.rows[1].skillEstimate == 12)
Check("Gray recipes have no skill-up score", addon.Client.Recipe(2963).skillEstimate == 0)
harness.Snapshot("tailoring-skill-ups")
Check("Recipe list fits the screen without scaling the text down", UI.frame.scale == 1 and UI.frame:GetHeight() <= UIParent:GetHeight() - 60)

UI.priceSort:Click()
Check("Prices considers batch rather than highest unit price", UI.rows[1].name == "Heavy Linen Gloves" and UI.rows[1].batchPrice == 4200)
Check("Unknown price stays unknown and sorts last", UI.rows[#UI.rows].name == "Blue Linen Shirt" and UI.rows[#UI.rows].batchPrice == nil)
harness.Snapshot("tailoring-prices")
UI.search:SetText("bag")
Check("Search filters by name and category", #UI.rows == 1 and UI.rows[1].name == "Linen Bag")
UI.search:SetText("not a recipe")
Check("No-match search clears selection and disables crafting", #UI.rows == 0 and not UI.create.enabled and not UI.createAll.enabled)
UI.search:SetText("")
local selectedBeforeScroll = UI.selectedRecipe.id
local firstButton = UI.recipeButtons[1]
local firstTop = select(5, firstButton:GetPoint())
UI.list:Run("OnMouseWheel", -1)
Check("One wheel notch moves 24 units and leaves the first tile partly visible", UI.recipeScrollOffset == 24
    and firstButton.recipe.id == UI.rows[1].id and select(5, firstButton:GetPoint()) == firstTop + 24)
addon.Refresh()
Check("Refreshing the list keeps the partial scroll and selection", UI.recipeScrollOffset == 24 and UI.selectedRecipe.id == selectedBeforeScroll)
UI.list:Run("OnMouseWheel", -2)
Check("Consecutive notches accumulate up to the last visible row", UI.recipeScrollOffset == math.min(72, UI.recipeScrollBar.maximumOffset))
UI.list:Run("OnMouseWheel", 3)
Check("Reversing the wheel returns to the original position", UI.recipeScrollOffset == 0 and select(5, firstButton:GetPoint()) == firstTop)
UI.list:Run("OnMouseWheel", -100)
Check("Long recipe list scrolls to the final result", UI.recipeButtons[UI.visibleRecipeCount].recipe == UI.rows[#UI.rows])
UI.list:Run("OnMouseWheel", 100)

Select(3755)
harness.Event("MERCHANT_SHOW"); harness.Advance(0.2)
Check("Observed vendor buying price is distinct from sale value", addon.Client.Item(2320).vendorBuy == 10 and addon.Client.Item(2320).vendorSell == 2)
UI.quantity:SetText("1.5")
Check("Fractional craft quantity rejected", not UI.create.enabled)
UI.quantity:SetText("5")
Check("Excess craft quantity rejected", not UI.create.enabled)
UI.quantity:SetText("2")
UI.create:Click()
Check("Create issues one explicit recipe-and-count call", #harness.crafts == 1 and harness.crafts[1].id == 3755 and harness.crafts[1].count == 2)
UI.createAll:Click()
Check("Crafting prevents overlapping batch clicks", #harness.crafts == 1 and not UI.create.enabled and not UI.createAll.enabled)
harness.casting = false
for index = 1, 2 do harness.CompleteCraft(3755) end
harness.Event("UPDATE_TRADESKILL_CAST_STOPPED"); harness.Advance(0.2)
Check("End of batch re-enables controls", UI.create.enabled and not addon.state.crafting)

local originalThreadCount = harness.inventory[2320]
harness.inventory[2320] = 0
-- Deliberately click before the bag-update event: the click must re-read inventory.
UI.create:Click()
Check("Stale displayed inventory cannot trigger a craft", #harness.crafts == 1 and not UI.create.enabled)
Check("Recipes missing thread stay in the list", #UI.rows == 13)
harness.inventory[2320] = originalThreadCount
harness.Event("BAG_UPDATE_DELAYED"); harness.Advance(0.2)
Select(3755)
harness.combat = true; harness.Event("PLAYER_REGEN_DISABLED"); harness.Advance(0.2)
Check("Combat disables craft controls", not UI.create.enabled and not UI.createAll.enabled)
harness.combat = false; harness.Event("PLAYER_REGEN_ENABLED"); harness.Advance(0.2)
harness.rejectCraft = true; UI.create:Click()
Check("An unconfirmed client rejection keeps Create disabled while waiting for a cast", addon.state.crafting and not UI.create.enabled)
harness.Advance(3.2)
Check("Rejected client craft unlocks controls and retains the client message after timeout", not addon.state.crafting and UI.create.enabled
    and UI.recipeStatus:GetText() == "Client rejected this craft")
harness.rejectCraft = false

harness.showNativeBeforeReady = true
UI.professionButtons[1]:Click()
Check("Profession switch immediately clears stale recipe and buttons", addon.state.professionID == 186 and #addon.state.recipes == 0 and not UI.create.enabled)
harness.Advance(0)
Check("Native window stays hidden before profession data is ready", not ProfessionsFrame:IsShown() and not harness.ready and harness.visibleNativeShows == 0)
harness.Advance(1)
harness.showNativeBeforeReady = false
Check("Mining contains only mining recipes", #addon.state.recipes == 3 and addon.state.recipes[1].id == 2657)
Select(2657)
Check("Skill estimate cannot exceed gray threshold", UI.selectedRecipe.skillEstimate == 5)
harness.recipes[2657].requirements[1].met = false
for _, frame in ipairs(harness.frames) do if frame.scripts.OnUpdate then frame:Run("OnUpdate", 1.1) end end
Check("Walking away from forge disables crafting", not UI.create.enabled)
Check("Missing forge replaces crafting controls once", not UI.create:IsShown() and not UI.createAll:IsShown() and UI.requirements:IsShown() and UI.requirements:GetText() == "Requires: Forge" and UI.recipeStatus:GetText() == "")
Check("Forge requirement is centered across the detail panel", UI.requirements.justify == "CENTER"
    and 2 * select(4, UI.requirements:GetPoint()) + UI.requirements:GetWidth() == UI.detail:GetWidth())
harness.Snapshot("mining-away-from-forge")
harness.recipes[2657].requirements[1].met = true
harness.inventory[3576] = 4
harness.Event("BAG_UPDATE_DELAYED"); harness.Advance(0.2)
Select(2659)
Check("Returning to forge restores crafting controls", UI.create:IsShown() and UI.createAll:IsShown() and not UI.requirements:IsShown())
Check("Prices includes multiple outputs per craft", UI.selectedRecipe.available == 4 and UI.selectedRecipe.auctionTotal == 230 and UI.selectedRecipe.batchPrice == 920)
Check("Four available Bronze crafts total eight bars in each output column", UI.outputRow.name:GetText() == "2  Bronze Bar"
    and UI.outputRow.auction:GetText() == addon.Model.Money(230) and UI.batchTotals:IsVisible()
    and UI.batchTotals.vendor:GetText() == addon.Model.Money(400) and UI.batchTotals.auction:GetText() == addon.Model.Money(920))
harness.Snapshot("mining-batch-auction")
UI.quantity:SetText("1"); UI.createAll:Click()
Check("Create all uses freshly available count", #harness.crafts == 2 and harness.crafts[2].count == 4)
for remaining = 3, 0, -1 do
    harness.inventory[3576] = remaining
    harness.Event("BAG_UPDATE_DELAYED"); harness.Advance(0.2)
    if remaining == 2 then
        Select(3304)
        Check("Browsing Smelt Tin shows the value of its own eight crafts", UI.batchTotals:IsVisible()
            and UI.batchTotals.vendor:GetText() == addon.Model.Money(280) and UI.batchTotals.auction:GetText() == addon.Model.Money(1040))
        Select(2659)
    end
    Check("Bronze keeps its starting Total with " .. remaining .. " crafts left in bags", UI.selectedRecipe.available == remaining and UI.batchTotals:IsVisible()
        and UI.batchTotals.vendor:GetText() == addon.Model.Money(400) and UI.batchTotals.auction:GetText() == addon.Model.Money(920))
    harness.CompleteCraft(2659)
end
harness.casting = false; harness.Event("UPDATE_TRADESKILL_CAST_STOPPED"); harness.Advance(0.2)
Check("The finished Bronze batch hides Total with no materials left", UI.selectedRecipe.id == 2659 and not UI.batchTotals:IsVisible())
harness.inventory[3576] = 4
harness.Event("BAG_UPDATE_DELAYED"); harness.Advance(0.2)
Select(2657)
Check("Vanilla professions does not paint during profession switches", harness.visibleNativeShows == 0)
Check("Single material compacts viewport and hides scrollbar", UI.materialScroll:GetHeight() == UI.materialRows[1]:GetHeight() and not UI.materialScroll.ScrollBar:IsShown())
harness.Check("Single-line skillup rows use native difficulty art", UI.recipeButtons[1].skillIcon.atlas ~= nil)
harness.Snapshot("mining")

-- A recipe with more than four materials keeps the flow compact and enables its scrollbar.
local originalSlots = harness.recipes[2657].schematic.reagentSlotSchematics
harness.recipes[2657].schematic.reagentSlotSchematics = {}
for index, itemID in ipairs({2770, 2771, 2840, 3576, 2841, 2589}) do
    harness.recipes[2657].schematic.reagentSlotSchematics[index] = {required = true, reagentType = 1, quantityRequired = 1, reagents = {{itemID = itemID}}}
end
addon.Refresh()
local function GapBetweenRows(first, second)
    return select(5, first:GetPoint()) - first:GetHeight() - select(5, second:GetPoint())
end
local recipeGap = GapBetweenRows(UI.recipeButtons[1], UI.recipeButtons[2])
Check("Ingredient rows match the six-unit recipe gap", recipeGap == 6 and GapBetweenRows(UI.materialRows[1], UI.materialRows[2]) == recipeGap)
local ingredientHeight = UI.materialRows[1]:GetHeight()
Check("Four ingredient rows fit the viewport and all six fit the scroll content", UI.materialScroll:GetHeight() == 4 * ingredientHeight + 3 * 6
    and UI.materialContent:GetHeight() == 6 * ingredientHeight + 5 * 6 and UI.materialScroll.ScrollBar:IsShown())
harness.recipes[2657].schematic.reagentSlotSchematics = originalSlots
addon.Refresh()

Check("Vanilla professions label leaves room for the back arrow and button edges", UI.native.label:GetText() == "Vanilla professions" and UI.native.label:GetUnboundedStringWidth() + 40 <= UI.native:GetWidth())
UI.native:Click()
Check("Vanilla professions fallback preserves active profession", not UI.frame:IsShown() and ProfessionsFrame:IsShown() and harness.ready and harness.closeCount == 0)
Check("Vanilla professions fallback restores its opacity", ProfessionsFrame:GetAlpha() == 1 and harness.visibleNativeShows == 1)
addon.Open(197); harness.Advance(1)
UI.frame:Hide(); harness.Advance(1)
Check("Closing custom window closes session once without reopening", not UI.frame:IsShown() and not harness.ready and harness.closeCount == 1)
addon.Open(197)
UI.frame:Hide(); harness.Advance(4)
Check("Closing during delayed load cancels pending adoption", not UI.frame:IsShown())

addon.Open(197); harness.Advance(1)
local newOutputID = 940238
harness.recipes[3755].schematic.outputItemID = newOutputID
harness.items[newOutputID] = {name = "Uncached bag", sell = 10, uncached = true}
harness.prices[newOutputID] = 600
Select(3755); addon.Refresh()
Check("A never-seen item requests data and leaves prices unknown", harness.lastItemRequested == newOutputID and UI.selectedRecipe.auction == nil)
harness.items[newOutputID].uncached = false; harness.Event("ITEM_DATA_LOAD_RESULT", newOutputID); harness.Advance(0.2)
Check("Item-data arrival fills missing prices", UI.selectedRecipe.auction == 600 and UI.outputRow.auction:GetText() == addon.Model.Money(600))
local auctionator = Auctionator
harness.recipes[3755].schematic.outputItemID = 4238
Auctionator = nil; addon.Refresh()
Check("Addon functions without Auctionator", #UI.rows == 13 and UI.selectedRecipe.auction == nil and UI.create.enabled)
Check("Missing ingredient and output auction prices show a question mark", UI.materialRows[1].auction:GetText() == "?" and UI.outputRow.auction:GetText() == "?")
Auctionator = auctionator
harness.items[4238].bound = true; addon.Refresh()
Check("Soulbound output has no auction value", UI.selectedRecipe.auction == nil and UI.outputRow.auction:GetText() == "Soulbound")
harness.items[4238].bound = false
harness.recipes[3755].schematic.reagentSlotSchematics[1].reagents[2] = {itemID = 2997}
addon.Refresh()
Check("Unsupported choice-of-reagent recipe routes to original window", UI.selectedRecipe.unsupported and not UI.create.enabled)
harness.recipes[3755].schematic.reagentSlotSchematics[1].reagents[2] = nil
addon.Refresh()
SlashCmdList.PROFESSIONKIT("report")
Check("Diagnostic stores inspectable recipe and session data", ProfessionKitDB.diagnostic.recipeCount == 13 and ProfessionKitDB.diagnostic.liveProfessionID == 197)
harness.Event("PLAYER_LOGOUT")
Check("Sort preference persists", ProfessionKitDB.sort == "auction")

-- Exercise a short Mining list and two-profession layout.
GetProfessions = function() return 1, nil, nil, nil, 3 end
harness.professions[1].rank, harness.professions[1].maximum = 41, 75
harness.inventory[2770] = 6
harness.recipes[2657].info.relativeDifficulty = 1
harness.recipes[2659], harness.recipes[3304] = nil, nil
harness.Item(279960, "Lodestone", 0, 0, nil)
harness.Item(2835, "Rough Stone", 2, 0, 3)
harness.Recipe(1230161, 186, "Lodestone", 279960, 3, 1, 1, {{2835, 1}, {2840, 1}}, 2717)
harness.inventory[2771] = 0
addon.state.sort = "skill"
addon.Open(186); harness.Advance(1)
local recipeButton, materialRow = UI.recipeButtons[1], UI.materialRows[1]
local _, _, _, iconInset = recipeButton.icon:GetPoint()
local _, _, _, materialInset = materialRow.icon:GetPoint()
Check("Recipe tiles reserve an inset around the craft wheel and material padding stays balanced",
    iconInset - (UI.craftWheel:GetWidth() - recipeButton.icon:GetWidth()) / 2 == 6 and materialInset == 8 and materialInset == (materialRow:GetHeight() - materialRow.icon:GetHeight()) / 2)
Check("Short Mining list shows the selected skill gain beside the recipe", recipeButton.count:GetText() == "[6]" and recipeButton.name:GetText() == "Smelt Copper" and recipeButton.rankValue:GetText() == "Est. 3 skill-ups")
harness.inventory[2770] = 9
addon.Refresh()
Check("Displayed skillups round down while ranking preserves fractions", recipeButton.count:GetText() == "[9]" and recipeButton.rankValue:GetText() == "Est. 4 skill-ups" and UI.rows[1].skillEstimate == 4.5)
harness.inventory[2770] = 6
addon.Refresh()
harness.Snapshot("mining-short-list")

local launcher = addon.launcher
local anchor, parent, relativeAnchor, initialX, initialY = launcher:GetPoint()
Check("Field Kit starts attached to the upper-left minimap rim", anchor == "CENTER" and parent == Minimap and relativeAnchor == "CENTER"
    and initialX < 0 and initialY > 0 and math.abs(math.sqrt(initialX ^ 2 + initialY ^ 2) - 75) < 0.01)
local centerX, centerY = Minimap:GetCenter()
local scale = Minimap:GetEffectiveScale()
harness.cursorX, harness.cursorY = (centerX + 100) * scale, centerY * scale
launcher:Run("OnMouseDown", "LeftButton")
launcher:Run("OnDragStart")
harness.cursorX, harness.cursorY = centerX * scale, (centerY - 100) * scale
launcher:Run("OnUpdate")
launcher:Run("OnDragStop")
local wasShown = UI.frame:IsShown()
launcher:Run("OnClick", "LeftButton")
Check("Dragging follows the scaled cursor and releases without toggling professions", math.abs(ProfessionKitDB.minimapAngle + 90) < 0.01
    and launcher:GetScript("OnUpdate") == nil and UI.frame:IsShown() == wasShown)
Minimap:SetHeight(180)
local _, _, _, resizedX, resizedY = launcher:GetPoint()
Check("Launcher follows a resized minimap rim", math.abs(resizedX) < 0.01 and math.abs(resizedY + 95) < 0.01)

-- Live-state summaries for the inspectable report.
harness.result = {checks = harness.checks, crafts = harness.crafts, diagnostic = ProfessionKitDB.diagnostic,
    scope = "Complete addon executed under Lua 5.1 with simulated game frames, events, recipes, inventory and auction data. No game files or character inventory modified."}
