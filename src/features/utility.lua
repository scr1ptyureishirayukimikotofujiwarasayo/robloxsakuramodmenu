--!strict
-- features/utility.luau
local S = ModMenu.Services

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Utility = {}
ModMenu.State.hiddenParts = ModMenu.State.hiddenParts or {}
ModMenu.State.workspaceVisibilityOriginal = ModMenu.State.workspaceVisibilityOriginal or {}
ModMenu.State.lockedPartsOriginal = ModMenu.State.lockedPartsOriginal or {}

-- True for any part in a character/NPC rig (it has a Humanoid model ancestor).
-- World tools must skip these: anchoring a character freezes it, and hiding it
-- makes players invisible.
local function isCharacterPart(part: BasePart): boolean
	local model = part:FindFirstAncestorOfClass("Model")
	return model ~= nil and model:FindFirstChildOfClass("Humanoid") ~= nil
end

-- Click TP / Delete / tool grabber connections handled via movement clickTeleport id and utility ids.

local function isTerrain(part: Instance?): boolean
	if not part then
		return false
	end
	local ok, terrain = pcall(function()
		return part:IsA("Terrain")
	end)
	return ok and terrain == true
end

-- Restore one hidden part. The original parent may itself have been destroyed
-- (or had its parent locked) while the part was hidden; fall back to Workspace
-- instead of throwing and losing the part for the rest of the session.
local function restoreHiddenPart(part: Instance, record: any)
	if not part or part.Parent ~= nil then
		return
	end
	local originalParent = if type(record) == "table" then record.parent else record
	if typeof(originalParent) == "Instance" then
		local ok = pcall(function()
			part.Parent = originalParent
		end)
		if ok and part.Parent ~= nil then
			return
		end
	end
	pcall(function()
		part.Parent = S.Workspace
	end)
end

ModMenu.Features.Utility.clickDelete = function(enabled: boolean)
	local id = "utility.clickDelete"
	ModMenu.State.clearConnections(id)
	ModMenu.State.hiddenParts = ModMenu.State.hiddenParts or {}
	if not enabled then
		-- Restore every part individually: one stale/destroyed parent must not
		-- abort the rest of the loop.
		for part, record in ModMenu.State.hiddenParts do
			restoreHiddenPart(part, record)
		end
		table.clear(ModMenu.State.hiddenParts)
		return
	end
	local lp = S.Players.LocalPlayer
	if not lp then return end
	local mouse = lp:GetMouse()
	-- UserInputService instead of mouse.Button1Down so a click already consumed
	-- by the menu/GUI (gameProcessed) does not delete the part behind the window.
	local conn = S.UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		local target = mouse.Target
		-- Never delete parts of a character rig (ours or another player's):
		-- hiding a player's limb client-side is not what "click delete" means.
		-- Terrain cannot be unparented and has no per-part restore.
		if target and target:IsA("BasePart") and not isTerrain(target) and not isCharacterPart(target) then
			if target.Parent ~= nil and ModMenu.State.hiddenParts[target] == nil then
				ModMenu.State.hiddenParts[target] = { parent = target.Parent }
				pcall(function()
					target.Parent = nil
				end)
			end
		end
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Utility.toolGrabber = function(enabled: boolean)
	local id = "utility.toolGrabber"
	ModMenu.State.clearConnections(id)
	if not enabled then return end
	local function grab()
		local lp = S.Players.LocalPlayer
		if not lp then return end
		local bp = lp:FindFirstChild("Backpack")
		if not bp then return end
		for _, obj in S.Workspace:GetChildren() do
			if obj:IsA("Tool") or obj:IsA("HopperBin") then
				pcall(function() obj.Parent = bp end)
			end
		end
	end
	grab()
	local conn = S.Workspace.ChildAdded:Connect(function(child)
		if child:IsA("Tool") or child:IsA("HopperBin") then
			-- task.defer instead of task.wait: still runs after the child is
			-- fully parented, but never yields inside the event handler.
			task.defer(function()
				if not enabled then return end
				local lp = S.Players.LocalPlayer
				if not lp then return end
				local bp = lp:FindFirstChild("Backpack")
				if bp then pcall(function() child.Parent = bp end) end
			end)
		end
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

local WORKSPACE_VISIBILITY_ID = "utility.workspaceVisibility"

local function workspaceVisibilityDefault(): number
	local entry = ModMenu.Actions and ModMenu.Actions.registry and ModMenu.Actions.registry[WORKSPACE_VISIBILITY_ID]
	if entry and type(entry.initial) == "number" then
		return entry.initial
	end
	return 1
end

-- Push the restored value into canonical state and the slider widget without
-- marking it touched or firing the feature again.
local function syncWorkspaceVisibility(value: number)
	ModMenu.State.numbers[WORKSPACE_VISIBILITY_ID] = value
	ModMenu.State.touched[WORKSPACE_VISIBILITY_ID] = nil
	local setter = ModMenu.UI and ModMenu.UI.sliderSet and ModMenu.UI.sliderSet[WORKSPACE_VISIBILITY_ID]
	if setter then
		pcall(setter, value)
	end
end

ModMenu.Features.Utility.workspaceVisibility = function(value: number)
	value = math.clamp(value, 0, 1)
	ModMenu.State.workspaceVisibilityOriginal = ModMenu.State.workspaceVisibilityOriginal or {}
	if next(ModMenu.State.workspaceVisibilityOriginal) == nil then
		for _, part in S.Workspace:GetDescendants() do
			local ok, isPart = pcall(function()
				return part:IsA("BasePart") and not isTerrain(part) and not isCharacterPart(part)
			end)
			if ok and isPart then
				local okRead, transparency = pcall(function()
					return part.Transparency
				end)
				if okRead and type(transparency) == "number" then
					ModMenu.State.workspaceVisibilityOriginal[part] = transparency
				end
			end
		end
	end
	for part, original in ModMenu.State.workspaceVisibilityOriginal do
		pcall(function()
			if part.Parent then
				part.Transparency = original + (1 - original) * (1 - value)
			end
		end)
	end
end

ModMenu.Features.Utility.restoreWorkspaceVisibility = function()
	ModMenu.State.workspaceVisibilityOriginal = ModMenu.State.workspaceVisibilityOriginal or {}
	for part, original in ModMenu.State.workspaceVisibilityOriginal do
		pcall(function()
			if part.Parent then
				part.Transparency = original
			end
		end)
	end
	table.clear(ModMenu.State.workspaceVisibilityOriginal)
	-- Restoring is a state transition, not just a visual one: reset the slider
	-- value, clear the touched flag and update the widget so a respawn/wipe
	-- cannot re-apply the faded value.
	syncWorkspaceVisibility(workspaceVisibilityDefault())
end

ModMenu.Features.Utility.lockWorkspace = function(enabled: boolean)
	ModMenu.State.lockedPartsOriginal = ModMenu.State.lockedPartsOriginal or {}
	if enabled then
		if next(ModMenu.State.lockedPartsOriginal) == nil then
			for _, part in S.Workspace:GetDescendants() do
				local ok, isPart = pcall(function()
					return part:IsA("BasePart") and not isTerrain(part) and not isCharacterPart(part)
				end)
				if ok and isPart then
					local okRead, anchored = pcall(function()
						return part.Anchored
					end)
					pcall(function()
						part.Anchored = true
					end)
					if okRead then
						ModMenu.State.lockedPartsOriginal[part] = anchored
					end
				end
			end
		end
	else
		for part, original in ModMenu.State.lockedPartsOriginal do
			pcall(function()
				if part.Parent then
					part.Anchored = original
				end
			end)
		end
		table.clear(ModMenu.State.lockedPartsOriginal)
	end
end

ModMenu.Features.Utility.reach = function(enabled: boolean)
	local id = "utility.reach"
	ModMenu.State.clearConnections(id)
	if ModMenu.State.reachOriginal == nil then ModMenu.State.reachOriginal = {} end
	if not enabled then
		for handle, size in ModMenu.State.reachOriginal do
			if handle and handle.Parent then
				handle.Size = size
			end
		end
		table.clear(ModMenu.State.reachOriginal)
		return
	end
	local function applyReach()
		local lp = S.Players.LocalPlayer
		if not lp then return end
		local char = lp.Character
		if not char then return end
		local tool = char:FindFirstChildOfClass("Tool")
		local backpack = lp:FindFirstChild("Backpack")
		if not tool and backpack then tool = backpack:FindFirstChildOfClass("Tool") end
		if not tool then return end
		for _, part in tool:GetDescendants() do
			if part:IsA("BasePart") and part.Name:lower():find("handle") then
				if ModMenu.State.reachOriginal[part] == nil then
					ModMenu.State.reachOriginal[part] = part.Size
				end
				-- Vector3 * Vector3 is not a valid operation in Roblox (it throws
				-- "attempt to perform arithmetic (mul) on Vector3 and Vector3"),
				-- so the scale factor is applied component by component.
				local original = ModMenu.State.reachOriginal[part]
				part.Size = Vector3.new(original.X * 4, original.Y * 4, original.Z * 8)
			end
		end
	end
	applyReach()
	-- Throttled Heartbeat sweep: resizing handles every frame is wasted work
	-- for a tool that changes only on equip.
	local nextScan = 0
	local conn = S.RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now < nextScan then return end
		nextScan = now + 0.1
		applyReach()
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Utility.feCheck = function()
	-- Client replication is always filtered in modern Roblox; there is no
	-- exploitable "FE off" state, so report that plainly instead of reading a
	-- property that no longer reflects anything useful.
	ModMenu.Notify("Filtering", "FilteringEnabled is always on (client replication is filtered)")
end

ModMenu.Features.Utility.playerInfo = function(targetName: string?)
	local target = targetName and S.Players:FindFirstChild(targetName) or S.Players.LocalPlayer
	if not target then
		ModMenu.Notify("Info", "Player not found")
		return
	end
	ModMenu.Notify("Player Info", string.format("%s | Age: %d | Id: %d", target.Name, target.AccountAge, target.UserId))
end
