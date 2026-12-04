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
