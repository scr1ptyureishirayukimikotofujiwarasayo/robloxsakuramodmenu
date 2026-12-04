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
