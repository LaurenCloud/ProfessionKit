local _, addon = ...
local AuctionPanel = {}
addon.AuctionPanel = AuctionPanel

local function RankedRecipes(auctionCutPercent)
    local results = {}
    for _, profession in ipairs(addon.Client.Professions()) do
        local recipes = addon.Client.Browse(profession.id)
        for _, recipe in ipairs(addon.RecipeSources.WithCatalog(recipes, profession.id, profession.rank)) do
            local margin, purchases = addon.Model.CraftMargin(recipe, 1, auctionCutPercent)
            if margin and margin > 0 then
                results[#results + 1] = {recipe = recipe, profession = profession, margin = margin, purchases = purchases}
            end
        end
    end
    table.sort(results, function(left, right)
        if left.margin ~= right.margin then return left.margin > right.margin end
        if left.recipe.name ~= right.recipe.name then return left.recipe.name < right.recipe.name end
        return left.recipe.id < right.recipe.id
    end)
    return results
end

function AuctionPanel.RenderMargins(panel)
    local auctionCutPercent = addon.Client.AuctionCutPercent()
    panel.marginDescription:SetText(("One craft after the %d%% AH cut and the cost of missing reagents."):format(auctionCutPercent))
    local results = addon.Client.WithRefreshItems(RankedRecipes, auctionCutPercent)
    panel.empty:SetShown(#results == 0)
    for index, row in ipairs(panel.rows) do
        local result = results[index]
        row:SetShown(result ~= nil)
        if result then
            local recipe = result.recipe
            row.icon:SetTexture(recipe.icon or 134400)
            row.icon:SetDesaturated(not recipe.learned)
            row.name:SetText(recipe.name)
            row.profession:SetText(result.profession.name .. (recipe.learned and "" or " (Unlearned)"))
            row.purchases:SetText(addon.Model.Money(result.purchases))
            row.margin:SetText(addon.Model.Money(result.margin))
        end
    end
end

local function Label(parent, font, point, x, y, width)
    local label = parent:CreateFontString(nil, "OVERLAY", font)
    label:SetPoint(point, parent, point, x, y)
    label:SetJustifyH(point == "TOPRIGHT" and "RIGHT" or "LEFT")
    label:SetWordWrap(false)
    if width then label:SetWidth(width) end
    return label
end

function AuctionPanel.Create()
    local panel = CreateFrame("Frame", "ProfessionKitAuctionPanel", AuctionHouseFrame, "BackdropTemplate")
    panel:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPLEFT", 10, -42)
    panel:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "BOTTOMRIGHT", -10, 12)
    panel:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12})
    panel:SetBackdropColor(0.055, 0.055, 0.055, 1)
    panel:SetBackdropBorderColor(0.56, 0.51, 0.40, 1)
    panel.status = Label(panel, "GameFontNormalLarge", "TOPLEFT", 18, -18)
    panel.summary = Label(panel, "GameFontHighlight", "TOPLEFT", 18, -45)
    Label(panel, "GameFontNormalLarge", "TOPLEFT", 18, -92):SetText("Top cash margins at your current skill")
    panel.marginDescription = Label(panel, "GameFontHighlightSmall", "TOPLEFT", 18, -117)
    Label(panel, "GameFontNormal", "TOPLEFT", 18, -150):SetText("Recipe")
    Label(panel, "GameFontNormal", "TOPRIGHT", -333, -150):SetText("Profession")
    Label(panel, "GameFontNormal", "TOPRIGHT", -159, -150):SetText("Reagent purchases")
    Label(panel, "GameFontNormal", "TOPRIGHT", -22, -150):SetText("Cash margin")
    panel.empty = Label(panel, "GameFontHighlight", "TOPLEFT", 18, -182)
    panel.empty:SetText("No positive margins with known prices at your current skills.")
    panel.rows = {}
    for index = 1, 8 do
        local row = CreateFrame("Frame", nil, panel)
        local y = -172 - (index - 1) * 32
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y)
        row:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, y)
        row:SetHeight(30)
        if index % 2 == 1 then
            local stripe = row:CreateTexture(nil, "BACKGROUND")
            stripe:SetAllPoints(row)
            stripe:SetColorTexture(1, 1, 1, 0.045)
        end
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(22, 22)
        row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
        row.name = Label(row, "GameFontHighlight", "TOPLEFT", 34, -8)
        row.name:SetPoint("RIGHT", row, "RIGHT", -490, 0)
        row.profession = Label(row, "GameFontHighlightSmall", "TOPRIGHT", -319, -9, 164)
        row.purchases = Label(row, "GameFontHighlight", "TOPRIGHT", -145, -8, 148)
        row.margin = Label(row, "GameFontNormal", "TOPRIGHT", -8, -8, 130)
        row:Hide()
        panel.rows[index] = row
    end
    return panel
end
