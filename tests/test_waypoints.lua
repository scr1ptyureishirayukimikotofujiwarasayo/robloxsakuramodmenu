-- tests/test_waypoints.lua
-- Pure waypoint list logic: naming, lookup, add/update, delete, clear, caps.

local H = require("./harness")
local ModMenu = H.ModMenu
require("./.build/waypoints")

local W = ModMenu.Waypoints
local V = H.Vector3

H.test("cleanName trims, strips control chars and caps length", function()
	H.eq(W.cleanName("  roof  ", 1), "roof", "trimmed")
	H.eq(W.cleanName("a\nb\tc", 1), "a b c", "control chars collapsed")
	H.eq(W.cleanName("", 7), "WP 7", "empty falls back to default")
	H.eq(#W.cleanName(string.rep("x", 100), 1), 64, "name length capped")
end)

H.test("indexOf resolves names, indices and case", function()
	local list = {
		{ name = "Base", position = V.new(0, 0, 0) },
		{ name = "Roof", position = V.new(1, 1, 1) },
	}
	H.eq(W.indexOf(list, "base"), 1, "case-insensitive name")
	H.eq(W.indexOf(list, "2"), 2, "numeric string index")
	H.eq(W.indexOf(list, 1), 1, "numeric index")
	H.eq(W.indexOf(list, "missing"), nil, "missing name")
	H.eq(W.indexOf(list, "9"), nil, "out-of-range index")
end)

H.test("add inserts then updates an existing name", function()
	local list = {}
	local ok, message, waypoint = W.add(list, "base", V.new(1, 2, 3))
	H.truthy(ok, "first add ok")
	H.eq(message, "saved", "insert message")
	H.eq(#list, 1, "one waypoint")
	H.eq(waypoint.name, "base", "name stored")

	ok, message = W.add(list, "BASE", V.new(4, 5, 6))
	H.truthy(ok, "same name accepted")
	H.eq(message, "updated", "update message")
	H.eq(#list, 1, "update does not duplicate")
	H.eq(list[1].position.X, 4, "position replaced")
end)

H.test("add enforces the cap for new names", function()
	local list = {}
	for index = 1, 3 do
		W.add(list, "wp" .. index, V.new(index, 0, 0), 3)
	end
	local ok, message = W.add(list, "wp4", V.new(9, 9, 9), 3)
	H.eq(ok, false, "new name rejected at cap")
	H.contains(message, "limit")
	H.eq(#list, 3, "list unchanged")

	local update, updateMessage = W.add(list, "wp1", V.new(8, 8, 8), 3)
	H.truthy(update, "existing name still updates at cap")
	H.eq(updateMessage, "updated", "update message at cap")
end)

H.test("uniqueName appends a numeric suffix", function()
	local list = { { name = "base", position = V.new() }, { name = "base (2)", position = V.new() } }
	H.eq(W.uniqueName(list, "base"), "base (3)", "next free suffix")
end)

H.test("remove works by name and index and reports misses", function()
	local list = {
		{ name = "a", position = V.new(0, 0, 0) },
		{ name = "b", position = V.new(0, 0, 0) },
	}
	local ok, message = W.remove(list, "a")
	H.truthy(ok, "remove by name")
	H.contains(message, "a")
	H.eq(#list, 1, "one left")
	H.truthy(W.remove(list, 1), "remove by index")
	H.eq(#list, 0, "empty")
	local missing, missingMessage = W.remove(list, "zzz")
	H.eq(missing, false, "missing reported")
	H.contains(missingMessage, "not found")
end)

H.test("clear empties the list and reports the count", function()
	local list = {
		{ name = "a", position = V.new() },
		{ name = "b", position = V.new() },
	}
	H.eq(W.clear(list), 2, "count returned")
	H.eq(#list, 0, "cleared")
end)

H.test("format includes place and coordinates", function()
	local list = { { name = "base", position = V.new(10, 20, 30) } }
	local text = W.format(list, "123")
	H.contains(text, "1 waypoint")
	H.contains(text, "place 123")
	H.contains(text, "base")
	H.contains(text, "10, 20, 30")
	local empty = W.format({}, "1")
	H.contains(empty, "No waypoints")
end)

H.finish()
