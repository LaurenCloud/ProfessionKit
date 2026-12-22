local _, addon = ...
local Fishing = {}
addon.Fishing = Fishing

BINDING_HEADER_PROFESSIONKIT = "ProfessionKit"
_G["BINDING_NAME_CLICK ProfessionKitFishingSwapButton:LeftButton"] = "Swap fishing pole"

local mainHand, offHand = 16, 17
local swapMacroName = "Swap pole"
local swapMacroBody = "/click ProfessionKitFishingSwapButton LeftButton 0"
local lures = {
    {id = 6529, name = "Shiny Bauble", bonus = 25, rank = 1, minutes = 10},
    {id = 6530, name = "Nightcrawlers", bonus = 50, rank = 50, minutes = 10},
    {id = 6811, name = "Aquadynamic Fish Lens", bonus = 50, rank = 50, minutes = 10},
    {id = 6532, name = "Bright Baubles", bonus = 75, rank = 100, minutes = 10},
    {id = 7307, name = "Flesh Eating Worm", bonus = 75, rank = 100, minutes = 10},
    {id = 6533, name = "Aquadynamic Fish Attractor", bonus = 100, rank = 100, minutes = 5},
}

local function FishingSpell()
    for _, spellID in ipairs({18248, 7732, 7731, 7620}) do
        if C_SpellBook.IsSpellKnown(spellID) then return spellID end
    end
end

function Fishing.IsPole(itemID)
    if (issecretvalue and issecretvalue(itemID)) or not itemID then return false end
    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
    if issecretvalue and (issecretvalue(classID) or issecretvalue(subclassID)) then return false end
    return classID == Enum.ItemClass.Weapon and subclassID == Enum.ItemWeaponSubclass.Fishingpole
end

local function EquippedPole()
    local itemID = GetInventoryItemID("player", mainHand)
    if Fishing.IsPole(itemID) then return itemID end
end

local function ShowSwapNotice(message)
    UIErrorsFrame:AddMessage(message, 0.40, 0.78, 1)
end

local warnedThisCombat = false

function Fishing.UpdateCombatWarning(inCombat)
    if not inCombat then
        warnedThisCombat = false
    elseif not warnedThisCombat and EquippedPole() then
        warnedThisCombat = true
        UIErrorsFrame:AddMessage("Fishing pole equipped!", 1, 0.1, 0.1)
    end
end

local pendingEquip, restoreNoticeDeadline
local swapConfirmationSeconds = 5

local function WornItem(slot)
    local location = ItemLocation:CreateFromEquipmentSlot(slot)
    if not location:IsValid() then return end
    local id, guid = C_Item.GetItemID(location), C_Item.GetItemGUID(location)
    if issecretvalue and (issecretvalue(id) or issecretvalue(guid)) then return end
    if id and guid then return {id = id, guid = guid} end
end

-- Stage the actual copies on the secure press. A rejected equip must never
-- replace the character's saved gear, nor should changing poles overwrite it.
local function RememberHands(pole, showNotice)
    pendingEquip = nil
    local weapon = WornItem(mainHand)
    if not weapon or Fishing.IsPole(weapon.id) then return end
    local secondary = WornItem(offHand)
    if not secondary and GetInventoryItemID("player", offHand) then return end
    pendingEquip = {pole = pole, deadline = GetTime() + swapConfirmationSeconds, showNotice = showNotice,
        gear = {[mainHand] = weapon, [offHand] = secondary}}
    return true
end

function Fishing.SyncGear(slot)
    if slot and slot ~= mainHand and slot ~= offHand then return end
    if slot == mainHand and InCombatLockdown() then Fishing.UpdateCombatWarning(true) end
    if not pendingEquip and not ProfessionKitFishingGear then return end
    local pole = EquippedPole()
    if pendingEquip then
        if GetTime() > pendingEquip.deadline then
            pendingEquip = nil
        elseif pole then
            local request = pendingEquip
            pendingEquip = nil
            if pole == request.pole then
                ProfessionKitFishingGear = request.gear
                ProfessionKitFishingPole = pole
                if request.showNotice then ShowSwapNotice("Equipped " .. (C_Item.GetItemInfo(pole) or "fishing pole")) end
            end
        else
            local weapon = WornItem(mainHand)
            if weapon and weapon.guid ~= pendingEquip.gear[mainHand].guid then pendingEquip = nil end
        end
    end
    local gear = ProfessionKitFishingGear
    if not gear or pole then return end
    local weapon = WornItem(mainHand)
    if not weapon then return end
    -- Keep a partial restoration available if only the main hand went on.
    local secondary = WornItem(offHand)
    local mainHandRestored = weapon.guid == gear[mainHand].guid
    if mainHandRestored and gear[offHand] and not secondary then return end
    local offHandRestored = not gear[offHand] or (secondary and secondary.guid == gear[offHand].guid)
    ProfessionKitFishingGear = nil
    local notify = restoreNoticeDeadline and GetTime() <= restoreNoticeDeadline
    restoreNoticeDeadline = nil
    if notify and mainHandRestored and offHandRestored then
        local names = C_Item.GetItemInfo(weapon.id) or "main hand"
        if gear[offHand] then names = names .. " + " .. (C_Item.GetItemInfo(gear[offHand].id) or "off hand") end
        ShowSwapNotice("Restored " .. names)
    end
end

local function BagLocation(item)
    local location = C_Item.GetItemLocation(item.guid)
    if not location or not location:IsBagAndSlot() or not location:IsValid() then return end
    local bag = location:GetBagAndSlot()
    if bag < 0 or bag > (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS) then return end
    if C_Item.GetItemGUID(location) == item.guid and C_Item.GetItemID(location) == item.id then return location end
end

-- Resolve bag positions again at click time. Never overwrite a manually
-- selected weapon or dispatch half a pair when the other piece is missing.
local function RestoreAction(gear, equipped)
    if not gear or gear ~= ProfessionKitFishingGear then return end
    local transfers = {}
    for slot = mainHand, offHand do
        local item = gear[slot]
        local worn = WornItem(slot)
        if not (item and worn and worn.guid == item.guid) then
            if slot == mainHand and not equipped then return end
            if slot == offHand and GetInventoryItemID("player", offHand) then return end
            if item then
                local location = BagLocation(item)
                if not location or C_Item.IsLocked(location) then return end
                transfers[#transfers + 1] = {slot = slot, location = location, guid = item.guid}
            end
        end
    end
    if #transfers > 0 then return "restore", transfers end
end

-- An action-bar macro cannot /click a second macro. Use the verified bag
-- copies directly on the secure click, including for partial restores.
local function RestoreHands(transfers, showNotice)
    restoreNoticeDeadline = nil
    for index, transfer in ipairs(transfers) do
        if InCombatLockdown() or GetCursorInfo() or SpellIsTargeting() then return end
        if not transfer.location:IsValid() or C_Item.GetItemGUID(transfer.location) ~= transfer.guid or C_Item.IsLocked(transfer.location) then return end
        C_Container.PickupContainerItem(transfer.location:GetBagAndSlot())
        local pickedUp = C_Cursor.GetCursorItem()
        if not pickedUp or C_Item.GetItemGUID(pickedUp) ~= transfer.guid then
            ClearCursor()
            return
        end
        -- Equipment events can fire inside the drop. Arm only the last transfer.
        if showNotice and index == #transfers then restoreNoticeDeadline = GetTime() + swapConfirmationSeconds end
        PickupInventoryItem(transfer.slot)
        if GetCursorInfo() then
            restoreNoticeDeadline = nil
            ClearCursor()
            return
        end
    end
end

local function CarriedPoles(equipped, preferred)
    local poles, seen = {}, {}
    local selected = 1
    if equipped then poles[1], seen[equipped] = equipped, true end
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            if itemID and not seen[itemID] and Fishing.IsPole(itemID) then
                poles[#poles + 1], seen[itemID] = itemID, true
                if itemID == preferred then selected = #poles end
            end
        end
    end
    return poles, selected
end

-- Both shortcuts work before the Fishing panel has ever been built. Finish a
-- partial restore before considering another pole, even with a weapon equipped.
local function SwapAction()
    Fishing.SyncGear()
    local equipped = EquippedPole()
    if equipped or ProfessionKitFishingGear then
        return RestoreAction(ProfessionKitFishingGear, equipped)
    end
    local poles, selected = CarriedPoles(nil, ProfessionKitFishingPole)
    local pole = poles[selected]
    if pole and RememberHands(pole, true) then return "item", "item:" .. pole end
end

local swapButton = CreateFrame("Button", "ProfessionKitFishingSwapButton", UIParent, "SecureActionButtonTemplate")
swapButton:RegisterForClicks("LeftButtonUp")
swapButton:SetAttribute("useOnKeyDown", false)
swapButton:SetScript("PreClick", function(self, _, down)
    if down or InCombatLockdown() or addon.state.craftRequest or GetCursorInfo() or SpellIsTargeting() then return end
    if not addon.Client.ProfessionSkill(356) then return end
    local action, value = SwapAction()
    if action == "restore" then return RestoreHands(value, true) end
    self:SetAttribute("item", action == "item" and value or nil)
    self:SetAttribute("type", action)
end)
swapButton:SetScript("PostClick", function(self)
    -- A later keypress in combat cannot edit protected attributes.
    if not InCombatLockdown() then self:SetAttribute("type", nil) end
end)

local function PickupSwapMacro()
    if InCombatLockdown() or GetCursorInfo() or SpellIsTargeting() then return end
    local pole = addon.UI.fishing.equip.pole
    if not pole then return end
    local index = GetMacroIndexByName(swapMacroName)
    if not index or index == 0 then
        local icon = select(5, C_Item.GetItemInfoInstant(pole))
        local created = pcall(CreateMacro, swapMacroName, icon or 136245, swapMacroBody, true)
        index = GetMacroIndexByName(swapMacroName)
        if not created or not index or index == 0 then
            DEFAULT_CHAT_FRAME:AddMessage("ProfessionKit: Could not create Swap pole. Check for a free character macro slot.")
            return
        end
    end
    local name, _, body = GetMacroInfo(index)
    if name ~= swapMacroName or not body or body:gsub("%s+$", "") ~= swapMacroBody then
        DEFAULT_CHAT_FRAME:AddMessage("ProfessionKit: Another macro is named Swap pole. Rename it to use this shortcut.")
        return
    end
    PickupMacro(index)
end

local function CurrentGear()
    local pole = EquippedPole()
    if pole then return pole, GetWeaponEnchantInfo() end
end

-- Recheck the selected action on the actual press, including changes still waiting
-- for BAG_UPDATE_DELAYED. Never target an existing spell on the player's cursor.
local function Action(control, rank, equipped, active)
    if InCombatLockdown() or addon.state.craftRequest or not addon.UI.showingFishing then return end
    local view = addon.UI.fishing
    if equipped ~= view.equipped then return end
    if control == view.restore then return RestoreAction(view.previousGear, equipped) end
    if control.pole then
        if Fishing.IsPole(control.pole) and control.pole ~= equipped and addon.Client.BagCount(control.pole) > 0 then
            return "item", "item:" .. control.pole
        end
    elseif equipped and equipped == view.equip.pole then
        local lure = control.lure
        if lure and not addon.UI.trainerProfessionID then
            if rank and rank >= lure.rank and not active and addon.Client.BagCount(lure.id) > 0 then
                return "item", "item:" .. lure.id, mainHand
            end
        elseif control.cast then
            local spell = FishingSpell()
            if spell then return "spell", spell end
        end
    end
end

local function PrepareClick(self)
    if InCombatLockdown() then return end
    self:SetAttribute("type1", nil)
    self:SetAttribute("target-slot1", nil)
    local action, value, target
    if self.control:IsVisible() and not GetCursorInfo() and not SpellIsTargeting() then
        local profession = addon.Client.ProfessionSkill(356)
        if profession then action, value, target = Action(self.control, profession.skillLevel, CurrentGear()) end
    end
    if action == "item" and self.control.pole and not addon.UI.fishing.equipped then
        RememberHands(self.control.pole, false)
    end
    if action == "restore" then return RestoreHands(value, false) end
    self:SetAttribute("item1", action == "item" and value or nil)
    self:SetAttribute("spell1", action == "spell" and value or nil)
    self:SetAttribute("target-slot1", target)
    self:SetAttribute("type1", action)
end

-- Anchoring a protected button to the browser would lock its parents in combat.
-- Use independent screen coordinates and let the secure state driver hide all
-- hit areas on combat entry. Only a visible Fishing view can show them again.
local function BuildActions(view)
    local layer = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    layer:Hide()
    layer:SetFrameStrata("HIGH")
    layer:SetAttribute("_onstate-combat", [[if newstate == "combat" then self:Hide() end]])
    RegisterStateDriver(layer, "combat", "[combat] combat; idle")
    view.actions = layer
    for _, control in ipairs(view.controls) do
        local button = CreateFrame("Button", nil, layer, "SecureActionButtonTemplate")
        control.action, button.control = button, control
        button:RegisterForClicks("LeftButtonUp")
        button:SetAttribute("useOnKeyDown", false)
        button:SetScript("PreClick", PrepareClick)
        button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        button:SetSize(control:GetWidth(), control:GetHeight())
        button:SetShown(control:IsEnabled())
        local _, _, _, x, y = control:GetPoint()
        button:SetPoint("TOPLEFT", layer, "TOPLEFT", control.panelLeft + x, y - control.panelTop)
    end
end

function Fishing.HideActions()
    local view = addon.UI.fishing
    if view and view.actions and not InCombatLockdown() then view.actions:Hide() end
end

function Fishing.PositionActions()
    local view = addon.UI.fishing
    if not view or not view.frame:IsVisible() or InCombatLockdown() then return end
    if not view.actions then BuildActions(view) end
    local layer = view.actions
    local left, top, scale = view.frame:GetLeft(), view.frame:GetTop(), addon.UI.frame:GetScale()
    if not left or not top then layer:Hide(); return end
    if left ~= view.left or top ~= view.top or scale ~= view.scale then
        view.left, view.top, view.scale = left, top, scale
        layer:SetScale(scale)
        layer:ClearAllPoints()
        layer:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        layer:SetSize(view.frame:GetWidth(), view.frame:GetHeight())
    end
    local level = view.frame:GetFrameLevel() + 5
    if layer:GetFrameLevel() ~= level then layer:SetFrameLevel(level) end
    if not layer:IsShown() then layer:Show() end
end

local function ItemDisplay(row, itemID, fallback)
    local name, link, icon
    if itemID then
        name, link = C_Item.GetItemInfo(itemID)
        icon = select(5, C_Item.GetItemInfoInstant(itemID))
        if not name then addon.Client.RequestMissingItem(itemID) end
    end
    row.name:SetText(name or fallback)
    row.icon:SetTexture(icon or 134400)
    addon.UI.SetTooltipLink(row, link or (itemID and "item:" .. itemID))
end

local function ShowHands(view, equipped)
    local gear = ProfessionKitFishingGear
    view.previousGear = gear
    view.restore:SetShown(gear ~= nil)
    view.gearHeading:SetText((gear or equipped) and "Previous gear" or "Current gear")
    local count = 0
    for slot = mainHand, offHand do
        local row = view.hands[slot]
        local worn = WornItem(slot)
        local item = gear and gear[slot]
        if not gear and not equipped then item = worn end
        row:SetShown(item ~= nil)
        if item then
            count = count + 1
            ItemDisplay(row, item.id, "Loading gear...")
            local detail = slot == mainHand and "Main hand" or "Off hand"
            local location
            if worn and worn.guid == item.guid then
                location = ItemLocation:CreateFromEquipmentSlot(slot)
                detail = detail .. "    Equipped"
            else
                location = BagLocation(item)
                detail = detail .. (location and "    In bags" or "    Not in bags")
            end
            if location then addon.UI.SetTooltipLink(row, C_Item.GetItemLink(location) or row.tooltipLink) end
            row.detail:SetText(detail)
        end
    end
    view.emptyGear:SetShown(count == 0)
    view.emptyGear:SetText(equipped and "No previous gear recorded." or "No weapon equipped.")
end

local function UpdateLureTimer(view, active, remaining)
    if not active or not remaining or remaining <= 0 then
        view.lureTimer:Hide()
        return
    end
    local seconds = math.ceil(remaining / 1000)
    local color = view.timerColors.normal
    if seconds <= 15 then
        color = view.timerColors.urgent
    elseif seconds <= 60 then
        color = view.timerColors.warning
    end
    view.lureRemaining:SetText(("%d:%02d"):format(math.floor(seconds / 60), seconds % 60))
    view.lureRemaining:SetTextColor(unpack(color))
    view.lureTimer:SetBackdropBorderColor(unpack(color))
    view.lureTimer:Show()
end

function Fishing.UpdateStatus()
    local view = addon.UI.fishing
    local equipped, active, remaining = CurrentGear()
    UpdateLureTimer(view, active, remaining)
    if InCombatLockdown() then
        view.status:SetText("In combat")
    elseif addon.state.craftRequest then
        view.status:SetText("Crafting in progress")
    elseif not equipped then
        view.status:SetText("No pole equipped")
    elseif equipped ~= view.equip.pole then
        view.status:SetText("Selected pole not equipped")
    elseif active then
        view.status:SetText(remaining and remaining <= 60000 and "Lure expiring soon" or "Pole enhancement active")
    else
        view.status:SetText("No active lure")
    end
    for _, control in ipairs(view.controls) do
        local available = Action(control, addon.UI.selectedProfession.rank, equipped, active) ~= nil
        if control.available ~= available then
            control.available = available
            control:Available(available)
        end
        if control.action and not InCombatLockdown() and control.action:IsShown() ~= available then control.action:SetShown(available) end
    end
end

function Fishing.Refresh()
    local view = addon.UI.fishing
    local equipped = EquippedPole()
    Fishing.SyncGear()
    ShowHands(view, equipped)
    local preferred = ProfessionKitFishingPole
    if equipped then preferred = equipped == view.equipped and view.equip.pole or equipped end
    local poles, selected = CarriedPoles(equipped, preferred)
    view.equipped, view.poles, view.selected = equipped, poles, selected
    local pole = poles[selected]
    view.equip.pole = pole
    ItemDisplay(view.pole, pole, pole and "Loading pole..." or "No fishing pole")
    view.nextPole:SetShown(#poles > 1)
    view.equip.label:SetText(pole and pole == equipped and "Equipped" or "Equip pole")
    view.pole.detail:SetText(pole and (pole == equipped and "Equipped" or "In bags") or "Not in bags")
    view.swapHint:SetShown(pole ~= nil)
    local spellID = FishingSpell()
    local spell = spellID and C_Spell.GetSpellInfo(spellID)
    view.hook.icon:SetTexture(spell and spell.iconID or 136245)
    for index, lure in ipairs(lures) do
        local row = view.rows[index]
        ItemDisplay(row, lure.id, lure.name)
        local count = addon.Client.BagCount(lure.id)
        row.count:SetText("x" .. count)
        row.detail:SetText(("+%d Fishing    %d min"):format(lure.bonus, lure.minutes))
        local meetsRequirement = addon.UI.selectedProfession.rank >= lure.rank
        row.requirement:SetShown(not meetsRequirement)
        row.apply:SetShown(meetsRequirement)
        row.icon:SetDesaturated(count == 0)
    end
    Fishing.PositionActions()
    Fishing.UpdateStatus()
end

function Fishing.Build(workspace, Panel, Text, Button, Hint, colors, selectedPanelBackdrop)
    local view = {rows = {}, controls = {}}
    local frame = CreateFrame("Frame", nil, workspace)
    view.frame = frame
    frame:SetPoint("TOPLEFT", workspace, "TOPLEFT", 0, 0)
    frame:SetSize(workspace:GetWidth(), 408)
    frame:SetScript("OnHide", Fishing.HideActions)
    frame:SetScript("OnUpdate", Fishing.PositionActions)
    local left = Panel(frame, 354, 350, 12, 46, colors.inset)
    local right = Panel(frame, 406, 384, 378, 12, colors.recipeDetail, selectedPanelBackdrop)
    view.lures = right
    local function ActionButton(parent, label, width, x, y)
        local button = Button(parent, label, width, 32, x, y, nil)
        local _, _, _, panelLeft, panelOffset = parent:GetPoint()
        button.panelLeft, button.panelTop = panelLeft, -panelOffset
        table.insert(view.controls, button)
        return button
    end
    local function ItemRow(parent, y, width, nameWidth)
        local row = Panel(parent, width, 48, 12, y, colors.inset)
        row:EnableMouse(true)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(32, 32)
        row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -8)
        row.name = Text(row, "", nameWidth, 48, 7, 13)
        row.detail = Text(row, "", width - 62, 48, 26, 11, colors.muted)
        return row
    end
    Text(left, "Fishing pole", 200, 12, 14, 16, colors.accent)
    view.pole = ItemRow(left, 40, 330, 274)
    view.pole.detail:SetWidth(84)
    view.swapHint = Text(view.pole, "Drag to action bar to swap", 180, 138, 26, 11, colors.accent)
    view.swapHint:SetJustifyH("RIGHT")
    view.pole:RegisterForDrag("LeftButton")
    view.pole:SetScript("OnDragStart", PickupSwapMacro)
    view.equip = ActionButton(left, "Equip pole", 156, 12, 98)
    view.nextPole = Button(left, "Next pole", 156, 32, 186, 98, function()
        view.equip.pole = view.poles[view.selected % #view.poles + 1]
        ProfessionKitFishingPole = view.equip.pole
        Fishing.Refresh()
    end, "row")
    view.hook = CreateFrame("Button", nil, left)
    view.hook:SetSize(36, 36)
    view.hook:SetPoint("TOPLEFT", left, "TOPLEFT", 14, -143)
    view.hook.icon = view.hook:CreateTexture(nil, "ARTWORK")
    view.hook.icon:SetAllPoints(view.hook)
    view.hook:RegisterForDrag("LeftButton")
    view.hook:SetScript("OnDragStart", function()
        if InCombatLockdown() then return end
        local spell = FishingSpell()
        if spell then C_Spell.PickupSpell(spell) end
    end)
    Hint(view.hook, "Fishing", "Drag this hook to your action bar to cast with ProfessionKit closed.")
    view.cast = ActionButton(left, "Cast Fishing", 278, 64, 145)
    view.cast.cast = true
    view.gearHeading = Text(left, "", 178, 12, 203, 16, colors.accent)
    view.restore = ActionButton(left, "Restore gear", 156, 186, 195)
    view.hands = {[mainHand] = ItemRow(left, 235, 330, 274), [offHand] = ItemRow(left, 289, 330, 274)}
    for _, row in pairs(view.hands) do row.name:SetWordWrap(false) end
    view.emptyGear = Text(left, "", 326, 14, 242, 12, colors.muted)
    Text(right, "Lures", 200, 14, 13, 16, colors.accent)
    view.status = Text(right, "", 194, 14, 37, 12, colors.muted)
    view.timerColors = {normal = colors.materialsAvailable, warning = colors.accent, urgent = colors.error}
    view.lureTimer = Panel(right, 176, 42, 218, 10, colors.selected, selectedPanelBackdrop)
    Text(view.lureTimer, "Lure time", 70, 12, 14, 13, colors.text)
    view.lureRemaining = Text(view.lureTimer, "", 82, 82, 7, 24, colors.white)
    view.lureRemaining:SetJustifyH("RIGHT")
    view.lureRemaining:SetShadowColor(0, 0, 0, 1)
    view.lureRemaining:SetShadowOffset(1, -1)
    view.lureTimer:Hide()
    for index, lure in ipairs(lures) do
        local y = 60 + (index - 1) * 53
        local row = ItemRow(right, y, 382, 207)
        row.detail:SetWidth(207)
        row.count = Text(row, "", 42, 255, 8, 12, colors.accent)
        row.count:SetJustifyH("RIGHT")
        row.requirement = Text(row, "Requires\nFishing " .. lure.rank, 80, 300, 10, 12, colors.error)
        row.requirement:SetJustifyH("CENTER")
        row.apply = ActionButton(right, "Apply", 68, 318, y + 8)
        row.apply.lure = lure
        view.rows[index] = row
    end
    return view
end
