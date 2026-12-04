-- tests/harness.lua
-- Mock Roblox/executor environment for offline tests of the pure core modules.
-- Loads real source files (staged by tests/run_tests.py) against these globals.

local json = require("./json")

local Harness = {}
Harness.results = {}
Harness.fs = {}
Harness.notifications = {}
Harness.failWrites = false
Harness.focusedTextBox = nil
Harness.inputHandlers = {}

-- ---------------------------------------------------------------------------
-- Primitives
-- ---------------------------------------------------------------------------

local enumMt = {
	__tostring = function(self)
		local typeName = self.EnumType and self.EnumType.Name or "Enum"
		return "Enum." .. tostring(typeName) .. "." .. tostring(self.Name)
	end,
}

-- Real EnumItems expose an Enum object in .EnumType (not a string). The Enum
-- object supports name indexing plus GetEnumItems(); keep the mock the same
-- shape so the explorer's resolution code is exercised, not worked around.
local enumTypes = {}
local function newEnum(typeName, preset)
	local enum = { Name = typeName, __enumType = true }
	local items = {}
	local byName = {}
	local known = {}
	for _, name in preset or {} do
		known[name] = true
	end
	function enum:GetEnumItems()
		local out = {}
		for index, item in items do
			out[index] = item
		end
		return out
	end
	setmetatable(enum, {
		__index = function(self, key)
			if type(key) ~= "string" or not known[key] then
				return nil
			end
			local item = byName[key]
			if item then
				return item
			end
			item = setmetatable({ Name = key, Value = #items + 1, EnumType = self, __enumItem = true }, enumMt)
			items[#items + 1] = item
			byName[key] = item
			return item
		end,
		__tostring = function(self)
			return "Enum." .. tostring(self.Name)
		end,
	})
	enumTypes[#enumTypes + 1] = enum
	for _, name in preset or {} do
		local _ = enum[name] -- force the lazy __index to create the item
	end
	return enum
end

local keyOrder = {
	"Unknown",
	"RightShift",
	"LeftShift",
	"RightControl",
	"LeftControl",
	"RightAlt",
	"LeftAlt",
	"Escape",
	"Tab",
	"Return",
	"KeypadEnter",
	"Space",
	"Backspace",
	"Delete",
	"Insert",
	"Home",
	"End",
	"PageUp",
	"PageDown",
	"Up",
	"Down",
	"Left",
	"Right",
	"F",
	"G",
	"H",
	"K",
	"W",
	"A",
	"S",
	"D",
	"E",
	"Q",
	"R",
	"T",
	"Y",
	"U",
	"I",
	"O",
	"P",
	"Z",
	"X",
	"C",
	"V",
	"B",
	"N",
	"M",
	"One",
	"Two",
	"Three",
}

local keyEnum = newEnum("KeyCode", keyOrder)
local keyMap = keyEnum
for index, name in keyOrder do
	keyMap[name].Value = index
end

Enum = {
	KeyCode = keyEnum,
	UserInputType = newEnum("UserInputType", { "MouseButton1", "MouseMovement", "Touch" }),
	AutomaticSize = newEnum("AutomaticSize", { "Y" }),
	SortOrder = newEnum("SortOrder", { "LayoutOrder" }),
	TextXAlignment = newEnum("TextXAlignment", { "Left", "Right" }),
	TextYAlignment = newEnum("TextYAlignment", { "Top", "Center" }),
	TextTruncate = newEnum("TextTruncate", { "AtEnd" }),
	CoreGuiType = newEnum("CoreGuiType", { "All", "PlayerList", "Health" }),
	Material = newEnum("Material", { "Plastic", "Wood", "Neon", "Glass", "Metal", "Air" }),
	Font = newEnum("Font", { "SourceSans", "Gotham", "GothamBold" }),
	ZIndexBehavior = newEnum("ZIndexBehavior", { "Sibling", "Global" }),
	ScaleType = newEnum("ScaleType", { "Stretch", "Slice", "Crop" }),
	EasingStyle = newEnum("EasingStyle", { "Linear", "Quad", "Quart", "Back" }),
	EasingDirection = newEnum("EasingDirection", { "In", "Out" }),
	HumanoidStateType = newEnum("HumanoidStateType", { "Running", "Freefall", "GettingUp", "Physics" }),
	QualityLevel = newEnum("QualityLevel", { "Automatic", "Level01" }),
	RaycastFilterType = newEnum("RaycastFilterType", { "Exclude", "Include" }),
	ActuatorRelativeTo = newEnum("ActuatorRelativeTo", { "Attachment0", "World" }),
}
function Enum.GetEnums()
	local out = {}
	for index, enum in enumTypes do
		out[index] = enum
	end
	return out
end

function typeof(value)
	if type(value) == "table" then
		if value.__enumItem then
			return "EnumItem"
		elseif value.__color then
			return "Color3"
		elseif value.__vector2 then
			return "Vector2"
		elseif value.__vector or value.__vector3 then
			return "Vector3"
		elseif value.__udim then
			return "UDim"
		elseif value.__udim2 then
			return "UDim2"
		elseif value.__cframe then
			return "CFrame"
		elseif value.__brickColor then
			return "BrickColor"
		elseif value.__numberRange then
			return "NumberRange"
		elseif value.__rect then
			return "Rect"
		elseif value.__instance then
			return "Instance"
		end
	end
	return type(value)
end

Color3 = {}
function Color3.new(r, g, b)
	return { R = r or 0, G = g or 0, B = b or 0, __color = true }
end
function Color3.fromRGB(r, g, b)
	return Color3.new((r or 0) / 255, (g or 0) / 255, (b or 0) / 255)
end

Vector2 = {}
function Vector2.new(x, y)
	return { X = x or 0, Y = y or 0, __vector2 = true }
end
Vector2.zero = Vector2.new(0, 0)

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

UDim = {}
function UDim.new(scale, offset)
	return { Scale = scale or 0, Offset = offset or 0, __udim = true }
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

BrickColor = {}
function BrickColor.new(value)
	if type(value) == "number" then
		return { Name = "Brick" .. tostring(value), Number = value, __brickColor = true }
	end
	return { Name = tostring(value or "Medium stone grey"), Number = 194, __brickColor = true }
end

NumberRange = {}
function NumberRange.new(minimum, maximum)
	return { Min = minimum or 0, Max = maximum or minimum or 0, __numberRange = true }
end

Rect = {}
function Rect.new(minX, minY, maxX, maxY)
	return {
		Min = Vector2.new(minX or 0, minY or 0),
		Max = Vector2.new(maxX or 0, maxY or 0),
		__rect = true,
	}
end

-- CFrame mock with a real 3x3 rotation matrix, so CFrame position edits can be
-- checked for rotation preservation.
local IDENTITY_ROTATION = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
local cframeMt = {}

local function rotationMul(a, b)
	return {
		a[1] * b[1] + a[2] * b[4] + a[3] * b[7],
		a[1] * b[2] + a[2] * b[5] + a[3] * b[8],
		a[1] * b[3] + a[2] * b[6] + a[3] * b[9],
		a[4] * b[1] + a[5] * b[4] + a[6] * b[7],
		a[4] * b[2] + a[5] * b[5] + a[6] * b[8],
		a[4] * b[3] + a[5] * b[6] + a[6] * b[9],
		a[7] * b[1] + a[8] * b[4] + a[9] * b[7],
		a[7] * b[2] + a[8] * b[5] + a[9] * b[8],
		a[7] * b[3] + a[8] * b[6] + a[9] * b[9],
	}
end

local function rotationApply(rotation, vector)
	return Vector3.new(
		rotation[1] * vector.X + rotation[2] * vector.Y + rotation[3] * vector.Z,
		rotation[4] * vector.X + rotation[5] * vector.Y + rotation[6] * vector.Z,
		rotation[7] * vector.X + rotation[8] * vector.Y + rotation[9] * vector.Z
	)
end

local function makeCFrame(position, rotation)
	return setmetatable({ Position = position, _rot = rotation, __cframe = true }, cframeMt)
end

cframeMt.__index = function(self, key)
	if key == "Rotation" then
		return makeCFrame(Vector3.zero, self._rot)
	elseif key == "X" then
		return self.Position.X
	elseif key == "Y" then
		return self.Position.Y
	elseif key == "Z" then
		return self.Position.Z
	elseif key == "LookVector" then
		return rotationApply(self._rot, Vector3.new(0, 0, -1))
	end
	return nil
end

cframeMt.__mul = function(a, b)
	if type(b) == "table" and b.__cframe then
		return makeCFrame(a.Position + rotationApply(a._rot, b.Position), rotationMul(a._rot, b._rot))
	elseif type(b) == "table" and b.__vector3 then
		return a.Position + rotationApply(a._rot, b)
	end
	return nil
end

CFrame = {}
function CFrame.new(a, b, c, d, e, f, g, h, i, j, k, l)
	if type(a) == "table" and a.__cframe then
		return makeCFrame(a.Position, a._rot)
	elseif type(a) == "table" then
		return makeCFrame(a, IDENTITY_ROTATION)
	elseif d ~= nil then
		return makeCFrame(Vector3.new(a, b, c), { d, e, f, g, h, i, j, k, l })
	end
	return makeCFrame(Vector3.new(a, b, c), IDENTITY_ROTATION)
end
CFrame.identity = CFrame.new(0, 0, 0)

-- Luau task scheduler: timers are queued and only fire when the harness asks,
-- so tests terminate deterministically. runDelayed() is bounded: a debounce
-- handler that keeps scheduling itself fails loudly instead of looping forever.
local deferred = {}
local delayed = {}
task = {
	spawn = function(fn, ...)
		return fn(...)
	end,
	defer = function(fn, ...)
		table.insert(deferred, { fn = fn, args = { ... } })
	end,
	delay = function(_seconds, fn, ...)
		table.insert(delayed, { fn = fn, args = { ... } })
		return nil
	end,
	wait = function()
		return 0
	end,
}
function Harness.runDeferred()
	local pending = deferred
	deferred = {}
	for _, item in pending do
		local ok, err = pcall(item.fn, table.unpack(item.args))
		if not ok then
			error(err, 0)
		end
	end
end
function Harness.runDelayed(maxPasses)
	local passes = 0
	while #delayed > 0 do
		passes += 1
		if passes > (maxPasses or 20) then
			delayed = {}
			error("task.delay loop detected (more than " .. tostring(maxPasses or 20) .. " passes)")
		end
		local pending = delayed
		delayed = {}
		for _, item in pending do
			local ok, err = pcall(item.fn, table.unpack(item.args))
			if not ok then
				error(err, 0)
			end
		end
	end
end

-- ---------------------------------------------------------------------------
-- File system (in-memory)
-- ---------------------------------------------------------------------------

isfile = function(path)
	return Harness.fs[path] ~= nil
end
readfile = function(path)
	local data = Harness.fs[path]
	if data == nil then
		error("no such file: " .. tostring(path))
	end
	return data
end
writefile = function(path, data)
	if Harness.failWrites then
		error("mock disk full")
	end
	Harness.fs[path] = data
end
delfile = function(path)
	Harness.fs[path] = nil
end
makefolder = function() end
isfolder = function()
	return false
end

Harness.warnings = {}
function warn(...)
	local parts = {}
	for index = 1, select("#", ...) do
		table.insert(parts, tostring((select(index, ...))))
	end
	table.insert(Harness.warnings, table.concat(parts, " "))
end
Harness.warn = warn

-- ---------------------------------------------------------------------------
-- Mock services + ModMenu root
-- ---------------------------------------------------------------------------

local function makeSignal()
	return {
		handlers = {},
		Connect = function(self, handler)
			table.insert(self.handlers, handler)
			return {
				Disconnect = function() end,
			}
		end,
	}
end

local inputBegan = makeSignal()
Harness.inputBegan = inputBegan

local userInputService = {
	InputBegan = inputBegan,
	InputChanged = makeSignal(),
	InputEnded = makeSignal(),
	GetFocusedTextBox = function()
		return Harness.focusedTextBox
	end,
	IsKeyDown = function()
		return false
	end,
}

local function makePlayer(name, extra)
	local player = {
		Name = name,
		DisplayName = name,
		AccountAge = 100,
		UserId = 1,
		Character = nil,
		IsA = function(self, className)
			return className == "Player"
		end,
	}
	if type(extra) == "table" then
		for key, value in extra do
			player[key] = value
		end
	end
	return player
end

local localPlayer = makePlayer("TestPlayer")
local playerList = { localPlayer }
function Harness.setPlayers(list)
	playerList = list
end
function Harness.addPlayer(player)
	table.insert(playerList, player)
end
Harness.makePlayer = makePlayer
Harness.localPlayer = localPlayer
local playersService = {
	LocalPlayer = localPlayer,
	GetPlayers = function()
		return playerList
	end,
	FindFirstChild = function(_self, name)
		for _, player in playerList do
			if player.Name == name then
				return player
			end
		end
		return nil
	end,
	PlayerAdded = makeSignal(),
	PlayerRemoving = makeSignal(),
}

Harness.userInputService = userInputService
Harness.playersService = playersService

local httpService = {
	JSONDecode = function(_self, raw)
		return json.decode(raw)
	end,
	JSONEncode = function(_self, value)
		return json.encode(value)
	end,
}

ModMenu = {}
ModMenu.Services = {
	HttpService = httpService,
	UserInputService = userInputService,
	Players = playersService,
}
ModMenu.Notify = function(title, text)
	table.insert(Harness.notifications, { title = title, text = text })
end

-- Luau's require sandboxes module globals, so expose everything a staged src
-- module needs to re-declare in its own environment (see tests/run_tests.py).
Harness.ModMenu = ModMenu
Harness.game = {
	PlaceId = 1,
	JobId = "test-job",
	PlaceVersion = 1,
	Name = "Test Game",
}
Harness.Enum = Enum
Harness.typeof = typeof
Harness.warn = warn
Harness.Color3 = Color3
Harness.Vector2 = Vector2
Harness.Vector3 = Vector3
Harness.UDim = UDim
Harness.UDim2 = UDim2
Harness.CFrame = CFrame
Harness.BrickColor = BrickColor
Harness.NumberRange = NumberRange
Harness.Rect = Rect
Harness.task = task
Harness.fsApi = {
	isfile = isfile,
	readfile = readfile,
	writefile = writefile,
	delfile = delfile,
	makefolder = makefolder,
	isfolder = isfolder,
}

function Harness.fireInput(keyName, gameProcessed)
	local key = keyMap[keyName]
	for _, handler in inputBegan.handlers do
		handler({ KeyCode = key, UserInputType = Enum.UserInputType.Keyboard }, gameProcessed == true)
	end
end

-- ---------------------------------------------------------------------------
-- Assertions / test runner
-- ---------------------------------------------------------------------------

function Harness.eq(actual, expected, message)
	if actual ~= expected then
		error(string.format("%s (expected %s, got %s)", message or "values differ", tostring(expected), tostring(actual)), 2)
	end
end

function Harness.truthy(value, message)
	if not value then
		error(message or "expected a truthy value", 2)
	end
end

function Harness.contains(haystack, needle, message)
	if type(haystack) ~= "string" or not string.find(haystack, needle, 1, true) then
		error((message or "string does not contain expected text") .. ": " .. tostring(needle), 2)
	end
end

function Harness.test(name, fn)
	local ok, err = pcall(fn)
	table.insert(Harness.results, { name = name, ok = ok, err = err })
	if ok then
		print("  ok   " .. name)
	else
		print("  FAIL " .. name .. ": " .. tostring(err))
	end
end

function Harness.finish()
	local failures = 0
	for _, result in Harness.results do
		if not result.ok then
			failures += 1
		end
	end
	print(string.format("%d test(s), %d failure(s)", #Harness.results, failures))
	if failures > 0 then
		error(string.format("%d test(s) failed", failures), 0)
	end
end

return Harness
