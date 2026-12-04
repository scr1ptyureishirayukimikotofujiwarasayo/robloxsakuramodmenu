--!strict
-- features/reviz.luau
-- Toggleable SakuraVibes999's Reviz Admin: fetches the script from the repo on
-- enable and runs it through loadstring, then calls the unload hook the script
-- exposes (getgenv().RevizAdminUnload) on disable. The script is reload-safe:
-- running it again unloads the previous run, so activating twice never stacks
-- bars.
--
-- Ownership hardening (0.7.1): the payload creates generically named GUIs
-- ("RevizAdmin", "RevizAdminCMDS", "RevizAdminIntro" - but also intros and
-- command bars with names games commonly use). We never destroy by recursive
-- name lookup. A before/after snapshot of the candidate containers is diffed
-- after the chunk runs; only NEW top-level GUIs are adopted and tagged with
-- "ModMenuRevizOwned". Later runs adopt the tag, never a foreign name match.
-- Loads are serialized with a loading/pending flag like Dex, so two slow
-- fetches cannot destroy each other's GUIs.
local S = ModMenu.Services
local Players = S.Players

local REVIZ_URL = ModMenu.Config.repoBase .. "reviz.lua"
local OWNER_ATTRIBUTE = "ModMenuRevizOwned"

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Reviz = {}

local revizLoaded = false
local revizGen = 0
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

-- Every GUI object currently under the candidate containers. The snapshot is
-- what makes cleanup name-independent: a pre-existing game GUI is in `before`
-- and can never be adopted.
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
	-- The payload tags every ScreenGui it creates ("RevizOwned"). Recognising
	-- that marker lets cleanup adopt helpers created after the load snapshot.
	local okPayload, payloadValue = pcall(function()
		return gui:GetAttribute("RevizOwned")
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

-- Adopt only GUIs that did not exist before the load and are parented directly
-- to one of the candidate containers (the payload's top-level bars).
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

ModMenu.Features.Reviz.isOpen = function(): boolean
	adoptOwnedGuis()
	for gui in trackedGuis do
		if gui.Parent ~= nil then
			return true
		end
	end
	return false
end

-- Call the script's own unload hook (stored in getgenv/_G) and destroy only
-- the GUIs this module adopted.
local function unloadExisting()
	local hook
	-- The payload writes the hook to _G (and getgenv). Real's getgenv() views are
	-- not table-stable, so prefer the plain global and only fall back to getgenv.
	if type(_G) == "table" and type(_G.RevizAdminUnload) == "function" then
		hook = _G.RevizAdminUnload
	end
	if type(hook) ~= "function" then
		local okEnv, env = pcall(function() return getgenv() end)
		if okEnv and type(env) == "table" and type(env.RevizAdminUnload) == "function" then
			hook = env.RevizAdminUnload
		end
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
	revizLoaded = false
end

local function clearRevizToggle()
	local Actions = ModMenu.Actions
	if Actions and type(Actions.clearToggle) == "function" then
		pcall(Actions.clearToggle, "utility.reviz")
	end
end

ModMenu.Features.Reviz.close = function()
	pendingOpen = false
	revizGen += 1
	unloadExisting()
	ModMenu.Notify("SakuraVibes999's Reviz Admin", "Closed.")
end

local requestOpen: () -> ()

requestOpen = function()
	if revizLoaded and ModMenu.Features.Reviz.isOpen() then
		return -- already running; avoid stacking a second copy
	end

	revizGen += 1
	unloadExisting()
	if loading then
		pendingOpen = true
		return
	end

	loading = true
	local gen = revizGen
	task.spawn(function()
		local before = collectGuis()
		local ok, err = pcall(function()
			local source = game:HttpGet(REVIZ_URL, true)
			local chunk = loadstring(source)
			if not chunk then
				error("failed to compile reviz.lua")
			end
			chunk()
		end)
		local created = trackNewGuis(before)
		loading = false

		if gen ~= revizGen then
			-- Toggled off while the payload was still loading: undo only the
			-- GUIs this generation created.
			removeGuis(created)
			revizLoaded = false
		elseif not ok then
			removeGuis(created)
			revizLoaded = false
			clearRevizToggle()
			warn("[ModMenu] Reviz load failed: " .. tostring(err))
			ModMenu.Notify("SakuraVibes999's Reviz Admin", "Failed to load: " .. tostring(err))
		else
			revizLoaded = true
			-- A finished chunk with no GUI means it ran but could not parent its
			-- ScreenGui anywhere. Treat it as a failure and clear the toggle.
			if ModMenu.Features.Reviz.isOpen() then
				ModMenu.Notify("SakuraVibes999's Reviz Admin", "Loaded. Press ; for the command bar.")
			else
				removeGuis(created)
				revizLoaded = false
				clearRevizToggle()
				warn("[ModMenu] reviz.lua ran but no RevizAdmin GUI was found")
				ModMenu.Notify("SakuraVibes999's Reviz Admin", "Failed: no command bar appeared (see console).")
			end
		end

		if pendingOpen then
			pendingOpen = false
			requestOpen()
		end
	end)
end

ModMenu.Features.Reviz.open = function()
	requestOpen()
end

-- Toggle entry point: pass true to load, false to unload.
ModMenu.Features.Reviz.toggle = function(state: boolean)
	if state then
		ModMenu.Features.Reviz.open()
	else
		ModMenu.Features.Reviz.close()
	end
end

-- A re-executed menu may leave a previous SakuraVibes999's Reviz running; clean
-- it up on load. init.luau re-activates it afterwards if the saved toggle is on.
unloadExisting()
