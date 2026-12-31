-- luajit tests/preview.lua out.html : draws the windows as the mock client lays them out, to check
-- sizes and overlaps without the game. Icons are boxes with a letter.
local Mock = assert(loadfile("tests/mock.lua"))()
local known = {}
for _, id in ipairs({ 25291, 19838, 25290, 20217, 25782, 25916, 25918, 25898, 10301, 10293, 19746, 20308, 20357, 20349, 20164, 19896, 19898, 19900 }) do known[id] = true end
local units = {
	{ first = "Anna", last = "Bright", class = "PALADIN", points = { 0, 0, 51 }, assistant = true },
	{ first = "Bo", last = "Stonehammer", class = "PALADIN", points = { 51, 0, 0 }, leader = true },
	{ first = "Fay", last = "Claw", class = "DRUID", points = { 0, 51, 0 } }, { first = "Fin", last = "Claw", class = "DRUID", points = { 0, 51, 0 } },
	{ first = "Rea", last = "Leafwhisper", class = "DRUID", points = { 0, 0, 51 } }, { first = "Roy", last = "Leaf", class = "DRUID", points = { 0, 0, 51 } },
	{ first = "Sly", class = "ROGUE", points = { 0, 51, 0 } }, { first = "Sue", class = "ROGUE", points = { 51, 0, 0 } },
	{ first = "Max", class = "MAGE", points = { 51, 0, 0 } }, { first = "Wes", class = "WARRIOR", points = { 0, 51, 0 } },
	{ first = "Hal", class = "HUNTER", points = { 0, 51, 0 } }, { first = "Pia", class = "PRIEST", points = { 0, 51, 0 } },
}
local C = Mock.New({ units = units, raid = true, spells = known })
local ns = C.Load()
C.Run(60)
ns.State:AutoAssign()
C.Run(1)
C.Cast(25916, 3) C.Run(1) C.Cast(25290, 5) C.Run(1)
C.Bless(25898, 3, 2) C.Bless(25898, 7, 2)
C.Run(2)
C.env.SlashCmdList.SEALEDANDBLESSED("")
for _, child in ipairs(C.env.SealedAndBlessedBoard._children) do if child.class == "DRUID" then C.Click(child) end end

local letters = {}
for key, def in pairs(ns.Data.blessings) do for _, e in ipairs(def.ranks) do letters[e[1]] = def.label:sub(1, 1) end for _, e in ipairs(def.greater) do letters[e[1]] = def.label:sub(1, 1) end end
for _, group in ipairs({ ns.Data.auras, ns.Data.seals }) do for _, def in pairs(group) do for _, id in ipairs(def.ranks) do letters[id] = def.label:sub(1, 2) end end end

local FX = { LEFT = 0, TOPLEFT = 0, BOTTOMLEFT = 0, CENTER = 0.5, TOP = 0.5, BOTTOM = 0.5, RIGHT = 1, TOPRIGHT = 1, BOTTOMRIGHT = 1 }
local FY = { TOP = 0, TOPLEFT = 0, TOPRIGHT = 0, CENTER = 0.5, LEFT = 0.5, RIGHT = 0.5, BOTTOM = 1, BOTTOMLEFT = 1, BOTTOMRIGHT = 1 }
local function Preview(root)
	local out, rects = {}, {}
	local function Rect(w)
		if rects[w] then return unpack(rects[w]) end
		if w == root then rects[w] = { 0, 0, w._w, w._h } return 0, 0, w._w, w._h end
		local px, py, pw, ph = Rect(w._parent)
		local text = w._kind == "FontString"
		local width, height = w._w, w._h
		if text and width == 0 then width = #(w._text or "") * 5.6 end
		if text then height = 12 end
		if #w._points == 0 then rects[w] = { px, py, pw, ph } return px, py, pw, ph end
		local x1, x2, y1, y2
		for _, p in ipairs(w._points) do
			local point, rel, relPoint, ox, oy = p[1], p[2], p[3], p[4], p[5]
			local rx, ry, rw, rh = px, py, pw, ph
			if type(rel) == "table" then rx, ry, rw, rh = Rect(rel) else ox, oy, relPoint = rel, relPoint, point end
			if type(rel) == "table" and relPoint == nil then relPoint = point end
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
	local function Draw(w, alpha)
		if not w._shown then return end
		alpha = alpha * (w._alpha or 1)
		local x, y, width, height = Rect(w)
		if w._kind == "Texture" and w._isIcon then
			local label = letters[w._texture] or (w._parent.class or "?"):sub(1, 2)
			out[#out + 1] = ("<div style='left:%dpx;top:%dpx;width:%dpx;height:%dpx;opacity:%.2f;background:#7a6a35;color:#fff;font-size:9px;text-align:center'>%s</div>"):format(x, y, width, height, alpha, label)
		elseif w._kind == "Texture" and w._color and w._parent.back == w then
			local c = w._color
			out[#out + 1] = ("<div style='left:%dpx;top:%dpx;width:%dpx;height:%dpx;opacity:%.2f;background:rgb(%d,%d,%d);outline:1px solid #000;outline-offset:-1px'></div>"):format(x, y, width, height, alpha, c[1] * 255, c[2] * 255, c[3] * 255)
		elseif w._kind == "FontString" and w._text and w._text ~= "" then
			local text = w._text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
			out[#out + 1] = ("<div style='left:%dpx;top:%dpx;width:%dpx;height:14px;opacity:%.2f;color:#eee;font-size:%dpx;text-align:%s;white-space:nowrap;overflow:hidden;text-overflow:ellipsis'>%s</div>"):format(x, y - 1, math.max(width, 6), alpha, 11 + (w.sizeOffset or 0), (w._justify or "LEFT"):lower(), text)
		end
		for _, child in ipairs(w._children) do if child._kind == "Texture" then Draw(child, alpha) end end
		for _, child in ipairs(w._children) do if child._kind == "FontString" then Draw(child, alpha) end end
		for _, child in ipairs(w._children) do if child._kind ~= "Texture" and child._kind ~= "FontString" then Draw(child, alpha) end end
	end
	Draw(root, 1)
	return ("<div class='box' style='width:%dpx;height:%dpx'>%s</div>"):format(root._w, root._h, table.concat(out))
end

local html = { "<meta charset=utf-8><style>body{background:#3c4a3f;font-family:Arial}.box{position:relative;margin:14px;display:inline-block;vertical-align:top}.box div{position:absolute;box-sizing:border-box}</style>" }
html[#html + 1] = Preview(C.env.SealedAndBlessedBoard)
C.env.SealedAndBlessedClassDRUID.rows._shown = true
html[#html + 1] = "<br>" .. Preview(C.env.SealedAndBlessedBar) .. "<div style='height:100px'></div>"
C.env.SlashCmdList.SEALEDANDBLESSED("settings")
local settings = C.env.SealedAndBlessedSettings
for _, tab in ipairs({ "Bar", "General", "Auto-assign" }) do
	for _, child in ipairs(settings._children) do if child.text and child.text._text == tab then C.Click(child) end end
	html[#html + 1] = Preview(settings)
end
ns.db.barVertical = true
ns.QueueUpdate() C.Run(1)
C.env.SealedAndBlessedClassDRUID.rows._shown = true
html[#html + 1] = Preview(C.env.SealedAndBlessedBar)
local file = assert(io.open(arg[1], "w"))
file:write(table.concat(html, "\n"))
file:close()
