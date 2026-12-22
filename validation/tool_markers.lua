local harness = Harness
local restricted = {}
function issecretvalue(value) return value == restricted end
Enum.ItemClass = {Weapon = 2}
Enum.ItemWeaponSubclass = {Fishingpole = 20}
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 4
local inventory = {
    [0] = {6256, 2901, 7005, 6529, 7723, 2770, 264221},
    [2] = {269716, 260811, 285281, 6218, 9149, 6219, 4471, 12709, 19901, 19970},
}
C_Container = {GetContainerItemID = function(bag, slot) return inventory[bag][slot] end}
function C_Item.GetItemInfoInstant(itemID)
    assert(type(itemID) == "number")
    if itemID == 6256 or itemID == 19970 or itemID == 276203 then return itemID, "", "", "", 136245, 2, 20 end
    if itemID == 7723 then return itemID, "", "", "", 136245, 2, 5 end
    return itemID, "", "", "", 136245, 7, 0
end

local function BagButton(parent, name, slot)
    local button = CreateFrame("Button", name, parent)
    button.GetID = function() return slot end
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAlpha(0.8)
    button.icon:SetVertexColor(0.7, 0.65, 0.6)
    button.icon:SetDesaturated(true)
    return button
end
local methods = getmetatable(UIParent).__index
function methods:SetVertexColor(red, green, blue) self.tint = {red, green, blue} end
function harness.IconIntact(button)
    return button.icon:GetAlpha() == 0.8 and button.icon.tint[1] == 0.7 and button.icon.desaturated
end
function harness.ToolMarker(button)
    for _, region in ipairs(harness.frames) do
        if region.texture == "Interface\\AddOns\\ProfessionKit\\MinimapIcon.tga" and region.parent.parent == button then
            assert(region.mask and region:IsShown() and region:GetAlpha() == 1 and region.width == 16)
            return region.parent
        end
    end
end
local single = CreateFrame("Frame", "ContainerFrame1", UIParent)
function single:GetName() return self.widgetName end
function single:GetID() return 0 end
single.size = #inventory[0]
single:Hide()
local buttons = {}
for index = 1, single.size do
    buttons[index] = BagButton(single, "ContainerFrame1Item" .. index, single.size + 1 - index)
end
local combined = CreateFrame("Frame", "ContainerFrameCombinedBags", UIParent)
combined.Items = {}
for slot = 1, #inventory[2] do
    local button = BagButton(combined, nil, slot)
    button.bagID = 2
    combined.Items[slot] = button
end
harness.Event("ADDON_LOADED", "ProfessionKit")
harness.Event("PLAYER_LOGIN")
single:Show()
local pole = harness.ToolMarker(buttons[7])
local pick = harness.ToolMarker(buttons[6])
local knife = harness.ToolMarker(buttons[5])
harness.Check("Blizzard bags use actual slot IDs for the pole, mining pick and skinning knife",
    pole:IsShown() and pick:IsShown() and knife:IsShown() and pole.points[1][1] == "TOPRIGHT" and not pole.shade:IsShown())
local marked = 0
for index = 1, 4 do if harness.ToolMarker(buttons[index]) then marked = marked + 1 end end
harness.Check("Lures, ordinary weapons, ore and schematics have no field kit", marked == 0)
local combinedTools = 0
for _, button in ipairs(combined.Items) do
    local marker = harness.ToolMarker(button)
    if marker and marker:IsShown() then combinedTools = combinedTools + 1 end
end
harness.Check("Combined bags mark the Keen Skinning Knife, Gnomish Army Knife, crafting tools and other poles", combinedTools == #inventory[2])
function combined:EnumerateValidItems() return ipairs(self.Items) end
harness.Event("MERCHANT_SHOW")
harness.Check("Vendor darkens carried tool art and preserves the existing icon state and bright logo",
    pole.shade:IsShown() and pole.shade.lineColor[4] == 0.55 and pick.shade:IsShown() and knife.shade:IsShown()
    and harness.ToolMarker(buttons[7]) == pole and harness.IconIntact(buttons[7]) and harness.ToolMarker(combined.Items[1]).shade:IsShown())
inventory[0][1], inventory[0][4], inventory[0][3] = 6529, 6256, nil
inventory[2][1], inventory[2][2] = restricted, 2770
harness.Event("BAG_UPDATE_DELAYED")
local moved = harness.ToolMarker(buttons[4])
harness.Check("Sorting, removal and restricted slots clear stale vendor shading on reused buttons",
    moved:IsShown() and moved.shade:IsShown() and not pole:IsShown() and not pole.shade:IsShown() and not knife:IsShown()
    and not harness.ToolMarker(combined.Items[1]).shade:IsShown() and not harness.ToolMarker(combined.Items[2]):IsShown())
harness.Event("MERCHANT_CLOSED")
harness.Check("Leaving the vendor keeps native bag logos and removes only ProfessionKit shading",
    moved:IsShown() and not moved.shade:IsShown() and not pick.shade:IsShown() and harness.IconIntact(buttons[4]))
single:Hide()
inventory[0][4], inventory[0][1] = nil, 276203
harness.Event("BAG_UPDATE_DELAYED")
single:Show()
harness.Check("Reopening native bags reuses the marker for a different fishing pole", not moved:IsShown() and pole:IsShown() and not pole.shade:IsShown())
harness.Event("AUCTION_HOUSE_SHOW")
harness.Check("Native bags shade poles and picks at auction", pole.shade:IsShown() and pick.shade:IsShown())
harness.Event("AUCTION_HOUSE_CLOSED")
harness.Check("Leaving auctions removes only the shade in native bags", pole:IsShown() and not pole.shade:IsShown() and not pick.shade:IsShown())
