local harness, addon = Harness, ProfessionKitAddon
local UI = addon.UI
local skinning = {name = "Skinning", id = 393, rank = 10, maximum = 75}
local herbalism = {name = "Herbalism", id = 182, rank = 14, maximum = 75}
harness.professions[2] = skinning
harness.Event("ADDON_LOADED", "ProfessionKit")
ProfessionKitDB.lastProfessionID = 393
harness.combat = true
local getAllRecipeIDs = C_TradeSkillUI.GetAllRecipeIDs
C_TradeSkillUI.GetAllRecipeIDs = function() error("No active trade skill") end
addon.launcher:Click(); harness.Advance(.5)
harness.Check("In combat the minimap opens Skinning progress even without a recipe source", UI.gathering.progress:IsVisible()
    and not UI.native.enabled and not harness.ready and not addon.state.loading)
UI.gathering.toggle:Click(); UI.loadRecipes:Click()
harness.Check("Camping recipes explain when to load an empty book during combat", UI.loadRecipes:IsVisible() and not UI.loadRecipes.enabled
    and UI.listEmpty:GetText():find("after combat", 1, true) and not harness.ready)
SlashCmdList.PROFESSIONKIT("")
harness.Check("Closing in combat leaves the native session untouched", not UI.frame:IsShown() and harness.closeCount == 0)
SlashCmdList.PROFESSIONKIT("")
harness.Event("TRADE_SKILL_CLOSE"); harness.Advance(.5)
harness.Check("The slash command reopens Progress and ignores a late native close", UI.gathering.progress:IsVisible() and #harness.messages == 0)
harness.Event("PLAYER_REGEN_ENABLED"); harness.Advance(.5)
harness.combat = false
for _, frame in ipairs(harness.frames) do if frame.scripts.OnUpdate then frame:Run("OnUpdate", 1.1) end end
UI.gathering.toggle:Click()
harness.Check("Delayed lockdown release restores the controls without opening or crafting", UI.native.enabled and UI.loadRecipes.enabled
    and not harness.ready and #harness.crafts == 0)
C_TradeSkillUI.GetAllRecipeIDs = getAllRecipeIDs
UI.loadRecipes:Click(); harness.Advance(.5)
harness.Check("Load recipes explicitly activates Skinning after combat", harness.ready and harness.current == 393 and not UI.loadRecipes:IsVisible())
UI.frame:Hide()
addon.Open(393)
harness.Advance(3)
local view = UI.gathering
harness.Check("Skinning 10 shows level 11, next 12 at 20 without QuestieDB or recipes",
    view.progress:IsVisible() and not UI.detail:IsVisible() and not UI.search:IsVisible() and view.current:GetText() == "Level 11"
    and view.nextGoal:GetText() == "10 points to Level 12 at 20" and view.unlocks:IsVisible())
harness.Snapshot("skinning-start")
skinning.rank = 20
harness.Event("SKILL_LINES_CHANGED")
harness.Advance(1)
harness.Check("Skill changes advance maximum level while open", view.current:GetText() == "Level 12")
harness.Item(279979, "Camp Chair", 0, 0, 100)
harness.Recipe(1229517, 393, "Camp Chair", 279979, 2, 25, 1, {{2996, 1}}, 2717)
addon.Refresh()
view.toggle:Click()
harness.Check("Skinning retains camping recipes and controls", UI.detail:IsVisible() and UI.search:IsVisible() and UI.selectedRecipe.id == 1229517)
view.toggle:Click()
harness.Check("Progress hides recipe controls again", not UI.create:IsVisible() and view.unlocks:IsVisible())
skinning.rank = 56
addon.Refresh()
harness.Snapshot("skinning-narrow-bands")
skinning.rank = 75
addon.Refresh()
harness.Check("Current training cap names the upgrade and hides estimates", view.nextGoal:GetText() == "Train Journeyman Skinning to reach 150." and not view.rangeHeading:IsVisible())
skinning.rank, skinning.maximum = 105, 150
addon.Refresh()
harness.Check("Levels above 20 advance every five points", view.current:GetText() == "Level 21")
skinning.rank = 132
addon.Refresh()
harness.Check("Rank 132 shows the maximum separately from proportional low, good and best segments",
    view.current:GetText() == "Level 26" and view.rangeHeading:GetText():find("Lv 14-26", 1, true)
    and view.segments[1].label:GetText() == "Low\nLv 14-18" and view.segments[2].label:GetText() == "Good\nLv 19-21"
    and view.segments[3].label:GetText() == "Best\nLv 22-26" and view.segments[2].fill:GetWidth() < view.segments[1].fill:GetWidth()
    and tonumber(view.steps[4].skill:GetText()) == 135 and view.steps[7].name:GetText() == "Level 30")
local function TopOffset(region)
    return -select(5, region:GetPoint())
end
harness.Check("Skinning separates skill estimates from the creature requirements", not view.bar:IsVisible()
    and TopOffset(view.segments[2].label) < TopOffset(view.heading) and TopOffset(view.heading) < TopOffset(view.current)
    and TopOffset(view.current) < TopOffset(view.nextGoal) and view.unlocks:IsVisible() and view.steps[3].name:GetText() == "Level 26")
harness.Snapshot("skinning-progress")
addon.Open(186)
harness.Advance(1)
harness.Check("Mining still opens its recipe list", UI.list:IsVisible() and not view.toggle:IsVisible() and not view.unlocks:IsVisible())
local mining = harness.professions[1]
local nodes = UI.mining
mining.rank = 113
harness.Event("SKILL_LINES_CHANGED"); harness.Advance(1)
local selected = UI.selectedRecipe.id
nodes.toggle:Click()
harness.Check("Mining 113 keeps smelting visible and shows Silver now and Iron in 12 points", UI.list:IsVisible() and nodes.panel:IsVisible()
    and not UI.detail:IsVisible() and nodes.rows[4].status:GetText() == "Can mine" and nodes.rows[6].status:GetText() == "12 more"
    and nodes.rows[6].tooltipLink == "item:2772" and nodes.rows[6].icon.desaturated)
harness.Snapshot("mining-nodes")
mining.rank, mining.bonus = 120, 5
harness.Event("PLAYER_EQUIPMENT_CHANGED", 10); harness.Advance(1)
harness.Check("Mining bonuses unlock Iron at exactly 125 without altering trained rank", nodes.rows[6].status:GetText() == "Can mine"
    and not nodes.rows[6].icon.desaturated and nodes.summary:GetText():find("Mining 125", 1, true) and UI.selectedProfession.rank == 120)
mining.bonus = 0
harness.Event("PLAYER_EQUIPMENT_CHANGED", 10); harness.Advance(1)
harness.Check("Removing bonus gear updates the open node list", nodes.rows[6].status:GetText() == "5 more")
mining.rank, mining.maximum = 230, 300
harness.Event("SKILL_LINES_CHANGED"); harness.Advance(1)
harness.Check("Truesilver and Dark Iron unlock together before Small Thorium", nodes.rows[10].status:GetText() == "Can mine"
    and nodes.rows[11].status:GetText() == "Can mine" and nodes.rows[12].status:GetText() == "15 more")
mining.rank = 300
harness.Event("SKILL_LINES_CHANGED"); harness.Advance(1)
harness.Check("Heavy Thorium unlocks at 300 while Obsidian still needs bonus skill", nodes.rows[14].status:GetText() == "Can mine"
    and nodes.rows[15].status:GetText() == "5 more")
mining.bonus = 5
harness.Event("PLAYER_EQUIPMENT_CHANGED", 10); harness.Advance(1)
harness.Check("Mining 305 reaches every listed requirement", nodes.rows[15].status:GetText() == "Can mine")
nodes.back:Click()
harness.Check("Back keeps the selected smelting recipe", UI.detail:IsVisible() and not nodes.panel:IsVisible() and UI.selectedRecipe.id == selected)
nodes.toggle:Click()
UI.recipeButtons[1]:Click()
harness.Check("Choosing a recipe closes the nodes panel", UI.detail:IsVisible() and not nodes.panel:IsVisible())
nodes.toggle:Click()
harness.professions[1] = herbalism
addon.Open(182)
harness.Advance(1)
harness.Check("Mining nodes close on profession change", not nodes.panel:IsVisible() and not nodes.toggle:IsVisible())
harness.Check("Herbalism 14 shows the next unlock independently", view.unlocks:IsVisible() and view.bar:IsVisible() and not view.rangeHeading:IsVisible() and view.nextGoal:GetText() == "1 point to Earthroot at 15")
herbalism.rank = 15
harness.Event("SKILL_LINES_CHANGED")
harness.Advance(1)
harness.Check("Herbalism advances to Earthroot and shows the herb requirements", view.current:GetText() == "Earthroot"
    and view.column:GetText() == "Herb" and view.steps[2].name:GetText() == "Earthroot")
harness.Snapshot("herbalism-progress")
herbalism.rank, herbalism.maximum = 300, 300
addon.Refresh()
harness.Snapshot("herbalism-cap")
harness.Check("Herbalism at 300 includes Hyjal herbs", view.current:GetText():find("Marefoil") and view.nextGoal:GetText():find("requirements met"))
