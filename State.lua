local _, ns = ...

-- Who is assigned what, and who may change it.
--
-- State.paladins[name] = {
--   name, known = { key = { rank, talent } }, auras = { same }, seals = { key = true },
--   assign = { CLASS = key }, singles = { player = key }, aura = key, seal = key,
--   free = boolean, symbols = number, heard = boolean, blessed = version }
local State = {}
ns.State = State

local Data, Planner = ns.Data, ns.Planner

State.paladins = {}

local function NewRow(name)
	return { name = name, known = {}, auras = {}, seals = {}, assign = {}, singles = {}, free = false }
end

local function Fill(target, source)
	wipe(target)
	for key, value in pairs(source) do
		target[key] = value
	end
end

-- Your own row ---------------------------------------------------------------------

local function Knows(spell)
	return C_SpellBook.IsSpellKnownOrInSpellBook(spell)
end
State.Knows = Knows

function State:ReadOwnSpells()
	local own = self.own
	if not own then
		return
	end
	wipe(own.known)
	wipe(own.auras)
	wipe(own.seals)
	own.greater, own.auraSpell, own.sealSpell = {}, {}, {}
	for key, def in pairs(Data.blessings) do
		for rank, entry in ipairs(def.ranks) do
			if Knows(entry[1]) then
				own.known[key] = { rank = rank, talent = 0 }
			end
		end
		for _, entry in ipairs(def.greater) do
			if Knows(entry[1]) then
				own.greater[key] = entry[1]
				own.known[key] = own.known[key] or { rank = 1, talent = 0 }
			end
		end
	end
	for key, def in pairs(Data.auras) do
		for rank, spell in ipairs(def.ranks) do
			if Knows(spell) then
				own.auras[key] = { rank = rank, talent = 0 }
				own.auraSpell[key] = spell
			end
		end
	end
	for key, def in pairs(Data.seals) do
		for _, spell in ipairs(def.ranks) do
			if Knows(spell) then
				own.seals[key] = true
				own.sealSpell[key] = spell
			end
		end
	end
	own.symbols = C_Item.GetItemCount(Data.SYMBOL_OF_KINGS)
end

function State:Load()
	ns.me = ns.Roster.UnitFullName("player") or UnitName("player")
	if not ns.isPaladin then
		return
	end
	local own = NewRow(ns.me)
	-- The saved tables are used as they are, so every change is saved.
	own.assign, own.singles = ns.charDB.assign, ns.charDB.singles
	own.aura, own.seal, own.free = ns.charDB.aura, ns.charDB.seal, ns.charDB.free or false
	own.heard, own.blessed = true, ns.version
	self.own = own
	self.paladins[ns.me] = own
	self:ReadOwnSpells()
end

function State:RenameOwn(name)
	if self.own then
		self.paladins[self.own.name] = nil
		self.own.name = name
		self.paladins[name] = self.own
	end
	ns.me = name
end

local function SaveOwn(row)
	if row == State.own then
		ns.charDB.aura, ns.charDB.seal, ns.charDB.free = row.aura, row.seal, row.free
	end
end

-- Rows for the paladins in the group -------------------------------------------------

function State:SyncRoster()
	local roster = ns.Roster
	for name, row in pairs(self.paladins) do
		-- While someone's name isn't known yet, nobody is dropped.
		if row ~= self.own and roster.complete and not roster.byName[name] then
			self.paladins[name] = nil
		end
	end
	for _, member in ipairs(roster.members) do
		if member.class == "PALADIN" then
			local row = self.paladins[member.name]
			if not row then
				row = NewRow(member.name)
				self.paladins[member.name] = row
			end
			if row ~= self.own then
				local known, auras, seals = Data.KnownAtLevel(member.level)
				-- What the paladin has told us counts more than a guess from the level.
				if not row.heard then
					row.known, row.auras = known, auras
				end
				if not row.blessed then
					row.seals = seals
				end
			end
		end
	end
end

function State:HasGreater(row, key)
	if row == self.own then
		return row.greater[key] ~= nil
	end
	local member = ns.Roster.byName[row.name]
	return row.known[key] ~= nil and Data.HasGreater(key, member and member.level or 0)
end

-- Whether you have what a Greater Blessing costs. With the legacy talent Reagent Economy it costs no
-- Symbol of Kings, so without symbols the game is asked if the spell can be cast. That is also right
-- when the talent stops working, which it has been reported to do after dying.
local castable = true -- the last clear answer
function State:CanPayGreater(spell)
	if (self.own.symbols or 0) > 0 then
		return true
	end
	-- Dead or mounted nothing can be cast, and without mana the game doesn't say what else is missing.
	if not ns.Yes(UnitIsDeadOrGhost("player")) and not ns.Yes(IsMounted()) then
		local usable, noMana = C_Spell.IsSpellUsable(spell)
		if ns.Readable(usable) and not ns.Yes(noMana) then
			castable = usable
		end
	end
	return castable
end

-- Whether a Greater Blessing uses up a Symbol of Kings. The game doesn't say, so the symbols are counted
-- before and after you cast one. Until that has happened it is taken to be free.
local before
function State:GreaterCosts()
	return ns.charDB.greaterCosts == true and (self.own.symbols or 0) > 0
end

function State:WatchSymbols()
	before = before or C_Item.GetItemCount(Data.SYMBOL_OF_KINGS)
end

function State:CheckSymbols()
	-- The bags follow a moment after the cast.
	ns.Soon("symbols", 3, function()
		local after = C_Item.GetItemCount(Data.SYMBOL_OF_KINGS)
		-- More than before means some were bought or looted, which says nothing.
		if before and after <= before then
			ns.charDB.greaterCosts = after < before
			ns.QueueUpdate()
		end
		before = nil
	end)
end

-- The rows in the order the board shows them.
function State:Sorted()
	local list = {}
	for _, row in pairs(self.paladins) do
		list[#list + 1] = row
	end
	table.sort(list, function(a, b)
		return a.name < b.name
	end)
	return list
end

-- The blessing a paladin gives a member, and whether it is a single one for them alone.
function State:BlessingFor(row, member)
	local single = row.singles[member.name]
	if single then
		return single, true
	end
	return row.assign[member.class], false
end

-- Every blessing a member should have: key -> paladin's name.
function State:WantedBy(member)
	local wanted = {}
	for _, row in ipairs(self:Sorted()) do
		local key = self:BlessingFor(row, member)
		if key and not wanted[key] then
			wanted[key] = row.name
		end
	end
	return wanted
end

-- Permissions --------------------------------------------------------------------------

-- Whether "by" may change this paladin: themselves, the leader and assistants always, anyone else
-- only while the paladin allows it.
function State:CanEdit(name, by)
	if name == by or ns.Roster:IsLead(by) then
		return true
	end
	local row = self.paladins[name]
	return row ~= nil and row.free == true
end

local function Refuse(name)
	ns.Print(("Only the leader and assistants can change %s, unless they turn on Free Assignment."):format(name))
end

local function EditableRow(name)
	local row = State.paladins[name]
	if not row then
		return nil
	end
	if not State:CanEdit(name, ns.me) then
		Refuse(name)
		return nil
	end
	return row
end

-- Changes made here --------------------------------------------------------------------

function State:SetBlessing(name, class, key)
	local row = EditableRow(name)
	if not row then
		return
	end
	row.assign[class] = key
	ns.Sync:SendAssign(row, class)
	-- A single that says the same as the class blessing isn't one any more.
	local gone = {}
	for player, single in pairs(row.singles) do
		local member = ns.Roster.byName[player]
		if single == key and member and member.class == class then
			gone[#gone + 1] = player
		end
	end
	for _, player in ipairs(gone) do
		row.singles[player] = nil
	end
	ns.Sync:SendSingles(row, gone)
	ns.QueueUpdate()
end

function State:SetSingle(name, player, key)
	local row = EditableRow(name)
	local member = ns.Roster.byName[player]
	if not row or not member then
		return
	end
	if key == row.assign[member.class] then
		key = nil
	end
	row.singles[player] = key
	ns.Sync:SendSingles(row, { player })
	ns.QueueUpdate()
end

function State:SetAura(name, key)
	local row = EditableRow(name)
	if row then
		row.aura = key
		SaveOwn(row)
		ns.Sync:SendAura(row)
		ns.QueueUpdate()
	end
end

function State:SetSeal(name, key)
	local row = EditableRow(name)
	if row then
		row.seal = key
		SaveOwn(row)
		ns.Sync:SendSeal(row)
		ns.QueueUpdate()
	end
end

function State:SetFree(free)
	if self.own then
		self.own.free = free
		SaveOwn(self.own)
		ns.Sync:SendStatus()
		ns.QueueUpdate()
	end
end

local function ClearRow(row, keepAuras)
	wipe(row.assign)
	wipe(row.singles)
	if not keepAuras then
		row.aura, row.seal = nil, nil
	end
	SaveOwn(row)
end

function State:Clear()
	local refused = 0
	for name, row in pairs(self.paladins) do
		if self:CanEdit(name, ns.me) then
			local players = {}
			for player in pairs(row.singles) do
				players[#players + 1] = player
			end
			ClearRow(row)
			ns.Sync:SendRow(row, players)
		else
			refused = refused + 1
		end
	end
	if refused > 0 then
		ns.Print(("%d paladins were left as they are. Only the leader and assistants can change them."):format(refused))
	end
	ns.QueueUpdate()
end

-- Changes that came in as messages, already checked by Sync --------------------------------

function State:Received(name)
	local row = self.paladins[name]
	SaveOwn(row)
	ns.QueueUpdate()
end

function State:ReceivedClear(name, keepAuras)
	ClearRow(self.paladins[name], keepAuras)
	ns.QueueUpdate()
end

-- Auto-assign ------------------------------------------------------------------------------

-- Lists by spec, or by class when the spec isn't known.
local function ListFor(kind, member)
	local spec = ns.Inspect:SpecOf(member)
	return ns.GetList(kind, spec or member.class)
end
State.ListFor = ListFor

-- what: nil for everything, or "blessings", "auras" or "seals".
function State:AutoAssign(what)
	local roster = ns.Roster
	local paladins, blessers, sealers = {}, {}, {}
	for _, row in ipairs(self:Sorted()) do
		local member = roster.byName[row.name]
		if member and member.online and not (ns.db.skip and ns.db.skip[row.name]) then
			local greater = {}
			for key in pairs(row.known) do
				greater[key] = self:HasGreater(row, key) or nil
			end
			blessers[#blessers + 1] = { name = row.name, known = row.known, greater = greater }
			paladins[#paladins + 1] = {
				name = row.name, subgroup = member.subgroup, list = ListFor("aura", member), known = row.auras,
			}
			sealers[#sealers + 1] = { name = row.name, list = ListFor("seal", member), known = row.seals }
		end
	end
	if #paladins == 0 then
		ns.Print("There is no paladin to assign.")
		return
	end

	local members, unknown = {}, 0
	if ns.db.countCamp then
		ns.Camp:Update()
	end
	for _, member in ipairs(roster.members) do
		local list = ListFor("blessing", member)
		if ns.db.countCamp then
			list = Planner.CampOrder(list, ns.Camp:Covered(member))
		end
		members[#members + 1] = { name = member.name, class = member.class, list = list }
		if not ns.Inspect:SpecOf(member) then
			unknown = unknown + 1
		end
	end

	local assign, singles, auras, seals
	if not what or what == "blessings" then
		assign, singles = Planner.Blessings({
			paladins = blessers, members = members, classes = Data.CLASSES, keys = Data.BLESSINGS,
			order = { "might", "kings", "wisdom" },
		})
	end
	if not what or what == "auras" then
		local raidWide = {}
		for key, def in pairs(Data.auras) do
			raidWide[key] = def.raid
		end
		auras = Planner.Auras(paladins, raidWide)
	end
	if not what or what == "seals" then
		seals = Planner.Seals(sealers)
	end

	local refused = {}
	for _, paladin in ipairs(paladins) do
		local name = paladin.name
		local row = self.paladins[name]
		if not self:CanEdit(name, ns.me) then
			refused[#refused + 1] = ns.FirstName(name)
		else
			local changed = {}
			if assign then
				for player in pairs(row.singles) do
					if not singles[name][player] then
						changed[#changed + 1] = player
					end
				end
				for player in pairs(singles[name]) do
					changed[#changed + 1] = player
				end
				Fill(row.assign, assign[name])
				Fill(row.singles, singles[name])
			end
			if auras then
				row.aura = auras[name]
			end
			if seals then
				row.seal = seals[name]
			end
			SaveOwn(row)
			ns.Sync:SendRow(row, changed, what)
		end
	end

	if #refused > 0 then
		ns.Print("Not changed, only the leader and assistants can: " .. table.concat(refused, ", ") .. ".")
	end
	if unknown > 0 and assign then
		ns.Print(("The spec of %d players isn't known yet. They got their class's default list."):format(unknown))
	end
	ns.QueueUpdate()
end

-- Report to chat ------------------------------------------------------------------------------

-- The parts chosen in the settings, for example "auras, seals and blessings", or nil if there are none.
function State:ReportParts()
	local parts = {}
	for _, part in ipairs({ { "reportAuras", "auras" }, { "reportSeals", "seals" }, { "reportBlessings", "blessings" } }) do
		local key, name = unpack(part)
		if ns.db[key] then
			parts[#parts + 1] = name
		end
	end
	local last = table.remove(parts)
	return last and #parts > 0 and table.concat(parts, ", ") .. " and " .. last or last
end

function State:ReportLines()
	local lines, db = {}, ns.db
	for _, row in ipairs(self:Sorted()) do
		local parts = {}
		if row.aura and db.reportAuras then
			parts[#parts + 1] = Data.auras[row.aura].label .. " Aura"
		end
		if row.seal and db.reportSeals then
			parts[#parts + 1] = ns.JudgementName(row.seal)
		end
		-- Classes with the same blessing go together.
		for _, key in ipairs(db.reportBlessings and Data.BLESSINGS or {}) do
			local classes = {}
			for _, class in ipairs(Data.CLASSES) do
				if row.assign[class] == key and #ns.Roster:OfClass(class) > 0 then
					classes[#classes + 1] = Data.CLASS_SHORT[class]
				end
			end
			if #classes > 0 then
				parts[#parts + 1] = Data.blessings[key].label .. ": " .. table.concat(classes, " ")
			end
		end
		local singles = {}
		for player, key in pairs(db.reportBlessings and row.singles or {}) do
			if ns.Roster.byName[player] then
				singles[#singles + 1] = ns.FirstName(player) .. " " .. Data.blessings[key].label
			end
		end
		table.sort(singles)
		if #singles > 0 then
			parts[#parts + 1] = "single: " .. table.concat(singles, ", ")
		end
		local line = ns.FirstName(row.name) .. " - " .. (#parts > 0 and table.concat(parts, "; ") or "nothing")
		lines[#lines + 1] = #line > 250 and line:sub(1, 247) .. "..." or line
	end
	return lines
end

function State:Report()
	if not self:ReportParts() then
		ns.Print("There is nothing to report. Choose what to write under Settings, General.")
		return
	end
	local channel = ns.Sync.Channel()
	local lines = self:ReportLines()
	if not channel then
		for _, line in ipairs(lines) do
			ns.Print(line)
		end
		return
	end
	if C_ChatInfo.InChatMessagingLockdown() then
		ns.Print("The game blocks addon chat during this fight. Try again after it.")
		return
	end
	C_ChatInfo.SendChatMessage("Paladin assignments:", channel)
	for _, line in ipairs(lines) do
		C_ChatInfo.SendChatMessage(line, channel)
	end
end

-- What you know changes with training and respecs, and the symbols with your bags.
local function OwnChanged()
	ns.Soon("ownSpells", 0.5, function()
		State:ReadOwnSpells()
		ns.Sync:SendSelfSoon()
		ns.QueueUpdate()
	end)
end
ns.On("SPELLS_CHANGED", OwnChanged)
ns.On("BAG_UPDATE_DELAYED", function()
	local own = State.own
	if own then
		local count = C_Item.GetItemCount(Data.SYMBOL_OF_KINGS)
		if count ~= own.symbols then
			own.symbols = count
			ns.QueueUpdate()
		end
	end
end)
