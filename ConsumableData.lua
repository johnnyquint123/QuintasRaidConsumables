-- Quinta's Raid Consumables
-- Ready-made raid consumables, by category. Item IDs are the classic ones; the
-- window checks each against the game and marks any that Forever doesn't have.
-- section = the key of the matching section in the window (one per category, same names)
-- { itemID, name, suggested amount, buff duration in minutes }
-- Items with a duration are counted by raid time (raid time / duration, rounded up);
-- items without one (potions, runes, explosives, reagents) use the fixed amount.
-- Durations are the classic ones; the pack learns the real Forever duration when you
-- use the item out of combat, and uses that instead.

local _, QPP = ...

QPP.consumablePresets = {
    { category = "Flasks", section = "flasks", items = {
        { 13510, "Flask of the Titans", 2, 120 },
        { 13511, "Flask of Distilled Wisdom", 2, 120 },
        { 13512, "Flask of Supreme Power", 2, 120 },
        { 13513, "Flask of Chromatic Resistance", 1, 120 },
    } },
    { category = "Elixirs", section = "elixirs", items = {
        { 13452, "Elixir of the Mongoose", 5, 60 },
        { 9206,  "Elixir of Giants", 5, 60 },
        { 13445, "Elixir of Superior Defense", 5, 60 },
        { 3825,  "Elixir of Fortitude", 5, 60 },
        { 9088,  "Gift of Arthas", 5, 30 },
        { 13454, "Greater Arcane Elixir", 5, 30 },
        { 13447, "Elixir of the Sages", 5, 60 },
        { 9187,  "Elixir of Greater Agility", 5, 60 },
        { 20007, "Mageblood Potion", 5, 60 },
        { 20004, "Major Troll's Blood Potion", 5, 60 },
    } },
    { category = "Potions", section = "potions", items = {
        { 13444, "Major Mana Potion", 10 },
        { 13446, "Major Healing Potion", 10 },
        { 13455, "Greater Stoneshield Potion", 5 },
        { 5634,  "Free Action Potion", 3 },
        { 20008, "Living Action Potion", 2 },
        { 3387,  "Limited Invulnerability Potion", 3 },
        { 9030,  "Restorative Potion", 3 },
        { 18253, "Major Rejuvenation Potion", 3 },
        { 12662, "Demonic Rune", 5 },
        { 20520, "Dark Rune", 5 },
    } },
    { category = "Protection potions", section = "protection", items = {
        { 13457, "Greater Fire Protection Potion", 5, 60 },
        { 13459, "Greater Shadow Protection Potion", 5, 60 },
        { 13458, "Greater Nature Protection Potion", 5, 60 },
        { 13456, "Greater Frost Protection Potion", 5, 60 },
        { 13461, "Greater Arcane Protection Potion", 3, 60 },
        { 13460, "Greater Holy Protection Potion", 3, 60 },
    } },
    { category = "Food and drink", section = "food", items = {
        { 21023, "Dirge's Kickin' Chimaerok Chops", 10, 15 },
        { 20452, "Smoked Desert Dumplings", 10, 15 },
        { 13931, "Nightfin Soup", 10, 10 },
        { 13928, "Grilled Squid", 10, 10 },
        { 18254, "Runn Tum Tuber Surprise", 10, 10 },
        { 13935, "Baked Salmon", 10, 15 },
        { 21217, "Sagefish Delight", 10, 15 },
        { 13813, "Blessed Sunfruit Juice", 10, 10 },
        { 18300, "Hyjal Nectar", 20 },
        { 8766,  "Morning Glory Dew", 20 },
        { 21151, "Rumsey Rum Black Label", 5, 15 },
    } },
    { category = "Weapon buffs", section = "weapon", items = {
        { 12404, "Dense Sharpening Stone", 10, 30 },
        { 18262, "Elemental Sharpening Stone", 5, 30 },
        { 23122, "Consecrated Sharpening Stone", 5, 60 },
        { 12643, "Dense Weightstone", 10, 30 },
        { 20749, "Brilliant Wizard Oil", 3, 30 },
        { 20748, "Brilliant Mana Oil", 3, 30 },
        { 23123, "Blessed Wizard Oil", 3, 60 },
    } },
    { category = "Zanza and Blasted Lands", section = "zanza", items = {
        { 20079, "Spirit of Zanza", 2, 120 },
        { 20081, "Swiftness of Zanza", 2, 120 },
        { 20080, "Sheen of Zanza", 2, 120 },
        { 8410,  "R.O.I.D.S.", 3, 60 },
        { 8412,  "Ground Scorpok Assay", 3, 60 },
        { 8411,  "Lung Juice Cocktail", 3, 60 },
        { 8423,  "Cerebral Cortex Compound", 3, 60 },
        { 8424,  "Gizzard Gum", 3, 60 },
    } },
    { category = "Juju and other buffs", section = "juju", items = {
        { 12451, "Juju Power", 5, 30 },
        { 12460, "Juju Might", 5, 10 },
        { 12455, "Juju Ember", 5, 10 },
        { 12457, "Juju Chill", 5, 10 },
        { 12820, "Winterfall Firewater", 5, 20 },
    } },
    { category = "Engineering", section = "engineering", items = {
        { 10646, "Goblin Sapper Charge", 10 },
        { 18641, "Dense Dynamite", 20 },
        { 15993, "Thorium Grenade", 10 },
    } },
    { category = "Paladin reagents", section = "reagents", items = {
        { 21177, "Symbol of Kings", 100 },
        { 17033, "Symbol of Divinity", 2 },
    } },
}
