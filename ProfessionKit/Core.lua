local addonName, addon = ...
local Client, UI, Model = addon.Client, addon.UI, addon.Model
addon.version = "0.9.0"
addon.state = { recipes = {}, query = "", sort = "skill", showUnlearned = false, loading = false, crafting = false }
local state = addon.state
local events = CreateFrame("Frame")
local initialized, refreshPending, openGeneration = false, false, 0

local function Message(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff6bcbbaProfessionKit:|r " .. text)
end

local function Visible()
    return UI.frame and UI.frame:IsShown()
end

local function ShouldReplaceNative()
    return not addon.nativeMode and (ProfessionKitDB.replaceNative or Visible() or state.requestedID or addon.adoptingNative or addon.cancelledPendingOpen)
end

local function RestoreNativeOpacity()
    if ProfessionsFrame and addon.nativeAlpha ~= nil then
        ProfessionsFrame:SetAlpha(addon.nativeAlpha)
        addon.nativeAlpha = nil
    end
end

-- Hiding Blizzard's visual frame normally also closes its trade-skill data source.
-- Suppress only that hide callback, briefly, and restore it immediately afterward.
function addon.HideNative()
    local frame = ProfessionsFrame
    if addon.nativeMode or InCombatLockdown() or not frame then return end
    if not frame:IsShown() then RestoreNativeOpacity(); return end
    local onHide = frame:GetScript("OnHide")
    frame:SetScript("OnHide", nil)
    local success, reason = pcall(function()
        HideUIPanel(frame)
        if frame:IsShown() then frame:Hide() end
    end)
    frame:SetScript("OnHide", onHide)
    RestoreNativeOpacity()
    if not success then Message("Could not hide the original window: " .. tostring(reason)) end
end

local lastPopulatedRows, pendingEmptyRows
local function RefreshRecipes(reasons)
    if not Visible() then return end
    local current = state.browsingProfession and Client.OpenInfo()
    if (state.craftRequest and state.professionID and state.professionID ~= state.craftRequest.professionID)
        or (state.browsingProfession and (not current or current.professionID ~= state.professionID)) then
        state.recipes = Client.Browse(state.professionID)
        state.browsingProfession = true
        state.loading = false
        UI.Refresh()
        return
    end
    state.browsingProfession = nil
    -- Bag changes affect quantities and cash margins. Other events can change the
    -- recipe definitions themselves, including an item or schematic finishing loading.
    local previousRows
    if reasons and reasons.BAG_UPDATE_DELAYED and not state.loading and not state.requestedID and not state.browsingProfession then
        previousRows = state.recipes
        for reason in pairs(reasons) do
            if reason ~= "BAG_UPDATE_DELAYED" then previousRows = nil; break end
        end
    end
    local recipes = Client.Read(state.professionID, previousRows)
    if recipes then
        -- A list update can report zero recipes for one frame while the source is still open.
        -- Confirm it before discarding the selection and shrinking the entire window.
        if #recipes == 0 and state.recipes == lastPopulatedRows and not (reasons and reasons.confirmEmpty) then
            if not pendingEmptyRows then
                local rows, generation = state.recipes, openGeneration
                pendingEmptyRows = rows
                C_Timer.After(0.25, function()
                    if pendingEmptyRows ~= rows then return end
                    pendingEmptyRows = nil
                    if state.recipes == rows and generation == openGeneration and Visible() then addon.Refresh({confirmEmpty = true}) end
                end)
            end
            return 0
        end
        pendingEmptyRows = nil
        addon.Stations.Observe(state.professionID, recipes)
        state.openFailure = nil
        state.recipes = recipes
        lastPopulatedRows = #recipes > 0 and state.recipes or nil
        state.loading = false
    elseif state.openFailure then
        state.loading = false
    else
        state.loading = true
    end
    UI.Refresh()
    return recipes and #recipes or 0
end

local refreshStats = {scans = 0, events = {}, orderChanges = {}}

local function RankingInputs(recipe)
    if not recipe then return end
    return {id = recipe.id, name = recipe.name, section = recipe.section, available = recipe.available,
        skillPerCraft = recipe.skillPerCraft, skillEstimate = recipe.skillEstimate, marginPerCraft = recipe.marginPerCraft,
        auctionTotal = recipe.auctionTotal, batchPrice = recipe.batchPrice, knownReagents = recipe.knownReagents}
end

function addon.Refresh(reasons)
    if not Visible() then return end
    local previousRows = UI.rows
    -- Bag-only refreshes can update the same recipe objects in place.
    local previousInputs = {}
    for _, recipe in ipairs(previousRows or {}) do previousInputs[recipe.id] = RankingInputs(recipe) end
    local started = debugprofilestop and debugprofilestop()
    local count = Client.WithRefreshItems(RefreshRecipes, reasons)
    refreshStats.scans = refreshStats.scans + 1
    if started then
        refreshStats.lastScanMilliseconds = debugprofilestop() - started
        refreshStats.maximumScanMilliseconds = math.max(refreshStats.maximumScanMilliseconds or 0, refreshStats.lastScanMilliseconds)
    end
    if previousRows and UI.rows and #previousRows > 0 and #UI.rows > 0 then
        for index = 1, math.max(#previousRows, #UI.rows) do
            local previous, current = previousRows[index], UI.rows[index]
            if not previous or not current or previous.id ~= current.id then
                local changes = refreshStats.orderChanges
                local displacedAfter
                for _, recipe in ipairs(UI.rows) do
                    if previous and recipe.id == previous.id then displacedAfter = RankingInputs(recipe); break end
                end
                changes[#changes + 1] = {timestamp = time(), professionID = state.professionID, sort = UI.activeSort,
                    reasons = reasons or {direct = true}, row = index, previous = previous and previous.name, current = current and current.name,
                    displacedBefore = previous and previousInputs[previous.id], displacedAfter = displacedAfter,
                    incomingBefore = current and previousInputs[current.id], incomingAfter = RankingInputs(current)}
                if #changes > 12 then table.remove(changes, 1) end
                break
            end
        end
    end
    return count
end

local function QueueRefresh(reason)
    if not Visible() then return end
    reason = reason or "craft"
    refreshStats.events[reason] = (refreshStats.events[reason] or 0) + 1
    if refreshPending then refreshPending[reason] = true; return end
    refreshPending = {[reason] = true}
    C_Timer.After(0.15, function()
        local reasons = refreshPending
        refreshPending = false
        addon.Refresh(reasons)
    end)
end

-- Keep recent retired IDs across requests so even a delayed START or a rejection
-- from the previous batch cannot attach itself to a new request for the same recipe.
local retiredCasts, recentCastIDs, nextCastSlot = {}, {}, 1
local function RetireCast(castGUID)
    if not castGUID or retiredCasts[castGUID] then return end
    local oldest = recentCastIDs[nextCastSlot]
    if oldest then retiredCasts[oldest] = nil end
    recentCastIDs[nextCastSlot], retiredCasts[castGUID] = castGUID, true
    nextCastSlot = nextCastSlot % 64 + 1
end

local function FinishCraft(message, acceptUIErrorUntil)
    local request = state.craftRequest
    if request then RetireCast(request.activeCastGUID); RetireCast(request.sentCastGUID) end
    state.crafting, state.craftRequest = false, nil
    if request and request.started and request.remaining > 0 and request.canCreateMultiple then
        -- Set the quantity before the stop message because editing it clears the previous failure.
        if Visible() and state.professionID == request.professionID and state.selected == request.recipeID then
            UI.SetQuantity(request.remaining)
        else
            state.stoppedBatch = {professionID = request.professionID, recipeID = request.recipeID, remaining = request.remaining}
        end
    end
    state.craftFailure = message and {recipeID = request and request.recipeID or state.selected, message = message, acceptUIErrorUntil = acceptUIErrorUntil} or nil
    UI.RefreshCraftButtons()
    if addon.closeAfterCraft then
        C_Timer.After(0, function() addon.CloseFinishedCraftSource() end)
    end
    QueueRefresh()
end

local function ReadCraftTiming(request)
    local _, _, _, startMilliseconds, endMilliseconds, _, _, _, spellID = UnitCastingInfo("player")
    if spellID == request.recipeID and type(startMilliseconds) == "number" and type(endMilliseconds) == "number" and endMilliseconds > startMilliseconds then
        request.castSeconds = (endMilliseconds - startMilliseconds) / 1000
        request.castEndTime = endMilliseconds / 1000
        request.startedAt = request.startedAt or startMilliseconds / 1000
    end
end

local function QueuedCrafts()
    local readRemaining = C_TradeSkillUI.GetRemainingRecasts
    if type(readRemaining) ~= "function" then return nil end
    local success, remaining = pcall(readRemaining)
    if not success or type(remaining) ~= "number" or (issecretvalue and issecretvalue(remaining)) then return nil end
    if remaining < 0 or remaining == math.huge or remaining ~= math.floor(remaining) then return nil end
    return remaining
end

local craftWatchInterval = 3
local function WatchCraft(request)
    local expectedAt = GetTime() + craftWatchInterval
    C_Timer.After(craftWatchInterval, function()
        -- An older request's timer must never stop a newer batch.
        if state.craftRequest ~= request then return end
        local now = GetTime()
        if request.isEnchant and not request.started and addon.Targets.ConfirmationVisible() then
            request.waitingForConfirmation = true
            request.lastActivity = now
            UI.RefreshCraftButtons()
            WatchCraft(request)
            return
        end
        local queuedCrafts = QueuedCrafts()
        -- A backgrounded client can run an overdue timer before queued cast
        -- events. Start a fresh observation window instead of declaring failure.
        if now - expectedAt > 1 then
            request.idleSince = nil
            addon.Diagnostics.Record("craft-watch-resumed", {timerDelay = now - expectedAt, queuedCrafts = queuedCrafts}, request.recipeID)
            WatchCraft(request)
            return
        end
        -- A batch remains active between individual casts. The native queue is
        -- evidence of that activity even while UnitCastingInfo returns nothing.
        if UnitCastingInfo("player") or UnitChannelInfo("player") or (queuedCrafts and queuedCrafts > 0)
            or now < request.lastActivity + craftWatchInterval then
            request.idleSince = nil
            WatchCraft(request)
            return
        end
        if request.started then
            request.idleSince = request.idleSince or now
            if now < request.idleSince + craftWatchInterval then
                WatchCraft(request)
                return
            end
        end
        addon.Diagnostics.Record("craft-idle-timeout", {recipeID = request.recipeID, count = request.count, started = request.started,
            queuedCrafts = queuedCrafts, idleSeconds = request.idleSince and now - request.idleSince}, request.recipeID)
        if request.started then
            FinishCraft("Crafting stopped.")
        elseif request.waitingForConfirmation then
            FinishCraft("Enchant canceled.")
        elseif request.lastUIError then
            FinishCraft(request.lastUIError)
        else
            FinishCraft("Craft did not start. Try Vanilla professions.")
        end
    end)
end

local function AdoptOpenProfession(generation, attempt)
    if generation ~= openGeneration or addon.nativeMode or state.craftRequest then return end
    local current = Client.OpenInfo()
    if current and (not state.requestedID or current.professionID == state.requestedID) then
        if state.professionID ~= current.professionID then
            state.query, state.selected = "", nil
            if UI.search then UI.search:SetText("") end
        end
        state.professionID = current.professionID
        state.requestedID = nil
        addon.adoptingNative = false
        ProfessionKitDB.lastProfessionID = state.professionID
        UI.Build()
        UI.frame:Show()
        addon.HideNative()
        local liveRecipeCount = addon.Refresh()
        -- Some clients announce readiness before populating their recipe list.
        if liveRecipeCount == 0 and attempt < 8 then
            C_Timer.After(0.25, function() AdoptOpenProfession(generation, attempt + 1) end)
        end
    elseif attempt < 12 then
        C_Timer.After(0.25, function() AdoptOpenProfession(generation, attempt + 1) end)
    else
        state.requestedID = nil
        addon.adoptingNative = false
        state.loading = false
        state.openFailure = "This profession did not finish loading. Select it again or use Vanilla professions."
        if Visible() then UI.Refresh() end
    end
end

local function ScheduleAdoption()
    if state.craftRequest or (Visible() and state.browsingProfession) then return end
    addon.adoptingNative = true
    openGeneration = openGeneration + 1
    local generation = openGeneration
    C_Timer.After(0, function() AdoptOpenProfession(generation, 0) end)
end

local function OpenLiveProfession(professionID)
    state.browsingProfession, state.openFailure = nil, nil
    state.loading, state.requestedID = true, professionID
    UI.RefreshCraftButtons()
    local success, opened = pcall(C_TradeSkillUI.OpenTradeSkill, professionID)
    if not success or opened == false then
        state.loading, state.requestedID = false, nil
        state.openFailure = "Select this profession again to load its live recipes."
        UI.Refresh()
        return
    end
    ScheduleAdoption()
end

function addon.CloseFinishedCraftSource()
    if state.craftRequest or addon.nativeMode or InCombatLockdown() then return end
    if addon.closeAfterCraft then
        local current = Client.OpenInfo()
        local shouldClose = not Visible() and current and current.professionID == addon.closeAfterCraft
        addon.closeAfterCraft = nil
        if shouldClose then C_TradeSkillUI.CloseTradeSkill() end
    end
end

function addon.Open(professionID)
    local inCombat = InCombatLockdown()
    Client.RetryMissingItems()
    local professions = Client.Professions()
    local selected
    for _, profession in ipairs(professions) do if profession.id == professionID then selected = profession end end
    if not selected then selected = professions[1] end
    addon.nativeMode = false
    addon.closeAfterCraft = nil
    addon.cancelledPendingOpen = false
    local current = Client.OpenInfo()
    if Visible() and selected and state.professionID == selected.id and state.requestedID == selected.id then return end
    if Visible() and selected and state.professionID == selected.id and (state.openFailure or state.browsingProfession) and not state.craftRequest then
        if inCombat then return end
        OpenLiveProfession(selected.id)
        return
    end
    if selected and state.professionID == selected.id and (state.craftRequest or (current and current.professionID == selected.id)) then
        UI.Build()
        UI.frame:Show()
        addon.HideNative()
        addon.Refresh()
        return
    end
    if state.craftRequest then
        addon.Diagnostics.Record("browse-profession-during-craft", {fromProfessionID = state.professionID,
            toProfessionID = selected and selected.id, craftingProfessionID = state.craftRequest.professionID}, state.craftRequest.recipeID)
    end
    -- A late callback from a pre-combat open must not replace the tab being browsed.
    if inCombat then
        openGeneration = openGeneration + 1
        addon.adoptingNative = false
    end
    state.query, state.selected, state.recipes = "", nil, {}
    state.craftFailure = nil
    state.professionID = selected and selected.id or nil
    state.requestedID, state.openFailure = nil, nil
    state.browsingProfession = selected ~= nil and (inCombat or state.craftRequest ~= nil)
    state.loading = selected ~= nil and not state.browsingProfession
    UI.Build()
    UI.search:SetText("")
    UI.recipeScrollOffset = 0
    UI.Refresh()
    UI.frame:Show()
    if not selected then UI.listEmpty:SetText("Learn a profession from a trainer first."); return end
    ProfessionKitDB.lastProfessionID = selected.id
    if state.browsingProfession then
        addon.Refresh()
    else
        OpenLiveProfession(selected.id)
    end
end

function addon.Native()
    if InCombatLockdown() then Message("Switch windows after combat."); return end
    addon.nativeMode = true
    addon.closeAfterCraft, state.browsingProfession = nil, nil
    addon.adoptingNative = false
    RestoreNativeOpacity()
    openGeneration = openGeneration + 1
    if Visible() then UI.frame:Hide() end
    if C_AddOns and C_AddOns.LoadAddOn then C_AddOns.LoadAddOn("Blizzard_Professions") end
    if ProfessionsFrame then
        ShowUIPanel(ProfessionsFrame)
    else
        Message("Open your profession from the spellbook to show its original window.")
    end
end

function addon.Closed()
    addon.Fishing.HideActions()
    state.showUnlearned = false
    state.gatheringRecipes = nil
    if not initialized then return end
    if addon.nativeMode or addon.closingFromEvent then return end
    openGeneration = openGeneration + 1
    addon.cancelledPendingOpen = state.requestedID ~= nil or addon.adoptingNative
    addon.adoptingNative = false
    state.requestedID = nil
    if state.craftRequest then
        addon.closeAfterCraft = state.craftRequest.professionID
        addon.cancelledPendingOpen = false
        return
    end
    if not InCombatLockdown() then C_TradeSkillUI.CloseTradeSkill() end
end

function addon.PrepareSelectedProfession()
    if (state.browsingProfession or state.openFailure) and not state.requestedID and not state.craftRequest and not InCombatLockdown() then
        OpenLiveProfession(state.professionID)
    end
end

function addon.Craft(all)
    if state.crafting then return end
    local selected = state.selected
    addon.PrepareSelectedProfession()
    local current = Client.OpenInfo()
    if state.requestedID then
        -- A quick release can precede the live data. Only a hardware click may start the craft.
        if not current or current.professionID ~= state.requestedID then return end
        AdoptOpenProfession(openGeneration, 0)
    end
    if state.selected ~= selected or state.openFailure then return end
    -- Read fresh data on the hardware click; the displayed row may be stale.
    local recipe = current and current.professionID == state.professionID and state.selected and Client.Recipe(state.selected) or nil
    local count = all and Model.MaximumCraftCount(recipe) or recipe and not recipe.canCreateMultiple and 1 or tonumber(UI.quantity:GetText()) or 0
    local valid, reason = Model.CraftAllowed(recipe, count, current and current.professionID, state.professionID, InCombatLockdown())
    if all and recipe and not recipe.canCreateMultiple then valid, reason = false, "This recipe can only be crafted one at a time." end
    local target
    if valid then valid, reason, target = addon.Targets.Validate(recipe) end
    addon.Diagnostics.Request(recipe, count, all, valid, reason)
    if not valid then
        state.craftFailure = {recipeID = state.selected, message = reason}
        addon.Refresh()
        return
    end
    state.craftFailure = nil
    local request = {recipeID = recipe.id, recipeName = recipe.name, professionID = state.professionID, icon = recipe.icon, count = count, remaining = count,
        outputBatchTotals = Model.OutputBatchTotals(recipe), started = false, lastActivity = GetTime(), castSeconds = recipe.castSeconds,
        canCreateMultiple = recipe.canCreateMultiple, isEnchant = recipe.isEnchant, targetGUID = target and target.guid}
    state.craftRequest = request
    state.crafting = true
    WatchCraft(request)
    UI.quantity:ClearFocus()
    -- Match ProfessionBuddy's Forever Source:Craft path: one direct call from the
    -- hardware click. Keep this action outside pcall/xpcall and timer callbacks.
    -- Client rejection is reported through events, not a Lua return value.
    if recipe.isEnchant then
        request.checkEnchantReplacement = not addon.Targets.ConfirmationVisible()
        C_TradeSkillUI.CraftEnchant(recipe.id, 1, nil, target.location)
        request.checkEnchantReplacement = false
        if state.craftRequest == request and not request.started then
            addon.Targets.ConfirmIdenticalEnchant(request)
        end
    else
        C_TradeSkillUI.CraftRecipe(recipe.id, count)
    end
    UI.RefreshCraftButtons()
end

local function HookNative()
    -- K and the micro-menu initially open an overview without a trade-skill session.
    -- Route their shared entry point before the native window opens.
    if not addon.nativeToggle and type(ToggleProfessionsBook) == "function" then
        addon.nativeToggle = ToggleProfessionsBook
        ToggleProfessionsBook = function(...)
            if not ProfessionKitDB.replaceNative or addon.nativeMode then return addon.nativeToggle(...) end
            if Visible() then UI.frame:Hide() else addon.Open(ProfessionKitDB.lastProfessionID) end
        end
    end
    if not ProfessionsFrame or addon.nativeHooked then return end
    addon.nativeHooked = true
    ProfessionsFrame:HookScript("OnShow", function(frame)
        if not ShouldReplaceNative() then RestoreNativeOpacity(); return end
        -- Suppress rendering during OnShow itself, before the client paints a frame.
        -- Defer HideUIPanel until its ShowUIPanel call has finished, preserving the live
        -- trade-skill session and avoiding recursive panel-manager changes.
        if not InCombatLockdown() and (Visible() or state.requestedID or addon.adoptingNative or addon.cancelledPendingOpen or Client.OpenInfo()) then
            if addon.nativeAlpha == nil then addon.nativeAlpha = frame:GetAlpha() end
            frame:SetAlpha(0)
        end
        -- Let the normal profession book appear when it is not opening a live craft session.
        C_Timer.After(0, function()
            if ShouldReplaceNative() and not InCombatLockdown() then
                if addon.cancelledPendingOpen then
                    addon.cancelledPendingOpen = false
                    addon.HideNative()
                    C_TradeSkillUI.CloseTradeSkill()
                elseif Visible() or state.requestedID or addon.adoptingNative or Client.OpenInfo() then
                    addon.HideNative()
                    ScheduleAdoption()
                else RestoreNativeOpacity() end
            else
                RestoreNativeOpacity()
            end
        end)
    end)
end

local function BuildLauncher()
    local button = CreateFrame("Button", "ProfessionKitMinimapButton", Minimap)
    addon.launcher = button
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetSize(20, 20)
    background:SetPoint("TOPLEFT", button, "TOPLEFT", 7, -5)
    local icon = UI.CreateFieldKitIcon(button, 20, "ARTWORK")
    icon:SetPoint("CENTER", background, "CENTER", 0, 0)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)

    local angle = tonumber(ProfessionKitDB.minimapAngle) or 135
    local function PositionOnRim()
        local radians = math.rad(angle)
        button:ClearAllPoints()
        button:SetPoint("CENTER", Minimap, "CENTER", math.cos(radians) * (Minimap:GetWidth() / 2 + 5), math.sin(radians) * (Minimap:GetHeight() / 2 + 5))
    end
    local function FollowCursor()
        local centerX, centerY = Minimap:GetCenter()
        if not centerX or not centerY then return end
        local cursorX, cursorY = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        angle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX))
        ProfessionKitDB.minimapAngle = angle
        PositionOnRim()
    end
    PositionOnRim()
    Minimap:HookScript("OnSizeChanged", PositionOnRim)
    local dragged = false
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnMouseDown", function() dragged = false end)
    button:SetScript("OnDragStart", function()
        dragged = true
        GameTooltip:Hide()
        FollowCursor()
        button:SetScript("OnUpdate", FollowCursor)
    end)
    button:SetScript("OnDragStop", function() button:SetScript("OnUpdate", nil) end)
    button:SetScript("OnHide", function() button:SetScript("OnUpdate", nil) end)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(_, mouseButton)
        if dragged then return end
        if mouseButton == "RightButton" then UI.ToggleSettings()
        elseif Visible() then UI.frame:Hide()
        else addon.Open(ProfessionKitDB.lastProfessionID) end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("ProfessionKit")
        GameTooltip:AddLine("Left-click: professions\nRight-click: settings\nDrag to move around the minimap", 0.8, 0.85, 0.9)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- The local watchlist build used the batch pricer's saved-variable names.
-- Keep its data safe even when the separate addon is disabled on first login.
local function SeparateWatchlists()
    for key, house in pairs(ProfessionKitAuctionAnalysis or {}) do
        if house.snapshots or house.watchlist then
            ProfessionKitPendingMarkets = ProfessionKitPendingMarkets or {}
            ProfessionKitPendingMarkets[key] = {analysis = house, history = ProfessionKitDemandHistory and ProfessionKitDemandHistory[key]}
            ProfessionKitAuctionAnalysis[key] = nil
            if ProfessionKitDemandHistory then ProfessionKitDemandHistory[key] = nil end
        end
    end
end

local function Initialize()
    if initialized then return end
    ProfessionKitDB = ProfessionKitDB or {}
    SeparateWatchlists()
    ProfessionKitDB.auctionViewMode = nil
    ProfessionKitDB.showUnlearned = nil -- Remove the previously saved checkbox preference.
    ProfessionKitRecipeBook = ProfessionKitRecipeBook or {}
    if ProfessionKitDB.replaceNative == nil then ProfessionKitDB.replaceNative = true end
    ProfessionKitDB.vendorPrices = ProfessionKitDB.vendorPrices or {}
    ProfessionKitDB.pinnedRecipes = ProfessionKitDB.pinnedRecipes or {}
    ProfessionKitDB.maximumRecipeSkill = nil -- Older versions saved slider overrides across visits.
    local savedSort = ProfessionKitDB.sort
    state.sort = (savedSort == "auction" or savedSort == "margin") and savedSort or "skill"
    ProfessionKitDB.multiplyByQuantity = nil
    ProfessionKitDB.stationRecipes = ProfessionKitDB.stationRecipes or {}
    initialized = true
    addon.Diagnostics.Initialize()
    BuildLauncher()
    HookNative()
end

-- UI_ERROR_MESSAGE has no recipe ID and can arrive on either side of the failed cast.
local craftErrorWindow = 0.25

local function HandleCraftSpell(event, unit, castGUID, spellID)
    local request = state.craftRequest
    if not request or unit ~= "player" then return end
    if issecretvalue and (issecretvalue(castGUID) or issecretvalue(spellID)) then return end
    if spellID ~= request.recipeID or type(castGUID) ~= "string" or castGUID == "" or retiredCasts[castGUID] then return end

    local active = request.activeCastGUID == castGUID
    local sent = request.sentCastGUID == castGUID
    if event == "UNIT_SPELLCAST_SENT" then
        if not active then request.sentCastGUID = castGUID end
        return
    elseif event == "UNIT_SPELLCAST_START" then
        if not active then RetireCast(request.activeCastGUID) end
        request.activeCastGUID = castGUID
        if sent then request.sentCastGUID = nil end
        request.started = true
        request.lastUIError = nil
        ReadCraftTiming(request)
        request.startedAt = request.startedAt or GetTime()
    elseif event == "UNIT_SPELLCAST_DELAYED" then
        if not active then return end
        ReadCraftTiming(request)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if not active and not sent then return end
        RetireCast(castGUID)
        if active then request.activeCastGUID, request.castEndTime = nil, nil end
        if sent then request.sentCastGUID = nil end
        request.started, request.lastUIError = true, nil
        request.remaining = request.remaining - 1
        if request.remaining <= 0 then FinishCraft(); return end
        QueueRefresh()
    elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        -- A rejected first craft can report FAILED before either SENT or START.
        local initialRejection = event == "UNIT_SPELLCAST_FAILED" and not request.started and not request.sentCastGUID
        if not active and not sent and not initialRejection then return end
        RetireCast(castGUID)
        if event == "UNIT_SPELLCAST_INTERRUPTED" then
            FinishCraft("Crafting interrupted.")
        else
            local now = GetTime()
            if request.lastUIError and now - request.lastUIErrorAt <= craftErrorWindow then
                FinishCraft(request.lastUIError)
            else
                FinishCraft("Crafting failed.", now + craftErrorWindow)
            end
        end
        return
    else
        return
    end
    request.lastActivity = GetTime()
    request.idleSince = nil
    if event ~= "UNIT_SPELLCAST_SUCCEEDED" then UI.RefreshCraftButtons() end
end

events:SetScript("OnEvent", function(_, event, firstArgument, secondArgument, thirdArgument, fourthArgument)
    if event == "ADDON_LOADED" then
        if firstArgument == addonName then Initialize() end
        if initialized then HookNative() end
        return
    end
    if not initialized then return end
    if event == "PLAYER_ENTERING_WORLD" then
        addon.Fishing.UpdateCombatWarning(InCombatLockdown())
        return
    end
    if event == "PLAYER_EQUIPMENT_CHANGED" then addon.Fishing.SyncGear(firstArgument) end
    if event == "PLAYER_LOGOUT" then
        ProfessionKitDB.sort = state.sort
    elseif event == "REPLACE_TRADESKILL_ENCHANT" or event == "REPLACE_ENCHANT" then
        local request = state.craftRequest
        if request and request.checkEnchantReplacement then
            -- These synchronous events carry names but no item or recipe identity.
            -- Only attribute one to the CraftEnchant call currently on the click stack.
            if request.sawEnchantReplacement then request.identicalEnchantDialog = nil
            elseif not (issecretvalue and (issecretvalue(firstArgument) or issecretvalue(secondArgument)))
                and type(firstArgument) == "string" and firstArgument ~= "" and firstArgument == secondArgument then
                request.identicalEnchantDialog = event
            end
            request.sawEnchantReplacement = true
        elseif request and request.isEnchant then
            addon.Diagnostics.Record("manual-enchant-confirmation", {dialog = event, recipeID = request.recipeID})
        end
    elseif event == "TRADE_SKILL_SHOW" then
        addon.cancelledPendingOpen = false
        if ShouldReplaceNative() then ScheduleAdoption() end
    elseif event == "TRADE_SKILL_CLOSE" then
        if state.requestedID then return end
        openGeneration = openGeneration + 1
        addon.adoptingNative = false
        -- A data-source handoff is not proof that a cast stopped. Keep observing
        -- the original spell and queue, including close events delivered late.
        if state.craftRequest then
            addon.Diagnostics.Record("craft-source-closed", {browsedProfessionID = state.professionID}, state.craftRequest.recipeID)
            QueueRefresh()
            return
        end
        if Visible() and (state.browsingProfession or InCombatLockdown()) then
            state.browsingProfession = true
            QueueRefresh(event)
            return
        end
        state.craftFailure = nil
        addon.closingFromEvent = true
        if Visible() then UI.frame:Hide() end
        addon.closingFromEvent = false
        -- Vanilla professions is a fallback for this session, not a permanent preference.
        addon.nativeMode = false
    elseif event == "TRADE_SKILL_CRAFT_BEGIN" then
        if state.craftRequest and state.craftRequest.recipeID == firstArgument then
            state.craftRequest.lastActivity = GetTime()
            state.craftRequest.idleSince = nil
        end
    elseif event == "UNIT_SPELLCAST_SENT" then
        HandleCraftSpell(event, firstArgument, thirdArgument, fourthArgument)
    elseif event:match("^UNIT_SPELLCAST_") then
        HandleCraftSpell(event, firstArgument, secondArgument, thirdArgument)
    elseif event == "UPDATE_TRADESKILL_CAST_STOPPED" then
        -- This UI event does not identify a recipe, and the current cast can
        -- still be running after repeat mode stops. Matching spell events and
        -- the existing idle watchdog determine when our one batch actually ends.
        if state.craftRequest then
            addon.Diagnostics.Record("craft-stop-observed", {queuedCrafts = QueuedCrafts()}, state.craftRequest.recipeID)
            QueueRefresh()
        end
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if state.craftRequest and state.craftRequest.identicalEnchantDialog and addon.Targets.ConfirmationVisible()
            and type(secondArgument) == "string" and (secondArgument:find("ReplaceTradeskillEnchant", 1, true) or secondArgument:find("ReplaceEnchant", 1, true)) then return end
        if state.craftRequest and firstArgument == addonName then FinishCraft("WoW blocked crafting. Use Vanilla professions.") end
    elseif event == "UI_ERROR_MESSAGE" then
        if type(secondArgument) ~= "string" or (issecretvalue and issecretvalue(secondArgument)) or secondArgument == "" then return end
        local request = state.craftRequest
        local failure = state.craftFailure
        if request then
            request.lastUIError = secondArgument
            request.lastUIErrorAt = GetTime()
        elseif failure and failure.acceptUIErrorUntil and GetTime() <= failure.acceptUIErrorUntil then
            failure.message = secondArgument
            failure.acceptUIErrorUntil = nil
            UI.RefreshCraftButtons()
        end
    elseif event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
        Client.RecordVendor()
        QueueRefresh(event)
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if firstArgument == "player" and Visible() and UI.showingFishing then addon.Fishing.Refresh() end
        if firstArgument == "player" and Visible() and state.professionID == 333 then UI.RefreshList() end
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        if Client.ItemDataLoaded(firstArgument, secondArgument) then QueueRefresh(event) end
    elseif event == "SPELL_DATA_LOAD_RESULT" then
        if addon.RecipeSources.SpellLoaded(firstArgument) and secondArgument then QueueRefresh(event) end
    elseif event == "PLAYER_REGEN_DISABLED" then
        addon.Fishing.UpdateCombatWarning(true)
        QueueRefresh(event)
    elseif event == "PLAYER_REGEN_ENABLED" then
        addon.Fishing.UpdateCombatWarning(false)
        addon.CloseFinishedCraftSource()
        if Visible() then addon.HideNative(); QueueRefresh(event) end
    else
        QueueRefresh(event)
    end
end)

for _, event in ipairs({"ADDON_LOADED", "PLAYER_LOGOUT", "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "TRADE_SKILL_LIST_UPDATE",
    "TRADE_SKILL_DATA_SOURCE_CHANGED", "TRADE_SKILL_DETAILS_UPDATE", "TRADE_SKILL_NAME_UPDATE", "TRADE_SKILL_CRAFT_BEGIN",
    "TRADE_SKILL_ITEM_CRAFTED_RESULT", "UPDATE_TRADESKILL_CAST_STOPPED", "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UI_ERROR_MESSAGE", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "REPLACE_TRADESKILL_ENCHANT", "REPLACE_ENCHANT",
    "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED",
    "SKILL_LINES_CHANGED", "NEW_RECIPE_LEARNED", "SPELLS_CHANGED", "SPELL_DATA_LOAD_RESULT", "ITEM_DATA_LOAD_RESULT", "MERCHANT_SHOW", "MERCHANT_UPDATE", "AUCTION_HOUSE_CLOSED",
    "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED"}) do events:RegisterEvent(event) end

-- Station proximity can change without a recipe-list event. Refresh station probes
-- and the selected recipe once per second while visible, without rescanning full lists.
local elapsedSinceCheck = 0
events:SetScript("OnUpdate", function(_, elapsed)
    if not Visible() then return end
    elapsedSinceCheck = elapsedSinceCheck + elapsed
    if elapsedSinceCheck < 1 then return end
    elapsedSinceCheck = 0
    -- Refresh the controls even if lockdown clears after the last combat event.
    if UI.displayedCombatLockdown ~= InCombatLockdown() then UI.Refresh(); return end
    if UI.showingFishing then addon.Fishing.UpdateStatus() end
    UI.RefreshStations()
    local recipe = UI.selectedRecipe
    if not recipe or not recipe.learned then return end
    local current = Client.OpenInfo()
    local live = current ~= nil and current.professionID == state.professionID
    if live then
        local requirements = C_TradeSkillUI.GetRecipeRequirements(recipe.id) or {}
        local cooldown, charges = Client.Cooldown(recipe.id)
        local changed = UI.MissingRequirements(requirements) ~= UI.missingRequirements
            or math.ceil(cooldown) ~= math.ceil(recipe.cooldown or 0) or charges ~= recipe.charges
        recipe.requirements, recipe.cooldown, recipe.charges = requirements, cooldown, charges
        if changed or not UI.liveCraftSource then UI.RefreshCraftButtons() end
    elseif UI.liveCraftSource then UI.RefreshCraftButtons() end
end)

SLASH_PROFESSIONKIT1 = "/professionkit"
SlashCmdList.PROFESSIONKIT = function(command)
    command = (command or ""):lower():match("^%s*(.-)%s*$")
    if command == "native" then addon.Native()
    elseif command == "report" then
        local current = Client.OpenInfo()
        ProfessionKitDB.diagnostic = {
            timestamp = time(), version = addon.version, selectedProfessionID = state.professionID,
            liveProfessionID = current and current.professionID, loading = state.loading,
            recipeCount = #state.recipes, matchingRecipes = #(UI.rows or {}), selectedRecipe = state.selected, crafting = state.crafting,
            sort = UI.activeSort, showUnlearned = state.showUnlearned, windowSamples = addon.Diagnostics.Snapshot(addon.Diagnostics.windowSamples),
            auctionator = Auctionator and Auctionator.API ~= nil or false, recipes = {}, refresh = addon.Diagnostics.Snapshot(refreshStats),
        }
        local reported = {}
        local function RecordRecipe(recipe)
            reported[recipe.id] = true
            tinsert(ProfessionKitDB.diagnostic.recipes, {id = recipe.id, name = recipe.name, available = recipe.available,
                skillEstimate = recipe.skillEstimate, batchPrice = recipe.batchPrice, auctionTotal = recipe.auctionTotal,
                knownReagents = recipe.knownReagents, marginPerCraft = recipe.marginPerCraft, purchasesPerCraft = recipe.purchasesPerCraft,
                reagents = recipe.id == state.selected and addon.Diagnostics.Snapshot(recipe.reagents) or nil})
        end
        for _, recipe in ipairs(state.recipes) do RecordRecipe(recipe) end
        for _, recipe in ipairs(UI.rows or {}) do
            if not reported[recipe.id] then RecordRecipe(recipe) end
        end
        Message("Diagnostic captured. /reload saves it to ProfessionKit's settings file.")
    elseif command == "" then
        if Visible() then UI.frame:Hide() else addon.Open(ProfessionKitDB.lastProfessionID) end
    else Message("/professionkit opens the window; /professionkit native opens the original; /professionkit report captures a diagnostic.") end
end
