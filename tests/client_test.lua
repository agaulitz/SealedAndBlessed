local T = ...
local Mock = assert(loadfile("tests/mock.lua"))()

local ALL = { [25291] = true, [19838] = true, [19837] = true, [25290] = true, [20217] = true, [25782] = true, [25916] = true, [25918] = true,
	[25898] = true, [10301] = true, [10293] = true, [19746] = true, [20308] = true, [20357] = true, [20349] = true }

local function Raid(options)
	options = options or {}
	local units = {
		{ first = "Anna", last = "Bright", class = "PALADIN", points = { 0, 0, 51 }, assistant = options.assistant ~= false },
		{ first = "Bo", last = "Stone", class = "PALADIN", points = { 51, 0, 0 }, leader = true },
		{ first = "Fay", last = "Claw", class = "DRUID", points = { 0, 51, 0 } },
		{ first = "Fin", last = "Claw", class = "DRUID", points = { 0, 51, 0 } },
		{ first = "Rea", last = "Leaf", class = "DRUID", points = { 0, 0, 51 } },
		{ first = "Roy", last = "Leaf", class = "DRUID", points = { 0, 0, 51 } },
		{ first = "Sly", class = "ROGUE", points = { 0, 51, 0 } },
		{ first = "Sue", class = "ROGUE", points = { 51, 0, 0 } },
		{ first = "Max", class = "MAGE", points = { 51, 0, 0 } },
	}
	local C = Mock.New({ units = units, raid = true, spells = options.spells or ALL, saved = options.saved, symbols = options.symbols })
	return C, C.Load()
end

T.test("inspects everyone and finds their specs", function()
	local C, ns = Raid()
	C.Run(60)
	for i, unit in ipairs(C.units) do
		local member = ns.Roster.byName[unit.name]
		local spec, source = ns.Inspect:SpecOf(member)
		local best = unit.points[1] == 51 and 1 or unit.points[2] == 51 and 2 or 3
		T.eq(spec, ns.Data.SPECS[unit.class][best], unit.name)
		T.eq(source, i == 1 and "own" or "inspect", unit.name)
	end
	T.eq(#C.notified, 8, "one inspection each")
	T.eq(ns.Inspect:Describe(ns.Roster.byName["Rea Leaf"]), "Restoration (0/0/51)")
end)

T.test("counts talent ranks when the game gives no totals", function()
	local C = Mock.New({ units = { { first = "A", class = "ROGUE", points = { 5, 40, 6 } }, { first = "B", class = "DRUID", points = { 0, 8, 43 } } } })
	C.noCurrency = true
	local ns = C.Load()
	C.Run(10)
	T.eq(ns.Inspect:SpecOf(ns.Roster.byName.A), 11573)
	T.eq(ns.Inspect:SpecOf(ns.Roster.byName.B), 11340)
end)

T.test("no inspecting in combat, or over an open inspect window", function()
	local C, ns = Raid()
	C.Run(60)
	local count = #C.notified
	C.combat = true
	C.clock = C.clock + 7200
	ns.Inspect:Wake()
	C.Run(20)
	T.eq(#C.notified, count, "in combat")
	C.combat = false
	C.env.InspectFrame = { IsShown = function() return true end }
	C.Run(20)
	T.eq(#C.notified, count, "window open")
	C.env.InspectFrame = nil
	C.Run(60)
	T.eq(#C.notified, count + 8, "afterwards")
end)

T.test("a manual spec wins", function()
	local C, ns = Raid()
	C.Run(60)
	ns.Inspect:SetOverride("Rea Leaf", 11347)
	T.eq(ns.Inspect:SpecOf(ns.Roster.byName["Rea Leaf"]), 11347)
end)

local function Assigned(options)
	local C, ns = Raid(options)
	C.Run(60)
	ns.State:AutoAssign()
	C.Run(1)
	return C, ns
end

T.test("auto-assign: your druid example, with auras and seals", function()
	local C, ns = Assigned()
	local anna, bo = ns.State.paladins["Anna Bright"], ns.State.paladins["Bo Stone"]
	local might, kings = anna, bo
	if bo.assign.DRUID == "might" then might, kings = bo, anna end
	T.eq(might.assign.DRUID, "might")
	T.eq(kings.assign.DRUID, "kings")
	T.eq(might.singles["Rea Leaf"], "wisdom")
	T.eq(might.singles["Roy Leaf"], "wisdom")
	T.eq(anna.aura, "retribution")
	T.eq(bo.aura, "concentration")
	T.eq(anna.seal, "crusader")
	T.eq(bo.seal, "wisdom")
	-- And it was sent in a form PallyPower reads.
	local found = {}
	for _, text in ipairs(C.Texts("PLPWR")) do
		if text:match("^PASSIGN Bo Stone@") then found.row = true end
		if text:match("^NASSIGN .*Rea_Leaf 1") then found.single = true end
	end
	assert(found.row and found.single, "messages")
	local report = table.concat(ns.State:ReportLines(), "\n")
	assert(report:find("Judgement of the Crusader", 1, true) and report:find("single: Bo Wisdom, Rea Wisdom, Roy Wisdom", 1, true), report)
end)

T.test("auto-assign without rights changes only your own row", function()
	local _, ns = Assigned({ assistant = false })
	assert(next(ns.State.own.assign), "own row")
	T.eq(next(ns.State.paladins["Bo Stone"].assign), nil, "leader's row")
end)

T.test("auto-assign of one part leaves the rest", function()
	local _, ns = Assigned()
	local before = ns.State.own.assign.DRUID
	ns.State:SetAura("Anna Bright", nil)
	ns.State:SetSeal("Anna Bright", nil)
	ns.State:AutoAssign("auras")
	T.eq(ns.State.own.aura, "retribution")
	T.eq(ns.State.own.seal, nil)
	T.eq(ns.State.own.assign.DRUID, before)
end)

-- You are the one with Might and the two single Wisdoms.
local function MightDuty(options)
	local C, ns = Raid(options)
	C.Run(60)
	ns.State:SetBlessing("Anna Bright", "DRUID", "might")
	ns.State:SetBlessing("Anna Bright", "ROGUE", "might")
	ns.State:SetSingle("Anna Bright", "Rea Leaf", "wisdom")
	ns.State:SetSingle("Anna Bright", "Roy Leaf", "wisdom")
	ns.State:SetAura("Anna Bright", "retribution")
	ns.State:SetSeal("Anna Bright", "crusader")
	C.Run(2)
	return C, ns, C.env.SealedAndBlessedNext, C.env.SealedAndBlessedClassDRUID
end

T.test("Next: Greater first, then the singles, then done", function()
	local C, ns, nextButton, druid = MightDuty()
	T.eq(druid._attr.type1, "macro")
	T.eq(druid._attr.macrotext1, "/cast [@raid3,help,nodead][@raid4,help,nodead][@raid5,help,nodead][@raid6,help,nodead] Spell25916")
	T.eq(druid._attr.spell2, 25290, "right-click casts single Wisdom")
	T.eq(druid._attr.unit2, "raid5")
	T.eq(druid.status, "missing")
	T.eq(druid.status, "missing")
	local casts = {}
	for _ = 1, 8 do
		local spell = nextButton._attr.spell
		if not spell then break end
		local index = tonumber(nextButton._attr.unit:match("%d+"))
		casts[#casts + 1] = spell .. "@" .. index
		C.Cast(spell, index)
		C.Run(1.5)
	end
	T.eq(table.concat(casts, " "), "25916@7 25916@3 25290@5 25290@6", "casts")
	T.eq(druid.status, "good")
	T.eq(druid.rows[1].time._text, "60m")
	T.eq(nextButton.text._text, "Done")
end)

T.test("recasting a Greater makes the singles go missing again", function()
	local C, ns, nextButton, druid = MightDuty()
	C.Cast(25916, 3) C.Run(1) C.Cast(25290, 5) C.Run(1) C.Cast(25290, 6) C.Run(1)
	T.eq(druid.status, "good")
	C.Cast(25916, 3) C.Run(1)
	T.eq(druid.status, "missing")
end)

-- Everything is on, then raid4, one of two who get Might, dies and comes back without it.
local function OneShort(economy, lasts, saved)
	local C, ns, nextButton = MightDuty({ saved = saved })
	C.reagentEconomy = economy
	C.blessingDuration = 3600
	C.Cast(25290, 5) C.Run(1) C.blessingDuration = lasts
	C.Cast(25916, 3) C.Run(1.5) C.Cast(25916, 7) C.Run(1.5)
	C.blessingDuration = 3600
	C.Cast(25290, 5) C.Run(1.5) C.Cast(25290, 6) C.Run(4)
	T.eq(nextButton._attr.spell, nil)
	C.units[4].dead, C.units[4].auras = true, {}
	C.Fire("UNIT_FLAGS", "raid4") C.Fire("UNIT_AURA", "raid4") C.Run(1.5)
	T.eq(nextButton._attr.spell, nil, "nothing for the dead")
	C.units[4].dead = false
	C.Fire("UNIT_FLAGS", "raid4") C.Run(1.5)
	T.eq(nextButton._attr.unit, "raid4")
	return C, ns, nextButton
end

T.test("one player short: a single if the Greater costs a symbol and lasts no longer", function()
	local C, ns, nextButton = OneShort(nil, 3600)
	T.eq(ns.charDB.greaterCosts, true)
	T.eq(nextButton._attr.spell, 25291)
	C.Cast(25291, 4) C.Run(1.5)
	T.eq(nextButton._attr.spell, nil, "done, the other singles are still on")
	-- Two short is worth the symbol.
	for _, i in ipairs({ 3, 4 }) do C.units[i].auras = {} C.Fire("UNIT_AURA", "raid" .. i) end
	C.Run(1.5)
	T.eq(nextButton._attr.spell, 25916, "two short")
	-- The last symbol gone, nothing can pay for it.
	C.symbols = 0 C.Fire("BAG_UPDATE_DELAYED") C.Run(1.5)
	T.eq(nextButton._attr.spell, 25291, "no symbols")
end)

T.test("one player short: the Greater with Permanence, Reagent Economy or both", function()
	for name, case in pairs({ permanence = { nil, 7200 }, economy = { true, 3600 }, both = { true, 7200 } }) do
		local C, ns, nextButton = OneShort(case[1], case[2])
		T.eq(ns.charDB.greaterCosts, not case[1], name)
		T.eq(nextButton._attr.spell, 25916, name)
		C.Cast(25916, 4) C.Run(1.5)
		T.eq(nextButton._attr.spell, 25290, name .. ": then the singles it replaced")
	end
end)

T.test("a changed Reagent Economy is noticed at the next Greater, and all of it is remembered", function()
	local C, ns, nextButton = OneShort(nil, 7200)
	C.reagentEconomy = true
	C.blessingDuration = 7200
	C.Cast(25916, 4) C.Run(4)
	T.eq(ns.charDB.greaterCosts, false, "free now")
	C.reagentEconomy = nil
	C.Cast(25916, 4) C.Run(4)
	T.eq(ns.charDB.greaterCosts, true, "costs again")
	-- Symbols bought in between say nothing.
	C.reagentEconomy = true
	C.blessingDuration = 7200
	C.Cast(25916, 4) C.symbols = C.symbols + 5 C.Run(4)
	T.eq(ns.charDB.greaterCosts, true, "bought some")
	local _, again = Raid({ saved = { C.env.SealedAndBlessedDB, C.env.SealedAndBlessedCharDB } })
	T.eq(again.charDB.greaterCosts, true)
	T.eq(again.charDB.greaterLasts, 7200)
end)

T.test("a class with one player gets a Greater, alone and in a raid", function()
	local C = Mock.New({ units = { { first = "Me", class = "PALADIN", points = { 0, 0, 51 } } }, spells = ALL })
	local ns = C.Load()
	C.Run(5) ns.State:AutoAssign() C.Run(2)
	T.eq(C.env.SealedAndBlessedNext._attr.spell, 25916, "alone")
	local D, raid = Raid()
	D.Run(60)
	raid.State:SetBlessing("Anna Bright", "MAGE", "might")
	D.Run(2)
	T.eq(D.env.SealedAndBlessedNext._attr.spell, 25916, "the only mage")
	T.eq(D.env.SealedAndBlessedNext._attr.unit, "raid9")
	-- Too low for the Greater rank, so that one gets a single.
	D.units[9].level = 41
	D.Fire("UNIT_LEVEL", "raid9") D.Run(2)
	T.eq(D.env.SealedAndBlessedNext._attr.spell, 19837, "level 41")
end)

T.test("singles that are the same for the whole class become one Greater", function()
	local C, ns, nextButton, druid = MightDuty()
	C.Cast(25916, 7) C.Run(1.5)
	ns.State:SetSingle("Anna Bright", "Fay Claw", "wisdom")
	C.Run(1.5)
	T.eq(nextButton._attr.spell, 25916, "one still wants Might")
	ns.State:SetSingle("Anna Bright", "Fin Claw", "wisdom")
	C.Run(1.5)
	T.eq(nextButton._attr.spell, 25918)
	assert(druid._attr.macrotext1:find("Spell25918", 1, true), druid._attr.macrotext1)
	C.Cast(25918, 3) C.Run(1.5)
	T.eq(nextButton._attr.spell, nil, "done")
	T.eq(druid.status, "good")
end)

-- A Greater Might on the druids that the game hides; how it stands after 65 minutes.
local function HiddenCast(C, ns)
	C.secret = true
	C.Cast(25916, 3, true) C.Run(3900)
	local status = ns.Tracker:Status(ns.Roster.byName["Fay Claw"], "might")
	C.secret = false
	return status
end

T.test("without Permanence a Greater Blessing lasts an hour", function()
	local C, ns = MightDuty()
	T.eq(HiddenCast(C, ns), "missing", "nothing read yet")
	C.Cast(25916, 3) C.Run(1.5)
	T.eq(HiddenCast(C, ns), "missing", "read as an hour")
	-- Another paladin's talent says nothing about yours.
	C.blessingDuration = 7200
	C.Bless(25898, 3, 2) C.Run(1.5)
	T.eq(HiddenCast(C, ns), "missing", "the other paladin has it")
end)

T.test("with Permanence a Greater Blessing lasts two hours, until the talent is dropped", function()
	local C, ns, _, druid = MightDuty()
	C.Cast(25916, 7) C.Run(60) -- a rogue, still from before the talent
	C.blessingDuration = 7200
	C.Cast(25916, 3) C.Run(1.5)
	T.eq(druid.rows[1].time._text, "120m")
	ns.Tracker:ReadAll() C.Run(1.5) -- the rogue's old hour is read last
	T.eq(HiddenCast(C, ns), "good", "with the talent")
	C.blessingDuration = 3600
	C.Cast(25916, 7) C.Run(1.5)
	ns.Tracker:ReadAll() C.Run(1.5)
	T.eq(HiddenCast(C, ns), "missing", "talent dropped")
end)

T.test("without symbols everyone gets singles", function()
	local _, _, nextButton = MightDuty({ symbols = 0 })
	T.eq(nextButton._attr.spell, 25291)
end)

T.test("Reagent Economy: Greater Blessings without symbols, and no message about them", function()
	local C, ns, nextButton = MightDuty({ symbols = 0 })
	local function Spell() ns.QueueUpdate() C.Run(1) return nextButton._attr.spell end
	T.eq(Spell(), 25291, "without the talent")
	C.reagentEconomy = true
	T.eq(Spell(), 25916, "with the talent")
	C.mounted = true
	T.eq(Spell(), 25916, "mounted")
	C.mounted, C.noMana = false, true
	T.eq(Spell(), 25916, "out of mana")
	C.noMana, C.reagentEconomy = false, false
	T.eq(Spell(), 25291, "talent stopped working")
	assert(not C.Hover(nextButton):find("Symbol", 1, true), "message")
	C.env.SlashCmdList.SEALEDANDBLESSED("probe")
end)

T.test("a low-level player gets a rank they can have", function()
	local C, ns, _, druid = MightDuty()
	C.units[3].level = 41
	C.Fire("UNIT_LEVEL", "raid3") C.Run(2)
	T.eq(druid.rows[1].member.name, "Fay Claw")
	T.eq(druid.rows[1]._attr.spell, 19837)
end)

T.test("player rows: one per druid, each with their own blessing", function()
	local C, _, _, druid = MightDuty()
	T.eq(druid.rows._attr.count, 4)
	T.eq(druid.rows[1]._attr.unit, "raid3")
	T.eq(druid.rows[1]._attr.spell, 25291)
	T.eq(druid.rows[3]._attr.spell, 25290)
	local tip = C.Hover(druid.rows[3])
	assert(tip:find("Rea Leaf", 1, true) and tip:find("Wisdom from Anna | missing", 1, true), tip)
end)

T.test("aura and seal buttons", function()
	local C, ns = MightDuty()
	local aura, seal = C.env.SealedAndBlessedAura, C.env.SealedAndBlessedSeal
	T.eq(aura._attr.macrotext, "/cast !Spell10301")
	T.eq(aura.status, "missing")
	C.units[1].auras = { { spellId = 10301, expirationTime = 0, sourceUnit = "raid1" } }
	C.Fire("UNIT_AURA", "raid1") C.Run(1)
	T.eq(aura.status, "good")
	T.eq(seal._attr.spell, 20308)
	T.eq(seal.status, "good", "seal is green without being active")
end)

T.test("the board shows no status colours", function()
	local C = MightDuty()
	C.units[1].auras = { { spellId = 10301, expirationTime = 0, sourceUnit = "raid1" } }
	C.Fire("UNIT_AURA", "raid1")
	C.env.SlashCmdList.SEALEDANDBLESSED("")
	local board = C.env.SealedAndBlessedBoard
	for _, child in ipairs(board._children) do if child.class == "DRUID" then C.Click(child) end end
	C.Cast(25916, 3) C.Run(3)
	local checked = 0
	local function Walk(frame)
		-- Only cells with a blessing, aura or seal have a badge.
		if frame.badge then
			checked = checked + 1
			T.eq(frame.status, nil, "cell status")
		end
		for _, child in ipairs(frame._children) do Walk(child) end
	end
	Walk(board)
	assert(checked > 22, "cells " .. checked)
end)

T.test("combat: buffs hidden, nothing protected is touched, times go on as estimates", function()
	local C, ns, nextButton, druid = MightDuty()
	C.Cast(25916, 3) C.Run(1) C.Cast(25290, 5) C.Run(1) C.Cast(25290, 6) C.Run(1)
	C.combat, C.secret, C.lockdown = true, true, true
	C.Fire("PLAYER_REGEN_DISABLED")
	for i = 1, #C.units do C.Fire("UNIT_AURA", "raid" .. i) end
	C.Run(120)
	T.eq(druid.status, "good")
	-- The time is only in the rows that open on hover.
	T.eq(druid.text, nil)
	T.eq(druid.rows[1].time._text, "~58m")
	-- A druid dies and comes back, someone leaves, assignments and settings change.
	C.units[4].dead = true C.Fire("UNIT_FLAGS", "raid4") C.Run(1)
	C.units[4].dead = false C.Fire("UNIT_FLAGS", "raid4") C.Run(1)
	T.eq(druid.status, "missing")
	C.Cast(25291, 4, true) C.Run(1)
	T.eq(druid.status, "good", "own cast counted")
	table.remove(C.units)
	C.Fire("GROUP_ROSTER_UPDATE") C.Run(2)
	ns.State:SetBlessing("Anna Bright", "ROGUE", "kings")
	ns.db.barVertical = true
	ns.Skin:Apply()
	C.Run(2)
	-- The fight ends and it all catches up.
	C.combat, C.secret, C.lockdown = false, false, false
	C.Fire("PLAYER_REGEN_ENABLED") C.Run(3)
	T.eq(ns.Sync:HeldCount(), 0)
	assert(C.env.SealedAndBlessedClassROGUE._attr.macrotext1:find("Spell25898", 1, true), "new assignment on the button")
end)

T.test("order is aura, seal, classes, next: horizontal, vertical, and reversed", function()
	local C, ns = MightDuty()
	local env = C.env
	local order = { env.SealedAndBlessedAura, env.SealedAndBlessedSeal, env.SealedAndBlessedClassROGUE, env.SealedAndBlessedClassDRUID, env.SealedAndBlessedNext }
	local function Check(axis, sign, point)
		ns.QueueUpdate() C.Run(1)
		local last = 0
		for _, button in ipairs(order) do
			assert(button._shown, button._name .. " hidden")
			T.eq(button._points[1][1], point)
			local at = button._points[1][axis] * sign
			assert(at > last, button._name .. " out of order")
			last = at
		end
	end
	Check(4, 1, "TOPLEFT")
	ns.db.barVertical = true
	Check(5, -1, "TOPLEFT")
	ns.db.barReverse = true
	Check(5, 1, "BOTTOMLEFT")
	ns.db.barVertical = false
	Check(4, -1, "TOPRIGHT")
	T.eq(env.SealedAndBlessedClassMAGE._shown, false, "class without a duty")
	T.eq(env.SealedAndBlessedClassWARRIOR._shown, false, "class not here")
end)

T.test("the handle stays when locked, and its menu follows the settings", function()
	local C, ns = MightDuty()
	local handle
	for _, child in ipairs(C.env.SealedAndBlessedBar._children) do
		if child._scripts.OnDragStart then handle = child end
	end
	local function Menu()
		handle._scripts.OnMouseUp(handle, "RightButton")
		local texts = {}
		for i, item in ipairs(C.menu.items) do texts[i] = item.text end
		return table.concat(texts, ",")
	end
	local moves = 0
	C.env.SealedAndBlessedBar.StartMoving = function() moves = moves + 1 end
	T.eq(Menu(), "Sealed & Blessed,Lock,Vertical,Board,Settings")
	C.menu.items[2].args[1]()
	C.menu.items[3].args[1]()
	ns.QueueUpdate() C.Run(1)
	T.eq(Menu(), "Sealed & Blessed,Unlock,Horizontal,Board,Settings")
	T.eq(handle._shown, true, "handle shown while locked")
	handle._scripts.OnDragStart(handle)
	T.eq(moves, 0, "moved while locked")
	C.menu.items[2].args[1]()
	handle._scripts.OnDragStart(handle)
	T.eq(moves, 1, "moved after unlocking")
end)

T.test("a left-click on the handle opens the board, a drag doesn't", function()
	local C, ns = MightDuty()
	local handle
	for _, child in ipairs(C.env.SealedAndBlessedBar._children) do
		if child._scripts.OnDragStart then handle = child end
	end
	local run = handle._scripts
	local function Board() return C.env.SealedAndBlessedBoard ~= nil and C.env.SealedAndBlessedBoard._shown end
	local function Drag(stopFirst)
		run.OnMouseDown(handle, "LeftButton")
		run.OnDragStart(handle)
		if stopFirst then run.OnDragStop(handle) end
		run.OnMouseUp(handle, "LeftButton")
		if not stopFirst then run.OnDragStop(handle) end
	end
	-- The game may report the end of the drag before or after the button coming up.
	Drag(true) T.eq(Board(), false, "after a drag")
	Drag(false) T.eq(Board(), false, "after a drag")
	ns.db.barLocked = true
	Drag(true) T.eq(Board(), false, "after dragging a locked bar")
	run.OnMouseDown(handle, "LeftButton") run.OnMouseUp(handle, "LeftButton")
	T.eq(Board(), true, "after a click")
	run.OnMouseDown(handle, "LeftButton") run.OnMouseUp(handle, "LeftButton")
	T.eq(Board(), false, "after a second click")
end)

T.test("rows open on the side with room", function()
	local C, ns, _, druid = MightDuty()
	local function Point() ns.QueueUpdate() C.Run(1) return druid.rows._points[1][1] end
	T.eq(Point(), "TOPLEFT")
	druid._bottom = 20
	T.eq(Point(), "BOTTOMLEFT")
	ns.db.barVertical = true
	T.eq(Point(), "TOPLEFT")
	druid._right = 1900
	T.eq(Point(), "TOPRIGHT")
end)

-- Every button in a window, clicked and hovered.
local function Exercise(C, root)
	local count = 0
	local function Walk(frame)
		if frame._scripts.OnEnter then C.Hover(frame) end
		if frame._scripts.OnClick and not frame._secure then
			C.menu = nil
			C.Click(frame, "LeftButton")
			C.Click(frame, "RightButton")
			for _, item in ipairs(C.menu and C.menu.items or {}) do
				local func = #item.args >= 2 and item.args[2] or item.args[1]
				if func then func(item.args[3]) end
			end
			count = count + 1
		end
		if frame._scripts.OnMouseWheel then frame._scripts.OnMouseWheel(frame, 1) frame._scripts.OnMouseWheel(frame, -1) end
		if frame._scripts.OnValueChanged then frame._scripts.OnValueChanged(frame, frame._low, true) frame._scripts.OnValueChanged(frame, frame._high, true) end
		for i = 1, #frame._children do Walk(frame._children[i]) end
	end
	Walk(root)
	C.Run(3)
	return count
end

T.test("board: cells change assignments", function()
	local C, ns = Raid()
	C.Run(60)
	C.env.SlashCmdList.SEALEDANDBLESSED("")
	local board = C.env.SealedAndBlessedBoard
	assert(board._shown, "board hidden")
	local row
	for _, child in ipairs(board._children) do if child.row and child.row.name == "Bo Stone" then row = child end end
	C.Click(row.cells[1]) T.eq(row.row.assign.WARRIOR, "might")
	C.Click(row.cells[1]) T.eq(row.row.assign.WARRIOR, "wisdom")
	C.Click(row.cells[1], "RightButton") T.eq(row.row.assign.WARRIOR, "might")
	C.Click(row.cells[1], "RightButton") T.eq(row.row.assign.WARRIOR, nil)
	C.Click(row.aura) T.eq(row.row.aura, "devotion")
	C.Click(row.seal) T.eq(row.row.seal, "wisdom")
end)

T.test("every control on the board and in the settings can be used", function()
	local C, ns = Assigned()
	C.env.SlashCmdList.SEALEDANDBLESSED("")
	for _, child in ipairs(C.env.SealedAndBlessedBoard._children) do
		if child.class == "DRUID" and child._scripts.OnClick then C.Click(child) end
	end
	C.Run(3)
	assert(Exercise(C, C.env.SealedAndBlessedBoard) > 40, "board controls")
	C.env.SlashCmdList.SEALEDANDBLESSED("settings")
	assert(Exercise(C, C.env.SealedAndBlessedSettings) > 40, "settings controls")
	Exercise(C, C.env.SealedAndBlessedMinimapButton)
	Exercise(C, C.env.SealedAndBlessedBar)
	for _, command in ipairs({ "auto", "bar", "bar", "lock", "report", "probe", "help" }) do C.env.SlashCmdList.SEALEDANDBLESSED(command) end
	C.Run(3)
	local all = table.concat(C.printed, "\n")
	assert(all:find("Your talents: 0/0/51 Retribution", 1, true), all)
	assert(#C.chat > 1, "report")
end)

T.test("lists can be sorted and switched", function()
	local C, ns = Raid()
	local list = ns.GetList("blessing", 11340)
	T.eq(table.concat(list, ","), "wisdom,kings")
	T.eq(table.concat(ns.Settings.MoveUp(list, 2), ","), "kings,wisdom")
	T.eq(table.concat(ns.Settings.Switch(list, "kings"), ","), "wisdom")
	T.eq(table.concat(ns.Settings.Switch(list, "might"), ","), "wisdom,kings,might")
	T.eq(table.concat(ns.GetList("blessing", 11340), ","), "wisdom,kings", "default untouched")
end)

T.test("a warrior assistant can assign, and has no bar", function()
	local C = Mock.New({ raid = true, units = {
		{ first = "War", class = "WARRIOR", assistant = true, points = { 0, 0, 51 } },
		{ first = "Pal", class = "PALADIN", points = { 51, 0, 0 } },
	} })
	local ns = C.Load()
	C.Run(10)
	ns.State:AutoAssign()
	T.eq(ns.State.paladins.Pal.assign.WARRIOR, "kings")
	T.eq(C.env.SealedAndBlessedBar, nil)
	C.env.SlashCmdList.SEALEDANDBLESSED("")
	Exercise(C, C.env.SealedAndBlessedBoard)
end)

T.test("alone, below level 20, and leaving a group", function()
	local C = Mock.New({ units = { { first = "New", class = "PALADIN", level = 5 } }, spells = { [19740] = true, [465] = true } })
	local ns = C.Load()
	ns.State:AutoAssign()
	C.Run(2)
	T.eq(ns.State.own.assign.PALADIN, "might")
	T.eq(C.env.SealedAndBlessedNext._attr.spell, 19740)
	T.eq(#C.sent, 0, "sent alone")
	local D, ns2 = Assigned()
	while #D.units > 1 do table.remove(D.units) end
	D.raid = false
	D.Fire("GROUP_ROSTER_UPDATE") D.Run(3)
	T.eq(ns2.State.paladins["Bo Stone"], nil, "gone")
	assert(next(ns2.State.own.assign), "own assignments kept")
end)

T.test("assignments survive a reload", function()
	local C, ns = MightDuty()
	local D, again = Raid({ saved = { C.env.SealedAndBlessedDB, C.env.SealedAndBlessedCharDB } })
	T.eq(again.State.own.assign.DRUID, "might")
	T.eq(again.State.own.singles["Rea Leaf"], "wisdom")
	T.eq(again.State.own.aura, "retribution")
	T.eq(again.State.own.seal, "crusader")
	T.eq(again.Inspect:SpecOf(again.Roster.byName["Rea Leaf"]), 11340, "spec remembered")
end)

T.test("the settings window is as high as the open page", function()
	local C = Raid()
	C.env.SlashCmdList.SEALEDANDBLESSED("settings")
	local window = C.env.SealedAndBlessedSettings
	local function Height(tab)
		for _, child in ipairs(window._children) do
			if child.text and child.text._text == tab then C.Click(child) end
		end
		return window._h
	end
	local bar, look, lists = Height("Bar"), Height("Look"), Height("Auto-assign")
	assert(bar ~= look and lists > bar, table.concat({ bar, look, lists }, " "))
	-- A warrior has no aura and seal lists.
	for _, page in ipairs(window._children) do
		for _, child in ipairs(page._children) do
			if child._w == 32 and child._h == 32 and child._points[1][2] == 0 then C.Click(child) end
		end
	end
	assert(window._h < lists, "warrior " .. window._h)
	T.eq(Height("Bar"), bar)
end)

T.test("EllesmereUI's bar textures can be chosen", function()
	local C, ns = Raid()
	C.Run(5)
	local before = #ns.Skin.Textures()
	T.eq(ns.Skin.Texture("Ellesmere: Matte"), ns.Skin.Texture("no such texture"), "without EllesmereUI")
	C.env.EllesmereUI = { BuildBarTextureTables = function(extras)
		assert(extras)
		return { melli = "eui\\melli.tga", matte = "eui\\matte.tga" },
			{ none = "None", melli = "Melli (ElvUI)", matte = "Matte" }, { "none", "melli", "matte" }
	end }
	local list = ns.Skin.Textures()
	T.eq(#list, before + 2)
	T.eq(list[before + 1], "Ellesmere: Melli")
	T.eq(#ns.Skin.Textures(), before + 2, "asked again")
	ns.db.texture = "Ellesmere: Matte"
	ns.Skin:Apply()
	T.eq(C.env.SealedAndBlessedClassDRUID.back._texture, "eui\\matte.tga")
	-- Turned off again, or changed so that it can't be read.
	local other, ons = Raid()
	other.env.EllesmereUI = { BuildBarTextureTables = function() error("changed") end }
	T.eq(#ons.Skin.Textures(), before)
end)

T.test("aura button: green assigned, yellow for a resistance aura, red for none or another", function()
	local C, ns = MightDuty()
	local function Status(key)
		local me = C.units[1]
		for i = #me.auras, 1, -1 do
			if ns.Data.auraBySpell[me.auras[i].spellId] then table.remove(me.auras, i) end
		end
		if key then
			table.insert(me.auras, { spellId = ns.Data.auras[key].ranks[1], expirationTime = 0, sourceUnit = C.Token(1), by = 1 })
		end
		C.Fire("UNIT_AURA", C.Token(1)) C.Run(1.5)
		return C.env.SealedAndBlessedAura.status
	end
	T.eq(Status(nil), "missing", "none")
	for key, status in pairs({ retribution = "good", devotion = "missing", concentration = "missing",
		shadow = "soon", frost = "soon", fire = "soon" }) do
		T.eq(Status(key), status, key)
	end
	Status("fire")
	assert(C.Hover(C.env.SealedAndBlessedAura):find("You have Fire", 1, true), C.Hover(C.env.SealedAndBlessedAura))
	T.eq(Status(nil), "missing", "turned off")
	-- Assigned a resistance aura, another main aura is still wrong.
	ns.State:SetAura("Anna Bright", "fire") C.Run(1)
	T.eq(Status("fire"), "good")
	T.eq(Status("frost"), "soon")
	T.eq(Status("devotion"), "missing")
end)

T.test("/sb is the command, and the old one still works", function()
	local C = Raid()
	T.eq(C.env.SLASH_SEALEDANDBLESSED1, "/sb")
	T.eq(C.env.SLASH_SEALEDANDBLESSED2, "/blessed")
	C.env.SlashCmdList.SEALEDANDBLESSED("")
	T.eq(C.env.SealedAndBlessedBoard._shown, true, "board")
end)

T.test("the version is the same in the TOC and the code", function()
	local _, ns = Raid()
	for line in io.lines("SealedAndBlessed.toc") do
		local version = line:match("^## Version: ([%d.]+)")
		if version then return T.eq(ns.version, version) end
	end
	error("no version in the TOC")
end)
