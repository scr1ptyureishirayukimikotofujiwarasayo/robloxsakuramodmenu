--!strict
-- features/dex_ui.lua
-- Self-contained Dex explorer window (0.8.2).
--
-- Visual/interaction reference: Dex++ 3.0 by Chillz (local reference file:
-- dex++/out.lua). No Dex++ code is fetched or executed at build/test time and
-- no remote API dump/RMD is required. The window is built from ordinary
-- Roblox GUI instances and uses dex_core.lua for the model.
local Core = ModMenu.Features and ModMenu.Features.DexCore
local Theme = ModMenu.Theme
local ROW_HEIGHT = 20
local DEFAULT_ROW_CAP = 500

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.DexUI = ModMenu.Features.DexUI or {}

local UI = ModMenu.Features.DexUI

local function make(class: string, props: any, parent: Instance?): any
	local object = Instance.new(class)
	for key, value in props or {} do
		object[key] = value
	end
	if parent then
		object.Parent = parent
	end
	return object
end

local function clear(parent: Instance)
	for _, child in parent:GetChildren() do
		child:Destroy()
	end
end

local function chooseParent(): Instance?
	if type(gethui) == "function" then
		local ok, hidden = pcall(gethui)
		if ok and hidden then
			return hidden
		end
	end
	local okCore, coreGui = pcall(function()
		return game:GetService("CoreGui")
	end)
	if okCore and coreGui then
		return coreGui
	end
	local okPlayers, players = pcall(function()
		return game:GetService("Players")
	end)
	if okPlayers and players then
		local localPlayer = players.LocalPlayer
		if localPlayer then
			local playerGui = localPlayer:FindFirstChild("PlayerGui")
			if playerGui then
				return playerGui
			end
		end
	end
	return nil
end

local function addCorner(instance: Instance, radius: number)
	Theme.corner(instance, radius)
end

local function addStroke(instance: Instance, color: Color3?, thickness: number?)
	Theme.stroke(instance, color, thickness)
end

local function label(parent: Instance, props: any): TextLabel
	local object = make("TextLabel", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = Theme.font,
		TextColor3 = Theme.text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Text = "",
	}, parent)
	for key, value in props or {} do
		object[key] = value
	end
	return object
end

local function button(parent: Instance, text: string, width: number, position: UDim2): TextButton
	local object = make("TextButton", {
		BackgroundColor3 = Theme.surface,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = Theme.font,
		Text = text,
		TextColor3 = Theme.text,
		TextSize = 12,
		Size = UDim2.new(0, width, 0, 22),
		Position = position,
	}, parent)
	addCorner(object, 6)
	addStroke(object, nil, 1)
	Theme.hover(object)
	return object
end

local function input(parent: Instance, placeholder: string, position: UDim2, size: UDim2): TextBox
	local box = make("TextBox", {
		BackgroundColor3 = Theme.surfaceDown,
		BorderSizePixel = 0,
		ClearTextOnFocus = false,
		Font = Theme.font,
		PlaceholderText = placeholder,
		PlaceholderColor3 = Theme.textDisabled,
		Text = "",
		TextColor3 = Theme.text,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = position,
		Size = size,
	}, parent)
	addCorner(box, 6)
	addStroke(box, nil, 1)
	return box
end

function UI.mount(options: any?): any
	local opts = options or {}
	local connections: { any } = {}
	local treeTransient: { any } = {}
	local propertyTransient: { any } = {}
	local function track(list: { any }, signal: any, handler: any)
		local ok, connection = pcall(function()
			return signal:Connect(handler)
		end)
		if ok and connection then
			list[#list + 1] = connection
		end
	end
	local function connect(signal: any, handler: any)
		track(connections, signal, handler)
	end
	-- Row/edit connections are rebuilt constantly; keep them out of the
	-- lifecycle list so a long session cannot accumulate dead handles.
	local function connectTree(signal: any, handler: any)
		track(treeTransient, signal, handler)
	end
	local function connectProperty(signal: any, handler: any)
		track(propertyTransient, signal, handler)
	end
	local function clearList(list: { any })
		for _, connection in list do
			pcall(function()
				connection:Disconnect()
			end)
		end
		table.clear(list)
	end
	local function clearTreeTransient()
		clearList(treeTransient)
	end
	local function clearPropertyTransient()
		clearList(propertyTransient)
	end

	local parent = chooseParent()
	if not parent then
		error("Dex could not find a GUI parent")
	end

	local gui = make("ScreenGui", {
		Name = "SakuraDexExplorer",
		DisplayOrder = 9999,
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = true,
	})
	local attached = pcall(function()
		gui.Parent = parent
	end)
	if not attached or gui.Parent == nil then
		-- CoreGui can be readable but not writable in some executors; fall back
		-- to PlayerGui rather than dropping the whole explorer.
		local okPlayers, players = pcall(function()
			return game:GetService("Players")
		end)
		local playerGui = nil
		if okPlayers and players and players.LocalPlayer then
			playerGui = players.LocalPlayer:FindFirstChild("PlayerGui")
		end
		if playerGui then
			attached = pcall(function()
				gui.Parent = playerGui
			end)
		end
	end
	if not attached or gui.Parent == nil then
		pcall(function()
			gui:Destroy()
		end)
		error("Dex could not parent its ScreenGui")
	end
	pcall(function()
		gui:SetAttribute("ModMenuDexOwned", true)
		gui:SetAttribute("ModMenuDexVersion", tostring(ModMenu.Version or "0.8.2"))
	end)

	local root = make("Frame", {
		Name = "Root",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.new(0.84, 0, 0.70, 0),
		BackgroundColor3 = Theme.background,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, gui)
	addCorner(root, 12)
	addStroke(root, Theme.strokeColor, 1)

	local titleBar = make("Frame", {
		Name = "TitleBar",
		BackgroundColor3 = Theme.panel,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 36),
	}, root)
	local title = label(titleBar, {
		Name = "Title",
		Text = "Dex Explorer",
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextColor3 = Theme.text,
		Position = UDim2.new(0, 12, 0, 0),
		Size = UDim2.new(0, 180, 0, 36),
	})
	local subtitle = label(titleBar, {
		Name = "Subtitle",
		Text = "Sakura v" .. tostring(ModMenu.Version or "0.8.2") .. "  ·  Dex++-inspired",
		TextSize = 11,
		TextColor3 = Theme.muted,
		Position = UDim2.new(0, 150, 0, 0),
		Size = UDim2.new(0, 300, 0, 36),
	})
	local closeButton = button(titleBar, "×", 28, UDim2.new(1, -36, 0, 7))
	closeButton.Name = "Close"
	closeButton.TextSize = 16
	closeButton.TextColor3 = Theme.dangerText
	closeButton.BackgroundColor3 = Theme.surface

	local toolbar = make("Frame", {
		Name = "Toolbar",
		BackgroundColor3 = Theme.panel,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 0, 36),
		Size = UDim2.new(1, 0, 0, 34),
	}, root)

	local searchBox = input(toolbar, "Search workspace", UDim2.new(0, 28, 0, 6), UDim2.new(1, -320, 0, 22))
	searchBox.Name = "Search"
	local searchGlyph = label(toolbar, {
		Name = "SearchGlyph",
		Text = "⌕",
		TextSize = 15,
		TextColor3 = Theme.muted,
		Position = UDim2.new(0, 10, 0, 6),
		Size = UDim2.new(0, 16, 0, 22),
	})
	searchGlyph.ZIndex = 2

	local expandButton = button(toolbar, "Expand", 64, UDim2.new(1, -286, 0, 6))
	local collapseButton = button(toolbar, "Collapse", 64, UDim2.new(1, -218, 0, 6))
	local refreshButton = button(toolbar, "Refresh", 64, UDim2.new(1, -150, 0, 6))
	local clearButton = button(toolbar, "Clear", 64, UDim2.new(1, -82, 0, 6))

	local content = make("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 0, 70),
		Size = UDim2.new(1, 0, 1, -94),
	}, root)

	local leftPanel = make("Frame", {
		Name = "ExplorerPanel",
		BackgroundColor3 = Theme.background,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Size = UDim2.new(0.60, -5, 1, 0),
	}, content)
	addCorner(leftPanel, 8)
	addStroke(leftPanel, nil, 1)

	local explorerHeader = label(leftPanel, {
		Name = "ExplorerHeader",
		Text = "EXPLORER",
		TextSize = 11,
		TextColor3 = Theme.strokeColor,
		Position = UDim2.new(0, 10, 0, 2),
		Size = UDim2.new(1, -20, 0, 18),
	})

	local treeList = make("ScrollingFrame", {
		Name = "Tree",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.strokeColor,
		Position = UDim2.new(0, 0, 0, 20),
		Size = UDim2.new(1, 0, 1, -20),
		ClipsDescendants = true,
	}, leftPanel)

	local rightPanel = make("Frame", {
		Name = "PropertiesPanel",
		BackgroundColor3 = Theme.background,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Position = UDim2.new(0.60, 5, 0, 0),
		Size = UDim2.new(0.40, -5, 1, 0),
	}, content)
	addCorner(rightPanel, 8)
	addStroke(rightPanel, nil, 1)

	local propertiesHeader = label(rightPanel, {
		Name = "PropertiesHeader",
		Text = "PROPERTIES",
		TextSize = 11,
		TextColor3 = Theme.strokeColor,
		Position = UDim2.new(0, 10, 0, 2),
		Size = UDim2.new(1, -20, 0, 18),
	})

	local pathLabel = label(rightPanel, {
		Name = "SelectedPath",
		Text = "Select an instance",
		TextSize = 10,
		TextColor3 = Theme.muted,
		Position = UDim2.new(0, 10, 0, 19),
		Size = UDim2.new(1, -20, 0, 16),
	})
	pathLabel.TextTruncate = Enum.TextTruncate.AtEnd

	local propertySearch = input(
		rightPanel,
		"Filter properties",
		UDim2.new(0, 8, 0, 36),
		UDim2.new(1, -16, 0, 22)
	)
	propertySearch.Name = "PropertyFilter"

	local propertyList = make("ScrollingFrame", {
		Name = "Properties",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.strokeColor,
		Position = UDim2.new(0, 0, 0, 62),
		Size = UDim2.new(1, 0, 1, -62),
		ClipsDescendants = true,
	}, rightPanel)

	local statusBar = make("Frame", {
		Name = "StatusBar",
		BackgroundColor3 = Theme.panel,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 1, -24),
		Size = UDim2.new(1, 0, 0, 24),
	}, root)
	local statusLabel = label(statusBar, {
		Name = "Status",
		Text = "Ready",
		TextSize = 11,
		TextColor3 = Theme.muted,
		Position = UDim2.new(0, 10, 0, 0),
		Size = UDim2.new(1, -20, 1, 0),
	})

	local tree = Core.newTree(game)
	-- Selection is an Instance, not a node: every refresh rebuilds node tables.
	local selectedInstance: any = nil
	local searchQuery = ""
	local propertyQuery = ""
	local destroyed = false
	local lastRows = 0
	local lastTotalRows = 0
	local lastProperties: { any } = {}
	local searchState: any = nil
	local handle: any = {}
	local rowCap = tonumber(opts.RowCap) or DEFAULT_ROW_CAP
	if rowCap <= 0 then
		rowCap = DEFAULT_ROW_CAP
	end
	local editingProperty = false
	local rendering = false
	local renderCount = 0
	local refreshScheduleCount = 0
	local ignoredSelfEvents = 0
	local lastRenderedObject: any = nil
	local dirtyNodes: { [any]: boolean } = {}
	local refreshQueued = false

	local function setStatus(text: string, isError: boolean?)
		statusLabel.Text = text or ""
		statusLabel.TextColor3 = isError and Theme.dangerText or Theme.muted
	end

	local function trimQuery(text: any): string
		return string.match(tostring(text or ""), "^%s*(.-)%s*$") or ""
	end

	local function parentOf(object: any): any
		if object == nil then
			return nil
		end
		local ok, parent = pcall(function()
			return object.Parent
		end)
		return if ok then parent else nil
	end

	local function containsAncestor(object: any, ancestor: any): boolean
		if object == nil or ancestor == nil then
			return false
		end
		local current = object
		local guard = 0
		while current ~= nil and guard < 10000 do
			if current == ancestor then
				return true
			end
			current = parentOf(current)
			guard += 1
		end
		return false
	end

	local function menuGui(): any
		local menu = ModMenu.Menu
		if type(menu) == "table" then
			return menu.ScreenGui
		end
		return nil
	end

	local function isOwnGuiObject(object: any): boolean
		if object == nil then
			return false
		end
		if object == gui or containsAncestor(object, gui) then
			return true
		end
		local other = menuGui()
		if other ~= nil and (object == other or containsAncestor(object, other)) then
			return true
		end
		return false
	end

	local function isPropertyEditorFocused(): boolean
		if editingProperty then
			return true
		end
		local okService, inputService = pcall(function()
			return game:GetService("UserInputService")
		end)
		if okService and inputService then
			local okFocus, focused = pcall(function()
				return inputService:GetFocusedTextBox()
			end)
			if okFocus and focused ~= nil then
				return focused == propertyList or containsAncestor(focused, propertyList)
			end
		end
		return false
	end

	local function applyProperty(name: string, text: string, prop: any): (boolean, string)
		if destroyed then
			return false, "explorer is closing"
		end
		if not selectedInstance then
			return false, "no selection"
		end
		local ok, message = Core.setProperty(selectedInstance, name, text, prop)
		if ok then
			setStatus(message, false)
		end
		return ok, message
	end

	local function renderProperties()
		local previousObject = lastRenderedObject
		local previousCanvas = propertyList.CanvasPosition
		clearPropertyTransient()
		clear(propertyList)
		lastProperties = {}
		if not selectedInstance then
			lastRenderedObject = nil
			pathLabel.Text = "Select an instance"
			local hint = label(propertyList, {
				Text = "Select an instance in the explorer to inspect it.",
				TextColor3 = Theme.muted,
				TextSize = 12,
				Position = UDim2.new(0, 10, 0, 8),
				Size = UDim2.new(1, -20, 0, 24),
			})
			hint.TextWrapped = true
			propertyList.CanvasSize = UDim2.new(0, 0, 0, 40)
			return
		end

		local object = selectedInstance
		pcall(function()
			pathLabel.Text = Core.pathOf(object)
		end)
		local properties, total = Core.describe(object, {
			Query = propertyQuery,
			Max = 500,
			ShowReadOnly = true,
		})
		lastProperties = properties
		lastRenderedObject = object
		propertyList.CanvasSize = UDim2.new(0, 0, 0, 0)

		local y = 0
		local lastCategory = ""
		for _, prop in properties do
			if prop.Category ~= lastCategory then
				lastCategory = prop.Category
				local header = make("Frame", {
					BackgroundColor3 = Theme.panel,
					BackgroundTransparency = 0.25,
					BorderSizePixel = 0,
					Position = UDim2.new(0, 0, 0, y),
					Size = UDim2.new(1, 0, 0, 18),
				}, propertyList)
				label(header, {
					Text = string.upper(prop.Category),
					TextSize = 10,
					TextColor3 = Theme.strokeColor,
					Position = UDim2.new(0, 10, 0, 0),
					Size = UDim2.new(1, -20, 1, 0),
				})
				y += 18
			end

			local row = make("Frame", {
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Position = UDim2.new(0, 0, 0, y),
				Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
			}, propertyList)
			label(row, {
				Text = prop.Name,
				TextSize = 11,
				TextColor3 = Theme.textSecondary,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.new(0, 8, 0, 0),
				Size = UDim2.new(0.46, -10, 1, 0),
			})
			if prop.ReadOnly then
				local value = label(row, {
					Text = prop.ValueText,
					TextSize = 11,
					TextColor3 = Theme.textDisabled,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
					Position = UDim2.new(0.46, 0, 0, 0),
					Size = UDim2.new(0.54, -8, 1, 0),
				})
				value.Text = prop.ValueText
			else
				local editBox = make("TextBox", {
					BackgroundColor3 = Theme.surfaceDown,
					BackgroundTransparency = 0.1,
					BorderSizePixel = 0,
					ClearTextOnFocus = false,
					Font = Theme.font,
					MultiLine = prop.ValueType == "string",
					Text = prop.EditText or prop.ValueText,
					TextColor3 = Theme.text,
					TextSize = 11,
					TextXAlignment = Enum.TextXAlignment.Left,
					Position = UDim2.new(0.46, 0, 0, 2),
					Size = UDim2.new(0.54, -8, 0, ROW_HEIGHT - 4),
				}, row)
				addCorner(editBox, 4)
				addStroke(editBox, nil, 1)
				editBox.Name = "Value"
				local function commit()
					editingProperty = false
					if destroyed then
						return
					end
					local ok, message = applyProperty(prop.Name, editBox.Text, prop)
					if ok then
						renderProperties()
					else
						editBox.Text = prop.EditText or prop.ValueText
						setStatus(message, true)
					end
				end
				connectProperty(editBox.Focused, function()
					editingProperty = true
				end)
				connectProperty(editBox.FocusLost, commit)
				connectProperty(editBox.ReturnPressed, commit)
			end
			y += ROW_HEIGHT
		end

		if #properties == 0 then
			label(propertyList, {
				Text = if propertyQuery ~= "" then "No matching properties." else "No readable properties.",
				TextColor3 = Theme.muted,
				TextSize = 12,
				Position = UDim2.new(0, 10, 0, 8),
				Size = UDim2.new(1, -20, 0, 24),
			})
			y = 40
		end
		propertyList.CanvasSize = UDim2.new(0, 0, 0, math.max(40, y))
		-- Keep the user's scroll position while filtering/auto-refreshing the
		-- same instance; switching selection starts at the top.
		local preserve = previousObject == object and previousCanvas ~= nil
		pcall(function()
			propertyList.CanvasPosition = if preserve then previousCanvas else Vector2.new(0, 0)
		end)
		if total > #properties then
			setStatus(string.format("Showing %d of %d properties", #properties, total), false)
		end
	end

	local function selectInstance(instance: any)
		selectedInstance = instance
		renderProperties()
		-- Re-render rows so the highlight follows the selected instance.
		handle.Render()
	end

	local function rowClicked(node: any)
		if destroyed then
			return
		end
		selectInstance(node.Object)
	end

	local function renderTree()
		clearTreeTransient()
		clear(treeList)
		renderCount += 1
		local query = trimQuery(searchQuery)
		local search = nil
		if query ~= "" then
			search = Core.search(tree, query)
			searchState = search
		else
			searchState = nil
		end
		local rows = tree:visibleRows(search)
		lastTotalRows = #rows
		local visibleCount = math.min(#rows, rowCap)
		lastRows = visibleCount
		local rowsTruncated = #rows > visibleCount
		treeList.CanvasSize = UDim2.new(0, 0, 0, math.max(40, visibleCount * ROW_HEIGHT))

		if #rows == 0 then
			label(treeList, {
				Text = if search and search.Error then search.Error
					elseif query ~= "" then "No matches."
					else "No services available.",
				TextColor3 = Theme.muted,
				TextSize = 12,
				Position = UDim2.new(0, 10, 0, 8),
				Size = UDim2.new(1, -20, 0, 24),
			})
		end

		for index = 1, visibleCount do
			local info = rows[index]
			local node = info.Node
			local object = node.Object
			local isSelected = selectedInstance ~= nil and object == selectedInstance
			local row = make("TextButton", {
				Name = "Row",
				AutoButtonColor = false,
				BackgroundColor3 = isSelected and Theme.surface or Theme.panel,
				BackgroundTransparency = isSelected and 0 or 0.45,
				BorderSizePixel = 0,
				Text = "",
				Position = UDim2.new(0, 0, 0, (index - 1) * ROW_HEIGHT),
				Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
			}, treeList)
			addCorner(row, 4)

			local indent = info.Depth * 14
			if info.HasChildren then
				local arrow = make("TextButton", {
					Name = "Arrow",
					AutoButtonColor = false,
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					Font = Theme.font,
					Text = if info.Expanded then "▾" else "▸",
					TextColor3 = Theme.muted,
					TextSize = 13,
					Position = UDim2.new(0, 4 + indent, 0, 0),
					Size = UDim2.new(0, 14, 1, 0),
				}, row)
				connectTree(arrow.Activated, function()
					if destroyed then
						return
					end
					tree:toggle(node)
					handle.Render()
				end)
			end

			local glyph, color = Core.iconFor(object)
			local icon = label(row, {
				Name = "Icon",
				Text = glyph,
				TextColor3 = color,
				TextSize = 13,
				Position = UDim2.new(0, 20 + indent, 0, 0),
				Size = UDim2.new(0, 16, 1, 0),
			})
			icon.Text = glyph

			local name = label(row, {
				Name = "Name",
				Text = tostring(object.Name or ""),
				TextColor3 = if info.Matched then Theme.strokeColor else Theme.text,
				TextSize = 12,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.new(0, 38 + indent, 0, 0),
				Size = UDim2.new(1, -150 - indent, 1, 0),
			})
			name.Text = tostring(object.Name or "")

			local classLabel = label(row, {
				Name = "Class",
				Text = tostring(object.ClassName or "Instance"),
				TextColor3 = Theme.textDisabled,
				TextSize = 10,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.new(1, -112, 0, 0),
				Size = UDim2.new(0, 106, 1, 0),
			})
			classLabel.Text = tostring(object.ClassName or "Instance")

			connectTree(row.MouseEnter, function()
				if not destroyed and not isSelected then
					row.BackgroundTransparency = 0.2
					row.BackgroundColor3 = Theme.surfaceHover
				end
			end)
			connectTree(row.MouseLeave, function()
				if not destroyed and not isSelected then
					row.BackgroundTransparency = 0.45
					row.BackgroundColor3 = Theme.panel
				end
			end)
			connectTree(row.Activated, function()
				rowClicked(node)
			end)
		end

		local truncation = if rowsTruncated
			then string.format(" · showing first %d of %d rows", visibleCount, #rows)
			else ""
		if search then
			if search.Error then
				setStatus(search.Error, true)
			elseif search.Truncated then
				setStatus(string.format("%d match(es), stopped at %d nodes%s", #search.Results, search.Visited, truncation), false)
			else
				setStatus(string.format("%d match(es) · %d row(s)%s", #search.Results, visibleCount, truncation), false)
			end
		else
			setStatus(string.format("%d row(s) · %d service(s)%s", visibleCount, #tree:childrenOf(tree.Root), truncation), false)
		end
	end

	-- Every GUI mutation is wrapped so descendant signals fired synchronously by
	-- our own row creation can never schedule another refresh mid-render.
	local function guardedRender(fn: () -> ())
		if destroyed then
			return
		end
		if rendering then
			fn()
			return
		end
		rendering = true
		local ok, err = pcall(fn)
		rendering = false
		if not ok then
			setStatus("Render error: " .. tostring(err), true)
		end
	end

	local function invalidateForChange(object: any)
		if destroyed or rendering then
			return
		end
		if isOwnGuiObject(object) then
			ignoredSelfEvents += 1
			return
		end
		-- Find the nearest cached node for this branch. Start at the changed
		-- object's parent: both additions and removals dirty the parent's child
		-- list (starting at the object itself would invalidate its own subtree on
		-- removal and leave the stale row behind). If the branch was never
		-- expanded/searched it has no rows to update; refresh will load it lazily
		-- when the user opens it. Only a direct DataModel child can require a
		-- root refresh, otherwise irrelevant deep events do nothing.
		local directParent = parentOf(object)
		local current = directParent or object
		local guard = 0
		local found = false
		while current ~= nil and current ~= game and guard < 10000 do
			local node = tree.Nodes[current]
			if node ~= nil and node.Children ~= nil then
				dirtyNodes[node] = true
				found = true
				break
			end
			current = parentOf(current)
			guard += 1
		end
		if not found then
			if object == game or directParent == game then
				dirtyNodes[tree.Root] = true
			end
		end
		if next(dirtyNodes) == nil then
			return
		end
		refreshScheduleCount += 1
		if refreshQueued then
			return
		end
		refreshQueued = true
		local function run()
			refreshQueued = false
			if destroyed then
				return
			end
			local pending = dirtyNodes
			dirtyNodes = {}
			local changed = false
			for node in pending do
				if tree.Nodes[node.Object] == node and tree:invalidateNode(node) then
					changed = true
				end
			end
			if changed then
				guardedRender(renderTree)
			end
			if selectedInstance ~= nil and not isPropertyEditorFocused() then
				guardedRender(renderProperties)
			end
		end
		if type(task.delay) == "function" then
			task.delay(0.15, run)
		else
			task.defer(run)
		end
	end

	-- Public handle -----------------------------------------------------------
	handle.Gui = gui
	handle.Root = root
	handle.Tree = tree
	handle.Select = function(instance: Instance)
		if instance == nil then
			return false
		end
		local node = tree.Nodes[instance]
		local chain = tree:pathOf(instance)
		if not node then
			-- New instances can appear after the tree was first built. Refresh
			-- cached children before walking so an external selection still
			-- finds its node instead of silently failing.
			tree:refresh()
			chain = tree:pathOf(instance)
			-- Ensure the parent chain exists for a direct external selection.
			-- A real chain starts at game; the test/mock tree may start at a
			-- service that is not parented to the DataModel yet.
			local current = tree.Root
			local startIndex = 1
			if chain[1] == tree.Root.Object then
				startIndex = 2
			end
			for index = startIndex, #chain do
				local found = nil
				for _, child in tree:childrenOf(current) do
					if child.Object == chain[index] then
						found = child
						break
					end
				end
				current = found or current
			end
			node = tree.Nodes[instance]
		end
		if node then
			for index = 1, #chain - 1 do
				local parentNodeEntry = tree.Nodes[chain[index]]
				if parentNodeEntry then
					tree:setExpanded(parentNodeEntry, true)
				end
			end
			selectedInstance = instance
			guardedRender(renderProperties)
			guardedRender(renderTree)
			return true
		end
		return false
	end
	handle.SetSearch = function(text: string)
		searchBox.Text = text or ""
		searchQuery = text or ""
		guardedRender(renderTree)
	end
	handle.SetPropertyFilter = function(text: string)
		propertySearch.Text = text or ""
		propertyQuery = text or ""
		guardedRender(renderProperties)
	end
	handle.EditProperty = function(name: string, text: string): (boolean, string)
		local found = nil
		for _, prop in lastProperties do
			if prop.Name == name then
				found = prop
				break
			end
		end
		local ok, message = applyProperty(name, text, found)
		if ok then
			guardedRender(renderProperties)
		end
		return ok, message
	end
	handle.ExpandSelected = function()
		local node = selectedInstance and tree.Nodes[selectedInstance]
		if node then
			tree:setExpanded(node, true)
		elseif not selectedInstance then
			for _, serviceNode in tree:childrenOf(tree.Root) do
				if tree:hasChildren(serviceNode) then
					tree:setExpanded(serviceNode, true)
				end
			end
		end
		guardedRender(renderTree)
	end
	handle.CollapseSelected = function()
		local node = selectedInstance and tree.Nodes[selectedInstance]
		if node then
			tree:setExpanded(node, false)
		elseif not selectedInstance then
			tree:collapseAll()
		end
		guardedRender(renderTree)
	end
	handle.Refresh = function()
		tree:refresh()
		guardedRender(renderTree)
		if selectedInstance ~= nil and not isPropertyEditorFocused() then
			guardedRender(renderProperties)
		end
	end
	handle.Render = function()
		guardedRender(renderTree)
	end
	handle.GetRowCount = function(): number
		return lastRows
	end
	handle.GetTotalRowCount = function(): number
		return lastTotalRows
	end
	handle.GetProperties = function(): { any }
		return lastProperties
	end
	handle.GetSelected = function(): any
		return selectedInstance
	end
	handle.GetSearchState = function(): any
		return searchState
	end
	handle.GetStatus = function(): string
		return statusLabel.Text
	end
	handle.SetRowCap = function(value: number)
		local numeric = tonumber(value)
		if numeric and numeric > 0 then
			rowCap = math.floor(numeric)
		end
		guardedRender(renderTree)
	end
	handle.GetStats = function(): any
		return {
			Renders = renderCount,
			RefreshSchedules = refreshScheduleCount,
			IgnoredSelfEvents = ignoredSelfEvents,
			RowCap = rowCap,
			LastRows = lastRows,
			LastTotalRows = lastTotalRows,
		}
	end
	handle.Destroy = function()
		if destroyed then
			return
		end
		destroyed = true
		clearTreeTransient()
		clearPropertyTransient()
		for _, connection in connections do
			pcall(function()
				connection:Disconnect()
			end)
		end
		table.clear(connections)
		pcall(function()
			gui:Destroy()
		end)
		if UI.active == handle then
			UI.active = nil
		end
	end

	-- Wiring -----------------------------------------------------------------
	local searchDebounce = 0
	connect(searchBox:GetPropertyChangedSignal("Text"), function()
		if destroyed then
			return
		end
		searchDebounce += 1
		local generation = searchDebounce
		local text = searchBox.Text
		task.defer(function()
			if destroyed or generation ~= searchDebounce then
				return
			end
			searchQuery = text or ""
			guardedRender(renderTree)
		end)
	end)
	connect(propertySearch:GetPropertyChangedSignal("Text"), function()
		if destroyed then
			return
		end
		propertyQuery = propertySearch.Text or ""
		guardedRender(renderProperties)
	end)
	connect(clearButton.Activated, function()
		searchBox.Text = ""
		searchQuery = ""
		guardedRender(renderTree)
	end)
	connect(expandButton.Activated, function()
		handle.ExpandSelected()
	end)
	connect(collapseButton.Activated, function()
		handle.CollapseSelected()
	end)
	connect(refreshButton.Activated, function()
		handle.Refresh()
	end)
	connect(closeButton.Activated, function()
		if destroyed then
			return
		end
		local callback = opts.OnClose
		handle.Destroy()
		if callback then
			pcall(callback)
		end
	end)

	-- Live instances: only invalidate the affected cached branch, ignore events
	-- from our own Dex/menu GUIs, and debounce. A game object added under a
	-- collapsed/never-loaded branch needs no work at all.
	for _, eventName in { "DescendantAdded", "DescendantRemoving" } do
		local ok, signal = pcall(function()
			return game[eventName]
		end)
		if ok and signal then
			connect(signal, function(object: any)
				invalidateForChange(object)
			end)
		end
	end

	guardedRender(function()
		renderTree()
		renderProperties()
	end)

	UI.active = handle
	return handle
end

UI.destroyActive = function()
	if UI.active then
		pcall(function()
			UI.active.Destroy()
		end)
		UI.active = nil
	end
end
