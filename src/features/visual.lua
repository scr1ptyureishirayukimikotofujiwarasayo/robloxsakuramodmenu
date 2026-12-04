--!strict
-- features/visual.luau
local S = ModMenu.Services
local Lighting = S.Lighting
local RunService = S.RunService
local Players = S.Players
local PlayerUtil = ModMenu.Players

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Visual = {}

-- Snapshot the Lighting properties we may change once, so disabling restores
-- the game's own values instead of hard-coded guesses.
local function lightingOriginal()
	if not ModMenu.State.lightingOriginal then
		ModMenu.State.lightingOriginal = {
			Brightness = Lighting.Brightness,
			ClockTime = Lighting.ClockTime,
			GlobalShadows = Lighting.GlobalShadows,
			FogEnd = Lighting.FogEnd,
			FogStart = Lighting.FogStart,
		}
	end
	return ModMenu.State.lightingOriginal
end

-- Fullbright and Remove Fog both touch fog, so recompute the whole Lighting
-- state from the current toggles rather than each one blindly overwriting.
-- Anti-Lag (world.luau) also writes into this state so the three do not fight.
local function refreshLighting()
	local o = lightingOriginal()
	local fullbright = ModMenu.State.toggles["visual.fullbright"] == true
	local removeFog = ModMenu.State.toggles["visual.removeFog"] == true
	local antiLag = ModMenu.State.toggles["world.antiLag"] == true

	Lighting.Brightness = if fullbright then 2 else o.Brightness
	Lighting.GlobalShadows = if (fullbright or antiLag) then false else o.GlobalShadows

	if fullbright then
		Lighting.ClockTime = 14
	elseif ModMenu.State.touched["visual.clock"] then
		Lighting.ClockTime = ModMenu.State.numbers["visual.clock"]
	else
		Lighting.ClockTime = o.ClockTime
	end

	if fullbright or removeFog or antiLag then
		Lighting.FogEnd = 1e5
		Lighting.FogStart = 0
	else
		Lighting.FogEnd = o.FogEnd
		Lighting.FogStart = o.FogStart
	end
end

-- Shared so the World tab's Anti-Lag can re-derive the same state instead of
-- clobbering it, and so restoring snapshots the map's real values. Re-applying
-- the lighting on load/respawn is not needed (toggles drive it).
ModMenu.Features.Visual.refreshLighting = refreshLighting

ModMenu.Features.Visual.fullbright = function(_enabled: boolean)
	refreshLighting()
end

ModMenu.Features.Visual.removeFog = function(_enabled: boolean)
	refreshLighting()
end

ModMenu.Features.Visual.setFOV = function(value: number)
	local cam = S.Workspace.CurrentCamera -- always read the live camera; a cached one goes stale after respawn/camera swaps
	if cam then
		if ModMenu.State.originalFOV == nil then
			ModMenu.State.originalFOV = cam.FieldOfView
		end
		cam.FieldOfView = value
	end
end

-- A respawn or a game camera swap resets FieldOfView to the game default.
-- Re-apply the slider only when the user actually touched it, mirroring the
-- movement-stat respawn hook. Registered once at module load (the connection
-- id lets compat tear it down on re-execution).
local function reapplyTouchedFOV()
	if ModMenu.State.touched["visual.fov"] ~= true then
		return
	end
	local value = ModMenu.State.numbers["visual.fov"]
	if type(value) ~= "number" or value ~= value then
		return
	end
	local cam = S.Workspace.CurrentCamera
	if not cam then
		return
	end
	if ModMenu.State.originalFOV == nil then
		ModMenu.State.originalFOV = cam.FieldOfView
	end
	if cam.FieldOfView ~= value then
		pcall(function()
			cam.FieldOfView = value
		end)
	end
end
ModMenu.Features.Visual.reapplyTouchedFOV = reapplyTouchedFOV

table.insert(
	ModMenu.State.getConnections("visual.fov"),
	Players.LocalPlayer.CharacterAdded:Connect(function()
		task.defer(reapplyTouchedFOV)
	end)
)
table.insert(
	ModMenu.State.getConnections("visual.fov"),
	S.Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		task.defer(reapplyTouchedFOV)
	end)
)

ModMenu.Features.Visual.setClockTime = function(value: number)
	-- The slider already stored `value`; just re-derive the Lighting state.
	refreshLighting()
end

-- Restore the game's FOV and Lighting snapshot. Called by compat.luau before
-- State is replaced on re-execution, and by Panic/Wipe paths. Slider state and
-- widgets are synced to the restored values and the touched flags are cleared,
-- so nothing is re-applied on the next respawn.
ModMenu.Features.Visual.restoreOriginals = function()
	local cam = S.Workspace.CurrentCamera
	local originalFOV = ModMenu.State.originalFOV
	if cam and originalFOV ~= nil then
		pcall(function()
			cam.FieldOfView = originalFOV
		end)
		if type(ModMenu.State.numbers) == "table" then
			ModMenu.State.numbers["visual.fov"] = originalFOV
		end
		local setter = ModMenu.UI and ModMenu.UI.sliderSet and ModMenu.UI.sliderSet["visual.fov"]
		if setter then
			pcall(setter, originalFOV)
		end
	end
	ModMenu.State.originalFOV = nil
	local original = ModMenu.State.lightingOriginal
	if original then
		pcall(function()
			Lighting.Brightness = original.Brightness
			Lighting.ClockTime = original.ClockTime
			Lighting.GlobalShadows = original.GlobalShadows
			Lighting.FogEnd = original.FogEnd
			Lighting.FogStart = original.FogStart
		end)
		if type(ModMenu.State.numbers) == "table" then
			ModMenu.State.numbers["visual.clock"] = original.ClockTime
		end
		local setter = ModMenu.UI and ModMenu.UI.sliderSet and ModMenu.UI.sliderSet["visual.clock"]
		if setter then
			pcall(setter, original.ClockTime)
		end
	end
	ModMenu.State.lightingOriginal = nil
	if type(ModMenu.State.touched) == "table" then
		ModMenu.State.touched["visual.fov"] = nil
		ModMenu.State.touched["visual.clock"] = nil
	end
end

-- ---------------------------------------------------------------------------
-- Player ESP
--
-- One Highlight + one BillboardGui per visible player, reused across scans and
-- destroyed on toggle-off, PlayerRemoving, respawn/character replacement and
-- re-execution. The scan is a throttled Heartbeat pass (4/s), not a per-frame
-- sweep, and label text only changes when its value changes.
-- ---------------------------------------------------------------------------

local ESP_ID = "visual.esp"
local ESP_SCAN_INTERVAL = 0.25
local ESP_HIGHLIGHT_NAME = "ModMenuESP"
local ESP_LABELS_NAME = "ModMenuESPLabels"

local function espOn(): boolean
	return ModMenu.State.toggles[ESP_ID] == true
end

local function localRoot(): BasePart?
	local lp = Players.LocalPlayer
	local char = lp and lp.Character
	return if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function espShouldShow(player: Player): (boolean, Model?, BasePart?)
	local lp = Players.LocalPlayer
	if player == lp then
		return false
	end
	if ModMenu.State.toggles["visual.espTeamCheck"] == true and PlayerUtil.sameTeam(lp, player) then
		return false
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	local maxDistance = ModMenu.State.numbers["visual.espMaxDistance"] or 0
	if maxDistance > 0 then
		local mine = localRoot()
		if mine then
			local distance = PlayerUtil.distanceBetween(mine.Position, root.Position)
			if distance and distance > maxDistance then
				return false
			end
		end
	end
	return true, character, root
end

local function destroyResource(instance: Instance?)
	if instance then
		pcall(function() instance:Destroy() end)
	end
end

-- Remove anything our ESP may have left on a character (including objects from
-- an older run whose State table is gone).
local function scrubCharacter(character: Model?)
	if not character then
		return
	end
	for _, name in { ESP_HIGHLIGHT_NAME, ESP_LABELS_NAME } do
		local old = character:FindFirstChild(name, true)
		if old then
			destroyResource(old)
		end
	end
end

local function cleanupPlayer(player: Player)
	local record = ModMenu.State.espObjects[player]
	if record then
		destroyResource(record.highlight)
		destroyResource(record.billboard)
		ModMenu.State.espObjects[player] = nil
	end
	scrubCharacter(player.Character)
end

local function cleanupAllESP()
	for player in ModMenu.State.espObjects do
		local record = ModMenu.State.espObjects[player]
		if record then
			destroyResource(record.highlight)
			destroyResource(record.billboard)
		end
	end
	table.clear(ModMenu.State.espObjects)
	for _, player in Players:GetPlayers() do
		scrubCharacter(player.Character)
	end
end
ModMenu.Features.Visual.cleanupESP = cleanupAllESP

local function makeLabel(parent: Instance, order: number, yOffset: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = "Line" .. tostring(order)
	label.Size = UDim2.new(1, 0, 0, 15)
	label.Position = UDim2.new(0, 0, 0, yOffset)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(255, 248, 251)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 12
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextStrokeTransparency = 0.3
	label.Text = ""
	label.Parent = parent
	return label
end

local function createRecord(character: Model, root: BasePart): any
	local highlight = Instance.new("Highlight")
	highlight.Name = ESP_HIGHLIGHT_NAME
	highlight.Adornee = character
	highlight.Parent = character

	local billboard = Instance.new("BillboardGui")
	billboard.Name = ESP_LABELS_NAME
	billboard.Adornee = root
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.Size = UDim2.fromOffset(190, 48)
	billboard.StudsOffset = Vector3.new(0, 2.5, 0)
	billboard.Parent = root

	local nameLabel = makeLabel(billboard, 1, 0)
	local healthLabel = makeLabel(billboard, 2, 15)
	local distanceLabel = makeLabel(billboard, 3, 30)
	return {
		character = character,
		highlight = highlight,
		billboard = billboard,
		nameLabel = nameLabel,
		healthLabel = healthLabel,
		distanceLabel = distanceLabel,
		lastName = nil,
		lastHealth = nil,
		lastDistance = nil,
	}
end

local function setLabel(label: TextLabel, text: string?, previous: string?)
	if text == nil then
		if label.Visible then
			label.Visible = false
		end
		return
	end
	if not label.Visible then
		label.Visible = true
	end
	if text ~= previous then
		label.Text = text
	end
end

local function updateRecord(record: any, player: Player, root: BasePart)
	local highlight = record.highlight
	if highlight then
		highlight.FillColor = ModMenu.Theme.accent()
		highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
		highlight.FillTransparency = math.clamp(ModMenu.State.numbers["visual.espFillTransparency"] or 0.5, 0, 1)
		highlight.OutlineTransparency = if ModMenu.State.toggles["visual.espOutline"] == false then 1 else 0
		highlight.Adornee = record.character
	end
	if record.billboard and record.billboard.Parent ~= root then
		record.billboard.Parent = root
		record.billboard.Adornee = root
	end

	local showName = ModMenu.State.toggles["visual.espNames"] ~= false
	local showHealth = ModMenu.State.toggles["visual.espHealth"] ~= false
	local showDistance = ModMenu.State.toggles["visual.espDistance"] ~= false

	local nameText: string? = nil
	if showName then
		local display = if player.DisplayName and player.DisplayName ~= player.Name then player.DisplayName else player.Name
		nameText = string.format("%s", display)
	end
	setLabel(record.nameLabel, nameText, record.lastName)
	record.lastName = nameText

	local healthText: string? = nil
	if showHealth then
		local humanoid = record.character and record.character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.MaxHealth > 0 then
			local health = math.max(0, humanoid.Health)
			healthText = string.format("%d/%d HP", math.floor(health + 0.5), math.floor(humanoid.MaxHealth + 0.5))
		end
	end
	setLabel(record.healthLabel, healthText, record.lastHealth)
	record.lastHealth = healthText

	local distanceText: string? = nil
	if showDistance then
		local mine = localRoot()
		if mine then
			local distance = PlayerUtil.distanceBetween(mine.Position, root.Position)
			if distance then
				distanceText = string.format("%d studs", math.floor(distance + 0.5))
			end
		end
	end
	setLabel(record.distanceLabel, distanceText, record.lastDistance)
	record.lastDistance = distanceText
end

local function scanESP()
	local players = Players:GetPlayers()
	local present: { [Player]: boolean } = {}
	for _, player in players do
		present[player] = true
	end
	for player in ModMenu.State.espObjects do
		if not present[player] then
			cleanupPlayer(player)
		end
	end
	if not espOn() then
		cleanupAllESP()
		return
	end
	for _, player in players do
		local show, character, root = espShouldShow(player)
		if show and character and root then
			local record = ModMenu.State.espObjects[player]
			if not record or record.character ~= character or not record.highlight or record.highlight.Parent == nil then
				cleanupPlayer(player)
				record = createRecord(character, root)
				ModMenu.State.espObjects[player] = record
			end
			updateRecord(record, player, root)
		else
			cleanupPlayer(player)
		end
	end
end

-- Immediate rescan for the ESP settings widgets/commands (scan is otherwise
-- throttled). Cheap enough to call on the occasional slider change.
ModMenu.Features.Visual.refreshESP = function()
	if espOn() then
		scanESP()
	end
end

ModMenu.Features.Visual.esp = function(enabled: boolean)
	ModMenu.State.clearConnections(ESP_ID)
	cleanupAllESP()
	if not enabled then
		return
	end
	scanESP()
	local removing = Players.PlayerRemoving:Connect(function(player: Player)
		cleanupPlayer(player)
	end)
	table.insert(ModMenu.State.getConnections(ESP_ID), removing)

	local nextScan = 0
	local conn = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now < nextScan then
			return
		end
		nextScan = now + ESP_SCAN_INTERVAL
		scanESP()
	end)
	table.insert(ModMenu.State.getConnections(ESP_ID), conn)
end
