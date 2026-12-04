-- tests/test_commands.lua
-- Parser / registry / validation / chaining / history coverage.

local H = require("./harness")
local ModMenu = H.ModMenu
require("./.build/state")
require("./.build/commands")

local C = ModMenu.Commands

H.test("tokenize splits plain words", function()
	local tokens = C.tokenize("fly on")
	H.eq(#tokens, 2, "token count")
	H.eq(tokens[1], "fly", "first token")
	H.eq(tokens[2], "on", "second token")
end)

H.test("tokenize keeps double-quoted spaces", function()
	local tokens = C.tokenize('tp "Some Player"')
	H.eq(#tokens, 2, "token count")
	H.eq(tokens[2], "Some Player", "quoted token")
end)

H.test("tokenize keeps single-quoted spaces", function()
	local tokens = C.tokenize("say 'hello there friend'")
	H.eq(#tokens, 2, "token count")
	H.eq(tokens[2], "hello there friend", "quoted token")
end)

H.test("tokenize decodes backslash escapes in double quotes", function()
	local tokens = C.tokenize([[say "a \"b\" c"]])
	H.eq(tokens[2], 'a "b" c', "escaped quotes")
	local newline = C.tokenize([[say "a\nb"]])
	H.eq(newline[2], "a\nb", "escaped newline")
end)

H.test("tokenize reports unterminated quotes", function()
	local tokens, err = C.tokenize([[say "oops]])
	H.eq(tokens, nil, "no tokens")
	H.truthy(err and string.find(err, "unterminated"), "error mentions quote")
end)

H.test("splitChain splits unquoted && only", function()
	local segments = C.splitChain("fly on && speed 50")
	H.eq(#segments, 2, "two segments")
	H.eq(segments[2], "speed 50", "second segment")

	local quoted = C.splitChain([[say "a && b" && fly]])
	H.eq(#quoted, 2, "quoted && is not a separator")
	H.eq(quoted[1], [[say "a && b"]], "quoted segment preserved")
end)

H.test("splitChain enforces limits and reports errors", function()
	local segments, err = C.splitChain([[say "unterminated]])
	H.eq(segments, nil, "no segments")
	H.truthy(err, "error returned")

	local tooMany = "a && a && a && a && a && a && a && a && a"
	local limited, limitError = C.splitChain(tooMany)
	H.eq(limited, nil, "chain limit enforced")
	H.contains(limitError, "too many chained")
end)

H.test("registration is case-insensitive with aliases", function()
	local ran = nil
	local ok = C.register({
		name = "FlyProbe",
		aliases = { "fp" },
		group = "Test",
		description = "probe",
		usage = "flyprobe [on|off]",
		args = { { name = "state", type = "boolean", required = false, default = true } },
		run = function(ctx)
			ran = ctx.args.state
			return true, "probe " .. tostring(ran)
		end,
	})
	H.truthy(ok, "registered")
	H.truthy(C.resolve("FLYPROBE"), "case-insensitive name")
	H.eq(C.resolve("fp").name, "flyprobe", "alias resolves")
	local okRun, output = C.run("FLYPROBE off", { record = false })
	H.truthy(okRun, "run ok")
	H.eq(ran, false, "boolean parsed")
	H.contains(output, "probe false")
end)

H.test("duplicate names are rejected", function()
	local ok = C.register({ name = "flyprobe", group = "Test", description = "", usage = "x", run = function() end })
	H.eq(ok, false, "duplicate rejected")
end)

H.test("missing required argument is rejected", function()
	C.register({
		name = "needarg",
		group = "Test",
		description = "",
		usage = "needarg <value>",
		args = { { name = "value", type = "number", required = true } },
		run = function()
			error("should not run")
		end,
	})
	local ok, output = C.run("needarg", { record = false })
	H.eq(ok, false, "run failed")
	H.contains(output, "missing argument <value>")
	H.contains(output, "usage: needarg <value>")
end)

H.test("number arguments are validated against the declared range", function()
	C.register({
		name = "rangeprobe",
		group = "Test",
		description = "",
		usage = "rangeprobe <1-10>",
		args = { { name = "value", type = "number", required = true, min = 1, max = 10 } },
		run = function(ctx)
			return true, tostring(ctx.args.value)
		end,
	})
	local ok, output = C.run("rangeprobe 10", { record = false })
	H.truthy(ok, "in range accepted")
	H.contains(output, "10")

	local over, overError = C.run("rangeprobe 11", { record = false })
	H.eq(over, false, "over range rejected")
	H.contains(overError, "<= 10")

	local bad, badError = C.run("rangeprobe abc", { record = false })
	H.eq(bad, false, "non-number rejected")
	H.contains(badError, "must be a number")
end)

H.test("boolean / choice / extra argument validation", function()
	C.register({
		name = "boolprobe",
		group = "Test",
		description = "",
		usage = "boolprobe [on|off]",
		args = { { name = "state", type = "boolean", required = false, default = true } },
		run = function(ctx)
			return true, tostring(ctx.args.state)
		end,
	})
	local ok, output = C.run("boolprobe maybe", { record = false })
	H.eq(ok, false, "invalid boolean rejected")
	H.contains(output, "must be on/off")

	C.register({
		name = "choiceprobe",
		group = "Test",
		description = "",
		usage = "choiceprobe <a|b>",
		args = { { name = "mode", type = "choice", required = true, choices = { "Alpha", "Beta" } } },
		run = function(ctx)
			return true, ctx.args.mode
		end,
	})
	local choiceOk, choiceOutput = C.run("choiceprobe beta", { record = false })
	H.truthy(choiceOk, "choice is case-insensitive")
	H.eq(choiceOutput, "Beta", "canonical choice returned")

	C.register({
		name = "strictprobe",
		group = "Test",
		description = "",
		usage = "strictprobe [value]",
		args = { { name = "value", type = "string", required = false } },
		run = function()
			return true, "ran"
		end,
	})
	local extra, extraError = C.run("strictprobe one two", { record = false })
	H.eq(extra, false, "extra args rejected when not allowExtra")
	H.contains(extraError, "too many arguments")
end)

H.test("handlers returning false become failures", function()
	C.register({
		name = "failprobe",
		group = "Test",
		description = "",
		usage = "failprobe",
		run = function()
			return false, "nope"
		end,
	})
	local ok, output = C.run("failprobe", { record = false })
	H.eq(ok, false, "failure propagated")
	H.eq(output, "nope", "failure message preserved")
end)

H.test("unknown commands suggest a close match", function()
	local ok, output = C.run("flyprob", { record = false })
	H.eq(ok, false, "unknown command")
	H.contains(output, "Unknown command")
	H.contains(output, "Did you mean: flyprobe")
end)

H.test("&& chains run every segment and aggregate failures", function()
	local calls = {}
	C.register({
		name = "chaina",
		group = "Test",
		description = "",
		usage = "chaina",
		run = function()
			table.insert(calls, "a")
			return true, "A"
		end,
	})
	C.register({
		name = "chainb",
		group = "Test",
		description = "",
		usage = "chainb",
		run = function()
			table.insert(calls, "b")
			return true, "B"
		end,
	})
	local ok, output = C.run("chaina && nope_chain && chainb", { record = false })
	H.eq(ok, false, "chain reports failure")
	H.eq(#calls, 2, "both valid segments ran")
	H.contains(output, "A")
	H.contains(output, "B")
	H.contains(output, "Unknown command: nope_chain")
end)

H.test("semicolon prefix is rejected without conflicting with Reviz", function()
	local ok, output = C.run(";cmds", { record = false })
	H.eq(ok, false, "semicolon prefix not treated as a menu command")
	H.contains(output, "reserved for Reviz/ShatterVast")
end)

H.test("no arbitrary Lua evaluation", function()
	local original = loadstring
	local called = false
	loadstring = function()
		called = true
		error("loadstring must not be called")
	end
	local ok, output = C.run([[loadstring("return 1")]], { record = false })
	loadstring = original
	H.eq(ok, false, "unknown command")
	H.eq(called, false, "loadstring was never invoked")
	H.contains(output, "Unknown command")

	local okPrint = C.run([[print("hello")]], { record = false })
	H.eq(okPrint, false, "print is not registered either")
end)

H.test("history dedupes and caps", function()
	C.clearHistory()
	C.run("chaina", { record = true })
	C.run("chaina", { record = true })
	H.eq(#C.history, 1, "consecutive duplicate is not stored")
	C.run("chainb", { record = true })
	H.eq(#C.history, 2, "new command stored")
	H.eq(C.history[1], "chainb", "newest first")
end)

H.test("help and cmds output are useful", function()
	C.register({
		name = "helpprobe",
		aliases = { "hp" },
		group = "Test",
		description = "help probe description",
		usage = "helpprobe [x]",
		args = { { name = "x", type = "string", required = false } },
		run = function()
			return true
		end,
	})
	local ok, text = C.help("helpprobe")
	H.truthy(ok, "help found command")
	H.contains(text, "helpprobe")
	H.contains(text, "aliases: hp")
	H.contains(text, "usage: helpprobe [x]")
	H.contains(text, "help probe description")

	local listOk, listing = C.help(nil)
	H.truthy(listOk, "list ok")
	H.contains(listing, "[Test]")
	H.contains(listing, "helpprobe")
	H.contains(listing, "commands. Type")
end)

H.test("suggest ranks prefix matches first", function()
	local results = C.suggest("chain", 5)
	H.truthy(#results >= 2, "both chain commands found")
	H.eq(results[1].def.name, "chaina", "alphabetical prefix match first")
	local alias = C.suggest("hp", 5)
	H.truthy(#alias >= 1, "alias search works")
	H.eq(alias[1].def.name, "helpprobe", "alias resolves to command")
end)

H.finish()
