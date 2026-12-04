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
local MENU_VERSION = ModMenu.Version or "0.8.1"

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
