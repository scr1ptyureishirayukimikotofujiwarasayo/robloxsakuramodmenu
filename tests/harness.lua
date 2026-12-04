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
		return self.Name
	end,
}

local function enumItem(enumType, name, value)
	return setmetatable({ Name = name, Value = value, EnumType = enumType, __enumItem = true }, enumMt)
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

local keyMap = {}
for index, name in keyOrder do
	keyMap[name] = enumItem("KeyCode", name, index)
end
function keyMap.GetEnumItems(_self)
	local items = {}
	for _, name in keyOrder do
		table.insert(items, keyMap[name])
	end
	return items
end

Enum = {
	KeyCode = keyMap,
	UserInputType = {
		MouseButton1 = enumItem("UserInputType", "MouseButton1", 1),
		MouseMovement = enumItem("UserInputType", "MouseMovement", 2),
		Touch = enumItem("UserInputType", "Touch", 3),
	},
	AutomaticSize = { Y = enumItem("AutomaticSize", "Y", 2) },
	SortOrder = { LayoutOrder = enumItem("SortOrder", "LayoutOrder", 2) },
	TextXAlignment = { Left = enumItem("TextXAlignment", "Left", 1), Right = enumItem("TextXAlignment", "Right", 2) },
	TextYAlignment = { Top = enumItem("TextYAlignment", "Top", 1) },
	TextTruncate = { AtEnd = enumItem("TextTruncate", "AtEnd", 2) },
	CoreGuiType = setmetatable({}, {
		__index = function(_, name)
			return enumItem("CoreGuiType", name, 1)
		end,
	}),
}

function typeof(value)
	if type(value) == "table" then
		if value.__enumItem then
			return "EnumItem"
		elseif value.__color then
			return "Color3"
		elseif value.__vector then
			return "Vector3"
		elseif value.__udim2 then
			return "UDim2"
		end
	end
	return type(value)
end

Color3 = {}function Color3.new(r, g, b)
	return { R = r or 0, G = g or 0, B = b or 0, __color = true }
end
function Color3.fromRGB(r, g, b)
	return Color3.new((r or 0) / 255, (g or 0) / 255, (b or 0) / 255)
end

Vector3 = {}
function Vector3.new(x, y, z)
	return { X = x or 0, Y = y or 0, Z = z or 0, __vector = true }
end
Vector3.zero = Vector3.new(0, 0, 0)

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

CFrame = {}
function CFrame.new(x, y, z)
	if type(x) == "table" then
		return { Position = x, __cframe = true }
	end
	return { Position = Vector3.new(x, y, z), __cframe = true }
end

-- Luau task scheduler: timers never fire during these tests; defer runs when
-- the harness asks. This keeps test output deterministic.
local deferred = {}
task = {
	spawn = function(fn, ...)
		return fn(...)
	end,
	defer = function(fn, ...)
		table.insert(deferred, { fn = fn, args = { ... } })
	end,
	delay = function()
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
		pcall(item.fn, table.unpack(item.args))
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
Harness.Vector3 = Vector3
Harness.UDim = UDim
Harness.UDim2 = UDim2
Harness.CFrame = CFrame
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
