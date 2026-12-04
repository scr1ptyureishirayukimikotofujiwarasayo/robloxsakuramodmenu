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
