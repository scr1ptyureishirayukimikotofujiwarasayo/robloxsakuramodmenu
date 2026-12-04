--!strict
-- features/dex.lua
-- Toggleable, self-contained Dex explorer (0.8.2).
--
-- History/rationale:
--   * 0.7.1 loaded an embedded Dex 2.x payload from dex.lua. That payload
--     fetched the Roblox API dump + ReflectionMetadata at runtime, so Properties
--     was empty when either request failed and its service list was incomplete.
--   * 0.8.0 builds the explorer from features/dex_core.lua + dex_ui.lua. No
--     remote code or API dump is downloaded; the tree and property fallback work
--     offline. Dex++ 3.0 (local reference dex++/out.lua) informed the window
--     layout/interaction but is not executed by the build or tests.
--   * 0.8.1 hardens live refresh (self-GUI filtering, branch-local invalidation),
--     real EnumType resolution, full-fidelity editing, selection by Instance,
--     focused-editor/scroll preservation, per-type editability, row caps,
--     getproperties map/list handling, search fixes and malformed-handle isOpen.
--   * 0.8.2 fixes the live startup crash caused by Theme.stroke being a helper
--     function that overwrote the similarly named Color3 theme value.
--
-- Ownership rules (kept from 0.7.1):
--   * Never sweep generic names like "Window", "Context", "MainMenu" or "Intro".
--     A game GUI with one of those names must never be destroyed.
--   * The native window is a uniquely-named ScreenGui tagged with the
--     "ModMenuDexOwned" attribute. Cleanup destroys only the current handle and
--     GUIs carrying that exact attribute under Dex's candidate holders. The
--     attribute survives a crashed run, so the next open/close can adopt the
--     leftover without touching foreign GUIs.
--   * Loads are serialized with a generation counter: a superseded or
--     toggled-off load destroys only the GUI it created, and a new request waits
--     behind the in-flight one instead of stacking two explorers.
local S = ModMenu.Services
local Players = S.Players

local OWNER_ATTRIBUTE = "ModMenuDexOwned"

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Dex = ModMenu.Features.Dex or {}

local Dex = ModMenu.Features.Dex

local dexLoaded = false
local dexGen = 0
local loading = false
local pendingOpen = false
local currentHandle: any = nil
-- ScreenGuis created by the current run (native handle and any tagged helpers).
local trackedGuis: { [Instance]: boolean } = {}

local function candidateParents(): { Instance }
	local parents: { Instance } = {}
	if type(gethui) == "function" then
		local ok, ui = pcall(gethui)
		if ok and ui and typeof(ui) == "Instance" then
			table.insert(parents, ui)
		end
	end
	local okCore, coreGui = pcall(function()
		return game:GetService("CoreGui")
	end)
	if okCore and coreGui and typeof(coreGui) == "Instance" then
		table.insert(parents, coreGui)
	end
	local lp = Players.LocalPlayer
	if lp then
		local okPg, pg = pcall(function()
			return lp:FindFirstChild("PlayerGui")
		end)
		if okPg and pg then
			table.insert(parents, pg)
		end
	end
	return parents
end

local function isOwned(gui: Instance): boolean
	local ok, value = pcall(function()
		return gui:GetAttribute(OWNER_ATTRIBUTE)
	end)
	return ok and value == true
end

local function markOwned(gui: Instance)
	trackedGuis[gui] = true
	pcall(function()
		gui:SetAttribute(OWNER_ATTRIBUTE, true)
	end)
end

-- Adopt only GUIs carrying our attribute. This is intentionally not a name
-- check: a foreign "Window"/"MainMenu"/"SakuraDexExplorer" is never swept.
local function adoptTaggedGuis()
	for _, parent in candidateParents() do
		local ok, descendants = pcall(function()
			return parent:GetDescendants()
		end)
		if ok and descendants then
			for _, child in descendants do
				local okIsA, isScreenGui = pcall(function()
					return child:IsA("ScreenGui")
				end)
				if okIsA and isScreenGui and isOwned(child) then
					trackedGuis[child] = true
				end
			end
		end
	end
end

local function safeParent(instance: any): any
	if instance == nil then
		return nil
	end
	local ok, parent = pcall(function()
		return instance.Parent
	end)
	return if ok then parent else nil
end

local function handleGui(handle: any): any
	if type(handle) ~= "table" then
		return nil
	end
	local okGui, gui = pcall(function()
		return handle.Gui
	end)
	if okGui and gui ~= nil then
		return gui
	end
	-- Parent fallback: a partially-mocked/malformed handle may expose Root but
	-- not Gui. Walk up a bounded chain looking for the ScreenGui.
	local okRoot, root = pcall(function()
		return handle.Root
	end)
	if okRoot and root ~= nil then
		local current = root
		for _ = 1, 8 do
			local parent = safeParent(current)
			if parent == nil then
				break
			end
			local okIsa, isScreen = pcall(function()
				return parent:IsA("ScreenGui")
			end)
			if okIsa and isScreen then
				return parent
			end
			current = parent
		end
		return root
	end
	return nil
end

local function isMounted(instance: any): boolean
	if instance == nil then
		return false
	end
	local okParent, parent = pcall(function()
		return instance.Parent
	end)
	if okParent and parent ~= nil then
		return true
	end
	-- Some executors protect Parent reads; IsDescendantOf still answers whether
	-- the GUI is in the DataModel.
	local okDescendant, descendant = pcall(function()
		return instance:IsDescendantOf(game)
	end)
	return okDescendant and descendant == true
end

local function destroyHandle(handle: any)
	if type(handle) ~= "table" then
		return
	end
	local okDestroy, destroy = pcall(function()
		return handle.Destroy
	end)
	if okDestroy and type(destroy) == "function" then
		pcall(destroy, handle)
		return
	end
	local gui = handleGui(handle)
	if gui ~= nil then
		pcall(function()
			gui:Destroy()
		end)
	end
end

local function removeAllDexGuis()
	local all: { Instance } = {}
	for gui in trackedGuis do
		all[#all + 1] = gui
	end
	table.clear(trackedGuis)
	adoptTaggedGuis()
	for gui in trackedGuis do
		all[#all + 1] = gui
	end
	table.clear(trackedGuis)
	for _, gui in all do
		pcall(function()
			gui:Destroy()
		end)
	end
end

local clearDexToggle = function()
	local Actions = ModMenu.Actions
	if Actions and type(Actions.clearToggle) == "function" then
		pcall(Actions.clearToggle, "utility.dex")
	end
end

local function defaultBuilder(): any
	local ui = ModMenu.Features and ModMenu.Features.DexUI
	if not ui or type(ui.mount) ~= "function" then
		error("Dex UI module is not loaded")
	end
	return ui.mount({
		OnClose = function()
			-- The close button is a user action: turn the owning toggle off and
			-- tear down the window. clearToggle in close() syncs the widget.
			Dex.close()
			ModMenu.Notify("Dex Explorer", "Closed.")
		end,
	})
end

Dex.isOpen = function(): boolean
	adoptTaggedGuis()
	local gui = handleGui(currentHandle)
	if gui ~= nil and isMounted(gui) then
		return true
	end
	for trackedGui in trackedGuis do
		if isMounted(trackedGui) then
			return true
		end
	end
	return false
end

function Dex.close()
	pendingOpen = false
	dexGen += 1
	local handle = currentHandle
	currentHandle = nil
	destroyHandle(handle)
	removeAllDexGuis()
	dexLoaded = false
	clearDexToggle()
end

local requestLoad: () -> ()

requestLoad = function()
	if dexLoaded and Dex.isOpen() then
		return -- already running; avoid stacking a second copy
	end

	-- Supersede whatever is current or in flight, then drop every GUI it made.
	dexGen += 1
	local handle = currentHandle
	currentHandle = nil
	destroyHandle(handle)
	removeAllDexGuis()
	dexLoaded = false

	if loading then
		-- A load is already in flight: it sees the generation bump, cleans up
		-- its own GUI and re-runs this request once it finishes. Two loads never
		-- overlap, so a slow run cannot destroy the newer run's window.
		pendingOpen = true
		return
	end

	loading = true
	local gen = dexGen
	task.spawn(function()
		local builder = Dex._builder or defaultBuilder
		local ok, result = pcall(builder)
		if ok then
			currentHandle = result
			if type(result) == "table" and result.Gui then
				markOwned(result.Gui)
			end
			-- The default UI tags its root during mount. Adopt it explicitly so
			-- a builder that creates tagged helper GUIs is covered too.
			adoptTaggedGuis()
		end
		loading = false

		if gen ~= dexGen then
			-- Superseded (or toggled off) while the builder was running.
			if ok then
				currentHandle = nil
				destroyHandle(result)
			end
			removeAllDexGuis()
			dexLoaded = false
		elseif ok then
			dexLoaded = true
			ModMenu.Notify("Dex Explorer", "Opened.")
		else
			-- A failed build must not leave a half-created window or a lit
			-- toggle behind.
			if currentHandle then
				destroyHandle(currentHandle)
				currentHandle = nil
			end
			removeAllDexGuis()
			dexLoaded = false
			clearDexToggle()
			ModMenu.Notify("Dex Explorer", "Failed to load: " .. tostring(result))
		end

		if pendingOpen then
			pendingOpen = false
			requestLoad()
		end
	end)
end

Dex.open = function()
	requestLoad()
end

-- Toggle entry point: pass true to open, false to close.
Dex.toggle = function(state: boolean)
	if state then
		Dex.open()
	else
		Dex.close()
		ModMenu.Notify("Dex Explorer", "Closed.")
	end
end

-- Test/diagnostic hooks. `_builder` is intentionally explicit: tests replace
-- it with a fake handle; production never downloads or executes remote code.
Dex._builder = nil
Dex.getHandle = function(): any
	return currentHandle
end
Dex._trackedCount = function(): number
	adoptTaggedGuis()
	local count = 0
	for _ in trackedGuis do
		count += 1
	end
	return count
end

-- A crashed previous run may have left an attributed GUI behind. Re-executing
-- the menu is the natural cleanup point; this still only touches our tag.
pcall(removeAllDexGuis)
