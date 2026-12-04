-- tests/test_loader.lua
-- Loader error behaviour: every failure is module-aware, optional modules do
-- not abort the boot, and a core module failure aborts cleanly.
local M = require("./roblox_mock")

local function sourceFor(url)
	if string.find(url, "src/init.lua", 1, true) then
		return "_G.ModMenu = _G.ModMenu or {}; _G.ModMenu.Booted = true"
	end
	return "_G.ModMenu = _G.ModMenu or {}"
end

M.httpGet = function(url)
	if string.find(url, "src/features/dex.lua", 1, true) then
		error("network down")
	end
	return sourceFor(url)
end

local menu = require("./.build/loader")
M.test("optional module fetch failures are named and do not abort", function()
	assert(type(menu) == "table", "loader returned a menu")
	assert(menu.Booted == true, "boot reached init")
	local found = false
	for _, warning in M.warnings do
		if string.find(warning, "src/features/dex.lua", 1, true)
			and string.find(warning, "fetch", 1, true) then
			found = true
		end
	end
	assert(found, "module-aware fetch warning missing")
end)

-- Second loader execution: a core module failure must abort.
M.resetWarnings()
M.httpGet = function(url)
	if string.find(url, "src/core/state.lua", 1, true) then
		error("404")
	end
	return sourceFor(url)
end

local coreMenu = require("./.build/loader_core")
M.test("core module failures abort with a clear warning", function()
	assert(coreMenu == nil, "core failure returns nil")
	local aborted = false
	for _, warning in M.warnings do
		if string.find(warning, "src/core/state.lua", 1, true)
			and string.find(warning, "aborting boot", 1, true) then
			aborted = true
		end
	end
	assert(aborted, "abort warning missing")
end)

M.finishTests()
