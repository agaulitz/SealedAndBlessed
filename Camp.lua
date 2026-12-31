local _, ns = ...

-- Campfire buffs that give the same as a blessing, so Auto-assign can give something else first.
--
-- The game has one buff for all of it, Camp Benefits. Everyone's can be seen, with the time left, but its
-- text lists only what the player who looks has too. What it lists counts, whoever's fire it was. A
-- blessing sets the campfire's version to 0 but leaves its line there, so casting one doesn't change what
-- is found here.
local Camp = {}
ns.Camp = Camp

local Data = ns.Data
local Readable = ns.Readable

local WORTH = 30 * 60 -- with less time left, the blessing would outlast it by too much

-- name -> { expires, keys = { key = true } }, as last read.
local buffs = {}

-- The names the features have in the text of the buff.
local function FeatureNames()
	local names = {}
	for key, feature in pairs(Data.campFeatures) do
		local name = C_Item.GetItemNameByID(feature.item)
		if not Readable(name) then
			C_Item.RequestLoadItemDataByID(feature.item)
			name = nil
		end
		names[key] = name or feature.name
	end
	return names
end

local function KeysIn(unit, aura)
	local keys = {}
	local ok, data = pcall(C_TooltipInfo.GetUnitAuraByAuraInstanceID, unit, aura.auraInstanceID)
	local lines = ok and Readable(data) and data.lines
	if not lines or not Readable(lines) then
		return keys
	end
	local names = FeatureNames()
	for _, line in ipairs(lines) do
		local text = Readable(line) and line.leftText
		for row in (Readable(text) and text or ""):gmatch("[^\r\n]+") do
			for key, name in pairs(names) do
				local first, last = row:find(name, 1, true)
				if first and row:sub(1, first - 1):match("^%s*$") and row:sub(last + 1):find("%d") then
					keys[key] = true
				end
			end
		end
	end
	return keys
end

-- Looks at a member again. What can't be seen now stays as it was.
local function Read(member)
	if not member.visible or not member.online then
		return
	end
	local ok, secret = pcall(C_Secrets.ShouldSpellAuraBeSecret, Data.CAMP_BENEFITS)
	if not ok or not Readable(secret) or secret then
		return
	end
	local fine, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, member.unit, Data.CAMP_BENEFITS)
	if not fine or issecretvalue(aura) then
		return
	end
	if not aura then
		buffs[member.name] = nil
	elseif Readable(aura.expirationTime) then
		buffs[member.name] = { expires = aura.expirationTime, keys = KeysIn(member.unit, aura) }
	end
end

local function Get(member)
	local buff = buffs[member.name]
	return buff and buff.expires > GetTime() and buff or nil
end

function Camp:Update()
	for _, member in ipairs(ns.Roster.members) do
		Read(member)
	end
end

-- The blessings a member needs less, because of the campfire: key -> true. Uses the last Update.
function Camp:Covered(member)
	local buff = Get(member)
	if buff and buff.expires - GetTime() >= WORTH then
		return buff.keys
	end
	return {}
end

-- For how many members a campfire counts now.
function Camp:Count()
	self:Update()
	local count = 0
	for _, member in ipairs(ns.Roster.members) do
		if next(self:Covered(member)) then
			count = count + 1
		end
	end
	return count
end

-- "Campfire, 43m: Might, Kings", without the names if none are listed, or nil without a campfire buff.
function Camp:Describe(member)
	local me = ns.Roster.byName[ns.me]
	if me then
		Read(me)
	end
	Read(member)
	local buff = Get(member)
	if not buff then
		return nil
	end
	local labels = {}
	for _, key in ipairs(Data.BLESSINGS) do
		if buff.keys[key] then
			labels[#labels + 1] = Data.blessings[key].label
		end
	end
	local text = "Campfire, " .. ns.FormatTime(buff.expires - GetTime())
	return #labels > 0 and text .. ": " .. table.concat(labels, ", ") or text
end
