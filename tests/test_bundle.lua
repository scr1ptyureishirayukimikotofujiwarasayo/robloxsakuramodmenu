-- tests/test_bundle.lua
-- Loads the real dist bundle against tests/roblox_mock.lua and exercises the
-- boot path plus a few commands/palette keybinds. Catches load-order, Instance
-- wiring and init regressions that the isolated core tests cannot see.

local M = require("./roblox_mock")
local Enum = M.Enum

local ok, err = pcall(function()
	require("./.build/bundle")
end)
assert(ok, "bundle failed to load: " .. tostring(err))
M.runDeferred()

local ModMenu = M.ModMenu
assert(type(ModMenu) == "table", "ModMenu global missing")
assert(ModMenu.Version == "0.8.2", "version: " .. tostring(ModMenu.Version))
assert(type(ModMenu.State) == "table", "State missing")
assert(type(ModMenu.Actions) == "table", "Actions missing")
assert(type(ModMenu.Commands) == "table", "Commands missing")
assert(type(ModMenu.Keybinds) == "table", "Keybinds missing")
assert(type(ModMenu.Palette) == "table", "Palette missing")
assert(type(ModMenu.Menu) == "table", "Menu missing")
assert(type(ModMenu.Menu.ScreenGui) == "table", "ScreenGui missing")
assert(ModMenu.Menu.Root ~= nil, "menu root missing")
assert(#ModMenu.Commands.list() >= 95, "expected the expanded command set, got " .. #ModMenu.Commands.list())
for _, warning in M.warnings do
	assert(not string.find(warning, "duplicate command", 1, true), "command conflict: " .. warning)
	assert(not string.find(warning, "already taken", 1, true), "alias conflict: " .. warning)
end

-- State/command wiring: a command must update the same state and widgets.
local okFly, flyOut = ModMenu.Commands.run("fly on && speed 60", { record = false })
assert(okFly, "fly/speed command failed: " .. tostring(flyOut))
assert(ModMenu.State.toggles["movement.fly"] == true, "fly state not set")
assert(ModMenu.State.numbers["player.walkspeed"] == 60, "speed state not set")
assert(ModMenu.State.touched["player.walkspeed"] == true, "speed not marked touched")

local okHelp, helpOut = ModMenu.Commands.run("help fly", { record = false })
assert(okHelp and string.find(helpOut, "fly", 1, true), "help fly failed")

local okVersion, versionOut = ModMenu.Commands.run("version", { record = false })
assert(okVersion and string.find(versionOut, "Sakura Mod Menu 0.8.2", 1, true), "version command failed")

-- New 0.7.0 commands: waypoint store, player utilities, ESP settings, server.
local okWay, wayOut = ModMenu.Commands.run("waypoints", { record = false })
assert(okWay and string.find(wayOut, "No waypoints", 1, true), "waypoints command failed: " .. tostring(wayOut))

local okJob, jobOut = ModMenu.Commands.run("jobid", { record = false })
assert(okJob and jobOut == "test-job", "jobid command failed: " .. tostring(jobOut))

local okServer, serverOut = ModMenu.Commands.run("serverinfo", { record = false })
assert(okServer and string.find(serverOut, "JobId: test-job", 1, true), "serverinfo failed: " .. tostring(serverOut))

local okPlayers, playersOut = ModMenu.Commands.run("players", { record = false })
assert(okPlayers and string.find(playersOut, "1 player", 1, true), "players failed: " .. tostring(playersOut))

local okEsp, espOut = ModMenu.Commands.run("espteam on", { record = false })
assert(okEsp and ModMenu.State.toggles["visual.espTeamCheck"] == true, "ESP team toggle failed: " .. tostring(espOut))
ModMenu.Commands.run("espteam off", { record = false })

local okBadJoin, badJoinOut = ModMenu.Commands.run("joinserver bad!id", { record = false })
assert(not okBadJoin and string.find(badJoinOut, "invalid characters", 1, true), "invalid JobId not rejected")

-- Anti-idle has no VirtualUser in the mock, so the toggle must refuse and the
-- command must report that instead of claiming ON.
local okIdle, idleOut = ModMenu.Commands.run("antiidle on", { record = false })
assert(not okIdle and string.find(idleOut, "could not be enabled", 1, true), "unsupported anti-idle not reported")
assert(ModMenu.State.toggles["qol.antiIdle"] == false, "anti-idle left enabled without VirtualUser")

-- 0.7.0 runtime hooks and feature wiring exist even when those features were
-- never switched on (re-execution cleanup depends on this).
assert(type(ModMenu.Features.Visual.restoreOriginals) == "function", "FOV/lighting restore hook missing")
assert(type(ModMenu.Features.Visual.cleanupESP) == "function", "ESP cleanup hook missing")
assert(type(ModMenu.Features.Movement.restoreOriginals) == "function", "movement restore hook missing")
assert(type(ModMenu.Features.Waypoints.cleanup) == "function", "waypoint cleanup hook missing")
assert(type(ModMenu.Features.PlayerUtil.cleanup) == "function", "player cleanup hook missing")
assert(type(ModMenu.Features.QoL.cleanup) == "function", "QoL cleanup hook missing")

local camera = M.services.Workspace.CurrentCamera
ModMenu.State.originalFOV = 55
camera.FieldOfView = 90
ModMenu.Features.Visual.restoreOriginals()
assert(camera.FieldOfView == 55, "FOV snapshot was not restored")

local savedCharacter = M.player.Character
M.player.Character = nil
local okSaveWp, saveWpOut = ModMenu.Features.Waypoints.save("bundle")
M.player.Character = savedCharacter
assert(not okSaveWp and string.find(saveWpOut, "No character", 1, true), "waypoint save without a character should fail cleanly")

local okInfo, infoOut = ModMenu.Features.PlayerUtil.info(nil)
assert(okInfo and string.find(infoOut, "TestPlayer", 1, true), "player info failed: " .. tostring(infoOut))
local okList, listOut = ModMenu.Features.PlayerUtil.list()
assert(okList and string.find(listOut, "TestPlayer", 1, true), "player list failed: " .. tostring(listOut))

-- Palette hotkey (Ctrl+K) and transcript.
M.ctrlDown = true
M.fireInput("K", false)
assert(ModMenu.Palette.Open == true, "Ctrl+K did not open the palette")
ModMenu.Palette.run("cmds")
assert(ModMenu.Palette.Open == true, "palette closed while running a command")
M.fireInput("K", false)
assert(ModMenu.Palette.Open == false, "Ctrl+K did not close the palette")
M.ctrlDown = false

-- Persistent keybind registration through the command registry.
local okBind = ModMenu.Commands.run("bind F fly", { record = false })
assert(okBind, "bind command failed")
assert(ModMenu.State.keybinds["F"] == "fly", "keybind not stored")
assert(M.fs["ModMenuConfig.json"] ~= nil, "config not written")
local okUnbind = ModMenu.Commands.run("unbind F", { record = false })
assert(okUnbind and ModMenu.State.keybinds["F"] == nil, "unbind failed")

-- Panic turns features back off and restores movement.
local okPanic, panicOut = ModMenu.Commands.run("panic", { record = false })
assert(okPanic, "panic failed: " .. tostring(panicOut))
assert(ModMenu.State.toggles["movement.fly"] == false, "panic left fly on")
assert(ModMenu.State.toggles["visual.esp"] == false, "panic left a toggle on")

-- Wipe must stop features before clearing the toggle table, then clear the
-- persisted keybinds/history.
ModMenu.Commands.run("fly on", { record = false })
ModMenu.Commands.run("bind G noclip", { record = false })
local okWipe, wipeOut = ModMenu.Commands.run("wipe", { record = false })
assert(okWipe, "wipe failed: " .. tostring(wipeOut))
assert(ModMenu.State.toggles["movement.fly"] == false, "wipe left fly on")
assert(ModMenu.State.keybinds["G"] == nil, "wipe left a keybind")
assert(M.fs["ModMenuConfig.json"] == nil, "wipe did not remove the config file")

print(string.format("bundle smoke ok: %d commands", #ModMenu.Commands.list()))
