-- tests/json.lua
-- Minimal JSON encoder/decoder for the offline harness. Only what the config
-- module needs: objects, arrays, strings, finite numbers, booleans, null.
-- Deliberately small - this is test infrastructure, not shipped code.

local json = {}

local ESCAPES = {
	['"'] = '\\"',
	["\\"] = "\\\\",
	["\b"] = "\\b",
	["\f"] = "\\f",
	["\n"] = "\\n",
	["\r"] = "\\r",
	["\t"] = "\\t",
}

local function escapeString(value)
	return (string.gsub(value, '[%z\1-\31\\"]', function(char)
		return ESCAPES[char] or string.format("\\u%04x", string.byte(char))
	end))
end

local function isArray(value)
	local count = 0
	for key in pairs(value) do
		if type(key) ~= "number" then
			return false, 0
		end
		count += 1
	end
	for index = 1, count do
		if value[index] == nil then
			return false, 0
		end
	end
	return true, count
end

function json.encode(value)
	local kind = type(value)
	if kind == "nil" then
		return "null"
	elseif kind == "boolean" then
		return value and "true" or "false"
	elseif kind == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			return "null"
		end
		return string.format("%.14g", value)
	elseif kind == "string" then
		return '"' .. escapeString(value) .. '"'
	elseif kind == "table" then
		local array, count = isArray(value)
		if array then
			local parts = {}
			for index = 1, count do
				parts[index] = json.encode(value[index])
			end
			return "[" .. table.concat(parts, ",") .. "]"
		end
		local keys = {}
		for key in pairs(value) do
			table.insert(keys, tostring(key))
		end
		table.sort(keys)
		local parts = {}
		for _, key in keys do
			table.insert(parts, '"' .. escapeString(key) .. '":' .. json.encode(value[key]))
		end
		return "{" .. table.concat(parts, ",") .. "}"
	end
	error("cannot encode " .. kind)
end

local function decode(source)
	local position = 1
	local length = #source

	local function fail(message)
		error(string.format("JSON error at %d: %s", position, message), 0)
	end

	local function skip()
		while position <= length do
			local char = string.sub(source, position, position)
			if char == " " or char == "\t" or char == "\n" or char == "\r" then
				position += 1
			else
				break
			end
		end
	end

	local parseValue

	local function parseString()
		position += 1
		local out = {}
		while position <= length do
			local char = string.sub(source, position, position)
			if char == '"' then
				position += 1
				return table.concat(out)
			elseif char == "\\" then
				local nextChar = string.sub(source, position + 1, position + 1)
				local map = {
					['"'] = '"',
					["\\"] = "\\",
					["/"] = "/",
					b = "\b",
					f = "\f",
					n = "\n",
					r = "\r",
					t = "\t",
				}
				if map[nextChar] then
					table.insert(out, map[nextChar])
					position += 2
				elseif nextChar == "u" then
					local hex = string.sub(source, position + 2, position + 5)
					local code = tonumber(hex, 16)
					if not code then
						fail("bad \\u escape")
					end
					table.insert(out, utf8.char(code))
					position += 6
				else
					fail("bad escape")
				end
			else
				table.insert(out, char)
				position += 1
			end
		end
		fail("unterminated string")
	end

	local function parseNumber()
		local start = position
		while position <= length do
			local char = string.sub(source, position, position)
			if string.find(char, "[-+0-9%.eE]", 1, false) then
				position += 1
			else
				break
			end
		end
		local raw = string.sub(source, start, position - 1)
		local value = tonumber(raw)
		if value == nil then
			fail("bad number " .. raw)
		end
		return value
	end

	parseValue = function()
		skip()
		local char = string.sub(source, position, position)
		if char == "{" then
			position += 1
			local result = {}
			skip()
			if string.sub(source, position, position) == "}" then
				position += 1
				return result
			end
			while true do
				skip()
				local key = parseString()
				skip()
				if string.sub(source, position, position) ~= ":" then
					fail("expected ':'")
				end
				position += 1
				result[key] = parseValue()
				skip()
				local delimiter = string.sub(source, position, position)
				if delimiter == "," then
					position += 1
				elseif delimiter == "}" then
					position += 1
					return result
				else
					fail("expected ',' or '}'")
				end
			end
		elseif char == "[" then
			position += 1
			local result = {}
			skip()
			if string.sub(source, position, position) == "]" then
				position += 1
				return result
			end
			while true do
				table.insert(result, parseValue())
				skip()
				local delimiter = string.sub(source, position, position)
				if delimiter == "," then
					position += 1
				elseif delimiter == "]" then
					position += 1
					return result
				else
					fail("expected ',' or ']'")
				end
			end
		elseif char == '"' then
			return parseString()
		elseif char == "t" and string.sub(source, position, position + 3) == "true" then
			position += 4
			return true
		elseif char == "f" and string.sub(source, position, position + 4) == "false" then
			position += 5
			return false
		elseif char == "n" and string.sub(source, position, position + 3) == "null" then
			position += 4
			return nil
		elseif char == "" then
			fail("unexpected end of input")
		else
			return parseNumber()
		end
	end

	local value = parseValue()
	skip()
	if position <= length then
		fail("trailing characters")
	end
	return value
end

function json.decode(source)
	return decode(source)
end

return json
