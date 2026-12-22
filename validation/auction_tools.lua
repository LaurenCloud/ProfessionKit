-- Replay the installed Auctionator grid rebuild and selected item mixins with
-- a single reusable slot, including delayed creation when the AH first opens.
local harness = Harness
local function Ignore() end
function CreateFromMixins(source)
    local object = {}
    for key, value in pairs(source) do object[key] = value end
    return object
end
Enum.ItemQuality = {Poor = 0}
ITEM_QUALITY_COLORS = {[1] = {r = 1, g = 1, b = 1}}
Auctionator.Groups = {Constants = {GroupType = {ClassID = 1, List = 2}}}
Auctionator.Constants = {IsRetail = false}
Auctionator.Config = {Options = {}, Get = function() return 36 end}
for _, path in ipairs({"Groups/ViewItem.lua", "Groups/View.lua", "Tabs/Selling/Mixins/BagItemSelected.lua"}) do
    assert(loadfile(AuctionatorDirectory .. "/Source/" .. path))()
end

local function SaleButton(mixin)
    local button = CreateFrame("Button", nil, UIParent)
    for key, value in pairs(mixin) do button[key] = value end
    for _, field in ipairs({"Icon", "IconSelectedHighlight", "IconBorder"}) do button[field] = button:CreateTexture(nil, "ARTWORK") end
    button.Text = button:CreateFontString()
    return button
end
local button = SaleButton(AuctionatorGroupsViewItemMixin)
local selected = SaleButton(AuctionatorBagItemSelectedMixin)
local group = {SetPoint = Ignore, SetName = Ignore}
function group:Reset() self.buttons = {} end
function group:AddButton(item) table.insert(self.buttons, item) end
local info = {itemID = 2901, quality = 1, sortKey = "pick", itemCount = 1, locations = {{}}, auctionable = true, classID = 2}
local view = {
    UpdateFromExisting = AuctionatorGroupsViewMixin.UpdateFromExisting, UpdateGroupHeights = Ignore,
    buttonPool = {ReleaseAll = Ignore, Acquire = function() return button end},
    groupPool = {ReleaseAll = Ignore, Acquire = function() return group end},
    groupDetails = {{type = 1, classID = 2, name = "Weapon"}}, rawItems = {info}, hiddenItems = {},
}
function C_Item.DoesItemExist(location) return location.itemID ~= nil end
function C_Item.GetItemID(location) return location.itemID end
local nativeButton = CreateFrame("Button", nil, UIParent)
nativeButton.Icon = nativeButton:CreateTexture(nil, "ARTWORK")
local native = {ItemDisplay = {ItemButton = nativeButton}}
function native:GetItem() return self.location end
function native:SetItem(location) self.location = location end
harness.Event("AUCTION_HOUSE_SHOW")
AuctionatorSellingFrame = {BagListing = {View = view}, SaleItemFrame = {Icon = selected}}
AuctionHouseFrame = {ItemSellFrame = native}
view:UpdateFromExisting()
harness.Advance(0)
local gridMarker = harness.ToolMarker(button)
harness.Check("Auctionator Selling shades a mining pick already present when the grid loads", gridMarker:IsShown() and gridMarker.shade:IsShown())
selected:SetItemInfo(info)
native:SetItem({itemID = 6256})
local selectedMarker, nativeMarker = harness.ToolMarker(selected), harness.ToolMarker(nativeButton)
harness.Check("Auctionator's selected pick and Blizzard's Sell pole show both warnings",
    selectedMarker:IsShown() and selectedMarker.shade:IsShown() and nativeMarker:IsShown() and nativeMarker.shade:IsShown())
info.itemID = 7723
view:UpdateFromExisting()
selected:SetItemInfo(info)
native:SetItem(nil)
harness.Check("Auctionator slot reuse and clearing the Blizzard sale remove all three warnings",
    not gridMarker:IsShown() and not gridMarker.shade:IsShown() and not selectedMarker:IsShown() and not selectedMarker.shade:IsShown()
    and not nativeMarker:IsShown() and not nativeMarker.shade:IsShown())
info.itemID = 7005
view:UpdateFromExisting()
selected:SetItemInfo(nil)
harness.Check("A later grid rebuild restores the warning on a knife without changing Auctionator's border", gridMarker.shade:IsShown() and button.IconBorder:IsShown())
harness.Event("AUCTION_HOUSE_CLOSED")
harness.Check("Leaving the auction house clears Auctionator shading", not gridMarker.shade:IsShown())
