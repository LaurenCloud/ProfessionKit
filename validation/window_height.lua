-- Continue the saved-preferences workflow through the grip's native drag callbacks.
local harness, addon = Harness, ProfessionKitAddon
local UI = addon.UI
local frame = UI.frame
local function BeginHeightDrag(height)
    UI.heightGrip:Run("OnDragStart")
    assert(frame.resizable and frame.sizingEdge == "BOTTOM")
    local bounds = frame.resizeBounds
    assert(bounds.minWidth == frame:GetWidth() and bounds.maxWidth == frame:GetWidth())
    frame:SetHeight(math.max(bounds.minHeight, math.min(bounds.maxHeight, height)))
end
local function DragHeight(height)
    BeginHeightDrag(height)
    UI.heightGrip:Run("OnDragStop")
end

addon.Open(186)
harness.Advance(1)
-- A scaled client can report a fractional difference after SetHeight even when every tile fits.
local viewportGetHeight = UI.recipeViewport.GetHeight
UI.recipeViewport.GetHeight = function(self) return viewportGetHeight(self) - 0.001 end
UI.LayoutWindow()
UI.list:Run("OnMouseWheel", -1)
harness.Check("Three fully visible recipes have no scroll range or scrollbar after wheel input", #UI.rows == 3 and UI.visibleRecipeCount == 3
    and UI.recipeScrollOffset == 0 and not UI.recipeScrollBar:IsShown() and not UI.recipeScrollBar.track:IsVisible() and not UI.listCount:IsShown())
UI.recipeViewport.GetHeight = viewportGetHeight
UIParent:SetHeight(1500)
-- Supply every Mining recipe so any last row can exercise the batch totals beneath its output.
harness.inventory[2840], harness.inventory[3576] = 5, 5
for index = 1, 17 do
    harness.Recipe(95000 + index, 186, "Smelting fixture " .. index, 2840, 3, 1, 1, {{2770, 1}}, 3)
end
harness.Recipe(96000, 186, "Three material recipe", 2840, 3, 1, 1, {{2770, 1}, {2771, 1}, {2840, 1}}, 3)
addon.Refresh()
local width = frame:GetWidth()
local selectedID = UI.selectedRecipe.id
harness.Check("An existing profile starts with automatic window height", ProfessionKitDB.windowHeight == nil and UI.heightGrip:IsVisible())
BeginHeightDrag(1400)
harness.Check("Rows reflow during the drag before the height is saved", UI.visibleRecipeCount > 12
    and UI.workspace:GetHeight() == frame:GetHeight() - 48 and ProfessionKitDB.windowHeight == nil)
UI.heightGrip:Run("OnDragStop")
harness.Check("A tall drag shows additional recipe buttons at the same width and scale", frame:GetHeight() == 1400 and frame:GetWidth() == width
    and frame.scale == 1 and UI.visibleRecipeCount > 12 and UI.recipeButtons[UI.visibleRecipeCount]:IsVisible() and UI.selectedRecipe.id == selectedID)
UI.list:Run("OnMouseWheel", -100)
harness.Check("Extra recipe rows scroll to the final result", UI.recipeButtons[UI.visibleRecipeCount].recipe == UI.rows[#UI.rows])
UI.list:Run("OnMouseWheel", 100)
DragHeight(1)
local compactHeight = frame:GetHeight()
harness.Check("Shrinking stops at the measured minimum and gives the list fewer rows", compactHeight == frame.resizeBounds.minHeight
    and UI.visibleRecipeCount < 12 and frame.scale == 1 and ProfessionKitDB.windowHeight == compactHeight)
UI.search:SetText("Three material recipe")
harness.Check("Taller recipe details expand the minimum without overwriting the chosen height", frame:GetHeight() == frame.resizeBounds.minHeight
    and frame:GetHeight() > compactHeight and ProfessionKitDB.windowHeight == compactHeight)
UI.search:SetText("Smelt Copper")
harness.Check("A shorter recipe restores the chosen height", frame:GetHeight() == compactHeight and UI.selectedRecipe.id == selectedID)
UI.quantity:SetText("1")
UI.create:Click()
harness.Check("A live batch fits below the details at the minimum height", UI.craftingPanel:IsVisible() and frame:GetHeight() > compactHeight
    and UI.workspace:GetHeight() >= UI.detail:GetHeight() + UI.craftingPanel:GetHeight() + 36 and ProfessionKitDB.windowHeight == compactHeight)
harness.casting = false
harness.CompleteCraft(selectedID)
harness.Check("Finishing the batch releases the temporary height", frame:GetHeight() == compactHeight)
UI.search:SetText("")
DragHeight(610)
UIParent:SetHeight(640)
addon.Refresh()
harness.Check("A smaller screen clamps the preferred height while preserving it", frame:GetHeight() == 580 and ProfessionKitDB.windowHeight == 610 and frame.scale == 1)
UIParent:SetHeight(900)
addon.Refresh()
harness.Check("More screen space restores the preferred height at fixed width", frame:GetHeight() == 610 and frame:GetWidth() == width)
UI.search:SetText("Three material recipe")
UI.pinRecipe:Click()
UI.search:SetText("")
local partialRowWindowHeight = 661
DragHeight(partialRowWindowHeight)
local listTop = -select(5, UI.list:GetPoint())
local counterTop = -select(5, UI.listCount:GetPoint())
local lastButton = UI.recipeButtons[UI.visibleRecipeCount]
local lastTop = -select(5, lastButton:GetPoint())
local clipBottom = UI.list:GetHeight() - 12
harness.Check("A 21-recipe list with two pins fills the column down to its range counter", #UI.rows == 21 and UI.rows[2].section == "Pinned"
    and UI.rows[3].section == "Recipes" and counterTop == listTop + UI.list:GetHeight() + 12
    and counterTop + 14 + 12 == UI.workspace:GetHeight())
harness.Check("The bottom recipe peeks into the viewport and only its visible area accepts clicks", UI.recipeViewport.clipsChildren
    and lastButton.parent.parent == UI.recipeViewport and lastTop < clipBottom and lastTop + lastButton:GetHeight() > clipBottom
    and lastButton.hitInsets[4] == lastTop + lastButton:GetHeight() - clipBottom
    and UI.listCount:GetText() == "1–" .. UI.visibleRecipeCount .. " of 21")
local bar = UI.recipeScrollBar
local selectedBeforeDrag = UI.selectedRecipe.id
local function AdvanceScrollBar(seconds)
    harness.Advance(seconds)
    bar:Run("OnUpdate", seconds)
end
AdvanceScrollBar(3.1)
harness.Check("Idle overflow keeps the scrollbar artwork hidden through a layout refresh", bar:GetAlpha() == 0 and not bar.track:IsVisible())
UI.LayoutWindow()
harness.Check("A layout refresh does not reveal the idle scrollbar", bar:GetAlpha() == 0 and not bar.track:IsVisible())
bar:Run("OnMouseDown", "LeftButton")
harness.Check("Overflow puts the thumb above the tiles in the right inset and the track behind the selection",
    bar:IsVisible() and bar.orientation == "VERTICAL" and bar:GetValue() == 0 and bar:GetPoint() == "TOPRIGHT"
    and select(2, bar:GetPoint()) == UI.list and select(4, bar:GetPoint()) == 0
    and bar:GetWidth() == UI.list:GetWidth() - lastButton:GetWidth() - select(4, lastButton:GetPoint())
    and bar:GetAlpha() == 1 and bar:GetFrameLevel() > lastButton:GetFrameLevel() and bar.track.parent == UI.list and bar.track:IsVisible()
    and bar:GetHeight() == UI.recipeViewport:GetHeight() and bar.thumb:GetHeight() < bar:GetHeight())
bar:SetValue(125)
harness.Check("Dragging the recipe thumb moves the rows and preserves the selected recipe",
    UI.recipeScrollOffset == 125 and UI.selectedRecipe.id == selectedBeforeDrag and UI.recipeButtons[1].recipe.id ~= UI.rows[1].id)
harness.Advance(4)
harness.Check("Holding the thumb still keeps the scrollbar visible", bar:GetAlpha() == 1 and bar.track:IsVisible())
bar:Run("OnMouseUp", "LeftButton")
AdvanceScrollBar(1.9)
harness.Check("The scrollbar stays opaque until two seconds after release", bar:GetAlpha() == 1 and bar.track:IsVisible())
UI.list:Run("OnMouseWheel", -1)
AdvanceScrollBar(0.2)
harness.Check("Wheel input continues from the thumb position and extends the visibility deadline", UI.recipeScrollOffset == 149 and bar:GetValue() == 149 and bar:GetAlpha() == 1)
AdvanceScrollBar(1.925)
harness.Check("The thumb and track fade together after two idle seconds", math.abs(bar:GetAlpha() - 0.5) < 0.01 and bar.track:GetAlpha() == bar:GetAlpha())
bar:Run("OnMouseDown", "LeftButton")
AdvanceScrollBar(3)
harness.Check("Grabbing a fading thumb restores full opacity for the drag", bar:GetAlpha() == 1 and bar.track:GetAlpha() == 1 and not bar:GetScript("OnUpdate"))
bar:Run("OnMouseUp", "LeftButton")
AdvanceScrollBar(2.26)
harness.Check("The fade hides the scrollbar artwork and stops updating", bar:GetAlpha() == 0 and not bar.track:IsVisible() and not bar:GetScript("OnUpdate"))
bar:Run("OnMouseWheel", 1)
harness.Check("Wheel input over the hidden scrollbar reveals it and moves 24 units", UI.recipeScrollOffset == 125 and bar:GetValue() == 125 and bar:GetAlpha() == 1 and bar.track:IsVisible())
harness.Snapshot("mining-resized-height")
bar:SetValue(bar.maximum)
lastButton = UI.recipeButtons[UI.visibleRecipeCount]
harness.Check("Scrolling to the end shows the entire final recipe and preserves window height", lastButton.recipe == UI.rows[21]
    and -select(5, lastButton:GetPoint()) + lastButton:GetHeight() == clipBottom and lastButton.hitInsets[4] == 0 and frame:GetHeight() == partialRowWindowHeight)
lastButton:Click()
local markedRows = 0
for _, button in ipairs(UI.recipeButtons) do
    if button.selectionStripe:IsVisible() then markedRows = markedRows + 1 end
end
harness.Check("Only the selected tile has a gold stripe beside its icon and a connector", markedRows == 1 and lastButton.selectionStripe:IsVisible()
    and lastButton.selectionStripe.lineColor[2] == 0.82 and lastButton.selectionStripe:GetWidth() == 3 and lastButton.connector:IsVisible())
local selectedAtEnd, extendedHeight = UI.selectedRecipe.id, UI.detail:GetHeight()
local function ControlsStayBelowTotal()
    local top = select(5, UI.create:GetPoint())
    return UI.batchTotals:IsVisible() and UI.create:IsVisible() and UI.createAll:IsVisible()
        and UI.create:GetPoint() == "TOPLEFT" and UI.createAll:GetPoint() == "TOPLEFT" and select(5, UI.createAll:GetPoint()) == top
        and select(5, UI.batchTotals:GetPoint()) - UI.batchTotals:GetHeight() - top == 22
end
harness.Check("Selecting the final tile extends the panel and leaves Create below Total", extendedHeight > UI.detailContentHeight and ControlsStayBelowTotal())
local gutterLeft = UI.list:GetWidth() - bar:GetWidth()
local selectedRight = select(4, lastButton:GetPoint()) + lastButton:GetWidth()
local selectedTop = -select(5, lastButton:GetPoint())
local thumbTop = clipBottom - bar.thumb:GetHeight()
harness.Check("The bottom thumb overlaps the selected artwork but the entire drag gutter is outside the tile hit rectangle",
    selectedRight > gutterLeft + bar:GetWidth() and selectedRight - lastButton.hitInsets[2] == gutterLeft
    and math.max(selectedTop, thumbTop) < math.min(selectedTop + lastButton:GetHeight(), clipBottom))
bar:Run("OnMouseDown", "LeftButton")
bar:SetValue(bar.maximum - 24)
harness.Check("Dragging from the selected tile overlap scrolls without changing the selection",
    bar.dragging and UI.recipeScrollOffset == bar.maximum - 24 and UI.selectedRecipe.id == selectedAtEnd)
bar:SetValue(0)
bar:Run("OnMouseUp", "LeftButton")
harness.Check("Scrolling the selection out of view retracts the panel while Create stays below Total", UI.selectedRecipe.id == selectedAtEnd
    and UI.detail:GetHeight() < extendedHeight and ControlsStayBelowTotal())
UI.search:SetText("Three material recipe")
UI.pinRecipe:Click()
harness.Check("A short search result stays compact and hides the scrollbar and range counter", UI.visibleRecipeCount == 1 and not UI.listCount:IsShown() and not bar:IsShown() and not bar.track:IsShown()
    and UI.list:GetHeight() == UI.recipeButtons[1]:GetHeight() + 12 - select(5, UI.recipeViewport:GetPoint()))
UI.search:SetText("Smelt Copper")
DragHeight(610)
harness.Event("PLAYER_LOGOUT")
