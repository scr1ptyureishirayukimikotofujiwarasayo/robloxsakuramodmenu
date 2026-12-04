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
