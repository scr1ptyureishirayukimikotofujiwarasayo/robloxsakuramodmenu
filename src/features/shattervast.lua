--!strict
-- features/shattervast.luau
-- Toggleable Grac3Haz3Lion's ShatterVast Admin: fetches the improved script
-- from the repo on enable and runs it through loadstring, then calls the unload
-- hook the script exposes (getgenv().ShatterVastUnload) on disable. The script
-- unloads any previous run before loading, so activating it never stacks
-- command bars.
--
-- Ownership hardening (0.7.1): ShatterVast's own GUI names ("CommandBar",
-- "Notification", "Intro", "InfoGUIv2") are extremely common in games, so a
-- recursive name sweep is unsafe. We snapshot the candidate containers before
-- the load, diff afterwards, adopt only new top-level GUIs, tag them with
-- "ModMenuShatterVastOwned", and later adopt that tag instead of names.
-- Concurrent loads are serialized with a loading/pending flag.
local S = ModMenu.Services
local Players = S.Players

local SHATTERVAST_URL = ModMenu.Config.repoBase .. "shattervast.lua"
local OWNER_ATTRIBUTE = "ModMenuShatterVastOwned"

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Shattervast = {}

local shattervastLoaded = false
local shattervastGen = 0
local loading = false
local pendingOpen = false
local trackedGuis: { [Instance]: boolean } = {}

local function candidateParents(): { Instance }
	local parents: { Instance } = {}
	if gethui then
		local ok, ui = pcall(gethui)
		if ok and ui and ui:IsA("Instance") then
			table.insert(parents, ui)
		end
	end
	local okCore, coreGui = pcall(function() return game:GetService("CoreGui") end)
	if okCore and coreGui then
		table.insert(parents, coreGui)
	end
	local lp = Players.LocalPlayer
	if lp then
		local pg = lp:FindFirstChild("PlayerGui")
		if pg then
			table.insert(parents, pg)
		end
	end
	return parents
end

local function collectGuis(): { [Instance]: boolean }
	local set: { [Instance]: boolean } = {}
	for _, parent in candidateParents() do
		local ok, descendants = pcall(function() return parent:GetDescendants() end)
		if ok then
			for _, child in descendants do
				if child:IsA("ScreenGui") or child:IsA("GuiObject") then
					set[child] = true
				end
			end
		end
	end
	return set
end

local function isOwned(gui: Instance): boolean
	if trackedGuis[gui] then
		return true
	end
	local ok, value = pcall(function()
		return gui:GetAttribute(OWNER_ATTRIBUTE)
	end)
	if ok and value == true then
		return true
	end
	-- The payload tags every ScreenGui it creates ("ShatterVastOwned"),
	-- including notifications/intros created after the load snapshot.
	local okPayload, payloadValue = pcall(function()
		return gui:GetAttribute("ShatterVastOwned")
	end)
	return okPayload and payloadValue == true
end

local function markOwned(gui: Instance)
	trackedGuis[gui] = true
	pcall(function()
		gui:SetAttribute(OWNER_ATTRIBUTE, true)
	end)
end

local function adoptOwnedGuis()
	for _, parent in candidateParents() do
		local ok, descendants = pcall(function() return parent:GetDescendants() end)
		if ok then
			for _, child in descendants do
				if (child:IsA("ScreenGui") or child:IsA("GuiObject")) and isOwned(child) then
					trackedGuis[child] = true
				end
			end
		end
	end
end

local function trackNewGuis(before: { [Instance]: boolean }): { Instance }
	local created: { Instance } = {}
	local candidates: { [Instance]: boolean } = {}
	for _, parent in candidateParents() do
		candidates[parent] = true
	end
	local after = collectGuis()
	for gui in after do
		if not before[gui] and (gui:IsA("ScreenGui") or gui:IsA("GuiObject")) and candidates[gui.Parent] then
			markOwned(gui)
			created[#created + 1] = gui
		end
	end
	return created
end

local function removeGuis(guis: { Instance })
	for _, gui in guis do
		trackedGuis[gui] = nil
		pcall(function() gui:Destroy() end)
	end
end

ModMenu.Features.Shattervast.isOpen = function(): boolean
	adoptOwnedGuis()
	for gui in trackedGuis do
		if gui.Parent ~= nil then
			return true
		end
	end
	return false
end

-- Call the script's own unload hook (getgenv/_G) and destroy only adopted GUIs.
local function unloadExisting()
	local hook
	local okEnv, env = pcall(function() return getgenv() end)
	if okEnv and type(env) == "table" then
		hook = env.ShatterVastUnload
	end
	if type(hook) ~= "function" and type(_G) == "table" then
		hook = _G.ShatterVastUnload
	end
	if type(hook) == "function" then
		pcall(hook)
	end
	adoptOwnedGuis()
	local all: { Instance } = {}
	for gui in trackedGuis do
		all[#all + 1] = gui
	end
	table.clear(trackedGuis)
	removeGuis(all)
	shattervastLoaded = false
end

local function clearShattervastToggle()
	local Actions = ModMenu.Actions
	if Actions and type(Actions.clearToggle) == "function" then
		pcall(Actions.clearToggle, "utility.shattervast")
	end
end

ModMenu.Features.Shattervast.close = function()
	pendingOpen = false
	shattervastGen += 1
	unloadExisting()
	ModMenu.Notify("Grac3Haz3Lion's ShatterVast Admin", "Closed.")
end

local requestOpen: () -> ()

requestOpen = function()
	if shattervastLoaded and ModMenu.Features.Shattervast.isOpen() then
		return -- already running; avoid stacking a second copy
	end

	shattervastGen += 1
	unloadExisting()
	if loading then
		pendingOpen = true
		return
	end

	loading = true
	local gen = shattervastGen
	task.spawn(function()
		local before = collectGuis()
		local ok, err = pcall(function()
			local source = game:HttpGet(SHATTERVAST_URL, true)
			local chunk = loadstring(source)
			if not chunk then
				error("failed to compile shattervast.lua")
			end
			chunk()
		end)
		local created = trackNewGuis(before)
		loading = false

		if gen ~= shattervastGen then
			removeGuis(created)
			shattervastLoaded = false
		elseif not ok then
			removeGuis(created)
			shattervastLoaded = false
			clearShattervastToggle()
			warn("[ModMenu] ShatterVast load failed: " .. tostring(err))
			ModMenu.Notify("Grac3Haz3Lion's ShatterVast Admin", "Failed to load: " .. tostring(err))
		elseif not ModMenu.Features.Shattervast.isOpen() then
			-- Ran, but nothing appeared: clear the toggle instead of leaving a
			-- permanently "on" switch with no UI.
			removeGuis(created)
			shattervastLoaded = false
			clearShattervastToggle()
			warn("[ModMenu] shattervast.lua ran but no GUI was found")
			ModMenu.Notify("Grac3Haz3Lion's ShatterVast Admin", "Failed: no command bar appeared (see console).")
		else
			shattervastLoaded = true
			ModMenu.Notify("Grac3Haz3Lion's ShatterVast Admin", "Loaded. Press ; for the command bar.")
		end

		if pendingOpen then
			pendingOpen = false
			requestOpen()
		end
	end)
end

ModMenu.Features.Shattervast.open = function()
	requestOpen()
end

-- Toggle entry point: pass true to load, false to unload.
ModMenu.Features.Shattervast.toggle = function(state: boolean)
	if state then
		ModMenu.Features.Shattervast.open()
	else
		ModMenu.Features.Shattervast.close()
	end
end

-- A re-executed menu may leave a previous Grac3Haz3Lion's ShatterVast running;
-- clean it up on load. init.luau re-activates it afterwards if the toggle is on.
unloadExisting()
