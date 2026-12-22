local _, addon = ...
local AuctionPanel = {}
addon.AuctionPanel = AuctionPanel

function AuctionPanel.Recipes(visit, recipeFilter)
    for _, profession in ipairs(addon.Client.Professions()) do
        local recipes = recipeFilter and ProfessionKitRecipeBook[profession.id] or addon.Client.Browse(profession.id)
        for _, recipe in ipairs(addon.RecipeSources.WithCatalog(recipes, profession.id, profession.rank, recipeFilter)) do
            visit(recipe, profession)
        end
    end
end

local function RankedRecipes(auctionCutPercent)
    local results = {}
    AuctionPanel.Recipes(function(recipe, profession)
        local margin, purchases = addon.Model.CraftMargin(recipe, 1, auctionCutPercent)
        if margin and margin > 0 and #recipe.reagents > 0 then
            results[#results + 1] = {recipe = recipe, profession = profession, margin = margin, purchases = purchases}
        end
    end)
    table.sort(results, function(left, right)
        if left.margin ~= right.margin then return left.margin > right.margin end
        if left.recipe.name ~= right.recipe.name then return left.recipe.name < right.recipe.name end
        return left.recipe.id < right.recipe.id
    end)
    return results
end

local function FindReagents(recipe)
    local terms = {}
    for _, reagent in ipairs(recipe.reagents) do
        local name = reagent.name
        if not name or name == "Item " .. reagent.id then
            name = C_Item.GetItemInfo(reagent.id)
            if not name then
                addon.Client.RequestMissingItem(reagent.id)
                DEFAULT_CHAT_FRAME:AddMessage("ProfessionKit: Loading reagent names. Click Find reagents again in a moment.")
                return
            end
        end
        terms[#terms + 1] = {searchString = name, isExact = true}
    end
    Auctionator.API.v1.MultiSearchAdvanced("ProfessionKit", terms)
end

local function RenderPage(panel)
    local results = panel.results
    local pages = math.max(1, math.ceil(#results / #panel.rows))
    panel.page = math.min(panel.page or 1, pages)
    local offset = (panel.page - 1) * #panel.rows
    panel.previous:SetShown(pages > 1)
    panel.next:SetShown(pages > 1)
    panel.range:SetShown(pages > 1)
    panel.previous:SetEnabled(panel.page > 1)
    panel.next:SetEnabled(panel.page < pages)
    panel.range:SetText(("%d–%d of %d"):format(offset + 1, math.min(offset + #panel.rows, #results), #results))
    for index, row in ipairs(panel.rows) do
        local result = results[offset + index]
        row.result = result
        row:SetShown(result ~= nil)
        if result then
            local recipe = result.recipe
            addon.UI.SetTooltipLink(row, recipe.outputLink or (recipe.outputID and ("item:" .. recipe.outputID)))
            row.icon:SetTexture(recipe.icon or 134400)
            row.icon:SetDesaturated(not recipe.learned)
            row.name:SetText(recipe.name)
            row.profession:SetText(result.profession.name .. (recipe.learned and "" or " (Unlearned)"))
            row.purchases:SetText(addon.Model.Money(result.purchases))
            row.margin:SetText(addon.Model.Money(result.margin))
            row.search:SetEnabled(not panel.busy and Auctionator.API.v1.MultiSearchAdvanced ~= nil)
        end
    end
end

function AuctionPanel.RenderMargins(panel)
    local auctionCutPercent = addon.Client.AuctionCutPercent()
    panel.results = addon.Client.WithRefreshItems(RankedRecipes, auctionCutPercent)
    panel.status:SetText("Cash margins at your current skill")
    panel.marginDescription:SetText(("One craft after the %d%% AH cut and the cost of missing reagents."):format(auctionCutPercent))
    panel.empty:SetShown(#panel.results == 0)
    RenderPage(panel)
    panel.resultsFrame:Show()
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
    local resultsFrame = CreateFrame("Frame", nil, panel)
    resultsFrame:SetAllPoints(panel)
    panel.resultsFrame = resultsFrame
    panel.marginDescription = Label(resultsFrame, "GameFontHighlightSmall", "TOPLEFT", 18, -69)
    Label(resultsFrame, "GameFontNormal", "TOPLEFT", 18, -100):SetText("Recipe")
    Label(resultsFrame, "GameFontNormal", "TOPRIGHT", -287, -100):SetText("Reagent purchases")
    Label(resultsFrame, "GameFontNormal", "TOPRIGHT", -150, -100):SetText("Cash margin")
    panel.range = Label(resultsFrame, "GameFontHighlightSmall", "TOPRIGHT", -80, -21)
    local function PageButton(text, x, step)
        local button = CreateFrame("Button", nil, resultsFrame, "UIPanelButtonTemplate")
        button:SetSize(27, 22)
        button:SetPoint("TOPRIGHT", panel, "TOPRIGHT", x, -16)
        button:SetText(text)
        button:SetScript("OnClick", function()
            panel.page = panel.page + step
            RenderPage(panel)
        end)
        return button
    end
    panel.previous, panel.next = PageButton("<", -48, -1), PageButton(">", -18, 1)
    panel.empty = Label(resultsFrame, "GameFontHighlight", "TOPLEFT", 18, -136)
    panel.empty:SetText("No positive margins with known prices at your current skills.")
    panel.rows = {}
    for index = 1, 9 do
        local row = CreateFrame("Frame", nil, resultsFrame)
        local y = -120 - (index - 1) * 34
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y)
        row:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, y)
        row:SetHeight(32)
        if index % 2 == 1 then
            local stripe = row:CreateTexture(nil, "BACKGROUND")
            stripe:SetAllPoints(row)
            stripe:SetColorTexture(1, 1, 1, 0.045)
        end
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(24, 24)
        row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
        row:SetMouseMotionEnabled(true)
        row:SetMouseClickEnabled(false)
        row.name = Label(row, "GameFontHighlight", "TOPLEFT", 36, -2)
        row.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -420, -2)
        row.profession = Label(row, "GameFontHighlightSmall", "TOPLEFT", 36, -18, 280)
        row.purchases = Label(row, "GameFontHighlight", "TOPRIGHT", -273, -10, 140)
        row.margin = Label(row, "GameFontNormal", "TOPRIGHT", -136, -10, 130)
        row.search = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.search:SetSize(106, 24)
        row.search:SetPoint("RIGHT", row, "RIGHT", -2, 0)
        row.search:SetText("Find reagents")
        row.search:SetScript("OnClick", function()
            if not panel.busy and row.result then FindReagents(row.result.recipe) end
        end)
        row:Hide()
        panel.rows[index] = row
    end
    return panel
end
