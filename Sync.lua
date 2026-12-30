local _, ns = ...

-- Talks to other players' addons. Blessings and auras go over PallyPower's own messages, so
-- everything that works with PallyPower works with Sealed & Blessed. Seals and talent specs, which PallyPower
-- has no message for, go over a prefix of our own:
--   H;version;spec;seals known;seal assigned    about the sender
--   J;paladin;seal                              an assignment, "-" for none
--   R                                           asks everyone for their H
local Sync = {}
ns.Sync = Sync

local Data = ns.Data
local PREFIX = "BLESSED1"
Sync.PREFIX = PREFIX

local lib = LibStub("LibPallyPowerSync-1.0")
local blessings, auras = {}, {}
for _, key in ipairs(Data.BLESSINGS) do
	blessings[key] = lib.BLESSINGS[key]
end
for _, key in ipairs(Data.AURAS) do
	auras[key] = lib.AURAS[key]
end
local codec = lib:NewCodec({ classes = lib.CLASSES_FOREVER, blessings = blessings, auras = auras })

-- Sending ------------------------------------------------------------------------------

function Sync.Channel()
	if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
		return "INSTANCE_CHAT"
	elseif IsInRaid() then
		return "RAID"
	elseif IsInGroup() then
		return "PARTY"
	end
end

-- Messages the game would not send during a boss fight, oldest first.
local held = {}

local function SendNow(prefix, text)
	local channel = Sync.Channel()
	if not channel then
		return
	end
	if prefix == lib.PREFIX then
		lib:Send(text, channel)
	else
		ChatThrottleLib:SendAddonMessage("NORMAL", prefix, text, channel)
	end
end

local function Send(prefix, text)
	if not Sync.Channel() then
		return
	end
	if C_ChatInfo.InChatMessagingLockdown() then
		for i, message in ipairs(held) do
			if message.prefix == prefix and message.text == text then
				table.remove(held, i)
				break
			end
		end
		held[#held + 1] = { prefix = prefix, text = text }
		return
	end
	SendNow(prefix, text)
end

local function Flush()
	if #held == 0 or C_ChatInfo.InChatMessagingLockdown() then
		return
	end
	local messages = held
	held = {}
	for _, message in ipairs(messages) do
		SendNow(message.prefix, message.text)
	end
end

function Sync:HeldCount()
	return #held
end

function Sync:SendAssign(row, class)
	Send(lib.PREFIX, codec.Assign(row.name, class, row.assign[class]))
end

function Sync:SendAura(row)
	Send(lib.PREFIX, codec.Aura(row.name, row.aura))
end

function Sync:SendSeal(row)
	Send(PREFIX, ("J;%s;%s"):format(row.name, row.seal or "-"))
end

-- Sends the single blessings of these players, none for those who have none any more.
function Sync:SendSingles(row, players)
	local list = {}
	for _, player in ipairs(players) do
		local member = ns.Roster.byName[player]
		if member then
			list[#list + 1] = { player = player, class = member.class, key = row.singles[player] }
		end
	end
	for _, text in ipairs(codec.Overrides(row.name, list)) do
		Send(lib.PREFIX, text)
	end
end

-- A whole row at once. what: nil for everything, or "blessings", "auras" or "seals".
function Sync:SendRow(row, players, what)
	if not what or what == "blessings" then
		Send(lib.PREFIX, codec.Row(row.name, row.assign))
		self:SendSingles(row, players)
	end
	if not what or what == "auras" then
		self:SendAura(row)
	end
	if not what or what == "seals" then
		self:SendSeal(row)
	end
end

function Sync:SendStatus()
	local own = ns.State.own
	if own then
		Send(lib.PREFIX, codec.Status(own.free, own.symbols or 0))
	end
end

function Sync:SendHello()
	local own = ns.State.own
	local member = ns.Roster.byName[ns.me]
	local spec, source
	if member then
		spec, source = ns.Inspect:SpecOf(member)
	end
	local seals = {}
	for _, key in ipairs(Data.SEALS) do
		if own and own.seals[key] then
			seals[#seals + 1] = key
		end
	end
	Send(PREFIX, ("H;%s;%s;%s;%s"):format(
		ns.version, source and spec or 0, table.concat(seals, ","), own and own.seal or "-"
	))
end

function Sync:SendSelf()
	local own = ns.State.own
	if not own then
		return
	end
	Send(lib.PREFIX, codec.Self(own.known, own.assign))
	Send(lib.PREFIX, codec.Auras(own.auras, own.aura))
	local players = {}
	for player in pairs(own.singles) do
		players[#players + 1] = player
	end
	self:SendSingles(own, players)
	self:SendStatus()
end

function Sync:SendSelfSoon()
	if self.running then
		ns.Soon("sendSelf", 1, function() Sync:SendSelf() end)
		self:SendHelloSoon()
	end
end

function Sync:SendHelloSoon()
	if self.running then
		-- Spread out, as a whole raid may be asked at once.
		ns.Soon("sendHello", 0.5 + math.random() * 1.5, function() Sync:SendHello() end)
	end
end

-- Just joined a group, or logged in inside one.
function Sync:Joined()
	ns.Soon("joined", 2, function()
		Send(lib.PREFIX, codec.REQ)
		Send(PREFIX, "R")
		Sync:SendSelfSoon()
		Sync:SendHelloSoon()
	end)
end

-- Receiving -------------------------------------------------------------------------------

-- The row a message wants to change, if it may.
local function RowFor(text, sender)
	local name = ns.Roster:Resolve(text)
	local row = name and ns.State.paladins[name]
	if row and ns.State:CanEdit(name, sender) then
		return row
	end
end

local function Copy(source)
	local copy = {}
	for key, value in pairs(source) do
		copy[key] = value
	end
	return copy
end

-- Your own tables are the saved ones, so they are filled instead of replaced.
local function SetAssign(row, assign)
	wipe(row.assign)
	for class, key in pairs(assign) do
		row.assign[class] = key
	end
end

local readers = {}

function readers.req()
	Sync:SendSelfSoon()
end

function readers.self(message, sender)
	local row = ns.State.paladins[sender]
	if row then
		row.heard = true
		row.known = Copy(message.known)
		SetAssign(row, message.assign)
		ns.State:Received(sender)
	end
end

function readers.auras(message, sender)
	local row = ns.State.paladins[sender]
	if row then
		row.auras = Copy(message.known)
		row.aura = message.aura
		ns.State:Received(sender)
	end
end

function readers.status(message, sender)
	local row = ns.State.paladins[sender]
	if row then
		row.free = message.free
		row.symbols = message.symbols
		ns.State:Received(sender)
	end
end

function readers.assign(message, sender)
	local row = RowFor(message.name, sender)
	if row then
		row.assign[message.class] = message.key
		ns.State:Received(row.name)
	end
end

function readers.passign(message, sender)
	local row = RowFor(message.name, sender)
	if row then
		SetAssign(row, message.assign)
		ns.State:Received(row.name)
	end
end

function readers.massign(message, sender)
	local row = RowFor(message.name, sender)
	if row then
		for _, class in ipairs(Data.CLASSES) do
			row.assign[class] = message.key
		end
		ns.State:Received(row.name)
	end
end

function readers.aassign(message, sender)
	local row = RowFor(message.name, sender)
	if row then
		row.aura = message.aura
		ns.State:Received(row.name)
	end
end

function readers.nassign(message, sender)
	for _, entry in ipairs(message.entries) do
		local row = RowFor(entry.name, sender)
		if row then
			row.singles[ns.Roster:Resolve(entry.player) or entry.player] = entry.key
			ns.State:Received(row.name)
		end
	end
end

function readers.clear(message, sender)
	for name in pairs(ns.State.paladins) do
		if ns.State:CanEdit(name, sender) then
			ns.State:ReceivedClear(name, message.keepAuras)
		end
	end
end

local function ReadOwnPrefix(text, sender)
	local kind, a, b, c, d = strsplit(";", text)
	if kind == "R" then
		Sync:SendHelloSoon()
	elseif kind == "H" then
		local spec = tonumber(b)
		if spec and spec > 0 then
			ns.Inspect:Told(sender, spec)
		end
		local row = ns.State.paladins[sender]
		if row then
			row.blessed = a
			row.seals = {}
			for key in (c or ""):gmatch("%a+") do
				if Data.seals[key] then
					row.seals[key] = true
				end
			end
			row.seal = Data.seals[d or ""] and d or nil
			ns.State:Received(sender)
		end
	elseif kind == "J" and a and (b == "-" or Data.seals[b or ""]) then
		local row = RowFor(a, sender)
		if row then
			row.seal = b ~= "-" and b or nil
			ns.State:Received(row.name)
		end
	end
end

function Sync:Receive(prefix, text, sender)
	if not ns.Readable(text) or not ns.Readable(sender) then
		return
	end
	-- Only from people in the group, whoever else may whisper us.
	local name = ns.Roster:Resolve(sender)
	if not name or name == ns.me then
		return
	end
	if prefix == PREFIX then
		ReadOwnPrefix(text, name)
	elseif prefix == lib.PREFIX then
		local message = codec.Decode(text)
		local reader = message and readers[message.kind]
		if reader then
			reader(message, name)
		end
	end
end

function Sync:Start()
	C_ChatInfo.RegisterAddonMessagePrefix(lib.PREFIX)
	C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
	self.running = true
end

ns.On("CHAT_MSG_ADDON", function(prefix, text, _, sender)
	if ns.Readable(prefix) and (prefix == PREFIX or prefix == lib.PREFIX) then
		Sync:Receive(prefix, text, sender)
	end
end)

local function FlushSoon()
	ns.Soon("flush", 1, Flush)
end
ns.On("ADDON_RESTRICTION_STATE_CHANGED", FlushSoon)
ns.On("PLAYER_REGEN_ENABLED", FlushSoon)
