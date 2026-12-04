-- tests/roblox_mock.lua
-- Permissive Roblox environment used to load the whole dist bundle offline and
-- catch load-order / wiring errors (Instance building, init, palette setup).
-- It is intentionally shallow: properties accept any value, methods are stubs.

local json = require("./json")

local M = {}
local fs = {}
local notifications = {}
local warnings = {}

-- ---------------------------------------------------------------------------
-- Signals / instances
-- ---------------------------------------------------------------------------

local function signal()
	local handle = { handlers = {} }
	function handle:Connect(fn)
		table.insert(self.handlers, fn)
		local owner = self
		return {
			Disconnect = function()
				for index, existing in owner.handlers do
					if existing == fn then
						table.remove(owner.handlers, index)
						break
					end
				end
			end,
		}
	end
	function handle:Once(fn)
		return self:Connect(fn)
	end
	function handle:Wait()
		return nil
	end
	return handle
end

local EVENTS = {
	Activated = true,
	MouseEnter = true,
	MouseLeave = true,
	MouseButton1Down = true,
	MouseButton1Up = true,
	InputBegan = true,
	InputChanged = true,
	InputEnded = true,
	FocusLost = true,
	Focused = true,
	ChildAdded = true,
	ChildRemoved = true,
	CharacterAdded = true,
	CharacterRemoving = true,
	PlayerAdded = true,
	PlayerRemoving = true,
	RenderStepped = true,
	Heartbeat = true,
	Stepped = true,
}

local GUI_CLASSES = {
	Frame = true,
	ScrollingFrame = true,
	TextLabel = true,
	TextButton = true,
	ImageLabel = true,
	TextBox = true,
	ScreenGui = true,
	GuiObject = true,
}
local PART_CLASSES = { Part = true, MeshPart = true, HumanoidRootPart = true, BasePart = true }
local ALLOWED_EVENTS = EVENTS

local function newInstance(className)
	local object = {
		ClassName = className,
		Name = className,
		_children = {},
		_parent = nil,
		_propertySignals = {},
		_attributes = {},
		__instance = true,
	}

	local methods = {}

	function methods:IsA(classNameWanted)
		if self.ClassName == classNameWanted then
			return true
		end
		if classNameWanted == "Instance" then
			return true
		end
		if classNameWanted == "GuiObject" and GUI_CLASSES[self.ClassName] then
			return true
		end
		if classNameWanted == "BasePart" and PART_CLASSES[self.ClassName] then
			return true
		end
		if classNameWanted == "Humanoid" then
			return self.ClassName == "Humanoid"
		end
		if classNameWanted == "Player" then
			return self.ClassName == "Player"
		end
		if classNameWanted == "Terrain" then
			return self.ClassName == "Terrain"
		end
		return false
	end

	function methods:GetChildren()
		local copy = {}
		for index, child in self._children do
			copy[index] = child
		end
		return copy
	end

	function methods:GetDescendants()
		local out = {}
		for _, child in self._children do
			table.insert(out, child)
			for _, descendant in child:GetDescendants() do
				table.insert(out, descendant)
			end
		end
		return out
	end

	function methods:FindFirstChild(name, recursive)
		for _, child in self._children do
			if child.Name == name then
				return child
			end
		end
		if recursive then
			for _, child in self._children do
				local found = child:FindFirstChild(name, true)
				if found then
					return found
				end
			end
		end
		return nil
	end

	function methods:FindFirstChildWhichIsA(className, recursive)
		for _, child in self._children do
			if child:IsA(className) then
				return child
			end
		end
		if recursive then
			for _, child in self._children do
				local found = child:FindFirstChildWhichIsA(className, true)
				if found then
					return found
				end
			end
		end
		return nil
	end

	function methods:FindFirstChildOfClass(className)
		for _, child in self._children do
			if child.ClassName == className then
				return child
			end
		end
		return nil
	end

	function methods:FindFirstAncestorOfClass(className)
		local current = self._parent
		while current do
			if current.ClassName == className then
				return current
			end
			current = current._parent
		end
		return nil
	end

	function methods:WaitForChild(name)
		return self:FindFirstChild(name)
	end

	function methods:IsDescendantOf(ancestor)
		local current = self._parent
		while current do
			if current == ancestor then
				return true
			end
			current = current._parent
		end
		return false
	end

	function methods:GetPropertyChangedSignal(property)
		local cached = self._propertySignals[property]
		if not cached then
			cached = signal()
			self._propertySignals[property] = cached
		end
		return cached
	end

	function methods:Destroy()
		for _, child in self:GetChildren() do
			child:Destroy()
		end
		self._children = {}
		if self._parent then
			for index, child in self._parent._children do
				if child == self then
					table.remove(self._parent._children, index)
					break
				end
			end
		end
		self._parent = nil
		self._destroyed = true
	end

	function methods:SetAttribute(name, value)
		self._attributes[name] = value
	end

	function methods:GetAttribute(name)
		return self._attributes[name]
	end

	function methods:IsFocused()
		return self._focused == true
	end

	function methods:CaptureFocus()
		self._focused = true
	end

	function methods:ReleaseFocus()
		self._focused = false
	end

	function methods:Play()
		return nil
	end

	function methods:Cancel()
		return nil
	end

	local defaults = {
		Text = "",
		Visible = true,
		Enabled = true,
		IsLoaded = true,
		Transparency = 0,
		BackgroundTransparency = 0,
		AbsoluteSize = { X = 100, Y = 20 },
		AbsolutePosition = { X = 0, Y = 0 },
		CanvasPosition = { X = 0, Y = 0 },
	}
	for key, value in defaults do
		object[key] = value
	end
	if PART_CLASSES[className] then
		object.Transparency = 0
		object.CanCollide = true
		object.Anchored = false
		object.CanQuery = true
		object.CanTouch = true
		object.CastShadow = true
		object.Size = Vector3.new(4, 1, 2)
		object.Position = Vector3.new(0, 0, 0)
		object.CFrame = CFrame.new(0, 0, 0)
		object.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
		object.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
		object.Color = Color3.fromRGB(163, 162, 165)
		object.Material = Enum.Material.Plastic
	end
	if className == "Humanoid" then
		object.WalkSpeed = 16
		object.JumpPower = 50
		object.UseJumpPower = true
		object.HipHeight = 2
		object.Health = 100
		object.MaxHealth = 100
		object.PlatformStand = false
		object.FloorMaterial = Enum.Material.Plastic
		object.NameDisplayDistance = 100
		object.HealthDisplayDistance = 100
		object.ChangeState = function() end
		object.MoveTo = function() end
	end
	if className == "Terrain" then
		-- Terrain is not a BasePart; world tools must skip it.
		object.CanCollide = true
	end

	return setmetatable(object, {
		__index = function(self, key)
			if key == "Parent" then
				return rawget(self, "_parent")
			end
			local method = methods[key]
			if method then
				return method
			end
			if ALLOWED_EVENTS[key] then
				local event = signal()
				rawset(self, key, event)
				return event
			end
			return nil
		end,
		__newindex = function(self, key, value)
			if key == "Parent" then
				if value ~= nil and rawget(value, "_destroyed") then
					error("The Parent property of " .. tostring(self.Name) .. " is locked")
				end
				local old = rawget(self, "_parent")
				if old then
					for index, child in old._children do
						if child == self then
							table.remove(old._children, index)
							break
						end
					end
					local removed = old.ChildRemoved
					if removed then
						for _, handler in removed.handlers do
							handler(self)
						end
					end
				end
				rawset(self, "_parent", value)
				if value then
					table.insert(value._children, self)
					local added = value.ChildAdded
					if added then
						for _, handler in added.handlers do
							handler(self)
						end
					end
				end
				return
			end
			rawset(self, key, value)
		end,
	})
end

Instance = {
	new = function(className)
		return newInstance(className)
	end,
}

function typeof(value)
	if type(value) ~= "table" then
		return type(value)
	end
	if value.__enumItem then
		return "EnumItem"
	elseif value.__color then
		return "Color3"
	elseif value.__vector then
		return "Vector2"
	elseif value.__vector3 then
		return "Vector3"
	elseif value.__udim2 then
		return "UDim2"
	elseif value.__instance then
		return "Instance"
	end
	return "table"
end

-- ---------------------------------------------------------------------------
-- Data types
-- ---------------------------------------------------------------------------

local enumMt = {
	__tostring = function(self)
		return self.Name
	end,
}
local function enumItem(enumType, name, value)
	return setmetatable({ Name = name, Value = value or 1, EnumType = enumType, __enumItem = true }, enumMt)
end

local keyOrder = {
	"Unknown", "RightShift", "LeftShift", "RightControl", "LeftControl", "RightAlt", "LeftAlt",
	"Escape", "Tab", "Return", "KeypadEnter", "Space", "Backspace", "Delete", "Insert",
	"Home", "End", "PageUp", "PageDown", "Up", "Down", "Left", "Right",
	"F", "G", "H", "K", "W", "A", "S", "D", "E", "Q", "R", "T", "Y", "U", "I", "O", "P",
	"Z", "X", "C", "V", "B", "N", "M", "One", "Two", "Three",
}
local keyMap = {}
for index, name in keyOrder do
	keyMap[name] = enumItem("KeyCode", name, index)
end
function keyMap.GetEnumItems(_self)
	local out = {}
	for _, name in keyOrder do
		table.insert(out, keyMap[name])
	end
	return out
end

local function lazyEnum(enumType)
	return setmetatable({}, {
		__index = function(self, key)
			local item = enumItem(enumType, key)
			rawset(self, key, item)
			return item
		end,
	})
end

Enum = {
	KeyCode = keyMap,
	Font = lazyEnum("Font"),
	UserInputType = lazyEnum("UserInputType"),
	CoreGuiType = lazyEnum("CoreGuiType"),
	AutomaticSize = lazyEnum("AutomaticSize"),
	SortOrder = lazyEnum("SortOrder"),
	TextXAlignment = lazyEnum("TextXAlignment"),
	TextYAlignment = lazyEnum("TextYAlignment"),
	TextTruncate = lazyEnum("TextTruncate"),
	ScaleType = lazyEnum("ScaleType"),
	EasingStyle = lazyEnum("EasingStyle"),
	EasingDirection = lazyEnum("EasingDirection"),
	ActuatorRelativeTo = lazyEnum("ActuatorRelativeTo"),
	HumanoidStateType = lazyEnum("HumanoidStateType"),
	Material = lazyEnum("Material"),
	QualityLevel = lazyEnum("QualityLevel"),
	RaycastFilterType = lazyEnum("RaycastFilterType"),
}

Color3 = {}
function Color3.new(r, g, b)
	return {
		R = r or 0,
		G = g or 0,
		B = b or 0,
		__color = true,
		Lerp = function(self, other, alpha)
			return Color3.new(
				self.R + (other.R - self.R) * alpha,
				self.G + (other.G - self.G) * alpha,
				self.B + (other.B - self.B) * alpha
			)
		end,
	}
end
function Color3.fromRGB(r, g, b)
	return Color3.new((r or 0) / 255, (g or 0) / 255, (b or 0) / 255)
end

Vector2 = {}
function Vector2.new(x, y)
	return { X = x or 0, Y = y or 0, __vector = true }
end
local vectorMt = {}
vectorMt.__index = function(self, key)
	if key == "Magnitude" then
		return math.sqrt(self.X * self.X + self.Y * self.Y + self.Z * self.Z)
	elseif key == "Unit" then
		local magnitude = math.sqrt(self.X * self.X + self.Y * self.Y + self.Z * self.Z)
		if magnitude == 0 then
			return Vector3.new(0, 0, 0)
		end
		return Vector3.new(self.X / magnitude, self.Y / magnitude, self.Z / magnitude)
	elseif key == "Lerp" then
		return function(a, b, alpha)
			return Vector3.new(
				a.X + (b.X - a.X) * alpha,
				a.Y + (b.Y - a.Y) * alpha,
				a.Z + (b.Z - a.Z) * alpha
			)
		end
	end
	return nil
end
vectorMt.__add = function(a, b)
	return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
vectorMt.__sub = function(a, b)
	return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
vectorMt.__mul = function(a, b)
	if type(b) == "number" then
		return Vector3.new(a.X * b, a.Y * b, a.Z * b)
	end
	return Vector3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
Vector3 = {}
function Vector3.new(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0, __vector3 = true }, vectorMt)
end
Vector3.zero = Vector3.new(0, 0, 0)
Vector3.yAxis = Vector3.new(0, 1, 0)

CFrame = {}
function CFrame.new(x, y, z)
	if type(x) == "table" then
		return { Position = x }
	end
	return { Position = Vector3.new(x, y, z) }
end

UDim = {}
function UDim.new(scale, offset)
	return { Scale = scale or 0, Offset = offset or 0 }
end
UDim2 = {}
function UDim2.new(xs, xo, ys, yo)
	return { X = UDim.new(xs, xo), Y = UDim.new(ys, yo), __udim2 = true }
end
function UDim2.fromOffset(x, y)
	return UDim2.new(0, x, 0, y)
end
function UDim2.fromScale(x, y)
	return UDim2.new(x, 0, y, 0)
end

TweenInfo = { new = function() return {} end }
ColorSequence = { new = function() return {} end }

-- ---------------------------------------------------------------------------
-- game / services
-- ---------------------------------------------------------------------------

local services = {}

local function makeSignalService(extra)
	local service = extra or {}
	service.ChildAdded = service.ChildAdded or signal()
	service.ChildRemoved = service.ChildRemoved or signal()
	return service
end

local playerGui = newInstance("PlayerGui")
playerGui.Name = "PlayerGui"
local player = newInstance("Player")
player.Name = "TestPlayer"
player.PlayerGui = playerGui
playerGui.Parent = player
player.Backpack = newInstance("Backpack")
player.Backpack.Name = "Backpack"
player.Backpack.Parent = player
player.AccountAge = 100
player.UserId = 1
local mouseTarget = nil
local mouseObject = setmetatable({}, {
	__index = function(_, key)
		if key == "Target" then
			return mouseTarget
		elseif key == "Hit" then
			return CFrame.new(0, 0, 0)
		end
		return nil
	end,
})
function player:GetMouse()
	return mouseObject
end

local camera = newInstance("Camera")
camera.FieldOfView = 70
camera.CFrame = CFrame.new(0, 10, 0)

local workspaceService = newInstance("Workspace")
workspaceService.Name = "Workspace"
workspaceService.CurrentCamera = camera
workspaceService.Gravity = 196.2
workspaceService.FallenPartsDestroyHeight = -500
workspaceService.Raycast = function()
	return nil
end

local terrain = newInstance("Terrain")
terrain.Name = "Terrain"
terrain.Parent = workspaceService

local function makeCharacter(name)
	local model = newInstance("Model")
	model.Name = name or "TestCharacter"
	local humanoid = newInstance("Humanoid")
	humanoid.Name = "Humanoid"
	humanoid.Parent = model
	local root = newInstance("HumanoidRootPart")
	root.Name = "HumanoidRootPart"
	root.Position = Vector3.new(0, 5, 0)
	root.CFrame = CFrame.new(0, 5, 0)
	root.Parent = model
	return model, humanoid, root
end

local character, humanoid, root = makeCharacter()
player.Character = character
character.Parent = workspaceService

local playerList = { player }
local playersService = makeSignalService({
	LocalPlayer = player,
	GetPlayers = function()
		return playerList
	end,
	FindFirstChild = function(_self, name)
		for _, candidate in playerList do
			if candidate.Name == name then
				return candidate
			end
		end
		return nil
	end,
	PlayerAdded = signal(),
	PlayerRemoving = signal(),
})

local runService = {
	RenderStepped = signal(),
	Heartbeat = signal(),
	Stepped = signal(),
}

local userInputService = {
	InputBegan = signal(),
	InputChanged = signal(),
	InputEnded = signal(),
	GetFocusedTextBox = function()
		return M.focusedTextBox
	end,
	IsKeyDown = function(_self, key)
		if key and (key.Name == "LeftControl" or key.Name == "RightControl") then
			return M.ctrlDown == true
		end
		return false
	end,
	GetMouseLocation = function()
		return Vector2.new(0, 0)
	end,
}

local tweenService = {
	Create = function()
		return { Play = function() end, Cancel = function() end, Completed = signal() }
	end,
}

local coreGui = newInstance("CoreGui")

services.Players = playersService
services.RunService = runService
services.UserInputService = userInputService
services.TweenService = tweenService
services.StarterGui = {
	SetCore = function() end,
	SetCoreGuiEnabled = function() end,
}
services.Lighting = {
	Brightness = 1,
	ClockTime = 14,
	GlobalShadows = true,
	FogEnd = 1000,
	FogStart = 0,
}
services.TeleportService = {
	Teleport = function() end,
	TeleportToPlaceInstance = function() end,
}
services.HttpService = {
	JSONDecode = function(_self, raw)
		return json.decode(raw)
	end,
	JSONEncode = function(_self, value)
		return json.encode(value)
	end,
}
services.ReplicatedStorage = newInstance("ReplicatedStorage")
services.Workspace = workspaceService
services.SoundService = newInstance("SoundService")
services.TextService = {
	GetTextSize = function()
		return Vector2.new(40, 14)
	end,
}
services.GuiService = {
	GetGuiInset = function()
		return Vector2.new(0, 36)
	end,
}
services.CoreGui = coreGui

game = {
	PlaceId = 1,
	JobId = "test-job",
	GetService = function(_self, name)
		return services[name] or makeSignalService({})
	end,
	HttpGet = function(_self, url)
		if type(M.httpGet) == "function" then
			return M.httpGet(url)
		end
		return nil
	end,
	GetDescendants = function()
		return {}
	end,
}

-- Executor/file globals used by compat and config.
writefile = function(path, data)
	fs[path] = data
end
readfile = function(path)
	return fs[path]
end
isfile = function(path)
	return fs[path] ~= nil
end
delfile = function(path)
	fs[path] = nil
end
makefolder = function() end
isfolder = function()
	return false
end

warn = function(...)
	local parts = {}
	for index = 1, select("#", ...) do
		table.insert(parts, tostring((select(index, ...))))
	end
	table.insert(warnings, table.concat(parts, " "))
end

local taskDeferQueue = {}
task = {
	spawn = function(fn, ...)
		local ok, err = pcall(fn, ...)
		if not ok then
			error(err, 0)
		end
	end,
	defer = function(fn, ...)
		local args = { ... }
		table.insert(taskDeferQueue, function()
			fn(table.unpack(args))
		end)
	end,
	delay = function()
		return nil
	end,
	wait = function()
		return 0
	end,
}
function M.runDeferred()
	local pending = taskDeferQueue
	taskDeferQueue = {}
	for _, fn in pending do
		fn()
	end
end

ModMenu = {}

M.ModMenu = ModMenu
M.Enum = Enum
M.typeof = typeof
M.warn = warn
M.Color3 = Color3
M.Vector3 = Vector3
M.UDim = UDim
M.UDim2 = UDim2
M.CFrame = CFrame
M.task = task
M.fsApi = {
	isfile = isfile,
	readfile = readfile,
	writefile = writefile,
	delfile = delfile,
	makefolder = makefolder,
	isfolder = isfolder,
}
M.fs = fs
M.warnings = warnings
M.notifications = notifications
M.services = services
M.player = player
M.game = game
M.Instance = Instance
M.Vector2 = Vector2
M.TweenInfo = TweenInfo
M.ColorSequence = ColorSequence

M.ctrlDown = false
M.focusedTextBox = nil
M.httpGet = function()
	return nil
end
-- Test payloads are registered by name; the bundle calls loadstring(source) and
-- receives a closure that runs the registered Lua function. This keeps fake
-- payloads inside the test where they can touch M directly, while still
-- exercising the real fetch/compile/run/ownership code paths.
M.payloads = {}
local realLoadstring = loadstring
M.loadstring = function(source)
	local payload = M.payloads[source]
	if payload then
		return function()
			return payload()
		end
	end
	return realLoadstring(source)
end
M.camera = camera
M.workspace = workspaceService
M.playerGui = playerGui
M.terrain = terrain
M.makeCharacter = makeCharacter
M.parts = {}

function M.setMouseTarget(part)
	mouseTarget = part
end

function M.fireMouseClick()
	for _, handler in userInputService.InputBegan.handlers do
		handler({
			KeyCode = Enum.KeyCode.Unknown,
			UserInputType = Enum.UserInputType.MouseButton1,
		}, false)
	end
end

function M.addPlayer(name, withCharacter)
	local other = newInstance("Player")
	other.Name = name
	other.DisplayName = name
	other.AccountAge = 50
	other.UserId = 2
	if withCharacter ~= false then
		local model, otherHumanoid, otherRoot = makeCharacter(name .. "Character")
		other.Character = model
		model.Parent = workspaceService
		other._humanoid = otherHumanoid
		other._root = otherRoot
	end
	table.insert(playerList, other)
	return other
end

function M.removePlayer(target)
	for index, candidate in playerList do
		if candidate == target then
			table.remove(playerList, index)
			break
		end
	end
end

-- Create a ScreenGui under a container (PlayerGui by default) for foreign-GUI
-- ownership tests.
function M.addGui(name, parent)
	local gui = newInstance("ScreenGui")
	gui.Name = name or "Gui"
	gui.Parent = parent or playerGui
	return gui
end

-- Tiny per-file test aggregator for bundle-based suites.
M.results = {}
function M.test(name, fn)
	local ok, err = pcall(fn)
	table.insert(M.results, { name = name, ok = ok, err = err })
	if ok then
		print("  ok   " .. name)
	else
		print("  FAIL " .. name .. ": " .. tostring(err))
	end
end

function M.finishTests()
	local failures = 0
	for _, result in M.results do
		if not result.ok then
			failures += 1
		end
	end
	print(string.format("%d test(s), %d failure(s)", #M.results, failures))
	assert(failures == 0, string.format("%d bundle test(s) failed", failures))
end

function M.setCharacter(name)
	local old = player.Character
	local newCharacter = makeCharacter(name)
	player.Character = newCharacter
	newCharacter.Parent = workspaceService
	if old then
		old:Destroy()
	end
	local signalHandle = player.CharacterAdded
	for _, handler in signalHandle.handlers do
		handler(newCharacter)
	end
	M.runDeferred()
	return newCharacter
end

-- Add a world part under Workspace (not part of a character) for world tools.
function M.addWorldPart(name, extra)
	local part = newInstance("Part")
	part.Name = name or "WorldPart"
	part.Parent = workspaceService
	if type(extra) == "table" then
		for key, value in extra do
			part[key] = value
		end
	end
	table.insert(M.parts, part)
	return part
end

function M.fireHeartbeat(dt)
	for _, handler in runService.Heartbeat.handlers do
		handler(dt or 0.1)
	end
end

function M.firePropertyChanged(instance, property)
	local handle = instance._propertySignals and instance._propertySignals[property]
	if handle then
		for _, handler in handle.handlers do
			handler()
		end
	end
end

function M.fireRenderStepped(dt)
	for _, handler in runService.RenderStepped.handlers do
		handler(dt or 0.1)
	end
end

function M.fireStepped(dt)
	for _, handler in runService.Stepped.handlers do
		handler(dt or 0.1)
	end
end

function M.resetWarnings()
	table.clear(warnings)
end

function M.fireInput(keyName, gameProcessed)
	local key = keyMap[keyName]
	for _, handler in userInputService.InputBegan.handlers do
		handler({ KeyCode = key }, gameProcessed == true)
	end
end

return M
