-- tests/test_players.lua
-- Robust player-name resolution: exact/display/prefix/substring, ambiguity,
-- self aliases and team/info formatting.

local H = require("./harness")
local ModMenu = H.ModMenu
require("./.build/players")

local P = ModMenu.Players
local make = H.makePlayer

local me = make("MePlayer", { UserId = 1 })
local alice = make("Alice", { UserId = 2, DisplayName = "Ali" })
local alicia = make("Alicia", { UserId = 3, DisplayName = "Alicia" })
local bob = make("Bob", { UserId = 4 })
local players = { me, alice, alicia, bob }

H.test("exact names and DisplayNames win", function()
	local player = P.resolve("alice", players, me)
	H.eq(player, alice, "exact Name is case-insensitive")
	local byDisplay = P.resolve("Ali", players, me)
	H.eq(byDisplay, alice, "exact DisplayName")
	local self = P.resolve("me", players, me)
	H.eq(self, me, "me alias")
	local self2 = P.resolve("SELF", players, me)
	H.eq(self2, me, "self alias is case-insensitive")
end)

H.test("unique prefixes and substrings resolve", function()
	local prefix = P.resolve("Bo", players, me)
	H.eq(prefix, bob, "unique prefix")
	local substring = P.resolve("lic", players, me)
	H.eq(substring, nil, "substring shared by two is ambiguous")
end)

H.test("ambiguous prefixes are reported, not guessed", function()
	local player, err = P.resolve("Ali", players, me)
	-- "Ali" is also Alice's exact DisplayName, so exact wins.
	H.eq(player, alice, "exact DisplayName beats prefix ambiguity")

	local ambiguous, ambiguousError = P.resolve("Al", players, me)
	H.eq(ambiguous, nil, "no silent pick")
	H.contains(ambiguousError, "Ambiguous")
	H.contains(ambiguousError, "Alice")
	H.contains(ambiguousError, "Alicia")
end)

H.test("missing and invalid queries report useful errors", function()
	local missing, missingError = P.resolve("Nobody", players, me)
	H.eq(missing, nil, "not found")
	H.contains(missingError, "not found")

	local empty, emptyError = P.resolve("   ", players, me)
	H.eq(empty, nil, "empty query rejected")
	H.contains(emptyError, "required")

	local long, longError = P.resolve(string.rep("x", 100), players, me)
	H.eq(long, nil, "overlong query rejected")
	H.contains(longError, "too long")
end)

H.test("sameTeam only matches two non-nil teams", function()
	local red = { Name = "Red" }
	local blue = { Name = "Blue" }
	local a = make("A", { Team = red })
	local b = make("B", { Team = red })
	local c = make("C", { Team = blue })
	local d = make("D")
	H.eq(P.sameTeam(a, b), true, "same team")
	H.eq(P.sameTeam(a, c), false, "different team")
	H.eq(P.sameTeam(a, d), false, "missing team is not a match")
end)

H.test("formatInfo includes display name, ids, age and team", function()
	local team = { Name = "Red" }
	local player = make("Alice", { UserId = 42, AccountAge = 900, DisplayName = "Ali", Team = team })
	local text = P.formatInfo(player, "Distance: 10 studs")
	H.contains(text, "Alice")
	H.contains(text, "Ali")
	H.contains(text, "UserId: 42")
	H.contains(text, "Age: 900")
	H.contains(text, "Team: Red")
	H.contains(text, "Distance: 10 studs")
end)

H.test("names excludes the requested player and sorts", function()
	local names = P.names(players, me)
	H.eq(#names, 3, "self excluded")
	H.eq(names[1], "Alice", "sorted")
	H.eq(names[3], "Bob", "sorted")
end)

H.finish()
