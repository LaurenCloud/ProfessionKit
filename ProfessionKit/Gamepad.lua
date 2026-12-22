local _, addon = ...
addon.Gamepad = {}
local Gamepad = addon.Gamepad
local UI = addon.UI

-- Controller support for the ProfessionKit window. Every action goes through the same
-- functions or buttons a mouse click uses, so crafting keeps its hardware-click path:
-- the craft starts inside the controller's own button event, never from a timer.
local repeatDelay, repeatInterval = 0.35, 0.08
local repeating = {PADDUP = true, PADDDOWN = true, PADDLEFT = true, PADDRIGHT = true}
local buttonNames = {
    Shapes = {PAD1 = "Cross", PAD2 = "Circle", PAD3 = "Square", PAD4 = "Triangle", PADLSHOULDER = "L1", PADRSHOULDER = "R1",
        PADLTRIGGER = "L2", PADRTRIGGER = "R2", PADBACK = "Select"},
    Letters = {PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PADLSHOULDER = "LB", PADRSHOULDER = "RB",
        PADLTRIGGER = "LT", PADRTRIGGER = "RT", PADBACK = "Back"},
}

local function LabelStyle()
    if not (C_GamePad and C_GamePad.GetActiveDeviceID and C_GamePad.GetDeviceMappedState) then return "Letters" end
    local ok, state = pcall(function() return C_GamePad.GetDeviceMappedState(C_GamePad.GetActiveDeviceID()) end)
    return ok and state and state.labelStyle == "Shapes" and "Shapes" or "Letters"
end

local function Usable(button)
    return button and button:IsShown() and button:IsEnabled()
end

function Gamepad.InUse()
    if not (C_GamePad and C_GamePad.IsEnabled and C_GamePad.GetActiveDeviceID) then return false end
    local ok, enabled, device = pcall(function() return C_GamePad.IsEnabled(), C_GamePad.GetActiveDeviceID() end)
    return ok and enabled and device ~= nil
end

-- Same as clicking a recipe row, then scrolling the new selection into view.
function Gamepad.SelectRecipe(step)
    local rows = UI.rows or {}
    if #rows == 0 then return end
    local current
    for index, recipe in ipairs(rows) do
        if recipe.id == addon.state.selected then current = index break end
    end
    local target = current and math.max(1, math.min(#rows, current + step)) or 1
    if target == current then return end
    addon.state.selected = rows[target].id
    UI.RefreshList(true)
    addon.PrepareSelectedProfession()
end

-- Profession tabs wrap around, like the shoulder buttons in Blizzard's own windows.
function Gamepad.SelectProfession(step)
    local professions = addon.Client.Professions()
    if #professions < 2 then return end
    local current = 1
    for index, profession in ipairs(professions) do
        if profession.id == addon.state.professionID then current = index end
    end
    addon.Open(professions[(current - 1 + step) % #professions + 1].id)
end

-- Steps through the sort buttons this profession shows, left to right.
function Gamepad.CycleSort(step)
    local sorts = {}
    for _, button in ipairs({UI.equipmentSort, UI.skillSort, UI.priceSort, UI.marginSort}) do
        if Usable(button) then sorts[#sorts + 1] = button end
    end
    if #sorts < 2 then return end
    local current = 1
    for index, button in ipairs(sorts) do
        if button.selectionActive then current = index end
    end
    sorts[(current - 1 + step) % #sorts + 1]:Click()
end

-- Cross and Square press Create and Create all exactly as the mouse does: the button-down half
-- prepares the profession, and the craft starts on release.
local function PressCraft(button)
    if not Usable(button) then return false end
    button:GetScript("OnMouseDown")(button, "LeftButton")
    Gamepad.pressed = button
    return true
end

local function ReleaseCraft(button)
    if Gamepad.pressed ~= button then return end
    Gamepad.pressed = nil
    if Usable(button) then button:Click("LeftButton") end
end

local actions = {
    PADDUP = function() Gamepad.SelectRecipe(-1) end,
    PADDDOWN = function() Gamepad.SelectRecipe(1) end,
    PADDLEFT = function() if Usable(UI.minus) then UI.minus:Click() end end,
    PADDRIGHT = function() if Usable(UI.plus) then UI.plus:Click() end end,
    PADLSHOULDER = function() Gamepad.SelectProfession(-1) end,
    PADRSHOULDER = function() Gamepad.SelectProfession(1) end,
    PADLTRIGGER = function() Gamepad.CycleSort(-1) end,
    PADRTRIGGER = function() Gamepad.CycleSort(1) end,
    PAD1 = function()
        -- Unlearned recipes have no Create button; Cross searches the map for where to learn them.
        if not PressCraft(UI.create) and Usable(UI.sourceMap) then UI.sourceMap:Click() end
    end,
    PAD3 = function() PressCraft(UI.createAll) end,
    PAD4 = function() if Usable(UI.pinRecipe) then UI.pinRecipe:Click() end end,
    PAD2 = function() UI.frame:Hide() end,
    PADBACK = function() UI.showUnlearned:Click() end,
}

-- Passing input on can't be changed in combat, so it is only ever switched off for the length of one
-- handled press, and switched back on at release and when combat starts.
local function PassInputOn(catcher, pass)
    if not InCombatLockdown() and catcher.SetPropagateKeyboardInput then catcher:SetPropagateKeyboardInput(pass) end
end

function Gamepad.ButtonDown(catcher, button)
    -- In combat the controller belongs to the player; pass every button on.
    local action = not InCombatLockdown() and actions[button]
    PassInputOn(catcher, not action)
    if not action then return end
    Gamepad.ShowHints(true)
    action()
    if repeating[button] then catcher.held, catcher.heldFor = button, -repeatDelay end
end

function Gamepad.ButtonUp(catcher, button)
    PassInputOn(catcher, true)
    if catcher.held == button then catcher.held = nil end
    if button == "PAD1" then ReleaseCraft(UI.create) elseif button == "PAD3" then ReleaseCraft(UI.createAll) end
end

function Gamepad.Repeat(catcher, elapsed)
    if not catcher.held then return end
    if InCombatLockdown() then catcher.held = nil return end
    catcher.heldFor = catcher.heldFor + elapsed
    if catcher.heldFor < repeatInterval then return end
    catcher.heldFor = 0
    actions[catcher.held]()
end

-- A strip under the window, outside it, listing the controls. Shown only while a controller is in use.
function Gamepad.ShowHints(show)
    local hints = Gamepad.hints
    if not hints then return end
    if show then
        local names = buttonNames[LabelStyle()]
        hints.label:SetText(("%s Create   %s Create all   %s Pin   %s Close   D-pad Recipe / Quantity   %s %s Profession   %s %s Sort   %s Unlearned"):format(
            names.PAD1, names.PAD3, names.PAD4, names.PAD2, names.PADLSHOULDER, names.PADRSHOULDER,
            names.PADLTRIGGER, names.PADRTRIGGER, names.PADBACK))
    end
    hints:SetShown(show and true or false)
end

function Gamepad.Attach(frame)
    local catcher = CreateFrame("Frame", nil, frame)
    Gamepad.catcher = catcher
    catcher:SetScript("OnGamePadButtonDown", Gamepad.ButtonDown)
    catcher:SetScript("OnGamePadButtonUp", Gamepad.ButtonUp)
    catcher:SetScript("OnUpdate", Gamepad.Repeat)
    if catcher.EnableGamePadButton then catcher:EnableGamePadButton(true) end
    catcher:RegisterEvent("PLAYER_REGEN_DISABLED")
    catcher:SetScript("OnEvent", function(self)
        -- Fires just before combat lockdown begins: the last moment input can be passed on again.
        self.held, Gamepad.pressed = nil, nil
        PassInputOn(self, true)
    end)
    local hints = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    Gamepad.hints = hints
    hints:SetSize(frame:GetWidth(), 26)
    hints:SetPoint("TOP", frame, "BOTTOM", 0, -2)
    hints:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
        insets = {left = 3, right = 3, top = 3, bottom = 3}})
    hints:SetBackdropColor(0.055, 0.055, 0.055, 0.9)
    hints:SetBackdropBorderColor(0.55, 0.49, 0.37, 1)
    hints.label = hints:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hints.label:SetPoint("CENTER", hints, "CENTER", 0, 0)
    hints.label:SetSize(frame:GetWidth() - 16, 14)
    hints.label:SetJustifyH("CENTER")
    hints.label:SetWordWrap(false)
    hints:Hide()
    frame:HookScript("OnShow", function()
        catcher.held, Gamepad.pressed = nil, nil
        Gamepad.ShowHints(Gamepad.InUse())
    end)
    frame:HookScript("OnHide", function() catcher.held, Gamepad.pressed = nil, nil end)
end
