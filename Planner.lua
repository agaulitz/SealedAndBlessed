local _, ns = ...

-- Auto-assign. Plain Lua without game calls, so it can be tested outside the game.
local Planner = {}
ns.Planner = Planner

local UNASSIGNED = 10

local function SortedByName(list)
	local sorted = {}
	for i, entry in ipairs(list) do
		sorted[i] = entry
	end
	table.sort(sorted, function(a, b)
		return a.name < b.name
	end)
	return sorted
end

-- Blessings -----------------------------------------------------------------

-- The blessings a member gets: the best of their list that the paladins can cast together, each
-- paladin one. Taking the list in order and re-seating paladins where needed gives the best set.
local function Reachable(list, paladins)
	local holder = {} -- paladin index -> key
	local wanted = {}

	local function Seat(key, tried)
		for i, paladin in ipairs(paladins) do
			if paladin.known[key] and not tried[i] then
				tried[i] = true
				if not holder[i] or Seat(holder[i], tried) then
					holder[i] = key
					return true
				end
			end
		end
		return false
	end

	for _, key in ipairs(list) do
		if #wanted == #paladins then
			break
		end
		if Seat(key, {}) then
			wanted[#wanted + 1] = key
		end
	end
	return wanted
end

-- A member's list with what the campfire already gives them moved to the end.
function Planner.CampOrder(list, covered)
	local order = {}
	for _, last in ipairs({ false, true }) do
		for _, key in ipairs(list) do
			if (covered[key] or false) == last then
				order[#order + 1] = key
			end
		end
	end
	return order
end

-- Who gives each wanted blessing when the class row is "row" (paladin index -> key). Returns the
-- number of single blessings needed, how good the ranks are, and paladin index -> key.
local function Serve(wanted, row, paladins, strength)
	local used, current = {}, {}
	local best, bestScore, bestGivers

	local function Step(index, singles, score)
		if best and (singles > best or (singles == best and index > #wanted and score <= bestScore)) then
			return
		end
		if index > #wanted then
			best, bestScore, bestGivers = singles, score, {}
			for i, key in pairs(current) do
				bestGivers[i] = key
			end
			return
		end
		local key = wanted[index]
		for pass = 1, 2 do -- paladins whose class blessing this is come first
			for i, paladin in ipairs(paladins) do
				local viaRow = row[i] == key
				if not used[i] and paladin.known[key] and viaRow == (pass == 1) then
					used[i], current[i] = true, key
					-- A single from a paladin with no blessing on the class at all is as good as another.
					Step(index + 1, singles + (viaRow and 0 or 1), score + strength[i][key])
					used[i], current[i] = nil, nil
				end
			end
		end
	end

	Step(1, 0, 0)
	return best or #wanted, bestScore or 0, bestGivers or {}
end

-- Every way to put different blessings on the class, one per paladin at most.
local function EachRow(paladins, keys, visit)
	local row, taken = {}, {}
	local function Step(k)
		if k > #keys then
			visit(row)
			return
		end
		Step(k + 1)
		for i, paladin in ipairs(paladins) do
			if not taken[i] and paladin.known[keys[k]] then
				taken[i], row[i] = true, keys[k]
				Step(k + 1)
				taken[i], row[i] = nil, nil
			end
		end
	end
	Step(1)
end

-- input.paladins: { name, known = { key = { rank, talent } }, greater = { key = true } }
-- input.members: { name, class, list = { key, ... } }
-- input.classes, input.keys: the orders to use
-- Returns assign[paladin][class] = key and singles[paladin][player] = key.
function Planner.Blessings(input)
	local paladins = SortedByName(input.paladins)
	local assign, singles = {}, {}
	for _, paladin in ipairs(paladins) do
		assign[paladin.name], singles[paladin.name] = {}, {}
	end
	if #paladins == 0 then
		return assign, singles
	end

	-- Strength of a paladin's blessing compared to the best one here, 0 to 1.
	local best = {}
	local function Value(known)
		return known.rank + (known.talent or 0) / 10
	end
	for _, paladin in ipairs(paladins) do
		for key, known in pairs(paladin.known) do
			best[key] = math.max(best[key] or 0.1, Value(known))
		end
	end
	local strength = {}
	for i, paladin in ipairs(paladins) do
		strength[i] = {}
		for key, known in pairs(paladin.known) do
			strength[i][key] = Value(known) / best[key]
		end
	end

	-- Members per class, those who want the same counted together.
	local groups = {}
	for _, member in ipairs(SortedByName(input.members)) do
		local wanted = Reachable(member.list, paladins)
		local class = groups[member.class] or { count = 0 }
		groups[member.class] = class
		class.count = class.count + 1
		local id = table.concat(wanted, ",")
		local group = class[id]
		if not group then
			group = { wanted = wanted, members = {} }
			class[id] = group
			class[#class + 1] = group
		end
		group.members[#group.members + 1] = member.name
	end

	-- First the rows that need the fewest singles, per class.
	local options = {}
	for _, class in ipairs(input.classes) do
		local groupsOfClass = groups[class]
		if groupsOfClass then
			local bestCost, rows = nil, {}
			EachRow(paladins, input.keys, function(row)
				local cost, score, size = 0, 0, 0
				for i, key in pairs(row) do
					size = size + 1
					-- Without the Greater version the class blessing is cast player by player. A little
					-- under that count, so it wins from listing the whole class as singles.
					if not paladins[i].greater[key] then
						cost = cost + groupsOfClass.count - 0.5
					end
				end
				for _, group in ipairs(groupsOfClass) do
					local count, strong = Serve(group.wanted, row, paladins, strength)
					cost = cost + count * #group.members
					score = score + strong * #group.members / groupsOfClass.count
				end
				if not bestCost or cost < bestCost then
					bestCost, rows = cost, {}
				end
				if cost == bestCost then
					local copy = {}
					for i, key in pairs(row) do
						copy[i] = key
					end
					rows[#rows + 1] = { row = copy, score = score, size = size }
				end
			end)
			options[class] = rows
		end
	end

	-- Then, among equals: the strongest ranks, fewest casts, and the blessing the paladin already
	-- has on other classes. The second round knows every class's choice.
	local chosen = {}
	for _ = 1, 2 do
		for _, class in ipairs(input.classes) do
			if options[class] then
				local held = {}
				for other, row in pairs(chosen) do
					if other ~= class then
						for i, key in pairs(row) do
							held[i] = held[i] or {}
							held[i][key] = (held[i][key] or 0) + groups[other].count
						end
					end
				end
				local bestRow, bestScore
				for _, option in ipairs(options[class]) do
					local score = option.score * 100 - option.size
					for i, key in pairs(option.row) do
						score = score + (held[i] and held[i][key] or 0) / 100
						for position, other in ipairs(input.order or input.keys) do
							if other == key then
								score = score - position / 10000
							end
						end
					end
					if not bestScore or score > bestScore + 1e-9 then
						bestRow, bestScore = option.row, score
					end
				end
				chosen[class] = bestRow
			end
		end
	end

	for class, row in pairs(chosen) do
		for i, key in pairs(row) do
			assign[paladins[i].name][class] = key
		end
		for _, group in ipairs(groups[class]) do
			local _, _, givers = Serve(group.wanted, row, paladins, strength)
			for i, key in pairs(givers) do
				if row[i] ~= key then
					for _, name in ipairs(group.members) do
						singles[paladins[i].name][name] = key
					end
				end
			end
		end
	end
	return assign, singles
end

-- Auras and seals -----------------------------------------------------------

-- Gives each paladin one key from their list, none twice, with the lowest total place in the lists.
-- paladins: { name, list }. Returns name -> key.
local function Distribute(paladins, taken)
	local current, best, bestCost = {}, {}, nil
	local used = {}
	for key in pairs(taken) do
		used[key] = true
	end

	local function Step(index, cost)
		if bestCost and cost >= bestCost then
			return
		end
		local paladin = paladins[index]
		if not paladin then
			bestCost, best = cost, {}
			for name, key in pairs(current) do
				best[name] = key
			end
			return
		end
		for place, key in ipairs(paladin.list) do
			if not used[key] then
				used[key], current[paladin.name] = true, key
				Step(index + 1, cost + place - 1)
				used[key], current[paladin.name] = nil, nil
			end
		end
		Step(index + 1, cost + UNASSIGNED)
	end

	Step(1, 0)
	return best
end

local function KnownOnly(list, known)
	local out = {}
	for _, key in ipairs(list) do
		if known[key] then
			out[#out + 1] = key
		end
	end
	return out
end

-- paladins: { name, subgroup, list, known }. raidWide: key -> true for auras that reach the raid.
function Planner.Auras(paladins, raidWide)
	local bySubgroup, order = {}, {}
	for _, paladin in ipairs(SortedByName(paladins)) do
		local group = paladin.subgroup or 1
		if not bySubgroup[group] then
			bySubgroup[group] = {}
			order[#order + 1] = group
		end
		table.insert(bySubgroup[group], { name = paladin.name, list = KnownOnly(paladin.list, paladin.known) })
	end
	table.sort(order)

	local result, taken = {}, {}
	for _, group in ipairs(order) do
		for name, key in pairs(Distribute(bySubgroup[group], taken)) do
			result[name] = key
			if raidWide[key] then
				taken[key] = true
			end
		end
	end
	return result
end

-- paladins: { name, list, known }. One of each on the boss; paladins left over get none.
function Planner.Seals(paladins)
	local list = {}
	for _, paladin in ipairs(SortedByName(paladins)) do
		list[#list + 1] = { name = paladin.name, list = KnownOnly(paladin.list, paladin.known) }
	end
	return Distribute(list, {})
end
