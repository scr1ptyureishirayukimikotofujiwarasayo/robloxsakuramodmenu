--!strict
-- ui/palette.luau
-- Themed command palette over the existing ScreenGui.
--
--   * Opens with Ctrl+K (documented, ignores gameProcessed only for its own
--     TextBox), the `>_` button in the menu title bar, or ModMenu.Palette.open().
--   * TextBox-safe: the palette hotkey and keybinds ignore input while any
--     other TextBox is focused; Escape always closes.
--   * Autocomplete (Tab / Up / Down over the suggestion list), per-command
--     description + usage, Ctrl+Up/Down history, Enter to run.
--   * Output is rendered into a scrollable transcript; commands never evaluate
--     Lua (see core/commands.luau).

local S = ModMenu.Services
local UIS = S.UserInputService
local Theme = ModMenu.Theme
local Commands = ModMenu.Commands

ModMenu.Palette = ModMenu.Palette or {}
local Palette = ModMenu.Palette
Palette.Open = false
Palette.Hotkey = "Ctrl+K"
Palette.HotkeyKey = Enum.KeyCode.K
Palette.MaxTranscriptLines = 160

local gui = ModMenu.Menu and ModMenu.Menu.ScreenGui
if not gui then
	-- Defensive fallback: never return from the bundle chunk (dist wraps every
	-- module in a block, so a top-level return would skip the rest of the menu).
	warn("[ModMenu] palette: menu ScreenGui is missing; creating a fallback")
	gui = Instance.new("ScreenGui")
	gui.Name = "ModMenu"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 2147483647
	pcall(function()
		gui.Parent = game:GetService("CoreGui")
	end)
end

local Z = 4000

-- ---------------------------------------------------------------------------
-- Layout
-- ---------------------------------------------------------------------------

local overlay = Instance.new("Frame")
overlay.Name = "CommandPalette"
overlay.Size = UDim2.fromScale(1, 1)
overlay.BackgroundTransparency = 1
overlay.BorderSizePixel = 0
overlay.Visible = false
overlay.ZIndex = Z
overlay.Parent = gui

local dim = Instance.new("TextButton")
dim.Name = "Dim"
dim.Size = UDim2.fromScale(1, 1)
dim.BackgroundColor3 = Color3.new(0, 0, 0)
dim.BackgroundTransparency = 0.55
dim.BorderSizePixel = 0
dim.Text = ""
dim.AutoButtonColor = false
dim.ZIndex = Z
dim.Parent = overlay

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.Size = UDim2.fromOffset(560, 448)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.BackgroundColor3 = Theme.background
panel.BackgroundTransparency = 0.02
panel.BorderSizePixel = 0
panel.ZIndex = Z + 1
-- Sink clicks over the panel so the outside-click dim button behind it does
-- not close the palette when the user clicks the transcript/suggestions.
panel.Active = true
panel.Parent = overlay
Theme.corner(panel, 12)
Theme.gradient(panel)
Theme.stroke(panel, Theme.accent(), 1.5)

local panelScale = Instance.new("UIScale")
panelScale.Scale = 1
panelScale.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -80, 0, 30)
title.Position = UDim2.new(0, 14, 0, 6)
title.BackgroundTransparency = 1
title.Text = "✿  COMMAND PALETTE"
title.TextColor3 = Theme.text
title.Font = Theme.font
title.TextSize = Theme.titleText
title.TextXAlignment = Enum.TextXAlignment.Left
title.ZIndex = Z + 2
title.Parent = panel
Theme.textStroke(title, 0.6)

local close = Instance.new("TextButton")
close.Size = UDim2.new(0, 22, 0, 22)
close.Position = UDim2.new(1, -30, 0, 8)
close.BackgroundColor3 = Theme.danger
close.Text = "✕"
close.TextColor3 = Theme.text
close.Font = Theme.font
close.TextSize = 12
close.BorderSizePixel = 0
close.AutoButtonColor = false
close.ZIndex = Z + 2
close.Parent = panel
Theme.corner(close, 11)
Theme.hover(close, Theme.danger, Color3.fromRGB(255, 130, 150), Theme.surfaceDown)

local hint = Instance.new("TextLabel")
hint.Size = UDim2.new(1, -28, 0, 16)
hint.Position = UDim2.new(0, 14, 1, -20)
hint.BackgroundTransparency = 1
hint.Text = "Enter run  ·  Tab complete  ·  Ctrl+Up/Down history  ·  Esc close"
hint.TextColor3 = Theme.textDisabled
hint.Font = Theme.font
hint.TextSize = 11
hint.TextXAlignment = Enum.TextXAlignment.Left
hint.ZIndex = Z + 2
hint.Parent = panel

local inputFrame = Instance.new("Frame")
inputFrame.Size = UDim2.new(1, -28, 0, 38)
inputFrame.Position = UDim2.new(0, 14, 0, 38)
inputFrame.BackgroundColor3 = Theme.surface
inputFrame.BorderSizePixel = 0
inputFrame.ZIndex = Z + 2
inputFrame.Parent = panel
Theme.corner(inputFrame, 8)
Theme.gradient(inputFrame)
Theme.stroke(inputFrame, nil, 1)

local inputBox = Instance.new("TextBox")
inputBox.Name = "Input"
inputBox.Size = UDim2.new(1, -16, 1, 0)
inputBox.Position = UDim2.new(0, 8, 0, 0)
inputBox.BackgroundTransparency = 1
inputBox.Text = ""
inputBox.PlaceholderText = "Type a command (help, cmds, fly, tp <player>, bind <key> <cmd>...)"
inputBox.PlaceholderColor3 = Theme.textDisabled
inputBox.TextColor3 = Theme.text
inputBox.Font = Theme.font
inputBox.TextSize = 15
inputBox.TextXAlignment = Enum.TextXAlignment.Left
inputBox.ClearTextOnFocus = false
inputBox.MultiLine = false
inputBox.ZIndex = Z + 3
inputBox.Parent = inputFrame
Theme.textStroke(inputBox, 0.6)

local suggestionFrame = Instance.new("ScrollingFrame")
suggestionFrame.Size = UDim2.new(1, -28, 0, 120)
suggestionFrame.Position = UDim2.new(0, 14, 0, 82)
suggestionFrame.BackgroundColor3 = Theme.panel
suggestionFrame.BackgroundTransparency = 0.35
suggestionFrame.BorderSizePixel = 0
suggestionFrame.ScrollBarThickness = 3
suggestionFrame.ScrollBarImageTransparency = 0.5
suggestionFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
suggestionFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
suggestionFrame.ZIndex = Z + 2
suggestionFrame.Parent = panel
Theme.corner(suggestionFrame, 8)
Theme.stroke(suggestionFrame, nil, 1)
local suggestionLayout = Instance.new("UIListLayout")
suggestionLayout.Padding = UDim.new(0, 1)
suggestionLayout.SortOrder = Enum.SortOrder.LayoutOrder
suggestionLayout.Parent = suggestionFrame

local desc = Instance.new("TextLabel")
desc.Size = UDim2.new(1, -28, 0, 24)
desc.Position = UDim2.new(0, 14, 0, 208)
desc.BackgroundTransparency = 1
desc.Text = ""
desc.TextColor3 = Theme.textSecondary
desc.Font = Theme.font
desc.TextSize = 12
desc.TextXAlignment = Enum.TextXAlignment.Left
desc.TextTruncate = Enum.TextTruncate.AtEnd
desc.ZIndex = Z + 2
desc.Parent = panel

local transcript = Instance.new("ScrollingFrame")
transcript.Name = "Transcript"
transcript.Size = UDim2.new(1, -28, 1, -266)
transcript.Position = UDim2.new(0, 14, 0, 236)
transcript.BackgroundColor3 = Theme.panel
transcript.BackgroundTransparency = 0.35
transcript.BorderSizePixel = 0
transcript.ScrollBarThickness = 4
transcript.ScrollBarImageTransparency = 0.45
transcript.CanvasSize = UDim2.new(0, 0, 0, 0)
transcript.AutomaticCanvasSize = Enum.AutomaticSize.Y
transcript.ZIndex = Z + 2
transcript.Parent = panel
Theme.corner(transcript, 8)
Theme.stroke(transcript, nil, 1)
local transcriptPadding = Instance.new("UIPadding")
transcriptPadding.PaddingTop = UDim.new(0, 6)
transcriptPadding.PaddingLeft = UDim.new(0, 8)
transcriptPadding.PaddingRight = UDim.new(0, 8)
transcriptPadding.PaddingBottom = UDim.new(0, 6)
transcriptPadding.Parent = transcript
local transcriptLayout = Instance.new("UIListLayout")
transcriptLayout.Padding = UDim.new(0, 2)
transcriptLayout.SortOrder = Enum.SortOrder.LayoutOrder
transcriptLayout.Parent = transcript

-- ---------------------------------------------------------------------------
-- Transcript
-- ---------------------------------------------------------------------------

local transcriptCount = 0
local transcriptSerial = 0

local function scrollTranscriptToBottom()
	transcript.CanvasPosition = Vector2.new(0, 1e6)
end

local function appendLine(text: string, color: Color3)
	if transcriptCount >= Palette.MaxTranscriptLines then
		for _, child in transcript:GetChildren() do
			if child:IsA("TextLabel") then
				child:Destroy()
				transcriptCount -= 1
				break
			end
		end
	end
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.LayoutOrder = transcriptSerial
	transcriptSerial += 1
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextWrapped = true
	label.TextColor3 = color
	label.Font = Theme.font
	label.TextSize = 13
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.ZIndex = Z + 3
	label.Parent = transcript
	transcriptCount += 1
	task.defer(scrollTranscriptToBottom)
end

local function append(text: string, kind: string?)
	if text == nil or text == "" then
		return
	end
	local color = Theme.textSecondary
	if kind == "error" then
		color = Theme.dangerText
	elseif kind == "input" then
		color = Theme.accent()
	elseif kind == "ok" then
		color = Theme.successText
	end
	for line in string.gmatch(text .. "\n", "(.-)\n") do
		appendLine(line, color)
	end
end

-- ---------------------------------------------------------------------------
-- Suggestions / descriptions
-- ---------------------------------------------------------------------------

local suggestions: { any } = {}
local suggestionRows: { TextButton } = {}
local selectedSuggestion = 1
local historyIndex = 0
local historyDraft = ""

local function currentQuery(): string
	local query = string.match(inputBox.Text, "^%s*([^%s]*)") or ""
	local first = string.sub(query, 1, 1)
	if first == "/" or first == ">" then
		return string.sub(query, 2)
	end
	return query
end

local function strippedInput(): string
	local text = Commands.trim(inputBox.Text)
	local first = string.sub(text, 1, 1)
	if first == "/" or first == ">" then
		text = Commands.trim(string.sub(text, 2))
	end
	return text
end

local function refreshHighlight()
	for index, row in suggestionRows do
		row.BackgroundColor3 = if index == selectedSuggestion then Theme.surfaceHover else Theme.surface
	end
	local entry = suggestions[selectedSuggestion]
	if entry then
		local def = entry.def
		desc.Text = def.usage .. (def.description ~= "" and "  ·  " .. def.description or "")
	end
end

local function buildSuggestionRows()
	for _, row in suggestionRows do
		row:Destroy()
	end
	table.clear(suggestionRows)
	for index, entry in suggestions do
		local def = entry.def
		local row = Instance.new("TextButton")
		row.Size = UDim2.new(1, 0, 0, 23)
		row.LayoutOrder = index
		row.BackgroundColor3 = if index == selectedSuggestion then Theme.surfaceHover else Theme.surface
		row.Text = ""
		row.AutoButtonColor = false
		row.BorderSizePixel = 0
		row.ZIndex = Z + 3
		row.Parent = suggestionFrame

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Size = UDim2.new(0, 170, 1, 0)
		nameLabel.Position = UDim2.new(0, 8, 0, 0)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Text = def.name
		nameLabel.TextColor3 = Theme.text
		nameLabel.Font = Theme.font
		nameLabel.TextSize = 13
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.ZIndex = Z + 4
		nameLabel.Parent = row

		local aliasText = if #def.aliases > 0 then table.concat(def.aliases, ", ") else ""
		local infoLabel = Instance.new("TextLabel")
		infoLabel.Size = UDim2.new(1, -190, 1, 0)
		infoLabel.Position = UDim2.new(0, 182, 0, 0)
		infoLabel.BackgroundTransparency = 1
		infoLabel.Text = if aliasText ~= "" then aliasText .. "  ·  " .. def.description else def.description
		infoLabel.TextColor3 = Theme.textDisabled
		infoLabel.Font = Theme.font
		infoLabel.TextSize = 11
		infoLabel.TextXAlignment = Enum.TextXAlignment.Left
		infoLabel.TextTruncate = Enum.TextTruncate.AtEnd
		infoLabel.ZIndex = Z + 4
		infoLabel.Parent = row

		row.MouseEnter:Connect(function()
			row.BackgroundColor3 = Theme.surfaceHover
		end)
		row.MouseLeave:Connect(function()
			if suggestionRows[selectedSuggestion] ~= row then
				row.BackgroundColor3 = Theme.surface
			end
		end)
		row.Activated:Connect(function()
			selectedSuggestion = index
			Palette.completeSelected()
		end)
		table.insert(suggestionRows, row)
	end
end

local function refreshSuggestions()
	local text = strippedInput()
	local first = currentQuery()
	local hasArguments = string.find(text, "%s") ~= nil
	local limit = 6

	if hasArguments then
		suggestions = {}
	elseif first == "" then
		-- Empty box: show a short starting list rather than nothing.
		suggestions = Commands.suggest("", limit)
	else
		suggestions = Commands.suggest(first, limit)
	end
	selectedSuggestion = math.clamp(selectedSuggestion, 1, math.max(#suggestions, 1))
	buildSuggestionRows()

	local def = first ~= "" and Commands.resolve(first) or nil
	if def then
		desc.Text = def.usage .. (def.description ~= "" and "  ·  " .. def.description or "")
	elseif string.find(text, "%s") then
		desc.Text = "Press Enter to run."
	else
		desc.Text = "Type a command. Try 'help', 'cmds' or 'bind <key> <command>'."
	end
end

function Palette.completeSelected()
	local entry = suggestions[selectedSuggestion]
	if not entry then
		return
	end
	local def = entry.def
	local needsArgument = #(def.args or {}) > 0 or def.allowExtra
	inputBox.Text = def.name .. (needsArgument and " " or "")
	inputBox.CursorPosition = -1
	refreshSuggestions()
	task.defer(function()
		if Palette.Open and inputBox.Parent then
			inputBox:CaptureFocus()
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Execution / open-close
-- ---------------------------------------------------------------------------

function Palette.run(text: string)
	if not text or Commands.trim(text) == "" then
		return
	end
	append("> " .. text, "input")
	local ok, output = Commands.run(text)
	if output ~= "" then
		append(output, ok and "ok" or "error")
	end
	inputBox.Text = ""
	historyIndex = 0
	refreshSuggestions()
end

local function setOpen(value: boolean)
	if Palette.Open == value then
		return
	end
	Palette.Open = value
	if value then
		overlay.Visible = true
		if ModMenu.UI and ModMenu.UI.hideDropdowns then
			ModMenu.UI.hideDropdowns()
		end
		-- Fit small/mobile viewports instead of letting the panel clip.
		local targetScale = 1
		local camera = ModMenu.Services.Workspace.CurrentCamera
		local viewport = camera and camera.ViewportSize
		if typeof(viewport) == "Vector2" and viewport.X > 0 and viewport.Y > 0 then
			targetScale = math.clamp(math.min((viewport.X - 32) / 560, (viewport.Y - 32) / 448), 0.55, 1)
		end
		panelScale.Scale = targetScale * 0.96
		Theme.tween(panelScale, Theme.tweenPop, { Scale = targetScale })
		selectedSuggestion = 1
		historyIndex = 0
		refreshSuggestions()
		task.defer(function()
			if Palette.Open and inputBox.Parent then
				inputBox:CaptureFocus()
			end
		end)
	else
		if inputBox:IsFocused() then
			inputBox:ReleaseFocus()
		end
		overlay.Visible = false
	end
end

function Palette.setOpen(value: boolean)
	setOpen(value)
end

function Palette.open()
	setOpen(true)
end

function Palette.close()
	setOpen(false)
end

function Palette.toggle()
	setOpen(not Palette.Open)
end

function Palette.isOpen(): boolean
	return Palette.Open
end

-- Open the palette and immediately run a command (used by Settings buttons).
function Palette.runCommand(text: string)
	setOpen(true)
	Palette.run(text)
end

-- Open with text prefilled but not executed.
function Palette.openWith(text: string)
	setOpen(true)
	inputBox.Text = text
	historyIndex = 0
	refreshSuggestions()
	inputBox.CursorPosition = -1
	task.defer(function()
		if Palette.Open and inputBox.Parent then
			inputBox:CaptureFocus()
		end
	end)
end

-- ---------------------------------------------------------------------------
-- History
-- ---------------------------------------------------------------------------

local function historyStep(delta: number)
	local entries = Commands.history
	if #entries == 0 then
		return
	end
	if historyIndex == 0 and delta > 0 then
		historyDraft = inputBox.Text
	end
	historyIndex = math.clamp(historyIndex + delta, 0, #entries)
	inputBox.Text = if historyIndex == 0 then historyDraft else entries[historyIndex]
	inputBox.CursorPosition = -1
	refreshSuggestions()
end

-- ---------------------------------------------------------------------------
-- Input wiring
-- ---------------------------------------------------------------------------

inputBox:GetPropertyChangedSignal("Text"):Connect(function()
	selectedSuggestion = 1
	refreshSuggestions()
end)

inputBox.FocusLost:Connect(function(enterPressed: boolean)
	if enterPressed then
		Palette.run(inputBox.Text)
		task.defer(function()
			if Palette.Open and inputBox.Parent then
				inputBox:CaptureFocus()
			end
		end)
	end
end)

dim.Activated:Connect(function()
	Palette.close()
end)
close.Activated:Connect(function()
	Palette.close()
end)

ModMenu.State.clearConnections("palette")
local connections = ModMenu.State.getConnections("palette")

local function ctrlDown(): boolean
	return UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.RightControl)
end

table.insert(connections, UIS.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	local key = input.KeyCode
	if key == Enum.KeyCode.Unknown then
		return
	end
	local focused = UIS:GetFocusedTextBox()
	local ownFocus = focused == inputBox or (focused == nil and inputBox:IsFocused())

	-- Hotkey: available from the game unless another TextBox (chat, executor
	-- prompt) owns the keyboard. It can always close our own palette.
	if key == Palette.HotkeyKey and ctrlDown() then
		if focused ~= nil and focused ~= inputBox then
			return
		end
		if gameProcessed and not ownFocus then
			return
		end
		Palette.toggle()
		return
	end

	if not Palette.Open then
		return
	end
	if key == Enum.KeyCode.Escape then
		Palette.close()
		return
	end
	if not ownFocus then
		return
	end

	if key == Enum.KeyCode.Tab then
		Palette.completeSelected()
		return
	end
	if key == Enum.KeyCode.Up then
		if ctrlDown() then
			historyStep(1)
		else
			selectedSuggestion = math.max(1, selectedSuggestion - 1)
			refreshHighlight()
		end
	elseif key == Enum.KeyCode.Down then
		if ctrlDown() then
			historyStep(-1)
		else
			selectedSuggestion = math.min(math.max(#suggestions, 1), selectedSuggestion + 1)
			refreshHighlight()
		end
	end
end))

-- Seed the transcript with a short welcome so an empty palette is not blank.
-- Deferred so the count includes every command registered later in the bundle.
task.defer(function()
	append("Command palette ready. " .. tostring(#Commands.order) .. " commands registered.", "ok")
	append("Try: cmds, help fly, fly on, tp <player>, bind F fly", nil)
end)
