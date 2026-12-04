-- tests/test_payloads.lua
-- Payload/lifecycle regressions. Dex has been native since 0.8.0 and is 0.8.2; it keeps the
-- 0.7.1 ownership contract: only attributed GUIs are destroyed, foreign generic
-- names survive, a failed build clears its toggle, and toggling off is clean.
-- Reviz / ShatterVast still use their reviewed remote payload managers.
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

local REVIZ_PAYLOAD_KEY = "REVIZ_PAYLOAD"
local SHATTERVAST_PAYLOAD_KEY = "SHATTERVAST_PAYLOAD"

local function mkGui(name, parent)
	local g = M.Instance.new("ScreenGui")
	g.Name = name
	g.Parent = parent or CoreGui
	return g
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
		if string.find(url, "reviz.lua", 1, true) and kind == "reviz" then
			return REVIZ_PAYLOAD_KEY
		end
		if string.find(url, "shattervast.lua", 1, true) and kind == "shattervast" then
			return SHATTERVAST_PAYLOAD_KEY
		end
		return nil
	end
end

-- Foreign GUIs that look exactly like payload GUIs / the old Dex holder.
local foreignMenu = M.addGui("MainMenu", PlayerGui)
local foreignIntro = M.addGui("Intro", PlayerGui)
local foreignWindow = M.addGui("Window", PlayerGui)
local foreignContext = M.addGui("Context", PlayerGui)
local foreignCommandBar = M.addGui("CommandBar", PlayerGui)
local foreignNotification = M.addGui("Notification", PlayerGui)
local foreignInfo = M.addGui("InfoGUIv2", PlayerGui)
-- Even the native window's own name must not become a deletion key.
local foreignDexName = M.addGui("SakuraDexExplorer", PlayerGui)

-- The mock DataModel is a plain table; connect Workspace so the same path logic
-- used by the real DataModel is exercised during selection.
M.services.Workspace._parent = M.game

-- Make sure the mock exposes later services as real Instances. The menu's
-- service cache uses several plain mock tables; only add missing names.
for _, name in {
	"MaterialService", "NetworkClient", "PlatformLibraries", "CorePackages",
	"ReplicatedFirst", "ServerScriptService", "ServerStorage", "StarterPack",
	"StarterPlayer", "Teams", "TextChatService", "Chat", "VoiceChatService",
	"LocalizationService", "TestService",
} do
	if M.services[name] == nil then
		local service = M.Instance.new(name)
		service.Name = name
		M.services[name] = service
	end
end

M.test("typed mock rejects functions on Color3 properties", function()
	local label = M.Instance.new("TextLabel")
	local okBackground, backgroundError = pcall(function()
		label.BackgroundColor3 = function() end
	end)
	assert(not okBackground, "function BackgroundColor3 was accepted")
	assert(string.find(tostring(backgroundError), "Color3 expected, got function", 1, true), tostring(backgroundError))

	local okText, textError = pcall(function()
		label.TextColor3 = function() end
	end)
	assert(not okText and string.find(tostring(textError), "Color3 expected, got function", 1, true), tostring(textError))

	local stroke = M.Instance.new("UIStroke")
	local okStroke, strokeError = pcall(function()
		stroke.Color = function() end
	end)
	assert(not okStroke and string.find(tostring(strokeError), "Color3 expected, got function", 1, true), tostring(strokeError))
	assert(pcall(function()
		stroke.Color = M.Color3.fromRGB(255, 150, 190)
	end), "valid Color3 was rejected")
end)

M.test("theme keeps the stroke helper separate from strokeColor", function()
	assert(type(ModMenu.Theme.stroke) == "function", "Theme.stroke must remain the helper")
	assert(M.typeof(ModMenu.Theme.strokeColor) == "Color3", "Theme.strokeColor must be a Color3")
	assert(M.typeof(ModMenu.Theme.stroke) ~= "Color3", "Theme.stroke must not be a Color3")
end)

M.test("dex opens a native full explorer and owns only its tagged GUI", function()
	Actions.setToggle("utility.dex", true)
	M.runDeferred()
	assert(State.toggles["utility.dex"] == true, "dex toggled on")
	assert(countCoreGui("SakuraDexExplorer") == 1, "native Dex window created")
	local handle = ModMenu.Features.Dex.getHandle()
	assert(type(handle) == "table", "Dex handle missing")
	assert(handle.GetRowCount() >= 15, "tree did not populate services: " .. tostring(handle.GetRowCount()))
	local services = handle.Tree:childrenOf(handle.Tree.Root)
	local names = {}
	for _, node in services do
		names[node.Object.Name] = true
	end
	for _, name in {
		"Workspace", "CoreGui", "CorePackages", "ReplicatedStorage",
		"TextChatService", "VoiceChatService", "MaterialService", "NetworkClient",
		"PlatformLibraries", "LocalizationService", "TestService",
	} do
		assert(names[name], "later service missing from tree: " .. name)
	end

	-- Foreign generic names must still be untouched.
	assert(foreignMenu.Parent == PlayerGui, "foreign MainMenu untouched")
	assert(foreignIntro.Parent == PlayerGui, "foreign Intro untouched")
	assert(foreignWindow.Parent == PlayerGui, "foreign Window untouched")
	assert(foreignContext.Parent == PlayerGui, "foreign Context untouched")
	assert(foreignCommandBar.Parent == PlayerGui, "foreign CommandBar untouched")
	assert(foreignNotification.Parent == PlayerGui, "foreign Notification untouched")
	assert(foreignInfo.Parent == PlayerGui, "foreign InfoGUIv2 untouched")
end)

M.test("dex selection feeds Properties and edits are guarded", function()
	local handle = ModMenu.Features.Dex.getHandle()
	local part = M.addWorldPart("DexSelectedPart", { Anchored = true, Transparency = 0.2 })
	assert(handle.Select(part), "selected workspace part")
	assert(handle.GetSelected() == part, "selection stored")
	local properties = handle.GetProperties()
	assert(#properties > 5, "properties did not populate")
	local anchored = nil
	for _, prop in properties do
		if prop.Name == "Anchored" then
			anchored = prop
		end
	end
	assert(anchored ~= nil, "Anchored property missing")

	handle.SetPropertyFilter("anchor")
	assert(#handle.GetProperties() >= 1, "property filter returned nothing")
	handle.SetPropertyFilter("")

	local ok, message = handle.EditProperty("Anchored", "false")
	assert(ok, "safe edit failed: " .. tostring(message))
	assert(part.Anchored == false, "safe edit applied")

	-- Exercise the actual inline TextBox wiring: find the Anchored row, change
	-- its Value box and fire FocusLost as Roblox would.
	local content = handle.Root:FindFirstChild("Content")
	local right = content and content:FindFirstChild("PropertiesPanel")
	local list = right and right:FindFirstChild("Properties")
	assert(list ~= nil, "property list missing")
	local anchoredBox = nil
	for _, row in list:GetChildren() do
		local nameLabel = row:FindFirstChild("TextLabel")
		local valueBox = row:FindFirstChild("Value")
		if nameLabel and valueBox and nameLabel.Text == "Anchored" then
			anchoredBox = valueBox
			break
		end
	end
	assert(anchoredBox ~= nil, "Anchored inline editor missing")
	anchoredBox.Text = "true"
	for _, handler in anchoredBox.FocusLost.handlers do
		handler(true)
	end
	assert(part.Anchored == true, "inline edit applied through FocusLost")

	local guarded = handle.EditProperty("ClassName", "Folder")
	assert(guarded == false, "ClassName edit must be refused")
end)

M.test("dex search filters the tree and can be cleared", function()
	local handle = ModMenu.Features.Dex.getHandle()
	handle.SetSearch("/isa Part")
	local search = handle.GetSearchState()
	assert(search and #search.Results >= 1, "search returned no matches")
	assert(handle.GetRowCount() >= 2, "search rows include ancestors + matches")
	handle.SetSearch("ThisNameDoesNotExist")
	assert(handle.GetRowCount() == 0, "unmatched search should not show rows")
	handle.SetSearch("")
	assert(handle.GetRowCount() >= 15, "clearing search restored the tree")
end)

M.test("dex expand/collapse and close are clean", function()
	local handle = ModMenu.Features.Dex.getHandle()
	local part = M.addWorldPart("DexExpandPart")
	handle.Select(part)
	handle.ExpandSelected()
	handle.CollapseSelected()
	assert(type(handle.GetRowCount()) == "number", "expand/collapse stayed stable")

	Actions.setToggle("utility.dex", false)
	assert(countCoreGui("SakuraDexExplorer") == 0, "native Dex window removed")
	assert(ModMenu.Features.Dex._trackedCount() == 0, "no tracked Dex GUIs remain")
	assert(foreignMenu.Parent == PlayerGui, "foreign MainMenu survived close")
	assert(foreignWindow.Parent == PlayerGui, "foreign Window survived close")
	assert(foreignContext.Parent == PlayerGui, "foreign Context survived close")
	assert(foreignDexName.Parent == PlayerGui, "foreign same-name SakuraDexExplorer survived close")
end)

M.test("dex can be reopened without stacking windows", function()
	Actions.setToggle("utility.dex", true)
	Actions.setToggle("utility.dex", true)
	M.runDeferred()
	assert(countCoreGui("SakuraDexExplorer") == 1, "reopen stacked a second window")
	Actions.setToggle("utility.dex", false)
	assert(countCoreGui("SakuraDexExplorer") == 0, "reopen cleanup failed")
end)

local function dexTreeList(handle)
	local content = handle.Root:FindFirstChild("Content")
	local left = content and content:FindFirstChild("ExplorerPanel")
	return left and left:FindFirstChild("Tree")
end

local function dexPropertyList(handle)
	local content = handle.Root:FindFirstChild("Content")
	local right = content and content:FindFirstChild("PropertiesPanel")
	return right and right:FindFirstChild("Properties")
end

local function findPropertyEditor(handle, name)
	local list = dexPropertyList(handle)
	if not list then
		return nil
	end
	for _, row in list:GetChildren() do
		local value = row:FindFirstChild("Value")
		if value then
			local nameLabel = row:FindFirstChildWhichIsA("TextLabel")
			if nameLabel and nameLabel.Text == name then
				return value
			end
		end
	end
	return nil
end

local function countTreeRows(handle)
	local list = dexTreeList(handle)
	local count = 0
	if list then
		for _, child in list:GetChildren() do
			if child.Name == "Row" then
				count += 1
			end
		end
	end
	return count
end

M.test("dex selection survives refresh by Instance identity", function()
	Actions.setToggle("utility.dex", true)
	M.runDeferred()
	local handle = ModMenu.Features.Dex.getHandle()
	local part = M.addWorldPart("DexIdentityPart", { Anchored = true })
	assert(handle.Select(part), "identity part selected")
	M.runDelayed()

	local list = dexPropertyList(handle)
	assert(list ~= nil, "property list missing")
	list.CanvasPosition = M.Vector2.new(0, 77)
	handle.SetPropertyFilter("anchor")
	assert(list.CanvasPosition.Y == 77, "property scroll preserved through filter")
	handle.SetPropertyFilter("")

	handle.Refresh()
	assert(handle.GetSelected() == part, "refresh kept the selected Instance")
	local sawName = false
	for _, prop in handle.GetProperties() do
		if prop.Name == "Name" and prop.Value == "DexIdentityPart" then
			sawName = true
		end
	end
	assert(sawName, "properties followed the refreshed selection")

	-- The selected row must still be highlighted after node tables are rebuilt.
	local treeList = dexTreeList(handle)
	local highlighted = false
	for _, row in treeList:GetChildren() do
		if row.Name == "Row" then
			local nameLabel = row:FindFirstChild("Name")
			if nameLabel and nameLabel.Text == "DexIdentityPart" and row.BackgroundTransparency == 0 then
				highlighted = true
			end
		end
	end
	assert(highlighted, "selected row highlight survived refresh")

	Actions.setToggle("utility.dex", false)
end)

M.test("dex ignores own GUI events and preserves a focused editor on auto refresh", function()
	Actions.setToggle("utility.dex", true)
	M.runDeferred()
	local handle = ModMenu.Features.Dex.getHandle()
	local part = M.addWorldPart("DexFocusPart", { Anchored = true })
	assert(handle.Select(part), "focus part selected")
	M.runDelayed()
	local box = findPropertyEditor(handle, "Name")
	assert(box ~= nil, "Name editor missing")
	box:CaptureFocus()
	for _, focusHandler in box.Focused.handlers do
		focusHandler()
	end
	M.focusedTextBox = box
	local originalText = box.Text

	local before = handle.GetStats()
	local ownedChild = M.Instance.new("Frame")
	ownedChild.Name = "DexOwnedChild"
	ownedChild.Parent = handle.Root
	local menuChild = M.Instance.new("Frame")
	menuChild.Name = "MenuOwnedChild"
	menuChild.Parent = ModMenu.Menu.ScreenGui
	M.runDelayed()
	local afterSelf = handle.GetStats()
	assert(box.Parent ~= nil, "focused editor destroyed by its own GUI event")
	assert(box.Text == originalText, "focused editor text changed")
	assert(box:IsFocused(), "focused editor lost focus")
	assert(afterSelf.IgnoredSelfEvents >= before.IgnoredSelfEvents + 2, "self GUI events were not filtered")
	assert(afterSelf.Renders == before.Renders, "self GUI events triggered a refresh")

	local triggerPart = M.addWorldPart("DexFocusTrigger")
	M.runDelayed()
	local afterRelevant = handle.GetStats()
	assert(afterRelevant.Renders > afterSelf.Renders, "relevant branch change did not refresh")
	assert(box.Parent ~= nil, "focused editor destroyed by auto refresh")
	assert(box.Text == originalText, "focused editor text overwritten by auto refresh")

	local stableRenders = handle.GetStats().Renders
	M.runDelayed()
	assert(handle.GetStats().Renders == stableRenders, "render triggered an endless refresh loop")

	triggerPart:Destroy()
	M.runDelayed()
	assert(handle.GetStats().Renders > stableRenders, "removal did not invalidate the parent branch")

	M.focusedTextBox = nil
	box:ReleaseFocus()
	for _, blurHandler in box.FocusLost.handlers do
		blurHandler(true)
	end
	Actions.setToggle("utility.dex", false)
end)

M.test("dex row cap and whitespace search status are explicit", function()
	Actions.setToggle("utility.dex", true)
	M.runDeferred()
	local handle = ModMenu.Features.Dex.getHandle()
	local total = handle.GetTotalRowCount()
	assert(total >= 15, "expected a populated tree")

	-- Workspace is collapsed at open: adding under it needs no rows yet, so the
	-- UI must not rebuild just because a deep descendant changed.
	local rendersBeforeDeep = handle.GetStats().Renders
	M.addWorldPart("DexCollapsedPart")
	M.runDelayed()
	assert(handle.GetStats().Renders == rendersBeforeDeep, "collapsed branch change forced a render")

	handle.SetRowCap(5)
	handle.SetRowCap(5)
	assert(handle.GetRowCount() == 5, "row cap not applied")
	assert(countTreeRows(handle) == 5, "rendered rows exceed the cap")
	assert(string.find(handle.GetStatus(), "showing first 5 of", 1, true), "truncation status missing: " .. handle.GetStatus())

	handle.SetSearch("   ")
	assert(handle.GetSearchState() == nil, "whitespace query should be the all filter")
	assert(not string.find(handle.GetStatus(), "0 match", 1, true), "whitespace reported a phantom search")
	assert(string.find(handle.GetStatus(), "row(s)", 1, true), "whitespace status lost row count: " .. handle.GetStatus())
	assert(handle.GetRowCount() >= 5, "whitespace should show the normal tree")

	handle.SetRowCap(500)
	handle.SetSearch("")
	Actions.setToggle("utility.dex", false)
end)

M.test("dex isOpen tolerates malformed handles and uses the Root fallback", function()
	Actions.setToggle("utility.dex", true)
	M.runDeferred()
	local handle = ModMenu.Features.Dex.getHandle()
	local originalGui = handle.Gui
	handle.Gui = "not-an-instance"
	local okMalformed, openMalformed = pcall(function()
		return ModMenu.Features.Dex.isOpen()
	end)
	assert(okMalformed and openMalformed == true, "malformed Gui must not throw")
	handle.Gui = nil
	local okFallback, openFallback = pcall(function()
		return ModMenu.Features.Dex.isOpen()
	end)
	assert(okFallback and openFallback == true, "Root parent fallback failed")
	handle.Gui = originalGui
	Actions.setToggle("utility.dex", false)
end)

M.test("dex failure clears and syncs its toggle", function()
	local synced = {}
	Actions.addToggleSync("utility.dex", function(value)
		table.insert(synced, value)
	end)
	ModMenu.Features.Dex._builder = function()
		error("simulated builder failure")
	end
	Actions.setToggle("utility.dex", true)
	M.runDeferred()
	ModMenu.Features.Dex._builder = nil
	assert(State.toggles["utility.dex"] == false, "failed build switched the toggle off")
	assert(synced[#synced] == false, "widget was synced off")
	assert(countCoreGui("SakuraDexExplorer") == 0, "failed build left no window")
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
	local laterForeign = M.addGui("Notification", PlayerGui)
	Actions.setToggle("utility.shattervast", false)
	assert(countCoreGui("CommandBar") == 0, "shattervast CommandBar removed")
	assert(countCoreGui("Notification") == 0, "shattervast Notification removed")
	assert(countCoreGui("InfoGUIv2") == 0, "shattervast InfoGUIv2 removed")
	assert(foreignCommandBar.Parent == PlayerGui, "foreign CommandBar survived")
	assert(foreignNotification.Parent == PlayerGui, "foreign Notification survived")
	assert(foreignInfo.Parent == PlayerGui, "foreign InfoGUIv2 survived")
	assert(laterForeign.Parent == PlayerGui, "untagged runtime Notification survived")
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
