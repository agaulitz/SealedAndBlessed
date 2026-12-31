local _, ns = ...

-- The assignment board: a row per paladin, and from left to right their aura, seal and blessings.
-- It shows who is assigned what, not how the buffs stand: that is what the bar is for.
-- Below it, on demand, the players of one class with the single blessings each paladin gives them.
local Board = {}
ns.Board = Board

local Data, Skin = ns.Data, ns.Skin

local NAME, CELL, GAP, ROW = 128, 34, 2, 26
local SPLIT = 8 -- between aura and seal, and the blessings
local LEFT, TOP = 10, 34
local WIDTH = LEFT * 2 + NAME + SPLIT + 11 * (CELL + GAP) + SPLIT - GAP

local window, footer, players
local headers, rows = {}, {}
local openClass -- the class whose players are shown

-- Where a column starts: 1 aura, 2 seal, 3 to 11 the classes.
local function ColumnX(column)
	return LEFT + NAME + GAP + (column - 1) * (CELL + GAP) + (column > 2 and SPLIT or 0)
end

local function CreateCell(parent)
	local cell = CreateFrame("Button", nil, parent)
	cell:SetSize(CELL, ROW)
	Skin.Bar(cell)
	cell.icon = Skin.Icon(cell, ROW - 6)
	cell.icon:SetPoint("CENTER")
	cell.badge = Skin.Text(cell, "RIGHT", -1)
	cell.badge:SetPoint("BOTTOMRIGHT", -2, 2)
	local light = cell:CreateTexture(nil, "HIGHLIGHT")
	light:SetColorTexture(1, 1, 1, 0.12)
	light:SetAllPoints()
	cell:RegisterForClicks("AnyUp")
	cell:EnableMouseWheel(true)
	return cell
end

-- The next key in a list that ends with "none".
local function Cycle(order, known, current, step)
	local list = {}
	for _, key in ipairs(order) do
		if known[key] then
			list[#list + 1] = key
		end
	end
	local position = #list + 1
	for i, key in ipairs(list) do
		if key == current then
			position = i
		end
	end
	position = (position - 1 + step) % (#list + 1) + 1
	return list[position]
end
Board.Cycle = Cycle

-- change(step) is called with 1 for a left-click or scrolling down, -1 for a right-click or up.
local function MakeCyclable(cell, change)
	cell:SetScript("OnClick", function(_, mouse)
		change(mouse == "RightButton" and -1 or 1)
	end)
	cell:SetScript("OnMouseWheel", function(_, delta)
		change(delta > 0 and -1 or 1)
	end)
end

local HINT = "Click or scroll to change."

local function Hint(tooltip, row)
	if ns.State:CanEdit(row.name, ns.me) then
		tooltip:AddLine(HINT, 0.6, 0.6, 0.6)
	else
		tooltip:AddLine("Only the leader and assistants can change this.", 0.6, 0.6, 0.6)
	end
end

local function SpecMenu(root, member)
	root:CreateTitle("Spec of " .. ns.FirstName(member.name))
	local function IsChosen(spec)
		return (ns.db.overrides[member.name] or 0) == spec
	end
	local function Choose(spec)
		ns.Inspect:SetOverride(member.name, spec ~= 0 and spec or nil)
	end
	root:CreateRadio("Detect it", IsChosen, Choose, 0)
	for _, spec in ipairs(Data.SPECS[member.class]) do
		root:CreateRadio(Data.specNames[spec], IsChosen, Choose, spec)
	end
end

-- Paladin rows ------------------------------------------------------------------------------------

local function NameTooltip(tooltip, line)
	local row = line.row
	local member = ns.Roster.byName[row.name]
	tooltip:AddLine(row.name, ns.ClassColor("PALADIN"))
	if member then
		local spec, source = ns.Inspect:Describe(member)
		tooltip:AddLine(source and spec .. ", " .. source or spec, 1, 1, 1)
	end
	if row.blessed then
		tooltip:AddLine("Uses Sealed & Blessed " .. row.blessed, 0.8, 0.8, 0.8)
	elseif row.heard then
		tooltip:AddLine("Uses PallyPower or an addon like it. Doesn't see seals.", 0.8, 0.8, 0.8)
	else
		tooltip:AddLine("Has no addon that answers. Use Report to tell them.", 0.9, 0.6, 0.3)
	end
	-- None is no news: with the Reagent Economy legacy talent nobody needs them.
	if (row.symbols or 0) > 0 then
		tooltip:AddLine(("Symbol of Kings: %d"):format(row.symbols), 0.8, 0.8, 0.8)
	end
	if row.free then
		tooltip:AddLine("Free Assignment is on: anyone can change this row.", 0.8, 0.8, 0.8)
	end
	tooltip:AddLine("Right-click for options.", 0.6, 0.6, 0.6)
end

local function CreateRow(index)
	local line = CreateFrame("Frame", nil, window)
	line:SetSize(WIDTH, ROW)
	line:SetPoint("TOPLEFT", 0, -(TOP + 32 + (index - 1) * (ROW + GAP)))

	local name = CreateFrame("Button", nil, line)
	name:SetSize(NAME, ROW)
	name:SetPoint("LEFT", LEFT, 0)
	name.text = Skin.Text(name)
	name.text:SetPoint("LEFT", 0, 5)
	name.text:SetPoint("RIGHT", -4, 5)
	name.spec = Skin.Text(name, "LEFT", -2)
	name.spec:SetPoint("LEFT", 0, -7)
	name.spec:SetTextColor(0.65, 0.65, 0.65)
	name:RegisterForClicks("AnyUp")
	name:SetScript("OnClick", function(self, mouse)
		local member = ns.Roster.byName[line.row.name]
		if mouse ~= "RightButton" or not member then
			return
		end
		MenuUtil.CreateContextMenu(self, function(_, root)
			SpecMenu(root, member)
			root:CreateDivider()
			root:CreateCheckbox("Leave out of auto-assign", function()
				return ns.db.skip and ns.db.skip[member.name] or false
			end, function()
				ns.db.skip = ns.db.skip or {}
				ns.db.skip[member.name] = not ns.db.skip[member.name] or nil
				ns.QueueUpdate()
			end)
		end)
	end)
	Skin.Tooltip(name, function(tooltip) NameTooltip(tooltip, line) end)
	line.name = name

	local aura = CreateCell(line)
	aura:SetPoint("LEFT", ColumnX(1), 0)
	MakeCyclable(aura, function(step)
		ns.State:SetAura(line.row.name, Cycle(Data.AURAS, line.row.auras, line.row.aura, step))
	end)
	Skin.Tooltip(aura, function(tooltip)
		local row = line.row
		tooltip:AddLine(row.aura and Data.auras[row.aura].label .. " Aura" or "No aura assigned")
		if row.aura then
			local running = ns.Tracker.running[row.name]
			tooltip:AddLine(running == row.aura and "Active" or running and "Has " .. Data.auras[running].label .. " on"
				or "Not seen active", 0.8, 0.8, 0.8)
		end
		Hint(tooltip, row)
	end)
	line.aura = aura

	local seal = CreateCell(line)
	seal:SetPoint("LEFT", ColumnX(2), 0)
	MakeCyclable(seal, function(step)
		ns.State:SetSeal(line.row.name, Cycle(Data.SEALS, line.row.seals, line.row.seal, step))
	end)
	Skin.Tooltip(seal, function(tooltip)
		local row = line.row
		tooltip:AddLine(row.seal and "Keeps " .. ns.JudgementName(row.seal) .. " on the boss" or "No seal assigned")
		if not row.blessed then
			tooltip:AddLine("This paladin doesn't use Sealed & Blessed and won't see it.", 0.9, 0.6, 0.3)
		end
		Hint(tooltip, row)
	end)
	line.seal = seal

	line.cells = {}
	for i, class in ipairs(Data.CLASSES) do
		local cell = CreateCell(line)
		cell:SetPoint("LEFT", ColumnX(i + 2), 0)
		MakeCyclable(cell, function(step)
			ns.State:SetBlessing(line.row.name, class, Cycle(Data.BLESSINGS, line.row.known, line.row.assign[class], step))
		end)
		Skin.Tooltip(cell, function(tooltip)
			local row = line.row
			local key = row.assign[class]
			tooltip:AddLine(ns.ClassName(class), ns.ClassColor(class))
			if key then
				tooltip:AddLine((ns.State:HasGreater(row, key) and "Greater Blessing of " or "Blessing of ")
					.. Data.blessings[key].label, 1, 1, 1)
			end
			for _, member in ipairs(ns.Roster:OfClass(class)) do
				local single = row.singles[member.name]
				if single then
					tooltip:AddDoubleLine(member.name, Data.blessings[single].label, 0.8, 0.8, 0.8, 1, 1, 1)
				end
			end
			Hint(tooltip, row)
		end)
		line.cells[i] = cell
	end
	rows[index] = line
	return line
end

local function PaintCell(cell, icon, badge)
	cell.icon:SetShown(icon ~= nil)
	if icon then
		cell.icon:SetTexture(icon)
	end
	cell.badge:SetText(badge or "")
end

local function PaintRow(line, row)
	line.row = row
	local member = ns.Roster.byName[row.name]
	local editable = ns.State:CanEdit(row.name, ns.me)
	line.name.text:SetText(row.name)
	line.name.text:SetTextColor(ns.ClassColor("PALADIN"))
	local spec = member and ns.Inspect:SpecOf(member)
	line.name.spec:SetText((spec and Data.specNames[spec] or "spec ?")
		.. (row.heard and "" or ", no addon") .. (ns.db.skip and ns.db.skip[row.name] and ", left out" or ""))
	line:SetAlpha(member and member.online and (editable and 1 or 0.75) or 0.4)

	PaintCell(line.aura, row.aura and ns.AuraIcon(row.aura))
	PaintCell(line.seal, row.seal and ns.SealIcon(row.seal))
	for i, class in ipairs(Data.CLASSES) do
		local key = row.assign[class]
		local count = 0
		for _, other in ipairs(ns.Roster:OfClass(class)) do
			if row.singles[other.name] then
				count = count + 1
			end
		end
		local cell = line.cells[i]
		PaintCell(cell, key and ns.BlessingIcon(key, ns.State:HasGreater(row, key)), count > 0 and "+" .. count or nil)
		cell:SetAlpha(#ns.Roster:OfClass(class) > 0 and 1 or 0.35)
	end
end

-- Class headers ------------------------------------------------------------------------------------

local function MissingText(member)
	local missing = {}
	local wanted = ns.State:WantedBy(member)
	for _, key in ipairs(Data.BLESSINGS) do
		if wanted[key] and ns.Tracker:Status(member, key) == "missing" then
			missing[#missing + 1] = Data.blessings[key].label
		end
	end
	return #missing > 0 and table.concat(missing, ", ") .. " missing" or nil
end

local function CreateHeader(column, label, class)
	local header = CreateFrame("Button", nil, window)
	header:SetSize(CELL, 28)
	header:SetPoint("TOPLEFT", ColumnX(column), -TOP)
	if not class then
		header.text = Skin.Text(header, "CENTER", -1)
		header.text:SetPoint("BOTTOM", 0, 5)
		header.text:SetText(label)
		return header
	end
	header.class = class
	header.icon = Skin.Icon(header, 20)
	header.icon:SetPoint("TOP", 0, -1)
	Skin.SetClassIcon(header.icon, class)
	header.count = Skin.Text(header, "RIGHT", -1)
	header.count:SetPoint("BOTTOMRIGHT", -3, 5)
	header.line = header:CreateTexture(nil, "ARTWORK")
	header.line:SetColorTexture(0.6, 0.6, 0.6)
	header.line:SetHeight(2)
	header.line:SetPoint("BOTTOMLEFT", 0, 1)
	header.line:SetPoint("BOTTOMRIGHT", 0, 1)
	header:SetScript("OnClick", function()
		openClass = openClass ~= class and class or nil
		Board:Refresh()
	end)
	Skin.Tooltip(header, function(tooltip)
		tooltip:AddLine(ns.ClassName(class), ns.ClassColor(class))
		for _, member in ipairs(ns.Roster:OfClass(class)) do
			local missing = MissingText(member)
			tooltip:AddDoubleLine(member.name .. "  |cff999999" .. ns.Inspect:Describe(member) .. "|r", missing or " ",
				1, 1, 1, 1, 0.45, 0.45)
		end
		tooltip:AddLine("Click to see and change single blessings.", 0.6, 0.6, 0.6)
	end)
	return header
end

local function PaintHeader(header)
	local count = #ns.Roster:OfClass(header.class)
	header.icon:SetDesaturated(count == 0)
	header:SetAlpha(count > 0 and 1 or 0.35)
	header.count:SetText(count > 0 and count or "")
	header.line:SetShown(openClass == header.class)
end

-- The players of one class ------------------------------------------------------------------------------

local function CreatePlayerLine(index)
	local line = CreateFrame("Frame", nil, players)
	line:SetSize(WIDTH, 22)
	line:SetPoint("TOPLEFT", 0, -(26 + (index - 1) * 24))
	line.name = Skin.Text(line)
	line.name:SetPoint("LEFT", LEFT, 0)
	line.name:SetWidth(NAME)
	line.spec = Skin.Button(line, "", 116, function(self)
		MenuUtil.CreateContextMenu(self, function(_, root) SpecMenu(root, line.member) end)
	end)
	line.spec:SetPoint("LEFT", LEFT + NAME + GAP, 0)
	line.cells = {}
	players[index] = line
	return line
end

local function PlayerCell(line, index)
	local cell = line.cells[index]
	if not cell then
		cell = CreateCell(line)
		cell:SetSize(CELL, 22)
		cell.icon:SetSize(17, 17)
		cell:SetPoint("LEFT", LEFT + NAME + GAP + 124 + (index - 1) * (CELL + GAP), 0)
		MakeCyclable(cell, function(step)
			local row, member = cell.row, line.member
			-- "None" here means back to the class blessing.
			local current = row.singles[member.name]
			local order = {}
			for _, key in ipairs(Data.BLESSINGS) do
				if key ~= row.assign[member.class] then
					order[#order + 1] = key
				end
			end
			ns.State:SetSingle(row.name, member.name, Cycle(order, row.known, current, step))
		end)
		Skin.Tooltip(cell, function(tooltip)
			local row, member = cell.row, line.member
			local key, single = ns.State:BlessingFor(row, member)
			tooltip:AddLine(row.name, ns.ClassColor("PALADIN"))
			if key then
				tooltip:AddLine((single and "Single Blessing of " or "Class blessing: ") .. Data.blessings[key].label, 1, 1, 1)
				tooltip:AddLine("On " .. member.name .. ": " .. ns.Tracker:Status(member, key), 0.8, 0.8, 0.8)
			else
				tooltip:AddLine("No blessing", 1, 1, 1)
			end
			Hint(tooltip, row)
		end)
		line.cells[index] = cell
	end
	return cell
end

local function PaintPlayers(sorted)
	local list = openClass and ns.Roster:OfClass(openClass) or {}
	players:SetShown(#list > 0)
	if #list == 0 then
		return 0
	end
	players.title:SetText(ns.ColorName(ns.ClassName(openClass), openClass))
	for i, row in ipairs(sorted) do
		local label = players.labels[i]
		if not label then
			label = Skin.Text(players, "CENTER", -2)
			label:SetWidth(CELL + 1)
			label:SetPoint("TOP", players, "TOPLEFT", LEFT + NAME + GAP + 124 + (i - 1) * (CELL + GAP) + CELL / 2, -9)
			players.labels[i] = label
		end
		label:SetText(ns.FirstName(row.name))
		label:Show()
	end
	for i = #sorted + 1, #players.labels do
		players.labels[i]:Hide()
	end
	for i, member in ipairs(list) do
		local line = players[i] or CreatePlayerLine(i)
		line.member = member
		line.name:SetText(member.name)
		line.name:SetAlpha(member.online and 1 or 0.5)
		local spec, source = ns.Inspect:Describe(member)
		line.spec.text:SetText(source and spec or "spec ?")
		for j, row in ipairs(sorted) do
			local cell = PlayerCell(line, j)
			cell.row = row
			local key, single = ns.State:BlessingFor(row, member)
			PaintCell(cell, key and ns.BlessingIcon(key, not single and ns.State:HasGreater(row, key)))
			cell.icon:SetAlpha(single and 1 or 0.45)
			cell:Show()
		end
		for j = #sorted + 1, #line.cells do
			line.cells[j]:Hide()
		end
		line:Show()
	end
	for i = #list + 1, #players do
		players[i]:Hide()
	end
	local height = 26 + #list * 24 + 6
	players:SetHeight(height)
	return height
end

-- The window ------------------------------------------------------------------------------------------------

local function CreateFooter()
	footer = CreateFrame("Frame", nil, window)
	footer:SetSize(WIDTH, 22)
	local x = LEFT
	local function Add(button, gap)
		button:SetPoint("LEFT", x, 0)
		x = x + button:GetWidth() + (gap or 6)
		return button
	end

	local auto = Add(Skin.Button(footer, "Auto-assign", 96, function() ns.State:AutoAssign() end), 1)
	Skin.Tooltip(auto, function(tooltip)
		tooltip:AddLine("Auto-assign")
		tooltip:AddLine("Gives everyone auras, seals and blessings by their talent spec.", 0.8, 0.8, 0.8, true)
		local count = ns.db.countCamp and ns.Camp:Count() or 0
		if count > 0 then
			tooltip:AddLine(("Campfire buffs count for %d %s."):format(count, count == 1 and "player" or "players"), 0.8, 0.8, 0.8, true)
		end
	end)
	Add(Skin.Button(footer, "v", 20, function(self)
		MenuUtil.CreateContextMenu(self, function(_, root)
			root:CreateButton("Auras only", function() ns.State:AutoAssign("auras") end)
			root:CreateButton("Seals only", function() ns.State:AutoAssign("seals") end)
			root:CreateButton("Blessings only", function() ns.State:AutoAssign("blessings") end)
		end)
	end))
	if ns.isPaladin then
		footer.free = Add(Skin.Button(footer, "Free Assignment", 116, function()
			ns.State:SetFree(not ns.State.own.free)
		end))
		Skin.Tooltip(footer.free, function(tooltip)
			tooltip:AddLine("Free Assignment: " .. (ns.State.own.free and "on" or "off"))
			tooltip:AddLine("While it is on, anyone in the group with the addon can change your assignments. Otherwise only the leader and assistants can.", 0.8, 0.8, 0.8, true)
		end)
	end
	Add(Skin.Button(footer, "Clear", 60, function() StaticPopup_Show("SEALEDANDBLESSED_CLEAR") end))
	local report = Add(Skin.Button(footer, "Report", 60, function() ns.State:Report() end))
	Skin.Tooltip(report, function(tooltip)
		tooltip:AddLine("Report")
		local parts = ns.State:ReportParts()
		tooltip:AddLine(parts and "Writes the " .. parts .. " to group chat." or "Nothing is chosen in the settings.", 0.8, 0.8, 0.8)
	end)
	Add(Skin.Button(footer, "Settings", 70, function() ns.Settings:Toggle() end))
end

StaticPopupDialogs.SEALEDANDBLESSED_CLEAR = {
	text = "Clear all auras, seals and blessings of every paladin you can change?",
	button1 = YES,
	button2 = NO,
	OnAccept = function() ns.State:Clear() end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

local function Create()
	window = Skin.Window("SealedAndBlessedBoard", "Sealed & Blessed", "boardPosition")
	window:SetWidth(WIDTH)
	CreateHeader(1, "Aura")
	CreateHeader(2, "Seal")
	for i, class in ipairs(Data.CLASSES) do
		headers[i] = CreateHeader(i + 2, nil, class)
	end
	window.empty = Skin.Text(window, "CENTER")
	window.empty:SetPoint("TOP", 0, -(TOP + 38))
	window.empty:SetText("No paladins in the group.")
	window.empty:SetTextColor(0.7, 0.7, 0.7)
	CreateFooter()

	players = CreateFrame("Frame", nil, window)
	players:SetSize(WIDTH, 10)
	players.labels = {}
	players.title = Skin.Text(players)
	players.title:SetPoint("TOPLEFT", LEFT, -8)
	ns.AddScreen(function() Board:Refresh() end)
end

function Board:Refresh()
	if not window or not window:IsShown() then
		return
	end
	window:SetScale(ns.db.boardScale)
	for _, header in ipairs(headers) do
		PaintHeader(header)
	end
	local sorted = ns.State:Sorted()
	for i, row in ipairs(sorted) do
		local line = rows[i] or CreateRow(i)
		PaintRow(line, row)
		line:Show()
	end
	for i = #sorted + 1, #rows do
		rows[i]:Hide()
	end
	window.empty:SetShown(#sorted == 0)

	local y = TOP + 32 + math.max(1, #sorted) * (ROW + GAP)
	players:ClearAllPoints()
	players:SetPoint("TOPLEFT", 0, -y)
	y = y + PaintPlayers(sorted) + 6
	footer:ClearAllPoints()
	footer:SetPoint("TOPLEFT", 0, -y)
	if footer.free then
		Skin.SetStatus(footer.free, ns.State.own.free and "good" or nil)
	end
	window:SetHeight(y + 22 + 10)
end

function Board:Toggle()
	if not window then
		Create()
	end
	window:SetShown(not window:IsShown())
	if window:IsShown() then
		ns.Inspect:Wake()
		ns.Tracker:ReadAll()
		self:Refresh()
	end
end

-- Minimap button ------------------------------------------------------------------------------------------------

local minimapButton

local function PlaceMinimapButton()
	local angle = math.rad(ns.db.minimapAngle)
	local radius = Minimap:GetWidth() / 2 + 6
	minimapButton:ClearAllPoints()
	minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
	minimapButton:SetShown(ns.db.minimap)
end

function Board:CreateMinimapButton()
	minimapButton = CreateFrame("Button", "SealedAndBlessedMinimapButton", Minimap)
	minimapButton:SetSize(24, 24)
	minimapButton:SetFrameStrata("MEDIUM")
	minimapButton:SetFrameLevel(8)
	Skin.Bar(minimapButton)
	local icon = Skin.Icon(minimapButton, 20)
	icon:SetPoint("CENTER")
	-- The same picture as in the addon list. Only its edge is cut off, because the button has its own.
	icon:SetTexture("Interface\\AddOns\\SealedAndBlessed\\Media\\Icon.tga")
	icon:SetTexCoord(0.03, 0.97, 0.03, 0.97)
	minimapButton:RegisterForClicks("AnyUp")
	minimapButton:RegisterForDrag("LeftButton")
	minimapButton:SetScript("OnClick", function(_, mouse)
		if mouse == "RightButton" then
			ns.Settings:Toggle()
		else
			Board:Toggle()
		end
	end)
	minimapButton:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local x, y = GetCursorPosition()
			local scale = Minimap:GetEffectiveScale()
			local centerX, centerY = Minimap:GetCenter()
			ns.db.minimapAngle = math.deg(math.atan2(y / scale - centerY, x / scale - centerX))
			PlaceMinimapButton()
		end)
	end)
	minimapButton:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	Skin.Tooltip(minimapButton, function(tooltip)
		tooltip:AddLine("Sealed & Blessed")
		tooltip:AddLine("Click for the board, right-click for settings.", 0.8, 0.8, 0.8)
	end)
	PlaceMinimapButton()
	self.PlaceMinimapButton = PlaceMinimapButton
end
