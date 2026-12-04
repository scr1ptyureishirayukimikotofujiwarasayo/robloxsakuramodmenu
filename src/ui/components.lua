--!strict
-- ui/components.luau
local S = ModMenu.Services
local Theme = ModMenu.Theme

local function button(parent: Instance, text: string, callback: (() -> ())?): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -8, 0, 30)
	btn.BackgroundColor3 = Theme.surface
	btn.TextColor3 = Theme.text
	btn.Font = Theme.font
	btn.TextSize = Theme.normalText
	btn.Text = text
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	Theme.corner(btn, 8)
	Theme.gradient(btn)
	Theme.stroke(btn, nil, 1)
	Theme.textStroke(btn, 0.6)
	Theme.hover(btn)
	btn.Parent = parent
	if callback then
		btn.Activated:Connect(function()
			pcall(callback)
		end)
	end
	return btn
end

-- Switch-style toggle: rounded track + animated knob that slides and tints
-- the track to the accent colour when on. State and feature dispatch live in
-- ModMenu.Actions; this widget only renders and forwards clicks, so duplicate
-- controls (Home + Visual "Fullbright") stay in sync.
local function toggle(parent: Instance, id: string, label: string, initial: boolean?, apply: ((boolean) -> ())?): Frame
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 30)
	row.BackgroundTransparency = 1
	row.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -62, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.TextColor3 = Theme.text
	lbl.Font = Theme.font
	lbl.TextSize = Theme.normalText
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = label
	lbl.Parent = row
	Theme.textStroke(lbl, 0.65)

	-- Reads saved config, falls back to `initial`, and registers the feature
	-- callback without running it (init.luau re-applies saved ON toggles once).
	local state = ModMenu.Actions.registerToggle(id, apply, initial)

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0, 44, 0, 24)
	btn.Position = UDim2.new(1, -48, 0.5, -12)
	btn.BackgroundColor3 = Theme.surfaceDown
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.AutoButtonColor = false
	Theme.corner(btn, 12)
	btn.Parent = row

	local trackStroke = Theme.stroke(btn, nil, 1)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.new(0, 18, 0, 18)
	knob.Position = UDim2.new(0, 3, 0.5, 0)
	knob.AnchorPoint = Vector2.new(0, 0.5)
	knob.BackgroundColor3 = Theme.knob
	knob.BorderSizePixel = 0
	Theme.corner(knob, 9)
	Theme.gradient(knob)
	Theme.stroke(knob, nil, 1)
	knob.Parent = btn

	local function refresh(): ()
		if state then
			Theme.tween(btn, Theme.tweenMed, { BackgroundColor3 = ModMenu.Theme.accent() })
			Theme.tween(trackStroke, Theme.tweenMed, { Color = ModMenu.Theme.accent() })
			Theme.tween(knob, Theme.tweenPop, { Position = UDim2.new(1, -21, 0.5, 0) })
		else
			Theme.tween(btn, Theme.tweenFast, { BackgroundColor3 = Theme.surfaceDown })
			Theme.tween(trackStroke, Theme.tweenFast, { Color = Color3.fromRGB(0, 0, 0) })
			Theme.tween(knob, Theme.tweenFast, { Position = UDim2.new(0, 3, 0.5, 0) })
		end
	end
	refresh()

	-- Actions fans every change out to each widget registered for this id.
	ModMenu.Actions.addToggleSync(id, function(newState: boolean)
		if newState ~= state then
			state = newState
			refresh()
		end
	end)

	-- Hover tint only while off; refresh() owns the colour when on.
	btn.MouseEnter:Connect(function()
		if not state then
			Theme.tween(btn, nil, { BackgroundColor3 = Theme.surfaceHover })
		end
	end)
	btn.MouseLeave:Connect(function()
		if not state then
			Theme.tween(btn, nil, { BackgroundColor3 = Theme.surfaceDown })
		end
	end)

	btn.Activated:Connect(function()
		ModMenu.Actions.setToggle(id, not ModMenu.Actions.getToggle(id))
	end)

	return row
end

local function slider(parent: Instance, id: string, label: string, min: number, max: number, initial: number?, apply: ((number) -> ())?): Frame
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 42)
	row.BackgroundTransparency = 1
	row.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.55, 0, 0, 16)
	lbl.BackgroundTransparency = 1
	lbl.TextColor3 = Theme.text
	lbl.Font = Theme.font
	lbl.TextSize = 13
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = label
	lbl.Parent = row
	Theme.textStroke(lbl, 0.65)

	local val = Instance.new("TextLabel")
	val.Size = UDim2.new(0.45, 0, 0, 16)
	val.Position = UDim2.new(0.55, 0, 0, 0)
	val.BackgroundTransparency = 1
	val.TextColor3 = Theme.textSecondary
	val.Font = Theme.font
	val.TextSize = 13
	val.TextXAlignment = Enum.TextXAlignment.Right
	val.Text = ""
	val.Parent = row

	-- Taller invisible container so touch drags have a usable hit area; the
	-- visible 6px track, the fill and the thumb all live inside it.
	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(1, 0, 0, 18)
	bar.Position = UDim2.new(0, 0, 0, 22)
	bar.BackgroundTransparency = 1
	bar.Parent = row

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, 0, 0, 6)
	track.Position = UDim2.new(0, 0, 0.5, -3)
	track.BackgroundColor3 = Theme.surfaceDown
	track.BorderSizePixel = 0
	Theme.corner(track, 3)
	Theme.stroke(track, nil, 1)
	track.Parent = bar

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BorderSizePixel = 0
	Theme.corner(fill, 3)
	Theme.gradient(fill)
	fill.Parent = track

	local thumb = Instance.new("Frame")
	thumb.Size = UDim2.new(0, 12, 0, 12)
	thumb.AnchorPoint = Vector2.new(0.5, 0.5)
	thumb.Position = UDim2.new(0, 0, 0.5, 0)
	thumb.BackgroundColor3 = Theme.knob
	thumb.BorderSizePixel = 0
	Theme.corner(thumb, 6)
	Theme.stroke(thumb, ModMenu.Theme.accent(), 1.5)
	thumb.Parent = bar

	local value = ModMenu.Actions.registerNumber(id, apply, min, max, initial)
	local dragInput: InputObject? = nil
	local dragging = false
	local range = max - min

	local function format(v: number): string
		-- %g keeps integers clean ("400"), decimals compact ("196.2", "0.05").
		return string.format("%g", v)
	end

	-- Render-only: Actions owns State.numbers/touched and calls feature code.
	local function render(v: number)
		value = math.clamp(v, min, max)
		local pct = if range > 0 then (value - min) / range else 0
		fill.Size = UDim2.new(pct, 0, 1, 0)
		fill.BackgroundColor3 = ModMenu.Theme.accent()
		thumb.Position = UDim2.new(pct, 0, 0.5, 0)
		thumb.BackgroundColor3 = Theme.knob
		val.Text = format(value)
	end

	local function setValue(v: number)
		ModMenu.Actions.setNumber(id, v, { save = false })
	end

	ModMenu.Actions.addNumberSync(id, function(v: number)
		render(v)
	end)

	local function updateFromPointer(x: number)
		local width = track.AbsoluteSize.X
		if width <= 0 then return end
		local pct = math.clamp((x - track.AbsolutePosition.X) / width, 0, 1)
		setValue(min + range * pct)
	end

	-- Thumb grows slightly while hovered / held for a tactile feel.
	thumb.MouseEnter:Connect(function()
		Theme.tween(thumb, nil, { Size = UDim2.new(0, if dragging then 15 else 13, 0, if dragging then 15 else 13) })
	end)
	thumb.MouseLeave:Connect(function()
		if not dragging then
			Theme.tween(thumb, nil, { Size = UDim2.new(0, 12, 0, 12) })
		end
	end)

	local menuConns = ModMenu.State.getConnections("menu")
	table.insert(menuConns, bar.InputBegan:Connect(function(input)
		if dragInput then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragInput = input
			dragging = true
			Theme.tween(thumb, nil, { Size = UDim2.new(0, 15, 0, 15) })
			updateFromPointer(input.Position.X)
		end
	end))
	table.insert(menuConns, S.UserInputService.InputEnded:Connect(function(input)
		if input == dragInput then
			dragInput = nil
			dragging = false
			Theme.tween(thumb, nil, { Size = UDim2.new(0, 12, 0, 12) })
			pcall(ModMenu.Config.save)
		end
	end))
	table.insert(menuConns, S.UserInputService.InputChanged:Connect(function(input)
		local active = dragInput
		if active and (input == active or (active.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement)) then
			updateFromPointer(input.Position.X)
		end
	end))

	-- Show the stored/default value without running the feature on load.
	render(value)
	-- Number calls the user makes later are re-applied by Actions.applySavedNumbers
	-- (respawn / restore); untouched defaults are never forced on the game.
	-- Let callers update the UI value without marking it "touched" or firing apply.
	-- State is updated too so the next save does not resurrect the old value.
	ModMenu.UI.sliderSet[id] = function(v: number)
		ModMenu.State.numbers[id] = v
		render(v)
	end
	return row
end

local function section(parent: Instance, text: string): Frame
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 24)
	row.BackgroundTransparency = 1
	row.Parent = parent

	local tick = Instance.new("Frame")
	tick.Size = UDim2.new(0, 3, 0, 12)
	tick.Position = UDim2.new(0, 0, 0.5, -6)
	tick.BackgroundColor3 = ModMenu.Theme.accent()
	tick.BorderSizePixel = 0
	Theme.corner(tick, 2)
	tick.Parent = row

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -14, 1, 0)
	lbl.Position = UDim2.new(0, 11, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.TextColor3 = Theme.muted
	lbl.Font = Theme.font
	lbl.TextSize = 13
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = string.upper(text)
	lbl.Parent = row
	Theme.textStroke(lbl, 0.7)
	return row
end

local function dropdown(parent: Instance, id: string, label: string, items: { string }, initial: string?, apply: ((string) -> ())?): Frame
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 30)
	row.BackgroundTransparency = 1
	row.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.4, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.TextColor3 = Theme.text
	lbl.Font = Theme.font
	lbl.TextSize = 13
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = label
	lbl.Parent = row
	Theme.textStroke(lbl, 0.65)

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0.6, 0, 1, -4)
	btn.Position = UDim2.new(0.4, 0, 0, 2)
	btn.BackgroundColor3 = Theme.surface
	btn.TextColor3 = Theme.text
	btn.Font = Theme.font
	btn.TextSize = 13
	btn.TextTruncate = Enum.TextTruncate.AtEnd
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	Theme.corner(btn, 8)
	Theme.gradient(btn)
	Theme.stroke(btn, nil, 1)
	Theme.textStroke(btn, 0.6)
	btn.Parent = row
	Theme.hover(btn)

	local selected = ModMenu.Actions.registerString(id, apply, items, initial)
	btn.Text = selected
	local open = false
	local list = Instance.new("ScrollingFrame")
	list.Size = UDim2.new(0.6, 0, 0, math.min(#items * 22, 160))
	list.BackgroundColor3 = Theme.panel
	list.BackgroundTransparency = 0.04
	list.BorderSizePixel = 0
	list.Visible = false
	list.ZIndex = 200
	list.ScrollBarThickness = 4
	list.ScrollBarImageTransparency = 0.4
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new(0, 0, 0, #items * 22)
	Theme.corner(list, 8)
	Theme.stroke(list, nil, 1)
	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 1)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = list
	-- Host the options in the ScreenGui, not the scrolling row/panel: a panel's
	-- ClipsDescendants would otherwise slice a dropdown near the bottom in half.
	local host = (ModMenu.Menu and ModMenu.Menu.ScreenGui) or row
	list.Parent = host

	local function placeList()
		local maxHeight = math.min(#items * 22, 160)
		local inset = 0
		local okInset, guiInset = pcall(function()
			return game:GetService("GuiService"):GetGuiInset()
		end)
		if okInset and typeof(guiInset) == "Vector2" then
			inset = guiInset.Y
		end
		list.Size = UDim2.fromOffset(btn.AbsoluteSize.X, maxHeight)
		list.Position = UDim2.fromOffset(btn.AbsolutePosition.X, btn.AbsolutePosition.Y + btn.AbsoluteSize.Y - inset)
		list.CanvasSize = UDim2.new(0, 0, 0, #items * 22)
	end

	local function setOpen(value: boolean)
		open = value
		if value then placeList() end
		list.Visible = value
	end

	local function buildItems(newItems: { string })
		items = newItems
		ModMenu.Actions.updateChoices(id, items)
		for _, child in list:GetChildren() do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
		list.CanvasSize = UDim2.new(0, 0, 0, #items * 22)
		for i, item in items do
			local b = Instance.new("TextButton")
			b.Size = UDim2.new(1, 0, 0, 22)
			b.LayoutOrder = i
			b.BackgroundColor3 = Theme.surface
			b.TextColor3 = if item == selected then ModMenu.Theme.accent() else Theme.text
			b.Font = Theme.font
			b.TextSize = 13
			b.Text = item
			b.TextTruncate = Enum.TextTruncate.AtEnd
			b.BorderSizePixel = 0
			b.AutoButtonColor = false
			b.Parent = list
			Theme.textStroke(b, 0.6)
			b.MouseEnter:Connect(function()
				Theme.tween(b, nil, { BackgroundColor3 = Theme.surfaceHover })
			end)
			b.MouseLeave:Connect(function()
				Theme.tween(b, nil, { BackgroundColor3 = Theme.surface })
			end)
			b.Activated:Connect(function()
				setOpen(false)
				ModMenu.Actions.setString(id, item)
			end)
		end
		if open then placeList() end
	end
	buildItems(items)

	-- Actions fans selection changes out to this widget (and any other control
	-- registered under the same id) without re-running the feature twice.
	ModMenu.Actions.addStringSync(id, function(value: string)
		selected = value
		btn.Text = value
		for _, child in list:GetChildren() do
			if child:IsA("TextButton") then
				child.TextColor3 = if child.Text == value then ModMenu.Theme.accent() else Theme.text
			end
		end
	end)

	-- Let callers repopulate the options (e.g. as players join/leave).
	ModMenu.UI.dropdowns[id] = { refresh = buildItems }
	-- Let callers update the shown selection without firing apply (config wipe).
	ModMenu.UI.dropdownSet[id] = function(v: string)
		selected = v
		btn.Text = v
	end

	btn.Activated:Connect(function()
		if not open and ModMenu.UI.hideDropdowns then
			ModMenu.UI.hideDropdowns() -- only one dropdown open at a time
		end
		setOpen(not open)
	end)
	table.insert(ModMenu.UI.dropdownLists, function() setOpen(false) end)

	-- Do not run apply() at construction: a dropdown's default item was switching
	-- the camera to the first player and firing a player-info notification on load.
	return row
end

ModMenu.UI = ModMenu.UI or {}
-- Toggle/number registries are owned by ModMenu.Actions and mirrored onto UI.*
-- at Actions load; they are deliberately not reset here or the mirror would be
-- overwritten with a fresh table.
ModMenu.UI.dropdowns = {}
ModMenu.UI.dropdownLists = {}
-- Live widget setters, so callers can push values back into the UI (e.g. Reset
-- Movement / Wipe Config) without re-triggering the feature callbacks.
ModMenu.UI.sliderSet = {}
ModMenu.UI.dropdownSet = {}
-- Close every open dropdown option list (called when the menu closes or the
-- tab switches, since the lists now live in the ScreenGui rather than a panel).
ModMenu.UI.hideDropdowns = function()
	for _, hide in ModMenu.UI.dropdownLists do
		pcall(hide)
	end
end
ModMenu.UI.Components = {
	button = button,
	toggle = toggle,
	slider = slider,
	section = section,
	dropdown = dropdown,
}
