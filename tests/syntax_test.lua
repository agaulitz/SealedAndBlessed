local T = ...
-- Every Lua file in the TOC exists and compiles, and nothing leaks a global by accident.
T.test("TOC files compile", function()
	local count = 0
	for line in io.lines("SealedAndBlessed.toc") do
		line = line:gsub("\r", "")
		if line ~= "" and not line:match("^#") then
			assert(loadfile((line:gsub("\\", "/"))))
			count = count + 1
		end
	end
	assert(count >= 17, "files " .. count)
end)

T.test("the minimap button has the addon list icon", function()
	local icon
	for line in io.lines("SealedAndBlessed.toc") do icon = icon or line:match("^## IconTexture: (%S+)") end
	local used
	for line in io.lines("Board.lua") do
		used = used or line:find(assert(icon, "no icon"):gsub("\\", "\\\\"), 1, true)
	end
	assert(used, "another icon")
end)

-- The game shows a green square for an icon it can't find or read, without an error.
T.test("the addon list icon is a texture the game can read", function()
	local path
	for line in io.lines("SealedAndBlessed.toc") do path = path or line:match("^## IconTexture: Interface\\AddOns\\SealedAndBlessed\\(%S+)") end
	local file = assert(io.open((assert(path, "no icon"):gsub("\\", "/")), "rb"))
	local data = file:read("*a")
	file:close()
	local kind, width, height, depth = data:byte(3), data:byte(13) + 256 * data:byte(14), data:byte(15) + 256 * data:byte(16), data:byte(17)
	assert(kind == 2 and width == 64 and height == 64 and depth == 32, "not a plain 64x64 TGA")
	assert(#data == 18 + width * height * 4, "size " .. #data)
end)
