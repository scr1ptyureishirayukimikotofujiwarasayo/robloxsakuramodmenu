--!strict
-- features/dex_core.lua
-- Pure model/helper layer for the 0.8.1 Sakura Dex explorer.
--
-- The old payload (root dex.lua) was an embedded Dex 2.x build. It fetched
-- /version-API-Dump.json and ReflectionMetadata.xml at runtime, so Properties
-- was empty whenever either request failed and its service list depended on the
-- same remote data. Dex++ 3.0 (local reference: dex++/out.lua) has the complete
-- tree and a polished UI, but still depends on the same API/RMD downloads.
--
-- This module deliberately has no network or GUI dependencies: service
-- discovery, tree flattening, search, property descriptors and safe editing are
-- all testable offline. features/dex_ui.lua renders it.
local Core = {}
ModMenu = ModMenu or {}
ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.DexCore = Core

local function isInstance(value: any): boolean
	return typeof(value) == "Instance"
end

local function safeCall(fn: () -> any, ...: any): (boolean, any)
	return pcall(fn, ...)
end

local function lower(value: any): string
	return string.lower(tostring(value or ""))
end

-- Services shown first, in the same useful order as the reference explorer.
-- The list intentionally includes later services (TextChatService, VoiceChat,
-- MaterialService, NetworkClient, CorePackages, PlatformLibraries...). Names
-- that do not exist in the current client are skipped instead of erroring.
local SERVICE_ORDER = {
	"Workspace",
	"Players",
	"CoreGui",
	"CorePackages",
	"Lighting",
	"MaterialService",
	"NetworkClient",
	"PlatformLibraries",
	"ReplicatedFirst",
	"ReplicatedStorage",
	"ServerScriptService",
	"ServerStorage",
	"StarterGui",
	"StarterPack",
	"StarterPlayer",
	"Teams",
	"SoundService",
	"TextChatService",
	"Chat",
	"VoiceChatService",
	"LocalizationService",
	"TestService",
	-- Additional modern/public services. Kept after the reference set so the
	-- top of the tree stays familiar.
	"AdService",
	"AnalyticsService",
	"AssetService",
	"AvatarEditorService",
	"BadgeService",
	"CollectionService",
	"ContentProvider",
	"ContextActionService",
	"DataStoreService",
	"Debris",
	"GamePassService",
	"GeometryService",
	"GroupService",
	"GuiService",
	"HapticService",
	"HttpService",
	"InsertService",
	"JointsService",
	"KeyframeSequenceProvider",
	"LogService",
	"MarketplaceService",
	"MemoryStoreService",
	"MessagingService",
	"NotificationService",
	"PathfindingService",
	"PhysicsService",
	"PolicyService",
	"ProximityPromptService",
	"RunService",
	"ScriptContext",
	"Selection",
	"SocialService",
	"StudioService",
	"TeleportService",
	"TextService",
	"TouchInputService",
	"TweenService",
	"UserInputService",
	"VRService",
}

local serviceRank: { [string]: number } = {}
for index, name in SERVICE_ORDER do
	serviceRank[name] = index
end

local function instanceName(object: any): string
	local ok, name = safeCall(function()
		return object.Name
	end)
	if ok and type(name) == "string" then
		return name
	end
	return ""
end

local function className(object: any): string
	local ok, name = safeCall(function()
		return object.ClassName
	end)
	if ok and type(name) == "string" then
		return name
	end
	return "Instance"
end

-- Roblox's IsA is case-sensitive. Dex users type /isa case-insensitively and
-- expect base classes to work (/isa basepart, /isa GUIobject, /isa instance),
-- so resolve the canonical class name from a known registry first. Unknown
-- classes fall back to exact IsA/ClassName matching instead of guessing.
local KNOWN_CLASS_BY_LOWER: { [string]: string } = {}
local function registerClass(name: string)
	if type(name) == "string" and name ~= "" then
		KNOWN_CLASS_BY_LOWER[string.lower(name)] = name
	end
end
for _, name in {
	"Instance", "PVInstance", "GuiBase2d", "GuiObject", "GuiButton", "LayerCollector",
	"LuaSourceContainer", "BaseScript", "BaseRemoteEvent", "ValueBase", "Light",
	"BasePart", "Model", "Humanoid", "Player", "Team", "Folder", "Sound", "Attachment",
	"ParticleEmitter", "ProximityPrompt", "Terrain", "Decal", "Texture", "Tool",
	"Accessory", "MeshPart", "SurfaceAppearance", "Camera", "Workspace", "Script",
	"LocalScript", "ModuleScript", "RemoteEvent", "RemoteFunction", "UnreliableRemoteEvent",
	"BindableEvent", "BindableFunction", "ScreenGui", "Frame", "ScrollingFrame",
	"TextLabel", "TextButton", "TextBox", "ImageLabel", "ImageButton", "Lighting",
	"StringValue", "NumberValue", "BoolValue", "ObjectValue", "CFrameValue", "Color3Value",
	"PointLight", "SpotLight", "SurfaceLight", "PostEffect",
} do
	registerClass(name)
end

local function canonicalClass(wanted: string): string?
	if type(wanted) ~= "string" or wanted == "" then
		return nil
	end
	return KNOWN_CLASS_BY_LOWER[string.lower(wanted)]
end

local function isA(object: any, wanted: string): boolean
	if not isInstance(object) or type(wanted) ~= "string" or wanted == "" then
		return false
	end
	local ok, result = safeCall(function()
		return object:IsA(wanted)
	end)
	if ok and result == true then
		return true
	end
	local canonical = canonicalClass(wanted)
	if canonical and canonical ~= wanted then
		local okCanonical, canonicalResult = safeCall(function()
			return object:IsA(canonical)
		end)
		if okCanonical and canonicalResult == true then
			return true
		end
	end
	-- Last resort for classes not in the registry: a case-insensitive exact
	-- class match. Never substring-match (that would make /isa Part hit
	-- ParticleEmitter).
	return string.lower(className(object)) == string.lower(wanted)
end

local function getService(name: string): Instance?
	local ok, service = safeCall(function()
		return game:GetService(name)
	end)
	if ok and isInstance(service) then
		return service
	end
	return nil
end

local function getParent(object: any): Instance?
	local ok, parent = safeCall(function()
		return object.Parent
	end)
	-- `game` is a DataModel in production, but tests/partial mocks sometimes
	-- represent it as a plain table. Treat it as the root regardless.
	if ok and (parent == game or isInstance(parent)) then
		return parent
	end
	return nil
end

-- Discover every service we can see. `game:GetChildren()` catches newer
-- services the static list does not know yet; the static list keeps the familiar
-- order and catches services that are not currently parented under the
-- DataModel (CorePackages/PlatformLibraries on some clients).
function Core.discoverServices(): { Instance }
	local seen: { [Instance]: boolean } = {}
	local list: { Instance } = {}

	local function add(service: any)
		if isInstance(service) and not seen[service] then
			seen[service] = true
			list[#list + 1] = service
		end
	end

	for _, name in SERVICE_ORDER do
		add(getService(name))
	end

	local ok, children = safeCall(function()
		return game:GetChildren()
	end)
	if ok and type(children) == "table" then
		for _, child in children do
			-- DataModel children are services (Workspace, Lighting, Players...).
			-- Include them unconditionally; a non-service child is still useful
			-- in the tree and cannot be reached any other way from the root.
			add(child)
		end
	end

	table.sort(list, function(a, b)
		local an, bn = instanceName(a), instanceName(b)
		local ar, br = serviceRank[an], serviceRank[bn]
		if ar and br then
			return ar < br
		elseif ar then
			return true
		elseif br then
			return false
		end
		local al, bl = lower(an), lower(bn)
		if al == bl then
			return className(a) < className(b)
		end
		return al < bl
	end)
	return list
end

-- ---------------------------------------------------------------------------
-- Tree
-- ---------------------------------------------------------------------------

local Tree = {}
Tree.__index = Tree

local function childName(object: any): string
	return lower(instanceName(object)) .. "\0" .. lower(className(object))
end

function Core.newTree(root: Instance)
	local rootNode = {
		Object = root,
		Parent = nil,
		Depth = 0,
		Expanded = true,
		Children = nil,
	}
	-- Weak keys: expansion and node caches are keyed by Instance, so entries for
	-- destroyed instances are collected instead of leaking for the whole session.
	local nodes = setmetatable({ [root] = rootNode }, { __mode = "k" })
	local expanded = setmetatable({ [root] = true }, { __mode = "k" })
	local self = setmetatable({
		Root = rootNode,
		Nodes = nodes,
		Expanded = expanded,
	}, Tree)
	return self
end

function Tree:childrenOf(node: any): { any }
	if node.Children then
		return node.Children
	end
	local object = node.Object
	local list: { any } = {}
	local source: { any } = {}

	if object == game then
		source = Core.discoverServices()
	else
		local ok, children = safeCall(function()
			return object:GetChildren()
		end)
		if ok and type(children) == "table" then
			source = children
		end
	end

	-- Preserve the service order for the DataModel root; every other node is
	-- alphabetical (case-insensitive) with class name as a stable tiebreaker.
	if object ~= game then
		table.sort(source, function(a, b)
			local an, bn = lower(instanceName(a)), lower(instanceName(b))
			if an == bn then
				return lower(className(a)) < lower(className(b))
			end
			return an < bn
		end)
	end

	for _, child in source do
		if isInstance(child) then
			local childNode = {
				Object = child,
				Parent = node,
				Depth = node.Depth + 1,
				Expanded = self.Expanded[child] == true,
				Children = nil,
			}
			self.Nodes[child] = childNode
			list[#list + 1] = childNode
		end
	end
	node.Children = list
	node._hasChildren = #list > 0
	return list
end

-- Cheap "does this node have children?" that does not populate/caches the child
-- list. Rendering collapsed rows must not eagerly walk the whole DataModel.
function Tree:hasChildren(node: any): boolean
	if node.Children then
		return #node.Children > 0
	end
	if node._hasChildren ~= nil then
		return node._hasChildren
	end
	local ok, children = safeCall(function()
		return node.Object:GetChildren()
	end)
	node._hasChildren = ok and type(children) == "table" and #children > 0 or false
	return node._hasChildren
end

-- Drop one node's cached subtree after a descendant change. This is the
-- targeted alternative to Tree:refresh(), which throws away every branch on any
-- event anywhere in the game.
function Tree:invalidateNode(node: any): boolean
	if not node then
		return false
	end
	local changed = node.Children ~= nil or node._hasChildren ~= nil
	local function drop(current: any)
		for _, child in current.Children or {} do
			if self.Nodes[child.Object] == child then
				self.Nodes[child.Object] = nil
			end
			drop(child)
		end
	end
	for _, child in node.Children or {} do
		if self.Nodes[child.Object] == child then
			self.Nodes[child.Object] = nil
		end
		drop(child)
	end
	node.Children = nil
	node._hasChildren = nil
	return changed
end

function Tree:isExpanded(node: any): boolean
	return self.Expanded[node.Object] == true
end

function Tree:setExpanded(node: any, value: boolean)
	local expanded = value == true
	self.Expanded[node.Object] = expanded
	node.Expanded = expanded
end

function Tree:toggle(node: any): boolean
	local nextValue = not self:isExpanded(node)
	self:setExpanded(node, nextValue)
	return nextValue
end

-- Drop cached children and node objects. Expansion state is keyed by Instance,
-- so it survives refresh and is naturally discarded when an Instances dies.
function Tree:refresh()
	self.Nodes = setmetatable({ [self.Root.Object] = self.Root }, { __mode = "k" })
	self.Root.Children = nil
	self.Root._hasChildren = nil
end

function Tree:expandAll(limit: number?): number
	local max = limit or 1500
	local count = 0
	local function walk(node: any)
		if count >= max then
			return
		end
		for _, child in self:childrenOf(node) do
			if count >= max then
				return
			end
			if #self:childrenOf(child) > 0 then
				self:setExpanded(child, true)
				count += 1
				walk(child)
			end
		end
	end
	walk(self.Root)
	return count
end

function Tree:collapseAll()
	table.clear(self.Expanded)
	self.Expanded[self.Root.Object] = true
	self.Root.Expanded = true
end

-- visible rows (root excluded). When `search` is supplied only the matched
-- nodes and their ancestors are emitted; ancestors are expanded automatically.
function Tree:visibleRows(search: any?): { any }
	local rows: { any } = {}
	local activeSearch = search and search.Active == true
	local include = activeSearch and search.Include or nil
	local results = activeSearch and search.ResultSet or nil

	local function emit(node: any, depth: number)
		local children = self:childrenOf(node)
		for _, child in children do
			if not activeSearch or (include and include[child]) then
				local expanded = self:isExpanded(child)
				local hasChildren = self:hasChildren(child)
				rows[#rows + 1] = {
					Node = child,
					Depth = depth,
					Expanded = expanded,
					HasChildren = hasChildren,
					Matched = activeSearch and results and results[child] == true or false,
				}
				-- During a search, walk every included subtree so matches nested
				-- under a matched ancestor are still emitted. emit() filters to
				-- include-only nodes, so unrelated children never appear.
				if (activeSearch or expanded) and hasChildren then
					emit(child, depth + 1)
				end
			end
		end
	end
	emit(self.Root, 0)
	return rows
end

function Tree:pathOf(instance: Instance): { Instance }
	local path: { Instance } = {}
	local current: Instance? = instance
	while current do
		table.insert(path, 1, current)
		if current == game then
			break
		end
		current = getParent(current)
	end
	return path
end

-- ---------------------------------------------------------------------------
-- Search
-- ---------------------------------------------------------------------------

local function trim(text: any): string
	return string.match(tostring(text or ""), "^%s*(.-)%s*$") or ""
end

local function parseQuery(raw: string): any
	local query = trim(raw)
	if query == "" then
		return { Kind = "all", Query = "", Raw = "" }
	end
	local command, rest = string.match(query, "^(/%S+)%s*(.*)$")
	if command then
		local lowered = string.lower(command)
		rest = trim(rest)
		if lowered == "/isa" then
			return { Kind = "isa", Query = rest, Raw = query }
		elseif lowered == "/remotes" or lowered == "/remote" then
			return { Kind = "remotes", Query = "", Raw = query }
		elseif lowered == "/bindables" then
			return { Kind = "bindables", Query = "", Raw = query }
		elseif lowered == "/scripts" then
			return { Kind = "scripts", Query = "", Raw = query }
		elseif lowered == "/services" then
			return { Kind = "services", Query = "", Raw = query }
		elseif lowered == "/players" then
			return { Kind = "players", Query = "", Raw = query }
		elseif lowered == "/rad" then
			-- Keep the raw text so Core.search can report a useful error for
			-- "/rad abc" and "/rad -1" instead of silently treating it as text.
			return { Kind = "rad", Query = rest, Raw = query }
		elseif lowered == "/class" then
			return { Kind = "class", Query = rest, Raw = query }
		elseif lowered == "/name" then
			return { Kind = "name", Query = rest, Raw = query }
		end
	end
	-- Anything else is a plain substring search over name/class/path.
	return { Kind = "text", Query = query, Raw = query }
end

local function localCharacterRoot(): any
	local ok, players = safeCall(function()
		return game:GetService("Players")
	end)
	if not ok or not players then
		return nil
	end
	local okPlayer, localPlayer = safeCall(function()
		return players.LocalPlayer
	end)
	if not okPlayer or not localPlayer then
		return nil
	end
	local okChar, character = safeCall(function()
		return localPlayer.Character
	end)
	if not okChar or not character then
		return nil
	end
	local okRoot, root = safeCall(function()
		return character:FindFirstChild("HumanoidRootPart")
	end)
	if okRoot and root then
		return root
	end
	return nil
end

local function matches(object: any, parsed: any, pathText: string, context: any?): boolean
	local kind = parsed.Kind
	if kind == "isa" then
		if parsed.Query == "" then
			return false
		end
		return isA(object, parsed.Query)
	elseif kind == "remotes" then
		return isA(object, "RemoteEvent")
			or isA(object, "RemoteFunction")
			or isA(object, "UnreliableRemoteEvent")
	elseif kind == "bindables" then
		return isA(object, "BindableEvent") or isA(object, "BindableFunction")
	elseif kind == "scripts" then
		return isA(object, "LuaSourceContainer")
			or isA(object, "Script")
			or isA(object, "LocalScript")
			or isA(object, "ModuleScript")
	elseif kind == "services" then
		return getParent(object) == game
	elseif kind == "players" then
		return isA(object, "Player")
	elseif kind == "class" then
		return string.lower(className(object)) == string.lower(parsed.Query)
	elseif kind == "name" then
		return string.find(lower(instanceName(object)), string.lower(parsed.Query), 1, true) ~= nil
	elseif kind == "rad" then
		if not isA(object, "BasePart") or not context or not context.RootPosition then
			return false
		end
		local maxDistance = context.MaxDistance
		if type(maxDistance) ~= "number" then
			return false
		end
		local okPos, position = safeCall(function()
			return object.Position
		end)
		if not okPos or not position then
			return false
		end
		local okDistance, distance = safeCall(function()
			return (position - context.RootPosition).Magnitude
		end)
		return okDistance and type(distance) == "number" and distance <= maxDistance
	end
	-- Plain text: name, class, or path.
	local needle = string.lower(parsed.Query)
	return string.find(lower(instanceName(object)), needle, 1, true) ~= nil
		or string.find(lower(className(object)), needle, 1, true) ~= nil
		or string.find(lower(pathText), needle, 1, true) ~= nil
end

function Core.parseQuery(query: string): any
	return parseQuery(query)
end

-- Returns { Active, Results, Include, ResultSet, Truncated, Visited, Error }.
-- `limit` caps traversal so a giant game cannot freeze the UI.
function Core.search(tree: any, rawQuery: string, limit: number?): any
	local parsed = parseQuery(rawQuery)
	if parsed.Kind == "all" then
		return {
			Active = false,
			Results = {},
			Include = {},
			ResultSet = {},
			Truncated = false,
			Visited = 0,
			Parsed = parsed,
		}
	end

	local context: any = nil
	if parsed.Kind == "rad" then
		local distance = tonumber(parsed.Query)
		if not distance or distance ~= distance or distance == math.huge or distance == -math.huge or distance < 0 then
			return {
				Active = true,
				Results = {},
				Include = {},
				ResultSet = {},
				Truncated = false,
				Visited = 0,
				Parsed = parsed,
				Error = "radius must be a non-negative number",
			}
		end
		-- Resolve the local character root once per search. Reading Position in
		-- matches() for every candidate was both expensive and inconsistent if
		-- the character moved mid-search.
		local root = localCharacterRoot()
		if not root then
			return {
				Active = true,
				Results = {},
				Include = {},
				ResultSet = {},
				Truncated = false,
				Visited = 0,
				Parsed = parsed,
				Error = "no local HumanoidRootPart for /rad",
			}
		end
		local okRootPos, rootPosition = safeCall(function()
			return root.Position
		end)
		if not okRootPos or not rootPosition then
			return {
				Active = true,
				Results = {},
				Include = {},
				ResultSet = {},
				Truncated = false,
				Visited = 0,
				Parsed = parsed,
				Error = "local HumanoidRootPart has no Position",
			}
		end
		context = { RootPosition = rootPosition, MaxDistance = distance }
	end

	local max = limit or 15000
	local results: { any } = {}
	local include: { [any]: boolean } = {}
	local resultSet: { [any]: boolean } = {}
	local visited = 0
	local truncated = false
	local errorMessage: string? = nil

	local function mark(node: any)
		local current = node
		while current and current ~= tree.Root do
			include[current] = true
			current = current.Parent
		end
		include[tree.Root] = true
	end

	local function walk(node: any, parentPath: string)
		if truncated then
			return
		end
		local children = tree:childrenOf(node)
		for _, child in children do
			visited += 1
			if visited > max then
				truncated = true
				return
			end
			local path = parentPath .. "/" .. instanceName(child.Object)
			if errorMessage == nil and matches(child.Object, parsed, path, context) then
				results[#results + 1] = child
				resultSet[child] = true
				mark(child)
			end
			walk(child, path)
		end
	end

	walk(tree.Root, "game")
	return {
		Active = true,
		Results = results,
		Include = include,
		ResultSet = resultSet,
		Truncated = truncated,
		Visited = visited,
		Parsed = parsed,
		Error = errorMessage,
	}
end

-- ---------------------------------------------------------------------------
-- Values / icons
-- ---------------------------------------------------------------------------

local function round(value: number): number
	return math.floor(value * 1000 + 0.5) / 1000
end

local function truncate(text: string, maxLength: number?): string
	local max = maxLength or 180
	if #text <= max then
		return text
	end
	return string.sub(text, 1, max - 3) .. "..."
end

-- Shortest exact decimal representation. formatValue() rounds for readability;
-- edit boxes must round-trip a number without losing precision.
local function numberText(value: number): string
	if value ~= value then
		return "nan"
	elseif value == math.huge then
		return "inf"
	elseif value == -math.huge then
		return "-inf"
	elseif value == math.floor(value) and math.abs(value) < 1e15 then
		return string.format("%d", value)
	end
	for precision = 1, 17 do
		local text = string.format("%." .. tostring(precision) .. "g", value)
		if tonumber(text) == value then
			return text
		end
	end
	return string.format("%.17g", value)
end

local function clampByte(value: any): number
	local numberValue = tonumber(value) or 0
	if numberValue < 0 then
		return 0
	elseif numberValue > 255 then
		return 255
	end
	return math.floor(numberValue + 0.5)
end

local function enumTypeName(enumType: any): string
	if type(enumType) == "string" then
		return enumType
	end
	if enumType == nil then
		return "Enum"
	end
	local okName, name = safeCall(function()
		return enumType.Name
	end)
	if okName and type(name) == "string" and name ~= "" then
		return name
	end
	local okText, text = safeCall(function()
		return tostring(enumType)
	end)
	if okText and type(text) == "string" then
		local parsed = string.match(text, "^Enum%.([%w_]+)") or string.match(text, "^([%w_]+)$")
		if parsed and parsed ~= "" and parsed ~= "Enum" then
			return parsed
		end
	end
	local okEnums, enums = safeCall(function()
		return Enum:GetEnums()
	end)
	if okEnums and type(enums) == "table" then
		for _, candidate in enums do
			if candidate == enumType then
				local okCandidate, candidateName = safeCall(function()
					return candidate.Name
				end)
				if okCandidate and type(candidateName) == "string" then
					return candidateName
				end
			end
		end
	end
	return "Enum"
end

local function enumDisplay(value: any): string
	return enumTypeName(value.EnumType) .. "." .. tostring(value.Name)
end

local function formatColor(value: any): string
	return string.format("Color3.fromRGB(%d, %d, %d)", clampByte((value.R or 0) * 255), clampByte((value.G or 0) * 255), clampByte((value.B or 0) * 255))
end

function Core.formatValue(value: any, maxLength: number?): string
	local kind = typeof(value)
	if value == nil then
		return "nil"
	elseif kind == "string" then
		return string.format("%q", truncate(value, maxLength))
	elseif kind == "number" then
		return tostring(round(value))
	elseif kind == "boolean" then
		return tostring(value)
	elseif kind == "Instance" then
		local ok, full = safeCall(function()
			return value:GetFullName()
		end)
		return truncate(ok and full or instanceName(value), maxLength)
	elseif kind == "EnumItem" then
		return enumDisplay(value)
	elseif kind == "Color3" then
		return formatColor(value)
	elseif kind == "Vector3" then
		return string.format("Vector3.new(%s, %s, %s)", round(value.X or 0), round(value.Y or 0), round(value.Z or 0))
	elseif kind == "Vector2" then
		return string.format("Vector2.new(%s, %s)", round(value.X or 0), round(value.Y or 0))
	elseif kind == "UDim2" then
		local x, y = value.X, value.Y
		return string.format(
			"UDim2.new(%s, %s, %s, %s)",
			round(x and x.Scale or 0),
			round(x and x.Offset or 0),
			round(y and y.Scale or 0),
			round(y and y.Offset or 0)
		)
	elseif kind == "UDim" then
		return string.format("UDim.new(%s, %s)", round(value.Scale or 0), round(value.Offset or 0))
	elseif kind == "CFrame" then
		local position = value.Position
		if position then
			return string.format("CFrame.new(%s, %s, %s)", round(position.X or 0), round(position.Y or 0), round(position.Z or 0))
		end
		return "CFrame.new(...)"
	elseif kind == "BrickColor" then
		return string.format('BrickColor.new("%s")', tostring(value.Name or value.Number or "Unknown"))
	elseif kind == "NumberRange" then
		return string.format("NumberRange.new(%s, %s)", round(value.Min or 0), round(value.Max or 0))
	elseif kind == "Rect" then
		local minimum, maximum = value.Min, value.Max
		return string.format(
			"Rect.new(%s, %s, %s, %s)",
			round(minimum and minimum.X or 0),
			round(minimum and minimum.Y or 0),
			round(maximum and maximum.X or 0),
			round(maximum and maximum.Y or 0)
		)
	end
	local ok, text = safeCall(function()
		return tostring(value)
	end)
	return truncate(ok and text or "<unprintable>", maxLength)
end

-- Full-fidelity editor text. Kept separate from ValueText: display values may
-- be rounded/truncated, but editing must never silently change precision or
-- content.
function Core.formatEditValue(value: any): string
	local kind = typeof(value)
	if value == nil then
		return "nil"
	elseif kind == "string" then
		return value
	elseif kind == "number" then
		return numberText(value)
	elseif kind == "boolean" then
		return tostring(value)
	elseif kind == "EnumItem" then
		return enumDisplay(value)
	elseif kind == "Color3" then
		return string.format("#%02X%02X%02X", clampByte((value.R or 0) * 255), clampByte((value.G or 0) * 255), clampByte((value.B or 0) * 255))
	elseif kind == "Vector3" then
		return numberText(value.X or 0) .. ", " .. numberText(value.Y or 0) .. ", " .. numberText(value.Z or 0)
	elseif kind == "Vector2" then
		return numberText(value.X or 0) .. ", " .. numberText(value.Y or 0)
	elseif kind == "UDim2" then
		local x, y = value.X, value.Y
		return table.concat({
			numberText(x and x.Scale or 0),
			numberText(x and x.Offset or 0),
			numberText(y and y.Scale or 0),
			numberText(y and y.Offset or 0),
		}, ", ")
	elseif kind == "UDim" then
		return numberText(value.Scale or 0) .. ", " .. numberText(value.Offset or 0)
	elseif kind == "CFrame" then
		local position = value.Position
		if position then
			return numberText(position.X or 0) .. ", " .. numberText(position.Y or 0) .. ", " .. numberText(position.Z or 0)
		end
		return "0, 0, 0"
	elseif kind == "BrickColor" then
		return tostring(value.Name or value.Number or "Medium stone grey")
	elseif kind == "NumberRange" then
		return numberText(value.Min or 0) .. ", " .. numberText(value.Max or 0)
	elseif kind == "Rect" then
		local minimum, maximum = value.Min, value.Max
		return table.concat({
			numberText(minimum and minimum.X or 0),
			numberText(minimum and minimum.Y or 0),
			numberText(maximum and maximum.X or 0),
			numberText(maximum and maximum.Y or 0),
		}, ", ")
	end
	return Core.formatValue(value, nil)
end

local function parseNumbers(text: string): { number }
	local source = tostring(text or "")
	local inner = string.match(source, "%((.*)%)%s*$")
	if inner then
		source = inner
	end
	local values: { number } = {}
	for part in string.gmatch(source, "[^,]+") do
		local numberValue = tonumber(trim(part))
		if numberValue == nil then
			return {}
		end
		values[#values + 1] = numberValue
	end
	return values
end

local function parseColor(text: string): Color3?
	local source = tostring(text or "")
	local hex = string.match(source, "^%s*#?(%x%x%x%x%x%x)%s*$")
	if hex then
		return Color3.fromRGB(tonumber(string.sub(hex, 1, 2), 16), tonumber(string.sub(hex, 3, 4), 16), tonumber(string.sub(hex, 5, 6), 16))
	end
	local fromRGB = string.match(source, "^%s*Color3%.fromRGB%s*%((.*)%)%s*$")
	if fromRGB then
		local numbers = parseNumbers(fromRGB)
		if #numbers == 3 then
			return Color3.fromRGB(numbers[1], numbers[2], numbers[3])
		end
		return nil
	end
	local fromNew = string.match(source, "^%s*Color3%.new%s*%((.*)%)%s*$")
	if fromNew then
		local numbers = parseNumbers(fromNew)
		if #numbers == 3 then
			local ok, color = safeCall(function()
				return Color3.new(numbers[1], numbers[2], numbers[3])
			end)
			return ok and color or nil
		end
		return nil
	end
	local numbers = parseNumbers(source)
	if #numbers == 3 then
		return Color3.fromRGB(numbers[1], numbers[2], numbers[3])
	end
	return nil
end

local function enumItemFromEnum(enumType: any, name: string): any
	if enumType == nil or name == "" then
		return nil
	end
	-- Protected indexing: a real Enum is userdata-backed and can raise on weird
	-- keys. GetEnumItems() is the authoritative fallback and is case-insensitive
	-- for user convenience.
	local okIndex, indexed = safeCall(function()
		return enumType[name]
	end)
	if okIndex and typeof(indexed) == "EnumItem" then
		return indexed
	end
	local okItems, items = safeCall(function()
		return enumType:GetEnumItems()
	end)
	if okItems and type(items) == "table" then
		for _, item in items do
			if typeof(item) == "EnumItem" and string.lower(tostring(item.Name)) == string.lower(name) then
				return item
			end
		end
	end
	return nil
end

local function enumFromText(current: any, text: string): any
	if not current or not current.EnumType then
		return nil
	end
	local enumType = current.EnumType
	local typeName = enumTypeName(enumType)
	local trimmed = trim(text)
	if trimmed == "" then
		return nil
	end
	local name = string.match(trimmed, "%.([%w_]+)$") or trimmed
	local prefix = string.match(trimmed, "^Enum%.([%w_]+)%.[%w_]+$") or string.match(trimmed, "^([%w_]+)%.[%w_]+$")
	if prefix and string.lower(prefix) ~= string.lower(typeName) then
		return nil
	end
	local item = enumItemFromEnum(enumType, name)
	if item then
		return item
	end
	-- Accept Enum.Type.Item even when EnumType itself cannot be indexed for the
	-- requested key (older clients) by looking the type up on the global Enum.
	if Enum then
		local okEnum, globalEnum = safeCall(function()
			return Enum[typeName]
		end)
		if okEnum and globalEnum then
			return enumItemFromEnum(globalEnum, name)
		end
	end
	return nil
end

local function unescapeString(text: string): string
	local out: { string } = {}
	local index = 1
	local length = #text
	while index <= length do
		local char = string.sub(text, index, index)
		if char ~= "\\" or index == length then
			out[#out + 1] = char
			index += 1
		else
			local nextChar = string.sub(text, index + 1, index + 1)
			if nextChar == "n" then
				out[#out + 1] = "\n"
				index += 2
			elseif nextChar == "r" then
				out[#out + 1] = "\r"
				index += 2
			elseif nextChar == "t" then
				out[#out + 1] = "\t"
				index += 2
			elseif nextChar == "a" then
				out[#out + 1] = "\a"
				index += 2
			elseif nextChar == "b" then
				out[#out + 1] = "\b"
				index += 2
			elseif nextChar == "f" then
				out[#out + 1] = "\f"
				index += 2
			elseif nextChar == "v" then
				out[#out + 1] = "\v"
				index += 2
			elseif nextChar == "\n" then
				-- Lua/Luau %q can escape a newline as backslash + real newline.
				out[#out + 1] = "\n"
				index += 2
			elseif nextChar == "\r" then
				out[#out + 1] = "\r"
				index += 2
			elseif nextChar == "z" then
				index += 2
				while index <= length and string.match(string.sub(text, index, index), "%s") do
					index += 1
				end
			elseif nextChar == "x" then
				local hex = string.match(string.sub(text, index + 2, index + 3), "^(%x%x)$")
				if hex then
					out[#out + 1] = string.char(tonumber(hex, 16))
					index += 4
				else
					out[#out + 1] = "\\x"
					index += 2
				end
			elseif nextChar == "u" then
				local hex = string.match(string.sub(text, index + 1, index + 18), "^u{(%x+)}")
				if hex and utf8 and utf8.char then
					out[#out + 1] = utf8.char(tonumber(hex, 16))
					index += 3 + #hex
				else
					out[#out + 1] = "\\u"
					index += 2
				end
			elseif string.match(nextChar, "%d") then
				local digits = string.match(string.sub(text, index + 1, index + 3), "^(%d%d?%d?)")
				if digits then
					out[#out + 1] = string.char(tonumber(digits) % 256)
					index += 1 + #digits
				else
					out[#out + 1] = nextChar
					index += 2
				end
			elseif nextChar == "\\" or nextChar == '"' or nextChar == "'" then
				out[#out + 1] = nextChar
				index += 2
			else
				-- Unknown escape: keep it literal rather than silently deleting
				-- the backslash.
				out[#out + 1] = "\\" .. nextChar
				index += 2
			end
		end
	end
	return table.concat(out)
end

-- Convert a user-typed string to the property's current type. Unknown or
-- unsafe types are refused; the UI never guesses.
function Core.parseValue(current: any, text: string): (boolean, any)
	local kind = typeof(current)
	local source = tostring(text or "")
	if kind == "boolean" then
		local lowered = string.lower(trim(source))
		if lowered == "true" then
			return true, true
		elseif lowered == "false" then
			return true, false
		end
		return false, "expected true or false"
	elseif kind == "number" then
		local value = tonumber(trim(source))
		if value == nil or value ~= value or value == math.huge or value == -math.huge then
			return false, "expected a finite number"
		end
		return true, value
	elseif kind == "string" then
		-- A raw edit value is preserved exactly (leading/trailing spaces, long
		-- text, literal backslash sequences). A quoted display value is decoded
		-- so pasting ValueText back also round-trips escapes.
		if #source >= 2 then
			local first = string.sub(source, 1, 1)
			if (first == '"' or first == "'") and string.sub(source, -1) == first then
				return true, unescapeString(string.sub(source, 2, -2))
			end
		end
		return true, source
	elseif kind == "EnumItem" then
		local item = enumFromText(current, source)
		if item then
			return true, item
		end
		return false, "unknown enum item"
	elseif kind == "Color3" then
		local color = parseColor(source)
		if color then
			return true, color
		end
		return false, "expected #RRGGBB, Color3.fromRGB(...) or r,g,b"
	elseif kind == "Vector3" then
		local numbers = parseNumbers(source)
		if #numbers == 3 then
			return true, Vector3.new(numbers[1], numbers[2], numbers[3])
		end
		return false, "expected x,y,z"
	elseif kind == "Vector2" then
		local numbers = parseNumbers(source)
		if #numbers == 2 then
			return true, Vector2.new(numbers[1], numbers[2])
		end
		return false, "expected x,y"
	elseif kind == "UDim2" then
		local numbers = parseNumbers(source)
		if #numbers == 4 then
			return true, UDim2.new(numbers[1], numbers[2], numbers[3], numbers[4])
		end
		return false, "expected xScale,xOffset,yScale,yOffset"
	elseif kind == "UDim" then
		local numbers = parseNumbers(source)
		if #numbers == 2 then
			return true, UDim.new(numbers[1], numbers[2])
		end
		return false, "expected scale,offset"
	elseif kind == "CFrame" then
		local numbers = parseNumbers(source)
		if #numbers == 3 then
			local okNew, newCFrame = safeCall(function()
				return CFrame.new(numbers[1], numbers[2], numbers[3])
			end)
			if not okNew or not newCFrame then
				return false, "could not construct CFrame"
			end
			-- Position-only edits must not reset the rotation. Prefer
			-- newPosition * current.Rotation, which keeps the full rotation matrix
			-- and every bit of the requested position.
			local okRotation, rotated = safeCall(function()
				return newCFrame * current.Rotation
			end)
			if okRotation and rotated then
				return true, rotated
			end
			return true, newCFrame
		elseif #numbers == 12 then
			local okNew, value = safeCall(function()
				return CFrame.new(
					numbers[1], numbers[2], numbers[3],
					numbers[4], numbers[5], numbers[6],
					numbers[7], numbers[8], numbers[9],
					numbers[10], numbers[11], numbers[12]
				)
			end)
			if okNew and value then
				return true, value
			end
			return false, "could not construct CFrame"
		end
		return false, "expected x,y,z (position-only keeps rotation)"
	elseif kind == "BrickColor" and BrickColor ~= nil then
		local inner = string.match(source, '^%s*BrickColor%.new%s*%(%s*"([^"]*)"%s*%)%s*$')
			or string.match(source, "^%s*BrickColor%.new%s*%(%s*([^%)]+)%s*%)%s*$")
			or trim(source)
		local numeric = tonumber(inner)
		local ok, color = safeCall(function()
			return BrickColor.new(numeric or inner)
		end)
		if ok and color then
			return true, color
		end
		return false, "unknown BrickColor"
	elseif kind == "NumberRange" and NumberRange ~= nil then
		local numbers = parseNumbers(source)
		if #numbers == 2 then
			local ok, range = safeCall(function()
				return NumberRange.new(numbers[1], numbers[2])
			end)
			if ok and range then
				return true, range
			end
		end
		return false, "expected min,max"
	elseif kind == "Rect" and Rect ~= nil then
		local numbers = parseNumbers(source)
		if #numbers == 4 then
			local ok, rect = safeCall(function()
				return Rect.new(numbers[1], numbers[2], numbers[3], numbers[4])
			end)
			if ok and rect then
				return true, rect
			end
		end
		return false, "expected minX,minY,maxX,maxY"
	end
	return false, "editing " .. kind .. " is not supported"
end

-- ---------------------------------------------------------------------------
-- Properties
-- ---------------------------------------------------------------------------

-- Universal/derived fields that are never safe to write from an explorer.
-- Class-specific protection (Script.Source, MeshPart.MeshId, ...) lives in
-- isReadOnlyProperty below so genuinely writable fields such as ImageLabel.Image,
-- Decal.Texture, Sound.SoundId, Model.WorldPivot and AssemblyLinearVelocity are
-- not blocked by name alone.
local READ_ONLY: { [string]: boolean } = {
	ClassName = true,
	Parent = true,
	AbsolutePosition = true,
	AbsoluteSize = true,
	AbsoluteRotation = true,
	AbsoluteContentSize = true,
	ContentSize = true,
	UserId = true,
	AccountAge = true,
	MoveDirection = true,
	FloorMaterial = true,
	Tag = true,
	Attributes = true,
}

local SUPPORTED_TYPES: { [string]: boolean } = {
	boolean = true,
	number = true,
	string = true,
	EnumItem = true,
	Color3 = true,
	Vector2 = true,
	Vector3 = true,
	UDim = true,
	UDim2 = true,
	CFrame = true,
	BrickColor = true,
	NumberRange = true,
	Rect = true,
}

local function isSupportedType(value: any): boolean
	return SUPPORTED_TYPES[typeof(value)] == true
end

local function isReadOnlyProperty(object: any, name: string, value: any, isAttribute: boolean?): (boolean, string?)
	if isAttribute == true then
		if not isSupportedType(value) then
			return true, "no safe editor for attribute type " .. typeof(value)
		end
		return false, nil
	end
	if READ_ONLY[name] == true then
		return true, name .. " is derived/read-only"
	end
	if name == "Parent" or name == "ClassName" then
		return true, name .. " is read-only"
	end
	if name == "Source" and isA(object, "LuaSourceContainer") then
		return true, "Script.Source is not writable from the client"
	end
	if name == "MeshId" and isA(object, "MeshPart") then
		return true, "MeshPart.MeshId is read-only (use TextureID for the texture)"
	end
	if name == "Character" and isA(object, "Player") then
		return true, "Player.Character is managed by the client"
	end
	if name == "CurrentCamera" and isA(object, "Workspace") then
		return true, "Workspace.CurrentCamera is managed by the client"
	end
	if not isSupportedType(value) then
		return true, "no safe editor for " .. typeof(value)
	end
	return false, nil
end

local BASE_PROPERTIES = { "Name", "ClassName", "Parent", "Archivable" }

local CLASS_PROPERTIES: { [string]: { string } } = {
	BasePart = {
		"Anchored", "CanCollide", "CanQuery", "CanTouch", "CastShadow", "Color",
		"BrickColor", "Material", "Massless", "Locked", "Reflectance", "Size",
		"CFrame", "Position", "Transparency", "AssemblyLinearVelocity",
		"AssemblyAngularVelocity",
	},
	Model = { "PrimaryPart", "WorldPivot" },
	Humanoid = {
		"Health", "MaxHealth", "WalkSpeed", "JumpPower", "JumpHeight", "UseJumpPower",
		"HipHeight", "PlatformStand", "AutoRotate", "AutoJumpEnabled", "Sit",
		"MoveDirection", "FloorMaterial", "HealthDisplayDistance", "NameDisplayDistance",
	},
	Player = {
		"DisplayName", "AccountAge", "UserId", "Team", "Character", "CameraMode",
		"CanLoadCharacterAppearance", "DevCameraOcclusionMode",
	},
	Team = { "TeamColor", "AutoAssignable" },
	Lighting = {
		"Brightness", "ClockTime", "TimeOfDay", "Ambient", "OutdoorAmbient",
		"GlobalShadows", "FogColor", "FogEnd", "FogStart", "ExposureCompensation",
		"EnvironmentDiffuseScale", "EnvironmentSpecularScale", "ShadowSoftness",
		"GeographicLatitude",
	},
	Workspace = { "Gravity", "FallenPartsDestroyHeight", "CurrentCamera", "AirDensity", "GlobalWind" },
	Camera = { "FieldOfView", "CameraType", "CameraSubject", "CFrame", "Focus", "HeadLocked", "HeadScale" },
	ScreenGui = { "Enabled", "DisplayOrder", "IgnoreGuiInset", "ResetOnSpawn", "ZIndexBehavior", "ClipToDeviceSafeArea" },
	GuiObject = {
		"Visible", "Size", "Position", "AnchorPoint", "BackgroundColor3",
		"BackgroundTransparency", "BorderColor3", "BorderSizePixel", "ClipsDescendants",
		"LayoutOrder", "Rotation", "ZIndex", "Selectable", "Active",
	},
	GuiButton = { "AutoButtonColor", "Modal", "Selected", "Style" },
	TextLabel = {
		"Text", "TextColor3", "TextSize", "Font", "TextScaled", "TextWrapped",
		"TextXAlignment", "TextYAlignment", "TextTransparency", "TextStrokeColor3",
		"TextStrokeTransparency", "RichText", "LineHeight",
	},
	TextButton = {
		"Text", "TextColor3", "TextSize", "Font", "TextScaled", "TextWrapped",
		"TextXAlignment", "TextYAlignment", "TextTransparency", "TextStrokeColor3",
		"TextStrokeTransparency", "RichText", "LineHeight",
	},
	TextBox = {
		"Text", "TextColor3", "TextSize", "Font", "TextScaled", "TextWrapped",
		"TextXAlignment", "TextYAlignment", "TextTransparency", "PlaceholderText",
		"PlaceholderColor3", "ClearTextOnFocus", "MultiLine", "TextEditable",
	},
	ImageLabel = { "Image", "ImageColor3", "ImageTransparency", "ImageRectOffset", "ImageRectSize", "ScaleType", "SliceCenter" },
	ImageButton = { "Image", "ImageColor3", "ImageTransparency", "ImageRectOffset", "ImageRectSize", "ScaleType", "SliceCenter" },
	Script = { "Source", "Disabled", "RunContext" },
	LocalScript = { "Source", "Disabled" },
	ModuleScript = { "Source" },
	Sound = {
		"SoundId", "Volume", "Pitch", "Looped", "Playing", "PlaybackSpeed",
		"TimePosition", "RollOffMode", "EmitterSize",
	},
	Attachment = { "Position", "Orientation", "CFrame", "Visible", "Axis", "SecondaryAxis" },
	ParticleEmitter = {
		"Enabled", "Rate", "Lifetime", "Speed", "Color", "Size", "Texture",
		"Transparency", "EmissionDirection", "SpreadAngle",
	},
	MeshPart = { "MeshId", "TextureID", "RenderFidelity", "DoubleSided", "CollisionFidelity" },
	SurfaceAppearance = { "ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap", "AlphaMode" },
	ProximityPrompt = {
		"ActionText", "ObjectText", "HoldDuration", "MaxActivationDistance",
		"Enabled", "RequiresLineOfSight", "KeyboardKeyCode", "GamepadKeyCode",
		"ClickablePrompt", "Style",
	},
	Terrain = { "WaterColor", "WaterWaveSize", "WaterWaveSpeed", "WaterTransparency", "WaterReflectance" },
	Decal = { "Texture", "Color3", "Transparency", "Face", "ZIndex" },
	Texture = { "Texture", "Color3", "Transparency", "Face", "ZIndex" },
	Tool = { "ToolTip", "CanBeDropped", "RequiresHandle", "TextureId", "Enabled" },
	Accessory = { "AttachmentPoint" },
	StringValue = { "Value" },
	NumberValue = { "Value" },
	BoolValue = { "Value" },
	ObjectValue = { "Value" },
	CFrameValue = { "Value" },
	Color3Value = { "Value" },
}

local CLASS_ORDER = {
	"BasePart", "MeshPart", "Model", "Humanoid", "Player", "Team", "Lighting",
	"Workspace", "Camera", "ScreenGui", "GuiObject", "GuiButton", "TextLabel",
	"TextButton", "TextBox", "ImageLabel", "ImageButton", "Script", "LocalScript",
	"ModuleScript", "Sound", "Attachment", "ParticleEmitter", "SurfaceAppearance",
	"ProximityPrompt", "Terrain", "Decal", "Texture", "Tool", "Accessory",
	"StringValue", "NumberValue", "BoolValue", "ObjectValue", "CFrameValue",
	"Color3Value",
}

-- Every curated class participates in case-insensitive /isa resolution.
for _, name in CLASS_ORDER do
	registerClass(name)
end
for name in CLASS_PROPERTIES do
	registerClass(name)
end

local CATEGORY_ORDER = {
	"Data", "Transform", "Appearance", "Behavior", "Gameplay", "Script", "Attributes", "Other",
}

local CATEGORY_BY_PROPERTY: { [string]: string } = {}
local function categorize(name: string): string
	if CATEGORY_BY_PROPERTY[name] then
		return CATEGORY_BY_PROPERTY[name]
	end
	local lowered = string.lower(name)
	local category = "Other"
	if lowered == "name" or lowered == "classname" or lowered == "parent" or lowered == "archivable" then
		category = "Data"
	elseif string.find(lowered, "position", 1, true)
		or string.find(lowered, "size", 1, true)
		or string.find(lowered, "cframe", 1, true)
		or string.find(lowered, "anchor", 1, true)
		or string.find(lowered, "rotation", 1, true)
		or string.find(lowered, "orientation", 1, true)
		or lowered == "focus"
		or lowered == "worldpivot"
	then
		category = "Transform"
	elseif string.find(lowered, "color", 1, true)
		or string.find(lowered, "transparency", 1, true)
		or string.find(lowered, "texture", 1, true)
		or string.find(lowered, "image", 1, true)
		or lowered == "material"
		or lowered == "reflectance"
		or lowered == "font"
		or string.find(lowered, "text", 1, true)
		or string.find(lowered, "visible", 1, true)
		or string.find(lowered, "shadow", 1, true)
		or string.find(lowered, "border", 1, true)
		or string.find(lowered, "background", 1, true)
	then
		category = "Appearance"
	elseif string.find(lowered, "health", 1, true)
		or string.find(lowered, "speed", 1, true)
		or string.find(lowered, "jump", 1, true)
		or lowered == "gravity"
		or string.find(lowered, "fieldofview", 1, true)
		or string.find(lowered, "brightness", 1, true)
		or string.find(lowered, "clock", 1, true)
		or string.find(lowered, "fog", 1, true)
		or string.find(lowered, "damage", 1, true)
	then
		category = "Gameplay"
	elseif string.find(lowered, "enabled", 1, true)
		or string.find(lowered, "disabled", 1, true)
		or string.find(lowered, "anchored", 1, true)
		or string.find(lowered, "collide", 1, true)
		or string.find(lowered, "query", 1, true)
		or string.find(lowered, "touch", 1, true)
		or string.find(lowered, "locked", 1, true)
		or string.find(lowered, "massless", 1, true)
		or string.find(lowered, "platform", 1, true)
		or string.find(lowered, "rotate", 1, true)
		or string.find(lowered, "looped", 1, true)
		or string.find(lowered, "playing", 1, true)
	then
		category = "Behavior"
	elseif lowered == "source" then
		category = "Script"
	end
	CATEGORY_BY_PROPERTY[name] = category
	return category
end

local function propertyNamesFor(object: any): { string }
	local seen: { [string]: boolean } = {}
	local names: { string } = {}
	local function add(name: string)
		if type(name) == "string" and name ~= "" and not seen[name] then
			seen[name] = true
			names[#names + 1] = name
		end
	end
	for _, name in BASE_PROPERTIES do
		add(name)
	end
	for _, class in CLASS_ORDER do
		if isA(object, class) then
			local list = CLASS_PROPERTIES[class]
			if list then
				for _, name in list do
					add(name)
				end
			end
		end
	end
	return names
end

local function namesFromExecutor(object: any): { string }?
	if type(getproperties) ~= "function" then
		return nil
	end
	local ok, result = safeCall(function()
		return getproperties(object)
	end)
	if not ok or type(result) ~= "table" then
		return nil
	end
	local names: { string } = {}
	local added: { [string]: boolean } = {}
	local function add(name: any)
		if type(name) == "string" and name ~= "" and not added[name] then
			added[name] = true
			names[#names + 1] = name
		end
	end
	for key, value in result do
		local valueKind = typeof(value)
		if valueKind == "function" or valueKind == "RBXScriptSignal" or valueKind == "RBXScriptConnection" then
			-- Executor property maps sometimes include events/methods; never
			-- list those as editable properties.
			continue
		elseif type(key) == "string" then
			-- map[name] = type/descriptor/value
			add(key)
			if type(value) == "table" then
				add(value.Name or value.name or value.Property or value.property)
			end
		elseif type(key) == "number" then
			if type(value) == "string" then
				add(value)
			elseif type(value) == "table" then
				add(value.Name or value.name or value.Property or value.property)
			elseif valueKind == "EnumItem" then
				add(tostring(value.Name))
			end
		end
	end
	if #names == 0 then
		return nil
	end
	return names
end

-- Merge executor introspection with the curated fallback instead of replacing
-- it. Executors often report only writable/serialized members, so dropping the
-- curated list made read-only/inspection fields disappear.
function Core.getPropertyNames(object: Instance): { string }
	local names: { string } = {}
	local seen: { [string]: boolean } = {}
	local function add(name: any)
		if type(name) == "string" and name ~= "" and not seen[name] then
			seen[name] = true
			names[#names + 1] = name
		end
	end
	local executorNames = namesFromExecutor(object)
	if executorNames then
		for _, name in executorNames do
			add(name)
		end
	end
	for _, name in propertyNamesFor(object) do
		add(name)
	end
	table.sort(names, function(a, b)
		local al, bl = lower(a), lower(b)
		if al == bl then
			return a < b
		end
		return al < bl
	end)
	return names
end

local function readProperty(object: any, name: string): (boolean, any)
	return safeCall(function()
		return object[name]
	end)
end

local function makeProperty(object: any, name: string, value: any, isAttribute: boolean?): any
	local kind = typeof(value)
	local readOnly, reason = isReadOnlyProperty(object, name, value, isAttribute)
	local supported = isSupportedType(value)
	if not readOnly and not supported then
		readOnly = true
		reason = "no safe editor for " .. kind
	end
	return {
		Name = name,
		Value = value,
		ValueType = kind,
		ValueText = Core.formatValue(value),
		EditText = Core.formatEditValue(value),
		ReadOnly = readOnly,
		ReadOnlyReason = reason,
		EditSupported = not readOnly,
		IsAttribute = isAttribute == true,
		Category = if isAttribute then "Attributes" else categorize(name),
	}
end

function Core.describe(object: Instance, opts: any?): { any }
	local options = opts or {}
	local query = string.lower(tostring(options.Query or ""))
	local showReadOnly = options.ShowReadOnly ~= false
	local max = options.Max or 800
	local properties: { any } = {}
	local names = Core.getPropertyNames(object)
	for _, name in names do
		local ok, value = readProperty(object, name)
		local valueKind = if ok then typeof(value) else nil
		if ok and valueKind ~= "function" and valueKind ~= "RBXScriptSignal" and valueKind ~= "RBXScriptConnection" then
			local prop = makeProperty(object, name, value, false)
			if showReadOnly or not prop.ReadOnly then
				if query == ""
					or string.find(lower(prop.Name), query, 1, true) ~= nil
					or string.find(lower(prop.ValueText), query, 1, true) ~= nil
				then
					properties[#properties + 1] = prop
				end
			end
		end
	end

	-- Custom attributes are part of Dex's normal inspection surface. They are
	-- read through the same safe path and can be edited when their type parses.
	local okAttrs, attributes = safeCall(function()
		return object:GetAttributes()
	end)
	if okAttrs and type(attributes) == "table" then
		for name, value in attributes do
			if type(name) == "string" then
				local prop = makeProperty(object, name, value, true)
				if query == ""
					or string.find(lower(prop.Name), query, 1, true) ~= nil
					or string.find(lower(prop.ValueText), query, 1, true) ~= nil
				then
					properties[#properties + 1] = prop
				end
			end
		end
	end

	table.sort(properties, function(a, b)
		local ac, bc = a.Category, b.Category
		local ai = Core.categoryOrder(ac)
		local bi = Core.categoryOrder(bc)
		if ai ~= bi then
			return ai < bi
		end
		local an, bn = lower(a.Name), lower(b.Name)
		if an == bn then
			return a.ValueType < b.ValueType
		end
		return an < bn
	end)

	if #properties > max then
		local trimmed = {}
		for index = 1, max do
			trimmed[index] = properties[index]
		end
		return trimmed, #properties
	end
	return properties, #properties
end

function Core.setProperty(object: Instance, name: string, text: string, prop: any?): (boolean, string)
	local descriptor = prop
	if descriptor == nil then
		local ok, value = readProperty(object, name)
		if not ok then
			return false, "property is not readable"
		end
		descriptor = makeProperty(object, name, value, false)
	end
	if descriptor.ReadOnly then
		return false, name .. " is read-only"
	end
	local current = descriptor.Value
	if not descriptor.IsAttribute then
		-- Re-read the live value: descriptor.Value may be one render stale, and
		-- CFrame position edits in particular must use the object's current
		-- rotation rather than a rotation captured before the refresh.
		local okLive, liveValue = readProperty(object, name)
		if okLive and liveValue ~= nil then
			current = liveValue
		end
	end
	if name == "ClassName" or name == "Parent" then
		return false, name .. " is read-only"
	end
	-- Parsing touches userdata constructors; a malformed/hostile value must
	-- produce a status message, never an unhandled error inside the commit path.
	-- When the text is still the descriptor's raw EditText for a string, keep it
	-- verbatim even if it literally starts/ends with quotes.
	local okCall, okValue, parsed
	if descriptor.ValueType == "string" and text == descriptor.EditText then
		okCall = true
		okValue = true
		parsed = text
	else
		okCall, okValue, parsed = pcall(Core.parseValue, current, text)
	end
	if not okCall then
		return false, "could not parse " .. name .. ": " .. tostring(okValue)
	end
	if not okValue then
		return false, tostring(parsed)
	end
	if descriptor.IsAttribute then
		local ok, err = safeCall(function()
			object:SetAttribute(name, parsed)
		end)
		if not ok then
			return false, tostring(err)
		end
		return true, "Updated attribute " .. name
	end
	local ok, err = safeCall(function()
		object[name] = parsed
	end)
	if not ok then
		return false, tostring(err)
	end
	return true, "Updated " .. name
end

function Core.filterProperties(properties: { any }, query: string): { any }
	local needle = string.lower(query or "")
	if needle == "" then
		return properties
	end
	local filtered = {}
	for _, prop in properties do
		if string.find(lower(prop.Name), needle, 1, true)
			or string.find(lower(prop.ValueText), needle, 1, true)
			or string.find(lower(prop.Category), needle, 1, true)
		then
			filtered[#filtered + 1] = prop
		end
	end
	return filtered
end

function Core.categoryOrder(category: string): number
	if category == "Attributes" then
		return #CATEGORY_ORDER - 1
	end
	return table.find(CATEGORY_ORDER, category) or #CATEGORY_ORDER
end

-- ---------------------------------------------------------------------------
-- Paths / icons
-- ---------------------------------------------------------------------------

local function isIdentifier(name: string): boolean
	return string.match(name, "^[%a_][%w_]*$") ~= nil
end

local function quoteName(name: string): string
	local escaped = string.gsub(name, "\\", "\\\\")
	escaped = string.gsub(escaped, '"', '\\"')
	return '["' .. escaped .. '"]'
end

function Core.pathOf(object: Instance): string
	if object == game then
		return "game"
	end
	local segments: { string } = {}
	local current: Instance? = object
	while current and current ~= game do
		local name = instanceName(current)
		local parent = getParent(current)
		if parent == game and (className(current):find("Service") or serviceRank[name]) then
			table.insert(segments, 1, ':GetService("' .. name .. '")')
			table.insert(segments, 1, "game")
			return table.concat(segments)
		end
		table.insert(segments, 1, if isIdentifier(name) then "." .. name else quoteName(name))
		current = parent
	end
	if current ~= game then
		return instanceName(object)
	end
	table.insert(segments, 1, "game")
	return table.concat(segments)
end

local ICON_FAMILIES = {
	{ "Workspace", "◈", Color3.fromRGB(122, 190, 255) },
	{ "Players", "●", Color3.fromRGB(255, 143, 180) },
	{ "Lighting", "☀", Color3.fromRGB(255, 214, 120) },
	{ "MaterialService", "◍", Color3.fromRGB(180, 150, 255) },
	{ "ReplicatedStorage", "▤", Color3.fromRGB(120, 210, 190) },
	{ "ServerStorage", "▥", Color3.fromRGB(120, 190, 210) },
	{ "ServerScriptService", "⌘", Color3.fromRGB(255, 180, 120) },
	{ "StarterGui", "▣", Color3.fromRGB(255, 150, 190) },
	{ "StarterPack", "▦", Color3.fromRGB(190, 170, 255) },
	{ "StarterPlayer", "◉", Color3.fromRGB(150, 210, 255) },
	{ "Teams", "⚑", Color3.fromRGB(255, 200, 120) },
	{ "SoundService", "♫", Color3.fromRGB(180, 220, 255) },
	{ "TextChatService", "✉", Color3.fromRGB(160, 220, 220) },
	{ "Chat", "✉", Color3.fromRGB(160, 220, 220) },
	{ "VoiceChatService", "🎙", Color3.fromRGB(255, 170, 210) },
	{ "CoreGui", "◈", Color3.fromRGB(255, 120, 160) },
	{ "CorePackages", "◍", Color3.fromRGB(200, 160, 255) },
	{ "NetworkClient", "⇄", Color3.fromRGB(130, 200, 255) },
	{ "PlatformLibraries", "▤", Color3.fromRGB(180, 180, 220) },
	{ "LocalizationService", "文", Color3.fromRGB(220, 200, 140) },
	{ "TestService", "⚙", Color3.fromRGB(180, 200, 220) },
}

local CLASS_ICONS: { [string]: { any } } = {
	Folder = { "▸", Color3.fromRGB(220, 200, 150) },
	Model = { "⬒", Color3.fromRGB(150, 210, 255) },
	BasePart = { "■", Color3.fromRGB(150, 200, 255) },
	MeshPart = { "■", Color3.fromRGB(130, 190, 255) },
	Part = { "■", Color3.fromRGB(150, 200, 255) },
	WedgePart = { "◣", Color3.fromRGB(150, 200, 255) },
	TrussPart = { "▥", Color3.fromRGB(150, 200, 255) },
	Humanoid = { "●", Color3.fromRGB(255, 200, 120) },
	Player = { "●", Color3.fromRGB(255, 143, 180) },
	Script = { "⌘", Color3.fromRGB(255, 180, 120) },
	LocalScript = { "⌘", Color3.fromRGB(255, 205, 120) },
	ModuleScript = { "⌘", Color3.fromRGB(230, 190, 255) },
	RemoteEvent = { "⇄", Color3.fromRGB(255, 150, 190) },
	RemoteFunction = { "⇄", Color3.fromRGB(255, 170, 170) },
	BindableEvent = { "⇄", Color3.fromRGB(180, 210, 255) },
	BindableFunction = { "⇄", Color3.fromRGB(180, 210, 255) },
	ScreenGui = { "▣", Color3.fromRGB(255, 150, 210) },
	Folder = { "▸", Color3.fromRGB(220, 200, 150) },
	Frame = { "▢", Color3.fromRGB(200, 180, 240) },
	TextLabel = { "T", Color3.fromRGB(240, 230, 250) },
	TextButton = { "T", Color3.fromRGB(255, 210, 240) },
	TextBox = { "▭", Color3.fromRGB(220, 210, 250) },
	ImageLabel = { "▧", Color3.fromRGB(220, 190, 250) },
	ImageButton = { "▧", Color3.fromRGB(255, 190, 250) },
	Sound = { "♫", Color3.fromRGB(180, 220, 255) },
	Light = { "✦", Color3.fromRGB(255, 230, 150) },
	PointLight = { "✦", Color3.fromRGB(255, 230, 150) },
	SpotLight = { "✦", Color3.fromRGB(255, 220, 130) },
	SurfaceLight = { "✦", Color3.fromRGB(255, 220, 130) },
	Attachment = { "◌", Color3.fromRGB(180, 220, 220) },
	ParticleEmitter = { "✧", Color3.fromRGB(210, 190, 255) },
	BillboardGui = { "▣", Color3.fromRGB(255, 180, 220) },
	SurfaceGui = { "▣", Color3.fromRGB(255, 180, 220) },
	Camera = { "◉", Color3.fromRGB(200, 230, 255) },
	Terrain = { "▦", Color3.fromRGB(160, 210, 160) },
	Tool = { "⚒", Color3.fromRGB(255, 210, 150) },
	Accessory = { "◇", Color3.fromRGB(220, 200, 255) },
	ProximityPrompt = { "◎", Color3.fromRGB(255, 200, 140) },
	ValueBase = { "◆", Color3.fromRGB(160, 220, 180) },
	StringValue = { "◆", Color3.fromRGB(170, 220, 180) },
	NumberValue = { "◆", Color3.fromRGB(170, 220, 180) },
	BoolValue = { "◆", Color3.fromRGB(170, 220, 180) },
	ObjectValue = { "◆", Color3.fromRGB(170, 220, 180) },
	CFrameValue = { "◆", Color3.fromRGB(170, 220, 180) },
	Color3Value = { "◆", Color3.fromRGB(170, 220, 180) },
}

function Core.iconFor(object: Instance): (string, Color3)
	local class = className(object)
	if CLASS_ICONS[class] then
		return CLASS_ICONS[class][1], CLASS_ICONS[class][2]
	end
	if object == game then
		return "◈", Color3.fromRGB(255, 143, 180)
	end
	local name = instanceName(object)
	for _, family in ICON_FAMILIES do
		if name == family[1] then
			return family[2], family[3]
		end
	end
	for _, wanted in { "LuaSourceContainer", "BasePart", "GuiObject", "Model", "Humanoid", "Player", "ValueBase", "Light" } do
		if isA(object, wanted) then
			if wanted == "LuaSourceContainer" then
				return "⌘", Color3.fromRGB(255, 190, 140)
			elseif wanted == "BasePart" then
				return "■", Color3.fromRGB(150, 200, 255)
			elseif wanted == "GuiObject" then
				return "▣", Color3.fromRGB(230, 190, 255)
			elseif wanted == "Model" then
				return "⬒", Color3.fromRGB(150, 210, 255)
			elseif wanted == "Humanoid" then
				return "●", Color3.fromRGB(255, 200, 120)
			elseif wanted == "Player" then
				return "●", Color3.fromRGB(255, 143, 180)
			elseif wanted == "ValueBase" then
				return "◆", Color3.fromRGB(160, 220, 180)
			elseif wanted == "Light" then
				return "✦", Color3.fromRGB(255, 230, 150)
			end
		end
	end
	if getParent(object) == game then
		return "⚙", Color3.fromRGB(180, 200, 230)
	end
	return "▪", Color3.fromRGB(190, 175, 205)
end

function Core.serviceOrder(): { string }
	return SERVICE_ORDER
end
