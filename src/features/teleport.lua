--!strict
-- features/teleport.luau
local S = ModMenu.Services
local TeleportService = S.TeleportService
local Players = S.Players

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Teleport = {}

-- Open the protection bypass window (when the Protection module is loaded)
-- so the menu's own teleports are never reverted by anti-teleport.
local function tpBypass(seconds: number?)
	local prot = ModMenu.Features and ModMenu.Features.Protection
	if prot and prot.bypass then
		pcall(prot.bypass, seconds)
	end
end

ModMenu.Features.Teleport.toSpawn = function()
	local lp = S.Players.LocalPlayer
	local r = lp and lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	if not r then return end
	-- Spawns are often nested in a folder or named SP_Waypoint etc., so search
	-- the whole workspace by class rather than only a direct child by name.
	local sp = S.Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if sp then
		tpBypass(1)
		r.CFrame = sp.CFrame + Vector3.new(0, 3, 0)
	else
		ModMenu.Notify("Teleport", "No SpawnLocation found in this place")
	end
end

ModMenu.Features.Teleport.copyPosition = function()
	local lp = S.Players.LocalPlayer
	local r = lp and lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	if r then
		local pos = r.Position
		local text = string.format("%.2f, %.2f, %.2f", pos.X, pos.Y, pos.Z)
		if everyClipboard then
			everyClipboard(text)
			ModMenu.Notify("Position", "Copied: " .. text)
		else
			ModMenu.Notify("Position", "Clipboard unavailable. Position: " .. text)
		end
	end
end

local REJOIN_LOADSTRING = 'loadstring(game:HttpGet("' .. ModMenu.Config.repoBase .. 'loader.lua"))()'
local rejoinQueued = false

-- Exposed so a stuck queue (executor accepted the callback but teleport then
-- failed) can be cleared and the user can retry, and so tests can assert the
-- reset path.
ModMenu.Features.Teleport.resetRejoinQueue = function()
	rejoinQueued = false
end

ModMenu.Features.Teleport.rejoin = function(): (boolean, string)
	-- Teleports create a fresh DataModel: queue the loader so the menu
	-- rebuilds itself in the new session (needs executor teleport-queue support).
	-- util compat resolves queue_on_teleport under several executor names.
	-- `syn` may be userdata on some executors, so read it through the safe
	-- accessor instead of indexing it directly.
	local queue = queueteleport
		or queue_on_teleport
		or (ModMenu.Compat and ModMenu.Compat.getSyn and ModMenu.Compat.getSyn("queue_on_teleport"))
	local queued = false
	if queue then
		queued = pcall(queue, REJOIN_LOADSTRING)
		if queued then
			rejoinQueued = true
			-- If the teleport is silently rejected (server-side block), do not
			-- leave the queue flag stuck for the rest of the session.
			task.delay(10, function()
				rejoinQueued = false
			end)
		end
	else
		ModMenu.Notify("Rejoin", "This executor can't auto-run after rejoin. Enable auto-execute or rerun the script.")
	end

	local ok, err = pcall(function()
		local job = game.JobId
		local lp = S.Players.LocalPlayer
		if type(job) == "string" and job ~= "" then
			TeleportService:TeleportToPlaceInstance(game.PlaceId, job, lp)
		else
			TeleportService:Teleport(game.PlaceId, lp)
		end
	end)
	if not ok then
		-- A failed teleport must not leave the queue flag stuck for the rest of
		-- this session.
		rejoinQueued = false
		ModMenu.Notify("Rejoin", "Rejoin failed: " .. tostring(err))
		return false, "Rejoin failed: " .. tostring(err)
	end
	return true, if queued then "Rejoining (loader queued)" else "Rejoining"
end
