local T = ...
local Mock = assert(loadfile("tests/mock.lua"))()

-- 1 is you. A paladin who is neither leader nor assistant.
local function Group(change)
	local units = {
		{ first = "Anna", last = "Bright", class = "PALADIN", points = { 0, 0, 51 } },
		{ first = "Bo", last = "Stone", class = "PALADIN", leader = true, points = { 51, 0, 0 } },
		{ first = "Cid", class = "PALADIN", points = { 51, 0, 0 } },
		{ first = "Dot", last = "Leaf", class = "DRUID", points = { 0, 0, 51 } },
		{ first = "Eve", last = "Leaf", class = "ROGUE", points = { 0, 51, 0 } },
	}
	local spells = { [25291] = true, [19742] = true, [20217] = true, [25782] = true, [25898] = true, [7294] = true, [465] = true, [21082] = true, [20166] = true }
	local C = Mock.New({ units = units, raid = true, spells = spells })
	if change then change(C) end
	return C, C.Load()
end

local function Has(list, text)
	for _, one in ipairs(list) do if one == text then return true end end
	error("not sent: " .. text .. "\n  got: " .. table.concat(list, "\n       "), 2)
end

T.test("on joining: asks, and tells about itself in PallyPower's format", function()
	local C = Group()
	local sent = C.Texts("PLPWR")
	Has(sent, "REQ")
	-- wisdom rank 1, might rank 7, kings rank 1, nothing assigned
	Has(sent, "SELF 107010nnnnnn@nnnnnnnnn")
	Has(sent, "ASELF 1010nnnnnnnnnn@0")
	Has(sent, "FREEASSIGN NO | SYMCOUNT 20 | COOLDOWNS:n:n:n:n")
	Has(C.Texts("BLESSED1"), "R")
	Has(C.Texts("BLESSED1"), "H;1.0.0;11559;wisdom,crusader;-")
end)

T.test("a PallyPower leader assigns you", function()
	local C, ns = Group()
	local own = ns.State.own
	C.Say(2, "PLPWR", "ASSIGN Anna Bright 4 2")
	T.eq(own.assign.DRUID, "might", "druids")
	C.Say(2, "PLPWR", "NASSIGN Anna_Bright 4 Dot_Leaf 1")
	T.eq(own.singles["Dot Leaf"], "wisdom", "single")
	C.Say(2, "PLPWR", "AASSIGN Anna Bright 2")
	T.eq(own.aura, "retribution", "aura")
	T.eq(C.env.SealedAndBlessedCharDB.aura, "retribution", "saved aura")
	T.eq(C.env.SealedAndBlessedCharDB.assign.DRUID, "might", "saved")
	C.Say(2, "PLPWR", "PASSIGN Anna Bright@333333333")
	T.eq(own.assign.SHAMAN, "kings", "row")
	C.Say(2, "PLPWR", "NASSIGN Anna_Bright 4 Dot_Leaf 0")
	T.eq(own.singles["Dot Leaf"], nil, "single removed")
	C.Say(2, "PLPWR", "CLEAR")
	T.eq(next(own.assign), nil, "cleared")
	T.eq(own.aura, nil, "aura cleared")
end)

T.test("someone without rights can't change you, until Free Assignment is on", function()
	local C, ns = Group()
	local own = ns.State.own
	C.Say(3, "PLPWR", "ASSIGN Anna Bright 4 2")
	C.Say(3, "PLPWR", "PASSIGN Anna Bright@333333333")
	C.Say(3, "PLPWR", "NASSIGN Anna_Bright 4 Dot_Leaf 1")
	C.Say(3, "PLPWR", "MASSIGN Anna Bright 3")
	C.Say(3, "PLPWR", "AASSIGN Anna Bright 2")
	C.Say(3, "BLESSED1", "J;Anna Bright;wisdom")
	T.eq(next(own.assign), nil, "assign")
	T.eq(next(own.singles), nil, "singles")
	T.eq(own.aura, nil, "aura")
	T.eq(own.seal, nil, "seal")
	ns.State:SetFree(true)
	Has(C.Texts("PLPWR"), "FREEASSIGN YES | SYMCOUNT 20 | COOLDOWNS:n:n:n:n")
	C.Say(3, "PLPWR", "ASSIGN Anna Bright 4 2")
	C.Say(3, "BLESSED1", "J;Anna Bright;wisdom")
	T.eq(own.assign.DRUID, "might", "assign")
	T.eq(own.seal, "wisdom", "seal")
	-- Clearing from someone without rights only touches who allows it.
	ns.State.paladins["Bo Stone"].assign.MAGE = "kings"
	C.Say(3, "PLPWR", "CLEAR")
	T.eq(own.assign.DRUID, nil, "own row cleared")
	T.eq(ns.State.paladins["Bo Stone"].assign.MAGE, "kings", "leader's row kept")
end)

T.test("a sender outside the group is ignored", function()
	local C, ns = Group()
	C.Fire("CHAT_MSG_ADDON", "PLPWR", "ASSIGN Anna Bright 4 2", "WHISPER", "Stranger")
	T.eq(ns.State.own.assign.DRUID, nil, "assign")
end)

T.test("sender names: dash, realm, or first name only", function()
	local _, ns = Group()
	T.eq(ns.Roster:Resolve("Bo Stone"), "Bo Stone")
	T.eq(ns.Roster:Resolve("Bo-Stone"), "Bo Stone")
	T.eq(ns.Roster:Resolve("Bo-Stone-Realm"), "Bo Stone")
	T.eq(ns.Roster:Resolve("Bo"), "Bo Stone")
	T.eq(ns.Roster:Resolve("Cid-Realm"), "Cid")
	T.eq(ns.Roster:Resolve("Nobody"), nil)
end)

T.test("changing others needs rights here too", function()
	local C, ns = Group()
	C.sent = {}
	ns.State:SetBlessing("Bo Stone", "MAGE", "kings")
	T.eq(ns.State.paladins["Bo Stone"].assign.MAGE, nil, "refused")
	T.eq(#C.sent, 0, "nothing sent")
	C.Say(2, "PLPWR", "FREEASSIGN YES | SYMCOUNT 5 | COOLDOWNS:n:n:n:n")
	ns.State:SetBlessing("Bo Stone", "MAGE", "kings")
	T.eq(ns.State.paladins["Bo Stone"].assign.MAGE, "kings", "allowed")
	Has(C.Texts("PLPWR"), "ASSIGN Bo Stone 7 3")
end)

T.test("another paladin's own message fills their row", function()
	local C, ns = Group()
	C.Say(2, "PLPWR", "SELF 6070nnnnnnnn@3nnnnnnn1")
	local row = ns.State.paladins["Bo Stone"]
	T.eq(row.assign.WARRIOR, "kings")
	T.eq(row.assign.SHAMAN, "wisdom")
	T.eq(row.known.kings, nil, "kings unknown")
	T.eq(row.heard, true)
	C.Say(2, "BLESSED1", "H;0.1.0;11541;wisdom,light;light")
	T.eq(row.seal, "light")
	T.eq(ns.Inspect:SpecOf(ns.Roster.byName["Bo Stone"]), 11541, "spec from their addon")
end)

T.test("garbage does no harm", function()
	local C = Group()
	for _, text in ipairs({ "", "X", "H", "H;;;;", "J", "J;Bo Stone", "J;;", "J;Bo Stone;banana", ";;;;;", "H;1;99999;a,b;c" }) do C.Say(2, "BLESSED1", text) end
	for _, text in ipairs({ "", "SELF", "SELF x", "ASSIGN", "ASSIGN Bo 99 3", "NASSIGN @@@", "PASSIGN @", "FREEASSIGN" }) do C.Say(2, "PLPWR", text) end
	C.Fire("CHAT_MSG_ADDON", Mock.SECRET, Mock.SECRET, "RAID", Mock.SECRET)
	C.Fire("CHAT_MSG_ADDON", "PLPWR", Mock.SECRET, "RAID", "Bo Stone")
end)

T.test("messages wait while the game blocks them", function()
	local C, ns = Group()
	C.sent, C.lockdown = {}, true
	ns.State:SetBlessing("Anna Bright", "MAGE", "kings")
	ns.State:SetBlessing("Anna Bright", "MAGE", "might")
	ns.State:SetSeal("Anna Bright", "crusader")
	T.eq(#C.sent, 0, "sent in lockdown")
	T.eq(ns.Sync:HeldCount(), 3, "waiting")
	C.lockdown = false
	C.Fire("ADDON_RESTRICTION_STATE_CHANGED", 1, 0)
	C.Run(2)
	T.eq(C.sent[1].text, "ASSIGN Anna Bright 7 3")
	T.eq(C.sent[2].text, "ASSIGN Anna Bright 7 2")
	T.eq(C.sent[3].text, "J;Anna Bright;crusader")
end)

T.test("runs next to PallyPower without asking anything", function()
	local C, ns = Group(function(C) C.addons.PallyPower = true end)
	T.eq(C.popup, nil, "question")
	Has(C.Texts("PLPWR"), "REQ")
	-- A leader's change arrives as usual.
	C.Say(2, "PLPWR", "ASSIGN Anna Bright 4 2")
	T.eq(ns.State.own.assign.DRUID, "might")
	-- PallyPower on this computer sends in your own name. That isn't taken over.
	C.Say(1, "PLPWR", "SELF 6070nnnnnnnn@333333333")
	T.eq(ns.State.own.assign.DRUID, "might")
	T.eq(ns.State.own.assign.MAGE, nil)
end)
