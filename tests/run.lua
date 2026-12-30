-- luajit tests/run.lua [name ...]  from the addon folder.
local T = assert(loadfile("tests/lib.lua"))()
local files = #arg > 0 and arg or { "syntax", "planner", "sync", "client" }
for _, name in ipairs(files) do
	print(name)
	local chunk = assert(loadfile("tests/" .. name .. "_test.lua"))
	chunk(T)
end
print(("%d passed, %d failed"):format(T.passed, T.failed))
os.exit(T.failed == 0 and 0 or 1)
