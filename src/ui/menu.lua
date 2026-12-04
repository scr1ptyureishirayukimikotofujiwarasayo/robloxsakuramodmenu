--!strict
-- ui/menu.luau
local S = ModMenu.Services
local UserInputService = S.UserInputService
local Theme = ModMenu.Theme

local function lighten(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(1, 1, 1), amount)
end

-- Background image resolution chain (unchanged, live-verified on Real):
--   1. getcustomasset over a local PNG in the executor's workspace folder.
--   2. BACKGROUND_ASSET_ID uploaded decal.
--   3. Solid themed background.
local BACKGROUND_FILES = { "ModMenuBackground.png", "picture.png" } -- files in the executor's workspace folder
local BACKGROUND_URL = ModMenu.Config.repoBase .. "picture.png"
local BACKGROUND_ASSET_ID = "86915755447721"
local PNG_MAGIC = "\137PNG\r\n\26\n"

local function hasValidPngFile(path: string): boolean
	if not readfile then return false end
	local ok, data = pcall(readfile, path)
	return ok and type(data) == "string" and data:sub(1, 8) == PNG_MAGIC
end

local function ensureLocalBackgroundFile(): string?
	for _, file in BACKGROUND_FILES do
		if hasValidPngFile(file) then
			return file
		end
	end
	-- Attempt to download picture.png into ModMenuBackground.png if missing
	local target = BACKGROUND_FILES[1]
	local body: string? = nil
	local okGet, got = pcall(function()
		return game:HttpGet(BACKGROUND_URL, true)
	end)
	if okGet and type(got) == "string" and got:sub(1, 8) == PNG_MAGIC then
		body = got
	elseif httprequest then
		local okReq, resp = pcall(httprequest, { Url = BACKGROUND_URL, Method = "GET" })
		if okReq and resp then
			local raw = if type(resp) == "string" then resp elseif type(resp) == "table" then (resp.Body or resp.body or resp.Content or resp.content or resp.data) else nil
			if type(raw) == "string" and raw:sub(1, 8) == PNG_MAGIC then
				body = raw
			end
		end
	end
	if body and writefile then
		pcall(function()
			local ok = pcall(writefile, target, body, true)
			if not ok then
				writefile(target, body)
			end
		end)
		if hasValidPngFile(target) then
			return target
		end
	end
	return nil
end

-- Returns (content id or nil, source tag "custom" | "rbxassetid" | "none").
-- Must not touch the network: first UI construction runs on the main thread,
-- and a blocking HttpGet there froze the menu for seconds on slow machines.
local function resolveExistingBackground(): (string?, string)
	local custom = getcustomasset or getsynasset
	if custom then
		for _, file in BACKGROUND_FILES do
			if not readfile or hasValidPngFile(file) then
				local ok, cid = pcall(custom, file)
				if ok and type(cid) == "string" and cid ~= "" then
					return cid, "custom"
				end
			end
		end
	end
	if BACKGROUND_ASSET_ID ~= "" then
		return "rbxassetid://" .. BACKGROUND_ASSET_ID, "rbxassetid"
	end
	return nil, "none"
end

-- Always create our own ScreenGui. gethui() and syn.protect_gui() return a
-- *container* (CoreGui or a hidden folder), not a ScreenGui, so ScreenGui-only
-- properties must never be set on their result.
local function destroyExistingGui()
	local containers = {}
	local seen = {}
	local function addContainer(holder: any)
		if typeof(holder) == "Instance" and not seen[holder] then
			seen[holder] = true
			table.insert(containers, holder)
		end
	end

	-- gethui() can return a hidden folder that is neither CoreGui nor PlayerGui.
	-- Skipping it is how a previous run's window survived on some executors.
	if type(gethui) == "function" then
		local okHidden, hidden = pcall(gethui)
		if okHidden then
			addContainer(hidden)
		end
	end
	local okCore, coreGui = pcall(function() return game:GetService("CoreGui") end)
	if okCore then
		addContainer(coreGui)
	end
	local lp = ModMenu.Services.Players.LocalPlayer
	local pg = lp and lp:FindFirstChild("PlayerGui")
	if pg then
		addContainer(pg)
	end
	-- A previous run's global reference may still point at a live window.
	local previous = ModMenu.Menu
	if typeof(previous) == "table" and typeof(previous.ScreenGui) == "Instance" and previous.ScreenGui.Name == "ModMenu" then
		pcall(function() previous.ScreenGui:Destroy() end)
	end

	for _, holder in containers do
		for _, descendant in holder:GetDescendants() do
			if descendant:IsA("ScreenGui") and descendant.Name == "ModMenu" then
				pcall(function() descendant:Destroy() end)
			end
		end
	end
	-- Drop last run's global input listeners too, or every reload doubles them.
	ModMenu.State.clearConnections("menu")
end
destroyExistingGui()

local function trackConnection(conn: RBXScriptConnection)
	table.insert(ModMenu.State.getConnections("menu"), conn)
	return conn
end

local function makeScreenGui(): ScreenGui
	local g = Instance.new("ScreenGui")
	g.Name = "ModMenu"
	g.ResetOnSpawn = false
	g.DisplayOrder = 2147483647
	return g
end

local function preferredContainer(): Instance?
	if gethui then
		local ok, container = pcall(gethui)
		if ok and typeof(container) == "Instance" then
			return container
		end
	end
	local okCore, coreGui = pcall(function() return game:GetService("CoreGui") end)
	if okCore and coreGui then
		return coreGui
	end
	return nil
end

local parentGui = makeScreenGui()
if syn_protect_gui then
	pcall(syn_protect_gui, parentGui)
end
local container = preferredContainer()
local parented = false
if container then
	parented = pcall(function() parentGui.Parent = container end)
end
if not parented then
	local lp = ModMenu.Services.Players.LocalPlayer
	local pg = lp and lp:FindFirstChild("PlayerGui")
	if not pg and lp then
		pg = lp:WaitForChild("PlayerGui", 10)
	end
	if pg then
		parented = pcall(function() parentGui.Parent = pg end)
	end
end
if not parented then
	warn("[ModMenu] could not parent UI; menu will not be visible")
end

-- live-reload tears down STATE on the next deploy; make that destroy the GUI
-- as well so a reload never leaves a ghost window behind.
if STATE and STATE.onCleanup then
	STATE.onCleanup(function()
		pcall(function() parentGui:Destroy() end)
		ModMenu.State.clearConnections("menu")
	end)
end

ModMenu.Menu = { ScreenGui = parentGui, Open = false }

local screen = ModMenu.Menu.ScreenGui
screen.Name = "ModMenu"
screen.ResetOnSpawn = false

local root = Instance.new("Frame")
root.Name = "Root"
root.Size = ModMenu.State.settings.menuSize
root.Position = UDim2.new(0.5, -250, 0.5, -180)
root.BackgroundColor3 = Theme.background
root.BackgroundTransparency = 0
root.BorderSizePixel = 0
root.ZIndex = 0
root.ClipsDescendants = true -- keeps the photo inside the rounded corners
-- Consume mouse input over the window so "Click Teleport"/"Click Delete"
-- (which filter on gameProcessed) ignore clicks on empty menu space too.
root.Active = true
Theme.corner(root, 12)
root.Visible = false
root.Parent = screen
ModMenu.Menu.Root = root
Theme.stroke(root, Theme.accent(), 1.5)

-- Open/close animation scale: the whole window pops in with a short Back ease
-- and shrinks away on close (see setOpen). Cheap - one number tween per toggle.
local uiScale = Instance.new("UIScale")
uiScale.Scale = 1
uiScale.Parent = root

-- Rendering rules below were verified live on the Real executor:
--  * ZIndex is sorted across the WHOLE ScreenGui, not per subtree. A photo
--    behind the UI therefore needs ZIndex 0 AND a transparent root background,
--    otherwise the opaque root frame paints straight over it (this is what
--    made the menu look "black" even with a valid image).
--  * Widgets default to ZIndex 1, so without an explicit pass they end up
--    under their own panels. applyZOrder() assigns depth-based ZIndex values
--    so children always draw above their parents. Call it again after adding
--    new widgets (init.luau does this once the panels are populated).
--  * Dim the photo with ImageColor3, never a black overlay frame: any overlay
--    above ZIndex 0 also darkens the text sitting on top of it.
local backgroundImage = Instance.new("ImageLabel")
backgroundImage.Name = "BackgroundImage"
backgroundImage.Size = UDim2.fromScale(1, 1)
backgroundImage.Position = UDim2.fromOffset(0, 0)
backgroundImage.BackgroundTransparency = 1
backgroundImage.BorderSizePixel = 0
backgroundImage.ScaleType = Enum.ScaleType.Crop
backgroundImage.ZIndex = 0
backgroundImage.Visible = false
backgroundImage.Parent = root
ModMenu.Menu.BackgroundImage = backgroundImage

local imageId, imageSource = resolveExistingBackground()
local hasImage = imageId ~= nil
local backgroundToken = 0

local function applyBackground()
	local on = hasImage and ModMenu.State.toggles["settings.backgroundImage"] ~= false
	local brightness = math.clamp(ModMenu.State.numbers["settings.bgBrightness"] or 80, 0, 255)
	backgroundImage.Visible = on
	backgroundImage.ImageColor3 = Color3.fromRGB(brightness, brightness, brightness)
	root.BackgroundTransparency = if on then 1 else 0
end
ModMenu.Menu.applyBackground = applyBackground

if hasImage then
	backgroundImage.Image = imageId
	if imageSource == "rbxassetid" then
		-- Uploaded decals may never load on some executors; fall back to solid.
		local token = backgroundToken
		task.spawn(function()
			for _ = 1, 8 do
				local ok, isLoaded = pcall(function()
					return backgroundImage.IsLoaded
				end)
				if not ok then return end -- member missing: leave the image alone
				if isLoaded then return end
				task.wait(1)
				if token ~= backgroundToken then return end -- local background took over
			end
			hasImage = false
			applyBackground()
			warn(`[ModMenu] bg: rbxassetid {BACKGROUND_ASSET_ID} did not load; using solid background`)
		end)
	end
end

-- Fetch/write the local background off the construction path. The visible UI
-- is already built; when the download finishes we swap the Image in place and
-- re-run applyBackground(). No network call blocks first paint.
task.spawn(function()
	local custom = getcustomasset or getsynasset
	if not custom or hasValidPngFile(BACKGROUND_FILES[1]) then
		return
	end
	local localFile = ensureLocalBackgroundFile()
	if not localFile then
		return
	end
	if not ModMenu.Menu.ScreenGui or ModMenu.Menu.ScreenGui.Parent == nil then
		return
	end
	local ok, cid = pcall(custom, localFile)
	if ok and type(cid) == "string" and cid ~= "" then
		backgroundToken += 1
		backgroundImage.Image = cid
		hasImage = true
		applyBackground()
	end
end)
applyBackground()

local function applyZOrder()
	local function walk(inst: Instance, depth: number)
		for _, child in inst:GetChildren() do
			if child:IsA("GuiObject") then
				child.ZIndex = if child == backgroundImage then 0 else depth
				walk(child, depth + 1)
			end
		end
	end
	root.ZIndex = 0
	walk(root, 1)
end
ModMenu.Menu.applyZOrder = applyZOrder

local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 34)
topBar.BackgroundColor3 = Theme.panel
topBar.BackgroundTransparency = 0.25
topBar.BorderSizePixel = 0
topBar.ZIndex = 2
Theme.corner(topBar, 12)
Theme.gradient(topBar)
topBar.Parent = root

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -100, 1, 0)
title.Position = UDim2.new(0, 12, 0, 0)
title.BackgroundTransparency = 1
title.Text = "✿  MOD MENU"
title.TextColor3 = Theme.text
title.Font = Theme.font
title.TextSize = Theme.titleText
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = topBar
Theme.textStroke(title, 0.6)

local function titleButton(xOffset: number, text: string, textSize: number, baseColor: Color3): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0, 22, 0, 22)
	btn.Position = UDim2.new(1, xOffset, 0, 6)
	btn.BackgroundColor3 = baseColor
	btn.Text = text
	btn.TextColor3 = Theme.text
	btn.Font = Theme.font
	btn.TextSize = textSize
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	Theme.corner(btn, 11)
	btn.Parent = topBar
	Theme.hover(btn, baseColor, lighten(baseColor, 0.25), Theme.surfaceDown)
	return btn
end

local closeBtn = titleButton(-28, "✕", 12, Theme.danger)
local minBtn = titleButton(-54, "–", 14, Theme.surface)
-- Visible entry point for the command palette; the palette module is loaded
-- after this file, so resolve it lazily on click.
local paletteBtn = titleButton(-80, ">_", 11, Theme.surface)
paletteBtn.Activated:Connect(function()
	local palette = ModMenu.Palette
	if palette and type(palette.toggle) == "function" then
		palette.toggle()
	end
end)
ModMenu.Menu.PaletteButton = paletteBtn
ModMenu.Menu.TopBar = topBar

local sidebar = Instance.new("ScrollingFrame")
sidebar.Size = UDim2.new(0, 122, 1, -34)
sidebar.Position = UDim2.new(0, 0, 0, 34)
sidebar.BackgroundColor3 = Theme.panel
sidebar.BackgroundTransparency = 0.25
sidebar.BorderSizePixel = 0
sidebar.ScrollBarThickness = 2
sidebar.ScrollBarImageTransparency = 0.55
sidebar.AutomaticCanvasSize = Enum.AutomaticSize.Y
sidebar.CanvasSize = UDim2.new(0, 0, 0, 0)
sidebar.ZIndex = 2
sidebar.Parent = root
local sidebarLayout = Instance.new("UIListLayout")
sidebarLayout.Padding = UDim.new(0, 3)
sidebarLayout.SortOrder = Enum.SortOrder.LayoutOrder
sidebarLayout.Parent = sidebar
local sidebarPad = Instance.new("UIPadding")
sidebarPad.PaddingTop = UDim.new(0, 5)
sidebarPad.PaddingLeft = UDim.new(0, 4)
sidebarPad.PaddingRight = UDim.new(0, 4)
sidebarPad.PaddingBottom = UDim.new(0, 6)
sidebarPad.Parent = sidebar

local contentArea = Instance.new("Frame")
contentArea.Size = UDim2.new(1, -122, 1, -34)
contentArea.Position = UDim2.new(0, 122, 0, 34)
contentArea.BackgroundTransparency = 1
contentArea.ClipsDescendants = true
contentArea.ZIndex = 2
contentArea.Parent = root

local categories = {
	{ id = "home", name = "Home" },
	{ id = "player", name = "Player" },
	{ id = "movement", name = "Movement" },
	{ id = "visual", name = "Visual" },
	{ id = "world", name = "World" },
	{ id = "teleport", name = "Teleport" },
	{ id = "character", name = "Character" },
	{ id = "protection", name = "Protection" },
	{ id = "utility", name = "Utility" },
	{ id = "settings", name = "Settings" },
}

ModMenu.Menu.Panels = {}
ModMenu.Menu.Buttons = {}

local function makePanel(id: string)
	local p = Instance.new("ScrollingFrame")
	p.Name = id
	p.Size = UDim2.new(1, 0, 1, 0)
	p.Position = UDim2.new(0, 0, 0, 0)
	p.BackgroundTransparency = 1
	p.BorderSizePixel = 0
	p.ScrollBarThickness = 5
	p.ScrollBarImageColor3 = Color3.fromRGB(150, 110, 135)
	p.ScrollBarImageTransparency = 0.35
	p.AutomaticCanvasSize = Enum.AutomaticSize.Y
	p.Visible = false
	p.ZIndex = 3
	p.Parent = contentArea
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = p
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = p
	ModMenu.Menu.Panels[id] = p
	return p
end

local activeTabId = "home"

local function switchTab(id: string)
	if ModMenu.UI and ModMenu.UI.hideDropdowns then
		ModMenu.UI.hideDropdowns()
	end
	activeTabId = id
	for _, cat in categories do
		local panel = ModMenu.Menu.Panels[cat.id]
		if panel then panel.Visible = (cat.id == id) end
		local btn = ModMenu.Menu.Buttons[cat.id]
		if btn then
			local isActive = cat.id == id
			Theme.tween(btn, Theme.tweenFast, {
				BackgroundColor3 = Theme.accent(),
				BackgroundTransparency = if isActive then 0 else 1,
				TextColor3 = if isActive then Theme.text else Theme.textSecondary,
			})
			local indicator = btn:FindFirstChild("Indicator")
			if indicator and indicator:IsA("Frame") then
				Theme.tween(indicator, Theme.tweenFast, {
					BackgroundTransparency = if isActive then 0 else 1,
				})
			end
		end
	end
end
ModMenu.Menu.switchTab = switchTab

for i, cat in categories do
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -8, 0, 28)
	btn.LayoutOrder = i
	btn.BackgroundColor3 = Theme.accent()
	btn.BackgroundTransparency = 1
	btn.Text = cat.name
	btn.TextColor3 = Theme.textSecondary
	btn.Font = Theme.font
	btn.TextSize = 13
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.TextTruncate = Enum.TextTruncate.AtEnd
	Theme.corner(btn, 8)
	btn.Parent = sidebar
	Theme.textStroke(btn, 0.55)
	-- Active-tab indicator: a small pill on the left edge, faded in/out.
	local indicator = Instance.new("Frame")
	indicator.Name = "Indicator"
	indicator.Size = UDim2.new(0, 3, 0, 12)
	indicator.Position = UDim2.new(0, 4, 0.5, -6)
	indicator.BackgroundColor3 = Theme.text
	indicator.BackgroundTransparency = 1
	indicator.BorderSizePixel = 0
	Theme.corner(indicator, 2)
	indicator.Parent = btn
	ModMenu.Menu.Buttons[cat.id] = btn
	btn.Activated:Connect(function() switchTab(cat.id) end)
	-- Hover ghost: a translucent pink wash on inactive tabs only.
	btn.MouseEnter:Connect(function()
		if cat.id ~= activeTabId then
			Theme.tween(btn, nil, { BackgroundTransparency = 0.6 })
		end
	end)
	btn.MouseLeave:Connect(function()
		if cat.id ~= activeTabId then
			Theme.tween(btn, nil, { BackgroundTransparency = 1 })
		end
	end)
	makePanel(cat.id)
end

local floating = Instance.new("TextButton")
floating.Size = UDim2.new(0, 46, 0, 46)
floating.Position = UDim2.new(0, 20, 0.5, -23)
floating.BackgroundColor3 = Theme.accent()
floating.Text = "✿"
floating.TextColor3 = Theme.text
floating.Font = Theme.font
floating.TextSize = 20
floating.Visible = false
floating.Parent = screen
Theme.corner(floating, 23)
Theme.gradient(floating)
Theme.stroke(floating, Theme.knob, 1)
Theme.textStroke(floating, 0.45)
local floatScale = Instance.new("UIScale")
floatScale.Scale = 1
floatScale.Parent = floating
floating.MouseEnter:Connect(function()
	Theme.tween(floatScale, Theme.tweenFast, { Scale = 1.1 })
end)
floating.MouseLeave:Connect(function()
	Theme.tween(floatScale, Theme.tweenFast, { Scale = 1 })
end)
ModMenu.Menu.Floating = floating

local drag: { input: InputObject, origin: Vector3, position: UDim2 }? = nil
trackConnection(topBar.InputBegan:Connect(function(input)
	if drag then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		drag = { input = input, origin = input.Position, position = root.Position }
	end
end))
trackConnection(UserInputService.InputChanged:Connect(function(input)
	local active = drag
	if active and (input == active.input or (active.input.UserInputType == Enum.UserInputType.MouseButton1
		and input.UserInputType == Enum.UserInputType.MouseMovement)) then
		local delta = input.Position - active.origin
		local startPos = active.position
		root.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
	end
end))
trackConnection(UserInputService.InputEnded:Connect(function(input)
	if drag and input == drag.input then
		drag = nil
	end
end))

-- Open/close with a short pop: scale 0.94 -> 1 on open, shrink then hide on
-- close. closeToken invalidates a pending hide when the menu is re-opened
-- mid-animation so the window can never get stuck invisible.
local closeToken = 0
local function setOpen(value: boolean)
	ModMenu.Menu.Open = value
	closeToken += 1
	local token = closeToken
	if value then
		root.Visible = true
		uiScale.Scale = 0.94
		Theme.tween(uiScale, Theme.tweenPop, { Scale = 1 })
		floating.Visible = false
	else
		drag = nil
		if ModMenu.UI and ModMenu.UI.hideDropdowns then
			ModMenu.UI.hideDropdowns()
		end
		floating.Visible = true
		floatScale.Scale = 0.7
		Theme.tween(floatScale, Theme.tweenPop, { Scale = 1 })
		Theme.tween(uiScale, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.94 })
		task.delay(0.15, function()
			if closeToken == token and not ModMenu.Menu.Open then
				root.Visible = false
			end
		end)
	end
end
ModMenu.Menu.setOpen = setOpen

closeBtn.Activated:Connect(function() setOpen(false) end)
minBtn.Activated:Connect(function() setOpen(false) end)
floating.Activated:Connect(function() setOpen(true) end)

trackConnection(S.UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	-- Never toggle the menu while the user is typing (palette, chat, etc.).
	if UserInputService:GetFocusedTextBox() then return end
	if input.KeyCode == ModMenu.State.settings.openKey then
		setOpen(not ModMenu.Menu.Open)
		return
	end
end))

switchTab("home")
setOpen(false)
applyZOrder()
-- UI built
