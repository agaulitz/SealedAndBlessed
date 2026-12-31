-- A stand-in for the game client: enough of it to load the whole addon and play through a raid.
-- Misspelt globals and widget methods, and protected changes in combat, are errors.
local Mock = {}

local API = assert(loadfile("tests/widget_api.lua"))()
local SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })

local INHERITS = {
	Frame = { "Frame", "ScriptRegion", "ScriptRegionResizing", "Region", "Object", "FrameScriptObject" },
	Texture = { "Texture", "TextureBase", "ScriptRegion", "ScriptRegionResizing", "Region", "Object", "FrameScriptObject" },
	FontString = { "FontString", "ScriptRegion", "ScriptRegionResizing", "Region", "Object", "FrameScriptObject" },
}
INHERITS.Button = { "Button", unpack(INHERITS.Frame) }
INHERITS.Slider = { "Slider", unpack(INHERITS.Frame) }

local function IsMethod(kind, name)
	for _, part in ipairs(INHERITS[kind]) do
		if API[part] and API[part][name] then return true end
	end
	return false
end

local FILES = {
	"Libs/LibStub/LibStub.lua", "Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua",
	"Libs/LibSharedMedia-3.0/LibSharedMedia-3.0.lua", "Libs/LibPallyPowerSync-1.0/LibPallyPowerSync-1.0.lua",
}

-- options: units = { { first, last, class, level, points, ... } } with the player first, raid = boolean,
-- spells = { [spellID] = true }, symbols, saved = { db, char }
function Mock.New(options)
	local C = {
		now = 1000, clock = 1700000000, units = options.units, raid = options.raid, sent = {}, chat = {}, printed = {},
		spells = options.spells or {}, combat = false, secret = false, lockdown = false, frames = {}, timers = {},
		symbols = options.symbols or 20, addons = {}, inspected = nil, notified = {}, icons = {},
	}
	local env = {}
	C.env = env

	-- Widgets ---------------------------------------------------------------------------
	local widgetMeta = {}
	local special = {}
	local function NewWidget(kind, name, parent, template)
		local w = { _kind = kind, _name = name, _parent = parent, _shown = true, _attr = {}, _scripts = {}, _points = {},
			_w = 0, _h = 0, _scale = 1, _children = {} }
		w._secure = template and template:find("Secure") and true or false
		setmetatable(w, widgetMeta)
		if parent then table.insert(parent._children, w) end
		if w._secure then
			local up = parent
			while up and up ~= env.UIParent do up._secure = true up = up._parent end
		end
		if name then env[name] = w end
		C.frames[#C.frames + 1] = w
		return w
	end
	local function Protect(w, what)
		if C.combat and w._secure then error("blocked in combat: " .. what .. " on " .. tostring(w._name), 3) end
	end
	function special:SetAttribute(key, value) Protect(self, "SetAttribute") self._attr[key] = value end
	function special:GetAttribute(key) return self._attr[key] end
	function special:Show() Protect(self, "Show") self._shown = true if self._scripts.OnShow then self._scripts.OnShow(self) end end
	function special:Hide() Protect(self, "Hide") self._shown = false end
	function special:SetShown(v) Protect(self, "SetShown") assert(type(v) == "boolean", "SetShown needs a boolean") self._shown = v end
	function special:IsShown() return self._shown end
	function special:SetPoint(...)
		Protect(self, "SetPoint")
		local n = select("#", ...)
		for i = 1, n do assert(select(i, ...) ~= nil, "nil in SetPoint") end
		table.insert(self._points, { ... })
	end
	function special:SetAllPoints() Protect(self, "SetAllPoints") end
	function special:ClearAllPoints() Protect(self, "ClearAllPoints") self._points = {} end
	function special:GetPoint() local p = self._points[1] or { "CENTER" } return p[1], env.UIParent, p[1], 5, 6 end
	function special:SetSize(w, h) Protect(self, "SetSize") assert(type(w) == "number" and type(h) == "number") self._w, self._h = w, h end
	function special:SetWidth(w) Protect(self, "SetWidth") assert(type(w) == "number") self._w = w end
	function special:SetHeight(h) Protect(self, "SetHeight") assert(type(h) == "number") self._h = h end
	function special:GetWidth() return self._w end
	function special:GetHeight() return self._h end
	function special:GetRight() return self._right or 500 end
	function special:GetBottom() return self._bottom or 500 end
	function special:GetCenter() return 100, 100 end
	function special:SetScale(s) Protect(self, "SetScale") self._scale = s end
	function special:GetEffectiveScale() return 1 end
	function special:SetScript(name, func) self._scripts[name] = func end
	function special:GetScript(name) return self._scripts[name] end
	function special:HookScript(name, func)
		local before = self._scripts[name]
		self._scripts[name] = before and function(...) before(...) func(...) end or func
	end
	function special:CreateTexture() return NewWidget("Texture", nil, self) end
	function special:CreateFontString() return NewWidget("FontString", nil, self) end
	function special:SetText(text) assert(text ~= nil, "SetText(nil)") self._text = tostring(text) end
	function special:GetText() return self._text end
	function special:SetTexture(texture) assert(texture ~= nil, "SetTexture(nil)") self._texture = texture end
	function special:SetVertexColor(r, g, b, a) assert(r and g and b) self._color = { r, g, b, a } end
	function special:SetColorTexture(r, g, b) assert(r and g and b) self._color = { r, g, b } end
	function special:SetTextColor(r, g, b) assert(r and g and b) self._textColor = { r, g, b } end
	function special:SetAlpha(a) assert(type(a) == "number") self._alpha = a end
	function special:SetFont(path, size) assert(path and size > 0) end
	function special:SetTexCoord() self._isIcon = true end
	function special:SetJustifyH(value) self._justify = value end
	function special:RegisterEvent(event) self._events = self._events or {} self._events[event] = true end
	function special:SetMinMaxValues(low, high) self._low, self._high = low, high end
	function special:SetValue(value) self._value = value end
	widgetMeta.__index = function(w, key)
		if type(key) ~= "string" or not key:match("^%u") then return nil end
		if not IsMethod(w._kind, key) then error(("no method %s:%s"):format(w._kind, key), 2) end
		return special[key] or function() end
	end

	-- Units ------------------------------------------------------------------------------------
	local function Unit(token)
		if token == "player" then return C.units[1] end
		if token == "target" then return nil end
		local kind, index = tostring(token):match("^(%a+)(%d+)$")
		index = tonumber(index)
		if kind == "raid" and C.raid then return C.units[index] end
		if kind == "party" and not C.raid then return C.units[index + 1] end
	end
	C.Unit = Unit
	function C.Token(index)
		return C.raid and "raid" .. index or index == 1 and "player" or "party" .. (index - 1)
	end
	for i, unit in ipairs(C.units) do
		unit.guid = unit.guid or "Player-1-" .. i
		unit.level = unit.level or 60
		unit.auras = unit.auras or {}
		unit.name = unit.last and unit.first .. " " .. unit.last or unit.first
	end

	local POINT_TREES = { points = nil }
	local function PointsOf(config)
		if config == -1 then return C.inspected and C.inspected.points and C.inspected or nil end
		return C.units[1].points and C.units[1] or nil
	end

	-- Globals ------------------------------------------------------------------------------------
	for _, name in ipairs({ "assert", "error", "ipairs", "pairs", "next", "select", "type", "tostring", "tonumber", "unpack",
		"math", "string", "table", "setmetatable", "getmetatable", "pcall", "xpcall", "bit", "rawget", "rawset", "loadstring" }) do
		env[name] = _G[name]
	end
	env._G = env
	env.getfenv = function() return env end
	env.math = setmetatable({}, { __index = math })
	env.tinsert, env.strfind, env.strmatch, env.format = table.insert, string.find, string.match, string.format
	env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
	env.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	env.strsplit = function(sep, text)
		local out = {}
		for part in (text .. sep):gmatch("(.-)" .. sep) do out[#out + 1] = part end
		return unpack(out)
	end
	local function CopyTable(t) local c = {} for k, v in pairs(t) do c[k] = type(v) == "table" and CopyTable(v) or v end return c end
	env.CopyTable = CopyTable
	env.print = function(...) local t = { ... } for i = 1, #t do t[i] = tostring(t[i]) end C.printed[#C.printed + 1] = table.concat(t, " ") end
	env.time = function() return C.clock + math.floor(C.now) end
	env.GetTime = function() return C.now end
	env.date = os.date
	env.debugstack = function() return "" end
	env.geterrorhandler = function() return error end
	env.securecallfunction = function(f, ...) return f(...) end
	env.issecretvalue = function(v) return v == SECRET end
	env.InCombatLockdown = function() return C.combat end
	env.GetLocale = function() return "enUS" end
	env.UNKNOWNOBJECT, env.YES, env.NO, env.STANDARD_TEXT_FONT = "Unknown", "Yes", "No", "font.ttf"
	env.LE_PARTY_CATEGORY_INSTANCE = 2
	env.Constants = { TraitConsts = { INSPECT_TRAIT_CONFIG_ID = -1 } }
	env.RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 0.5, b = 0.5 } end })
	env.LOCALIZED_CLASS_NAMES_MALE = {}
	env.CLASS_ICON_TCOORDS = setmetatable({}, { __index = function() return { 0, 0.25, 0, 0.25 } end })
	env.StaticPopupDialogs, env.SlashCmdList, env.UISpecialFrames = {}, {}, {}
	env.StaticPopup_Show = function(name) C.popup = env.StaticPopupDialogs[name] end
	env.ReloadUI = function() C.reloaded = true end
	env.GetBuildInfo = function() return "1.60.1", "71619", "", 16001 end
	env.GetCursorPosition = function() return 50, 50 end

	env.UIParent = nil
	env.CreateFrame = function(kind, name, parent, template)
		assert(INHERITS[kind], "frame type " .. tostring(kind))
		return NewWidget(kind, name, parent, template)
	end
	env.UIParent = NewWidget("Frame", nil, nil)
	env.UIParent._w, env.UIParent._h = 1920, 1080
	env.Minimap = NewWidget("Frame", nil, env.UIParent)
	env.SecureHandlerSetFrameRef = function(frame, label, ref)
		Protect(frame, "SetFrameRef")
		frame._attr["frameref-" .. label] = assert(ref)
	end
	env.GameTooltip = { SetOwner = function() C.tooltip = {} end, Show = function() end, Hide = function() end,
		AddLine = function(_, text) assert(text, "AddLine(nil)") C.tooltip[#C.tooltip + 1] = text end,
		AddDoubleLine = function(_, a, b) assert(a and b, "AddDoubleLine(nil)") C.tooltip[#C.tooltip + 1] = a .. " | " .. b end }
	local function Menu()
		local menu = { items = {} }
		local function Item(text, ...) assert(text) local item = { text = text, args = { ... }, AddInitializer = function() end } menu.items[#menu.items + 1] = item return item end
		function menu:CreateTitle(text) return Item(text) end
		function menu:CreateButton(text, func) return Item(text, func) end
		function menu:CreateRadio(text, is, set, data) is(data) return Item(text, is, set, data) end
		function menu:CreateCheckbox(text, is, set, data) is(data) return Item(text, is, set, data) end
		function menu:CreateDivider() end
		function menu:SetScrollMode() end
		return menu
	end
	env.MenuUtil = { CreateContextMenu = function(owner, build) C.menu = Menu() build(owner, C.menu) end }
	env.ColorPickerFrame = { SetupColorPickerAndShow = function(_, info) C.picker = info end, GetColorRGB = function() return 0.1, 0.2, 0.3 end }

	env.C_Timer = {
		After = function(delay, func) C.timers[#C.timers + 1] = { at = C.now + delay, func = func } end,
		NewTicker = function(delay, func)
			local ticker = { at = C.now + delay, every = delay, func = func }
			ticker.Cancel = function() ticker.dead = true end
			C.timers[#C.timers + 1] = ticker
			return ticker
		end,
	}

	env.UnitName = function(token) local u = Unit(token) if u then return u.first, u.last end end
	env.UnitExists = function(token) return Unit(token) ~= nil end
	env.UnitClass = function(token) local u = Unit(token) if u then return u.class, u.class end end
	env.UnitGUID = function(token) local u = Unit(token) return u and u.guid end
	env.UnitLevel = function(token) local u = Unit(token) return u and u.level or 0 end
	env.UnitIsUnit = function(a, b) return Unit(a) ~= nil and Unit(a) == Unit(b) end
	env.UnitIsConnected = function(token) return not Unit(token).offline end
	env.UnitIsDeadOrGhost = function(token) return Unit(token).dead or false end
	env.UnitIsVisible = function(token) return not Unit(token).away end
	env.UnitIsPlayer = function(token) return Unit(token) ~= nil end
	env.UnitIsGroupLeader = function(token) return Unit(token).leader or false end
	env.UnitIsGroupAssistant = function(token) return Unit(token).assistant or false end
	env.IsInGroup = function(category) return category ~= 2 and #C.units > 1 end
	env.IsInRaid = function() return C.raid or false end
	env.GetNumGroupMembers = function() return #C.units > 1 and #C.units or 0 end
	env.GetRaidRosterInfo = function(i) return C.units[i].first, 0, C.units[i].subgroup or math.ceil(i / 5) end
	env.IsMounted = function() return C.mounted or false end
	env.CanInspect = function(token) return not Unit(token).far end
	env.NotifyInspect = function(token)
		local u = Unit(token)
		C.notified[#C.notified + 1] = u.name
		C.timers[#C.timers + 1] = { at = C.now + 0.2, func = function() C.inspected = u C.Fire("INSPECT_READY", u.guid) end }
	end
	env.ClearInspectPlayer = function() C.inspected = nil end
	env.Ambiguate = function(name) return (name:gsub("%-Realm$", "")) end

	-- Key bindings. bound: key -> action; savedBindings counts the saves.
	C.bound, C.savedBindings = {}, 0
	env.C_KeyBindings = { GetBindingContextForAction = function() return nil end }
	env.GetBindingKey = function(action)
		local keys = {}
		for key, other in pairs(C.bound) do if other == action then keys[#keys + 1] = key end end
		table.sort(keys)
		return unpack(keys)
	end
	env.GetBindingAction = function(key) return C.bound[key] or "" end
	env.SetBinding = function(key, action)
		assert(not C.combat, "SetBinding in combat")
		if key == "FORBIDDEN" then return false end
		C.bound[key] = action
		return true
	end
	env.SaveBindings = function(set) assert(set) C.savedBindings = C.savedBindings + 1 end
	env.GetCurrentBindingSet = function() return 1 end
	env.GetBindingText = function(key) return key end
	env.GetBindingName = function(action) return "Name of " .. action end
	env.GetConvertedKeyOrButton = function(key) return ({ LeftButton = "BUTTON1", RightButton = "BUTTON2", MiddleButton = "BUTTON3" })[key] or key:upper() end
	env.IsKeyPressIgnoredForBinding = function(key) return key:match("SHIFT$") ~= nil or key:match("CTRL$") ~= nil or key == "UNKNOWN" end
	env.CreateKeyChordStringUsingMetaKeyState = function(key) return (C.shift and "SHIFT-" or "") .. key end

	env.C_AddOns = { IsAddOnLoaded = function(name) return C.addons[name] or false end,
		DisableAddOn = function(name) C.disabled = name end }
	env.C_ChatInfo = {
		InChatMessagingLockdown = function() return C.lockdown end,
		RegisterAddonMessagePrefix = function() return true end,
		IsAddonMessagePrefixRegistered = function() return true end,
		SendAddonMessage = function(prefix, text, channel)
			assert(not C.lockdown, "addon message in lockdown")
			assert(#text <= 255, "message too long")
			C.sent[#C.sent + 1] = { prefix = prefix, text = text, channel = channel }
		end,
		SendChatMessage = function(text) assert(#text <= 255) C.chat[#C.chat + 1] = text end,
	}
	env.ChatThrottleLib = { SendAddonMessage = function(_, _, prefix, text, channel) env.C_ChatInfo.SendAddonMessage(prefix, text, channel) end }
	env.C_ClassTalents = { GetActiveConfigID = function() return 77 end }
	env.C_Traits = {
		GetGroupCurrencyInfo = function(config, groups)
			local u = PointsOf(config)
			if not u or C.noCurrency then return {} end
			local out = {}
			for i, group in ipairs(groups) do out[i] = { traitNodeGroupID = group, currencyInfos = { { spent = u.points[i] } } } end
			return out
		end,
		GetConfigInfo = function(config) return PointsOf(config) and { treeIDs = { 5 } } or nil end,
		GetTreeNodes = function() return { 1, 2, 3 } end,
		GetNodeInfo = function(config, node)
			local u = PointsOf(config)
			return { ranksPurchased = u.points[node], groupIDs = { 99999, C.ns.Data.SPECS[u.class][node] } }
		end,
	}
	env.C_UIFileAsset = setmetatable({}, { __index = function() return function() return true end end })
	env.C_Item = { GetItemCount = function() return C.symbols end, RequestLoadItemDataByID = function() C.requested = true end,
		GetItemNameByID = function(id) if not C.noItemNames then return "Item" .. id end end }
	-- The campfire buff's text has a line for each feature that YOU have, whoever's buff it is. The number
	-- is 0 while that player has the blessing.
	local TEXT = { might = "%s: Melee Attack Power increased by %d.", wisdom = "%s: Restores %d Mana every 5 seconds.", kings = "%s: All stats increased by %d%%." }
	local function CampOf(unit) for _, aura in ipairs(unit.auras) do if aura.camp then return aura end end end
	function C.Sit(index, ago, minutes, ...)
		local unit = C.units[index]
		for i = #unit.auras, 1, -1 do if unit.auras[i].camp then table.remove(unit.auras, i) end end
		table.insert(unit.auras, { spellId = 1229741, auraInstanceID = 700 + index, duration = minutes * 60, expirationTime = C.now + (minutes - ago) * 60, camp = { ... } })
	end
	env.C_TooltipInfo = { GetUnitAuraByAuraInstanceID = function(token, id)
		if C.secret then return SECRET end
		local unit, mine = Unit(token), CampOf(C.units[1])
		local theirs = CampOf(unit)
		assert(theirs and theirs.auraInstanceID == id, "no such aura")
		local text = "Gained the following camp benefits:\n\n"
		for _, key in ipairs(mine and mine.camp or {}) do
			local value = 9
			for _, aura in ipairs(unit.auras) do
				local info = C.ns.Data.blessingBySpell[aura.spellId]
				if info and info.key == key then value = 0 end
			end
			text = text .. TEXT[key]:format(C.noItemNames and C.ns.Data.campFeatures[key].name or "Item" .. C.ns.Data.campFeatures[key].item, value) .. "\n"
		end
		return { lines = { { leftText = "Camp Benefits" }, { leftText = text }, { leftText = "Cast by Fish Bowl 9" } } }
	end }
	env.C_Spell = {
		GetSpellName = function(id) return "Spell" .. id end,
		GetSpellTexture = function(id) return id end,
		-- Greater Blessings need a symbol, unless the legacy talent is active.
		IsSpellUsable = function(id)
			local info = C.ns.Data.blessingBySpell[id]
			local reagents = not (info and info.greater) or C.symbols > 0 or C.reagentEconomy or false
			return reagents and not C.noMana and not C.mounted, C.noMana or false
		end,
		IsSpellInRange = function(_, token) if C.secret then return SECRET end return not Unit(token).far end,
	}
	env.C_SpellBook = { IsSpellKnownOrInSpellBook = function(id) return C.spells[id] or false end }
	env.C_Secrets = { ShouldSpellAuraBeSecret = function() return C.secret end }
	env.C_UnitAuras = {
		GetAuraDataByIndex = function(token, index)
			local aura = Unit(token).auras[index]
			if aura and C.secret then return SECRET end
			return aura
		end,
		GetUnitAuraBySpellID = function(token, spell)
			if C.secret then error("secret") end
			for _, aura in ipairs(Unit(token).auras) do if aura.spellId == spell then return aura end end
		end,
	}

	local OPTIONAL = { InspectFrame = true, SealedAndBlessedDB = true, SealedAndBlessedCharDB = true, LibStub = true, LibSharedMedia = true,
		EllesmereUI = true, SealedAndBlessedNext = true, LSM_LCID = true, WOW_PROJECT_ID = true }
	setmetatable(env, { __index = function(_, key)
		if OPTIONAL[key] or tostring(key):match("^SealedAndBlessed") or tostring(key):match("^LOCALE") then return nil end
		error("unknown global " .. tostring(key), 2)
	end })

	-- Driving it ------------------------------------------------------------------------------------
	function C.Fire(event, ...)
		for _, frame in ipairs(C.frames) do
			if frame._events and frame._events[event] then frame._scripts.OnEvent(frame, event, ...) end
		end
	end
	function C.Run(seconds)
		local stop = C.now + seconds
		for _ = 1, 100000 do
			local first
			for i, timer in ipairs(C.timers) do
				if not timer.dead and timer.at <= stop and (not first or timer.at < C.timers[first].at) then first = i end
			end
			if not first then break end
			local timer = C.timers[first]
			C.now = math.max(C.now, timer.at)
			if timer.every then timer.at = timer.at + timer.every else table.remove(C.timers, first) end
			timer.func()
		end
		C.now = stop
	end
	function C.Load()
		local ns = {}
		C.ns = ns
		if options.saved then env.SealedAndBlessedDB, env.SealedAndBlessedCharDB = options.saved[1], options.saved[2] end
		local files = {}
		for _, file in ipairs(FILES) do files[#files + 1] = file end
		for line in io.lines("SealedAndBlessed.toc") do
			line = line:gsub("\r", "")
			if line:match("^%w+%.lua$") then files[#files + 1] = line end
		end
		for _, file in ipairs(files) do
			local chunk = assert(loadfile(file))
			setfenv(chunk, env)
			chunk("SealedAndBlessed", ns)
		end
		C.Fire("PLAYER_LOGIN")
		C.Fire("PLAYER_ENTERING_WORLD")
		C.Run(5)
		return ns
	end
	function C.Click(frame, button) frame._scripts.OnClick(frame, button or "LeftButton") end
	function C.Hover(frame) frame._scripts.OnEnter(frame) return table.concat(C.tooltip, "\n") end
	function C.Say(index, prefix, text) C.Fire("CHAT_MSG_ADDON", prefix, text, C.raid and "RAID" or "PARTY", C.units[index].name) end
	function C.Texts(prefix) local out = {} for _, m in ipairs(C.sent) do if not prefix or m.prefix == prefix then out[#out + 1] = m.text end end return out end
	-- A spell the player finishes casting on a unit, as the game would report it.
	function C.Cast(spell, targetIndex, noAura)
		local u = C.units[targetIndex]
		C.Fire("UNIT_SPELLCAST_SENT", "player", u.name, "cast" .. C.now, spell)
		if not noAura then C.Bless(spell, targetIndex, 1) end
		local info = C.ns.Data.blessingBySpell[spell]
		if info and info.greater and not C.reagentEconomy then C.symbols = math.max(0, C.symbols - 1) end
		C.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast" .. C.now, spell)
		C.Fire("BAG_UPDATE_DELAYED")
	end
	-- Puts a blessing on as the server does: Greater on the whole class, replacing the caster's others.
	function C.Bless(spell, targetIndex, casterIndex)
		local info = C.ns.Data.blessingBySpell[spell]
		for i, u in ipairs(C.units) do
			if i == targetIndex or (info.greater and u.class == C.units[targetIndex].class) then
				for j = #u.auras, 1, -1 do
					local a = u.auras[j]
					local other = C.ns.Data.blessingBySpell[a.spellId]
					if other and (a.by == casterIndex or other.key == info.key) then table.remove(u.auras, j) end
				end
				table.insert(u.auras, { spellId = spell, expirationTime = C.now + (C.blessingDuration or 3600), duration = C.blessingDuration or 3600, sourceUnit = C.Token(casterIndex), by = casterIndex })
				C.Fire("UNIT_AURA", C.Token(i))
			end
		end
	end
	return C
end

Mock.SECRET = SECRET
return Mock
