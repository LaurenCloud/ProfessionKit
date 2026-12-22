local _, addon = ...
local Trainers = {}
addon.Trainers = Trainers

-- QuestieDB exposes service flags and titles, not a profession ID or a
-- teaching cap. Match the base title, then display the localized title intact.
local professionWords = {
    [129] = {"first aid", "medic", "physician", "trauma surgeon"},
    [164] = {"blacksmith", "armorsmith", "weaponsmith", "armor crafter", "weapon crafter"},
    [165] = {"leatherwork", "leathercrafter"},
    [171] = {"alchem"},
    [182] = {"herbali"},
    [185] = {"cook"},
    [186] = {"mining", "miner"},
    [197] = {"tailor"},
    [202] = {"engineer"},
    [333] = {"enchant"},
    [356] = {"fish"},
    [393] = {"skinn"},
}

function Trainers.Available(professionID)
    local database = addon.Client.QuestieDatabase()
    return professionWords[professionID] ~= nil and database ~= nil and database.Npc ~= nil
        and type(database.Npc.GetAllIds) == "function" and type(database.Npc.Get) == "function"
        and database.Support ~= nil and type(database.Support.Get) == "function"
end

-- QuestieDB's Forever zone support publishes numeric mappings as Lua text.
-- Read the assignments only, then apply its overrides (including dungeon areas).
local function ReadZoneMaps(database)
    local zones = database.Support.Get("ZoneDB")
    if not zones or not zones.private then return end
    local maps = {}
    for _, key in ipairs({"areaIdToUiMapId", "areaIdToUiMapIdOverride"}) do
        local entries = zones.private[key]
        if type(entries) ~= "string" then return end
        for line in entries:gmatch("[^\r\n]+") do
            local area, map = line:match("^%s*%[(%d+)%]%s*=%s*(%d+)")
            if area then maps[tonumber(area)] = tonumber(map) end
        end
    end
    if next(maps) then return maps end
end

local function ProfessionFor(title)
    local lower = title:lower()
    for professionID, words in pairs(professionWords) do
        for _, word in ipairs(words) do
            if lower:find(word, 1, true) then return professionID end
        end
    end
end

function Trainers.NextRank(profession)
    local ranks = addon.professionRanks[profession.id]
    if ranks and profession.rank == profession.maximum then return ranks[profession.maximum] end
end

local function ReadLocations(index, id, locations, includeAreaOnly)
    local npc = index.database.Npc
    local friendly = npc.Get(id, "friendlyToFaction")
    if friendly ~= index.side and friendly ~= "AH" then return end
    local name = npc.Get(id, "name")
    if not name then return end
    local title = npc.Get(id, "subName") or (npc.GetRaw and npc.GetRaw(id, "subName"))
    for areaID, points in pairs(npc.Get(id, "spawns") or {}) do
        local mapID = index.maps[areaID]
        if mapID and mapID > 0 then
            for _, point in ipairs(points) do
                local x, y = point[1], point[2]
                if type(x) == "number" and type(y) == "number" and x >= 0 and x <= 100 and y >= 0 and y <= 100 then
                    locations[#locations + 1] = {id = id, name = name, title = title, areaID = areaID, mapID = mapID, x = x, y = y}
                elseif includeAreaOnly and x == -1 and y == -1 then
                    -- Some dungeon NPCs have an area but no pinnable position.
                    locations[#locations + 1] = {id = id, name = name, title = title, areaID = areaID, mapID = mapID}
                end
            end
        end
    end
end

local function ReadServices(index, id)
    local npc = index.database.Npc
    local flags = npc.Get(id, "npcFlags")
    if not flags then return end
    if bit.band(flags, index.flightMasterFlag) ~= 0 then
        ReadLocations(index, id, index.flightMasters, false)
    end
    if bit.band(flags, index.trainerFlag) == 0 then return end
    local original = npc.GetRaw and npc.GetRaw(id, "subName")
    local professionID = ProfessionFor(original or npc.Get(id, "subName") or "")
    if not professionID then return end
    local trainers = index.professions[professionID] or {}
    index.professions[professionID] = trainers
    ReadLocations(index, id, trainers, false)
end

local function Public(value)
    if not issecretvalue or not issecretvalue(value) then return value end
end

local function WorldPosition(mapID, point)
    if not mapID or not point or not C_Map.GetWorldPosFromMapPos then return end
    local success, instance, world = pcall(C_Map.GetWorldPosFromMapPos, mapID, point)
    if not success or not Public(instance) or not Public(world) then return end
    local x, y = world:GetXY()
    if Public(x) and Public(y) then return instance, x, y end
end

local function LocationPosition(location)
    if location.x and CreateVector2D then
        return WorldPosition(location.mapID, CreateVector2D(location.x / 100, location.y / 100))
    end
end

-- Capital service covers the whole city. Darnassus connects by portal
-- to Vesprystus in Rut'theran Village, outside the city map.
local capitalMaps = {[1453] = true, [1454] = true, [1455] = true, [1456] = true, [1458] = true}
local nearbyFlightYards = 500
local function FindFlightMaster(trainer, flightMasters, instance, x, y)
    local nearest, distance
    for _, master in ipairs(flightMasters) do
        if trainer.mapID == 1457 and master.id == 3838 then return master end
        if trainer.mapID == master.mapID then
            if capitalMaps[trainer.mapID] then return master end
            if instance and master.instance == instance then
                local yards = math.sqrt((master.worldX - x)^2 + (master.worldY - y)^2)
                if yards <= nearbyFlightYards and (not distance or yards < distance) then
                    nearest, distance = master, yards
                end
            end
        end
    end
    return nearest, distance
end

local function NearbyFirst(trainers, flightMasters)
    local here = Public(C_Map.GetBestMapForUnit("player"))
    local position = here and C_Map.GetPlayerMapPosition and Public(C_Map.GetPlayerMapPosition(here, "player"))
    local instance, playerX, playerY = WorldPosition(here, position)
    for _, master in ipairs(flightMasters) do
        if not master.instance then master.instance, master.worldX, master.worldY = LocationPosition(master) end
    end
    local nearest = {}
    for _, trainer in ipairs(trainers) do
        local map = C_Map.GetMapInfo(trainer.mapID)
        trainer.zone = C_Map.GetAreaInfo(trainer.areaID) or (map and map.name)
        trainer.localZone = trainer.mapID == here
        trainer.distance = math.huge
        local other, x, y = LocationPosition(trainer)
        if instance and other == instance then trainer.distance = math.sqrt((playerX - x)^2 + (playerY - y)^2) end
        trainer.flightMaster, trainer.flightDistance = FindFlightMaster(trainer, flightMasters, other, x, y)
        local previous = nearest[trainer.id]
        if trainer.zone and (not previous or trainer.distance < previous.distance
            or (trainer.distance == previous.distance and trainer.localZone and not previous.localZone)) then
            nearest[trainer.id] = trainer
        end
    end
    local rows = {}
    for _, trainer in pairs(nearest) do rows[#rows + 1] = trainer end
    table.sort(rows, function(left, right)
        if left.distance ~= right.distance then return left.distance < right.distance end
        if left.localZone ~= right.localZone then return left.localZone end
        if left.zone ~= right.zone then return left.zone < right.zone end
        if left.name ~= right.name then return left.name < right.name end
        return left.id < right.id
    end)
    return rows
end

-- Keep the directory intact. A rank may also come from an NPC without the
-- usual trainer title or service flag. Only include vendors and quests when due.
local function Directory(index, request)
    local locations, included, teachingCaps, offersUpgrade = {}, {}, {}, {}
    for _, trainer in ipairs(index.professions[request.professionID] or {}) do
        locations[#locations + 1] = trainer
        included[trainer.id] = true
    end
    for _, rank in pairs(addon.professionRanks[request.professionID] or {}) do
        local taught = not rank.book and not rank.quest
        if taught or rank == request.upgrade then
            for _, id in ipairs(rank.npcIDs) do
                if taught then teachingCaps[id] = math.max(teachingCaps[id] or 0, rank.maximum) end
                if rank == request.upgrade then offersUpgrade[id] = true end
                if not included[id] then
                    ReadLocations(index, id, locations, true)
                    included[id] = true
                end
            end
        end
    end
    local rows = NearbyFirst(locations, index.flightMasters)
    for _, trainer in ipairs(rows) do
        trainer.teachingCap = teachingCaps[trainer.id]
        trainer.offersUpgrade = offersUpgrade[trainer.id] or false
    end
    return rows
end

-- Build one session index on first request, yielding between groups of NPCs.
-- Only the most recently opened panel may receive results.
local currentIndex, pending
local function ReadBatch(index)
    if not index.ids then
        index.maps = ReadZoneMaps(index.database)
        if not index.maps then return false end
        index.ids = index.database.Npc.GetAllIds()
    end
    local last = math.min(index.nextID + 199, #index.ids)
    for offset = index.nextID, last do ReadServices(index, index.ids[offset]) end
    index.nextID = last + 1
    index.complete = last == #index.ids
    return true
end

local function Continue()
    if not pending then return end
    local index = currentIndex
    if not index.complete then
        local success, available = pcall(ReadBatch, index)
        if not success or not available then
            local callback = pending.callback
            currentIndex, pending = nil, nil
            callback(nil)
            return
        end
        if not index.complete then C_Timer.After(0, Continue); return end
        index.ids = nil
    end
    local request = pending
    pending = nil
    local ok, rows = pcall(Directory, index, request)
    request.callback(ok and rows or nil)
end

function Trainers.List(professionID, upgrade, callback)
    local faction = UnitFactionGroup("player")
    if not Trainers.Available(professionID) or (faction ~= "Alliance" and faction ~= "Horde") then callback(nil); return end
    local side = faction:sub(1, 1)
    local database = addon.Client.QuestieDatabase()
    if not currentIndex or currentIndex.database ~= database or currentIndex.side ~= side then
        local flags = database.Enum and database.Enum.npcFlags
        currentIndex = {database = database, side = side, trainerFlag = flags and flags.TRAINER or 16,
            flightMasterFlag = flags and flags.FLIGHT_MASTER or 8, flightMasters = {}, professions = {}, nextID = 1}
    end
    local running = pending ~= nil
    pending = {professionID = professionID, upgrade = upgrade, callback = callback}
    if not running then Continue() end
end
