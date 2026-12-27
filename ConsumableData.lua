-- Quinta's Raid Consumables
-- Ready-made raid consumables for WoW Forever, by category. Only things you can get in
-- Forever right now: checked against a full auction house scan (2 Dec 2026, Auctionator's
-- data since launch); anything never posted there is left out. Compared with Wowhead's
-- Forever consumables and stacking guide and its per-spec consumables pages (8 Dec 2026).
-- The window also hides anything the game says doesn't exist, and engineering items you
-- can't use. Soulbound items are counted like the rest but never bought.
-- Only the highest tier of each kind is listed (Dense Sharpening Stone, not Solid; Major
-- Discolored Healing Potion, not Superior). Elixirs: the best of each group that can't be
-- active together (Elixir of Cunning, not Greater Agility); elixirs of different groups stack.
-- The window shows each category's items sorted by name.
-- section = the key of the matching section in the window (one per category, same names)
-- { itemID, name, suggested amount, buff duration in minutes, class(es), Engineering skill }
--   class(es): who can use it ("MAGE", or a list); shown to everyone with the class named (you may
--   buy for someone else), except the class reagents, which show for your class only; Engineering skill: what it needs
--   to use, where known (the item's own tooltip is read in game first)
-- The name is only used until the game has sent the item's own name.
-- Items with a duration of 10 minutes or more are counted by raid time (raid time / duration,
-- rounded up); shorter ones (a 2 minute protection potion) are only shown, and items without
-- one (most potions, runes, explosives, reagents) use the fixed amount.
-- The durations here are Forever's own, from its spell data (checked 3 Dec 2026). They come
-- before the item's description, which is only read for items without a number here (it can
-- name other times than the buff's). Using the item out of combat measures the real one,
-- which beats both.
-- 12 Dec 2026: stat elixirs that lasted 30 minutes last 1 hour now, and both Firewaters 30
-- minutes instead of 20 (Wowhead's news on the consumables update). Gift of Arthas and Elixir
-- of Minor Force stay at 30 until measured: the news doesn't say if they count as stat elixirs.

local _, QPP = ...

-- durations changed since some were measured in game: those measurements are dropped once
QPP.durationsChanged = { version = 1, 13452, 250351, 250350, 250328, 9264, 6373, 250343, 21546, 250333,
    250337, 250347, 250338, 250348, 250341, 250336, 250329, 12820, 246948 }

QPP.consumablePresets = {
    { category = "Flasks", section = "flasks", items = {
        { 13510, "Flask of the Titans", 2, 120 },
        { 13511, "Flask of Distilled Wisdom", 2, 120 },
        { 13512, "Flask of Supreme Power", 2, 120 },
        { 13513, "Flask of Chromatic Resistance", 1, 120 },
        -- Forever's own (16 Dec 2026): 60 Stamina, plus a bonus in Mount Hyjal, Hyjal Summit
        -- and the Barrow Deeps
        { 274273, "Flask of Natural Accuracy", 2, 120 },
        { 274274, "Flask of Natural Aggression", 2, 120 },
        { 274275, "Flask of Natural Precision", 2, 120 },
        { 274276, "Flask of Natural Swiftness", 2, 120 },
    } },
    { category = "Elixirs", section = "elixirs", items = {
        { 13452,  "Elixir of the Mongoose", 4, 60 },
        { 250351, "Elixir of the Grizzly", 4, 60 },
        { 250350, "Elixir of Ferocity", 4, 60 },
        { 250328, "Elixir of Cunning", 4, 60 },
        { 13453,  "Elixir of Brute Force", 4, 60 },
        { 9206,   "Elixir of Greater Strength", 4, 60 },
        { 246948, "Distilled Firewater", 6, 30 },
        { 13454,  "Greater Arcane Elixir", 4, 60 },
        { 9264,   "Elixir of Shadow Power", 4, 60 },
        { 6373,   "Elixir of Fire Power", 4, 60 },
        { 250343, "Elixir of Nature Power", 4, 60 },
        { 21546,  "Elixir of Holy Power", 4, 60 },
        { 250333, "Greater Cleric's Elixir", 4, 60 },
        { 250337, "Elixir of the Owl", 4, 60 },
        { 13447,  "Elixir of the Sages", 4, 60 },
        { 9179,   "Elixir of Greater Intellect", 4, 60 },
        { 250347, "Elixir of Greater Spirit", 4, 60 },
        { 250338, "Elixir of Sages", 4, 60 },
        { 250348, "Elixir of the Whale", 4, 60 },
        { 250341, "Greater Mageblood Elixir", 4, 60 },
        { 250336, "Elixir of Wicked Regeneration", 4, 60 },
        { 250329, "Elixir of the Phalanx", 4, 60 },
        { 13445,  "Elixir of Greater Defense", 4, 60 },
        { 3826,   "Troll's Blood Elixir", 4, 60 },
        { 9088,   "Gift of Arthas", 4, 30 },
        { 247755, "Elixir of Minor Force", 4, 30 },
        { 12820,  "Winterfall Firewater", 6, 30 },
    } },
    { category = "Potions", section = "potions", items = {
        { 13444,  "Major Mana Potion", 10 },
        { 13446,  "Major Healing Potion", 10 },
        { 241650, "Major Discolored Healing Potion", 10 },
        { 18253,  "Major Rejuvenation Potion", 3 },
        { 250943, "Major Frenzy Potion", 5 },
        { 250937, "Major Spellblasting Potion", 5 },
        { 250949, "Major Mender's Potion", 5 },
        { 13442,  "Mighty Rage Potion", 5, nil, { "WARRIOR", "DRUID" } },
        { 250953, "Dragonfire Potion", 3 },
        { 250951, "Caustic Smog Potion", 3 },
        { 250950, "Potion of Venomous Blood", 3 },
        { 250954, "Potion of Elemental Purging", 3, 5 },
        { 250955, "Potion of Beast Slaying", 3, 5 },
        { 9224,   "Potion of Demon Slaying", 3, 5 },
        { 13455,  "Greater Stoneshield Potion", 3, 2 },
        { 5634,   "Free Action Potion", 3 },
        { 3387,   "Limited Invulnerability Potion", 2 },
        { 2459,   "Swiftness Potion", 2 },
        { 9172,   "Invisibility Potion", 2 },
        { 9036,   "Magic Resistance Potion", 2, 3 },
        { 20520,  "Dark Rune", 5 },
        { 7676,   "Thistle Tea", 5, nil, { "ROGUE", "DRUID" } },
    } },
    { category = "Protection potions", section = "protection", items = {
        { 13457, "Greater Fire Protection Potion", 5, 2 },
        { 13459, "Greater Shadow Protection Potion", 5, 2 },
        { 13458, "Greater Nature Protection Potion", 5, 2 },
        { 13456, "Greater Frost Protection Potion", 5, 2 },
        { 13461, "Greater Arcane Protection Potion", 3, 2 },
    } },
    { category = "Food and drink", section = "food", items = {
        { 13928,  "Grilled Squid", 10, 10 },
        { 13935,  "Baked Salmon", 10, 15 },
        { 13933,  "Lobster Stew", 10, 15 },
        { 13934,  "Mightfish Steak", 10, 15 },
        { 13932,  "Poached Sunscale Salmon", 10, 15 },
        { 12217,  "Dragonbreath Chili", 10, 10 },
        { 249870, "Sage's Tea", 10 },
        { 250068, "Savory Turtle Stew", 10 },
        { 250081, "Clam Linguine", 10 },
        { 250071, "Steaming Stag Steak", 10 },
        { 20452,  "Smoked Desert Dumplings", 10 },
        { 250070, "Bear Bruscitti", 10 },
        { 250072, "Swiftstrike Steak", 10 },
        { 250069, "Flank au Poivre", 10 },
        { 250075, "Prehistoric Pulled Raptor", 10 },
        { 250067, "Bat Hachee", 10 },
        { 249876, "Wicked Smoothie", 10 },
        { 18254,  "Runn Tum Tuber Surprise", 10, 15 },
        { 286152, "Plated Armorfish", 10, 15 },
        { 21151,  "Rumsey Rum Black Label", 5, 15 },
        { 8766,   "Morning Glory Dew", 20 },
        { 13724,  "Enriched Manna Biscuit", 20 },
    } },
    { category = "Weapon buffs", section = "weapon", items = {
        { 18262, "Elemental Sharpening Stone", 10, 30 },
        { 12404, "Dense Sharpening Stone", 10, 30 },
        { 12643, "Dense Weightstone", 10, 30 },
        { 20750, "Wizard Oil", 3, 30 },
        { 20747, "Lesser Mana Oil", 3, 30 },
        { 3824,  "Shadow Oil", 3, 30 },
        { 3829,  "Frost Oil", 3, 30 },
        { 8928,  "Instant Poison VI", 5, 30, "ROGUE" },
        { 8985,  "Deadly Poison IV", 5, 30, "ROGUE" },
        { 277500, "Scroll of Imbue Greater Flame", 3, nil, "MAGE" },
        { 277501, "Scroll of Imbue Greater Frost", 3, nil, "MAGE" },
        { 277502, "Scroll of Imbue Precision", 3, nil, "MAGE" },
        { 277494, "Scroll of Imbue Accuracy", 3, nil, "MAGE" },
        { 277498, "Scroll of Imbue Manablade", 3, nil, "MAGE" },
        { 277487, "Scroll of Imbue Baleflame", 3, nil, "MAGE" },
        { 277496, "Scroll of Imbue Balefrost", 3, nil, "MAGE" },
        { 277489, "Scroll of Imbue Spark", 3, nil, "MAGE" },
    } },
    -- the jujus: soulbound quest rewards (QPP.questMats below), so they're never bought. Ticking
    -- one brings its mats along, and each shows the mats one turn-in takes under it. Their
    -- durations come from the game (the item's description, or measured when you use one).
    { category = "Jujus", section = "jujus", items = {
        { 8410,  "R.O.I.D.S.", 3 },
        { 8411,  "Lung Juice Cocktail", 3 },
        { 8412,  "Ground Scorpok Assay", 3 },
        { 8423,  "Cerebral Cortex Compound", 3 },
        { 8424,  "Gizzard Gum", 3 },
        { 12451, "Juju Power", 3 },
        { 12460, "Juju Might", 3 },
        { 12458, "Juju Guile", 3 },
        { 12459, "Juju Flurry", 3 },
        { 12455, "Juju Ember", 3 },
        { 12457, "Juju Chill", 3 },
    } },
    -- the mats for the juju quests (Blasted Lands and Winterspring); the jujus themselves are
    -- soulbound quest rewards, so it's the mats you farm or buy. Amounts: 3 turn-ins' worth.
    { category = "Juju mats", section = "mats", items = {
        { 8391,  "Snickerfang Jowl", 9 },
        { 8392,  "Blasted Boar Lung", 9 },
        { 8393,  "Scorpok Pincer", 9 },
        { 8394,  "Basilisk Brain", 30 },
        { 8396,  "Vulture Gizzard", 30 },
        { 12431, "Winterfall E'ko", 9 },
        { 12436, "Frostmaul E'ko", 9 },
        { 12433, "Wildkin E'ko", 9 },
        { 12430, "Frostsaber E'ko", 9 },
        { 12432, "Shardtooth E'ko", 9 },
        { 12434, "Chillwind E'ko", 9 },
    } },
    -- Most explosives need Engineering to use; the window reads that from each item and only
    -- offers what you can use. The EZ-Thro ones (Forever's) work for everyone.
    { category = "Explosives", section = "engineering", items = {
        { 277499, "Scroll of Greater Cryoblast", 5, nil, "MAGE" },
        { 260817, "EZ-Thro Dark Bomb", 10 },
        { 260816, "EZ-Thro Thorium Grenade", 10 },
        { 260814, "SAF-T Clever Dynamite", 10 },
        { 18588,  "Ez-Thro Dynamite II", 10 },
        { 10646,  "Goblin Sapper Charge", 10, nil, nil, 205 },
        { 15993,  "Thorium Grenade", 10, nil, nil, 260 },
        { 16005,  "Dark Iron Bomb", 10, nil, nil, 285 },
        { 18641,  "Dense Dynamite", 20, nil, nil, 250 },
        { 284869, "Unsanctified Grenade", 10 },
        { 4395,   "Goblin Land Mine", 5, nil, nil, 195 },
        { 16023,  "Masterwork Target Dummy", 2, nil, nil, 275 },
    } },
    -- filled in below from the class reagents; the ready-made list shows your class's only
    { category = "Class reagents", section = "reagents", items = {} },
    -- what fits none of the above; the window's "Other" section, always last
    { category = "Other", section = "other", items = {
        { 10305, "Scroll of Protection IV", 4, 30 },
    } },
}

-- The quests behind the jujus: what one turn-in takes (mats = { itemID, count }) and how many
-- it gives. Shown on the mats' tooltips. If you add a juju to your list yourself, its mats come
-- along and want enough turn-ins for what's still missing.
local BLASTED = "Bloodmage Drazial or Lynnore, Blasted Lands"
local MAUARI = "Witch Doctor Mau'ari, Everlook (you need the Cache of Mau'ari to collect E'ko)"
QPP.questMats = {
    [8410]  = { gives = 1, from = BLASTED, mats = { { 8391, 3 }, { 8392, 2 }, { 8393, 1 } } },   -- R.O.I.D.S.
    [8411]  = { gives = 1, from = BLASTED, mats = { { 8392, 3 }, { 8393, 2 }, { 8394, 1 } } },   -- Lung Juice Cocktail
    [8412]  = { gives = 1, from = BLASTED, mats = { { 8393, 3 }, { 8396, 2 }, { 8392, 1 } } },   -- Ground Scorpok Assay
    [8423]  = { gives = 1, from = BLASTED, mats = { { 8394, 10 }, { 8396, 2 } } },               -- Cerebral Cortex Compound
    [8424]  = { gives = 1, from = BLASTED, mats = { { 8396, 10 }, { 8391, 2 } } },               -- Gizzard Gum
    [12451] = { gives = 3, from = MAUARI, mats = { { 12431, 3 } } },                             -- Juju Power
    [12460] = { gives = 3, from = MAUARI, mats = { { 12436, 3 } } },                             -- Juju Might
    [12458] = { gives = 3, from = MAUARI, mats = { { 12433, 3 } } },                             -- Juju Guile
    [12459] = { gives = 3, from = MAUARI, mats = { { 12430, 3 } } },                             -- Juju Flurry
    [12455] = { gives = 3, from = MAUARI, mats = { { 12432, 3 } } },                             -- Juju Ember
    [12457] = { gives = 3, from = MAUARI, mats = { { 12434, 3 } } },                             -- Juju Chill
}

-- Class reagents (vendor ones). A spell rank can need its own item, so a group lists its
-- items highest rank first with the spells that use each; you get the item of the highest
-- rank you know. want = suggested amount for a raid night.
QPP.classReagents = {
    MAGE = {
        { want = 40, ranks = { { 17020, "Arcane Powder", { 23028 } } } },                       -- Arcane Brilliance
        { want = 5,  ranks = { { 17031, "Rune of Teleportation", { 3561, 3562, 3563, 3565, 3566, 3567, 1297659 } } } },
        { want = 5,  ranks = { { 17032, "Rune of Portals", { 10059, 11416, 11417, 11418, 11419, 11420 } } } },
        { want = 10, ranks = { { 17056, "Light Feather", { 130 } } } },                         -- Slow Fall
    },
    PRIEST = {
        { want = 40, ranks = {
            { 17029, "Sacred Candle", { 21564, 27681, 27683 } },                                -- Prayer of Fortitude 2, Spirit, Shadow Protection
            { 17028, "Holy Candle", { 21562 } },                                                -- Prayer of Fortitude 1
        } },
        { want = 10, ranks = { { 17056, "Light Feather", { 1706 } } } },                        -- Levitate
    },
    DRUID = {
        { want = 40, ranks = {
            { 17026, "Wild Thornroot", { 21850 } },                                             -- Gift of the Wild 2
            { 17021, "Wild Berries", { 21849 } },                                               -- Gift of the Wild 1
        } },
        { want = 3, ranks = {
            { 17038, "Ironwood Seed", { 20748 } },                                              -- Rebirth, by rank
            { 17037, "Hornbeam Seed", { 20747 } },
            { 17036, "Ashwood Seed", { 20742 } },
            { 17035, "Stranglethorn Seed", { 20739 } },
            { 17034, "Maple Seed", { 20484 } },
        } },
    },
    PALADIN = {
        { want = 100, ranks = { { 21177, "Symbol of Kings", { 25782, 25916, 25894, 25918, 25898, 25895, 25890, 25899 } } } },
        { want = 2,   ranks = { { 17033, "Symbol of Divinity", { 19752 } } } },                 -- Divine Intervention
    },
    SHAMAN = {
        { want = 3, ranks = { { 17030, "Ankh", { 20608 } } } },                                 -- Reincarnation
    },
    ROGUE = {
        { want = 10, ranks = { { 5140, "Flash Powder", { 1856, 1857, 27617, 457437, 1285372 } } } }, -- Vanish
    },
    WARLOCK = {
        { want = 2, ranks = { { 5565, "Infernal Stone", { 1122 } } } },                         -- Inferno
    },
}

-- What stacks with what (from WoWSims' Forever data and its in-game checks):
--   group: only one of a group works at a time (one flask, one Well Fed food, one rum, one
--     Blasted Lands buff, one elixir of each kind; the five crit elixirs are one kind)
--   stats: elixirs and jujus count each stat once, the biggest: next to Elixir of the Mongoose's
--     25 Agility, Elixir of Ferocity adds only its Strength. Juju Power's 30 Strength beats any
--     Strength elixir, Juju Might's 40 Attack Power the firewaters' 35.
--   Flasks, food, rums and the Blasted Lands buffs stack with the elixirs.
QPP.stacking = {
    [13510] = { group = "flask" },   -- Flask of the Titans
    [13511] = { group = "flask" },   -- Flask of Distilled Wisdom
    [13512] = { group = "flask" },   -- Flask of Supreme Power
    [13513] = { group = "flask" },   -- Flask of Chromatic Resistance
    [274273] = { group = "flask" },   -- Flask of Natural Accuracy
    [274274] = { group = "flask" },   -- Flask of Natural Aggression
    [274275] = { group = "flask" },   -- Flask of Natural Precision
    [274276] = { group = "flask" },   -- Flask of Natural Swiftness
    [13452] = { group = "elixir 290/0", stats = { agi = 25 }, crit = true },   -- Elixir of the Mongoose
    [250351] = { group = "elixir 290/0", stats = { str = 25 }, crit = true },   -- Elixir of the Grizzly
    [250350] = { group = "elixir 29/0", stats = { str = 18, agi = 18 } },   -- Elixir of Ferocity
    [250328] = { group = "elixir 29/1", stats = { agi = 25, int = 25 } },   -- Elixir of Cunning
    [13453] = { group = "elixir 29/0", stats = { str = 18, sta = 18 } },   -- Elixir of Brute Force
    [9206] = { group = "elixir 29/0", stats = { str = 25 } },   -- Elixir of Greater Strength
    [246948] = { group = "elixir 99/0", stats = { ap = 35 } },   -- Distilled Firewater
    [13454] = { group = "elixir 13/126", stats = { sp = 35 } },   -- Greater Arcane Elixir
    [9264] = { group = "elixir 13/32", stats = { shadow = 40 } },   -- Elixir of Shadow Power
    [17708] = { group = "elixir 13/16", stats = { frost = 15 } },   -- Elixir of Frost Power
    [6373] = { group = "elixir 13/4", stats = { fire = 10 } },   -- Elixir of Fire Power
    [250343] = { group = "elixir 13/8", stats = { nature = 40 } },   -- Elixir of Nature Power
    [21546] = { group = "elixir 13/2", stats = { holy = 40 } },   -- Elixir of Holy Power
    [250333] = { group = "elixir 135/126", stats = { heal = 40 } },   -- Greater Cleric's Elixir
    [250337] = { group = "elixir 290/0", stats = { int = 25 }, crit = true },   -- Elixir of the Owl
    [13447] = { group = "elixir 29/3", stats = { int = 18, spi = 18 } },   -- Elixir of the Sages
    [9179] = { group = "elixir 29/3", stats = { int = 25 } },   -- Elixir of Greater Intellect
    [250347] = { group = "elixir 29/4", stats = { spi = 18 } },   -- Elixir of Greater Spirit
    [250338] = { group = "elixir 290/0", stats = { spi = 25 }, crit = true },   -- Elixir of Sages
    [250348] = { group = "elixir 290/0", stats = { spi = 25 }, crit = true },   -- Elixir of the Whale
    [250341] = { group = "elixir 85/0", stats = { mp5 = 20 } },   -- Greater Mageblood Elixir
    [250336] = { group = "elixir 161/0", stats = { mp5 = 10, hp5 = 9 } },   -- Elixir of Wicked Regeneration
    [250329] = { group = "elixir 34/0", stats = { health = 400, armor = 500 } },   -- Elixir of the Phalanx
    [13445] = { group = "elixir 674/1", stats = { armor = 450 } },   -- Elixir of Greater Defense
    [20004] = { group = "elixir 161/0", stats = { hp5 = 20 } },   -- Major Troll's Blood Elixir
    [3826] = { group = "elixir 161/0", stats = { hp5 = 12 } },   -- Troll's Blood Elixir
    [9088] = { group = "elixir 22/32", stats = { shadowres = 10 } },   -- Gift of Arthas
    [12820] = { group = "elixir 99/0", stats = { ap = 35 } },   -- Winterfall Firewater
    [13928] = { group = "food" },   -- Grilled Squid
    [13935] = { group = "food" },   -- Baked Salmon
    [13933] = { group = "food" },   -- Lobster Stew
    [13934] = { group = "food" },   -- Mightfish Steak
    [13932] = { group = "food" },   -- Poached Sunscale Salmon
    [249870] = { group = "food" },   -- Sage's Tea
    [250068] = { group = "food" },   -- Savory Turtle Stew
    [250081] = { group = "food" },   -- Clam Linguine
    [250071] = { group = "food" },   -- Steaming Stag Steak
    [20452] = { group = "food" },   -- Smoked Desert Dumplings
    [250070] = { group = "food" },   -- Bear Bruscitti
    [250072] = { group = "food" },   -- Swiftstrike Steak
    [250069] = { group = "food" },   -- Flank au Poivre
    [250075] = { group = "food" },   -- Prehistoric Pulled Raptor
    [250066] = { group = "food" },   -- Soaring Pamplona
    [250067] = { group = "food" },   -- Bat Hachee
    [249876] = { group = "food" },   -- Wicked Smoothie
    [18254] = { group = "food" },   -- Runn Tum Tuber Surprise
    [286152] = { group = "food" },   -- Plated Armorfish
    [21151] = { group = "rum" },   -- Rumsey Rum Black Label
    [18284] = { group = "rum" },   -- Kreeg's Stout Beatdown
    [12451] = { stats = { str = 30 } },   -- Juju Power
    [12460] = { stats = { ap = 40 } },   -- Juju Might
    [8410] = { group = "blasted" },   -- R.O.I.D.S.
    [8411] = { group = "blasted" },   -- Lung Juice Cocktail
    [8412] = { group = "blasted" },   -- Ground Scorpok Assay
    [8423] = { group = "blasted" },   -- Cerebral Cortex Compound
    [8424] = { group = "blasted" },   -- Gizzard Gum
    [17048] = { group = "rum" },   -- Rumsey Rum
    [18269] = { group = "rum" },   -- Gordok Green Grog
    [9187] = { group = "elixir 29/1", stats = { agi = 25 } },   -- Elixir of Greater Agility
    [250335] = { group = "elixir 34/0", stats = { health = 400 } },   -- Elixir of Greater Fortitude
    [250334] = { group = "elixir 34/0", stats = { health = 200 } },   -- Elixir of Fortitude
    [20007] = { group = "elixir 85/0", stats = { mp5 = 12 } },   -- Mageblood Elixir
    [9155] = { group = "elixir 13/126", stats = { sp = 20 } },   -- Arcane Elixir
    [247755] = { group = "elixir 13/1", stats = { phys = 1 } },   -- Elixir of Minor Force
}

-- Raid buffs that replace elixirs of their stat (always bigger than any elixir)
QPP.raidBuffOverwrites = {
    int = "Arcane Intellect",
    spi = "Prayer of Spirit or Divine Spirit",
    sta = "Power Word: Fortitude",
}

-- These share a 2 min cooldown of their own, apart from the potions' (shown on the tooltips)
QPP.runeCooldown = { [12662] = true, [20520] = true, [11951] = true, [11952] = true, [7676] = true }

-- the ready-made list's reagent category: every class's items, each marked with its class
do
    local reagents
    for _, cat in ipairs(QPP.consumablePresets) do
        if cat.section == "reagents" then reagents = cat.items end
    end
    local seen = {}
    for class, groups in pairs(QPP.classReagents) do
        for _, group in ipairs(groups) do
            for _, rank in ipairs(group.ranks) do
                local key = class .. rank[1]
                if not seen[key] then
                    seen[key] = true
                    reagents[#reagents + 1] = { rank[1], rank[2], group.want, nil, class }
                end
            end
        end
    end
    table.sort(reagents, function(a, b)
        if a[5] ~= b[5] then return a[5] < b[5] end
        return a[1] < b[1]
    end)
end

---------------------------------------------------------------------------
-- How each craftable item on the ready-made list is made, from Wowhead's WoW Forever data
-- (12 Dec 2026, with the cheaper alchemy recipes from the consumables update that day): [item] = { how many one craft makes, { reagent, count }, ..., spell = the recipe }.
-- "Buy mats" at the auction house buys these for what's missing. Vials come from vendors,
-- so they're never bought.
---------------------------------------------------------------------------
QPP.recipes = {
    [2459] = { 1, { 2452, 1 }, { 2450, 1 }, { 3371, 1 }, spell = 2335 },   -- Swiftness Potion
    [3387] = { 1, { 8839, 2 }, { 8845, 1 }, { 8925, 1 }, spell = 3175 },   -- Limited Invulnerability Potion
    [3824] = { 2, { 3818, 4 }, { 3369, 4 }, { 3372, 1 }, spell = 3449 },   -- Shadow Oil
    [3826] = { 1, { 3357, 1 }, { 2453, 1 }, { 3372, 1 }, spell = 3451 },   -- Troll's Blood Elixir
    [3829] = { 2, { 3358, 4 }, { 3819, 2 }, { 3372, 1 }, spell = 3454 },   -- Frost Oil
    [4395] = { 1, { 4377, 3 }, { 3575, 2 }, { 4389, 1 }, spell = 3968 },   -- Goblin Land Mine
    [5634] = { 1, { 6370, 2 }, { 3820, 1 }, { 3372, 1 }, spell = 6624 },   -- Free Action Potion
    [6373] = { 1, { 6371, 2 }, { 3356, 1 }, { 3372, 1 }, spell = 7845 },   -- Elixir of Fire Power
    [7676] = { 1, { 2452, 1 }, { 159, 1 }, spell = 9513 },   -- Thistle Tea
    [8928] = { 1, { 8924, 4 }, { 8925, 1 }, spell = 11343 },   -- Instant Poison VI
    [8985] = { 1, { 5173, 5 }, { 8925, 1 }, spell = 11358 },   -- Deadly Poison IV
    [9036] = { 1, { 3358, 1 }, { 8831, 1 }, { 8925, 1 }, spell = 11453 },   -- Magic Resistance Potion
    [9088] = { 1, { 8836, 1 }, { 8839, 1 }, { 8925, 1 }, spell = 11466 },   -- Gift of Arthas
    [9172] = { 1, { 8845, 1 }, { 8838, 1 }, { 8925, 1 }, spell = 11464 },   -- Invisibility Potion
    [9179] = { 1, { 8839, 1 }, { 3358, 1 }, { 8925, 1 }, spell = 11465 },   -- Elixir of Greater Intellect
    [9206] = { 1, { 8838, 1 }, { 8846, 1 }, { 8925, 1 }, spell = 11472 },   -- Elixir of Greater Strength
    [9224] = { 1, { 8846, 1 }, { 8845, 1 }, { 8925, 1 }, spell = 11477 },   -- Potion of Demon Slaying
    [9264] = { 1, { 8845, 2 }, { 8925, 1 }, spell = 11476 },   -- Elixir of Shadow Power
    [10646] = { 1, { 4338, 1 }, { 10505, 3 }, { 10560, 1 }, spell = 12760 },   -- Goblin Sapper Charge
    [12217] = { 1, { 12037, 1 }, { 4402, 1 }, { 2692, 1 }, spell = 15906 },   -- Dragonbreath Chili
    [12404] = { 1, { 12365, 1 }, spell = 16641 },   -- Dense Sharpening Stone
    [18262] = { 1, { 7076, 2 }, { 12365, 3 }, spell = 22757 },   -- Elemental Sharpening Stone (16 Dec 2026, Classic's recipe)
    [12643] = { 1, { 12365, 1 }, spell = 16640 },   -- Dense Weightstone
    [13442] = { 1, { 8846, 2 }, { 8925, 1 }, spell = 17552 },   -- Mighty Rage Potion
    [13444] = { 1, { 13463, 2 }, { 13467, 1 }, { 8925, 1 }, spell = 17580 },   -- Major Mana Potion
    [13445] = { 1, { 13423, 2 }, { 8838, 1 }, { 8925, 1 }, spell = 17554 },   -- Elixir of Greater Defense
    [13446] = { 1, { 8925, 1 }, { 3713, 3 }, { 13464, 1 }, spell = 1244436 },   -- Major Healing Potion
    [13447] = { 1, { 13463, 1 }, { 13466, 2 }, { 8925, 1 }, spell = 17555 },   -- Elixir of the Sages
    [13452] = { 1, { 13465, 2 }, { 13466, 2 }, { 8925, 1 }, spell = 17571 },   -- Elixir of the Mongoose
    [13453] = { 1, { 8846, 2 }, { 13466, 2 }, { 8925, 1 }, spell = 17557 },   -- Elixir of Brute Force
    [13454] = { 1, { 13463, 2 }, { 13465, 1 }, { 8925, 1 }, spell = 17573 },   -- Greater Arcane Elixir
    [13455] = { 1, { 13423, 3 }, { 10620, 1 }, { 8925, 1 }, spell = 17570 },   -- Greater Stoneshield Potion
    [13456] = { 1, { 7070, 1 }, { 13463, 1 }, { 8925, 1 }, spell = 17575 },   -- Greater Frost Protection Potion
    [13457] = { 1, { 7068, 1 }, { 13463, 1 }, { 8925, 1 }, spell = 17574 },   -- Greater Fire Protection Potion
    [13458] = { 1, { 7067, 1 }, { 13463, 1 }, { 8925, 1 }, spell = 17576 },   -- Greater Nature Protection Potion
    [13459] = { 1, { 3824, 1 }, { 13463, 1 }, { 8925, 1 }, spell = 17578 },   -- Greater Shadow Protection Potion
    [13461] = { 1, { 11176, 1 }, { 13463, 1 }, { 8925, 1 }, spell = 17577 },   -- Greater Arcane Protection Potion
    [13510] = { 1, { 8846, 20 }, { 13423, 6 }, { 13468, 1 }, { 8925, 1 }, spell = 17635 },   -- Flask of the Titans
    [13511] = { 1, { 13463, 20 }, { 13467, 6 }, { 13468, 1 }, { 8925, 1 }, spell = 17636 },   -- Flask of Distilled Wisdom
    [13512] = { 1, { 13463, 20 }, { 13465, 6 }, { 13468, 1 }, { 8925, 1 }, spell = 17637 },   -- Flask of Supreme Power
    -- the Natural flasks (Forever; Wowhead and other databases, 27 Dec 2026). Death Lotus
    -- 248822, Demonsage 248821, Marefoil 248823
    [274273] = { 1, { 248822, 1 }, { 248821, 12 }, { 13464, 9 }, { 18256, 1 }, spell = 1293559 },   -- Flask of Natural Accuracy
    [274274] = { 1, { 248822, 1 }, { 248821, 18 }, { 13465, 6 }, { 18256, 1 }, spell = 1293560 },   -- Flask of Natural Aggression
    [274275] = { 1, { 248822, 1 }, { 248823, 12 }, { 13463, 9 }, { 18256, 1 }, spell = 1293561 },   -- Flask of Natural Precision
    [274276] = { 1, { 248822, 1 }, { 248823, 18 }, { 13467, 6 }, { 18256, 1 }, spell = 1293562 },   -- Flask of Natural Swiftness
    [13513] = { 1, { 13467, 20 }, { 13465, 6 }, { 13468, 1 }, { 8925, 1 }, spell = 17638 },   -- Flask of Chromatic Resistance
    [13928] = { 1, { 13755, 1 }, { 3713, 1 }, spell = 18240 },   -- Grilled Squid
    [13932] = { 1, { 13760, 1 }, spell = 18244 },   -- Poached Sunscale Salmon
    [13933] = { 1, { 13888, 1 }, { 159, 1 }, spell = 18245 },   -- Lobster Stew
    [13934] = { 1, { 13893, 1 }, { 2692, 1 }, { 3713, 1 }, spell = 18246 },   -- Mightfish Steak
    [13935] = { 1, { 13889, 1 }, { 3713, 1 }, spell = 18247 },   -- Baked Salmon
    [15993] = { 3, { 15994, 1 }, { 12359, 3 }, { 15992, 3 }, { 14047, 3 }, spell = 19790 },   -- Thorium Grenade
    [16005] = { 3, { 15994, 2 }, { 11371, 1 }, { 15992, 3 }, { 14047, 3 }, spell = 19799 },   -- Dark Iron Bomb
    [16023] = { 1, { 10561, 1 }, { 16000, 1 }, { 15994, 2 }, { 6037, 1 }, { 8170, 2 }, { 14047, 4 }, spell = 19814 },   -- Masterwork Target Dummy
    [18253] = { 1, { 10286, 1 }, { 13464, 4 }, { 13463, 4 }, { 18256, 1 }, spell = 22732 },   -- Major Rejuvenation Potion
    [18254] = { 1, { 18255, 1 }, { 3713, 1 }, spell = 22761 },   -- Runn Tum Tuber Surprise
    [18588] = { 1, { 10505, 1 }, { 4306, 1 }, { 260801, 1 }, spell = 23069 },   -- Ez-Thro Dynamite II
    [18641] = { 2, { 15992, 2 }, { 14047, 3 }, spell = 23070 },   -- Dense Dynamite
    [20452] = { 1, { 20424, 1 }, { 3713, 1 }, spell = 24801 },   -- Smoked Desert Dumplings
    [20747] = { 1, { 11176, 1 }, { 8831, 1 }, { 8925, 1 }, spell = 25127 },   -- Lesser Mana Oil
    [20750] = { 1, { 16204, 3 }, { 4625, 2 }, { 8925, 1 }, spell = 25128 },   -- Wizard Oil
    [21546] = { 1, { 6371, 3 }, { 4625, 3 }, { 8925, 1 }, spell = 26277 },   -- Elixir of Holy Power
    [241650] = { 1, { 8925, 1 }, { 13466, 1 }, { 730, 1 }, spell = 1231583 },   -- Major Discolored Healing Potion
    [246948] = { 1, { 3819, 4 }, { 8846, 1 }, { 3372, 1 }, spell = 1244421 },   -- Distilled Firewater
    [247755] = { 1, { 765, 1 }, { 3371, 1 }, spell = 1245250 },   -- Elixir of Minor Force
    [249870] = { 1, { 8766, 1 }, { 13465, 2 }, spell = 1249962 },   -- Sage's Tea
    [249876] = { 1, { 8766, 1 }, { 3713, 4 }, { 8146, 1 }, spell = 1249968 },   -- Wicked Smoothie
    [250067] = { 1, { 12223, 3 }, { 3713, 2 }, spell = 1250144 },   -- Bat Hachee
    [250068] = { 1, { 3712, 3 }, { 3713, 3 }, spell = 1250145 },   -- Savory Turtle Stew
    [250069] = { 1, { 12203, 3 }, { 3713, 3 }, spell = 1250146 },   -- Flank au Poivre
    [250070] = { 1, { 3730, 3 }, { 3713, 3 }, spell = 1250147 },   -- Bear Bruscitti
    [250071] = { 1, { 5471, 3 }, { 3713, 4 }, spell = 1250148 },   -- Steaming Stag Steak
    [250072] = { 1, { 12202, 3 }, { 3713, 2 }, spell = 1250149 },   -- Swiftstrike Steak
    [250075] = { 1, { 12184, 3 }, { 3713, 4 }, spell = 1250152 },   -- Prehistoric Pulled Raptor
    [250081] = { 1, { 7974, 3 }, { 3713, 4 }, spell = 1250158 },   -- Clam Linguine
    [250328] = { 1, { 13463, 3 }, { 8846, 1 }, { 8925, 1 }, spell = 1250777 },   -- Elixir of Cunning
    [250329] = { 1, { 13464, 2 }, { 8838, 2 }, { 8925, 1 }, spell = 1250778 },   -- Elixir of the Phalanx
    [250333] = { 1, { 8836, 2 }, { 8831, 1 }, { 8925, 1 }, spell = 1250782 },   -- Greater Cleric's Elixir
    [250336] = { 1, { 13464, 3 }, { 13463, 1 }, { 8925, 1 }, spell = 1250785 },   -- Elixir of Wicked Regeneration
    [250337] = { 1, { 13463, 3 }, { 13465, 2 }, { 8925, 1 }, spell = 1250786 },   -- Elixir of the Owl
    [250338] = { 1, { 13463, 3 }, { 13464, 2 }, { 8925, 1 }, spell = 1250787 },   -- Elixir of Sages
    [250341] = { 1, { 8839, 2 }, { 8836, 1 }, { 8925, 1 }, spell = 1250790 },   -- Greater Mageblood Elixir
    [250343] = { 1, { 13464, 3 }, { 8838, 1 }, { 8925, 1 }, spell = 1250792 },   -- Elixir of Nature Power
    [250347] = { 1, { 8836, 2 }, { 8831, 2 }, { 8925, 1 }, spell = 1250796 },   -- Elixir of Greater Spirit
    [250348] = { 1, { 13463, 2 }, { 8846, 1 }, { 8925, 1 }, spell = 1250797 },   -- Elixir of the Whale
    [250350] = { 1, { 8846, 2 }, { 8845, 1 }, { 8925, 1 }, spell = 1250799 },   -- Elixir of Ferocity
    [250351] = { 1, { 8846, 2 }, { 8839, 1 }, { 8925, 1 }, spell = 1250800 },   -- Elixir of the Grizzly
    [250937] = { 1, { 13463, 2 }, { 13465, 1 }, { 8925, 1 }, spell = 1251734 },   -- Major Spellblasting Potion
    [250943] = { 1, { 13466, 2 }, { 8839, 2 }, { 8925, 1 }, spell = 1251740 },   -- Major Frenzy Potion
    [250949] = { 1, { 13463, 2 }, { 8838, 1 }, { 8925, 1 }, spell = 1251747 },   -- Major Mender's Potion
    [250950] = { 1, { 8846, 3 }, { 13466, 2 }, { 8925, 1 }, spell = 1251748 },   -- Potion of Venomous Blood
    [250951] = { 1, { 8845, 2 }, { 3369, 2 }, { 8925, 1 }, spell = 1251749 },   -- Caustic Smog Potion
    [250953] = { 1, { 13465, 2 }, { 4625, 2 }, { 8925, 1 }, spell = 1251751 },   -- Dragonfire Potion
    [250954] = { 1, { 4625, 2 }, { 3819, 2 }, { 8925, 1 }, spell = 1251752 },   -- Potion of Elemental Purging
    [250955] = { 1, { 8846, 2 }, { 13466, 2 }, { 18256, 1 }, spell = 1251753 },   -- Potion of Beast Slaying
    [260814] = { 1, { 15992, 2 }, { 14047, 3 }, { 260813, 1 }, spell = 1266927 },   -- SAF-T Clever Dynamite
    [260816] = { 1, { 15994, 1 }, { 12359, 3 }, { 15992, 3 }, { 14047, 3 }, { 260815, 1 }, spell = 1266929 },   -- EZ-Thro Thorium Grenade
    [260817] = { 1, { 15994, 2 }, { 11371, 1 }, { 15992, 3 }, { 14047, 3 }, { 260815, 1 }, spell = 1266930 },   -- EZ-Thro Dark Bomb
    [284869] = { 3, { 18631, 1 }, { 12359, 1 }, { 15992, 3 }, { 14047, 2 }, spell = 1317270 },   -- Unsanctified Grenade
    [286152] = { 1, { 13890, 1 }, { 3713, 1 }, spell = 1319313 },   -- Plated Armorfish
}

-- charges the game doesn't show on the item (the addon can't read them): uses per item
QPP.knownCharges = {
    [20750] = 5,   -- Wizard Oil: 5 charges of 30 minutes
    [20749] = 5,   -- Brilliant Wizard Oil: the same (Wowhead, 27 Dec 2026)
    -- not Blessed Wizard Oil (23123): Wowhead and other databases give it 1 charge of 1 hour
}

-- vials: sold by vendors (Empty, Leaded, Crystal and Imbued Vial)
QPP.vendorVials = { [3371] = true, [3372] = true, [8925] = true, [18256] = true }
