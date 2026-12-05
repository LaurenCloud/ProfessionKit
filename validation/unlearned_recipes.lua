-- Drive the filter, acquisition details, learning, pins and map handoff with real Forever catalog IDs.
local harness, addon = Harness, ProfessionKitAddon
local UI = addon.UI
local dropIcon = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:14:14|t "
local function SourceValue(label)
    for _, row in ipairs(UI.sourceRows) do
        if row.label:IsVisible() and row.label:GetText() == label then return row.value:GetText() end
    end
end
local nativeSpellInfo = C_Spell.GetSpellInfo
local names = {[3304] = "Smelt Tin", [2389] = "Red Linen Robe", [6686] = "Red Linen Bag",
    [1229504] = "Faction Banner", [1263425] = "Other faction banner",
    [1266905] = "SAF-T Dynamite", [1317959] = "Satchel of Iron Grenades"}
Enum.SpellBookSpellBank = {Player = 0}
local playerFaction = "Horde"
UnitFactionGroup = function() return playerFaction end
FACTION_STANDING_LABEL5 = "Friendly"
C_SpellBook = {IsSpellKnown = function(id) return harness.recipes[id] and harness.recipes[id].info.learned == true end}
C_Spell.GetSpellInfo = function(id)
    if names[id] then return {name = names[id], iconID = 136249, castTime = 3000} end
    return nativeSpellInfo(id)
end
local mapSearches = {}
SlashCmdList.MAPSEEK = function(query) mapSearches[#mapSearches + 1] = query end
local recipeSourceText = {[3304] = "Visit a mining trainer.", [900001] = "Read the inscription beside the forge."}
C_TradeSkillUI.GetRecipeSourceText = function(id) return recipeSourceText[id] end
C_Map = {GetAreaInfo = function(id) return ({[1638] = "Thunder Bluff", [14] = "Durotar", [130] = "Silverpine Forest", [17] = "The Barrens", [44] = "Redridge Mountains"})[id] end}
LibQuestieDB = {
    Npc = {Get = function(id, field) return field == "name" and ({[3005] = "Mahu", [3556] = "Andrew Hilbert", [42] = "Fixture dropper", [7800] = "Mekgineer Thermaplugg",
        [248200] = "Fizzlefuse", [256733] = "Fritz Fizzle"})[id] or nil end},
    Item = {Get = function(id, field) if field == "npcDrops" then return ({[2598] = {42}, [4411] = {7800}})[id] end end},
}
harness.Item(2598, "Pattern: Red Linen Robe", 0, 0)
harness.Item(5771, "Pattern: Red Linen Bag", 0, 0)
harness.Item(5762, "Red Linen Bag", 62, 0, 780)
harness.prices[5771] = 9450
harness.recipes[3304].info.learned = false
harness.recipes[2389].info.learned = false
harness.Recipe(900001, 186, "Forge Inscription", 2840, 0, 90, 1, {}, 3)
harness.recipes[900001].info.learned = false
harness.recipes[900001].schematic = nil
harness.Event("ADDON_LOADED", "ProfessionKit")
addon.Open(186); harness.Advance(1)
harness.Check("Default Mining view hides unlearned spells without touching the native filter", #UI.rows == 2 and not UI.showUnlearned:GetChecked())
UI.marginSort:Click()
UI.recipeButtons[1]:Click()
-- More high-value unlearned recipes than fit on screen move selected Copper below the viewport.
for index = 1, 18 do
    local id = 901000 + index
    addon.recipeCatalog[186][id] = {skill = 65}
    harness.Recipe(id, 186, "Prospector's alloy " .. index, 2841, 0, 95, 30, {{2770, 1}}, 3)
    harness.recipes[id].info.learned = false
end
harness.Event("TRADE_SKILL_LIST_UPDATE"); harness.Advance(0.3)
UI.showUnlearned:Click()
local copperButton
for _, button in ipairs(UI.recipeButtons) do
    if button:IsVisible() and button.recipe.id == 2657 then copperButton = button end
end
harness.Check("Checking Unlearned ranks expensive unlearned outputs above craftable Copper and scrolls its selection fully into view",
    UI.rows[1].available == 0 and UI.recipeScrollOffset > 0 and UI.selectedRecipe.id == 2657 and copperButton
    and copperButton.hitInsets[3] == 0 and copperButton.hitInsets[4] == 0)
UI.showUnlearned:Click()
harness.Check("Turning Unlearned off restores craftable-first sorting and keeps Copper selected", UI.rows[1].id == 2657
    and UI.selectedRecipe.id == 2657 and UI.recipeButtons[1].recipe.id == 2657 and UI.recipeScrollOffset == 0)
for index = 1, 18 do
    harness.recipes[901000 + index] = nil
    addon.recipeCatalog[186][901000 + index] = nil
end
harness.Event("TRADE_SKILL_LIST_UPDATE"); harness.Advance(0.3)
UI.showUnlearned:Click()
UI.search:SetText("Smelt")
harness.recipes[2659].info.relativeDifficulty = 2
addon.Refresh(); UI.priceSort:Click()
harness.Check("Unavailable Bronze and unlearned Tin rank by one craft of two bars and one bar respectively",
    UI.rows[1].id == 2657 and UI.rows[2].id == 2659 and UI.rows[3].id == 3304 and UI.rows[2].rankValue == 230 and UI.rows[3].rankValue == 130)
UI.skillSort:Click()
harness.Check("Unsupplied recipes compare full-precision one-craft skill potential with Unlearned on",
    UI.rows[1].id == 2657 and UI.rows[2].id == 3304 and UI.rows[3].id == 2659 and UI.rows[2].rankValue == 1 and UI.rows[3].rankValue == 0.2)
local bronzeSchematic = harness.recipes[2659].schematic
harness.recipes[2659].info.learned = false
harness.recipes[2659].schematic = nil
addon.Refresh(); UI.search:SetText("Smelt Bronze")
harness.Check("Without a schematic the catalog supplies the two-bar yield for both sale values", UI.outputRow.name:GetText() == "2  Bronze Bar"
    and UI.outputRow.vendor:GetText() == addon.Model.Money(100) and UI.outputRow.auction:GetText() == addon.Model.Money(230))
harness.recipes[2659].info.learned = true
harness.recipes[2659].schematic = bronzeSchematic
addon.Refresh()
UI.search:SetText("Smelt Tin")
UI.priceSort:Click()
UI.recipeButtons[1]:Click()
local row = UI.recipeButtons[1]
local _, _, _, requirementLeft, requirementVertical = row.requiredSkill:GetPoint()
local _, _, _, valueLeft, valueVertical = row.rankValue:GetPoint()
local topInset = row:GetHeight() / 2 - select(5, row.icon:GetPoint()) - row.icon:GetHeight() / 2
local bottomInset = row:GetHeight() / 2 + requirementVertical - row.requiredSkill:GetHeight() / 2
harness.Check("The unlearned icon and its skill requirement have matching outer padding", topInset == 8 and bottomInset == topInset)
harness.Check("At exactly the training skill the muted Unlearned label sits below the name and the native skill-up arrow stays visible",
    row.icon.desaturated and row.skillIcon:IsShown() and row.skillIcon.atlas == "Professions-Icon-Skill-High" and not row.skillSymbol:IsShown()
    and row.count:GetText() == "" and row.requiredSkill:IsShown() and row.requiredSkill:GetText() == "Unlearned"
    and row.requiredSkill.textColor[1] == row.name.textColor[1] and requirementLeft == select(4, row.icon:GetPoint())
    and valueVertical > requirementVertical and valueLeft >= select(4, row.name:GetPoint()) + row.name:GetWidth() + 6
    and row.rankValue:GetText() == addon.Model.Money(130) .. " / craft" and not row.rankDetail:IsShown())
harness.Check("Unlearned output uses the regular vendor and auction columns", UI.outputRow:IsVisible()
    and UI.outputRow.vendor:GetText() == addon.Model.Money(35) and UI.outputRow.auction:GetText() == addon.Model.Money(130)
    and UI.market:IsShown() and UI.vendorHeading:IsShown() and UI.auctionHeading:IsShown())
harness.Check("Trainer detail displays native source and offers a profession trainer map search", SourceValue("Details") == "Visit a mining trainer."
    and UI.sourceMap:IsVisible() and not UI.create:IsShown() and UI.materialScroll:IsShown() and #mapSearches == 0)
UI.sourceMap:Click()
harness.Check("Map opens only on click with the selected profession query", #mapSearches == 1 and mapSearches[1] == "Mining trainer")
addon.Craft(false); addon.Craft(true)
harness.Check("Both native crafting paths reject an unlearned recipe", #harness.crafts == 0 and not addon.state.crafting)
UI.pinRecipe:Click(); UI.showUnlearned:Click(); UI.search:SetText("")
harness.Check("Deliberately pinned unlearned recipe persists above learned rows with filter off", UI.rows[1].id == 3304
    and UI.rows[1].section == "Pinned" and #UI.rows == 3)
UI.showUnlearned:Click()
UI.frame:Hide()
addon.Open(186); harness.Advance(1)
harness.Check("Reopening the browser clears Unlearned, hides Max skill and keeps the explicit pin", not UI.showUnlearned:GetChecked()
    and not UI.skillSlider:IsShown() and #UI.rows == 3 and UI.rows[1].id == 3304 and UI.rows[1].section == "Pinned")
UI.pinRecipe:Click()
harness.Check("Unpinning with the filter off hides the unlearned row and restores normal tiles", #UI.rows == 2
    and not UI.recipeButtons[1].icon.desaturated and not UI.sourceScroll:IsShown() and UI.materialScroll:IsShown())
UI.showUnlearned:Click(); UI.skillSlider:SetValue(#UI.skillSlider.stops + 1); UI.search:SetText("Forge Inscription")
harness.Check("A native unlearned recipe without a schematic or catalog record shows its own source", #UI.rows == 1
    and SourceValue("Source") == recipeSourceText[900001] and UI.mapQuery == "where to learn Forge Inscription"
    and UI.recipeButtons[1].rankValue:GetText() == "—" and not UI.outputRow:IsShown() and UI.recipeButtons[1].requiredSkill:GetText() == "Unlearned")
UI.search:SetText("Smelt Tin"); UI.pinRecipe:Click()
harness.recipes[3304].info.learned = true
harness.Event("NEW_RECIPE_LEARNED", 3304); harness.Advance(.25)
harness.Check("Learning a pinned recipe restores craft controls, icon and quantity in place", UI.selectedRecipe.id == 3304
    and UI.selectedRecipe.learned and UI.create.enabled and not UI.sourceScroll:IsShown() and UI.rows[1].section == "Pinned" and not UI.recipeButtons[1].icon.desaturated
    and not UI.recipeButtons[1].requiredSkill:IsShown())
harness.professions[3] = {name = "Engineering", id = 202, rank = 150, maximum = 225}
harness.Item(264202, "Schematic: SAF-T Dynamite", 125, 0)
harness.Item(260792, "SAF-T Dynamite", 75, 0, 1000)
harness.Item(4411, "Schematic: Flame Deflector", 0, 0, 250000)
harness.Item(4376, "Flame Deflector", 200, 0, 15000)
harness.Item(4375, "Whirring Bronze Gizmo", 115, 40, 499)
harness.Item(4402, "Small Flame Sac", 250, 0, 1115)
harness.Recipe(3944, 202, "Flame Deflector", 4376, 2, 175, 1, {{4375, 1}, {4402, 1}}, 3)
harness.recipes[3944].info.learned = false
addon.Open(202); harness.Advance(1)
UI.search:SetText("Flame Deflector")
harness.Check("At Engineering 150 the unlearned Flame Deflector shows its low skill-up arrow and a neutral label",
    row.requiredSkill:GetText() == "Unlearned" and row.requiredSkill.textColor[1] == row.name.textColor[1]
    and row.skillIcon:IsShown() and row.skillIcon.atlas == "Professions-Icon-Skill-Low")
harness.Check("Flame Deflector leads with its dropper and separates the required skill and schematic price",
    UI.sourceHeading:GetText() == "Recipe drop" and UI.sourceRows[1].label:GetText() == "Drops from" and SourceValue("Drops from") == dropIcon .. "Mekgineer Thermaplugg"
    and SourceValue("Skill to learn") == "Engineering 125" and SourceValue("Learn from") == "Schematic: Flame Deflector"
    and SourceValue("Recipe on AH") == addon.Model.Money(250000) and not SourceValue("Source") and UI.outputRow.auction:GetText() == addon.Model.Money(15000))
local gizmo, sac = UI.materialRows[1], UI.materialRows[2]
harness.Check("Unlearned Flame Deflector lists owned and missing reagents for one craft with their item tooltips and prices",
    gizmo:IsVisible() and gizmo.name:GetText() == "40/1  Whirring Bronze Gizmo" and gizmo.tooltipLink == "item:4375" and gizmo.buyCount:GetText() == ""
    and sac:IsVisible() and sac.name:GetText() == "0/1  Small Flame Sac" and sac.buyCount:GetText() == "Buy 1" and sac.auction:GetText() == addon.Model.Money(1115)
    and not UI.materialNotice:IsShown() and not UI.create:IsVisible())
harness.Check("The material list, recipe output and acquisition details each have their own space",
    -select(5, UI.materialScroll:GetPoint()) + UI.materialScroll:GetHeight() < -select(5, UI.outputHeading:GetPoint())
    and -select(5, UI.outputRow:GetPoint()) + UI.outputRow:GetHeight() < -select(5, UI.sourceHeading:GetPoint()))
harness.Snapshot("unlearned-flame-deflector")
harness.inventory[4402] = 1
harness.Event("BAG_UPDATE_DELAYED"); harness.Advance(0.3)
harness.Check("Obtaining the missing reagent updates the unlearned preview", sac.name:GetText() == "1/1  Small Flame Sac" and sac.buyCount:GetText() == "")
UI.search:SetText("SAF-T Dynamite")
harness.Check("Selecting a catalog-only recipe clears previous materials and identifies the missing data",
    UI.materialNotice:IsVisible() and UI.materialNotice:GetText() == "Reagent details unavailable."
    and not UI.materialScroll:IsVisible() and not sac:IsVisible())
local fallbackFavorPrice = "|TInterface\\Icons\\Racial_Dwarf_FindTreasure:14:14|t 45 Merchant's Favor"
harness.Check("The recipe list and detail use the Merchant's Favor texture when currency data is unavailable",
    row.requiredSkill:GetText():find("Unlearned", 1, true) == 1 and row.requiredSkill:GetText():find(fallbackFavorPrice, 1, true)
    and row.skillSymbol:IsShown() and row.skillSymbol:GetText() == "?" and not row.skillIcon:IsShown() and UI.sourceHeading:GetText() == "Recipe costs " .. fallbackFavorPrice)
C_CurrencyInfo = {GetCurrencyInfo = function(id) if id == 3402 then return {iconFileID = 135725} end end}
addon.Refresh()
local nativeFavorIcon = "|T135725:14:14|t "
harness.Check("SAF-T Dynamite shows its Favor price in the list and heading, apart from Engineering skill and output sale value",
    UI.recipeButtons[1].requiredSkill:GetText():find(nativeFavorIcon .. "45 Merchant's Favor", 1, true) and UI.sourceHeading:GetText() == "Recipe costs " .. nativeFavorIcon .. "45 Merchant's Favor"
    and SourceValue("Vendor rep") == "No rank listed" and SourceValue("Skill to learn") == "Engineering 25"
    and SourceValue("Horde vendor") == "Fizzlefuse, The Barrens" and UI.mapQuery == "Fizzlefuse" and UI.outputRow.vendor:GetText() == addon.Model.Money(75))
harness.Snapshot("unlearned-merchant-favor")
playerFaction = "Alliance"
addon.Refresh()
harness.Check("The Alliance purchase identifies Fritz Fizzle and maps the displayed vendor", SourceValue("Alliance vendor") == "Fritz Fizzle, Redridge Mountains"
    and not SourceValue("Horde vendor") and UI.mapQuery == "Fritz Fizzle" and UI.sourceMap.label:GetText() == "Find vendor on map")
UI.skillSlider:SetValue(#UI.skillSlider.stops + 1)
UI.search:SetText("Satchel of Iron Grenades")
harness.Check("Raising the skill filter above the player's rank keeps the unmet Engineering 165 requirement red",
    row.requiredSkill:GetText():find("Requires skill 165", 1, true) == 1 and row.requiredSkill.textColor[2] < row.name.textColor[2])
harness.Check("A rank-gated purchase shows its higher Favor price and Alliance standing", UI.sourceHeading:GetText() == "Recipe costs " .. nativeFavorIcon .. "180 Merchant's Favor"
    and SourceValue("Vendor rep") == "Friendly with Azeroth Commerce Authority")
playerFaction = "Horde"
addon.Refresh()
harness.Check("Horde sees the matching supply faction for a rank-gated purchase", SourceValue("Vendor rep") == "Friendly with Durotar Supply and Logistics")
addon.Open(197); harness.Advance(1)
UI.skillSlider:SetValue(#UI.skillSlider.stops + 1)
UI.search:SetText("Red Linen Bag")
harness.Check("Catalog-only recipe shows its faction-eligible vendor, location and teaching item", #UI.rows == 1 and UI.selectedRecipe.id == 6686
    and SourceValue("Sold by"):find("Mahu, Thunder Bluff", 1, true) and SourceValue("Learn from") == "Pattern: Red Linen Bag"
    and UI.sourceHeading:GetText() == "Where to learn" and SourceValue("Also from") == "Drop" and not SourceValue("Drops from"))
harness.Check("Catalog-only bag keeps its sale prices separate from the pattern purchase price", UI.outputRow.vendor:GetText() == addon.Model.Money(62)
    and UI.outputRow.auction:GetText() == addon.Model.Money(780) and SourceValue("Recipe on AH") == addon.Model.Money(9450))
harness.prices[5762] = nil
addon.Refresh()
harness.Check("An unpriced bag still shows its vendor value and an unknown auction price", UI.outputRow.vendor:GetText() == addon.Model.Money(62)
    and UI.outputRow.auction:GetText() == "?" and not UI.market:IsShown())
harness.prices[5762] = 780
addon.Refresh()
UI.pinRecipe:Click()
harness.Snapshot("unlearned-vendor-recipe")
UI.sourceMap:Click()
harness.Check("Vendor map searches for the teaching pattern", mapSearches[2] == "Pattern: Red Linen Bag")
UI.search:SetText("Red Linen Robe"); UI.sourceMap:Click()
harness.Check("Dropped pattern marks a regular drop source with the skull and maps the pattern", SourceValue("Drops from") == dropIcon .. "Fixture dropper"
    and mapSearches[3] == "Pattern: Red Linen Robe")
UI.search:SetText("banner")
harness.Check("Catalog hides the opposite faction spell and chooses a matching acquisition quest", #UI.rows == 1 and UI.selectedRecipe.id == 1229504
    and SourceValue("Quest"):find("Quest #96102, Durotar", 1, true) and UI.mapQuery == "quest #96102")
SlashCmdList.MAPSEEK = nil; UI.RefreshList()
harness.Check("Source information stays available without MapSeek", not UI.sourceMap:IsShown() and UI.sourceScroll:IsShown() and UI.pinRecipe:IsShown())
UI.showUnlearned:Click()
UI.search:SetText("Heavy Linen Gloves"); UI.quantity:SetText("2"); UI.create:Click()
local request = addon.state.craftRequest
local originalCloseCount = harness.closeCount
WorldMapFrame = CreateFrame("Frame"); WorldMapFrame:Hide()
SlashCmdList.MAPSEEK = function(query) mapSearches[#mapSearches + 1] = query; WorldMapFrame:Show() end
UI.search:SetText("Red Linen Bag"); UI.sourceMap:Click()
harness.Check("Opening the source map during a batch reveals the map and preserves the native craft", request and request == addon.state.craftRequest
    and WorldMapFrame:IsShown() and not UI.frame:IsShown() and harness.closeCount == originalCloseCount and #harness.crafts == 1)
