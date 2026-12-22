-- Exercise real profession buttons while an independently identified batch runs.
-- Model a client which cancels its recasts if the native source is switched.
local harness, addon = Harness, ProfessionKitAddon
local UI = addon.UI
harness.Event("ADDON_LOADED", "ProfessionKit")
addon.Open(186); harness.Advance(1)
addon.state.selected = 2657; UI.RefreshList()
UI.quantity:SetText("6"); UI.create:Click()
local request = addon.state.craftRequest
local panelHeight = UI.craftingPanel:GetHeight()
local closeCount, openCount = harness.closeCount, 0
local openTradeSkill = C_TradeSkillUI.OpenTradeSkill
C_TradeSkillUI.OpenTradeSkill = function(professionID)
    openCount = openCount + 1
    if addon.state.craftRequest then
        harness.remainingRecasts, harness.casting = 0, false
        harness.Event("UNIT_SPELLCAST_INTERRUPTED", "player", harness.castGUID, addon.state.craftRequest.recipeID)
    end
    harness.Event("TRADE_SKILL_CLOSE")
    openTradeSkill(professionID)
end
local function SelectProfession(professionID)
    for _, button in ipairs(UI.professionButtons) do
        if button.profession and button.profession.id == professionID then button:Click(); return end
    end
    error("Profession button not found: " .. professionID)
end

local getAllRecipeIDs = C_TradeSkillUI.GetAllRecipeIDs
C_TradeSkillUI.GetProfessionSpells = function(professionID)
    local spells = {2657, 2963, 2963}
    for _, id in ipairs(getAllRecipeIDs()) do
        if harness.recipes[id].profession == professionID then spells[#spells + 1] = id end
    end
    return spells
end
C_TradeSkillUI.GetAllRecipeIDs = function()
    local ids = {}
    for _, id in ipairs(getAllRecipeIDs()) do
        if harness.recipes[id].profession == harness.current then ids[#ids + 1] = id end
    end
    return ids
end
SelectProfession(197)
harness.Check("A first visit can browse recipes exposed across skill lines without switching the native source", not addon.state.loading
    and #addon.state.recipes == 13 and UI.selectedRecipe and addon.state.craftRequest == request and UI.craftingPanel:IsVisible() and openCount == 0)
harness.Advance(1)
harness.Check("Tailoring can be browsed while the captured Mining batch remains active", addon.state.professionID == 197
    and UI.title:GetText() == "Tailoring" and #UI.rows == 13 and request.professionID == 186 and request.recipeID == 2657 and not UI.craftWheel:IsShown())
harness.Check("Cross-profession panel consistently names the original recipe", UI.craftName:IsVisible() and UI.craftName:GetText() == "Smelt Copper"
    and UI.craftIcon.texture == request.icon and UI.craftingPanel:GetHeight() == panelHeight and UI.craftingPanel:GetPoint() == "BOTTOMRIGHT")
harness.Check("Navigation keeps Mining open and issues no further native open, close or craft", harness.current == 186 and openCount == 0 and #harness.crafts == 1 and harness.closeCount == closeCount
    and harness.visibleNativeShows == 0)
UI.create:Click(); UI.createAll:Click(); addon.Craft(true)
harness.Check("Browsing cannot start or queue a second craft", not UI.create.enabled and not UI.createAll.enabled
    and #harness.crafts == 1 and request.remaining == 6)
harness.Event("UNIT_SPELLCAST_SUCCEEDED", "player", "unrelated", 2963)
harness.Event("UNIT_SPELLCAST_INTERRUPTED", "player", "unrelated", 2963)
harness.Check("Events from the browsed recipe do not alter the active batch", addon.state.craftRequest == request and request.remaining == 6)

harness.Event("UPDATE_TRADESKILL_CAST_STOPPED")
harness.Advance(.2)
harness.Check("A recipe-less stop notification cannot erase an actual running cast", addon.state.craftRequest == request and UI.craftProgress:IsVisible())
harness.Event("TRADE_SKILL_CLOSE"); harness.Advance(.2)
harness.Check("Late source-close notification keeps the active batch and browser visible", UI.frame:IsShown()
    and addon.state.craftRequest == request and UI.title:GetText() == "Tailoring")
local beforeSameTab = openCount
SelectProfession(197)
harness.Check("Clicking the selected profession avoids reopening its native source", openCount == beforeSameTab and addon.state.craftRequest == request)
harness.casting, harness.remainingRecasts = false, 5
harness.CompleteCraft(2657)
harness.Event("UPDATE_TRADESKILL_CAST_STOPPED")
harness.Advance(3.2)
harness.Check("Between-cast queue and matching success survive another profession being selected", addon.state.craftRequest == request
    and request.remaining == 5 and UI.craftStatus:GetText():find("Crafting 2/6", 1, true))
harness.Snapshot("crafting-while-browsing-tailoring")
SelectProfession(186); harness.Advance(1)
harness.Check("Returning to the crafting profession retains its original count and panel geometry", addon.state.craftRequest == request
    and request.remaining == 5 and UI.craftingPanel:GetHeight() == panelHeight and UI.craftWheel:IsVisible() and UI.craftWheel:GetParent().recipe.id == request.recipeID)
SelectProfession(185); harness.Advance(1)
harness.Check("A profession with no loaded recipes still retains the active crafting panel", addon.state.professionID == 185
    and #UI.rows == 0 and UI.listEmpty:GetText():find("batch ends", 1, true) and UI.craftName:GetText() == "Smelt Copper" and UI.craftingPanel:IsVisible())
harness.remainingRecasts = 0
for index = 1, 5 do harness.CompleteCraft(2657) end
harness.Event("UPDATE_TRADESKILL_CAST_STOPPED")
harness.Check("Completing the original batch clears the one panel without changing the browsed profession", not addon.state.crafting
    and not UI.craftingPanel:IsShown() and addon.state.professionID == 185 and not addon.state.craftFailure and #harness.crafts == 1)
harness.Advance(4)
harness.Check("A completed batch leaves an empty browsed profession ready to activate without a timer opening it",
    openCount == 0 and harness.current == 186 and not addon.state.openFailure and not addon.state.loading and UI.loadRecipes:IsVisible())
UI.loadRecipes:Click(); harness.Advance(1)
harness.Check("Load recipes opens a profession with no saved rows", openCount == 1 and harness.current == 185 and not UI.loadRecipes:IsVisible())

SelectProfession(197); harness.Advance(1)
UI.quantity:SetText("1"); UI.create:Click()
harness.Check("Crafting in the browsed profession is enabled once the previous batch finishes", #harness.crafts == 2
    and addon.state.craftRequest.professionID == 197)
local tailoringRecipeID = addon.state.craftRequest.recipeID
C_TradeSkillUI.GetProfessionSpells = nil
SelectProfession(186); harness.Advance(1)
harness.Check("A source-scoped client can search the saved Mining list during a Tailoring cast", #UI.rows == 3 and harness.current == 197
    and not UI.recipeStatus:IsVisible())
UI.search:SetText("Tin")
harness.Check("Filtering the saved view selects Tin without touching Tailoring", #UI.rows == 1 and UI.selectedRecipe.id == 3304 and harness.current == 197)
harness.casting = false
harness.combat = true
harness.Event("UNIT_SPELLCAST_INTERRUPTED", "player", harness.castGUID, tailoringRecipeID)
harness.Check("A real interruption ends the active batch even while browsing elsewhere", not addon.state.crafting and not UI.craftingPanel:IsShown()
    and addon.state.craftFailure.recipeID == tailoringRecipeID and addon.state.professionID == 186)
harness.Advance(.5)
harness.Check("Combat defers native activation and preserves the saved search", harness.current == 197 and UI.selectedRecipe.id == 3304
    and not UI.create.enabled and not UI.loadRecipes:IsVisible())
harness.combat = false; harness.Event("PLAYER_REGEN_ENABLED")
harness.Advance(1)
harness.Check("Leaving combat makes Create available without a background open", harness.current == 197 and UI.create.enabled and not UI.loadRecipes:IsVisible())
UI.recipeButtons[1]:Click(); harness.Advance(1)
harness.Check("After an interruption the browsed recipe and search survive live activation", harness.current == 186 and UI.selectedRecipe.id == 3304
    and UI.search:GetText() == "Tin" and UI.create.enabled and #harness.crafts == 2)
local beforeCombat = openCount
harness.combat = true; harness.Event("PLAYER_REGEN_DISABLED")
SelectProfession(197); SelectProfession(197)
UI.search:SetText("Bolt of Linen Cloth"); UI.recipeButtons[1]:Click()
UI.create:Click(); UI.createAll:Click(); UI.native:Click()
harness.Advance(.5)
harness.Check("Combat allows browsing and searching saved Tailoring while Mining stays live", openCount == beforeCombat and harness.current == 186
    and addon.state.professionID == 197 and UI.selectedRecipe.id == 2963 and not UI.create.enabled and not UI.createAll.enabled
    and not UI.native.enabled and #harness.crafts == 2 and not ProfessionsFrame:IsShown())
SelectProfession(186); UI.search:SetText("Tin")
harness.combat = false; harness.Event("PLAYER_REGEN_ENABLED"); harness.Advance(.5)
harness.Check("Returning to the live tab in combat preserves the search and restores Create on exit", UI.selectedRecipe.id == 3304
    and UI.create.enabled and UI.native.enabled and openCount == beforeCombat and #harness.crafts == 2)
local switchTrace
for _, entry in ipairs(ProfessionKitDB.craftDiagnostics.entries) do
    if entry.kind == "browse-profession-during-craft" then switchTrace = entry end
end
harness.Check("Switch diagnostics distinguish the viewed and actively crafting professions", switchTrace
    and switchTrace.details.toProfessionID == 186 and switchTrace.context.craftingProfessionID == 197)

UI.quantity:SetText("1"); UI.create:Click()
SelectProfession(197)
local beforeHide = harness.closeCount
UI.frame:Hide(); harness.Advance(.2)
harness.Check("Closing the browser during a cast leaves its source and queue alone", harness.closeCount == beforeHide and harness.current == 186 and addon.state.crafting)
harness.casting = false
harness.CompleteCraft(3304)
harness.Advance(.5)
harness.Check("Hidden completion releases the source without reopening the browser", harness.closeCount == beforeHide + 1 and not UI.frame:IsShown() and not harness.ready)

-- Replay Smelt Copper ending with Rough Blasting Powder selected in Engineering.
harness.professions[2] = {name = "Engineering", id = 202, rank = 75, maximum = 150}
harness.Item(2835, "Rough Stone", 2, 0, 7)
harness.Item(4357, "Rough Blasting Powder", 4, 0, 23)
harness.Recipe(3918, 202, "Rough Blasting Powder", 4357, 3, 30, 1, {{2835, 1}}, 3)
addon.Open(202); harness.Advance(1)
SelectProfession(186); harness.Advance(1)
addon.state.selected = 2657; UI.RefreshList()
UI.quantity:SetText("2"); UI.create:Click()
SelectProfession(202); UI.search:SetText("Powder")
local beforeCompletion = openCount
harness.inventory[2835] = 20
harness.CompleteCraft(2657); harness.CompleteCraft(2657)
harness.Event("UPDATE_TRADESKILL_CAST_STOPPED"); harness.Advance(4)
harness.Check("Engineering keeps Rough Blasting Powder selected after both copper bars finish", harness.current == 186
    and openCount == beforeCompletion and not addon.state.openFailure and not addon.state.loading and not addon.state.craftRequest
    and UI.selectedRecipe.id == 3918 and UI.selectedRecipe.available == 20 and UI.create.enabled and UI.createAll.enabled
    and not UI.loadRecipes:IsVisible() and not UI.recipeStatus:IsVisible())
local craftsBeforeActivation = #harness.crafts
harness.Snapshot("engineering-after-smelting")
harness.inventory[2835] = 19
UI.createAll:Run("OnMouseDown", "LeftButton")
harness.Check("Pressing Create all opens Engineering without issuing any craft", openCount == beforeCompletion + 1 and #harness.crafts == craftsBeforeActivation)
harness.Advance(1)
harness.Check("Engineering becomes craftable in place with the same search, recipe and fresh bag count", harness.current == 202
    and openCount == beforeCompletion + 1 and UI.search:GetText() == "Powder" and UI.selectedRecipe.id == 3918 and UI.selectedRecipe.available == 19 and UI.create.enabled
    and #harness.crafts == craftsBeforeActivation and not UI.loadRecipes:IsVisible())
UI.createAll:Click()
harness.Check("Releasing that same button crafts the selected Engineering recipe at the live quantity", #harness.crafts == craftsBeforeActivation + 1
    and addon.state.craftRequest.professionID == 202 and addon.state.craftRequest.recipeID == 3918 and addon.state.craftRequest.count == 19)
harness.CompleteCraft(3918)
harness.StartCast(3918)
SelectProfession(186)
UI.quantity:SetText("2")
harness.casting = false
harness.Event("UNIT_SPELLCAST_INTERRUPTED", "player", harness.castGUID, 3918)
harness.Advance(.2)
harness.Check("Stopping Create all leaves the browsed Mining quantity intact", UI.quantity:GetText() == "2")
UI.create:Run("OnMouseDown", "LeftButton"); UI.create:Click()
harness.Advance(1)
harness.Check("A release before native data arrives leaves Create ready and never queues a delayed craft", harness.current == 186 and UI.create.enabled
    and not addon.state.craftRequest and #harness.crafts == craftsBeforeActivation + 1)
UI.create:Click()
harness.Check("Create works directly after a slow source switch without a recipe click", addon.state.craftRequest and addon.state.craftRequest.professionID == 186)
SelectProfession(202)
harness.Check("Returning to Engineering restores the unfinished Create all quantity", UI.selectedRecipe.id == 3918 and UI.quantity:GetText() == "18")
harness.casting = false
harness.Event("UNIT_SPELLCAST_INTERRUPTED", "player", harness.castGUID, addon.state.craftRequest.recipeID)
harness.Advance(.2)
UI.create:Run("OnMouseDown", "LeftButton")
harness.Item(4359, "Handful of Copper Bolts", 12, 0, 245)
harness.Recipe(3922, 202, "Handful of Copper Bolts", 4359, 3, 60, 1, {{2840, 1}}, 3)
harness.recipes[3918] = nil
harness.inventory[2840] = 10
harness.Advance(1)
local beforeChangedSelection = #harness.crafts
UI.create:Click()
harness.Check("A recipe disappearing while Create is held never crafts the replacement selection", UI.selectedRecipe.id == 3922
    and UI.create.enabled and #harness.crafts == beforeChangedSelection and not addon.state.craftRequest)

SelectProfession(186)
harness.combat = true; harness.Event("PLAYER_REGEN_DISABLED")
SelectProfession(202); UI.search:SetText("Bolts")
harness.Advance(4)
harness.Check("A delayed Mining open cannot displace Engineering browsed in combat", harness.current == 186 and UI.frame:IsShown()
    and UI.selectedRecipe.id == 3922 and addon.state.professionID == 202 and not addon.state.loading)
harness.combat = false; harness.Event("PLAYER_REGEN_ENABLED"); harness.Advance(.5)
harness.Check("Combat exit preserves the search without starting a craft or changing professions", UI.search:GetText() == "Bolts"
    and harness.current == 186 and not ProfessionsFrame:IsShown() and UI.create.enabled and #harness.crafts == beforeChangedSelection)
