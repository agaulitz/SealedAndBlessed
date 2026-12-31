local addonName, ns = ...

local Data = ns.Data

ns.addonName = addonName
ns.version = "1.1.1"

-- Saved settings --------------------------------------------------------------

ns.defaults = {
	texture = "Minimalist",
	font = "Friz Quadrata TT",
	fontSize = 11,
	border = 1, -- pixels, 0 for none
	opacity = 0.75,
	boardScale = 1,
	minimap = true,
	minimapAngle = 200,

	barShown = true,
	barSolo = true,
	barLocked = false,
	barVertical = false,
	barReverse = false, -- grow left or up
	barScale = 1,
	barWidth = 78,
	barHeight = 24,
	barSpacing = 2,
	barAura = true,
	barSeal = true,
	barClasses = true,
	barNext = true,
	warnMinutes = 5,

	countCamp = true, -- Auto-assign goes by campfire buffs too

	-- What Report writes.
	reportAuras = true,
	reportSeals = true,
	reportBlessings = true,

	colorGood = { 0.25, 0.60, 0.30 },
	colorSoon = { 0.80, 0.65, 0.20 },
	colorMissing = { 0.70, 0.22, 0.22 },
	colorBack = { 0.09, 0.09, 0.10 },
}

local function CopyDefaults(target, defaults)
	for key, value in pairs(defaults) do
		if target[key] == nil then
			target[key] = type(value) == "table" and CopyTable(value) or value
		end
	end
end

local function InitSavedVariables()
	SealedAndBlessedDB = SealedAndBlessedDB or {}
	SealedAndBlessedCharDB = SealedAndBlessedCharDB or {}
	ns.db, ns.charDB = SealedAndBlessedDB, SealedAndBlessedCharDB
	CopyDefaults(ns.db, ns.defaults)
	for _, key in ipairs({ "specs", "overrides", "blessingLists", "auraLists", "sealLists" }) do
		ns.db[key] = ns.db[key] or {}
	end
	ns.charDB.assign = ns.charDB.assign or {}
	ns.charDB.singles = ns.charDB.singles or {}
end

-- The list to use for a spec, or for a class name when the spec isn't known. kind is "blessing",
-- "aura" or "seal". Lists changed by the user are kept apart from the defaults.
function ns.GetList(kind, id)
	local name = kind == "blessing" and "Blessings" or kind == "aura" and "Auras" or "Seals"
	return ns.db[kind .. "Lists"][id] or Data["default" .. name][id] or {}
end

function ns.SetList(kind, id, list)
	ns.db[kind .. "Lists"][id] = list
	ns.QueueUpdate()
end

-- Helpers -----------------------------------------------------------------------

function ns.Print(message)
	print("|cfff58cbaSealed & Blessed:|r " .. message)
end

-- The game hides some values from addons in fights. Those can't be compared or used as keys.
function ns.Readable(value)
	return value ~= nil and not issecretvalue(value)
end

-- True only for a value we may read that is true.
function ns.Yes(value)
	return ns.Readable(value) and value and true or false
end

function ns.SpellName(spell)
	return C_Spell.GetSpellName(spell) or ("Spell " .. spell)
end

function ns.SpellIcon(spell)
	return C_Spell.GetSpellTexture(spell) or 134400
end

function ns.BlessingIcon(key, greater)
	local def = Data.blessings[key]
	return ns.SpellIcon(greater and def.greater[1][1] or def.ranks[1][1])
end

function ns.AuraIcon(key)
	return ns.SpellIcon(Data.auras[key].ranks[1])
end

function ns.SealIcon(key)
	return ns.SpellIcon(Data.seals[key].ranks[1])
end

function ns.JudgementName(key)
	return "Judgement of " .. (Data.seals[key].full or Data.seals[key].label)
end

function ns.ClassColor(class)
	local color = RAID_CLASS_COLORS[class]
	if color then
		return color.r, color.g, color.b
	end
	return 1, 1, 1
end

function ns.ClassName(class)
	return LOCALIZED_CLASS_NAMES_MALE[class] or class
end

function ns.ColorName(name, class)
	local r, g, b = ns.ClassColor(class)
	return ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, name)
end

function ns.FirstName(name)
	return name:match("^%S+") or name
end

function ns.FormatTime(seconds)
	if seconds >= 60 then
		return ("%dm"):format(math.ceil(seconds / 60))
	end
	return ("%ds"):format(math.max(0, math.floor(seconds)))
end

-- Events -------------------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local handlers = {}

function ns.On(event, handler)
	if not handlers[event] then
		handlers[event] = {}
		eventFrame:RegisterEvent(event)
	end
	table.insert(handlers[event], handler)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	-- Some events come before the saved settings are there.
	if not ns.started and event ~= "PLAYER_LOGIN" then
		return
	end
	for _, handler in ipairs(handlers[event]) do
		handler(...)
	end
end)

-- Runs a function once after a delay, however often it is asked for meanwhile.
local waiting = {}
function ns.Soon(name, delay, func)
	if waiting[name] then
		return
	end
	waiting[name] = true
	C_Timer.After(delay, function()
		waiting[name] = nil
		func()
	end)
end

-- Screens to refresh. Changes arrive in bursts, so the work is done once shortly after.
local screens = {}
function ns.AddScreen(refresh)
	screens[#screens + 1] = refresh
end

local function Refresh()
	for _, refresh in ipairs(screens) do
		refresh()
	end
end

function ns.QueueUpdate()
	ns.Soon("refresh", 0.1, Refresh)
end

-- Start -----------------------------------------------------------------------------

ns.On("PLAYER_LOGIN", function()
	InitSavedVariables()
	ns.isPaladin = select(2, UnitClass("player")) == "PALADIN"

	ns.Skin:Load()
	ns.State:Load()
	ns.Roster:Read()
	ns.Inspect:Start()
	ns.Sync:Start()
	if ns.isPaladin then
		ns.Bar:Create()
	end
	ns.Board:CreateMinimapButton()
	ns.started = true
	ns.QueueUpdate()
end)

SLASH_SEALEDANDBLESSED1 = "/sb"
SLASH_SEALEDANDBLESSED2 = "/blessed" -- the name it had before
SlashCmdList.SEALEDANDBLESSED = function(text)
	local command = strtrim(text or ""):lower()
	if command == "" then
		ns.Board:Toggle()
	elseif command == "auto" then
		ns.State:AutoAssign()
	elseif command == "bar" then
		ns.db.barShown = not ns.db.barShown
		ns.QueueUpdate()
	elseif command == "lock" then
		ns.db.barLocked = not ns.db.barLocked
		ns.Print(ns.db.barLocked and "The bar is locked." or "The bar can be moved by its handle.")
		ns.QueueUpdate()
	elseif command == "settings" or command == "config" then
		ns.Settings:Toggle()
	elseif command == "report" then
		ns.State:Report()
	elseif command == "probe" then
		ns.Probe:Run()
	else
		ns.Print("/sb opens the board. Also: auto, bar, lock, settings, report, probe.")
	end
end

-- For key bindings and the minimap.
function SealedAndBlessed_ToggleBoard()
	ns.Board:Toggle()
end

BINDING_HEADER_SEALEDANDBLESSED = "Sealed & Blessed"
BINDING_NAME_SEALEDANDBLESSED_BOARD = "Open the board"
ns.NEXT_BINDING = "CLICK SealedAndBlessedNext:LeftButton"
_G["BINDING_NAME_" .. ns.NEXT_BINDING] = "Cast the next blessing"
