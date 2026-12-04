--!strict
-- init.luau
local C = ModMenu.UI.Components
local Panels = ModMenu.Menu.Panels
local T = ModMenu.Theme

-- ---------------------------------------------------------------------------
-- Dynamic list helpers (player dropdowns + waypoint management)
-- ---------------------------------------------------------------------------

local function collectPlayerNames(): { string }
	local names: { string } = {}
	for _, player in ModMenu.Services.Players:GetPlayers() do
		table.insert(names, player.Name)
	end
	table.sort(names)
	if #names == 0 then
		names = { "(none)" }
	end
	return names
end

local function firstOtherPlayerName(): string?
	local localPlayer = ModMenu.Services.Players.LocalPlayer
	for _, player in ModMenu.Services.Players:GetPlayers() do
		if player ~= localPlayer then
			return player.Name
		end
	end
	return nil
end

local function ensureSelection(id: string, names: { string })
	if #names == 0 then
		return
	end
	local current = ModMenu.Actions.getString(id)
	local valid = false
	for _, name in names do
		if name == current then
			valid = true
			break
		end
	end
	if not valid then
		ModMenu.Actions.setString(id, names[1], { save = false, apply = false })
	end
end

local function refreshPlayerDropdowns()
	local names = collectPlayerNames()
	for _, id in { "character.viewTarget", "utility.playerInfoTarget", "player.target" } do
		local dropdown = ModMenu.UI.dropdowns and ModMenu.UI.dropdowns[id]
		if dropdown then
			dropdown.refresh(names)
			ensureSelection(id, names)
		end
	end
end
ModMenu.UI.refreshPlayerDropdowns = refreshPlayerDropdowns

local function refreshWaypointDropdown()
	local names = ModMenu.Features.Waypoints.names()
	if #names == 0 then
		names = { "(none)" }
	end
	local dropdown = ModMenu.UI.dropdowns and ModMenu.UI.dropdowns["waypoints.target"]
	if dropdown then
		dropdown.refresh(names)
		ensureSelection("waypoints.target", names)
	end
end
ModMenu.UI.refreshWaypointDropdown = refreshWaypointDropdown
ModMenu.Features.Waypoints.onChanged = refreshWaypointDropdown

-- Shared by the Home shortcut and the Visual tab entry: both use the id
-- "visual.fullbright", so they must register the SAME callback (Actions keeps
-- one copy per distinct callback for an id).
local function applyFullbright(v: boolean)
	ModMenu.Features.Visual.fullbright(v)
end

-- Home
do
	local p = Panels.home
	C.section(p, "About")
	local info = Instance.new("TextLabel")
	info.Size = UDim2.new(1, -8, 0, 46)
	info.BackgroundTransparency = 1
	info.TextWrapped = true
	info.TextColor3 = T.text
	info.Font = T.font
	info.TextSize = 13
	info.Text = "Executor client mod menu. Features are local to your client unless the game exposes server remotes. Use responsibly."
	info.Parent = p
	T.textStroke(info, 0.65)
	C.section(p, "Quick Actions")
	C.button(p, "Copy Position", function() ModMenu.Features.Teleport.copyPosition() end)
	C.toggle(p, "visual.fullbright", "Fullbright", false, applyFullbright)
end

-- Player
do
	local p = Panels.player
	C.section(p, "Movement Stats")
	C.slider(p, "player.walkspeed", "WalkSpeed", 0, 200, 16, function(v) ModMenu.Features.Movement.setWalkSpeed(v) end)
	C.slider(p, "player.jumppower", "JumpPower", 0, 200, 50, function(v) ModMenu.Features.Movement.setJumpPower(v) end)
	C.slider(p, "player.gravity", "Gravity", 0, 300, 196.2, function(v) ModMenu.Features.Movement.setGravity(v) end)
	C.section(p, "Waypoints (this PlaceId)")
	C.button(p, "Save Waypoint (type a name)", function()
		ModMenu.Palette.openWith("savewp ")
	end)
	local waypointNames = ModMenu.Features.Waypoints.names()
	if #waypointNames == 0 then
		waypointNames = { "(none)" }
	end
	C.dropdown(p, "waypoints.target", "Waypoint", waypointNames, waypointNames[1])
	C.button(p, "Teleport to Waypoint", function()
		local target = ModMenu.Actions.getString("waypoints.target")
		if not target or target == "(none)" then
			ModMenu.Notify("Waypoint", "No waypoints saved for this place")
			return
		end
		local ok, message = ModMenu.Features.Waypoints.goto_(target)
		ModMenu.Notify("Waypoint", message)
	end)
	C.button(p, "Delete Waypoint", function()
		local target = ModMenu.Actions.getString("waypoints.target")
		if not target or target == "(none)" then
			ModMenu.Notify("Waypoint", "No waypoints saved for this place")
			return
		end
		local ok, message = ModMenu.Features.Waypoints.remove(target)
		ModMenu.Notify("Waypoint", message)
	end)
	C.button(p, "Clear Waypoints", function()
		local ok, message = ModMenu.Features.Waypoints.clear()
		ModMenu.Notify("Waypoint", message)
	end)
	C.toggle(p, "waypoints.markers", "Show Waypoint Markers", false, function(v)
		ModMenu.Features.Waypoints.setMarkers(v)
	end)
	C.section(p, "Players")
	local playerNames = collectPlayerNames()
	local playerInitial = firstOtherPlayerName() or playerNames[1]
	C.dropdown(p, "player.target", "Player", playerNames, playerInitial)
	C.button(p, "Teleport to Player", function()
		local target = ModMenu.Actions.getString("player.target")
		local ok, message = ModMenu.Features.PlayerUtil.teleportTo(target)
		ModMenu.Notify("Teleport", message)
	end)
	C.button(p, "Spectate / View", function()
		local target = ModMenu.Actions.getString("player.target")
		local ok, message = ModMenu.Features.PlayerUtil.view(target)
		ModMenu.Notify("View", message)
	end)
	C.button(p, "Follow Player", function()
		local target = ModMenu.Actions.getString("player.target")
		local ok, message = ModMenu.Features.PlayerUtil.follow(target)
		ModMenu.Notify("Follow", message)
	end)
	C.button(p, "Unfollow / Restore Camera", function()
		local ok, message = ModMenu.Features.PlayerUtil.unfollow(true)
		ModMenu.Notify("Follow", message)
	end)
	C.button(p, "Copy Player Position", function()
		local target = ModMenu.Actions.getString("player.target")
		local ok, message = ModMenu.Features.PlayerUtil.copyPosition(target)
		ModMenu.Notify("Player Position", message)
	end)
	C.button(p, "Player Info", function()
		local target = ModMenu.Actions.getString("player.target")
		local ok, message = ModMenu.Features.PlayerUtil.info(target)
		ModMenu.Notify("Player Info", message, 6)
	end)
	C.button(p, "List Players", function()
		ModMenu.Palette.runCommand("players")
	end)
end

-- Movement
do
	local p = Panels.movement
	C.toggle(p, "movement.fly", "Fly", false, function(v) ModMenu.Features.Movement.fly(v) end)
	C.slider(p, "movement.flySpeed", "Fly Speed", 10, 250, 60, function(v) ModMenu.State.numbers["movement.flySpeed"] = v end)
	C.toggle(p, "movement.noclip", "Noclip", false, function(v) ModMenu.Features.Movement.noclip(v) end)
	C.toggle(p, "movement.float", "Float Platform", false, function(v) ModMenu.Features.Movement.float(v) end)
end

-- Visual
do
	local p = Panels.visual
	C.toggle(p, "visual.esp", "Player ESP (Highlight + Labels)", false, function(v) ModMenu.Features.Visual.esp(v) end)
	C.toggle(p, "visual.espTeamCheck", "ESP Team Check", false, function() ModMenu.Features.Visual.refreshESP() end)
	C.toggle(p, "visual.espOutline", "ESP Outline", true, function() ModMenu.Features.Visual.refreshESP() end)
	C.toggle(p, "visual.espNames", "ESP Names", true, function() ModMenu.Features.Visual.refreshESP() end)
	C.toggle(p, "visual.espHealth", "ESP Health", true, function() ModMenu.Features.Visual.refreshESP() end)
	C.toggle(p, "visual.espDistance", "ESP Distance Label", true, function() ModMenu.Features.Visual.refreshESP() end)
	C.slider(p, "visual.espMaxDistance", "ESP Max Distance (0 = all)", 0, 5000, 0, function() ModMenu.Features.Visual.refreshESP() end)
	C.slider(p, "visual.espFillTransparency", "ESP Fill Transparency", 0, 1, 0.5, function() ModMenu.Features.Visual.refreshESP() end)
	C.toggle(p, "visual.fullbright", "Fullbright", false, applyFullbright)
	C.toggle(p, "visual.removeFog", "Remove Fog", false, function(v) ModMenu.Features.Visual.removeFog(v) end)
	C.slider(p, "visual.fov", "Field of View", 40, 120, 70, function(v) ModMenu.Features.Visual.setFOV(v) end)
	C.slider(p, "visual.clock", "Clock Time", 0, 24, 14, function(v) ModMenu.Features.Visual.setClockTime(v) end)
end

-- World
do
	local p = Panels.world
	C.section(p, "Graphics")
	C.toggle(p, "world.antiLag", "Anti-Lag / Low Graphics", false, function(v) ModMenu.Features.World.antiLag(v) end)
	C.section(p, "Anti-Idle")
	C.toggle(p, "qol.antiIdle", "Anti-Idle (VirtualUser)", false, function(v) ModMenu.Features.QoL.antiIdle(v) end)
	C.slider(p, "qol.antiIdleInterval", "Anti-Idle Interval (s)", 5, 300, 60)
	C.section(p, "Server")
	C.button(p, "Show Server Info", function() ModMenu.Palette.runCommand("serverinfo") end)
	C.button(p, "Copy JobId", function() ModMenu.Palette.runCommand("copyjobid") end)
	C.button(p, "Join JobId...", function() ModMenu.Palette.openWith("joinserver ") end)
	C.button(p, "Server Hop (new server)", function() ModMenu.Palette.runCommand("hop") end)
	C.button(p, "Rejoin", function() ModMenu.Features.Teleport.rejoin() end)
end

-- Teleport
do
	local p = Panels.teleport
	C.button(p, "Teleport to Spawn", function() ModMenu.Features.Teleport.toSpawn() end)
	C.button(p, "Copy Position", function() ModMenu.Features.Teleport.copyPosition() end)
	C.section(p, "Players")
	C.button(p, "Teleport to Player...", function() ModMenu.Palette.openWith("tp ") end)
	C.button(p, "Follow Player...", function() ModMenu.Palette.openWith("follow ") end)
	C.button(p, "Unfollow", function() ModMenu.Features.PlayerUtil.unfollow(true) end)
	C.section(p, "Waypoints")
	C.button(p, "List Waypoints", function() ModMenu.Palette.runCommand("waypoints") end)
	C.button(p, "Save Waypoint...", function() ModMenu.Palette.openWith("savewp ") end)
	C.button(p, "Teleport to Waypoint...", function() ModMenu.Palette.openWith("tpwp ") end)
	C.button(p, "Rejoin Server", function() ModMenu.Features.Teleport.rejoin() end)
end

-- Character
do
	local p = Panels.character
	C.section(p, "Body")
	C.slider(p, "character.hipHeight", "Hip Height", 0, 10, 2, function(v) ModMenu.Features.Movement.setHipHeight(v) end)
	C.toggle(p, "character.platformStand", "Platform Stand", false, function(v) ModMenu.Features.Character.platformStand(v) end)
	C.toggle(p, "character.invisible", "Invisible", false, function(v) ModMenu.Features.Character.invisible(v) end)
	C.toggle(p, "character.nolimbs", "No Limbs", false, function(v) ModMenu.Features.Character.setLimbs("all", v) end)
	C.toggle(p, "character.noarms", "No Arms", false, function(v) ModMenu.Features.Character.setLimbs("arms", v) end)
	C.toggle(p, "character.nolegs", "No Legs", false, function(v) ModMenu.Features.Character.setLimbs("legs", v) end)
	C.toggle(p, "character.blockHats", "Block Hats", false, function(v) ModMenu.Features.Character.blockHats(v) end)
	C.section(p, "Camera")
	local players = collectPlayerNames()
	C.dropdown(p, "character.viewTarget", "View Player", players, firstOtherPlayerName() or players[1], function(v)
		ModMenu.Features.PlayerUtil.view(v)
	end)
	C.button(p, "Unview", function() ModMenu.Features.PlayerUtil.unview() end)
	C.button(p, "Follow Selected", function()
		ModMenu.Features.PlayerUtil.follow(ModMenu.Actions.getString("character.viewTarget"))
	end)
	C.button(p, "Unfollow", function() ModMenu.Features.PlayerUtil.unfollow(true) end)
	C.button(p, "Reset Movement", function() ModMenu.Features.Movement.resetMovement() end)
end

-- Protection
do
	local p = Panels.protection
	C.section(p, "Anti-Fling")
	C.toggle(p, "protection.antiFling", "Anti-Fling", false, function(v) ModMenu.Features.Protection.antiFling(v) end)
	C.slider(p, "protection.flingThreshold", "Fling Velocity", 50, 5000, 400)
	C.section(p, "Anti-Teleport")
	C.toggle(p, "protection.antiTeleport", "Anti-Teleport", false, function(v) ModMenu.Features.Protection.antiTeleport(v) end)
	C.slider(p, "protection.tpMaxStuds", "Max Studs Per Frame", 5, 500, 50)
	C.section(p, "Player Guard (AFK)")
	C.toggle(p, "protection.playerGuard", "Protect While AFK", false, function(v) ModMenu.Features.Protection.playerGuard(v) end)
	C.slider(p, "protection.guardAfk", "AFK After (s)", 5, 300, 60)
	C.slider(p, "protection.guardRadius", "Detect Range (studs)", 5, 200, 30)
	C.slider(p, "protection.guardEscape", "Escape Distance (studs)", 25, 1000, 150)
	C.dropdown(p, "protection.guardMode", "Trigger", { "AFK Only", "Always" }, "AFK Only")
	C.button(p, "Test: Escape Nearest Player", function() ModMenu.Features.Protection.guardTest() end)
end

-- Utility
do
	local p = Panels.utility
	C.section(p, "Scripts & Explorer")
	C.toggle(p, "utility.dex", "Dex Explorer", false, function(v) ModMenu.Features.Dex.toggle(v) end)
	C.toggle(p, "utility.reviz", "SakuraVibes999's Reviz Admin", false, function(v) ModMenu.Features.Reviz.toggle(v) end)
	C.toggle(p, "utility.shattervast", "Grac3Haz3Lion's ShatterVast Admin", false, function(v) ModMenu.Features.Shattervast.toggle(v) end)
	C.section(p, "Movement Tools")
	C.toggle(p, "utility.clickTP", "Click Teleport", false, function(v) ModMenu.Features.Movement.clickTeleport(v) end)
	C.button(p, "Save Position", function() ModMenu.Features.Movement.savePosition() end)
	C.button(p, "Load Position", function() ModMenu.Features.Movement.loadPosition() end)
	C.section(p, "World Tools")
	C.slider(p, "utility.workspaceVisibility", "Workspace Visibility", 0, 1, 1, function(v) ModMenu.Features.Utility.workspaceVisibility(v) end)
	C.button(p, "Restore Workspace", function() ModMenu.Features.Utility.restoreWorkspaceVisibility() end)
	C.toggle(p, "utility.clickDelete", "Click Delete (Reversible)", false, function(v) ModMenu.Features.Utility.clickDelete(v) end)
	C.toggle(p, "utility.lockWorkspace", "Lock Workspace", false, function(v) ModMenu.Features.Utility.lockWorkspace(v) end)
	C.toggle(p, "utility.toolGrabber", "Tool Grabber", false, function(v) ModMenu.Features.Utility.toolGrabber(v) end)
	C.toggle(p, "utility.reach", "Tool Reach", false, function(v) ModMenu.Features.Utility.reach(v) end)
	C.section(p, "Interactions")
	C.toggle(p, "interaction.clickDetectors", "Auto Click Detectors", false, function(v) ModMenu.Features.Interaction.clickDetectorLoop(v) end)
	C.toggle(p, "interaction.touch", "Auto Touch Parts", false, function(v) ModMenu.Features.Interaction.touchInterestLoop(v) end)
	C.slider(p, "interaction.interval", "Fire Interval (s)", 0.05, 10, 1)
	C.section(p, "Diagnostics")
	C.button(p, "FE Check", function() ModMenu.Features.Utility.feCheck() end)
	local players = collectPlayerNames()
	C.dropdown(p, "utility.playerInfoTarget", "Player Info Target", players, firstOtherPlayerName() or players[1], function(v)
		local ok, message = ModMenu.Features.PlayerUtil.info(v)
		ModMenu.Notify("Player Info", message, 6)
	end)
end

-- Settings
do
	local p = Panels.settings
	C.section(p, "Menu")
	local keys = {}
	for _, k in Enum.KeyCode:GetEnumItems() do
		table.insert(keys, k.Name)
	end
	C.dropdown(p, "settings.openKey", "Open Key", keys, ModMenu.State.getOpenKeyName(), function(v)
		local k = Enum.KeyCode[v]
		if k then
			-- Canonical setter keeps State.settings.openKey and
			-- State.strings["settings.openKey"] identical.
			if type(ModMenu.State.setOpenKey) == "function" then
				ModMenu.State.setOpenKey(k)
			else
				ModMenu.State.settings.openKey = k
				ModMenu.State.strings["settings.openKey"] = k.Name
			end
			-- A binding on the new open key would fire at the same time as the
			-- menu; restore() drops reserved-key bindings and re-persists.
			if ModMenu.Keybinds then
				ModMenu.Keybinds.restore()
			end
			pcall(ModMenu.Config.save)
			ModMenu.Notify("Settings", "Open key set to " .. v)
		end
	end)
	C.toggle(p, "misc.hideGuis", "Hide Other GUIs", false, function(v) ModMenu.Features.Misc.hideAllGuis(v) end)
	C.section(p, "Background")
	C.toggle(p, "settings.backgroundImage", "Background Image", true, function()
		ModMenu.Menu.applyBackground()
	end)
	C.slider(p, "settings.bgBrightness", "Background Brightness", 0, 255, 80, function()
		ModMenu.Menu.applyBackground()
	end)
	C.section(p, "Commands")
	local commandNote = Instance.new("TextLabel")
	commandNote.Size = UDim2.new(1, -8, 0, 54)
	commandNote.BackgroundTransparency = 1
	commandNote.TextWrapped = true
	commandNote.TextColor3 = T.textSecondary
	commandNote.Font = T.font
	commandNote.TextSize = 12
	commandNote.Text = "Ctrl+K opens the palette (or the >_ button). Type 'cmds' for every command, 'help <command>' for details, and 'bind <key> <command>' for persistent keybinds."
	commandNote.Parent = p
	T.textStroke(commandNote, 0.7)
	C.button(p, "Open Command Palette", function()
		ModMenu.Palette.open()
	end)
	C.button(p, "List Commands", function()
		ModMenu.Palette.runCommand("cmds")
	end)
	C.button(p, "List Keybinds", function()
		ModMenu.Palette.runCommand("binds")
	end)
	C.section(p, "Persistence")
	C.toggle(p, "settings.autoSave", "Auto-Save", ModMenu.State.settings.autoSave, function(v)
		ModMenu.State.settings.autoSave = v
		pcall(ModMenu.Config.save, true) -- the flag itself must persist
	end)
	C.toggle(p, "settings.rememberToggles", "Remember Toggles on Load", ModMenu.State.settings.rememberToggles, function(v)
		ModMenu.State.settings.rememberToggles = v
		pcall(ModMenu.Config.save, true)
	end)
	C.button(p, "Save Now", function()
		pcall(ModMenu.Config.save, true)
		ModMenu.Notify("Settings", "Saved")
	end)
	-- Turn every feature toggle off (runs each off-handler so the effect is
	-- reverted) and bring the toggle widgets back in sync with the state.
	local function setFeatureTogglesOff()
		return ModMenu.Actions.resetToggles({ save = false })
	end
	C.button(p, "Reset Toggles Now", function()
		setFeatureTogglesOff()
		pcall(ModMenu.Config.save)
		ModMenu.Notify("Settings", "All feature toggles turned off")
	end)
	C.button(p, "Wipe Saved Config", function()
		-- Wiping clears the in-memory toggle table, so any feature that was
		-- running has to be stopped first -- otherwise it keeps running with
		-- no toggle left to turn it off.
		setFeatureTogglesOff()
		-- Restore movement/gravity/FOV/lighting/workspace visibility and the
		-- follow camera, then clear their snapshots/touched flags.
		ModMenu.Actions.restoreEffects()
		local ok, err = ModMenu.Config.wipe()
		if not ok then
			ModMenu.Notify("Settings", "Wipe failed: " .. tostring(err))
		end
		-- Config.wipe() reseeded the defaults in memory; bring every widget
		-- (toggles, sliders, dropdowns) back in sync with the new state.
		ModMenu.Actions.syncAll()
		local keyset = ModMenu.UI.dropdownSet["settings.openKey"]
		if keyset then
			pcall(keyset, ModMenu.State.getOpenKeyName())
		end
		refreshPlayerDropdowns()
		refreshWaypointDropdown()
		ModMenu.Menu.applyBackground()
		ModMenu.Notify("Settings", if ok then "Config wiped and reset." else "Config reset (file not removed).")
	end)
end

-- Keep the player/waypoint lists current as players join/leave and waypoints
-- change. refreshPlayerDropdowns is exposed for the wipe command's UI re-sync.
do
	table.insert(ModMenu.State.getConnections("menu"), ModMenu.Services.Players.PlayerAdded:Connect(refreshPlayerDropdowns))
	-- PlayerRemoving fires while the leaving player can still be observed by
	-- GetPlayers(); defer so the dropdown is rebuilt from the post-removal list.
	table.insert(ModMenu.State.getConnections("menu"), ModMenu.Services.Players.PlayerRemoving:Connect(function()
		task.defer(refreshPlayerDropdowns)
	end))
	refreshPlayerDropdowns()
	refreshWaypointDropdown()
end

-- Single explicit restore point. Widgets no longer run their feature while
-- being built, so re-apply the toggles loaded from config once, after the whole
-- UI exists -- and only when the user opted in. Preferences ("settings.") are
-- skipped: they are read live, never "enabled".
ModMenu.Actions.applySaved()

-- Re-apply sliders the user actually set (persisted via config). Untouched
-- defaults are skipped so load does not fire every feature on its own.
ModMenu.Actions.applySavedNumbers()

ModMenu.Menu.applyZOrder()
ModMenu.Notify(
	"Mod Menu",
	"Loaded. Press " .. ModMenu.State.settings.openKey.Name .. " to open; Ctrl+K for commands."
)
-- init complete
