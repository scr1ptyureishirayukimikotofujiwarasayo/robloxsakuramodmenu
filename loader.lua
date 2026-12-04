-- Sakura Mod Menu loader
-- Fetches and runs each organized module from this repository.
--
-- 0.7.1: every failure is module-aware. A failed fetch/compile/run names the
-- exact module instead of bubbling an opaque error out of the whole loader.
-- Core modules are ordered dependencies: if one of them fails the boot is
-- aborted with a single clear warning (a partial menu would be worse than no
-- menu). Optional/payload modules warn and let the rest boot.
local BASE_URL = "https://raw.githubusercontent.com/scr1ptyureishirayukimikotofujiwarasayo/robloxsakuramodmenu/main/"

local CORE = {
	["src/core/compat.lua"] = true,
	["src/core/services.lua"] = true,
	["src/core/notify.lua"] = true,
	["src/core/state.lua"] = true,
	["src/core/actions.lua"] = true,
	["src/core/config.lua"] = true,
	["src/core/commands.lua"] = true,
	["src/core/keybinds.lua"] = true,
	["src/ui/menu.lua"] = true,
	["src/init.lua"] = true,
}

local function warnModule(path, stage, err)
	warn(string.format("[ModMenu] %s failed (%s): %s", path, stage, tostring(err)))
end

local function fetch(path)
	local ok, result = pcall(function()
		return game:HttpGet(BASE_URL .. path, true)
	end)
	if not ok then
		return nil, tostring(result)
	end
	if type(result) ~= "string" or result == "" then
		return nil, "empty response"
	end
	return result, nil
end

local function run(path)
	local source, fetchError = fetch(path)
	if not source then
		warnModule(path, "fetch", fetchError or "no source")
		return nil, false
	end
	if type(loadstring) ~= "function" then
		warnModule(path, "compile", "loadstring is not available in this executor")
		return nil, false
	end
	local chunk, compileError = loadstring(source)
	if not chunk then
		warnModule(path, "compile", compileError or "unknown compile error")
		return nil, false
	end
	local ok, result = pcall(chunk)
	if not ok then
		warnModule(path, "run", result)
		return nil, false
	end
	return result, true
end

local MODULES = {
	"src/core/compat.lua",
	"src/core/services.lua",
	"src/core/notify.lua",
	"src/core/state.lua",
	"src/core/actions.lua",
	"src/core/waypoints.lua",
	"src/core/players.lua",
	"src/core/config.lua",
	"src/core/commands.lua",
	"src/core/keybinds.lua",
	"src/ui/theme.lua",
	"src/ui/components.lua",
	"src/ui/menu.lua",
	"src/ui/palette.lua",
	"src/features/movement.lua",
	"src/features/visual.lua",
	"src/features/character.lua",
	"src/features/waypoints.lua",
	"src/features/playerutil.lua",
	"src/features/utility.lua",
	"src/features/teleport.lua",
	"src/features/world.lua",
	"src/features/qol.lua",
	"src/features/protection.lua",
	"src/features/interaction.lua",
	"src/features/misc.lua",
	"src/features/dex_core.lua",
	"src/features/dex_ui.lua",
	"src/features/dex.lua",
	"src/features/reviz.lua",
	"src/features/shattervast.lua",
	"src/features/commandset.lua",
	"src/init.lua",
}

for _, path in MODULES do
	local _, ok = run(path)
	if not ok and CORE[path] then
		warn(string.format("[ModMenu] Core module %s failed; aborting boot so the menu cannot run half-initialised.", path))
		return nil
	end
end

if type(_G.ModMenu) ~= "table" then
	warn("[ModMenu] The menu did not initialise - check the console for the module errors above.")
end

return _G.ModMenu
