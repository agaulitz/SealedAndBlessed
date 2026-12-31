local _, ns = ...

-- /sb probe: checks in the game what could not be checked outside it, and prints the answers.
local Probe = {}
ns.Probe = Probe

local Data = ns.Data

local function Answer(what, good, detail)
	local mark = good == nil and "|cffffcc00?|r" or good and "|cff55dd55OK|r" or "|cffff5555NO|r"
	print(("  %s %s%s"):format(mark, what, detail and ": " .. detail or ""))
end

local function Points(configID, class)
	local ok, points = pcall(ns.Inspect.ReadPoints, configID, class)
	if not ok then
		return false, tostring(points)
	end
	if not points then
		return false, "no data"
	end
	return true, table.concat(points, "/") .. " " .. Data.specNames[ns.Inspect.SpecFromPoints(points, class)]
end

function Probe:Run()
	local version, build, _, interface = GetBuildInfo()
	ns.Print(("probe, version %s, game %s (%s, %s)"):format(ns.version, version, build, interface))

	-- Talents
	local _, class = UnitClass("player")
	Answer("Your talents", Points(C_ClassTalents.GetActiveConfigID(), class))
	local known, total, sources = 0, 0, {}
	for _, member in ipairs(ns.Roster.members) do
		if not member.isMe then
			total = total + 1
			local spec, source = ns.Inspect:SpecOf(member)
			if spec then
				known = known + 1
				sources[source] = (sources[source] or 0) + 1
			end
		end
	end
	local parts = {}
	for source, count in pairs(sources) do
		parts[#parts + 1] = count .. " " .. source
	end
	Answer("Specs of others", total > 0 and known > 0 or nil,
		total == 0 and "join a group to test" or ("%d of %d known (%s)"):format(known, total, table.concat(parts, ", ")))

	-- Buffs
	local unit = UnitIsPlayer("target") and "target" or "player"
	local index, readable, hidden = 1, 0, 0
	while index < 80 do
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, "HELPFUL")
		if not ok or not aura then
			break
		end
		if ns.Readable(aura) and ns.Readable(aura.spellId) then
			readable = readable + 1
		else
			hidden = hidden + 1
		end
		index = index + 1
	end
	Answer("Buffs on " .. unit .. (InCombatLockdown() and " in combat" or " out of combat"),
		hidden == 0, ("%d readable, %d hidden"):format(readable, hidden))
	local ok, secret = pcall(C_Secrets.ShouldSpellAuraBeSecret, Data.blessings.kings.greater[1][1])
	Answer("Blessings readable now", ok and not secret)

	-- Campfire buffs.
	local others = 0
	for _, member in ipairs(ns.Roster.members) do
		local fine, camp = pcall(C_UnitAuras.GetUnitAuraBySpellID, member.unit, Data.CAMP_BENEFITS)
		if fine and ns.Readable(camp) then
			others = others + (member.isMe and 0 or 1)
			if member.isMe or others <= 3 then
				Answer(member.isMe and "Your campfire buff" or ns.ClassName(member.class) .. "'s campfire buff",
					ns.Readable(camp.duration) and camp.duration > 0, ("%s, lasts %s"):format(
					ns.Camp:Describe(member) or "not read", ns.Readable(camp.duration) and ns.FormatTime(camp.duration) or "hidden"))
			end
		end
	end
	Answer("Campfires that count", nil, ("%d players in all, %d others have a campfire buff"):format(ns.Camp:Count(), others))

	-- Messages
	local _, prefix = pcall(C_ChatInfo.IsAddonMessagePrefixRegistered, ns.Sync.PREFIX)
	Answer("Message prefix", prefix == true)
	Answer("Messages allowed now", not C_ChatInfo.InChatMessagingLockdown(), ns.Sync:HeldCount() .. " waiting")

	-- Texture
	local hasMinimalist = false
	for _, name in ipairs(ns.Skin.Textures()) do
		hasMinimalist = hasMinimalist or name == "Minimalist"
	end
	Answer("Minimalist texture", true, hasMinimalist and "from another addon" or "not found, using Sealed & Blessed's own")

	-- Spells and buttons
	local own = ns.State.own
	if not own then
		Answer("Casting", nil, "you are not a paladin")
		return
	end
	local spells = {}
	for _, key in ipairs(Data.BLESSINGS) do
		if own.known[key] then
			spells[#spells + 1] = Data.blessings[key].label .. " " .. own.known[key].rank .. (own.greater[key] and "+G" or "")
		end
	end
	Answer("Blessings you know", #spells > 0, table.concat(spells, ", "))
	for _, key in ipairs(Data.BLESSINGS) do
		local spell = own.greater[key]
		if spell then
			local usable, noMana = C_Spell.IsSpellUsable(spell)
			Answer("Greater " .. Data.blessings[key].label .. " can be cast now", ns.Yes(usable),
				("%d Symbols of Kings, Greater Blessings %s%s"):format(own.symbols,
					ns.charDB.greaterCosts == nil and "not cast yet" or ns.charDB.greaterCosts and "use them up" or "are free",
					ns.Yes(noMana) and ", not enough mana" or ""))
		end
	end
	for _, key in ipairs(Data.CLASSES) do
		local button = _G["SealedAndBlessedClass" .. key]
		if button and button:IsShown() then
			print("  " .. key .. ": " .. (button:GetAttribute("macrotext1") or tostring(button:GetAttribute("spell1"))))
		end
	end
end
