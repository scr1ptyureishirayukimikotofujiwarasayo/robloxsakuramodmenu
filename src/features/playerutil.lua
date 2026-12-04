--!strict
-- features/playerutil.luau
-- Player-facing helpers: resolution, teleport-to-player, spectate/view,
-- follow/unfollow with cleanup, copy position/info and a live player list.
-- Name resolution itself lives in core/players.luau (pure/tested).

local S = ModMenu.Services
local Players = S.Players
local RunService = S.RunService
local PU = ModMenu.Players

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.PlayerUtil = {}
local Feature = ModMenu.Features.PlayerUtil

local function localPlayer(): Player?
	return Players.LocalPlayer
end

local function rootOf(player: Player?): BasePart?
	local character = player and player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function humanoidOf(player: Player?): Humanoid?
	local character = player and player.Character
	return if character then character:FindFirstChildOfClass("Humanoid") else nil
end

local function camera(): Camera?
	return S.Workspace.CurrentCamera
end

local function tpBypass(seconds: number?)
	local protection = ModMenu.Features and ModMenu.Features.Protection
	if protection and type(protection.bypass) == "function" then
		pcall(protection.bypass, seconds or 1)
	end
end

function Feature.resolve(query: string?): (Player?, string?)
	return PU.resolve(query, Players:GetPlayers(), Players.LocalPlayer)
end

function Feature.requireTarget(query: string?): (Player?, string?)
	local player, err = Feature.resolve(query)
	if not player then
		return nil, err or "Player not found"
	end
	return player, nil
end

function Feature.teleportTo(query: any): (boolean, string)
	local player, err = Feature.requireTarget(tostring(query or ""))
	if not player then
		return false, err or "Player not found"
	end
	if player == localPlayer() then
		return false, "You are already yourself"
	end
	local myRoot = rootOf(localPlayer())
	if not myRoot then
		return false, "No character to teleport"
	end
	local target = rootOf(player)
	if not target then
		return false, "No character for " .. player.Name
	end
	tpBypass(1)
	myRoot.CFrame = CFrame.new(target.Position)
	return true, "Teleported to " .. player.Name
end

-- One-shot camera target. Modeled on Character.view but works with the robust
-- resolver so partial names/DisplayNames behave like the other commands.
-- Viewing stops any follow loop first: otherwise the next follow Heartbeat
-- would immediately steal the camera back from the player just selected.
function Feature.view(query: any): (boolean, string)
	local player, err = Feature.requireTarget(tostring(query or ""))
	if not player then
		return false, err or "Player not found"
	end
	local humanoid = humanoidOf(player)
	local cam = camera()
	if not humanoid or not cam then
		return false, "No character for " .. player.Name
	end
	Feature.unfollow(false)
	cam.CameraSubject = humanoid
	ModMenu.State.viewTarget = player
	return true, "Viewing " .. player.Name
end

function Feature.unview(): (boolean, string)
	-- unview is also the escape hatch from a follow loop; stop it first.
	Feature.unfollow(false)
	local cam = camera()
	local humanoid = humanoidOf(localPlayer())
	if cam and humanoid then
		cam.CameraSubject = humanoid
	end
	ModMenu.State.viewTarget = nil
	return true, "Camera returned to you"
end

function Feature.follow(query: any): (boolean, string)
	local player, err = Feature.requireTarget(tostring(query or ""))
	if not player then
		return false, err or "Player not found"
	end
	if player == localPlayer() then
		return false, "You cannot follow yourself"
	end
	-- Validate the NEW target before tearing down the current one. A failed
	-- follow must leave the old follow/camera state exactly as it was, not
	-- half-restored.
	local targetHumanoid = humanoidOf(player)
	if not targetHumanoid or targetHumanoid.Health <= 0 then
		return false, "No character for " .. player.Name
	end

	Feature.unfollow(false)

	local id = "player.follow"
	ModMenu.State.followTarget = player
	local function applySubject(): boolean
		local humanoid = humanoidOf(player)
		local cam = camera()
		if humanoid and humanoid.Health > 0 and cam then
			cam.CameraSubject = humanoid
			ModMenu.State.viewTarget = player
			return true
		end
		return false
	end
	if not applySubject() then
		-- Could not attach (character vanished between validation and now):
		-- restore the local camera instead of leaving a broken follow state.
		Feature.unfollow(true)
		return false, "No character for " .. player.Name
	end

	local removing = Players.PlayerRemoving:Connect(function(gone: Player)
		if gone == player then
			Feature.unfollow()
			ModMenu.Notify("Follow", "Stopped following " .. player.Name .. " (left the server)")
		end
	end)
	table.insert(ModMenu.State.getConnections(id), removing)

	local nextScan = 0
	local conn = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now < nextScan then
			return
		end
		nextScan = now + 0.25
		if ModMenu.State.followTarget ~= player then
			return
		end
		if player.Parent == nil then
			Feature.unfollow()
			return
		end
		applySubject()
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
	return true, "Following " .. player.Name .. " (use unfollow to stop)"
end

function Feature.unfollow(restoreCamera: boolean?): (boolean, string)
	local wasFollowing = ModMenu.State.followTarget
	ModMenu.State.followTarget = nil
	ModMenu.State.clearConnections("player.follow")
	ModMenu.State.viewTarget = nil
	if restoreCamera ~= false then
		local cam = camera()
		local humanoid = humanoidOf(localPlayer())
		if cam and humanoid then
			pcall(function() cam.CameraSubject = humanoid end)
		end
	end
	if wasFollowing then
		return true, "Stopped following " .. tostring(wasFollowing.Name)
	end
	return true, "Not following anyone"
end

function Feature.copyPosition(query: any): (boolean, string)
	local player, err = Feature.requireTarget(tostring(query or ""))
	if not player then
		return false, err or "Player not found"
	end
	local root = rootOf(player)
	if not root then
		return false, "No character for " .. player.Name
	end
	local pos = root.Position
	local text = string.format("%.2f, %.2f, %.2f", pos.X, pos.Y, pos.Z)
	if everyClipboard then
		pcall(everyClipboard, text)
		return true, string.format("Copied %s position: %s", player.Name, text)
	end
	return true, string.format("%s position: %s (clipboard unavailable)", player.Name, text)
end

function Feature.copyInfo(query: any): (boolean, string)
	local player, err = Feature.requireTarget(tostring(query or ""))
	if not player then
		return false, err or "Player not found"
	end
	local text = PU.formatInfo(player)
	if everyClipboard then
		pcall(everyClipboard, text)
		return true, "Copied: " .. text
	end
	return true, text .. " (clipboard unavailable)"
end

function Feature.info(query: any?): (boolean, string)
	local player = localPlayer()
	if query ~= nil and tostring(query) ~= "" then
		local err
		player, err = Feature.requireTarget(tostring(query))
		if not player then
			return false, err or "Player not found"
		end
	end
	if not player then
		return false, "No local player"
	end
	local myRoot = rootOf(localPlayer())
	local targetRoot = rootOf(player)
	local distance = PU.distanceBetween(myRoot and myRoot.Position, targetRoot and targetRoot.Position)
	local extra = if distance then string.format("Distance: %.0f studs", distance) else nil
	return true, PU.formatInfo(player, extra)
end

function Feature.list(): (boolean, string)
	local localRoot = rootOf(localPlayer())
	local entries: { string } = {}
	local players = Players:GetPlayers()
	for _, player in players do
		local targetRoot = rootOf(player)
		local distance = PU.distanceBetween(localRoot and localRoot.Position, targetRoot and targetRoot.Position)
		local extra: { string } = {}
		local okTeam, teamName = pcall(function()
			local team = player.Team
			return if team then tostring(team.Name) else nil
		end)
		if okTeam and teamName then
			table.insert(extra, teamName)
		end
		if distance then
			table.insert(extra, string.format("%.0f studs", distance))
		end
		local suffix = if #extra > 0 then " [" .. table.concat(extra, ", ") .. "]" else ""
		local display = if player.DisplayName and player.DisplayName ~= player.Name then " (" .. player.DisplayName .. ")" else ""
		table.insert(entries, "  " .. player.Name .. display .. suffix)
	end
	table.sort(entries)
	return true, string.format("%d player(s):\n%s", #players, table.concat(entries, "\n"))
end

-- Re-execution without a toggle active: restore the camera and drop the loop.
function Feature.cleanup()
	ModMenu.State.followTarget = nil
	ModMenu.State.viewTarget = nil
	ModMenu.State.clearConnections("player.follow")
	local cam = camera()
	local humanoid = humanoidOf(localPlayer())
	if cam and humanoid then
		pcall(function() cam.CameraSubject = humanoid end)
	end
end
