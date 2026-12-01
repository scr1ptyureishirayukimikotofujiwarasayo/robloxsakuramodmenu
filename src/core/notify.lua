--!strict
-- core/notify.luau
-- In-game toasts: slide in from the top-right, stack newest-on-top,
-- auto-dismiss with a fade. Falls back to the engine notification core when
-- the toast UI cannot be created (e.g. before the menu module has run).
local S = ModMenu.Services
local StarterGui = S.StarterGui

local MAX_TOASTS = 6
local WIDTH = 280
local GAP = 6
local EDGE = 12

local active: { Frame } = {}
local heights: { [Frame]: number } = {}
local holder: Frame? = nil

local function lighten(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(1, 1, 1), amount)
end

local function fallback(title: string, text: string, duration: number)
	pcall(function()
		StarterGui:SetCore("SendNotification", {
			Title = title,
			Text = text,
			Duration = duration,
		})
	end)
end

local function getHolder(): Frame?
	if holder and holder.Parent then
		return holder
	end
	holder = nil
	local ok, result = pcall(function(): Frame?
		local menu = ModMenu.Menu
		local gui = if typeof(menu) == "table" then menu.ScreenGui else nil
		if gui == nil or gui.Parent == nil then
			return nil :: Frame?
		end
		local existing = gui:FindFirstChild("Toasts")
		if existing and existing:IsA("Frame") then
			return existing :: Frame
		end
		local f = Instance.new("Frame")
		f.Name = "Toasts"
		f.BackgroundTransparency = 1
		f.AnchorPoint = Vector2.new(1, 0)
		f.Position = UDim2.new(1, -EDGE, 0, EDGE)
		f.Size = UDim2.new(0, WIDTH, 1, -EDGE * 2)
		f.ZIndex = 5000 -- stays above the menu's depth-sorted widgets
		f.Parent = gui
		return f
	end)
	if ok and typeof(result) == "Instance" then
		holder = result :: Frame
	end
	return holder
end

-- Approximate wrapped-text height: measure the single-line width, then scale
-- by the number of lines the wrap needs. One TextService call per toast.
local function wrappedHeight(text: string, size: number, font: Enum.Font, maxWidth: number): number
	local ok, result = pcall(function()
		return game:GetService("TextService"):GetTextSize(text, size, font, Vector2.new(10000, 10000))
	end)
	local w: number
	if ok and typeof(result) == "Vector2" then
		w = result.X
	else
		w = #text * size * 0.55
	end
	local lines = math.max(1, math.ceil(w / math.max(maxWidth, 1)))
	return lines * math.ceil(size * 1.35)
end

-- Re-stack every toast; the newest (index 1) sits at the top. Returns the Y
-- the skipped toast was placed at so its slide-in can tween X independently.
local function relayout(skip: Frame?): number
	local y = 0
	local skipY: number? = nil
	for _, toast in active do
		local h = heights[toast] or 46
		if toast == skip then
			skipY = y
			toast.Position = UDim2.new(0, WIDTH + 60, 0, y)
		elseif toast.Parent then
			ModMenu.Theme.tween(toast, ModMenu.Theme.tweenMed, { Position = UDim2.new(0, 0, 0, y) })
		end
		y += h + GAP
	end
	return if skipY ~= nil then skipY else y
end

local function fadeOut(toast: Frame)
	local fade = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	ModMenu.Theme.tween(toast, fade, { BackgroundTransparency = 1 })
	for _, child in toast:GetDescendants() do
		if child:IsA("TextLabel") then
			ModMenu.Theme.tween(child, fade, { TextTransparency = 1, BackgroundTransparency = 1 })
		elseif child:IsA("Frame") then
			ModMenu.Theme.tween(child, fade, { BackgroundTransparency = 1 })
		elseif child:IsA("UIStroke") then
			ModMenu.Theme.tween(child, fade, { Transparency = 1 })
		end
	end
end

local function dismiss(toast: Frame)
	for i, t in active do
		if t == toast then
			table.remove(active, i)
			break
		end
	end
	heights[toast] = nil
	if toast.Parent then
		fadeOut(toast)
		task.delay(0.2, function()
			pcall(function() toast:Destroy() end)
		end)
	end
	relayout(nil)
end

local function showToast(title: string, text: string, duration: number)
	local Theme = ModMenu.Theme
	if typeof(Theme) ~= "table" or typeof(Theme.corner) ~= "function" then
		error("theme not ready")
	end
	local host = getHolder()
	if not host then
		error("no gui host available")
	end

	-- Drop toasts whose host was destroyed (menu re-execution) and cap the stack.
	for i = #active, 1, -1 do
		if active[i].Parent == nil then
			heights[active[i]] = nil
			table.remove(active, i)
		end
	end
	while #active >= MAX_TOASTS do
		dismiss(active[#active])
	end

	local accent = ModMenu.Theme.accent()
	local bodyWidth = WIDTH - 30
	local bodyH = wrappedHeight(text, 13, Theme.font, bodyWidth)
	local height = math.max(46, 28 + bodyH + 10)

	local toast = Instance.new("Frame")
	toast.Name = "Toast"
	toast.Size = UDim2.new(1, 0, 0, height)
	toast.Position = UDim2.new(0, WIDTH + 60, 0, 0)
	toast.BackgroundColor3 = Theme.panel
	toast.BackgroundTransparency = 0.05
	toast.BorderSizePixel = 0
	Theme.corner(toast, 10)
	Theme.gradient(toast)
	Theme.stroke(toast, nil, 1)
	toast.Parent = host

	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(0, 3, 1, -16)
	bar.Position = UDim2.new(0, 8, 0.5, 0)
	bar.AnchorPoint = Vector2.new(0, 0.5)
	bar.BackgroundColor3 = accent
	bar.BorderSizePixel = 0
	Theme.corner(bar, 2)
	bar.Parent = toast

	local titleLabel = Instance.new("TextLabel")
	titleLabel.BackgroundTransparency = 1
	titleLabel.Size = UDim2.new(1, -34, 0, 16)
	titleLabel.Position = UDim2.new(0, 18, 0, 8)
	titleLabel.Font = Theme.font
	titleLabel.TextSize = 14
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	titleLabel.TextColor3 = lighten(accent, 0.35)
	titleLabel.Text = title
	titleLabel.Parent = toast

	local bodyLabel = Instance.new("TextLabel")
	bodyLabel.BackgroundTransparency = 1
	bodyLabel.Size = UDim2.new(1, -34, 0, bodyH)
	bodyLabel.Position = UDim2.new(0, 18, 0, 26)
	bodyLabel.Font = Theme.font
	bodyLabel.TextSize = 13
	bodyLabel.TextWrapped = true
	bodyLabel.TextXAlignment = Enum.TextXAlignment.Left
	bodyLabel.TextYAlignment = Enum.TextYAlignment.Top
	bodyLabel.TextColor3 = Theme.textSecondary
	bodyLabel.Text = text
	bodyLabel.Parent = toast

	heights[toast] = height
	table.insert(active, 1, toast)
	local y = relayout(toast)
	ModMenu.Theme.tween(toast, Theme.tweenPop, { Position = UDim2.new(0, 0, 0, y) })

	task.delay(duration, function()
		for _, t in active do
			if t == toast then
				dismiss(toast)
				break
			end
		end
	end)
end

ModMenu.Notify = function(title: string, text: string, duration: number?)
	local d = if duration ~= nil then duration else 4
	local ok = pcall(showToast, title, text, d)
	if not ok then
		fallback(title, text, d)
	end
end
