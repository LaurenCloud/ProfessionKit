-- Load the installed NPC and map data unmodified. Simulate the player in
-- Ironforge and record waypoint requests without any live game interaction.
local harness, addon = Harness, ProfessionKitAddon
local UI = addon.UI
local faction = "Alliance"
function UnitFactionGroup() return faction end
local database = assert(addon.Client.QuestieDatabase())
local zones = {[1537] = "Ironforge", [1519] = "Stormwind City", [1] = "Dun Morogh", [38] = "Loch Modan", [10] = "Duskwood",
    [148] = "Darkshore", [12] = "Elwynn Forest", [141] = "Teldrassil", [1657] = "Darnassus", [11] = "Wetlands", [17] = "The Barrens",
    [44] = "Redridge Mountains", [130] = "Silverpine Forest", [33] = "Stranglethorn Vale", [85] = "Tirisfal Glades",
    [331] = "Ashenvale", [1337] = "Uldaman", [15] = "Dustwallow Marsh", [45] = "Arathi Highlands"}
local playerMap = 1455
local pins, allowed = {}, true
function CreateVector2D(x, y) return {GetXY = function() return x, y end} end
UiMapPoint = {CreateFromCoordinates = function(mapID, x, y) return {mapID = mapID, x = x, y = y} end}
C_Map = {
    GetBestMapForUnit = function() return playerMap end,
    GetPlayerMapPosition = function() return CreateVector2D(.51, .27) end,
    GetWorldPosFromMapPos = function(mapID, point)
        -- Adjacent simulated maps place junior trainer Riley between Wilma and Helene.
        local x, y = point:GetXY()
        if mapID == 1433 or (mapID == 1455 and playerMap == 1455) then return 0, CreateVector2D(x * 3000, y * 2000) end
        if mapID == 1429 then return 0, CreateVector2D((x - .60) * 3000, y * 2000) end
        if mapID == 1445 then return 0, CreateVector2D(x * 5000, y * 3300) end
    end,
    GetAreaInfo = function(areaID) return zones[areaID] or "Zone " .. areaID end,
    GetMapInfo = function() end,
    CanSetUserWaypointOnMap = function() return allowed end,
    SetUserWaypoint = function(point) table.insert(pins, point) end,
}
harness.recipes[3304].info.learned = false
C_TradeSkillUI.GetRecipeSourceText = function(id) if id == 3304 then return "Visit a mining trainer." end end
harness.Event("ADDON_LOADED", "ProfessionKit")
addon.Open(186); harness.Advance(1)
local view = UI.trainers
UI.mining.toggle:Click()
harness.Snapshot("mining-with-trainers")
view.toggle:Click()
harness.Advance(1)
harness.Check("Mining trainers replace the node list", view.panel:IsVisible() and not UI.mining.panel:IsVisible())
UI.mining.toggle:Click()
harness.Check("Nodes replace trainers without losing the recipe list", UI.mining.panel:IsVisible() and not view.panel:IsVisible() and UI.list:IsVisible())
UI.mining.back:Click()
UI.showUnlearned:Click()
UI.search:SetText("Smelt Tin")
harness.Advance(.5)
harness.Check("An unlearned mining recipe offers the trainer list", UI.sourceTrainers:IsVisible())
UI.sourceTrainers:Click()
harness.Advance(1)
local first = view.entries[1]
harness.Check("QuestieDB returns the local Alliance mining trainer first without changing the map",
    view.panel:IsVisible() and first and first.id == 4254 and first.zone == "Ironforge" and #pins == 0)
local function Hover(frame)
    local lines = {}
    local addLine = GameTooltip.AddLine
    function GameTooltip:AddLine(text) lines[#lines + 1] = text end
    frame:Run("OnEnter")
    local title = GameTooltip:GetText()
    frame:Run("OnLeave")
    GameTooltip.AddLine = addLine
    return title .. "\n" .. table.concat(lines, "\n")
end
local flightHint = Hover(view.rows[1].flight)
harness.Check("Ironforge has a native flight icon with the friendly flight master and coordinates", view.rows[1].flight:IsVisible()
    and view.rows[1].flight.icon.texture == "Interface\\Minimap\\Tracking\\FlightMaster"
    and flightHint == "Flight point in Ironforge\nGryth Thurden    55.5, 47.7" and #pins == 0)
harness.Snapshot("profession-trainers")
view.rows[1].pin:Click()
harness.Check("Pin uses the trainer's native map coordinates", #pins == 1 and pins[1].mapID == 1455 and pins[1].x == first.x / 100 and pins[1].y == first.y / 100)
view.panel:Run("OnMouseWheel", -1)
harness.Check("Mouse wheel scrolls by a tile and leaves the pin alone", view.offset == 62 and view.scrollBar:GetValue() == 62 and #pins == 1)
allowed = false
view.rows[2].pin:Click()
harness.Check("A restricted map keeps the last waypoint", #pins == 1 and view.feedback:GetText() == "Pin failed")
view.back:Click()
harness.Check("Back restores the selected trainer recipe and search", UI.detail:IsVisible() and UI.selectedRecipe.id == 3304 and UI.search:GetText() == "Smelt Tin")
addon.Open(197); harness.Advance(1)
view.toggle:Click()
local expert, master, friendly = false, false, true
for _, trainer in ipairs(view.entries) do
    expert = expert or trainer.title:find("Expert", 1, true)
    master = master or trainer.title:find("Master", 1, true)
    local side = database.Npc.Get(trainer.id, "friendlyToFaction")
    if side ~= "A" and side ~= "AH" then friendly = false end
end
harness.Check("Tailoring preserves Expert and Master titles and excludes hostile trainers", expert and master and friendly)
harness.Snapshot("tailoring-trainers")
addon.Open(186); harness.Advance(1)
harness.Check("Switching trades dismisses the trainer panel", not view.panel:IsVisible())

-- Recreate the capped Skinning view in Redridge, then learn Expert with the panel open.
playerMap, allowed = 1433, true
local skinning = {name = "Skinning", id = 393, rank = 150, maximum = 150}
harness.professions[2] = skinning
addon.Open(393); harness.Advance(1)
harness.Check("Skinning starts with requirements and defers trainer selection", UI.gathering.unlocks:IsVisible() and not view.panel:IsVisible())
view.toggle:Click()
harness.Check("Trainers replace the requirements while preserving Skinning progress", UI.gathering.progress:IsVisible() and not UI.gathering.unlocks:IsVisible())
local function Resize(height)
    UI.heightGrip:Run("OnDragStart")
    UI.frame:SetHeight(math.max(UI.minimumWindowHeight, math.min(height, UI.maximumWindowHeight)))
    UI.heightGrip:Run("OnDragStop")
end
Resize(610)
local directoryCount = #view.entries
harness.Check("150/150 shows Expert Skinning, the new cap and the base fee above the full directory",
    view.heading:GetText() == "Train Expert Skinning" and view.summary:GetText() == "New cap 225    Base cost " .. GetMoneyString(5000)
    and view.panel:GetHeight() == UI.workspace:GetHeight() - 24 and view.viewport:GetHeight() == view.panel:GetHeight() - 78)
harness.Check("Wilma, Riley and Helene stay in distance order regardless of who teaches Expert",
    view.entries[1].id == 6295 and view.entries[2].name == "Riley Peltskinner" and view.entries[3].id == 6306
    and view.rows[1].upgrade:GetText() == "Teaches Expert" and view.rows[1].cap:GetText() == "Trains to 300"
    and view.rows[2].upgrade:GetText() == "" and view.rows[2].cap:GetText() == "No rank data"
    and view.rows[3].upgrade:GetText() == "Teaches Expert" and #pins == 1)
local function TrainerRow(id)
    for index, trainer in ipairs(view.entries) do
        if trainer.id == id then return view.rows[index] end
    end
end
harness.Check("The missing cap explains the difference between trainer and rank records", view.rows[2].rankHint:IsVisible()
    and Hover(view.rows[2].rankHint):find("no rank upgrades recorded", 1, true) and not view.rows[1].rankHint:IsVisible())
harness.Check("A distant flight point in the same zone leaves Wilma unmarked after reusing the city row",
    not view.rows[1].flight:IsVisible() and not view.rows[2].flight:IsVisible() and view.rows[1].zone.points[1][4] == 10)
harness.Check("Stormwind and Darnassus identify their flight destinations even without world coordinates",
    TrainerRow(1292).flight:IsVisible() and Hover(TrainerRow(1292).flight):find("Dungar Longdrink", 1, true)
    and TrainerRow(6292).flight:IsVisible() and Hover(TrainerRow(6292).flight) == "Flight point in Rut'theran Village\nVesprystus    58.4, 94.0\nPortal to Darnassus."
    and TrainerRow(6292).zone.points[1][4] > 25 and #pins == 1)
harness.Snapshot("skinning-expert-trainers")
view.rows[1].pin:Click()
harness.Check("Pin targets Wilma in Redridge", #pins == 2 and pins[2].mapID == 1433 and pins[2].x == 83.74 / 100 and pins[2].y == 71.3 / 100)
view.scrollBar:SetValue(31)
local _, _, _, _, contentTop = view.content:GetPoint()
harness.Check("Dragging moves only clipped content and preserves the upgrade heading", contentTop == 31 and view.viewport.clipsChildren
    and view.heading:IsVisible() and view.offset == 31)
view.panel:Run("OnMouseWheel", -100)
local last = view.rows[directoryCount]
local _, _, _, _, lastTop = last:GetPoint()
harness.Check("The final trainer and Pin fit at the bottom without a paging footer", view.offset == view.maximumOffset
    and -lastTop + last:GetHeight() - view.offset == view.viewport:GetHeight() and last.pin.trainer == view.entries[directoryCount])
harness.Snapshot("skinning-trainers-bottom")
local tallOffset = view.offset
Resize(456)
harness.Check("Shrinking the trainer panel increases its scroll range", view.maximumOffset > tallOffset and view.offset == tallOffset)
view.panel:Run("OnMouseWheel", -100)
Resize(610)
harness.Check("Growing the panel clamps the old offset to the last row", view.offset == tallOffset and view.scrollBar:GetValue() == tallOffset)
UIParent:SetHeight(1200)
addon.Refresh()
Resize(1050)
harness.Check("A tall window fits the full list and clears the scrollbar", view.maximumOffset == 0 and view.offset == 0
    and not view.scrollBar:IsVisible() and not view.scrollBar.track:IsVisible() and view.content:GetHeight() <= view.viewport:GetHeight())
Resize(610)
UIParent:SetHeight(900)
addon.Refresh()
view.scrollBar:SetValue(0)
skinning.maximum = 225
harness.Event("SKILL_LINES_CHANGED"); harness.Advance(1)
harness.Check("Training removes the upgrade prompt and keeps each trainer's cap", view.panel:IsVisible() and view.heading:GetText() == "Skinning trainers"
    and not view.summary:IsVisible() and view.rows[1].upgrade:GetText() == "" and view.rows[1].cap:GetText() == "Trains to 300" and #view.entries == directoryCount)
skinning.rank, skinning.bonus = 220, 5
addon.Refresh()
harness.Check("A gathering bonus cannot trigger rank training", not view.summary:IsVisible() and not view.upgrade)
skinning.rank = 225
harness.Event("SKILL_LINES_CHANGED"); harness.Advance(1)
harness.Check("Hitting the next trained cap updates the open directory to Artisan", view.heading:GetText() == "Train Artisan Skinning"
    and view.rows[1].upgrade:GetText() == "Teaches Artisan" and view.rows[1].pin.trainer.id == 6295)
skinning.rank, skinning.maximum = 300, 300
addon.Refresh()
harness.Check("300/300 never offers another rank", not view.summary:IsVisible() and not view.find:IsVisible() and not view.upgrade)

local function OpenCapped(profession, cap)
    profession.rank, profession.maximum = cap, cap
    addon.Open(profession.id); harness.Advance(1)
    view.toggle:Click(); harness.Advance(1)
end
OpenCapped(harness.professions[3], 150)
harness.Check("Expert Cooking sends Alliance to the book vendor", view.heading:GetText() == "Buy Expert Cookbook"
    and #view.entries > 1 and view.find:IsVisible() and view.rows[view.firstSource].name:GetText() == "Shandrina"
    and view.rows[view.firstSource].upgrade:GetText() == "Sells book")
view.find:Click()
harness.Check("Show vendor scrolls to the book within the same list without pinning", view.offset > 0 and #pins == 2
    and (view.firstSource - 1) * 62 >= view.offset and view.firstSource * 62 - 6 <= view.offset + view.viewport:GetHeight())
harness.Snapshot("cooking-expert-book")
OpenCapped(harness.professions[5], 225)
harness.Check("Artisan First Aid shows Triage and the friendly quest giver", view.heading:GetText() == "Complete Triage"
    and view.summary:GetText():find("Requires level 35", 1, true) and view.rows[view.firstSource].pin.trainer.id == 12939
    and view.rows[view.firstSource].upgrade:GetText() == "Offers quest")
local nearbyHint = Hover(view.rows[view.firstSource].flight)
harness.Check("A nearby friendly flight master outside a capital includes the straight-line distance",
    view.rows[view.firstSource].flight:IsVisible() and nearbyHint:find("Baldruc", 1, true) and nearbyHint:find("78 yards", 1, true))
harness.professions[2] = {name = "Enchanting", id = 333}
function GetInventoryItemLink() return nil end
OpenCapped(harness.professions[2], 225)
local annora = view.rows[view.firstSource]
harness.Check("Annora's dungeon area is shown without a bogus pin", annora.name:GetText() == "Annora"
    and annora.zone:GetText() == "Uldaman" and not annora.pin:IsVisible() and #pins == 2)

addon.Open(186); harness.Advance(1)
UI.search:SetText("Smelt Copper")
UI.quantity:SetText("1")
UI.create:Click()
view.toggle:Click()
harness.Check("The full trainer list stops above an active craft", view.panel:IsVisible() and UI.craftingPanel:IsVisible()
    and view.panel:GetHeight() + UI.craftingPanel:GetHeight() + 36 == UI.workspace:GetHeight())
harness.casting = false
harness.CompleteCraft(2657)
harness.Check("Finishing the craft returns its height to the trainer list", view.panel:IsVisible() and not UI.craftingPanel:IsVisible()
    and view.panel:GetHeight() == UI.workspace:GetHeight() - 24)

local directoryIDs = {}
harness.trainerCoverage = {contract = database.contractVersion, factions = {}}
for _, side in ipairs({"Alliance", "Horde"}) do
    faction = side
    local seen = {}
    local total = 0
    local resolved = 0
    for professionID, ranks in pairs(addon.professionRanks) do
        for _, rank in pairs(ranks) do
            addon.Trainers.List(professionID, rank, function(entries)
                if not entries or #entries == 0 then return end
                local found = false
                for _, entry in ipairs(entries) do
                    directoryIDs[entry.id] = true
                    if not seen[entry.id] then
                        seen[entry.id] = true
                        total = total + 1
                    end
                    local friendlyTo = database.Npc.Get(entry.id, "friendlyToFaction")
                    if friendlyTo ~= "AH" and friendlyTo ~= side:sub(1, 1) then return end
                    if entry.flightMaster then
                        local flightSide = database.Npc.Get(entry.flightMaster.id, "friendlyToFaction")
                        if flightSide ~= "AH" and flightSide ~= side:sub(1, 1) then return end
                    end
                    if entry.offersUpgrade then found = true end
                end
                if found then resolved = resolved + 1 end
            end)
            harness.Advance(1)
        end
    end
    harness.trainerCoverage.factions[side] = {rankUpgrades = resolved, directoryNPCs = total}
    harness.Check(side .. " has friendly locations for all 36 rank upgrades", resolved == 36)
end

local unique = 0
for _ in pairs(directoryIDs) do unique = unique + 1 end
harness.trainerCoverage.uniqueNPCs = unique
