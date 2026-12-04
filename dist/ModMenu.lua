--!strict
-- Mod Menu (client) - generated from local sources
-- Version: 0.8.2

-- ===== src\core\compat.lua =====
do
--!strict
-- core/compat.luau
local function missing(expectedType: string, value: any, fallback: any): any
	if type(value) == expectedType then
		return value
	end
	return fallback
end

-- Read a field off an executor object without assuming it is indexable: some
-- executors expose `syn` as userdata, and indexing that can throw.
local function safeGet(object: any, key: string): any
	if object == nil then
		return nil
	end
	local kind = type(object)
	if kind ~= "table" and kind ~= "userdata" then
		return nil
	end
	local ok, value = pcall(function()
		return object[key]
	end)
	if ok then
		return value
	end
	return nil
end

-- getgenv() must hand back the SAME table on every call: the payload scripts
-- store their unload hook in it, and a fresh table per call loses it.
local getgenvStore: { [string]: any } = {}
getgenv = missing("function", getgenv, function(): any return getgenvStore end)

gethui = missing("function", gethui or get_hidden_gui, function(): any
	local ok, core = pcall(function()
		return game:GetService("CoreGui")
	end)
	if ok then
		return core
	end
	return nil
end)

-- Keep the executor's own `syn` object (table OR userdata); replacing it with
-- {} would throw away syn.request / syn.queue_on_teleport / syn.protect_gui.
if syn == nil then
	syn = {}
end
syn_protect_gui = missing("function", safeGet(syn, "protect_gui"), function(): any return nil end)
sethidden = missing("function", sethiddenproperty or set_hidden_property or set_hidden_prop, function(object: any, property: string, hidden: boolean): any
	if type(object) ~= "table" and type(object) ~= "userdata" then
		return nil
	end
	if property == "Transparency" then
		object.Transparency = if hidden then 1 else 0
	end
	return nil
end)
gethidden = missing("function", gethiddenproperty or get_hidden_property or get_hidden_prop, function(object: any, property: string): any
	if type(object) ~= "table" and type(object) ~= "userdata" then
		return nil
	end
	return safeGet(object, property)
end)
queueteleport = missing(
	"function",
	queue_on_teleport or safeGet(syn, "queue_on_teleport") or safeGet(fluxus, "queue_on_teleport")
)
httprequest = missing(
	"function",
	request
		or http_request
		or safeGet(syn, "request")
		or safeGet(http, "request")
		or safeGet(fluxus, "request")
)
everyClipboard = missing("function", setclipboard or toclipboard or set_clipboard or safeGet(Clipboard, "set"))
firetouchinterest = missing("function", firetouchinterest)
-- fireclickdetector has no sensible fallback: interaction.lua checks for it and
-- switches its own toggle back off when the executor does not provide it.
fireclickdetector = missing("function", fireclickdetector)

-- File API wrappers. Keep the executor's ORIGINAL functions in one place so
-- re-executing the menu cannot wrap its own wrapper again (nested pcalls make
-- every later write slower and collapse two different error shapes). The
-- originals are cached on the real global table, which survives re-execution.
local globalEnv = (type(_G) == "table" and rawget(_G, "__ModMenuCompatGlobals")) or nil
if type(globalEnv) ~= "table" then
	globalEnv = {}
	if type(_G) == "table" then
		pcall(function()
			rawset(_G, "__ModMenuCompatGlobals", globalEnv)
		end)
	end
end
if type(writefile) == "function" then
	globalEnv.rawWritefile = globalEnv.rawWritefile or writefile
	globalEnv.rawReadfile = globalEnv.rawReadfile or readfile
end
waxwritefile = globalEnv.rawWritefile or writefile
waxreadfile = globalEnv.rawReadfile or readfile
if type(waxwritefile) == "function" then
	local rawWrite = waxwritefile
	writefile = function(file: string, data: string, safe: boolean?)
		if safe == true then
			return pcall(rawWrite, file, data)
		end
		rawWrite(file, data)
	end
end
if type(waxreadfile) == "function" then
	local rawRead = waxreadfile
	readfile = function(file: string, safe: boolean?)
		if safe == true then
			return pcall(rawRead, file)
		end
		return rawRead(file)
	end
end
isfile = missing("function", isfile, readfile and function(file: string): boolean
	local success, result = pcall(function()
		return readfile(file)
	end)
	return success and result ~= nil and result ~= ""
end)
makefolder = missing("function", makefolder, function(): any return nil end)
isfolder = missing("function", isfolder, function(): any return false end)
-- An empty content id makes the caller fall through to its next fallback.
getcustomasset = missing("function", getcustomasset or getsynasset, function(): any return "" end)
hookfunction = missing("function", hookfunction, function(_: any, name: any): any return name end)
hookmetamethod = missing("function", hookmetamethod, function(_: any, index: any): any return index end)
getnamecallmethod = missing("function", getnamecallmethod or get_namecall_method, function(): any return nil end)
checkcaller = missing("function", checkcaller, function(): boolean return false end)
newcclosure = missing("function", newcclosure, function(f: (...any) -> ...any, ...: any): ...any return f(...) end)
getgc = missing("function", getgc or get_gc_objects, function(): any return {} end)
setthreadidentity = missing(
	"function",
	setthreadidentity or safeGet(syn, "set_thread_identity") or syn_context_set or setthreadcontext,
	function(): any return nil end
)
replicatesignal = missing("function", replicatesignal, function(): any return nil end)
getconnections = missing("function", getconnections or get_signal_cons, function(): any return {} end)
delfile = missing("function", delfile)

ModMenu = (typeof(ModMenu) == "table" and ModMenu) or (_G and _G.ModMenu) or {}

-- Re-execution: the previous run's feature loops/connections are still live,
-- AND every effect it applied (noclip, Lock Workspace, Fullbright, hidden
-- parts, payload GUIs, ...) is still in force. Tear them down AND revert them
-- BEFORE core/state.luau replaces State -- otherwise the "original value"
-- snapshots are lost and the effects become permanent and un-togglable.
local function isPreference(id: any): boolean
	return type(id) == "string" and string.sub(id, 1, 9) == "settings."
end

-- Turning each active toggle off runs its own off-handler, which restores the
-- originals it snapshotted (see the "Reset Toggles Now" button for the pattern).
if
	typeof(ModMenu.UI) == "table"
	and typeof(ModMenu.UI.toggleApply) == "table"
	and typeof(ModMenu.State) == "table"
	and typeof(ModMenu.State.toggles) == "table"
then
	for id, callbacks in ModMenu.UI.toggleApply do
		if not isPreference(id) and ModMenu.State.toggles[id] == true and typeof(callbacks) == "table" then
			-- Clear the flag first so features that re-derive from the toggle
			-- table (Fullbright / Remove Fog / Anti-Lag) actually revert.
			ModMenu.State.toggles[id] = false
			for _, apply in callbacks do
				pcall(apply, false)
			end
		end
	end
end

-- Workspace Visibility is a slider, not a toggle, so revert it explicitly.
if
	typeof(ModMenu.Features) == "table"
	and typeof(ModMenu.Features.Utility) == "table"
	and typeof(ModMenu.Features.Utility.restoreWorkspaceVisibility) == "function"
then
	pcall(ModMenu.Features.Utility.restoreWorkspaceVisibility)
end

-- Slider/one-shot effects the toggle loop cannot cover, plus transient
-- resources that would otherwise survive the State swap:
--   * FOV and Lighting.ClockTime (original snapshots)
--   * WalkSpeed/JumpPower/HipHeight/Gravity (original snapshots)
--   * leftover ESP highlights/labels, waypoint markers, follow camera lock
if typeof(ModMenu.Features) == "table" then
	local Features = ModMenu.Features
	if typeof(Features.Visual) == "table" then
		if typeof(Features.Visual.restoreOriginals) == "function" then
			pcall(Features.Visual.restoreOriginals)
		end
		if typeof(Features.Visual.cleanupESP) == "function" then
			pcall(Features.Visual.cleanupESP)
		end
	end
	if typeof(Features.Movement) == "table" and typeof(Features.Movement.restoreOriginals) == "function" then
		pcall(Features.Movement.restoreOriginals)
	end
	if typeof(Features.Waypoints) == "table" and typeof(Features.Waypoints.cleanup) == "function" then
		pcall(Features.Waypoints.cleanup)
	end
	if typeof(Features.PlayerUtil) == "table" and typeof(Features.PlayerUtil.cleanup) == "function" then
		pcall(Features.PlayerUtil.cleanup)
	end
	if typeof(Features.QoL) == "table" and typeof(Features.QoL.cleanup) == "function" then
		pcall(Features.QoL.cleanup)
	end
end

if typeof(ModMenu.State) == "table" and typeof(ModMenu.State.connections) == "table" then
	for _, bucket in ModMenu.State.connections do
		for _, conn in bucket do
			pcall(function() conn:Disconnect() end)
		end
	end
end

_G = _G or {}
_G.ModMenu = ModMenu
ModMenu.Compat = {
	missing = missing,
	safeGet = safeGet,
	-- Read a field off the executor's `syn` object without assuming it is a
	-- table (some executors expose it as userdata).
	getSyn = function(name: string): any
		return safeGet(syn, name)
	end,
}
end

-- ===== src\core\services.lua =====
do
--!strict
-- core/services.luau
-- Resolve each service through cloneref when the executor provides it (defuses
-- sandbox-tampering detection on game services), wrapped in pcall so a broken
-- cloneref implementation can never take the whole menu down at load.
local function resolveService(name: string): Instance
	local raw = game:GetService(name)
	local ok, cloned = pcall(function()
		if type(cloneref) == "function" then
			return cloneref(raw)
		end
		return raw
	end)
	if ok and cloned then
		return cloned
	end
	return raw
end

local cachedServices = {
	Players = resolveService("Players"),
	RunService = resolveService("RunService"),
	UserInputService = resolveService("UserInputService"),
	TweenService = resolveService("TweenService"),
	StarterGui = resolveService("StarterGui"),
	Lighting = resolveService("Lighting"),
	TeleportService = resolveService("TeleportService"),
	HttpService = resolveService("HttpService"),
	ReplicatedStorage = resolveService("ReplicatedStorage"),
	Workspace = resolveService("Workspace"),
	SoundService = resolveService("SoundService"),
	TextService = resolveService("TextService"),
}

ModMenu = ModMenu or {}
ModMenu.Services = cachedServices
ModMenu.LocalPlayer = cachedServices.Players.LocalPlayer
-- The camera instance can be replaced by the game (respawn, scripted camera
-- swaps). Always read Workspace.CurrentCamera at call sites; this snapshot is
-- retained only for backwards compatibility and refreshed by getCamera().
ModMenu.getCamera = function(): Camera?
	return cachedServices.Workspace.CurrentCamera
end
ModMenu.Camera = cachedServices.Workspace.CurrentCamera
end

-- ===== src\core\notify.lua =====
do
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
end

-- ===== src\core\state.lua =====
do
--!strict
-- core/state.luau
ModMenu = ModMenu or {}
ModMenu.Version = "0.8.2"

ModMenu.State = {
	settings = {
		openKey = Enum.KeyCode.RightShift,
		accent = Color3.fromRGB(255, 143, 180),
		menuSize = UDim2.fromOffset(500, 360),
		-- Persistence policy:
		--   autoSave        - write ModMenuConfig.json on every change (Save Now forces it regardless)
		--   rememberToggles - restore saved feature toggles on load. OFF by default so a
		--                     server hop / re-run starts with every feature off.
		autoSave = true,
		rememberToggles = false,
	},
	toggles = {} :: { [string]: boolean },
	-- Toggles read from the config file. When rememberToggles is off they are
	-- NOT copied into `toggles` (features start off), but they are kept here so
	-- a later save merges them back instead of destroying the user's choices.
	-- `dirtyToggles` records ids the user changed this session; those win.
	savedToggles = {} :: { [string]: boolean },
	dirtyToggles = {} :: { [string]: boolean },
	numbers = {} :: { [string]: number },
	strings = {} :: { [string]: string },
	-- Persistent keybinds: key name ("F") -> command line ("fly"). Owned here so
	-- Config can persist it and Wipe can clear it; Keybinds reads it live.
	keybinds = {} :: { [string]: string },
	-- Palette history, newest first. Persisted with the config.
	commandHistory = {} :: { string },
	-- Slider ids the user has actually dragged. Only these are re-applied after
	-- a respawn (or on load), so untouched defaults never fire on their own.
	touched = {} :: { [string]: boolean },
	connections = {} :: { [string]: { RBXScriptConnection } },
	-- Waypoints are scoped per PlaceId so hopping never mixes two maps.
	-- `waypoints` is kept as a live alias for the current place for older code
	-- paths and for backwards-compatible config files.
	waypointsByPlace = {} :: { [string]: { { name: string, position: Vector3 } } },
	waypoints = {} :: { { name: string, position: Vector3 } },
	savedPosition = nil :: Vector3?,
	savedPositionName = nil :: string?,
	-- Original values captured the first time a menu feature changes them, so
	-- re-execution can restore the game's real FOV/gravity/clock instead of
	-- leaving the previous run's numbers in place.
	originalFOV = nil :: number?,
	originalGravity = nil :: number?,
	-- Per-player ESP resources (Highlight + BillboardGui) keyed by Player.
	espObjects = {} :: { [Player]: any },
	-- Marker parts/BillboardGuis created by the waypoint marker toggle.
	waypointMarkerFolder = nil :: Instance?,
	-- Player utilities: camera target / follow subject (cleared by cleanup).
	viewTarget = nil :: Player?,
	followTarget = nil :: Player?,
	hiddenParts = {},
	workspaceVisibilityOriginal = {},
	lockedPartsOriginal = {},
	reachOriginal = {},
	originalWalkSpeed = nil :: number?,
	originalJumpPower = nil :: number?,
	originalUseJumpPower = nil :: boolean?,
	originalHipHeight = nil :: number?,
}

-- One canonical setter for the menu open key. State.settings.openKey drives
-- the listener; State.strings["settings.openKey"] drives the Settings dropdown
-- and config persistence. Both must change together or a command and the
-- widget drift apart after a reload.
function ModMenu.State.setOpenKey(name: any): any?
	local key = name
	if type(name) == "string" then
		local ok, item = pcall(function()
			return Enum.KeyCode[name]
		end)
		key = if ok then item else nil
	end
	if typeof(key) ~= "EnumItem" then
		return nil
	end
	ModMenu.State.settings.openKey = key
	ModMenu.State.strings["settings.openKey"] = key.Name
	return key
end

function ModMenu.State.getOpenKeyName(): string
	local key = ModMenu.State.settings.openKey
	return if typeof(key) == "EnumItem" then key.Name else tostring(key)
end

ModMenu.State.setToggle = function(id: string, value: boolean, apply: ((boolean) -> ())?)
	ModMenu.State.toggles[id] = value
	if apply then
		pcall(apply, value)
	end
end

ModMenu.State.getConnections = function(id: string): { RBXScriptConnection }
	if not ModMenu.State.connections[id] then
		ModMenu.State.connections[id] = {}
	end
	return ModMenu.State.connections[id]
end

ModMenu.State.clearConnections = function(id: string)
	local cons = ModMenu.State.connections[id]
	if cons then
		for _, c in cons do
			pcall(function() c:Disconnect() end)
		end
		table.clear(cons)
	end
end
end

-- ===== src\core\actions.lua =====
do
--!strict
-- core/actions.luau
-- Shared state hub for every toggle / number / string control.
--
-- Widgets and programmatic callers (commands, keybinds, the palette) all go
-- through Actions instead of writing State and poking widgets themselves:
--
--   * State.toggles/numbers/strings stay the single source of truth (config
--     persistence and the older UI registries keep working unchanged).
--   * Every widget registers a sync callback once; Actions.set* fans the new
--     value out to every registered widget for that id, so duplicate controls
--     (Home + Visual "Fullbright") never drift apart.
--   * Every feature callback is registered once per id. Constructing a widget
--     still does NOT run the feature - only an explicit set (or applySaved)
--     does - which is what keeps menu load from firing every default.
--
-- The public registries are mirrored onto ModMenu.UI so compat.luau (re-run
-- teardown) and any older call site that still reads UI.toggleApply /
-- UI.toggleSync / UI.numberApply see exactly the same lists.

ModMenu = ModMenu or {}
ModMenu.Actions = {}

local Actions = ModMenu.Actions
local State = ModMenu.State

-- One entry per control id. `apply` and `sync` are the same tables exposed
-- through ModMenu.UI, so adding a callback here is visible to legacy code.
Actions.registry = {}
Actions.toggleApply = {}
Actions.toggleSync = {}
Actions.numberApply = {}
Actions.numberSync = {}
Actions.stringApply = {}
Actions.stringSync = {}

ModMenu.UI = ModMenu.UI or {}
ModMenu.UI.toggleApply = Actions.toggleApply
ModMenu.UI.toggleSync = Actions.toggleSync
ModMenu.UI.numberApply = Actions.numberApply

local function isPreference(id: string): boolean
	return string.sub(id, 1, 9) == "settings."
end
Actions.isPreference = isPreference

local function addUnique(list: { any }, fn: any): boolean
	for _, existing in list do
		if existing == fn then
			return false
		end
	end
	table.insert(list, fn)
	return true
end

local function warnKind(id: string, have: string, want: string)
	warn(string.format("[ModMenu] control %q is a %s, but Actions was asked for a %s", id, have, want))
end

-- Get or create the registry entry for an id. Re-registering the same id with
-- a different kind is a programming error; keep the first entry and warn.
local function ensure(id: string, kind: string)
	local entry = Actions.registry[id]
	if entry then
		if entry.kind ~= kind then
			warnKind(id, entry.kind, kind)
		end
		return entry
	end
	entry = {
		id = id,
		kind = kind,
		apply = {},
		sync = {},
		min = nil,
		max = nil,
		choices = nil,
		initial = nil,
	}
	Actions.registry[id] = entry
	if kind == "toggle" then
		Actions.toggleApply[id] = entry.apply
		Actions.toggleSync[id] = entry.sync
	elseif kind == "number" then
		Actions.numberApply[id] = entry.apply
		Actions.numberSync[id] = entry.sync
	elseif kind == "string" then
		Actions.stringApply[id] = entry.apply
		Actions.stringSync[id] = entry.sync
	end
	return entry
end

local function clampNumber(entry: any, value: number): number
	local min = entry.min
	local max = entry.max
	if type(min) == "number" and type(max) == "number" then
		return math.clamp(value, min, max)
	end
	return value
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function persist()
	if ModMenu.Config and type(ModMenu.Config.save) == "function" then
		pcall(ModMenu.Config.save)
	end
end

-- ---------------------------------------------------------------------------
-- Toggles
-- ---------------------------------------------------------------------------

-- Returns the value the widget should render. Saved config wins over the
-- caller's default, matching the old component behaviour.
function Actions.registerToggle(id: string, apply: ((boolean) -> ())?, initial: boolean?): boolean
	local entry = ensure(id, "toggle")
	if apply then
		addUnique(entry.apply, apply)
	end
	local saved = State.toggles[id]
	local value = if saved ~= nil then saved == true else initial == true
	entry.value = value
	State.toggles[id] = value
	return value
end

function Actions.addToggleSync(id: string, sync: (boolean) -> ())
	addUnique(ensure(id, "toggle").sync, sync)
end

function Actions.getToggle(id: string): boolean
	if State.toggles[id] ~= nil then
		return State.toggles[id] == true
	end
	local entry = Actions.registry[id]
	return entry ~= nil and entry.value == true
end

function Actions.setToggle(id: string, value: boolean, opts: any?)
	local entry = ensure(id, "toggle")
	local v = value == true
	local options = opts or {}
	entry.value = v
	State.toggles[id] = v
	-- A change made in this session overrides the value remembered in config,
	-- even when rememberToggles is off (see core/state + core/config save).
	if State.dirtyToggles then
		State.dirtyToggles[id] = true
	end
	if options.sync ~= false then
		for _, sync in entry.sync do
			pcall(sync, v)
		end
	end
	if options.apply ~= false then
		for _, apply in entry.apply do
			pcall(apply, v)
		end
	end
	if options.save ~= false then
		persist()
	end
	return v
end

function Actions.toggle(id: string, opts: any?): boolean
	return Actions.setToggle(id, not Actions.getToggle(id), opts)
end

-- ---------------------------------------------------------------------------
-- Numbers
-- ---------------------------------------------------------------------------

function Actions.registerNumber(
	id: string,
	apply: ((number) -> ())?,
	min: number,
	max: number,
	initial: number?
): number
	local entry = ensure(id, "number")
	entry.min = min
	entry.max = max
	entry.initial = clampNumber(entry, initial or min)
	if apply then
		addUnique(entry.apply, apply)
	end
	local saved = State.numbers[id]
	local value = if isFiniteNumber(saved) then saved else (initial or min)
	value = clampNumber(entry, value)
	State.numbers[id] = value
	return value
end

function Actions.addNumberSync(id: string, sync: (number) -> ())
	addUnique(ensure(id, "number").sync, sync)
end

function Actions.getNumber(id: string): number?
	return State.numbers[id]
end

-- setNumber returns (ok, valueOrError) so commands can report bad input.
function Actions.setNumber(id: string, value: number, opts: any?): (boolean, number)
	if not isFiniteNumber(value) then
		return false, 0
	end
	local entry = ensure(id, "number")
	local v = clampNumber(entry, value)
	local options = opts or {}
	State.numbers[id] = v
	if options.touched ~= false then
		State.touched[id] = true
	end
	if options.sync ~= false then
		for _, sync in entry.sync do
			pcall(sync, v)
		end
	end
	if options.apply ~= false then
		for _, apply in entry.apply do
			pcall(apply, v)
		end
	end
	if options.save ~= false then
		persist()
	end
	return true, v
end

function Actions.getNumberLimits(id: string): (number?, number?)
	local entry = Actions.registry[id]
	if entry and entry.kind == "number" then
		return entry.min, entry.max
	end
	return nil, nil
end

-- ---------------------------------------------------------------------------
-- Strings (dropdowns)
-- ---------------------------------------------------------------------------

function Actions.registerString(
	id: string,
	apply: ((string) -> ())?,
	choices: { string }?,
	initial: string?
): string
	local entry = ensure(id, "string")
	entry.choices = choices
	if apply then
		addUnique(entry.apply, apply)
	end
	local saved = State.strings[id]
	local value = saved
	if type(value) ~= "string" or value == "" then
		value = initial or (choices and choices[1]) or ""
	end
	if choices and #choices > 0 then
		local allowed = false
		for _, choice in choices do
			if choice == value then
				allowed = true
				break
			end
		end
		if not allowed then
			value = initial or choices[1]
		end
	end
	State.strings[id] = value
	entry.initial = initial or (choices and choices[1]) or ""
	return value
end

function Actions.addStringSync(id: string, sync: (string) -> ())
	addUnique(ensure(id, "string").sync, sync)
end

function Actions.getString(id: string): string?
	return State.strings[id]
end

-- Dropdown option lists change at runtime (players join/leave). Keep the
-- validation list in sync or a freshly added player would be rejected.
function Actions.updateChoices(id: string, choices: { string })
	ensure(id, "string").choices = choices
end

function Actions.setString(id: string, value: string, opts: any?): (boolean, string)
	if type(value) ~= "string" then
		return false, "value must be a string"
	end
	local entry = ensure(id, "string")
	if entry.choices and #entry.choices > 0 then
		local allowed = false
		for _, choice in entry.choices do
			if choice == value then
				allowed = true
				break
			end
		end
		if not allowed then
			return false, "invalid choice: " .. value
		end
	end
	local options = opts or {}
	State.strings[id] = value
	if options.sync ~= false then
		for _, sync in entry.sync do
			pcall(sync, value)
		end
	end
	if options.apply ~= false then
		for _, apply in entry.apply do
			pcall(apply, value)
		end
	end
	if options.save ~= false then
		persist()
	end
	return true, value
end

-- Clear a toggle after a failed async load: state + every widget go off without
-- re-running the feature's off-handler (the load already cleaned up its own
-- effects and calling toggle(false) would recurse into close()).
function Actions.clearToggle(id: string)
	Actions.setToggle(id, false, { apply = false, save = false, sync = true })
end

-- ---------------------------------------------------------------------------
-- Bulk helpers (Settings reset, panic, config wipe)
-- ---------------------------------------------------------------------------

-- Turn every active feature toggle off, running its off-handler. Preference
-- ids ("settings.*") are left alone; they describe the menu, not cheats.
function Actions.resetToggles(opts: any?): number
	local options = opts or {}
	local count = 0
	local seen: { [string]: boolean } = {}
	for id, entry in Actions.registry do
		if entry.kind == "toggle" and not isPreference(id) then
			seen[id] = true
			if State.toggles[id] == true then
				Actions.setToggle(id, false, { save = false, sync = true, apply = true })
				count += 1
			end
		end
	end
	-- Toggles saved in config but never registered this run (e.g. a feature
	-- removed in a newer build) still need to stop and be cleared.
	for id, value in State.toggles do
		if not seen[id] and not isPreference(id) and value == true then
			State.toggles[id] = false
			local callbacks = Actions.toggleApply[id]
			if callbacks then
				for _, apply in callbacks do
					pcall(apply, false)
				end
			end
			count += 1
		end
	end
	if options.save ~= false then
		persist()
	end
	return count
end

-- Restore every physical effect that is not owned by a toggle-off handler.
-- Shared by Wipe, Panic and the Settings "Wipe Saved Config" button so all
-- three leave movement/gravity/FOV/lighting/workspace/camera exactly as the
-- game had them. Each feature clears its own snapshots and touched flags, so
-- nothing was left behind to re-apply on the next respawn.
function Actions.restoreEffects()
	local Features = ModMenu.Features
	if type(Features) ~= "table" then
		return
	end
	-- Stop follow/view first: the follow loop would otherwise repoint the
	-- camera at its target on the next Heartbeat after the restore.
	local playerUtil = Features.PlayerUtil
	if type(playerUtil) == "table" and type(playerUtil.cleanup) == "function" then
		pcall(playerUtil.cleanup)
	end
	local utility = Features.Utility
	if type(utility) == "table" and type(utility.restoreWorkspaceVisibility) == "function" then
		pcall(utility.restoreWorkspaceVisibility)
	end
	if type(utility) == "table" and type(utility.lockWorkspace) == "function" then
		pcall(utility.lockWorkspace, false)
	end
	local movement = Features.Movement
	if type(movement) == "table" and type(movement.resetMovement) == "function" then
		pcall(movement.resetMovement)
	end
	local visual = Features.Visual
	if type(visual) == "table" then
		if type(visual.restoreOriginals) == "function" then
			pcall(visual.restoreOriginals)
		end
		if type(visual.cleanupESP) == "function" then
			pcall(visual.cleanupESP)
		end
	end
end

-- Push the current state back into every widget without calling features.
-- Used after Config.wipe()/reset() reseeds State.
function Actions.syncAll()
	for id, entry in Actions.registry do
		if entry.kind == "toggle" then
			local v = State.toggles[id] == true
			State.toggles[id] = v
			for _, sync in entry.sync do
				pcall(sync, v)
			end
		elseif entry.kind == "number" then
			local v = State.numbers[id]
			if not isFiniteNumber(v) then
				v = entry.initial
			end
			if isFiniteNumber(v) then
				State.numbers[id] = v
				for _, sync in entry.sync do
					pcall(sync, v)
				end
			end
		elseif entry.kind == "string" then
			local v = State.strings[id]
			if type(v) ~= "string" then
				v = entry.initial
			end
			if type(v) == "string" and v ~= "" then
				State.strings[id] = v
				for _, sync in entry.sync do
					pcall(sync, v)
				end
			end
		end
	end
end

-- Re-apply feature toggles the user opted to remember. Runs exactly once from
-- init.luau after every widget exists (never at widget construction).
function Actions.applySaved()
	if not State.settings.rememberToggles then
		return
	end
	for id, entry in Actions.registry do
		if entry.kind == "toggle" and not isPreference(id) and State.toggles[id] == true then
			for _, apply in entry.apply do
				pcall(apply, true)
			end
		end
	end
end

-- Re-apply number callbacks for sliders the user actually touched.
function Actions.applySavedNumbers()
	for id, entry in Actions.registry do
		if entry.kind == "number" and State.touched[id] and isFiniteNumber(State.numbers[id]) then
			for _, apply in entry.apply do
				pcall(apply, State.numbers[id])
			end
		end
	end
end
end

-- ===== src\core\waypoints.lua =====
do
--!strict
-- core/waypoints.luau
-- Pure helpers for named, per-PlaceId waypoints. Kept free of Roblox globals so
-- the list logic (add/find/delete/clear, naming and caps) can be unit tested.

ModMenu = ModMenu or {}
ModMenu.Waypoints = {}

local Waypoints = ModMenu.Waypoints

Waypoints.MAX = 200
Waypoints.MAX_NAME = 64

local function trim(value: string): string
	return (string.gsub(string.gsub(value, "^%s+", ""), "%s+$", ""))
end
Waypoints.trim = trim

-- Strip control characters/newlines and clamp the length. Waypoint names are
-- persisted in JSON, so malformed input must not create broken keys.
function Waypoints.cleanName(name: any, fallbackIndex: number?): string
	if type(name) ~= "string" then
		return "WP " .. tostring(fallbackIndex or 1)
	end
	local cleaned = trim((string.gsub(name, "[%z\1-\31\127]", " ")))
	cleaned = (string.gsub(cleaned, "%s+", " "))
	if cleaned == "" then
		return "WP " .. tostring(fallbackIndex or 1)
	end
	if #cleaned > Waypoints.MAX_NAME then
		cleaned = string.sub(cleaned, 1, Waypoints.MAX_NAME)
	end
	return cleaned
end

local function lower(value: string): string
	return string.lower(value)
end

-- Case-insensitive name lookup; also accepts a 1-based numeric string.
function Waypoints.indexOf(list: { any }, query: any): number?
	if type(query) == "number" then
		local index = math.floor(query)
		if index >= 1 and index <= #list then
			return index
		end
		return nil
	end
	if type(query) ~= "string" then
		return nil
	end
	local wanted = lower(trim(query))
	if wanted == "" then
		return nil
	end
	local numeric = tonumber(wanted)
	if numeric and numeric == math.floor(numeric) and numeric >= 1 and numeric <= #list then
		return math.floor(numeric)
	end
	for index, waypoint in list do
		if type(waypoint) == "table" and type(waypoint.name) == "string" and lower(waypoint.name) == wanted then
			return index
		end
	end
	return nil
end

-- Make a name unique inside the list (case-insensitive), appending " (2)" etc.
function Waypoints.uniqueName(list: { any }, base: string): string
	local candidate = base
	local suffix = 2
	local function taken(value: string): boolean
		for _, waypoint in list do
			if type(waypoint) == "table" and type(waypoint.name) == "string" and lower(waypoint.name) == lower(value) then
				return true
			end
		end
		return false
	end
	while taken(candidate) do
		local marker = " (" .. tostring(suffix) .. ")"
		local room = math.max(1, Waypoints.MAX_NAME - #marker)
		candidate = string.sub(base, 1, room) .. marker
		suffix += 1
	end
	return candidate
end

-- Add or update a waypoint. Saving an existing name updates its position, so
-- "savewp base" twice replaces the old base instead of creating duplicates.
-- Returns (ok, message, waypoint?).
function Waypoints.add(list: { any }, name: any, position: any, max: number?): (boolean, string, any?)
	local limit = max or Waypoints.MAX
	local cleaned = Waypoints.cleanName(name, #list + 1)
	local existingIndex = Waypoints.indexOf(list, cleaned)
	if existingIndex then
		local waypoint = list[existingIndex]
		waypoint.name = cleaned
		waypoint.position = position
		return true, "updated", waypoint
	end
	if #list >= limit then
		return false, string.format("waypoint limit reached (max %d)", limit), nil
	end
	local waypoint = { name = cleaned, position = position }
	table.insert(list, waypoint)
	return true, "saved", waypoint
end

-- Remove by name or 1-based index. Returns (ok, message).
function Waypoints.remove(list: { any }, query: any): (boolean, string)
	local index = Waypoints.indexOf(list, query)
	if not index then
		return false, "Waypoint not found: " .. tostring(query)
	end
	local waypoint = list[index]
	local name = if type(waypoint) == "table" and type(waypoint.name) == "string" then waypoint.name else tostring(query)
	table.remove(list, index)
	return true, "Deleted waypoint " .. name
end

function Waypoints.clear(list: { any }): number
	local count = #list
	table.clear(list)
	return count
end

-- Deep copy so Config apply/save never share mutable nested tables.
function Waypoints.copyList(list: { any }): { any }
	local copy = {}
	for _, waypoint in list do
		if type(waypoint) == "table" and waypoint.position then
			table.insert(copy, { name = waypoint.name, position = waypoint.position })
		end
	end
	return copy
end

-- Human-readable list for commands/UI transcripts.
function Waypoints.format(list: { any }, placeKey: string?): string
	if #list == 0 then
		return "No waypoints for this place. Use: savewp <name>"
	end
	local lines: { string } = {
		string.format("%d waypoint(s)%s:", #list, if placeKey and placeKey ~= "" then " (place " .. placeKey .. ")" else ""),
	}
	for index, waypoint in list do
		local p = waypoint.position
		table.insert(
			lines,
			string.format("  %d. %s (%.0f, %.0f, %.0f)", index, waypoint.name, p.X, p.Y, p.Z)
		)
	end
	return table.concat(lines, "\n")
end

-- Pick the name list used by the Player tab's waypoint dropdown.
function Waypoints.names(list: { any }): { string }
	local names: { string } = {}
	for _, waypoint in list do
		if type(waypoint) == "table" and type(waypoint.name) == "string" then
			table.insert(names, waypoint.name)
		end
	end
	return names
end
end

-- ===== src\core\players.lua =====
do
--!strict
-- core/players.luau
-- Pure player-name resolution and formatting helpers.
--
-- Commands accept a partial name but must never silently pick one of two
-- equally-good matches: ambiguity is reported with the candidate names so the
-- user can type one more character. Exact Name and DisplayName matches always
-- win over prefix matches.

ModMenu = ModMenu or {}
ModMenu.Players = {}

local PlayersUtil = ModMenu.Players

PlayersUtil.MAX_QUERY = 64
PlayersUtil.MAX_LIST = 200

local function lower(value: string): string
	return string.lower(value)
end

local function trim(value: string): string
	return (string.gsub(string.gsub(value, "^%s+", ""), "%s+$", ""))
end
PlayersUtil.trim = trim

local function playerNames(matches: { any }, limit: number?): string
	local names: { string } = {}
	for index, player in matches do
		if limit and index > limit then
			table.insert(names, "...")
			break
		end
		table.insert(names, tostring(player.Name or "?"))
	end
	return table.concat(names, ", ")
end

-- Resolve `query` against `players`. Returns (player?, error?).
--   1. "me"/"self" -> localPlayer (when provided)
--   2. exact Name (case-insensitive)
--   3. exact DisplayName
--   4. unique prefix of Name/DisplayName
--   5. unique substring of Name/DisplayName
-- Anything with more than one candidate at the winning stage is ambiguous.
function PlayersUtil.resolve(query: any, players: { any }, localPlayer: any?): (any?, string?)
	if type(query) ~= "string" then
		return nil, "Player name is required"
	end
	local wanted = lower(trim(query))
	if wanted == "" then
		return nil, "Player name is required"
	end
	if #wanted > PlayersUtil.MAX_QUERY then
		return nil, "Player name is too long"
	end
	if wanted == "me" or wanted == "self" then
		if localPlayer then
			return localPlayer, nil
		end
		return nil, "No local player"
	end

	local list: { any } = {}
	for index, player in players do
		if index > PlayersUtil.MAX_LIST then
			break
		end
		table.insert(list, player)
	end

	local exact: { any } = {}
	local prefix: { any } = {}
	local partial: { any } = {}

	local function addUnique(bucket: { any }, player: any)
		for _, existing in bucket do
			if existing == player then
				return
			end
		end
		table.insert(bucket, player)
	end

	for _, player in list do
		local name = lower(tostring(player.Name or ""))
		local display = player.DisplayName and lower(tostring(player.DisplayName)) or name
		if name == wanted or display == wanted then
			addUnique(exact, player)
		elseif string.sub(name, 1, #wanted) == wanted or string.sub(display, 1, #wanted) == wanted then
			addUnique(prefix, player)
		elseif string.find(name, wanted, 1, true) or string.find(display, wanted, 1, true) then
			addUnique(partial, player)
		end
	end

	local function settle(bucket: { any }): (any?, string?)
		if #bucket == 1 then
			return bucket[1], nil
		end
		if #bucket > 1 then
			return nil, string.format("Ambiguous player name %q: %s (type more characters)", trim(query), playerNames(bucket, 6))
		end
		return nil, nil
	end

	local found, exactError = settle(exact)
	if found or exactError then
		return found, exactError
	end
	found, exactError = settle(prefix)
	if found or exactError then
		return found, exactError
	end
	found, exactError = settle(partial)
	if found or exactError then
		return found, exactError
	end
	return nil, string.format("Player not found: %s", trim(query))
end

function PlayersUtil.names(players: { any }, exclude: any?): { string }
	local names: { string } = {}
	for _, player in players do
		if player ~= exclude and type(player.Name) == "string" then
			table.insert(names, player.Name)
		end
	end
	table.sort(names)
	return names
end

-- True when both players are on the same non-nil Team. A missing Team is
-- treated as "not the same team" so ESP never hides unteamed players.
function PlayersUtil.sameTeam(a: any, b: any): boolean
	if not a or not b then
		return false
	end
	local ok, same = pcall(function()
		local teamA = a.Team
		local teamB = b.Team
		return teamA ~= nil and teamB ~= nil and teamA == teamB
	end)
	return ok and same == true
end

function PlayersUtil.formatInfo(player: any, extra: string?): string
	if not player then
		return "Player not found"
	end
	local parts: { string } = {
		string.format(
			"%s | Display: %s | UserId: %d | Age: %d",
			tostring(player.Name or "?"),
			tostring(player.DisplayName or player.Name or "?"),
			tonumber(player.UserId) or 0,
			tonumber(player.AccountAge) or 0
		),
	}
	local ok, teamName = pcall(function()
		local team = player.Team
		return if team then tostring(team.Name) else nil
	end)
	if ok and teamName then
		table.insert(parts, "Team: " .. teamName)
	end
	if extra and extra ~= "" then
		table.insert(parts, extra)
	end
	return table.concat(parts, " | ")
end

-- Distance label helper shared by the player list and ESP labels.
function PlayersUtil.distanceBetween(fromPosition: any, toPosition: any): number?
	if not fromPosition or not toPosition then
		return nil
	end
	local ok, distance = pcall(function()
		return (toPosition - fromPosition).Magnitude
	end)
	if ok and type(distance) == "number" and distance == distance then
		return distance
	end
	return nil
end
end

-- ===== src\core\config.lua =====
do
--!strict
-- core/config.luau
-- Versioned, validated, backward-compatible settings persistence.
--
-- Schema 3 scopes waypoints per PlaceId (`waypointsByPlace`) and keeps a
-- `waypoints` mirror for the current place so older builds and hand-edited
-- schema-1/2 files still load. It validates everything it reads: non-finite
-- numbers, wrong types, oversized maps/strings and unknown shapes are dropped
-- instead of being applied. Older files load unchanged; files newer than this
-- build load the fields they share and record a warning instead of wiping the
-- file.
--
-- save() now returns (ok, error) and reports write failures both through warn
-- and a rate-limited notification, so a full disk / read-only executor is
-- visible instead of silently losing settings.

local S = ModMenu.Services
local HttpService = S.HttpService

local CONFIG_PATH = "ModMenuConfig.json"

-- Single source of truth for every remote asset the menu fetches (loader,
-- dex/reviz/shattervast payloads, background image). Change it here when the
-- repository moves instead of editing each feature file.
local REPO_BASE = "https://raw.githubusercontent.com/scr1ptyureishirayukimikotofujiwarasayo/robloxsakuramodmenu/main/"

local SCHEMA = 3
local MENU_VERSION = ModMenu.Version or "0.8.2"

local MAX_TOGGLES = 256
local MAX_NUMBERS = 256
local MAX_STRINGS = 256
local MAX_WAYPOINTS = 200
local MAX_PLACES = 64
local MAX_WAYPOINT_NAME = 64
local MAX_KEYBINDS = 64
local MAX_HISTORY = 50
local MAX_ID_LENGTH = 128
local MAX_STRING_LENGTH = 1024
local MAX_COMMAND_LENGTH = 200
local MAX_NUMBER = 1e9

-- Sane ranges for ids the UI renders as sliders. Values outside these are
-- clamped on load (a corrupt/hand-edited file must not set gravity to 1e300).
-- Unknown numeric ids are still accepted when finite and within MAX_NUMBER.
local NUMBER_LIMITS: { [string]: { number } } = {
	["player.walkspeed"] = { 0, 200 },
	["player.jumppower"] = { 0, 200 },
	["player.gravity"] = { 0, 300 },
	["movement.flySpeed"] = { 10, 250 },
	["character.hipHeight"] = { 0, 10 },
	["visual.fov"] = { 40, 120 },
	["visual.clock"] = { 0, 24 },
	["protection.flingThreshold"] = { 50, 5000 },
	["protection.tpMaxStuds"] = { 5, 500 },
	["protection.guardAfk"] = { 5, 300 },
	["protection.guardRadius"] = { 5, 200 },
	["protection.guardEscape"] = { 25, 1000 },
	["utility.workspaceVisibility"] = { 0, 1 },
	["interaction.interval"] = { 0.05, 10 },
	["settings.bgBrightness"] = { 0, 255 },
	["visual.espMaxDistance"] = { 0, 5000 },
	["visual.espFillTransparency"] = { 0, 1 },
	["qol.antiIdleInterval"] = { 5, 300 },
}

local function safeRead(path: string): string?
	if isfile and isfile(path) then
		local ok, data = pcall(readfile, path)
		if ok and type(data) == "string" and data ~= "" then
			return data
		end
	end
	return nil
end

-- Returns (ok, error). Tries the executor's safe/sandboxed write signature
-- first (compat.luau wraps it), then plain writefile.
local function safeWrite(path: string, data: string): (boolean, string?)
	if type(writefile) ~= "function" then
		return false, "writefile is not available in this executor"
	end
	-- compat.luau wraps writefile(path, data, true) to RETURN pcall's result
	-- instead of throwing, so an outer pcall only tells us the wrapper ran.
	-- A second return of `false` means the actual write failed.
	local ok, result = pcall(writefile, path, data, true)
	if ok and result ~= false then
		return true, nil
	end
	local okPlain, plainError = pcall(writefile, path, data)
	if okPlain then
		return true, nil
	end
	return false, tostring(plainError or result or "unknown write error")
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function clamp(value: number, min: number, max: number): number
	return math.clamp(value, min, max)
end

local function validId(key: any): boolean
	return type(key) == "string" and #key > 0 and #key <= MAX_ID_LENGTH
end

local function normalizeNumber(id: string, value: any): number?
	if not isFiniteNumber(value) then
		return nil
	end
	local limits = NUMBER_LIMITS[id]
	if limits then
		return clamp(value, limits[1], limits[2])
	end
	if value > MAX_NUMBER or value < -MAX_NUMBER then
		return clamp(value, -MAX_NUMBER, MAX_NUMBER)
	end
	return value
end

local function normalizeColor(value: any): Color3?
	if type(value) ~= "table" then
		return nil
	end
	local r, g, b = value.r, value.g, value.b
	if not (isFiniteNumber(r) and isFiniteNumber(g) and isFiniteNumber(b)) then
		return nil
	end
	if r < 0 or r > 1 or g < 0 or g > 1 or b < 0 or b > 1 then
		return nil
	end
	return Color3.new(r, g, b)
end

local function normalizeKeyName(value: any): string?
	if type(value) ~= "string" or value == "" or #value > 32 then
		return nil
	end
	if Enum and Enum.KeyCode then
		local ok, item = pcall(function()
			return Enum.KeyCode[value]
		end)
		if ok and item then
			return item.Name
		end
	end
	return nil
end

local function normalizeVector(value: any): Vector3?
	if type(value) ~= "table" then
		return nil
	end
	local x, y, z = value.x, value.y, value.z
	if not (isFiniteNumber(x) and isFiniteNumber(y) and isFiniteNumber(z)) then
		return nil
	end
	if math.abs(x) > MAX_NUMBER or math.abs(y) > MAX_NUMBER or math.abs(z) > MAX_NUMBER then
		return nil
	end
	return Vector3.new(x, y, z)
end

-- PlaceId keys are stored as decimal strings so JSON round-trips stay stable.
local function validPlaceKey(key: any): boolean
	if type(key) ~= "string" or #key == 0 or #key > 24 then
		return false
	end
	return string.match(key, "^%d+$") ~= nil
end

local function currentPlaceKey(): string
	local ok, key = pcall(function()
		return tostring(game.PlaceId)
	end)
	if ok and type(key) == "string" and key ~= "" and key ~= "nil" then
		return key
	end
	return "0"
end

local function normalizeWaypointList(rawList: any, warnings: { string }): { any }
	local list: { any } = {}
	if type(rawList) ~= "table" then
		return list
	end
	local seen: { [string]: boolean } = {}
	for _, waypoint in rawList do
		if #list >= MAX_WAYPOINTS then
			table.insert(warnings, string.format("waypoints truncated to %d entries per place", MAX_WAYPOINTS))
			break
		end
		if type(waypoint) == "table" then
			local position = normalizeVector(waypoint.position)
			if position then
				local name = if type(waypoint.name) == "string" then waypoint.name else ""
				name = (string.gsub(name, "[%z\1-\31\127]", " "))
				name = (string.gsub(name, "^%s+", ""))
				name = (string.gsub(name, "%s+$", ""))
				if #name > MAX_WAYPOINT_NAME then
					name = string.sub(name, 1, MAX_WAYPOINT_NAME)
				end
				if name == "" then
					name = "WP " .. tostring(#list + 1)
				end
				-- Drop exact duplicate names (the first one wins) so a hand-edited
				-- file cannot create ambiguous delete/goto targets.
				local key = string.lower(name)
				if not seen[key] then
					seen[key] = true
					table.insert(list, { name = name, position = position })
				end
			end
		end
	end
	return list
end

-- ---------------------------------------------------------------------------
-- Validation (pure: no State mutation, no IO). Exposed for tests.
-- ---------------------------------------------------------------------------

function ModMenu.ConfigValidate(raw: any): (any, { string })
	local warnings: { string } = {}
	local result = {
		schema = SCHEMA,
		settings = {
			openKey = "RightShift",
			accent = nil,
			autoSave = true,
			rememberToggles = false,
		},
		toggles = {},
		numbers = {},
		strings = {},
		touched = {},
		waypoints = {},
		waypointsByPlace = {},
		savedPosition = nil,
		savedPositionName = nil,
		keybinds = {},
		commandHistory = {},
	}

	if type(raw) ~= "table" then
		table.insert(warnings, "config root is not an object")
		return result, warnings
	end

	local schema = 1
	if isFiniteNumber(raw.schema) then
		schema = math.floor(raw.schema)
		if schema > SCHEMA then
			table.insert(warnings, string.format("config schema %d is newer than supported %d; loading known fields", schema, SCHEMA))
		end
	end
	result.schema = math.min(schema, SCHEMA)

	if type(raw.autoSave) == "boolean" then
		result.settings.autoSave = raw.autoSave
	elseif raw.autoSave ~= nil then
		table.insert(warnings, "autoSave ignored (not a boolean)")
	end
	if type(raw.rememberToggles) == "boolean" then
		result.settings.rememberToggles = raw.rememberToggles
	elseif raw.rememberToggles ~= nil then
		table.insert(warnings, "rememberToggles ignored (not a boolean)")
	end
	if raw.openKey ~= nil then
		local key = normalizeKeyName(raw.openKey)
		if key then
			result.settings.openKey = key
		else
			table.insert(warnings, "openKey ignored (unknown key code)")
		end
	end
	if raw.accent ~= nil then
		local color = normalizeColor(raw.accent)
		if color then
			result.settings.accent = color
		else
			table.insert(warnings, "accent ignored (invalid colour)")
		end
	end

	if type(raw.toggles) == "table" then
		local count = 0
		for key, value in raw.toggles do
			if validId(key) and type(value) == "boolean" and count < MAX_TOGGLES then
				result.toggles[key] = value
				count += 1
			end
		end
		if count >= MAX_TOGGLES then
			table.insert(warnings, string.format("toggles truncated to %d entries", MAX_TOGGLES))
		end
	elseif raw.toggles ~= nil then
		table.insert(warnings, "toggles ignored (not a table)")
	end

	if type(raw.numbers) == "table" then
		local count = 0
		for key, value in raw.numbers do
			if validId(key) and count < MAX_NUMBERS then
				local number = normalizeNumber(key, value)
				if number ~= nil then
					result.numbers[key] = number
					count += 1
				end
			end
		end
	elseif raw.numbers ~= nil then
		table.insert(warnings, "numbers ignored (not a table)")
	end

	if type(raw.strings) == "table" then
		local count = 0
		for key, value in raw.strings do
			if validId(key) and type(value) == "string" and #value <= MAX_STRING_LENGTH and count < MAX_STRINGS then
				result.strings[key] = value
				count += 1
			end
		end
	elseif raw.strings ~= nil then
		table.insert(warnings, "strings ignored (not a table)")
	end

	if type(raw.touched) == "table" then
		for key, value in raw.touched do
			if validId(key) and value == true then
				result.touched[key] = true
			end
		end
	elseif raw.touched ~= nil then
		table.insert(warnings, "touched ignored (not a table)")
	end

	-- Shared waypoint list validator, used for both the per-place map and the
	-- legacy single-list field.
	local placeCount = 0
	if type(raw.waypointsByPlace) == "table" then
		-- The current place must never be the group dropped by the cap: a user
		-- with 64+ visited places would otherwise lose the map they are on.
		local placeKey = currentPlaceKey()
		local keys: { string } = {}
		if raw.waypointsByPlace[placeKey] ~= nil then
			table.insert(keys, placeKey)
		end
		for key in raw.waypointsByPlace do
			if key ~= placeKey then
				table.insert(keys, key)
			end
		end
		for _, key in keys do
			if placeCount >= MAX_PLACES then
				table.insert(warnings, string.format("waypointsByPlace capped at %d places", MAX_PLACES))
				break
			end
			local list = raw.waypointsByPlace[key]
			if validPlaceKey(key) and type(list) == "table" then
				result.waypointsByPlace[key] = normalizeWaypointList(list, warnings)
				placeCount += 1
			elseif key ~= nil then
				table.insert(warnings, "waypoint group ignored (invalid PlaceId or list)")
			end
		end
	elseif raw.waypointsByPlace ~= nil then
		table.insert(warnings, "waypointsByPlace ignored (not a table)")
	end

	if type(raw.waypoints) == "table" then
		result.waypoints = normalizeWaypointList(raw.waypoints, warnings)
	elseif raw.waypoints ~= nil then
		table.insert(warnings, "waypoints ignored (not a table)")
	end

	if type(raw.savedPosition) == "table" then
		local position = normalizeVector(raw.savedPosition)
		if position then
			result.savedPosition = position
			if type(raw.savedPositionName) == "string" and #raw.savedPositionName <= 64 then
				result.savedPositionName = raw.savedPositionName
			end
		end
	end

	if type(raw.keybinds) == "table" then
		local count = 0
		for key, command in raw.keybinds do
			if
				type(key) == "string"
				and #key > 0
				and #key <= 32
				and type(command) == "string"
				and #command > 0
				and #command <= MAX_COMMAND_LENGTH
				and not string.find(command, "[\r\n]")
				and count < MAX_KEYBINDS
			then
				result.keybinds[key] = command
				count += 1
			end
		end
		if count >= MAX_KEYBINDS then
			table.insert(warnings, string.format("keybinds truncated to %d entries", MAX_KEYBINDS))
		end
	elseif raw.keybinds ~= nil then
		table.insert(warnings, "keybinds ignored (not a table)")
	end

	if type(raw.commandHistory) == "table" then
		for _, entry in raw.commandHistory do
			if #result.commandHistory >= MAX_HISTORY then
				break
			end
			if type(entry) == "string" and entry ~= "" and #entry <= MAX_STRING_LENGTH then
				table.insert(result.commandHistory, entry)
			end
		end
	elseif raw.commandHistory ~= nil then
		table.insert(warnings, "commandHistory ignored (not a table)")
	end

	return result, warnings
end

-- ---------------------------------------------------------------------------
-- Apply validated data to live State
-- ---------------------------------------------------------------------------

local function applyValidated(data: any)
	local State = ModMenu.State
	local settings = data.settings
	State.settings.autoSave = settings.autoSave
	State.settings.rememberToggles = settings.rememberToggles
	if settings.openKey then
		if type(State.setOpenKey) == "function" then
			State.setOpenKey(settings.openKey)
		else
			local key = Enum.KeyCode[settings.openKey]
			if key then
				State.settings.openKey = key
				State.strings["settings.openKey"] = key.Name
			end
		end
	end
	if settings.accent then
		State.settings.accent = settings.accent
	end

	for key, value in data.numbers do
		State.numbers[key] = value
	end
	-- Keep the whole saved toggle map so a save while rememberToggles is off
	-- can merge it back instead of silently erasing the user's choices.
	if type(State.savedToggles) ~= "table" then
		State.savedToggles = {}
	end
	if type(State.dirtyToggles) ~= "table" then
		State.dirtyToggles = {}
	end
	table.clear(State.savedToggles)
	table.clear(State.dirtyToggles)
	for key, value in data.toggles do
		State.savedToggles[key] = value
	end
	-- Rebuild live toggles from the file instead of layering onto whatever was
	-- there before (a manual reload must not keep stale session values).
	table.clear(State.toggles)
	for key, value in data.toggles do
		-- Feature toggles are only restored when the user opted in. Preferences
		-- ("settings.") are always restored so the background choice survives.
		if State.settings.rememberToggles or string.sub(key, 1, 9) == "settings." then
			State.toggles[key] = value
		end
	end
	for key, value in data.strings do
		-- settings.openKey has one canonical source (State.settings.openKey).
		-- Ignore a stale legacy dropdown string so it cannot drift after load.
		if key ~= "settings.openKey" then
			State.strings[key] = value
		end
	end
	if type(State.getOpenKeyName) == "function" then
		State.strings["settings.openKey"] = State.getOpenKeyName()
	else
		local key = State.settings.openKey
		State.strings["settings.openKey"] = if typeof(key) == "EnumItem" then key.Name else tostring(key)
	end
	for key in data.touched do
		State.touched[key] = true
	end
	-- Schema 3: rebuild the per-place map, then migrate any legacy single list
	-- into the current place. `State.waypoints` becomes a live alias for that
	-- current-place list so older feature code keeps working.
	if type(State.waypointsByPlace) ~= "table" then
		State.waypointsByPlace = {}
	end
	table.clear(State.waypointsByPlace)
	for placeKey, list in data.waypointsByPlace do
		local copy: { any } = {}
		for _, waypoint in list do
			table.insert(copy, { name = waypoint.name, position = waypoint.position })
		end
		State.waypointsByPlace[placeKey] = copy
	end
	local placeKey = currentPlaceKey()
	local current = State.waypointsByPlace[placeKey]
	if not current then
		current = {}
		State.waypointsByPlace[placeKey] = current
	end
	for _, waypoint in data.waypoints do
		local duplicate = false
		for _, existing in current do
			if string.lower(existing.name) == string.lower(waypoint.name) then
				duplicate = true
				break
			end
		end
		if not duplicate then
			table.insert(current, { name = waypoint.name, position = waypoint.position })
		end
	end
	State.waypoints = current
	State.savedPosition = data.savedPosition
	State.savedPositionName = data.savedPositionName

	table.clear(State.keybinds)
	for key, command in data.keybinds do
		State.keybinds[key] = command
	end
	table.clear(State.commandHistory)
	for _, entry in data.commandHistory do
		table.insert(State.commandHistory, entry)
	end
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

local lastSaveErrorAt = 0

local function serializeWaypointList(list: any): { any }
	local out: { any } = {}
	if type(list) ~= "table" then
		return out
	end
	for _, waypoint in list do
		if type(waypoint) == "table" and waypoint.position then
			out[#out + 1] = {
				name = tostring(waypoint.name or ("WP " .. tostring(#out + 1))),
				position = { x = waypoint.position.X, y = waypoint.position.Y, z = waypoint.position.Z },
			}
		end
	end
	return out
end

local function reportSaveError(message: string)
	warn("[ModMenu] could not save config: " .. message)
	if os.clock() - lastSaveErrorAt < 5 then
		return
	end
	lastSaveErrorAt = os.clock()
	if type(ModMenu.Notify) == "function" then
		pcall(ModMenu.Notify, "Config", "Could not save settings: " .. message)
	end
end

ModMenu.Config = {
	path = CONFIG_PATH,
	repoBase = REPO_BASE,
	schema = SCHEMA,
	version = MENU_VERSION,
	numberLimits = NUMBER_LIMITS,

	load = function(): (boolean, { string })
		local raw = safeRead(CONFIG_PATH)
		if not raw then
			return true, {}
		end
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
		if not ok or type(decoded) ~= "table" then
			local message = "config is not valid JSON; using defaults"
			warn("[ModMenu] " .. message)
			return false, { message }
		end
		local data, warnings = ModMenu.ConfigValidate(decoded)
		applyValidated(data)
		for _, warning in warnings do
			warn("[ModMenu] config: " .. warning)
		end
		return true, warnings
	end,

	save = function(force: boolean?): (boolean, string?)
		if not force and not ModMenu.State.settings.autoSave then
			return true, "skipped"
		end
		local State = ModMenu.State
		local accent = State.settings.accent
		local openKey = State.settings.openKey
		-- Persist the per-place map plus a legacy `waypoints` mirror for the
		-- current place. Older builds (schema 1/2) keep reading the mirror, and
		-- re-loading this file prefers the map and does not duplicate entries.
		local waypointsByPlace = {}
		for placeKey, list in State.waypointsByPlace do
			if type(placeKey) == "string" and type(list) == "table" then
				waypointsByPlace[placeKey] = serializeWaypointList(list)
			end
		end
		local currentKey = currentPlaceKey()
		local currentList = State.waypointsByPlace[currentKey]
		if (not currentList or #currentList == 0) and type(State.waypoints) == "table" then
			currentList = State.waypoints
		end
		if currentList then
			waypointsByPlace[currentKey] = serializeWaypointList(currentList)
		end
		local waypoints = serializeWaypointList(currentList or {})
		local toggles = {}
		for key, value in State.toggles do
			if type(key) == "string" and type(value) == "boolean" then
				toggles[key] = value
			end
		end
		-- rememberToggles=false starts features off but must not destroy the
		-- values saved in the file. Merge any saved id the user did not touch
		-- this session; an explicit toggle (dirty) always wins. When
		-- rememberToggles is true the live table is authoritative (features may
		-- self-disable at runtime, e.g. a missing executor capability).
		if not State.settings.rememberToggles and type(State.savedToggles) == "table" then
			local dirty = if type(State.dirtyToggles) == "table" then State.dirtyToggles else {}
			for key, value in State.savedToggles do
				if type(key) == "string" and type(value) == "boolean" and not dirty[key] then
					toggles[key] = value
				end
			end
		end
		local numbers = {}
		for key, value in State.numbers do
			if type(key) == "string" and isFiniteNumber(value) then
				numbers[key] = value
			end
		end
		local keybinds = {}
		for key, command in State.keybinds do
			if type(key) == "string" and type(command) == "string" then
				keybinds[key] = command
			end
		end
		local strings = {}
		for key, value in State.strings do
			if type(key) == "string" and type(value) == "string" then
				strings[key] = value
			end
		end
		-- Never persist a stale openKey dropdown string: settings is canonical.
		local openKeyName = typeof(openKey) == "EnumItem" and openKey.Name or tostring(openKey)
		strings["settings.openKey"] = openKeyName
		local data = {
			schema = SCHEMA,
			menuVersion = MENU_VERSION,
			openKey = openKeyName,
			accent = { r = accent.R, g = accent.G, b = accent.B },
			autoSave = State.settings.autoSave,
			rememberToggles = State.settings.rememberToggles,
			toggles = toggles,
			numbers = numbers,
			touched = State.touched,
			strings = strings,
			waypoints = waypoints,
			waypointsByPlace = waypointsByPlace,
			savedPosition = State.savedPosition and {
				x = State.savedPosition.X,
				y = State.savedPosition.Y,
				z = State.savedPosition.Z,
			} or nil,
			savedPositionName = State.savedPositionName,
			keybinds = keybinds,
			commandHistory = State.commandHistory,
		}
		local ok, encoded = pcall(HttpService.JSONEncode, HttpService, data)
		if not ok or type(encoded) ~= "string" then
			local message = "JSON encode failed: " .. tostring(encoded)
			reportSaveError(message)
			return false, message
		end
		local wrote, writeError = safeWrite(CONFIG_PATH, encoded)
		if not wrote then
			reportSaveError(writeError or "unknown write error")
			return false, writeError
		end
		lastSaveErrorAt = 0
		return true, nil
	end,

	reset = function()
		-- Back to first-run defaults in memory. Does not touch the file.
		local State = ModMenu.State
		State.settings.accent = Color3.fromRGB(255, 143, 180)
		State.settings.autoSave = true
		State.settings.rememberToggles = false
		table.clear(State.toggles)
		if type(State.savedToggles) == "table" then
			table.clear(State.savedToggles)
		else
			State.savedToggles = {}
		end
		if type(State.dirtyToggles) == "table" then
			table.clear(State.dirtyToggles)
		else
			State.dirtyToggles = {}
		end
		table.clear(State.numbers)
		table.clear(State.strings)
		table.clear(State.touched)
		-- One synchronized source for the open key (settings + strings).
		if type(State.setOpenKey) == "function" then
			State.setOpenKey(Enum.KeyCode.RightShift)
		else
			State.settings.openKey = Enum.KeyCode.RightShift
			State.strings["settings.openKey"] = "RightShift"
		end
		if type(State.waypointsByPlace) == "table" then
			table.clear(State.waypointsByPlace)
		else
			State.waypointsByPlace = {}
		end
		table.clear(State.waypoints)
		table.clear(State.keybinds)
		table.clear(State.commandHistory)
		-- Re-seed the preference toggles so the Settings UI can be re-synced to
		-- the defaults after a wipe instead of showing stale values.
		State.toggles["settings.backgroundImage"] = true
		State.toggles["settings.autoSave"] = true
		State.toggles["settings.rememberToggles"] = false
		State.savedPosition = nil
		State.savedPositionName = nil
	end,

	wipe = function(): (boolean, string?)
		-- Delete the saved file where the executor allows, else overwrite it with
		-- an empty object, then reset in-memory state so the running menu matches.
		local removed = false
		if type(delfile) == "function" then
			removed = (pcall(delfile, CONFIG_PATH))
		end
		if not removed then
			local ok, err = safeWrite(CONFIG_PATH, "{}")
			if not ok then
				reportSaveError(err or "could not overwrite config")
				ModMenu.Config.reset()
				return false, err
			end
		end
		ModMenu.Config.reset()
		return true, nil
	end,
}

pcall(ModMenu.Config.load)
end

-- ===== src\core\commands.lua =====
do
--!strict
-- core/commands.luau
-- Command registry + parser for the in-game palette, keybinds and API callers.
--
-- Design rules:
--   * Names and aliases are case-insensitive. Lookup only ever walks the
--     registry - user input is NEVER passed to loadstring/load/require, so a
--     command line cannot execute arbitrary Lua.
--   * Tokenizing is quote-aware ("two words", 'two words') with backslash
--     escapes inside double quotes.
--   * Segments can be chained with `&&` (outside quotes) up to CHAIN_MAX.
--     `;` is deliberately NOT a separator: Reviz/ShatterVast own that prefix.
--   * Every command declares its arguments; values are coerced and validated
--     before the handler runs, so handlers receive numbers/booleans/enums.
--   * Output is plain text (help/cmds, errors, results) for the palette
--     transcript and programmatic callers.

ModMenu = ModMenu or {}
ModMenu.Commands = {}

local Commands = ModMenu.Commands

Commands.registry = {}
Commands.order = {}
Commands.aliases = {}
Commands.CHAIN_MAX = 8
Commands.TOKEN_MAX = 64
Commands.INPUT_MAX = 1024
Commands.HISTORY_MAX = 50

-- History lives in State so Config can persist it and Wipe can clear it.
local history = ModMenu.State and ModMenu.State.commandHistory
if type(history) ~= "table" then
	history = {}
	if ModMenu.State then
		ModMenu.State.commandHistory = history
	end
end
Commands.history = history

local function trim(value: string): string
	return (string.gsub(string.gsub(value, "^%s+", ""), "%s+$", ""))
end
Commands.trim = trim

local function lower(value: string): string
	return string.lower(value)
end

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- Strip one optional prefix so `/help`, `>help` and `help` all work. The
-- palette documents plain commands; this is only tolerance for muscle memory.
local function stripPrefix(segment: string): string
	local first = string.sub(segment, 1, 1)
	if first == "/" or first == ">" then
		return trim(string.sub(segment, 2))
	end
	return trim(segment)
end

-- Split a command line on unquoted `&&`, preserving quotes/escapes for the
-- tokenizer. Returns nil + error for unbalanced quotes.
function Commands.splitChain(input: string): ({ string }?, string?)
	local segments: { string } = {}
	local buffer: { string } = {}
	local quote: string? = nil
	local i = 1
	local n = #input
	while i <= n do
		local char = string.sub(input, i, i)
		if quote then
			table.insert(buffer, char)
			if char == "\\" and quote == '"' then
				local nextChar = string.sub(input, i + 1, i + 1)
				if nextChar ~= "" then
					table.insert(buffer, nextChar)
					i += 2
					continue
				end
			elseif char == quote then
				quote = nil
			end
			i += 1
		elseif char == '"' or char == "'" then
			quote = char
			table.insert(buffer, char)
			i += 1
		elseif char == "&" and string.sub(input, i + 1, i + 1) == "&" then
			table.insert(segments, table.concat(buffer))
			buffer = {}
			i += 2
		else
			table.insert(buffer, char)
			i += 1
		end
	end
	if quote then
		return nil, "unterminated quote"
	end
	table.insert(segments, table.concat(buffer))

	local cleaned: { string } = {}
	for _, segment in segments do
		local value = stripPrefix(segment)
		if value ~= "" then
			table.insert(cleaned, value)
		end
	end
	if #cleaned == 0 then
		return nil, "empty command"
	end
	if #cleaned > Commands.CHAIN_MAX then
		return nil, string.format("too many chained commands (max %d)", Commands.CHAIN_MAX)
	end
	return cleaned, nil
end

-- Quote-aware tokenizer. Double quotes support \" \\ \n \t; single quotes are
-- literal. Empty quoted strings are preserved as empty tokens.
function Commands.tokenize(segment: string): ({ string }?, string?)
	if #segment > Commands.INPUT_MAX then
		return nil, "command is too long"
	end
	local tokens: { string } = {}
	local i = 1
	local n = #segment
	while i <= n do
		local char = string.sub(segment, i, i)
		if char == " " or char == "\t" or char == "\n" or char == "\r" then
			i += 1
		elseif char == '"' or char == "'" then
			local quote = char
			local buffer: { string } = {}
			local closed = false
			i += 1
			while i <= n do
				local current = string.sub(segment, i, i)
				if current == "\\" and quote == '"' then
					local nextChar = string.sub(segment, i + 1, i + 1)
					if nextChar == '"' or nextChar == "\\" then
						table.insert(buffer, nextChar)
						i += 2
					elseif nextChar == "n" then
						table.insert(buffer, "\n")
						i += 2
					elseif nextChar == "t" then
						table.insert(buffer, "\t")
						i += 2
					else
						table.insert(buffer, current)
						i += 1
					end
				elseif current == quote then
					closed = true
					i += 1
					break
				else
					table.insert(buffer, current)
					i += 1
				end
			end
			if not closed then
				return nil, "unterminated quote"
			end
			table.insert(tokens, table.concat(buffer))
		else
			local start = i
			while i <= n do
				local current = string.sub(segment, i, i)
				if current == " " or current == "\t" or current == "\n" or current == "\r" then
					break
				end
				i += 1
			end
			table.insert(tokens, string.sub(segment, start, i - 1))
		end
		if #tokens > Commands.TOKEN_MAX then
			return nil, string.format("too many arguments (max %d)", Commands.TOKEN_MAX)
		end
	end
	return tokens, nil
end

function Commands.resolve(name: string): any?
	local key = Commands.aliases[lower(name)]
	if key then
		return Commands.registry[key]
	end
	return nil
end

local NAME_PATTERN = "^[%a][%w_%-]*$"

function Commands.register(def: any): boolean
	if type(def) ~= "table" or type(def.name) ~= "string" or type(def.run) ~= "function" then
		warn("[ModMenu] Commands.register: def needs a string name and a run function")
		return false
	end
	local name = lower(def.name)
	if not string.match(name, NAME_PATTERN) then
		warn("[ModMenu] Commands.register: invalid name " .. tostring(def.name))
		return false
	end
	if Commands.registry[name] then
		warn("[ModMenu] Commands.register: duplicate command " .. name)
		return false
	end
	def.name = name
	def.aliases = def.aliases or {}
	def.group = def.group or "General"
	def.description = def.description or ""
	def.usage = def.usage or name
	Commands.registry[name] = def
	Commands.aliases[name] = name
	table.insert(Commands.order, def)
	for _, alias in def.aliases do
		local key = lower(alias)
		if Commands.aliases[key] then
			warn(string.format("[ModMenu] Commands.register: alias %q for %q already taken", key, name))
		else
			Commands.aliases[key] = name
		end
	end
	return true
end

function Commands.alias(name: string, alias: string): boolean
	local def = Commands.resolve(name)
	if not def then
		return false
	end
	local key = lower(alias)
	if Commands.aliases[key] then
		return false
	end
	Commands.aliases[key] = def.name
	table.insert(def.aliases, key)
	return true
end

-- ---------------------------------------------------------------------------
-- Argument handling
-- ---------------------------------------------------------------------------

local BOOLEAN_WORDS: { [string]: boolean } = {
	on = true,
	["true"] = true,
	yes = true,
	enable = true,
	enabled = true,
	["1"] = true,
	off = false,
	["false"] = false,
	no = false,
	disable = false,
	disabled = false,
	["0"] = false,
}

local function parseBoolean(raw: string): boolean?
	local value = BOOLEAN_WORDS[lower(raw)]
	return value
end
Commands.parseBoolean = parseBoolean

local function parseNumber(raw: string, spec: any): (number?, string?)
	local value = tonumber(raw)
	if not isFinite(value) then
		return nil, string.format("%s must be a number", spec.name)
	end
	if type(spec.min) == "number" and value < spec.min then
		return nil, string.format("%s must be >= %g", spec.name, spec.min)
	end
	if type(spec.max) == "number" and value > spec.max then
		return nil, string.format("%s must be <= %g", spec.name, spec.max)
	end
	return value, nil
end

-- Returns ctx.args (name -> value) and ctx.argv (ordered list), or error text.
local function validateArgs(def: any, tokens: { string }, first: number): (any?, string?)
	local args: { [string]: any } = {}
	local argv: { any } = {}
	local specs = def.args or {}
	local index = first
	for _, spec in specs do
		local raw: string? = nil
		if spec.type == "rest" then
			if index <= #tokens then
				local parts: { string } = {}
				for i = index, #tokens do
					table.insert(parts, tokens[i])
				end
				raw = table.concat(parts, " ")
				index = #tokens + 1
			end
		elseif index <= #tokens then
			raw = tokens[index]
			index += 1
		end

		if raw == nil then
			if spec.required then
				return nil, string.format("missing argument <%s>", spec.name)
			end
			if spec.default ~= nil then
				args[spec.name] = spec.default
				table.insert(argv, spec.default)
			end
		else
			local value: any = raw
			local err: string? = nil
			if spec.type == "boolean" then
				local parsed = parseBoolean(raw)
				if parsed == nil then
					err = string.format("%s must be on/off", spec.name)
				else
					value = parsed
				end
			elseif spec.type == "number" then
				local parsed: number?
				parsed, err = parseNumber(raw, spec)
				value = parsed
			elseif spec.type == "choice" then
				local allowed = false
				for _, choice in spec.choices or {} do
					if lower(choice) == lower(raw) then
						value = choice
						allowed = true
						break
					end
				end
				if not allowed then
					err = string.format("%s must be one of: %s", spec.name, table.concat(spec.choices or {}, ", "))
				end
			elseif spec.type == "key" then
				value = raw
			else
				if raw == "" and spec.required then
					err = string.format("%s cannot be empty", spec.name)
				end
				value = raw
			end
			if err then
				return nil, err
			end
			args[spec.name] = value
			table.insert(argv, value)
		end
	end

	if index <= #tokens and not def.allowExtra then
		return nil, string.format("too many arguments (usage: %s)", def.usage)
	end
	return { args = args, argv = argv }, nil
end

-- ---------------------------------------------------------------------------
-- History
-- ---------------------------------------------------------------------------

function Commands.pushHistory(line: string)
	local value = trim(line)
	if value == "" then
		return
	end
	if history[1] == value then
		return
	end
	table.insert(history, 1, value)
	while #history > Commands.HISTORY_MAX do
		table.remove(history)
	end
	if ModMenu.Config and type(ModMenu.Config.save) == "function" then
		pcall(ModMenu.Config.save)
	end
end

function Commands.clearHistory()
	table.clear(history)
end

-- ---------------------------------------------------------------------------
-- Execution
-- ---------------------------------------------------------------------------

local function formatError(def: any, message: string): string
	return string.format("%s\nusage: %s", message, def.usage)
end

local function runSegment(segment: string, opts: any): (boolean, string)
	local tokens, tokenError = Commands.tokenize(segment)
	if not tokens then
		return false, "Error: " .. tostring(tokenError)
	end
	if #tokens == 0 then
		return true, ""
	end

	local name = lower(tokens[1])
	if string.sub(name, 1, 1) == ";" then
		return false, "The ';' prefix is reserved for Reviz/ShatterVast. Type commands without a prefix."
	end
	local def = Commands.resolve(name)
	if not def then
		local suggestions = Commands.suggest(name, 1)
		if #suggestions > 0 then
			return false, string.format("Unknown command: %s\nDid you mean: %s", tokens[1], suggestions[1].def.name)
		end
		return false, string.format("Unknown command: %s (try 'cmds')", tokens[1])
	end

	local validated, argError = validateArgs(def, tokens, 2)
	if not validated then
		return false, formatError(def, "Error: " .. tostring(argError))
	end

	local ctx = {
		name = def.name,
		command = def,
		args = validated.args,
		argv = validated.argv,
		tokens = if def.allowExtra then { table.unpack(tokens, 2) } else validated.argv,
		raw = segment,
		options = opts or {},
	}
	local ok, first, second = pcall(def.run, ctx)
	if not ok then
		return false, string.format("Error in %s: %s", def.name, tostring(first))
	end
	if first == false then
		return false, tostring(second or "command failed")
	end
	if type(first) == "string" then
		return true, first
	end
	if type(second) == "string" then
		return true, second
	end
	if first == nil or first == true then
		return true, ""
	end
	return true, tostring(first)
end

-- Run a full command line (one or more `&&`-chained segments). Returns
-- (ok, output) where output is the joined text of every segment. All segments
-- run even when one fails so a chain reports every problem at once.
function Commands.run(input: string, opts: any?): (boolean, string)
	if type(input) ~= "string" then
		return false, "Error: command must be text"
	end
	local options = opts or {}
	local segments, chainError = Commands.splitChain(input)
	if not segments then
		return false, "Error: " .. tostring(chainError)
	end

	-- Record BEFORE running. pushHistory() persists the config, and a command
	-- like `wipe` deletes that file: recording afterwards would immediately
	-- recreate it from the palette. Pre-execution recording keeps history and
	-- leaves wipe's deletion authoritative.
	if options.record ~= false then
		Commands.pushHistory(input)
	end

	local ok = true
	local outputs: { string } = {}
	for _, segment in segments do
		local segmentOk, output = runSegment(segment, options)
		if not segmentOk then
			ok = false
		end
		if output ~= "" then
			table.insert(outputs, output)
		end
	end
	return ok, table.concat(outputs, "\n")
end

-- Run without touching history (used by keybinds so held keys do not flood it).
function Commands.execute(input: string): (boolean, string)
	return Commands.run(input, { record = false })
end

-- ---------------------------------------------------------------------------
-- Discovery / help
-- ---------------------------------------------------------------------------

function Commands.list(): { any }
	local copy = table.clone(Commands.order)
	table.sort(copy, function(a, b)
		return a.name < b.name
	end)
	return copy
end

local function startsWith(value: string, prefix: string): boolean
	return string.sub(value, 1, #prefix) == prefix
end

function Commands.suggest(prefix: string, limit: number?): { any }
	local query = lower(trim(prefix))
	local results: { any } = {}
	for _, def in Commands.order do
		local best: number? = nil
		local names: { string } = { def.name }
		for _, alias in def.aliases do
			table.insert(names, alias)
		end
		for _, name in names do
			local candidate = lower(name)
			if query == "" or candidate == query then
				best = 0
			elseif startsWith(candidate, query) then
				best = if best == nil then 1 else math.min(best, 1)
			elseif string.find(candidate, query, 1, true) then
				best = if best == nil then 2 else math.min(best, 2)
			end
		end
		if best ~= nil then
			table.insert(results, { def = def, score = best })
		end
	end
	table.sort(results, function(a, b)
		if a.score ~= b.score then
			return a.score < b.score
		end
		return a.def.name < b.def.name
	end)
	local max = limit or 8
	local limited: { any } = {}
	for i = 1, math.min(max, #results) do
		limited[i] = results[i]
	end
	return limited
end

function Commands.formatDef(def: any): string
	local lines: { string } = {}
	local aliasText = if #def.aliases > 0 then "  (aliases: " .. table.concat(def.aliases, ", ") .. ")" else ""
	table.insert(lines, def.name .. aliasText)
	table.insert(lines, "  " .. (def.description ~= "" and def.description or "No description."))
	table.insert(lines, "  usage: " .. def.usage)
	return table.concat(lines, "\n")
end

function Commands.help(name: string?): (boolean, string)
	if name and trim(name) ~= "" then
		local def = Commands.resolve(trim(name))
		if not def then
			return false, string.format("Unknown command: %s", name)
		end
		return true, Commands.formatDef(def)
	end
	local groups: { [string]: { any } } = {}
	local groupOrder: { string } = {}
	for _, def in Commands.list() do
		if not groups[def.group] then
			groups[def.group] = {}
			table.insert(groupOrder, def.group)
		end
		table.insert(groups[def.group], def)
	end
	table.sort(groupOrder)
	local lines: { string } = {}
	table.insert(lines, string.format("%d commands. Type 'help <command>' or 'cmds'.", #Commands.order))
	for _, group in groupOrder do
		table.insert(lines, "")
		table.insert(lines, "[" .. group .. "]")
		for _, def in groups[group] do
			local aliasText = if #def.aliases > 0 then " (" .. table.concat(def.aliases, ", ") .. ")" else ""
			table.insert(lines, string.format("  %s%s - %s", def.name, aliasText, def.description))
		end
	end
	return true, table.concat(lines, "\n")
end
end

-- ===== src\core\keybinds.lua =====
do
--!strict
-- core/keybinds.luau
-- Persistent single-key command bindings.
--
-- Bindings live in State.keybinds (key name -> command line) so Config saves
-- them and Wipe clears them. Key names are normalised to Enum.KeyCode names
-- ("f" -> "F", "rshift" -> "RightShift"). Dispatch goes through the command
-- registry - never through loadstring - and is skipped while the user is
-- typing in any TextBox, while the palette is open, or when the game already
-- consumed the input (gameProcessed).
--
-- Re-execution safety: start() clears the previous run's "keybinds" connection
-- bucket before connecting, and Config is the only writer of the map.

ModMenu = ModMenu or {}
ModMenu.Keybinds = {}

local Keybinds = ModMenu.Keybinds
local State = ModMenu.State

Keybinds.MAX = 64

local KEY_ALIASES: { [string]: string } = {
	lshift = "LeftShift",
	rshift = "RightShift",
	lctrl = "LeftControl",
	rctrl = "RightControl",
	ctrl = "LeftControl",
	control = "LeftControl",
	lalt = "LeftAlt",
	ralt = "RightAlt",
	alt = "LeftAlt",
	space = "Space",
	spacebar = "Space",
	enter = "Return",
	esc = "Escape",
	del = "Delete",
	ins = "Insert",
	pgup = "PageUp",
	pgdn = "PageDown",
	up = "Up",
	down = "Down",
	left = "Left",
	right = "Right",
	backspace = "Backspace",
	tab = "Tab",
}

function Keybinds.normalizeKey(name: string): string?
	if type(name) ~= "string" then
		return nil
	end
	local compact = string.gsub(name, "%s+", "")
	if compact == "" then
		return nil
	end
	local alias = KEY_ALIASES[string.lower(compact)]
	if alias then
		return alias
	end
	if Enum and Enum.KeyCode then
		local ok, direct = pcall(function()
			return Enum.KeyCode[compact]
		end)
		if ok and direct then
			return direct.Name
		end
		for _, item in Enum.KeyCode:GetEnumItems() do
			if string.lower(item.Name) == string.lower(compact) then
				return item.Name
			end
		end
	end
	return nil
end

-- Keys the menu owns. Binding them would make the menu/palette unusable.
function Keybinds.reservedKeys(): { [string]: string }
	local reserved: { [string]: string } = {
		Escape = "closes the menu/palette",
		Tab = "palette autocomplete",
		Return = "palette run",
		KeypadEnter = "palette run",
	}
	local openKey = State.settings.openKey
	local openName = if typeof(openKey) == "EnumItem" then openKey.Name else tostring(openKey)
	reserved[openName] = "opens/closes the menu"
	return reserved
end

function Keybinds.isReserved(keyName: string): (boolean, string?)
	local reserved = Keybinds.reservedKeys()
	local reason = reserved[keyName]
	if reason then
		return true, reason
	end
	return false, nil
end

local function firstToken(command: string): string
	local match = string.match(command, "^%s*(%S+)")
	return match and string.lower(match) or ""
end

local function validCommand(command: string): boolean
	if type(ModMenu.Commands) ~= "table" then
		return true -- registry not loaded yet (restore happens later)
	end
	return ModMenu.Commands.resolve(firstToken(command)) ~= nil
end

local function persist()
	if ModMenu.Config and type(ModMenu.Config.save) == "function" then
		pcall(ModMenu.Config.save)
	end
end

local function alsoBoundTo(key: string, command: string): string?
	local commandText = string.lower((string.gsub(command, "^%s+", "")))
	for otherKey, otherCommand in State.keybinds do
		if otherKey ~= key and string.lower((string.gsub(otherCommand, "^%s+", ""))) == commandText then
			return otherKey
		end
	end
	return nil
end

-- Bind `key` to `command`. Replaces an existing binding on the same key and
-- reports it. Returns (ok, message).
function Keybinds.bind(key: string, command: string, opts: any?): (boolean, string)
	local options = opts or {}
	local normalized = Keybinds.normalizeKey(key)
	if not normalized then
		return false, string.format("Unknown key: %s", tostring(key))
	end
	local reserved, reason = Keybinds.isReserved(normalized)
	if reserved then
		return false, string.format("%s is reserved (%s)", normalized, reason or "menu key")
	end
	local trimmed = string.match(command or "", "^%s*(.-)%s*$") or ""
	if trimmed == "" then
		return false, "No command given. Usage: bind <key> <command>"
	end
	if #trimmed > 200 then
		return false, "Command is too long (max 200 characters)"
	end
	if not validCommand(trimmed) then
		return false, string.format("Unknown command: %s", firstToken(trimmed))
	end

	local previous = State.keybinds[normalized]
	if previous == nil then
		local count = 0
		for _ in State.keybinds do
			count += 1
		end
		if count >= Keybinds.MAX then
			return false, string.format("Too many keybinds (max %d)", Keybinds.MAX)
		end
	end

	State.keybinds[normalized] = trimmed
	if options.save ~= false then
		persist()
	end
	if previous and previous ~= trimmed then
		return true, string.format("%s rebound: %s -> %s", normalized, previous, trimmed)
	end
	local duplicate = alsoBoundTo(normalized, trimmed)
	if duplicate then
		return true, string.format("%s -> %s (also bound to %s)", normalized, trimmed, duplicate)
	end
	return true, string.format("%s -> %s", normalized, trimmed)
end

function Keybinds.unbind(key: string, opts: any?): (boolean, string)
	local options = opts or {}
	local normalized = Keybinds.normalizeKey(key)
	if not normalized then
		return false, string.format("Unknown key: %s", tostring(key))
	end
	local previous = State.keybinds[normalized]
	if not previous then
		return false, string.format("%s is not bound", normalized)
	end
	State.keybinds[normalized] = nil
	if options.save ~= false then
		persist()
	end
	return true, string.format("Unbound %s (%s)", normalized, previous)
end

function Keybinds.list(): { any }
	local keys: { string } = {}
	for key in State.keybinds do
		table.insert(keys, key)
	end
	table.sort(keys)
	local out: { any } = {}
	for _, key in keys do
		table.insert(out, { key = key, command = State.keybinds[key] })
	end
	return out
end

function Keybinds.format(): string
	local entries = Keybinds.list()
	if #entries == 0 then
		return "No keybinds. Use: bind <key> <command>"
	end
	local lines: { string } = { string.format("%d keybind(s):", #entries) }
	for _, entry in entries do
		table.insert(lines, string.format("  %s -> %s", entry.key, entry.command))
	end
	return table.concat(lines, "\n")
end

-- Run the command bound to a key (case-insensitive). Safe to call directly.
function Keybinds.dispatch(keyName: string): (boolean, string)
	local normalized = Keybinds.normalizeKey(keyName)
	if not normalized then
		return false, string.format("Unknown key: %s", tostring(keyName))
	end
	local command = State.keybinds[normalized]
	if not command then
		return false, string.format("%s is not bound", normalized)
	end
	if type(ModMenu.Commands) ~= "table" then
		return false, "Command registry is not loaded"
	end
	return ModMenu.Commands.run(command, { record = false })
end

-- Drop entries that no longer name a real key/command (after a rename or a
-- config edited by hand). Called once after every command is registered.
-- Normalising can map several stored keys onto one ("f"/"F", "ctrl"/"LeftControl"):
-- the canonical spelling wins, otherwise the lexicographically first key wins,
-- and the loser is dropped with a warning instead of silently overwriting it.
function Keybinds.restore(): number
	local remove: { string } = {}
	local groups: { [string]: { { key: string, command: string } } } = {}
	for key, command in State.keybinds do
		local normalized = Keybinds.normalizeKey(key)
		local reserved = normalized ~= nil and Keybinds.isReserved(normalized)
		if not normalized or reserved or not validCommand(command) then
			table.insert(remove, key)
		else
			local group = groups[normalized]
			if not group then
				group = {}
				groups[normalized] = group
			end
			table.insert(group, { key = key, command = command })
		end
	end

	local removed = #remove
	for _, key in remove do
		State.keybinds[key] = nil
	end

	local renamed = 0
	for normalized, entries in groups do
		table.sort(entries, function(a, b)
			-- Exact canonical spelling first, then alphabetical for stability.
			if (a.key == normalized) ~= (b.key == normalized) then
				return a.key == normalized
			end
			return a.key < b.key
		end)
		local winner = entries[1]
		for index = 2, #entries do
			removed += 1
			warn(string.format(
				"[ModMenu] keybinds: %q collides with %q after normalising to %s; dropped",
				entries[index].key,
				winner.key,
				normalized
			))
		end
		-- Clear every spelling in this group, then write the single winner.
		for _, entry in entries do
			State.keybinds[entry.key] = nil
		end
		if winner.key ~= normalized then
			renamed += 1
		end
		State.keybinds[normalized] = winner.command
	end

	if removed > 0 then
		warn(string.format("[ModMenu] keybinds: dropped %d invalid or colliding binding(s)", removed))
	end
	if removed > 0 or renamed > 0 then
		persist()
	end
	return removed
end

-- Attach the global input listener. Re-running the menu starts by dropping the
-- previous listener (State.clearConnections) so keys never fire twice.
function Keybinds.start()
	local services = ModMenu.Services
	local UIS = services and services.UserInputService
	if not UIS then
		return false
	end
	ModMenu.State.clearConnections("keybinds")
	local connection = UIS.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if UIS:GetFocusedTextBox() then
			return
		end
		if ModMenu.Palette and ModMenu.Palette.Open then
			return
		end
		local keyCode = input.KeyCode
		if not keyCode or keyCode == Enum.KeyCode.Unknown then
			return
		end
		local command = State.keybinds[keyCode.Name]
		if not command then
			return
		end
		-- Keys the menu owns (open key, Escape/Tab/Enter) must never dispatch.
		if Keybinds.isReserved(keyCode.Name) then
			return
		end
		local ok, output = Keybinds.dispatch(keyCode.Name)
		if not ok and type(ModMenu.Notify) == "function" then
			pcall(ModMenu.Notify, "Keybind", string.format("%s: %s", keyCode.Name, tostring(output)), 4)
		end
	end)
	table.insert(ModMenu.State.getConnections("keybinds"), connection)
	return true
end
end

-- ===== src\ui\theme.lua =====
do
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
end

-- ===== src\ui\components.lua =====
do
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
end

-- ===== src\ui\menu.lua =====
do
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
end

-- ===== src\ui\palette.lua =====
do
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
end

-- ===== src\features\movement.lua =====
do
--!strict
-- features/movement.luau
local S = ModMenu.Services
local RunService = S.RunService
local UserInputService = S.UserInputService
local Workspace = S.Workspace

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Movement = {}

local function char()
	local lp = S.Players.LocalPlayer
	return lp and lp.Character
end
local function hum(): Humanoid?
	local c = char()
	if c then return c:FindFirstChildOfClass("Humanoid") end
	return nil
end
local function root(): BasePart?
	local c = char()
	if c then return c:FindFirstChild("HumanoidRootPart") :: BasePart? end
	return nil
end

-- Open the protection bypass window (when the Protection module is loaded)
-- so the menu's own teleports are never reverted by anti-teleport.
local function tpBypass(seconds: number?)
	local prot = ModMenu.Features and ModMenu.Features.Protection
	if prot and prot.bypass then
		pcall(prot.bypass, seconds)
	end
end

ModMenu.Features.Movement.setWalkSpeed = function(value: number)
	local h = hum()
	if h then
		if ModMenu.State.originalWalkSpeed == nil then
			ModMenu.State.originalWalkSpeed = h.WalkSpeed
		end
		h.WalkSpeed = value
	end
end

ModMenu.Features.Movement.setJumpPower = function(value: number)
	local h = hum()
	if h then
		if ModMenu.State.originalJumpPower == nil then
			ModMenu.State.originalJumpPower = h.JumpPower
			ModMenu.State.originalUseJumpPower = h.UseJumpPower
		end
		-- Games on the newer JumpHeight mode ignore JumpPower entirely; force
		-- power mode on so the slider actually changes jump height.
		h.UseJumpPower = true
		h.JumpPower = value
	end
end

ModMenu.Features.Movement.setGravity = function(value: number)
	if ModMenu.State.originalGravity == nil then
		ModMenu.State.originalGravity = Workspace.Gravity
	end
	Workspace.Gravity = value
end

-- ---------------------------------------------------------------------------
-- Fly
--
-- Camera-relative WASD, Space/Shift for altitude. Prefers the modern
-- LinearVelocity constraint (with an Attachment) and falls back to the
-- classic BodyVelocity when the constraint is unavailable. The target
-- velocity is exp-smoothed toward the input direction each frame, so
-- starts/stops/direction changes glide instead of snapping, and stays
-- framerate-independent. Both mover and attachment are destroyed on toggle
-- off and recreated on a fresh character after respawn.
-- ---------------------------------------------------------------------------

local FLY_SMOOTHING = 9 -- per-second lerp rate; higher = snappier
local FLY_MOVER_NAME = "ModMenuFlyVelocity"
local FLY_ATTACH_NAME = "ModMenuFlyAttach"
local FLOAT_MOVER_NAME = "ModMenuFloat"

-- Destroy every mover/attachment we own (idempotent). Iterating all children
-- matters: a previous double-enable could leave several same-named movers, and
-- a single FindFirstChild would strand the rest forever.
local function destroyOwnedNamed(r: Instance?, names: { string })
	if not r then return end
	local ok, descendants = pcall(function() return r:GetDescendants() end)
	if not ok then return end
	for _, child in descendants do
		for _, name in names do
			if child.Name == name then
				pcall(function() child:Destroy() end)
				break
			end
		end
	end
end

local function destroyFlyMover(r: Instance?)
	destroyOwnedNamed(r, { FLY_MOVER_NAME, FLY_ATTACH_NAME })
end

local function destroyFloatMover(r: Instance?)
	destroyOwnedNamed(r, { FLOAT_MOVER_NAME })
end

local function makeFlyMover(r: BasePart): (any, Attachment?)
	-- Never stack a second mover on the same root.
	destroyFlyMover(r)
	local ok, mover, attachment = pcall(function(): (LinearVelocity, Attachment)
		local att = Instance.new("Attachment")
		att.Name = FLY_ATTACH_NAME
		att.Parent = r
		local lv = Instance.new("LinearVelocity")
		lv.Name = FLY_MOVER_NAME
		lv.Attachment0 = att
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.ForceLimitsEnabled = true
		lv.MaxForce = 1e6
		lv.VectorVelocity = Vector3.zero
		lv.Parent = r
		return lv, att
	end)
	if ok and mover and attachment then
		return mover, attachment
	end
	-- Fallback: classic BodyVelocity mover.
	local bv = Instance.new("BodyVelocity")
	bv.Name = FLY_MOVER_NAME
	bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
	bv.Velocity = Vector3.zero
	bv.Parent = r
	return bv, nil
end

ModMenu.Features.Movement.fly = function(enabled: boolean)
	local id = "movement.fly"
	ModMenu.State.clearConnections(id)
	if not enabled then
		destroyFlyMover(root())
		local h = hum()
		if h then
			h:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
		return
	end

	-- Clear anything a previous enable (or a crashed run) left on this root
	-- before constructing exactly one mover.
	destroyFlyMover(root())
	local mover: any = nil
	local attachment: Attachment? = nil
	local r0 = root()
	if r0 then
		mover, attachment = makeFlyMover(r0)
	end
	local current = Vector3.zero

	local conn = RunService.RenderStepped:Connect(function(dt: number)
		local r2 = root()
		local h2 = hum()
		if not r2 or not h2 then return end
		-- The old character (with its mover + attachment) is destroyed on
		-- respawn, so recreate them on the new root. Re-parenting a destroyed
		-- instance errors every frame and kills Fly until it is toggled off/on.
		-- A LinearVelocity whose Attachment0 died moves nothing, so validate
		-- the attachment too instead of trusting Parent alone.
		local attachmentValid = true
		if mover and mover:IsA("LinearVelocity") then
			attachmentValid = attachment ~= nil and attachment.Parent == r2
		end
		if not mover or mover.Parent == nil or mover.Parent ~= r2 or not attachmentValid then
			destroyFlyMover(r2)
			mover, attachment = makeFlyMover(r2)
		end
		local cam = S.Workspace.CurrentCamera
		if not cam or not mover then return end
		local direction = Vector3.zero
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then direction += cam.CFrame.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then direction -= cam.CFrame.LookVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then direction -= cam.CFrame.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then direction += cam.CFrame.RightVector end
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then direction += Vector3.yAxis end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then direction -= Vector3.yAxis end
		local speed = ModMenu.State.numbers["movement.flySpeed"] or 60
		local target = if direction.Magnitude > 0 then direction.Unit * speed else Vector3.zero
		-- Exp-decay lerp: framerate independent smoothing.
		local alpha = 1 - math.exp(-FLY_SMOOTHING * dt)
		current = current:Lerp(target, alpha)
		if mover:IsA("LinearVelocity") then
			mover.VectorVelocity = current
		else
			mover.Velocity = current
		end
		h2:ChangeState(Enum.HumanoidStateType.Physics)
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Movement.noclip = function(enabled: boolean)
	local id = "movement.noclip"
	ModMenu.State.clearConnections(id)
	ModMenu.State.noclipOriginal = ModMenu.State.noclipOriginal or {}
	if not enabled then
		-- Restore the original CanCollide of every part we changed (not a blanket
		-- `true`, which would wrongly collide HumanoidRootPart/accessories).
		for part, original in ModMenu.State.noclipOriginal do
			if part and part.Parent then
				part.CanCollide = original
			end
		end
		table.clear(ModMenu.State.noclipOriginal)
		return
	end
	local function applyNoclip()
		local c = char()
		if not c then return end
		for _, part in c:GetDescendants() do
			if part:IsA("BasePart") then
				if ModMenu.State.noclipOriginal[part] == nil then
					ModMenu.State.noclipOriginal[part] = part.CanCollide
				end
				part.CanCollide = false
			end
		end
	end
	applyNoclip()
	local conn = RunService.Stepped:Connect(applyNoclip)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Movement.float = function(enabled: boolean)
	local id = "movement.float"
	ModMenu.State.clearConnections(id)
	if not enabled then
		destroyFloatMover(root())
		local h = hum()
		if h then
			h:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
		return
	end
	local function makeFloatMover(r: BasePart): BodyPosition
		-- Idempotent: remove every same-named mover on this root first.
		destroyFloatMover(r)
		local bp = Instance.new("BodyPosition")
		bp.Name = FLOAT_MOVER_NAME
		bp.MaxForce = Vector3.new(0, 1e5, 0)
		bp.Position = r.Position
		bp.Parent = r
		return bp
	end

	destroyFloatMover(root())
	local bodyPosition: BodyPosition? = nil
	local r0 = root()
	if r0 then bodyPosition = makeFloatMover(r0) end

	local conn = RunService.RenderStepped:Connect(function()
		local r2 = root()
		if not r2 then return end
		-- The BodyPosition is destroyed with the old character on respawn;
		-- recreate it on the new root rather than re-parenting a dead instance.
		if not bodyPosition or not bodyPosition.Parent or bodyPosition.Parent ~= r2 then
			bodyPosition = makeFloatMover(r2)
		end
		bodyPosition.Position = Vector3.new(r2.Position.X, bodyPosition.Position.Y, r2.Position.Z)
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Movement.getWaypoints = function()
	return ModMenu.State.waypoints
end

ModMenu.Features.Movement.saveWaypoint = function(name: string?)
	local r = root()
	if not r then return end
	name = name or ("WP " .. tostring(#ModMenu.State.waypoints + 1))
	table.insert(ModMenu.State.waypoints, { name = name, position = r.Position })
	pcall(ModMenu.Config.save)
	ModMenu.Notify("Waypoint", "Saved: " .. name)
end

ModMenu.Features.Movement.teleportWaypoint = function(index: number)
	local wp = ModMenu.State.waypoints[index]
	local r = root()
	if wp and r then
		tpBypass(1)
		r.CFrame = CFrame.new(wp.position)
	end
end

ModMenu.Features.Movement.setHipHeight = function(value: number)
	local h = hum()
	if h then
		if ModMenu.State.originalHipHeight == nil then
			ModMenu.State.originalHipHeight = h.HipHeight
		end
		h.HipHeight = value
	end
end

ModMenu.Features.Movement.clickTeleport = function(enabled: boolean)
	local id = "utility.clickTP" -- match the UI toggle id in init.luau
	ModMenu.State.clearConnections(id)
	if not enabled then return end
	local lp = S.Players.LocalPlayer
	if not lp then return end
	local mouse = lp:GetMouse()
	-- Use UserInputService (not mouse.Button1Down) so a click already consumed by
	-- the menu/GUI reports gameProcessed and is ignored. Otherwise clicking any
	-- menu button teleported you to the world behind the window.
	local conn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		local r = root()
		if not r then return end
		local target = mouse.Hit
		if target then
			tpBypass(0.5)
			r.CFrame = target * CFrame.new(0, 3, 0)
		end
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Movement.savePosition = function(name: string?)
	local r = root()
	if not r then return end
	name = name or "Saved Position"
	ModMenu.State.savedPosition = r.Position
	ModMenu.State.savedPositionName = name
	pcall(ModMenu.Config.save)
	ModMenu.Notify("Position", "Saved: " .. name)
end

ModMenu.Features.Movement.loadPosition = function()
	local r = root()
	if r and ModMenu.State.savedPosition then
		tpBypass(1)
		r.CFrame = CFrame.new(ModMenu.State.savedPosition)
	end
end

-- Push a value back into a slider's UI without marking it as "touched" (so a
-- respawn/load does not re-fire it). Sliders register their setter in UI.sliderSet.
local function setSliderValue(id: string, value: number)
	local setter = ModMenu.UI and ModMenu.UI.sliderSet and ModMenu.UI.sliderSet[id]
	if setter then
		pcall(setter, value)
	end
end

ModMenu.Features.Movement.resetMovement = function()
	local h = hum()
	-- With no snapshot, the current value IS the game's original: never force
	-- hard-coded defaults onto a game that uses different base stats.
	local walk = ModMenu.State.originalWalkSpeed or (h and h.WalkSpeed) or 16
	local jump = ModMenu.State.originalJumpPower or (h and h.JumpPower) or 50
	local hip = ModMenu.State.originalHipHeight or (h and h.HipHeight) or 0
	local gravity = ModMenu.State.originalGravity or Workspace.Gravity
	if h then
		h.WalkSpeed = walk
		h.JumpPower = jump
		if ModMenu.State.originalUseJumpPower ~= nil then
			h.UseJumpPower = ModMenu.State.originalUseJumpPower
		end
		h.HipHeight = hip
	end
	-- Forget custom slider values so a respawn does not re-apply them.
	ModMenu.State.touched["player.walkspeed"] = nil
	ModMenu.State.touched["player.jumppower"] = nil
	ModMenu.State.touched["player.gravity"] = nil
	ModMenu.State.touched["character.hipHeight"] = nil
	Workspace.Gravity = gravity
	-- The snapshots were just consumed; the next change records the restored
	-- (real game) values again instead of the menu-modified ones.
	ModMenu.State.originalWalkSpeed = nil
	ModMenu.State.originalJumpPower = nil
	ModMenu.State.originalUseJumpPower = nil
	ModMenu.State.originalHipHeight = nil
	ModMenu.State.originalGravity = nil
	-- Keep the sliders showing the values we just restored.
	setSliderValue("player.walkspeed", walk)
	setSliderValue("player.jumppower", jump)
	setSliderValue("character.hipHeight", hip)
	setSliderValue("player.gravity", gravity)
end

-- Re-execution restoration: compat.luau calls this BEFORE State is replaced.
-- Slider values are not toggles, so the toggle-off loop alone cannot undo them.
ModMenu.Features.Movement.restoreOriginals = function()
	local h = hum()
	if h then
		pcall(function()
			if ModMenu.State.originalWalkSpeed ~= nil then
				h.WalkSpeed = ModMenu.State.originalWalkSpeed
			end
			if ModMenu.State.originalJumpPower ~= nil then
				if ModMenu.State.originalUseJumpPower ~= nil then
					h.UseJumpPower = ModMenu.State.originalUseJumpPower
				end
				h.JumpPower = ModMenu.State.originalJumpPower
			end
			if ModMenu.State.originalHipHeight ~= nil then
				h.HipHeight = ModMenu.State.originalHipHeight
			end
		end)
	end
	if ModMenu.State.originalGravity ~= nil then
		pcall(function()
			Workspace.Gravity = ModMenu.State.originalGravity
		end)
	end
	ModMenu.State.originalWalkSpeed = nil
	ModMenu.State.originalJumpPower = nil
	ModMenu.State.originalUseJumpPower = nil
	ModMenu.State.originalHipHeight = nil
	ModMenu.State.originalGravity = nil
end

-- Re-apply the movement-stat sliders the user actually changed after a respawn.
-- The game resets WalkSpeed/JumpPower/HipHeight on the new Humanoid, so without
-- this the sliders would show their value while the stats silently reverted.
table.insert(ModMenu.State.getConnections("movement.respawn"), S.Players.LocalPlayer.CharacterAdded:Connect(function(character: Model)
	local h = character:WaitForChild("Humanoid", 5)
	if not h or not h:IsA("Humanoid") then return end
	if ModMenu.State.touched["player.walkspeed"] then
		h.WalkSpeed = ModMenu.State.numbers["player.walkspeed"] or 16
	end
	if ModMenu.State.touched["player.jumppower"] then
		h.UseJumpPower = true
		h.JumpPower = ModMenu.State.numbers["player.jumppower"] or 50
	end
	if ModMenu.State.touched["character.hipHeight"] then
		h.HipHeight = ModMenu.State.numbers["character.hipHeight"] or 2
	end
end))
end

-- ===== src\features\visual.lua =====
do
--!strict
-- features/visual.luau
local S = ModMenu.Services
local Lighting = S.Lighting
local RunService = S.RunService
local Players = S.Players
local PlayerUtil = ModMenu.Players

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Visual = {}

-- Snapshot the Lighting properties we may change once, so disabling restores
-- the game's own values instead of hard-coded guesses.
local function lightingOriginal()
	if not ModMenu.State.lightingOriginal then
		ModMenu.State.lightingOriginal = {
			Brightness = Lighting.Brightness,
			ClockTime = Lighting.ClockTime,
			GlobalShadows = Lighting.GlobalShadows,
			FogEnd = Lighting.FogEnd,
			FogStart = Lighting.FogStart,
		}
	end
	return ModMenu.State.lightingOriginal
end

-- Fullbright and Remove Fog both touch fog, so recompute the whole Lighting
-- state from the current toggles rather than each one blindly overwriting.
-- Anti-Lag (world.luau) also writes into this state so the three do not fight.
local function refreshLighting()
	local o = lightingOriginal()
	local fullbright = ModMenu.State.toggles["visual.fullbright"] == true
	local removeFog = ModMenu.State.toggles["visual.removeFog"] == true
	local antiLag = ModMenu.State.toggles["world.antiLag"] == true

	Lighting.Brightness = if fullbright then 2 else o.Brightness
	Lighting.GlobalShadows = if (fullbright or antiLag) then false else o.GlobalShadows

	if fullbright then
		Lighting.ClockTime = 14
	elseif ModMenu.State.touched["visual.clock"] then
		Lighting.ClockTime = ModMenu.State.numbers["visual.clock"]
	else
		Lighting.ClockTime = o.ClockTime
	end

	if fullbright or removeFog or antiLag then
		Lighting.FogEnd = 1e5
		Lighting.FogStart = 0
	else
		Lighting.FogEnd = o.FogEnd
		Lighting.FogStart = o.FogStart
	end
end

-- Shared so the World tab's Anti-Lag can re-derive the same state instead of
-- clobbering it, and so restoring snapshots the map's real values. Re-applying
-- the lighting on load/respawn is not needed (toggles drive it).
ModMenu.Features.Visual.refreshLighting = refreshLighting

ModMenu.Features.Visual.fullbright = function(_enabled: boolean)
	refreshLighting()
end

ModMenu.Features.Visual.removeFog = function(_enabled: boolean)
	refreshLighting()
end

ModMenu.Features.Visual.setFOV = function(value: number)
	local cam = S.Workspace.CurrentCamera -- always read the live camera; a cached one goes stale after respawn/camera swaps
	if cam then
		if ModMenu.State.originalFOV == nil then
			ModMenu.State.originalFOV = cam.FieldOfView
		end
		cam.FieldOfView = value
	end
end

-- A respawn or a game camera swap resets FieldOfView to the game default.
-- Re-apply the slider only when the user actually touched it, mirroring the
-- movement-stat respawn hook. Registered once at module load (the connection
-- id lets compat tear it down on re-execution).
local function reapplyTouchedFOV()
	if ModMenu.State.touched["visual.fov"] ~= true then
		return
	end
	local value = ModMenu.State.numbers["visual.fov"]
	if type(value) ~= "number" or value ~= value then
		return
	end
	local cam = S.Workspace.CurrentCamera
	if not cam then
		return
	end
	if ModMenu.State.originalFOV == nil then
		ModMenu.State.originalFOV = cam.FieldOfView
	end
	if cam.FieldOfView ~= value then
		pcall(function()
			cam.FieldOfView = value
		end)
	end
end
ModMenu.Features.Visual.reapplyTouchedFOV = reapplyTouchedFOV

table.insert(
	ModMenu.State.getConnections("visual.fov"),
	Players.LocalPlayer.CharacterAdded:Connect(function()
		task.defer(reapplyTouchedFOV)
	end)
)
table.insert(
	ModMenu.State.getConnections("visual.fov"),
	S.Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		task.defer(reapplyTouchedFOV)
	end)
)

ModMenu.Features.Visual.setClockTime = function(value: number)
	-- The slider already stored `value`; just re-derive the Lighting state.
	refreshLighting()
end

-- Restore the game's FOV and Lighting snapshot. Called by compat.luau before
-- State is replaced on re-execution, and by Panic/Wipe paths. Slider state and
-- widgets are synced to the restored values and the touched flags are cleared,
-- so nothing is re-applied on the next respawn.
ModMenu.Features.Visual.restoreOriginals = function()
	local cam = S.Workspace.CurrentCamera
	local originalFOV = ModMenu.State.originalFOV
	if cam and originalFOV ~= nil then
		pcall(function()
			cam.FieldOfView = originalFOV
		end)
		if type(ModMenu.State.numbers) == "table" then
			ModMenu.State.numbers["visual.fov"] = originalFOV
		end
		local setter = ModMenu.UI and ModMenu.UI.sliderSet and ModMenu.UI.sliderSet["visual.fov"]
		if setter then
			pcall(setter, originalFOV)
		end
	end
	ModMenu.State.originalFOV = nil
	local original = ModMenu.State.lightingOriginal
	if original then
		pcall(function()
			Lighting.Brightness = original.Brightness
			Lighting.ClockTime = original.ClockTime
			Lighting.GlobalShadows = original.GlobalShadows
			Lighting.FogEnd = original.FogEnd
			Lighting.FogStart = original.FogStart
		end)
		if type(ModMenu.State.numbers) == "table" then
			ModMenu.State.numbers["visual.clock"] = original.ClockTime
		end
		local setter = ModMenu.UI and ModMenu.UI.sliderSet and ModMenu.UI.sliderSet["visual.clock"]
		if setter then
			pcall(setter, original.ClockTime)
		end
	end
	ModMenu.State.lightingOriginal = nil
	if type(ModMenu.State.touched) == "table" then
		ModMenu.State.touched["visual.fov"] = nil
		ModMenu.State.touched["visual.clock"] = nil
	end
end

-- ---------------------------------------------------------------------------
-- Player ESP
--
-- One Highlight + one BillboardGui per visible player, reused across scans and
-- destroyed on toggle-off, PlayerRemoving, respawn/character replacement and
-- re-execution. The scan is a throttled Heartbeat pass (4/s), not a per-frame
-- sweep, and label text only changes when its value changes.
-- ---------------------------------------------------------------------------

local ESP_ID = "visual.esp"
local ESP_SCAN_INTERVAL = 0.25
local ESP_HIGHLIGHT_NAME = "ModMenuESP"
local ESP_LABELS_NAME = "ModMenuESPLabels"

local function espOn(): boolean
	return ModMenu.State.toggles[ESP_ID] == true
end

local function localRoot(): BasePart?
	local lp = Players.LocalPlayer
	local char = lp and lp.Character
	return if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function espShouldShow(player: Player): (boolean, Model?, BasePart?)
	local lp = Players.LocalPlayer
	if player == lp then
		return false
	end
	if ModMenu.State.toggles["visual.espTeamCheck"] == true and PlayerUtil.sameTeam(lp, player) then
		return false
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	local maxDistance = ModMenu.State.numbers["visual.espMaxDistance"] or 0
	if maxDistance > 0 then
		local mine = localRoot()
		if mine then
			local distance = PlayerUtil.distanceBetween(mine.Position, root.Position)
			if distance and distance > maxDistance then
				return false
			end
		end
	end
	return true, character, root
end

local function destroyResource(instance: Instance?)
	if instance then
		pcall(function() instance:Destroy() end)
	end
end

-- Remove anything our ESP may have left on a character (including objects from
-- an older run whose State table is gone).
local function scrubCharacter(character: Model?)
	if not character then
		return
	end
	for _, name in { ESP_HIGHLIGHT_NAME, ESP_LABELS_NAME } do
		local old = character:FindFirstChild(name, true)
		if old then
			destroyResource(old)
		end
	end
end

local function cleanupPlayer(player: Player)
	local record = ModMenu.State.espObjects[player]
	if record then
		destroyResource(record.highlight)
		destroyResource(record.billboard)
		ModMenu.State.espObjects[player] = nil
	end
	scrubCharacter(player.Character)
end

local function cleanupAllESP()
	for player in ModMenu.State.espObjects do
		local record = ModMenu.State.espObjects[player]
		if record then
			destroyResource(record.highlight)
			destroyResource(record.billboard)
		end
	end
	table.clear(ModMenu.State.espObjects)
	for _, player in Players:GetPlayers() do
		scrubCharacter(player.Character)
	end
end
ModMenu.Features.Visual.cleanupESP = cleanupAllESP

local function makeLabel(parent: Instance, order: number, yOffset: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = "Line" .. tostring(order)
	label.Size = UDim2.new(1, 0, 0, 15)
	label.Position = UDim2.new(0, 0, 0, yOffset)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(255, 248, 251)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 12
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextStrokeTransparency = 0.3
	label.Text = ""
	label.Parent = parent
	return label
end

local function createRecord(character: Model, root: BasePart): any
	local highlight = Instance.new("Highlight")
	highlight.Name = ESP_HIGHLIGHT_NAME
	highlight.Adornee = character
	highlight.Parent = character

	local billboard = Instance.new("BillboardGui")
	billboard.Name = ESP_LABELS_NAME
	billboard.Adornee = root
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.Size = UDim2.fromOffset(190, 48)
	billboard.StudsOffset = Vector3.new(0, 2.5, 0)
	billboard.Parent = root

	local nameLabel = makeLabel(billboard, 1, 0)
	local healthLabel = makeLabel(billboard, 2, 15)
	local distanceLabel = makeLabel(billboard, 3, 30)
	return {
		character = character,
		highlight = highlight,
		billboard = billboard,
		nameLabel = nameLabel,
		healthLabel = healthLabel,
		distanceLabel = distanceLabel,
		lastName = nil,
		lastHealth = nil,
		lastDistance = nil,
	}
end

local function setLabel(label: TextLabel, text: string?, previous: string?)
	if text == nil then
		if label.Visible then
			label.Visible = false
		end
		return
	end
	if not label.Visible then
		label.Visible = true
	end
	if text ~= previous then
		label.Text = text
	end
end

local function updateRecord(record: any, player: Player, root: BasePart)
	local highlight = record.highlight
	if highlight then
		highlight.FillColor = ModMenu.Theme.accent()
		highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
		highlight.FillTransparency = math.clamp(ModMenu.State.numbers["visual.espFillTransparency"] or 0.5, 0, 1)
		highlight.OutlineTransparency = if ModMenu.State.toggles["visual.espOutline"] == false then 1 else 0
		highlight.Adornee = record.character
	end
	if record.billboard and record.billboard.Parent ~= root then
		record.billboard.Parent = root
		record.billboard.Adornee = root
	end

	local showName = ModMenu.State.toggles["visual.espNames"] ~= false
	local showHealth = ModMenu.State.toggles["visual.espHealth"] ~= false
	local showDistance = ModMenu.State.toggles["visual.espDistance"] ~= false

	local nameText: string? = nil
	if showName then
		local display = if player.DisplayName and player.DisplayName ~= player.Name then player.DisplayName else player.Name
		nameText = string.format("%s", display)
	end
	setLabel(record.nameLabel, nameText, record.lastName)
	record.lastName = nameText

	local healthText: string? = nil
	if showHealth then
		local humanoid = record.character and record.character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.MaxHealth > 0 then
			local health = math.max(0, humanoid.Health)
			healthText = string.format("%d/%d HP", math.floor(health + 0.5), math.floor(humanoid.MaxHealth + 0.5))
		end
	end
	setLabel(record.healthLabel, healthText, record.lastHealth)
	record.lastHealth = healthText

	local distanceText: string? = nil
	if showDistance then
		local mine = localRoot()
		if mine then
			local distance = PlayerUtil.distanceBetween(mine.Position, root.Position)
			if distance then
				distanceText = string.format("%d studs", math.floor(distance + 0.5))
			end
		end
	end
	setLabel(record.distanceLabel, distanceText, record.lastDistance)
	record.lastDistance = distanceText
end

local function scanESP()
	local players = Players:GetPlayers()
	local present: { [Player]: boolean } = {}
	for _, player in players do
		present[player] = true
	end
	for player in ModMenu.State.espObjects do
		if not present[player] then
			cleanupPlayer(player)
		end
	end
	if not espOn() then
		cleanupAllESP()
		return
	end
	for _, player in players do
		local show, character, root = espShouldShow(player)
		if show and character and root then
			local record = ModMenu.State.espObjects[player]
			if not record or record.character ~= character or not record.highlight or record.highlight.Parent == nil then
				cleanupPlayer(player)
				record = createRecord(character, root)
				ModMenu.State.espObjects[player] = record
			end
			updateRecord(record, player, root)
		else
			cleanupPlayer(player)
		end
	end
end

-- Immediate rescan for the ESP settings widgets/commands (scan is otherwise
-- throttled). Cheap enough to call on the occasional slider change.
ModMenu.Features.Visual.refreshESP = function()
	if espOn() then
		scanESP()
	end
end

ModMenu.Features.Visual.esp = function(enabled: boolean)
	ModMenu.State.clearConnections(ESP_ID)
	cleanupAllESP()
	if not enabled then
		return
	end
	scanESP()
	local removing = Players.PlayerRemoving:Connect(function(player: Player)
		cleanupPlayer(player)
	end)
	table.insert(ModMenu.State.getConnections(ESP_ID), removing)

	local nextScan = 0
	local conn = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now < nextScan then
			return
		end
		nextScan = now + ESP_SCAN_INTERVAL
		scanESP()
	end)
	table.insert(ModMenu.State.getConnections(ESP_ID), conn)
end
end

-- ===== src\features\character.lua =====
do
--!strict
-- features/character.luau
local S = ModMenu.Services

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Character = {}

ModMenu.State.originalPlatformStand = ModMenu.State.originalPlatformStand or {}
ModMenu.State.invisibleOriginal = ModMenu.State.invisibleOriginal or {}
ModMenu.State.hiddenLimbState = ModMenu.State.hiddenLimbState or {}
ModMenu.State.blockedHatMeshes = ModMenu.State.blockedHatMeshes or {}
ModMenu.State.blockedHatParts = ModMenu.State.blockedHatParts or {}

local function char()
	local lp = S.Players.LocalPlayer
	return lp and lp.Character
end
local function hum(): Humanoid?
	local c = char()
	if c then return c:FindFirstChildOfClass("Humanoid") end
	return nil
end

ModMenu.Features.Character.platformStand = function(enabled: boolean)
	local h = hum()
	ModMenu.State.originalPlatformStand = ModMenu.State.originalPlatformStand or {}
	if enabled then
		if not h then return end
		-- Snapshot once per humanoid. Double-enable must not overwrite the real
		-- original with the `true` we just applied.
		if ModMenu.State.originalPlatformStand[h] == nil then
			local original = h.PlatformStand
			ModMenu.State.originalPlatformStand[h] = original == true
		end
		h.PlatformStand = true
	else
		if h then
			local original = ModMenu.State.originalPlatformStand[h]
			-- Nil-guard: a humanoid we never snapshotted (e.g. respawned while
			-- the toggle was on) must not index a missing entry.
			h.PlatformStand = if original ~= nil then original == true else false
			ModMenu.State.originalPlatformStand[h] = nil
		end
		-- Drop entries for humanoids that no longer exist (old characters) so
		-- the table cannot grow across respawns.
		for humanoid in ModMenu.State.originalPlatformStand do
			if humanoid == nil or humanoid.Parent == nil then
				ModMenu.State.originalPlatformStand[humanoid] = nil
			end
		end
	end
end

ModMenu.Features.Character.view = function(targetName: string?)
	local camera = S.Workspace.CurrentCamera
	if not camera then return end
	if not targetName or targetName == "" then
		if S.Players.LocalPlayer.Character then
			local h = S.Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
			if h then camera.CameraSubject = h end
		end
		return
	end
	local target = S.Players:FindFirstChild(targetName)
	if target and target.Character then
		local h = target.Character:FindFirstChildOfClass("Humanoid")
		if h then camera.CameraSubject = h end
	else
		ModMenu.Notify("View", "Player not found: " .. targetName)
	end
end

-- Cover both rigs: R6 uses "Left Arm"/"Left Leg", R15 uses the segmented
-- Upper/Lower/Hand (and Foot) names. FindFirstChild picks whichever exists, so
-- listing both is safe and makes the toggles work on default (R15) avatars.
local R6 = {
	arms = { "Left Arm", "Right Arm" },
	legs = { "Left Leg", "Right Leg" },
}
local R15 = {
	arms = { "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand" },
	legs = { "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot" },
}
local function concat(...: { string }): { string }
	local out = {}
	for _, list in { ... } do
		for _, name in list do
			table.insert(out, name)
		end
	end
	return out
end
local limbNames = {
	all = concat(R6.arms, R6.legs, R15.arms, R15.legs),
	arms = concat(R6.arms, R15.arms),
	legs = concat(R6.legs, R15.legs),
}

-- Hide limbs with Transparency/CanCollide rather than unparenting them: removing
-- a limb from the model breaks its Motor6D and can leave the character tumbling.
-- Originals are stored per-part and the desired visibility is recomputed from
-- the toggles each time, so "No Limbs" and "No Arms"/"No Legs" combine correctly
-- instead of one toggle's off-state restoring the other's limbs.
local function applyLimbGroup(names: { string }, hide: boolean)
	local c = char()
	if not c then return end
	for _, limbName in names do
		local limb = c:FindFirstChild(limbName)
		if not limb or not limb:IsA("BasePart") then continue end
		if hide then
			if ModMenu.State.hiddenLimbState[limb] == nil then
				ModMenu.State.hiddenLimbState[limb] = {
					transparency = limb.Transparency,
					collide = limb.CanCollide,
				}
			end
			limb.Transparency = 1
			limb.CanCollide = false
		else
			local saved = ModMenu.State.hiddenLimbState[limb]
			if saved then
				limb.Transparency = saved.transparency
				limb.CanCollide = saved.collide
				ModMenu.State.hiddenLimbState[limb] = nil
			end
		end
	end
end

local function refreshLimbs()
	local noLimbs = ModMenu.State.toggles["character.nolimbs"] == true
	local noArms = noLimbs or ModMenu.State.toggles["character.noarms"] == true
	local noLegs = noLimbs or ModMenu.State.toggles["character.nolegs"] == true
	applyLimbGroup(limbNames.all, noLimbs)
	applyLimbGroup(limbNames.arms, noArms)
	applyLimbGroup(limbNames.legs, noLegs)
end

-- Public entry point used by the three limb toggles. Recomputes every group from
-- the current toggle state instead of honouring a single per-limb owner.
ModMenu.Features.Character.setLimbs = function(_mode: string?, _enabled: boolean)
	refreshLimbs()
end

ModMenu.Features.Character.refreshLimbs = refreshLimbs

ModMenu.Features.Character.invisible = function(enabled: boolean)
	local c = char()
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if enabled then
		if not c then return end
		for _, part in c:GetDescendants() do
			if part:IsA("BasePart") or part:IsA("Decal") then
				if ModMenu.State.invisibleOriginal[part] == nil then
					ModMenu.State.invisibleOriginal[part] = part.Transparency
				end
				part.Transparency = 1
			end
		end
		-- Also hide the engine nametag/health bar, otherwise an "invisible" player
		-- still shows a floating name above everyone else's screen.
		if h then
			if ModMenu.State.invisibleDisplay == nil then
				ModMenu.State.invisibleDisplay = {
					name = h.NameDisplayDistance,
					health = h.HealthDisplayDistance,
				}
			end
			h.NameDisplayDistance = 0
			h.HealthDisplayDistance = 0
		end
	else
		-- Restore even without a live character: saved parts may still exist
		-- (toggled off mid-respawn) and the table must be cleared either way,
		-- otherwise stale snapshots accumulate across respawns.
		for part, value in ModMenu.State.invisibleOriginal do
			if part and part.Parent then
				part.Transparency = value
			end
		end
		table.clear(ModMenu.State.invisibleOriginal)
		if h and ModMenu.State.invisibleDisplay then
			h.NameDisplayDistance = ModMenu.State.invisibleDisplay.name
			h.HealthDisplayDistance = ModMenu.State.invisibleDisplay.health
		end
		ModMenu.State.invisibleDisplay = nil
	end
end

ModMenu.Features.Character.blockHats = function(enabled: boolean)
	local c = char()
	if enabled then
		if not c then return end
		for _, accessory in c:GetChildren() do
			if accessory:IsA("Accessory") or accessory:IsA("Hat") then
				for _, descendant in accessory:GetDescendants() do
					if descendant:IsA("SpecialMesh") or descendant:IsA("SurfaceAppearance") then
						if ModMenu.State.blockedHatMeshes[descendant] == nil then
							ModMenu.State.blockedHatMeshes[descendant] = descendant.Parent
						end
						descendant.Parent = nil
					elseif descendant:IsA("BasePart") or descendant:IsA("Decal") then
						-- Modern hats use a MeshPart handle with no SpecialMesh, so
						-- hide the part itself too or those hats stay visible.
						if ModMenu.State.blockedHatParts[descendant] == nil then
							ModMenu.State.blockedHatParts[descendant] = descendant.Transparency
						end
						descendant.Transparency = 1
					end
				end
			end
		end
	else
		-- Run the restore even when the character is gone: detached meshes /
		-- faded parts may still exist, and the tables must be cleared. pcall
		-- guards re-parenting when the original accessory was destroyed.
		for mesh, parent in ModMenu.State.blockedHatMeshes do
			if mesh and parent then
				pcall(function() mesh.Parent = parent end)
			end
		end
		table.clear(ModMenu.State.blockedHatMeshes)
		for part, transparency in ModMenu.State.blockedHatParts do
			if part and part.Parent then
				part.Transparency = transparency
			end
		end
		table.clear(ModMenu.State.blockedHatParts)
	end
end

-- Re-apply character toggles on a fresh character. The obvious alternative --
-- leaving them to the user -- is what made them silently revert after dying.
table.insert(ModMenu.State.getConnections("character.respawn"), S.Players.LocalPlayer.CharacterAdded:Connect(function(character: Model)
	local h = character:WaitForChild("Humanoid", 5)
	if not h or not h:IsA("Humanoid") then return end

	-- Drop state keyed on the previous (destroyed) character to avoid leaks.
	table.clear(ModMenu.State.invisibleOriginal)
	table.clear(ModMenu.State.hiddenLimbState)
	table.clear(ModMenu.State.blockedHatMeshes)
	table.clear(ModMenu.State.blockedHatParts)
	ModMenu.State.invisibleDisplay = nil

	if ModMenu.State.toggles["character.platformStand"] then
		-- Record the new humanoid's original before forcing it on. Without this
		-- the respawned humanoid has no snapshot and toggling off would guess.
		ModMenu.State.originalPlatformStand = ModMenu.State.originalPlatformStand or {}
		if ModMenu.State.originalPlatformStand[h] == nil then
			local original = h.PlatformStand
			ModMenu.State.originalPlatformStand[h] = original == true
		end
		h.PlatformStand = true
	end
	-- Wait a frame so the character's body parts are fully parented first.
	task.defer(function()
		if not character.Parent then return end
		if ModMenu.State.toggles["character.invisible"] then
			ModMenu.Features.Character.invisible(true)
		end
		-- Recompute all three limb groups from the toggles in a single pass.
		refreshLimbs()
		if ModMenu.State.toggles["character.blockHats"] then
			ModMenu.Features.Character.blockHats(true)
		end
	end)
end))
end

-- ===== src\features\waypoints.lua =====
do
--!strict
-- features/waypoints.luau
-- Named, per-PlaceId waypoint store + teleport and optional 3D markers.
-- The list logic lives in core/waypoints.luau (pure/tested); this module owns
-- the live character, Lighting/theme and workspace marker side effects.

local S = ModMenu.Services
local W = ModMenu.Waypoints

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Waypoints = {}
local Feature = ModMenu.Features.Waypoints

local function placeKey(): string
	local ok, key = pcall(function()
		return tostring(game.PlaceId)
	end)
	if ok and type(key) == "string" and key ~= "" and key ~= "nil" then
		return key
	end
	return "0"
end
Feature.placeKey = placeKey

local function root(): BasePart?
	local lp = S.Players.LocalPlayer
	local c = lp and lp.Character
	return if c then c:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function tpBypass(seconds: number?)
	local protection = ModMenu.Features and ModMenu.Features.Protection
	if protection and type(protection.bypass) == "function" then
		pcall(protection.bypass, seconds or 1)
	end
end

-- Ensure the canonical map and the legacy current-place alias point at the
-- same list. Called by every public entry point, so a place change within one
-- session (rare) can never mix two maps.
local function list()
	local State = ModMenu.State
	if type(State.waypointsByPlace) ~= "table" then
		State.waypointsByPlace = {}
	end
	local key = placeKey()
	local current = State.waypointsByPlace[key]
	if type(current) ~= "table" then
		current = {}
		State.waypointsByPlace[key] = current
	end
	State.waypoints = current
	return current
end

local function changed()
	if type(Feature.onChanged) == "function" then
		pcall(Feature.onChanged)
	end
end

local function persist()
	if ModMenu.Config and type(ModMenu.Config.save) == "function" then
		pcall(ModMenu.Config.save)
	end
end

function Feature.getList(): { any }
	return list()
end

function Feature.format(): string
	return W.format(list(), placeKey())
end

function Feature.names(): { string }
	return W.names(list())
end

function Feature.save(name: string?): (boolean, string)
	local r = root()
	if not r then
		return false, "No character to save a waypoint at"
	end
	local ok, message, waypoint = W.add(list(), name, r.Position, W.MAX)
	if not ok then
		ModMenu.Notify("Waypoint", message)
		return false, message
	end
	persist()
	Feature.refreshMarkers()
	changed()
	local label = if waypoint and waypoint.name then waypoint.name else tostring(name)
	ModMenu.Notify("Waypoint", string.format("%s: %s", if message == "updated" then "Updated" else "Saved", label))
	return true, string.format("%s waypoint %s", if message == "updated" then "Updated" else "Saved", label)
end

function Feature.goto_(query: any): (boolean, string)
	local l = list()
	local index = W.indexOf(l, query)
	if not index then
		return false, "Waypoint not found: " .. tostring(query)
	end
	local r = root()
	if not r then
		return false, "No character to teleport"
	end
	local waypoint = l[index]
	tpBypass(1)
	r.CFrame = CFrame.new(waypoint.position)
	return true, "Teleported to " .. waypoint.name
end

function Feature.remove(query: any): (boolean, string)
	local ok, message = W.remove(list(), query)
	if ok then
		persist()
		Feature.refreshMarkers()
		changed()
		ModMenu.Notify("Waypoint", message)
	end
	return ok, message
end

function Feature.clear(): (boolean, string)
	local count = W.clear(list())
	persist()
	Feature.refreshMarkers()
	changed()
	local message = string.format("Cleared %d waypoint(s) for this place", count)
	ModMenu.Notify("Waypoint", message)
	return true, message
end

-- ---------------------------------------------------------------------------
-- Optional world markers
-- ---------------------------------------------------------------------------

local function destroyMarkers()
	local folder = ModMenu.State.waypointMarkerFolder
	if folder then
		pcall(function() folder:Destroy() end)
	end
	ModMenu.State.waypointMarkerFolder = nil
end

function Feature.refreshMarkers()
	destroyMarkers()
	if ModMenu.State.toggles["waypoints.markers"] ~= true then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "ModMenuWaypointMarkers"
	folder.Parent = S.Workspace

	local accent = ModMenu.Theme and ModMenu.Theme.accent and ModMenu.Theme.accent() or Color3.fromRGB(255, 143, 180)
	for index, waypoint in list() do
		pcall(function()
			local marker = Instance.new("Part")
			marker.Name = "ModMenuWaypoint_" .. tostring(index)
			marker.Anchored = true
			marker.CanCollide = false
			marker.CanQuery = false
			marker.CanTouch = false
			marker.CastShadow = false
			marker.Size = Vector3.new(1.5, 1.5, 1.5)
			marker.Transparency = 0.35
			marker.Color = accent
			marker.Material = Enum.Material.Neon
			marker.Position = waypoint.position
			marker.Parent = folder

			local billboard = Instance.new("BillboardGui")
			billboard.Name = "Label"
			billboard.Adornee = marker
			billboard.AlwaysOnTop = true
			billboard.Size = UDim2.fromOffset(180, 24)
			billboard.StudsOffset = Vector3.new(0, 2, 0)
			billboard.Parent = marker

			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Text = waypoint.name
			label.TextColor3 = Color3.fromRGB(255, 248, 251)
			label.TextScaled = true
			label.Font = Enum.Font.GothamBold
			label.Parent = billboard
		end)
	end
	ModMenu.State.waypointMarkerFolder = folder
end

function Feature.setMarkers(_enabled: boolean)
	Feature.refreshMarkers()
end

function Feature.cleanup()
	destroyMarkers()
end

-- Backwards-compatible wrappers on Movement (older commands/UI used these).
local function installMovementWrappers()
	local Movement = ModMenu.Features and ModMenu.Features.Movement
	if not Movement then
		return
	end
	Movement.getWaypoints = function()
		return Feature.getList()
	end
	Movement.saveWaypoint = function(name: string?)
		Feature.save(name)
	end
	Movement.teleportWaypoint = function(index: number)
		Feature.goto_(index)
	end
end
installMovementWrappers()
end

-- ===== src\features\playerutil.lua =====
do
--!strict
-- features/playerutil.luau
-- Player-facing helpers: resolution, teleport-to-player, spectate/view,
-- follow/unfollow with cleanup, copy position/info and a live player list.
-- Name resolution itself lives in core/players.luau (pure/tested).

local S = ModMenu.Services
local Players = S.Players
local RunService = S.RunService
local PU = ModMenu.Players

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.PlayerUtil = {}
local Feature = ModMenu.Features.PlayerUtil

local function localPlayer(): Player?
	return Players.LocalPlayer
end

local function rootOf(player: Player?): BasePart?
	local character = player and player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function humanoidOf(player: Player?): Humanoid?
	local character = player and player.Character
	return if character then character:FindFirstChildOfClass("Humanoid") else nil
end

local function camera(): Camera?
	return S.Workspace.CurrentCamera
end

local function tpBypass(seconds: number?)
	local protection = ModMenu.Features and ModMenu.Features.Protection
	if protection and type(protection.bypass) == "function" then
		pcall(protection.bypass, seconds or 1)
	end
end

function Feature.resolve(query: string?): (Player?, string?)
	return PU.resolve(query, Players:GetPlayers(), Players.LocalPlayer)
end

function Feature.requireTarget(query: string?): (Player?, string?)
	local player, err = Feature.resolve(query)
	if not player then
		return nil, err or "Player not found"
	end
	return player, nil
end

function Feature.teleportTo(query: any): (boolean, string)
	local player, err = Feature.requireTarget(tostring(query or ""))
	if not player then
		return false, err or "Player not found"
	end
	if player == localPlayer() then
		return false, "You are already yourself"
	end
	local myRoot = rootOf(localPlayer())
	if not myRoot then
		return false, "No character to teleport"
	end
	local target = rootOf(player)
	if not target then
		return false, "No character for " .. player.Name
	end
	tpBypass(1)
	myRoot.CFrame = CFrame.new(target.Position)
	return true, "Teleported to " .. player.Name
end

-- One-shot camera target. Modeled on Character.view but works with the robust
-- resolver so partial names/DisplayNames behave like the other commands.
-- Viewing stops any follow loop first: otherwise the next follow Heartbeat
-- would immediately steal the camera back from the player just selected.
function Feature.view(query: any): (boolean, string)
	local player, err = Feature.requireTarget(tostring(query or ""))
	if not player then
		return false, err or "Player not found"
	end
	local humanoid = humanoidOf(player)
	local cam = camera()
	if not humanoid or not cam then
		return false, "No character for " .. player.Name
	end
	Feature.unfollow(false)
	cam.CameraSubject = humanoid
	ModMenu.State.viewTarget = player
	return true, "Viewing " .. player.Name
end

function Feature.unview(): (boolean, string)
	-- unview is also the escape hatch from a follow loop; stop it first.
	Feature.unfollow(false)
	local cam = camera()
	local humanoid = humanoidOf(localPlayer())
	if cam and humanoid then
		cam.CameraSubject = humanoid
	end
	ModMenu.State.viewTarget = nil
	return true, "Camera returned to you"
end

function Feature.follow(query: any): (boolean, string)
	local player, err = Feature.requireTarget(tostring(query or ""))
	if not player then
		return false, err or "Player not found"
	end
	if player == localPlayer() then
		return false, "You cannot follow yourself"
	end
	-- Validate the NEW target before tearing down the current one. A failed
	-- follow must leave the old follow/camera state exactly as it was, not
	-- half-restored.
	local targetHumanoid = humanoidOf(player)
	if not targetHumanoid or targetHumanoid.Health <= 0 then
		return false, "No character for " .. player.Name
	end

	Feature.unfollow(false)

	local id = "player.follow"
	ModMenu.State.followTarget = player
	local function applySubject(): boolean
		local humanoid = humanoidOf(player)
		local cam = camera()
		if humanoid and humanoid.Health > 0 and cam then
			cam.CameraSubject = humanoid
			ModMenu.State.viewTarget = player
			return true
		end
		return false
	end
	if not applySubject() then
		-- Could not attach (character vanished between validation and now):
		-- restore the local camera instead of leaving a broken follow state.
		Feature.unfollow(true)
		return false, "No character for " .. player.Name
	end

	local removing = Players.PlayerRemoving:Connect(function(gone: Player)
		if gone == player then
			Feature.unfollow()
			ModMenu.Notify("Follow", "Stopped following " .. player.Name .. " (left the server)")
		end
	end)
	table.insert(ModMenu.State.getConnections(id), removing)

	local nextScan = 0
	local conn = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now < nextScan then
			return
		end
		nextScan = now + 0.25
		if ModMenu.State.followTarget ~= player then
			return
		end
		if player.Parent == nil then
			Feature.unfollow()
			return
		end
		applySubject()
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
	return true, "Following " .. player.Name .. " (use unfollow to stop)"
end

function Feature.unfollow(restoreCamera: boolean?): (boolean, string)
	local wasFollowing = ModMenu.State.followTarget
	ModMenu.State.followTarget = nil
	ModMenu.State.clearConnections("player.follow")
	ModMenu.State.viewTarget = nil
	if restoreCamera ~= false then
		local cam = camera()
		local humanoid = humanoidOf(localPlayer())
		if cam and humanoid then
			pcall(function() cam.CameraSubject = humanoid end)
		end
	end
	if wasFollowing then
		return true, "Stopped following " .. tostring(wasFollowing.Name)
	end
	return true, "Not following anyone"
end

function Feature.copyPosition(query: any): (boolean, string)
	local player, err = Feature.requireTarget(tostring(query or ""))
	if not player then
		return false, err or "Player not found"
	end
	local root = rootOf(player)
	if not root then
		return false, "No character for " .. player.Name
	end
	local pos = root.Position
	local text = string.format("%.2f, %.2f, %.2f", pos.X, pos.Y, pos.Z)
	if everyClipboard then
		pcall(everyClipboard, text)
		return true, string.format("Copied %s position: %s", player.Name, text)
	end
	return true, string.format("%s position: %s (clipboard unavailable)", player.Name, text)
end

function Feature.copyInfo(query: any): (boolean, string)
	local player, err = Feature.requireTarget(tostring(query or ""))
	if not player then
		return false, err or "Player not found"
	end
	local text = PU.formatInfo(player)
	if everyClipboard then
		pcall(everyClipboard, text)
		return true, "Copied: " .. text
	end
	return true, text .. " (clipboard unavailable)"
end

function Feature.info(query: any?): (boolean, string)
	local player = localPlayer()
	if query ~= nil and tostring(query) ~= "" then
		local err
		player, err = Feature.requireTarget(tostring(query))
		if not player then
			return false, err or "Player not found"
		end
	end
	if not player then
		return false, "No local player"
	end
	local myRoot = rootOf(localPlayer())
	local targetRoot = rootOf(player)
	local distance = PU.distanceBetween(myRoot and myRoot.Position, targetRoot and targetRoot.Position)
	local extra = if distance then string.format("Distance: %.0f studs", distance) else nil
	return true, PU.formatInfo(player, extra)
end

function Feature.list(): (boolean, string)
	local localRoot = rootOf(localPlayer())
	local entries: { string } = {}
	local players = Players:GetPlayers()
	for _, player in players do
		local targetRoot = rootOf(player)
		local distance = PU.distanceBetween(localRoot and localRoot.Position, targetRoot and targetRoot.Position)
		local extra: { string } = {}
		local okTeam, teamName = pcall(function()
			local team = player.Team
			return if team then tostring(team.Name) else nil
		end)
		if okTeam and teamName then
			table.insert(extra, teamName)
		end
		if distance then
			table.insert(extra, string.format("%.0f studs", distance))
		end
		local suffix = if #extra > 0 then " [" .. table.concat(extra, ", ") .. "]" else ""
		local display = if player.DisplayName and player.DisplayName ~= player.Name then " (" .. player.DisplayName .. ")" else ""
		table.insert(entries, "  " .. player.Name .. display .. suffix)
	end
	table.sort(entries)
	return true, string.format("%d player(s):\n%s", #players, table.concat(entries, "\n"))
end

-- Re-execution without a toggle active: restore the camera and drop the loop.
function Feature.cleanup()
	ModMenu.State.followTarget = nil
	ModMenu.State.viewTarget = nil
	ModMenu.State.clearConnections("player.follow")
	local cam = camera()
	local humanoid = humanoidOf(localPlayer())
	if cam and humanoid then
		pcall(function() cam.CameraSubject = humanoid end)
	end
end
end

-- ===== src\features\utility.lua =====
do
--!strict
-- features/utility.luau
local S = ModMenu.Services

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Utility = {}
ModMenu.State.hiddenParts = ModMenu.State.hiddenParts or {}
ModMenu.State.workspaceVisibilityOriginal = ModMenu.State.workspaceVisibilityOriginal or {}
ModMenu.State.lockedPartsOriginal = ModMenu.State.lockedPartsOriginal or {}

-- True for any part in a character/NPC rig (it has a Humanoid model ancestor).
-- World tools must skip these: anchoring a character freezes it, and hiding it
-- makes players invisible.
local function isCharacterPart(part: BasePart): boolean
	local model = part:FindFirstAncestorOfClass("Model")
	return model ~= nil and model:FindFirstChildOfClass("Humanoid") ~= nil
end

-- Click TP / Delete / tool grabber connections handled via movement clickTeleport id and utility ids.

local function isTerrain(part: Instance?): boolean
	if not part then
		return false
	end
	local ok, terrain = pcall(function()
		return part:IsA("Terrain")
	end)
	return ok and terrain == true
end

-- Restore one hidden part. The original parent may itself have been destroyed
-- (or had its parent locked) while the part was hidden; fall back to Workspace
-- instead of throwing and losing the part for the rest of the session.
local function restoreHiddenPart(part: Instance, record: any)
	if not part or part.Parent ~= nil then
		return
	end
	local originalParent = if type(record) == "table" then record.parent else record
	if typeof(originalParent) == "Instance" then
		local ok = pcall(function()
			part.Parent = originalParent
		end)
		if ok and part.Parent ~= nil then
			return
		end
	end
	pcall(function()
		part.Parent = S.Workspace
	end)
end

ModMenu.Features.Utility.clickDelete = function(enabled: boolean)
	local id = "utility.clickDelete"
	ModMenu.State.clearConnections(id)
	ModMenu.State.hiddenParts = ModMenu.State.hiddenParts or {}
	if not enabled then
		-- Restore every part individually: one stale/destroyed parent must not
		-- abort the rest of the loop.
		for part, record in ModMenu.State.hiddenParts do
			restoreHiddenPart(part, record)
		end
		table.clear(ModMenu.State.hiddenParts)
		return
	end
	local lp = S.Players.LocalPlayer
	if not lp then return end
	local mouse = lp:GetMouse()
	-- UserInputService instead of mouse.Button1Down so a click already consumed
	-- by the menu/GUI (gameProcessed) does not delete the part behind the window.
	local conn = S.UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		local target = mouse.Target
		-- Never delete parts of a character rig (ours or another player's):
		-- hiding a player's limb client-side is not what "click delete" means.
		-- Terrain cannot be unparented and has no per-part restore.
		if target and target:IsA("BasePart") and not isTerrain(target) and not isCharacterPart(target) then
			if target.Parent ~= nil and ModMenu.State.hiddenParts[target] == nil then
				ModMenu.State.hiddenParts[target] = { parent = target.Parent }
				pcall(function()
					target.Parent = nil
				end)
			end
		end
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Utility.toolGrabber = function(enabled: boolean)
	local id = "utility.toolGrabber"
	ModMenu.State.clearConnections(id)
	if not enabled then return end
	local function grab()
		local lp = S.Players.LocalPlayer
		if not lp then return end
		local bp = lp:FindFirstChild("Backpack")
		if not bp then return end
		for _, obj in S.Workspace:GetChildren() do
			if obj:IsA("Tool") or obj:IsA("HopperBin") then
				pcall(function() obj.Parent = bp end)
			end
		end
	end
	grab()
	local conn = S.Workspace.ChildAdded:Connect(function(child)
		if child:IsA("Tool") or child:IsA("HopperBin") then
			-- task.defer instead of task.wait: still runs after the child is
			-- fully parented, but never yields inside the event handler.
			task.defer(function()
				if not enabled then return end
				local lp = S.Players.LocalPlayer
				if not lp then return end
				local bp = lp:FindFirstChild("Backpack")
				if bp then pcall(function() child.Parent = bp end) end
			end)
		end
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

local WORKSPACE_VISIBILITY_ID = "utility.workspaceVisibility"

local function workspaceVisibilityDefault(): number
	local entry = ModMenu.Actions and ModMenu.Actions.registry and ModMenu.Actions.registry[WORKSPACE_VISIBILITY_ID]
	if entry and type(entry.initial) == "number" then
		return entry.initial
	end
	return 1
end

-- Push the restored value into canonical state and the slider widget without
-- marking it touched or firing the feature again.
local function syncWorkspaceVisibility(value: number)
	ModMenu.State.numbers[WORKSPACE_VISIBILITY_ID] = value
	ModMenu.State.touched[WORKSPACE_VISIBILITY_ID] = nil
	local setter = ModMenu.UI and ModMenu.UI.sliderSet and ModMenu.UI.sliderSet[WORKSPACE_VISIBILITY_ID]
	if setter then
		pcall(setter, value)
	end
end

ModMenu.Features.Utility.workspaceVisibility = function(value: number)
	value = math.clamp(value, 0, 1)
	ModMenu.State.workspaceVisibilityOriginal = ModMenu.State.workspaceVisibilityOriginal or {}
	if next(ModMenu.State.workspaceVisibilityOriginal) == nil then
		for _, part in S.Workspace:GetDescendants() do
			local ok, isPart = pcall(function()
				return part:IsA("BasePart") and not isTerrain(part) and not isCharacterPart(part)
			end)
			if ok and isPart then
				local okRead, transparency = pcall(function()
					return part.Transparency
				end)
				if okRead and type(transparency) == "number" then
					ModMenu.State.workspaceVisibilityOriginal[part] = transparency
				end
			end
		end
	end
	for part, original in ModMenu.State.workspaceVisibilityOriginal do
		pcall(function()
			if part.Parent then
				part.Transparency = original + (1 - original) * (1 - value)
			end
		end)
	end
end

ModMenu.Features.Utility.restoreWorkspaceVisibility = function()
	ModMenu.State.workspaceVisibilityOriginal = ModMenu.State.workspaceVisibilityOriginal or {}
	for part, original in ModMenu.State.workspaceVisibilityOriginal do
		pcall(function()
			if part.Parent then
				part.Transparency = original
			end
		end)
	end
	table.clear(ModMenu.State.workspaceVisibilityOriginal)
	-- Restoring is a state transition, not just a visual one: reset the slider
	-- value, clear the touched flag and update the widget so a respawn/wipe
	-- cannot re-apply the faded value.
	syncWorkspaceVisibility(workspaceVisibilityDefault())
end

ModMenu.Features.Utility.lockWorkspace = function(enabled: boolean)
	ModMenu.State.lockedPartsOriginal = ModMenu.State.lockedPartsOriginal or {}
	if enabled then
		if next(ModMenu.State.lockedPartsOriginal) == nil then
			for _, part in S.Workspace:GetDescendants() do
				local ok, isPart = pcall(function()
					return part:IsA("BasePart") and not isTerrain(part) and not isCharacterPart(part)
				end)
				if ok and isPart then
					local okRead, anchored = pcall(function()
						return part.Anchored
					end)
					pcall(function()
						part.Anchored = true
					end)
					if okRead then
						ModMenu.State.lockedPartsOriginal[part] = anchored
					end
				end
			end
		end
	else
		for part, original in ModMenu.State.lockedPartsOriginal do
			pcall(function()
				if part.Parent then
					part.Anchored = original
				end
			end)
		end
		table.clear(ModMenu.State.lockedPartsOriginal)
	end
end

ModMenu.Features.Utility.reach = function(enabled: boolean)
	local id = "utility.reach"
	ModMenu.State.clearConnections(id)
	if ModMenu.State.reachOriginal == nil then ModMenu.State.reachOriginal = {} end
	if not enabled then
		for handle, size in ModMenu.State.reachOriginal do
			if handle and handle.Parent then
				handle.Size = size
			end
		end
		table.clear(ModMenu.State.reachOriginal)
		return
	end
	local function applyReach()
		local lp = S.Players.LocalPlayer
		if not lp then return end
		local char = lp.Character
		if not char then return end
		local tool = char:FindFirstChildOfClass("Tool")
		local backpack = lp:FindFirstChild("Backpack")
		if not tool and backpack then tool = backpack:FindFirstChildOfClass("Tool") end
		if not tool then return end
		for _, part in tool:GetDescendants() do
			if part:IsA("BasePart") and part.Name:lower():find("handle") then
				if ModMenu.State.reachOriginal[part] == nil then
					ModMenu.State.reachOriginal[part] = part.Size
				end
				-- Vector3 * Vector3 is not a valid operation in Roblox (it throws
				-- "attempt to perform arithmetic (mul) on Vector3 and Vector3"),
				-- so the scale factor is applied component by component.
				local original = ModMenu.State.reachOriginal[part]
				part.Size = Vector3.new(original.X * 4, original.Y * 4, original.Z * 8)
			end
		end
	end
	applyReach()
	-- Throttled Heartbeat sweep: resizing handles every frame is wasted work
	-- for a tool that changes only on equip.
	local nextScan = 0
	local conn = S.RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now < nextScan then return end
		nextScan = now + 0.1
		applyReach()
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Utility.feCheck = function()
	-- Client replication is always filtered in modern Roblox; there is no
	-- exploitable "FE off" state, so report that plainly instead of reading a
	-- property that no longer reflects anything useful.
	ModMenu.Notify("Filtering", "FilteringEnabled is always on (client replication is filtered)")
end

ModMenu.Features.Utility.playerInfo = function(targetName: string?)
	local target = targetName and S.Players:FindFirstChild(targetName) or S.Players.LocalPlayer
	if not target then
		ModMenu.Notify("Info", "Player not found")
		return
	end
	ModMenu.Notify("Player Info", string.format("%s | Age: %d | Id: %d", target.Name, target.AccountAge, target.UserId))
end
end

-- ===== src\features\teleport.lua =====
do
--!strict
-- features/teleport.luau
local S = ModMenu.Services
local TeleportService = S.TeleportService
local Players = S.Players

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Teleport = {}

-- Open the protection bypass window (when the Protection module is loaded)
-- so the menu's own teleports are never reverted by anti-teleport.
local function tpBypass(seconds: number?)
	local prot = ModMenu.Features and ModMenu.Features.Protection
	if prot and prot.bypass then
		pcall(prot.bypass, seconds)
	end
end

ModMenu.Features.Teleport.toSpawn = function()
	local lp = S.Players.LocalPlayer
	local r = lp and lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	if not r then return end
	-- Spawns are often nested in a folder or named SP_Waypoint etc., so search
	-- the whole workspace by class rather than only a direct child by name.
	local sp = S.Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if sp then
		tpBypass(1)
		r.CFrame = sp.CFrame + Vector3.new(0, 3, 0)
	else
		ModMenu.Notify("Teleport", "No SpawnLocation found in this place")
	end
end

ModMenu.Features.Teleport.copyPosition = function()
	local lp = S.Players.LocalPlayer
	local r = lp and lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	if r then
		local pos = r.Position
		local text = string.format("%.2f, %.2f, %.2f", pos.X, pos.Y, pos.Z)
		if everyClipboard then
			everyClipboard(text)
			ModMenu.Notify("Position", "Copied: " .. text)
		else
			ModMenu.Notify("Position", "Clipboard unavailable. Position: " .. text)
		end
	end
end

local REJOIN_LOADSTRING = 'loadstring(game:HttpGet("' .. ModMenu.Config.repoBase .. 'loader.lua"))()'
local rejoinQueued = false

-- Exposed so a stuck queue (executor accepted the callback but teleport then
-- failed) can be cleared and the user can retry, and so tests can assert the
-- reset path.
ModMenu.Features.Teleport.resetRejoinQueue = function()
	rejoinQueued = false
end

ModMenu.Features.Teleport.rejoin = function(): (boolean, string)
	-- Teleports create a fresh DataModel: queue the loader so the menu
	-- rebuilds itself in the new session (needs executor teleport-queue support).
	-- util compat resolves queue_on_teleport under several executor names.
	-- `syn` may be userdata on some executors, so read it through the safe
	-- accessor instead of indexing it directly.
	local queue = queueteleport
		or queue_on_teleport
		or (ModMenu.Compat and ModMenu.Compat.getSyn and ModMenu.Compat.getSyn("queue_on_teleport"))
	local queued = false
	if queue then
		queued = pcall(queue, REJOIN_LOADSTRING)
		if queued then
			rejoinQueued = true
			-- If the teleport is silently rejected (server-side block), do not
			-- leave the queue flag stuck for the rest of the session.
			task.delay(10, function()
				rejoinQueued = false
			end)
		end
	else
		ModMenu.Notify("Rejoin", "This executor can't auto-run after rejoin. Enable auto-execute or rerun the script.")
	end

	local ok, err = pcall(function()
		local job = game.JobId
		local lp = S.Players.LocalPlayer
		if type(job) == "string" and job ~= "" then
			TeleportService:TeleportToPlaceInstance(game.PlaceId, job, lp)
		else
			TeleportService:Teleport(game.PlaceId, lp)
		end
	end)
	if not ok then
		-- A failed teleport must not leave the queue flag stuck for the rest of
		-- this session.
		rejoinQueued = false
		ModMenu.Notify("Rejoin", "Rejoin failed: " .. tostring(err))
		return false, "Rejoin failed: " .. tostring(err)
	end
	return true, if queued then "Rejoining (loader queued)" else "Rejoining"
end
end

-- ===== src\features\world.lua =====
do
--!strict
-- features/world.luau

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.World = {}

-- Anti-Lag feeds into the shared Lighting state (features/visual.luau
-- refreshLighting) instead of writing GlobalShadows/FogEnd itself. That way it
-- no longer clobbers -- or gets clobbered by -- Fullbright / Remove Fog, and
-- switching it off restores the map's original fog instead of leaving 1e4.
ModMenu.Features.World.antiLag = function(enabled: boolean)
	local Visual = ModMenu.Features.Visual
	pcall(function()
		if enabled then
			if ModMenu.State.antiLagQuality == nil then
				ModMenu.State.antiLagQuality = settings().Rendering.QualityLevel
			end
			settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
		else
			settings().Rendering.QualityLevel = ModMenu.State.antiLagQuality or Enum.QualityLevel.Automatic
			ModMenu.State.antiLagQuality = nil
		end
	end)
	if Visual and Visual.refreshLighting then
		Visual.refreshLighting()
	end
end
end

-- ===== src\features\qol.lua =====
do
--!strict
-- features/qol.luau
-- Anti-idle and server utilities that only use supported Roblox APIs.
-- Server hop intentionally uses TeleportService:Teleport (Roblox picks the
-- server); there is no public API to request the least-populated server, and
-- this menu never pretends otherwise.

local S = ModMenu.Services
local Players = S.Players
local RunService = S.RunService
local TeleportService = S.TeleportService

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.QoL = {}
local Feature = ModMenu.Features.QoL

local ANTI_IDLE_ID = "qol.antiIdle"
local MAX_JOBID_LENGTH = 64

local function trim(value: string): string
	return (string.gsub(string.gsub(value, "^%s+", ""), "%s+$", ""))
end

local function virtualUser(): any?
	local ok, service = pcall(function()
		return game:GetService("VirtualUser")
	end)
	if not ok or not service then
		return nil
	end
	local okCheck, usable = pcall(function()
		return typeof(service) == "Instance" and type(service.CaptureController) == "function"
	end)
	if okCheck and usable then
		return service
	end
	return nil
end

local function sendActivity(): boolean
	local vu = virtualUser()
	if not vu then
		return false
	end
	pcall(function()
		vu:CaptureController()
	end)
	-- Space key is the least intrusive activity signal; fall back to a click
	-- for executors whose VirtualUser only exposes the mouse API.
	local pressed = pcall(function()
		vu:ButtonDown(Enum.KeyCode.Space)
	end)
	if pressed then
		pcall(function()
			vu:ButtonUp(Enum.KeyCode.Space)
		end)
		return true
	end
	return pcall(function()
		vu:ClickButton1(Vector2.new(0, 0))
	end)
end

local function stopAntiIdle(message: string?)
	ModMenu.State.toggles[ANTI_IDLE_ID] = false
	local syncers = (ModMenu.UI and ModMenu.UI.toggleSync and ModMenu.UI.toggleSync[ANTI_IDLE_ID]) or {}
	for _, sync in syncers do
		pcall(sync, false)
	end
	ModMenu.State.clearConnections(ANTI_IDLE_ID)
	if ModMenu.Config and type(ModMenu.Config.save) == "function" then
		pcall(ModMenu.Config.save)
	end
	if message then
		ModMenu.Notify("Anti-Idle", message)
	end
end

function Feature.antiIdle(enabled: boolean)
	ModMenu.State.clearConnections(ANTI_IDLE_ID)
	if not enabled then
		return
	end
	if not virtualUser() then
		stopAntiIdle("This executor does not expose Roblox's VirtualUser service")
		return
	end

	local elapsed = 0
	local announced = false
	local conn = RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		local interval = math.clamp(ModMenu.State.numbers["qol.antiIdleInterval"] or 60, 5, 300)
		if elapsed < interval then
			return
		end
		elapsed = 0
		if not sendActivity() then
			stopAntiIdle("VirtualUser stopped responding; anti-idle disabled")
			return
		end
		if not announced then
			announced = true
			ModMenu.Notify("Anti-Idle", string.format("Sending activity every %.0f second(s)", interval))
		end
	end)
	table.insert(ModMenu.State.getConnections(ANTI_IDLE_ID), conn)
	ModMenu.Notify("Anti-Idle", "Enabled (uses VirtualUser; no server-side bypass)")
end

-- ---------------------------------------------------------------------------
-- Server info / navigation
-- ---------------------------------------------------------------------------

function Feature.jobId(): (boolean, string)
	local ok, job = pcall(function()
		return game.JobId
	end)
	if ok and type(job) == "string" and job ~= "" then
		return true, job
	end
	return false, "JobId is unavailable in this session (Studio/single-player or server hides it)"
end

function Feature.serverInfo(): (boolean, string)
	local parts: { string } = {}
	local okPlace, placeId = pcall(function()
		return game.PlaceId
	end)
	table.insert(parts, "PlaceId: " .. (if okPlace then tostring(placeId) else "unknown"))

	local okJob, job = Feature.jobId()
	table.insert(parts, "JobId: " .. (if okJob then job else "unavailable"))

	local okVersion, version = pcall(function()
		return game.PlaceVersion
	end)
	if okVersion and version ~= nil then
		table.insert(parts, "PlaceVersion: " .. tostring(version))
	end

	local okCount, count = pcall(function()
		return #Players:GetPlayers()
	end)
	if okCount then
		table.insert(parts, "Players: " .. tostring(count))
	end

	local okName, gameName = pcall(function()
		return game.Name
	end)
	if okName and type(gameName) == "string" and gameName ~= "" then
		table.insert(parts, "Game: " .. gameName)
	end
	return true, table.concat(parts, " | ")
end

function Feature.copyJobId(): (boolean, string)
	local ok, job = Feature.jobId()
	if not ok then
		return false, job
	end
	if everyClipboard then
		pcall(everyClipboard, job)
		return true, "Copied JobId: " .. job
	end
	return true, "JobId: " .. job .. " (clipboard unavailable)"
end

function Feature.joinJobId(raw: string?): (boolean, string)
	if type(raw) ~= "string" then
		return false, "JobId is required"
	end
	local job = trim(raw)
	if job == "" then
		return false, "JobId is required"
	end
	if #job > MAX_JOBID_LENGTH then
		return false, "JobId is too long"
	end
	if not string.match(job, "^[%w%-_]+$") then
		return false, "JobId contains invalid characters"
	end
	local lp = Players.LocalPlayer
	if not lp then
		return false, "No local player"
	end
	if not TeleportService then
		return false, "TeleportService is unavailable"
	end
	local okPlace, placeId = pcall(function()
		return game.PlaceId
	end)
	if not okPlace or not placeId then
		return false, "PlaceId is unavailable"
	end
	local ok, err = pcall(function()
		TeleportService:TeleportToPlaceInstance(placeId, job, lp)
	end)
	if not ok then
		return false, "Join failed: " .. tostring(err)
	end
	return true, "Requested join to JobId " .. job
end

function Feature.serverHop(): (boolean, string)
	local lp = Players.LocalPlayer
	if not lp then
		return false, "No local player"
	end
	if not TeleportService then
		return false, "TeleportService is unavailable"
	end
	local okPlace, placeId = pcall(function()
		return game.PlaceId
	end)
	if not okPlace or not placeId then
		return false, "PlaceId is unavailable"
	end
	local ok, err = pcall(function()
		TeleportService:Teleport(placeId, lp)
	end)
	if not ok then
		return false, "Server hop failed: " .. tostring(err)
	end
	return true, "Requested a fresh server (Roblox chooses it; no player-count filtering is possible from the client)"
end

function Feature.cleanup()
	ModMenu.State.clearConnections(ANTI_IDLE_ID)
end
end

-- ===== src\features\protection.lua =====
do
--!strict
-- features/protection.luau
local S = ModMenu.Services
local RunService = S.RunService
local Players = S.Players
local UserInputService = S.UserInputService
local Workspace = S.Workspace

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Protection = {}

-- Bypass window shared by both protections. The menu's own teleports
-- (click TP, waypoints, saved positions) open it so they are never reverted.
local bypassUntil = 0

ModMenu.Features.Protection.bypass = function(seconds: number?)
	bypassUntil = os.clock() + (seconds or 1)
end

local function isBypassed(): boolean
	return os.clock() < bypassUntil
end

local function root(): BasePart?
	local lp = Players.LocalPlayer
	local c = lp and lp.Character
	return if c then c:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function hum(): Humanoid?
	local lp = Players.LocalPlayer
	local c = lp and lp.Character
	return if c then c:FindFirstChildOfClass("Humanoid") else nil
end

-- Legit movement never spins the root anywhere near this fast; flings do.
local ANGULAR_SPIN_LIMIT = 50

ModMenu.Features.Protection.antiFling = function(enabled: boolean)
	local id = "protection.antiFling"
	ModMenu.State.clearConnections(id)
	if not enabled then return end

	local lastSafe: CFrame? = nil
	local lastRoot: BasePart? = nil

	local conn = RunService.Heartbeat:Connect(function()
		local r = root()
		if not r then return end

		-- Respawn / first frame: re-baseline instead of snapping back.
		if r ~= lastRoot then
			lastRoot = r
			lastSafe = r.CFrame
			return
		end

		if isBypassed() then
			lastSafe = r.CFrame
			return
		end

		local linear = r.AssemblyLinearVelocity.Magnitude
		local angular = r.AssemblyAngularVelocity.Magnitude
		local threshold = ModMenu.State.numbers["protection.flingThreshold"] or 400

		if linear <= threshold and angular <= ANGULAR_SPIN_LIMIT then
			lastSafe = r.CFrame
			return
		end

		-- Fling detected: kill the momentum and restore the last safe pose.
		local h = hum()
		local safe = lastSafe
		pcall(function()
			r.AssemblyLinearVelocity = Vector3.zero
			r.AssemblyAngularVelocity = Vector3.zero
			if h then
				h.Sit = false -- pops us out of fling seats
				h.PlatformStand = false
			end
		end)
		if safe and (r.Position - safe.Position).Magnitude > 5 then
			pcall(function() r.CFrame = safe end)
		end
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Protection.antiTeleport = function(enabled: boolean)
	local id = "protection.antiTeleport"
	ModMenu.State.clearConnections(id)
	if not enabled then return end

	local lastRoot: BasePart? = nil
	local lastCFrame: CFrame? = nil
	local lastNotify = 0

	local conn = RunService.Heartbeat:Connect(function()
		if isBypassed() then
			lastRoot = nil
			lastCFrame = nil
			return
		end
		local r = root()
		if not r then
			lastRoot = nil
			lastCFrame = nil
			return
		end
		-- Respawn / character refresh: re-baseline, never revert.
		if r ~= lastRoot then
			lastRoot = r
			lastCFrame = r.CFrame
			return
		end
		local prev = lastCFrame
		if not prev then
			lastCFrame = r.CFrame
			return
		end
		local maxStuds = ModMenu.State.numbers["protection.tpMaxStuds"] or 50
		local moved = (r.Position - prev.Position).Magnitude
		if moved > maxStuds then
			pcall(function()
				r.CFrame = prev
				r.AssemblyLinearVelocity = Vector3.zero
				r.AssemblyAngularVelocity = Vector3.zero
			end)
			lastCFrame = prev
			if os.clock() - lastNotify > 3 then
				lastNotify = os.clock()
				ModMenu.Notify("Anti-Teleport", string.format("Blocked a %.0f stud teleport", moved))
			end
		else
			lastCFrame = r.CFrame
		end
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

-- ---------------------------------------------------------------------------
-- Player Guard: AFK proximity protection.
--
-- While AFK (no user input for `protection.guardAfk` seconds) any other player
-- entering `protection.guardRadius` triggers an escape teleport
-- `protection.guardEscape` studs away from that player. Destinations are
-- raycast-validated (mostly clear path + walkable ground) so an escape never
-- lands in the void; when no direction qualifies it recovers to the last spot
-- where solid ground was underfoot, and does nothing if even that is gone.
-- An anti-void watchdog also restores that spot if you start falling while
-- AFK (pushed off a cliff, failed escape, void teleport). "Trigger: Always"
-- keeps the escape guard running even while you are active.
-- ---------------------------------------------------------------------------

local GUARD_SCAN_INTERVAL = 0.25
local GUARD_COOLDOWN = 3
local GUARD_MIN_SAFE_Y_DROP = 60 -- studs below the last grounded spot before the watchdog cares

local function guardRayParams(exclude: { Instance }): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	pcall(function()
		-- Decorative non-colliding parts must never count as ground or walls.
		params.RespectCanCollide = true
	end)
	return params
end

local function playerCharacters(): { Instance }
	local list: { Instance } = {}
	for _, plr in Players:GetPlayers() do
		local c = plr.Character
		if c then
			table.insert(list, c)
		end
	end
	return list
end

-- Fewest studs of a chest-height ray can travel from `from` toward `to`
-- before something blocks it.
local function clearPathLength(from: Vector3, to: Vector3, exclude: { Instance }): number
	local delta = to - from
	local hit = Workspace:Raycast(from, delta, guardRayParams(exclude))
	if hit then
		return (hit.Position - from).Magnitude
	end
	return delta.Magnitude
end

-- Lands `pos` on verified walkable ground, or nil when there is none (void,
-- water, decorative parts, below the part-destroying plane).
local function groundLanding(pos: Vector3, exclude: { Instance }): Vector3?
	local hit = Workspace:Raycast(pos + Vector3.new(0, 80, 0), Vector3.new(0, -320, 0), guardRayParams(exclude))
	if not hit then
		return nil
	end
	if not hit.Instance.CanCollide or hit.Normal.Y < 0.5 then
		return nil
	end
	local landing = hit.Position + Vector3.new(0, 3, 0)
	if landing.Y < Workspace.FallenPartsDestroyHeight + 50 then
		return nil
	end
	return landing
end

-- Nearest alive other player within `radius`, or nil.
local function nearestThreat(myPos: Vector3, radius: number): (string?, Vector3?)
	local bestName: string? = nil
	local bestPos: Vector3? = nil
	local nearest = radius
	for _, plr in Players:GetPlayers() do
		if plr ~= Players.LocalPlayer then
			local c = plr.Character
			local ph = c and c:FindFirstChildOfClass("Humanoid")
			local pr = c and c:FindFirstChild("HumanoidRootPart")
			if ph and pr and ph.Health > 0 and pr:IsA("BasePart") then
				local d = (pr.Position - myPos).Magnitude
				if d < nearest then
					nearest = d
					bestName = plr.Name
					bestPos = pr.Position
				end
			end
		end
	end
	return bestName, bestPos
end

-- "Directly away" from the threat first, then spread out to the sides. A
-- candidate wins when its horizontal path is mostly clear AND it lands on
-- verified ground; the best partial result is kept as a secondary fallback.
local function escapeDestination(originPos: Vector3, threatPos: Vector3, fallbackPos: Vector3?, distance: number): Vector3?
	local exclude = playerCharacters()
	local away = Vector3.new(originPos.X - threatPos.X, 0, originPos.Z - threatPos.Z)
	if away.Magnitude < 0.1 then
		away = Vector3.new(1, 0, 0) -- stacked exactly on top of each other
	end
	local baseAngle = math.atan2(away.Z, away.X)
	local chest = originPos + Vector3.new(0, 2, 0)

	local bestPos: Vector3? = nil
	local bestStop = -1
	for _, offset in { 0, 20, -20, 40, -40, 60, -60, 80, -80 } do
		local angle = baseAngle + math.rad(offset + math.random(-8, 8))
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local pathLen = clearPathLength(chest, chest + dir * distance, exclude)
		local stop = if pathLen >= distance then distance else pathLen - 4
		if stop < 8 then
			continue -- blocked almost immediately; try another angle
		end
		local landing = groundLanding(originPos + dir * stop, exclude)
		if landing and stop >= distance * 0.5 then
			return landing -- clear-ish path and safe ground: done
		end
		if landing and stop > bestStop then
			bestPos = landing
			bestStop = stop
		end
	end
	if bestPos then
		return bestPos
	end
	-- Nothing around has ground (ledge/void): recover to where we last stood
	-- on something solid, re-validated against the current world.
	if fallbackPos then
		return groundLanding(fallbackPos, exclude)
	end
	return nil
end

local function guardTeleport(r: BasePart, pos: Vector3)
	ModMenu.Features.Protection.bypass(1) -- never fight our own anti-teleport
	pcall(function()
		r.CFrame = CFrame.new(pos)
		r.AssemblyLinearVelocity = Vector3.zero
		r.AssemblyAngularVelocity = Vector3.zero
	end)
end

ModMenu.Features.Protection.playerGuard = function(enabled: boolean)
	local id = "protection.playerGuard"
	ModMenu.State.clearConnections(id)
	if not enabled then
		return
	end

	local lastActivity = os.clock()
	local nextScan = 0
	local cooldownUntil = 0
	local lastGrounded: Vector3? = nil
	local lastRoot: BasePart? = nil

	-- Any input counts as presence, including clicks on the menu itself
	-- (gameProcessed is deliberately ignored here).
	local function markActive()
		lastActivity = os.clock()
	end
	table.insert(ModMenu.State.getConnections(id), UserInputService.InputBegan:Connect(markActive))
	table.insert(ModMenu.State.getConnections(id), UserInputService.InputChanged:Connect(markActive))

	local conn = RunService.Heartbeat:Connect(function()
		local r = root()
		local h = hum()
		-- Respawn / character replacement invalidates both the "last grounded"
		-- position (old map spot, possibly far away) and the shared cooldown.
		-- Reset them before any watchdog math so a new character is never
		-- teleported back toward the old one's location.
		if r ~= lastRoot then
			lastRoot = r
			lastGrounded = nil
			cooldownUntil = 0
			nextScan = 0
		end
		if r and h and h.FloorMaterial ~= Enum.Material.Air then
			lastGrounded = r.Position -- last spot with solid ground underfoot
		end

		local now = os.clock()
		if now < nextScan then
			return
		end
		nextScan = now + GUARD_SCAN_INTERVAL
		if now < cooldownUntil then
			return
		end

		local afkFor = math.max(ModMenu.State.numbers["protection.guardAfk"] or 60, 5)
		local isAfk = (now - lastActivity) >= afkFor
		local mode = ModMenu.State.strings["protection.guardMode"] or "AFK Only"
		if not isAfk and mode ~= "Always" then
			return
		end
		if not r or not h or h.Health <= 0 then
			return
		end

		-- Anti-void watchdog (AFK only, so normal falls never trip it): once we
		-- are clearly falling below the last grounded spot, or close to the
		-- part-destroying plane, snap back to verified safe ground.
		if isAfk and lastGrounded then
			local killPlane = Workspace.FallenPartsDestroyHeight
			local nearVoid = killPlane > -1e9 and r.Position.Y < killPlane + 60
			local fallingOut = r.Position.Y < lastGrounded.Y - GUARD_MIN_SAFE_Y_DROP
				and h.FloorMaterial == Enum.Material.Air
				and r.AssemblyLinearVelocity.Y < -10
			if nearVoid or fallingOut then
				local safe = groundLanding(lastGrounded, playerCharacters())
				cooldownUntil = now + GUARD_COOLDOWN
				if safe then
					guardTeleport(r, safe)
					ModMenu.Notify("Player Guard", "Anti-void: restored to safe ground")
				else
					lastGrounded = nil -- world changed under the old spot; forget it
				end
				return
			end
		end

		local radius = math.clamp(ModMenu.State.numbers["protection.guardRadius"] or 30, 5, 200)
		local threatName, threatPos = nearestThreat(r.Position, radius)
		if not threatPos then
			return
		end

		local distance = math.clamp(ModMenu.State.numbers["protection.guardEscape"] or 150, 25, 1000)
		local dest = escapeDestination(r.Position, threatPos, lastGrounded, distance)
		if not dest then
			cooldownUntil = now + GUARD_COOLDOWN
			ModMenu.Notify("Player Guard", "No safe ground to escape to - staying put")
			return
		end
		guardTeleport(r, dest)
		cooldownUntil = now + GUARD_COOLDOWN
		ModMenu.Notify("Player Guard", `Escaped from {threatName or "a player"}`)
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

-- One-shot escape toward the nearest player inside the detect radius, so the
-- destination logic can be verified in-game without waiting out the AFK timer.
ModMenu.Features.Protection.guardTest = function()
	local r = root()
	if not r then
		ModMenu.Notify("Player Guard", "No character to move")
		return
	end
	local radius = math.clamp(ModMenu.State.numbers["protection.guardRadius"] or 30, 5, 200)
	local threatName, threatPos = nearestThreat(r.Position, radius)
	if not threatPos then
		ModMenu.Notify("Player Guard", "No players within range")
		return
	end
	local distance = math.clamp(ModMenu.State.numbers["protection.guardEscape"] or 150, 25, 1000)
	local dest = escapeDestination(r.Position, threatPos, nil, distance)
	if not dest then
		ModMenu.Notify("Player Guard", "No safe ground found")
		return
	end
	guardTeleport(r, dest)
	ModMenu.Notify("Player Guard", `Test escape from {threatName or "a player"}`)
end
end

-- ===== src\features\interaction.lua =====
do
--!strict
-- features/interaction.luau
-- Auto Click Detectors / Auto Touch Parts.
--
-- The old loops rebuilt Workspace:GetDescendants() on every interval (which
-- can be as low as 0.05s). They now share a small cache that is rebuilt at most
-- once every CACHE_TTL seconds; the per-interval work only walks the cached
-- list and skips destroyed entries.

local S = ModMenu.Services
local RunService = S.RunService
local Workspace = S.Workspace
local Players = S.Players

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Interaction = {}

local CACHE_TTL = 3

local clickDetectors: { any } = {}
local touchTransmitters: { any } = {}
local cacheBuiltAt = -math.huge

local function clearCache()
	cacheBuiltAt = -math.huge
	table.clear(clickDetectors)
	table.clear(touchTransmitters)
end
ModMenu.Features.Interaction.clearCache = clearCache

local function refreshCache()
	local now = os.clock()
	if now - cacheBuiltAt < CACHE_TTL then
		return
	end
	cacheBuiltAt = now
	table.clear(clickDetectors)
	table.clear(touchTransmitters)
	for _, descendant in Workspace:GetDescendants() do
		if descendant:IsA("ClickDetector") then
			table.insert(clickDetectors, descendant)
		elseif descendant:IsA("TouchTransmitter") then
			table.insert(touchTransmitters, descendant)
		end
	end
end

local function root(): BasePart?
	local lp = Players.LocalPlayer
	local c = lp and lp.Character
	return if c then c:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function interval(): number
	return math.max(0.05, ModMenu.State.numbers["interaction.interval"] or 1)
end

-- Executor global is missing: turn the toggle back off (UI included) and say so.
local function disableToggle(id: string, what: string)
	ModMenu.State.toggles[id] = false
	local syncers = (ModMenu.UI and ModMenu.UI.toggleSync and ModMenu.UI.toggleSync[id]) or {}
	for _, sync in syncers do
		pcall(sync, false)
	end
	pcall(ModMenu.Config.save)
	ModMenu.Notify("Interaction", what .. " is not supported by this executor")
end

ModMenu.Features.Interaction.clickDetectorLoop = function(enabled: boolean)
	local id = "interaction.clickDetectors"
	ModMenu.State.clearConnections(id)
	if not enabled then
		return
	end
	if type(fireclickdetector) ~= "function" then
		disableToggle(id, "fireclickdetector")
		return
	end
	clearCache()
	local fire = fireclickdetector :: any
	local acc = 0
	local announced = false
	local conn = RunService.Heartbeat:Connect(function(dt: number)
		acc += dt
		if acc < interval() then
			return
		end
		acc = 0
		refreshCache()
		local fired = 0
		for _, detector in clickDetectors do
			if detector.Parent then
				-- fireclickdetector(detector, distance: number?, clickOption?)
				pcall(fire, detector, 0)
				fired += 1
			end
		end
		if not announced then
			announced = true
			ModMenu.Notify("Interaction", string.format("Fired %d click detector(s)", fired))
		end
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end

ModMenu.Features.Interaction.touchInterestLoop = function(enabled: boolean)
	local id = "interaction.touch"
	ModMenu.State.clearConnections(id)
	if not enabled then
		return
	end
	if type(firetouchinterest) ~= "function" then
		disableToggle(id, "firetouchinterest")
		return
	end
	clearCache()
	local fire = firetouchinterest :: any
	local acc = 0
	local announced = false
	local conn = RunService.Heartbeat:Connect(function(dt: number)
		acc += dt
		if acc < interval() then
			return
		end
		acc = 0
		refreshCache()
		local r = root()
		local lp = Players.LocalPlayer
		local char = lp and lp.Character
		local fired = 0
		for _, transmitter in touchTransmitters do
			local part = transmitter.Parent
			if part and part:IsA("BasePart") then
				-- Never fire touch events on our own character.
				if not (char and (part == char or part:IsDescendantOf(char))) then
					local toucher = if r and r.Parent then r else part
					-- Signature is (partBeingTouched, toucher, state).
					pcall(fire, part, toucher, 0) -- touch begin
					pcall(fire, part, toucher, 1) -- touch end
					fired += 1
				end
			end
		end
		if not announced then
			announced = true
			ModMenu.Notify("Interaction", string.format("Touched %d part(s)", fired))
		end
	end)
	table.insert(ModMenu.State.getConnections(id), conn)
end
end

-- ===== src\features\misc.lua =====
do
--!strict
-- features/misc.luau
local S = ModMenu.Services
local StarterGui = S.StarterGui

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Misc = {}

ModMenu.Features.Misc.toggleCoreGui = function(guiType: string, enabled: boolean)
	local ok, core = pcall(function()
		return Enum.CoreGuiType[guiType]
	end)
	if ok and core then
		StarterGui:SetCoreGuiEnabled(core, enabled)
	end
end

ModMenu.State.hiddenGuis = ModMenu.State.hiddenGuis or {}

local function hideGuiChild(child: Instance)
	if child:IsA("ScreenGui") and child ~= ModMenu.Menu.ScreenGui and child.Enabled then
		ModMenu.State.hiddenGuis[child] = true
		child.Enabled = false
	end
end

ModMenu.Features.Misc.hideAllGuis = function(enabled: boolean)
	-- Hides other PlayerGui children (best-effort, reversible). Only GUIs we
	-- actually disabled are re-enabled, so a GUI that started disabled stays off.
	local id = "misc.hideGuis"
	ModMenu.State.clearConnections(id)
	local lp = S.Players.LocalPlayer
	if not lp then return end
	local pg = lp:FindFirstChild("PlayerGui")
	if not pg then return end
	if enabled then
		for _, child in pg:GetChildren() do
			hideGuiChild(child)
		end
		-- Keep hiding GUIs added later (new menus, and GUIs recreated on respawn).
		table.insert(ModMenu.State.getConnections(id), pg.ChildAdded:Connect(hideGuiChild))
	else
		for gui in ModMenu.State.hiddenGuis do
			if gui and gui.Parent then
				gui.Enabled = true
			end
		end
		table.clear(ModMenu.State.hiddenGuis)
	end
end
end

-- ===== src\features\dex_core.lua =====
do
--!strict
-- features/dex_core.lua
-- Pure model/helper layer for the 0.8.2 Sakura Dex explorer.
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
end

-- ===== src\features\dex_ui.lua =====
do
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
end

-- ===== src\features\dex.lua =====
do
--!strict
-- features/dex.lua
-- Toggleable, self-contained Dex explorer (0.8.2).
--
-- History/rationale:
--   * 0.7.1 loaded an embedded Dex 2.x payload from dex.lua. That payload
--     fetched the Roblox API dump + ReflectionMetadata at runtime, so Properties
--     was empty when either request failed and its service list was incomplete.
--   * 0.8.0 builds the explorer from features/dex_core.lua + dex_ui.lua. No
--     remote code or API dump is downloaded; the tree and property fallback work
--     offline. Dex++ 3.0 (local reference dex++/out.lua) informed the window
--     layout/interaction but is not executed by the build or tests.
--   * 0.8.1 hardens live refresh (self-GUI filtering, branch-local invalidation),
--     real EnumType resolution, full-fidelity editing, selection by Instance,
--     focused-editor/scroll preservation, per-type editability, row caps,
--     getproperties map/list handling, search fixes and malformed-handle isOpen.
--   * 0.8.2 fixes the live startup crash caused by Theme.stroke being a helper
--     function that overwrote the similarly named Color3 theme value.
--
-- Ownership rules (kept from 0.7.1):
--   * Never sweep generic names like "Window", "Context", "MainMenu" or "Intro".
--     A game GUI with one of those names must never be destroyed.
--   * The native window is a uniquely-named ScreenGui tagged with the
--     "ModMenuDexOwned" attribute. Cleanup destroys only the current handle and
--     GUIs carrying that exact attribute under Dex's candidate holders. The
--     attribute survives a crashed run, so the next open/close can adopt the
--     leftover without touching foreign GUIs.
--   * Loads are serialized with a generation counter: a superseded or
--     toggled-off load destroys only the GUI it created, and a new request waits
--     behind the in-flight one instead of stacking two explorers.
local S = ModMenu.Services
local Players = S.Players

local OWNER_ATTRIBUTE = "ModMenuDexOwned"

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Dex = ModMenu.Features.Dex or {}

local Dex = ModMenu.Features.Dex

local dexLoaded = false
local dexGen = 0
local loading = false
local pendingOpen = false
local currentHandle: any = nil
-- ScreenGuis created by the current run (native handle and any tagged helpers).
local trackedGuis: { [Instance]: boolean } = {}

local function candidateParents(): { Instance }
	local parents: { Instance } = {}
	if type(gethui) == "function" then
		local ok, ui = pcall(gethui)
		if ok and ui and typeof(ui) == "Instance" then
			table.insert(parents, ui)
		end
	end
	local okCore, coreGui = pcall(function()
		return game:GetService("CoreGui")
	end)
	if okCore and coreGui and typeof(coreGui) == "Instance" then
		table.insert(parents, coreGui)
	end
	local lp = Players.LocalPlayer
	if lp then
		local okPg, pg = pcall(function()
			return lp:FindFirstChild("PlayerGui")
		end)
		if okPg and pg then
			table.insert(parents, pg)
		end
	end
	return parents
end

local function isOwned(gui: Instance): boolean
	local ok, value = pcall(function()
		return gui:GetAttribute(OWNER_ATTRIBUTE)
	end)
	return ok and value == true
end

local function markOwned(gui: Instance)
	trackedGuis[gui] = true
	pcall(function()
		gui:SetAttribute(OWNER_ATTRIBUTE, true)
	end)
end

-- Adopt only GUIs carrying our attribute. This is intentionally not a name
-- check: a foreign "Window"/"MainMenu"/"SakuraDexExplorer" is never swept.
local function adoptTaggedGuis()
	for _, parent in candidateParents() do
		local ok, descendants = pcall(function()
			return parent:GetDescendants()
		end)
		if ok and descendants then
			for _, child in descendants do
				local okIsA, isScreenGui = pcall(function()
					return child:IsA("ScreenGui")
				end)
				if okIsA and isScreenGui and isOwned(child) then
					trackedGuis[child] = true
				end
			end
		end
	end
end

local function safeParent(instance: any): any
	if instance == nil then
		return nil
	end
	local ok, parent = pcall(function()
		return instance.Parent
	end)
	return if ok then parent else nil
end

local function handleGui(handle: any): any
	if type(handle) ~= "table" then
		return nil
	end
	local okGui, gui = pcall(function()
		return handle.Gui
	end)
	if okGui and gui ~= nil then
		return gui
	end
	-- Parent fallback: a partially-mocked/malformed handle may expose Root but
	-- not Gui. Walk up a bounded chain looking for the ScreenGui.
	local okRoot, root = pcall(function()
		return handle.Root
	end)
	if okRoot and root ~= nil then
		local current = root
		for _ = 1, 8 do
			local parent = safeParent(current)
			if parent == nil then
				break
			end
			local okIsa, isScreen = pcall(function()
				return parent:IsA("ScreenGui")
			end)
			if okIsa and isScreen then
				return parent
			end
			current = parent
		end
		return root
	end
	return nil
end

local function isMounted(instance: any): boolean
	if instance == nil then
		return false
	end
	local okParent, parent = pcall(function()
		return instance.Parent
	end)
	if okParent and parent ~= nil then
		return true
	end
	-- Some executors protect Parent reads; IsDescendantOf still answers whether
	-- the GUI is in the DataModel.
	local okDescendant, descendant = pcall(function()
		return instance:IsDescendantOf(game)
	end)
	return okDescendant and descendant == true
end

local function destroyHandle(handle: any)
	if type(handle) ~= "table" then
		return
	end
	local okDestroy, destroy = pcall(function()
		return handle.Destroy
	end)
	if okDestroy and type(destroy) == "function" then
		pcall(destroy, handle)
		return
	end
	local gui = handleGui(handle)
	if gui ~= nil then
		pcall(function()
			gui:Destroy()
		end)
	end
end

local function removeAllDexGuis()
	local all: { Instance } = {}
	for gui in trackedGuis do
		all[#all + 1] = gui
	end
	table.clear(trackedGuis)
	adoptTaggedGuis()
	for gui in trackedGuis do
		all[#all + 1] = gui
	end
	table.clear(trackedGuis)
	for _, gui in all do
		pcall(function()
			gui:Destroy()
		end)
	end
end

local clearDexToggle = function()
	local Actions = ModMenu.Actions
	if Actions and type(Actions.clearToggle) == "function" then
		pcall(Actions.clearToggle, "utility.dex")
	end
end

local function defaultBuilder(): any
	local ui = ModMenu.Features and ModMenu.Features.DexUI
	if not ui or type(ui.mount) ~= "function" then
		error("Dex UI module is not loaded")
	end
	return ui.mount({
		OnClose = function()
			-- The close button is a user action: turn the owning toggle off and
			-- tear down the window. clearToggle in close() syncs the widget.
			Dex.close()
			ModMenu.Notify("Dex Explorer", "Closed.")
		end,
	})
end

Dex.isOpen = function(): boolean
	adoptTaggedGuis()
	local gui = handleGui(currentHandle)
	if gui ~= nil and isMounted(gui) then
		return true
	end
	for trackedGui in trackedGuis do
		if isMounted(trackedGui) then
			return true
		end
	end
	return false
end

function Dex.close()
	pendingOpen = false
	dexGen += 1
	local handle = currentHandle
	currentHandle = nil
	destroyHandle(handle)
	removeAllDexGuis()
	dexLoaded = false
	clearDexToggle()
end

local requestLoad: () -> ()

requestLoad = function()
	if dexLoaded and Dex.isOpen() then
		return -- already running; avoid stacking a second copy
	end

	-- Supersede whatever is current or in flight, then drop every GUI it made.
	dexGen += 1
	local handle = currentHandle
	currentHandle = nil
	destroyHandle(handle)
	removeAllDexGuis()
	dexLoaded = false

	if loading then
		-- A load is already in flight: it sees the generation bump, cleans up
		-- its own GUI and re-runs this request once it finishes. Two loads never
		-- overlap, so a slow run cannot destroy the newer run's window.
		pendingOpen = true
		return
	end

	loading = true
	local gen = dexGen
	task.spawn(function()
		local builder = Dex._builder or defaultBuilder
		local ok, result = pcall(builder)
		if ok then
			currentHandle = result
			if type(result) == "table" and result.Gui then
				markOwned(result.Gui)
			end
			-- The default UI tags its root during mount. Adopt it explicitly so
			-- a builder that creates tagged helper GUIs is covered too.
			adoptTaggedGuis()
		end
		loading = false

		if gen ~= dexGen then
			-- Superseded (or toggled off) while the builder was running.
			if ok then
				currentHandle = nil
				destroyHandle(result)
			end
			removeAllDexGuis()
			dexLoaded = false
		elseif ok then
			dexLoaded = true
			ModMenu.Notify("Dex Explorer", "Opened.")
		else
			-- A failed build must not leave a half-created window or a lit
			-- toggle behind.
			if currentHandle then
				destroyHandle(currentHandle)
				currentHandle = nil
			end
			removeAllDexGuis()
			dexLoaded = false
			clearDexToggle()
			ModMenu.Notify("Dex Explorer", "Failed to load: " .. tostring(result))
		end

		if pendingOpen then
			pendingOpen = false
			requestLoad()
		end
	end)
end

Dex.open = function()
	requestLoad()
end

-- Toggle entry point: pass true to open, false to close.
Dex.toggle = function(state: boolean)
	if state then
		Dex.open()
	else
		Dex.close()
		ModMenu.Notify("Dex Explorer", "Closed.")
	end
end

-- Test/diagnostic hooks. `_builder` is intentionally explicit: tests replace
-- it with a fake handle; production never downloads or executes remote code.
Dex._builder = nil
Dex.getHandle = function(): any
	return currentHandle
end
Dex._trackedCount = function(): number
	adoptTaggedGuis()
	local count = 0
	for _ in trackedGuis do
		count += 1
	end
	return count
end

-- A crashed previous run may have left an attributed GUI behind. Re-executing
-- the menu is the natural cleanup point; this still only touches our tag.
pcall(removeAllDexGuis)
end

-- ===== src\features\reviz.lua =====
do
--!strict
-- features/reviz.luau
-- Toggleable SakuraVibes999's Reviz Admin: fetches the script from the repo on
-- enable and runs it through loadstring, then calls the unload hook the script
-- exposes (getgenv().RevizAdminUnload) on disable. The script is reload-safe:
-- running it again unloads the previous run, so activating twice never stacks
-- bars.
--
-- Ownership hardening (0.7.1): the payload creates generically named GUIs
-- ("RevizAdmin", "RevizAdminCMDS", "RevizAdminIntro" - but also intros and
-- command bars with names games commonly use). We never destroy by recursive
-- name lookup. A before/after snapshot of the candidate containers is diffed
-- after the chunk runs; only NEW top-level GUIs are adopted and tagged with
-- "ModMenuRevizOwned". Later runs adopt the tag, never a foreign name match.
-- Loads are serialized with a loading/pending flag like Dex, so two slow
-- fetches cannot destroy each other's GUIs.
local S = ModMenu.Services
local Players = S.Players

local REVIZ_URL = ModMenu.Config.repoBase .. "reviz.lua"
local OWNER_ATTRIBUTE = "ModMenuRevizOwned"

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Reviz = {}

local revizLoaded = false
local revizGen = 0
local loading = false
local pendingOpen = false
local trackedGuis: { [Instance]: boolean } = {}

local function candidateParents(): { Instance }
	local parents: { Instance } = {}
	if gethui then
		local ok, ui = pcall(gethui)
		if ok and ui and ui:IsA("Instance") then
			table.insert(parents, ui)
		end
	end
	local okCore, coreGui = pcall(function() return game:GetService("CoreGui") end)
	if okCore and coreGui then
		table.insert(parents, coreGui)
	end
	local lp = Players.LocalPlayer
	if lp then
		local pg = lp:FindFirstChild("PlayerGui")
		if pg then
			table.insert(parents, pg)
		end
	end
	return parents
end

-- Every GUI object currently under the candidate containers. The snapshot is
-- what makes cleanup name-independent: a pre-existing game GUI is in `before`
-- and can never be adopted.
local function collectGuis(): { [Instance]: boolean }
	local set: { [Instance]: boolean } = {}
	for _, parent in candidateParents() do
		local ok, descendants = pcall(function() return parent:GetDescendants() end)
		if ok then
			for _, child in descendants do
				if child:IsA("ScreenGui") or child:IsA("GuiObject") then
					set[child] = true
				end
			end
		end
	end
	return set
end

local function isOwned(gui: Instance): boolean
	if trackedGuis[gui] then
		return true
	end
	local ok, value = pcall(function()
		return gui:GetAttribute(OWNER_ATTRIBUTE)
	end)
	if ok and value == true then
		return true
	end
	-- The payload tags every ScreenGui it creates ("RevizOwned"). Recognising
	-- that marker lets cleanup adopt helpers created after the load snapshot.
	local okPayload, payloadValue = pcall(function()
		return gui:GetAttribute("RevizOwned")
	end)
	return okPayload and payloadValue == true
end

local function markOwned(gui: Instance)
	trackedGuis[gui] = true
	pcall(function()
		gui:SetAttribute(OWNER_ATTRIBUTE, true)
	end)
end

local function adoptOwnedGuis()
	for _, parent in candidateParents() do
		local ok, descendants = pcall(function() return parent:GetDescendants() end)
		if ok then
			for _, child in descendants do
				if (child:IsA("ScreenGui") or child:IsA("GuiObject")) and isOwned(child) then
					trackedGuis[child] = true
				end
			end
		end
	end
end

-- Adopt only GUIs that did not exist before the load and are parented directly
-- to one of the candidate containers (the payload's top-level bars).
local function trackNewGuis(before: { [Instance]: boolean }): { Instance }
	local created: { Instance } = {}
	local candidates: { [Instance]: boolean } = {}
	for _, parent in candidateParents() do
		candidates[parent] = true
	end
	local after = collectGuis()
	for gui in after do
		if not before[gui] and (gui:IsA("ScreenGui") or gui:IsA("GuiObject")) and candidates[gui.Parent] then
			markOwned(gui)
			created[#created + 1] = gui
		end
	end
	return created
end

local function removeGuis(guis: { Instance })
	for _, gui in guis do
		trackedGuis[gui] = nil
		pcall(function() gui:Destroy() end)
	end
end

ModMenu.Features.Reviz.isOpen = function(): boolean
	adoptOwnedGuis()
	for gui in trackedGuis do
		if gui.Parent ~= nil then
			return true
		end
	end
	return false
end

-- Call the script's own unload hook (stored in getgenv/_G) and destroy only
-- the GUIs this module adopted.
local function unloadExisting()
	local hook
	-- The payload writes the hook to _G (and getgenv). Real's getgenv() views are
	-- not table-stable, so prefer the plain global and only fall back to getgenv.
	if type(_G) == "table" and type(_G.RevizAdminUnload) == "function" then
		hook = _G.RevizAdminUnload
	end
	if type(hook) ~= "function" then
		local okEnv, env = pcall(function() return getgenv() end)
		if okEnv and type(env) == "table" and type(env.RevizAdminUnload) == "function" then
			hook = env.RevizAdminUnload
		end
	end
	if type(hook) == "function" then
		pcall(hook)
	end
	adoptOwnedGuis()
	local all: { Instance } = {}
	for gui in trackedGuis do
		all[#all + 1] = gui
	end
	table.clear(trackedGuis)
	removeGuis(all)
	revizLoaded = false
end

local function clearRevizToggle()
	local Actions = ModMenu.Actions
	if Actions and type(Actions.clearToggle) == "function" then
		pcall(Actions.clearToggle, "utility.reviz")
	end
end

ModMenu.Features.Reviz.close = function()
	pendingOpen = false
	revizGen += 1
	unloadExisting()
	ModMenu.Notify("SakuraVibes999's Reviz Admin", "Closed.")
end

local requestOpen: () -> ()

requestOpen = function()
	if revizLoaded and ModMenu.Features.Reviz.isOpen() then
		return -- already running; avoid stacking a second copy
	end

	revizGen += 1
	unloadExisting()
	if loading then
		pendingOpen = true
		return
	end

	loading = true
	local gen = revizGen
	task.spawn(function()
		local before = collectGuis()
		local ok, err = pcall(function()
			local source = game:HttpGet(REVIZ_URL, true)
			local chunk = loadstring(source)
			if not chunk then
				error("failed to compile reviz.lua")
			end
			chunk()
		end)
		local created = trackNewGuis(before)
		loading = false

		if gen ~= revizGen then
			-- Toggled off while the payload was still loading: undo only the
			-- GUIs this generation created.
			removeGuis(created)
			revizLoaded = false
		elseif not ok then
			removeGuis(created)
			revizLoaded = false
			clearRevizToggle()
			warn("[ModMenu] Reviz load failed: " .. tostring(err))
			ModMenu.Notify("SakuraVibes999's Reviz Admin", "Failed to load: " .. tostring(err))
		else
			revizLoaded = true
			-- A finished chunk with no GUI means it ran but could not parent its
			-- ScreenGui anywhere. Treat it as a failure and clear the toggle.
			if ModMenu.Features.Reviz.isOpen() then
				ModMenu.Notify("SakuraVibes999's Reviz Admin", "Loaded. Press ; for the command bar.")
			else
				removeGuis(created)
				revizLoaded = false
				clearRevizToggle()
				warn("[ModMenu] reviz.lua ran but no RevizAdmin GUI was found")
				ModMenu.Notify("SakuraVibes999's Reviz Admin", "Failed: no command bar appeared (see console).")
			end
		end

		if pendingOpen then
			pendingOpen = false
			requestOpen()
		end
	end)
end

ModMenu.Features.Reviz.open = function()
	requestOpen()
end

-- Toggle entry point: pass true to load, false to unload.
ModMenu.Features.Reviz.toggle = function(state: boolean)
	if state then
		ModMenu.Features.Reviz.open()
	else
		ModMenu.Features.Reviz.close()
	end
end

-- A re-executed menu may leave a previous SakuraVibes999's Reviz running; clean
-- it up on load. init.luau re-activates it afterwards if the saved toggle is on.
unloadExisting()
end

-- ===== src\features\shattervast.lua =====
do
--!strict
-- features/shattervast.luau
-- Toggleable Grac3Haz3Lion's ShatterVast Admin: fetches the improved script
-- from the repo on enable and runs it through loadstring, then calls the unload
-- hook the script exposes (getgenv().ShatterVastUnload) on disable. The script
-- unloads any previous run before loading, so activating it never stacks
-- command bars.
--
-- Ownership hardening (0.7.1): ShatterVast's own GUI names ("CommandBar",
-- "Notification", "Intro", "InfoGUIv2") are extremely common in games, so a
-- recursive name sweep is unsafe. We snapshot the candidate containers before
-- the load, diff afterwards, adopt only new top-level GUIs, tag them with
-- "ModMenuShatterVastOwned", and later adopt that tag instead of names.
-- Concurrent loads are serialized with a loading/pending flag.
local S = ModMenu.Services
local Players = S.Players

local SHATTERVAST_URL = ModMenu.Config.repoBase .. "shattervast.lua"
local OWNER_ATTRIBUTE = "ModMenuShatterVastOwned"

ModMenu.Features = ModMenu.Features or {}
ModMenu.Features.Shattervast = {}

local shattervastLoaded = false
local shattervastGen = 0
local loading = false
local pendingOpen = false
local trackedGuis: { [Instance]: boolean } = {}

local function candidateParents(): { Instance }
	local parents: { Instance } = {}
	if gethui then
		local ok, ui = pcall(gethui)
		if ok and ui and ui:IsA("Instance") then
			table.insert(parents, ui)
		end
	end
	local okCore, coreGui = pcall(function() return game:GetService("CoreGui") end)
	if okCore and coreGui then
		table.insert(parents, coreGui)
	end
	local lp = Players.LocalPlayer
	if lp then
		local pg = lp:FindFirstChild("PlayerGui")
		if pg then
			table.insert(parents, pg)
		end
	end
	return parents
end

local function collectGuis(): { [Instance]: boolean }
	local set: { [Instance]: boolean } = {}
	for _, parent in candidateParents() do
		local ok, descendants = pcall(function() return parent:GetDescendants() end)
		if ok then
			for _, child in descendants do
				if child:IsA("ScreenGui") or child:IsA("GuiObject") then
					set[child] = true
				end
			end
		end
	end
	return set
end

local function isOwned(gui: Instance): boolean
	if trackedGuis[gui] then
		return true
	end
	local ok, value = pcall(function()
		return gui:GetAttribute(OWNER_ATTRIBUTE)
	end)
	if ok and value == true then
		return true
	end
	-- The payload tags every ScreenGui it creates ("ShatterVastOwned"),
	-- including notifications/intros created after the load snapshot.
	local okPayload, payloadValue = pcall(function()
		return gui:GetAttribute("ShatterVastOwned")
	end)
	return okPayload and payloadValue == true
end

local function markOwned(gui: Instance)
	trackedGuis[gui] = true
	pcall(function()
		gui:SetAttribute(OWNER_ATTRIBUTE, true)
	end)
end

local function adoptOwnedGuis()
	for _, parent in candidateParents() do
		local ok, descendants = pcall(function() return parent:GetDescendants() end)
		if ok then
			for _, child in descendants do
				if (child:IsA("ScreenGui") or child:IsA("GuiObject")) and isOwned(child) then
					trackedGuis[child] = true
				end
			end
		end
	end
end

local function trackNewGuis(before: { [Instance]: boolean }): { Instance }
	local created: { Instance } = {}
	local candidates: { [Instance]: boolean } = {}
	for _, parent in candidateParents() do
		candidates[parent] = true
	end
	local after = collectGuis()
	for gui in after do
		if not before[gui] and (gui:IsA("ScreenGui") or gui:IsA("GuiObject")) and candidates[gui.Parent] then
			markOwned(gui)
			created[#created + 1] = gui
		end
	end
	return created
end

local function removeGuis(guis: { Instance })
	for _, gui in guis do
		trackedGuis[gui] = nil
		pcall(function() gui:Destroy() end)
	end
end

ModMenu.Features.Shattervast.isOpen = function(): boolean
	adoptOwnedGuis()
	for gui in trackedGuis do
		if gui.Parent ~= nil then
			return true
		end
	end
	return false
end

-- Call the script's own unload hook (getgenv/_G) and destroy only adopted GUIs.
local function unloadExisting()
	local hook
	local okEnv, env = pcall(function() return getgenv() end)
	if okEnv and type(env) == "table" then
		hook = env.ShatterVastUnload
	end
	if type(hook) ~= "function" and type(_G) == "table" then
		hook = _G.ShatterVastUnload
	end
	if type(hook) == "function" then
		pcall(hook)
	end
	adoptOwnedGuis()
	local all: { Instance } = {}
	for gui in trackedGuis do
		all[#all + 1] = gui
	end
	table.clear(trackedGuis)
	removeGuis(all)
	shattervastLoaded = false
end

local function clearShattervastToggle()
	local Actions = ModMenu.Actions
	if Actions and type(Actions.clearToggle) == "function" then
		pcall(Actions.clearToggle, "utility.shattervast")
	end
end

ModMenu.Features.Shattervast.close = function()
	pendingOpen = false
	shattervastGen += 1
	unloadExisting()
	ModMenu.Notify("Grac3Haz3Lion's ShatterVast Admin", "Closed.")
end

local requestOpen: () -> ()

requestOpen = function()
	if shattervastLoaded and ModMenu.Features.Shattervast.isOpen() then
		return -- already running; avoid stacking a second copy
	end

	shattervastGen += 1
	unloadExisting()
	if loading then
		pendingOpen = true
		return
	end

	loading = true
	local gen = shattervastGen
	task.spawn(function()
		local before = collectGuis()
		local ok, err = pcall(function()
			local source = game:HttpGet(SHATTERVAST_URL, true)
			local chunk = loadstring(source)
			if not chunk then
				error("failed to compile shattervast.lua")
			end
			chunk()
		end)
		local created = trackNewGuis(before)
		loading = false

		if gen ~= shattervastGen then
			removeGuis(created)
			shattervastLoaded = false
		elseif not ok then
			removeGuis(created)
			shattervastLoaded = false
			clearShattervastToggle()
			warn("[ModMenu] ShatterVast load failed: " .. tostring(err))
			ModMenu.Notify("Grac3Haz3Lion's ShatterVast Admin", "Failed to load: " .. tostring(err))
		elseif not ModMenu.Features.Shattervast.isOpen() then
			-- Ran, but nothing appeared: clear the toggle instead of leaving a
			-- permanently "on" switch with no UI.
			removeGuis(created)
			shattervastLoaded = false
			clearShattervastToggle()
			warn("[ModMenu] shattervast.lua ran but no GUI was found")
			ModMenu.Notify("Grac3Haz3Lion's ShatterVast Admin", "Failed: no command bar appeared (see console).")
		else
			shattervastLoaded = true
			ModMenu.Notify("Grac3Haz3Lion's ShatterVast Admin", "Loaded. Press ; for the command bar.")
		end

		if pendingOpen then
			pendingOpen = false
			requestOpen()
		end
	end)
end

ModMenu.Features.Shattervast.open = function()
	requestOpen()
end

-- Toggle entry point: pass true to load, false to unload.
ModMenu.Features.Shattervast.toggle = function(state: boolean)
	if state then
		ModMenu.Features.Shattervast.open()
	else
		ModMenu.Features.Shattervast.close()
	end
end

-- A re-executed menu may leave a previous Grac3Haz3Lion's ShatterVast running;
-- clean it up on load. init.luau re-activates it afterwards if the toggle is on.
unloadExisting()
end

-- ===== src\features\commandset.lua =====
do
--!strict
-- features/commandset.luau
-- Registers every menu feature with the command registry, including familiar
-- Infinite Yield style aliases. Handlers reuse the same feature functions and
-- Actions state hub the widgets use, so a command and a click stay in sync.
--
-- No handler evaluates Lua; each one resolves a specific feature function.

local F = ModMenu.Features
local A = ModMenu.Actions
local C = ModMenu.Commands
local S = ModMenu.Services

-- Robust partial-name resolution: exact Name/DisplayName first, then a unique
-- prefix/substring. Ambiguous queries return an error listing the candidates
-- instead of silently picking the first player.
local function findPlayer(query: string?): (Player?, string?)
	return ModMenu.Players.resolve(query, S.Players:GetPlayers(), S.Players.LocalPlayer)
end

local function rootPart(): BasePart?
	local lp = S.Players.LocalPlayer
	local char = lp and lp.Character
	return if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

-- Same bypass window the menu's own teleports use, so Anti-Teleport never
-- reverts a command teleport.
local function bypass(seconds: number?)
	local protection = F.Protection
	if protection and type(protection.bypass) == "function" then
		pcall(protection.bypass, seconds or 1)
	end
end

local function teleportTo(position: Vector3, what: string): (boolean, string)
	local root = rootPart()
	if not root then
		return false, "No character to teleport"
	end
	bypass(1)
	root.CFrame = CFrame.new(position)
	return true, "Teleported to " .. what
end

local function regToggle(name: string, id: string, label: string, description: string, aliases: { string }?, group: string?)
	C.register({
		name = name,
		aliases = aliases or {},
		group = group or "Features",
		description = description,
		usage = name .. " [on|off]",
		args = { { name = "state", type = "boolean", required = false, default = true } },
		run = function(ctx: any): (boolean, string)
			local value = ctx.args.state ~= false
			A.setToggle(id, value)
			-- Some features disable themselves when the executor lacks a
			-- capability (anti-idle, click/touch loops). Report the real state
			-- instead of claiming ON after it switched itself back off.
			if A.getToggle(id) ~= value then
				return false, string.format("%s could not be enabled (see notification)", label)
			end
			return true, string.format("%s %s", label, if value then "ON" else "OFF")
		end,
	})
end

local function regNumber(name: string, id: string, label: string, description: string, min: number, max: number, aliases: { string }?, group: string?)
	C.register({
		name = name,
		aliases = aliases or {},
		group = group or "Features",
		description = description,
		usage = string.format("%s <%g-%g>", name, min, max),
		args = { { name = "value", type = "number", required = true, min = min, max = max } },
		run = function(ctx: any): (boolean, string)
			local ok, value = A.setNumber(id, ctx.args.value)
			if not ok then
				return false, "Invalid value for " .. label
			end
			return true, string.format("%s = %g", label, value)
		end,
	})
end

-- ---------------------------------------------------------------------------
-- Movement
-- ---------------------------------------------------------------------------

regToggle("fly", "movement.fly", "Fly", "Camera-relative flight (WASD, Space/Shift for altitude).", { "flight" }, "Movement")
regToggle("noclip", "movement.noclip", "Noclip", "Disable collision on your character parts.", { "clip" }, "Movement")
regToggle("float", "movement.float", "Float Platform", "Hover in place with a BodyPosition.", { "floatplatform" }, "Movement")
regToggle("clicktp", "utility.clickTP", "Click Teleport", "Teleport to the part under your cursor on click.", { "clickteleport" }, "Movement")
regNumber("speed", "player.walkspeed", "WalkSpeed", "Set your Humanoid WalkSpeed.", 0, 200, { "ws", "walkspeed" }, "Movement")
regNumber("jump", "player.jumppower", "JumpPower", "Set your Humanoid JumpPower (forces power mode).", 0, 200, { "jp", "jumppower" }, "Movement")
regNumber("gravity", "player.gravity", "Gravity", "Set Workspace.Gravity.", 0, 300, { "grav" }, "Movement")
regNumber("hipheight", "character.hipHeight", "HipHeight", "Set your Humanoid HipHeight.", 0, 10, { "hh" }, "Movement")
regNumber("flyspeed", "movement.flySpeed", "Fly Speed", "Set the Fly velocity.", 10, 250, { "fs" }, "Movement")

C.register({
	name = "resetmovement",
	aliases = { "rm", "resetmove" },
	group = "Movement",
	description = "Restore WalkSpeed/JumpPower/HipHeight/Gravity and clear touched sliders.",
	usage = "resetmovement",
	run = function(): (boolean, string)
		F.Movement.resetMovement()
		return true, "Movement restored"
	end,
})

-- ---------------------------------------------------------------------------
-- Visual / World
-- ---------------------------------------------------------------------------

regToggle("fullbright", "visual.fullbright", "Fullbright", "Brightness 2, shadows off, clear fog.", { "fb" }, "Visual")
regToggle("fog", "visual.removeFog", "Remove Fog", "Remove distance fog (Lighting state is shared with Fullbright/Anti-Lag).", { "removefog", "rf" }, "Visual")
regToggle("esp", "visual.esp", "Player ESP", "Highlight other players.", { "highlights" }, "Visual")
regToggle("espoutline", "visual.espOutline", "ESP Outline", "Draw the ESP outline (off keeps only the fill).", {}, "Visual")
regToggle("espteam", "visual.espTeamCheck", "ESP Team Check", "Hide ESP for players on your own team.", { "teamcheck" }, "Visual")
regToggle("espnames", "visual.espNames", "ESP Names", "Show player names above ESP targets.", { "espname" }, "Visual")
regToggle("esphealth", "visual.espHealth", "ESP Health", "Show target health above ESP targets.", {}, "Visual")
regToggle("espdistlabel", "visual.espDistance", "ESP Distance Label", "Show distance in studs above ESP targets.", { "esplabeldistance" }, "Visual")
regNumber("espdist", "visual.espMaxDistance", "ESP Max Distance", "Only draw ESP within this distance (0 = unlimited).", 0, 5000, { "espdistance", "espdrawdistance" }, "Visual")
regNumber("espfill", "visual.espFillTransparency", "ESP Fill Transparency", "Highlight fill transparency (0 = solid, 1 = invisible).", 0, 1, { "espfilltransparency" }, "Visual")
regNumber("fov", "visual.fov", "Field of View", "Set the camera FieldOfView.", 40, 120, { "fieldofview" }, "Visual")
regNumber("clocktime", "visual.clock", "Clock Time", "Set Lighting.ClockTime (Fullbright overrides while on).", 0, 24, { "clock" }, "Visual")
regToggle("antilag", "world.antiLag", "Anti-Lag", "Drop rendering quality and share the clear-fog Lighting state.", { "lowgraphics", "lag" }, "World")
regToggle("antiidle", "qol.antiIdle", "Anti-Idle", "Send periodic VirtualUser activity so the server idle kick never fires.", { "idle" }, "World")
regNumber("antiidleinterval", "qol.antiIdleInterval", "Anti-Idle Interval", "Seconds between anti-idle activity pulses.", 5, 300, { "idleinterval" }, "World")

C.register({
	name = "rejoin",
	aliases = { "rj" },
	group = "World",
	description = "Rejoin the current server (queues the loader when the executor supports it).",
	usage = "rejoin",
	run = function(): (boolean, string)
		return F.Teleport.rejoin()
	end,
})

C.register({
	name = "jobid",
	aliases = { "serverid", "getjobid" },
	group = "World",
	description = "Show the current server JobId.",
	usage = "jobid",
	run = function(): (boolean, string)
		return F.QoL.jobId()
	end,
})

C.register({
	name = "serverinfo",
	aliases = { "server" },
	group = "World",
	description = "Show PlaceId, JobId, place version and player count.",
	usage = "serverinfo",
	run = function(): (boolean, string)
		return F.QoL.serverInfo()
	end,
})

C.register({
	name = "copyjobid",
	aliases = { "copyserverid", "copyjob" },
	group = "World",
	description = "Copy the current JobId to the clipboard.",
	usage = "copyjobid",
	run = function(): (boolean, string)
		return F.QoL.copyJobId()
	end,
})

C.register({
	name = "joinserver",
	aliases = { "joinjobid", "join" },
	group = "World",
	description = "Join a specific server JobId using TeleportService.",
	usage = "joinserver <jobId>",
	args = { { name = "jobId", type = "string", required = true } },
	run = function(ctx: any): (boolean, string)
		return F.QoL.joinJobId(ctx.args.jobId)
	end,
})

C.register({
	name = "hop",
	aliases = { "serverhop" },
	group = "World",
	description = "Ask Roblox for a fresh server of this place (no low-player filtering).",
	usage = "hop",
	run = function(): (boolean, string)
		return F.QoL.serverHop()
	end,
})

-- ---------------------------------------------------------------------------
-- Character
-- ---------------------------------------------------------------------------

regToggle("invisible", "character.invisible", "Invisible", "Hide every character part plus name/health display.", { "invis" }, "Character")
regToggle("platformstand", "character.platformStand", "Platform Stand", "Set Humanoid.PlatformStand.", { "pstand" }, "Character")
regToggle("nolimbs", "character.nolimbs", "No Limbs", "Hide all limbs without breaking Motor6Ds.", {}, "Character")
regToggle("noarms", "character.noarms", "No Arms", "Hide arm parts.", {}, "Character")
regToggle("nolegs", "character.nolegs", "No Legs", "Hide leg parts.", {}, "Character")
regToggle("blockhats", "character.blockHats", "Block Hats", "Hide accessories (classic meshes and modern MeshParts).", { "hats" }, "Character")

C.register({
	name = "view",
	aliases = { "spectate" },
	group = "Character",
	description = "Point the camera at another player (partial names allowed).",
	usage = "view <player>",
	args = { { name = "player", type = "rest", required = true } },
	run = function(ctx: any): (boolean, string)
		return F.PlayerUtil.view(ctx.args.player)
	end,
})

C.register({
	name = "unview",
	aliases = { "stopspectate" },
	group = "Character",
	description = "Return the camera to your own character.",
	usage = "unview",
	run = function(): (boolean, string)
		return F.PlayerUtil.unview()
	end,
})

C.register({
	name = "follow",
	aliases = { "track" },
	group = "Character",
	description = "Follow a player with the camera; stops when they leave or you unfollow.",
	usage = "follow <player>",
	args = { { name = "player", type = "rest", required = true } },
	run = function(ctx: any): (boolean, string)
		return F.PlayerUtil.follow(ctx.args.player)
	end,
})

C.register({
	name = "unfollow",
	aliases = { "nofollow", "stopfollow" },
	group = "Character",
	description = "Stop following and restore your own camera.",
	usage = "unfollow",
	run = function(): (boolean, string)
		return F.PlayerUtil.unfollow(true)
	end,
})

-- ---------------------------------------------------------------------------
-- Protection
-- ---------------------------------------------------------------------------

regToggle("antifling", "protection.antiFling", "Anti-Fling", "Zero runaway velocity and snap back to the last safe pose.", { "afl" }, "Protection")
regToggle("antiteleport", "protection.antiTeleport", "Anti-Teleport", "Revert single-frame moves larger than the threshold.", { "atl" }, "Protection")
regToggle("playerguard", "protection.playerGuard", "Player Guard", "Escape nearby players while AFK (raycast-validated destinations).", { "guard" }, "Protection")
regNumber("flingthreshold", "protection.flingThreshold", "Fling Threshold", "Linear velocity above this is treated as a fling.", 50, 5000, { "flingthresh" }, "Protection")
regNumber("tpmax", "protection.tpMaxStuds", "Teleport Threshold", "Max studs moved per frame before Anti-Teleport reverts.", 5, 500, { "teleportmax" }, "Protection")
regNumber("guardafk", "protection.guardAfk", "Guard AFK Time", "Seconds without input before Player Guard treats you as AFK.", 5, 300, {}, "Protection")
regNumber("guardradius", "protection.guardRadius", "Guard Radius", "Player Guard detection range in studs.", 5, 200, {}, "Protection")
regNumber("guardescape", "protection.guardEscape", "Guard Escape Distance", "Player Guard escape distance in studs.", 25, 1000, {}, "Protection")

C.register({
	name = "guardmode",
	group = "Protection",
	description = "Set Player Guard's trigger (AFK Only or Always).",
	usage = "guardmode <AFK Only|Always>",
	args = { { name = "mode", type = "choice", required = true, choices = { "AFK Only", "Always" } } },
	run = function(ctx: any): (boolean, string)
		local ok, value = A.setString("protection.guardMode", ctx.args.mode)
		if not ok then
			return false, tostring(value)
		end
		return true, "Player Guard trigger: " .. value
	end,
})

C.register({
	name = "guardtest",
	group = "Protection",
	description = "Run one Player Guard escape toward the nearest player.",
	usage = "guardtest",
	run = function(): (boolean, string)
		F.Protection.guardTest()
		return true, "Guard test triggered"
	end,
})

-- ---------------------------------------------------------------------------
-- Teleport
-- ---------------------------------------------------------------------------

C.register({
	name = "spawn",
	aliases = { "tpspawn" },
	group = "Teleport",
	description = "Teleport to the nearest SpawnLocation.",
	usage = "spawn",
	run = function(): (boolean, string)
		F.Teleport.toSpawn()
		return true, "Teleporting to spawn..."
	end,
})

C.register({
	name = "copypos",
	aliases = { "copyposition", "pos" },
	group = "Teleport",
	description = "Copy your current position to the clipboard (or print it).",
	usage = "copypos",
	run = function(): (boolean, string)
		local root = rootPart()
		if not root then
			return false, "No character"
		end
		F.Teleport.copyPosition()
		local p = root.Position
		return true, string.format("%.2f, %.2f, %.2f", p.X, p.Y, p.Z)
	end,
})

C.register({
	name = "tp",
	aliases = { "goto" },
	group = "Teleport",
	description = "Teleport to a player, or to explicit coordinates.",
	usage = "tp <player> | tp <x> <y> <z>",
	allowExtra = true,
	run = function(ctx: any): (boolean, string)
		local tokens = ctx.tokens
		if #tokens == 3 then
			local x = tonumber(tokens[1])
			local y = tonumber(tokens[2])
			local z = tonumber(tokens[3])
			if x and y and z and x == x and y == y and z == z then
				return teleportTo(Vector3.new(x, y, z), string.format("%g, %g, %g", x, y, z))
			end
		end
		if #tokens == 0 then
			return false, "Usage: tp <player> | tp <x> <y> <z>"
		end
		return F.PlayerUtil.teleportTo(table.concat(tokens, " "))
	end,
})

C.register({
	name = "tppos",
	aliases = { "tpcoords" },
	group = "Teleport",
	description = "Teleport to explicit world coordinates.",
	usage = "tppos <x> <y> <z>",
	args = {
		{ name = "x", type = "number", required = true },
		{ name = "y", type = "number", required = true },
		{ name = "z", type = "number", required = true },
	},
	run = function(ctx: any): (boolean, string)
		local p = ctx.args
		return teleportTo(Vector3.new(p.x, p.y, p.z), string.format("%g, %g, %g", p.x, p.y, p.z))
	end,
})

C.register({
	name = "savepos",
	aliases = { "saveposition" },
	group = "Teleport",
	description = "Save your current position (optional name).",
	usage = "savepos [name]",
	args = { { name = "name", type = "rest", required = false } },
	run = function(ctx: any): (boolean, string)
		local root = rootPart()
		if not root then
			return false, "No character"
		end
		F.Movement.savePosition(ctx.args.name)
		return true, "Position saved"
	end,
})

C.register({
	name = "loadpos",
	aliases = { "loadposition" },
	group = "Teleport",
	description = "Teleport back to the saved position.",
	usage = "loadpos",
	run = function(): (boolean, string)
		if not ModMenu.State.savedPosition then
			return false, "No saved position (use savepos first)"
		end
		F.Movement.loadPosition()
		return true, "Teleported to saved position"
	end,
})

C.register({
	name = "savewp",
	aliases = { "savewaypoint", "wp" },
	group = "Teleport",
	description = "Save a named waypoint for this PlaceId (same name updates it).",
	usage = "savewp [name]",
	args = { { name = "name", type = "rest", required = false } },
	run = function(ctx: any): (boolean, string)
		return F.Waypoints.save(ctx.args.name)
	end,
})

C.register({
	name = "tpwp",
	aliases = { "waypoint", "wptp", "wpgoto" },
	group = "Teleport",
	description = "Teleport to a saved waypoint by name or index (see 'waypoints').",
	usage = "tpwp <name|index>",
	args = { { name = "target", type = "rest", required = true } },
	run = function(ctx: any): (boolean, string)
		return F.Waypoints.goto_(ctx.args.target)
	end,
})

C.register({
	name = "delwp",
	aliases = { "deletewaypoint", "removewp" },
	group = "Teleport",
	description = "Delete a waypoint by name or index.",
	usage = "delwp <name|index>",
	args = { { name = "target", type = "rest", required = true } },
	run = function(ctx: any): (boolean, string)
		return F.Waypoints.remove(ctx.args.target)
	end,
})

C.register({
	name = "clearwp",
	aliases = { "clearwaypoints" },
	group = "Teleport",
	description = "Delete every waypoint for the current PlaceId.",
	usage = "clearwp",
	run = function(): (boolean, string)
		return F.Waypoints.clear()
	end,
})

C.register({
	name = "waypoints",
	aliases = { "wplist" },
	group = "Teleport",
	description = "List saved waypoints for this PlaceId.",
	usage = "waypoints",
	run = function(): (boolean, string)
		return true, F.Waypoints.format()
	end,
})

regToggle(
	"wpmarkers",
	"waypoints.markers",
	"Waypoint Markers",
	"Show a neon marker and label at every saved waypoint in this place.",
	{ "waypointmarkers" },
	"Teleport"
)

-- ---------------------------------------------------------------------------
-- Utility
-- ---------------------------------------------------------------------------

regToggle("dex", "utility.dex", "Dex Explorer", "Load/unload the Dex explorer payload.", { "explorer" }, "Utility")
regToggle("reviz", "utility.reviz", "Reviz Admin", "Load/unload SakuraVibes999's Reviz (uses the ';' prefix).", {}, "Utility")
regToggle("shattervast", "utility.shattervast", "ShatterVast Admin", "Load/unload Grac3Haz3Lion's ShatterVast (uses the ';' prefix).", {}, "Utility")
regToggle("clickdelete", "utility.clickDelete", "Click Delete", "Hide the part under your cursor on click (reversible).", { "cdel" }, "Utility")
regToggle("lockworkspace", "utility.lockWorkspace", "Lock Workspace", "Anchor non-character parts.", { "lockws", "lock" }, "Utility")
regToggle("toolgrabber", "utility.toolGrabber", "Tool Grabber", "Move workspace tools into your Backpack.", { "grab" }, "Utility")
regToggle("reach", "utility.reach", "Tool Reach", "Enlarge the equipped tool handle.", { "toolreach" }, "Utility")
regToggle("clickdetectors", "interaction.clickDetectors", "Auto Click Detectors", "Fire every ClickDetector on an interval.", { "autoclick" }, "Utility")
regToggle("touch", "interaction.touch", "Auto Touch Parts", "Fire every TouchTransmitter on an interval.", { "autotouch" }, "Utility")
regToggle("hideguis", "misc.hideGuis", "Hide Other GUIs", "Disable other PlayerGui ScreenGuis (reversible).", { "hidegui" }, "Utility")

regNumber("workspacevis", "utility.workspaceVisibility", "Workspace Visibility", "Fade non-character parts (0 = invisible, 1 = normal).", 0, 1, { "wsvis" }, "Utility")
regNumber("interval", "interaction.interval", "Interaction Interval", "Seconds between Auto Click Detectors / Auto Touch sweeps.", 0.05, 10, { "fireinterval" }, "Utility")

C.register({
	name = "restoreworkspace",
	aliases = { "restorews" },
	group = "Utility",
	description = "Restore workspace part transparency.",
	usage = "restoreworkspace",
	run = function(): (boolean, string)
		F.Utility.restoreWorkspaceVisibility()
		return true, "Workspace visibility restored"
	end,
})

C.register({
	name = "fecheck",
	aliases = { "fe" },
	group = "Utility",
	description = "Explain the client's filtering state.",
	usage = "fecheck",
	run = function(): (boolean, string)
		F.Utility.feCheck()
		return true, "FilteringEnabled is always on (client replication is filtered)"
	end,
})

C.register({
	name = "playerinfo",
	aliases = { "info" },
	group = "Info",
	description = "Show account age/id for a player (defaults to you).",
	usage = "playerinfo [player]",
	args = { { name = "player", type = "rest", required = false } },
	run = function(ctx: any): (boolean, string)
		return F.PlayerUtil.info(ctx.args.player)
	end,
})

C.register({
	name = "players",
	aliases = { "plrs" },
	group = "Info",
	description = "List players in the server.",
	usage = "players",
	run = function(): (boolean, string)
		return F.PlayerUtil.list()
	end,
})

C.register({
	name = "copyplayerpos",
	aliases = { "copypp", "copyposplayer" },
	group = "Info",
	description = "Copy another player's position to the clipboard.",
	usage = "copyplayerpos <player>",
	args = { { name = "player", type = "rest", required = true } },
	run = function(ctx: any): (boolean, string)
		return F.PlayerUtil.copyPosition(ctx.args.player)
	end,
})

C.register({
	name = "copyplayerinfo",
	aliases = { "copypinfo", "copyplayer" },
	group = "Info",
	description = "Copy a player's name/UserId/age/team to the clipboard.",
	usage = "copyplayerinfo <player>",
	args = { { name = "player", type = "rest", required = true } },
	run = function(ctx: any): (boolean, string)
		return F.PlayerUtil.copyInfo(ctx.args.player)
	end,
})

C.register({
	name = "version",
	aliases = { "ver" },
	group = "Info",
	description = "Show the menu version and client-side scope.",
	usage = "version",
	run = function(): (boolean, string)
		return true, string.format("Sakura Mod Menu %s (client-side; server-authoritative values cannot be changed)", tostring(ModMenu.Version))
	end,
})

-- ---------------------------------------------------------------------------
-- Keybinds / settings / panic
-- ---------------------------------------------------------------------------

C.register({
	name = "bind",
	group = "Keybinds",
	description = "Bind a key to a command (persisted; one command per key).",
	usage = "bind <key> <command>",
	args = {
		{ name = "key", type = "key", required = true },
		{ name = "command", type = "rest", required = true },
	},
	run = function(ctx: any): (boolean, string)
		return ModMenu.Keybinds.bind(ctx.args.key, ctx.args.command)
	end,
})

C.register({
	name = "unbind",
	group = "Keybinds",
	description = "Remove the binding on a key.",
	usage = "unbind <key>",
	args = { { name = "key", type = "key", required = true } },
	run = function(ctx: any): (boolean, string)
		return ModMenu.Keybinds.unbind(ctx.args.key)
	end,
})

C.register({
	name = "binds",
	aliases = { "keybinds", "bindlist" },
	group = "Keybinds",
	description = "List persistent keybinds.",
	usage = "binds",
	run = function(): (boolean, string)
		return true, ModMenu.Keybinds.format()
	end,
})

C.register({
	name = "openkey",
	group = "Settings",
	description = "Set the menu open/close key (persisted).",
	usage = "openkey <key>",
	args = { { name = "key", type = "key", required = true } },
	run = function(ctx: any): (boolean, string)
		local name = ModMenu.Keybinds.normalizeKey(ctx.args.key)
		if not name then
			return false, "Unknown key: " .. tostring(ctx.args.key)
		end
		local key = Enum.KeyCode[name]
		if not key then
			return false, "Unknown key: " .. name
		end
		-- Keep State.settings.openKey and State.strings["settings.openKey"] in
		-- lockstep so the Settings dropdown and config survive a reload.
		if type(ModMenu.State.setOpenKey) == "function" then
			ModMenu.State.setOpenKey(key)
		else
			ModMenu.State.settings.openKey = key
			ModMenu.State.strings["settings.openKey"] = name
		end
		ModMenu.Keybinds.restore()
		local dropdownSet = ModMenu.UI and ModMenu.UI.dropdownSet
		local keyset = dropdownSet and dropdownSet["settings.openKey"]
		if keyset then
			pcall(keyset, name)
		end
		local ok, err = ModMenu.Config.save()
		if not ok then
			return false, "Open key set to " .. name .. " (save failed: " .. tostring(err) .. ")"
		end
		return true, "Open key set to " .. name
	end,
})

regToggle("bgimage", "settings.backgroundImage", "Background Image", "Show or hide the background photo.", { "background" }, "Settings")
regToggle("autosave", "settings.autoSave", "Auto-Save", "Write the config on every change.", {}, "Settings")
regToggle("remembertoggles", "settings.rememberToggles", "Remember Toggles", "Restore saved feature toggles on load.", { "remember" }, "Settings")
regNumber("bgbrightness", "settings.bgBrightness", "Background Brightness", "Background photo brightness (0-255).", 0, 255, { "brightness" }, "Settings")

C.register({
	name = "save",
	aliases = { "savenow" },
	group = "Settings",
	description = "Write the config immediately (even with Auto-Save off).",
	usage = "save",
	run = function(): (boolean, string)
		local ok, err = ModMenu.Config.save(true)
		if not ok then
			return false, "Save failed: " .. tostring(err)
		end
		return true, "Settings saved to " .. ModMenu.Config.path
	end,
})

C.register({
	name = "wipe",
	group = "Settings",
	description = "Delete the saved config, reset state and re-sync widgets.",
	usage = "wipe",
	run = function(): (boolean, string)
		-- Stop running features first: Wipe clears the toggle table, and a
		-- feature left running would have no toggle to switch it off.
		local stopped = A.resetToggles({ save = false })
		-- Restore everything the toggle-off handlers do not own (movement,
		-- gravity, FOV, lighting, workspace visibility, follow/view) and clear
		-- the snapshots/touched flags so nothing reapplies after the wipe.
		A.restoreEffects()
		local ok, err = ModMenu.Config.wipe()
		A.syncAll()
		local dropdownSet = ModMenu.UI and ModMenu.UI.dropdownSet
		local keyset = dropdownSet and dropdownSet["settings.openKey"]
		if keyset then
			pcall(keyset, ModMenu.State.getOpenKeyName and ModMenu.State.getOpenKeyName() or ModMenu.State.settings.openKey.Name)
		end
		-- Wipe clears waypoints and player-scoped config: repopulate the dynamic
		-- dropdown lists too, not just the static widgets syncAll covers.
		if ModMenu.UI then
			if type(ModMenu.UI.refreshPlayerDropdowns) == "function" then
				pcall(ModMenu.UI.refreshPlayerDropdowns)
			end
			if type(ModMenu.UI.refreshWaypointDropdown) == "function" then
				pcall(ModMenu.UI.refreshWaypointDropdown)
			end
		end
		if ModMenu.Menu and ModMenu.Menu.applyBackground then
			pcall(ModMenu.Menu.applyBackground)
		end
		if not ok then
			return false, "Wipe failed: " .. tostring(err)
		end
		return true, string.format("Config wiped (%d toggle(s) off); widgets reset to defaults", stopped)
	end,
})

C.register({
	name = "resettoggles",
	aliases = { "resetall", "offall" },
	group = "Settings",
	description = "Turn every feature toggle off (preferences are kept).",
	usage = "resettoggles",
	run = function(): (boolean, string)
		local count = A.resetToggles({ save = true })
		return true, string.format("%d feature toggle(s) turned off", count)
	end,
})

C.register({
	name = "panic",
	group = "Settings",
	description = "Turn every feature off, restore movement/visuals/workspace/camera and close the palette.",
	usage = "panic",
	run = function(): (boolean, string)
		local count = A.resetToggles({ save = true })
		-- Also restore the non-toggle effects (movement/gravity/FOV/lighting/
		-- workspace visibility and the follow/view camera) and synchronize
		-- every widget, so Panic leaves no touched value to reapply.
		A.restoreEffects()
		A.syncAll()
		local dropdownSet = ModMenu.UI and ModMenu.UI.dropdownSet
		local keyset = dropdownSet and dropdownSet["settings.openKey"]
		if keyset and ModMenu.State.getOpenKeyName then
			pcall(keyset, ModMenu.State.getOpenKeyName())
		end
		if ModMenu.Palette then
			ModMenu.Palette.close()
		end
		return true, string.format("Panic: %d toggle(s) off, movement/workspace/camera restored", count)
	end,
})

-- ---------------------------------------------------------------------------
-- Help (registered last so it can describe everything)
-- ---------------------------------------------------------------------------

C.register({
	name = "help",
	aliases = { "commands", "?" },
	group = "Commands",
	description = "List commands, or show details for one command.",
	usage = "help [command]",
	args = { { name = "command", type = "string", required = false } },
	run = function(ctx: any): (boolean, string)
		return C.help(ctx.args.command)
	end,
})

C.register({
	name = "cmds",
	aliases = { "commandlist" },
	group = "Commands",
	description = "List every command grouped by category.",
	usage = "cmds",
	run = function(): (boolean, string)
		return C.help(nil)
	end,
})

-- Config already loaded State.keybinds; validate them now that every command
-- exists, then attach the global key listener.
ModMenu.Keybinds.restore()
ModMenu.Keybinds.start()
end

-- ===== src\init.lua =====
do
--!strict
-- init.luau
local C = ModMenu.UI.Components
local Panels = ModMenu.Menu.Panels
local T = ModMenu.Theme

-- ---------------------------------------------------------------------------
-- Dynamic list helpers (player dropdowns + waypoint management)
-- ---------------------------------------------------------------------------

local function collectPlayerNames(): { string }
	local names: { string } = {}
	for _, player in ModMenu.Services.Players:GetPlayers() do
		table.insert(names, player.Name)
	end
	table.sort(names)
	if #names == 0 then
		names = { "(none)" }
	end
	return names
end

local function firstOtherPlayerName(): string?
	local localPlayer = ModMenu.Services.Players.LocalPlayer
	for _, player in ModMenu.Services.Players:GetPlayers() do
		if player ~= localPlayer then
			return player.Name
		end
	end
	return nil
end

local function ensureSelection(id: string, names: { string })
	if #names == 0 then
		return
	end
	local current = ModMenu.Actions.getString(id)
	local valid = false
	for _, name in names do
		if name == current then
			valid = true
			break
		end
	end
	if not valid then
		ModMenu.Actions.setString(id, names[1], { save = false, apply = false })
	end
end

local function refreshPlayerDropdowns()
	local names = collectPlayerNames()
	for _, id in { "character.viewTarget", "utility.playerInfoTarget", "player.target" } do
		local dropdown = ModMenu.UI.dropdowns and ModMenu.UI.dropdowns[id]
		if dropdown then
			dropdown.refresh(names)
			ensureSelection(id, names)
		end
	end
end
ModMenu.UI.refreshPlayerDropdowns = refreshPlayerDropdowns

local function refreshWaypointDropdown()
	local names = ModMenu.Features.Waypoints.names()
	if #names == 0 then
		names = { "(none)" }
	end
	local dropdown = ModMenu.UI.dropdowns and ModMenu.UI.dropdowns["waypoints.target"]
	if dropdown then
		dropdown.refresh(names)
		ensureSelection("waypoints.target", names)
	end
end
ModMenu.UI.refreshWaypointDropdown = refreshWaypointDropdown
ModMenu.Features.Waypoints.onChanged = refreshWaypointDropdown

-- Shared by the Home shortcut and the Visual tab entry: both use the id
-- "visual.fullbright", so they must register the SAME callback (Actions keeps
-- one copy per distinct callback for an id).
local function applyFullbright(v: boolean)
	ModMenu.Features.Visual.fullbright(v)
end

-- Home
do
	local p = Panels.home
	C.section(p, "About")
	local info = Instance.new("TextLabel")
	info.Size = UDim2.new(1, -8, 0, 46)
	info.BackgroundTransparency = 1
	info.TextWrapped = true
	info.TextColor3 = T.text
	info.Font = T.font
	info.TextSize = 13
	info.Text = "Executor client mod menu. Features are local to your client unless the game exposes server remotes. Use responsibly."
	info.Parent = p
	T.textStroke(info, 0.65)
	C.section(p, "Quick Actions")
	C.button(p, "Copy Position", function() ModMenu.Features.Teleport.copyPosition() end)
	C.toggle(p, "visual.fullbright", "Fullbright", false, applyFullbright)
end

-- Player
do
	local p = Panels.player
	C.section(p, "Movement Stats")
	C.slider(p, "player.walkspeed", "WalkSpeed", 0, 200, 16, function(v) ModMenu.Features.Movement.setWalkSpeed(v) end)
	C.slider(p, "player.jumppower", "JumpPower", 0, 200, 50, function(v) ModMenu.Features.Movement.setJumpPower(v) end)
	C.slider(p, "player.gravity", "Gravity", 0, 300, 196.2, function(v) ModMenu.Features.Movement.setGravity(v) end)
	C.section(p, "Waypoints (this PlaceId)")
	C.button(p, "Save Waypoint (type a name)", function()
		ModMenu.Palette.openWith("savewp ")
	end)
	local waypointNames = ModMenu.Features.Waypoints.names()
	if #waypointNames == 0 then
		waypointNames = { "(none)" }
	end
	C.dropdown(p, "waypoints.target", "Waypoint", waypointNames, waypointNames[1])
	C.button(p, "Teleport to Waypoint", function()
		local target = ModMenu.Actions.getString("waypoints.target")
		if not target or target == "(none)" then
			ModMenu.Notify("Waypoint", "No waypoints saved for this place")
			return
		end
		local ok, message = ModMenu.Features.Waypoints.goto_(target)
		ModMenu.Notify("Waypoint", message)
	end)
	C.button(p, "Delete Waypoint", function()
		local target = ModMenu.Actions.getString("waypoints.target")
		if not target or target == "(none)" then
			ModMenu.Notify("Waypoint", "No waypoints saved for this place")
			return
		end
		local ok, message = ModMenu.Features.Waypoints.remove(target)
		ModMenu.Notify("Waypoint", message)
	end)
	C.button(p, "Clear Waypoints", function()
		local ok, message = ModMenu.Features.Waypoints.clear()
		ModMenu.Notify("Waypoint", message)
	end)
	C.toggle(p, "waypoints.markers", "Show Waypoint Markers", false, function(v)
		ModMenu.Features.Waypoints.setMarkers(v)
	end)
	C.section(p, "Players")
	local playerNames = collectPlayerNames()
	local playerInitial = firstOtherPlayerName() or playerNames[1]
	C.dropdown(p, "player.target", "Player", playerNames, playerInitial)
	C.button(p, "Teleport to Player", function()
		local target = ModMenu.Actions.getString("player.target")
		local ok, message = ModMenu.Features.PlayerUtil.teleportTo(target)
		ModMenu.Notify("Teleport", message)
	end)
	C.button(p, "Spectate / View", function()
		local target = ModMenu.Actions.getString("player.target")
		local ok, message = ModMenu.Features.PlayerUtil.view(target)
		ModMenu.Notify("View", message)
	end)
	C.button(p, "Follow Player", function()
		local target = ModMenu.Actions.getString("player.target")
		local ok, message = ModMenu.Features.PlayerUtil.follow(target)
		ModMenu.Notify("Follow", message)
	end)
	C.button(p, "Unfollow / Restore Camera", function()
		local ok, message = ModMenu.Features.PlayerUtil.unfollow(true)
		ModMenu.Notify("Follow", message)
	end)
	C.button(p, "Copy Player Position", function()
		local target = ModMenu.Actions.getString("player.target")
		local ok, message = ModMenu.Features.PlayerUtil.copyPosition(target)
		ModMenu.Notify("Player Position", message)
	end)
	C.button(p, "Player Info", function()
		local target = ModMenu.Actions.getString("player.target")
		local ok, message = ModMenu.Features.PlayerUtil.info(target)
		ModMenu.Notify("Player Info", message, 6)
	end)
	C.button(p, "List Players", function()
		ModMenu.Palette.runCommand("players")
	end)
end

-- Movement
do
	local p = Panels.movement
	C.toggle(p, "movement.fly", "Fly", false, function(v) ModMenu.Features.Movement.fly(v) end)
	C.slider(p, "movement.flySpeed", "Fly Speed", 10, 250, 60, function(v) ModMenu.State.numbers["movement.flySpeed"] = v end)
	C.toggle(p, "movement.noclip", "Noclip", false, function(v) ModMenu.Features.Movement.noclip(v) end)
	C.toggle(p, "movement.float", "Float Platform", false, function(v) ModMenu.Features.Movement.float(v) end)
end

-- Visual
do
	local p = Panels.visual
	C.toggle(p, "visual.esp", "Player ESP (Highlight + Labels)", false, function(v) ModMenu.Features.Visual.esp(v) end)
	C.toggle(p, "visual.espTeamCheck", "ESP Team Check", false, function() ModMenu.Features.Visual.refreshESP() end)
	C.toggle(p, "visual.espOutline", "ESP Outline", true, function() ModMenu.Features.Visual.refreshESP() end)
	C.toggle(p, "visual.espNames", "ESP Names", true, function() ModMenu.Features.Visual.refreshESP() end)
	C.toggle(p, "visual.espHealth", "ESP Health", true, function() ModMenu.Features.Visual.refreshESP() end)
	C.toggle(p, "visual.espDistance", "ESP Distance Label", true, function() ModMenu.Features.Visual.refreshESP() end)
	C.slider(p, "visual.espMaxDistance", "ESP Max Distance (0 = all)", 0, 5000, 0, function() ModMenu.Features.Visual.refreshESP() end)
	C.slider(p, "visual.espFillTransparency", "ESP Fill Transparency", 0, 1, 0.5, function() ModMenu.Features.Visual.refreshESP() end)
	C.toggle(p, "visual.fullbright", "Fullbright", false, applyFullbright)
	C.toggle(p, "visual.removeFog", "Remove Fog", false, function(v) ModMenu.Features.Visual.removeFog(v) end)
	C.slider(p, "visual.fov", "Field of View", 40, 120, 70, function(v) ModMenu.Features.Visual.setFOV(v) end)
	C.slider(p, "visual.clock", "Clock Time", 0, 24, 14, function(v) ModMenu.Features.Visual.setClockTime(v) end)
end

-- World
do
	local p = Panels.world
	C.section(p, "Graphics")
	C.toggle(p, "world.antiLag", "Anti-Lag / Low Graphics", false, function(v) ModMenu.Features.World.antiLag(v) end)
	C.section(p, "Anti-Idle")
	C.toggle(p, "qol.antiIdle", "Anti-Idle (VirtualUser)", false, function(v) ModMenu.Features.QoL.antiIdle(v) end)
	C.slider(p, "qol.antiIdleInterval", "Anti-Idle Interval (s)", 5, 300, 60)
	C.section(p, "Server")
	C.button(p, "Show Server Info", function() ModMenu.Palette.runCommand("serverinfo") end)
	C.button(p, "Copy JobId", function() ModMenu.Palette.runCommand("copyjobid") end)
	C.button(p, "Join JobId...", function() ModMenu.Palette.openWith("joinserver ") end)
	C.button(p, "Server Hop (new server)", function() ModMenu.Palette.runCommand("hop") end)
	C.button(p, "Rejoin", function() ModMenu.Features.Teleport.rejoin() end)
end

-- Teleport
do
	local p = Panels.teleport
	C.button(p, "Teleport to Spawn", function() ModMenu.Features.Teleport.toSpawn() end)
	C.button(p, "Copy Position", function() ModMenu.Features.Teleport.copyPosition() end)
	C.section(p, "Players")
	C.button(p, "Teleport to Player...", function() ModMenu.Palette.openWith("tp ") end)
	C.button(p, "Follow Player...", function() ModMenu.Palette.openWith("follow ") end)
	C.button(p, "Unfollow", function() ModMenu.Features.PlayerUtil.unfollow(true) end)
	C.section(p, "Waypoints")
	C.button(p, "List Waypoints", function() ModMenu.Palette.runCommand("waypoints") end)
	C.button(p, "Save Waypoint...", function() ModMenu.Palette.openWith("savewp ") end)
	C.button(p, "Teleport to Waypoint...", function() ModMenu.Palette.openWith("tpwp ") end)
	C.button(p, "Rejoin Server", function() ModMenu.Features.Teleport.rejoin() end)
end

-- Character
do
	local p = Panels.character
	C.section(p, "Body")
	C.slider(p, "character.hipHeight", "Hip Height", 0, 10, 2, function(v) ModMenu.Features.Movement.setHipHeight(v) end)
	C.toggle(p, "character.platformStand", "Platform Stand", false, function(v) ModMenu.Features.Character.platformStand(v) end)
	C.toggle(p, "character.invisible", "Invisible", false, function(v) ModMenu.Features.Character.invisible(v) end)
	C.toggle(p, "character.nolimbs", "No Limbs", false, function(v) ModMenu.Features.Character.setLimbs("all", v) end)
	C.toggle(p, "character.noarms", "No Arms", false, function(v) ModMenu.Features.Character.setLimbs("arms", v) end)
	C.toggle(p, "character.nolegs", "No Legs", false, function(v) ModMenu.Features.Character.setLimbs("legs", v) end)
	C.toggle(p, "character.blockHats", "Block Hats", false, function(v) ModMenu.Features.Character.blockHats(v) end)
	C.section(p, "Camera")
	local players = collectPlayerNames()
	C.dropdown(p, "character.viewTarget", "View Player", players, firstOtherPlayerName() or players[1], function(v)
		ModMenu.Features.PlayerUtil.view(v)
	end)
	C.button(p, "Unview", function() ModMenu.Features.PlayerUtil.unview() end)
	C.button(p, "Follow Selected", function()
		ModMenu.Features.PlayerUtil.follow(ModMenu.Actions.getString("character.viewTarget"))
	end)
	C.button(p, "Unfollow", function() ModMenu.Features.PlayerUtil.unfollow(true) end)
	C.button(p, "Reset Movement", function() ModMenu.Features.Movement.resetMovement() end)
end

-- Protection
do
	local p = Panels.protection
	C.section(p, "Anti-Fling")
	C.toggle(p, "protection.antiFling", "Anti-Fling", false, function(v) ModMenu.Features.Protection.antiFling(v) end)
	C.slider(p, "protection.flingThreshold", "Fling Velocity", 50, 5000, 400)
	C.section(p, "Anti-Teleport")
	C.toggle(p, "protection.antiTeleport", "Anti-Teleport", false, function(v) ModMenu.Features.Protection.antiTeleport(v) end)
	C.slider(p, "protection.tpMaxStuds", "Max Studs Per Frame", 5, 500, 50)
	C.section(p, "Player Guard (AFK)")
	C.toggle(p, "protection.playerGuard", "Protect While AFK", false, function(v) ModMenu.Features.Protection.playerGuard(v) end)
	C.slider(p, "protection.guardAfk", "AFK After (s)", 5, 300, 60)
	C.slider(p, "protection.guardRadius", "Detect Range (studs)", 5, 200, 30)
	C.slider(p, "protection.guardEscape", "Escape Distance (studs)", 25, 1000, 150)
	C.dropdown(p, "protection.guardMode", "Trigger", { "AFK Only", "Always" }, "AFK Only")
	C.button(p, "Test: Escape Nearest Player", function() ModMenu.Features.Protection.guardTest() end)
end

-- Utility
do
	local p = Panels.utility
	C.section(p, "Scripts & Explorer")
	C.toggle(p, "utility.dex", "Dex Explorer", false, function(v) ModMenu.Features.Dex.toggle(v) end)
	C.toggle(p, "utility.reviz", "SakuraVibes999's Reviz Admin", false, function(v) ModMenu.Features.Reviz.toggle(v) end)
	C.toggle(p, "utility.shattervast", "Grac3Haz3Lion's ShatterVast Admin", false, function(v) ModMenu.Features.Shattervast.toggle(v) end)
	C.section(p, "Movement Tools")
	C.toggle(p, "utility.clickTP", "Click Teleport", false, function(v) ModMenu.Features.Movement.clickTeleport(v) end)
	C.button(p, "Save Position", function() ModMenu.Features.Movement.savePosition() end)
	C.button(p, "Load Position", function() ModMenu.Features.Movement.loadPosition() end)
	C.section(p, "World Tools")
	C.slider(p, "utility.workspaceVisibility", "Workspace Visibility", 0, 1, 1, function(v) ModMenu.Features.Utility.workspaceVisibility(v) end)
	C.button(p, "Restore Workspace", function() ModMenu.Features.Utility.restoreWorkspaceVisibility() end)
	C.toggle(p, "utility.clickDelete", "Click Delete (Reversible)", false, function(v) ModMenu.Features.Utility.clickDelete(v) end)
	C.toggle(p, "utility.lockWorkspace", "Lock Workspace", false, function(v) ModMenu.Features.Utility.lockWorkspace(v) end)
	C.toggle(p, "utility.toolGrabber", "Tool Grabber", false, function(v) ModMenu.Features.Utility.toolGrabber(v) end)
	C.toggle(p, "utility.reach", "Tool Reach", false, function(v) ModMenu.Features.Utility.reach(v) end)
	C.section(p, "Interactions")
	C.toggle(p, "interaction.clickDetectors", "Auto Click Detectors", false, function(v) ModMenu.Features.Interaction.clickDetectorLoop(v) end)
	C.toggle(p, "interaction.touch", "Auto Touch Parts", false, function(v) ModMenu.Features.Interaction.touchInterestLoop(v) end)
	C.slider(p, "interaction.interval", "Fire Interval (s)", 0.05, 10, 1)
	C.section(p, "Diagnostics")
	C.button(p, "FE Check", function() ModMenu.Features.Utility.feCheck() end)
	local players = collectPlayerNames()
	C.dropdown(p, "utility.playerInfoTarget", "Player Info Target", players, firstOtherPlayerName() or players[1], function(v)
		local ok, message = ModMenu.Features.PlayerUtil.info(v)
		ModMenu.Notify("Player Info", message, 6)
	end)
end

-- Settings
do
	local p = Panels.settings
	C.section(p, "Menu")
	local keys = {}
	for _, k in Enum.KeyCode:GetEnumItems() do
		table.insert(keys, k.Name)
	end
	C.dropdown(p, "settings.openKey", "Open Key", keys, ModMenu.State.getOpenKeyName(), function(v)
		local k = Enum.KeyCode[v]
		if k then
			-- Canonical setter keeps State.settings.openKey and
			-- State.strings["settings.openKey"] identical.
			if type(ModMenu.State.setOpenKey) == "function" then
				ModMenu.State.setOpenKey(k)
			else
				ModMenu.State.settings.openKey = k
				ModMenu.State.strings["settings.openKey"] = k.Name
			end
			-- A binding on the new open key would fire at the same time as the
			-- menu; restore() drops reserved-key bindings and re-persists.
			if ModMenu.Keybinds then
				ModMenu.Keybinds.restore()
			end
			pcall(ModMenu.Config.save)
			ModMenu.Notify("Settings", "Open key set to " .. v)
		end
	end)
	C.toggle(p, "misc.hideGuis", "Hide Other GUIs", false, function(v) ModMenu.Features.Misc.hideAllGuis(v) end)
	C.section(p, "Background")
	C.toggle(p, "settings.backgroundImage", "Background Image", true, function()
		ModMenu.Menu.applyBackground()
	end)
	C.slider(p, "settings.bgBrightness", "Background Brightness", 0, 255, 80, function()
		ModMenu.Menu.applyBackground()
	end)
	C.section(p, "Commands")
	local commandNote = Instance.new("TextLabel")
	commandNote.Size = UDim2.new(1, -8, 0, 54)
	commandNote.BackgroundTransparency = 1
	commandNote.TextWrapped = true
	commandNote.TextColor3 = T.textSecondary
	commandNote.Font = T.font
	commandNote.TextSize = 12
	commandNote.Text = "Ctrl+K opens the palette (or the >_ button). Type 'cmds' for every command, 'help <command>' for details, and 'bind <key> <command>' for persistent keybinds."
	commandNote.Parent = p
	T.textStroke(commandNote, 0.7)
	C.button(p, "Open Command Palette", function()
		ModMenu.Palette.open()
	end)
	C.button(p, "List Commands", function()
		ModMenu.Palette.runCommand("cmds")
	end)
	C.button(p, "List Keybinds", function()
		ModMenu.Palette.runCommand("binds")
	end)
	C.section(p, "Persistence")
	C.toggle(p, "settings.autoSave", "Auto-Save", ModMenu.State.settings.autoSave, function(v)
		ModMenu.State.settings.autoSave = v
		pcall(ModMenu.Config.save, true) -- the flag itself must persist
	end)
	C.toggle(p, "settings.rememberToggles", "Remember Toggles on Load", ModMenu.State.settings.rememberToggles, function(v)
		ModMenu.State.settings.rememberToggles = v
		pcall(ModMenu.Config.save, true)
	end)
	C.button(p, "Save Now", function()
		pcall(ModMenu.Config.save, true)
		ModMenu.Notify("Settings", "Saved")
	end)
	-- Turn every feature toggle off (runs each off-handler so the effect is
	-- reverted) and bring the toggle widgets back in sync with the state.
	local function setFeatureTogglesOff()
		return ModMenu.Actions.resetToggles({ save = false })
	end
	C.button(p, "Reset Toggles Now", function()
		setFeatureTogglesOff()
		pcall(ModMenu.Config.save)
		ModMenu.Notify("Settings", "All feature toggles turned off")
	end)
	C.button(p, "Wipe Saved Config", function()
		-- Wiping clears the in-memory toggle table, so any feature that was
		-- running has to be stopped first -- otherwise it keeps running with
		-- no toggle left to turn it off.
		setFeatureTogglesOff()
		-- Restore movement/gravity/FOV/lighting/workspace visibility and the
		-- follow camera, then clear their snapshots/touched flags.
		ModMenu.Actions.restoreEffects()
		local ok, err = ModMenu.Config.wipe()
		if not ok then
			ModMenu.Notify("Settings", "Wipe failed: " .. tostring(err))
		end
		-- Config.wipe() reseeded the defaults in memory; bring every widget
		-- (toggles, sliders, dropdowns) back in sync with the new state.
		ModMenu.Actions.syncAll()
		local keyset = ModMenu.UI.dropdownSet["settings.openKey"]
		if keyset then
			pcall(keyset, ModMenu.State.getOpenKeyName())
		end
		refreshPlayerDropdowns()
		refreshWaypointDropdown()
		ModMenu.Menu.applyBackground()
		ModMenu.Notify("Settings", if ok then "Config wiped and reset." else "Config reset (file not removed).")
	end)
end

-- Keep the player/waypoint lists current as players join/leave and waypoints
-- change. refreshPlayerDropdowns is exposed for the wipe command's UI re-sync.
do
	table.insert(ModMenu.State.getConnections("menu"), ModMenu.Services.Players.PlayerAdded:Connect(refreshPlayerDropdowns))
	-- PlayerRemoving fires while the leaving player can still be observed by
	-- GetPlayers(); defer so the dropdown is rebuilt from the post-removal list.
	table.insert(ModMenu.State.getConnections("menu"), ModMenu.Services.Players.PlayerRemoving:Connect(function()
		task.defer(refreshPlayerDropdowns)
	end))
	refreshPlayerDropdowns()
	refreshWaypointDropdown()
end

-- Single explicit restore point. Widgets no longer run their feature while
-- being built, so re-apply the toggles loaded from config once, after the whole
-- UI exists -- and only when the user opted in. Preferences ("settings.") are
-- skipped: they are read live, never "enabled".
ModMenu.Actions.applySaved()

-- Re-apply sliders the user actually set (persisted via config). Untouched
-- defaults are skipped so load does not fire every feature on its own.
ModMenu.Actions.applySavedNumbers()

ModMenu.Menu.applyZOrder()
ModMenu.Notify(
	"Mod Menu",
	"Loaded. Press " .. ModMenu.State.settings.openKey.Name .. " to open; Ctrl+K for commands."
)
-- init complete
end
