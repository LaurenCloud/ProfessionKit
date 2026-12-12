local _, addon = ...
local AuctionPanel = {}
addon.AuctionPanel = AuctionPanel

local function RankedRecipes(market, auctionCutPercent, pendingNames)
    local results = {}
    addon.AuctionBatches.Recipes(function(recipe, profession)
        local result
        if market then
            result = addon.AuctionBatches.Plan(recipe, market, auctionCutPercent, pendingNames)
        else
            local _, purchases, margin, materialCost = addon.Model.CraftMargin(recipe, 1, auctionCutPercent)
            if margin and margin > 0 then result = {margin = margin, purchases = purchases, materialCost = materialCost} end
        end
        if result then
            result.recipe, result.profession = recipe, profession
            results[#results + 1] = result
        end
    end)
    table.sort(results, function(left, right)
        if market then
            local leftNeedsPurchases, rightNeedsPurchases = #left.terms > 0, #right.terms > 0
            if leftNeedsPurchases ~= rightNeedsPurchases then return leftNeedsPurchases end
        end
        if left.margin ~= right.margin then return left.margin > right.margin end
        if left.recipe.name ~= right.recipe.name then return left.recipe.name < right.recipe.name end
        return left.recipe.id < right.recipe.id
    end)
    return results
end

local function FindReagents(result)
    local terms = {}
    if result.terms and #result.terms > 0 then
        for _, term in ipairs(result.terms) do
            terms[#terms + 1] = {searchString = term.searchString, quantity = term.quantity, maxPrice = term.maxPrice, isExact = true}
        end
    else
        for _, reagent in ipairs(result.recipe.reagents) do
            terms[#terms + 1] = {searchString = reagent.name or ("Item " .. reagent.id), isExact = true}
        end
    end
    for _, term in ipairs(terms) do
        local itemID = tonumber(term.searchString:match("^Item (%d+)$"))
        if itemID then
            term.searchString = C_Item.GetItemInfo(itemID)
            if not term.searchString then
                addon.Client.RequestMissingItem(itemID)
                DEFAULT_CHAT_FRAME:AddMessage("ProfessionKit: Loading reagent names. Click Find reagents again in a moment.")
                return
            end
        end
    end
    if #terms == 0 then return end
    if result.crafts and result.crafts > 0 then
        addon.Diagnostics.Record("auction-shopping-plan", {recipeID = result.recipe.id, outputID = result.recipe.outputID,
            crafts = result.crafts, output = result.output, browsePrice = result.browsePrice,
            unitSalePrice = result.unitSalePrice, grossSale = result.sale, auctionCut = result.auctionCut,
            purchases = result.purchases, bagValue = result.bagValue, margin = result.margin, shortages = result.terms, demandState = result.demandState})
    end
    Auctionator.API.v1.MultiSearchAdvanced("ProfessionKit", terms)
end

local function AddDemandHistory(result)
    local estimate = result.demand
    local comparisons = estimate and estimate.comparisons or 0
    if comparisons > 0 then
        GameTooltip:AddLine(("Scans suggest %d units moved across all prices in %d %s."):format(estimate.units, comparisons, comparisons == 1 and "comparison" or "comparisons"), 1, 1, 1, true)
        if estimate.partialFills > 0 then
            GameTooltip:AddLine(("%d units came from partial fills on the same auctions."):format(estimate.partialFills), 0.85, 0.85, 0.85, true)
        end
        if estimate.disappeared > 0 then
            GameTooltip:AddLine(("%d units disappeared before expiry. Some may have been canceled."):format(estimate.disappeared), 0.85, 0.85, 0.85, true)
        end
        local earlierUnits = estimate.units - estimate.partialFills - estimate.disappeared
        if earlierUnits > 0 then
            GameTooltip:AddLine(("Older scans grouped %d units together without distinguishing partial fills from missing listings."):format(earlierUnits), 0.85, 0.85, 0.85, true)
        end
        GameTooltip:AddLine(("This batch adds %d units to %d already competing for buyers."):format(result.output, estimate.competition), 1, 1, 1, true)
    end
    if result.demandState == "unknown" then
        GameTooltip:AddLine(("%d of 2 comparisons. Use Refresh analysis at this auction house. Space scans 15 minutes to 2 hours apart."):format(comparisons), 0.85, 0.85, 0.85, true)
    elseif result.demandState == "lowMovement" then
        GameTooltip:AddLine("The full batch may be slow to sell.", 1, 0.82, 0.35, true)
    end
    if estimate and estimate.lastDate then
        GameTooltip:AddLine("Last comparison on " .. date("!%b %d, %Y", estimate.lastDate) .. " UTC.", 0.8, 0.8, 0.8, true)
    end
end

local function ShowDemandTooltip(indicator)
    local result = indicator:GetParent().result
    if not result then return end
    GameTooltip:SetOwner(indicator, "ANCHOR_TOP")
    if result.demandState == "unknown" then
        GameTooltip:SetText("Demand unknown")
    else
        GameTooltip:SetText("Low movement")
    end
    AddDemandHistory(result)
    GameTooltip:AddLine(("The profit shown assumes all %d units sell at %s each."):format(result.output, addon.Model.Money(result.unitSalePrice)), 1, 1, 1, true)
    GameTooltip:Show()
end

local function HideDemandTooltip(indicator)
    if GameTooltip:IsOwned(indicator) then GameTooltip:Hide() end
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
            row.icon:SetTexture(recipe.icon or 134400)
            row.icon:SetDesaturated(not recipe.learned)
            row.name:SetText(recipe.name)
            row.profession:SetText(result.profession.name .. (recipe.learned and "" or " (Unlearned)"))
            local unknown = result.demandState == "unknown"
            local indicator = row.demandIndicator
            indicator:SetShown(unknown or result.demandState == "lowMovement")
            if indicator:IsShown() then
                indicator.mark:SetText(unknown and "?" or "!")
                if unknown then indicator.mark:SetTextColor(0.72, 0.76, 0.80) else indicator.mark:SetTextColor(1, 0.72, 0.15) end
                if GameTooltip:IsOwned(indicator) then ShowDemandTooltip(indicator) end
            end
            row.crafts:SetShown(result.crafts ~= nil)
            if result.crafts then row.crafts:SetText(tostring(result.crafts)) end
            row.materialCost:SetText(addon.Model.Money(result.materialCost))
            row.margin:SetText(addon.Model.Money(result.margin))
            row.search:SetEnabled(Auctionator.API.v1.MultiSearchAdvanced ~= nil and #recipe.reagents > 0)
        end
    end
end

function AuctionPanel.RenderMargins(panel)
    local auctionCutPercent = addon.Client.AuctionCutPercent()
    local batchView = ProfessionKitDB.auctionViewMode == "batch"
    local market = batchView and panel.market or nil
    panel.perCraftButton:SetChecked(not batchView)
    panel.batchButton:SetChecked(batchView)
    panel.analysisTime:SetText(panel.market and ("Last analysis: " .. date("%b %d, %Y %H:%M", panel.market.completedAt)) or "")
    panel.craftsHeader:SetShown(batchView)
    panel.profitHeader:SetText(batchView and "Est. batch profit" or "Margin per craft")
    if batchView then
        panel.marginDescription:SetText(("Profit if the full batch sells at the scanned price, after all reagent costs and the %d%% AH cut."):format(auctionCutPercent))
    else
        panel.marginDescription:SetText(("One craft at recorded auction prices, after all reagent costs and the %d%% AH cut."):format(auctionCutPercent))
    end
    local needsRefresh = batchView and not market
    if needsRefresh then
        panel.results = {}
    else
        panel.results = addon.Client.WithRefreshItems(RankedRecipes, market, auctionCutPercent, panel.pendingNames)
    end
    panel.tableFrame:SetShown(not needsRefresh)
    panel.marginDescription:SetShown(not needsRefresh)
    if market then
        local buying = 0
        for _, result in ipairs(panel.results) do
            if #result.terms > 0 then buying = buying + 1 end
        end
        local batches = #panel.results
        if buying > 0 then
            panel.status:SetText(("%d profitable %s with reagents to buy"):format(buying, buying == 1 and "recipe" or "recipes"))
        elseif batches > 0 then
            panel.status:SetText(("%d profitable %s, no purchases needed"):format(batches, batches == 1 and "recipe" or "recipes"))
        else
            panel.status:SetText("No profitable batches found")
        end
    elseif batchView then
        panel.status:SetText("Batch pricer")
    else
        local count = #panel.results
        panel.status:SetText(("%d %s with a positive margin per craft"):format(count, count == 1 and "recipe" or "recipes"))
    end
    panel.empty:SetShown(#panel.results == 0)
    if needsRefresh then
        panel.empty:SetText("No saved analysis for this auction house.")
    elseif batchView then
        panel.empty:SetText("No profitable batches found at the scanned prices.")
    else
        panel.empty:SetText("No positive margins with known prices at your current skills.")
    end
    RenderPage(panel)
    panel.resultsFrame:Show()
end

local function ShowPlan(row)
    local result = row.result
    if not result or not result.unitSalePrice then return end
    GameTooltip:SetOwner(row, "ANCHOR_TOP")
    GameTooltip:SetText(result.recipe.name)
    if result.demandState == "unknown" then
        GameTooltip:AddLine("Demand unknown", 0.8, 0.8, 0.8, true)
    end
    AddDemandHistory(result)
    GameTooltip:AddLine(("%d crafts produce %d × %s"):format(result.crafts, result.output, result.recipe.outputName or result.recipe.name), 1, 1, 1)
    local money = addon.Model.Money
    GameTooltip:AddLine(("Sale estimate each: %s"):format(money(result.unitSalePrice)), 1, 1, 1)
    GameTooltip:AddLine(("Total sale: %s   AH cut: %s"):format(money(result.sale), money(result.auctionCut)), 1, 1, 1)
    GameTooltip:AddLine(("Bag materials: %s   To buy: %s"):format(money(result.bagValue), money(result.purchases)), 1, 1, 1)
    GameTooltip:AddLine(("Estimated batch profit: %s"):format(money(result.margin)), 1, 1, 1)
    if #result.terms == 0 then GameTooltip:AddLine("Find reagents searches for every ingredient.", 1, 1, 1) end
    for _, term in ipairs(result.terms) do
        GameTooltip:AddLine(("%d × %s, up to %s each"):format(term.quantity, term.searchString, addon.Model.Money(term.maxPrice)), 1, 1, 1)
    end
    GameTooltip:Show()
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
    local function ModeButton(mode, title, x)
        local button = CreateFrame("CheckButton", nil, resultsFrame, "UIRadioButtonTemplate")
        button:SetSize(18, 18)
        button:SetPoint("TOPLEFT", resultsFrame, "TOPLEFT", x, -79)
        local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("LEFT", button, "RIGHT", 4, 0)
        label:SetText(title)
        button:SetHitRectInsets(0, -math.ceil(label:GetUnboundedStringWidth()) - 4, -3, -3)
        button:SetScript("OnClick", function()
            button:SetChecked(true)
            if ProfessionKitDB.auctionViewMode == mode then return end
            ProfessionKitDB.auctionViewMode = mode
            panel.page = 1
            AuctionPanel.RenderMargins(panel)
        end)
        return button
    end
    panel.perCraftButton = ModeButton("perCraft", "Per craft", 18)
    panel.batchButton = ModeButton("batch", "Batch pricer", 123)
    panel.analysisTime = Label(resultsFrame, "GameFontDisableSmall", "TOPLEFT", 243, -81)
    panel.marginDescription = Label(resultsFrame, "GameFontHighlightSmall", "TOPLEFT", 18, -106)
    local tableFrame = CreateFrame("Frame", nil, resultsFrame)
    tableFrame:SetAllPoints(resultsFrame)
    panel.tableFrame = tableFrame
    Label(tableFrame, "GameFontNormal", "TOPLEFT", 18, -136):SetText("Recipe")
    panel.craftsHeader = Label(tableFrame, "GameFontNormal", "TOPRIGHT", -420, -136)
    panel.craftsHeader:SetText("Crafts")
    Label(tableFrame, "GameFontNormal", "TOPRIGHT", -287, -136):SetText("Reagent cost")
    panel.profitHeader = Label(tableFrame, "GameFontNormal", "TOPRIGHT", -150, -136)
    panel.range = Label(resultsFrame, "GameFontHighlightSmall", "TOPRIGHT", -80, -81)
    local function PageButton(text, x, step)
        local button = CreateFrame("Button", nil, resultsFrame, "UIPanelButtonTemplate")
        button:SetSize(27, 22)
        button:SetPoint("TOPRIGHT", panel, "TOPRIGHT", x, -76)
        button:SetText(text)
        button:SetScript("OnClick", function()
            panel.page = panel.page + step
            RenderPage(panel)
        end)
        return button
    end
    panel.previous, panel.next = PageButton("<", -48, -1), PageButton(">", -18, 1)
    panel.empty = Label(resultsFrame, "GameFontHighlight", "TOPLEFT", 18, -170)
    panel.pendingNames = {}
    panel.rows = {}
    for index = 1, 8 do
        local row = CreateFrame("Frame", nil, tableFrame)
        local y = -155 - (index - 1) * 33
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
        row.name = Label(row, "GameFontHighlight", "TOPLEFT", 36, -2)
        row.name:SetPoint("TOPRIGHT", row, "TOPRIGHT", -470, -2)
        row.profession = Label(row, "GameFontHighlightSmall", "TOPLEFT", 36, -18)
        row.crafts = Label(row, "GameFontHighlight", "TOPRIGHT", -406, -10, 60)
        row.materialCost = Label(row, "GameFontHighlight", "TOPRIGHT", -273, -10, 130)
        row.margin = Label(row, "GameFontNormal", "TOPRIGHT", -136, -10, 134)
        local indicator = CreateFrame("Frame", nil, row)
        row.demandIndicator = indicator
        indicator:SetSize(22, 30)
        indicator:SetPoint("LEFT", row.margin, "RIGHT", 0, 0)
        indicator:EnableMouse(true)
        indicator.mark = indicator:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        indicator.mark:SetPoint("CENTER")
        indicator.mark:SetFont(STANDARD_TEXT_FONT, 22, "OUTLINE")
        indicator:SetScript("OnEnter", ShowDemandTooltip)
        indicator:SetScript("OnLeave", HideDemandTooltip)
        indicator:SetScript("OnHide", HideDemandTooltip)
        row.search = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.search:SetSize(106, 24)
        row.search:SetPoint("RIGHT", row, "RIGHT", -2, 0)
        row.search:SetText("Find reagents")
        row.search:SetScript("OnClick", function()
            if row.result then FindReagents(row.result) end
        end)
        row:EnableMouse(true)
        row:SetScript("OnEnter", ShowPlan)
        row.search:SetScript("OnEnter", function() ShowPlan(row) end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.search:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:Hide()
        panel.rows[index] = row
    end
    return panel
end
