local _, ns = ...

-- Who is in the group: name, class, level, raid group, and whether they can be blessed now.
local Roster = {}
ns.Roster = Roster

Roster.members = {} -- in unit order
Roster.byName, Roster.byUnit, Roster.byGuid = {}, {}, {}

local Yes, Readable = ns.Yes, ns.Readable

-- Forever gives the surname as the second value.
function Roster.UnitFullName(unit)
	local first, last = UnitName(unit)
	if not Readable(first) or first == UNKNOWNOBJECT then
		return nil
	end
	if not Readable(last) or last == "" then
		return first
	end
	return first .. " " .. last
end

local function ReadState(member)
	local unit = member.unit
	local wasDead = member.dead
	member.online = Yes(UnitIsConnected(unit))
	member.dead = Yes(UnitIsDeadOrGhost(unit))
	member.visible = Yes(UnitIsVisible(unit))
	local level = UnitLevel(unit)
	if Readable(level) and level > 0 then
		member.level = level
	end
	if member.dead and not wasDead then
		ns.Tracker:Forget(member)
	end
	-- Hidden at times. The last answer stands then.
	local leader, assistant = UnitIsGroupLeader(unit), UnitIsGroupAssistant(unit)
	if Readable(leader) and Readable(assistant) then
		member.lead = leader or assistant
	end
end

local old = {}

local function Add(unit, subgroup)
	if not UnitExists(unit) then
		return false
	end
	local name = Roster.UnitFullName(unit)
	local _, class = UnitClass(unit)
	if not name or not Readable(class) or not class then
		return false
	end
	local member = old[name] or { name = name, level = 0 }
	local guid = UnitGUID(unit)
	member.unit, member.class, member.subgroup = unit, class, subgroup or 1
	member.guid = Readable(guid) and guid or member.guid
	member.isMe = Yes(UnitIsUnit(unit, "player"))
	ReadState(member)
	if member.isMe and ns.me ~= name then
		-- The surname can come later than the first name.
		ns.State:RenameOwn(name)
	end
	table.insert(Roster.members, member)
	Roster.byName[name], Roster.byUnit[unit] = member, member
	if member.guid then
		Roster.byGuid[member.guid] = member
	end
	return true
end

function Roster:Read()
	old = self.byName
	self.members, self.byName, self.byUnit, self.byGuid = {}, {}, {}, {}
	local complete = true
	local count = GetNumGroupMembers()
	if IsInRaid() then
		for i = 1, count do
			local _, _, subgroup = GetRaidRosterInfo(i)
			complete = Add("raid" .. i, Readable(subgroup) and subgroup or 1) and complete
		end
	else
		Add("player", 1)
		for i = 1, math.max(0, count - 1) do
			complete = Add("party" .. i, 1) and complete
		end
	end
	self.complete = complete
	if not complete then
		-- The client doesn't know everyone yet.
		ns.Soon("roster", 1, function() Roster:Read() end)
	end

	ns.State:SyncRoster()
	ns.Tracker:ReadAll()
	ns.Inspect:Wake()

	local grouped = IsInGroup()
	if grouped and not self.grouped then
		ns.Sync:Joined()
	end
	self.grouped = grouped
	ns.QueueUpdate()
end

function Roster:ReadStates()
	for _, member in ipairs(self.members) do
		ReadState(member)
	end
end

-- Leader or raid assistant. Alone, you lead yourself.
function Roster:IsLead(name)
	local member = self.byName[name]
	return member and member.lead or false
end

-- The member a name in a message means. The game or another addon may add a realm, join the
-- surname with a dash, or give only the first name. nil if nobody or more than one fits.
function Roster:Resolve(text)
	if not Readable(text) or text == "" then
		return nil
	end
	if self.byName[text] then
		return text
	end
	local short = Ambiguate(text, "none")
	if self.byName[short] then
		return short
	end
	local first, second = short:match("^([^%-]+)%-([^%-]+)")
	if first and self.byName[first .. " " .. second] then
		return first .. " " .. second
	end
	if first and self.byName[first] then
		return first
	end
	first = first or short
	local found
	for _, member in ipairs(self.members) do
		if ns.FirstName(member.name) == first then
			if found then
				return nil
			end
			found = member.name
		end
	end
	return found
end

-- Members of a class in name order, and all classes that are in the group.
function Roster:OfClass(class)
	local list = {}
	for _, member in ipairs(self.members) do
		if member.class == class then
			list[#list + 1] = member
		end
	end
	table.sort(list, function(a, b)
		return a.name < b.name
	end)
	return list
end

local function ReadSoon()
	ns.Soon("rosterRead", 0.2, function() Roster:Read() end)
end

local function StateSoon()
	ns.Soon("rosterState", 0.3, function()
		Roster:ReadStates()
		ns.QueueUpdate()
	end)
end

ns.On("GROUP_ROSTER_UPDATE", ReadSoon)
ns.On("PARTY_LEADER_CHANGED", ReadSoon)
ns.On("PLAYER_ENTERING_WORLD", ReadSoon)
ns.On("UNIT_NAME_UPDATE", ReadSoon)
ns.On("UNIT_CONNECTION", StateSoon)
ns.On("UNIT_LEVEL", StateSoon)
ns.On("UNIT_FLAGS", function(unit)
	-- Death and resurrection.
	local member = Readable(unit) and Roster.byUnit[unit]
	if member and Yes(UnitIsDeadOrGhost(unit)) ~= member.dead then
		StateSoon()
	end
end)
