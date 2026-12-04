--!strict
-- ui/theme.luau
-- Sakura palette: deep plum-charcoal surfaces under cherry-blossom pink.
ModMenu.Theme = {
	font = Enum.Font.Gotham,
	smallFont = Enum.Font.Gotham,
	normalText = 14,
	titleText = 16,
	padding = 6,
	radius = 10,
	background = Color3.fromRGB(26, 21, 31),
	panel = Color3.fromRGB(38, 31, 45),
	surface = Color3.fromRGB(53, 44, 62),
	surfaceHover = Color3.fromRGB(68, 56, 80),
	surfaceDown = Color3.fromRGB(45, 37, 53),
	-- Colour value; the `stroke` helper below is a function and must not share
	-- this key (assigning the helper into Color3 properties crashes live UIs).
	strokeColor = Color3.fromRGB(255, 150, 190),
	text = Color3.fromRGB(255, 248, 251),
	textPrimary = Color3.fromRGB(255, 248, 251),
	textSecondary = Color3.fromRGB(216, 200, 222),
	textDisabled = Color3.fromRGB(146, 132, 156),
	accentText = Color3.fromRGB(255, 255, 255),
	successText = Color3.fromRGB(160, 240, 190),
	dangerText = Color3.fromRGB(255, 170, 185),
	muted = Color3.fromRGB(186, 168, 198),
	success = Color3.fromRGB(104, 214, 148),
	danger = Color3.fromRGB(236, 96, 124),
	-- Switch/slider knob and toast accent colours.
	knob = Color3.fromRGB(255, 244, 249),
	-- Shared tween presets so hover/press/open/close animations feel consistent.
	tweenFast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	tweenMed = TweenInfo.new(0.2, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	tweenPop = TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
}

local TweenService = game:GetService("TweenService")

local function corner(instance: Instance, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or ModMenu.Theme.radius)
	c.Parent = instance
	return c
end

local function stroke(instance: Instance, color: Color3?, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = color or Color3.fromRGB(0, 0, 0)
	s.Thickness = thickness or 1
	s.Transparency = 0.6
	s.Parent = instance
	return s
end

-- Subtle vertical white -> grey gradient: flat fills gain depth without a
-- second paint (UIGradient multiplies the element's own BackgroundColor3).
local function gradient(instance: Instance, rotation: number?): UIGradient
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(206, 200, 214))
	g.Rotation = if rotation ~= nil then rotation else 90
	g.Parent = instance
	return g
end

-- Play a property tween; failures (destroyed instance mid-tween) are ignored.
local function tween(instance: Instance, info: TweenInfo?, props: { [string]: any }): Tween?
	local ok, result = pcall(function()
		local t = TweenService:Create(instance, info or ModMenu.Theme.tweenFast, props)
		t:Play()
		return t
	end)
	return if ok then result else nil
end

-- Consistent hover/press feedback for a button whose resting colour never
-- changes. Elements that animate their own colour (toggles, tab buttons)
-- wire their own handlers instead.
local function hover(button: GuiButton, baseColor: Color3?, hoverColor: Color3?, downColor: Color3?)
	local base = baseColor or button.BackgroundColor3
	local hv = hoverColor or ModMenu.Theme.surfaceHover
	local dn = downColor or ModMenu.Theme.surfaceDown
	button.MouseEnter:Connect(function()
		ModMenu.Theme.tween(button, nil, { BackgroundColor3 = hv })
	end)
	button.MouseLeave:Connect(function()
		ModMenu.Theme.tween(button, nil, { BackgroundColor3 = base })
	end)
	button.MouseButton1Down:Connect(function()
		ModMenu.Theme.tween(button, nil, { BackgroundColor3 = dn })
	end)
	button.MouseButton1Up:Connect(function()
		ModMenu.Theme.tween(button, nil, { BackgroundColor3 = hv })
	end)
end

ModMenu.Theme.corner = corner
ModMenu.Theme.stroke = stroke
ModMenu.Theme.gradient = gradient
ModMenu.Theme.tween = tween
ModMenu.Theme.hover = hover
ModMenu.Theme.textStroke = function(instance: Instance, transparency: number?)
	local s = Instance.new("UIStroke")
	s.Color = Color3.new(0, 0, 0)
	s.Thickness = 1.1
	s.Transparency = transparency or 0.55
	s.Parent = instance
	return s
end
ModMenu.Theme.accent = function()
	return ModMenu.State.settings.accent
end
