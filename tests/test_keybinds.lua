-- tests/test_keybinds.lua
-- Normalisation, reserved keys, conflict reporting, persistence calls,
-- dispatch, restore cleanup and TextBox/gameProcessed guards.

local H = require("./harness")
local ModMenu = H.ModMenu
require("./.build/state")
require("./.build/commands")
require("./.build/keybinds")

local K = ModMenu.Keybinds
local C = ModMenu.Commands
local State = ModMenu.State

local ran = 0
C.register({
	name = "fly",
	group = "Test",
	description = "fly test",
	usage = "fly [on|off]",
	args = { { name = "state", type = "boolean", required = false, default = true } },
	run = function()
		ran += 1
		return true, "flying"
	end,
})
C.register({
	name = "noclip",
	group = "Test",
	description = "noclip test",
	usage = "noclip",
	run = function()
		return true, "noclip"
	end,
})

local saves = 0
ModMenu.Config = {
	save = function()
		saves += 1
		return true
	end,
}

H.test("keys normalise to Enum.KeyCode names", function()
	H.eq(K.normalizeKey("f"), "F", "single letter uppercased")
	H.eq(K.normalizeKey("rshift"), "RightShift", "alias expanded")
	H.eq(K.normalizeKey("RIGHT CONTROL"), "RightControl", "spaces/case ignored")
	H.eq(K.normalizeKey("nonsense"), nil, "unknown key")
end)

H.test("bind validates, stores and persists", function()
	saves = 0
	local ok, message = K.bind("f", "fly", { save = false })
	H.truthy(ok, "bind ok: " .. tostring(message))
	H.eq(State.keybinds["F"], "fly", "stored under normalised name")
	H.eq(saves, 0, "save suppressed")

	K.bind("g", "noclip")
	H.eq(saves, 1, "default bind saves")
end)

H.test("reserved keys are rejected", function()
	local ok, message = K.bind("rshift", "fly", { save = false })
	H.eq(ok, false, "open key reserved")
	H.contains(message, "reserved")
	local okEsc = K.bind("escape", "fly", { save = false })
	H.eq(okEsc, false, "escape reserved")
end)

H.test("unknown commands and empty commands are rejected", function()
	local ok, message = K.bind("h", "definitely_not_a_command", { save = false })
	H.eq(ok, false, "unknown command rejected")
	H.contains(message, "Unknown command")

	local empty, emptyMessage = K.bind("h", "   ", { save = false })
	H.eq(empty, false, "empty command rejected")
	H.contains(emptyMessage, "No command")
end)

H.test("rebinding a key reports the previous command", function()
	K.bind("f", "fly", { save = false })
	local ok, message = K.bind("f", "noclip", { save = false })
	H.truthy(ok, "rebind ok")
	H.contains(message, "rebound")
	H.contains(message, "fly -> noclip")
	H.eq(State.keybinds["F"], "noclip", "new binding stored")
	K.bind("f", "fly", { save = false })
end)

H.test("dispatch runs the bound command without filling history", function()
	C.clearHistory()
	local before = ran
	local ok, output = K.dispatch("f")
	H.truthy(ok, "dispatch ok")
	H.eq(output, "flying", "command output returned")
	H.eq(ran, before + 1, "handler ran")
	H.eq(#C.history, 0, "history untouched")
end)

H.test("unbind removes the binding", function()
	local ok, message = K.unbind("g", { save = false })
	H.truthy(ok, "unbind ok")
	H.contains(message, "Unbound G")
	H.eq(State.keybinds["G"], nil, "removed")

	local again, againMessage = K.unbind("g", { save = false })
	H.eq(again, false, "second unbind fails")
	H.contains(againMessage, "not bound")
end)

H.test("list is sorted by key", function()
	State.keybinds = {
		Z = "fly",
		A = "noclip",
	}
	local entries = K.list()
	H.eq(#entries, 2, "two entries")
	H.eq(entries[1].key, "A", "sorted first")
	H.eq(entries[2].key, "Z", "sorted last")
	H.contains(K.format(), "A -> noclip")
end)

H.test("restore drops invalid keys/commands and normalises names", function()
	State.keybinds = {
		NotAKey = "fly",
		F = "missing_command",
		rshift = "fly", -- reserved, must be dropped
		g = "noclip", -- normalises to G
	}
	saves = 0
	local removed = K.restore()
	H.eq(removed, 3, "three invalid entries removed")
	H.eq(State.keybinds["G"], "noclip", "valid binding normalised")
	H.eq(State.keybinds["g"], nil, "old key cleared")
	H.eq(saves, 1, "cleanup persisted")
end)

H.test("start guards gameProcessed, TextBox focus and palette state", function()
	State.keybinds = { F = "fly" }
	H.focusedTextBox = nil
	ModMenu.Palette = nil
	H.truthy(K.start(), "listener attached")

	local before = ran
	H.fireInput("F", true)
	H.eq(ran, before, "gameProcessed input ignored")

	H.focusedTextBox = {}
	H.fireInput("F", false)
	H.eq(ran, before, "focused TextBox ignored")
	H.focusedTextBox = nil

	ModMenu.Palette = { Open = true }
	H.fireInput("F", false)
	H.eq(ran, before, "palette-open input ignored")
	ModMenu.Palette = nil

	H.fireInput("F", false)
	H.eq(ran, before + 1, "normal keypress dispatches")

	H.fireInput("G", false)
	H.eq(ran, before + 1, "unbound key does nothing")
end)

H.finish()
