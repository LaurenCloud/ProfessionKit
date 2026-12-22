local harness, addon = Harness, ProfessionKitAddon
local UI = addon.UI
local mainHand, enchantTime, targeting, pickedUp = 7723
local offHand, locked, wrongCopy, cursor, cursorItem, rejectDrop
local swapMacro, macroOnBar, macroSlotsFull
local creationCount, transfers = 0, {}
local alerts = {}
UIErrorsFrame = {}
function UIErrorsFrame:AddMessage(message, red, green, blue)
    if message == "Fishing pole equipped!" then
        assert(red == 1 and green == 0.1 and blue == 0.1, "The combat warning should be red")
    else
        assert(red == 0.40 and green == 0.78 and blue == 1, "Fishing swaps should use the same light blue for both directions")
    end
    table.insert(alerts, message)
end
local function TakeAlert()
    assert(#alerts == 1, "Expected one native alert, received " .. #alerts)
    return table.remove(alerts)
end
harness.Item(7723, "Mograine's Might", 0, 0)
harness.Item(1483, "Face Smasher", 0, 0)
harness.Item(1203, "Aegis of Stormwind", 0, 0)
local items = {6256, 6365, 6529, 6530, 6532}
harness.Item(6256, "Fishing Pole", 4, 1)
harness.Item(6365, "Strong Fishing Pole", 180, 1)
harness.Item(6529, "Shiny Bauble", 12, 4)
harness.Item(6530, "Nightcrawlers", 25, 2)
harness.Item(6532, "Bright Baubles", 62, 20)
harness.Item(279967, "Fish Bowl", 0, 0)
harness.Recipe(1229745, 356, "Fish Bowl", 279967, 1, 75, 1, {}, 2717)
Enum.ItemClass = {Weapon = 2}
Enum.ItemWeaponSubclass = {Fishingpole = 20}
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 4
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 2 and #items or 0 end,
    GetContainerItemID = function(bag, slot) return items[slot] end,
}
function C_Item.GetItemInfoInstant(itemID)
    return itemID, "", "", "", 136245, 2, (itemID == 6256 or itemID == 6365) and 20 or 10
end
function GetInventoryItemID(unit, slot)
    assert(unit == "player" and (slot == 16 or slot == 17))
    if slot == 16 then return mainHand end
    return offHand
end
ItemLocation = {}
function ItemLocation:CreateFromEquipmentSlot(slot)
    return setmetatable({equipped = slot}, {__index = ItemLocation})
end
function ItemLocation:IsBagAndSlot() return self.index ~= nil end
function ItemLocation:GetBagAndSlot() return 2, self.index end
function ItemLocation:IsValid() return C_Item.GetItemID(self) ~= nil end
function C_Item.GetItemID(location)
    if location.equipped then return GetInventoryItemID("player", location.equipped) end
    return items[location.index]
end
function C_Item.GetItemGUID(location)
    if location.index and location.index == wrongCopy then return "other-copy" end
    return "copy-" .. C_Item.GetItemID(location)
end
function C_Item.GetItemLocation(guid)
    for index = 1, #items do
        local location = setmetatable({index = index}, {__index = ItemLocation})
        if C_Item.GetItemGUID(location) == guid then return location end
    end
end
function C_Item.GetItemLink(location) return "item:" .. C_Item.GetItemID(location) end
function C_Item.IsLocked(location) return locked == location.index end
function GetWeaponEnchantInfo() return enchantTime ~= nil, enchantTime end
function GetCursorInfo() return cursor end
function ClearCursor() cursor, cursorItem = nil, nil end
C_Cursor = {GetCursorItem = function() return cursorItem end}
function C_Container.PickupContainerItem(bag, index)
    assert(not cursor and not harness.combat and bag == 2 and items[index] and index ~= locked)
    cursor, cursorItem = "item", setmetatable({index = index}, {__index = ItemLocation})
end
function PickupInventoryItem(slot)
    assert(not harness.combat and cursorItem and (slot == 16 or slot == 17))
    if rejectDrop then return end
    transfers[#transfers + 1] = ("%d from %d:%d"):format(slot, cursorItem:GetBagAndSlot())
    ClearCursor()
end
function GetMacroIndexByName(name)
    return swapMacro and swapMacro.name == name and 121 or 0
end
function GetMacroInfo(index)
    assert(index == 121 and swapMacro)
    return swapMacro.name, swapMacro.icon, swapMacro.body
end
function CreateMacro(name, icon, body, perCharacter)
    if macroSlotsFull then error("Character macros full") end
    assert(not harness.combat and perCharacter and not swapMacro)
    creationCount = creationCount + 1
    swapMacro = {name = name, icon = icon, body = body .. "\r\n"}
    return 121
end
function PickupMacro(index)
    assert(index == 121 and not cursor and not harness.combat)
    cursor = "macro"
end
function SpellIsTargeting() return targeting end
function C_Spell.PickupSpell(id) pickedUp = id end
C_SpellBook = {IsSpellKnown = function(id) return id == 7620 or (id == 7731 and harness.professions[4].rank >= 75) end}
function RegisterStateDriver(layer, state, conditional)
    assert(not harness.combat and state == "combat" and conditional == "[combat] combat; idle")
    assert(layer:GetAttribute("_onstate-combat"):find("self:Hide()", 1, true))
end
-- Where Blizzard's local source is available, exercise the template dispatcher
-- too. Only the final protected calls and game state are simulated here.
local dispatched, used, slot
if harness.secureTemplates then
    function CopyTable(value) return value end
    function GetFrameMetatable()
        return {__index = {GetAttribute = function(frame, prefix, name, suffix)
            if not name then return frame:GetAttribute(prefix) end
            return frame:GetAttribute(prefix .. name .. suffix) or frame:GetAttribute(name)
        end}}
    end
    function IsShiftKeyDown() return false end
    function IsControlKeyDown() return false end
    function IsAltKeyDown() return false end
    function GetCVarBool() return false end
    function SecureCmdItemParse(value) return value end
    function C_Item.IsEquippableItem(value) return value == "item:6256" or value == "item:6365" end
    function C_Item.IsEquippedItem(value) return value == "item:" .. mainHand end
    function C_Item.EquipItemByName(value) dispatched, used = "item", value end
    function SecureCmdUseItem(value) dispatched, used = "item", value end
    function CastSpellByID(id) dispatched, used = "spell", id end
    function SpellCanTargetItem() return dispatched == "item" and not C_Item.IsEquippableItem(used) end
    function SpellCanTargetItemID() return false end
    function UseInventoryItem(index) slot = index end
    assert(loadstring(harness.secureTemplates, "@SecureTemplates.lua"))()
    harness.Check("Blizzard secure button dispatcher loaded for Fishing", type(SecureActionButton_OnClick) == "function")
end
local function Dispatch(button, mouseButton, keyPress)
    assert(button:IsVisible() and button.template == "SecureActionButtonTemplate")
    dispatched, used, slot, transfers = nil, nil, nil, {}
    button:Run("PreClick", mouseButton, false)
    if harness.secureTemplates then
        SecureActionButton_OnClick(button, mouseButton, false, keyPress, true)
    elseif button:GetAttribute("type") then
        dispatched = button:GetAttribute("type")
        used = button:GetAttribute("item")
    else
        dispatched = button:GetAttribute("type1")
        used = button:GetAttribute("item1") or button:GetAttribute("spell1")
        slot = button:GetAttribute("target-slot1")
    end
    button:Run("PostClick", mouseButton, false)
    if #transfers > 0 then
        assert(not dispatched and not cursor)
        return "restore", table.concat(transfers, ", ")
    end
    return dispatched, used, slot
end
local function Press(control)
    return Dispatch(control.action, "LeftButton", false)
end
local buttonName, mouseButton = harness.swapBinding:match("^CLICK (%w+):(%w+)$")
local function Swap()
    return Dispatch(_G[buttonName], mouseButton, true)
end
local function PressActionBar()
    local _, _, body = GetMacroInfo(macroOnBar)
    local widget, button = body:match("^/click (%w+) (%w+) 0%s*$")
    assert(widget == buttonName and button == mouseButton)
    return Dispatch(_G[widget], button, false)
end

harness.Event("ADDON_LOADED", "ProfessionKit")
ProfessionKitDB.lastProfessionID = 356
if ProfessionKitFishingGear then
    mainHand, items = 6256, {1203, 6529, 1483}
    harness.combat = true
    harness.Event("PLAYER_ENTERING_WORLD")
    harness.Check("Reloading in combat with a pole shows a red warning before Fishing opens", TakeAlert() == "Fishing pole equipped!" and not UI.fishing)
    harness.combat = false
    harness.Event("PLAYER_REGEN_ENABLED")
    swapMacro, macroOnBar = harness.savedSwapMacro, 121
    local barAction, barTransfers = PressActionBar()
    harness.Check("The saved action bar shortcut restores both hands before Fishing opens after reload", not UI.fishing
        and barAction == "restore" and barTransfers == "16 from 2:3, 17 from 2:1")
    local action, text = Swap()
    harness.Check("Swap fishing pole restores both hands after reload before opening Fishing", not UI.fishing
        and action == "restore" and text == "16 from 2:3, 17 from 2:1")
    addon.launcher:Click(); harness.Advance(.5)
    local view = UI.fishing
    action, text = Press(view.restore)
    harness.Check("Reload resolves both previous hands in their new bag positions", action == "restore"
        and text == "16 from 2:3, 17 from 2:1" and view.hands[17].name:GetText() == "Aegis of Stormwind")
    UI.frame:Hide()
    mainHand, offHand, items = 1483, 1203, {6256, 6529, 6365}
    harness.Event("PLAYER_EQUIPMENT_CHANGED", 16)
    action, text = Swap()
    harness.Check("Swap fishing pole remembers the character's selection across reload and bag changes", action == "item" and text == "item:6365")
    items[3] = nil
    action, text = Swap()
    harness.Check("Swap fishing pole falls back to the remaining pole when the selection leaves the bags", action == "item" and text == "item:6256")
    harness.combat = true
    harness.Check("Swap fishing pole cannot replay a previous equip in combat", not Swap())
    return
end
harness.Check("Key Bindings lists Swap fishing pole under ProfessionKit", BINDING_HEADER_PROFESSIONKIT == "ProfessionKit"
    and _G["BINDING_NAME_" .. harness.swapBinding] == "Swap fishing pole" and mouseButton == "LeftButton" and _G[buttonName])
local action, item = Swap()
harness.Check("Swap fishing pole uses the first carried pole before the browser opens", not UI.fishing and action == "item" and item == "item:6256" and not ProfessionKitFishingGear)
harness.Check("Requesting a swap shows no alert before the equipment changes", #alerts == 0)
mainHand, items[1] = 6256, 7723
harness.Event("PLAYER_EQUIPMENT_CHANGED", 16)
local poleAlert = TakeAlert()
harness.Check("Key binding shows a blue native alert before the Fishing browser exists", poleAlert == "Equipped Fishing Pole" and not UI.fishing, poleAlert)
action, item = Swap()
harness.Check("Swap fishing pole returns to a two-handed weapon without opening Fishing", action == "restore" and item == "16 from 2:1")
mainHand, items[1] = 7723, 6256
harness.Event("PLAYER_EQUIPMENT_CHANGED", 16)
local gearAlert = TakeAlert()
harness.Check("A quick restore shows a blue native alert naming the two-handed weapon", gearAlert == "Restored Mograine's Might", gearAlert)
harness.combat = true
harness.Event("PLAYER_REGEN_DISABLED")
harness.Check("Entering combat with a weapon and poles in the bags stays quiet", #alerts == 0)
harness.Check("Swap fishing pole cannot replay the last restore in combat", not Swap())
addon.launcher:Click(); harness.Advance(.5)
local view = UI.fishing
harness.Check("Fishing opens read-only in combat without building protected controls", view.frame:IsVisible() and not view.actions and not view.equip.enabled)
view.pole:Run("OnDragStart")
harness.Check("Dragging in combat leaves macros and the cursor untouched", creationCount == 0 and not cursor)
harness.combat = false
harness.Event("PLAYER_REGEN_ENABLED"); harness.Advance(1)
harness.Check("Carried poles and bag counts show before any craft book is loaded", view.equip.enabled and not view.cast.enabled
    and not view.rows[1].apply.enabled and view.rows[1].count:GetText() == "x4" and not UI.detail:IsVisible())
harness.Check("Fishing shows current hands without a restore action", view.hands[16].name:GetText() == "Mograine's Might" and not view.restore.action:IsShown())
harness.Snapshot("fishing-poles")
items[6] = 6256
harness.Event("BAG_UPDATE_DELAYED"); harness.Advance(.5)
harness.Check("Next pole lists two distinct pole types once each when carrying a duplicate", #view.poles == 2
    and view.poles[1] == 6256 and view.poles[2] == 6365 and view.nextPole:IsVisible())
items[6] = nil
swapMacro = {name = "Swap pole", body = "/say personal macro"}
view.pole:Run("OnDragStart")
harness.Check("A macro name collision leaves the existing macro untouched", not cursor and swapMacro.body == "/say personal macro" and harness.messages[#harness.messages]:find("Rename it"))
swapMacro, macroSlotsFull = nil, true
view.pole:Run("OnDragStart")
harness.Check("Full character macro slots explain why the drag was cancelled", not cursor and not swapMacro and harness.messages[#harness.messages]:find("free character macro slot"))
macroSlotsFull = false
view.pole:Run("OnDragStart")
harness.Check("Dragging the pole picks up one character macro without moving gear", cursor == "macro" and swapMacro.name == "Swap pole"
    and creationCount == 1 and not ProfessionKitFishingGear and mainHand == 7723)
macroOnBar = GetMacroIndexByName("Swap pole")
harness.savedSwapMacro = swapMacro
ClearCursor()
view.nextPole:Click()
view.pole:Run("OnDragStart")
harness.Check("A second drag reuses the same shortcut after changing poles", cursor == "macro" and creationCount == 1)
ClearCursor()
UI.frame:Hide()
action, item = PressActionBar()
harness.Check("The action bar uses the newly selected pole with the browser closed", action == "item" and item == "item:6365")
harness.Check("Dragging the shortcut and requesting a pole never announce a result", #alerts == 0)
mainHand, items[2] = 6365, 7723
harness.Event("PLAYER_EQUIPMENT_CHANGED", 16)
poleAlert = TakeAlert()
harness.Check("The action bar shows the selected pole in a blue native alert", poleAlert == "Equipped Strong Fishing Pole" and not UI.frame:IsVisible(), poleAlert)
harness.Advance(.25)
harness.Event("PLAYER_EQUIPMENT_CHANGED", 17)
harness.Check("A second equipment event does not repeat the native alert", #alerts == 0)
PressActionBar()
mainHand, items[2] = 7723, 6365
harness.Event("PLAYER_EQUIPMENT_CHANGED", 16)
harness.Check("The action bar confirms the restored weapon once", TakeAlert() == "Restored Mograine's Might")
addon.Open(356); harness.Advance(.5)
action, item = Swap()
harness.Check("Swap fishing pole follows Next pole", action == "item" and item == "item:6365")
action, item = Press(view.equip)
harness.Check("A pole click alone does not commit the previous gear", not ProfessionKitFishingGear)
harness.Check("Equip follows the chosen pole", action == "item" and item == "item:6365")
view.nextPole:Click()
action, item = Press(view.equip)
harness.Check("Basic pole is selectable without equipping a different item", action == "item" and item == "item:6256")
mainHand, items[1] = 6256, 7723
harness.Event("PLAYER_EQUIPMENT_CHANGED", 16); harness.Advance(.5)
harness.Check("Only a confirmed pole offers the previous weapon", view.restore.enabled and ProfessionKitFishingGear[16].guid == "copy-7723" and not view.hands[17]:IsShown())
action, item = Press(view.restore)
harness.Check("One weapon targets only the original main hand", action == "restore" and item == "16 from 2:1")
wrongCopy = 1
harness.Check("Losing the saved copy just before clicking cannot equip a duplicate", not Press(view.restore) and not Swap())
wrongCopy = nil
local apply = view.rows[1].apply
harness.Check("Apprentice can apply a Shiny Bauble but higher skill lures are disabled", apply.enabled and not view.rows[2].apply.enabled and view.cast.enabled)
harness.Check("Locked lures replace Apply with the required Fishing level, even with none in bags",
    not view.rows[1].requirement:IsShown() and apply:IsVisible() and view.rows[2].requirement:IsVisible()
    and view.rows[2].requirement:GetText() == "Requires\nFishing 50" and not view.rows[2].apply:IsVisible()
    and view.rows[6].requirement:IsVisible() and view.rows[6].requirement:GetText() == "Requires\nFishing 100"
    and not view.rows[6].apply.action:IsVisible() and view.rows[6].count:GetText() == "x0")
harness.Check("Without QuestieDB the trainer control stays hidden", not UI.trainers.toggle:IsShown())
function GetLibQuestieDB() return nil, "Unsupported contract" end
UI.Refresh()
harness.Check("An incompatible QuestieDB leaves the fishing controls available", not UI.trainers.toggle:IsShown() and view.cast.action:IsShown())
function GetLibQuestieDB()
    return {Npc = {GetAllIds = function() return {} end, Get = function() end},
        Support = {Get = function() return {private = {areaIdToUiMapId = "[12] = 1429,", areaIdToUiMapIdOverride = ""}} end}}
end
function UnitFactionGroup() return "Alliance" end
UI.Refresh()
UI.trainers.toggle:Click()
harness.Check("Fishing trainers replace the lure panel and its action targets while leaving Cast available",
    UI.trainers.panel:IsVisible() and not view.lures:IsVisible() and not apply.action:IsShown() and view.cast.action:IsShown())
UI.trainers.back:Click()
harness.Check("Returning to the lure panel restores Apply", view.lures:IsVisible() and apply.action:IsShown())
GetLibQuestieDB = nil
UI.Refresh()
view.hook:Run("OnDragStart")
action, item = Press(view.cast)
harness.Check("The hook and cast action use the learned spell", pickedUp == 7620 and action == "spell" and item == 7620)
harness.Snapshot("fishing-equipped")
local target
action, item, target = Press(apply)
harness.Check("Shiny Bauble targets only the equipped main hand", action == "item" and item == "item:6529" and target == 16)
view.nextPole:Click()
harness.Check("Browsing a different pole requires equipping it before applying a lure", not apply.enabled and not view.cast.enabled and view.equip.enabled)
view.nextPole:Click()
mainHand = 6365
harness.Check("Swapping poles just before a click cannot consume a lure", not Press(apply))
mainHand = 7723
action, item, target = Press(apply)
harness.Check("Last-moment weapon replacement clears both action and target", not action and not item and not target)
mainHand, targeting = 6256, true
harness.Check("A pending targeting cursor is left alone", not Press(apply))
targeting, harness.inventory[6529] = false, 0
harness.Check("The last lure disappearing before the click cancels its use", not Press(apply))
harness.inventory[6529], enchantTime = 3, 592000
harness.Event("UNIT_INVENTORY_CHANGED", "player")
harness.Check("Lure duration and consumption update while further applications are blocked", not apply.enabled and view.lureTimer:IsVisible()
    and view.lureRemaining:GetText() == "9:52" and view.lureRemaining.textColor[1] == view.timerColors.normal[1]
    and view.rows[1].count:GetText() == "x3" and view.cast.enabled)
harness.Snapshot("fishing-active")
local function TickLure(remaining)
    enchantTime = remaining
    harness.Advance(1)
    for _, frame in ipairs(harness.frames) do
        if frame.events and frame.events.TRADE_SKILL_SHOW then frame:Run("OnUpdate", 1) end
    end
end
TickLure(59999)
harness.Check("The last minute turns the lure countdown gold on the regular UI tick", view.lureRemaining:GetText() == "1:00"
    and view.lureRemaining.textColor[2] == view.timerColors.warning[2] and view.status:GetText() == "Lure expiring soon")
TickLure(14250)
harness.Check("Final fifteen seconds turn red without unlocking Apply", view.lureRemaining:GetText() == "0:15"
    and view.lureRemaining.textColor[2] == view.timerColors.urgent[2] and not apply.enabled)
harness.Snapshot("fishing-expiring")
view.nextPole:Click()
harness.Check("Browsing the spare pole keeps the equipped pole timer visible", view.lureTimer:IsVisible() and view.status:GetText() == "Selected pole not equipped")
view.nextPole:Click()
TickLure(1)
harness.Check("The last fraction of a second still displays one second", view.lureRemaining:GetText() == "0:01" and not apply.enabled)
TickLure(nil)
harness.Check("Expiry hides the countdown and re-enables Apply without a bag change", not view.lureTimer:IsVisible() and apply.enabled and view.status:GetText() == "No active lure")
harness.professions[4].rank, harness.professions[4].maximum, harness.professions[4].bonus = 50, 150, 50
harness.Event("SKILL_LINES_CHANGED"); harness.Advance(1)
harness.Check("Fishing 50 unlocks Nightcrawlers while a temporary bonus leaves Fishing 100 requirements visible",
    not view.rows[2].requirement:IsShown() and view.rows[2].apply:IsVisible() and view.rows[2].apply.action:IsVisible()
    and not view.rows[3].requirement:IsShown() and view.rows[3].apply:IsVisible() and not view.rows[3].apply.enabled
    and view.rows[4].requirement:IsVisible() and not view.rows[4].apply:IsShown() and not view.rows[4].apply.action:IsVisible())
harness.Snapshot("fishing-requirements")
harness.professions[4].rank, harness.professions[4].bonus = 100, 0
harness.Event("SKILL_LINES_CHANGED"); harness.Advance(1)
for _, row in ipairs(view.rows) do
    assert(not row.requirement:IsShown() and row.apply:IsVisible(), "Unexpected lure requirement at Fishing 100")
end
action, item, target = Press(view.rows[4].apply)
view.hook:Run("OnDragStart")
harness.Check("Expiry and skill gain unlock carried Bright Baubles and the new Fishing rank", action == "item" and item == "item:6532" and target == 16 and pickedUp == 7731)
harness.windowLeft = 100
view.frame:Run("OnUpdate")
harness.Check("Fishing actions follow the moved window", select(4, view.actions:GetPoint()) == 100)
UI.gathering.toggle:Click()
harness.Check("Recipes hides every protected action and opens the camping browser", not view.actions:IsShown() and UI.search:IsVisible() and not view.frame:IsVisible())
if UI.loadRecipes:IsVisible() then UI.loadRecipes:Click(); harness.Advance(1) end
harness.Check("Fish Bowl is still selectable", UI.selectedRecipe and UI.selectedRecipe.id == 1229745)
UI.gathering.toggle:Click()
harness.Check("Fishing restores the pole controls", view.frame:IsVisible() and view.actions:IsShown())
harness.combat = true
view.actions:Hide() -- Secure state driver in the game
harness.Event("PLAYER_REGEN_DISABLED"); harness.Advance(.5)
harness.Check("Entering combat with the pole equipped shows a red native warning", TakeAlert() == "Fishing pole equipped!")
addon.Open(197); harness.Advance(.5)
harness.combat = false
harness.Event("PLAYER_REGEN_ENABLED"); harness.Advance(.5)
harness.Check("Switching tabs in combat never resurrects fishing actions", not view.actions:IsVisible() and UI.search:IsVisible())
addon.Open(356); harness.Advance(1)
UI.frame:Hide()
harness.Check("Closing the browser removes fishing hit areas", not view.actions:IsVisible() and #harness.crafts == 0)
addon.Open(186); harness.Advance(1)
addon.state.selected = 2657; UI.RefreshList()
UI.quantity:SetText("2"); UI.create:Click()
addon.Open(356); harness.Advance(.5)
harness.Check("Fishing preserves an active Mining batch and disables pole, lure and cast actions", UI.craftingPanel:IsVisible()
    and harness.current == 186 and #harness.crafts == 1 and not apply.enabled and not view.cast.enabled and not view.equip.enabled and not view.restore.action:IsShown())
harness.Snapshot("fishing-during-craft")
harness.Check("Swap fishing pole leaves a running batch alone", not Swap() and not PressActionBar())
harness.CompleteCraft(2657); harness.CompleteCraft(2657); harness.Advance(.5)
harness.Check("Fishing actions return after the batch without triggering another craft", not UI.craftingPanel:IsVisible()
    and view.cast.enabled and apply.enabled and #harness.crafts == 1)
items, mainHand = {6529}, 7723
harness.Event("BAG_UPDATE_DELAYED"); harness.Advance(.5)
view.pole:Run("OnDragStart")
harness.Check("No carried pole leaves all actions disabled and removes stale gear", not view.swapHint:IsShown() and not cursor and not view.equip.enabled and not view.cast.enabled
    and not apply.enabled and not view.pole.tooltipLink and not view.nextPole:IsShown())

harness.Check("Changing weapons by hand retires the previous gear", not ProfessionKitFishingGear and not view.restore.action:IsShown())
harness.Check("Swap fishing pole does nothing without a carried pole", not Swap())
mainHand, offHand, items = 1483, 1203, {6256, 6529, 6365}
harness.Event("PLAYER_EQUIPMENT_CHANGED", 16); harness.Advance(.5)
Press(view.equip)
UI.frame:Hide()
mainHand, offHand, items = 6256, nil, {1483, 6529, 6365, 1203}
harness.Event("PLAYER_EQUIPMENT_CHANGED", 16)
addon.Open(356); harness.Advance(1)
harness.Check("The pole swap records both hands even when the window closes before confirmation", view.restore.enabled and view.hands[17]:IsVisible())
harness.Snapshot("fishing-restore")
view.nextPole:Click()
Press(view.equip)
mainHand, items[3] = 6365, 6256
harness.Event("PLAYER_EQUIPMENT_CHANGED", 16); harness.Advance(.5)
items[1], items[4] = items[4], items[1]
action, item = Press(view.restore)
harness.Check("Pole changes preserve both items and restore uses fresh bag positions", action == "restore" and item == "16 from 2:4, 17 from 2:1")
UI.frame:Hide()
action, item = PressActionBar()
harness.Check("Action bar restores both exact copies from moved bag slots with Fishing closed", action == "restore" and item == "16 from 2:4, 17 from 2:1")
rejectDrop = true
harness.Check("A refused equipment drop releases the cursor without starting the off hand", not PressActionBar() and not cursor and ProfessionKitFishingGear)
harness.Check("Unconfirmed and rejected gear changes show no success alert", #alerts == 0)
rejectDrop = false
addon.Open(356); harness.Advance(.5)
harness.savedFishingGear = ProfessionKitFishingGear
harness.savedFishingPole = ProfessionKitFishingPole
locked = 1
harness.Check("A locked off hand cancels the whole request", not Press(view.restore) and not Swap())
locked = nil
items[1] = 6530
harness.Check("A missing off hand cancels the whole request", not Press(view.restore) and not Swap())
items[1] = 1203
targeting = true
harness.Check("A targeting cursor cancels restore", not Press(view.restore) and not Swap())
targeting = false
cursor = "item"
harness.Check("Swap fishing pole leaves an item on the cursor alone", not Swap())
cursor = nil
harness.combat = true
view.actions:Hide()
harness.Event("PLAYER_REGEN_DISABLED"); harness.Advance(.5)
harness.Check("The next fight warns again with a pole equipped", TakeAlert() == "Fishing pole equipped!")
harness.Check("Combat disables restore", not view.restore.enabled and not view.restore.action:IsVisible() and not PressActionBar())
harness.combat = false
harness.Event("PLAYER_REGEN_ENABLED"); harness.Advance(.5)
PressActionBar()
mainHand, items[4] = 1483, 6365
harness.Event("PLAYER_EQUIPMENT_CHANGED", 16); harness.Advance(.5)
harness.Check("Restoring only the main hand does not announce the pair", #alerts == 0)
action, item = Press(view.restore)
harness.Check("After partial success only the remaining off hand is requested", action == "restore" and item == "17 from 2:1")
action, item = Swap()
harness.Check("Swap fishing pole finishes the off hand before another pole swap", action == "restore" and item == "17 from 2:1")
UI.frame:Hide()
PressActionBar()
offHand, items[1] = 1203, 6529
harness.Event("PLAYER_EQUIPMENT_CHANGED", 17); harness.Advance(.5)
gearAlert = TakeAlert()
harness.Check("Confirmed action bar restore names both items in one blue native alert with the window closed",
    gearAlert == "Restored Face Smasher + Aegis of Stormwind" and not UI.frame:IsVisible(), gearAlert)
addon.Open(356); harness.Advance(1)
harness.Check("Both hands restored clears the saved swap and its hit area", not ProfessionKitFishingGear and not view.restore.action:IsShown() and not view.restore:IsShown())

PressActionBar()
harness.Advance(6)
mainHand, offHand = view.equip.pole, nil
harness.Event("PLAYER_EQUIPMENT_CHANGED", 16); harness.Advance(.5)
harness.Check("An expired equip attempt cannot announce or associate a later manual pole with old gear", not ProfessionKitFishingGear and #alerts == 0
    and not view.restore.action:IsShown() and view.emptyGear:IsVisible() and view.emptyGear:GetText() == "No previous gear recorded.")
harness.Check("Swap fishing pole leaves a manually equipped pole alone without recorded gear", not Swap())

UI.frame:Hide()
harness.combat = true
harness.Event("PLAYER_REGEN_DISABLED")
harness.Check("A manually equipped pole warns with the window closed and no recorded gear", TakeAlert() == "Fishing pole equipped!")
harness.Event("PLAYER_EQUIPMENT_CHANGED", 16)
harness.Event("PLAYER_ENTERING_WORLD")
harness.Check("Repeated equipment and world events stay quiet in the same fight", #alerts == 0)
harness.combat = false
harness.Event("PLAYER_REGEN_ENABLED")
mainHand = 7723
harness.Event("PLAYER_EQUIPMENT_CHANGED", 16)
harness.combat = true
harness.Event("PLAYER_REGEN_DISABLED")
harness.Check("A subsequent fight starts quietly with a weapon equipped", #alerts == 0)
mainHand = 6256
harness.Event("PLAYER_EQUIPMENT_CHANGED", 16)
harness.Check("Equipping a pole mid-fight shows the red warning", TakeAlert() == "Fishing pole equipped!")
