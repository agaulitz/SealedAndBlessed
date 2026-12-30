local _, ns = ...

-- Which blessings everyone has and when they run out.
--
-- The game can hide buffs from addons in fights. What was last read stands then, still runs out on
-- time, and is marked as an estimate. Your own casts are counted in as well.
local Tracker = {}
ns.Tracker = Tracker

local Data = ns.Data
local Yes, Readable = ns.Yes, ns.Readable

-- buffs[player][key] = { expires, source = player or nil, greater, estimate }
local buffs = {}
-- The players whose buffs have been read at least once.
local read = {}
-- running[paladin] = the aura they have on, as last read.
Tracker.running = {}
-- True while the last read could not see the buffs.
Tracker.hidden = false

-- How long your own blessings last, single and Greater: an hour, unless a buff of yours says otherwise.
-- The legacy talent Permanence makes Greater Blessings last two. The newest buff counts, because older
-- ones can be from before the talent was changed. It is remembered for the next login.
local LASTS = { [false] = "singleLasts", [true] = "greaterLasts" }
local newest = { [false] = -math.huge, [true] = -math.huge } -- when that buff was cast
local function Lasts(greater)
	return ns.charDB[LASTS[greater]] or Data.BLESSING_DURATION
end

local changed = {}

local BLESSING_SPELLS = {}
for spell in pairs(Data.blessingBySpell) do
	BLESSING_SPELLS[#BLESSING_SPELLS + 1] = spell
end

local function SourceName(unit)
	if not Readable(unit) then
		return nil
	end
	for _, member in ipairs(ns.Roster.members) do
		if member.unit == unit or Yes(UnitIsUnit(member.unit, unit)) then
			return member.name
		end
	end
end

local function Entry(aura, info)
	local source = SourceName(aura.sourceUnit)
	if source == ns.me and Readable(aura.duration) and Readable(aura.expirationTime) and (aura.duration or 0) > 0 then
		local cast = aura.expirationTime - aura.duration
		if cast >= newest[info.greater] then
			ns.charDB[LASTS[info.greater]], newest[info.greater] = aura.duration, cast
		end
	end
	return {
		expires = Readable(aura.expirationTime) and aura.expirationTime or 0,
		source = source,
		greater = info.greater,
	}
end

-- Everything on a unit, or nil if the game hides it.
local function ReadAll(member)
	local found, running = {}, nil
	local index = 1
	while true do
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, member.unit, index, "HELPFUL")
		if not ok then
			return nil
		end
		if issecretvalue(aura) then
			return nil
		end
		if not aura then
			return found, running
		end
		local spell = aura.spellId
		if not Readable(spell) then
			return nil
		end
		local info = Data.blessingBySpell[spell]
		if info then
			found[info.key] = Entry(aura, info)
		elseif Data.auraBySpell[spell] then
			if member.class == "PALADIN" and SourceName(aura.sourceUnit) == member.name then
				running = Data.auraBySpell[spell]
			end
		end
		index = index + 1
	end
end

-- Only the blessings, asked for one by one. The game may leave some spells readable in fights.
local function ReadBlessings(member)
	local found = {}
	for _, spell in ipairs(BLESSING_SPELLS) do
		local ok, secret = pcall(C_Secrets.ShouldSpellAuraBeSecret, spell)
		if not ok or not Readable(secret) or secret then
			return nil
		end
		local fine, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, member.unit, spell)
		if not fine or issecretvalue(aura) then
			return nil
		end
		if aura then
			local info = Data.blessingBySpell[spell]
			found[info.key] = Entry(aura, info)
		end
	end
	return found
end

local function ReadMember(member)
	-- The game says nothing about players out of sight.
	if not member.visible or not member.online then
		return
	end
	local found, running = ReadAll(member)
	if found then
		Tracker.running[member.name] = running
		Tracker.hidden = false
	else
		Tracker.hidden = true
		found = ReadBlessings(member)
	end
	if found then
		buffs[member.name] = found
		read[member.name] = true
	else
		for _, entry in pairs(buffs[member.name] or {}) do
			entry.estimate = true
		end
	end
end

local function ReadChanged()
	for name in pairs(changed) do
		local member = ns.Roster.byName[name]
		if member then
			ReadMember(member)
		end
	end
	wipe(changed)
	ns.QueueUpdate()
end

function Tracker:Changed(member)
	changed[member.name] = true
	ns.Soon("auras", 0.2, ReadChanged)
end

function Tracker:ReadAll()
	for _, member in ipairs(ns.Roster.members) do
		changed[member.name] = true
	end
	ns.Soon("auras", 0.2, ReadChanged)
end

-- Blessings are lost on death.
function Tracker:Forget(member)
	if buffs[member.name] then
		wipe(buffs[member.name])
	end
end

function Tracker:Get(member, key)
	local entry = buffs[member.name] and buffs[member.name][key]
	if entry and (entry.expires == 0 or entry.expires > GetTime()) then
		return entry
	end
end

-- How it stands with a blessing on a member: "good", "soon", "missing", "dead", "offline" or "away"
-- (out of sight, or never seen yet). Also the seconds left and whether that is an estimate.
function Tracker:Status(member, key)
	if not member.online then
		return "offline"
	elseif member.dead then
		return "dead"
	end
	local entry = self:Get(member, key)
	if entry then
		local left = entry.expires == 0 and Lasts(entry.greater) or entry.expires - GetTime()
		return left < ns.db.warnMinutes * 60 and "soon" or "good", left, entry.estimate
	end
	if not member.visible or not read[member.name] then
		return "away"
	end
	return "missing"
end

-- Your own duties --------------------------------------------------------------------------

function Tracker.InRange(member, spell)
	if not Yes(UnitIsVisible(member.unit)) then
		return false
	end
	local inRange = C_Spell.IsSpellInRange(spell, member.unit)
	-- Not every answer can be read. Then being in sight has to do.
	return not (Readable(inRange) and inRange == false)
end

-- What you have to do for a class:
-- { class, key, total, blessed, status, needs = { { member, key, single, status } } }
-- or nil if you have nothing to bless there.
function Tracker:ClassState(class)
	local own = ns.State.own
	local state = { class = class, key = own.assign[class], total = 0, blessed = 0, needs = {}, members = {} }
	local soon, away = false, 0
	-- Singles are for a class that needs different things. If all are to get the same, that is a Greater
	-- Blessing, also when it was assigned one by one.
	local members, shared = ns.Roster:OfClass(class), nil
	for i, member in ipairs(members) do
		local key = ns.State:BlessingFor(own, member)
		if i == 1 then
			shared = key
		elseif key ~= shared then
			shared = nil
		end
	end
	if shared and own.greater[shared] then
		state.key = shared
	else
		shared = nil
	end
	for _, member in ipairs(members) do
		local key, single = ns.State:BlessingFor(own, member)
		if key and own.known[key] then
			local status, left, estimate = self:Status(member, key)
			local item = { member = member, key = key, single = single and not shared, status = status, left = left, estimate = estimate }
			state.members[#state.members + 1] = item
			if status ~= "offline" then
				state.total = state.total + 1
			end
			if left then
				state.blessed = state.blessed + 1
			end
			if status == "missing" or status == "soon" then
				state.needs[#state.needs + 1] = item
				soon = soon or status == "soon"
			elseif status == "away" or status == "dead" then
				away = away + 1
			end
		else
			state.members[#state.members + 1] = { member = member }
		end
	end
	if state.total == 0 then
		return state.key and #state.members > 0 and state or nil
	end
	local missing = #state.needs > 0 and state.blessed + away < state.total
	state.status = missing and "missing" or soon and "soon" or state.blessed > 0 and "good" or "none"
	return state
end

-- The Greater Blessing an item of a class's needs is to be done with, or nil if it takes a single one:
-- one assigned as such, no Greater version, nothing to pay it with, or a player of too low a level.
local function GreaterFor(state, item)
	local greater = not item.single and state.key and ns.State.own.greater[state.key]
	if greater and ns.State:CanPayGreater(greater) and Data.GreaterFits(greater, item.member.level) then
		return greater
	end
end

-- Whether a class's Greater Blessing would only spend a symbol: one player needs it, and a single one
-- lasts them as long.
local function Wasteful(state)
	if not ns.State:GreaterCosts() or Lasts(true) > Lasts(false) then
		return false
	end
	local count = 0
	for _, item in ipairs(state.needs) do
		if GreaterFor(state, item) then
			count = count + 1
		end
	end
	return count == 1
end

-- The next spell to cast: { spell, member, key, greater }. A class gets its Greater Blessing, also for one
-- player unless that is a waste. Those come first, because casting one replaces your own singles on that class.
function Tracker:Next(states)
	local wasteful = {}
	for class, state in pairs(states) do
		wasteful[class] = Wasteful(state)
	end
	for _, greater in ipairs({ true, false }) do
		for _, wanted in ipairs({ "missing", "soon" }) do
			for _, class in ipairs(Data.CLASSES) do
				local state = states[class]
				for _, item in ipairs(state and state.needs or {}) do
					local spell = not wasteful[class] and GreaterFor(state, item) or nil
					if item.status == wanted and (spell ~= nil) == greater then
						spell = spell or Data.SingleSpell(item.key, item.member.level, ns.State.Knows)
						if spell and self.InRange(item.member, spell) then
							return { spell = spell, member = item.member, key = item.key, greater = greater }
						end
					end
				end
			end
		end
	end
end

-- Your own casts ------------------------------------------------------------------------------

local sent = {} -- cast -> target's name

local function Put(member, key, greater)
	local list = buffs[member.name] or {}
	buffs[member.name] = list
	for other, entry in pairs(list) do
		-- A paladin has one blessing on a player at a time.
		if entry.source == ns.me and other ~= key then
			list[other] = nil
		end
	end
	list[key] = {
		expires = GetTime() + Lasts(greater), source = ns.me, greater = greater, estimate = true,
	}
	read[member.name] = true
end

function Tracker:Cast(spell, targetName)
	local info = Data.blessingBySpell[spell]
	local target = info and ns.Roster.byName[ns.Roster:Resolve(targetName) or ""]
	if not target then
		return
	end
	if info.greater then
		for _, member in ipairs(ns.Roster:OfClass(target.class)) do
			if member.online and not member.dead and Yes(UnitIsVisible(member.unit)) then
				Put(member, info.key, true)
				self:Changed(member)
			end
		end
	else
		Put(target, info.key, false)
		self:Changed(target)
	end
	ns.QueueUpdate()
end

ns.On("UNIT_SPELLCAST_SENT", function(unit, target, cast, spell)
	if Readable(unit) and unit == "player" and Readable(cast) and Readable(spell) and Data.blessingBySpell[spell] then
		if Data.blessingBySpell[spell].greater then
			ns.State:WatchSymbols()
		end
		wipe(sent)
		sent[cast] = Readable(target) and target or nil
	end
end)

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, cast, spell)
	if not Readable(unit) or unit ~= "player" or not Readable(spell) then
		return
	end
	if Data.blessingBySpell[spell] and Data.blessingBySpell[spell].greater then
		ns.State:CheckSymbols()
	end
	if Data.blessingBySpell[spell] and Readable(cast) then
		Tracker:Cast(spell, sent[cast])
	elseif Data.auraBySpell[spell] then
		Tracker.running[ns.me] = Data.auraBySpell[spell]
		ns.QueueUpdate()
	end
end)

ns.On("UNIT_AURA", function(unit)
	local member = Readable(unit) and ns.Roster.byUnit[unit]
	if member then
		Tracker:Changed(member)
	end
end)

ns.On("PLAYER_REGEN_ENABLED", function()
	ns.Roster:ReadStates()
	Tracker:ReadAll()
end)
