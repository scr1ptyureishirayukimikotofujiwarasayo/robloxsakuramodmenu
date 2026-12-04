-- tests/test_regressions.lua
-- 0.7.1 correctness regressions that live in the pure core modules:
-- history-before-execution (palette wipe), non-destructive rememberToggles,
-- openKey synchronization, keybind normalisation collisions and the waypoint
-- place cap prioritising the current PlaceId.

local H = require("./harness")
local ModMenu = H.ModMenu
require("./.build/state")
require("./.build/actions")
require("./.build/config")
require("./.build/commands")
require("./.build/keybinds")

local State = ModMenu.State
local Config = ModMenu.Config
local Commands = ModMenu.Commands
local HttpService = ModMenu.Services.HttpService

local function clearState()
	State.settings.autoSave = true
	State.settings.rememberToggles = false
	State.settings.openKey = H.Enum.KeyCode.RightShift
	table.clear(State.toggles)
	table.clear(State.savedToggles)
	table.clear(State.dirtyToggles)
	table.clear(State.numbers)
	table.clear(State.strings)
	table.clear(State.touched)
	table.clear(State.keybinds)
	table.clear(State.commandHistory)
	table.clear(State.waypointsByPlace)
	table.clear(State.waypoints)
	State.strings["settings.openKey"] = "RightShift"
end

H.test("command history is recorded before execution so wipe is not recreated", function()
	clearState()
	H.fs[Config.path] = nil
	Commands.register({
		name = "regressionwipe",
		group = "Test",
		description = "delete the config file",
		usage = "regressionwipe",
		run = function()
			H.fs[Config.path] = nil
			return true, "removed"
		end,
	})
	-- Auto-save true: pushHistory persists the config. Recording before the
	-- handler means the handler's deletion wins.
	local ok = Commands.run("regressionwipe")
	H.truthy(ok, "command ran")
	H.eq(H.fs[Config.path], nil, "config must stay deleted after a recorded command")
end)

H.test("rememberToggles=false does not destroy saved feature toggles", function()
	clearState()
	H.fs[Config.path] = [[{
		"schema": 3,
		"autoSave": true,
		"rememberToggles": false,
		"toggles": {"movement.fly": true, "visual.esp": false},
		"numbers": {},
		"strings": {}
	}]]
	local ok = Config.load()
	H.truthy(ok, "load ok")
	H.eq(State.settings.rememberToggles, false, "rememberToggles off")
	H.eq(State.toggles["movement.fly"], nil, "feature not re-enabled in memory")
	H.eq(State.savedToggles["movement.fly"], true, "saved value retained")

	-- Register the UI control (starts off) and save without touching it.
	ModMenu.Actions.registerToggle("movement.fly", nil, false)
	H.eq(State.toggles["movement.fly"], false, "widget starts off")
	Config.save(true)
	local decoded = HttpService.JSONDecode(HttpService, H.fs[Config.path])
	H.eq(decoded.toggles["movement.fly"], true, "saved toggle preserved through save")
	H.eq(decoded.toggles["visual.esp"], false, "saved false preserved")

	-- An explicit change this session must win over the saved value.
	ModMenu.Actions.setToggle("movement.fly", false, { save = false })
	Config.save(true)
	decoded = HttpService.JSONDecode(HttpService, H.fs[Config.path])
	H.eq(decoded.toggles["movement.fly"], false, "dirty toggle overrides saved value")
end)

H.test("rememberToggles=true still restores saved toggles", function()
	clearState()
	H.fs[Config.path] = [[{
		"schema": 3,
		"rememberToggles": true,
		"toggles": {"movement.fly": true}
	}]]
	Config.load()
	H.eq(State.toggles["movement.fly"], true, "opt-in restores the toggle")

	-- A feature that self-disables at runtime (missing executor capability)
	-- must persist as off; the saved value is not merged over live state.
	State.toggles["movement.fly"] = false
	Config.save(true)
	local decoded = HttpService.JSONDecode(HttpService, H.fs[Config.path])
	H.eq(decoded.toggles["movement.fly"], false, "live off state wins when remembering")
end)

H.test("openKey keeps settings and strings synchronized", function()
	clearState()
	local key = State.setOpenKey("F")
	H.eq(key.Name, "F", "key resolved")
	H.eq(State.settings.openKey.Name, "F", "settings updated")
	H.eq(State.strings["settings.openKey"], "F", "strings updated")

	Config.save(true)
	local decoded = HttpService.JSONDecode(HttpService, H.fs[Config.path])
	H.eq(decoded.openKey, "F", "persisted open key")
	H.eq(decoded.strings["settings.openKey"], "F", "persisted dropdown string")

	Config.reset()
	H.eq(State.settings.openKey.Name, "RightShift", "reset key")
	H.eq(State.strings["settings.openKey"], "RightShift", "reset string")

	-- A hand-edited/legacy file with a divergent dropdown string must resolve
	-- to the canonical openKey, not the stale string.
	H.fs[Config.path] = [[{
		"schema": 3,
		"openKey": "F",
		"strings": {"settings.openKey": "G"}
	}]]
	Config.load()
	H.eq(State.settings.openKey.Name, "F", "canonical key wins")
	H.eq(State.strings["settings.openKey"], "F", "stale dropdown string overridden")
end)

H.test("keybind normalization collisions keep the canonical key", function()
	clearState()
	Commands.register({
		name = "regressionfly",
		group = "Test",
		usage = "regressionfly",
		run = function()
			return true
		end,
	})
	Commands.register({
		name = "regressionspeed",
		group = "Test",
		usage = "regressionspeed",
		run = function()
			return true
		end,
	})
	-- "f" normalises to "F"; both spellings must not silently overwrite.
	State.keybinds["f"] = "regressionfly"
	State.keybinds["F"] = "regressionspeed"
	local removed = ModMenu.Keybinds.restore()
	H.eq(removed, 1, "one colliding binding dropped")
	H.eq(State.keybinds["f"], nil, "non-canonical spelling removed")
	H.eq(State.keybinds["F"], "regressionspeed", "canonical spelling kept")
end)

H.test("waypoint place cap keeps the current PlaceId", function()
	local raw = { schema = 3, waypointsByPlace = {} }
	-- Current place is 1 (harness game.PlaceId); flood the map with others so an
	-- arbitrary iteration order would drop it.
	for index = 100, 180 do
		raw.waypointsByPlace[tostring(index)] = {
			{ name = "p" .. tostring(index), position = { x = index, y = 0, z = 0 } },
		}
	end
	raw.waypointsByPlace["1"] = {
		{ name = "home", position = { x = 1, y = 2, z = 3 } },
	}
	local data, warnings = ModMenu.ConfigValidate(raw)
	H.truthy(data.waypointsByPlace["1"] ~= nil, "current place survived the cap")
	H.eq(#data.waypointsByPlace["1"], 1, "current place waypoint intact")
	local count = 0
	for _ in data.waypointsByPlace do
		count += 1
	end
	H.eq(count, 64, "cap still enforced")
	H.truthy(#warnings > 0, "cap warning recorded")
end)

H.finish()

