-- Compare the cash needed to produce real smelting recipes using the recipe list, bags and quantity controls.
local harness, addon = Harness, ProfessionKitAddon
local UI, money = addon.UI, addon.Model.Money
local function ButtonFor(id)
    for _, button in ipairs(UI.recipeButtons) do
        if button:IsVisible() and button.recipe.id == id then return button end
    end
    error("Missing smelting recipe " .. id)
end
local function RefreshBags()
    harness.Event("BAG_UPDATE_DELAYED")
    harness.Advance(0.3)
end
harness.inventory[2770], harness.inventory[2771] = 3, 0
harness.inventory[2840], harness.inventory[3576] = 2, 0
harness.prices[2770], harness.prices[2771] = nil, 95
harness.prices[2840], harness.prices[3576], harness.prices[2841] = 68, 130, 115
addon.Open(186); harness.Advance(1)
UI.search:SetText("Smelt")
UI.marginSort:Click()
ButtonFor(2659):Click()
UI.quantity:SetText("3")
local bronze = UI.selectedRecipe
harness.Check("Bronze shows a per-craft margin on its tile and missing reagents for three crafts in details",
    bronze.marginPerCraft == 89 and bronze.purchasesPerCraft == 130
    and ButtonFor(2659).rankValue:GetText() == money(89) .. " w/ bag mats"
    and ButtonFor(2659).rankDetail:IsShown() and ButtonFor(2659).rankDetail:GetText() == money(21) .. " w/ AH mats" and not UI.batchTotals:IsShown()
    and UI.materialRows[1].buyCount:GetText() == "Buy 1" and UI.materialRows[2].buyCount:GetText() == "Buy 3"
    and UI.materialRows[1].name:GetText():find("2/3", 1, true) and not UI.create.enabled)
harness.Check("Margin sort compares zero-quantity recipes by their cash margin", UI.rows[2].id == 2659 and UI.rows[3].id == 3304
    and ButtonFor(2659).rankValue:GetText():find(money(89), 1, true))
harness.Check("Owning other recipes' reagents leaves only the w/ AH mats line on Tin", ButtonFor(3304).rankValue:GetText() == ""
    and ButtonFor(3304).rankDetail:IsShown() and ButtonFor(3304).rankDetail:GetText() == money(29) .. " w/ AH mats")
harness.Snapshot("smelting-margin")
harness.inventory[2771] = 1
RefreshBags()
harness.Check("One Tin craft outranks three Copper crafts by per-craft margin, with no purchase cost for owned reagents",
    UI.rows[1].id == 3304 and UI.rows[1].rankValue == 124 and ButtonFor(3304).rankValue:GetText() == money(124) .. " w/ bag mats"
    and ButtonFor(2657).rankValue:GetText() == money(65) .. " w/ bag mats" and ButtonFor(2657).rankDetail:GetText() == "? w/ AH mats"
    and ButtonFor(2657).recipe.available == 3 and ButtonFor(2657).recipe.purchasesPerCraft == 0)
harness.prices[2841] = 200
RefreshBags()
UI.showUnlearned:Click()
harness.Check("With Unlearned on, Margin puts Bronze first after paying for its missing Tin Bar", UI.rows[1].id == 2659 and UI.rows[1].available == 0
    and UI.rows[1].marginPerCraft == 250 and UI.rows[2].id == 3304 and UI.rows[2].available > 0)
UI.showUnlearned:Click()
harness.prices[2841] = 20
RefreshBags()
harness.Check("Negative cash margin is visible with its sign", ButtonFor(2659).recipe.marginPerCraft == -92 and ButtonFor(2659).rankValue:GetText():find(money(-92), 1, true))
harness.prices[3576] = nil
RefreshBags()
harness.Check("A missing quote for an unowned reagent produces an unknown margin", UI.selectedRecipe.marginPerCraft == nil and ButtonFor(2659).rankValue:GetText() == "? w/ bag mats" and ButtonFor(2659).rankDetail:GetText() == "? w/ AH mats")
harness.inventory[3576] = 3
RefreshBags()
harness.Check("Adding the unpriced material to bags restores the estimate immediately", UI.selectedRecipe.marginPerCraft == 38 and UI.selectedRecipe.purchasesPerCraft == 0)
harness.prices[2841] = nil
RefreshBags()
harness.Check("Missing auction data keeps the batch vendor total and required reagent count visible",
    UI.batchTotals:IsVisible() and UI.batchTotals.vendor:GetText() == money(200) and UI.batchTotals.auction:GetText() == "?"
    and UI.materialRows[1].buyCount:GetText() == "Buy 1")
harness.prices[2841] = 115
local slots = harness.recipes[2659].schematic.reagentSlotSchematics
slots[3] = {required = true, reagentType = Enum.CraftingReagentType.Basic, quantityRequired = 2, reagents = {{itemID = 2840}}}
RefreshBags()
harness.Check("Repeated reagent slots share one inventory count", UI.selectedRecipe.available == 0 and #UI.selectedRecipe.reagents == 2
    and UI.selectedRecipe.purchasesPerCraft == 68 and UI.selectedRecipe.marginPerCraft == 151)
-- Browse the saved book after leaving Mining, with an older slot snapshot and a changed bag count.
addon.Open(197); harness.Advance(1)
local savedBronze
for _, recipe in ipairs(ProfessionKitRecipeBook[186]) do if recipe.id == 2659 then savedBronze = recipe end end
savedBronze.knownReagents = nil
local schematic = harness.recipes[2659].schematic
harness.recipes[2659].schematic = nil
harness.inventory[2840] = 1
addon.Client.Browse(186)
local savedMargin, savedPurchases = addon.Model.CraftMargin(savedBronze, 1, addon.Client.AuctionCutPercent())
harness.Check("Browsing a legacy recipe book uses today's bag counts for its known inputs", savedMargin == 83 and savedPurchases == 136 and harness.current == 197)
harness.recipes[2659].schematic = schematic
harness.inventory[2840] = 2
addon.Open(186); harness.Advance(1)
harness.recipes[2659].info.learned = false
harness.Event("TRADE_SKILL_LIST_UPDATE"); harness.Advance(0.3)
UI.showUnlearned:Click()
UI.search:SetText("Smelt Bronze")
harness.Check("Unlearned smelting uses the available schematic and previews one craft", UI.selectedRecipe.learned == false
    and UI.selectedRecipe.marginPerCraft == 151 and not UI.batchTotals:IsShown())
harness.inventory[2840] = 3
harness.prices[3576] = 130
RefreshBags()
harness.Check("With all materials owned the tile margin shows sale proceeds and the output row shows gross value",
    UI.selectedRecipe.marginPerCraft == 219 and ButtonFor(2659).rankValue:GetText() == money(219) .. " w/ bag mats"
    and ButtonFor(2659).rankDetail:GetText() == money(-115) .. " w/ AH mats"
    and UI.outputRow.auction:GetText() == money(230))
harness.recipes[2659].schematic.reagentSlotSchematics = {}
addon.Refresh()
harness.Check("An unlearned schematic with a priced product and empty inputs shows unknown purchases and margin",
    UI.selectedRecipe.auctionTotal == 230 and UI.selectedRecipe.purchasesPerCraft == nil and UI.selectedRecipe.marginPerCraft == nil
    and ButtonFor(2659).rankValue:GetText() == "" and ButtonFor(2659).rankDetail:GetText() == "? w/ AH mats")
harness.recipes[2659].schematic = nil
addon.Refresh()
harness.Check("An unlearned catalog product without a schematic keeps unknown costs", UI.selectedRecipe.auctionTotal == 230
    and UI.selectedRecipe.marginPerCraft == nil and UI.selectedRecipe.purchasesPerCraft == nil)
harness.Event("PLAYER_LOGOUT")
harness.Check("The Margin sort is saved for the next session", ProfessionKitDB.sort == "margin")
