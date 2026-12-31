local _, ns = ...

-- Spells, classes, talent trees and the default lists. No game calls here.
local Data = {}
ns.Data = Data

-- The order PallyPower uses in its messages.
Data.CLASSES = { "WARRIOR", "ROGUE", "PRIEST", "DRUID", "PALADIN", "HUNTER", "MAGE", "WARLOCK", "SHAMAN" }
Data.CLASS_SHORT = {
	WARRIOR = "War", ROGUE = "Rog", PRIEST = "Pri", DRUID = "Dru", PALADIN = "Pal",
	HUNTER = "Hun", MAGE = "Mag", WARLOCK = "Lock", SHAMAN = "Sha",
}

-- Blessings ----------------------------------------------------------------

Data.BLESSINGS = { "might", "wisdom", "kings" }

-- ranks and greater: { spell ID, level it is learned at }, lowest first.
Data.blessings = {
	might = {
		label = "Might",
		ranks = { { 19740, 4 }, { 19834, 12 }, { 19835, 22 }, { 19836, 32 }, { 19837, 42 }, { 19838, 52 }, { 25291, 60 } },
		greater = { { 25782, 52 }, { 25916, 60 } },
	},
	wisdom = {
		label = "Wisdom",
		ranks = { { 19742, 14 }, { 19850, 24 }, { 19852, 34 }, { 19853, 44 }, { 19854, 54 }, { 25290, 60 } },
		greater = { { 25894, 54 }, { 25918, 60 } },
	},
	kings = {
		label = "Kings",
		ranks = { { 20217, 20 } },
		greater = { { 25898, 60 } },
	},
}

Data.BLESSING_DURATION = 3600
Data.SYMBOL_OF_KINGS = 21177

-- A blessing can be cast on a target at most this many levels below the rank's own level.
Data.RANK_LEVEL_GAP = 10

-- The campfire buff, and its features that give a weaker version of a blessing. They don't stack with it.
Data.CAMP_BENEFITS = 1229741
Data.campFeatures = {
	might = { name = "Lodestone", item = 279960 },
	wisdom = { name = "Mana Well", item = 279956 },
	kings = { name = "Fish Bowl", item = 279967 },
}

-- Auras --------------------------------------------------------------------

Data.AURAS = { "devotion", "retribution", "concentration", "shadow", "frost", "fire" }
Data.auras = {
	devotion = { label = "Devotion", ranks = { 465, 10290, 643, 10291, 1032, 10292, 10293 }, level = 1 },
	retribution = { label = "Retribution", ranks = { 7294, 10298, 10299, 10300, 10301 }, level = 16 },
	concentration = { label = "Concentration", ranks = { 19746 }, level = 22 },
	-- Resistance auras reach the whole raid, the others only the party.
	shadow = { label = "Shadow Resistance", ranks = { 19876, 19895, 19896 }, level = 28, raid = true },
	frost = { label = "Frost Resistance", ranks = { 19888, 19897, 19898 }, level = 32, raid = true },
	fire = { label = "Fire Resistance", ranks = { 19891, 19899, 19900 }, level = 36, raid = true },
}

-- Seals, meaning the judgement a paladin keeps on the boss -------------------

Data.SEALS = { "wisdom", "light", "crusader", "justice" }
Data.seals = {
	wisdom = { label = "Wisdom", ranks = { 20166, 20356, 20357 }, level = 38, debuff = 20355 },
	light = { label = "Light", ranks = { 20165, 20347, 20348, 20349 }, level = 30, debuff = 20346 },
	crusader = { label = "Crusader", full = "the Crusader", ranks = { 21082, 20162, 20305, 20306, 20307, 20308 }, level = 6, debuff = 20303 },
	justice = { label = "Justice", ranks = { 20164 }, level = 22 },
}

-- Talent specs --------------------------------------------------------------

-- The numbers are the game's own IDs for the talent trees, the same in every language.
Data.SPECS = {
	WARRIOR = { 11650, 11657, 11670 },
	ROGUE = { 11580, 11573, 11572 },
	PRIEST = { 11608, 11615, 11622 },
	DRUID = { 11328, 11347, 11340 },
	PALADIN = { 11486, 11541, 11559 },
	HUNTER = { 11372, 11371, 11370 },
	MAGE = { 11582, 11594, 11601 },
	WARLOCK = { 11629, 11636, 11637 },
	SHAMAN = { 11326, 11363, 11362 },
}
Data.specNames = {
	[11650] = "Arms", [11657] = "Fury", [11670] = "Protection",
	[11580] = "Assassination", [11573] = "Combat", [11572] = "Subtlety",
	[11608] = "Discipline", [11615] = "Holy", [11622] = "Shadow",
	[11328] = "Balance", [11347] = "Feral", [11340] = "Restoration",
	[11486] = "Holy", [11541] = "Protection", [11559] = "Retribution",
	[11372] = "Beast Mastery", [11371] = "Marksmanship", [11370] = "Survival",
	[11582] = "Arcane", [11594] = "Fire", [11601] = "Frost",
	[11629] = "Affliction", [11636] = "Demonology", [11637] = "Destruction",
	[11326] = "Elemental", [11363] = "Enhancement", [11362] = "Restoration",
}
Data.specClass = {}
for class, specs in pairs(Data.SPECS) do
	for _, spec in ipairs(specs) do
		Data.specClass[spec] = class
	end
end

-- Default lists, best first. A class name is the list for a player whose spec is not known.
-- Might is melee attack power only, so it does nothing for shots or spells. Healers run dry in long
-- fights and get more mana from Wisdom than from the Intellect and Spirit of Kings. Damage casters gain
-- more from Kings. How each was compared is in the README.
local MELEE = { "might", "kings" }
local CASTER = { "kings", "wisdom" }
local HEALER = { "wisdom", "kings" }
local SHOOTER = { "kings", "wisdom", "might" }
local ANY = { "kings", "wisdom", "might" }

Data.defaultBlessings = {
	[11650] = MELEE, [11657] = MELEE, [11670] = { "kings", "might" }, WARRIOR = MELEE,
	[11580] = MELEE, [11573] = MELEE, [11572] = MELEE, ROGUE = MELEE,
	[11608] = HEALER, [11615] = HEALER, [11622] = CASTER, PRIEST = CASTER,
	[11328] = CASTER, [11347] = { "kings", "might", "wisdom" }, [11340] = HEALER, DRUID = ANY,
	[11486] = HEALER, [11541] = { "kings", "might", "wisdom" }, [11559] = { "might", "kings", "wisdom" }, PALADIN = ANY,
	[11372] = SHOOTER, [11371] = SHOOTER, [11370] = { "kings", "might", "wisdom" }, HUNTER = SHOOTER,
	[11582] = CASTER, [11594] = CASTER, [11601] = CASTER, MAGE = CASTER,
	[11629] = CASTER, [11636] = CASTER, [11637] = CASTER, WARLOCK = CASTER,
	[11326] = CASTER, [11363] = { "kings", "might", "wisdom" }, [11362] = HEALER, SHAMAN = ANY,
}
Data.defaultAuras = {
	[11486] = { "concentration", "devotion", "retribution" },
	[11541] = { "devotion", "retribution", "concentration" },
	[11559] = { "retribution", "devotion", "concentration" },
	PALADIN = { "devotion", "retribution", "concentration" },
}
Data.defaultSeals = {
	[11486] = { "wisdom", "light" },
	[11541] = { "wisdom", "light" },
	[11559] = { "crusader", "wisdom", "light" },
	PALADIN = { "wisdom", "light" },
}

-- Lookups --------------------------------------------------------------------

Data.blessingBySpell, Data.auraBySpell = {}, {}
for key, def in pairs(Data.blessings) do
	for rank, entry in ipairs(def.ranks) do
		Data.blessingBySpell[entry[1]] = { key = key, rank = rank, greater = false }
	end
	for rank, entry in ipairs(def.greater) do
		Data.blessingBySpell[entry[1]] = { key = key, rank = rank, greater = true, level = entry[2] }
	end
end
for key, def in pairs(Data.auras) do
	for _, spell in ipairs(def.ranks) do
		Data.auraBySpell[spell] = key
	end
end

-- What a paladin of this level can be expected to know, for one who has not told us.
function Data.KnownAtLevel(level)
	local known, auras, seals = {}, {}, {}
	for key, def in pairs(Data.blessings) do
		for rank, entry in ipairs(def.ranks) do
			-- Rank at 60 comes from a book, so it is not assumed.
			if level >= entry[2] and (entry[2] < 60 or rank == 1) then
				known[key] = { rank = rank, talent = 0 }
			end
		end
	end
	for key, def in pairs(Data.auras) do
		if level >= def.level then
			auras[key] = { rank = 1, talent = 0 }
		end
	end
	for key, def in pairs(Data.seals) do
		if level >= def.level then
			seals[key] = true
		end
	end
	return known, auras, seals
end

-- Whether a paladin of this level has the Greater version of a blessing they know.
function Data.HasGreater(key, level)
	return level >= Data.blessings[key].greater[1][2]
end

-- Whether a Greater Blessing can be cast on a target of this level.
function Data.GreaterFits(spell, targetLevel)
	return targetLevel <= 0 or targetLevel >= Data.blessingBySpell[spell].level - Data.RANK_LEVEL_GAP
end

-- The best rank of a blessing for a target of this level. "knows" says whether a spell is known.
function Data.SingleSpell(key, targetLevel, knows)
	local ranks = Data.blessings[key].ranks
	for i = #ranks, 1, -1 do
		local spell, level = ranks[i][1], ranks[i][2]
		if knows(spell) and (targetLevel <= 0 or targetLevel >= level - Data.RANK_LEVEL_GAP) then
			return spell
		end
	end
end
