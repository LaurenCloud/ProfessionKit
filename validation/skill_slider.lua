-- Browse Engineering at 11/75, move through its milestone stops, and switch professions.
local harness, addon = Harness, ProfessionKitAddon
local UI = addon.UI
harness.professions[2].rank, harness.professions[2].maximum = 11, 75
harness.Recipe(3928, 202, "Mechanical Squirrel Box", 4401, 2, 100, 1, {})
harness.Recipe(19567, 202, "Salt Shaker", 15846, 2, 275, 1, {})
harness.Recipe(3949, 202, "Silver-plated Shotgun", 4379, 2, 155, 1, {})
harness.Recipe(999888, 202, "Uncatalogued recipe", 4357, 2, 45, 1, {})
harness.recipes[3928].info.learned = false
harness.recipes[19567].info.learned = false
ProfessionKitDB.pinnedRecipes[19567] = true
addon.Open(202); harness.Advance(1)
UI.search:SetText("")
if not UI.showUnlearned:GetChecked() then UI.showUnlearned:Click() end

local slider = UI.skillSlider
local function Stop(level)
    for index, value in ipairs(slider.stops) do if value == level then return index end end
end
local function Visible(recipeID)
    for _, row in ipairs(UI.rows) do if row.id == recipeID then return true end end
    return false
end
local engineering = harness.professions[2]
local engineeringTab = UI.professionButtons[2]
engineering.rank = 75
addon.Refresh()
harness.Check("At the apprentice cap the tab and open profession highlight Level 75/75 in orange",
    engineeringTab.rank:GetText() == "Level 75/75" and UI.rank:GetText() == "Level 75/75"
    and engineeringTab.rank.textColor[1] == 1 and engineeringTab.rank.textColor[2] == 0.55 and UI.rank.textColor[2] == 0.55)
harness.Snapshot("engineering-training-cap")
engineering.maximum = 150
addon.Refresh()
harness.Check("Training the next rank clears the cap highlight", engineeringTab.rank:GetText() == "Level 75"
    and UI.rank:GetText() == "Level 75 / 150" and engineeringTab.rank.textColor[2] ~= 0.55 and UI.rank.textColor[2] ~= 0.55)
engineering.rank, engineering.maximum = 300, 300
addon.Refresh()
harness.Check("At the final Engineering cap the level returns to normal", engineeringTab.rank:GetText() == "Level 300"
    and engineeringTab.rank.textColor[2] ~= 0.55 and UI.rank:GetText() == "Level 300 / 300")
engineering.rank, engineering.maximum = 11, 75
addon.Refresh()
harness.Check("Engineering defaults to its current skill stop", slider:GetValue() == Stop(11)
    and Stop(11) and Stop(75) and Stop(200) and not Visible(19567) and not Visible(999888))
harness.professions[2].rank = 19
addon.Refresh()
harness.Check("The default follows Engineering to its own 19 tick", slider:GetValue() == Stop(19) and not Stop(11))
slider:SetValue(Stop(75))
harness.Check("Skill 75 includes an unlearned recipe at 75 and filters higher learned, pinned and unknown requirements",
    Visible(3928) and Visible(3918) and not Visible(3949) and not Visible(19567) and not Visible(999888)
    and UI.selectedRecipe and Visible(UI.selectedRecipe.id) and ProfessionKitDB.pinnedRecipes[19567])
UI.priceSort:Click()
UI.search:SetText("Salt Shaker")
harness.Check("Search and Prices respect the skill cap and explain an empty result", #UI.rows == 0 and UI.listEmpty:GetText():find("75", 1, true))
slider:SetValue(#slider.stops + 1)
addon.Refresh()
harness.Check("All stays selected through refresh and restores the matching pinned recipe", slider:GetValue() == #slider.stops + 1 and #UI.rows == 1 and UI.selectedRecipe.id == 19567)
UI.search:SetText("")
slider:SetValue(Stop(75))
harness.Snapshot("engineering-max-skill-75")
addon.Open(185); harness.Advance(1)
harness.Check("Cooking uses its own Artisan threshold and independent filter", Stop(225) and not Stop(200) and slider:GetValue() == Stop(harness.professions[3].rank))
slider:SetValue(Stop(125))
addon.Open(202); harness.Advance(1)
harness.Check("Returning to Engineering restores 75 and its selection stays within the cap", slider:GetValue() == Stop(75)
    and Visible(UI.selectedRecipe.id))
local expandedTop = select(5, UI.list:GetPoint())
UI.showUnlearned:Click()
harness.Check("Hiding Unlearned hides the entire slider row and restores the learned list",
    not slider:IsVisible() and select(5, UI.list:GetPoint()) > expandedTop and Visible(3949) and Visible(999888)
    and Visible(19567) and not Visible(3928))
local nativeReads, saltShakerLookups = 0, 0
local readBook, getItemInfo = addon.Client.Read, C_Item.GetItemInfo
addon.Client.Read = function(...) nativeReads = nativeReads + 1; return readBook(...) end
C_Item.GetItemInfo = function(id, ...)
    if id == 15846 then saltShakerLookups = saltShakerLookups + 1 end
    return getItemInfo(id, ...)
end
UI.showUnlearned:Click()
harness.Check("Checking Unlearned again starts at current Engineering skill after browsing higher recipes",
    slider:IsVisible() and select(5, UI.list:GetPoint()) == expandedTop and slider:GetValue() == Stop(19)
    and not Visible(3928) and not Visible(3949) and not Visible(19567))
harness.Check("Checking Unlearned reuses the native book and skips output lookups above the skill limit",
    nativeReads == 0 and saltShakerLookups == 0)
slider:SetValue(#slider.stops + 1)
harness.Check("Raising the filter to All resolves the newly eligible output without rescanning the profession",
    Visible(19567) and saltShakerLookups > 0 and nativeReads == 0)
addon.Client.Read, C_Item.GetItemInfo = readBook, getItemInfo
local function RenderFrame(elapsed)
    harness.Advance(elapsed)
    for _, frame in ipairs(harness.frames) do
        if frame:IsVisible() and frame:GetScript("OnUpdate") then frame:Run("OnUpdate", elapsed) end
    end
end
RenderFrame(0.04)
for index = 1, 310 do RenderFrame(1 / 60) end
SlashCmdList.PROFESSIONKIT("report")
local sample = ProfessionKitDB.diagnostic.windowSamples.unlearnedChanged
harness.Check("The report separates the filter's first frame from five seconds of later window observations",
    sample.showUnlearned and sample.firstFrameMilliseconds == 40 and sample.laterMaxFrameMilliseconds < 17
    and sample.frames > 290 and sample.frames < 305 and ProfessionKitDB.diagnostic.matchingRecipes == #UI.rows)
UI.showUnlearned:Click()
