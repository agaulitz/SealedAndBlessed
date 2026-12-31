-- luajit curseforge/gallery.lua <folder> : writes bar.html, board.html and settings.html, the example
-- pictures for the listing. The windows are the addon's own, as the mock client in tests lays them out.
-- The icons are drawn here, because the game's own aren't available outside it.
local Mock = assert(loadfile("tests/mock.lua"))()

-- A raid with two paladins ---------------------------------------------------------------------

local known = {}
for _, id in ipairs({ 25291, 19838, 25290, 20217, 25782, 25916, 25918, 25898, 10301, 10293, 19746, 20308, 20357, 20349, 20164, 19896, 19898, 19900 }) do known[id] = true end
local units = {
	{ first = "Anna", last = "Bright", class = "PALADIN", points = { 0, 0, 51 }, assistant = true },
	{ first = "Bo", last = "Stonehammer", class = "PALADIN", points = { 51, 0, 0 }, leader = true },
	{ first = "Fay", last = "Claw", class = "DRUID", points = { 0, 51, 0 } }, { first = "Fin", last = "Thorn", class = "DRUID", points = { 0, 51, 0 } },
	{ first = "Rea", last = "Leafwhisper", class = "DRUID", points = { 0, 0, 51 } }, { first = "Roy", last = "Moss", class = "DRUID", points = { 0, 0, 51 } },
	{ first = "Sly", class = "ROGUE", points = { 0, 51, 0 } }, { first = "Sue", class = "ROGUE", points = { 51, 0, 0 } },
	{ first = "Max", class = "MAGE", points = { 51, 0, 0 } }, { first = "Wes", class = "WARRIOR", points = { 0, 51, 0 } },
	{ first = "Hal", class = "HUNTER", points = { 0, 51, 0 } }, { first = "Pia", class = "PRIEST", points = { 0, 51, 0 } },
	{ first = "Wyn", class = "WARLOCK", points = { 0, 51, 0 } }, { first = "Ida", class = "WARRIOR", points = { 51, 0, 0 } },
}
local C = Mock.New({ units = units, raid = true, spells = known })
local CLASS = {
	WARRIOR = { 0.78, 0.61, 0.43 }, ROGUE = { 1, 0.96, 0.41 }, PRIEST = { 1, 1, 1 }, DRUID = { 1, 0.49, 0.04 }, PALADIN = { 0.96, 0.55, 0.73 },
	HUNTER = { 0.67, 0.83, 0.45 }, MAGE = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 }, SHAMAN = { 0, 0.44, 0.87 },
}
for class, c in pairs(CLASS) do
	C.env.RAID_CLASS_COLORS[class] = { r = c[1], g = c[2], b = c[3] }
	C.env.LOCALIZED_CLASS_NAMES_MALE[class] = class:sub(1, 1) .. class:sub(2):lower()
end
local ns = C.Load()
local SetClassIcon = ns.Skin.SetClassIcon
ns.Skin.SetClassIcon = function(icon, class) icon._class = class SetClassIcon(icon, class) end
C.Run(60)
C.Say(2, "BLESSED1", "H;0.1.0;11541;wisdom,light;-")
C.Say(2, "PLPWR", "SELF 706070nnnnnn@nnnnnnnnn")
C.Run(1)
ns.State:AutoAssign()
C.Run(2)

local own = ns.State.own
local function BlessClass(index, except)
	local class = units[index].class
	C.Bless(25898, index, 2)
	local key = own.assign[class]
	if key and key ~= "kings" then C.Bless(ns.Data.blessings[key].greater[#ns.Data.blessings[key].greater][1], index, 1) end
	for i, unit in ipairs(units) do
		local single = own.singles[unit.name]
		if unit.class == class and single and i ~= except then
			local ranks = ns.Data.blessings[single].ranks
			C.Bless(ranks[#ranks][1] or ranks[#ranks], i, 1)
		end
	end
end
BlessClass(11) -- the hunter's is about to run out
C.Run(3360)
for _, index in ipairs({ 10, 7, 12, 9, 13, 1 }) do BlessClass(index) end
BlessClass(3, 6) -- one restoration druid still waits for Wisdom
table.insert(units[1].auras, { spellId = ns.Data.auras[own.aura].ranks[1], expirationTime = 0, sourceUnit = C.Token(1), by = 1 })
C.Fire("UNIT_AURA", C.Token(1))
C.Run(2)

-- Icons ------------------------------------------------------------------------------------------------

local GLYPH = {
	-- blessings
	might = { "#b5472f", "<path d='M12 3l7 7h-4v5H9v-5H5z'/><rect x='9' y='17' width='6' height='3'/>" },
	wisdom = { "#2f6fb5", "<path d='M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z'/>" },
	kings = { "#b58a1f", "<path d='M3 7l4.5 4L12 4l4.500 7L21 7l-2 11H5z'/>" },
	-- auras
	devotion = { "#5c6f8c", "<path d='M12 3l8 3v6c0 5-3.500 8-8 10-4.500-2-8-5-8-10V6z'/>" },
	retribution = { "#8c4a7a", "<path d='M12 2l2.500 6.500L21 6l-2.500 6L21 18l-6.500-2.500L12 22l-2.500-6.500L3 18l2.500-6L3 6l6.500 2.500z'/>" },
	concentration = { "#4a7f7a", "<path fill-rule='evenodd' d='M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zm0 3a6 6 0 1 1 0 12 6 6 0 0 1 0-12z'/><circle cx='12' cy='12' r='3'/>" },
	shadow = { "#55407f", "<path d='M15 3a9 9 0 1 0 6 13A8 8 0 0 1 15 3z'/>" },
	frost = { "#3f7fa8", "<path d='M11 2h2v20h-2zM2.800 7.900l1-1.700 17.400 9.900-1 1.700zM20.200 6.200l1 1.700-17.400 9.900-1-1.700z'/>" },
	fire = { "#a8561f", "<path d='M13 2c1 5 6 7 6 13a7 7 0 0 1-14 0c0-3 2-5 3-7 1 2 2 3 3 3 0-3 0-6 2-9z'/>" },
	-- seals: a ring around the sign
	["seal wisdom"] = { "#24507f", "<path d='M12 6c2.700 3.500 4 5.500 4 7.500a4 4 0 0 1-8 0c0-2 1.300-4 4-7.500z'/>", true },
	["seal light"] = { "#8c7425", "<circle cx='12' cy='12' r='3.200'/><path d='M11.300 5.500h1.400v2.400h-1.400zM11.300 16.100h1.400v2.400h-1.400zM5.500 11.300h2.400v1.400H5.500zM16.100 11.300h2.400v1.400h-2.400z'/>", true },
	["seal crusader"] = { "#8c3630", "<path d='M10.700 6h2.600v4.500H18v2.600h-4.700V18h-2.600v-4.900H6v-2.600h4.700z'/>", true },
	["seal justice"] = { "#6b6b6b", "<path d='M7 7h10v5H7zM11 12h2v6.500h-2z'/>", true },
	-- classes, in their colours
	WARRIOR = { 0, "<path d='M19 3l2 2L10 16l1.500 1.500L10 19l-2-2-3 3.500L3.500 19 7 16l-2-2 1.500-1.500L8 14z'/>" },
	ROGUE = { 0, "<path d='M12 2l3 10-1.500 3h-3L9 12zM7.500 16h9v2h-9zM11 18h2v4h-2z'/>" },
	PRIEST = { 0, "<path d='M10.500 3h3v5H18v3h-4.500v10h-3V11H6V8h4.500z'/>" },
	DRUID = { 0, "<ellipse cx='6' cy='10' rx='2' ry='2.800'/><ellipse cx='10' cy='6' rx='2' ry='2.800'/><ellipse cx='14.500' cy='6' rx='2' ry='2.800'/><ellipse cx='18.500' cy='10' rx='2' ry='2.800'/><path d='M12.200 11c3 0 5.500 4 5.500 6.500S15 20 12.200 20s-5.500 0-5.500-2.500 2.500-6.500 5.500-6.500z'/>" },
	PALADIN = { 0, "<path d='M6 4h12v7H6zM10.700 11h2.600v10h-2.600z'/>" },
	HUNTER = { 0, "<path fill-rule='evenodd' d='M6 3c10 1 14 6 14.500 15l-2.300-.2C17.500 11 14 6.500 6 5.300z'/><path d='M4 20l9-9-2.500-.5L17 7l-3.500 6.500L13 11 5.500 21.500z'/>" },
	MAGE = { 0, "<path d='M12 2l2.300 7.700L22 12l-7.700 2.300L12 22l-2.300-7.700L2 12l7.700-2.300z'/>" },
	WARLOCK = { 0, "<path fill-rule='evenodd' d='M12 3c5 0 8 3 8 7.500 0 2.500-1 4-2.500 5V20h-11v-4.500C5 14.500 4 13 4 10.500 4 6 7 3 12 3zM8.500 9a2 2 0 1 0 0 4 2 2 0 0 0 0-4zm7 0a2 2 0 1 0 0 4 2 2 0 0 0 0-4z'/>" },
	SHAMAN = { 0, "<path d='M14 2L5 13h5.500L8 22l10-12h-6z'/>" },
}
local spells = {}
for key, def in pairs(ns.Data.blessings) do for _, list in ipairs({ def.ranks, def.greater }) do for _, e in ipairs(list) do spells[e[1]] = key end end end
for key, def in pairs(ns.Data.auras) do for _, id in ipairs(def.ranks) do spells[id] = key end end
for key, def in pairs(ns.Data.seals) do for _, id in ipairs(def.ranks) do spells[id] = "seal " .. key end end

local function Rgb(c) return ("rgb(%d,%d,%d)"):format(c[1] * 255, c[2] * 255, c[3] * 255) end
local function IconHtml(w, x, y, size, alpha)
	local name = spells[w._texture] or w._class or w._parent.class
	local glyph = assert(GLYPH[name], "no icon for " .. tostring(name))
	local class = CLASS[name]
	return ("<svg style='left:%.2fpx;top:%.2fpx;width:%.2fpx;height:%.2fpx;opacity:%.2f' viewBox='0 0 24 24'><rect width='24' height='24' fill='%s'/>%s<g fill='%s'>%s</g></svg>"):format(
		x, y, size, size, alpha, class and "#23252b" or glyph[1], glyph[3] and "<circle cx='12' cy='12' r='9.500' fill='none' stroke='#fff' stroke-width='1.500' opacity='.7'/>" or "",
		class and Rgb(class) or "#fff", glyph[2])
end

-- Drawing ------------------------------------------------------------------------------------------------

local FX = { LEFT = 0, TOPLEFT = 0, BOTTOMLEFT = 0, CENTER = 0.5, TOP = 0.5, BOTTOM = 0.5, RIGHT = 1, TOPRIGHT = 1, BOTTOMRIGHT = 1 }
local FY = { TOP = 0, TOPLEFT = 0, TOPRIGHT = 0, CENTER = 0.5, LEFT = 0.5, RIGHT = 0.5, BOTTOM = 1, BOTTOMLEFT = 1, BOTTOMRIGHT = 1 }
local function Draw(root)
	local out, rects = {}, { [root] = { 0, 0, root._w, root._h } }
	local function Rect(w)
		if rects[w] then return unpack(rects[w]) end
		local px, py, pw, ph = Rect(w._parent)
		local width, height = w._w, w._kind == "FontString" and 14 or w._h
		if #w._points == 0 then return px, py, pw, ph end
		local x1, x2, y1, y2
		for _, p in ipairs(w._points) do
			local point, rel, relPoint, ox, oy = p[1], p[2], p[3], p[4], p[5]
			local rx, ry, rw, rh = px, py, pw, ph
			if type(rel) == "table" then rx, ry, rw, rh = Rect(rel) else ox, oy, relPoint = rel, relPoint, point end
			relPoint = relPoint or point
			local ax, ay = rx + FX[relPoint] * rw + (ox or 0), ry + FY[relPoint] * rh - (oy or 0)
			if #w._points == 1 then x1, y1 = ax - FX[point] * width, ay - FY[point] * height x2, y2 = x1 + width, y1 + height
			else
				if FX[point] == 0 then x1 = ax elseif FX[point] == 1 then x2 = ax end
				if FY[point] == 0 then y1 = ay elseif FY[point] == 1 then y2 = ay else y1, y2 = ay - height / 2, ay + height / 2 end
			end
		end
		x1, y1 = x1 or x2 - width, y1 or y2 - height
		x2, y2 = x2 or x1 + width, y2 or y1 + height
		rects[w] = { x1, y1, x2 - x1, y2 - y1 }
		return unpack(rects[w])
	end
	local function Box(x, y, w, h, alpha, color, style)
		out[#out + 1] = ("<div style='left:%.2fpx;top:%.2fpx;width:%.2fpx;height:%.2fpx;background-color:%s;opacity:%.2f;%s'></div>"):format(x, y, w, h, Rgb(color), alpha, style or "")
	end
	local function Paint(w, alpha)
		if not w._shown then return end
		alpha = alpha * (w._alpha or 1)
		local x, y, width, height = Rect(w)
		if w._kind == "Texture" then
			if w._isIcon then
				if type(w._texture) == "number" and not spells[w._texture] then return end
				out[#out + 1] = IconHtml(w, x, y, width, alpha)
			elseif w._parent.back == w then
				local bar = w._texture ~= "Interface\\Buttons\\WHITE8X8"
				Box(x, y, width, height, alpha, w._color, "border:1px solid #000;" .. (bar and "background-image:linear-gradient(rgba(0,0,0,.1),rgba(0,0,0,0) 45%,rgba(0,0,0,.16));" or ""))
			elseif w._w == 26 and w._color then -- a colour to pick
				Box(x, y, width, height, alpha, w._color, "border:1px solid #000;")
			end
		elseif w._kind == "FontString" and w._text and w._text ~= "" then
			local point = w._points[1] and w._points[1][1] or "CENTER"
			local free = #w._points == 1 and w._w == 0
			if not w._points[1] then y = y + (height - 14) / 2 end
			out[#out + 1] = ("<div class=t style='left:%.2fpx;top:%.2fpx;%s;opacity:%.2f;color:%s;font-size:%dpx;text-align:%s'>%s</div>"):format(
				x, y, free and ("transform:translateX(-%d%%)"):format(FX[point] * 100) or ("width:%.2fpx;overflow:hidden;text-overflow:ellipsis"):format(width),
				alpha, Rgb(w._textColor or { 1, 1, 1 }), 11 + (w.sizeOffset or 0), (w._justify or "LEFT"):lower(), (w._text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("&", "&amp;")))
		end
		for _, kind in ipairs({ "Texture", "FontString", "other" }) do
			for _, child in ipairs(w._children) do
				local is = (child._kind == "Texture" or child._kind == "FontString") and child._kind or "other"
				if is == kind then Paint(child, alpha) end
			end
		end
		if w._kind == "Slider" and w._value then
			Box(x + (w._value - w._low) / (w._high - w._low) * (width - 8), y, 8, 12, alpha, { 0.75, 0.75, 0.75 })
		end
	end
	Paint(root, 1)
	return table.concat(out), root._w, root._h
end

local function Window(root, x, y, zoom)
	local body, width, height = Draw(root)
	return ("<div class=w style='left:%dpx;top:%dpx;width:%dpx;height:%dpx;transform:scale(%s)'>%s</div>"):format(x, y, width, height, zoom, body), width * zoom, height * zoom
end

local function Page(name, title, text, body)
	local file = assert(io.open(arg[1] .. "/" .. name .. ".html", "w"))
	file:write([[<!doctype html><meta charset=utf-8><style>
html{background:#1a1d23}html,body{margin:0;width:1600px;height:900px;overflow:hidden}
body{background:radial-gradient(circle at 50% 35%,#3a4350,#1a1d23 75%);font-family:"Segoe UI",Arial,sans-serif;color:#fff;position:relative}
h1{position:absolute;left:70px;top:36px;margin:0;font-size:46px;font-weight:600}
h1 i{display:inline-block;width:10px;height:40px;background:#f6c453;margin-right:22px;vertical-align:-4px}
p{position:absolute;left:102px;top:100px;margin:0;font-size:24px;color:#c9ced6}
small{position:absolute;left:62px;top:868px;font-size:15px;color:#8d95a1}
.w{position:absolute;transform-origin:0 0}.w>*{position:absolute;box-sizing:border-box}
.t{height:14px;line-height:14px;white-space:nowrap;text-shadow:1px 1px 0 #000}
.n{position:absolute;font-size:22px;color:#e6e9ee;line-height:32px}.n b{color:#f6c453;font-weight:600}
.n s{display:inline-block;width:16px;height:16px;margin-right:12px;vertical-align:-1px}
</style>]], "<h1><i></i>", title, "</h1><p>", text, "</p>", body, "<small>Example drawn outside the game, where the game's own icons are shown.</small>")
	file:close()
end

-- The casting bar
local env = C.env
local bar = env.SealedAndBlessedBar
local function Open(shown) env.SealedAndBlessedClassDRUID.rows._shown = shown end
Open(true)
local zoom = math.min(2, 1460 / bar._w)
local wide = Window(bar, (1600 - bar._w * zoom) / 2, 190, zoom)
ns.db.barVertical = true
ns.QueueUpdate() C.Run(1)
Open(true)
local tall = Window(bar, 1080, 355, 1.75)
Page("bar", "The casting bar", "One look shows how every class stands. Hover to see each player.", wide .. tall .. [[
<div class=n style='left:102px;top:560px'><s style='background:#409950'></s>Everyone has the blessing they should get from you<br>
<s style='background:#cca633'></s>Running out soon<br><s style='background:#b33838'></s>Someone is missing theirs<br><br>
<b>Left-click</b> a class for the Greater Blessing, <b>right-click</b> for a single one.<br>
<b>Next</b> casts whatever is needed most.<br>Horizontal or vertical.</div>]])
ns.db.barVertical = false
ns.QueueUpdate() C.Run(1)

-- The board
env.SlashCmdList.SEALEDANDBLESSED("")
local board = env.SealedAndBlessedBoard
for _, child in ipairs(board._children) do if child.class == "DRUID" then C.Click(child) end end
local z = 2.15
Page("board", "The board", "Aura, seal and blessings for every paladin, planned by talent spec.",
	(Window(board, (1600 - board._w * z) / 2, 170, z)) .. "")

-- The settings, one window per page
env.SlashCmdList.SEALEDANDBLESSED("settings")
local settings, windows, x = env.SealedAndBlessedSettings, {}, 62
for _, tab in ipairs({ "Bar", "General", "Auto-assign" }) do
	for _, child in ipairs(settings._children) do if child.text and child.text._text == tab then C.Click(child) end end
	windows[#windows + 1] = Window(settings, x, 152, 1.4)
	x = x + settings._w * 1.4 + 24
end
Page("settings", "Make it match your UI", "Textures and fonts from ElvUI, EllesmereUI and LibSharedMedia. Sort the preferred buffs for every spec.", table.concat(windows))
