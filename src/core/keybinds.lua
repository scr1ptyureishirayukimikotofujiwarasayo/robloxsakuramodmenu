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
