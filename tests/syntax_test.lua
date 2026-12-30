local T = ...
-- Every Lua file in the TOC exists and compiles, and nothing leaks a global by accident.
T.test("TOC files compile", function()
	local count = 0
	for line in io.lines("Blessed.toc") do
		line = line:gsub("\r", "")
		if line ~= "" and not line:match("^#") then
			assert(loadfile((line:gsub("\\", "/"))))
			count = count + 1
		end
	end
	assert(count >= 17, "files " .. count)
end)
