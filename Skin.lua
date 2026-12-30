local _, ns = ...

-- The look: one flat texture, a thin border, and colour only to show how something stands.
local Skin = {}
ns.Skin = Skin

local LSM = LibStub("LibSharedMedia-3.0")
local OWN_TEXTURE = "Interface\\AddOns\\SealedAndBlessed\\Media\\Minimal.tga"
local WHITE = "Interface\\Buttons\\WHITE8X8"

local panels, bars, texts = {}, {}, {}

function Skin:Load()
	LSM:Register("statusbar", "Sealed & Blessed Minimal", OWN_TEXTURE)
	LSM.RegisterCallback(self, "LibSharedMedia_Registered", function(_, kind)
		if kind == "statusbar" or kind == "font" then
			ns.Soon("skin", 0.5, function() Skin:Apply() end)
		end
	end)
end

-- EllesmereUI shares its fonts through LibSharedMedia but keeps its bar textures in a list of its own.
local ellesmere -- { paths = { [name] = path }, names = { name, ... } }
local function Ellesmere()
	local build = not ellesmere and type(_G.EllesmereUI) == "table" and _G.EllesmereUI.BuildBarTextureTables
	if build then
		local ok, paths, labels, order = pcall(build, true)
		if ok and type(paths) == "table" and type(labels) == "table" and type(order) == "table" then
			ellesmere = { paths = {}, names = {} }
			for _, key in ipairs(order) do
				if paths[key] then
					local name = "Ellesmere: " .. tostring(labels[key] or key):gsub(" %(.*%)$", "")
					ellesmere.paths[name] = paths[key]
					ellesmere.names[#ellesmere.names + 1] = name
				end
			end
		end
	end
	return ellesmere
end

function Skin.Textures()
	local list = {}
	for _, name in ipairs(LSM:List("statusbar")) do
		list[#list + 1] = name
	end
	local more = Ellesmere()
	for _, name in ipairs(more and more.names or {}) do
		list[#list + 1] = name
	end
	return list
end

function Skin.Fonts()
	return LSM:List("font")
end

-- The chosen texture. Minimalist comes with ElvUI; without it there is one of our own.
function Skin.Texture(name)
	name = name or ns.db.texture
	local more = Ellesmere()
	return more and more.paths[name] or LSM:Fetch("statusbar", name, true) or OWN_TEXTURE
end

function Skin.FontPath(name)
	return LSM:Fetch("font", name or ns.db.font, true) or STANDARD_TEXT_FONT
end

local COLOR_OF = { good = "colorGood", soon = "colorSoon", missing = "colorMissing" }

local function PaintBar(frame)
	local key = COLOR_OF[frame.status or ""]
	local color = ns.db[key or "colorBack"]
	frame.back:SetTexture(Skin.Texture())
	frame.back:SetVertexColor(color[1], color[2], color[3], key and 0.9 or ns.db.opacity)
end

local function PaintBorder(frame)
	local size = ns.db.border
	for i, line in ipairs(frame.lines) do
		line:SetShown(size > 0)
		if i <= 2 then
			line:SetHeight(math.max(size, 1))
		else
			line:SetWidth(math.max(size, 1))
		end
	end
end

local function AddBorder(frame)
	frame.lines = {}
	for i, points in ipairs({
		{ "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" },
	}) do
		local line = frame:CreateTexture(nil, "BORDER")
		line:SetTexture(WHITE)
		line:SetVertexColor(0, 0, 0, 1)
		line:SetPoint(points[1])
		line:SetPoint(points[2])
		frame.lines[i] = line
	end
	PaintBorder(frame)
end

-- A window or a plain box.
function Skin.Panel(frame)
	frame.back = frame:CreateTexture(nil, "BACKGROUND")
	frame.back:SetTexture(WHITE)
	frame.back:SetAllPoints()
	AddBorder(frame)
	panels[#panels + 1] = frame
	local color = ns.db.colorBack
	frame.back:SetVertexColor(color[1], color[2], color[3], math.min(1, ns.db.opacity + 0.15))
	return frame
end

-- Something with the texture that shows a status.
function Skin.Bar(frame)
	frame.back = frame:CreateTexture(nil, "BACKGROUND")
	frame.back:SetAllPoints()
	AddBorder(frame)
	bars[#bars + 1] = frame
	PaintBar(frame)
	return frame
end

-- status: "good", "soon", "missing", or anything else for plain.
function Skin.SetStatus(frame, status)
	if frame.status ~= status then
		frame.status = status
		PaintBar(frame)
	end
end

local function PaintText(text)
	text:SetFont(Skin.FontPath(), ns.db.fontSize + (text.sizeOffset or 0), "")
	text:SetShadowOffset(1, -1)
	text:SetShadowColor(0, 0, 0, 1)
end

function Skin.Text(parent, justify, sizeOffset)
	local text = parent:CreateFontString(nil, "OVERLAY")
	text.sizeOffset = sizeOffset
	PaintText(text)
	text:SetJustifyH(justify or "LEFT")
	text:SetWordWrap(false)
	texts[#texts + 1] = text
	return text
end

function Skin.Icon(parent, size)
	local icon = parent:CreateTexture(nil, "ARTWORK")
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	if size then
		icon:SetSize(size, size)
	end
	return icon
end

function Skin.SetClassIcon(icon, class)
	icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CharacterCreate-Classes")
	local coords = CLASS_ICON_TCOORDS[class]
	if coords then
		local l, r, t, b = unpack(coords)
		local x, y = (r - l) * 0.08, (b - t) * 0.08
		icon:SetTexCoord(l + x, r - x, t + y, b - y)
	end
end

-- Puts changed settings on everything there is.
function Skin:Apply()
	for _, frame in ipairs(panels) do
		local color = ns.db.colorBack
		frame.back:SetVertexColor(color[1], color[2], color[3], math.min(1, ns.db.opacity + 0.15))
		PaintBorder(frame)
	end
	for _, frame in ipairs(bars) do
		PaintBar(frame)
		PaintBorder(frame)
	end
	for _, text in ipairs(texts) do
		PaintText(text)
	end
	ns.QueueUpdate()
end

-- Small controls for the windows ------------------------------------------------------------

function Skin.Button(parent, label, width, onClick)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(width, 22)
	Skin.Bar(button)
	button.text = Skin.Text(button, "CENTER")
	button.text:SetPoint("LEFT", 4, 0)
	button.text:SetPoint("RIGHT", -4, 0)
	button.text:SetText(label)
	local light = button:CreateTexture(nil, "HIGHLIGHT")
	light:SetTexture(WHITE)
	light:SetVertexColor(1, 1, 1, 0.08)
	light:SetAllPoints()
	button:RegisterForClicks("AnyUp")
	button:SetScript("OnClick", onClick)
	return button
end

function Skin.Tooltip(frame, build)
	frame:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		build(GameTooltip, self)
		GameTooltip:Show()
	end)
	frame:HookScript("OnLeave", function()
		GameTooltip:Hide()
	end)
end

-- A window that can be moved, with a title and a close button. It remembers where it was.
function Skin.Window(name, title, key)
	local window = CreateFrame("Frame", name, UIParent)
	Skin.Panel(window)
	window:SetFrameStrata("HIGH")
	window:SetToplevel(true)
	window:SetClampedToScreen(true)
	window:EnableMouse(true)
	window:SetMovable(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", window.StartMoving)
	window:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, relative, x, y = self:GetPoint()
		ns.db[key] = { point, relative, x, y }
	end)
	local saved = ns.db[key]
	if saved then
		window:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
	else
		window:SetPoint("CENTER", 0, 80)
	end
	window.title = Skin.Text(window, "LEFT", 2)
	window.title:SetPoint("TOPLEFT", 10, -9)
	window.title:SetText(title)
	local close = CreateFrame("Button", nil, window)
	close:SetSize(20, 20)
	close:SetPoint("TOPRIGHT", -6, -5)
	close.text = Skin.Text(close, "CENTER", 2)
	close.text:SetAllPoints()
	close.text:SetText("x")
	close:SetScript("OnClick", function() window:Hide() end)
	tinsert(UISpecialFrames, name)
	window:Hide()
	return window
end
