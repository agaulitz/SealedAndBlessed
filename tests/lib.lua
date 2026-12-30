-- Small test helpers. Run every test with: luajit tests/run.lua
local T = { passed = 0, failed = 0 }

function T.test(name, func)
	local ok, err = xpcall(func, function(e) return debug.traceback(tostring(e), 2) end)
	if ok then
		T.passed = T.passed + 1
	else
		T.failed = T.failed + 1
		print("FAIL " .. name .. "\n  " .. err)
	end
end

function T.eq(actual, expected, what)
	if actual ~= expected then
		error(("%s: expected %s, got %s"):format(what or "value", tostring(expected), tostring(actual)), 2)
	end
end

function T.count(t)
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	return n
end

function T.load(ns, ...)
	for _, file in ipairs({ ... }) do
		assert(loadfile(file))("SealedAndBlessed", ns)
	end
	return ns
end

return T
