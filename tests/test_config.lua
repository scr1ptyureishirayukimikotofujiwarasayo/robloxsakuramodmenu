-- tests/test_config.lua
-- Versioned schema, validation (non-finite/oversized/wrong types), migration,
-- save failures and wipe behaviour.

local H = require("./harness")
local ModMenu = H.ModMenu
local json = require("./json")
require("./.build/state")
require("./.build/config")

local Config = ModMenu.Config
local State = ModMenu.State

local function resetState()
	Config.reset()
end

H.test("validation rejects wrong types and non-finite numbers", function()
	local data, warnings = ModMenu.ConfigValidate({
		schema = 1,
		openKey = "NotARealKey",
		accent = { r = 2, g = 0, b = 0 },
		autoSave = "yes",
		toggles = { ["visual.esp"] = "on", ["settings.backgroundImage"] = false, [1] = true },
		numbers = {
			["player.walkspeed"] = math.huge,
			["player.gravity"] = 500,
			["custom.finite"] = 12345,
			["custom.nan"] = 0 / 0,
		},
		strings = { ["character.viewTarget"] = 42 },
		waypoints = {
			{ name = "good", position = { x = 1, y = 2, z = 3 } },
			{ name = "bad", position = { x = 0 / 0, y = 0, z = 0 } },
		},
	})

	H.eq(data.settings.openKey, "RightShift", "unknown key falls back")
	H.eq(data.settings.accent, nil, "out-of-range colour rejected")
	H.eq(data.settings.autoSave, true, "non-boolean autoSave falls back")
	H.eq(data.toggles["visual.esp"], nil, "non-boolean toggle rejected")
	H.eq(data.toggles["settings.backgroundImage"], false, "valid toggle kept")
	H.eq(data.numbers["player.walkspeed"], nil, "infinity rejected")
	H.eq(data.numbers["custom.nan"], nil, "NaN rejected")
	H.eq(data.numbers["player.gravity"], 300, "slider range clamped")
	H.eq(data.numbers["custom.finite"], 12345, "finite unknown id kept")
	H.eq(data.strings["character.viewTarget"], nil, "non-string rejected")
	H.eq(#data.waypoints, 1, "bad waypoint dropped")
	H.truthy(#warnings > 0, "warnings recorded")
end)

H.test("load rejects non-finite values from JSON", function()
	resetState()
	H.fs[Config.path] = '{"numbers":{"player.gravity":1e999,"player.walkspeed":42}}'
	local ok = Config.load()
	H.truthy(ok, "load did not fail hard")
	H.eq(State.numbers["player.gravity"], nil, "infinity not applied")
	H.eq(State.numbers["player.walkspeed"], 42, "valid number applied")
end)

H.test("schema-1 configs load unchanged", function()
	resetState()
	H.fs[Config.path] = [[{
		"openKey": "F",
		"autoSave": false,
		"rememberToggles": true,
		"toggles": {"visual.esp": true, "settings.backgroundImage": false},
		"numbers": {"player.walkspeed": 25},
		"strings": {"protection.guardMode": "Always"},
		"keybinds": {"G": "fly"},
		"commandHistory": ["fly", "cmds"]
	}]]
	local ok, warnings = Config.load()
	H.truthy(ok, "v1 load ok")
	H.eq(#warnings, 0, "no migration warnings")
	H.eq(State.settings.openKey.Name, "F", "open key restored")
	H.eq(State.settings.autoSave, false, "autoSave restored")
	H.eq(State.settings.rememberToggles, true, "rememberToggles restored")
	H.eq(State.toggles["visual.esp"], true, "feature toggle restored")
	H.eq(State.toggles["settings.backgroundImage"], false, "preference restored")
	H.eq(State.numbers["player.walkspeed"], 25, "number restored")
	H.eq(State.strings["protection.guardMode"], "Always", "string restored")
	H.eq(State.keybinds["G"], "fly", "v1 file with new field accepted")
	H.eq(#State.commandHistory, 2, "history restored")
end)

H.test("rememberToggles off keeps feature toggles out", function()
	resetState()
	H.fs[Config.path] = '{"rememberToggles":false,"toggles":{"visual.esp":true,"settings.autoSave":false}}'
	Config.load()
	H.eq(State.toggles["visual.esp"], nil, "feature toggle skipped")
	H.eq(State.toggles["settings.autoSave"], false, "preference still restored")
end)

H.test("corrupt JSON is reported, not fatal", function()
	resetState()
	H.fs[Config.path] = "{not json"
	local ok, warnings = Config.load()
	H.eq(ok, false, "load reports failure")
	H.truthy(#warnings >= 1, "warning returned")
	H.eq(State.settings.autoSave, true, "defaults intact")
end)

H.test("future schema loads shared fields with a warning", function()
	resetState()
	H.fs[Config.path] = '{"schema":99,"autoSave":false,"numbers":{"player.gravity":123}}'
	local ok, warnings = Config.load()
	H.truthy(ok, "newer file still loads")
	H.truthy(#warnings >= 1, "newer-schema warning")
	H.eq(State.settings.autoSave, false, "known setting applied")
	H.eq(State.numbers["player.gravity"], 123, "known number applied")
end)

H.test("save writes schema 3 and round-trips every field", function()
	resetState()
	State.settings.autoSave = true
	State.settings.openKey = H.Enum.KeyCode.G
	State.settings.rememberToggles = true
	State.toggles["visual.esp"] = true
	State.numbers["player.walkspeed"] = 33
	State.strings["protection.guardMode"] = "Always"
	State.keybinds["F"] = "fly"
	State.commandHistory = { "cmds" }
	State.commandHistory[1] = "cmds"

	local ok, err = Config.save(true)
	H.truthy(ok, "save ok: " .. tostring(err))
	local raw = H.fs[Config.path]
	H.truthy(raw ~= nil, "file written")
	local decoded = json.decode(raw)
	H.eq(decoded.schema, 3, "schema stamped")
	H.eq(decoded.autoSave, true, "autoSave saved")
	H.eq(decoded.openKey, "G", "openKey saved")
	H.eq(decoded.toggles["visual.esp"], true, "toggle saved")
	H.eq(decoded.numbers["player.walkspeed"], 33, "number saved")
	H.eq(decoded.keybinds["F"], "fly", "keybind saved")
	H.eq(decoded.commandHistory[1], "cmds", "history saved")

	-- Re-validating our own output must be clean.
	local _, warnings = ModMenu.ConfigValidate(decoded)
	H.eq(#warnings, 0, "saved file validates without warnings")
end)

H.test("non-finite in-memory numbers are never written", function()
	resetState()
	State.settings.autoSave = true
	State.numbers["bad"] = math.huge
	H.truthy(Config.save(true), "save ok")
	local decoded = json.decode(H.fs[Config.path])
	H.eq(decoded.numbers["bad"], nil, "infinity filtered out")
end)

H.test("autoSave off skips unless forced", function()
	resetState()
	State.settings.autoSave = false
	H.fs[Config.path] = "sentinel"
	local ok, reason = Config.save(false)
	H.truthy(ok, "skip is not an error")
	H.eq(reason, "skipped", "reason reported")
	H.eq(H.fs[Config.path], "sentinel", "file untouched")

	H.truthy(Config.save(true), "forced save works")
	H.truthy(H.fs[Config.path] ~= "sentinel", "file replaced")
end)

H.test("write failures are surfaced", function()
	resetState()
	State.settings.autoSave = true
	H.failWrites = true
	H.notifications = {}
	local ok, err = Config.save(true)
	H.failWrites = false
	H.eq(ok, false, "save failure reported")
	H.truthy(err and string.find(err, "disk full"), "underlying error returned")
	H.truthy(#H.notifications >= 1, "user notification shown")
	H.contains(H.notifications[1].text, "Could not save")
end)

H.test("keybind/history caps are enforced", function()
	local keybinds = {}
	for index = 1, 100 do
		keybinds["K" .. index] = "fly"
	end
	local history = {}
	for index = 1, 100 do
		history[index] = "cmd" .. index
	end
	local data, warnings = ModMenu.ConfigValidate({ keybinds = keybinds, commandHistory = history })
	local keyCount = 0
	for _ in data.keybinds do
		keyCount += 1
	end
	H.eq(keyCount, 64, "keybinds capped")
	H.eq(#data.commandHistory, 50, "history capped")
	H.truthy(#warnings >= 1, "cap warning recorded")
end)

H.test("legacy waypoints migrate into the current PlaceId", function()
	resetState()
	H.fs[Config.path] = '{"schema":2,"waypoints":[{"name":"base","position":{"x":4,"y":5,"z":6}}]}'
	Config.load()
	local current = State.waypointsByPlace["1"]
	H.truthy(current ~= nil, "current place entry created")
	H.eq(current[1].name, "base", "legacy waypoint migrated")
	H.eq(State.waypoints, current, "legacy alias points at current place")
end)

H.test("per-place waypoint map loads and keeps other places", function()
	resetState()
	H.fs[Config.path] = [[{
		"schema": 3,
		"waypointsByPlace": {
			"111": [{"name": "a", "position": {"x": 1, "y": 2, "z": 3}}],
			"222": [{"name": "b", "position": {"x": 4, "y": 5, "z": 6}}]
		},
		"waypoints": [{"name": "legacy", "position": {"x": 7, "y": 8, "z": 9}}]
	}]]
	Config.load()
	H.eq(State.waypointsByPlace["111"][1].name, "a", "first place kept")
	H.eq(State.waypointsByPlace["222"][1].name, "b", "second place kept")
	H.eq(State.waypointsByPlace["1"][1].name, "legacy", "legacy list migrated to current place")
end)

H.test("waypoint names, duplicates, place keys and caps validate", function()
	local map = {
		["123"] = {
			{ name = "dup", position = { x = 1, y = 2, z = 3 } },
			{ name = "DUP", position = { x = 4, y = 5, z = 6 } },
			{ name = "", position = { x = 7, y = 8, z = 9 } },
			{ name = "bad", position = { x = 0 / 0, y = 0, z = 0 } },
		},
		["abc"] = { { name = "ignored", position = { x = 1, y = 1, z = 1 } } },
		[""] = { { name = "ignored", position = { x = 1, y = 1, z = 1 } } },
	}
	local data, warnings = ModMenu.ConfigValidate({ waypointsByPlace = map })
	H.eq(#data.waypointsByPlace["123"], 2, "duplicate dropped and empty name generated")
	H.eq(data.waypointsByPlace["123"][1].name, "dup", "first duplicate wins")
	H.truthy(data.waypointsByPlace["123"][2].name ~= "", "empty name replaced")
	H.eq(data.waypointsByPlace["abc"], nil, "non-numeric PlaceId rejected")
	H.eq(data.waypointsByPlace[""], nil, "empty PlaceId rejected")
	H.truthy(#warnings >= 2, "invalid groups warned")
end)

H.test("new ESP/anti-idle numeric limits clamp", function()
	local data = ModMenu.ConfigValidate({
		numbers = {
			["visual.espMaxDistance"] = 999999,
			["visual.espFillTransparency"] = 2,
			["qol.antiIdleInterval"] = 1,
		},
	})
	H.eq(data.numbers["visual.espMaxDistance"], 5000, "ESP distance clamped")
	H.eq(data.numbers["visual.espFillTransparency"], 1, "fill transparency clamped")
	H.eq(data.numbers["qol.antiIdleInterval"], 5, "anti-idle interval clamped")
end)

H.test("savedPosition compatibility survives schema 3", function()
	resetState()
	H.fs[Config.path] = '{"schema":2,"savedPosition":{"x":1,"y":2,"z":3},"savedPositionName":"base"}'
	Config.load()
	H.eq(State.savedPosition.X, 1, "position X restored")
	H.eq(State.savedPositionName, "base", "position name restored")
	H.truthy(Config.save(true), "save ok")
	local decoded = json.decode(H.fs[Config.path])
	H.eq(decoded.savedPosition.x, 1, "position still written")
	H.eq(decoded.savedPositionName, "base", "position name still written")
end)

H.test("save mirrors current-place waypoints and the per-place map", function()
	resetState()
	State.settings.autoSave = true
	State.waypointsByPlace = {
		["1"] = { { name = "base", position = H.Vector3.new(1, 2, 3) } },
		["2"] = { { name = "other", position = H.Vector3.new(4, 5, 6) } },
	}
	State.waypoints = State.waypointsByPlace["1"]
	local ok, err = Config.save(true)
	H.truthy(ok, "save ok: " .. tostring(err))
	local decoded = json.decode(H.fs[Config.path])
	H.eq(decoded.schema, 3, "schema 3")
	H.eq(decoded.waypointsByPlace["2"][1].name, "other", "other place saved")
	H.eq(decoded.waypoints[1].name, "base", "current place mirrored into legacy list")
	local _, warnings = ModMenu.ConfigValidate(decoded)
	H.eq(#warnings, 0, "saved waypoint shapes validate cleanly")

	-- Reloading our own output must not duplicate the current-place list by
	-- merging the legacy mirror a second time.
	resetState()
	Config.load()
	H.eq(#State.waypointsByPlace["1"], 1, "no duplicate waypoint after reload")
	H.eq(State.waypointsByPlace["2"][1].name, "other", "other place survives reload")
end)

H.test("wipe deletes the file and clears state", function()
	resetState()
	State.keybinds["F"] = "fly"
	State.commandHistory[1] = "cmds"
	H.fs[Config.path] = '{"schema":2}'
	local ok = Config.wipe()
	H.truthy(ok, "wipe ok")
	H.eq(H.fs[Config.path], nil, "file removed")
	H.eq(next(State.keybinds), nil, "keybinds cleared")
	H.eq(#State.commandHistory, 0, "history cleared")
	H.eq(State.settings.autoSave, true, "defaults restored")
end)

H.finish()
