-- Forever ranks from What's Training? and Recipe Sources 12.1.0, Camelot.
-- Regenerate with scripts/import_profession_ranks.py.
--[[
MIT License

Copyright (c) 2019

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
]]
local _, addon = ...
addon.professionRanks = {
    [171] = { -- Alchemy
        [75] = { name = "Journeyman", maximum = 150, level = 10, cost = 500, npcIDs = {1386, 2132, 2391, 2837, 3009, 3347, 3964, 4160, 4609, 4611, 4900, 5177, 5499, 7948, 11042, 11047, 246795, 253004, 257005, 257019, 259585, 275322} },
        [150] = { name = "Expert", maximum = 225, level = 20, cost = 5000, npcIDs = {1386, 4160, 4611, 7948, 11042, 246795, 259585, 275322} },
        [225] = { name = "Artisan", maximum = 300, level = 35, cost = 50000, npcIDs = {1386, 7948, 259585} },
    },
    [164] = { -- Blacksmithing
        [75] = { name = "Journeyman", maximum = 150, level = 10, cost = 500, npcIDs = {1241, 1383, 2836, 2998, 3136, 3355, 3478, 4258, 4596, 5511, 10266, 10276, 10278, 251913, 252479, 256658, 259250, 276067} },
        [150] = { name = "Expert", maximum = 225, level = 20, cost = 5000, npcIDs = {2836, 3355, 4258} },
        [225] = { name = "Artisan", maximum = 300, level = 35, cost = 50000, npcIDs = {2836} },
    },
    [185] = { -- Cooking
        [75] = { name = "Journeyman", maximum = 150, level = 0, cost = 500, npcIDs = {1355, 1382, 1430, 1699, 3026, 3067, 3087, 3191, 3399, 4210, 4552, 5159, 5482, 6286, 8306, 244512, 251905, 252084, 256655, 257006, 265944, 267000} },
        [150] = { name = "Expert", maximum = 225, level = 0, book = 16072, npcIDs = {3955, 12033} },
        [225] = { name = "Artisan", maximum = 300, level = 35, quest = "Clamlette Surprise", npcIDs = {8125} },
    },
    [333] = { -- Enchanting
        [75] = { name = "Journeyman", maximum = 150, level = 10, cost = 500, npcIDs = {1317, 3011, 3345, 4213, 4616, 5157, 5695, 7949, 11071, 11072, 11073, 11074, 251978, 257004, 257020, 259287, 266881} },
        [150] = { name = "Expert", maximum = 225, level = 20, cost = 5000, npcIDs = {1317, 11072, 11073, 11074, 251978, 259287} },
        [225] = { name = "Artisan", maximum = 300, level = 35, cost = 50000, npcIDs = {11073} },
    },
    [202] = { -- Engineering
        [75] = { name = "Journeyman", maximum = 150, level = 10, cost = 500, npcIDs = {1676, 3412, 5174, 5518, 8736, 11017, 11029, 11031, 249235} },
        [150] = { name = "Expert", maximum = 225, level = 20, cost = 5000, npcIDs = {5174, 8736, 11017, 249235} },
        [225] = { name = "Artisan", maximum = 300, level = 35, cost = 50000, npcIDs = {8736, 249235} },
    },
    [129] = { -- FirstAid
        [75] = { name = "Journeyman", maximum = 150, level = 0, cost = 500, npcIDs = {2326, 2327, 2329, 2798, 3181, 3373, 4211, 4591, 5150, 5759, 5939, 5943, 6094, 251977, 257007, 257018} },
        [150] = { name = "Expert", maximum = 225, level = 0, book = 16084, npcIDs = {2805, 13476} },
        [225] = { name = "Artisan", maximum = 300, level = 35, quest = "Triage", npcIDs = {12920, 12939} },
    },
    [356] = { -- Fishing
        [75] = { name = "Journeyman", maximum = 150, level = 10, cost = 500, npcIDs = {1651, 1680, 1683, 1700, 2367, 2834, 3028, 3179, 3332, 3607, 4156, 4573, 5161, 5493, 5690, 5938, 5941, 7946, 12032, 12961, 14740, 251992, 255877, 257008, 260487, 260558} },
        [150] = { name = "Expert", maximum = 225, level = 20, book = 16083, npcIDs = {2626} },
        [225] = { name = "Artisan", maximum = 300, level = 35, quest = "Nat Pagle, Angler Extreme", npcIDs = {12919} },
    },
    [182] = { -- Herbalism
        [75] = { name = "Journeyman", maximum = 150, level = 0, cost = 500, npcIDs = {812, 908, 1218, 1458, 1473, 2114, 2390, 2856, 3013, 3185, 3404, 3604, 3965, 4204, 4614, 4898, 5137, 5500, 5502, 5566, 8146, 12025, 254345, 257021, 275321} },
        [150] = { name = "Expert", maximum = 225, level = 0, cost = 5000, npcIDs = {812, 908, 1218, 1458, 1473, 2114, 2390, 2856, 3013, 3185, 3404, 3604, 3965, 4204, 4614, 4898, 5137, 5500, 5502, 5566, 8146, 12025, 254345, 257021, 275321} },
        [225] = { name = "Artisan", maximum = 300, level = 0, cost = 50000, npcIDs = {812, 908, 1218, 1458, 1473, 2114, 2390, 2856, 3013, 3185, 3404, 3604, 3965, 4204, 4614, 4898, 5137, 5500, 5502, 5566, 8146, 12025, 254345, 257021, 275321} },
    },
    [165] = { -- Leatherworking
        [75] = { name = "Journeyman", maximum = 150, level = 10, cost = 500, npcIDs = {1385, 3007, 3365, 3703, 3967, 4212, 4588, 5127, 5564, 8153, 11081, 11084, 11097, 11098, 252376, 255721} },
        [150] = { name = "Expert", maximum = 225, level = 20, cost = 5000, npcIDs = {3007, 4212, 11097, 11098, 255721} },
        [225] = { name = "Artisan", maximum = 300, level = 35, cost = 50000, npcIDs = {11097, 11098} },
    },
    [186] = { -- Mining
        [75] = { name = "Journeyman", maximum = 150, level = 0, cost = 500, npcIDs = {1681, 1701, 3001, 3137, 3175, 3357, 3555, 4254, 4598, 5392, 5513, 6297, 8128, 252388, 255891, 257022} },
        [150] = { name = "Expert", maximum = 225, level = 0, cost = 5000, npcIDs = {1681, 1701, 3001, 3137, 3175, 3357, 3555, 4254, 4598, 5392, 5513, 6297, 8128, 252388, 255891, 257022} },
        [225] = { name = "Artisan", maximum = 300, level = 0, cost = 50000, npcIDs = {1681, 1701, 3001, 3137, 3175, 3357, 3555, 4254, 4598, 5392, 5513, 6297, 8128, 252388, 255891, 257022} },
    },
    [393] = { -- Skinning
        [75] = { name = "Journeyman", maximum = 150, level = 0, cost = 500, npcIDs = {1292, 6287, 6288, 6289, 6290, 6291, 6292, 6295, 6306, 6387, 7087, 7088, 7089, 8144, 12030, 257003, 257024} },
        [150] = { name = "Expert", maximum = 225, level = 0, cost = 5000, npcIDs = {1292, 6287, 6288, 6289, 6290, 6291, 6292, 6295, 6306, 6387, 7087, 7088, 7089, 8144, 12030, 257003, 257024} },
        [225] = { name = "Artisan", maximum = 300, level = 0, cost = 50000, npcIDs = {1292, 6287, 6288, 6289, 6290, 6291, 6292, 6295, 6306, 6387, 7087, 7088, 7089, 8144, 12030, 257003, 257024} },
    },
    [197] = { -- Tailoring
        [75] = { name = "Journeyman", maximum = 150, level = 10, cost = 500, npcIDs = {1300, 1346, 2399, 2627, 3004, 3363, 3484, 3523, 3704, 4159, 4576, 5153, 5567, 11049, 11051, 11052, 11557, 251972, 251991, 252380, 255724} },
        [150] = { name = "Expert", maximum = 225, level = 20, cost = 5000, npcIDs = {1300, 1346, 2399, 4576, 11052, 11557, 251972, 251991, 252380, 255724} },
        [225] = { name = "Artisan", maximum = 300, level = 35, cost = 50000, npcIDs = {2399, 11052, 11557} },
    },
}
