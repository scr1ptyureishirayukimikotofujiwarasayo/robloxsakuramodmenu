--!strict
-- features/commandset.luau
-- Registers every menu feature with the command registry, including familiar
-- Infinite Yield style aliases. Handlers reuse the same feature functions and
-- Actions state hub the widgets use, so a command and a click stay in sync.
--
-- No handler evaluates Lua; each one resolves a specific feature function.

local F = ModMenu.Features
local A = ModMenu.Actions
local C = ModMenu.Commands
local S = ModMenu.Services

-- Robust partial-name resolution: exact Name/DisplayName first, then a unique
-- prefix/substring. Ambiguous queries return an error listing the candidates
-- instead of silently picking the first player.
local function findPlayer(query: string?): (Player?, string?)
	return ModMenu.Players.resolve(query, S.Players:GetPlayers(), S.Players.LocalPlayer)
end

local function rootPart(): BasePart?
	local lp = S.Players.LocalPlayer
	local char = lp and lp.Character
	return if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

-- Same bypass window the menu's own teleports use, so Anti-Teleport never
-- reverts a command teleport.
local function bypass(seconds: number?)
	local protection = F.Protection
	if protection and type(protection.bypass) == "function" then
		pcall(protection.bypass, seconds or 1)
	end
end

local function teleportTo(position: Vector3, what: string): (boolean, string)
	local root = rootPart()
	if not root then
		return false, "No character to teleport"
	end
	bypass(1)
	root.CFrame = CFrame.new(position)
	return true, "Teleported to " .. what
end

local function regToggle(name: string, id: string, label: string, description: string, aliases: { string }?, group: string?)
	C.register({
		name = name,
		aliases = aliases or {},
		group = group or "Features",
		description = description,
		usage = name .. " [on|off]",
		args = { { name = "state", type = "boolean", required = false, default = true } },
		run = function(ctx: any): (boolean, string)
			local value = ctx.args.state ~= false
			A.setToggle(id, value)
			-- Some features disable themselves when the executor lacks a
			-- capability (anti-idle, click/touch loops). Report the real state
			-- instead of claiming ON after it switched itself back off.
			if A.getToggle(id) ~= value then
				return false, string.format("%s could not be enabled (see notification)", label)
			end
			return true, string.format("%s %s", label, if value then "ON" else "OFF")
		end,
	})
end

local function regNumber(name: string, id: string, label: string, description: string, min: number, max: number, aliases: { string }?, group: string?)
	C.register({
		name = name,
		aliases = aliases or {},
		group = group or "Features",
		description = description,
		usage = string.format("%s <%g-%g>", name, min, max),
		args = { { name = "value", type = "number", required = true, min = min, max = max } },
		run = function(ctx: any): (boolean, string)
			local ok, value = A.setNumber(id, ctx.args.value)
			if not ok then
				return false, "Invalid value for " .. label
			end
			return true, string.format("%s = %g", label, value)
		end,
	})
end

-- ---------------------------------------------------------------------------
-- Movement
-- ---------------------------------------------------------------------------

regToggle("fly", "movement.fly", "Fly", "Camera-relative flight (WASD, Space/Shift for altitude).", { "flight" }, "Movement")
regToggle("noclip", "movement.noclip", "Noclip", "Disable collision on your character parts.", { "clip" }, "Movement")
regToggle("float", "movement.float", "Float Platform", "Hover in place with a BodyPosition.", { "floatplatform" }, "Movement")
regToggle("clicktp", "utility.clickTP", "Click Teleport", "Teleport to the part under your cursor on click.", { "clickteleport" }, "Movement")
regNumber("speed", "player.walkspeed", "WalkSpeed", "Set your Humanoid WalkSpeed.", 0, 200, { "ws", "walkspeed" }, "Movement")
regNumber("jump", "player.jumppower", "JumpPower", "Set your Humanoid JumpPower (forces power mode).", 0, 200, { "jp", "jumppower" }, "Movement")
regNumber("gravity", "player.gravity", "Gravity", "Set Workspace.Gravity.", 0, 300, { "grav" }, "Movement")
regNumber("hipheight", "character.hipHeight", "HipHeight", "Set your Humanoid HipHeight.", 0, 10, { "hh" }, "Movement")
regNumber("flyspeed", "movement.flySpeed", "Fly Speed", "Set the Fly velocity.", 10, 250, { "fs" }, "Movement")

C.register({
	name = "resetmovement",
	aliases = { "rm", "resetmove" },
	group = "Movement",
	description = "Restore WalkSpeed/JumpPower/HipHeight/Gravity and clear touched sliders.",
	usage = "resetmovement",
	run = function(): (boolean, string)
		F.Movement.resetMovement()
		return true, "Movement restored"
	end,
})

-- ---------------------------------------------------------------------------
-- Visual / World
-- ---------------------------------------------------------------------------

regToggle("fullbright", "visual.fullbright", "Fullbright", "Brightness 2, shadows off, clear fog.", { "fb" }, "Visual")
regToggle("fog", "visual.removeFog", "Remove Fog", "Remove distance fog (Lighting state is shared with Fullbright/Anti-Lag).", { "removefog", "rf" }, "Visual")
regToggle("esp", "visual.esp", "Player ESP", "Highlight other players.", { "highlights" }, "Visual")
regToggle("espoutline", "visual.espOutline", "ESP Outline", "Draw the ESP outline (off keeps only the fill).", {}, "Visual")
regToggle("espteam", "visual.espTeamCheck", "ESP Team Check", "Hide ESP for players on your own team.", { "teamcheck" }, "Visual")
regToggle("espnames", "visual.espNames", "ESP Names", "Show player names above ESP targets.", { "espname" }, "Visual")
regToggle("esphealth", "visual.espHealth", "ESP Health", "Show target health above ESP targets.", {}, "Visual")
regToggle("espdistlabel", "visual.espDistance", "ESP Distance Label", "Show distance in studs above ESP targets.", { "esplabeldistance" }, "Visual")
regNumber("espdist", "visual.espMaxDistance", "ESP Max Distance", "Only draw ESP within this distance (0 = unlimited).", 0, 5000, { "espdistance", "espdrawdistance" }, "Visual")
regNumber("espfill", "visual.espFillTransparency", "ESP Fill Transparency", "Highlight fill transparency (0 = solid, 1 = invisible).", 0, 1, { "espfilltransparency" }, "Visual")
regNumber("fov", "visual.fov", "Field of View", "Set the camera FieldOfView.", 40, 120, { "fieldofview" }, "Visual")
regNumber("clocktime", "visual.clock", "Clock Time", "Set Lighting.ClockTime (Fullbright overrides while on).", 0, 24, { "clock" }, "Visual")
regToggle("antilag", "world.antiLag", "Anti-Lag", "Drop rendering quality and share the clear-fog Lighting state.", { "lowgraphics", "lag" }, "World")
regToggle("antiidle", "qol.antiIdle", "Anti-Idle", "Send periodic VirtualUser activity so the server idle kick never fires.", { "idle" }, "World")
regNumber("antiidleinterval", "qol.antiIdleInterval", "Anti-Idle Interval", "Seconds between anti-idle activity pulses.", 5, 300, { "idleinterval" }, "World")

C.register({
	name = "rejoin",
	aliases = { "rj" },
	group = "World",
	description = "Rejoin the current server (queues the loader when the executor supports it).",
	usage = "rejoin",
	run = function(): (boolean, string)
		return F.Teleport.rejoin()
	end,
})

C.register({
	name = "jobid",
	aliases = { "serverid", "getjobid" },
	group = "World",
	description = "Show the current server JobId.",
	usage = "jobid",
	run = function(): (boolean, string)
		return F.QoL.jobId()
	end,
})

C.register({
	name = "serverinfo",
	aliases = { "server" },
	group = "World",
	description = "Show PlaceId, JobId, place version and player count.",
	usage = "serverinfo",
	run = function(): (boolean, string)
		return F.QoL.serverInfo()
	end,
})

C.register({
	name = "copyjobid",
	aliases = { "copyserverid", "copyjob" },
	group = "World",
	description = "Copy the current JobId to the clipboard.",
	usage = "copyjobid",
	run = function(): (boolean, string)
		return F.QoL.copyJobId()
	end,
})

C.register({
	name = "joinserver",
	aliases = { "joinjobid", "join" },
	group = "World",
	description = "Join a specific server JobId using TeleportService.",
	usage = "joinserver <jobId>",
	args = { { name = "jobId", type = "string", required = true } },
	run = function(ctx: any): (boolean, string)
		return F.QoL.joinJobId(ctx.args.jobId)
	end,
})

C.register({
	name = "hop",
	aliases = { "serverhop" },
	group = "World",
	description = "Ask Roblox for a fresh server of this place (no low-player filtering).",
	usage = "hop",
	run = function(): (boolean, string)
		return F.QoL.serverHop()
	end,
})

-- ---------------------------------------------------------------------------
-- Character
-- ---------------------------------------------------------------------------

regToggle("invisible", "character.invisible", "Invisible", "Hide every character part plus name/health display.", { "invis" }, "Character")
regToggle("platformstand", "character.platformStand", "Platform Stand", "Set Humanoid.PlatformStand.", { "pstand" }, "Character")
regToggle("nolimbs", "character.nolimbs", "No Limbs", "Hide all limbs without breaking Motor6Ds.", {}, "Character")
regToggle("noarms", "character.noarms", "No Arms", "Hide arm parts.", {}, "Character")
regToggle("nolegs", "character.nolegs", "No Legs", "Hide leg parts.", {}, "Character")
regToggle("blockhats", "character.blockHats", "Block Hats", "Hide accessories (classic meshes and modern MeshParts).", { "hats" }, "Character")

C.register({
	name = "view",
	aliases = { "spectate" },
	group = "Character",
	description = "Point the camera at another player (partial names allowed).",
	usage = "view <player>",
	args = { { name = "player", type = "rest", required = true } },
	run = function(ctx: any): (boolean, string)
		return F.PlayerUtil.view(ctx.args.player)
	end,
})

C.register({
	name = "unview",
	aliases = { "stopspectate" },
	group = "Character",
	description = "Return the camera to your own character.",
	usage = "unview",
	run = function(): (boolean, string)
		return F.PlayerUtil.unview()
	end,
})

C.register({
	name = "follow",
	aliases = { "track" },
	group = "Character",
	description = "Follow a player with the camera; stops when they leave or you unfollow.",
	usage = "follow <player>",
	args = { { name = "player", type = "rest", required = true } },
	run = function(ctx: any): (boolean, string)
		return F.PlayerUtil.follow(ctx.args.player)
	end,
})

C.register({
	name = "unfollow",
	aliases = { "nofollow", "stopfollow" },
	group = "Character",
	description = "Stop following and restore your own camera.",
	usage = "unfollow",
	run = function(): (boolean, string)
		return F.PlayerUtil.unfollow(true)
	end,
})

-- ---------------------------------------------------------------------------
-- Protection
-- ---------------------------------------------------------------------------

regToggle("antifling", "protection.antiFling", "Anti-Fling", "Zero runaway velocity and snap back to the last safe pose.", { "afl" }, "Protection")
regToggle("antiteleport", "protection.antiTeleport", "Anti-Teleport", "Revert single-frame moves larger than the threshold.", { "atl" }, "Protection")
regToggle("playerguard", "protection.playerGuard", "Player Guard", "Escape nearby players while AFK (raycast-validated destinations).", { "guard" }, "Protection")
regNumber("flingthreshold", "protection.flingThreshold", "Fling Threshold", "Linear velocity above this is treated as a fling.", 50, 5000, { "flingthresh" }, "Protection")
regNumber("tpmax", "protection.tpMaxStuds", "Teleport Threshold", "Max studs moved per frame before Anti-Teleport reverts.", 5, 500, { "teleportmax" }, "Protection")
regNumber("guardafk", "protection.guardAfk", "Guard AFK Time", "Seconds without input before Player Guard treats you as AFK.", 5, 300, {}, "Protection")
regNumber("guardradius", "protection.guardRadius", "Guard Radius", "Player Guard detection range in studs.", 5, 200, {}, "Protection")
regNumber("guardescape", "protection.guardEscape", "Guard Escape Distance", "Player Guard escape distance in studs.", 25, 1000, {}, "Protection")

C.register({
	name = "guardmode",
	group = "Protection",
	description = "Set Player Guard's trigger (AFK Only or Always).",
	usage = "guardmode <AFK Only|Always>",
	args = { { name = "mode", type = "choice", required = true, choices = { "AFK Only", "Always" } } },
	run = function(ctx: any): (boolean, string)
		local ok, value = A.setString("protection.guardMode", ctx.args.mode)
		if not ok then
			return false, tostring(value)
		end
		return true, "Player Guard trigger: " .. value
	end,
})

C.register({
	name = "guardtest",
	group = "Protection",
	description = "Run one Player Guard escape toward the nearest player.",
	usage = "guardtest",
	run = function(): (boolean, string)
		F.Protection.guardTest()
		return true, "Guard test triggered"
	end,
})

-- ---------------------------------------------------------------------------
-- Teleport
-- ---------------------------------------------------------------------------

C.register({
	name = "spawn",
	aliases = { "tpspawn" },
	group = "Teleport",
	description = "Teleport to the nearest SpawnLocation.",
	usage = "spawn",
	run = function(): (boolean, string)
		F.Teleport.toSpawn()
		return true, "Teleporting to spawn..."
	end,
})

C.register({
	name = "copypos",
	aliases = { "copyposition", "pos" },
	group = "Teleport",
	description = "Copy your current position to the clipboard (or print it).",
	usage = "copypos",
	run = function(): (boolean, string)
		local root = rootPart()
		if not root then
			return false, "No character"
		end
		F.Teleport.copyPosition()
		local p = root.Position
		return true, string.format("%.2f, %.2f, %.2f", p.X, p.Y, p.Z)
	end,
})

C.register({
	name = "tp",
	aliases = { "goto" },
	group = "Teleport",
	description = "Teleport to a player, or to explicit coordinates.",
	usage = "tp <player> | tp <x> <y> <z>",
	allowExtra = true,
	run = function(ctx: any): (boolean, string)
		local tokens = ctx.tokens
		if #tokens == 3 then
			local x = tonumber(tokens[1])
			local y = tonumber(tokens[2])
			local z = tonumber(tokens[3])
			if x and y and z and x == x and y == y and z == z then
				return teleportTo(Vector3.new(x, y, z), string.format("%g, %g, %g", x, y, z))
			end
		end
		if #tokens == 0 then
			return false, "Usage: tp <player> | tp <x> <y> <z>"
		end
		return F.PlayerUtil.teleportTo(table.concat(tokens, " "))
	end,
})

C.register({
	name = "tppos",
	aliases = { "tpcoords" },
	group = "Teleport",
	description = "Teleport to explicit world coordinates.",
	usage = "tppos <x> <y> <z>",
	args = {
		{ name = "x", type = "number", required = true },
		{ name = "y", type = "number", required = true },
		{ name = "z", type = "number", required = true },
	},
	run = function(ctx: any): (boolean, string)
		local p = ctx.args
		return teleportTo(Vector3.new(p.x, p.y, p.z), string.format("%g, %g, %g", p.x, p.y, p.z))
	end,
})

C.register({
	name = "savepos",
	aliases = { "saveposition" },
	group = "Teleport",
	description = "Save your current position (optional name).",
	usage = "savepos [name]",
	args = { { name = "name", type = "rest", required = false } },
	run = function(ctx: any): (boolean, string)
		local root = rootPart()
		if not root then
			return false, "No character"
		end
		F.Movement.savePosition(ctx.args.name)
		return true, "Position saved"
	end,
})

C.register({
	name = "loadpos",
	aliases = { "loadposition" },
	group = "Teleport",
	description = "Teleport back to the saved position.",
	usage = "loadpos",
	run = function(): (boolean, string)
		if not ModMenu.State.savedPosition then
			return false, "No saved position (use savepos first)"
		end
		F.Movement.loadPosition()
		return true, "Teleported to saved position"
	end,
})

C.register({
	name = "savewp",
	aliases = { "savewaypoint", "wp" },
	group = "Teleport",
	description = "Save a named waypoint for this PlaceId (same name updates it).",
	usage = "savewp [name]",
	args = { { name = "name", type = "rest", required = false } },
	run = function(ctx: any): (boolean, string)
		return F.Waypoints.save(ctx.args.name)
	end,
})

C.register({
	name = "tpwp",
	aliases = { "waypoint", "wptp", "wpgoto" },
	group = "Teleport",
	description = "Teleport to a saved waypoint by name or index (see 'waypoints').",
	usage = "tpwp <name|index>",
	args = { { name = "target", type = "rest", required = true } },
	run = function(ctx: any): (boolean, string)
		return F.Waypoints.goto_(ctx.args.target)
	end,
})

C.register({
	name = "delwp",
	aliases = { "deletewaypoint", "removewp" },
	group = "Teleport",
	description = "Delete a waypoint by name or index.",
	usage = "delwp <name|index>",
	args = { { name = "target", type = "rest", required = true } },
	run = function(ctx: any): (boolean, string)
		return F.Waypoints.remove(ctx.args.target)
	end,
})

C.register({
	name = "clearwp",
	aliases = { "clearwaypoints" },
	group = "Teleport",
	description = "Delete every waypoint for the current PlaceId.",
	usage = "clearwp",
	run = function(): (boolean, string)
		return F.Waypoints.clear()
	end,
})

C.register({
	name = "waypoints",
	aliases = { "wplist" },
	group = "Teleport",
	description = "List saved waypoints for this PlaceId.",
	usage = "waypoints",
	run = function(): (boolean, string)
		return true, F.Waypoints.format()
	end,
})

regToggle(
	"wpmarkers",
	"waypoints.markers",
	"Waypoint Markers",
	"Show a neon marker and label at every saved waypoint in this place.",
	{ "waypointmarkers" },
	"Teleport"
)

-- ---------------------------------------------------------------------------
-- Utility
-- ---------------------------------------------------------------------------

regToggle("dex", "utility.dex", "Dex Explorer", "Load/unload the Dex explorer payload.", { "explorer" }, "Utility")
regToggle("reviz", "utility.reviz", "Reviz Admin", "Load/unload SakuraVibes999's Reviz (uses the ';' prefix).", {}, "Utility")
regToggle("shattervast", "utility.shattervast", "ShatterVast Admin", "Load/unload Grac3Haz3Lion's ShatterVast (uses the ';' prefix).", {}, "Utility")
regToggle("clickdelete", "utility.clickDelete", "Click Delete", "Hide the part under your cursor on click (reversible).", { "cdel" }, "Utility")
regToggle("lockworkspace", "utility.lockWorkspace", "Lock Workspace", "Anchor non-character parts.", { "lockws", "lock" }, "Utility")
regToggle("toolgrabber", "utility.toolGrabber", "Tool Grabber", "Move workspace tools into your Backpack.", { "grab" }, "Utility")
regToggle("reach", "utility.reach", "Tool Reach", "Enlarge the equipped tool handle.", { "toolreach" }, "Utility")
regToggle("clickdetectors", "interaction.clickDetectors", "Auto Click Detectors", "Fire every ClickDetector on an interval.", { "autoclick" }, "Utility")
regToggle("touch", "interaction.touch", "Auto Touch Parts", "Fire every TouchTransmitter on an interval.", { "autotouch" }, "Utility")
regToggle("hideguis", "misc.hideGuis", "Hide Other GUIs", "Disable other PlayerGui ScreenGuis (reversible).", { "hidegui" }, "Utility")

regNumber("workspacevis", "utility.workspaceVisibility", "Workspace Visibility", "Fade non-character parts (0 = invisible, 1 = normal).", 0, 1, { "wsvis" }, "Utility")
regNumber("interval", "interaction.interval", "Interaction Interval", "Seconds between Auto Click Detectors / Auto Touch sweeps.", 0.05, 10, { "fireinterval" }, "Utility")

C.register({
	name = "restoreworkspace",
	aliases = { "restorews" },
	group = "Utility",
	description = "Restore workspace part transparency.",
	usage = "restoreworkspace",
	run = function(): (boolean, string)
		F.Utility.restoreWorkspaceVisibility()
		return true, "Workspace visibility restored"
	end,
})

C.register({
	name = "fecheck",
	aliases = { "fe" },
	group = "Utility",
	description = "Explain the client's filtering state.",
	usage = "fecheck",
	run = function(): (boolean, string)
		F.Utility.feCheck()
		return true, "FilteringEnabled is always on (client replication is filtered)"
	end,
})

C.register({
	name = "playerinfo",
	aliases = { "info" },
	group = "Info",
	description = "Show account age/id for a player (defaults to you).",
	usage = "playerinfo [player]",
	args = { { name = "player", type = "rest", required = false } },
	run = function(ctx: any): (boolean, string)
		return F.PlayerUtil.info(ctx.args.player)
	end,
})

C.register({
	name = "players",
	aliases = { "plrs" },
	group = "Info",
	description = "List players in the server.",
	usage = "players",
	run = function(): (boolean, string)
		return F.PlayerUtil.list()
	end,
})

C.register({
	name = "copyplayerpos",
	aliases = { "copypp", "copyposplayer" },
	group = "Info",
	description = "Copy another player's position to the clipboard.",
	usage = "copyplayerpos <player>",
	args = { { name = "player", type = "rest", required = true } },
	run = function(ctx: any): (boolean, string)
		return F.PlayerUtil.copyPosition(ctx.args.player)
	end,
})

C.register({
	name = "copyplayerinfo",
	aliases = { "copypinfo", "copyplayer" },
	group = "Info",
	description = "Copy a player's name/UserId/age/team to the clipboard.",
	usage = "copyplayerinfo <player>",
	args = { { name = "player", type = "rest", required = true } },
	run = function(ctx: any): (boolean, string)
		return F.PlayerUtil.copyInfo(ctx.args.player)
	end,
})

C.register({
	name = "version",
	aliases = { "ver" },
	group = "Info",
	description = "Show the menu version and client-side scope.",
	usage = "version",
	run = function(): (boolean, string)
		return true, string.format("Sakura Mod Menu %s (client-side; server-authoritative values cannot be changed)", tostring(ModMenu.Version))
	end,
})

-- ---------------------------------------------------------------------------
-- Keybinds / settings / panic
-- ---------------------------------------------------------------------------

C.register({
	name = "bind",
	group = "Keybinds",
	description = "Bind a key to a command (persisted; one command per key).",
	usage = "bind <key> <command>",
	args = {
		{ name = "key", type = "key", required = true },
		{ name = "command", type = "rest", required = true },
	},
	run = function(ctx: any): (boolean, string)
		return ModMenu.Keybinds.bind(ctx.args.key, ctx.args.command)
	end,
})

C.register({
	name = "unbind",
	group = "Keybinds",
	description = "Remove the binding on a key.",
	usage = "unbind <key>",
	args = { { name = "key", type = "key", required = true } },
	run = function(ctx: any): (boolean, string)
		return ModMenu.Keybinds.unbind(ctx.args.key)
	end,
})

C.register({
	name = "binds",
	aliases = { "keybinds", "bindlist" },
	group = "Keybinds",
	description = "List persistent keybinds.",
	usage = "binds",
	run = function(): (boolean, string)
		return true, ModMenu.Keybinds.format()
	end,
})

C.register({
	name = "openkey",
	group = "Settings",
	description = "Set the menu open/close key (persisted).",
	usage = "openkey <key>",
	args = { { name = "key", type = "key", required = true } },
	run = function(ctx: any): (boolean, string)
		local name = ModMenu.Keybinds.normalizeKey(ctx.args.key)
		if not name then
			return false, "Unknown key: " .. tostring(ctx.args.key)
		end
		local key = Enum.KeyCode[name]
		if not key then
			return false, "Unknown key: " .. name
		end
		-- Keep State.settings.openKey and State.strings["settings.openKey"] in
		-- lockstep so the Settings dropdown and config survive a reload.
		if type(ModMenu.State.setOpenKey) == "function" then
			ModMenu.State.setOpenKey(key)
		else
			ModMenu.State.settings.openKey = key
			ModMenu.State.strings["settings.openKey"] = name
		end
		ModMenu.Keybinds.restore()
		local dropdownSet = ModMenu.UI and ModMenu.UI.dropdownSet
		local keyset = dropdownSet and dropdownSet["settings.openKey"]
		if keyset then
			pcall(keyset, name)
		end
		local ok, err = ModMenu.Config.save()
		if not ok then
			return false, "Open key set to " .. name .. " (save failed: " .. tostring(err) .. ")"
		end
		return true, "Open key set to " .. name
	end,
})

regToggle("bgimage", "settings.backgroundImage", "Background Image", "Show or hide the background photo.", { "background" }, "Settings")
regToggle("autosave", "settings.autoSave", "Auto-Save", "Write the config on every change.", {}, "Settings")
regToggle("remembertoggles", "settings.rememberToggles", "Remember Toggles", "Restore saved feature toggles on load.", { "remember" }, "Settings")
regNumber("bgbrightness", "settings.bgBrightness", "Background Brightness", "Background photo brightness (0-255).", 0, 255, { "brightness" }, "Settings")

C.register({
	name = "save",
	aliases = { "savenow" },
	group = "Settings",
	description = "Write the config immediately (even with Auto-Save off).",
	usage = "save",
	run = function(): (boolean, string)
		local ok, err = ModMenu.Config.save(true)
		if not ok then
			return false, "Save failed: " .. tostring(err)
		end
		return true, "Settings saved to " .. ModMenu.Config.path
	end,
})

C.register({
	name = "wipe",
	group = "Settings",
	description = "Delete the saved config, reset state and re-sync widgets.",
	usage = "wipe",
	run = function(): (boolean, string)
		-- Stop running features first: Wipe clears the toggle table, and a
		-- feature left running would have no toggle to switch it off.
		local stopped = A.resetToggles({ save = false })
		-- Restore everything the toggle-off handlers do not own (movement,
		-- gravity, FOV, lighting, workspace visibility, follow/view) and clear
		-- the snapshots/touched flags so nothing reapplies after the wipe.
		A.restoreEffects()
		local ok, err = ModMenu.Config.wipe()
		A.syncAll()
		local dropdownSet = ModMenu.UI and ModMenu.UI.dropdownSet
		local keyset = dropdownSet and dropdownSet["settings.openKey"]
		if keyset then
			pcall(keyset, ModMenu.State.getOpenKeyName and ModMenu.State.getOpenKeyName() or ModMenu.State.settings.openKey.Name)
		end
		-- Wipe clears waypoints and player-scoped config: repopulate the dynamic
		-- dropdown lists too, not just the static widgets syncAll covers.
		if ModMenu.UI then
			if type(ModMenu.UI.refreshPlayerDropdowns) == "function" then
				pcall(ModMenu.UI.refreshPlayerDropdowns)
			end
			if type(ModMenu.UI.refreshWaypointDropdown) == "function" then
				pcall(ModMenu.UI.refreshWaypointDropdown)
			end
		end
		if ModMenu.Menu and ModMenu.Menu.applyBackground then
			pcall(ModMenu.Menu.applyBackground)
		end
		if not ok then
			return false, "Wipe failed: " .. tostring(err)
		end
		return true, string.format("Config wiped (%d toggle(s) off); widgets reset to defaults", stopped)
	end,
})

C.register({
	name = "resettoggles",
	aliases = { "resetall", "offall" },
	group = "Settings",
	description = "Turn every feature toggle off (preferences are kept).",
	usage = "resettoggles",
	run = function(): (boolean, string)
		local count = A.resetToggles({ save = true })
		return true, string.format("%d feature toggle(s) turned off", count)
	end,
})

C.register({
	name = "panic",
	group = "Settings",
	description = "Turn every feature off, restore movement/visuals/workspace/camera and close the palette.",
	usage = "panic",
	run = function(): (boolean, string)
		local count = A.resetToggles({ save = true })
		-- Also restore the non-toggle effects (movement/gravity/FOV/lighting/
		-- workspace visibility and the follow/view camera) and synchronize
		-- every widget, so Panic leaves no touched value to reapply.
		A.restoreEffects()
		A.syncAll()
		local dropdownSet = ModMenu.UI and ModMenu.UI.dropdownSet
		local keyset = dropdownSet and dropdownSet["settings.openKey"]
		if keyset and ModMenu.State.getOpenKeyName then
			pcall(keyset, ModMenu.State.getOpenKeyName())
		end
		if ModMenu.Palette then
			ModMenu.Palette.close()
		end
		return true, string.format("Panic: %d toggle(s) off, movement/workspace/camera restored", count)
	end,
})

-- ---------------------------------------------------------------------------
-- Help (registered last so it can describe everything)
-- ---------------------------------------------------------------------------

C.register({
	name = "help",
	aliases = { "commands", "?" },
	group = "Commands",
	description = "List commands, or show details for one command.",
	usage = "help [command]",
	args = { { name = "command", type = "string", required = false } },
	run = function(ctx: any): (boolean, string)
		return C.help(ctx.args.command)
	end,
})

C.register({
	name = "cmds",
	aliases = { "commandlist" },
	group = "Commands",
	description = "List every command grouped by category.",
	usage = "cmds",
	run = function(): (boolean, string)
		return C.help(nil)
	end,
})

-- Config already loaded State.keybinds; validate them now that every command
-- exists, then attach the global key listener.
ModMenu.Keybinds.restore()
ModMenu.Keybinds.start()
