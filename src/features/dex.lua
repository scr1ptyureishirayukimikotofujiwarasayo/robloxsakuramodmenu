--!strict
-- features/dex.luau
-- Toggleable Dex Explorer: loads the self-contained embedded build from the
-- repo on open and destroys the GUIs it created on close.
--
-- Ownership rules (0.7.1 hardening):
--   * Dex parents several top-level ScreenGuis to one holder: the "MainMenu"
--     launcher, the "Intro" splash (self-destructs ~1s after load), the
--     Explorer/Properties "Window" guis, an UNNAMED side-panel gui, plus
--     lazily-created helpers ("Context", "BrickColor", "ExplorerSelections").
--   * Names are far too generic to sweep globally ("Window", "Context" and
--     "MainMenu" are common game GUIs), so we never call FindFirstChild(name,
--     true) to find Dex GUIs.
--   * Instead we snapshot the ScreenGuis under Dex's candidate containers
--     immediately before loading, diff after the chunk ran, and adopt only the
--     new GUIs that are parented to the holder that produced the "MainMenu"/
--     "Intro" markers. Every adopted GUI is tagged with the
--     "ModMenuDexOwned" attribute; later helpers created under that same
--     holder are adopted through a ChildAdded listener.
--   * Cleanup destroys tracked GUIs plus any GUI carrying our ownership tag
--     (left by a crashed previous run). A game GUI that merely shares a name
--     is never touched.
local S = ModMenu.Services
local Players = S.Players

local DEX_URL = ModMenu.Config.repoBase .. "dex.lua"

-- The always-created markers are only used to DISCOVER the holder after a
-- load; they are never matched recursively for deletion.
local DEX_MARKERS = { "MainMenu", "Intro" }
local OWNER_ATTRIBUTE = "ModMenuDexOwned"

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Dex = {}

local dexLoaded = false
local dexGen = 0
local loading = false
local pendingOpen = false
-- ScreenGuis created by the current run (snapshot diff / holder ChildAdded).
local trackedGuis: { [Instance]: boolean } = {}
-- Holders that Dex itself parented GUIs to (gethui folder, CoreGui, PlayerGui).
local ownedHolders: { [Instance]: boolean } = {}
local holderConnections: { RBXScriptConnection } = {}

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

-- All ScreenGuis currently under the holders Dex can parent to.
local function collectScreenGuis(): { [Instance]: boolean }
	local set: { [Instance]: boolean } = {}
	for _, parent in candidateParents() do
		local ok, descendants = pcall(function() return parent:GetDescendants() end)
		if ok then
			for _, child in descendants do
				if child:IsA("ScreenGui") then
					set[child] = true
				end
			end
		end
	end
	return set
end

local function markOwned(gui: Instance)
	trackedGuis[gui] = true
	pcall(function()
		gui:SetAttribute(OWNER_ATTRIBUTE, true)
	end)
end

local function isOwned(gui: Instance): boolean
	if trackedGuis[gui] then
		return true
	end
	local ok, value = pcall(function()
		return gui:GetAttribute(OWNER_ATTRIBUTE)
	end)
	return ok and value == true
end

-- Adopt GUIs left behind by a previous run that crashed before it could clean
-- up. The attribute is our marker, so a foreign GUI with the same name is not
-- adopted.
local function adoptOwnedGuis()
	for _, parent in candidateParents() do
		local ok, descendants = pcall(function() return parent:GetDescendants() end)
		if ok then
			for _, child in descendants do
				if child:IsA("ScreenGui") and isOwned(child) then
					trackedGuis[child] = true
				end
			end
		end
	end
end

local function stopHolderTracking()
	for _, conn in holderConnections do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(holderConnections)
end

local function playerGui(): Instance?
	local lp = Players.LocalPlayer
	return lp and lp:FindFirstChild("PlayerGui")
end

local function watchHolder(holder: Instance)
	if ownedHolders[holder] then
		return
	end
	-- PlayerGui is shared with the game: never adopt GUIs that appear there
	-- after the load snapshot. The initial diff already owns Dex's GUIs when it
	-- falls back to PlayerGui; lazy helpers are left to Dex's own lifecycle.
	if holder == playerGui() then
		return
	end
	ownedHolders[holder] = true
	local ok, conn = pcall(function()
		return holder.ChildAdded:Connect(function(child: Instance)
			-- Dex creates its lazy helper GUIs after the load snapshot. Anything
			-- new under Dex's own holder belongs to that run.
			if not loading and not dexLoaded then
				return
			end
			if child:IsA("ScreenGui") then
				markOwned(child)
			end
		end)
	end)
	if ok and conn then
		table.insert(holderConnections, conn)
	end
end

-- Diff the holders' ScreenGuis around the load. The "MainMenu"/"Intro" markers
-- tell us which holder belongs to Dex; only new GUIs under THAT holder are
-- adopted, so unrelated GUIs that appear during the load are ignored.
local function trackNewGuis(before: { [Instance]: boolean }): { Instance }
	local after = collectScreenGuis()

	local holder: Instance? = nil
	for gui in after do
		if not before[gui] and (gui.Name == DEX_MARKERS[1] or gui.Name == DEX_MARKERS[2]) then
			holder = gui.Parent
			break
		end
	end

	local created: { Instance } = {}
	if holder == nil then
		return created
	end
	watchHolder(holder)
	for gui in after do
		if not before[gui] and gui.Parent == holder then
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

-- Tracked guis + attribute-adopted leftovers. No name sweep: only instances
-- this module created (or a previous Dex run tagged) are destroyed.
local function removeAllDexGuis()
	local all: { Instance } = {}
	for gui in trackedGuis do
		all[#all + 1] = gui
	end
	table.clear(trackedGuis)
	stopHolderTracking()
	table.clear(ownedHolders)
	adoptOwnedGuis()
	for gui in trackedGuis do
		all[#all + 1] = gui
	end
	table.clear(trackedGuis)
	removeGuis(all)
end

ModMenu.Features.Dex.isOpen = function(): boolean
	adoptOwnedGuis()
	for gui in trackedGuis do
		if gui.Parent ~= nil then
			return true
		end
	end
	return false
end

local function clearDexToggle()
	local Actions = ModMenu.Actions
	if Actions and type(Actions.clearToggle) == "function" then
		pcall(Actions.clearToggle, "utility.dex")
	end
end

ModMenu.Features.Dex.close = function()
	pendingOpen = false
	dexGen += 1
	removeAllDexGuis()
	dexLoaded = false
end

local requestLoad: () -> ()

requestLoad = function()
	if dexLoaded and ModMenu.Features.Dex.isOpen() then
		return -- already running; avoid stacking a second copy
	end

	-- Supersede whatever is current or in flight, then drop every gui it made.
	dexGen += 1
	removeAllDexGuis()
	dexLoaded = false

	if loading then
		-- A load is already in flight: it sees the generation bump, cleans up
		-- its own guis and re-runs this request once it finishes. Two loads
		-- never overlap, so a slow run cannot destroy the newer run's guis.
		pendingOpen = true
		return
	end

	loading = true
	local gen = dexGen
	task.spawn(function()
		local before = collectScreenGuis()
		local ok, err = pcall(function()
			local source = game:HttpGet(DEX_URL, true)
			local chunk = loadstring(source)
			if not chunk then
				error("failed to compile dex.lua")
			end
			chunk()
		end)
		local created = trackNewGuis(before)
		loading = false

		if gen ~= dexGen then
			-- Superseded (or toggled off) while the payload was still loading.
			removeGuis(created)
			dexLoaded = false
		elseif ok then
			dexLoaded = true
			ModMenu.Notify("Dex Explorer", "Opened.")
		else
			-- A failed load can leave the "Intro" splash on screen; remove
			-- everything this run created instead of stranding it.
			removeGuis(created)
			dexLoaded = false
			clearDexToggle()
			ModMenu.Notify("Dex Explorer", "Failed to load: " .. tostring(err))
		end

		if pendingOpen then
			pendingOpen = false
			requestLoad()
		end
	end)
end

ModMenu.Features.Dex.open = function()
	requestLoad()
end

-- Toggle entry point: pass true to open, false to close.
ModMenu.Features.Dex.toggle = function(state: boolean)
	if state then
		ModMenu.Features.Dex.open()
	else
		ModMenu.Features.Dex.close()
		ModMenu.Notify("Dex Explorer", "Closed.")
	end
end
