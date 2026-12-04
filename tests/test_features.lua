-- tests/test_features.lua
-- Feature-level regressions against the real dist bundle: idempotent fly/float
-- movers, PlatformStand snapshot across respawn, FOV reapply, workspace
-- visibility state/widget reset, click-delete per-part restore, follow/view
-- camera ownership, and panic/wipe restoration (including palette wipe).
local M = require("./roblox_mock")

local okBoot, bootError = pcall(function()
	require("./.build/bundle")
end)
assert(okBoot, "bundle failed to load: " .. tostring(bootError))
M.runDeferred()

local ModMenu = M.ModMenu
local Actions = ModMenu.Actions
local State = ModMenu.State
local Commands = ModMenu.Commands
local Features = ModMenu.Features
local camera = M.services.Workspace.CurrentCamera
local workspace = M.services.Workspace

local function currentCharacter()
	return M.player.Character
end
local function currentHumanoid()
	local character = currentCharacter()
	return character and character:FindFirstChildOfClass("Humanoid")
end
local function currentRoot()
	local character = currentCharacter()
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function countOwned(part, name)
	local count = 0
	if not part then
		return count
	end
	for _, child in part:GetDescendants() do
		if child.Name == name then
			count += 1
		end
	end
	return count
end

M.test("fly enable is idempotent and cleanup removes every owned mover", function()
	local root = currentRoot()
	Features.Movement.fly(true)
	M.fireRenderStepped()
	assert(countOwned(root, "ModMenuFlyVelocity") == 1, "one fly mover after enable")
	assert(countOwned(root, "ModMenuFlyAttach") == 1, "one fly attachment after enable")
	-- A second enable (duplicate callback / re-execution) must not stack.
	Features.Movement.fly(true)
	M.fireRenderStepped()
	M.fireRenderStepped()
	assert(countOwned(root, "ModMenuFlyVelocity") == 1, "still one fly mover after re-enable")
	assert(countOwned(root, "ModMenuFlyAttach") == 1, "still one fly attachment after re-enable")
	Features.Movement.fly(false)
	assert(countOwned(root, "ModMenuFlyVelocity") == 0, "fly mover removed")
	assert(countOwned(root, "ModMenuFlyAttach") == 0, "fly attachment removed")
end)

M.test("float enable is idempotent and cleanup removes duplicates", function()
	local root = currentRoot()
	Features.Movement.float(true)
	M.fireRenderStepped()
	assert(countOwned(root, "ModMenuFloat") == 1, "one float mover")
	Features.Movement.float(true)
	M.fireRenderStepped()
	assert(countOwned(root, "ModMenuFloat") == 1, "no duplicate float mover")
	Features.Movement.float(false)
	assert(countOwned(root, "ModMenuFloat") == 0, "float mover removed")
end)

M.test("platform stand snapshots once and is nil-guarded", function()
	local humanoid = currentHumanoid()
	humanoid.PlatformStand = false
	Features.Character.platformStand(true)
	Features.Character.platformStand(true)
	assert(humanoid.PlatformStand == true, "platform stand on")
	Features.Character.platformStand(false)
	assert(humanoid.PlatformStand == false, "original restored")

	-- Respawn while enabled: the new humanoid gets its own snapshot.
	Actions.setToggle("character.platformStand", true)
	M.setCharacter("StandRespawn")
	humanoid = currentHumanoid()
	assert(humanoid.PlatformStand == true, "respawned humanoid platform stands")
	Actions.setToggle("character.platformStand", false)
	assert(humanoid.PlatformStand == false, "respawned humanoid restored")

	-- A missing snapshot must not throw.
	humanoid.PlatformStand = nil
	Features.Character.platformStand(false)
	assert(humanoid.PlatformStand == false, "nil snapshot falls back safely")
end)

M.test("FOV reapplies after respawn and camera replacement when touched", function()
	Actions.setNumber("visual.fov", 100)
	assert(camera.FieldOfView == 100, "FOV applied")
	camera.FieldOfView = 70
	M.setCharacter("FovRespawn")
	assert(camera.FieldOfView == 100, "FOV reapplied on respawn")

	camera.FieldOfView = 70
	M.firePropertyChanged(workspace, "CurrentCamera")
	M.runDeferred()
	assert(camera.FieldOfView == 100, "FOV reapplied after camera swap")
	assert(State.touched["visual.fov"] == true, "FOV tracked as touched")
end)

M.test("workspace visibility restore resets state, touched and widget", function()
	local part = M.addWorldPart("VisPart", { Transparency = 0.25 })
	Actions.setNumber("utility.workspaceVisibility", 0)
	assert(part.Transparency == 1, "part faded")
	assert(State.numbers["utility.workspaceVisibility"] == 0, "slider value stored")

	Features.Utility.restoreWorkspaceVisibility()
	assert(part.Transparency == 0.25, "transparency restored")
	assert(State.numbers["utility.workspaceVisibility"] == 1, "state reset to default")
	assert(State.touched["utility.workspaceVisibility"] == nil, "touched flag cleared")
end)

M.test("click delete restores each part safely", function()
	local parentModel = M.Instance.new("Model")
	parentModel.Name = "ClickDeleteContainer"
	parentModel.Parent = workspace
	local part = M.addWorldPart("ClickDeletePart")
	part.Parent = parentModel

	Features.Utility.clickDelete(true)
	M.setMouseTarget(part)
	M.fireMouseClick()
	assert(part.Parent == nil, "clicked part hidden")
	Features.Utility.clickDelete(false)
	assert(part.Parent == parentModel, "part restored to original parent")

	-- Original parent destroyed while the part was hidden: fall back to Workspace.
	Features.Utility.clickDelete(true)
	M.fireMouseClick()
	assert(part.Parent == nil, "part hidden again")
	parentModel:Destroy()
	Features.Utility.clickDelete(false)
	assert(part.Parent == workspace, "destroyed parent falls back to Workspace")

	-- Terrain is never targeted.
	Features.Utility.clickDelete(true)
	M.setMouseTarget(M.terrain)
	M.fireMouseClick()
	assert(M.terrain.Parent == workspace, "terrain untouched")
	Features.Utility.clickDelete(false)
end)

local other = M.addPlayer("OtherPlayer", true)
local otherHumanoid = other._humanoid

M.test("view/unview stop follow and failed follow preserves the old state", function()
	local localHumanoid = currentHumanoid()
	local okFollow = Features.PlayerUtil.follow("OtherPlayer")
	assert(okFollow, "follow started")
	assert(State.followTarget == other, "follow target stored")
	assert(camera.CameraSubject == otherHumanoid, "camera on follow target")

	Features.PlayerUtil.view("TestPlayer")
	assert(State.followTarget == nil, "view stopped the follow loop")
	assert(camera.CameraSubject == localHumanoid, "view reset the camera subject")

	-- Failed new follow must leave the existing follow intact.
	Features.PlayerUtil.follow("OtherPlayer")
	assert(State.followTarget == other, "follow restarted")
	local savedCharacter = other.Character
	other.Character = nil
	local ok, message = Features.PlayerUtil.follow("OtherPlayer")
	assert(ok == false, "follow without a character fails: " .. tostring(message))
	assert(State.followTarget == other, "old follow target preserved")
	assert(camera.CameraSubject == otherHumanoid, "old camera subject preserved")
	other.Character = savedCharacter

	Features.PlayerUtil.unview()
	assert(State.followTarget == nil, "unview cleared follow")
	assert(camera.CameraSubject == currentHumanoid(), "unview returned camera")
end)

M.test("panic restores movement/FOV/workspace and stops follow", function()
	local part = M.addWorldPart("PanicVisPart", { Transparency = 0.5 })
	Actions.setToggle("movement.fly", true)
	Actions.setNumber("player.gravity", 50)
	Actions.setNumber("visual.fov", 100)
	Actions.setNumber("utility.workspaceVisibility", 0)
	Features.PlayerUtil.follow("OtherPlayer")

	local ok = Commands.run("panic", { record = false })
	assert(ok, "panic ran")
	M.runDeferred()
	assert(State.toggles["movement.fly"] == false, "fly off")
	assert(workspace.Gravity == 196.2, "gravity restored")
	assert(camera.FieldOfView == 70, "FOV restored")
	assert(State.numbers["visual.fov"] == 70, "FOV slider synced")
	assert(State.touched["visual.fov"] == nil, "FOV touched cleared")
	assert(part.Transparency == 0.5, "workspace visibility restored")
	assert(State.numbers["utility.workspaceVisibility"] == 1, "workspace slider synced")
	assert(State.followTarget == nil, "follow stopped")
	assert(camera.CameraSubject == currentHumanoid(), "camera returned to player")
end)

M.test("palette wipe restores everything and does not recreate the config", function()
	local part = M.addWorldPart("WipeVisPart", { Transparency = 0.3 })
	Actions.setNumber("player.gravity", 80)
	Actions.setNumber("visual.fov", 95)
	Actions.setNumber("utility.workspaceVisibility", 0)
	Actions.setToggle("movement.fly", true)
	Features.PlayerUtil.follow("OtherPlayer")
	Actions.setNumber("player.walkspeed", 42)
	assert(M.fs["ModMenuConfig.json"] ~= nil, "config existed before wipe")

	-- Palette path: record=true, which used to recreate the file after wipe.
	ModMenu.Palette.run("wipe")
	M.runDeferred()

	assert(M.fs["ModMenuConfig.json"] == nil, "palette wipe deleted the config and did not recreate it")
	assert(State.toggles["movement.fly"] == false, "wipe turned features off")
	assert(workspace.Gravity == 196.2, "wipe restored gravity")
	assert(camera.FieldOfView == 70, "wipe restored FOV")
	assert(part.Transparency == 0.3, "wipe restored workspace visibility")
	assert(State.followTarget == nil, "wipe stopped follow")
	assert(State.touched["visual.fov"] == nil, "wipe cleared FOV touched")
	assert(State.touched["player.walkspeed"] == nil, "wipe cleared movement touched")
	assert(State.settings.openKey.Name == "RightShift", "wipe reset open key")
	assert(State.strings["settings.openKey"] == "RightShift", "wipe synced open-key string")
end)

M.test("openkey keeps settings and strings in lockstep through a wipe", function()
	local ok = Commands.run("openkey F", { record = false })
	assert(ok, "openkey ran")
	assert(State.settings.openKey.Name == "F", "settings updated")
	assert(State.strings["settings.openKey"] == "F", "strings updated")

	ModMenu.Palette.run("wipe")
	assert(M.fs["ModMenuConfig.json"] == nil, "wipe did not recreate config")
	assert(State.settings.openKey.Name == "RightShift", "settings reset")
	assert(State.strings["settings.openKey"] == "RightShift", "strings reset")
end)

M.test("player leaving refresh is deferred", function()
	local other2 = M.addPlayer("Leaver", false)
	M.removePlayer(other2)
	local dropdown = ModMenu.UI.dropdowns["player.target"]
	local originalRefresh = dropdown.refresh
	local calls = 0
	ModMenu.UI.dropdowns["player.target"] = {
		refresh = function(names)
			calls += 1
			return originalRefresh(names)
		end,
	}
	local ok = pcall(function()
		for _, handler in M.services.Players.PlayerRemoving.handlers do
			handler(other2)
		end
	end)
	assert(ok, "PlayerRemoving handler ran")
	assert(calls == 0, "dropdown refresh is deferred, not run inside PlayerRemoving")
	M.runDeferred()
	assert(calls >= 1, "dropdown refresh ran after the removal event")
	ModMenu.UI.dropdowns["player.target"] = dropdown
end)

M.finishTests()
