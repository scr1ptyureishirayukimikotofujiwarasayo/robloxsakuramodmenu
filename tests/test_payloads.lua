-- tests/test_payloads.lua
-- Ownership regressions for the Dex / Reviz / ShatterVast payload managers.
-- Foreign game GUIs with the same generic names must never be destroyed, and a
-- failed payload load must clear (and sync) its toggle.
local M = require("./roblox_mock")

local okBoot, bootError = pcall(function()
	require("./.build/bundle")
end)
assert(okBoot, "bundle failed to load: " .. tostring(bootError))
M.runDeferred()

local ModMenu = M.ModMenu
local Actions = ModMenu.Actions
local State = ModMenu.State
local CoreGui = M.services.CoreGui
local PlayerGui = M.playerGui

local DEX_PAYLOAD_KEY = "DEX_PAYLOAD"
local REVIZ_PAYLOAD_KEY = "REVIZ_PAYLOAD"
local SHATTERVAST_PAYLOAD_KEY = "SHATTERVAST_PAYLOAD"

local function mkGui(name, parent)
	local g = M.Instance.new("ScreenGui")
	g.Name = name
	g.Parent = parent or CoreGui
	return g
end

M.payloads[DEX_PAYLOAD_KEY] = function()
	mkGui("MainMenu")
	mkGui("Intro")
	mkGui("Window")
	mkGui("")
	-- A foreign GUI created DURING the load, in PlayerGui, with a generic name.
	mkGui("Window", PlayerGui)
	M.task.defer(function()
		mkGui("Context")
	end)
end

M.payloads[REVIZ_PAYLOAD_KEY] = function()
	mkGui("RevizAdmin")
	mkGui("CommandBar")
	mkGui("Notification", PlayerGui)
end

M.payloads[SHATTERVAST_PAYLOAD_KEY] = function()
	mkGui("CommandBar")
	mkGui("Notification")
	mkGui("InfoGUIv2")
	mkGui("Intro")
	-- A notification created after the load snapshot. The real payload tags
	-- these on creation; cleanup must still adopt them at close.
	M.task.defer(function()
		local lazy = mkGui("Notification", PlayerGui)
		lazy:SetAttribute("ShatterVastOwned", true)
	end)
end

local function countCoreGui(name)
	local count = 0
	for _, child in CoreGui:GetChildren() do
		if child:IsA("ScreenGui") and child.Name == name then
			count += 1
		end
	end
	return count
end

local function setPayload(kind)
	M.httpGet = function(url)
		if string.find(url, "dex.lua", 1, true) and kind == "dex" then
			return DEX_PAYLOAD_KEY
		end
		if string.find(url, "reviz.lua", 1, true) and kind == "reviz" then
			return REVIZ_PAYLOAD_KEY
		end
		if string.find(url, "shattervast.lua", 1, true) and kind == "shattervast" then
			return SHATTERVAST_PAYLOAD_KEY
		end
		return nil
	end
end

-- Foreign GUIs that look exactly like the payload GUIs.
local foreignMenu = M.addGui("MainMenu", PlayerGui)
local foreignIntro = M.addGui("Intro", PlayerGui)
local foreignWindow = M.addGui("Window", PlayerGui)
local foreignContext = M.addGui("Context", PlayerGui)
local foreignCommandBar = M.addGui("CommandBar", PlayerGui)
local foreignNotification = M.addGui("Notification", PlayerGui)
local foreignInfo = M.addGui("InfoGUIv2", PlayerGui)

M.test("dex owns only holder GUIs and leaves foreign names alone", function()
	setPayload("dex")
	Actions.setToggle("utility.dex", true)
	M.runDeferred()
	assert(State.toggles["utility.dex"] == true, "dex toggled on")
	assert(countCoreGui("MainMenu") == 1, "dex MainMenu created")
	assert(countCoreGui("Context") == 1, "dex lazy Context adopted after load")
	assert(foreignMenu.Parent == PlayerGui, "foreign MainMenu untouched")
	assert(foreignWindow.Parent == PlayerGui, "foreign Window untouched")
	assert(foreignContext.Parent == PlayerGui, "foreign Context untouched")
	-- Dynamic foreign Window created during the payload load.
	local dynamic = nil
	for _, child in PlayerGui:GetChildren() do
		if child:IsA("ScreenGui") and child.Name == "Window" and child ~= foreignWindow then
			dynamic = child
		end
	end
	assert(dynamic ~= nil, "foreign runtime Window created")

	Actions.setToggle("utility.dex", false)
	assert(countCoreGui("MainMenu") == 0, "dex MainMenu removed")
	assert(countCoreGui("Context") == 0, "dex lazy Context removed")
	assert(foreignMenu.Parent == PlayerGui, "foreign MainMenu survived close")
	assert(foreignWindow.Parent == PlayerGui, "foreign Window survived close")
	assert(dynamic.Parent == PlayerGui, "runtime foreign Window survived close")
end)

M.test("dex failure clears and syncs its toggle", function()
	setPayload("none")
	local synced = {}
	Actions.addToggleSync("utility.dex", function(value)
		table.insert(synced, value)
	end)
	Actions.setToggle("utility.dex", true)
	assert(State.toggles["utility.dex"] == false, "failed load switched the toggle off")
	assert(synced[#synced] == false, "widget was synced off")
end)

M.test("reviz does not destroy a foreign CommandBar", function()
	setPayload("reviz")
	Actions.setToggle("utility.reviz", true)
	assert(countCoreGui("CommandBar") == 1, "reviz CommandBar created")
	Actions.setToggle("utility.reviz", false)
	assert(countCoreGui("CommandBar") == 0, "reviz CommandBar removed")
	assert(foreignCommandBar.Parent == PlayerGui, "foreign CommandBar survived")
	assert(foreignNotification.Parent == PlayerGui, "foreign Notification survived")
end)

M.test("reviz failure clears its toggle", function()
	setPayload("none")
	Actions.setToggle("utility.reviz", true)
	assert(State.toggles["utility.reviz"] == false, "reviz toggle cleared")
end)

M.test("shattervast does not destroy foreign generic GUIs", function()
	setPayload("shattervast")
	Actions.setToggle("utility.shattervast", true)
	assert(countCoreGui("CommandBar") == 1, "shattervast CommandBar created")
	M.runDeferred()
	-- An unrelated Notification created while the payload is running (no
	-- ownership tag) must survive.
	local laterForeign = M.addGui("Notification", PlayerGui)
	Actions.setToggle("utility.shattervast", false)
	assert(countCoreGui("CommandBar") == 0, "shattervast CommandBar removed")
	assert(countCoreGui("Notification") == 0, "shattervast Notification removed")
	assert(countCoreGui("InfoGUIv2") == 0, "shattervast InfoGUIv2 removed")
	assert(foreignCommandBar.Parent == PlayerGui, "foreign CommandBar survived")
	assert(foreignNotification.Parent == PlayerGui, "foreign Notification survived")
	assert(foreignInfo.Parent == PlayerGui, "foreign InfoGUIv2 survived")
	assert(laterForeign.Parent == PlayerGui, "untagged runtime Notification survived")
	-- The tagged lazy notification was adopted and destroyed at close.
	for _, child in PlayerGui:GetChildren() do
		local owned = false
		pcall(function()
			owned = child:GetAttribute("ShatterVastOwned") == true
		end)
		assert(not owned, "tagged lazy payload GUI destroyed")
	end
end)

M.test("shattervast failure clears its toggle", function()
	setPayload("none")
	Actions.setToggle("utility.shattervast", true)
	assert(State.toggles["utility.shattervast"] == false, "shattervast toggle cleared")
end)

M.finishTests()
