local _, addon = ...
local Gathering = {}
addon.Gathering = Gathering

local skinning, herbalism = 393, 182
-- Minimum gathering skill, independent of the ability to gain another point.
-- https://www.wowhead.com/forever/guide/professions/herbalism/overview-leveling
local herbs = {
    {1, "Peacebloom and Silverleaf"}, {15, "Earthroot"}, {50, "Mageroyal"}, {70, "Briarthorn"},
    {85, "Stranglekelp"}, {100, "Bruiseweed"}, {115, "Wild Steelbloom"}, {120, "Grave Moss"},
    {125, "Kingsblood"}, {150, "Liferoot"}, {160, "Fadeleaf"}, {170, "Goldthorn"},
    {185, "Khadgar's Whisker"}, {195, "Wintersbite"}, {205, "Firebloom"}, {210, "Purple Lotus"},
    {220, "Arthas' Tears"}, {230, "Sungrass"}, {235, "Blindweed"}, {245, "Ghost Mushroom"},
    {250, "Gromsblood"}, {260, "Golden Sansam"}, {270, "Dreamfoil"}, {280, "Mountain Silversage"},
    {285, "Plaguebloom"}, {290, "Icecap"}, {300, "Black Lotus, Marefoil, Demonsage"},
}

-- Minimum Mining skill, independent of smelting and skill-up difficulty.
-- https://www.wowhead.com/forever/guide/professions/mining/overview-leveling
-- https://theforeverguides.com/professions/mining/
Gathering.MiningNodes = {
    {skill = 1, name = "Copper Vein", itemID = 2770},
    {skill = 65, name = "Tin Vein", itemID = 2771},
    {skill = 65, name = "Incendicite (quest)", itemID = 3340},
    {skill = 75, name = "Silver Vein", itemID = 2775},
    {skill = 75, name = "Lesser Bloodstone (quest)", itemID = 4278},
    {skill = 125, name = "Iron Deposit", itemID = 2772},
    {skill = 150, name = "Indurium (quest)", itemID = 5833},
    {skill = 155, name = "Gold Vein", itemID = 2776},
    {skill = 175, name = "Mithril Deposit", itemID = 3858},
    {skill = 230, name = "Truesilver Deposit", itemID = 7911},
    {skill = 230, name = "Dark Iron Deposit", itemID = 11370},
    {skill = 245, name = "Small Thorium Vein", itemID = 10620},
    {skill = 275, name = "Rich Thorium Vein", itemID = 10620},
    {skill = 300, name = "Heavy Thorium Vein", itemID = 248815},
    {skill = 305, name = "Obsidian Chunks", itemID = 22202},
}

local function RequiredSkill(level)
    if level <= 10 then return 1 end
    if level <= 20 then return (level - 10) * 10 end
    return level * 5
end

local levels = {{1, "Level 10"}}
for level = 11, 60 do
    levels[#levels + 1] = {RequiredSkill(level), "Level " .. level}
end

function Gathering.Supports(professionID)
    return professionID == skinning or professionID == herbalism
end

function Gathering.Progress(profession)
    local steps = profession.id == skinning and levels or herbs
    local skill = profession.rank + profession.bonus
    local current = 1
    while steps[current + 1] and steps[current + 1][1] <= skill do current = current + 1 end
    return steps, current, skill
end

-- Estimated difficulty from https://www.foreverartisan.app/guides/skinning/
function Gathering.SkinningBands(profession)
    local bands = {{label = "Low"}, {label = "Good"}, {label = "Best"}}
    local skill = profession.rank + profession.bonus
    for level = 1, 60 do
        local difference = skill - RequiredSkill(level)
        if difference >= 0 and difference <= 100 then
            local band = bands[difference > 50 and 1 or difference > 25 and 2 or 3]
            band.minimum = band.minimum or level
            band.maximum = level
            bands.minimum = bands.minimum or level
            bands.maximum = level
        end
    end
    return bands
end
