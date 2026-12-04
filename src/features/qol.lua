--!strict
-- features/qol.luau
-- Anti-idle and server utilities that only use supported Roblox APIs.
-- Server hop intentionally uses TeleportService:Teleport (Roblox picks the
-- server); there is no public API to request the least-populated server, and
-- this menu never pretends otherwise.

local S = ModMenu.Services
local Players = S.Players
local RunService = S.RunService
local TeleportService = S.TeleportService

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.QoL = {}
local Feature = ModMenu.Features.QoL

local ANTI_IDLE_ID = "qol.antiIdle"
local MAX_JOBID_LENGTH = 64

local function trim(value: string): string
	return (string.gsub(string.gsub(value, "^%s+", ""), "%s+$", ""))
end

local function virtualUser(): any?
	local ok, service = pcall(function()
		return game:GetService("VirtualUser")
	end)
	if not ok or not service then
		return nil
	end
	local okCheck, usable = pcall(function()
		return typeof(service) == "Instance" and type(service.CaptureController) == "function"
	end)
	if okCheck and usable then
		return service
	end
	return nil
end

local function sendActivity(): boolean
	local vu = virtualUser()
	if not vu then
		return false
	end
	pcall(function()
		vu:CaptureController()
	end)
	-- Space key is the least intrusive activity signal; fall back to a click
	-- for executors whose VirtualUser only exposes the mouse API.
	local pressed = pcall(function()
		vu:ButtonDown(Enum.KeyCode.Space)
	end)
	if pressed then
		pcall(function()
			vu:ButtonUp(Enum.KeyCode.Space)
		end)
		return true
	end
	return pcall(function()
		vu:ClickButton1(Vector2.new(0, 0))
	end)
end

local function stopAntiIdle(message: string?)
	ModMenu.State.toggles[ANTI_IDLE_ID] = false
	local syncers = (ModMenu.UI and ModMenu.UI.toggleSync and ModMenu.UI.toggleSync[ANTI_IDLE_ID]) or {}
	for _, sync in syncers do
		pcall(sync, false)
	end
	ModMenu.State.clearConnections(ANTI_IDLE_ID)
	if ModMenu.Config and type(ModMenu.Config.save) == "function" then
		pcall(ModMenu.Config.save)
	end
	if message then
		ModMenu.Notify("Anti-Idle", message)
	end
end

function Feature.antiIdle(enabled: boolean)
	ModMenu.State.clearConnections(ANTI_IDLE_ID)
	if not enabled then
		return
	end
	if not virtualUser() then
		stopAntiIdle("This executor does not expose Roblox's VirtualUser service")
		return
	end

	local elapsed = 0
	local announced = false
	local conn = RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		local interval = math.clamp(ModMenu.State.numbers["qol.antiIdleInterval"] or 60, 5, 300)
		if elapsed < interval then
			return
		end
		elapsed = 0
		if not sendActivity() then
			stopAntiIdle("VirtualUser stopped responding; anti-idle disabled")
			return
		end
		if not announced then
			announced = true
			ModMenu.Notify("Anti-Idle", string.format("Sending activity every %.0f second(s)", interval))
		end
	end)
	table.insert(ModMenu.State.getConnections(ANTI_IDLE_ID), conn)
	ModMenu.Notify("Anti-Idle", "Enabled (uses VirtualUser; no server-side bypass)")
end

-- ---------------------------------------------------------------------------
-- Server info / navigation
-- ---------------------------------------------------------------------------

function Feature.jobId(): (boolean, string)
	local ok, job = pcall(function()
		return game.JobId
	end)
	if ok and type(job) == "string" and job ~= "" then
		return true, job
	end
	return false, "JobId is unavailable in this session (Studio/single-player or server hides it)"
end

function Feature.serverInfo(): (boolean, string)
	local parts: { string } = {}
	local okPlace, placeId = pcall(function()
		return game.PlaceId
	end)
	table.insert(parts, "PlaceId: " .. (if okPlace then tostring(placeId) else "unknown"))

	local okJob, job = Feature.jobId()
	table.insert(parts, "JobId: " .. (if okJob then job else "unavailable"))

	local okVersion, version = pcall(function()
		return game.PlaceVersion
	end)
	if okVersion and version ~= nil then
		table.insert(parts, "PlaceVersion: " .. tostring(version))
	end

	local okCount, count = pcall(function()
		return #Players:GetPlayers()
	end)
	if okCount then
		table.insert(parts, "Players: " .. tostring(count))
	end

	local okName, gameName = pcall(function()
		return game.Name
	end)
	if okName and type(gameName) == "string" and gameName ~= "" then
		table.insert(parts, "Game: " .. gameName)
	end
	return true, table.concat(parts, " | ")
end

function Feature.copyJobId(): (boolean, string)
	local ok, job = Feature.jobId()
	if not ok then
		return false, job
	end
	if everyClipboard then
		pcall(everyClipboard, job)
		return true, "Copied JobId: " .. job
	end
	return true, "JobId: " .. job .. " (clipboard unavailable)"
end

function Feature.joinJobId(raw: string?): (boolean, string)
	if type(raw) ~= "string" then
		return false, "JobId is required"
	end
	local job = trim(raw)
	if job == "" then
		return false, "JobId is required"
	end
	if #job > MAX_JOBID_LENGTH then
		return false, "JobId is too long"
	end
	if not string.match(job, "^[%w%-_]+$") then
		return false, "JobId contains invalid characters"
	end
	local lp = Players.LocalPlayer
	if not lp then
		return false, "No local player"
	end
	if not TeleportService then
		return false, "TeleportService is unavailable"
	end
	local okPlace, placeId = pcall(function()
		return game.PlaceId
	end)
	if not okPlace or not placeId then
		return false, "PlaceId is unavailable"
	end
	local ok, err = pcall(function()
		TeleportService:TeleportToPlaceInstance(placeId, job, lp)
	end)
	if not ok then
		return false, "Join failed: " .. tostring(err)
	end
	return true, "Requested join to JobId " .. job
end

function Feature.serverHop(): (boolean, string)
	local lp = Players.LocalPlayer
	if not lp then
		return false, "No local player"
	end
	if not TeleportService then
		return false, "TeleportService is unavailable"
	end
	local okPlace, placeId = pcall(function()
		return game.PlaceId
	end)
	if not okPlace or not placeId then
		return false, "PlaceId is unavailable"
	end
	local ok, err = pcall(function()
		TeleportService:Teleport(placeId, lp)
	end)
	if not ok then
		return false, "Server hop failed: " .. tostring(err)
	end
	return true, "Requested a fresh server (Roblox chooses it; no player-count filtering is possible from the client)"
end

function Feature.cleanup()
	ModMenu.State.clearConnections(ANTI_IDLE_ID)
end
