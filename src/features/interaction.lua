--!strict
-- features/interaction.luau
-- Auto Click Detectors / Auto Touch Parts.
--
-- The old loops rebuilt Workspace:GetDescendants() on every interval (which
-- can be as low as 0.05s). They now share a small cache that is rebuilt at most
-- once every CACHE_TTL seconds; the per-interval work only walks the cached
-- list and skips destroyed entries.

local S = ModMenu.Services
local RunService = S.RunService
local Workspace = S.Workspace
local Players = S.Players

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Interaction = {}

local CACHE_TTL = 3

local clickDetectors: { any } = {}
local touchTransmitters: { any } = {}
local cacheBuiltAt = -math.huge

local function clearCache()
	cacheBuiltAt = -math.huge
	table.clear(clickDetectors)
	table.clear(touchTransmitters)
end
ModMenu.Features.Interaction.clearCache = clearCache

local function refreshCache()
	local now = os.clock()
	if now - cacheBuiltAt < CACHE_TTL then
		return
	end
	cacheBuiltAt = now
	table.clear(clickDetectors)
	table.clear(touchTransmitters)
	for _, descendant in Workspace:GetDescendants() do
		if descendant:IsA("ClickDetector") then
			table.insert(clickDetectors, descendant)
		elseif descendant:IsA("TouchTransmitter") then
			table.insert(touchTransmitters, descendant)
		end
	end
end

local function root(): BasePart?
	local lp = Players.LocalPlayer
	local c = lp and lp.Character
	return if c then c:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function interval(): number
	return math.max(0.05, ModMenu.State.numbers["interaction.interval"] or 1)
end

-- Executor global is missing: turn the toggle back off (UI included) and say so.
local function disableToggle(id: string, what: string)
	ModMenu.State.toggles[id] = false
	local syncers = (ModMenu.UI and ModMenu.UI.toggleSync and ModMenu.UI.toggleSync[id]) or {}
	for _, sync in syncers do
		pcall(sync, false)
	end
	pcall(ModMenu.Config.save)
	ModMenu.Notify("Interaction", what .. " is not supported by this executor")
end

ModMenu.Features.Interaction.clickDetectorLoop = function(enabled: boolean)
	local id = "interaction.clickDetectors"
	ModMenu.State.clearConnections(id)
	if not enabled then
		return
	end
	if type(fireclickdetector) ~= "function" then
		disableToggle(id, "fireclickdetector")
		return
	end
	clearCache()
	local fire = fireclickdetector :: any
	local acc = 0
	local announced = false
	local conn = RunService.Heartbeat:Connect(function(dt: number)
		acc += dt
		if acc < interval() then
			return
		end
		acc = 0
		refreshCache()
		local fired = 0
		for _, detector in clickDetectors do
			if detector.Parent then
				-- fireclickdetector(detector, distance: number?, clickOption?)
				pcall(fire, detector, 0)
				fired += 1
			end
		end
		if not announced then
			announced = true
			ModMenu.Notify("Interaction", string.format("Fired %d click detector(s)", fired))
		end
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Interaction.touchInterestLoop = function(enabled: boolean)
	local id = "interaction.touch"
	ModMenu.State.clearConnections(id)
	if not enabled then
		return
	end
	if type(firetouchinterest) ~= "function" then
		disableToggle(id, "firetouchinterest")
		return
	end
	clearCache()
	local fire = firetouchinterest :: any
	local acc = 0
	local announced = false
	local conn = RunService.Heartbeat:Connect(function(dt: number)
		acc += dt
		if acc < interval() then
			return
		end
		acc = 0
		refreshCache()
		local r = root()
		local lp = Players.LocalPlayer
		local char = lp and lp.Character
		local fired = 0
		for _, transmitter in touchTransmitters do
			local part = transmitter.Parent
			if part and part:IsA("BasePart") then
				-- Never fire touch events on our own character.
				if not (char and (part == char or part:IsDescendantOf(char))) then
					local toucher = if r and r.Parent then r else part
					-- Signature is (partBeingTouched, toucher, state).
					pcall(fire, part, toucher, 0) -- touch begin
					pcall(fire, part, toucher, 1) -- touch end
					fired += 1
				end
			end
		end
		if not announced then
			announced = true
			ModMenu.Notify("Interaction", string.format("Touched %d part(s)", fired))
		end
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end
