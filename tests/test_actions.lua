-- tests/test_actions.lua
-- Shared state hub: registration, sync fan-out, apply dedupe, clamping,
-- touched tracking, bulk reset, saved restore and persistence suppression.

local H = require("./harness")
local ModMenu = H.ModMenu
require("./.build/state")
require("./.build/actions")

local A = ModMenu.Actions
local State = ModMenu.State

H.test("registerToggle reads state without running the feature", function()
	local applied = {}
	local value = A.registerToggle("test.alpha", function(v)
		table.insert(applied, v)
	end, false)
	H.eq(value, false, "default off")
	H.eq(#applied, 0, "apply not called at registration")
	H.eq(State.toggles["test.alpha"], false, "state seeded")
end)

H.test("setToggle applies once and syncs every widget", function()
	local applied = {}
	local synced = {}
	A.registerToggle("test.beta", function(v)
		table.insert(applied, v)
	end, false)
	A.addToggleSync("test.beta", function(v)
		table.insert(synced, "a:" .. tostring(v))
	end)
	A.addToggleSync("test.beta", function(v)
		table.insert(synced, "b:" .. tostring(v))
	end)
	A.setToggle("test.beta", true, { save = false })
	H.eq(State.toggles["test.beta"], true, "state updated")
	H.eq(#applied, 1, "apply ran once")
	H.eq(applied[1], true, "apply value")
	H.eq(#synced, 2, "both widgets synced")
	H.eq(synced[1], "a:true")

	A.toggle("test.beta", { save = false })
	H.eq(State.toggles["test.beta"], false, "toggle flips")
	H.eq(#applied, 2, "apply ran for flip")
end)

H.test("duplicate apply callbacks are registered once", function()
	local count = 0
	local callback = function()
		count += 1
	end
	A.registerToggle("test.gamma", callback, false)
	A.registerToggle("test.gamma", callback, false)
	A.setToggle("test.gamma", true, { save = false })
	H.eq(count, 1, "same callback applied once")
end)

H.test("sync/apply can be suppressed per call", function()
	local applied = 0
	local synced = 0
	A.registerToggle("test.delta", function()
		applied += 1
	end, false)
	A.addToggleSync("test.delta", function()
		synced += 1
	end)
	A.setToggle("test.delta", true, { save = false, sync = false, apply = false })
	H.eq(State.toggles["test.delta"], true, "state still changes")
	H.eq(applied, 0, "apply suppressed")
	H.eq(synced, 0, "sync suppressed")
end)

H.test("registerNumber clamps saved values and setNumber validates", function()
	State.numbers["test.number"] = 999
	local applied = {}
	local value = A.registerNumber("test.number", function(v)
		table.insert(applied, v)
	end, 0, 10, 5)
	H.eq(value, 10, "saved value clamped")
	H.eq(#applied, 0, "apply not called at registration")

	local ok, appliedValue = A.setNumber("test.number", 3, { save = false })
	H.truthy(ok, "valid number accepted")
	H.eq(appliedValue, 3, "value returned")
	H.eq(State.touched["test.number"], true, "marked touched")

	local bad, _ = A.setNumber("test.number", 0 / 0, { save = false })
	H.eq(bad, false, "NaN rejected")
	local inf, _ = A.setNumber("test.number", math.huge, { save = false })
	H.eq(inf, false, "infinity rejected")

	A.setNumber("test.number", 100, { save = false })
	H.eq(State.numbers["test.number"], 10, "set value clamped")
end)

H.test("numbers can be set without marking touched", function()
	A.registerNumber("test.untouched", nil, 0, 100, 50)
	A.setNumber("test.untouched", 60, { save = false, touched = false, apply = false })
	H.eq(State.numbers["test.untouched"], 60, "value stored")
	H.eq(State.touched["test.untouched"], nil, "not touched")
end)

H.test("string registration and choices", function()
	local value = A.registerString("test.string", nil, { "AFK Only", "Always" }, "AFK Only")
	H.eq(value, "AFK Only", "default choice")

	local applied = {}
	A.registerString("test.string", function(v)
		table.insert(applied, v)
	end, { "AFK Only", "Always" }, "AFK Only")
	local ok, result = A.setString("test.string", "Always", { save = false })
	H.truthy(ok, "valid choice")
	H.eq(result, "Always")
	H.eq(applied[#applied], "Always", "apply ran")
	H.eq(State.strings["test.string"], "Always", "state updated")

	local bad = A.setString("test.string", "Nope", { save = false })
	H.eq(bad, false, "invalid choice rejected")

	A.updateChoices("test.string", { "AFK Only", "Always", "New Player" })
	local updated = A.setString("test.string", "New Player", { save = false })
	H.truthy(updated, "updated dropdown choice accepted")
end)

H.test("resetToggles leaves preferences alone", function()
	local featureApplied = {}
	local preferenceApplied = {}
	State.toggles["test.feature"] = true
	State.toggles["settings.backgroundImage"] = true
	A.registerToggle("test.feature", function(v)
		table.insert(featureApplied, v)
	end, true)
	A.registerToggle("settings.backgroundImage", function(v)
		table.insert(preferenceApplied, v)
	end, true)

	local count = A.resetToggles({ save = false })
	H.eq(State.toggles["test.feature"], false, "feature turned off")
	H.eq(State.toggles["settings.backgroundImage"], true, "preference kept")
	H.eq(featureApplied[1], false, "off handler ran")
	H.eq(#preferenceApplied, 0, "preference handler not run")
	H.truthy(count >= 1, "count reported")
end)

H.test("applySaved honours rememberToggles", function()
	local applied = 0
	State.toggles["test.saved"] = true
	A.registerToggle("test.saved", function()
		applied += 1
	end, false)

	State.settings.rememberToggles = false
	A.applySaved()
	H.eq(applied, 0, "not restored when opt-in is off")

	State.settings.rememberToggles = true
	A.applySaved()
	H.eq(applied, 1, "restored once when opted in")
end)

H.test("applySavedNumbers only fires touched ids", function()
	local applied = {}
	State.numbers["test.savednum"] = 42
	State.touched["test.savednum"] = true
	A.registerNumber("test.savednum", function(v)
		table.insert(applied, v)
	end, 0, 100, 1)

	A.applySavedNumbers()
	H.eq(applied[1], 42, "touched value applied")

	State.numbers["test.othernum"] = 7
	A.registerNumber("test.othernum", function(v)
		table.insert(applied, v)
	end, 0, 100, 1)
	local before = #applied
	A.applySavedNumbers()
	H.eq(#applied, before + 1, "touched id re-applied, untouched skipped")
	H.eq(applied[#applied], 42, "touched value re-applied")
end)

H.test("persistence can be suppressed and defaults to Config.save", function()
	local saves = 0
	ModMenu.Config = {
		save = function()
			saves += 1
		end,
	}
	A.registerToggle("test.persist", nil, false)
	A.setToggle("test.persist", true, { save = false })
	H.eq(saves, 0, "save suppressed")
	A.setToggle("test.persist", false)
	H.eq(saves, 1, "default save called")

	A.registerNumber("test.persistnum", nil, 0, 10, 5)
	A.setNumber("test.persistnum", 6, { save = false })
	H.eq(saves, 1, "number save suppressed")
	A.setNumber("test.persistnum", 7)
	H.eq(saves, 2, "number default save called")
end)

H.test("syncAll pushes current state into widgets", function()
	local seen = {}
	A.registerToggle("test.syncall", nil, false)
	A.addToggleSync("test.syncall", function(v)
		seen.toggle = v
	end)
	A.registerNumber("test.syncallnum", nil, 0, 10, 1)
	A.addNumberSync("test.syncallnum", function(v)
		seen.number = v
	end)
	A.registerString("test.syncallstr", nil, { "x", "y" }, "x")
	A.addStringSync("test.syncallstr", function(v)
		seen.string = v
	end)
	State.toggles["test.syncall"] = true
	State.numbers["test.syncallnum"] = 9
	State.strings["test.syncallstr"] = "y"
	A.syncAll()
	H.eq(seen.toggle, true)
	H.eq(seen.number, 9)
	H.eq(seen.string, "y")

	-- After a config wipe the number/string entries are gone; syncAll must fall
	-- back to the registered first-run defaults instead of leaving stale UI.
	State.numbers["test.syncallnum"] = nil
	State.strings["test.syncallstr"] = nil
	A.syncAll()
	H.eq(seen.number, 1, "number reset to registered default")
	H.eq(seen.string, "x", "string reset to registered default")
end)

-- Modules later in the bundle must find the legacy UI registries pointing at
-- the same lists Actions owns.
H.test("legacy UI registries alias Actions lists", function()
	H.eq(ModMenu.UI.toggleApply, A.toggleApply, "toggleApply aliased")
	H.eq(ModMenu.UI.toggleSync, A.toggleSync, "toggleSync aliased")
	H.eq(ModMenu.UI.numberApply, A.numberApply, "numberApply aliased")
	H.truthy(A.toggleSync["test.gamma"] ~= nil, "registered sync list visible")
end)

H.finish()
