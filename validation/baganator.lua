-- Replay the installed corner registry and pooled item button refresh. Only the
-- configuration, other plugins and WoW client boundaries are simulated.
local harness = Harness
local function Ignore() end
local settings = {
    icon_top_left_corner_array = {"duality"}, icon_top_right_corner_array = {"other"},
    icon_bottom_left_corner_array = {"duality_set_icon"}, icon_bottom_right_corner_array = {"quantity"},
    applied = {},
}
local bags = {
    API = {}, Constants = {}, Skins = {AddFrame = Ignore}, Utilities = {},
    CallbackRegistry = {RegisterCallback = Ignore, TriggerEvent = Ignore},
    Config = {Get = function(key) return settings[key] end, Options = {ICON_CORNERS_AUTO_INSERT_APPLIED = "applied"}},
}
function C_AddOns.DoesAddOnExist() return false end
function C_Item.IsItemDataCachedByID() return true end
function CopyTable(array) return {unpack(array)} end
function tIndexOf(array, value)
    for index, entry in ipairs(array) do if entry == value then return index end end
end
Baganator = {API = {Constants = {}}}
Syndicator = {Search = {}, Constants = {}}
assert(loadfile(BaganatorDirectory .. "/../Syndicator/Search/BaseInfo.lua"))("Syndicator", Syndicator)
for _, path in ipairs({"API/Main.lua", "ItemViewCommon/ItemButton.lua"}) do
    assert(loadfile(BaganatorDirectory .. "/" .. path))("Baganator", bags)
end
bags.API.ApplyCornerPluginsInitial()
harness.Event("ADDON_LOADED", "Baganator")
bags.ItemButtonUtil.UpdateSettings()
local button = CreateFrame("Button", nil, UIParent)
button.icon = button:CreateTexture(nil, "ARTWORK")
BaganatorClassicLiveContainerItemButtonMixin.UpdateTextures(button)
local marker = button.cornerPlugins.professionkit_tools
harness.Check("Installed Baganator puts ProfessionKit tools at top right and preserves other corner assignments",
    marker.points[1][1] == "TOPRIGHT" and settings.icon_top_right_corner_array[1] == "professionkit_tools"
    and settings.icon_top_right_corner_array[2] == "other" and settings.icon_top_left_corner_array[1] == "duality"
    and settings.icon_bottom_left_corner_array[1] == "duality_set_icon" and settings.icon_bottom_right_corner_array[1] == "quantity")
local function Refresh(itemID, bagID)
    button.BGR = {earlyCallback = function()
        if bagID then button.BGR.itemLocation = {bagID = bagID, slotIndex = 3} end
    end}
    bags.ItemButtonUtil.ResetCache(button, {itemID = itemID, itemLink = itemID and "item:" .. itemID})
end
Refresh(2901, 0)
button.icon:SetAlpha(0.8)
button.icon:SetVertexColor(0.7, 0.65, 0.6)
button.icon:SetDesaturated(true)
harness.Check("Baganator marks the mining pick outside the vendor without shading it", marker:IsShown() and not marker.shade:IsShown())
harness.Event("MERCHANT_SHOW")
harness.Check("Vendor opens over existing Baganator slots without changing icon alpha, tint or desaturation",
    marker.shade:IsShown() and harness.IconIntact(button))
Refresh(7723, 0)
harness.Check("Recycled Baganator weapon slot loses both the shade and logo", not marker:IsShown() and not marker.shade:IsShown())
Refresh(7005, 3)
harness.Check("A skinning knife moved into a Baganator slot at the vendor gets both indicators", marker:IsShown() and marker.shade:IsShown())
Refresh(6256, -1)
harness.Check("Bank tools keep their logos without vendor shading", marker:IsShown() and not marker.shade:IsShown())
Refresh(6256, nil)
harness.Check("Cached Baganator items without a live bag location stay undimmed", marker:IsShown() and not marker.shade:IsShown())
Refresh(19970, 1)
harness.Event("MERCHANT_CLOSED")
harness.Check("Closing the vendor restores a carried Baganator fishing pole while retaining its logo", marker:IsShown() and not marker.shade:IsShown())
button.icon:SetVertexColor(0.7, 0.65, 0.6)
harness.Event("AUCTION_HOUSE_SHOW")
harness.Check("At the auction house Baganator darkens the carried pole without altering its icon", marker.shade:IsShown() and harness.IconIntact(button))
harness.Event("AUCTION_HOUSE_CLOSED")
harness.Check("Closing auctions leaves Baganator's tool badge bright and removes its shading", marker:IsShown() and not marker.shade:IsShown())
Refresh(nil)
harness.Check("An empty Baganator slot retains no logo or shade", not marker:IsShown() and not marker.shade:IsShown())
