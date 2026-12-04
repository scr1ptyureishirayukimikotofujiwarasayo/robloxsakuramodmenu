--!strict
-- features/waypoints.luau
-- Named, per-PlaceId waypoint store + teleport and optional 3D markers.
-- The list logic lives in core/waypoints.luau (pure/tested); this module owns
-- the live character, Lighting/theme and workspace marker side effects.

local S = ModMenu.Services
local W = ModMenu.Waypoints

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Waypoints = {}
local Feature = ModMenu.Features.Waypoints

local function placeKey(): string
	local ok, key = pcall(function()
		return tostring(game.PlaceId)
	end)
	if ok and type(key) == "string" and key ~= "" and key ~= "nil" then
		return key
	end
	return "0"
end
Feature.placeKey = placeKey

local function root(): BasePart?
	local lp = S.Players.LocalPlayer
	local c = lp and lp.Character
	return if c then c:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function tpBypass(seconds: number?)
	local protection = ModMenu.Features and ModMenu.Features.Protection
	if protection and type(protection.bypass) == "function" then
		pcall(protection.bypass, seconds or 1)
	end
end

-- Ensure the canonical map and the legacy current-place alias point at the
-- same list. Called by every public entry point, so a place change within one
-- session (rare) can never mix two maps.
local function list()
	local State = ModMenu.State
	if type(State.waypointsByPlace) ~= "table" then
		State.waypointsByPlace = {}
	end
	local key = placeKey()
	local current = State.waypointsByPlace[key]
	if type(current) ~= "table" then
		current = {}
		State.waypointsByPlace[key] = current
	end
	State.waypoints = current
	return current
end

local function changed()
	if type(Feature.onChanged) == "function" then
		pcall(Feature.onChanged)
	end
end

local function persist()
	if ModMenu.Config and type(ModMenu.Config.save) == "function" then
		pcall(ModMenu.Config.save)
	end
end

function Feature.getList(): { any }
	return list()
end

function Feature.format(): string
	return W.format(list(), placeKey())
end

function Feature.names(): { string }
	return W.names(list())
end

function Feature.save(name: string?): (boolean, string)
	local r = root()
	if not r then
		return false, "No character to save a waypoint at"
	end
	local ok, message, waypoint = W.add(list(), name, r.Position, W.MAX)
	if not ok then
		ModMenu.Notify("Waypoint", message)
		return false, message
	end
	persist()
	Feature.refreshMarkers()
	changed()
	local label = if waypoint and waypoint.name then waypoint.name else tostring(name)
	ModMenu.Notify("Waypoint", string.format("%s: %s", if message == "updated" then "Updated" else "Saved", label))
	return true, string.format("%s waypoint %s", if message == "updated" then "Updated" else "Saved", label)
end

function Feature.goto_(query: any): (boolean, string)
	local l = list()
	local index = W.indexOf(l, query)
	if not index then
		return false, "Waypoint not found: " .. tostring(query)
	end
	local r = root()
	if not r then
		return false, "No character to teleport"
	end
	local waypoint = l[index]
	tpBypass(1)
	r.CFrame = CFrame.new(waypoint.position)
	return true, "Teleported to " .. waypoint.name
end

function Feature.remove(query: any): (boolean, string)
	local ok, message = W.remove(list(), query)
	if ok then
		persist()
		Feature.refreshMarkers()
		changed()
		ModMenu.Notify("Waypoint", message)
	end
	return ok, message
end

function Feature.clear(): (boolean, string)
	local count = W.clear(list())
	persist()
	Feature.refreshMarkers()
	changed()
	local message = string.format("Cleared %d waypoint(s) for this place", count)
	ModMenu.Notify("Waypoint", message)
	return true, message
end

-- ---------------------------------------------------------------------------
-- Optional world markers
-- ---------------------------------------------------------------------------

local function destroyMarkers()
	local folder = ModMenu.State.waypointMarkerFolder
	if folder then
		pcall(function() folder:Destroy() end)
	end
	ModMenu.State.waypointMarkerFolder = nil
end

function Feature.refreshMarkers()
	destroyMarkers()
	if ModMenu.State.toggles["waypoints.markers"] ~= true then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "ModMenuWaypointMarkers"
	folder.Parent = S.Workspace

	local accent = ModMenu.Theme and ModMenu.Theme.accent and ModMenu.Theme.accent() or Color3.fromRGB(255, 143, 180)
	for index, waypoint in list() do
		pcall(function()
			local marker = Instance.new("Part")
			marker.Name = "ModMenuWaypoint_" .. tostring(index)
			marker.Anchored = true
			marker.CanCollide = false
			marker.CanQuery = false
			marker.CanTouch = false
			marker.CastShadow = false
			marker.Size = Vector3.new(1.5, 1.5, 1.5)
			marker.Transparency = 0.35
			marker.Color = accent
			marker.Material = Enum.Material.Neon
			marker.Position = waypoint.position
			marker.Parent = folder

			local billboard = Instance.new("BillboardGui")
			billboard.Name = "Label"
			billboard.Adornee = marker
			billboard.AlwaysOnTop = true
			billboard.Size = UDim2.fromOffset(180, 24)
			billboard.StudsOffset = Vector3.new(0, 2, 0)
			billboard.Parent = marker

			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Text = waypoint.name
			label.TextColor3 = Color3.fromRGB(255, 248, 251)
			label.TextScaled = true
			label.Font = Enum.Font.GothamBold
			label.Parent = billboard
		end)
	end
	ModMenu.State.waypointMarkerFolder = folder
end

function Feature.setMarkers(_enabled: boolean)
	Feature.refreshMarkers()
end

function Feature.cleanup()
	destroyMarkers()
end

-- Backwards-compatible wrappers on Movement (older commands/UI used these).
local function installMovementWrappers()
	local Movement = ModMenu.Features and ModMenu.Features.Movement
	if not Movement then
		return
	end
	Movement.getWaypoints = function()
		return Feature.getList()
	end
	Movement.saveWaypoint = function(name: string?)
		Feature.save(name)
	end
	Movement.teleportWaypoint = function(index: number)
		Feature.goto_(index)
	end
end
installMovementWrappers()
