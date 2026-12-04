-- tests/test_dex_core.lua
-- Offline model tests for the 0.8.1 explorer: service discovery (including
-- later services), tree population, expansion, search filters, selection ->
-- properties, property filtering, safe editing and icon/path helpers.
local H = require("./harness")
local M = require("./roblox_mock")

-- Optional executor introspection: the core must prefer a real list when the
-- environment provides one, while every other object falls back to the curated
-- class properties.
H.getproperties = function(object)
	if object and object.Name == "ExecIntrospect" then
		return { "Name", "Anchored", "ExecutorOnlyProperty" }
	elseif object and object.Name == "ExecMap" then
		return {
			Anchored = true,
			MapOnly = { Name = "MapOnlyProperty", Type = "string" },
			IgnoredMethod = function() end,
			IgnoredSignal = function() end,
		}
	elseif object and object.Name == "ExecEmpty" then
		return {}
	elseif object and object.Name == "ExecList" then
		return { { Name = "ListOne" }, "ListTwo", { Name = "ListThree", ValueType = "number" } }
	end
	return nil
end
require("./.build/dex_core")

local Core = H.ModMenu.Features.DexCore
local Instance = M.Instance
local gameRoot = H.game

local function service(name)
	local object = Instance.new(name)
	object.Name = name
	return object
end

local serviceMap = {}
local serviceList = {}
local function addService(name)
	local object = service(name)
	serviceMap[name] = object
	table.insert(serviceList, object)
	return object
end

local names = {
	"Workspace", "Players", "CoreGui", "CorePackages", "Lighting",
	"MaterialService", "NetworkClient", "PlatformLibraries", "ReplicatedFirst",
	"ReplicatedStorage", "ServerScriptService", "ServerStorage", "StarterGui",
	"StarterPack", "StarterPlayer", "Teams", "SoundService", "TextChatService",
	"Chat", "VoiceChatService", "LocalizationService", "TestService",
}
for _, name in names do
	addService(name)
end
-- A service the hard-coded list does not know: discovery must still find it.
local dynamicService = addService("BrandNewService")

local workspace = serviceMap.Workspace
local replicatedStorage = serviceMap.ReplicatedStorage
local players = serviceMap.Players
-- The mock DataModel is a plain table; connect every service so /services,
-- path and selection tests exercise the same shape as a real DataModel.
for _, object in serviceList do
	object._parent = gameRoot
end

local character = Instance.new("Model")
character.Name = "TestCharacter"
local rootPart = Instance.new("Part")
rootPart.Name = "HumanoidRootPart"
rootPart.Position = M.Vector3.new(0, 0, 0)
rootPart.Parent = character

local localPlayer = Instance.new("Player")
localPlayer.Name = "TestPlayer"
localPlayer.Character = character
localPlayer.Parent = players
players.LocalPlayer = localPlayer

local nearPart = Instance.new("Part")
nearPart.Name = "NearPart"
nearPart.Position = M.Vector3.new(1, 0, 1)
nearPart.Anchored = true
nearPart.Transparency = 0.25
nearPart.Size = M.Vector3.new(4, 1, 2)
nearPart.Parent = workspace

local farPart = Instance.new("Part")
farPart.Name = "FarPart"
farPart.Position = M.Vector3.new(100, 0, 0)
farPart.Parent = workspace

local remote = Instance.new("RemoteEvent")
remote.Name = "TestRemote"
remote.Parent = replicatedStorage

local emitter = Instance.new("ParticleEmitter")
emitter.Name = "Emitter"
emitter.Parent = workspace

gameRoot.GetService = function(_self, name)
	return serviceMap[name]
end
gameRoot.GetChildren = function()
	return serviceList
end

H.test("service discovery includes the Dex++ reference services and later services", function()
	local services = Core.discoverServices()
	local byName = {}
	for _, object in services do
		byName[object.Name] = object
	end
	for _, name in names do
		H.truthy(byName[name] ~= nil, "missing service " .. name)
	end
	H.truthy(byName.BrandNewService ~= nil, "dynamic service missing")
	H.eq(byName.BrandNewService, dynamicService, "dynamic service identity")
	-- The familiar reference order must be stable.
	H.eq(services[1].Name, "Workspace", "first service")
	H.eq(services[2].Name, "Players", "second service")
	H.eq(services[3].Name, "CoreGui", "third service")
	H.eq(services[4].Name, "CorePackages", "fourth service")
	H.eq(services[5].Name, "Lighting", "fifth service")
end)

H.test("tree populates lazily, expands/collapses and keeps service ordering", function()
	local tree = Core.newTree(gameRoot)
	local top = tree:childrenOf(tree.Root)
	H.eq(top[1].Object.Name, "Workspace", "workspace first")
	H.eq(#tree:visibleRows(), #top, "collapsed tree shows services only")

	local workspaceNode = nil
	for _, node in top do
		if node.Object == workspace then
			workspaceNode = node
			break
		end
	end
	H.truthy(workspaceNode ~= nil, "workspace node")
	tree:setExpanded(workspaceNode, true)
	local rows = tree:visibleRows()
	local sawPart, sawRemote = false, false
	for _, row in rows do
		if row.Node.Object == nearPart then
			sawPart = true
		end
		if row.Node.Object == remote then
			sawRemote = true
		end
	end
	H.truthy(sawPart, "expanded workspace shows child part")
	H.truthy(not sawRemote, "unrelated collapsed service stays hidden")

	tree:collapseAll()
	H.eq(#tree:visibleRows(), #top, "collapse hides children")
	tree:setExpanded(workspaceNode, true)
	H.truthy(#tree:visibleRows() > #top, "re-expand works")
end)

H.test("selection resolves a node and properties come from the selected instance", function()
	local tree = Core.newTree(gameRoot)
	local top = tree:childrenOf(tree.Root)
	local workspaceNode = top[1]
	local children = tree:childrenOf(workspaceNode)
	local partNode = nil
	for _, node in children do
		if node.Object == nearPart then
			partNode = node
			break
		end
	end
	H.truthy(partNode ~= nil, "part node resolved")
	local properties = Core.describe(partNode.Object)
	local found = {}
	for _, prop in properties do
		found[prop.Name] = prop
	end
	H.truthy(found.Name ~= nil, "Name property")
	H.truthy(found.ClassName ~= nil, "ClassName property")
	H.truthy(found.Anchored ~= nil, "Anchored property")
	H.truthy(found.Size ~= nil, "Size property")
	H.truthy(found.Transparency ~= nil, "Transparency property")
	H.eq(found.Name.Value, "NearPart", "selected Name value")
	H.eq(found.ClassName.ReadOnly, true, "ClassName is read-only")
	H.eq(found.Anchored.Value, true, "selected Anchored value")
end)

H.test("property filtering is case-insensitive and matches values", function()
	local filtered = Core.describe(nearPart, { Query = "ANCH" })
	H.eq(#filtered, 1, "one anchored property")
	H.eq(filtered[1].Name, "Anchored", "filter matched Anchored")
	local byValue = Core.describe(nearPart, { Query = "nearpart" })
	local hasName = false
	for _, prop in byValue do
		if prop.Name == "Name" then
			hasName = true
		end
	end
	H.truthy(hasName, "value filter found the name")
end)

H.test("search supports text, /isa, /remotes and /rad filters", function()
	local tree = Core.newTree(gameRoot)
	local text = Core.search(tree, "Near")
	H.truthy(#text.Results >= 1, "text search found a part")
	local isa = Core.search(tree, "/isa Part")
	local foundNear, foundFar, foundEmitter = false, false, false
	for _, node in isa.Results do
		if node.Object == nearPart then
			foundNear = true
		elseif node.Object == farPart then
			foundFar = true
		elseif node.Object == emitter then
			foundEmitter = true
		end
	end
	H.truthy(foundNear and foundFar, "/isa Part matched parts")
	H.truthy(not foundEmitter, "/isa Part must not substring-match ParticleEmitter")

	local remotes = Core.search(tree, "/remotes")
	H.eq(#remotes.Results, 1, "one remote")
	H.eq(remotes.Results[1].Object, remote, "remote identity")

	local rad = Core.search(tree, "/rad 5")
	H.truthy(#rad.Results >= 1, "radius found near part")
	for _, node in rad.Results do
		H.truthy(node.Object ~= farPart, "radius excludes far part")
	end

	local rows = tree:visibleRows(remotes)
	local sawReplicatedStorage, sawRemote = false, false
	for _, row in rows do
		if row.Node.Object == replicatedStorage then
			sawReplicatedStorage = true
		elseif row.Node.Object == remote then
			sawRemote = true
		end
	end
	H.truthy(sawReplicatedStorage and sawRemote, "search rows include ancestor + match")
end)

H.test("search reports no-character /rad and caps traversal", function()
	local tree = Core.newTree(gameRoot)
	players.LocalPlayer = nil
	local rad = Core.search(tree, "/rad 5")
	H.truthy(rad.Error ~= nil, "missing character reported")
	H.eq(#rad.Results, 0, "no radius matches without character")
	players.LocalPlayer = localPlayer

	local capped = Core.search(tree, "/isa Part", 1)
	H.eq(capped.Truncated, true, "traversal cap reported")
end)

H.test("safe editing accepts supported types and refuses guarded properties", function()
	local okName, nameResult = Core.setProperty(nearPart, "Name", "RenamedPart")
	H.truthy(okName, nameResult)
	H.eq(nearPart.Name, "RenamedPart", "name edited")

	local okBool, boolResult = Core.setProperty(nearPart, "Anchored", "false")
	H.truthy(okBool, boolResult)
	H.eq(nearPart.Anchored, false, "boolean edited")

	local okNumber, numberResult = Core.setProperty(nearPart, "Transparency", "0.5")
	H.truthy(okNumber, numberResult)
	H.eq(nearPart.Transparency, 0.5, "number edited")

	local okSize, sizeResult = Core.setProperty(nearPart, "Size", "1,2,3")
	H.truthy(okSize, sizeResult)
	H.eq(nearPart.Size.X, 1, "vector x")
	H.eq(nearPart.Size.Y, 2, "vector y")
	H.eq(nearPart.Size.Z, 3, "vector z")

	local okClass = Core.setProperty(nearPart, "ClassName", "Folder")
	H.eq(okClass, false, "ClassName is guarded")
	local okParent = Core.setProperty(nearPart, "Parent", "Workspace")
	H.eq(okParent, false, "Parent is guarded")
	local okBad = Core.setProperty(nearPart, "Anchored", "yes")
	H.eq(okBad, false, "invalid boolean refused")
	local okBadNumber = Core.setProperty(nearPart, "Transparency", "nope")
	H.eq(okBadNumber, false, "invalid number refused")
end)

H.test("executor getproperties is preferred when available", function()
	local object = Instance.new("Part")
	object.Name = "ExecIntrospect"
	object.Anchored = true
	local names = Core.getPropertyNames(object)
	H.contains(table.concat(names, ","), "ExecutorOnlyProperty", "executor property list used")
	local properties = Core.describe(object)
	local sawCustom = false
	for _, prop in properties do
		if prop.Name == "ExecutorOnlyProperty" then
			sawCustom = true
		end
	end
	H.truthy(sawCustom, "executor-only property described")
end)

H.test("attributes are listed and editable with their current type", function()
	nearPart:SetAttribute("Score", 5)
	local properties = Core.describe(nearPart)
	local score = nil
	for _, prop in properties do
		if prop.Name == "Score" then
			score = prop
		end
	end
	H.truthy(score ~= nil, "attribute listed")
	H.eq(score.IsAttribute, true, "attribute flag")
	H.eq(score.Category, "Attributes", "attribute category")
	local ok, message = Core.setProperty(nearPart, "Score", "7", score)
	H.truthy(ok, message)
	H.eq(nearPart:GetAttribute("Score"), 7, "attribute edited")
end)

H.test("paths and icons are stable for services and classes", function()
	H.contains(Core.pathOf(nearPart), 'game:GetService("Workspace")', "service path")
	H.contains(Core.pathOf(nearPart), "RenamedPart", "child path")
	local glyph = Core.iconFor(nearPart)
	H.eq(glyph, "■", "part icon")
	local serviceGlyph = Core.iconFor(workspace)
	H.eq(serviceGlyph, "◈", "workspace icon")
end)

H.test("live-shaped EnumItem resolves EnumType and edits case-insensitively", function()
	local wood = M.Enum.Material.Wood
	H.eq(M.typeof(wood), "EnumItem", "mock EnumItem type")
	H.eq(wood.EnumType.Name, "Material", "EnumType is an Enum object")
	H.eq(Core.formatValue(wood), "Material.Wood", "display type/item")
	H.eq(Core.formatEditValue(wood), "Material.Wood", "edit type/item")

	local okItem, parsed = Core.parseValue(M.Enum.Material.Plastic, "wood")
	H.truthy(okItem, parsed)
	H.eq(parsed, wood, "case-insensitive item resolution")

	local okFull, full = Core.parseValue(wood, "Enum.Material.Neon")
	H.truthy(okFull, full)
	H.eq(full.Name, "Neon", "qualified enum text resolved")

	local bad = Core.parseValue(wood, "Enum.Font.Gotham")
	H.eq(bad, false, "wrong enum type rejected")
end)

H.test("full-fidelity edit text round-trips constructors and display text", function()
	local color = H.Color3.fromRGB(12, 34, 56)
	H.eq(Core.formatEditValue(color), "#0C2238", "Color3 edits use hex")
	local okColor, colorEdit = Core.parseValue(color, Core.formatEditValue(color))
	H.truthy(okColor, colorEdit)
	H.eq(colorEdit.R, color.R, "hex round-trip R")
	H.eq(colorEdit.G, color.G, "hex round-trip G")
	H.eq(colorEdit.B, color.B, "hex round-trip B")
	local okColorDisplay, colorDisplay = Core.parseValue(color, Core.formatValue(color))
	H.truthy(okColorDisplay, colorDisplay)
	H.eq(colorDisplay.R, color.R, "display Color3.fromRGB is accepted")

	local vector = H.Vector3.new(1.2345678901234, -0.000123456789, 12345.678901234)
	local vectorEdit = Core.formatEditValue(vector)
	H.truthy(string.find(vectorEdit, "1.2345678901234", 1, true) ~= nil, "full precision in Vector3 edit text")
	local okVector, vectorParsed = Core.parseValue(vector, vectorEdit)
	H.truthy(okVector, vectorParsed)
	H.eq(vectorParsed.X, vector.X, "vector X round-trip")
	H.eq(vectorParsed.Y, vector.Y, "vector Y round-trip")
	H.eq(vectorParsed.Z, vector.Z, "vector Z round-trip")
	local okDisplayVector, displayVector = Core.parseValue(vector, Core.formatValue(vector))
	H.truthy(okDisplayVector, displayVector)

	local vector2 = H.Vector2.new(0.3333333333333, -7.25)
	local okV2, v2 = Core.parseValue(vector2, Core.formatEditValue(vector2))
	H.truthy(okV2, v2)
	H.eq(v2.X, vector2.X, "Vector2 X round-trip")
	H.eq(v2.Y, vector2.Y, "Vector2 Y round-trip")

	local udim2 = H.UDim2.new(0.25, 12, 0.75, -4)
	H.eq(Core.formatEditValue(udim2), "0.25, 12, 0.75, -4", "UDim2 edit components")
	local okU2, u2 = Core.parseValue(udim2, Core.formatEditValue(udim2))
	H.truthy(okU2, u2)
	H.eq(u2.X.Scale, 0.25, "UDim2 x scale")
	H.eq(u2.Y.Offset, -4, "UDim2 y offset")

	local udim = H.UDim.new(0.125, -3)
	local okU, u = Core.parseValue(udim, Core.formatEditValue(udim))
	H.truthy(okU, u)
	H.eq(u.Scale, 0.125, "UDim scale")
	H.eq(u.Offset, -3, "UDim offset")

	local brick = H.BrickColor.new("Bright red")
	H.eq(Core.formatEditValue(brick), "Bright red", "BrickColor edit name")
	local okBrick, brickParsed = Core.parseValue(brick, "Bright red")
	H.truthy(okBrick, brickParsed)
	H.eq(brickParsed.Name, "Bright red", "BrickColor round-trip")

	local range = H.NumberRange.new(0.1, 2.5)
	local okRange, rangeParsed = Core.parseValue(range, Core.formatEditValue(range))
	H.truthy(okRange, rangeParsed)
	H.eq(rangeParsed.Min, 0.1, "NumberRange min")
	H.eq(rangeParsed.Max, 2.5, "NumberRange max")

	local rect = H.Rect.new(1, 2, 30, 40)
	local okRect, rectParsed = Core.parseValue(rect, Core.formatEditValue(rect))
	H.truthy(okRect, rectParsed)
	H.eq(rectParsed.Width or (rectParsed.Max.X - rectParsed.Min.X), 29, "Rect width")
end)

H.test("CFrame position edits keep rotation and full precision", function()
	local rotated = H.CFrame.new(10, 20, 30, 0, 0, 1, 0, 1, 0, -1, 0, 0)
	H.eq(Core.formatEditValue(rotated), "10, 20, 30", "CFrame edit shows position")
	local ok, moved = Core.parseValue(rotated, "1.2345678901234, -2.5, 3.75")
	H.truthy(ok, moved)
	H.eq(moved.Position.X, 1.2345678901234, "full precision X")
	H.eq(moved.Position.Y, -2.5, "Y")
	H.eq(moved.Position.Z, 3.75, "Z")
	H.eq(moved._rot[1], rotated._rot[1], "rotation R00 preserved")
	H.eq(moved._rot[6], rotated._rot[6], "rotation R12 preserved")
	H.eq(moved._rot[9], rotated._rot[9], "rotation R22 preserved")

	local okDisplay, displayMoved = Core.parseValue(rotated, Core.formatValue(rotated))
	H.truthy(okDisplay, displayMoved)
	H.eq(displayMoved._rot[3], rotated._rot[3], "CFrame.new display edit keeps rotation")

	-- A descriptor can be one render old: the live rotation must win.
	local part = Instance.new("Part")
	part.Name = "CFrameLivePart"
	part.CFrame = rotated
	local cframeProp = nil
	for _, prop in Core.describe(part) do
		if prop.Name == "CFrame" then
			cframeProp = prop
		end
	end
	H.truthy(cframeProp ~= nil, "CFrame descriptor present")
	local newer = H.CFrame.new(0, 0, 0, 0, 1, 0, 1, 0, 0, 0, 0, -1)
	part.CFrame = newer
	local okLive, liveMessage = Core.setProperty(part, "CFrame", "7, 8, 9", cframeProp)
	H.truthy(okLive, liveMessage)
	H.eq(part.CFrame.Position.X, 7, "live CFrame position written")
	H.eq(part.CFrame._rot[1], newer._rot[1], "live rotation used instead of stale descriptor")
	H.eq(part.CFrame._rot[2], newer._rot[2], "live rotation matrix preserved")
end)

H.test("long and escaped strings stay intact in EditText and parsing", function()
	local long = string.rep('a\\b"c\n', 1200)
	H.eq(Core.formatEditValue(long), long, "long string not truncated in edit text")
	local okLong, parsedLong = Core.parseValue("", long)
	H.truthy(okLong, parsedLong)
	H.eq(parsedLong, long, "long string parsed exactly")

	local escaped = '"line1\\nline2\\t\\"quoted\\" \\\\ tail"'
	local okEscaped, parsedEscaped = Core.parseValue("", escaped)
	H.truthy(okEscaped, parsedEscaped)
	H.eq(parsedEscaped, 'line1\nline2\t"quoted" \\ tail', "display escapes decoded")

	local control = string.char(1, 2, 9, 10, 13) .. "A"
	local okControl, parsedControl = Core.parseValue("", string.format("%q", control))
	H.truthy(okControl, parsedControl)
	H.eq(parsedControl, control, "quoted control characters round-trip")
	local okHex, parsedHex = Core.parseValue("", '"\\65\\x42"')
	H.truthy(okHex, parsedHex)
	H.eq(parsedHex, "AB", "decimal and hex escapes decoded")

	local valueObject = Instance.new("StringValue")
	valueObject.Name = "LongStringValue"
	valueObject.Value = long
	local props = Core.describe(valueObject)
	local valueProp = nil
	for _, prop in props do
		if prop.Name == "Value" then
			valueProp = prop
		end
	end
	H.truthy(valueProp ~= nil, "StringValue.Value described")
	H.eq(valueProp.EditText, long, "descriptor carries raw long text")
	local okSet, setMessage = Core.setProperty(valueObject, "Value", valueProp.EditText, valueProp)
	H.truthy(okSet, setMessage)
	H.eq(valueObject.Value, long, "long string write preserved")

	local quoted = '"literal quotes"'
	valueObject.Value = quoted
	local quotedProp = nil
	for _, prop in Core.describe(valueObject) do
		if prop.Name == "Value" then
			quotedProp = prop
		end
	end
	H.truthy(quotedProp ~= nil, "quoted string property described")
	H.eq(quotedProp.EditText, quoted, "raw quote-wrapped string kept in EditText")
	local okQuoted, quotedMessage = Core.setProperty(valueObject, "Value", quotedProp.EditText, quotedProp)
	H.truthy(okQuoted, quotedMessage)
	H.eq(valueObject.Value, quoted, "literal surrounding quotes preserved")
end)

H.test("editability follows the real property type, not a global name block", function()
	local image = Instance.new("ImageLabel")
	image.Name = "EditableImageLabel"
	image.Image = "rbxassetid://1"
	local imageProp = nil
	for _, prop in Core.describe(image) do
		if prop.Name == "Image" then
			imageProp = prop
		end
	end
	H.truthy(imageProp ~= nil, "Image property present")
	H.eq(imageProp.ReadOnly, false, "ImageLabel.Image is writable")
	local okImage, imageMessage = Core.setProperty(image, "Image", "rbxassetid://2", imageProp)
	H.truthy(okImage, imageMessage)
	H.eq(image.Image, "rbxassetid://2", "Image actually edited")

	local sound = Instance.new("Sound")
	sound.Name = "EditableSound"
	sound.SoundId = "rbxassetid://3"
	local soundProp = nil
	for _, prop in Core.describe(sound) do
		if prop.Name == "SoundId" then
			soundProp = prop
		end
	end
	H.truthy(soundProp ~= nil, "SoundId property present")
	H.eq(soundProp.ReadOnly, false, "Sound.SoundId is writable")

	local mesh = Instance.new("MeshPart")
	mesh.Name = "ReadOnlyMesh"
	mesh.MeshId = "rbxassetid://4"
	local meshProp = nil
	for _, prop in Core.describe(mesh) do
		if prop.Name == "MeshId" then
			meshProp = prop
		end
	end
	H.truthy(meshProp ~= nil, "MeshId property present")
	H.eq(meshProp.ReadOnly, true, "MeshPart.MeshId remains read-only")

	local scriptObject = Instance.new("Script")
	scriptObject.Name = "ReadOnlyScript"
	scriptObject.Source = "print(1)"
	local sourceProp = nil
	for _, prop in Core.describe(scriptObject) do
		if prop.Name == "Source" then
			sourceProp = prop
		end
	end
	H.truthy(sourceProp ~= nil, "Source property present")
	H.eq(sourceProp.ReadOnly, true, "Script.Source remains read-only")

	local model = Instance.new("Model")
	model.Name = "PivotModel"
	model.WorldPivot = H.CFrame.new(1, 2, 3, 0, 0, 1, 0, 1, 0, -1, 0, 0)
	local pivotProp = nil
	for _, prop in Core.describe(model) do
		if prop.Name == "WorldPivot" then
			pivotProp = prop
		end
	end
	H.truthy(pivotProp ~= nil, "WorldPivot property present")
	H.eq(pivotProp.ReadOnly, false, "WorldPivot is writable")
	local okPivot, pivotMessage = Core.setProperty(model, "WorldPivot", "4, 5, 6", pivotProp)
	H.truthy(okPivot, pivotMessage)
	H.eq(model.WorldPivot.Position.X, 4, "WorldPivot edited")

	local unsupported = Instance.new("Part")
	unsupported.Name = "UnsupportedAttribute"
	unsupported:SetAttribute("Weird", { 1, 2 })
	local weirdProp = nil
	for _, prop in Core.describe(unsupported) do
		if prop.Name == "Weird" then
			weirdProp = prop
		end
	end
	H.truthy(weirdProp ~= nil, "unsupported attribute listed")
	H.eq(weirdProp.ReadOnly, true, "unsupported attribute marked read-only")
	H.truthy(weirdProp.ReadOnlyReason ~= nil, "read-only reason reported")
end)

H.test("getproperties handles maps, lists and empty results without functions", function()
	local mapObject = Instance.new("Part")
	mapObject.Name = "ExecMap"
	mapObject.Anchored = true
	local mapNames = Core.getPropertyNames(mapObject)
	local mapJoined = table.concat(mapNames, ",")
	H.contains(mapJoined, "MapOnlyProperty", "map descriptor value name")
	H.contains(mapJoined, "MapOnly", "map key")
	H.contains(mapJoined, "Anchored", "map key property retained")
	H.contains(mapJoined, "Size", "curated fallback merged into map results")
	H.truthy(not string.find(mapJoined, "IgnoredMethod", 1, true), "function-valued map entry skipped")
	H.truthy(not string.find(mapJoined, "IgnoredSignal", 1, true), "signal-like entry skipped")

	local listObject = Instance.new("Part")
	listObject.Name = "ExecList"
	local listJoined = table.concat(Core.getPropertyNames(listObject), ",")
	H.contains(listJoined, "ListOne", "descriptor list name")
	H.contains(listJoined, "ListTwo", "string list name")
	H.contains(listJoined, "ListThree", "second descriptor list name")
	H.contains(listJoined, "Anchored", "curated fallback merged into list results")

	local emptyObject = Instance.new("Part")
	emptyObject.Name = "ExecEmpty"
	local emptyJoined = table.concat(Core.getPropertyNames(emptyObject), ",")
	H.contains(emptyJoined, "Name", "empty getproperties falls back to curated Name")
	H.contains(emptyJoined, "Anchored", "empty getproperties falls back to curated Anchored")
end)

H.test("every documented search mode works and invalid radius reports errors", function()
	local bindable = Instance.new("BindableEvent")
	bindable.Name = "ModeBindable"
	bindable.Parent = replicatedStorage
	local scriptObject = Instance.new("Script")
	scriptObject.Name = "ModeScript"
	scriptObject.Parent = replicatedStorage
	local tree = Core.newTree(gameRoot)

	local whitespace = Core.search(tree, "   ")
	H.eq(whitespace.Active, false, "whitespace query is the all filter")
	H.eq(whitespace.Error, nil, "whitespace query has no error")
	H.eq(#tree:visibleRows(whitespace), #tree:visibleRows(), "whitespace shows the normal tree")

	local bindables = Core.search(tree, "/bindables")
	H.truthy(#bindables.Results >= 1, "/bindables matched")
	local scripts = Core.search(tree, "/scripts")
	H.truthy(#scripts.Results >= 1, "/scripts matched")
	local services = Core.search(tree, "/services")
	H.truthy(#services.Results >= 20, "/services matched discovered services")
	local playersFound = Core.search(tree, "/players")
	H.truthy(#playersFound.Results >= 1, "/players matched")
	local classFilter = Core.search(tree, "/class PART")
	local foundPart = false
	for _, node in classFilter.Results do
		if node.Object == nearPart then
			foundPart = true
		end
	end
	H.truthy(foundPart, "/class is case-insensitive")
	local nameFilter = Core.search(tree, "/name renamed")
	H.truthy(#nameFilter.Results >= 1, "/name substring matched")
	local isaBase = Core.search(tree, "/isa BASEPART")
	local sawNear, sawEmitter = false, false
	for _, node in isaBase.Results do
		if node.Object == nearPart then
			sawNear = true
		elseif node.Object == emitter then
			sawEmitter = true
		end
	end
	H.truthy(sawNear, "/isa resolves base classes case-insensitively")
	H.truthy(not sawEmitter, "/isa base does not substring-match")

	local bad = Core.search(tree, "/rad abc")
	H.truthy(bad.Error ~= nil, "/rad abc reported")
	local negative = Core.search(tree, "/rad -5")
	H.truthy(negative.Error ~= nil, "/rad -5 reported")
	local missing = Core.search(tree, "/rad")
	H.truthy(missing.Error ~= nil, "/rad without a value reported")
end)

H.test("radius search caches the local root position once", function()
	local previousCharacter = localPlayer.Character
	local reads = 0
	local proxyRoot = setmetatable({ Name = "HumanoidRootPart" }, {
		__index = function(_, key)
			if key == "Position" then
				reads += 1
				return M.Vector3.new(0, 0, 0)
			end
			return nil
		end,
	})
	local fakeCharacter = {
		FindFirstChild = function(_self, name)
			if name == "HumanoidRootPart" then
				return proxyRoot
			end
			return nil
		end,
	}
	localPlayer.Character = fakeCharacter
	local tree = Core.newTree(gameRoot)
	local result = Core.search(tree, "/rad 5")
	localPlayer.Character = previousCharacter
	H.truthy(result.Error == nil, "radius search succeeded")
	H.truthy(#result.Results >= 1, "radius search found near parts")
	H.eq(reads, 1, "root Position read exactly once per search")
end)

H.finish()
