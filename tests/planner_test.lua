local T = ...
local ns = T.load({}, "Data.lua", "Planner.lua")
local Data, Planner = ns.Data, ns.Planner

local FULL = { might = { rank = 7, talent = 0 }, wisdom = { rank = 6, talent = 0 }, kings = { rank = 1, talent = 0 } }
local GREATER = { might = true, wisdom = true, kings = true }

local function Paladin(name, known, greater)
	return { name = name, known = known or FULL, greater = greater or GREATER }
end

local function Member(name, class, spec)
	return { name = name, class = class, list = Data.defaultBlessings[spec or class] }
end

local function Plan(paladins, members)
	return Planner.Blessings({ paladins = paladins, members = members, classes = Data.CLASSES, keys = Data.BLESSINGS })
end

-- What each member ends up with: a paladin's single replaces their class blessing.
local function Received(assign, singles, member)
	local got = {}
	for paladin, row in pairs(assign) do
		local key = singles[paladin][member.name] or row[member.class]
		if key then got[key] = (got[key] or 0) + 1 end
	end
	return got
end

local function CountSingles(singles)
	local n = 0
	for _, list in pairs(singles) do n = n + T.count(list) end
	return n
end

local function CheckAll(paladins, members)
	local assign, singles = Plan(paladins, members)
	for _, member in ipairs(members) do
		local got = Received(assign, singles, member)
		for i = 1, math.min(#paladins, #member.list) do
			assert(got[member.list[i]], member.name .. " misses " .. member.list[i])
		end
	end
	return assign, singles
end

T.test("4 druids, 2 paladins: two resto druids get Wisdom one by one", function()
	local members = {
		Member("Feral1", "DRUID", 11347), Member("Feral2", "DRUID", 11347),
		Member("Resto1", "DRUID", 11340), Member("Resto2", "DRUID", 11340),
	}
	local assign, singles = CheckAll({ Paladin("A"), Paladin("B") }, members)
	local might
	for _, name in ipairs({ "A", "B" }) do
		if assign[name].DRUID == "might" then might = name end
	end
	assert(might, "Greater Might on druids")
	T.eq(assign[might == "A" and "B" or "A"].DRUID, "kings", "other paladin")
	T.eq(singles[might].Resto1, "wisdom", "Resto1")
	T.eq(singles[might].Resto2, "wisdom", "Resto2")
	T.eq(CountSingles(singles), 2, "singles")
end)

T.test("3 paladins cover druids without singles", function()
	local members = { Member("Feral", "DRUID", 11347), Member("Resto", "DRUID", 11340) }
	local _, singles = CheckAll({ Paladin("A"), Paladin("B"), Paladin("C") }, members)
	T.eq(CountSingles(singles), 0, "singles")
end)

T.test("one paladin: majority gets the Greater, the rest a single", function()
	local members = {
		Member("Fury1", "WARRIOR", 11657), Member("Fury2", "WARRIOR", 11657), Member("Prot", "WARRIOR", 11670),
	}
	local assign, singles = CheckAll({ Paladin("A") }, members)
	T.eq(assign.A.WARRIOR, "might", "class")
	T.eq(singles.A.Prot, "kings", "tank")
	T.eq(CountSingles(singles), 1, "singles")
end)

T.test("a paladin keeps the same blessing across classes", function()
	local members = {
		Member("R", "ROGUE", 11573), Member("W", "WARRIOR", 11657), Member("H", "HUNTER", 11370),
	}
	local assign = CheckAll({ Paladin("A"), Paladin("B") }, members)
	T.eq(assign.A.ROGUE, assign.A.WARRIOR, "A")
	T.eq(assign.A.ROGUE, assign.A.HUNTER, "A")
end)

T.test("nobody is blessed with what is not on their list", function()
	local assign = CheckAll({ Paladin("A"), Paladin("B"), Paladin("C") }, { Member("M", "MAGE", 11594) })
	for _, row in pairs(assign) do
		assert(row.MAGE ~= "might", "Might on a mage")
	end
end)

T.test("a paladin without Kings is not given Kings", function()
	local noKings = { might = { rank = 7, talent = 0 }, wisdom = { rank = 6, talent = 0 } }
	local assign, singles = CheckAll({ Paladin("A", noKings), Paladin("B") }, { Member("M", "MAGE", 11594), Member("R", "ROGUE", 11573) })
	T.eq(assign.A.MAGE, "wisdom", "A on mages")
	T.eq(assign.B.MAGE, "kings", "B on mages")
	T.eq(assign.A.ROGUE, "might", "A on rogues")
	T.eq(CountSingles(singles), 0, "singles")
end)

T.test("nobody knows Kings: next blessing on the list is used", function()
	local noKings = { might = { rank = 7, talent = 0 }, wisdom = { rank = 6, talent = 0 } }
	local assign, singles = Plan({ Paladin("A", noKings) }, { Member("M", "MAGE", 11594) })
	T.eq(assign.A.MAGE, "wisdom", "mages")
	T.eq(CountSingles(singles), 0, "singles")
end)

T.test("without a Greater the class is still assigned, not listed as singles", function()
	local assign, singles = Plan({ Paladin("A", nil, {}) }, { Member("R1", "ROGUE", 11573), Member("R2", "ROGUE", 11573) })
	T.eq(assign.A.ROGUE, "might", "rogues")
	T.eq(CountSingles(singles), 0, "singles")
end)

T.test("the higher rank casts it", function()
	local low = { might = { rank = 5, talent = 0 }, kings = { rank = 1, talent = 0 } }
	local assign = Plan({ Paladin("A", low), Paladin("B") }, { Member("R", "ROGUE", 11573) })
	T.eq(assign.B.ROGUE, "might", "B")
	T.eq(assign.A.ROGUE, "kings", "A")
end)

T.test("no paladins, no members, an empty list", function()
	T.eq(next((Plan({}, { Member("R", "ROGUE") }))), nil, "no paladins")
	local assign = Plan({ Paladin("A") }, {})
	T.eq(next(assign.A), nil, "no members")
	assign = Plan({ Paladin("A") }, { { name = "X", class = "ROGUE", list = {} } })
	T.eq(next(assign.A), nil, "empty list")
end)

T.test("random raids with 1 to 8 paladins: everyone gets the top of their list", function()
	math.randomseed(7)
	local slowest = 0
	for round = 1, 160 do
		local paladins, members = {}, {}
		local count = (round - 1) % 8 + 1
		for i = 1, count do
			paladins[i] = Paladin("P" .. i)
			members[i] = Member("P" .. i, "PALADIN", Data.SPECS.PALADIN[math.random(3)])
		end
		for i = count + 1, 40 do
			local class = Data.CLASSES[math.random(9)]
			members[i] = Member("M" .. i, class, math.random(10) > 1 and Data.SPECS[class][math.random(3)] or nil)
		end
		local start = os.clock()
		local _, singles = CheckAll(paladins, members)
		slowest = math.max(slowest, os.clock() - start)
		if count >= 3 then T.eq(CountSingles(singles), 0, "singles with " .. count .. " paladins") end
	end
	assert(slowest < 0.5, "slowest plan took " .. slowest)
	print(("  slowest plan: %.0f ms"):format(slowest * 1000))
end)

local function AuraPaladin(name, spec, subgroup, known)
	return {
		name = name, subgroup = subgroup, list = Data.defaultAuras[spec],
		known = known or { devotion = 1, retribution = 1, concentration = 1, fire = 1, frost = 1 },
	}
end
local RAID = { shadow = true, frost = true, fire = true }

T.test("auras: spec default, none twice in a party, repeats across parties", function()
	local result = Planner.Auras({
		AuraPaladin("A", 11559, 1), AuraPaladin("B", 11559, 1), AuraPaladin("C", 11559, 2), AuraPaladin("D", 11486, 2),
	}, RAID)
	assert(result.A ~= result.B, "twice in party 1")
	T.eq(result.C, "retribution", "C")
	T.eq(result.D, "concentration", "D")
end)

T.test("auras: a resistance only once in the raid", function()
	local one = AuraPaladin("A", 11559, 1)
	local two = AuraPaladin("B", 11559, 2)
	one.list, two.list = { "fire", "devotion" }, { "fire", "devotion" }
	local result = Planner.Auras({ one, two }, RAID)
	T.eq(result.A, "fire", "A")
	T.eq(result.B, "devotion", "B")
end)

local function SealPaladin(name, spec, known)
	return { name = name, list = Data.defaultSeals[spec], known = known or { wisdom = true, light = true, crusader = true } }
end

T.test("seals: Crusader for ret, Wisdom for holy, no doubles", function()
	local result = Planner.Seals({ SealPaladin("Ret", 11559), SealPaladin("Holy", 11486) })
	T.eq(result.Ret, "crusader", "Ret")
	T.eq(result.Holy, "wisdom", "Holy")
	result = Planner.Seals({
		SealPaladin("A", 11486), SealPaladin("B", 11541), SealPaladin("C", 11559), SealPaladin("D", 11559), SealPaladin("E", 11486),
	})
	local seen = {}
	for _, key in pairs(result) do
		assert(not seen[key], key .. " twice")
		seen[key] = true
	end
	T.eq(T.count(result), 3, "assigned")
end)

T.test("seals: only what is known", function()
	local result = Planner.Seals({ SealPaladin("Low", 11486, { light = true }) })
	T.eq(result.Low, "light", "Low")
end)

T.test("known at level", function()
	local known, auras, seals = Data.KnownAtLevel(60)
	T.eq(known.might.rank, 6, "might at 60 without the book")
	T.eq(known.kings.rank, 1, "kings")
	T.eq(T.count(auras), 6, "auras")
	assert(seals.wisdom, "seal")
	known, auras, seals = Data.KnownAtLevel(18)
	T.eq(known.kings, nil, "kings at 18")
	T.eq(seals.wisdom, nil, "wisdom at 18")
	T.eq(Data.HasGreater("might", 52), true, "greater might")
	T.eq(Data.HasGreater("kings", 59), false, "greater kings")
	local function All() return true end
	T.eq(Data.SingleSpell("might", 60, All), 25291, "level 60")
	T.eq(Data.SingleSpell("might", 41, All), 19837, "level 41")
	T.eq(Data.SingleSpell("might", 1, All), 19740, "level 1")
end)

T.test("default lists: every spec has one, and Might first only for those who hit in melee", function()
	local mightFirst = {}
	for class, specs in pairs(Data.SPECS) do
		assert(#Data.defaultBlessings[class] >= 2, class)
		for _, spec in ipairs(specs) do
			local list = Data.defaultBlessings[spec]
			assert(list and #list >= 2, Data.specNames[spec])
			if list[1] == "might" then
				mightFirst[#mightFirst + 1] = class .. " " .. Data.specNames[spec]
			end
		end
	end
	table.sort(mightFirst)
	T.eq(table.concat(mightFirst, ", "), "PALADIN Retribution, ROGUE Assassination, ROGUE Combat, ROGUE Subtlety, WARRIOR Arms, WARRIOR Fury")
	for _, healer in ipairs({ 11608, 11615, 11340, 11486, 11362 }) do
		T.eq(Data.defaultBlessings[healer][1], "wisdom", Data.specNames[healer])
	end
end)
