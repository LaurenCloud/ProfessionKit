local addonName, addon = ...
local merchantOpen, auctionHouseOpen = false, false
local visibleMarkers = {}
local slotMarkers = {}
local markerSize = 16

-- Most tools share their item subclass with ordinary weapons or trade goods.
-- Use exact Forever IDs for those, and Fishing's weapon subclass for every pole.
local toolIDs = {
    [2901] = true,   -- Mining Pick
    [7005] = true,   -- Skinning Knife
    [269716] = true, -- Keen Skinning Knife
    [12709] = true,  -- Pip's Skinner
    [19901] = true,  -- Zulian Slicer
    [260811] = true, -- Gnomish Army Knife
    [5956] = true,   -- Blacksmith Hammer
    [285279] = true, -- Cracked Blacksmith Hammer
    [285280] = true, -- Mithril Blacksmith Hammer
    [285281] = true, -- Arcanite Blacksmith Hammer
    [6219] = true,   -- Arclight Spanner
    [10498] = true,  -- Gyromatic Micro-Adjustor
    [15846] = true,  -- Salt Shaker
    [9149] = true,   -- Philosopher's Stone
    [4471] = true,   -- Flint and Tinder
    [6218] = true,   -- Runed Copper Rod
    [6339] = true,   -- Runed Silver Rod
    [11130] = true,  -- Runed Golden Rod
    [11145] = true,  -- Runed Truesilver Rod
    [16207] = true,  -- Runed Arcanite Rod
}

local function IsTool(itemID)
    if (issecretvalue and issecretvalue(itemID)) or type(itemID) ~= "number" then return false end
    return toolIDs[itemID] or addon.Fishing.IsPole(itemID)
end

local function IsCarried(bagID)
    if (issecretvalue and issecretvalue(bagID)) or type(bagID) ~= "number" then return false end
    return bagID >= 0 and bagID <= (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS)
end

-- Baganator initializes every slot. Allocate artwork only for slots that show a tool.
local function CreateArtwork(marker)
    local logo = addon.UI.CreateFieldKitIcon(marker, markerSize, "OVERLAY")
    logo:SetPoint("CENTER")

    -- Leave the icon's lock, search and junk colors alone. Draw above its art
    -- and below the stack count, corner widgets and quality border.
    local button = marker.itemButton
    marker.shade = button:CreateTexture(nil, "ARTWORK", nil, 7)
    local icon = button.icon or button.IconTexture or button.Icon or button
    if button.Icon and button.IconSelectedHighlight then
        -- Auctionator draws quality borders below the artwork layer.
        marker.shade:SetPoint("TOPLEFT", icon, "TOPLEFT", 2, -2)
        marker.shade:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -2, 2)
    else
        marker.shade:SetAllPoints(icon)
    end
    marker.shade:SetColorTexture(0, 0, 0, 0.55)
end

local function UpdateShade(marker)
    marker.shade:SetShown((merchantOpen or auctionHouseOpen) and marker.carried)
end

local function ShowMarker(marker)
    if not marker.shade then CreateArtwork(marker) end
    visibleMarkers[marker] = true
    UpdateShade(marker)
end

local function HideMarker(marker)
    visibleMarkers[marker] = nil
    marker.shade:Hide()
end

local function CreateMarker(button)
    local marker = CreateFrame("Frame", nil, button)
    marker:Hide()
    marker:SetSize(markerSize, markerSize)
    marker:EnableMouse(false)
    marker.itemButton = button
    marker:SetScript("OnShow", ShowMarker)
    marker:SetScript("OnHide", HideMarker)
    return marker
end

local function UpdateBaganatorMarker(marker, details)
    if not IsTool(details.itemID) then return false end
    marker.carried = IsCarried(details.itemLocation and details.itemLocation.bagID)
    return true
end

local registered
local function RegisterBaganator()
    if registered or not (Baganator and Baganator.API and Baganator.API.RegisterCornerWidget) then return end
    Baganator.API.RegisterCornerWidget("ProfessionKit tools", "professionkit_tools", UpdateBaganatorMarker, CreateMarker,
        {corner = "top_right", priority = 1}, true)
    registered = true
end

local function UpdateSlot(button, itemID, carried)
    local marker = slotMarkers[button]
    if not IsTool(itemID) then
        if marker then marker:Hide() end
        return
    end
    if not marker then
        marker = CreateMarker(button)
        marker:SetPoint("TOPRIGHT", button, "TOPRIGHT", -2, -2)
        slotMarkers[button] = marker
    end
    marker.carried = carried
    marker:Show()
    if visibleMarkers[marker] then UpdateShade(marker) end
end

local function UpdateNativeButton(container, button)
    local bagID
    if button.GetBagID then
        bagID = button:GetBagID()
    elseif button.bagID ~= nil then
        bagID = button.bagID
    else
        bagID = container:GetID()
    end
    local slot = button:GetID()
    local itemID
    if button:IsShown() and IsCarried(bagID) and not (issecretvalue and issecretvalue(slot)) and slot and slot > 0 then
        itemID = C_Container.GetContainerItemID(bagID, slot)
    end
    UpdateSlot(button, itemID, true)
end

-- Only observe seller displays. Auctionator reuses the same buttons for new
-- items after filtering, choosing a favorite, or refreshing the bag cache.
local function UpdateSellingGrid(view)
    for _, group in ipairs(view.groups or {}) do
        for _, button in ipairs(group.buttons) do
            local info = button.itemInfo
            UpdateSlot(button, info and info.itemID, info and (not info.locations or #info.locations > 0))
        end
    end
end

local function UpdateSelectedItem(button)
    UpdateSlot(button, button.itemInfo and button.itemInfo.itemID, true)
end

local function UpdateNativeSale(frame)
    local location = frame:GetItem()
    local itemID = location and C_Item.DoesItemExist(location) and C_Item.GetItemID(location)
    UpdateSlot(frame.ItemDisplay.ItemButton, itemID, true)
end

local observed = {}
local function Observe(frame, method, refresh)
    if not frame or observed[frame] or type(frame[method]) ~= "function" then return end
    observed[frame] = true
    hooksecurefunc(frame, method, refresh)
    refresh(frame)
end

local function ObserveAuctionHouse()
    if not auctionHouseOpen then return end
    local selling = AuctionatorSellingFrame
    if selling then
        Observe(selling.BagListing and selling.BagListing.View, "UpdateFromExisting", UpdateSellingGrid)
        Observe(selling.SaleItemFrame and selling.SaleItemFrame.Icon, "SetItemInfo", UpdateSelectedItem)
    end
    if AuctionHouseFrame then
        for _, key in ipairs({"ItemSellFrame", "CommoditiesSellFrame"}) do
            local frame = AuctionHouseFrame[key]
            if frame and frame.ItemDisplay and frame.ItemDisplay.ItemButton and frame.GetItem then
                Observe(frame, "SetItem", UpdateNativeSale)
            end
        end
    end
end

local function UpdateContainer(container)
    if not container:IsShown() then return end
    if container.EnumerateValidItems then
        for _, button in container:EnumerateValidItems() do UpdateNativeButton(container, button) end
    elseif container.Items then
        for _, button in pairs(container.Items) do UpdateNativeButton(container, button) end
    else
        local prefix = container:GetName() .. "Item"
        for index = 1, container.size or 0 do
            local button = _G[prefix .. index]
            if button then UpdateNativeButton(container, button) end
        end
    end
end

local containers = {}
local function TrackContainer(container)
    if not container or containers[container] then return end
    containers[container] = true
    container:HookScript("OnShow", UpdateContainer)
    UpdateContainer(container)
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name == addonName or name == "Baganator" then RegisterBaganator() end
        if name == "Auctionator" and auctionHouseOpen then C_Timer.After(0, ObserveAuctionHouse) end
    elseif event == "PLAYER_LOGIN" then
        TrackContainer(ContainerFrameCombinedBags)
        for index = 1, NUM_CONTAINER_FRAMES or 13 do TrackContainer(_G["ContainerFrame" .. index]) end
    elseif event == "BAG_UPDATE_DELAYED" then
        for container in pairs(containers) do UpdateContainer(container) end
    else
        if event == "MERCHANT_SHOW" then merchantOpen = true
        elseif event == "MERCHANT_CLOSED" then merchantOpen = false
        elseif event == "AUCTION_HOUSE_SHOW" then
            auctionHouseOpen = true
            ObserveAuctionHouse()
            C_Timer.After(0, ObserveAuctionHouse)
        elseif event == "AUCTION_HOUSE_CLOSED" then auctionHouseOpen = false end
        for marker in pairs(visibleMarkers) do UpdateShade(marker) end
    end
end)
for _, event in ipairs({"ADDON_LOADED", "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "MERCHANT_SHOW", "MERCHANT_CLOSED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED"}) do
    events:RegisterEvent(event)
end
