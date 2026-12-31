local _, ns = ...

-- The casting bar, for paladins: aura, seal, a button per class, next. Always in that order, side
-- by side or on top of each other.
--
-- The game does not let addons change what a button casts, or move and show buttons, during combat.
-- Bar:Setup does all of that and waits for the end of the fight. Bar:Paint only changes colours,
-- icons and text, and runs any time.
local Bar = {}
ns.Bar = Bar

local Data, Skin = ns.Data, ns.Skin

local ROW_WIDTH, ROW_HEIGHT = 170, 20
local HANDLE = 8
local MACRO_LIMIT = 250

local frame, handle, auraButton, sealButton, nextButton
local classButtons = {}
local states = {} -- class -> what Tracker:ClassState says
local setupPending = false

-- Shows a class's players, and hides those of the others.
local ON_ENTER = [[
	for i = 1, 9 do
		local other = self:GetFrameRef("rows" .. i)
		if other then other:Hide() end
	end
	local rows = self:GetFrameRef("rows")
	if rows and rows:GetAttribute("count") and rows:GetAttribute("count") > 0 then
		rows:Show()
		rows:RegisterAutoHide(0.25)
		rows:AddToAutoHide(self)
	end
]]

local function SecureButton(name, parent)
	local button = CreateFrame("Button", name, parent, "SecureActionButtonTemplate, SecureHandlerEnterLeaveTemplate")
	button:RegisterForClicks("AnyUp", "AnyDown")
	Skin.Bar(button)
	local light = button:CreateTexture(nil, "HIGHLIGHT")
	light:SetColorTexture(1, 1, 1, 0.12)
	light:SetAllPoints()
	return button
end

local function SetCast(button, suffix, kind, value, unit)
	button:SetAttribute("type" .. suffix, kind)
	button:SetAttribute("spell" .. suffix, kind == "spell" and value or nil)
	button:SetAttribute("macrotext" .. suffix, kind == "macro" and value or nil)
	button:SetAttribute("unit" .. suffix, unit)
end

local function StatusLine(status, left, estimate)
	if status == "good" or status == "soon" then
		return (estimate and "~" or "") .. ns.FormatTime(left)
	end
	return status
end

-- Rows with a class's players ------------------------------------------------------------------

local function CreateRow(rows, index)
	local row = SecureButton(nil, rows)
	row:SetSize(ROW_WIDTH, ROW_HEIGHT)
	row:SetPoint("TOPLEFT", 0, -(index - 1) * (ROW_HEIGHT + 1))
	row.icons = {}
	for i = 1, 3 do
		local icon = Skin.Icon(row, ROW_HEIGHT - 4)
		icon:SetPoint("LEFT", 2 + (i - 1) * (ROW_HEIGHT - 3), 0)
		row.icons[i] = icon
	end
	row.name = Skin.Text(row, "LEFT")
	row.name:SetPoint("LEFT", 2 + 3 * (ROW_HEIGHT - 3) + 3, 0)
	row.name:SetPoint("RIGHT", -36, 0)
	row.time = Skin.Text(row, "RIGHT")
	row.time:SetPoint("RIGHT", -4, 0)
	Skin.Tooltip(row, function(tooltip)
		local member = row.member
		if not member then
			return
		end
		tooltip:AddLine(member.name, ns.ClassColor(member.class))
		local spec, source = ns.Inspect:Describe(member)
		tooltip:AddLine(source and spec .. ", " .. source or spec, 0.7, 0.7, 0.7)
		local camp = ns.db.countCamp and ns.Camp:Describe(member)
		if camp then
			tooltip:AddLine(camp, 0.7, 0.7, 0.7)
		end
		for key, paladin in pairs(ns.State:WantedBy(member)) do
			local status, left, estimate = ns.Tracker:Status(member, key)
			tooltip:AddDoubleLine(
				Data.blessings[key].label .. " from " .. ns.FirstName(paladin), StatusLine(status, left, estimate),
				1, 1, 1, 1, 1, 1
			)
		end
	end)
	return row
end

local function PaintRows(button, state)
	local rows = button.rows
	for i, item in ipairs(state.members) do
		local row = rows[i]
		if row and row.member == item.member then
			local member = item.member
			row.name:SetText(ns.FirstName(member.name))
			row.name:SetTextColor(1, 1, 1, item.key and 1 or 0.5)
			row.time:SetText(item.key and StatusLine(item.status, item.left, item.estimate) or "")
			Skin.SetStatus(row, item.key and item.status or nil)
			-- Yours first, then what the other paladins should have put on them.
			local shown = {}
			if item.key then
				shown[1] = item.key
			end
			local wanted = ns.State:WantedBy(member)
			for _, key in ipairs(Data.BLESSINGS) do
				if wanted[key] and key ~= item.key then
					shown[#shown + 1] = key
				end
			end
			for place, icon in ipairs(row.icons) do
				local key = shown[place]
				icon:SetShown(key ~= nil)
				if key then
					local has = ns.Tracker:Get(member, key) ~= nil
					icon:SetTexture(ns.BlessingIcon(key))
					icon:SetDesaturated(not has)
					icon:SetAlpha(has and 1 or 0.5)
				end
			end
		end
	end
end

-- Which side of the bar has room for the rows.
local function PlaceRows(button)
	local rows = button.rows
	rows:ClearAllPoints()
	local gap = 2
	local height = (rows:GetAttribute("count") or 0) * (ROW_HEIGHT + 1)
	local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	if ns.db.barVertical then
		local right = (button:GetRight() or 0) * scale
		if right + (ROW_WIDTH + gap) * scale <= UIParent:GetWidth() then
			rows:SetPoint("TOPLEFT", button, "TOPRIGHT", gap, 0)
		else
			rows:SetPoint("TOPRIGHT", button, "TOPLEFT", -gap, 0)
		end
	else
		local bottom = (button:GetBottom() or 0) * scale
		if bottom - (height + gap) * scale >= 0 then
			rows:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -gap)
		else
			rows:SetPoint("BOTTOMLEFT", button, "TOPLEFT", 0, gap)
		end
	end
end

local function SetupRows(button, state)
	local rows = button.rows
	local count = state and #state.members or 0
	for i = 1, count do
		local item = state.members[i]
		local row = rows[i]
		if not row then
			row = CreateRow(rows, i)
			rows[i] = row
		end
		row.member = item.member
		local spell = item.key and Data.SingleSpell(item.key, item.member.level, ns.State.Knows)
		SetCast(row, "", spell and "spell" or nil, spell, spell and item.member.unit or nil)
		row:Show()
	end
	for i = count + 1, #rows do
		rows[i].member = nil
		rows[i]:Hide()
	end
	rows:SetAttribute("count", count)
	rows:SetSize(ROW_WIDTH, math.max(1, count * (ROW_HEIGHT + 1) - 1))
end

-- Buttons ------------------------------------------------------------------------------------------

local function CreateClassButton(class)
	local button = SecureButton("SealedAndBlessedClass" .. class, frame)
	button.class = class
	button.classIcon = Skin.Icon(button)
	Skin.SetClassIcon(button.classIcon, class)
	button.icon = Skin.Icon(button)

	local rows = CreateFrame("Frame", nil, button, "SecureHandlerShowHideTemplate")
	rows:SetFrameStrata("HIGH")
	rows:Hide()
	button.rows = rows
	SecureHandlerSetFrameRef(button, "rows", rows)
	return button
end

local function CreateSimpleButton(name)
	local button = SecureButton(name, frame)
	button.icon = Skin.Icon(button)
	return button
end

-- A macro that tries the players one after another until one can be blessed. Those in range now
-- come first; the rest are there for when things change during a fight.
local function GreaterMacro(state, spell)
	local near, far = {}, {}
	for _, item in ipairs(state.members) do
		local member = item.member
		if member.online then
			local fits = not member.dead and ns.Data.GreaterFits(spell, member.level)
			local list = fits and ns.Tracker.InRange(member, spell) and near or far
			list[#list + 1] = member.unit
		end
	end
	local name = ns.SpellName(spell)
	local text = "/cast "
	for _, list in ipairs({ near, far }) do
		for _, unit in ipairs(list) do
			local part = ("[@%s,help,nodead]"):format(unit)
			if #text + #part + #name + 1 <= MACRO_LIMIT then
				text = text .. part
			end
		end
	end
	return text .. " " .. name
end

local function SetupClassButton(button, state)
	local own = ns.State.own
	local greater = state.key and own.greater[state.key]
	local function Single(items)
		for _, item in ipairs(items) do
			local spell = Data.SingleSpell(item.key, item.member.level, ns.State.Knows)
			if spell and ns.Tracker.InRange(item.member, spell) then
				return spell, item.member.unit
			end
		end
	end

	-- Singles assigned as such come first on the right button.
	local singles, others = {}, {}
	for _, item in ipairs(state.needs) do
		local list = item.single and singles or others
		list[#list + 1] = item
	end
	local spell, unit = Single(singles)
	if not spell then
		spell, unit = Single(others)
	end
	SetCast(button, "2", spell and "spell" or nil, spell, unit)
	if greater then
		SetCast(button, "1", "macro", GreaterMacro(state, greater))
	else
		SetCast(button, "1", spell and "spell" or nil, spell, unit)
	end
end

local function CreateHandle()
	handle = CreateFrame("Frame", nil, frame)
	Skin.Bar(handle)
	handle:EnableMouse(true)
	handle:RegisterForDrag("LeftButton")
	-- Letting go after a drag also counts as a mouse click, so a drag is remembered until the next press.
	local dragged = false
	handle:SetScript("OnMouseDown", function()
		dragged = false
	end)
	handle:SetScript("OnDragStart", function()
		dragged = true
		if not ns.db.barLocked and not InCombatLockdown() then
			frame:StartMoving()
			frame.moving = true
		end
	end)
	handle:SetScript("OnDragStop", function()
		if frame.moving then
			frame.moving = false
			frame:StopMovingOrSizing()
			local point, _, relative, x, y = frame:GetPoint()
			ns.db.barPosition = { point, relative, x, y }
			Bar:Setup()
		end
	end)
	handle:SetScript("OnMouseUp", function(self, mouse)
		if mouse == "LeftButton" and not dragged then
			ns.Board:Toggle()
		elseif mouse == "RightButton" then
			MenuUtil.CreateContextMenu(self, function(_, root)
				root:CreateTitle("Sealed & Blessed")
				root:CreateButton(ns.db.barLocked and "Unlock" or "Lock", function()
					ns.db.barLocked = not ns.db.barLocked
				end)
				root:CreateButton(ns.db.barVertical and "Horizontal" or "Vertical", function()
					ns.db.barVertical = not ns.db.barVertical
					Bar:Setup()
				end)
				root:CreateButton("Board", function() ns.Board:Toggle() end)
				root:CreateButton("Settings", function() ns.Settings:Toggle() end)
			end)
		end
	end)
	Skin.Tooltip(handle, function(tooltip)
		tooltip:AddLine("Sealed & Blessed")
		tooltip:AddLine("Click for the board, right-click for options.", 0.8, 0.8, 0.8)
		tooltip:AddLine(ns.db.barLocked and "Locked." or "Drag to move.", 0.8, 0.8, 0.8)
	end)
end

function Bar:Create()
	frame = CreateFrame("Frame", "SealedAndBlessedBar", UIParent, "SecureHandlerBaseTemplate")
	frame:SetSize(10, 10)
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	local saved = ns.db.barPosition
	if saved then
		frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
	else
		frame:SetPoint("CENTER", 0, -180)
	end
	CreateHandle()

	auraButton = CreateSimpleButton("SealedAndBlessedAura")
	Skin.Tooltip(auraButton, function(tooltip)
		local key = ns.State.own.aura
		if key then
			tooltip:AddLine(Data.auras[key].label .. " Aura")
			local running = ns.Tracker.running[ns.me]
			if running and running ~= key then
				tooltip:AddLine("You have " .. Data.auras[running].label .. " on", 0.8, 0.8, 0.8)
			end
			tooltip:AddLine(running == key and "Active" or "Click to turn it on", 0.8, 0.8, 0.8)
		end
	end)
	sealButton = CreateSimpleButton("SealedAndBlessedSeal")
	Skin.Tooltip(sealButton, function(tooltip)
		local key = ns.State.own.seal
		if key then
			tooltip:AddLine("Keep " .. ns.JudgementName(key) .. " on the boss")
			tooltip:AddLine("Click to cast the seal, then judge.", 0.8, 0.8, 0.8)
		end
	end)
	for i, class in ipairs(Data.CLASSES) do
		classButtons[i] = CreateClassButton(class)
	end
	for _, button in ipairs(classButtons) do
		for i, other in ipairs(classButtons) do
			if other ~= button then
				SecureHandlerSetFrameRef(button, "rows" .. i, other.rows)
			end
		end
		button:SetAttribute("_onenter", ON_ENTER)
	end
	nextButton = CreateSimpleButton("SealedAndBlessedNext")
	nextButton.text = Skin.Text(nextButton, "LEFT")
	Skin.Tooltip(nextButton, function(tooltip)
		local cast = Bar.nextCast
		if cast then
			tooltip:AddLine(ns.SpellName(cast.spell))
			tooltip:AddLine("Next: " .. cast.member.name, 0.8, 0.8, 0.8)
		else
			tooltip:AddLine("Everyone in range is blessed.")
		end

	end)

	self.created = true
	ns.AddScreen(function() Bar:Refresh() end)
	-- Times run down and people walk in and out of range.
	C_Timer.NewTicker(1, function()
		if frame:IsShown() or GetBindingKey(ns.NEXT_BINDING) then
			ns.Roster:ReadStates()
			Bar:Refresh()
		end
	end)
end

-- Places the parts of a button for its size. "square" is an icon and nothing else. The icon is in the
-- middle, except on the Next button, which has text after it.
local function Shape(button, square)
	local db = ns.db
	local height = db.barHeight
	local width = square and height or db.barWidth
	local size = height - 4
	button:SetSize(width, height)
	local x = 2
	if button.classIcon then
		button.classIcon:SetSize(size, size)
		button.classIcon:ClearAllPoints()
		button.classIcon:SetPoint("LEFT", x, 0)
		x = x + size + 1
	end
	if not button.text then
		-- On a narrow button the class icon needs the room.
		x = math.max(x, (width - size) / 2)
	end
	button.icon:SetSize(size, size)
	button.icon:ClearAllPoints()
	button.icon:SetPoint("LEFT", x, 0)
	if button.text then
		button.text:ClearAllPoints()
		button.text:SetPoint("LEFT", x + size + 2, 0)
		button.text:SetPoint("RIGHT", -2, 0)
	end
end

local function ShouldShow()
	return ns.db.barShown and (IsInGroup() or ns.db.barSolo)
end

-- Everything that isn't allowed in combat.
function Bar:Setup()
	if not self.created then
		return
	end
	if InCombatLockdown() then
		setupPending = true
		return
	end
	setupPending = false
	local db, own = ns.db, ns.State.own
	-- Next has its spell also while it can't be seen, for its key.
	local cast = ns.Tracker:Next(states)
	self.nextCast = cast
	SetCast(nextButton, "", cast and "spell" or nil, cast and cast.spell, cast and cast.member.unit)
	if not ShouldShow() then
		frame:Hide()
		return
	end

	local shown = {}
	local function Use(button, wanted, square)
		button:SetShown(wanted)
		if wanted then
			Shape(button, square)
			shown[#shown + 1] = button
		end
	end

	local vertical = db.barVertical
	local auraSpell = own.aura and own.auraSpell[own.aura]
	-- The "!" keeps a second click from turning the aura off.
	SetCast(auraButton, "", auraSpell and "macro" or nil, auraSpell and "/cast !" .. ns.SpellName(auraSpell))
	Use(auraButton, db.barAura and auraSpell ~= nil, not vertical)

	local sealSpell = own.seal and own.sealSpell[own.seal]
	SetCast(sealButton, "", sealSpell and "spell" or nil, sealSpell)
	Use(sealButton, db.barSeal and sealSpell ~= nil, not vertical)

	for _, button in ipairs(classButtons) do
		local state = states[button.class]
		Use(button, db.barClasses and state ~= nil)
		SetupRows(button, state)
		if state then
			SetupClassButton(button, state)
		else
			SetCast(button, "1")
			SetCast(button, "2")
		end
	end

	Use(nextButton, db.barNext)

	-- Side by side or stacked, from the handle on.
	local position = 0
	local function Place(part, length)
		part:ClearAllPoints()
		if vertical then
			local point = db.barReverse and "BOTTOMLEFT" or "TOPLEFT"
			part:SetPoint(point, frame, point, 0, db.barReverse and position or -position)
		else
			local point = db.barReverse and "TOPRIGHT" or "TOPLEFT"
			part:SetPoint(point, frame, point, db.barReverse and -position or position, 0)
		end
		position = position + length + db.barSpacing
	end
	handle:SetSize(vertical and db.barWidth or HANDLE, vertical and HANDLE or db.barHeight)
	Place(handle, HANDLE)
	for _, button in ipairs(shown) do
		Place(button, vertical and button:GetHeight() or button:GetWidth())
	end
	local length = math.max(1, position - db.barSpacing)
	frame:SetSize(vertical and db.barWidth or length, vertical and length or db.barHeight)
	frame:SetScale(db.barScale)
	frame:Show()
	for _, button in ipairs(classButtons) do
		PlaceRows(button)
	end
end

-- Colours, icons and text. Allowed at any time.
function Bar:Paint()
	local own = ns.State.own
	if own.aura then
		auraButton.icon:SetTexture(ns.AuraIcon(own.aura))
		-- A resistance aura may stand in for the assigned one, for a fight that needs it.
		local running = ns.Tracker.running[ns.me]
		Skin.SetStatus(auraButton, running == own.aura and "good" or running and Data.auras[running].raid and "soon" or "missing")
	end
	if own.seal then
		sealButton.icon:SetTexture(ns.SealIcon(own.seal))
		-- Judging uses the seal up and the game hides the boss's debuffs, so there is nothing to track.
		Skin.SetStatus(sealButton, "good")
	end
	for _, button in ipairs(classButtons) do
		local state = states[button.class]
		if state then
			local key = state.key or (state.needs[1] and state.needs[1].key)
			button.icon:SetShown(key ~= nil)
			if key then
				button.icon:SetTexture(ns.BlessingIcon(key, state.key and own.greater[key]))
			end
			-- Only the colour says how the class stands. Times are in the rows, on hover.
			Skin.SetStatus(button, state.status)
			PaintRows(button, state)
		end
	end
	local cast = self.nextCast
	nextButton.icon:SetShown(cast ~= nil)
	if cast then
		nextButton.icon:SetTexture(ns.SpellIcon(cast.spell))
		nextButton.text:SetText(cast.greater and ns.ClassName(cast.member.class) or ns.FirstName(cast.member.name))
		-- In combat the button keeps its target, also when that one is done.
		Skin.SetStatus(nextButton, (ns.Tracker:Status(cast.member, cast.key)))
	else
		nextButton.text:SetText("Done")
		Skin.SetStatus(nextButton, nil)
	end
end

function Bar:Refresh()
	if not self.created or frame.moving then
		return
	end
	wipe(states)
	for _, class in ipairs(Data.CLASSES) do
		states[class] = ns.Tracker:ClassState(class)
	end
	self:Setup()
	self:Paint()
end

ns.On("PLAYER_REGEN_ENABLED", function()
	if setupPending then
		ns.QueueUpdate()
	end
end)
