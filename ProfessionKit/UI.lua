local _, addon = ...
local Model = addon.Model
addon.UI = {}
local UI = addon.UI
-- Panels share an inset; recipe tiles use narrower sides to leave room for names.
local padding = 12
local craftFailurePadding = 16
local navigationWidth = 164
local recipeListWidth = 354
local detailWidth = 406
local workspaceWidth = recipeListWidth + detailWidth + padding * 3
local windowWidth = navigationWidth + workspaceWidth + padding * 2
local workspaceTop = 24 + padding
local compactRecipeListTop = 114
local recipeListTop = compactRecipeListTop
local detailHeaderIconSize = 48
local detailHeaderTextLeft = padding + detailHeaderIconSize + padding
local pinButtonTop = padding + detailHeaderIconSize + padding
local pinButtonHeight = 28
local materialsHeadingTop = pinButtonTop + pinButtonHeight + padding
local materialsTop = materialsHeadingTop + 14 + padding
local defaultMaximumVisibleRecipes = 12
local recipePadding = 9
local recipeListTopInset = padding
local recipeTileWidth = recipeListWidth - padding * 2
local recipeIconSize = 32
local craftWheelSize = recipeIconSize + 8
local recipeLineHeight, recipeLineGap = 14, 2
local recipeLineStride = recipeLineHeight + recipeLineGap
local ledgerVerticalPadding = 8
local compactRecipeHeight = 2 * ledgerVerticalPadding + recipeIconSize
local recipeIconLeft = recipePadding + 1
local recipeTextLeft = recipeIconLeft + recipeIconSize + 5
local recipeRight = recipeTileWidth - recipePadding
local craftWheelFramesPerMode = 64
local listRowGap = 6
local recipeRowStride = compactRecipeHeight + listRowGap
local recipeWheelStep = 24
local recipeScrollBarIdleSeconds, recipeScrollBarFadeSeconds = 2, 0.25
local recipeSectionHeight = 18 + listRowGap
local recipeSectionGap = 8
local itemRowIconSize = 32
local itemRowPadding = 8
local itemRowTextLeft = itemRowPadding + itemRowIconSize + itemRowPadding
local materialRowHeight = itemRowIconSize + itemRowPadding * 2
local materialRowStride = materialRowHeight + listRowGap
local professionRowHeight = 28 + padding * 2
local stationBadgeRight = navigationWidth - padding * 3
local professionRowStride = professionRowHeight + padding
local professionListTop = 16 + padding * 2
local controlHeight = 38
local craftProgressHeight = 28
local craftIdentityHeight = 28
local craftingPanelHeight = craftIdentityHeight + craftProgressHeight + padding * 2
local vendorColumn = 214
local auctionColumn = 302
local skillAtlases = {[0] = "Professions-Icon-Skill-High", [1] = "Professions-Icon-Skill-Medium", [2] = "Professions-Icon-Skill-Low"}
local colors = {
    panel = {0.65, 0.60, 0.51, 1}, inset = {0.34, 0.31, 0.27, 1},
    selected = {0.055, 0.055, 0.055, 1},
    recipeDetail = {0.020, 0.020, 0.020, 1},
    border = {0.56, 0.51, 0.40, 1}, text = {1, 0.97, 0.90},
    muted = {0.74, 0.70, 0.61}, accent = {1, 0.82, 0}, error = {1, 0.35, 0.30},
    white = {1, 1, 1},
    skillSymbol = {0.65, 0.65, 0.65, 1},
    trainingCap = {1, 0.55, 0.10},
    materialsAvailable = {0.49, 0.85, 0.47}, materialsMissing = {1, 0.38, 0.32},
}
local panelBackdrop = {
    bgFile = "Interface\\FrameGeneral\\UI-Background-Marble",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 64, edgeSize = 12,
    insets = {left = 3, right = 3, top = 3, bottom = 3},
}
local selectedPanelBackdrop = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = panelBackdrop.edgeFile, edgeSize = panelBackdrop.edgeSize,
    insets = panelBackdrop.insets,
}

local function Panel(parent, width, height, x, y, color, backdrop)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    frame:SetSize(width, height)
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    frame:SetBackdrop(backdrop or panelBackdrop)
    frame:SetBackdropColor(unpack(color or colors.panel))
    frame:SetBackdropBorderColor(unpack(colors.border))
    return frame
end

local function Text(parent, value, width, x, y, size, color)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, size or 13, "")
    text:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    text:SetWidth(width)
    text:SetJustifyH("LEFT")
    text:SetTextColor(unpack(color or colors.text))
    text:SetText(value or "")
    return text
end

local function Hint(frame, title, body)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title)
        GameTooltip:AddLine(body, 0.8, 0.85, 0.9, true)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function HideRecipeScrollBarArtwork(bar)
    if bar.hideTimer then
        bar.hideTimer:Cancel()
        bar.hideTimer = nil
    end
    bar.dragging = false
    bar:SetScript("OnUpdate", nil)
    bar.track:Hide()
    bar:SetAlpha(0)
end

local function FadeRecipeScrollBarArtwork(bar)
    local alpha = 1 - (GetTime() - bar.fadeStarted) / recipeScrollBarFadeSeconds
    if alpha <= 0 then
        HideRecipeScrollBarArtwork(bar)
    else
        bar:SetAlpha(alpha)
        bar.track:SetAlpha(alpha)
    end
end

local function ShowRecipeScrollBarArtwork(bar)
    if not bar:IsShown() then return end
    if bar.hideTimer then
        bar.hideTimer:Cancel()
        bar.hideTimer = nil
    end
    bar:SetScript("OnUpdate", nil)
    bar:SetAlpha(1)
    bar.track:SetAlpha(1)
    bar.track:Show()
    if not bar.dragging then
        bar.hideTimer = C_Timer.NewTimer(recipeScrollBarIdleSeconds, function()
            bar.hideTimer = nil
            bar.fadeStarted = GetTime()
            bar:SetScript("OnUpdate", FadeRecipeScrollBarArtwork)
        end)
    end
end

local function ScrollRecipesWithWheel(_, delta)
    if not UI.recipeScrollBar:IsShown() then return end
    UI.recipeScrollOffset = (UI.recipeScrollOffset or 0) - delta * recipeWheelStep
    UI.LayoutWindow()
    ShowRecipeScrollBarArtwork(UI.recipeScrollBar)
end

local function BuildListScrollBar(parent, onWheel)
    local bar = CreateFrame("Slider", nil, parent)
    bar:SetWidth(padding)
    bar:SetOrientation("VERTICAL")
    bar:EnableMouse(true)
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel", onWheel)
    bar.track = parent:CreateTexture(nil, "ARTWORK")
    bar.track:SetPoint("CENTER", bar, "CENTER")
    bar.track:SetColorTexture(0.32, 0.29, 0.23, 1)
    bar:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
    bar:GetThumbTexture():SetColorTexture(unpack(colors.border))
    bar:Hide()
    return bar
end

local function SizeListScrollBar(bar, height, maximumOffset, offset)
    bar:SetShown(maximumOffset > 0)
    if maximumOffset <= 0 then return end
    bar.updating = true
    if bar.maximumOffset ~= maximumOffset or bar:GetHeight() ~= height then
        bar.maximumOffset = maximumOffset
        bar:SetHeight(height)
        bar.track:SetSize(3, height)
        bar:GetThumbTexture():SetSize(7, math.min(height - 8, math.max(18, height * height / (height + maximumOffset))))
        bar:SetMinMaxValues(0, maximumOffset)
    end
    if bar:GetValue() ~= offset then bar:SetValue(offset) end
    bar.updating = false
end

local function BuildRecipeScrollBar()
    local bar = BuildListScrollBar(UI.list, ScrollRecipesWithWheel)
    UI.recipeScrollBar = bar
    -- The selected tile covers the track as it joins the detail panel. The thumb stays draggable above it.
    bar:SetFrameLevel(UI.recipeListContent:GetFrameLevel() + 2)
    bar:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        self.dragging = true
        ShowRecipeScrollBarArtwork(self)
    end)
    bar:SetScript("OnMouseUp", function(self, button)
        if button ~= "LeftButton" then return end
        self.dragging = false
        ShowRecipeScrollBarArtwork(self)
    end)
    bar:SetScript("OnValueChanged", function(self, value)
        if self.updating or value == UI.recipeScrollOffset then return end
        UI.recipeScrollOffset = value
        UI.LayoutWindow()
    end)
    bar:SetScript("OnHide", HideRecipeScrollBarArtwork)
    HideRecipeScrollBarArtwork(bar)
end

local maximumRecipeSkill = {}

local function BuildSkillSlider()
    local slider = CreateFrame("Slider", nil, UI.workspace)
    UI.skillSlider = slider
    slider:SetSize(286, 18)
    slider:SetPoint("TOPLEFT", UI.workspace, "TOPLEFT", 76, -(compactRecipeListTop - 3))
    Text(slider, "Max skill", 60, padding - 76, 2, 11, colors.muted)
    slider:SetOrientation("HORIZONTAL")
    slider:EnableMouse(true)
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetSize(268, 3)
    track:SetPoint("CENTER")
    track:SetColorTexture(unpack(colors.border))
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    slider:GetThumbTexture():SetSize(18, 24)
    slider.labels = {}
    slider:SetScript("OnValueChanged", function(self, value)
        if self.updating or not self.professionID then return end
        local limit = self.stops[math.floor(value + 0.5)] or "all"
        if limit == self.currentSkill then limit = nil end
        if maximumRecipeSkill[self.professionID] == limit then return end
        maximumRecipeSkill[self.professionID] = limit
        UI.recipeScrollOffset = 0
        addon.Client.WithRefreshItems(UI.RefreshList, false, true)
    end)
    Hint(slider, "Maximum recipe skill", "Show recipes requiring up to the selected skill. Stops include your skill, training milestones and rank caps. All also includes recipes with an unknown requirement.")
end

local function UpdateSkillSlider(profession)
    local slider = UI.skillSlider
    local showSlider = addon.state.showUnlearned == true
    slider:SetShown(showSlider)
    local listTop = showSlider and compactRecipeListTop + 38 or compactRecipeListTop
    if listTop ~= recipeListTop then
        recipeListTop = listTop
        UI.list:ClearAllPoints()
        UI.list:SetPoint("TOPLEFT", UI.workspace, "TOPLEFT", padding, -recipeListTop)
    end
    if not showSlider then return end
    slider.updating = true
    slider.professionID = profession and profession.id
    slider.currentSkill = profession and profession.rank
    local saved = maximumRecipeSkill[slider.professionID]
    local stops, seen = {}, {}
    local function Add(level)
        if type(level) == "number" and level > 0 and not seen[level] then
            stops[#stops + 1] = level
            seen[level] = true
        end
    end
    for _, level in ipairs(addon.professionSkillMilestones[slider.professionID] or {}) do Add(level) end
    if profession then Add(profession.rank); Add(profession.maximum) end
    Add(saved)
    local limit = saved
    if limit == nil and profession then limit = profession.rank end
    table.sort(stops)
    slider.stops = stops
    local count = #stops + 1 -- The final stop clears the limit.
    local selected = count
    slider:SetMinMaxValues(1, math.max(2, count))
    for index = 1, count do
        local label = slider.labels[index]
        if not label then
            label = Text(slider, "", 32, 0, 0, 10)
            label:SetJustifyH("CENTER")
            slider.labels[index] = label
        end
        label:ClearAllPoints()
        label:SetPoint("TOP", slider, "TOPLEFT", 9 + (index - 1) * (slider:GetWidth() - 18) / math.max(1, count - 1), -18)
        label:SetText(stops[index] and tostring(stops[index]) or "All")
        if stops[index] and stops[index] == limit then selected = index end
        label:Show()
    end
    for index = count + 1, #slider.labels do slider.labels[index]:Hide() end
    slider:SetValue(selected)
    slider:SetEnabled(profession ~= nil)
    slider.updating = false
end

local function SetButtonAvailable(button, available)
    button:SetEnabled(available)
    button:SetAlpha(available and 1 or 0.4)
end

local function Button(parent, label, width, height, x, y, callback, style, rowFontSize)
    local isRow = style == "row"
    local isSquare = style == "square"
    local template = isRow and "BackdropTemplate" or (isSquare and "UIPanelSquareButton,BackdropTemplate" or "UIPanelButtonTemplate,BackdropTemplate")
    local button = CreateFrame("Button", nil, parent, template)
    button:SetSize(width, height)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    if isRow then
        button:SetBackdrop(panelBackdrop)
        button:SetBackdropColor(unpack(colors.inset))
        button:SetBackdropBorderColor(unpack(colors.border))
        button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        local fontSize = rowFontSize or 13
        button.label = Text(button, label, width - 12, 6, (height - fontSize - 1) / 2, fontSize)
        button.label:SetJustifyH("CENTER")
    elseif isSquare then
        -- Square artwork keeps its proportions; the ordinary red button uses
        -- wide-button textures that look squeezed at this width.
        button.icon:Hide()
        button.label = Text(button, label, 24, 0, 0, 18, colors.accent)
        button.label:ClearAllPoints()
        button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
        button.label:SetHeight(22)
        button.label:SetJustifyH("CENTER")
        button.label:SetWordWrap(false)
    else
        -- Retain Blizzard's red button art, pressed/disabled states and font behavior.
        button:SetText(label)
        button.label = button:GetFontString()
        button:SetBackdrop({edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12})
        button:SetBackdropBorderColor(1, 0.82, 0, 0)
    end
    button:SetScript("OnClick", callback)
    function button:Active(active, selectedColor)
        active = not not active
        if self.selectionActive == active then return end
        self.selectionActive = active
        if isRow then
            self:SetBackdrop(active and selectedPanelBackdrop or panelBackdrop)
            self:SetBackdropBorderColor(unpack(active and colors.accent or colors.border))
            self:SetBackdropColor(unpack(active and (selectedColor or colors.selected) or colors.inset))
            self.label:SetTextColor(unpack(active and colors.accent or colors.text))
        else
            self:SetBackdropBorderColor(1, 0.82, 0, active and 1 or 0)
            self.label:SetTextColor(unpack(colors.accent))
        end
    end
    button.Available = SetButtonAvailable
    return button
end

local function CraftButton(width, label, callback)
    local button = CreateFrame("Button", nil, UI.detail, "BackdropTemplate")
    button:SetSize(width, controlHeight)
    button:SetBackdrop(selectedPanelBackdrop)
    button:SetBackdropBorderColor(unpack(colors.border))
    if label then
        button:SetBackdropColor(0.37, 0.075, 0.055, 1)
        button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        button.label:SetSize(width - 8, 16)
        button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
        button.label:SetJustifyH("CENTER")
        button.label:SetTextColor(unpack(colors.accent))
        button.label:SetText(label)
    else
        button:SetBackdropColor(0.13, 0.12, 0.10, 1)
    end
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    local pressed = button:CreateTexture(nil, "ARTWORK")
    pressed:SetColorTexture(0, 0, 0, 0.25)
    pressed:SetAllPoints(button)
    button:SetPushedTexture(pressed)
    button:SetScript("OnClick", callback)
    button.Available = SetButtonAvailable
    return button
end

local function QuantityButton(increment)
    local button = CraftButton(controlHeight, nil, function()
        UI.SetQuantity((tonumber(UI.quantity:GetText()) or 1) + increment)
    end)
    local function Stroke(width, height)
        local stroke = button:CreateTexture(nil, "OVERLAY")
        stroke:SetSize(width, height)
        stroke:SetPoint("CENTER", button, "CENTER", 0, 0)
        stroke:SetColorTexture(1, 0.82, 0, 1)
    end
    Stroke(12, 2)
    if increment > 0 then Stroke(2, 12) end
    return button
end

local function CreateTabConnector(button, color)
    -- Cover the tab's right edge and the adjacent content panel's left border.
    local connector = CreateFrame("Frame", nil, button, "BackdropTemplate")
    connector:EnableMouse(false)
    connector:SetSize(12, button:GetHeight() - 6)
    connector:SetPoint("TOPRIGHT", button, "TOPRIGHT", 6, -3)
    connector:SetBackdrop({bgFile = selectedPanelBackdrop.bgFile})
    connector:SetBackdropColor(unpack(color))
    connector:Hide()
    return connector
end

local function Edit(parent, width, height, x, y, inset)
    inset = inset or padding
    local background = Panel(parent, width, height, x, y, colors.inset)
    local edit = CreateFrame("EditBox", nil, background)
    edit:SetPoint("TOPLEFT", inset, -inset)
    edit:SetPoint("BOTTOMRIGHT", -inset, inset)
    edit:SetFontObject("GameFontHighlight")
    edit:SetAutoFocus(false)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    edit.background = background
    return edit
end

local function Anchor(frame, point, parent, relativePoint, x, y)
    if frame:GetNumPoints() == 1 then
        local oldPoint, oldParent, oldRelativePoint, oldX, oldY = frame:GetPoint()
        if oldPoint == point and oldParent == parent and oldRelativePoint == relativePoint
            and math.abs(oldX - x) < 0.001 and math.abs(oldY - y) < 0.001 then return end
    end
    frame:ClearAllPoints()
    frame:SetPoint(point, parent, relativePoint, x, y)
end

local function Place(frame, parent, x, y)
    Anchor(frame, "TOPLEFT", parent, "TOPLEFT", x, -y)
end

local function CenterText(text, parent, x, verticalOffset, height)
    Anchor(text, "LEFT", parent, "LEFT", x, verticalOffset or 0)
    text:SetHeight(height or 16)
end

local function CreateCraftWheel(parent)
    local wheel = CreateFrame("Frame", nil, parent)
    wheel:SetSize(craftWheelSize, craftWheelSize)
    wheel:EnableMouse(false)
    wheel.artwork = wheel:CreateTexture(nil, "OVERLAY")
    wheel.artwork:SetSize(wheel:GetWidth(), wheel:GetHeight())
    wheel.artwork:SetPoint("CENTER", wheel, "CENTER", 0, 0)
    wheel.artwork:SetTexture("Interface\\AddOns\\ProfessionKit\\CraftWheel.tga", nil, nil, "TRILINEAR")
    wheel:Hide()
    return wheel
end

local function PaintCraftWheel(progress)
    local wheel = UI.craftWheel
    if not wheel:IsShown() then return end
    -- With no duration, rotate a short arc to show activity without estimating completion.
    local frame
    if progress then
        frame = math.floor(progress * (craftWheelFramesPerMode - 1))
    else
        frame = craftWheelFramesPerMode + math.floor(GetTime() * 40) % craftWheelFramesPerMode
    end
    if wheel.frameIndex == frame then return end
    wheel.frameIndex = frame
    local column, row = frame % 16, math.floor(frame / 16)
    wheel.artwork:SetTexCoord(column / 16, (column + 1) / 16, row / 8, (row + 1) / 8)
end

local function ShowLinkTooltip(frame)
    if not frame.tooltipLink then return end
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(frame.tooltipLink)
    GameTooltip:Show()
end

local function HideLinkTooltip(frame)
    if GameTooltip:IsOwned(frame) then GameTooltip:Hide() end
end

function UI.SetTooltipLink(frame, link)
    frame:SetScript("OnEnter", ShowLinkTooltip)
    frame:SetScript("OnLeave", HideLinkTooltip)
    frame:SetScript("OnHide", HideLinkTooltip)
    if frame.tooltipLink == link then return end
    frame.tooltipLink = link
    if GameTooltip:IsOwned(frame) then
        if link then ShowLinkTooltip(frame) else GameTooltip:Hide() end
    end
end

local function CreateRecipeButton(index)
    local button = Button(UI.recipeListContent, "", recipeTileWidth, compactRecipeHeight, padding, padding + (index - 1) * recipeRowStride, function(self)
        UI.trainerProfessionID = nil
        UI.mining.panel:Hide()
        addon.state.selected = self.recipe.id
        UI.RefreshList()
        addon.PrepareSelectedProfession()
    end, "row")
    button.label:Hide()
    button.selectionStripe = button:CreateTexture(nil, "ARTWORK")
    button.selectionStripe:SetPoint("LEFT", button, "LEFT", 2, 0)
    button.selectionStripe:SetColorTexture(colors.accent[1], colors.accent[2], colors.accent[3], 1)
    button.selectionStripe:Hide()
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(recipeIconSize, recipeIconSize)
    button.iconHover = CreateFrame("Frame", nil, button)
    button.iconHover:SetAllPoints(button.icon)
    button.iconHover:SetMouseMotionEnabled(true)
    button.iconHover:SetMouseClickEnabled(false)
    button.skillIcon = button:CreateTexture(nil, "ARTWORK")
    button.skillSymbol = Text(button, "", UI.skillIconWidths[skillAtlases[2]], 0, 0, 12, colors.skillSymbol)
    button.skillSymbol:SetJustifyH("CENTER")
    button.skillSymbol:SetWordWrap(false)
    button.count = Text(button, "", 40, 0, 0, 12)
    button.name = Text(button, "", 250, 0, 0, 12)
    button.requiredSkill = Text(button, "", 100, 0, 0, 11, colors.error)
    button.requiredSkill:SetWordWrap(false)
    button.rankValue = Text(button, "", 1, 0, 0, 11)
    button.rankValue:SetWordWrap(false)
    button.rankValue:SetJustifyH("RIGHT")
    button.rankDetail = Text(button, "", 1, 0, 0, 11)
    button.rankDetail:SetWordWrap(false)
    button.rankDetail:SetJustifyH("RIGHT")
    button.count:SetWordWrap(false)
    button.name:SetWordWrap(true)
    button.connector = CreateTabConnector(button, colors.recipeDetail)
    UI.recipeButtons[index] = button
end

function UI.CreateFieldKitIcon(parent, size, layer)
    local icon = parent:CreateTexture(nil, layer)
    icon:SetTexture("Interface\\AddOns\\ProfessionKit\\MinimapIcon.tga")
    icon:SetSize(size, size)
    local mask = parent:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(icon)
    icon:AddMaskTexture(mask)
    return icon
end

local function PinLocation(location)
    if not (C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return false end
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(location.mapID) then return false end
    local point = UiMapPoint.CreateFromCoordinates(location.mapID, location.x / 100, location.y / 100)
    C_Map.SetUserWaypoint(point)
    return true
end

local function LevelRange(record)
    if not record.minimum then return "-" end
    if record.minimum == record.maximum then return "Lv " .. record.minimum end
    return "Lv " .. record.minimum .. "-" .. record.maximum
end

local trainerRowHeight = 56
local trainerRowStride = trainerRowHeight + listRowGap

local function ScrollTrainers(view, offset)
    view.offset = math.max(0, math.min(offset, view.maximumOffset))
    Place(view.content, view.viewport, 0, -view.offset)
    if view.maximumOffset > 0 and view.scrollBar:GetValue() ~= view.offset then view.scrollBar:SetValue(view.offset) end
end

local function LayoutTrainers(view, height)
    view.panel:SetHeight(height)
    local top = view.upgrade and 66 or 42
    if view.find:IsShown() then top = top + 30 end
    local visibleHeight = height - top - padding
    local contentHeight = math.max(1, #view.entries * trainerRowStride - listRowGap)
    view.maximumOffset = math.max(0, contentHeight - visibleHeight)
    view.offset = math.min(view.offset, view.maximumOffset)
    Place(view.viewport, view.panel, padding, top)
    view.viewport:SetHeight(visibleHeight)
    view.content:SetHeight(contentHeight)
    Place(view.scrollBar, view.panel, detailWidth - padding - 3, top)
    view.scrollBar.track:SetShown(view.maximumOffset > 0)
    SizeListScrollBar(view.scrollBar, visibleHeight, view.maximumOffset, view.offset)
    ScrollTrainers(view, view.offset)
end

local function BuildTrainerRow(view, index)
    local row = Panel(view.content, view.content:GetWidth(), trainerRowHeight, 0, (index - 1) * trainerRowStride, colors.inset)
    row.name = Text(row, "", 186, 10, 6, 13, colors.accent)
    row.title = Text(row, "", 210, 10, 22, 11)
    row.zone = Text(row, "", 286, 10, 36, 11, colors.muted)
    row.flight = CreateFrame("Frame", nil, row)
    row.flight:SetSize(15, 15)
    Place(row.flight, row, 10, 34)
    row.flight:EnableMouse(true)
    row.flight.icon = row.flight:CreateTexture(nil, "ARTWORK")
    row.flight.icon:SetTexture("Interface\\Minimap\\Tracking\\FlightMaster")
    row.flight.icon:SetSize(15, 15)
    Place(row.flight.icon, row.flight, 0, 0)
    row.upgrade = Text(row, "", 132, 170, 6, 11)
    row.cap = Text(row, "", 106, 196, 22, 11)
    row.upgrade:SetJustifyH("RIGHT")
    row.cap:SetJustifyH("RIGHT")
    row.rankHint = CreateFrame("Frame", nil, row)
    row.rankHint:SetSize(100, 18)
    Place(row.rankHint, row, 202, 3)
    row.rankHint:EnableMouse(true)
    Hint(row.rankHint, "No rank data", "QuestieDB lists this trainer, but the Forever catalog has no rank upgrades recorded for them. Their title alone doesn't tell us their training cap.")
    row.name:SetWordWrap(false)
    row.title:SetWordWrap(false)
    row.zone:SetWordWrap(false)
    row.pin = Button(row, "Pin", 54, 26, 312, 15, function(self)
        if not self.trainer or UI.trainerProfessionID ~= addon.state.professionID then return end
        local success, placed = pcall(PinLocation, self.trainer)
        view.feedback:SetText(success and placed and "Map pin set" or "Pin failed")
    end, "row", 12)
    view.rows[index] = row
    return row
end

local function ShowTrainerLocation(row, trainer)
    local master = trainer.flightMaster
    row.flight:SetShown(master ~= nil)
    local left = master and 29 or 10
    Place(row.zone, row, left, 36)
    row.zone:SetWidth(302 - left)
    row.zone:SetText(trainer.x and ("%s    %.1f, %.1f"):format(trainer.zone, trainer.x, trainer.y) or trainer.zone)
    row.zone:SetTextColor(unpack(trainer.localZone and colors.materialsAvailable or colors.muted))
    if master then
        local destination = trainer.mapID == 1457 and "Rut'theran Village" or trainer.zone
        local details = ("%s    %.1f, %.1f"):format(master.name, master.x, master.y)
        if trainer.flightDistance then
            details = details .. ("\nAbout %d yards from %s in a straight line."):format(math.floor(trainer.flightDistance + 0.5), trainer.name)
        elseif trainer.mapID == 1457 then
            details = details .. "\nPortal to Darnassus."
        end
        Hint(row.flight, "Flight point in " .. destination, details)
    end
end

local function RenderTrainers(view)
    local upgrade = view.upgrade
    view.find:Hide()
    view.firstSource = nil
    for index = 1, math.max(#view.rows, #view.entries) do
        local row = view.rows[index] or BuildTrainerRow(view, index)
        local trainer = view.entries[index]
        row:SetShown(trainer ~= nil)
        row.pin.trainer = trainer and trainer.x and trainer or nil
        row.pin:SetShown(row.pin.trainer ~= nil)
        if trainer then
            ShowTrainerLocation(row, trainer)
            row.rankHint:SetShown(not trainer.teachingCap and not trainer.offersUpgrade)
            local cap = trainer.teachingCap and "Trains to " .. trainer.teachingCap or "No rank data"
            local status = ""
            if trainer.offersUpgrade then
                status = "Teaches " .. upgrade.name
                if upgrade.book then status, cap = "Sells book", "Unlocks " .. upgrade.maximum end
                if upgrade.quest then status, cap = "Offers quest", "Unlocks " .. upgrade.maximum end
                if not view.firstSource then view.firstSource = index end
            elseif trainer.teachingCap and upgrade and not upgrade.book and not upgrade.quest then
                status = "No " .. upgrade.name .. " listed"
            end
            row.upgrade:SetText(status)
            row.upgrade:SetTextColor(unpack(trainer.offersUpgrade and colors.materialsAvailable or colors.muted))
            row.cap:SetText(cap)
            row.cap:SetTextColor(unpack((trainer.offersUpgrade or trainer.teachingCap) and colors.text or colors.muted))
            Place(row.cap, row, 196, status == "" and 6 or 22)
            local firstLine = status == "" and row.cap or row.upgrade
            row.name:SetWidth(282 - math.ceil(firstLine:GetUnboundedStringWidth()))
            row.name:SetText(trainer.name)
            row.name:SetFont(STANDARD_TEXT_FONT, 13, "")
            if row.name:GetUnboundedStringWidth() > row.name:GetWidth() then row.name:SetFont(STANDARD_TEXT_FONT, 11, "") end
            row.title:SetWidth(status == "" and 282 or 282 - math.ceil(row.cap:GetUnboundedStringWidth()))
            row.title:SetText(trainer.title or (trainer.offersUpgrade and upgrade.quest and "Quest giver") or "")
            Hint(row.pin, trainer.name, "Set a map pin in " .. trainer.zone .. ". This replaces your current pin.")
        end
    end
    if view.firstSource and view.firstSource > 1 then
        view.find.label:SetText("Show " .. view.entries[view.firstSource].name)
        view.find:Show()
    end
    LayoutTrainers(view, view.panel:GetHeight())
end

local function ShowTrainerList(view, profession, upgrade)
    view.entries, view.offset = {}, 0
    view.feedback:SetText("")
    Place(view.feedback, view.panel, upgrade and 316 or 242, upgrade and 39 or 14)
    view.summary:SetShown(upgrade ~= nil)
    view.heading:SetFont(STANDARD_TEXT_FONT, 16, "")
    if upgrade then
        local name = upgrade.name .. " " .. profession.name
        local action = "Train " .. name
        if upgrade.quest then
            action = "Complete " .. upgrade.quest
        elseif upgrade.book then
            local book = addon.Client.ItemName(upgrade.book)
            action = "Buy " .. (book or (name .. " book"))
        end
        view.heading:SetText(action)
        local details = {(upgrade.quest or upgrade.book) and (name .. " to " .. upgrade.maximum) or ("New cap " .. upgrade.maximum)}
        if upgrade.cost then details[#details + 1] = "Base cost " .. Model.Money(upgrade.cost) end
        if upgrade.level > 0 then details[#details + 1] = "Requires level " .. upgrade.level end
        view.summary:SetText(table.concat(details, "    "))
        view.summary:SetFont(STANDARD_TEXT_FONT, 12, "")
        if view.summary:GetUnboundedStringWidth() > view.summary:GetWidth() then view.summary:SetFont(STANDARD_TEXT_FONT, 11, "") end
    else
        view.heading:SetText(profession.name .. " trainers")
    end
    if view.heading:GetUnboundedStringWidth() > view.heading:GetWidth() then view.heading:SetFont(STANDARD_TEXT_FONT, 13, "") end
    view.message:SetText("Looking up trainers…")
    RenderTrainers(view)
    addon.Trainers.List(profession.id, upgrade, function(entries)
        if UI.trainerProfessionID ~= profession.id or view.upgrade ~= upgrade then return end
        view.entries = entries or {}
        view.message:SetText(not entries and "Trainer data unavailable." or (#view.entries == 0 and "No friendly trainers found." or ""))
        RenderTrainers(view)
    end)
end

local function ToggleTrainers()
    local profession = UI.selectedProfession
    if not profession then return end
    if UI.trainerProfessionID then
        UI.trainerProfessionID = nil
        UI.RefreshList()
        return
    end
    UI.trainerProfessionID = profession.id
    if UI.equippedPicker then UI.equippedPicker:Hide() end
    UI.RefreshList()
end

local function BuildTrainers()
    local view = {rows = {}}
    UI.trainers = view
    view.toggle = Button(UI.workspace, "Trainers", 68, 28, 192, 9, ToggleTrainers, "row", 12)
    local panel = Panel(UI.workspace, detailWidth, 384, recipeListWidth + 2 * padding, padding, colors.recipeDetail, selectedPanelBackdrop)
    panel:Hide()
    view.panel = panel
    view.heading = Text(panel, "", 310, padding, 13, 16, colors.accent)
    view.summary = Text(panel, "", 300, padding, 39, 12, colors.materialsAvailable)
    view.back = Button(panel, "Back", 66, 24, 328, 8, ToggleTrainers, "row", 12)
    view.feedback = Text(panel, "", 78, 242, 14, 11, colors.accent)
    view.feedback:SetJustifyH("RIGHT")
    view.find = Button(panel, "", 250, 24, padding, 60, function()
        if view.firstSource then ScrollTrainers(view, (view.firstSource - 1) * trainerRowStride) end
    end, "row", 12)
    view.viewport = CreateFrame("Frame", nil, panel)
    view.viewport:SetWidth(detailWidth - padding * 2 - 7)
    view.viewport:SetClipsChildren(true)
    view.message = Text(view.viewport, "", 360, 0, 12, 13, colors.muted)
    view.content = CreateFrame("Frame", nil, view.viewport)
    view.content:SetWidth(view.viewport:GetWidth())
    local function OnWheel(_, delta)
        ScrollTrainers(view, view.offset - delta * trainerRowStride)
    end
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", OnWheel)
    view.scrollBar = BuildListScrollBar(panel, OnWheel)
    view.scrollBar:SetScript("OnValueChanged", function(self, value)
        if not self.updating and view.offset ~= value then ScrollTrainers(view, value) end
    end)
end

local function BuildMiningNodes()
    local view = {rows = {}}
    UI.mining = view
    local panel = Panel(UI.workspace, detailWidth, 384, recipeListWidth + 2 * padding, padding, colors.recipeDetail, selectedPanelBackdrop)
    panel:Hide()
    view.panel = panel
    local function ToggleNodes()
        UI.trainerProfessionID = nil
        panel:SetShown(not panel:IsShown())
        UI.RefreshList()
    end
    view.toggle = Button(UI.workspace, "Nodes", 70, 28, 116, 9, ToggleNodes, "row", 12)
    view.back = Button(panel, "Back", 66, 24, 328, 8, ToggleNodes, "row", 12)
    Text(panel, "Mining nodes", 290, padding, 13, 16, colors.accent)
    view.summary = Text(panel, "", 382, padding, 37, 12, colors.text)
    Text(panel, "Node", 194, padding, 59, 12, colors.accent)
    Text(panel, "Required skill", 90, 208, 59, 12, colors.accent):SetJustifyH("RIGHT")
    Text(panel, "Status", 90, 304, 59, 12, colors.accent):SetJustifyH("RIGHT")
    for index, node in ipairs(addon.Gathering.MiningNodes) do
        local row = CreateFrame("Frame", nil, panel)
        row:SetSize(382, 20)
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", padding, -76 - (index - 1) * 20)
        row:EnableMouse(true)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
        row.name = Text(row, node.name, 199, 22, 3, 12)
        row.skill = Text(row, node.skill, 58, 228, 3, 12)
        row.skill:SetJustifyH("RIGHT")
        row.status = Text(row, "", 90, 292, 3, 12)
        row.status:SetJustifyH("RIGHT")
        UI.SetTooltipLink(row, "item:" .. node.itemID)
        view.rows[index] = row
    end
end

local function UpdateMiningNodes(profession)
    local view = UI.mining
    local skill = profession.rank + profession.bonus
    local nextSkill
    for index, node in ipairs(addon.Gathering.MiningNodes) do
        local row = view.rows[index]
        local remaining = node.skill - skill
        if remaining > 0 and not nextSkill then nextSkill = node.skill end
        local canMine = remaining <= 0
        local color = canMine and colors.text or node.skill == nextSkill and colors.accent or colors.muted
        row.name:SetTextColor(unpack(color))
        row.skill:SetTextColor(unpack(color))
        row.status:SetTextColor(unpack(canMine and colors.materialsAvailable or color))
        row.status:SetText(canMine and "Can mine" or remaining .. " more")
        local icon = select(5, C_Item.GetItemInfoInstant(node.itemID))
        row.icon:SetTexture(icon or 134400)
        row.icon:SetDesaturated(not canMine)
    end
    local bonus = profession.bonus > 0 and (" (+" .. profession.bonus .. " bonus)") or ""
    local summary = "Mining " .. skill .. bonus .. "  -  "
    if not nextSkill then
        summary = summary .. "All listed nodes unlocked"
    elseif nextSkill > 300 then
        summary = summary .. "Obsidian requires bonus skill"
    else
        summary = summary .. "Next unlock at " .. nextSkill
    end
    view.summary:SetText(summary)
end

local function BuildGathering()
    local view = {steps = {}}
    UI.gathering = view
    view.toggle = Button(UI.workspace, "Recipes", 70, 28, 116, 9, function()
        UI.trainerProfessionID = nil
        addon.state.gatheringRecipes = UI.showingGathering and addon.state.professionID or nil
        UI.Refresh()
    end, "row", 12)
    view.progress = Panel(UI.workspace, recipeListWidth, 350, padding, 46, colors.inset)
    local panel = view.progress
    view.heading = Text(panel, "", 320, 16, 15, 12, colors.muted)
    view.current = Text(panel, "", 324, 16, 36, 18, colors.materialsAvailable)
    view.bar = CreateFrame("StatusBar", nil, panel, "BackdropTemplate")
    view.bar:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -68)
    view.bar:SetSize(322, 12)
    view.bar:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8X8"})
    view.bar:SetBackdropColor(0.18, 0.15, 0.1, 1)
    view.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    view.bar:SetStatusBarColor(1, 0.72, 0.12)
    view.nextGoal = Text(panel, "", 322, 16, 91, 12)
    view.unlocks = Panel(UI.workspace, detailWidth, 382, recipeListWidth + padding * 2, padding, colors.recipeDetail, selectedPanelBackdrop)
    Text(view.unlocks, "Required skill", 105, 16, 16, 12, colors.accent)
    view.column = Text(view.unlocks, "", 250, 130, 16, 12, colors.accent)
    for index = 1, 12 do
        local top = 48 + (index - 1) * 27
        view.steps[index] = {skill = Text(view.unlocks, "", 100, 16, top, 13), name = Text(view.unlocks, "", 260, 130, top, 13)}
    end
    view.rangeHeading = Text(panel, "", 322, 16, 15, 12, colors.accent)
    view.segments = {}
    for index, color in ipairs({colors.materialsAvailable, colors.accent, colors.trainingCap}) do
        local fill = panel:CreateTexture(nil, "ARTWORK")
        fill:SetColorTexture(color[1], color[2], color[3], 1)
        local label = Text(panel, "", 64, 0, 57, 11, color)
        label:SetJustifyH("CENTER")
        view.segments[index] = {fill = fill, label = label}
    end
end

local function UpdateSkinningRange(view)
    local bands = view.bands
    view.rangeHeading:SetShown(bands ~= nil)
    if bands then view.rangeHeading:SetText("Estimated skill-up range    " .. LevelRange(bands)) end
    -- Narrow bands at low ranks still need room for the full label.
    local rightLimit = 322
    for index = #view.segments, 1, -1 do
        local segment = view.segments[index]
        local band = bands and bands[index]
        local visible = band and band.minimum ~= nil or false
        segment.fill:SetShown(visible)
        segment.label:SetShown(visible)
        if visible then
            local widthPerLevel = 322 / (bands.maximum - bands.minimum + 1)
            local left = math.floor((band.minimum - bands.minimum) * widthPerLevel + 0.5)
            local right = math.floor((band.maximum - bands.minimum + 1) * widthPerLevel + 0.5)
            Place(segment.fill, view.progress, 16 + left, 38)
            segment.fill:SetSize(right - left - (right == 322 and 0 or 2), 11)
            local labelWidth = segment.label:GetWidth()
            local labelLeft = math.max(0, math.min(rightLimit - labelWidth, (left + right - labelWidth) / 2))
            Place(segment.label, view.progress, 16 + labelLeft, 57)
            rightLimit = labelLeft
            segment.label:SetText(band.label .. "\n" .. LevelRange(band))
        end
    end
end

local function UpdateGathering(profession)
    local view = UI.gathering
    local skinning = profession.id == 393
    local steps, current, skill = addon.Gathering.Progress(profession)
    local nextStep = steps[current + 1]
    local bonus = profession.bonus > 0 and ("   (+" .. profession.bonus .. " bonus)") or ""
    local capped = profession.rank >= profession.maximum
    view.bands = skinning and not capped and addon.Gathering.SkinningBands(profession) or nil
    view.heading:SetText((skinning and "Highest skinnable level" or "Latest herbs unlocked") .. bonus)
    view.current:SetText(steps[current][2])
    UpdateSkinningRange(view)
    view.bar:SetShown(not skinning)
    local headingTop = view.bands and 108 or 15
    Place(view.heading, view.progress, 16, headingTop)
    Place(view.current, view.progress, 16, headingTop + 21)
    Place(view.nextGoal, view.progress, 16, skinning and headingTop + 51 or 91)
    view.progress:SetHeight(skinning and headingTop + 85 or 126)
    view.column:SetText(skinning and "Creature level" or "Herb")
    view.bar:SetMinMaxValues(0, math.max(1, profession.maximum))
    view.bar:SetValue(profession.rank)
    local message
    local upgrade = addon.Trainers.NextRank(profession)
    if upgrade then
        message = "Train " .. upgrade.name .. " " .. profession.name .. " to reach " .. upgrade.maximum .. "."
    elseif nextStep then
        local remaining = nextStep[1] - skill
        message = remaining .. (remaining == 1 and " point to " or " points to ") .. nextStep[2] .. " at " .. nextStep[1]
    else
        message = "All listed skill requirements met."
    end
    view.nextGoal:SetText(message)
    local start = math.max(1, math.min(current - 2, #steps - #view.steps + 1))
    for index, line in ipairs(view.steps) do
        local step = steps[start + index - 1]
        local visible = step ~= nil
        line.skill:SetShown(visible)
        line.name:SetShown(visible)
        if visible then
            local color = step == steps[current] and colors.materialsAvailable or step[1] < skill and colors.muted or colors.text
            line.skill:SetText(step[1])
            line.name:SetText(step[2])
            line.skill:SetTextColor(unpack(color))
            line.name:SetTextColor(unpack(color))
        end
    end
end

function UI.Build()
    if UI.frame then return end
    local frame = CreateFrame("Frame", "ProfessionKitFrame", UIParent, "BasicFrameTemplate")
    UI.frame = frame
    frame:Hide()
    frame:HookScript("OnShow", function() addon.Diagnostics.ObserveWindow("opened") end)
    frame:SetSize(windowWidth, 500)
    frame:SetPoint("CENTER")
    frame:SetScale(math.min(1, (UIParent:GetWidth() - 40) / windowWidth, (UIParent:GetHeight() - 60) / 500))
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    local function SavePosition()
        local point, _, relativePoint, x, y = frame:GetPoint()
        ProfessionKitDB.position = {point, relativePoint, x, y}
    end
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition()
    end)
    frame.TitleText:SetText("ProfessionKit")
    local titleIcon = UI.CreateFieldKitIcon(frame, 16, "OVERLAY")
    titleIcon:SetPoint("RIGHT", frame.TitleText, "CENTER", -math.ceil(frame.TitleText:GetUnboundedStringWidth() / 2) - 4, 0)
    SetTextureWithAddressModeOptions(frame.Bg, "Profession-Background-Overview")
    frame.CloseButton:SetScript("OnClick", function() frame:Hide() end)
    if ProfessionKitDB.position then
        local position = ProfessionKitDB.position
        frame:ClearAllPoints()
        frame:SetPoint(position[1], UIParent, position[2], position[3], position[4])
    end
    tinsert(UISpecialFrames, "ProfessionKitFrame")
    UI.native = Button(frame, "Vanilla professions", 174, 22, windowWidth - 210, 2, function() addon.Native() end)
    local backArrow = UI.native:CreateTexture(nil, "OVERLAY")
    backArrow:SetTexture("Interface\\MINIMAP\\MiniMap-QuestArrow")
    backArrow:SetTexCoord(4 / 32, 27 / 32, 4 / 32, 27 / 32)
    backArrow:SetRotation(math.pi / 2)
    backArrow:SetSize(11, 11)
    backArrow:SetPoint("RIGHT", UI.native.label, "CENTER", -math.ceil(UI.native.label:GetUnboundedStringWidth() / 2) - 4, 0)

    UI.workspace = Panel(frame, workspaceWidth, 450, navigationWidth + padding, workspaceTop, colors.selected, selectedPanelBackdrop)
    UI.navigation = Panel(frame, navigationWidth, 450, padding, workspaceTop)
    Text(UI.navigation, "Professions", navigationWidth - padding * 2, padding, padding, 13, colors.accent)
    UI.professionButtons = {}
    for index = 1, 7 do
        local button = Button(UI.navigation, "", navigationWidth - padding * 2, professionRowHeight, padding, professionListTop + (index - 1) * professionRowStride, function(self) addon.Open(self.profession.id) end, "row")
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(24, 24)
        button.icon:SetPoint("LEFT", padding, 0)
        button.label:ClearAllPoints()
        button.label:SetPoint("TOPLEFT", 48, -padding)
        button.label:SetWidth(navigationWidth - padding * 3 - 48)
        button.label:SetWordWrap(false)
        button.label:SetJustifyH("LEFT")
        button.rank = Text(button, "", navigationWidth - padding * 3 - 48, 48, padding + 18, 10, colors.muted)
        button.connector = CreateTabConnector(button, colors.selected)
        button.station = CreateFrame("Frame", nil, button, "BackdropTemplate")
        button.station:SetSize(20, 20)
        button.station:SetPoint("BOTTOMRIGHT", button, "BOTTOMLEFT", stationBadgeRight, 5)
        button.station:SetBackdrop({edgeFile = panelBackdrop.edgeFile, edgeSize = 8})
        button.station:EnableMouse(true)
        button.station.icon = button.station:CreateTexture(nil, "ARTWORK")
        button.station.icon:SetSize(16, 16)
        button.station.icon:SetPoint("CENTER", button.station, "CENTER", 0, 0)
        button.station:Hide()
        UI.professionButtons[index] = button
    end
    BuildTrainers()
    BuildMiningNodes()
    local professionLevelWidth = 102
    UI.title = Text(UI.workspace, "Choose a profession", 178, padding, padding, 21, colors.accent)
    UI.rank = Text(UI.workspace, "", professionLevelWidth, padding + recipeListWidth - professionLevelWidth, padding + 4, 12, colors.accent)
    UI.rank:SetJustifyH("RIGHT")
    UI.search = Edit(UI.workspace, recipeListWidth - 104, 28, padding, 44, 6)
    UI.searchPlaceholder = Text(UI.search, "Search recipes", recipeListWidth - 116, 0, 0, 11, colors.muted)
    CenterText(UI.searchPlaceholder, UI.search, 0, 0, 14)
    UI.loadRecipes = Button(UI.workspace, "Load recipes", 98, 28, 268, 44, function() addon.PrepareSelectedProfession() end, "row", 11)
    UI.loadRecipes:Hide()
    UI.showUnlearned = CreateFrame("CheckButton", nil, UI.workspace, "UICheckButtonTemplate")
    UI.showUnlearned:SetSize(24, 24)
    UI.showUnlearned:SetPoint("TOPLEFT", UI.workspace, "TOPLEFT", 273, -79)
    UI.showUnlearned:SetHitRectInsets(0, -67, 0, 0)
    Text(UI.showUnlearned, "Unlearned", 68, 26, 5, 11)
    UI.showUnlearned:SetScript("OnClick", function(self)
        local started = debugprofilestop and debugprofilestop()
        addon.state.showUnlearned = self:GetChecked() == true
        if addon.state.showUnlearned then maximumRecipeSkill = {} end
        UpdateSkillSlider(UI.selectedProfession)
        addon.Client.WithRefreshItems(UI.RefreshList, true, true)
        addon.Diagnostics.ObserveWindow("unlearnedChanged", started)
    end)
    Hint(UI.showUnlearned, "Show unlearned recipes", "Browse recipes you can learn. Pinned recipes stay visible when this filter is off.")
    UI.search:SetScript("OnTextChanged", function(self)
        addon.state.query = self:GetText()
        UI.searchPlaceholder:SetShown(self:GetText() == "")
        UI.recipeScrollOffset = 0
        UI.RefreshList()
    end)
    UI.sortLabel = Text(UI.workspace, "Sort", 28, padding, 85, 11, colors.muted)
    local function SortButton(label, sort, width, left)
        return Button(UI.workspace, label, width, 30, left, 76, function()
            if addon.state.professionID == 333 then addon.state.enchantingSort = sort
            else addon.state.sort = sort end
            UI.recipeScrollOffset = 0
            UI.RefreshList()
        end, "row", 12)
    end
    UI.skillSort = SortButton("Skill-ups", "skill", 74, 44)
    UI.equipmentSort = SortButton("By slot", "equipment", 74, 44)
    Hint(UI.equipmentSort, "Enchants by equipment slot", "Each slot lists higher training ranks first, with stronger versions of the same stat above weaker ones. Equipped marks an effect on your worn gear.")
    UI.priceSort = SortButton("Sale value", "auction", 80, 122)
    UI.marginSort = SortButton("Margin", "margin", 62, 206)
    Hint(UI.marginSort, "Margin per craft", "The w/ bag mats line appears when you own any required reagent. Recipes rank by the margin after buying shortages. The w/ AH mats line prices every reagent at auction. Both use one craft's minimum output after the AH cut (5%, or 15% at a Blackwater auctioneer).")
    Hint(UI.skillSort, "Estimated skill-ups", "Each row estimates the skill points from the crafts your bags cover. Select a recipe to see the next difficulty change or trained cap and the estimated materials still needed. Allow about 1 craft per skill-up on orange, 2 on yellow and 5 on green for a single-point recipe. Actual gains vary.")
    Hint(UI.priceSort, "Auction sale value", "Shows the gross auction value of one craft's minimum output. For recipes you can make, also shows the value of the whole batch. Rows rank by batch value when available and by one craft otherwise.")
    BuildSkillSlider()
    UI.list = Panel(UI.workspace, recipeListWidth, 490, padding, recipeListTop, colors.inset)
    UI.rankHeading = Text(UI.list, "", 210, padding + recipeRight - 210, padding, 11, colors.white)
    UI.rankHeading:SetJustifyH("RIGHT")
    UI.list:EnableMouseWheel(true)
    UI.list:SetScript("OnMouseWheel", ScrollRecipesWithWheel)
    UI.recipeViewport = CreateFrame("Frame", nil, UI.list)
    -- Clip vertically while leaving room for the selected tab to meet the detail panel.
    UI.recipeViewport:SetWidth(recipeListWidth + padding + 6)
    UI.recipeViewport:SetClipsChildren(true)
    UI.recipeListContent = CreateFrame("Frame", nil, UI.recipeViewport)
    UI.recipeListContent:SetAllPoints(UI.recipeViewport)
    BuildRecipeScrollBar()
    UI.recipeButtons = {}
    UI.recipeMeasures, UI.skillIconWidths = {}, {}
    for _, size in ipairs({10, 11, 12}) do
        local measure = Text(UI.list, "", 1, 0, 0, size)
        measure:SetWordWrap(false)
        measure:Hide()
        UI.recipeMeasures[size] = measure
    end
    UI.nameMeasure = Text(UI.list, "", 1, 0, 0, 12)
    UI.nameMeasure:SetWordWrap(true)
    UI.nameMeasure:Hide()
    local atlasMeasure = UI.list:CreateTexture(nil, "ARTWORK")
    atlasMeasure:Hide()
    for _, atlas in pairs(skillAtlases) do
        atlasMeasure:SetAtlas(atlas, true)
        UI.skillIconWidths[atlas] = atlasMeasure:GetWidth()
    end
    UI.recipeHeadings = {}
    for _, section in ipairs({"Pinned", "Recipes", "Camping"}) do
        UI.recipeHeadings[section] = Text(UI.recipeListContent, section, recipeTileWidth, 0, 0, 13, colors.accent)
    end
    for index = 1, defaultMaximumVisibleRecipes do CreateRecipeButton(index) end
    UI.craftWheel = CreateCraftWheel(UI.list)
    UI.listEmpty = Text(UI.list, "Open a profession to load recipes.", recipeListWidth - 32, 16, 16, 13, colors.muted)
    UI.listCount = Text(UI.workspace, "", recipeListWidth, 14, 620, 10, colors.muted)
    BuildGathering()
    UI.detail = Panel(UI.workspace, detailWidth, 366, recipeListWidth + padding * 2, padding, colors.recipeDetail, selectedPanelBackdrop)
    UI.outputIcon = UI.detail:CreateTexture(nil, "ARTWORK")
    UI.outputIcon:SetSize(detailHeaderIconSize, detailHeaderIconSize)
    UI.outputIcon:SetPoint("TOPLEFT", padding, -padding)
    UI.recipeTitle = Text(UI.detail, "Select a recipe", auctionColumn - detailHeaderTextLeft - padding, detailHeaderTextLeft, padding, 19, colors.accent)
    UI.recipeTitle:SetWordWrap(false)
    UI.recipeCategory = Text(UI.detail, "", auctionColumn - detailHeaderTextLeft - padding, detailHeaderTextLeft, 38, 11, colors.muted)
    UI.recipeCategory:SetWordWrap(false)
    UI.market = Text(UI.detail, "", detailWidth - auctionColumn - padding, auctionColumn, 14, 11, colors.muted)
    UI.market:SetJustifyH("RIGHT")
    UI.pinRecipe = Button(UI.detail, "Pin recipe", 112, pinButtonHeight, padding, pinButtonTop, function()
        local recipe = UI.selectedRecipe
        if not recipe then return end
        local pinnedRecipes = ProfessionKitDB.pinnedRecipes
        if pinnedRecipes[recipe.id] then pinnedRecipes[recipe.id] = nil else pinnedRecipes[recipe.id] = true end
        UI.RefreshList(true)
    end, "row")
    Hint(UI.pinRecipe, "Pinned recipes", "Keep favorite recipes at the top of this profession’s recipe list.")
    UI.materialHeadings = {
        Text(UI.detail, "Materials (owned / needed)", vendorColumn - padding * 2, padding, materialsHeadingTop, 11, colors.muted),
        Text(UI.detail, "From Vendor", 76, vendorColumn, materialsHeadingTop, 11, colors.muted),
        Text(UI.detail, "AH / each", 80, auctionColumn, materialsHeadingTop, 11, colors.muted),
    }
    UI.sourceHeading = Text(UI.detail, "Where to learn", detailWidth - 2 * padding, padding, materialsHeadingTop, 14, colors.accent)
    UI.sourceScroll = CreateFrame("ScrollFrame", nil, UI.detail, "UIPanelScrollFrameTemplate")
    UI.sourceScroll:SetPoint("TOPLEFT", UI.detail, "TOPLEFT", padding, -materialsTop)
    UI.sourceScroll:SetWidth(detailWidth - 4 * padding)
    UI.sourceContent = CreateFrame("Frame", nil, UI.sourceScroll)
    UI.sourceContent:SetWidth(UI.sourceScroll:GetWidth())
    UI.sourceScroll:SetScrollChild(UI.sourceContent)
    UI.sourceRows = {}
    UI.sourceTrainers = Button(UI.detail, "View trainers", 126, 28, padding, materialsTop, ToggleTrainers, "row", 12)
    UI.materialScroll = CreateFrame("ScrollFrame", nil, UI.detail, "UIPanelScrollFrameTemplate")
    UI.materialScroll:SetSize(detailWidth - padding * 2, materialRowHeight)
    UI.materialScroll:SetPoint("TOPLEFT", 12, -materialsTop)
    UI.materialContent = CreateFrame("Frame", nil, UI.materialScroll)
    UI.materialContent:SetSize(detailWidth - padding * 2, materialRowHeight)
    UI.materialScroll:SetScrollChild(UI.materialContent)
    UI.materialRows = {}
    UI.materialNotice = Text(UI.detail, "", detailWidth - 2 * padding, padding, materialsTop, 11, colors.muted)
    UI.materialNotice:Hide()
    UI.skillPlan = Text(UI.detail, "", detailWidth - 2 * padding, padding, materialsTop, 12, colors.text)
    UI.skillPlan:Hide()
    UI.conversionArrow = CreateFrame("Frame", nil, UI.detail)
    UI.conversionArrow:SetSize(36, 36)
    local arrow = UI.conversionArrow:CreateTexture(nil, "ARTWORK")
    arrow:SetSize(34, 34)
    arrow:SetPoint("CENTER", UI.conversionArrow, "CENTER", 0, 0)
    arrow:SetTexture("Interface\\MINIMAP\\MiniMap-QuestArrow")
    -- Trim transparent margins so the gold arrow fills the existing connector space.
    arrow:SetTexCoord(4 / 32, 27 / 32, 4 / 32, 27 / 32)
    arrow:SetRotation(math.pi)
    UI.requirements = Text(UI.detail, "", detailWidth - padding * 2, padding, 248, 13, colors.error)
    UI.requirements:SetJustifyH("CENTER")
    UI.outputHeading = Text(UI.detail, "Output per craft", vendorColumn - padding * 2, padding, 152, 11, colors.muted)
    UI.vendorHeading = Text(UI.detail, "Vendor", 76, vendorColumn, 152, 11, colors.muted)
    UI.auctionHeading = Text(UI.detail, "AH", 80, auctionColumn, 152, 11, colors.muted)
    UI.outputRow = UI.MakeItemRow(UI.detail, 12, 168)
    UI.batchTotals = CreateFrame("Frame", nil, UI.detail)
    UI.batchTotals:SetWidth(detailWidth - 2 * padding)
    UI.batchTotals.label = Text(UI.batchTotals, "Total", vendorColumn - padding - 6, 0, 0, 11, colors.text)
    UI.batchTotals.label:SetJustifyH("RIGHT")
    UI.batchTotals.vendor = Text(UI.batchTotals, "", auctionColumn - vendorColumn - 4, vendorColumn - padding, 0, 11)
    UI.batchTotals.auction = Text(UI.batchTotals, "", detailWidth - auctionColumn - padding, auctionColumn - padding, 0, 11)
    UI.targetPanel = Panel(UI.detail, detailWidth - padding * 2, 74, padding, 168)
    local targetSlotSize = detailHeaderIconSize + 8
    local targetTextLeft = targetSlotSize + 16
    UI.targetSlot = Button(UI.targetPanel, "", targetSlotSize, targetSlotSize, 8, 8, function(_, mouseButton)
        if InCombatLockdown() then return end
        if mouseButton == "RightButton" then addon.Targets.Clear()
        elseif C_Cursor and C_Cursor.GetCursorItem and C_Cursor.GetCursorItem() then addon.Targets.Drop(UI.selectedRecipe)
        else OpenAllBags() end
        UI.Detail(UI.selectedRecipe)
    end, "row")
    UI.targetSlot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    UI.targetSlot:SetScript("OnReceiveDrag", function()
        addon.Targets.Drop(UI.selectedRecipe)
        UI.Detail(UI.selectedRecipe)
    end)
    UI.targetIcon = UI.targetSlot:CreateTexture(nil, "ARTWORK")
    UI.targetIcon:SetSize(detailHeaderIconSize, detailHeaderIconSize)
    UI.targetIcon:SetPoint("CENTER", UI.targetSlot, "CENTER", 0, 0)
    UI.targetName = Text(UI.targetPanel, "", UI.targetPanel:GetWidth() - targetTextLeft - padding, targetTextLeft, 10, 12, colors.text)
    UI.targetName:SetWordWrap(false)
    UI.targetHint = Text(UI.targetPanel, "Click slot to open bags.\nDrag an item here.", 196, targetTextLeft, 32, 10, colors.muted)
    UI.equipped = Button(UI.targetPanel, "Equipped…", 88, 26, detailWidth - padding * 3 - 88, 40, function() UI.ToggleEquippedPicker() end)
    UI.enchantEffect = Text(UI.detail, "", detailWidth - padding * 2, padding, 250, 12, colors.text)
    UI.targetPanel:Hide()
    UI.enchantEffect:Hide()
    local function CreateClicked(button)
        local pressedRecipe = button.pressedRecipe
        local pressedProfession = button.pressedProfession
        button.pressedRecipe, button.pressedProfession = nil, nil
        if pressedProfession and (pressedProfession ~= addon.state.professionID or pressedRecipe ~= addon.state.selected) then return end
        addon.Craft(button == UI.createAll)
    end
    UI.createAll = CraftButton(120, "Create all", CreateClicked)
    UI.create = CraftButton(100, "Create", CreateClicked)
    for _, button in ipairs({UI.create, UI.createAll}) do
        button:SetScript("OnMouseDown", function(self, mouseButton)
            if mouseButton == "LeftButton" and self:IsEnabled() then
                self.pressedRecipe, self.pressedProfession = addon.state.selected, addon.state.professionID
                addon.PrepareSelectedProfession()
            end
        end)
    end
    UI.minus = QuantityButton(-1)
    UI.minus:SetPoint("LEFT", UI.create, "RIGHT", padding, 0)
    UI.quantity = Edit(UI.detail, controlHeight, controlHeight, 0, 0, 2)
    UI.quantity.background:ClearAllPoints()
    UI.quantity.background:SetPoint("LEFT", UI.minus, "RIGHT", padding, 0)
    UI.quantity:SetFont(STANDARD_TEXT_FONT, 11, "")
    UI.quantity:SetJustifyH("CENTER")
    UI.quantity:SetNumeric(true)
    UI.quantity:SetMaxLetters(5)
    UI.quantity:SetText("1")
    UI.quantity:SetScript("OnTextChanged", function() addon.state.craftFailure = nil; UI.RefreshCraftButtons() end)
    UI.plus = QuantityButton(1)
    UI.plus:SetPoint("LEFT", UI.quantity.background, "RIGHT", padding, 0)
    UI.recipeStatus = Text(UI.detail, "", detailWidth - padding * 2, padding, 286, 11, colors.muted)
    UI.craftingPanel = Panel(UI.workspace, detailWidth, craftingPanelHeight, 0, 0)
    UI.craftingPanel:SetBackdropBorderColor(unpack(colors.accent))
    UI.craftingPanel:ClearAllPoints()
    UI.craftingPanel:SetPoint("BOTTOMRIGHT", UI.workspace, "BOTTOMRIGHT", -padding, padding)
    UI.craftingPanel:Hide()
    UI.craftIcon = UI.craftingPanel:CreateTexture(nil, "ARTWORK")
    UI.craftIcon:SetSize(22, 22)
    UI.craftIcon:SetPoint("TOPLEFT", padding, -padding)
    UI.craftName = Text(UI.craftingPanel, "", detailWidth - padding * 2 - 28, padding + 28, padding + 4, 12, colors.accent)
    UI.craftName:SetWordWrap(false)
    UI.craftStatus = Text(UI.craftingPanel, "", detailWidth - padding * 2, padding, padding, 11, colors.text)
    UI.craftProgress = CreateFrame("StatusBar", nil, UI.craftingPanel, "BackdropTemplate")
    UI.craftProgress:SetSize(116, craftProgressHeight)
    UI.craftProgress:SetBackdrop(panelBackdrop)
    UI.craftProgress:SetBackdropColor(0.08, 0.06, 0.03, 1)
    UI.craftProgress:SetBackdropBorderColor(unpack(colors.border))
    UI.craftProgress:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    UI.craftProgress:SetStatusBarColor(1, 0.72, 0.12)
    UI.craftProgress:SetMinMaxValues(0, 1)
    UI.craftProgress:SetValue(0)
    UI.craftRemaining = Text(UI.craftProgress, "", 104, 0, 0, 11, {1, 1, 1})
    UI.craftRemaining:ClearAllPoints()
    UI.craftRemaining:SetPoint("CENTER", UI.craftProgress, "CENTER", 0, 0)
    UI.craftRemaining:SetHeight(14)
    UI.craftRemaining:SetJustifyH("CENTER")
    UI.craftRemaining:SetWordWrap(false)
    UI.craftRemaining:SetShadowColor(0, 0, 0, 1)
    UI.craftRemaining:SetShadowOffset(1, -1)
    UI.craftProgress:Hide()
    UI.craftingPanel:SetScript("OnUpdate", function(self, elapsed)
        self.elapsed = (self.elapsed or 0) + elapsed
        if self.elapsed < 0.05 then return end
        self.elapsed = 0
        UI.RefreshCraftProgress()
    end)
    Hint(UI.craftProgress, "Batch progress", "Estimated progress through the entire batch, including the current craft. Uses the same live cast timing as the remaining-time estimate.")
    local grip = CreateFrame("Button", nil, frame)
    UI.heightGrip = grip
    grip:SetSize(18, 18)
    grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    Hint(grip, "Resize height", "Drag up or down to change the window height.")
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnDragStart", function()
        UI.resizeStartHeight = frame:GetHeight()
        frame:StartSizing("BOTTOM")
    end)
    local function FinishResize()
        if not UI.resizeStartHeight then return end
        frame:StopMovingOrSizing()
        local height = math.floor(frame:GetHeight() + 0.5)
        if height ~= math.floor(UI.resizeStartHeight + 0.5) then
            ProfessionKitDB.windowHeight = height
            SavePosition()
        end
        UI.resizeStartHeight = nil
        UI.LayoutWindow()
    end
    grip:SetScript("OnDragStop", FinishResize)
    frame:HookScript("OnSizeChanged", function()
        if UI.resizeStartHeight then UI.LayoutWindow() end
    end)
    frame:SetScript("OnHide", function()
        UI.trainerProfessionID = nil
        UI.mining.panel:Hide()
        FinishResize()
        addon.Closed()
    end)
end

function UI.MakeItemRow(parent, x, y)
    local row = Panel(parent, detailWidth - padding * 2, materialRowHeight, x, y, colors.inset)
    row:EnableMouse(true)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(itemRowIconSize, itemRowIconSize)
    row.icon:SetPoint("LEFT", itemRowPadding, 0)
    row.name = Text(row, "", vendorColumn - padding * 2 - itemRowTextLeft, itemRowTextLeft, padding, 11)
    row.name:SetWordWrap(true)
    row.vendor = Text(row, "", 76, vendorColumn - padding, padding, 11)
    row.auction = Text(row, "", 80, auctionColumn - padding, padding, 11)
    CenterText(row.name, row, itemRowTextLeft, 0, itemRowIconSize)
    CenterText(row.vendor, row, vendorColumn - padding)
    CenterText(row.auction, row, auctionColumn - padding)
    row.vendor:SetWordWrap(false)
    row.auction:SetWordWrap(false)
    return row
end

function UI.SetQuantity(value)
    UI.quantity:SetText(tostring(math.max(1, math.floor(value))))
end

function UI.ToggleSettings()
    if not UI.settings then
        local frame = CreateFrame("Frame", "ProfessionKitSettingsFrame", UIParent, "BasicFrameTemplate")
        UI.settings = frame
        frame:Hide()
        frame:SetSize(356, 132)
        frame:SetPoint("TOPRIGHT", addon.launcher, "BOTTOMLEFT", -padding, -padding)
        frame:SetFrameStrata("DIALOG")
        frame:SetClampedToScreen(true)
        frame:EnableMouse(true)
        frame.TitleText:SetText("ProfessionKit settings")
        SetTextureWithAddressModeOptions(frame.Bg, "Profession-Background-Overview")
        frame.CloseButton:SetScript("OnClick", function() frame:Hide() end)
        tinsert(UISpecialFrames, "ProfessionKitSettingsFrame")

        local checkbox = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
        UI.replaceNativeCheckbox = checkbox
        checkbox:SetSize(26, 26)
        checkbox:SetPoint("TOPLEFT", padding, -40)
        checkbox:SetHitRectInsets(0, -300, 0, 0)
        local label = Text(frame, "Replace the normal professions window", 300, 44, 45, 12)
        label:SetWordWrap(false)
        checkbox:SetScript("OnClick", function(self)
            ProfessionKitDB.replaceNative = self:GetChecked() and true or false
        end)
        Text(frame, "Applies the next time you open a profession.\nLeft-click the minimap icon to open ProfessionKit anytime.", 332, padding, 78, 11, colors.muted)
    end
    UI.replaceNativeCheckbox:SetChecked(ProfessionKitDB.replaceNative)
    UI.settings:SetShown(not UI.settings:IsShown())
end

local function MaximumWindowHeight()
    local widthScale = math.min(1, (UIParent:GetWidth() - 40) / windowWidth)
    return (UIParent:GetHeight() - 60) / widthScale
end

local function PreferredWindowHeight()
    if UI.resizeStartHeight then return UI.frame:GetHeight() end
    return ProfessionKitDB.windowHeight
end

local function LayoutRecipeList(workspaceHeight, craftingHeight)
    local contentHeight = UI.recipeContentHeight
    local availableListHeight = workspaceHeight - recipeListTop - padding
    local canScroll = contentHeight - availableListHeight > 0.5
    local listHeight = canScroll and availableListHeight - 14 - padding or contentHeight
    local viewportHeight = listHeight - recipeListTopInset - padding
    UI.list:SetHeight(listHeight)
    UI.recipeViewport:SetHeight(viewportHeight)
    Place(UI.listCount, UI.workspace, padding, recipeListTop + listHeight + padding)
    UI.listCount:SetShown(canScroll)
    local maximumDetailHeight = workspaceHeight - padding * 2 - craftingHeight
    UI.RenderRecipeRows(maximumDetailHeight, viewportHeight, contentHeight - listHeight)
    UI.detail:SetHeight(math.max(UI.detailContentHeight, UI.selectedRecipeBottom or 0))
end

function UI.LayoutWindow()
    local navigationBottom = professionListTop + (UI.professionCount or 0) * professionRowStride
    local craftingHeight = addon.state.craftRequest and craftingPanelHeight + padding or 0
    local contentMinimum = UI.showingGathering and 408 or math.max(recipeListTop + 86, UI.detailContentHeight + padding * 2)
    if UI.trainerProfessionID or UI.mining.panel:IsShown() then contentMinimum = math.max(contentMinimum, 408) end
    local minimumHeight = workspaceTop + padding + math.max(contentMinimum + craftingHeight, navigationBottom)
    local maximumHeight = math.max(minimumHeight, MaximumWindowHeight())
    if UI.minimumWindowHeight ~= minimumHeight or UI.maximumWindowHeight ~= maximumHeight then
        UI.minimumWindowHeight, UI.maximumWindowHeight = minimumHeight, maximumHeight
        UI.frame:SetResizeBounds(windowWidth, minimumHeight, windowWidth, maximumHeight)
    end
    local automaticHeight = minimumHeight
    if not UI.showingGathering then
        local lastAutomaticRow = UI.recipeLayouts and UI.recipeLayouts[defaultMaximumVisibleRecipes]
        local automaticListHeight = lastAutomaticRow and UI.recipeTops[defaultMaximumVisibleRecipes] + lastAutomaticRow.height + recipeListTopInset + padding or UI.recipeContentHeight
        automaticHeight = workspaceTop + padding + recipeListTop + automaticListHeight + padding
    end
    local windowHeight = math.max(minimumHeight, math.min(PreferredWindowHeight() or automaticHeight, maximumHeight))
    local workspaceHeight = windowHeight - workspaceTop - padding
    if UI.trainerProfessionID then LayoutTrainers(UI.trainers, workspaceHeight - padding * 2 - craftingHeight) end
    if not UI.showingGathering then
        LayoutRecipeList(workspaceHeight, craftingHeight)
    end
    UI.workspace:SetHeight(workspaceHeight)
    UI.navigation:SetHeight(workspaceHeight)
    if not UI.resizeStartHeight and math.abs(UI.frame:GetHeight() - windowHeight) > 0.001 then UI.frame:SetHeight(windowHeight) end
    local scale = math.min(1, (UIParent:GetWidth() - 40) / windowWidth, (UIParent:GetHeight() - 60) / windowHeight)
    if math.abs(UI.frame:GetScale() - scale) > 0.000001 then UI.frame:SetScale(scale) end
    UI.RefreshCraftPanel()
    if UI.showingFishing then addon.Fishing.PositionActions() end
end

local function PlaceOutput(headingTop)
    Place(UI.outputHeading, UI.detail, padding, headingTop)
    Place(UI.vendorHeading, UI.detail, vendorColumn, headingTop)
    Place(UI.auctionHeading, UI.detail, auctionColumn, headingTop)
    Place(UI.outputRow, UI.detail, padding, headingTop + 14 + padding)
    local nextTop = headingTop + 14 + padding + materialRowHeight + padding
    if UI.batchTotals:IsShown() then
        Place(UI.batchTotals, UI.detail, padding, nextTop)
        nextTop = nextTop + UI.batchTotals:GetHeight() + 22
    end
    return nextTop
end

function UI.Layout(recipe, statusPadding)
    UI.market:SetShown(recipe ~= nil and recipe.auction ~= nil and recipe.age ~= nil)
    local reagentCount = recipe and #recipe.reagents or 0
    local contentHeight = math.max(materialRowHeight, reagentCount * materialRowStride - listRowGap)
    local materialsHeight = math.min(contentHeight, materialRowStride * 4 - listRowGap)
    local materialWidth = detailWidth - padding * 2 - (contentHeight > materialsHeight and padding * 2 or 0)
    UI.materialScroll:SetWidth(materialWidth)
    UI.materialContent:SetWidth(materialWidth)
    for _, row in ipairs(UI.materialRows) do
        row:SetWidth(materialWidth)
        row.auction:SetWidth(materialWidth - (auctionColumn - padding) - padding)
    end
    UI.materialScroll:SetHeight(materialsHeight)
    UI.materialContent:SetHeight(contentHeight)
    if UI.materialScroll.ScrollBar then UI.materialScroll.ScrollBar:SetShown(contentHeight > materialsHeight) end

    local nextTop = materialsTop + (UI.materialScroll:IsShown() and materialsHeight + padding or 0)
    if UI.skillPlan:IsShown() then
        Place(UI.skillPlan, UI.detail, padding, nextTop)
        nextTop = nextTop + math.ceil(UI.skillPlan:GetStringHeight()) + padding
    end
    if recipe and not recipe.learned then
        if UI.materialNotice:IsShown() then
            Place(UI.materialNotice, UI.detail, padding, nextTop)
            nextTop = nextTop + UI.materialNotice:GetStringHeight() + padding
        end
        if UI.outputRow:IsShown() then nextTop = PlaceOutput(nextTop) end
        Place(UI.sourceHeading, UI.detail, padding, nextTop)
        local sourceTop = nextTop + UI.sourceHeading:GetStringHeight() + padding
        Place(UI.sourceScroll, UI.detail, padding, sourceTop)
        local sourceHeight = UI.sourceContent:GetHeight()
        local visibleHeight = math.min(sourceHeight, 186)
        UI.sourceScroll:SetHeight(visibleHeight)
        UI.sourceScroll.ScrollBar:SetShown(sourceHeight > visibleHeight)
        local trainerTop = sourceTop + visibleHeight + padding
        Place(UI.sourceTrainers, UI.detail, padding, trainerTop)
        UI.detailContentHeight = trainerTop + (UI.sourceTrainers:IsShown() and UI.sourceTrainers:GetHeight() + padding or 0)
        UI.LayoutWindow()
        return
    end
    local arrowTop = nextTop
    Place(UI.conversionArrow, UI.detail, (detailWidth - UI.conversionArrow:GetWidth()) / 2, arrowTop)
    local outputHeadingTop = arrowTop + UI.conversionArrow:GetHeight() + padding
    local controlsTop = PlaceOutput(outputHeadingTop)
    Place(UI.targetPanel, UI.detail, padding, outputHeadingTop + 14 + padding)
    if recipe and recipe.isEnchant then
        local effectTop = outputHeadingTop + 14 + padding + UI.targetPanel:GetHeight() + padding
        Place(UI.enchantEffect, UI.detail, padding, effectTop)
        local effectHeight = math.min(84, math.max(28, UI.enchantEffect:GetStringHeight()))
        UI.enchantEffect:SetHeight(effectHeight)
        controlsTop = effectTop + effectHeight + padding
    end
    Place(UI.requirements, UI.detail, padding, controlsTop + padding)
    local spaceBelowControls = 8
    if UI.recipeStatus:IsShown() then
        spaceBelowControls = statusPadding * 2 + math.max(14, UI.recipeStatus:GetStringHeight())
    end
    Place(UI.createAll, UI.detail, padding, controlsTop)
    Place(UI.create, UI.detail, recipe and not recipe.canCreateMultiple and padding or UI.createAll:GetWidth() + 2 * padding, controlsTop)
    Place(UI.recipeStatus, UI.detail, padding, controlsTop + controlHeight + statusPadding)
    UI.detailContentHeight = controlsTop + controlHeight + spaceBelowControls
    UI.LayoutWindow()
end

local function CraftStatus(request)
    if not request.started then return request.isEnchant and addon.Targets.ConfirmationVisible() and "Confirm the enchant in WoW's dialog." or "Starting craft…", nil end
    local status = "Crafting " .. (request.count - request.remaining + 1) .. "/" .. request.count
    local totalSeconds, remainingSeconds = Model.BatchTiming(request, GetTime())
    if totalSeconds and totalSeconds > 0 and remainingSeconds then
        status = status .. "\nest. " .. Model.Duration(totalSeconds) .. " total"
        return status, math.max(0, math.min(1, 1 - remainingSeconds / totalSeconds)), Model.Duration(remainingSeconds) .. " left"
    end
    return status, nil
end

function UI.RefreshCraftProgress()
    local request = addon.state.craftRequest
    if not request or not request.started then return end
    local status, progress, remainingText = CraftStatus(request)
    PaintCraftWheel(progress)
    if progress ~= nil then
        UI.craftProgress:SetValue(progress)
        UI.craftStatus:SetText(status)
        UI.craftRemaining:SetText(remainingText)
    end
end

function UI.RefreshCraftPanel()
    local request = addon.state.craftRequest
    local status, progress, remainingText = "", nil, nil
    if request then status, progress, remainingText = CraftStatus(request) end
    local activeButton
    if request and request.started and request.professionID == addon.state.professionID then
        for _, button in ipairs(UI.recipeButtons) do
            if button.recipe and button.recipe.id == request.recipeID then activeButton = button; break end
        end
    end
    local wheel = UI.craftWheel
    if activeButton and wheel:GetParent() ~= activeButton then
        wheel:SetParent(activeButton)
        wheel:ClearAllPoints()
        wheel:SetPoint("CENTER", activeButton.icon, "CENTER", 0, 0)
    end
    wheel:SetShown(activeButton ~= nil)
    PaintCraftWheel(progress)
    UI.craftingPanel:SetShown(request ~= nil)
    UI.craftName:SetText(request and request.recipeName or "")
    UI.craftIcon:SetTexture(request and request.icon or nil)
    UI.craftProgress:SetShown(progress ~= nil)
    UI.craftProgress:SetValue(progress or 0)
    UI.craftRemaining:SetText(remainingText or "")
    UI.craftStatus:SetText(status)

    local progressTop = padding + craftIdentityHeight
    local statusLeft = progress ~= nil and padding + UI.craftProgress:GetWidth() + padding or padding
    Place(UI.craftProgress, UI.craftingPanel, padding, progressTop)
    Place(UI.craftStatus, UI.craftingPanel, statusLeft, progressTop + (progress == nil and 7 or 0))
    UI.craftStatus:SetWidth(detailWidth - statusLeft - padding)
end

function UI.MissingRequirements(requirements)
    local missing = {}
    for _, requirement in ipairs(requirements) do
        if not requirement.met then missing[#missing + 1] = requirement.name end
    end
    return table.concat(missing, ", ")
end

local function SetCraftLabel(button, text)
    local label = button.label
    if label:GetText() == text then return end
    label:SetFontObject(GameFontNormal)
    label:SetText(text)
    if label:GetUnboundedStringWidth() > label:GetWidth() then label:SetFont(STANDARD_TEXT_FONT, 11, "") end
end

function UI.RefreshCraftButtons()
    if not UI.create then return end
    if UI.showingGathering then UI.LayoutWindow(); return end
    local recipe = UI.selectedRecipe
    local current = addon.Client.OpenInfo()
    UI.liveCraftSource = current ~= nil and current.professionID == addon.state.professionID
    local canPrepare = not addon.state.craftRequest and (addon.state.browsingProfession or addon.state.requestedID or addon.state.openFailure)
    UI.loadRecipes:SetShown(not not (canPrepare and not addon.state.requestedID and #addon.state.recipes == 0))
    UI.loadRecipes:Available(not InCombatLockdown())
    -- The buttons preview the browsed recipe. Craft rechecks the live source before dispatch.
    local previewProfessionID = canPrepare and addon.state.professionID or current and current.professionID
    local count = recipe and not recipe.canCreateMultiple and 1 or tonumber(UI.quantity:GetText()) or 0
    local valid, reason = Model.CraftAllowed(recipe, count, previewProfessionID, addon.state.professionID, InCombatLockdown())
    if valid then valid, reason = addon.Targets.Validate(recipe) end
    UI.create:Available(valid and not addon.state.crafting)
    local createLabel = recipe and recipe.isEnchant and "Enchant" or "Create"
    if recipe and recipe.canCreateMultiple and not recipe.isEnchant and UI.quantity:GetText() ~= "" then
        createLabel = "Create [" .. UI.quantity:GetText() .. "]"
    end
    SetCraftLabel(UI.create, createLabel)
    local batchCount = Model.MaximumCraftCount(recipe)
    local allValid = recipe and recipe.canCreateMultiple and Model.CraftAllowed(recipe, batchCount, previewProfessionID, addon.state.professionID, InCombatLockdown())
    UI.createAll:Available(allValid and not addon.state.crafting)
    SetCraftLabel(UI.createAll, "Create all [" .. batchCount .. "]")
    local missing = UI.MissingRequirements(recipe and recipe.requirements or {})
    UI.missingRequirements = missing
    local controlsVisible = #missing == 0 and recipe ~= nil and recipe.learned and not recipe.unsupported
    local planned = controlsVisible and recipe.canCreateMultiple and count or 1
    local validPlan = planned >= 1 and planned == math.floor(planned)
    if recipe then
        for index, reagent in ipairs(recipe.reagents) do
            local row = UI.materialRows[index]
            local needed = validPlan and planned * reagent.required or nil
            local shortage = needed and math.max(0, needed - reagent.owned) or 0
            row.name:SetText(reagent.owned .. "/" .. (needed or "?") .. "  " .. reagent.name)
            row.name:SetTextColor(unpack(shortage > 0 and colors.materialsMissing or colors.text))
            row.buyCount:SetText(shortage > 0 and ("Buy " .. shortage) or "")
            CenterText(row.auction, row, auctionColumn - padding, shortage > 0 and 6 or 0)
        end
    end
    UI.create:SetShown(controlsVisible)
    for _, control in ipairs({UI.createAll, UI.minus, UI.quantity.background, UI.plus}) do control:SetShown(controlsVisible and recipe.canCreateMultiple) end
    UI.requirements:SetShown(#missing > 0)
    UI.requirements:SetText(#missing > 0 and ("Requires: " .. missing) or "")
    if reason and reason:match("^Requires:") then reason = nil end
    local request, failure = addon.state.craftRequest, addon.state.craftFailure
    local failureMessage = failure and recipe and failure.recipeID == recipe.id and failure.message
    local showFailure = failureMessage and #missing == 0
    local status = failureMessage or addon.state.openFailure or reason or ""
    if request and addon.state.browsingProfession then
        status = ""
    elseif addon.state.requestedID then
        status = "Loading profession…"
    end
    local showCharges = not request and status == "" and recipe and recipe.charges and batchCount > 0
    if showCharges then
        status = recipe.charges .. (recipe.charges == 1 and " charge available" or " charges available")
    end
    UI.recipeStatus:SetFont(STANDARD_TEXT_FONT, failureMessage and 14 or 11, failureMessage and "OUTLINE" or "")
    UI.recipeStatus:SetTextColor(unpack(failureMessage and colors.error or colors.muted))
    UI.recipeStatus:SetJustifyH((showFailure or showCharges) and "CENTER" or "LEFT")
    UI.recipeStatus:SetText(#missing == 0 and status or "")
    UI.recipeStatus:SetShown((not recipe or recipe.learned) and #missing == 0 and status ~= "")
    UI.targetSlot:Available(not InCombatLockdown())
    UI.equipped:Available(not InCombatLockdown())
    UI.Layout(recipe, showFailure and craftFailurePadding or padding)
end

local function OutputSalePrices(recipe)
    return Model.Money(recipe.vendorTotal), recipe.bound and "Soulbound" or Model.Money(recipe.auctionTotal, "?")
end

local rankHeadings = {auction = "AH sale value", margin = "Margin / craft"}

local function LedgerRowLayout(recipe, profession, sort, measureWidth, wornEnchants)
    local layout = {name = recipe.name, count = "", requirement = ""}
    local enchant = wornEnchants and addon.equipmentEnchants[recipe.id]
    local wornInSection = enchant and wornEnchants[enchant.section]
    layout.equipped = wornInSection and wornInSection[enchant.enchantID]
    local currentSkill = profession and profession.rank
    local atSkillCap = currentSkill and profession.maximum and profession.maximum > 0 and currentSkill >= profession.maximum
    if atSkillCap or recipe.canSkillUp == false or recipe.skillRoom == 0 or recipe.difficulty == 3 then
        layout.skillSymbol = "–"
    else
        layout.atlas = skillAtlases[recipe.difficulty]
        if not layout.atlas then layout.skillSymbol = "?" end
    end
    if recipe.learned then
        layout.count = "[" .. recipe.available .. "]"
    else
        layout.skillTooLow = currentSkill and recipe.requiredSkill and currentSkill < recipe.requiredSkill
        layout.requirement = layout.skillTooLow and ("Requires skill " .. recipe.requiredSkill) or "Unlearned"
        local merchantPrice = addon.RecipeSources.MerchantFavorPrice(addon.RecipeSources.Entry(recipe.professionID, recipe.id))
        if merchantPrice then
            layout.requirement = layout.requirement .. "   |cffffd100Costs " .. merchantPrice .. "|r"
        end
    end
    layout.valueFontSize = 11
    if sort == "equipment" then
        if enchant then
            layout.name = recipe.section == "Pinned" and (enchant.section .. " (" .. enchant.effect .. ")") or enchant.effect
        end
        layout.value = layout.equipped and "Equipped" or ""
    elseif sort == "skill" then
        if layout.equipped then
            local separator = layout.requirement == "" and "" or "   "
            layout.requirement = layout.requirement .. separator .. "|cff7dd978Equipped|r"
        end
        layout.value = ""
        if recipe.available > 0 then
            local estimate = recipe.skillEstimate and math.floor(recipe.skillEstimate)
            layout.value = "Est. " .. (estimate or "?") .. (estimate == 1 and " skill-up" or " skill-ups")
        end
    elseif not recipe.outputID or recipe.isEnchant or recipe.bound then
        layout.value = "—"
    elseif sort == "auction" then
        layout.value = Model.Money(recipe.auctionTotal, "?") .. " / craft"
        if recipe.available > 0 then layout.rankDetail = Model.Money(recipe.batchPrice, "?") .. " craftable" end
    else
        layout.value = ""
        for _, reagent in ipairs(recipe.reagents) do
            if reagent.required > 0 and (reagent.owned or 0) > 0 then
                layout.value = Model.Money(recipe.marginPerCraft, "?") .. " w/ bag mats"
                break
            end
        end
        layout.rankDetail = Model.Money(recipe.auctionMaterialsMarginPerCraft, "?") .. " w/ AH mats"
    end
    local skillIconWidth = UI.skillIconWidths[layout.atlas or skillAtlases[2]]
    layout.countLeft = recipeTextLeft + skillIconWidth + 1
    layout.countWidth = measureWidth(layout.count, 12)
    layout.nameLeft = layout.countLeft + layout.countWidth + (recipe.learned and 2 or 0)
    layout.valueWidth = math.max(measureWidth(layout.value, layout.valueFontSize), measureWidth(layout.rankDetail or "", layout.valueFontSize))
    layout.twoValueLines = layout.rankDetail and layout.value ~= ""
    local valueHeight = layout.twoValueLines and recipeLineHeight + recipeLineStride or recipeLineHeight
    layout.nameWidth = math.max(1, recipeRight - layout.valueWidth - 8 - layout.nameLeft)
    layout.nameHeight = recipeLineHeight
    if measureWidth(layout.name, 12) > layout.nameWidth then
        UI.nameMeasure:SetWidth(layout.nameWidth)
        UI.nameMeasure:SetText(layout.name)
        layout.nameHeight = math.max(recipeLineHeight, math.ceil(UI.nameMeasure:GetStringHeight()) + 2)
    end
    layout.titleHeight = math.max(recipeIconSize, layout.nameHeight, valueHeight)
    layout.height = ledgerVerticalPadding * 2 + layout.titleHeight + (layout.requirement ~= "" and recipeLineStride or 0)
    return layout
end

function UI.RefreshList(revealSelection, refreshCatalog)
    if not UI.frame then return end
    local state = addon.state
    local fishing = state.professionID == 356
    local gathering = UI.selectedProfession and UI.selectedProfession.id == state.professionID and (fishing or addon.Gathering.Supports(state.professionID))
    UI.showingGathering = gathering and state.gatheringRecipes ~= state.professionID
    UI.showingFishing = UI.showingGathering and fishing
    local trainers = UI.trainers
    local available = UI.selectedProfession and addon.Trainers.Available(state.professionID)
    if not available or UI.trainerProfessionID ~= state.professionID then UI.trainerProfessionID = nil end
    local showTrainers = UI.trainerProfessionID ~= nil
    local mining = UI.selectedProfession and UI.selectedProfession.id == 186 and state.professionID == 186
    UI.mining.toggle:SetShown(not not mining)
    if not mining or showTrainers then UI.mining.panel:Hide() end
    local showNodes = UI.mining.panel:IsShown()
    UI.mining.toggle:Active(showNodes)
    if showNodes then UpdateMiningNodes(UI.selectedProfession) end
    trainers.toggle:SetShown(not not available)
    trainers.toggle:Active(showTrainers)
    trainers.panel:SetShown(showTrainers)
    if showTrainers then
        local upgrade = addon.Trainers.NextRank(UI.selectedProfession)
        if trainers.professionID ~= state.professionID or trainers.upgrade ~= upgrade then
            trainers.professionID, trainers.upgrade = state.professionID, upgrade
            ShowTrainerList(trainers, UI.selectedProfession, upgrade)
        end
    else
        trainers.professionID = nil
    end
    UI.gathering.toggle:SetShown(not not gathering)
    UI.gathering.toggle.label:SetText(UI.showingGathering and "Recipes" or (fishing and "Fishing" or "Progress"))
    UI.gathering.progress:SetShown(UI.showingGathering and not fishing or false)
    UI.gathering.unlocks:SetShown(UI.showingGathering and not fishing and not showTrainers or false)
    if UI.showingFishing and not UI.fishing then
        UI.fishing = addon.Fishing.Build(UI.workspace, Panel, Text, Button, Hint, colors, selectedPanelBackdrop)
    end
    if UI.fishing then
        UI.fishing.lures:SetShown(not showTrainers)
        UI.fishing.frame:SetShown(not not UI.showingFishing)
    end
    UI.detail:SetShown(not UI.showingGathering and not showTrainers and not showNodes)
    for _, control in ipairs({UI.search.background, UI.showUnlearned, UI.sortLabel, UI.skillSort, UI.list}) do
        control:SetShown(not UI.showingGathering)
    end
    if UI.showingGathering then
        for _, control in ipairs({UI.equipmentSort, UI.priceSort, UI.marginSort, UI.listCount, UI.skillSlider, UI.loadRecipes}) do control:Hide() end
        UI.rows, UI.selectedRecipe = {}, nil
        if UI.showingFishing then addon.Fishing.Refresh() else UpdateGathering(UI.selectedProfession) end
        UI.LayoutWindow()
        return
    end
    UI.showUnlearned:SetChecked(state.showUnlearned == true)
    local maximumSkill = state.showUnlearned and UI.skillSlider.stops and UI.skillSlider.stops[UI.skillSlider:GetValue()]
    for index, label in ipairs(UI.skillSlider.labels) do
        label:SetTextColor(unpack(index == UI.skillSlider:GetValue() and colors.accent or colors.muted))
    end
    -- Keep the native book for the next filter change. Only look up catalog rows and
    -- unlearned output prices within the current skill limit.
    if refreshCatalog or UI.catalogBase ~= state.recipes then
        UI.catalogBase = state.recipes
        UI.catalogRecipes = state.recipes
        if #state.recipes > 0 or (state.professionID and not state.loading and not state.openFailure) then
            UI.catalogRecipes = addon.RecipeSources.WithCatalog(state.recipes, state.professionID, maximumSkill or nil)
        end
    end
    local enchanting = state.professionID == 333
    local wornEnchants = enchanting and addon.Targets.WornEnchants()
    local sort = enchanting and (state.enchantingSort or "equipment") or state.sort
    UI.activeSort = sort
    UI.rows = Model.Select(UI.catalogRecipes, state.query, sort, ProfessionKitDB.pinnedRecipes,
        state.showUnlearned, maximumSkill, addon.recipeCatalog[state.professionID])
    local splitSections = {}
    if sort ~= "equipment" and not state.showUnlearned then
        for index = 2, #UI.rows do
            local previous, current = UI.rows[index - 1], UI.rows[index]
            if current.section == previous.section and previous.available > 0 and current.available == 0 then
                splitSections[current.section] = true
            end
        end
    end
    local rowTop, previousSection = 0, nil
    local selectedIndex
    UI.recipeTops, UI.headingTops, UI.recipeLayouts = {}, {}, {}
    local measuredWidths = {}
    for size in pairs(UI.recipeMeasures) do measuredWidths[size] = {} end
    local function MeasureWidth(value, size)
        if value == "" then return 0 end
        local widths = measuredWidths[size]
        if not widths[value] then
            local measure = UI.recipeMeasures[size]
            measure:SetText(value)
            widths[value] = math.ceil(measure:GetUnboundedStringWidth()) + 2
        end
        return widths[value]
    end
    local heading = #UI.rows > 0 and rankHeadings[sort]
    for index, recipe in ipairs(UI.rows) do
        local layout = LedgerRowLayout(recipe, UI.selectedProfession, sort, MeasureWidth, wornEnchants)
        local groupTop = rowTop
        if recipe.section ~= previousSection and (recipe.section ~= "Recipes" or previousSection) then
            if not UI.recipeHeadings[recipe.section] then
                UI.recipeHeadings[recipe.section] = Text(UI.recipeListContent, recipe.section, recipeTileWidth, 0, 0, 13, colors.accent)
            end
            local gap = previousSection and recipeSectionGap or 0
            UI.headingTops[recipe.section] = rowTop + gap
            rowTop = rowTop + gap + recipeSectionHeight
            groupTop = groupTop + gap
        end
        if splitSections[recipe.section] then
            local previous = UI.rows[index - 1]
            if not previous or previous.section ~= recipe.section or (previous.available > 0) ~= (recipe.available > 0) then
                local label = recipe.available > 0 and "Can make" or "Needs materials"
                local key = recipe.section .. "/" .. label
                if not UI.recipeHeadings[key] then
                    UI.recipeHeadings[key] = Text(UI.recipeListContent, label, recipeTileWidth, 0, 0, 10, colors.muted)
                end
                -- Put the section break above the heading so it sits near its first recipe.
                UI.headingTops[key] = rowTop + (recipe.available == 0 and recipeSectionGap or 0)
                rowTop = rowTop + recipeSectionHeight
            end
        end
        previousSection = recipe.section
        UI.recipeTops[index] = rowTop
        layout.revealTop = groupTop
        UI.recipeLayouts[index] = layout
        rowTop = rowTop + layout.height + listRowGap
        if recipe.id == state.selected then selectedIndex = index end
    end
    UI.rankHeading:SetText(heading or "")
    UI.rankHeading:SetShown(heading and true or false)
    recipeListTopInset = padding + (heading and 20 or 0)
    Place(UI.recipeViewport, UI.list, 0, recipeListTopInset)
    Anchor(UI.recipeScrollBar, "TOPRIGHT", UI.list, "TOPRIGHT", 0, -recipeListTopInset)
    UI.recipeContentHeight = #UI.rows > 0 and rowTop - listRowGap + recipeListTopInset + padding or 74
    UI.revealRecipeIndex = revealSelection and #UI.rows > 0 and (selectedIndex or 1) or nil
    UI.recipeRowsDirty = true
    UI.equipmentSort:SetShown(enchanting)
    UI.priceSort:SetShown(not enchanting)
    UI.marginSort:SetShown(not enchanting)
    Place(UI.skillSort, UI.workspace, enchanting and 122 or 44, 76)
    UI.equipmentSort:Active(sort == "equipment")
    UI.skillSort:Active(sort == "skill")
    UI.priceSort:Active(sort == "auction")
    UI.marginSort:Active(sort == "margin")
    local selected = UI.rows[selectedIndex or 1]
    state.selected = selected and selected.id or nil
    UI.listEmpty:SetShown(#UI.rows == 0)
    if state.openFailure and #state.recipes == 0 then
        UI.listEmpty:SetText(state.openFailure)
    elseif state.browsingProfession and #state.recipes == 0 then
        if state.craftRequest then
            UI.listEmpty:SetText("Recipes unavailable until this batch ends.")
        elseif InCombatLockdown() then
            UI.listEmpty:SetText("No saved recipes. Load recipes after combat.")
        else
            UI.listEmpty:SetText("No saved recipes.")
        end
    elseif maximumSkill and not state.loading and #UI.rows == 0 and #state.recipes > 0 then
        UI.listEmpty:SetText("No matches up to skill " .. maximumSkill .. ". Raise Max skill or choose All.")
    elseif not state.loading and #UI.rows == 0 and state.query == "" and not state.showUnlearned and addon.recipeCatalog[state.professionID] then
        UI.listEmpty:SetText("No learned recipes to show. Check Unlearned to browse recipes.")
    else
        UI.listEmpty:SetText(state.loading and "Loading recipes…" or (#state.recipes == 0 and "No crafting recipes here. Open Vanilla professions for gathering journals." or "No recipes match. Try clearing the search."))
    end
    UI.Detail(selected)
end

function UI.RenderRecipeRows(maximumDetailHeight, height, maximumOffset)
    local offset = UI.recipeScrollOffset or 0
    if UI.revealRecipeIndex then
        local index = UI.revealRecipeIndex
        local top = UI.recipeTops[index]
        local layout = UI.recipeLayouts[index]
        local bottomLimit = top + layout.height - height
        local revealTop = math.min(top, math.max(layout.revealTop, bottomLimit))
        offset = math.min(revealTop, math.max(offset, bottomLimit))
        UI.revealRecipeIndex = nil
    end
    offset = math.max(0, math.min(offset, maximumOffset))
    UI.recipeScrollOffset = offset
    SizeListScrollBar(UI.recipeScrollBar, height, maximumOffset, offset)
    if not UI.recipeRowsDirty and UI.renderedOffset == offset and UI.renderedHeight == height and UI.renderedDetailLimit == maximumDetailHeight then return end
    UI.recipeRowsDirty = false
    UI.renderedOffset, UI.renderedHeight, UI.renderedDetailLimit = offset, height, maximumDetailHeight
    UI.selectedRecipeBottom = nil
    for section, heading in pairs(UI.recipeHeadings) do
        local top = UI.headingTops[section]
        local visible = top and top < offset + height and top + recipeSectionHeight > offset
        heading:SetShown(visible and true or false)
        if visible then Place(heading, UI.list, padding, recipeListTopInset + top - offset) end
    end
    local firstIndex, visibleCount = 1, 0
    for index, top in ipairs(UI.recipeTops) do
        if top >= offset + height then break end
        if top + UI.recipeLayouts[index].height > offset then
            if visibleCount == 0 then firstIndex = index end
            visibleCount = visibleCount + 1
        end
    end
    UI.visibleRecipeCount = visibleCount
    for index = #UI.recipeButtons + 1, visibleCount do CreateRecipeButton(index) end
    for index, button in ipairs(UI.recipeButtons) do
        local rowIndex = firstIndex + index - 1
        local recipe = index <= visibleCount and UI.rows[rowIndex] or nil
        button.recipe = recipe
        local tooltipLink
        if recipe then
            tooltipLink = recipe.outputLink
            if recipe.isEnchant or not tooltipLink then tooltipLink = "spell:" .. recipe.id end
        end
        UI.SetTooltipLink(button.iconHover, tooltipLink)
        button:SetShown(recipe ~= nil)
        if recipe then
            local top = UI.recipeTops[rowIndex] - offset
            local layout = UI.recipeLayouts[rowIndex]
            local recipeRowHeight = layout.height
            button:SetHeight(recipeRowHeight)
            button.connector:SetHeight(recipeRowHeight - 6)
            Place(button, UI.list, padding, recipeListTopInset + top)
            local isSelected = recipe.id == addon.state.selected
            button.selectionStripe:SetShown(isSelected)
            if isSelected then button.selectionStripe:SetSize(3, recipeRowHeight - 8) end
            local visibleBottom = recipeListTop + recipeListTopInset + math.min(top + recipeRowHeight, height)
            -- A low row beside an active batch still has its selection outline.
            local connectsToDetail = isSelected and UI.detail:IsShown() and visibleBottom <= maximumDetailHeight
            -- Extend the artwork to the detail panel, but end the clickable tile at the scrollbar gutter.
            local connectorExtension = connectsToDetail and padding * 2 or 0
            button:SetWidth(recipeTileWidth + connectorExtension)
            button:SetHitRectInsets(0, connectorExtension, math.max(0, -top), math.max(0, top + recipeRowHeight - height))
            button.connector:SetShown(connectsToDetail)
            if connectsToDetail then UI.selectedRecipeBottom = visibleBottom end
            button.icon:SetTexture(recipe.icon or 134400)
            button.icon:SetDesaturated(not recipe.learned)
            local titleOffset = recipeRowHeight / 2 - ledgerVerticalPadding - layout.titleHeight / 2
            Anchor(button.icon, "LEFT", button, "LEFT", recipeIconLeft, titleOffset)
            local iconTop = top + ledgerVerticalPadding + (layout.titleHeight - recipeIconSize) / 2
            button.iconHover:SetHitRectInsets(0, 0, math.max(0, -iconTop), math.max(0, iconTop + recipeIconSize - height))
            button.skillIcon:SetShown(not not layout.atlas)
            if layout.atlas then button.skillIcon:SetAtlas(layout.atlas, true) end
            Anchor(button.skillIcon, "LEFT", button, "LEFT", recipeTextLeft, titleOffset)
            button.skillSymbol:SetShown(layout.skillSymbol ~= nil)
            button.skillSymbol:SetText(layout.skillSymbol or "")
            CenterText(button.skillSymbol, button, recipeTextLeft, titleOffset)
            local difficulty = Model.Difficulty(recipe)
            button.count:SetText(layout.count)
            button.count:SetTextColor(unpack(recipe.available > 0 and colors.materialsAvailable or colors.materialsMissing))
            button.count:SetWidth(layout.countWidth)
            CenterText(button.count, button, layout.countLeft, titleOffset)
            button.name:SetWidth(layout.nameWidth)
            button.name:SetText(layout.name)
            CenterText(button.name, button, layout.nameLeft, titleOffset, layout.nameHeight)
            button.requiredSkill:SetShown(layout.requirement ~= "")
            button.requiredSkill:SetText(layout.requirement)
            button.requiredSkill:SetTextColor(unpack(layout.skillTooLow and colors.error or colors.muted))
            button.requiredSkill:SetWidth(recipeRight - recipeIconLeft)
            CenterText(button.requiredSkill, button, recipeIconLeft, -recipeRowHeight / 2 + ledgerVerticalPadding + recipeLineHeight / 2, recipeLineHeight)
            button.rankValue:SetFont(STANDARD_TEXT_FONT, layout.valueFontSize, "")
            button.rankDetail:SetFont(STANDARD_TEXT_FONT, layout.valueFontSize, "")
            button.rankValue:SetText(layout.value)
            button.rankValue:SetWidth(layout.valueWidth)
            local valueLeft = recipeRight - layout.valueWidth
            local valueOffset = layout.twoValueLines and recipeLineStride / 2 or 0
            CenterText(button.rankValue, button, valueLeft, titleOffset + valueOffset, recipeLineHeight)
            button.rankDetail:SetShown(layout.rankDetail ~= nil)
            if layout.rankDetail then
                button.rankDetail:SetText(layout.rankDetail)
                button.rankDetail:SetWidth(layout.valueWidth)
                CenterText(button.rankDetail, button, valueLeft, titleOffset - valueOffset, recipeLineHeight)
            end
            local negativeAuctionMargin = UI.activeSort == "margin" and recipe.auctionMaterialsMarginPerCraft and recipe.auctionMaterialsMarginPerCraft < 0
            button.rankDetail:SetTextColor(unpack(negativeAuctionMargin and colors.error or colors.text))
            local negativeMargin = UI.activeSort == "margin" and recipe.rankValue and recipe.rankValue < 0
            button.rankValue:SetTextColor(unpack(layout.equipped and UI.activeSort == "equipment" and colors.materialsAvailable or negativeMargin and colors.error or colors.text))
            button.name:SetTextColor(unpack(recipe.learned and difficulty.color or colors.muted))
            button:Active(isSelected, colors.recipeDetail)
            if not isSelected then button:SetBackdropBorderColor(unpack(layout.equipped and colors.materialsAvailable or colors.border)) end
        end
    end
    UI.listCount:SetText(firstIndex .. "–" .. (firstIndex + visibleCount - 1) .. " of " .. #UI.rows)
end

local function ShowSourceRows(details)
    local valueLeft = 80
    local top = 0
    for index, detail in ipairs(details) do
        local row = UI.sourceRows[index]
        if not row then
            row = {
                label = Text(UI.sourceContent, "", valueLeft - 8, 0, 0, 11, colors.muted),
                value = Text(UI.sourceContent, "", UI.sourceContent:GetWidth() - valueLeft, valueLeft, 0, 13),
            }
            row.value:SetWordWrap(true)
            UI.sourceRows[index] = row
        end
        if index > 1 then top = top + 5 end
        row.label:SetText(detail.label)
        row.value:SetText(detail.value)
        Place(row.label, UI.sourceContent, 0, top + 1)
        Place(row.value, UI.sourceContent, valueLeft, top)
        row.label:Show()
        row.value:Show()
        top = top + math.ceil(math.max(1 + row.label:GetStringHeight(), row.value:GetStringHeight()))
    end
    for index = #details + 1, #UI.sourceRows do
        UI.sourceRows[index].label:Hide()
        UI.sourceRows[index].value:Hide()
    end
    UI.sourceContent:SetHeight(top + 2)
end

function UI.Detail(recipe)
    local selectionChanged = (UI.selectedRecipe and UI.selectedRecipe.id) ~= (recipe and recipe.id)
    if selectionChanged then
        UI.materialScroll:SetVerticalScroll(0)
        UI.sourceScroll:SetVerticalScroll(0)
        addon.state.craftFailure = nil
        addon.Targets.message = nil
        if UI.equippedPicker then UI.equippedPicker:Hide() end
    end
    UI.selectedRecipe = recipe
    local skillPlan = recipe and UI.activeSort == "skill" and Model.SkillPlanText(recipe)
    UI.skillPlan:SetText(skillPlan or "")
    UI.skillPlan:SetShown(not not skillPlan)
    local unlearned = recipe ~= nil and not recipe.learned
    UI.sourceHeading:SetShown(unlearned)
    UI.sourceScroll:SetShown(unlearned)
    local showMaterialRows = not unlearned or #recipe.reagents > 0
    for index, heading in ipairs(UI.materialHeadings) do heading:SetShown(index == 1 or showMaterialRows) end
    UI.materialScroll:SetShown(showMaterialRows)
    UI.materialNotice:SetShown(unlearned and not recipe.knownReagents)
    if UI.materialNotice:IsShown() then
        UI.materialNotice:SetText(showMaterialRows and "Additional reagent details unavailable." or "Reagent details unavailable.")
    end
    UI.sourceTrainers:Hide()
    if unlearned then
        local details, heading, trainer = addon.RecipeSources.Describe(recipe, UI.title:GetText())
        UI.sourceTrainers:SetShown(trainer and UI.trainers.toggle:IsShown())
        UI.sourceHeading:SetText(heading)
        ShowSourceRows(details)
    end
    UI.pinRecipe:SetShown(recipe ~= nil)
    local pinned = recipe and ProfessionKitDB.pinnedRecipes[recipe.id]
    UI.pinRecipe.label:SetText(pinned and "Unpin recipe" or "Pin recipe")
    UI.pinRecipe:Active(pinned)
    UI.conversionArrow:SetShown(recipe ~= nil and not unlearned)
    UI.recipeTitle:SetText(unlearned and recipe.name or recipe and recipe.outputName or "Select a recipe")
    UI.recipeCategory:SetText(unlearned and "Unlearned" or recipe and recipe.category or "")
    UI.outputIcon:SetTexture(recipe and recipe.icon or 134400)
    for index = #(recipe and recipe.reagents or {}) + 1, #UI.materialRows do UI.materialRows[index]:Hide() end
    if recipe then
        for index, reagent in ipairs(recipe.reagents) do
            local row = UI.materialRows[index] or UI.MakeItemRow(UI.materialContent, 0, (index - 1) * materialRowStride)
            UI.materialRows[index] = row
            if not row.buyCount then
                row.buyCount = Text(row, "", 80, 0, 0, 10, colors.muted)
                CenterText(row.buyCount, row, auctionColumn - padding, -9)
            end
            row.icon:SetTexture(reagent.icon or 134400)
            row.vendor:SetText(Model.Money(reagent.vendorBuy))
            row.auction:SetText(Model.Money(reagent.auction, "?"))
            UI.SetTooltipLink(row, reagent.link)
            row:Show()
        end
    end
    local isEnchant = recipe and recipe.isEnchant or false
    local fullTitleWidth = isEnchant or (unlearned and not recipe.age)
    UI.recipeTitle:SetWidth((fullTitleWidth and detailWidth or auctionColumn) - detailHeaderTextLeft - padding)
    UI.recipeTitle:SetWordWrap(isEnchant or unlearned)
    UI.recipeTitle:SetHeight((isEnchant or unlearned) and 44 or 24)
    UI.recipeCategory:SetShown(not isEnchant and not unlearned)
    UI.outputHeading:SetText(isEnchant and "Item to enchant" or "Output per craft")
    local showOutput = not unlearned or recipe.outputID ~= nil
    UI.outputHeading:SetShown(showOutput)
    UI.vendorHeading:SetShown(not isEnchant and showOutput)
    UI.auctionHeading:SetShown(not isEnchant and showOutput)
    UI.targetPanel:SetShown(isEnchant)
    UI.enchantEffect:SetShown(isEnchant)
    UI.outputRow:SetShown(recipe ~= nil and not isEnchant and showOutput)
    local request = addon.state.craftRequest
    local totals
    if request and recipe and request.professionID == addon.state.professionID and request.recipeID == recipe.id then
        totals = request.outputBatchTotals
    else
        totals = Model.OutputBatchTotals(recipe)
    end
    UI.batchTotals:SetShown(totals ~= nil)
    if totals then
        UI.batchTotals.vendor:SetText(Model.Money(totals.vendor, "?"))
        UI.batchTotals.auction:SetText(totals.bound and "—" or Model.Money(totals.auction, "?"))
        UI.batchTotals:SetHeight(math.ceil(math.max(14, UI.batchTotals.vendor:GetStringHeight(), UI.batchTotals.auction:GetStringHeight())))
    end
    if isEnchant then
        local target = addon.Targets.Selected(recipe)
        UI.targetName:SetText(target and target.name or "Choose an item")
        UI.targetIcon:SetTexture(target and target.icon or "Interface\\Buttons\\UI-EmptySlot-Disabled")
        local description = target and C_Spell.GetSpellDescriptionForItemLocation and C_Spell.GetSpellDescriptionForItemLocation(recipe.id, target.location) or recipe.description
        UI.enchantEffect:SetText(description and description ~= "" and description or recipe.name)
        UI.enchantEffect:SetHeight(0)
        UI.targetSlot:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if target then GameTooltip:SetItemByGUID(target.guid) else GameTooltip:SetText("Item to enchant") end
            GameTooltip:AddLine("Click to open bags. Drag an item here.\nRight-click to clear the target.", 0.8, 0.85, 0.9, true)
            GameTooltip:Show()
        end)
        UI.targetSlot:SetScript("OnLeave", function() GameTooltip:Hide() end)
    elseif recipe and showOutput then
        local quantity = recipe.outputMin == recipe.outputMax and tostring(recipe.outputMin) or (recipe.outputMin .. "–" .. recipe.outputMax)
        UI.outputRow.icon:SetTexture(recipe.icon or 134400)
        UI.outputRow.name:SetText(quantity .. "  " .. recipe.outputName)
        local vendor, auction = OutputSalePrices(recipe)
        UI.outputRow.vendor:SetText(vendor)
        UI.outputRow.auction:SetText(auction)
        UI.SetTooltipLink(UI.outputRow, recipe.outputLink)
    end
    local priceAge = ""
    if recipe and recipe.auction and recipe.age ~= nil then
        priceAge = recipe.age == 0 and "AH prices\nSeen today" or ("AH prices\n" .. recipe.age .. (recipe.age == 1 and " day old" or " days old"))
    end
    UI.market:SetText(priceAge)
    local stoppedBatch = addon.state.stoppedBatch
    local quantity = selectionChanged and 1 or nil
    if stoppedBatch and recipe and stoppedBatch.professionID == addon.state.professionID and stoppedBatch.recipeID == recipe.id then
        quantity = stoppedBatch.remaining
        addon.state.stoppedBatch = nil
    end
    if quantity and UI.quantity:GetText() ~= tostring(quantity) then
        UI.SetQuantity(quantity) -- OnTextChanged refreshes the materials and crafting controls.
    else
        UI.RefreshCraftButtons()
    end
end

function UI.ToggleEquippedPicker()
    if InCombatLockdown() then return end
    local recipe = UI.selectedRecipe
    local items = addon.Targets.Eligible(recipe, true)
    if #items == 1 then
        addon.Targets.Select(recipe, items[1].guid)
        if UI.equippedPicker then UI.equippedPicker:Hide() end
        UI.Detail(recipe)
        return
    end
    if UI.equippedPicker and UI.equippedPicker:IsShown() then UI.equippedPicker:Hide(); return end
    if not UI.equippedPicker then
        local frame = Panel(UI.frame, 340, 220, 0, 0)
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UI.frame, "CENTER", 0, 0)
        frame:SetFrameStrata("DIALOG")
        frame:EnableMouse(true)
        Text(frame, "Equipped items", 270, padding, padding, 15, colors.accent)
        Button(frame, "×", 26, 26, 302, 6, function() frame:Hide() end, "square")
        frame.empty = Text(frame, "No equipped items can receive this enchant.", 300, padding, 48, 12, colors.muted)
        frame.scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
        frame.scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", padding, -40)
        frame.scroll:SetSize(292, 160)
        frame.content = CreateFrame("Frame", nil, frame.scroll)
        frame.content:SetSize(292, 160)
        frame.scroll:SetScrollChild(frame.content)
        frame.buttons = {}
        UI.equippedPicker = frame
    end
    local frame = UI.equippedPicker
    for _, button in ipairs(frame.buttons) do button:Hide() end
    for index, item in ipairs(items) do
        local button = frame.buttons[index]
        if not button then
            button = Button(frame.content, "", 292, 42, 0, (index - 1) * 48, function(self)
                if UI.selectedRecipe and UI.selectedRecipe.id == self.recipeID and addon.Targets.Select(UI.selectedRecipe, self.item.guid) then frame:Hide() end
                UI.Detail(UI.selectedRecipe)
            end, "row")
            button.icon = button:CreateTexture(nil, "ARTWORK")
            button.icon:SetSize(28, 28)
            button.icon:SetPoint("LEFT", button, "LEFT", 8, 0)
            button.label:ClearAllPoints()
            button.label:SetPoint("LEFT", button, "LEFT", 44, 0)
            button.label:SetWidth(238)
            button.label:SetJustifyH("LEFT")
            button.label:SetWordWrap(false)
            frame.buttons[index] = button
        end
        button.item, button.recipeID = item, recipe.id
        button.label:SetText(item.name)
        button.icon:SetTexture(item.icon or 134400)
        button:Show()
        UI.SetTooltipLink(button, item.link)
    end
    frame.empty:SetShown(#items == 0)
    frame.scroll:SetShown(#items > 0)
    local contentHeight = math.max(48, #items * 48)
    local visibleHeight = math.min(384, contentHeight)
    frame.content:SetHeight(contentHeight)
    frame.scroll:SetHeight(visibleHeight)
    frame.scroll:SetVerticalScroll(0)
    frame.scroll.ScrollBar:SetShown(contentHeight > visibleHeight)
    frame:SetHeight(40 + visibleHeight + padding)
    frame:Show()
end

function UI.RefreshStations()
    for _, button in ipairs(UI.professionButtons or {}) do
        local status = button:IsShown() and button.profession and addon.Stations.Read(button.profession)
        button.station:SetShown(status ~= nil and status ~= false)
        if status and (button.station.tooltip ~= status.tooltip or button.station.texture ~= status.icon) then
            button.station.tooltip, button.station.texture = status.tooltip, status.icon
            button.station.icon:SetTexture(status.icon)
            button.station.icon:SetDesaturated(not status.nearby)
            button.station.icon:SetAlpha(status.nearby and 1 or 0.4)
            button.station:SetBackdropBorderColor(unpack(status.nearby and {0.3, 1, 0.3, 1} or {0.4, 0.4, 0.4, 0.6}))
            Hint(button.station, "Crafting stations", status.tooltip)
        end
    end
end

function UI.Refresh(revealSelection)
    UI.Build()
    UI.displayedCombatLockdown = InCombatLockdown()
    UI.native:Available(not UI.displayedCombatLockdown)
    local professions = addon.Client.Professions()
    UI.professionCount = #professions
    local selectedProfession
    for index, button in ipairs(UI.professionButtons) do
        local profession = professions[index]
        button:SetShown(profession ~= nil)
        if profession then
            button.profession = profession
            button.label:SetText(profession.name)
            local levelLabel = "Level " .. profession.rank
            local atTrainingCap = addon.Trainers.NextRank(profession) ~= nil
            if atTrainingCap then levelLabel = levelLabel .. "/" .. profession.maximum end
            button.rank:SetText(levelLabel)
            button.rank:SetTextColor(unpack(atTrainingCap and colors.trainingCap or colors.muted))
            button.icon:SetTexture(profession.icon)
            button:Active(profession.id == addon.state.professionID)
            button:SetWidth(navigationWidth - (profession.id == addon.state.professionID and padding or padding * 2))
            local rankLeft = math.min(48, stationBadgeRight - button.station:GetWidth() - 3 - math.ceil(button.rank:GetUnboundedStringWidth()))
            Place(button.rank, button, rankLeft, padding + 18)
            button.connector:SetShown(profession.id == addon.state.professionID)
            if profession.id == addon.state.professionID then
                selectedProfession = profession
                UI.title:SetText(profession.name)
                UI.rank:SetText(atTrainingCap and levelLabel or (levelLabel .. " / " .. profession.maximum))
                UI.rank:SetTextColor(unpack(atTrainingCap and colors.trainingCap or colors.accent))
            end
        end
    end
    UI.selectedProfession = selectedProfession
    UpdateSkillSlider(selectedProfession)
    UI.RefreshStations()
    UI.RefreshList(revealSelection, true)
end
