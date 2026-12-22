-- Exercise ranking controls and the crowded Engineering list through the full UI.
local harness, addon = Harness, ProfessionKitAddon
local UI = addon.UI
local function ButtonFor(recipeID)
    for _, button in ipairs(UI.recipeButtons) do
        if button:IsShown() and button.recipe.id == recipeID then return button end
    end
    error("Recipe is not visible: " .. recipeID)
end
local function Position(frame)
    local _, _, _, horizontal, vertical = frame:GetPoint()
    return horizontal, vertical
end

harness.Event("ADDON_LOADED", "ProfessionKit")
harness.inventory[2770], harness.inventory[2771] = 40, 2
harness.recipes[2657].info.relativeDifficulty = 1
addon.Open(186); harness.Advance(1)
for _, button in ipairs({UI.skillSort, UI.priceSort, UI.marginSort}) do
    harness.Check(button.label:GetText() .. " fits on one line at the larger sort font size", button.label.fontSize == 12
        and button.label:GetUnboundedStringWidth() <= button.label:GetWidth())
end
local marginLeft, marginTop = Position(UI.marginSort)
local unlearnedLeft, unlearnedTop = Position(UI.showUnlearned)
harness.Check("Unlearned is centered on the sort row with space after Margin", marginLeft + UI.marginSort:GetWidth() < unlearnedLeft
    and marginTop - UI.marginSort:GetHeight() / 2 == unlearnedTop - UI.showUnlearned:GetHeight() / 2)
harness.Check("Skill-ups shows the capped gain for forty crafts and leaves unavailable Bronze blank",
    #UI.rows == 3 and UI.rows[1].id == 2657 and UI.rows[1].rankValue == 5 and ButtonFor(2657).rankValue:GetText() == "Est. 5 skill-ups"
    and ButtonFor(2659).count:GetText() == "[0]" and ButtonFor(2659).rankValue:GetText() == "")
UI.priceSort:Click()
harness.Check("Sale value shows one craft for Bronze and both one craft and the full batch for Copper",
    UI.rows[1].id == 2657 and UI.rows[1].batchPrice == 2720 and ButtonFor(2657).rankValue:GetText() == addon.Model.Money(68) .. " / craft"
    and ButtonFor(2657).rankDetail:IsShown() and ButtonFor(2657).rankDetail:GetText() == addon.Model.Money(2720) .. " craftable"
    and UI.rows[2].id == 3304 and ButtonFor(2659).rankValue:GetText() == addon.Model.Money(230) .. " / craft" and not ButtonFor(2659).rankDetail:IsShown())
harness.Check("Copper's vendor and AH totals share the output columns and fit above the crafting controls",
    UI.batchTotals:IsVisible() and UI.batchTotals.vendor:GetText() == addon.Model.Money(400) and UI.batchTotals.auction:GetText() == addon.Model.Money(2720)
    and Position(UI.batchTotals) + Position(UI.batchTotals.vendor) == Position(UI.vendorHeading)
    and UI.batchTotals.label.justify == "RIGHT" and Position(UI.batchTotals.label) + UI.batchTotals.label:GetWidth() + 6 == Position(UI.batchTotals.vendor)
    and Position(UI.batchTotals) + Position(UI.batchTotals.auction) == Position(UI.auctionHeading)
    and select(2, Position(UI.outputRow)) - UI.outputRow:GetHeight() > select(2, Position(UI.batchTotals))
    and select(2, Position(UI.batchTotals)) - UI.batchTotals:GetHeight() - select(2, Position(UI.create)) == 22
    and UI.detailContentHeight + select(2, Position(UI.create)) - UI.create:GetHeight() == 8 and not UI.recipeStatus:IsShown())

UI.quantity:SetText("10")
harness.Snapshot("create-quantity")
harness.Check("Create mirrors the entered quantity independently of Create all",
    UI.create.label:GetText() == "Create [10]" and UI.createAll.label:GetText() == "Create all [40]")
UI.plus:Click()
harness.Check("The plus button updates the Create count", UI.create.label:GetText() == "Create [11]")
UI.minus:Click()
harness.Check("The minus button updates the Create count", UI.create.label:GetText() == "Create [10]")
UI.quantity:SetText("99999")
harness.Check("The five-digit quantity fits and an excessive amount stays disabled",
    UI.create.label:GetText() == "Create [99999]" and UI.create.label:GetUnboundedStringWidth() <= UI.create.label:GetWidth() and not UI.create:IsEnabled())
UI.quantity:SetText("")
harness.Check("Empty quantity does not advertise a craft", UI.create.label:GetText() == "Create" and not UI.create:IsEnabled())
UI.quantity:SetText("1")

-- Reproduce the user's five Engineering rows, including unavailable and unpriced recipes.
ButtonFor(2657):Click()
UI.pinRecipe:Click()
harness.professions[2] = {name = "Engineering", id = 202, rank = 75, maximum = 75}
harness.Item(2835, "Rough Stone", 2, 10, 3)
harness.Item(2840, "Copper Bar", 10, 0, 109)
harness.Item(4357, "Rough Blasting Powder", 4, 0, 20)
harness.Item(4359, "Handful of Copper Bolts", 12, 0, 245)
harness.Item(4360, "Rough Copper Bomb", 10, 0, 60)
harness.Item(8067, "Crafted Light Shot", 0, 0, nil)
harness.Item(4358, "Rough Dynamite", 0, 0, nil)
harness.Recipe(3918, 202, "Rough Blasting Powder", 4357, 3, 30, 1, {{2835, 1}}, 3)
harness.Recipe(3922, 202, "Handful of Copper Bolts", 4359, 3, 60, 1, {{2840, 1}}, 3)
harness.Recipe(3923, 202, "Rough Copper Bomb", 4360, 3, 75, 1, {{2840, 1}}, 3)
harness.Recipe(3920, 202, "Crafted Light Shot", 8067, 3, 45, 200, {{2840, 1}}, 3)
harness.Recipe(3919, 202, "Rough Dynamite", 4358, 3, 60, 1, {{2840, 1}}, 3)
addon.Open(202); harness.Advance(1)
ButtonFor(3922):Click()
UI.quantity:SetText("4")
harness.Event("BAG_UPDATE_DELAYED"); harness.Advance(0.3)
ButtonFor(3922):Click()
harness.Check("Refreshing and reselecting Copper Bolts keeps the entered quantity", UI.quantity:GetText() == "4"
    and UI.materialRows[1].name:GetText():find("/4  Copper Bar", 1, true))
ButtonFor(3923):Click()
harness.Check("Switching to Rough Copper Bomb resets the quantity and materials to one craft", UI.quantity:GetText() == "1"
    and UI.materialRows[1].name:GetText():find("/1  Copper Bar", 1, true))
ButtonFor(3922):Click()
harness.Check("Returning to Copper Bolts starts at one craft", UI.quantity:GetText() == "1")
local bomb = ButtonFor(3923)
local countLeft, countVertical = Position(bomb.count)
local iconLeft = Position(bomb.icon)
local nameLeft, nameVertical = Position(bomb.name)
local valueLeft, valueVertical = Position(bomb.rankValue)
local wheelSize = UI.craftWheel:GetWidth()
local wheelLeft = iconLeft - (wheelSize - bomb.icon:GetWidth()) / 2
harness.Check("Gray recipes place the dash between the craft wheel and the count", bomb.skillSymbol:IsShown()
    and Position(bomb.skillSymbol) - wheelLeft - wheelSize == 1 and countLeft == Position(bomb.skillSymbol) + bomb.skillSymbol:GetWidth() + 1)
harness.Check("Short ledger rows fit the icon, name and active value on one line", countVertical == nameVertical
    and valueVertical == nameVertical and nameLeft + bomb.name:GetWidth() + 6 <= valueLeft and bomb:GetHeight() == 48)
harness.Check("Recipe, reagent and output rows show 32-unit icons and the selected recipe has a 48-unit icon",
    bomb.icon:GetWidth() == 32 and UI.materialRows[1].icon:GetWidth() == 32 and UI.outputRow.icon:GetWidth() == 32 and UI.outputIcon:GetWidth() == 48)
harness.Check("The centered wheel clears the border and the value aligns with the column heading", wheelLeft == 6
    and bomb:GetHeight() / 2 - nameVertical - wheelSize / 2 == 4
    and Position(bomb) + valueLeft + bomb.rankValue:GetWidth() == Position(UI.rankHeading) + UI.rankHeading:GetWidth())
local allNamesFit, allPricesFit, allCountsFit = true, true, true
for _, button in ipairs(UI.recipeButtons) do
    if button:IsShown() then
        allNamesFit = allNamesFit and button.name:GetHeight() >= button.name:GetStringHeight()
        allPricesFit = allPricesFit and button.rankValue:GetWidth() >= button.rankValue:GetUnboundedStringWidth()
            and (not button.rankDetail:IsShown() or button.rankDetail:GetWidth() >= button.rankDetail:GetUnboundedStringWidth())
        allCountsFit = allCountsFit and button.count:GetWidth() >= button.count:GetUnboundedStringWidth() + 2
    end
end
harness.Check("Every name, quantity and sale price fits in the Engineering fixture", allNamesFit and allPricesFit and allCountsFit)
local selectedButton = ButtonFor(3922)
local listLeft = Position(UI.list)
local selectedLeft = Position(selectedButton)
local detailLeft = Position(UI.detail)
harness.Check("Selected recipe tab reaches the detail panel using the shared connector", listLeft + selectedLeft + selectedButton:GetWidth() == detailLeft
    and selectedButton.connector:IsVisible() and selectedButton.connector:GetWidth() == UI.professionButtons[2].connector:GetWidth())
harness.Check("Only the selected visible recipe gets a connector", not bomb.connector:IsVisible())
harness.Snapshot("engineering-prices")
harness.Check("The active sort header uses pure white", UI.rankHeading.textColor[1] == 1 and UI.rankHeading.textColor[2] == 1 and UI.rankHeading.textColor[3] == 1)
local placeholderAnchor, searchField, searchAnchor, placeholderLeft, placeholderVertical = UI.searchPlaceholder:GetPoint()
harness.Check("The search placeholder starts at the input's left edge and vertical center", UI.searchPlaceholder:IsVisible()
    and placeholderAnchor == "LEFT" and searchField == UI.search and searchAnchor == "LEFT" and placeholderLeft == 0 and placeholderVertical == 0)
UI.search:SetText("copper")
harness.Check("Typing hides the search placeholder", not UI.searchPlaceholder:IsShown())
UI.search:SetText("")
local canMake = UI.recipeHeadings["Recipes/Can make"]
local needsMaterials = UI.recipeHeadings["Recipes/Needs materials"]
harness.Check("The sale ledger keeps short headings and gives each recipe its own native frame",
    UI.rankHeading:GetText() == "AH sale value" and canMake:IsVisible() and canMake:GetText() == "Can make"
    and needsMaterials:IsVisible() and needsMaterials:GetText() == "Needs materials"
    and bomb.backdrop.bgFile:find("UI-Background-Marble", 1, true) and selectedButton.backdrop.bgFile:find("WHITE8X8", 1, true)
    and bomb.backdrop.edgeFile == selectedButton.backdrop.edgeFile and not bomb.selectionStripe:IsShown() and selectedButton.selectionStripe:IsShown())
local lastCraftable = ButtonFor(3918)
local headingTop = -select(2, Position(needsMaterials))
local gapAbove = headingTop + select(2, Position(lastCraftable)) - lastCraftable:GetHeight()
local gapBelow = -select(2, Position(selectedButton)) - headingTop - needsMaterials:GetStringHeight()
harness.Check("Needs materials sits closer to its first recipe than to the preceding craftable row", gapAbove == 14 and gapBelow >= 0 and gapBelow < gapAbove)
harness.Check("Zero craftable shows the same one-craft value as the details", ButtonFor(3922).rankValue:GetText() == addon.Model.Money(245) .. " / craft" and UI.outputRow.auction:GetText() == addon.Model.Money(245)
    and not UI.batchTotals:IsShown())
-- A long title and multi-denomination quotes must reflow the following tile too.
local function GapAfterBomb()
    for index, recipe in ipairs(UI.rows) do
        if recipe.id == 3923 then return UI.recipeTops[index + 1] - UI.recipeTops[index] end
    end
end
local oldName, oldPrice = harness.recipes[3923].info.name, harness.prices[4360]
harness.recipes[3923].info.name = "Rough Copper Bomb with an unusually long recipe name and enough words to require at least three lines"
harness.inventory[2840] = 1
harness.prices[4360] = 1234567
addon.Refresh()
bomb = ButtonFor(3923)
local wrappedHeight = bomb:GetHeight()
harness.Check("Long recipe names wrap within their column and leave all coin denominations readable", wrappedHeight > 48
    and bomb.name:GetHeight() >= bomb.name:GetStringHeight() and bomb.name:GetHeight() <= wrappedHeight
    and Position(bomb.name) + bomb.name:GetWidth() + 6 <= Position(bomb.rankValue)
    and bomb.rankValue:GetWidth() >= bomb.rankValue:GetUnboundedStringWidth() and GapAfterBomb() == wrappedHeight + 6)
harness.inventory[2840] = 0
harness.recipes[3923].info.name, harness.prices[4360] = oldName, oldPrice
addon.Refresh()
harness.Check("The list closes the extra space when a recipe fits again", ButtonFor(3923):GetHeight() == 48 and GapAfterBomb() == 54)
harness.inventory[2840] = 1
addon.Refresh()
ButtonFor(3919):Click()
local lastButton = ButtonFor(3919)
local _, lastTop = Position(lastButton)
local _, listTop = Position(UI.list)
local _, detailTop = Position(UI.detail)
harness.Check("Detail panel extends behind a low selected tab", -detailTop + UI.detail:GetHeight() >= -listTop - lastTop + lastButton:GetHeight() and lastButton.connector:IsVisible())
harness.Check("A low selection keeps both Create buttons together beneath Total as the panel extends",
    UI.detail:GetHeight() >= UI.detailContentHeight and UI.create:GetPoint() == "TOPLEFT" and UI.createAll:GetPoint() == "TOPLEFT"
    and select(2, Position(UI.createAll)) == select(2, Position(UI.create))
    and select(2, Position(UI.batchTotals)) - UI.batchTotals:GetHeight() - select(2, Position(UI.create)) == 22)
harness.Snapshot("engineering-connected-last-recipe")
harness.inventory[2840] = 0
addon.Refresh()
ButtonFor(3922):Click()

local powder
-- Reused font strings must grow again after a shorter quantity constrained them.
for _, quantity in ipairs({0, 8, 24, 240, 2400}) do
    harness.inventory[2835] = quantity
    addon.Refresh()
    powder = ButtonFor(3918)
    harness.Check("Quantity stays complete after inventory changes to " .. quantity, powder.count:GetText() == "[" .. quantity .. "]" and powder.count:GetWidth() >= powder.count:GetUnboundedStringWidth() + 2)
end
harness.Snapshot("engineering-large-quantity")
harness.inventory[2835] = 24
harness.recipes[3918].info.relativeDifficulty, harness.recipes[3918].info.canSkillUp = 2, true
harness.recipes[3918].info.maxTrivialLevel = 100
harness.professions[2].maximum = 150
addon.Refresh()
powder = ButtonFor(3918)
local skillLeft = Position(powder.skillIcon)
countLeft = Position(powder.count)
harness.Check("Skillable recipes insert only the native skill arrow plus a one-unit gap", powder.skillIcon:IsShown() and countLeft == skillLeft + powder.skillIcon:GetWidth() + 1)
local titleVerticalBeforeSort = select(2, Position(powder.name))
UI.skillSort:Click()
powder = ButtonFor(3918)
harness.Check("Switching to Skill-ups replaces money with the estimated gain in the same column", not UI.rankHeading:IsShown() and select(2, Position(UI.recipeViewport)) == -12
    and select(2, Position(powder.name)) == titleVerticalBeforeSort and powder.rankValue:GetText() == "Est. 4 skill-ups")
harness.Snapshot("engineering-skillups")
UI.marginSort:Click()
harness.Check("Twenty-four Rough Blasting Powder crafts show the margin for one craft", ButtonFor(3918).rankValue:GetText() == addon.Model.Money(19) .. " w/ bag mats"
    and UI.rankHeading:IsShown() and UI.rankHeading:GetText() == "Margin / craft" and select(2, Position(UI.recipeViewport)) == -32)
UI.priceSort:Click()
harness.Check("The same powder shows the sale value of twenty-four crafts", ButtonFor(3918).rankDetail:GetText() == addon.Model.Money(480) .. " craftable")
UI.skillSort:Click()
harness.inventory[2835] = 0
addon.Refresh()
local allEstimatesOmitted = true
for _, recipe in ipairs(UI.rows) do
    allEstimatesOmitted = allEstimatesOmitted and recipe.available == 0 and ButtonFor(recipe.id).rankValue:GetText() == ""
end
harness.Check("With empty Engineering bags the first tile starts at the panel inset and all skill-up labels are omitted",
    allEstimatesOmitted and not UI.rankHeading:IsShown() and select(2, Position(UI.recipeButtons[1])) == -12)
UI.priceSort:Click()
for _, recipe in ipairs(UI.rows) do
    harness.Check(recipe.name .. " prices a single craft with empty bags", ButtonFor(recipe.id).rankValue:GetText() == addon.Model.Money(recipe.auctionTotal, "?") .. " / craft" and not ButtonFor(recipe.id).rankDetail:IsShown())
end
harness.Check("An empty-bag sale list identifies the auction sale values", UI.rankHeading:IsShown() and UI.rankHeading:GetText() == "AH sale value"
    and select(2, Position(UI.recipeButtons[1])) == -32)
harness.inventory[2835] = 5
addon.Refresh()
harness.Check("Restocking adds a separate five-craft total below the per-craft value", UI.rankHeading:IsShown()
    and UI.rankHeading:GetText() == "AH sale value" and ButtonFor(3918).rankValue:GetText() == addon.Model.Money(20) .. " / craft"
    and ButtonFor(3918).rankDetail:IsShown() and ButtonFor(3918).rankDetail:GetText() == addon.Model.Money(100) .. " craftable"
    and select(2, Position(ButtonFor(3918).rankValue)) - select(2, Position(ButtonFor(3918).rankDetail)) >= ButtonFor(3918).rankValue:GetHeight())
UI.skillSort:Click()
harness.Check("Gaining materials for one estimated point restores the singular label", ButtonFor(3918).rankValue:GetText() == "Est. 1 skill-up")

-- Shop for Gold Power Core at Engineering 156, restock, and continue crafting past green.
local engineering = harness.professions[2]
engineering.rank, engineering.maximum = 156, 225
harness.Item(3577, "Gold Bar", 600, 0, 1249)
harness.Item(10558, "Gold Power Core", 0, 0, 100)
harness.Recipe(12584, 202, "Gold Power Core", 10558, 1, 190, 3, {{3577, 1}}, 3)
UI.search:SetText("Gold Power Core")
addon.Refresh()
local core = ButtonFor(12584)
harness.Check("At 156 with empty bags the three-core recipe plans 28 crafts to green", core.rankValue:GetText() == ""
    and not core.rankDetail:IsShown() and UI.skillPlan:IsShown() and UI.skillPlan:GetText() == "Turns green at 170\nNeed 28 more Gold Bars")
harness.inventory[3577] = 7
addon.Refresh()
core = ButtonFor(12584)
harness.Check("Seven Gold Bars show the batch gain on the row and the remaining bars in recipe details",
    core.rankValue:GetText() == "Est. 3 skill-ups" and not core.rankDetail:IsShown()
    and Position(core.name) + core.name:GetWidth() < Position(core.rankValue)
    and UI.skillPlan:IsShown() and UI.skillPlan:GetText() == "Turns green at 170\nNeed 21 more Gold Bars"
    and select(2, Position(UI.skillPlan)) < select(2, Position(UI.materialScroll)) - UI.materialScroll:GetHeight()
    and select(2, Position(UI.conversionArrow)) < select(2, Position(UI.skillPlan)) - UI.skillPlan:GetStringHeight())
harness.Snapshot("engineering-gold-power-core-shopping")
harness.inventory[3577] = 38
addon.Refresh()
core = ButtonFor(12584)
harness.Check("A batch crossing green earns 14 estimated yellow points and two green points", core.rankValue:GetText() == "Est. 16 skill-ups"
    and UI.skillPlan:GetText() == "Turns green at 170\nEnough materials in your bags")
engineering.rank, harness.inventory[3577], harness.recipes[12584].info.relativeDifficulty = 170, 0, 2
addon.Refresh()
harness.Check("At green the shopping target advances to gray", UI.skillPlan:GetText() == "Turns gray at 190\nNeed 100 more Gold Bars")
engineering.maximum = 175
addon.Refresh()
harness.Check("A lower trained maximum shortens the shopping target", UI.skillPlan:GetText() == "Trained skill cap at 175\nNeed 25 more Gold Bars")
engineering.rank = 175
addon.Refresh()
harness.Check("Reaching the trained cap clears the shopping estimate", not UI.skillPlan:IsShown())
engineering.rank, engineering.maximum = 156, 225
harness.recipes[12584].info.relativeDifficulty = 1
harness.recipes[12584].info.maxTrivialLevel = 200
addon.Refresh()
harness.Check("Conflicting live thresholds suppress the unverified shopping target", not UI.skillPlan:IsShown())
harness.recipes[12584].info.maxTrivialLevel = 190
harness.recipes[12584].info.learned = false
harness.inventory[3577] = 27
UI.showUnlearned:Click()
addon.Refresh()
core = ButtonFor(12584)
harness.Check("An unlearned recipe at training skill uses bag contents for its one missing craft",
    core.recipe.learned == false and UI.skillPlan:IsShown() and UI.skillPlan:GetText() == "Turns green at 170\nNeed 1 more Gold Bar" and core.rankValue:GetText() == "")
UI.priceSort:Click()
harness.Check("Changing to Sale value hides the skill plan", ButtonFor(12584).rankValue.fontSize == 11
    and not UI.skillPlan:IsShown() and not ButtonFor(12584).rankDetail:IsShown())
UI.showUnlearned:Click()
UI.skillSort:Click()
harness.Event("PLAYER_LOGOUT")
