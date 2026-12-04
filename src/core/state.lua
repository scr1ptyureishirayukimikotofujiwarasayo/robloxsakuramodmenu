--!strict
-- core/state.luau
ModMenu = ModMenu or {}
ModMenu.Version = "0.7.1"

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
