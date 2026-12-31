local _, ns = ...

-- The settings window: the bar, the look, and the lists auto-assign goes by.
local Settings = {}
ns.Settings = Settings

local Data, Skin = ns.Data, ns.Skin

-- Everything stands on one grid of nine cells, one per class, so all pages end at the same edges.
local CELL, GRID = 32, 36
local INNER = 8 * GRID + CELL
local MARGIN, TOP = 10, 66
local HALF = 152
local RIGHT = INNER - HALF -- where the second of two columns starts
local THIRD = 3 * GRID -- from one of three columns to the next

local window
local pages, tabs = {}, {}
local current -- the name of the open page
local refreshers = {} -- run when a setting or list changes

-- The window is as high as its page. It grows downwards, so the tabs stay where they are.
local function Fit()
	local left, top = window:GetLeft(), window:GetTop()
	if left and top then
		window:ClearAllPoints()
		window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
	end
	window:SetHeight(TOP + pages[current].height + MARGIN)
end

local function Changed()
	Skin:Apply()
	for _, refresh in ipairs(refreshers) do
		refresh()
	end
	Fit()
end

-- Controls ---------------------------------------------------------------------------------------------

local function Label(page, text, x, y)
	local label = Skin.Text(page)
	label:SetPoint("TOPLEFT", x, y)
	label:SetText(text)
	return label
end

local function Heading(page, text, x, y)
	local label = Label(page, text, x, y)
	label:SetTextColor(0.65, 0.65, 0.65)
	return label
end

local function Check(page, text, key, x, y, width, onChange)
	local check = CreateFrame("Button", nil, page)
	check:SetSize(width, 18)
	check:SetPoint("TOPLEFT", x, y)
	local box = CreateFrame("Frame", nil, check)
	box:SetSize(14, 14)
	box:SetPoint("LEFT")
	Skin.Bar(box)
	local label = Skin.Text(check)
	label:SetPoint("LEFT", 20, 0)
	label:SetPoint("RIGHT")
	label:SetText(text)
	check:SetScript("OnClick", function()
		ns.db[key] = not ns.db[key]
		if onChange then
			onChange()
		end
		Changed()
	end)
	refreshers[#refreshers + 1] = function()
		Skin.SetStatus(box, ns.db[key] and "good" or nil)
	end
	return check
end

local function Slider(page, text, key, low, high, step, x, y, width, format)
	local label = Label(page, "", x, y)
	label:SetWidth(width)
	local slider = CreateFrame("Slider", nil, page)
	slider:SetSize(width, 12)
	slider:SetPoint("TOPLEFT", x, y - 16)
	slider:SetOrientation("HORIZONTAL")
	Skin.Bar(slider)
	local thumb = slider:CreateTexture(nil, "ARTWORK")
	thumb:SetColorTexture(0.75, 0.75, 0.75, 1)
	thumb:SetSize(8, 12)
	slider:SetThumbTexture(thumb)
	slider:SetMinMaxValues(low, high)
	slider:SetValueStep(step)
	slider:SetObeyStepOnDrag(true)
	local function Show()
		label:SetText(text .. ": " .. (format or "%d"):format(ns.db[key]))
	end
	slider:SetScript("OnValueChanged", function(_, value, byUser)
		value = math.floor(value / step + 0.5) * step
		if byUser and value ~= ns.db[key] then
			ns.db[key] = value
			Show()
			Changed()
		end
	end)
	refreshers[#refreshers + 1] = function()
		slider:SetValue(ns.db[key])
		Show()
	end
	return slider
end

-- A button that opens a menu of media, with a preview of textures behind each name.
local function MediaPicker(page, text, key, list, x, y)
	Label(page, text, x, y)
	local button = Skin.Button(page, "", HALF, function(self)
		MenuUtil.CreateContextMenu(self, function(_, root)
			root:SetScrollMode(320)
			for _, name in ipairs(list()) do
				local item = root:CreateRadio(name, function()
					return ns.db[key] == name
				end, function()
					ns.db[key] = name
					Changed()
				end)
				if key == "texture" then
					item:AddInitializer(function(row)
						local preview = row:AttachTexture()
						preview:SetSize(70, 12)
						preview:SetPoint("RIGHT", -4, 0)
						preview:SetTexture(Skin.Texture(name))
						preview:SetVertexColor(0.4, 0.6, 0.45)
						return 280, 20
					end)
				end
			end
		end)
	end)
	button:SetPoint("TOPLEFT", x, y - 16)
	refreshers[#refreshers + 1] = function()
		local name = ns.db[key]
		button.text:SetText(name)
	end
end

local function ColorPicker(page, text, key, x, y)
	local button = CreateFrame("Button", nil, page)
	button:SetSize(HALF, 18)
	button:SetPoint("TOPLEFT", x, y)
	local box = button:CreateTexture(nil, "ARTWORK")
	box:SetSize(26, 14)
	box:SetPoint("LEFT")
	local label = Skin.Text(button)
	label:SetPoint("LEFT", 32, 0)
	label:SetPoint("RIGHT")
	label:SetText(text)
	button:SetScript("OnClick", function()
		local before = CopyTable(ns.db[key])
		ColorPickerFrame:SetupColorPickerAndShow({
			r = before[1], g = before[2], b = before[3],
			swatchFunc = function()
				ns.db[key] = { ColorPickerFrame:GetColorRGB() }
				Changed()
			end,
			cancelFunc = function()
				ns.db[key] = before
				Changed()
			end,
		})
	end)
	refreshers[#refreshers + 1] = function()
		box:SetColorTexture(unpack(ns.db[key]))
	end
end

-- Keys ---------------------------------------------------------------------------------------------------

-- Gives a key to an action, instead of the ones it had. nil takes them away. The game keeps this with its
-- own key bindings. Returns false if it doesn't allow it.
function Settings.Bind(action, key)
	if InCombatLockdown() then
		ns.Print("The game doesn't allow changing keys in combat.")
		return false
	end
	local context = C_KeyBindings.GetBindingContextForAction(action)
	local before = { GetBindingKey(action, nil, context) }
	local taken = key and GetBindingAction(key, false, context) or ""
	for _, old in ipairs(before) do
		SetBinding(old, nil, context)
	end
	if key and not SetBinding(key, action, context) then
		for _, old in ipairs(before) do
			SetBinding(old, action, context)
		end
		ns.Print(("The game doesn't allow the key %s."):format(GetBindingText(key)))
		return false
	end
	SaveBindings(GetCurrentBindingSet())
	if taken ~= "" and taken ~= action then
		ns.Print(("%s is no longer used for: %s."):format(GetBindingText(key), GetBindingName(taken)))
	end
	return true
end

local listening -- the key button that waits for a key

local function KeyButton(page, action, x, y, width)
	local button
	local function Stop()
		if listening == button then
			listening = nil
			button:EnableKeyboard(false)
			button:EnableMouseWheel(false)
		end
		local key = GetBindingKey(action, nil, C_KeyBindings.GetBindingContextForAction(action))
		button.text:SetText(key and GetBindingText(key) or "None")
		Skin.SetStatus(button, nil)
	end
	local function Take(key)
		if not IsKeyPressIgnoredForBinding(key) then
			Settings.Bind(action, CreateKeyChordStringUsingMetaKeyState(key))
			Stop()
		end
	end
	button = Skin.Button(page, "", width, function(_, mouse)
		if mouse == "RightButton" then
			Settings.Bind(action, nil)
			Stop()
		elseif mouse ~= "LeftButton" then
			if listening then
				Take(GetConvertedKeyOrButton(mouse))
			end
		elseif listening then
			Stop()
		elseif InCombatLockdown() then
			ns.Print("The game doesn't allow changing keys in combat.")
		else
			listening = button
			button:EnableKeyboard(true)
			button:EnableMouseWheel(true)
			button.text:SetText("Press a key")
			Skin.SetStatus(button, "soon")
		end
	end)
	button:SetPoint("TOPLEFT", x, y)
	button:SetScript("OnKeyDown", function(_, key)
		if key == "ESCAPE" then
			Stop()
		else
			Take(key)
		end
	end)
	button:SetScript("OnMouseWheel", function(_, delta)
		Take(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
	end)
	button:EnableKeyboard(false)
	button:EnableMouseWheel(false)
	-- It must not swallow keys once it is out of sight or a fight starts.
	button:SetScript("OnHide", Stop)
	button.Stop = Stop
	Skin.Tooltip(button, function(tooltip)
		tooltip:AddLine("Key for Next")
		tooltip:AddLine("Click, then press a key, a mouse button or turn the wheel. Escape: cancel, right-click: no key.", 0.8, 0.8, 0.8, true)
		tooltip:AddLine("Works with the bar hidden too.", 0.8, 0.8, 0.8)
	end)
	refreshers[#refreshers + 1] = Stop
	return button
end

ns.On("PLAYER_REGEN_DISABLED", function()
	if listening then
		listening.Stop()
	end
end)

-- Pages ----------------------------------------------------------------------------------------------------

local function BarPage(page)
	Heading(page, "Show", 0, 0)
	Check(page, "Casting bar", "barShown", 0, -18, HALF)
	Check(page, "Also when solo", "barSolo", RIGHT, -18, HALF)
	Check(page, "Aura", "barAura", 0, -38, HALF)
	Check(page, "Seal", "barSeal", RIGHT, -38, HALF)
	Check(page, "Classes", "barClasses", 0, -58, HALF)
	Check(page, "Next", "barNext", RIGHT, -58, HALF)

	Heading(page, "Layout", 0, -88)
	Check(page, "Vertical", "barVertical", 0, -106, THIRD - 4)
	local reverse = Check(page, "Reverse", "barReverse", THIRD, -106, THIRD - 4)
	Skin.Tooltip(reverse, function(tooltip) tooltip:AddLine("Grows to the left or up.") end)
	Check(page, "Lock", "barLocked", 2 * THIRD, -106, THIRD - 4)

	Slider(page, "Button width", "barWidth", 50, 160, 1, 0, -136, HALF)
	Slider(page, "Button height", "barHeight", 16, 44, 1, RIGHT, -136, HALF)
	Slider(page, "Spacing", "barSpacing", 0, 12, 1, 0, -174, HALF)
	Slider(page, "Scale", "barScale", 0.6, 2, 0.05, RIGHT, -174, HALF, "%.2f")
	Slider(page, "Yellow below this many minutes", "warnMinutes", 1, 30, 1, 0, -212, INNER)

	Label(page, "Key for Next", 0, -254)
	KeyButton(page, ns.NEXT_BINDING, RIGHT, -249, HALF)
	page.height = 271
end

local function GeneralPage(page)
	MediaPicker(page, "Texture", "texture", Skin.Textures, 0, 0)
	MediaPicker(page, "Font", "font", Skin.Fonts, RIGHT, 0)
	Slider(page, "Font size", "fontSize", 8, 18, 1, 0, -50, HALF)
	Slider(page, "Border", "border", 0, 3, 1, RIGHT, -50, HALF)
	Slider(page, "Opacity", "opacity", 0.2, 1, 0.05, 0, -88, HALF, "%.2f")
	Slider(page, "Board scale", "boardScale", 0.6, 1.6, 0.05, RIGHT, -88, HALF, "%.2f")

	Heading(page, "Colours", 0, -130)
	ColorPicker(page, "Blessed", "colorGood", 0, -148)
	ColorPicker(page, "Running out", "colorSoon", RIGHT, -148)
	ColorPicker(page, "Missing", "colorMissing", 0, -170)
	ColorPicker(page, "Background", "colorBack", RIGHT, -170)

	Heading(page, "Report writes", 0, -200)
	Check(page, "Auras", "reportAuras", 0, -218, THIRD - 4)
	Check(page, "Seals", "reportSeals", THIRD, -218, THIRD - 4)
	Check(page, "Blessings", "reportBlessings", 2 * THIRD, -218, THIRD - 4)

	Check(page, "Minimap button", "minimap", 0, -248, INNER, function() ns.Board.PlaceMinimapButton() end)
	page.height = 266
end

local KINDS = {
	aura = { order = Data.AURAS, defs = Data.auras, icon = ns.AuraIcon },
	seal = { order = Data.SEALS, defs = Data.seals, icon = ns.SealIcon },
	blessing = { order = Data.BLESSINGS, defs = Data.blessings, icon = ns.BlessingIcon },
}

-- The list as shown: what is on it in order, then the rest, switched off.
local function Shown(kind, id)
	local list = ns.GetList(kind, id)
	local on, all = {}, {}
	for i, key in ipairs(list) do
		on[key], all[i] = true, key
	end
	for _, key in ipairs(KINDS[kind].order) do
		if not on[key] then
			all[#all + 1] = key
		end
	end
	return all, #list
end

-- Moves an entry one place forward, or switches it on or off. Returns the new list.
function Settings.MoveUp(list, place)
	local new = CopyTable(list)
	if place > 1 and place <= #new then
		new[place], new[place - 1] = new[place - 1], new[place]
	end
	return new
end

function Settings.Switch(list, key)
	local new, found = {}, false
	for _, other in ipairs(list) do
		if other == key then
			found = true
		else
			new[#new + 1] = other
		end
	end
	if not found then
		new[#new + 1] = key
	end
	return new
end

local function CreateListRow(page, kind)
	local line = CreateFrame("Frame", nil, page)
	line:SetSize(INNER, 24)
	line.label = Skin.Text(line)
	line.label:SetPoint("LEFT")
	line.label:SetWidth(3 * GRID)
	line.icons = {}
	for i in ipairs(KINDS[kind].order) do
		local button = CreateFrame("Button", nil, line)
		button:SetSize(22, 22)
		button:SetPoint("LEFT", (i + 2) * GRID + (CELL - 22) / 2, 0)
		button.icon = Skin.Icon(button)
		button.icon:SetAllPoints()
		button:RegisterForClicks("AnyUp")
		button:SetScript("OnClick", function(_, mouse)
			local list = ns.GetList(kind, line.id)
			local all, count = Shown(kind, line.id)
			if mouse == "RightButton" or i > count then
				ns.SetList(kind, line.id, Settings.Switch(list, all[i]))
			else
				ns.SetList(kind, line.id, Settings.MoveUp(list, i))
			end
			Changed()
		end)
		Skin.Tooltip(button, function(tooltip)
			local all, count = Shown(kind, line.id)
			tooltip:AddLine(KINDS[kind].defs[all[i]].label)
			tooltip:AddLine(i > count and "Not used. Click to add it." or "Click to move it forward, right-click to leave it out.",
				0.8, 0.8, 0.8)
		end)
		line.icons[i] = button
	end
	function line:Paint(id, label)
		self.id = id
		self.label:SetText(label)
		local all, count = Shown(kind, id)
		for i, button in ipairs(self.icons) do
			button.icon:SetTexture(KINDS[kind].icon(all[i]))
			button.icon:SetDesaturated(i > count)
			button.icon:SetAlpha(i > count and 0.3 or 1)
		end
	end
	return line
end

local function ListPage(page)
	local class = "PALADIN"
	local classButtons = {}
	for i, name in ipairs(Data.CLASSES) do
		local button = CreateFrame("Button", nil, page)
		button:SetSize(CELL, CELL)
		button:SetPoint("TOPLEFT", (i - 1) * GRID, 0)
		Skin.Bar(button)
		local icon = Skin.Icon(button, CELL - 6)
		icon:SetPoint("CENTER")
		Skin.SetClassIcon(icon, name)
		button:SetScript("OnClick", function()
			class = name
			Changed()
		end)
		Skin.Tooltip(button, function(tooltip) tooltip:AddLine(ns.ClassName(name), ns.ClassColor(name)) end)
		classButtons[name] = button
	end

	-- Aura and seal come first, for paladins only.
	local sections = {}
	for _, kind in ipairs({ "aura", "seal", "blessing" }) do
		local section = { kind = kind, rows = {} }
		section.heading = Heading(page, kind == "aura" and "Auras" or kind == "seal" and "Seals" or "Blessings", 0, 0)
		for i = 1, 4 do
			section.rows[i] = CreateListRow(page, kind)
		end
		sections[#sections + 1] = section
	end
	local reset = Skin.Button(page, "Reset", 50, function()
		for _, id in ipairs({ class, unpack(Data.SPECS[class]) }) do
			for _, kind in ipairs({ "aura", "seal", "blessing" }) do
				ns.db[kind .. "Lists"][id] = nil
			end
		end
		Changed()
	end)
	reset:SetPoint("BOTTOMRIGHT", 0, 0)
	Skin.Tooltip(reset, function(tooltip) tooltip:AddLine("Puts this class's lists back to the defaults.") end)

	local camp = Check(page, "Count campfire buffs", "countCamp", 0, 0, INNER)
	Skin.Tooltip(camp, function(tooltip)
		tooltip:AddLine("Count campfire buffs")
		tooltip:AddLine("Lodestone is like Might, Mana Well like Wisdom and Fish Bowl like Kings. Auto-assign gives a player what the campfire doesn't, first.", 0.8, 0.8, 0.8, true)
		tooltip:AddLine("Only works for campfire buffs you have too, as the game doesn't show you the others. They count with 30 minutes or more left.", 0.8, 0.8, 0.8, true)
	end)

	-- Ends at the button and takes a second line if it has to, so a large font can't run into it.
	local note = Heading(page, "Best first. Click: forward, right-click: on/off.", 0, 0)
	note:ClearAllPoints()
	note:SetPoint("LEFT", page, "BOTTOMLEFT", 0, reset:GetHeight() / 2)
	note:SetPoint("RIGHT", reset, "LEFT", -8, 0)
	note:SetWordWrap(true)

	refreshers[#refreshers + 1] = function()
		for name, button in pairs(classButtons) do
			Skin.SetStatus(button, name == class and "good" or nil)
		end
		local y = -38
		for _, section in ipairs(sections) do
			local shown = section.kind == "blessing" or class == "PALADIN"
			section.heading:SetShown(shown)
			for _, row in ipairs(section.rows) do
				row:SetShown(shown)
			end
			if shown then
				section.heading:ClearAllPoints()
				section.heading:SetPoint("TOPLEFT", 0, y)
				y = y - 16
				for i, row in ipairs(section.rows) do
					local spec = Data.SPECS[class][i]
					row:Paint(spec or class, spec and Data.specNames[spec] or "Unknown")
					row:ClearAllPoints()
					row:SetPoint("TOPLEFT", 0, y)
					y = y - 23
				end
				y = y - 8
			end
		end
		camp:ClearAllPoints()
		camp:SetPoint("TOPLEFT", 0, y)
		page.height = -y + 18 + 10 + reset:GetHeight()
	end
end

local function Open(name)
	current = name
	for other, page in pairs(pages) do
		page:SetShown(other == name)
		Skin.SetStatus(tabs[other], other == name and "good" or nil)
	end
	Fit()
end

local function Create()
	window = Skin.Window("SealedAndBlessedSettings", "Sealed & Blessed settings", "settingsPosition")
	window:SetSize(INNER + 2 * MARGIN, 300)
	local x = MARGIN
	for _, tab in ipairs({ { "Bar", BarPage }, { "General", GeneralPage }, { "Auto-assign", ListPage } }) do
		local name, build = tab[1], tab[2]
		local button = Skin.Button(window, name, THIRD - 4, function() Open(name) end)
		button:SetPoint("TOPLEFT", x, -32)
		x = x + THIRD
		tabs[name] = button
		local page = CreateFrame("Frame", nil, window)
		page:SetPoint("TOPLEFT", MARGIN, -TOP)
		page:SetPoint("BOTTOMRIGHT", -MARGIN, MARGIN)
		pages[name] = page
		build(page)
	end
	-- The lists know their height once they are filled in.
	for _, refresh in ipairs(refreshers) do
		refresh()
	end
	Open("Bar")
end

function Settings:Toggle()
	if not window then
		Create()
	end
	window:SetShown(not window:IsShown())
	if window:IsShown() then
		Changed()
	end
end
