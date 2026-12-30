local _, ns = ...

-- Finds out every member's talent spec. In this order: what you set by hand, what the player's own
-- addon says (Sealed & Blessed, or LibSpecialization in BigWigs and others), and inspecting their talents.
local Inspect = {}
ns.Inspect = Inspect

local Data = ns.Data
local Readable = ns.Readable

local TICK = 1.5 -- seconds between looking for someone to inspect
local TIMEOUT = 4 -- seconds to wait for the answer
local RETRY = 45 -- seconds before the same player is tried again
local OLD = 30 * 60 -- seconds until a spec is looked at again
local FORGET = 30 * 86400 -- seconds until a saved spec is dropped

-- name -> { spec, points = { n, n, n }, source, time }. time is time() so it can be saved.
local specs = {}
local tried = {} -- name -> GetTime() of the last attempt
local pending -- { name, guid, at }
local ticker

local SOURCE_TEXT = {
	manual = "set by you",
	own = "your talents",
	addon = "from their addon",
	inspect = "inspected",
}

local function Overrides()
	return ns.db.overrides
end

-- Returns the spec ID or nil, and the source.
function Inspect:SpecOf(member)
	local manual = Overrides()[member.name]
	if manual and Data.specClass[manual] == member.class then
		return manual, "manual"
	end
	local entry = specs[member.name]
	if entry and Data.specClass[entry.spec] == member.class then
		return entry.spec, entry.source, entry
	end
end

-- "Restoration (8/0/43)", or "Druid ?" while unknown.
function Inspect:Describe(member)
	local spec, source, entry = self:SpecOf(member)
	if not spec then
		return "spec unknown", nil
	end
	local text = Data.specNames[spec]
	if entry and entry.points then
		text = text .. (" (%s)"):format(table.concat(entry.points, "/"))
	end
	return text, SOURCE_TEXT[source]
end

function Inspect:SetOverride(name, spec)
	Overrides()[name] = spec
	ns.QueueUpdate()
end

local function Save(name, spec, points, source)
	local entry = { spec = spec, points = points, source = source, time = time() }
	local before = specs[name]
	specs[name] = entry
	ns.db.specs[name] = entry
	if not before or before.spec ~= spec then
		ns.QueueUpdate()
	end
end

-- What a player's own addon says. Their word is newer than anything inspected.
function Inspect:Told(name, spec)
	local member = ns.Roster.byName[name]
	if member and not member.isMe and Data.specClass[spec] == member.class then
		local before = specs[name]
		Save(name, spec, before and before.spec == spec and before.points or nil, "addon")
	end
end

-- Reading talents -----------------------------------------------------------------------

-- Points per tree for a talent config: { n, n, n } in the order of Data.SPECS, or nil if the game
-- has no data. -1 is the inspected player.
function Inspect.ReadPoints(configID, class)
	local trees = Data.SPECS[class]
	if not configID or not trees then
		return nil
	end
	local spent, total = {}, 0
	local ok, infos = pcall(C_Traits.GetGroupCurrencyInfo, configID, trees)
	if ok and type(infos) == "table" then
		for _, info in ipairs(infos) do
			local currency = info.currencyInfos and info.currencyInfos[1]
			if currency and Readable(currency.spent) then
				spent[info.traitNodeGroupID] = currency.spent
				total = total + currency.spent
			end
		end
	end

	if total == 0 then
		-- Add up the ranks of every talent instead.
		local fine, config = pcall(C_Traits.GetConfigInfo, configID)
		local treeID = fine and config and config.treeIDs and config.treeIDs[1]
		if not treeID then
			return nil
		end
		for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
			local node = C_Traits.GetNodeInfo(configID, nodeID)
			local ranks = node and (node.ranksPurchased or node.currentRank)
			if Readable(ranks) and ranks > 0 then
				for _, groupID in ipairs(node.groupIDs or {}) do
					if Data.specClass[groupID] == class then
						spent[groupID] = (spent[groupID] or 0) + ranks
						total = total + ranks
						break
					end
				end
			end
		end
	end

	if total == 0 then
		return nil
	end
	local points = {}
	for i, tree in ipairs(trees) do
		points[i] = spent[tree] or 0
	end
	return points
end

-- The tree with the most points. The first one wins a tie.
function Inspect.SpecFromPoints(points, class)
	local best = 1
	for i = 2, #points do
		if points[i] > points[best] then
			best = i
		end
	end
	return Data.SPECS[class][best]
end

local function ReadOwn()
	local member = ns.Roster.byName[ns.me]
	if not member then
		return
	end
	local points = Inspect.ReadPoints(C_ClassTalents.GetActiveConfigID(), member.class)
	if points then
		local spec = Inspect.SpecFromPoints(points, member.class)
		local before = specs[ns.me]
		Save(ns.me, spec, points, "own")
		if not before or before.spec ~= spec then
			ns.Sync:SendHelloSoon()
		end
	end
end

-- Inspecting others -----------------------------------------------------------------------

local function UserIsInspecting()
	return InspectFrame and InspectFrame:IsShown()
end

local function Finish()
	if pending and not UserIsInspecting() then
		ClearInspectPlayer()
	end
	pending = nil
end

local function ReadInspected(guid, attempt)
	local member = ns.Roster.byGuid[guid]
	if not member or member.isMe then
		return
	end
	local points = Inspect.ReadPoints(Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID, member.class)
	if points then
		Save(member.name, Inspect.SpecFromPoints(points, member.class), points, "inspect")
	elseif attempt == 1 and pending and pending.guid == guid then
		-- The talents can arrive a moment after the event.
		C_Timer.After(0.8, function()
			if pending and pending.guid == guid then
				ReadInspected(guid, 2)
			end
		end)
		return
	end
	if pending and pending.guid == guid then
		Finish()
	end
end

-- Who to look at next: someone unknown first, then the one looked at longest ago.
local function PickTarget()
	local now, clock = GetTime(), time()
	local best, bestTime
	for _, member in ipairs(ns.Roster.members) do
		if not member.isMe and member.guid and member.online and not member.dead then
			local entry = specs[member.name]
			local seen = entry and entry.time or 0
			local due = clock - seen > OLD and (not tried[member.name] or now - tried[member.name] > RETRY)
			if due and (not best or seen < bestTime)
				and ns.Yes(UnitIsVisible(member.unit)) and ns.Yes(CanInspect(member.unit)) then
				best, bestTime = member, seen
			end
		end
	end
	return best
end

local function AnyoneDue()
	local clock = time()
	for _, member in ipairs(ns.Roster.members) do
		local entry = specs[member.name]
		if not member.isMe and (not entry or clock - entry.time > OLD) then
			return true
		end
	end
	return false
end

local function Tick()
	if pending and GetTime() - pending.at > TIMEOUT then
		Finish()
	end
	if not pending and not InCombatLockdown() and not UserIsInspecting() then
		local member = PickTarget()
		if member then
			tried[member.name] = GetTime()
			pending = { name = member.name, guid = member.guid, at = GetTime() }
			NotifyInspect(member.unit)
			return
		end
	end
	if not pending and not AnyoneDue() then
		ticker:Cancel()
		ticker = nil
	end
end

-- Starts looking again if anybody is due.
function Inspect:Wake()
	if self.running and not ticker and AnyoneDue() then
		ticker = C_Timer.NewTicker(TICK, Tick)
	end
end

-- Has everyone looked at again soon, for example after a respec.
function Inspect:Refresh(minAge)
	local clock = time()
	for _, member in ipairs(self.running and ns.Roster.members or {}) do
		local entry = specs[member.name]
		if entry and entry.source == "inspect" and clock - entry.time > minAge then
			entry.time = math.min(entry.time, clock - OLD - 1)
			tried[member.name] = nil
		end
	end
	self:Wake()
end

function Inspect:Start()
	local clock = time()
	for name, entry in pairs(ns.db.specs) do
		if type(entry) ~= "table" or clock - (entry.time or 0) > FORGET then
			ns.db.specs[name] = nil
		else
			specs[name] = entry
		end
	end
	self.running = true
	ReadOwn()

	-- Brought by BigWigs and other addons. Players who have it tell everyone their spec.
	local library = LibStub("LibSpecialization", true)
	if library and library.RegisterGroup then
		library.RegisterGroup(self, function(spec, _, _, player)
			local name = ns.Roster:Resolve(player)
			if name and type(spec) == "number" then
				Inspect:Told(name, spec)
			end
		end)
	end
	self:Wake()
end

local function OwnTalentsChanged()
	ns.Soon("ownTalents", 1, ReadOwn)
end
ns.On("TRAIT_CONFIG_UPDATED", OwnTalentsChanged)
ns.On("ACTIVE_COMBAT_CONFIG_CHANGED", OwnTalentsChanged)
ns.On("PLAYER_TALENT_UPDATE", OwnTalentsChanged)
ns.On("PLAYER_ENTERING_WORLD", OwnTalentsChanged)

ns.On("INSPECT_READY", function(guid)
	if Readable(guid) and ns.Roster.byGuid[guid] then
		C_Timer.After(0.3, function()
			ReadInspected(guid, 1)
		end)
	end
end)

ns.On("READY_CHECK", function()
	Inspect:Refresh(5 * 60)
end)
