--!strict
-- features/movement.luau
local S = ModMenu.Services
local RunService = S.RunService
local UserInputService = S.UserInputService
local Workspace = S.Workspace

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Movement = {}

local function char()
	local lp = S.Players.LocalPlayer
	return lp and lp.Character
end
local function hum(): Humanoid?
	local c = char()
	if c then return c:FindFirstChildOfClass("Humanoid") end
	return nil
end
local function root(): BasePart?
	local c = char()
	if c then return c:FindFirstChild("HumanoidRootPart") :: BasePart? end
	return nil
end

-- Open the protection bypass window (when the Protection module is loaded)
-- so the menu's own teleports are never reverted by anti-teleport.
local function tpBypass(seconds: number?)
	local prot = ModMenu.Features and ModMenu.Features.Protection
	if prot and prot.bypass then
		pcall(prot.bypass, seconds)
	end
end

ModMenu.Features.Movement.setWalkSpeed = function(value: number)
	local h = hum()
	if h then
		if ModMenu.State.originalWalkSpeed == nil then
			ModMenu.State.originalWalkSpeed = h.WalkSpeed
		end
		h.WalkSpeed = value
	end
end

ModMenu.Features.Movement.setJumpPower = function(value: number)
	local h = hum()
	if h then
		if ModMenu.State.originalJumpPower == nil then
			ModMenu.State.originalJumpPower = h.JumpPower
			ModMenu.State.originalUseJumpPower = h.UseJumpPower
		end
		-- Games on the newer JumpHeight mode ignore JumpPower entirely; force
		-- power mode on so the slider actually changes jump height.
		h.UseJumpPower = true
		h.JumpPower = value
	end
end

ModMenu.Features.Movement.setGravity = function(value: number)
	if ModMenu.State.originalGravity == nil then
		ModMenu.State.originalGravity = Workspace.Gravity
	end
	Workspace.Gravity = value
end

-- ---------------------------------------------------------------------------
-- Fly
--
-- Camera-relative WASD, Space/Shift for altitude. Prefers the modern
-- LinearVelocity constraint (with an Attachment) and falls back to the
-- classic BodyVelocity when the constraint is unavailable. The target
-- velocity is exp-smoothed toward the input direction each frame, so
-- starts/stops/direction changes glide instead of snapping, and stays
-- framerate-independent. Both mover and attachment are destroyed on toggle
-- off and recreated on a fresh character after respawn.
-- ---------------------------------------------------------------------------

local FLY_SMOOTHING = 9 -- per-second lerp rate; higher = snappier
local FLY_MOVER_NAME = "ModMenuFlyVelocity"
local FLY_ATTACH_NAME = "ModMenuFlyAttach"
local FLOAT_MOVER_NAME = "ModMenuFloat"

-- Destroy every mover/attachment we own (idempotent). Iterating all children
-- matters: a previous double-enable could leave several same-named movers, and
-- a single FindFirstChild would strand the rest forever.
local function destroyOwnedNamed(r: Instance?, names: { string })
	if not r then return end
	local ok, descendants = pcall(function() return r:GetDescendants() end)
	if not ok then return end
	for _, child in descendants do
		for _, name in names do
			if child.Name == name then
				pcall(function() child:Destroy() end)
				break
			end
		end
	end
end

local function destroyFlyMover(r: Instance?)
	destroyOwnedNamed(r, { FLY_MOVER_NAME, FLY_ATTACH_NAME })
end

local function destroyFloatMover(r: Instance?)
	destroyOwnedNamed(r, { FLOAT_MOVER_NAME })
end

local function makeFlyMover(r: BasePart): (any, Attachment?)
	-- Never stack a second mover on the same root.
	destroyFlyMover(r)
	local ok, mover, attachment = pcall(function(): (LinearVelocity, Attachment)
		local att = Instance.new("Attachment")
		att.Name = FLY_ATTACH_NAME
		att.Parent = r
		local lv = Instance.new("LinearVelocity")
		lv.Name = FLY_MOVER_NAME
		lv.Attachment0 = att
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.ForceLimitsEnabled = true
		lv.MaxForce = 1e6
		lv.VectorVelocity = Vector3.zero
		lv.Parent = r
		return lv, att
	end)
	if ok and mover and attachment then
		return mover, attachment
	end
	-- Fallback: classic BodyVelocity mover.
	local bv = Instance.new("BodyVelocity")
	bv.Name = FLY_MOVER_NAME
	bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
	bv.Velocity = Vector3.zero
	bv.Parent = r
	return bv, nil
end

ModMenu.Features.Movement.fly = function(enabled: boolean)
	local id = "movement.fly"
	ModMenu.State.clearConnections(id)
	if not enabled then
		destroyFlyMover(root())
		local h = hum()
		if h then
			h:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
		return
	end

	-- Clear anything a previous enable (or a crashed run) left on this root
	-- before constructing exactly one mover.
	destroyFlyMover(root())
	local mover: any = nil
	local attachment: Attachment? = nil
	local r0 = root()
	if r0 then
		mover, attachment = makeFlyMover(r0)
	end
	local current = Vector3.zero

	local conn = RunService.RenderStepped:Connect(function(dt: number)
		local r2 = root()
		local h2 = hum()
		if not r2 or not h2 then return end
		-- The old character (with its mover + attachment) is destroyed on
		-- respawn, so recreate them on the new root. Re-parenting a destroyed
		-- instance errors every frame and kills Fly until it is toggled off/on.
		-- A LinearVelocity whose Attachment0 died moves nothing, so validate
		-- the attachment too instead of trusting Parent alone.
		local attachmentValid = true
		if mover and mover:IsA("LinearVelocity") then
			attachmentValid = attachment ~= nil and attachment.Parent == r2
		end
		if not mover or mover.Parent == nil or mover.Parent ~= r2 or not attachmentValid then
			destroyFlyMover(r2)
			mover, attachment = makeFlyMover(r2)
		end
		local cam = S.Workspace.CurrentCamera
		if not cam or not mover then return end
		local direction = Vector3.zero
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then direction += cam.CFrame.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then direction -= cam.CFrame.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then direction -= cam.CFrame.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then direction += cam.CFrame.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then direction += Vector3.yAxis end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then direction -= Vector3.yAxis end
		local speed = ModMenu.State.numbers["movement.flySpeed"] or 60
		local target = if direction.Magnitude > 0 then direction.Unit * speed else Vector3.zero
		-- Exp-decay lerp: framerate independent smoothing.
		local alpha = 1 - math.exp(-FLY_SMOOTHING * dt)
		current = current:Lerp(target, alpha)
		if mover:IsA("LinearVelocity") then
			mover.VectorVelocity = current
		else
			mover.Velocity = current
		end
		h2:ChangeState(Enum.HumanoidStateType.Physics)
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Movement.noclip = function(enabled: boolean)
	local id = "movement.noclip"
	ModMenu.State.clearConnections(id)
	ModMenu.State.noclipOriginal = ModMenu.State.noclipOriginal or {}
	if not enabled then
		-- Restore the original CanCollide of every part we changed (not a blanket
		-- `true`, which would wrongly collide HumanoidRootPart/accessories).
		for part, original in ModMenu.State.noclipOriginal do
			if part and part.Parent then
				part.CanCollide = original
			end
		end
		table.clear(ModMenu.State.noclipOriginal)
		return
	end
	local function applyNoclip()
		local c = char()
		if not c then return end
		for _, part in c:GetDescendants() do
			if part:IsA("BasePart") then
				if ModMenu.State.noclipOriginal[part] == nil then
					ModMenu.State.noclipOriginal[part] = part.CanCollide
				end
				part.CanCollide = false
			end
		end
	end
	applyNoclip()
	local conn = RunService.Stepped:Connect(applyNoclip)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Movement.float = function(enabled: boolean)
	local id = "movement.float"
	ModMenu.State.clearConnections(id)
	if not enabled then
		destroyFloatMover(root())
		local h = hum()
		if h then
			h:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
		return
	end
	local function makeFloatMover(r: BasePart): BodyPosition
		-- Idempotent: remove every same-named mover on this root first.
		destroyFloatMover(r)
		local bp = Instance.new("BodyPosition")
		bp.Name = FLOAT_MOVER_NAME
		bp.MaxForce = Vector3.new(0, 1e5, 0)
		bp.Position = r.Position
		bp.Parent = r
		return bp
	end

	destroyFloatMover(root())
	local bodyPosition: BodyPosition? = nil
	local r0 = root()
	if r0 then bodyPosition = makeFloatMover(r0) end

	local conn = RunService.RenderStepped:Connect(function()
		local r2 = root()
		if not r2 then return end
		-- The BodyPosition is destroyed with the old character on respawn;
		-- recreate it on the new root rather than re-parenting a dead instance.
		if not bodyPosition or not bodyPosition.Parent or bodyPosition.Parent ~= r2 then
			bodyPosition = makeFloatMover(r2)
		end
		bodyPosition.Position = Vector3.new(r2.Position.X, bodyPosition.Position.Y, r2.Position.Z)
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Movement.getWaypoints = function()
	return ModMenu.State.waypoints
end

ModMenu.Features.Movement.saveWaypoint = function(name: string?)
	local r = root()
	if not r then return end
	name = name or ("WP " .. tostring(#ModMenu.State.waypoints + 1))
	table.insert(ModMenu.State.waypoints, { name = name, position = r.Position })
	pcall(ModMenu.Config.save)
	ModMenu.Notify("Waypoint", "Saved: " .. name)
end

ModMenu.Features.Movement.teleportWaypoint = function(index: number)
	local wp = ModMenu.State.waypoints[index]
	local r = root()
	if wp and r then
		tpBypass(1)
		r.CFrame = CFrame.new(wp.position)
	end
end

ModMenu.Features.Movement.setHipHeight = function(value: number)
	local h = hum()
	if h then
		if ModMenu.State.originalHipHeight == nil then
			ModMenu.State.originalHipHeight = h.HipHeight
		end
		h.HipHeight = value
	end
end

ModMenu.Features.Movement.clickTeleport = function(enabled: boolean)
	local id = "utility.clickTP" -- match the UI toggle id in init.luau
	ModMenu.State.clearConnections(id)
	if not enabled then return end
	local lp = S.Players.LocalPlayer
	if not lp then return end
	local mouse = lp:GetMouse()
	-- Use UserInputService (not mouse.Button1Down) so a click already consumed by
	-- the menu/GUI reports gameProcessed and is ignored. Otherwise clicking any
	-- menu button teleported you to the world behind the window.
	local conn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		local r = root()
		if not r then return end
		local target = mouse.Hit
		if target then
			tpBypass(0.5)
			r.CFrame = target * CFrame.new(0, 3, 0)
		end
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Movement.savePosition = function(name: string?)
	local r = root()
	if not r then return end
	name = name or "Saved Position"
	ModMenu.State.savedPosition = r.Position
	ModMenu.State.savedPositionName = name
	pcall(ModMenu.Config.save)
	ModMenu.Notify("Position", "Saved: " .. name)
end

ModMenu.Features.Movement.loadPosition = function()
	local r = root()
	if r and ModMenu.State.savedPosition then
		tpBypass(1)
		r.CFrame = CFrame.new(ModMenu.State.savedPosition)
	end
end

-- Push a value back into a slider's UI without marking it as "touched" (so a
-- respawn/load does not re-fire it). Sliders register their setter in UI.sliderSet.
local function setSliderValue(id: string, value: number)
	local setter = ModMenu.UI and ModMenu.UI.sliderSet and ModMenu.UI.sliderSet[id]
	if setter then
		pcall(setter, value)
	end
end

ModMenu.Features.Movement.resetMovement = function()
	local h = hum()
	-- With no snapshot, the current value IS the game's original: never force
	-- hard-coded defaults onto a game that uses different base stats.
	local walk = ModMenu.State.originalWalkSpeed or (h and h.WalkSpeed) or 16
	local jump = ModMenu.State.originalJumpPower or (h and h.JumpPower) or 50
	local hip = ModMenu.State.originalHipHeight or (h and h.HipHeight) or 0
	local gravity = ModMenu.State.originalGravity or Workspace.Gravity
	if h then
		h.WalkSpeed = walk
		h.JumpPower = jump
		if ModMenu.State.originalUseJumpPower ~= nil then
			h.UseJumpPower = ModMenu.State.originalUseJumpPower
		end
		h.HipHeight = hip
	end
	-- Forget custom slider values so a respawn does not re-apply them.
	ModMenu.State.touched["player.walkspeed"] = nil
	ModMenu.State.touched["player.jumppower"] = nil
	ModMenu.State.touched["player.gravity"] = nil
	ModMenu.State.touched["character.hipHeight"] = nil
	Workspace.Gravity = gravity
	-- The snapshots were just consumed; the next change records the restored
	-- (real game) values again instead of the menu-modified ones.
	ModMenu.State.originalWalkSpeed = nil
	ModMenu.State.originalJumpPower = nil
	ModMenu.State.originalUseJumpPower = nil
	ModMenu.State.originalHipHeight = nil
	ModMenu.State.originalGravity = nil
	-- Keep the sliders showing the values we just restored.
	setSliderValue("player.walkspeed", walk)
	setSliderValue("player.jumppower", jump)
	setSliderValue("character.hipHeight", hip)
	setSliderValue("player.gravity", gravity)
end

-- Re-execution restoration: compat.luau calls this BEFORE State is replaced.
-- Slider values are not toggles, so the toggle-off loop alone cannot undo them.
ModMenu.Features.Movement.restoreOriginals = function()
	local h = hum()
	if h then
		pcall(function()
			if ModMenu.State.originalWalkSpeed ~= nil then
				h.WalkSpeed = ModMenu.State.originalWalkSpeed
			end
			if ModMenu.State.originalJumpPower ~= nil then
				if ModMenu.State.originalUseJumpPower ~= nil then
					h.UseJumpPower = ModMenu.State.originalUseJumpPower
				end
				h.JumpPower = ModMenu.State.originalJumpPower
			end
			if ModMenu.State.originalHipHeight ~= nil then
				h.HipHeight = ModMenu.State.originalHipHeight
			end
		end)
	end
	if ModMenu.State.originalGravity ~= nil then
		pcall(function()
			Workspace.Gravity = ModMenu.State.originalGravity
		end)
	end
	ModMenu.State.originalWalkSpeed = nil
	ModMenu.State.originalJumpPower = nil
	ModMenu.State.originalUseJumpPower = nil
	ModMenu.State.originalHipHeight = nil
	ModMenu.State.originalGravity = nil
end

-- Re-apply the movement-stat sliders the user actually changed after a respawn.
-- The game resets WalkSpeed/JumpPower/HipHeight on the new Humanoid, so without
-- this the sliders would show their value while the stats silently reverted.
table.insert(ModMenu.State.getConnections("movement.respawn"), S.Players.LocalPlayer.CharacterAdded:Connect(function(character: Model)
	local h = character:WaitForChild("Humanoid", 5)
	if not h or not h:IsA("Humanoid") then return end
	if ModMenu.State.touched["player.walkspeed"] then
		h.WalkSpeed = ModMenu.State.numbers["player.walkspeed"] or 16
	end
	if ModMenu.State.touched["player.jumppower"] then
		h.UseJumpPower = true
		h.JumpPower = ModMenu.State.numbers["player.jumppower"] or 50
	end
	if ModMenu.State.touched["character.hipHeight"] then
		h.HipHeight = ModMenu.State.numbers["character.hipHeight"] or 2
	end
end))
