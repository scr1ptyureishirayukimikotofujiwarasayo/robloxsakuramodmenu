--!strict
-- core/services.luau
-- Resolve each service through cloneref when the executor provides it (defuses
-- sandbox-tampering detection on game services), wrapped in pcall so a broken
-- cloneref implementation can never take the whole menu down at load.
local function resolveService(name: string): Instance
	local raw = game:GetService(name)
	local ok, cloned = pcall(function()
		if type(cloneref) == "function" then
			return cloneref(raw)
		end
		return raw
	end)
	if ok and cloned then
		return cloned
	end
	return raw
end

local cachedServices = {
	Players = resolveService("Players"),
	RunService = resolveService("RunService"),
	UserInputService = resolveService("UserInputService"),
	TweenService = resolveService("TweenService"),
	StarterGui = resolveService("StarterGui"),
	Lighting = resolveService("Lighting"),
	TeleportService = resolveService("TeleportService"),
	HttpService = resolveService("HttpService"),
	ReplicatedStorage = resolveService("ReplicatedStorage"),
	Workspace = resolveService("Workspace"),
	SoundService = resolveService("SoundService"),
	TextService = resolveService("TextService"),
}

ModMenu = ModMenu or {}
ModMenu.Services = cachedServices
ModMenu.LocalPlayer = cachedServices.Players.LocalPlayer
ModMenu.Camera = cachedServices.Workspace.CurrentCamera
