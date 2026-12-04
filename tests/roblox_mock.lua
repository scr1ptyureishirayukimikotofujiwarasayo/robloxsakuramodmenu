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
	ReturnPressed = true,
	ChildAdded = true,
	ChildRemoved = true,
	DescendantAdded = true,
	DescendantRemoving = true,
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

-- Approximate the Roblox inheritance chain for the classes the menu/test suite
-- uses. IsA(base) must work for /isa base-class resolution and property maps.
local BASE_CLASSES = {
	Instance = { "Instance" },
	Part = { "BasePart", "PVInstance" },
	MeshPart = { "BasePart", "PVInstance" },
	WedgePart = { "BasePart", "PVInstance" },
	TrussPart = { "BasePart", "PVInstance" },
	HumanoidRootPart = { "BasePart", "PVInstance" },
	Terrain = { "BasePart", "PVInstance" },
	Model = { "PVInstance" },
	Frame = { "GuiObject", "GuiBase2d" },
	ScrollingFrame = { "GuiObject", "GuiBase2d" },
	TextLabel = { "GuiObject", "GuiBase2d" },
	TextButton = { "GuiButton", "GuiObject", "GuiBase2d" },
	TextBox = { "GuiObject", "GuiBase2d" },
	ImageLabel = { "GuiObject", "GuiBase2d" },
	ImageButton = { "GuiButton", "GuiObject", "GuiBase2d" },
	ScreenGui = { "LayerCollector" },
	Script = { "LuaSourceContainer", "BaseScript" },
	LocalScript = { "LuaSourceContainer", "BaseScript" },
	ModuleScript = { "LuaSourceContainer" },
	RemoteEvent = { "BaseRemoteEvent" },
	UnreliableRemoteEvent = { "BaseRemoteEvent" },
	BindableEvent = { "Instance" },
	BindableFunction = { "Instance" },
	StringValue = { "ValueBase" },
	NumberValue = { "ValueBase" },
	BoolValue = { "ValueBase" },
	ObjectValue = { "ValueBase" },
	CFrameValue = { "ValueBase" },
	Color3Value = { "ValueBase" },
	PointLight = { "Light" },
	SpotLight = { "Light" },
	SurfaceLight = { "Light" },
	Attachment = { "Instance" },
	ParticleEmitter = { "Instance" },
	Humanoid = { "Instance" },
	Player = { "Instance" },
	Team = { "Instance" },
	Sound = { "Instance" },
	Folder = { "Instance" },
}

local function baseClassesOf(class)
	return BASE_CLASSES[class]
end

local function collectSubtree(node, out)
	out[#out + 1] = node
	for _, child in node._children or {} do
		collectSubtree(child, out)
	end
	return out
end

-- Strict property typing for the mock. The real client raises
-- "Unable to assign property X. Color3 expected, got function" (and similar)
-- while a permissive mock silently accepts any value. These rules cover the
-- GUI/theme surface used by the menu and the native Dex explorer.
local COLOR3_PROPERTIES = {
	BackgroundColor3 = true,
	BorderColor3 = true,
	TextColor3 = true,
	TextStrokeColor3 = true,
	PlaceholderColor3 = true,
	ImageColor3 = true,
	ScrollBarImageColor3 = true,
	SelectionColor3 = true,
}
local STRING_PROPERTIES = {
	Name = true,
	Text = true,
	PlaceholderText = true,
	DisplayName = true,
	Image = true,
	Texture = true,
	TextureID = true,
	TextureId = true,
	MeshId = true,
	SoundId = true,
	ToolTip = true,
	ActionText = true,
	ObjectText = true,
}
local BOOLEAN_PROPERTIES = {
	Visible = true,
	Enabled = true,
	ClipsDescendants = true,
	AutoButtonColor = true,
	ClearTextOnFocus = true,
	MultiLine = true,
	IgnoreGuiInset = true,
	ResetOnSpawn = true,
	Selectable = true,
	RichText = true,
	TextWrapped = true,
	TextScaled = true,
	Active = true,
	Modal = true,
	TextEditable = true,
	CanCollide = true,
	Anchored = true,
	CanQuery = true,
	CanTouch = true,
	CastShadow = true,
	Massless = true,
	Locked = true,
	UseJumpPower = true,
	PlatformStand = true,
	AutoRotate = true,
	AutoJumpEnabled = true,
	Sit = true,
	GlobalShadows = true,
}
local NUMBER_PROPERTIES = {
	DisplayOrder = true,
	TextSize = true,
	BorderSizePixel = true,
	BackgroundTransparency = true,
	Transparency = true,
	TextTransparency = true,
	TextStrokeTransparency = true,
	ImageTransparency = true,
	ScrollBarThickness = true,
	Thickness = true,
	LayoutOrder = true,
	ZIndex = true,
	Rotation = true,
	Reflectance = true,
	Volume = true,
	Pitch = true,
	PlaybackSpeed = true,
	TimePosition = true,
	Rate = true,
	Lifetime = true,
	Speed = true,
	FieldOfView = true,
	Brightness = true,
	ClockTime = true,
	FogEnd = true,
	FogStart = true,
	ExposureCompensation = true,
	Health = true,
	MaxHealth = true,
	WalkSpeed = true,
	JumpPower = true,
	JumpHeight = true,
	HipHeight = true,
	Gravity = true,
	Scale = true,
	LineHeight = true,
	AccountAge = true,
	UserId = true,
}
local ENUM_PROPERTIES = {
	Font = true,
	TextXAlignment = true,
	TextYAlignment = true,
	TextTruncate = true,
	ZIndexBehavior = true,
	EasingStyle = true,
	EasingDirection = true,
	Material = true,
	ScaleType = true,
	QualityLevel = true,
	RaycastFilterType = true,
	AutomaticSize = true,
	SortOrder = true,
	HumanoidStateType = true,
	ActuatorRelativeTo = true,
	FillDirection = true,
	HorizontalAlignment = true,
	VerticalAlignment = true,
}
local VECTOR2_PROPERTIES = {
	AnchorPoint = true,
	CanvasPosition = true,
	ImageRectOffset = true,
	ImageRectSize = true,
}
local UDIM2_PROPERTIES = {
	CanvasSize = true,
}
local UDIM_PROPERTIES = {
	CornerRadius = true,
	Padding = true,
	PaddingLeft = true,
	PaddingRight = true,
	PaddingTop = true,
	PaddingBottom = true,
}

local function expectedPropertyType(class, key)
	if COLOR3_PROPERTIES[key] then
		return "Color3"
	elseif key == "Color" then
		-- UIGradient.Color is a ColorSequence; everything else with Color in
		-- this mock (BasePart, UIStroke, ...) is a Color3.
		if class == "UIGradient" then
			return nil
		end
		return "Color3"
	elseif STRING_PROPERTIES[key] then
		return "string"
	elseif BOOLEAN_PROPERTIES[key] then
		return "boolean"
	elseif NUMBER_PROPERTIES[key] then
		return "number"
	elseif ENUM_PROPERTIES[key] then
		return "EnumItem"
	elseif VECTOR2_PROPERTIES[key] then
		return "Vector2"
	elseif UDIM2_PROPERTIES[key] then
		return "UDim2"
	elseif UDIM_PROPERTIES[key] then
		return "UDim"
	elseif key == "CFrame" or key == "WorldPivot" or key == "Focus" then
		return "CFrame"
	elseif key == "AssemblyLinearVelocity" or key == "AssemblyAngularVelocity" or key == "Velocity" or key == "MaxForce" or key == "Orientation" then
		return "Vector3"
	elseif key == "Position" or key == "Size" then
		if GUI_CLASSES[class] then
			return "UDim2"
		elseif PART_CLASSES[class] or class == "Attachment" or class == "BodyPosition" or class == "BodyVelocity" then
			return "Vector3"
		end
	end
	return nil
end

local function validateProperty(instance, key, value)
	if value == nil then
		return
	end
	local expected = expectedPropertyType(instance.ClassName, key)
	if expected ~= nil then
		local actual = typeof(value)
		if actual ~= expected then
			error(string.format(
				"Unable to assign property %s. %s expected, got %s",
				tostring(key),
				expected,
				actual
			), 3)
		end
	end
end

local function signalOf(instance, name)
	local signalValue = instance[name]
	if signalValue and signalValue.handlers then
		return signalValue
	end
	return nil
end

local function fireAncestors(start, eventName, target)
	local current = start
	local guard = 0
	while current and guard < 2000 do
		guard += 1
		local handle = signalOf(current, eventName)
		if handle then
			for _, handler in handle.handlers do
				handler(target)
			end
		end
		current = current.Parent
	end
end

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
		local bases = baseClassesOf(self.ClassName)
		if bases then
			for _, base in bases do
				if base == classNameWanted then
					return true
				end
			end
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
		if rawget(self, "_destroyed") then
			return
		end
		for _, child in self:GetChildren() do
			child:Destroy()
		end
		self._children = {}
		local old = rawget(self, "_parent")
		if old then
			for index, child in old._children do
				if child == self then
					table.remove(old._children, index)
					break
				end
			end
			local removed = signalOf(old, "ChildRemoved")
			if removed then
				for _, handler in removed.handlers do
					handler(self)
				end
			end
			fireAncestors(old, "DescendantRemoving", self)
		end
		rawset(self, "_parent", nil)
		self._destroyed = true
	end

	function methods:SetAttribute(name, value)
		self._attributes[name] = value
	end

	function methods:GetAttribute(name)
		return self._attributes[name]
	end

	function methods:GetAttributes()
		local copy = {}
		for key, value in self._attributes do
			copy[key] = value
		end
		return copy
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
					local removed = signalOf(old, "ChildRemoved")
					if removed then
						for _, handler in removed.handlers do
							handler(self)
						end
					end
					for _, node in collectSubtree(self, {}) do
						fireAncestors(old, "DescendantRemoving", node)
					end
				end
				rawset(self, "_parent", value)
				if value then
					table.insert(value._children, self)
					local added = signalOf(value, "ChildAdded")
					if added then
						for _, handler in added.handlers do
							handler(self)
						end
					end
					for _, node in collectSubtree(self, {}) do
						fireAncestors(value, "DescendantAdded", node)
					end
				end
				return
			end
			validateProperty(self, key, value)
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
	return "table"
end

-- ---------------------------------------------------------------------------
-- Data types
-- ---------------------------------------------------------------------------

local enumMt = {
	__tostring = function(self)
		local typeName = self.EnumType and self.EnumType.Name or "Enum"
		return "Enum." .. tostring(typeName) .. "." .. tostring(self.Name)
	end,
}

-- Real EnumItems carry an Enum object in .EnumType. Model that shape: the Enum
-- exposes a Name, name indexing and GetEnumItems(), so tests catch code that
-- assumed .EnumType was a string.
local enumTypes = {}
local function lazyEnum(enumType, preset)
	local enum = { Name = enumType, __enumType = true }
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
		local _ = enum[name]
	end
	return enum
end

local keyOrder = {
	"Unknown", "RightShift", "LeftShift", "RightControl", "LeftControl", "RightAlt", "LeftAlt",
	"Escape", "Tab", "Return", "KeypadEnter", "Space", "Backspace", "Delete", "Insert",
	"Home", "End", "PageUp", "PageDown", "Up", "Down", "Left", "Right",
	"F", "G", "H", "K", "W", "A", "S", "D", "E", "Q", "R", "T", "Y", "U", "I", "O", "P",
	"Z", "X", "C", "V", "B", "N", "M", "One", "Two", "Three",
}
local keyMap = lazyEnum("KeyCode", keyOrder)
for index, name in keyOrder do
	keyMap[name].Value = index
end

Enum = {
	KeyCode = keyMap,
	Font = lazyEnum("Font", { "SourceSans", "Gotham", "GothamBold" }),
	UserInputType = lazyEnum("UserInputType", { "MouseButton1", "MouseMovement", "Touch", "Keyboard" }),
	CoreGuiType = lazyEnum("CoreGuiType", { "All", "PlayerList", "Health" }),
	AutomaticSize = lazyEnum("AutomaticSize", { "Y" }),
	SortOrder = lazyEnum("SortOrder", { "LayoutOrder" }),
	TextXAlignment = lazyEnum("TextXAlignment", { "Left", "Right", "Center" }),
	TextYAlignment = lazyEnum("TextYAlignment", { "Top", "Center", "Bottom" }),
	TextTruncate = lazyEnum("TextTruncate", { "AtEnd" }),
	ZIndexBehavior = lazyEnum("ZIndexBehavior", { "Sibling", "Global" }),
	ScaleType = lazyEnum("ScaleType", { "Stretch", "Slice", "Crop" }),
	EasingStyle = lazyEnum("EasingStyle", { "Linear", "Quad", "Quart", "Back" }),
	EasingDirection = lazyEnum("EasingDirection", { "In", "Out" }),
	ActuatorRelativeTo = lazyEnum("ActuatorRelativeTo", { "Attachment0", "World" }),
	HumanoidStateType = lazyEnum("HumanoidStateType", { "Running", "Freefall", "GettingUp", "Physics" }),
	Material = lazyEnum("Material", { "Plastic", "Wood", "Neon", "Glass", "Metal", "Air" }),
	QualityLevel = lazyEnum("QualityLevel", { "Automatic", "Level01" }),
	RaycastFilterType = lazyEnum("RaycastFilterType", { "Exclude", "Include" }),
}
function Enum.GetEnums()
	local out = {}
	for index, enum in enumTypes do
		out[index] = enum
	end
	return out
end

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
Vector3.yAxis = Vector3.new(0, 1, 0)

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
		return makeCFrame(Vector3.new(0, 0, 0), self._rot)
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
	DescendantAdded = signal(),
	DescendantRemoving = signal(),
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
game._children = {}
-- Parent CoreGui under the DataModel so descendant events for menu/Dex GUIs
-- (the common chooseParent() result) really reach game.DescendantAdded.
coreGui.Parent = game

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
local taskDelayQueue = {}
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
	delay = function(_seconds, fn, ...)
		local args = { ... }
		table.insert(taskDelayQueue, function()
			fn(table.unpack(args))
		end)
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
-- Bounded delayed-task drain: a refresh handler that reschedules itself forever
-- is reported as a loop instead of hanging the test process.
function M.runDelayed(maxPasses)
	local passes = 0
	while #taskDelayQueue > 0 do
		passes += 1
		if passes > (maxPasses or 20) then
			taskDelayQueue = {}
			error("task.delay loop detected (more than " .. tostring(maxPasses or 20) .. " passes)")
		end
		local pending = taskDelayQueue
		taskDelayQueue = {}
		for _, fn in pending do
			fn()
		end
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
M.BrickColor = BrickColor
M.NumberRange = NumberRange
M.Rect = Rect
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
