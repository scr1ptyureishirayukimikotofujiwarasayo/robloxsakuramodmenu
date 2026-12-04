-- SakuraVibes999's Reviz Admin (revived from Reviz Admin V2)
-- Rebranded for sakuravibes999.
--
-- What changed, without changing the command set:
--   * both command handlers are now one Execute() (the chat copy and the
--     command bar copy had drifted apart; the bar was missing prefix,
--     clickdel and noclickdel).
--   * the command bar accepts both 'kill bob' and ':kill bob'.
--   * deprecated-but-working aliases use their canonical names
--     (:Connect, :IsA, :GetChildren, .ClassName, TextSize).
--   * R6 body parts resolve to R15 equivalents, so R15 games no longer
--     throw on Torso/Left Leg/...
--   * chat falls back to TextChatService when the legacy
--     DefaultChatSystemChatEvents folder is absent.
--   * the four dead GetObjects GUI assets degrade with a warning; ;explorer
--     also tries a local Dex file instead.
--   * fixcam no longer destroys Workspace.CurrentCamera.
--   * notifications are pcall'd, so one failure cannot abort a command.
--   * 'remotes' replaces its listeners instead of stacking them.
--   * re-executing unloads the previous run (no double menus, loops or keys).
--   * 'script.Disabled' (nil in an executor) removed from ;invisible.
--
-- Press the prefix key (default ';') to focus the bar.
-- Run check-reviz.py next to this file for the static checks.

-- Credits to infinite yield, harkinian, dex creators
 
prefix = ";"
task.wait(0.3)
Commands = {
    '[-] cmdbar is shown when ; is pressed.',
    '[1] kill [plr] -- You need a tool! Will kill the player, use rkill to kill you and player',
    '[2] bring [plr] -- You need a tool! Will bring player to you',
    '[3] spin [plr] -- You need a tool! Makes you and the player spin crazy',
    '[4] unspin -- Use after using spin cmd and dying, so you stop loop teleporting',
    '[5] attach [plr] -- You need a tool! Attaches you to player',
    '[6] unattach [plr] -- Attempts to unattach you from a player',
    '[7] follow [plr] -- Makes you follow behind the player',
    '[8] unfollow',
    '[9] freefall [plr] -- You need a tool! Teleports you and the player up into the air',
    '[10] trail [plr] -- The opposite of follow, you stay infront of player',
    '[11] untrail',
    '[12] orbit [plr] -- Makes you orbit the player',
    '[13] unorbit',
    '[14] fling [plr] -- Makes you fling the player',
    '[15] unfling',
    '[16] fecheck -- Checks if the game is FE or not',
    '[17] void [plr] -- Teleports player to the void',
    '[18] noclip -- Gives you noclip to walk through walls',
    '[19] clip -- Removes noclip',
    '[20] speed [num]/ws [num] -- Changes how fast you walk 16 is default',
    '[21] jumppower [num]/jp [num] -- Changes how high you jump 50 is default',
    '[22] hipheight [num]/hh [num] -- Changes how high you float 0 is default',
    '[23] default -- Changes your speed, jumppower and hipheight to default values',
    '[24] annoy [plr] -- Loop teleports you to the player',
    '[25] unannoy',
    '[26] headwalk [plr] -- Loop teleports you to the player head',
    '[27] unheadwalk',
    '[28] nolimbs -- Removes your arms and legs',
    '[29] god -- Gives you FE Godmode',
    '[30] drophats -- Drops your accessories',
    '[31] droptool -- Drops any tool you have equipped',
    '[32] loopdhats -- Loop drops your accessories',
    '[33] unloopdhats',
    '[34] loopdtool -- Loop drops any tools you have equipped',
    '[35] unloopdtool',
    '[36] invisible -- Gives you invisibility CREDIT TO TIMELESS',
    '[37] view [plr] -- Changes your camera to the player character',
    '[38] unview',
    '[39] goto [plr] -- Teleports you to player',
    '[40] fly -- Allows you to fly, credit to Infinite Yield',
    '[41] unfly',
    '[42] chat [msg] -- Makes you chat a message',
    '[43] spam [msg] -- Spams a message',
    '[44] unspam',
    '[45] spamwait [num] -- Changes delay of chatting a message for the spam command in seconds default is 1 second',
    '[46] pmspam [plr] -- Spams a player in private message',
    '[47] unpmspam',
    '[48] cfreeze [plr] -- Freezes a player on your client, they will only be frozen for you',
    '[49] uncfreeze [plr]',
    '[50] unlockws -- Unlocks the workspace',
    '[51] lockws -- Locks the workspace',
    '[52] btools -- Gives you btools that will only show to you useful for deleting certain blocks only for you',
    '[53] pstand -- Enables platform stand',
    '[54] unpstand -- Disables platform stand',
    '[55] blockhead -- Removes your head mesh',
    '[56] sit',
    '[57] bringobj [obj] -- Only shows on client, brings an object/part to you constantly, can be used to bring healing parts, weapons, money etc, type in exact name',
    '[58] wsvis [num] -- Changes visibility of workspace parts, num should be between 0 and 1, only shows client sided',
    '[59] hypertotal -- Loads in my FE GUI Hypertotal',
    '[60] cmds -- Prints all commands',
    '[61] rmeshhats/blockhats -- Removes the meshes of all your accessories aka block hats',
    '[62] rmeshtool/blocktool -- Removes the mesh of the tool you have equipped aka block tool',
    '[63] spinner -- Makes you spin',
    '[64] nospinner',
    '[65] reach [num] -- Gives you reach, mostly used for swords, say ;reachd for default and enter number after for custom',
    '[66] noreach -- Removes reach, must have tool equipped',
    '[67] rkill [plr] -- Kills you and the player, use kill to just kill the player without dying',
    '[68] tp me [plr] -- Alternative to goto',
    '[69] cbring [plr] -- Brings player infront of you, shows only on client, allows you to do damage to player',
    '[70] uncbring',
    '[71] swap [plr] -- You need a tool! Swaps players position with yours and your position with players',
    '[72] givetool [plr] -- Gives the tool you have equipped to the player',
    '[73] glitch [plr] -- Glitches you and the player, looks very cool',
    '[74] unglitch -- Unglitches you',
    '[75] grespawn -- Alternative to normal respawn and usually works best for when you want to reset with FE Godmode',
    '[76] explorer -- Loads up DEX',
    '[77] reset -- Resets your character.',
    '[78] anim [id] -- Applies an animation on you, must be created by ROBLOX',
    '[79] animgui -- Loads up Energize animations GUI',
    '[80] savepos -- Saves your current position',
    '[81] loadpos -- Teleports you to your saved position',
    '[82] bang [plr] -- 18+ will not work if you have FE Godmode on',
    '[83] unbang',
    '[84] delcmdbar -- Removes the command bar completely',
    '[85] bringmod [obj] -- Brings all the parts in a model, client only, comes from ;bringobj enter exact name of model',
    '[86] shutdown -- Uses harkinians script to shutdown server',
    '[87] respawn -- If grespawn doesnt work you can use respawn',
    '[88] delobj [obj] -- Deletes a certain brick in workspace, client sided',
    '[89] getplrs -- Prints all players in game',
    '[90] deldecal -- Deletes all decals client sided',
    '[91] opfinality -- Loads in my FE GUI Opfinality',
    '[92] remotes -- Prints all remotes in the game in the console when added',
    '[93] noremotes -- Stops printing remotes',
    '[94] tpdefault -- Stops all loop teleports to a player',
    '[95] stopsit -- Will not allow you to sit',
    '[96] gosit -- Allows you to sit',
    '[97] clicktp -- Enables click tp',
    '[98] noclicktp -- Disables click tp',
    '[99] toolson -- If any tools are dropped in the workspace you will automatically get them',
    '[100] toolsoff -- Stops ;toolson',
    '[101] version -- Gets the admin version',
    '[102] state [num] -- Changes your humanoid state, ;unstate to stop.',
    '[103] gravity [num] -- Changes workspace gravity default is 196.2',
    '[104] pgs -- Checks if the game has PGSPhysicsSolverEnabled enabled',
    '[105] clickdel -- Delete any block you press q on, client sided',
    '[106] noclickdel -- Stops clickdel',
    '[107] looprhats -- Loop removes mesh of your hats/loop block hats',
    '[108] unlooprhats -- Stops loop removing mesh',
    '[109] looprtool -- Loop removes mesh of your tool/loop block tools',
    '[110] unlooprtool -- Stops loop removing mesh',
    '[111] givealltools [plr] -- Gives all the tools you have in your backpack to the player',
    '[112] age [plr] -- Makes you chat the account age of the player',
    '[113] id [plr] -- Makes you chat the account ID of the player',
    '[114] .age [plr] -- Privately shows you the account age of the player',
    '[115] .id [plr] -- Privately shows you the account ID of the player',
    '[116] gameid -- Shows the game ID',
    '[117] removeinvis -- Removes all invisible walls/parts, client sided',
    '[118] removefog -- Removes fog, client sided',
    '[119] disable -- Disables your character by removing humanoid',
    '[120] enable -- Enables your character by adding humanoid',
    '[121] prefix [key] -- Changes the prefix used, default is ;',
    '[122] ;resetprefix -- Resets the prefix to ; incase you change it to an unusable prefix. Say exactly ";resetprefix" to do this command, no matter what your prefix is set to.',
    '[123] flyspeed [num] -- Change your fly speed, default is 1',
    '[124] carpet [plr] -- Makes you a carpet for a player, will not work if FE Godmode is on',
    '[125] uncarpet -- Stops carpet player',
    '[126] stare [plr] -- Turns your character to stare at another player',
    '[127] unstare -- Stops stare player',
    '[128] logchat -- Logs all chat (including /e and whispers) of all players',
    '[129] unlogchat -- Disables logchat',
    '[130] fixcam -- Fixes/resets your camera',
    '[131] unstate -- Stops changing state',
    '[132] unbringobj -- Stops bringobj',
    '[133] unbringmod -- Stops bringmod',
    '[134] unremoveinvis -- Restores parts hidden by removeinvis',
    '[135] unremovefog -- Restores fog after removefog',
    '[136] rejoin -- Rejoins the same server',
    '[137] serverhop -- Hops to a random other server in this game',
    '[138] fov [num] -- Sets your field of view, no number resets to 70',
    '[139] fullbright -- Full brightness, no shadows or fog',
    '[140] unfullbright -- Restores lighting after fullbright',
    '[141] esp / unesp -- Highlights other players (client sided)',
    '[142] antiafk / unantiafk -- Stops you from being kicked while idle',
    '[143] notify -- Toggles notifications on/off',
    '[144] unload -- Unloads the admin (same as RevizAdminUnload)',
    '[145] re -- Alternative to reset',
}

-- ============================================================
-- Reviz Admin revival - compatibility layer
-- Keeps the original command names and behaviour, replaces the
-- Roblox APIs that no longer exist and makes the script reload-safe.
-- ============================================================

local function revizGetGenv()
    local ok, env = pcall(function() return getgenv() end)
    if ok and type(env) == "table" then return env end
    return _G
end

local RevizEnv = revizGetGenv()
if type(RevizEnv.RevizAdminUnload) == "function" then
    pcall(RevizEnv.RevizAdminUnload)
end
if type(_G.RevizAdminUnload) == "function" and _G.RevizAdminUnload ~= RevizEnv.RevizAdminUnload then
    pcall(_G.RevizAdminUnload)
end

local revizConnections = {}
local function on(signal, handler)
    local connection = signal:Connect(handler)
    table.insert(revizConnections, connection)
    return connection
end

-- Keeps the long lived loops alive and stops them spamming the console after a death.
local revizLoopErrors = {}
local function guarded(handler)
    return function(...)
        local ok, err = pcall(handler, ...)
        if not ok then
            local key = tostring(err)
            if not revizLoopErrors[key] then
                revizLoopErrors[key] = true
                warn("[reviz] loop error (further repeats suppressed): " .. key)
            end
        end
    end
end

-- 'remotes' used to add another set of listeners every time it was run.
local revizRemoteConnections = {}
local function onRemotes(signal, handler)
    local connection = signal:Connect(handler)
    table.insert(revizRemoteConnections, connection)
    return connection
end

local function clearRemotes()
    for _, connection in ipairs(revizRemoteConnections) do
        pcall(function() connection:Disconnect() end)
    end
    revizRemoteConnections = {}
end

local function onGuarded(signal, handler)
    return on(signal, guarded(handler))
end

local StarterGuiService = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local WorkspaceService = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")

-- Every container a Reviz ScreenGui may live in, best first. CoreGui is listed
-- but assigning a ScreenGui straight to it throws on most executors, so every
-- attempt below is pcall'd. Parenting unguarded is exactly what made "toggle
-- Reviz on" silently do nothing: the ScreenGui failed to parent and the error
-- was swallowed by the caller's pcall.
local function guiParents()
    local parents = {}
    if type(gethui) == "function" then
        local ok, parent = pcall(gethui)
        if ok and typeof(parent) == "Instance" then table.insert(parents, parent) end
    end
    local okCore, coreGui = pcall(function() return game:GetService("CoreGui") end)
    if okCore and typeof(coreGui) == "Instance" then table.insert(parents, coreGui) end
    local lp = game:GetService("Players").LocalPlayer
    local pg = lp and lp:FindFirstChild("PlayerGui")
    if pg then table.insert(parents, pg) end
    return parents
end

-- Parents a ScreenGui to the first container that actually accepts it. Returns
-- false (never throws) when none work, so the caller can report it instead of
-- dying silently.
local function parentGui(gui)
    for _, parent in ipairs(guiParents()) do
        local ok = pcall(function() gui.Parent = parent end)
        if ok and gui.Parent ~= nil then return true end
    end
    return false
end

-- Notifications can be silenced with the ;notify command.
notificationsEnabled = true

local function safeSetCore(name, data)
    if not notificationsEnabled and name == "SendNotification" then return end
    local ok, err = pcall(function()
        return StarterGuiService:SetCore(name, data)
    end)
    if not ok then
        warn("[reviz] SetCore " .. tostring(name) .. " failed: " .. tostring(err))
    end
end

local function sendChat(text)
    local legacy = pcall(function()
        local chatEvents = game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents")
        local request = chatEvents and chatEvents:FindFirstChild("SayMessageRequest")
        if not request then error("legacy chat system not present") end
        request:FireServer(text, "All")
    end)
    if legacy then return true end
    local modern = pcall(function()
        local channels = TextChatService:FindFirstChild("TextChannels")
        local channel = channels and (channels:FindFirstChild("RBXGeneral") or channels:FindFirstChild("General"))
        if not channel then error("no TextChatService channel") end
        channel:SendAsync(text)
    end)
    if not modern then
        warn("[reviz] chat send failed: " .. tostring(text))
    end
    return modern
end

local function loadAnim(humanoid, animation)
    if not humanoid then return nil end
    local animator = humanoid:FindFirstChildOfClass("Animator")
    if not animator then
        animator = Instance.new("Animator")
        animator.Parent = humanoid
    end
    return animator:LoadAnimation(animation)
end

-- R6 name -> R15 fallbacks, so the R6-era commands do not throw in R15 games.
local LIMB_ALIASES = {
    ["Torso"] = { "Torso", "UpperTorso", "LowerTorso", "HumanoidRootPart" },
    ["Left Leg"] = { "Left Leg", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" },
    ["Right Leg"] = { "Right Leg", "RightUpperLeg", "RightLowerLeg", "RightFoot" },
    ["Left Arm"] = { "Left Arm", "LeftUpperArm", "LeftLowerArm", "LeftHand" },
    ["Right Arm"] = { "Right Arm", "RightUpperArm", "RightLowerArm", "RightHand" },
}

local function limb(character, name)
    if not character then return nil end
    local candidates = LIMB_ALIASES[name] or { name }
    for _, candidate in ipairs(candidates) do
        local part = character:FindFirstChild(candidate)
        if part then return part end
    end
    return character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head")
end

local function anchorCharacter(character, anchored)
    if not character then return end
    for _, name in ipairs({ "Left Leg", "Left Arm", "Right Leg", "Right Arm", "Torso" }) do
        local part = limb(character, name)
        if part then part.Anchored = anchored end
    end
    local head = character:FindFirstChild("Head")
    if head then head.Anchored = anchored end
end

local function removeMesh(handle)
    if not handle then return end
    local mesh = handle:FindFirstChild("Mesh") or handle:FindFirstChildOfClass("SpecialMesh")
    if mesh then mesh:Destroy() end
end

local function loadAsset(assetId, label)
    local ok, err = pcall(function()
        local objects = game:GetObjects(assetId)
        local source = objects and objects[1] and objects[1].Source
        if not source then error("asset source unavailable") end
        local chunk = loadstring(source)
        if not chunk then error("asset did not compile") end
        chunk()
    end)
    if not ok then
        warn("[reviz] " .. tostring(label or assetId) .. " unavailable: " .. tostring(err))
    end
    return ok
end

local REVIZ_REPO_BASE = "https://raw.githubusercontent.com/scr1ptyureishirayukimikotofujiwarasayo/robloxsakuramodmenu/main/"

local function loadDex()
    if loadAsset("rbxassetid://492005721", "Dex asset") then return true end
    if type(readfile) == "function" then
        for _, path in ipairs({ "Dex Explorer (Embedded).lua", "Dex Explorer.lua", "dex.lua" }) do
            local ok, data = pcall(readfile, path)
            if ok and type(data) == "string" and #data > 1000 then
                local chunk = loadstring(data)
                if chunk and pcall(chunk) then return true end
            end
        end
    end
    -- Fetch the repo copy of dex.lua when there is no local file.
    local okHttp, source = pcall(function()
        return game:HttpGet(REVIZ_REPO_BASE .. "dex.lua", true)
    end)
    if okHttp and type(source) == "string" and #source > 1000 then
        local chunk = loadstring(source)
        if chunk and pcall(chunk) then return true end
    end
    safeSetCore("SendNotification", {
        Title = "Dex unavailable",
        Text = "The old asset is gone. Put Dex Explorer (Embedded).lua in your executor workspace.",
    })
    return false
end

local function pgsEnabled()
    local ok, result = pcall(function() return WorkspaceService:PGSIsEnabled() end)
    if ok and result ~= nil then return result end
    local ok2, result2 = pcall(function() return WorkspaceService.PGSPhysicsSolverEnabled end)
    if ok2 then return result2 end
    return true
end

-- Every Reviz ScreenGui carries this attribute. The unload hook destroys only
-- tagged GUIs, so a game's own "RevizAdmin"-named (or similarly generic) GUI is
-- never touched by a name collision.
local function newOwnedScreenGui()
    local gui = Instance.new("ScreenGui")
    pcall(function()
        gui:SetAttribute("RevizOwned", true)
    end)
    return gui
end

local function destroyGui(name)
    for _, parent in ipairs(guiParents()) do
        local ok, gui = pcall(function() return parent:FindFirstChild(name) end)
        local owned = false
        if ok and gui then
            pcall(function()
                owned = gui:GetAttribute("RevizOwned") == true
                    or gui:GetAttribute("ModMenuRevizOwned") == true
            end)
        end
        if ok and gui and owned then gui:Destroy() end
    end
end

local revizAlive = true

local function restoreInvisParts()
    if type(removedInvisParts) == "table" then
        for part, saved in pairs(removedInvisParts) do
            if part and part.Parent == nil and saved then
                pcall(function()
                    part.Parent = saved.parent
                    part.CFrame = saved.cframe
                end)
            end
        end
        removedInvisParts = {}
    end
end

local function restoreFog()
    if type(fogOriginal) == "table" then
        pcall(function()
            game:GetService("Lighting").FogStart = fogOriginal.start
            game:GetService("Lighting").FogEnd = fogOriginal.fogEnd
        end)
        fogOriginal = nil
    end
end

-- Fly key bindings are tracked so ;fly again or ;unfly releases the old set
-- (previously every ;fly stacked another WASD handler that never disconnected).
-- Declared before the unload hook so the hook can release them too.
local revizFlyKeyConns = {}
local function unbindRevizFlyKeys()
    for _, conn in ipairs(revizFlyKeyConns) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(revizFlyKeyConns)
end

RevizEnv.RevizAdminUnload = function()
    revizAlive = false
    spamming = false
    spammingpm = false
    cbring = false
    cbringall = false
    bringobjing = false
    bringmoding = false
    restoreInvisParts()
    restoreFog()
    -- Restore lighting snapshot from ;fullbright.
    local o = fullbrightOriginal
    if o then
        pcall(function()
            local lighting = game:GetService("Lighting")
            lighting.Brightness = o.brightness
            lighting.Ambient = o.ambient
            lighting.ClockTime = o.clock
            lighting.FogEnd = o.fogEnd
            lighting.FogStart = o.fogStart
            lighting.GlobalShadows = o.shadows
        end)
        fullbrightOriginal = nil
    end
    -- Release fly keys and the ;invisible touch box.
    pcall(unbindRevizFlyKeys)
    if typeof(invisBoxCon) == "RBXScriptConnection" then pcall(function() invisBoxCon:Disconnect() end) end
    if typeof(invisBox) == "Instance" and invisBox.Parent then pcall(function() invisBox:Destroy() end) end
    -- Remove ESP highlights.
    for _, p in ipairs(game:GetService("Players"):GetPlayers()) do
        if p.Character then
            local hl = p.Character:FindFirstChild("RevizESP")
            if hl then pcall(function() hl:Destroy() end) end
        end
    end
    if antiafkConn then
        pcall(function() antiafkConn:Disconnect() end)
        antiafkConn = nil
    end
    for _, connection in ipairs(revizConnections) do
        pcall(function() connection:Disconnect() end)
    end
    revizConnections = {}
    clearRemotes()
    destroyGui("RevizAdmin")
    destroyGui("RevizAdminCMDS")
    destroyGui("RevizAdminIntro")
end

-- Register the hook on the plain global as well: on some executors getgenv()
-- hands back views that are not table-stable, so a hook written only through
-- one view may not be readable through another. _G is always the same table.
_G.RevizAdminUnload = RevizEnv.RevizAdminUnload

-- The original never initialised these, which made spam/fly misbehave.
if spamdelay == nil then spamdelay = 1 end
if speedfly == nil then speedfly = 1 end

speedget = 1
 
lplayer = game:GetService("Players").LocalPlayer
 
on(lplayer.CharacterAdded, function(character)
    spin = false
    flying = false
    staring = false
    banpl = false
end)

-- Reset loop flags when the tracked player leaves; otherwise the loops kept
-- indexing a gone player every frame.
on(game:GetService("Players").PlayerRemoving, function(plr)
    if plr == spinplr then spin = false end
    if plr == flwplr then followed = false end
    if plr == trlplr then traill = false end
    if plr == annplr then annoying = false end
    if plr == hdwplr then hwalk = false end
    if plr == stareplr then staring = false end
    if plr == bplrr then banpl = false end
end)
 
function change()
    prefix = prefix
    speedfly = speedfly
end
 
function GetPlayer(String) -- Credit to Timeless/xFunnieuss
    local Found = {}
    String = tostring(String or "")
    if String == "" then return Found end
    local strl = String:lower()
    local players = game:GetService("Players"):GetPlayers()
    if strl == "all" then
        for i,v in ipairs(players) do
            table.insert(Found,v)
        end
    elseif strl == "others" then
        for i,v in ipairs(players) do
            if v ~= lplayer then
                table.insert(Found,v)
            end
        end  
    elseif strl == "me" then
        table.insert(Found,lplayer)
    else
        -- Exact username first, then exact display name, then username prefix,
        -- then display-name prefix. Deduped so multi-stage fallbacks never
        -- return the same player twice.
        local matched = {}
        for i,v in ipairs(players) do
            if v.Name:lower() == strl then
                matched[v] = true
                table.insert(Found,v)
            end
        end
        if #Found == 0 then
            for i,v in ipairs(players) do
                local dn = tostring(v.DisplayName):lower()
                if dn == strl and not matched[v] then
                    matched[v] = true
                    table.insert(Found,v)
                end
            end
        end
        if #Found == 0 then
            for i,v in ipairs(players) do
                if v.Name:lower():sub(1, #strl) == strl then
                    matched[v] = true
                    table.insert(Found,v)
                end
            end
        end
        if #Found == 0 then
            for i,v in ipairs(players) do
                local dn = tostring(v.DisplayName):lower()
                if dn:sub(1, #strl) == strl and not matched[v] then
                    matched[v] = true
                    table.insert(Found,v)
                end
            end
        end
    end
    return Found    
end
 
local Mouse = lplayer:GetMouse()
 
spin = false
followed = false
traill = false
noclip = false
annoying = false
hwalk = false
droppinghats = false
droppingtools = false
flying = false
spamdelay = 1
spamming = false
spammingpm = false
cbringing = false
remotes = true
added = true
binds = false
stopsitting = false
clickgoto = false
gettingtools = false
removingmeshhats = false
removingmeshtool = false
clickdel = false
staring = false
chatlogs = false
banpl = false
changingstate = false
statechosen = 0
bringobjing = false
bringobjName = nil
bringmoding = false
bringmodName = nil
removedInvisParts = {}
fogOriginal = nil
 
adminversion = "SakuraVibes999's Reviz Admin by sakuravibes999, Version 2.0"
 
flying = false
speedfly = 1
 
function plrchat(plr, chat)
print(plr.Name..": "..tick().."\n"..chat)
end
 
for i,v in pairs(game:GetService("Players"):GetPlayers()) do
on(v.Chatted, function(chat)
if chatlogs then
plrchat(v, chat)
end
end)
end
on(game:GetService("Players").PlayerAdded, function(plr)
on(plr.Chatted, function(chat)
if chatlogs then
plrchat(plr, chat)
end
end)
end)
 
 
local ScreenGui = newOwnedScreenGui()
local Frame = Instance.new("Frame")
local CMDBAR = Instance.new("TextBox")
ScreenGui.Name = "RevizAdmin"
if not parentGui(ScreenGui) then
    warn("[reviz] could not parent the command bar to gethui/CoreGui/PlayerGui")
end
Frame.Parent = ScreenGui
Frame.BackgroundColor3 = Color3.new(0.3, 0.1, 0.1)
Frame.BackgroundTransparency = 0.3
Frame.Position = UDim2.new(0.5, 0, 0, 10)
Frame.Size = UDim2.new(0, 200, 0, 40)
Frame.Active = true
Frame.Draggable = true
CMDBAR.Name = "CMDBAR"
CMDBAR.Parent = Frame
CMDBAR.BackgroundColor3 = Color3.new(0.105882, 0.164706, 0.207843)
CMDBAR.BackgroundTransparency = 0.20000000298023
CMDBAR.Size = UDim2.new(0, 180, 0, 20)
CMDBAR.Position = UDim2.new(0.05, 0, 0.25, 0)
CMDBAR.Font = Enum.Font.SourceSansLight
CMDBAR.TextSize = 14
CMDBAR.TextColor3 = Color3.new(0.945098, 0.945098, 0.945098)
CMDBAR.TextScaled = true
CMDBAR.TextSize = 14
CMDBAR.TextWrapped = true
CMDBAR.Text = "Press ; to type, Enter to execute"
 
local CMDS = newOwnedScreenGui()
local CMDSFRAME = Instance.new("Frame")
local ScrollingFrame = Instance.new("ScrollingFrame")
local TextLabel = Instance.new("TextLabel")
local closegui = Instance.new("TextButton")
CMDS.Name = "RevizAdminCMDS"
if not parentGui(CMDS) then
    warn("[reviz] could not parent the CMDS window")
end
CMDSFRAME.Name = "CMDSFRAME"
CMDSFRAME.Parent = CMDS
CMDSFRAME.Active = true
CMDSFRAME.BackgroundColor3 = Color3.new(0.223529, 0.231373, 0.309804)
CMDSFRAME.BorderSizePixel = 0
CMDSFRAME.Draggable = true
CMDSFRAME.Position = UDim2.new(0, 315, 0, 100)
CMDSFRAME.Size = UDim2.new(0, 275, 0, 275)
CMDSFRAME.Visible = false
ScrollingFrame.Parent = CMDSFRAME
ScrollingFrame.BackgroundColor3 = Color3.new(0.160784, 0.160784, 0.203922)
ScrollingFrame.BorderSizePixel = 0
ScrollingFrame.Position = UDim2.new(0, 0, 0.0729999989, 0)
ScrollingFrame.Size = UDim2.new(1.04999995, 0, 0.92900002, 0)
	ScrollingFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
	ScrollingFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
TextLabel.Parent = ScrollingFrame
TextLabel.BackgroundColor3 = Color3.new(1, 1, 1)
TextLabel.BackgroundTransparency = 1
	TextLabel.Size = UDim2.new(0.93, 0, 0, 0)
	TextLabel.AutomaticSize = Enum.AutomaticSize.Y
TextLabel.Font = Enum.Font.SourceSans
TextLabel.TextSize = 18
TextLabel.Text = table.concat(Commands, ",\n")
	-- note below the list so the window stays current as commands are added
TextLabel.TextColor3 = Color3.new(1, 1, 1)
TextLabel.TextSize = 15
TextLabel.TextWrapped = true
TextLabel.TextXAlignment = Enum.TextXAlignment.Left
TextLabel.TextYAlignment = Enum.TextYAlignment.Top
closegui.Name = "closegui"
closegui.Parent = CMDSFRAME
closegui.BackgroundColor3 = Color3.new(0.890196, 0.223529, 0.0588235)
closegui.BorderSizePixel = 0
closegui.Position = UDim2.new(0.995000005, 0, 0, 0)
closegui.Size = UDim2.new(0.0545952693, 0, 0.0728644878, 0)
closegui.Font = Enum.Font.SourceSansBold
closegui.TextSize = 24
closegui.Text = "X"
closegui.TextColor3 = Color3.new(1, 1, 1)
closegui.TextSize = 20
 
on(closegui.MouseButton1Click, function()
    CMDSFRAME.Visible = false
end)
 
onGuarded(game:GetService('RunService').Stepped, function()
    local lchar = lplayer.Character
    local lroot = lchar and lchar:FindFirstChild("HumanoidRootPart")
    if not lroot then return end
    local function targetRoot(plrObj)
        local t = typeof(plrObj) == "Instance" and plrObj.Character
        local troot = t and t:FindFirstChild("HumanoidRootPart")
        return troot
    end
    if spin then
        local troot = targetRoot(spinplr)
        if troot then
            lroot.CFrame = troot.CFrame
        end
    end
    if followed then
        local troot = targetRoot(flwplr)
        if troot then
            lroot.CFrame = troot.CFrame + troot.CFrame.LookVector * -5
        end
    end
    if traill then
        local troot = targetRoot(trlplr)
        if troot then
            lroot.CFrame = troot.CFrame + troot.CFrame.LookVector * 5
        end
    end
    if annoying then
        local troot = targetRoot(annplr)
        if troot then
            lroot.CFrame = troot.CFrame
        end
    end
    if hwalk then
        local troot = targetRoot(hdwplr)
        if troot then
            lroot.CFrame = troot.CFrame + Vector3.new(0, 4, 0)
        end
    end
    if staring then
        local ltorso = limb(lchar, "Torso")
        local tchar = typeof(stareplr) == "Instance" and stareplr.Character
        local ttorso = tchar and limb(tchar, "Torso")
        if ltorso and ttorso then
            lroot.CFrame = CFrame.new(ltorso.Position, ttorso.Position)
        end
    end
end)
onGuarded(game:GetService('RunService').Stepped, function()
    if noclip then
        if lplayer.Character.Humanoid.RigType == Enum.HumanoidRigType.R6 then
            lplayer.Character.Head.CanCollide = false
            limb(lplayer.Character, "Torso").CanCollide = false
            limb(lplayer.Character, "Left Leg").CanCollide = false
            limb(lplayer.Character, "Right Leg").CanCollide = false
        else
            lplayer.Character.Humanoid:ChangeState(11)
        end
    end
    if changingstate then
        lplayer.Character.Humanoid:ChangeState(statechosen)
    end
end)
onGuarded(game:GetService('RunService').Stepped, function()
    if droppinghats then
        for i,v in pairs(lplayer.Character:GetChildren()) do
            if (v:IsA("Accessory")) or (v:IsA("Hat")) then
                v.Parent = workspace
            end
        end
    end
    if droppingtools then
        for i,v in pairs(lplayer.Character:GetChildren()) do
            if (v:IsA("Tool")) then
                v.Parent = workspace
            end
        end
    end
    if removingmeshhats then
        for i,v in pairs(lplayer.Character:GetChildren()) do
            if (v:IsA("Accessory")) or (v:IsA("Hat")) then
                removeMesh(v.Handle)
            end
        end
    end
    if removingmeshtool then
        for i,v in pairs(lplayer.Character:GetChildren()) do
            if (v:IsA("Tool")) then
                removeMesh(v.Handle)
            end
        end
    end
end)
onGuarded(game:GetService('RunService').Stepped, function()
    if banpl then
        local lchar = lplayer.Character
        local lroot = lchar and lchar:FindFirstChild("HumanoidRootPart")
        local tchar = typeof(bplrr) == "Instance" and bplrr.Character
        local troot = tchar and tchar:FindFirstChild("HumanoidRootPart")
        if lroot and troot then
            lroot.CFrame = troot.CFrame
        end
    end
end)
onGuarded(game:GetService('RunService').Stepped, function()
    if stopsitting then
        lplayer.Character.Humanoid.Sit = false
    end
end)
 
plr = lplayer
mouse = plr:GetMouse()
-- Click TP / click delete: UserInputService instead of the deprecated
-- mouse.KeyDown, with the gameProcessed filter so clicks on other GUIs are
-- ignored. The Mouse object is still used for the world target.
on(UserInputService.InputBegan, function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode ~= Enum.KeyCode.E then return end
    local character = lplayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if mouse.Target and root then
        if clickgoto then
            root.CFrame = CFrame.new(mouse.Hit.x, mouse.Hit.y + 5, mouse.Hit.z)
        elseif clickdel then
            mouse.Target:Destroy()
        end
    end
end)

on(game:GetService("Workspace").ChildAdded, function(part)
    if gettingtools then
        if part:IsA("Tool") and part:FindFirstChild("Handle") then
            local root = lplayer.Character and lplayer.Character:FindFirstChild("HumanoidRootPart")
            if root then
                part.Handle.CFrame = root.CFrame
            end
        end
    end
end)
 
-- ===== command dispatcher (shared by chat and the command bar) =====

-- Optional aliases: old/short names map onto canonical commands.
local COMMAND_ALIASES = {
    re = "reset",
    ws = "speed",
    jp = "jumppower",
    hh = "hipheight",
    help = "cmds",
}

-- Normalise one command line: force the prefix, lowercase only the command
-- word (arguments keep their case), apply aliases. Messages without the
-- prefix pass through untouched, so plain chat never triggers a command.
local function normalizeCommand(raw)
    if type(raw) ~= "string" or raw == "" then return raw end
    if string.sub(raw, 1, #prefix) ~= prefix then
        return raw
    end
    local body = string.sub(raw, #prefix + 1)
    body = string.gsub(body, "^%s+", "")
    local word, rest = string.match(body, "^(%S+)(.*)$")
    if not word then return raw end
    word = string.lower(word)
    if word == "resetprefix" then
        -- The recovery prefix reset is honoured no matter what prefix is set.
        return ";resetprefix"
    end
    word = COMMAND_ALIASES[word] or word
    return prefix .. word .. (rest or "")
end

local function Execute(msg)
    msg = normalizeCommand(msg)
    if string.sub(msg, 1, 6) == (prefix.."kill ") then
        if string.sub(msg, 7) == "me" then
            lplayer.Character.HumanoidRootPart.CFrame = CFrame.new(100000,0,100000)
        else
            for i,v in pairs(GetPlayer(string.sub(msg, 7)))do
                local NOW = lplayer.Character.HumanoidRootPart.CFrame
                lplayer.Character.Humanoid.Name = "1"
                local l = lplayer.Character["1"]:Clone()
                l.Parent = lplayer.Character
                l.Name = "Humanoid"
                task.wait(0.1)
                lplayer.Character["1"]:Destroy()
                game:GetService("Workspace").CurrentCamera.CameraSubject = lplayer.Character
                lplayer.Character.Animate.Disabled = true
                task.wait(0.1)
                lplayer.Character.Animate.Disabled = false
                lplayer.Character.Humanoid.DisplayDistanceType = "None"
                for i,v in pairs(game:GetService'Players'.LocalPlayer.Backpack:GetChildren())do
                lplayer.Character.Humanoid:EquipTool(v)
                end
                local function tp(player,player2)
                local char1,char2=player.Character,player2.Character
                if char1 and char2 then
                char1:MoveTo(char2.Head.Position)
                end
                end
                task.wait(0.1)
                lplayer.Character.HumanoidRootPart.CFrame = game:GetService("Players")[v.Name].Character.HumanoidRootPart.CFrame
                task.wait(0.2)
                lplayer.Character.HumanoidRootPart.CFrame = game:GetService("Players")[v.Name].Character.HumanoidRootPart.CFrame
                task.wait(0.5)
                lplayer.Character.HumanoidRootPart.CFrame = CFrame.new(Vector3.new(-100000,10,-100000))
                task.wait(0.7)
                tp(lplayer,game:GetService("Players")[v.Name])
                task.wait(0.7)
                lplayer.Character.HumanoidRootPart.CFrame = NOW
                safeSetCore("SendNotification", {
                Title = "Tools needed!";
                Text = "You need a tool in your backpack for this command!";
                })
            end
        end
    end
    if string.sub(msg, 1, 7) == (prefix.."bring ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 8)))do
            local NOW = lplayer.Character.HumanoidRootPart.CFrame
            lplayer.Character.Humanoid.Name = "1"
            local l = lplayer.Character["1"]:Clone()
            l.Parent = lplayer.Character
            l.Name = "Humanoid"
            task.wait(0.1)
            lplayer.Character["1"]:Destroy()
            game:GetService("Workspace").CurrentCamera.CameraSubject = lplayer.Character
            lplayer.Character.Animate.Disabled = true
            task.wait(0.1)
            lplayer.Character.Animate.Disabled = false
            lplayer.Character.Humanoid.DisplayDistanceType = "None"
            for i,v in pairs(game:GetService'Players'.LocalPlayer.Backpack:GetChildren())do
            lplayer.Character.Humanoid:EquipTool(v)
            end
            local function tp(player,player2)
            local char1,char2=player.Character,player2.Character
            if char1 and char2 then
            char1.HumanoidRootPart.CFrame = char2.HumanoidRootPart.CFrame
            end
            end
            local function getout(player,player2)
            local char1,char2=player.Character,player2.Character
            if char1 and char2 then
            char1:MoveTo(char2.Head.Position)
            end
            end
            tp(game:GetService("Players")[v.Name], lplayer)
            task.wait(0.2)
            tp(game:GetService("Players")[v.Name], lplayer)
            task.wait(0.5)
            lplayer.Character.HumanoidRootPart.CFrame = NOW
            task.wait(0.5)
            getout(lplayer, game:GetService("Players")[v.Name])
            task.wait(0.3)
            lplayer.Character.HumanoidRootPart.CFrame = NOW
            safeSetCore("SendNotification", {
            Title = "Tools needed!";
            Text = "You need a tool in your backpack for this command!";
            })
        end
    end
    if string.sub(msg, 1, 6) == (prefix.."spin ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 7))) do
            lplayer.Character.Humanoid.Name = "1"
            local l = lplayer.Character["1"]:Clone()
            l.Parent = lplayer.Character
            l.Name = "Humanoid"
            task.wait(0.1)
            lplayer.Character["1"]:Destroy()
            game:GetService("Workspace").CurrentCamera.CameraSubject = lplayer.Character
            lplayer.Character.Animate.Disabled = true
            task.wait(0.1)
            lplayer.Character.Animate.Disabled = false
            lplayer.Character.Humanoid.DisplayDistanceType = "None"
            lplayer.Character.Animate.Disabled = false
            for i,v in pairs(game:GetService'Players'.LocalPlayer.Backpack:GetChildren())do
            lplayer.Character.Humanoid:EquipTool(v)
            end
            lplayer.Character.HumanoidRootPart.CFrame = limb(game:GetService("Players")[v.Name].Character, "Left Arm").CFrame
            spinplr = v
            task.wait(0.5)
            spin = true
            safeSetCore("SendNotification", {
            Title = "Tools needed!";
            Text = "You need a tool in your backpack for this command!";
            })
        end
    end
    if string.sub(msg, 1, 7) == (prefix.."unspin") then
        spin = false
    end
    if string.sub(msg, 1, 8) == (prefix.."attach ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 9))) do
            lplayer.Character.Humanoid.Name = "1"
            local l = lplayer.Character["1"]:Clone()
            l.Parent = lplayer.Character
            l.Name = "Humanoid"
            task.wait(0.1)
            lplayer.Character["1"]:Destroy()
            game:GetService("Workspace").CurrentCamera.CameraSubject = lplayer.Character
            lplayer.Character.Animate.Disabled = true
            task.wait(0.1)
            lplayer.Character.Animate.Disabled = false
            lplayer.Character.Humanoid.DisplayDistanceType = "None"
            for i,v in pairs(game:GetService'Players'.LocalPlayer.Backpack:GetChildren())do
            lplayer.Character.Humanoid:EquipTool(v)
            end
            lplayer.Character.HumanoidRootPart.CFrame = limb(game:GetService("Players")[v.Name].Character, "Left Arm").CFrame
            task.wait(0.3)
            lplayer.Character.HumanoidRootPart.CFrame = limb(game:GetService("Players")[v.Name].Character, "Left Arm").CFrame
            attplr = v
            safeSetCore("SendNotification", {
            Title = "Tools needed!";
            Text = "You need a tool in your backpack for this command!";
            })
        end
    end
    if string.sub(msg, 1, 10) == (prefix.."unattach ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 11))) do
            local function getout(player,player2)
            local char1,char2=player.Character,player2.Character
            if char1 and char2 then
            char1:MoveTo(char2.Head.Position)
            end
            end
            getout(lplayer, game:GetService("Players")[v.Name])
        end
    end
    if string.sub(msg, 1, 8) == (prefix.."follow ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 9))) do
            followed = true
            flwplr = v
        end
    end
    if string.sub(msg, 1, 9) == (prefix.."unfollow") then
        followed = false
    end
    if string.sub(msg, 1, 10) == (prefix.."freefall ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 11))) do
            local NOW = lplayer.Character.HumanoidRootPart.CFrame
            lplayer.Character.Humanoid.Name = "1"
            local l = lplayer.Character["1"]:Clone()
            l.Parent = lplayer.Character
            l.Name = "Humanoid"
            task.wait(0.1)
            lplayer.Character["1"]:Destroy()
            game:GetService("Workspace").CurrentCamera.CameraSubject = lplayer.Character
            lplayer.Character.Animate.Disabled = true
            task.wait(0.1)
            lplayer.Character.Animate.Disabled = false
            lplayer.Character.Humanoid.DisplayDistanceType = "None"
            for i,v in pairs(game:GetService'Players'.LocalPlayer.Backpack:GetChildren())do
            lplayer.Character.Humanoid:EquipTool(v)
            end
            lplayer.Character.HumanoidRootPart.CFrame = game:GetService("Players")[v.Name].Character.HumanoidRootPart.CFrame
            task.wait(0.2)
            lplayer.Character.HumanoidRootPart.CFrame = game:GetService("Players")[v.Name].Character.HumanoidRootPart.CFrame
            task.wait(0.6)
            lplayer.Character.HumanoidRootPart.CFrame = NOW
            task.wait(0.6)
            lplayer.Character.HumanoidRootPart.CFrame = CFrame.new(0,50000,0)
            safeSetCore("SendNotification", {
            Title = "Tools needed!";
            Text = "You need a tool in your backpack for this command!";
            })
        end
    end
    if string.sub(msg, 1, 7) == (prefix.."trail ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 8))) do
            traill = true
            trlplr = v
        end
    end
    if string.sub(msg, 1, 8) == (prefix.."untrail") then
        traill = false
    end
    if string.sub(msg, 1, 7) == (prefix.."orbit ") then
        if string.sub(msg, 8) == "all" or string.sub(msg, 8) == "others" or string.sub(msg, 8) == "me" then
            lplayer.Character.HumanoidRootPart.CFrame = lplayer.Character.HumanoidRootPart.CFrame
        else
            for i,v in pairs(GetPlayer(string.sub(msg, 8))) do
                local o = Instance.new("RocketPropulsion")
                o.Parent = lplayer.Character.HumanoidRootPart
                o.Name = "Orbit"
                o.Target = game:GetService("Players")[v.Name].Character.HumanoidRootPart
                o:Fire()
                noclip = true
            end
        end
    end
    if string.sub(msg, 1, 8) == (prefix.."unorbit") then
        local root = lplayer.Character and lplayer.Character:FindFirstChild("HumanoidRootPart")
        local o = root and root:FindFirstChild("Orbit")
        if o then o:Destroy() end
        noclip = false
    end
    if string.sub(msg, 1, 7) == (prefix.."fling ") then
        if string.sub(msg, 8) == "all" or string.sub(msg, 8) == "others" or string.sub(msg, 8) == "me" then
            lplayer.Character.HumanoidRootPart.CFrame = lplayer.Character.HumanoidRootPart.CFrame
        else
            for i,v in pairs(GetPlayer(string.sub(msg, 8))) do
                local y = Instance.new("RocketPropulsion")
                y.Parent = lplayer.Character.HumanoidRootPart
                y.CartoonFactor = 1
                y.MaxThrust = 800000
                y.MaxSpeed = 1000
                y.ThrustP = 200000
                y.Name = "Fling"
                game:GetService("Workspace").CurrentCamera.CameraSubject = game:GetService("Players")[v.Name].Character.Head
                y.Target = game:GetService("Players")[v.Name].Character.HumanoidRootPart
                y:Fire()
                noclip = true
            end
        end
    end
    if string.sub(msg, 1, 8) == (prefix.."unfling") then
        noclip = false
        local root = lplayer.Character and lplayer.Character:FindFirstChild("HumanoidRootPart")
        local f = root and root:FindFirstChild("Fling")
        if f then f:Destroy() end
        local head = lplayer.Character and lplayer.Character:FindFirstChild("Head")
        if head then
            game:GetService("Workspace").CurrentCamera.CameraSubject = head
        end
        task.wait(0.4)
        local f2 = root and root:FindFirstChild("Fling")
        if f2 then f2:Destroy() end
    end
    if string.sub(msg, 1, 8) == (prefix.."fecheck") then
        if true then
            warn("FE is Enabled (Filtering Enabled)")
            safeSetCore("SendNotification", {
                Title = "FE is Enabled";
                Text = "Filtering Enabled. Enjoy using SakuraVibes999's Reviz Admin!";
            })
        else
            warn("FE is Disabled (Filtering Disabled) Consider using a different admin script.")
            safeSetCore("SendNotification", {
                Title = "FE is Disabled";
                Text = "Filtering Disabled. Consider using a different admin script.";
            })
        end
    end
    if string.sub(msg, 1, 6) == (prefix.."void ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 7))) do
            lplayer.Character.Humanoid.Name = "1"
            local l = lplayer.Character["1"]:Clone()
            l.Parent = lplayer.Character
            l.Name = "Humanoid"
            task.wait(0.1)
            lplayer.Character["1"]:Destroy()
            game:GetService("Workspace").CurrentCamera.CameraSubject = lplayer.Character
            lplayer.Character.Animate.Disabled = true
            task.wait(0.1)
            lplayer.Character.Animate.Disabled = false
            lplayer.Character.Humanoid.DisplayDistanceType = "None"
            for i,v in pairs(game:GetService'Players'.LocalPlayer.Backpack:GetChildren())do
            lplayer.Character.Humanoid:EquipTool(v)
            end
            lplayer.Character.HumanoidRootPart.CFrame = game:GetService("Players")[v.Name].Character.HumanoidRootPart.CFrame
            task.wait(0.2)
            lplayer.Character.HumanoidRootPart.CFrame = game:GetService("Players")[v.Name].Character.HumanoidRootPart.CFrame
            task.wait(0.6)
            lplayer.Character.HumanoidRootPart.CFrame = CFrame.new(999999999999999,0,999999999999999)
            safeSetCore("SendNotification", {
            Title = "Tools needed!";
            Text = "You need a tool in your backpack for this command!";
            })
        end
    end
    if string.sub(msg, 1, 7) == (prefix.."noclip") then
        noclip = true
        safeSetCore("SendNotification", {
        Title = "Noclip enabled";
        Text = "Type ;clip to disable";
        })
    end
    if string.sub(msg, 1, 5) == (prefix.."clip") then
        noclip = false
        safeSetCore("SendNotification", {
        Title = "Noclip disabled";
        Text = "Type ;noclip to enable";
        })
    end
    if string.sub(msg, 1, 7) == (prefix.."speed ") then
        lplayer.Character.Humanoid.WalkSpeed = (string.sub(msg, 8))
    end
    if string.sub(msg, 1, 4) == (prefix.."ws ") then
        lplayer.Character.Humanoid.WalkSpeed = (string.sub(msg, 5))
    end
    if string.sub(msg, 1, 11) == (prefix.."hipheight ") then
        lplayer.Character.Humanoid.HipHeight = (string.sub(msg, 12))
    end
    if string.sub(msg, 1, 4) == (prefix.."hh ") then
        lplayer.Character.Humanoid.HipHeight = (string.sub(msg, 5))
    end
    if string.sub(msg, 1, 11) == (prefix.."jumppower ") then
        lplayer.Character.Humanoid.JumpPower = (string.sub(msg, 12))
    end
    if string.sub(msg, 1, 4) == (prefix.."jp ") then
        lplayer.Character.Humanoid.JumpPower = (string.sub(msg, 5))
    end
    if string.sub(msg, 1, 8) == (prefix.."default") then
        lplayer.Character.Humanoid.JumpPower = 50
        lplayer.Character.Humanoid.WalkSpeed = 16
        lplayer.Character.Humanoid.HipHeight = 0
    end
    if string.sub(msg, 1, 7) == (prefix.."annoy ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 8))) do
            annoying = true
            annplr = v
        end
    end
    if string.sub(msg, 1, 8) == (prefix.."unannoy") then
        annoying = false
    end
    if string.sub(msg, 1, 10) == (prefix.."headwalk ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 11))) do
            hwalk = true
            hdwplr = v
        end
    end
    if string.sub(msg, 1, 11) == (prefix.."unheadwalk") then
        hwalk = false
    end
    if string.sub(msg, 1, 8) == (prefix.."nolimbs") then
        limb(lplayer.Character, "Left Leg"):Destroy()
        limb(lplayer.Character, "Left Arm"):Destroy()
        limb(lplayer.Character, "Right Leg"):Destroy()
        limb(lplayer.Character, "Right Arm"):Destroy()
    end
    if string.sub(msg, 1, 4) == (prefix.."god") then
        lplayer.Character.Humanoid.Name = "1"
        local l = lplayer.Character["1"]:Clone()
        l.Parent = lplayer.Character
        l.Name = "Humanoid"
        task.wait(0.1)
        lplayer.Character["1"]:Destroy()
        game:GetService("Workspace").CurrentCamera.CameraSubject = lplayer.Character
        lplayer.Character.Animate.Disabled = true
        task.wait(0.1)
        lplayer.Character.Animate.Disabled = false
        lplayer.Character.Humanoid.DisplayDistanceType = "None"
        safeSetCore("SendNotification", {
        Title = "FE Godmode enabled";
        Text = "Use ;grespawn or ;respawn to remove";
        })
    end
    if string.sub(msg, 1, 9) == (prefix.."drophats") then
        for i,v in pairs(lplayer.Character:GetChildren()) do
            if (v:IsA("Accessory")) or (v:IsA("Hat")) then
                v.Parent = workspace
            end
        end
    end
    if string.sub(msg, 1, 9) == (prefix.."droptool") then
        for i,v in pairs(lplayer.Character:GetChildren()) do
            if (v:IsA("Tool")) then
                v.Parent = workspace
            end
        end
    end
    if string.sub(msg, 1, 10) == (prefix.."loopdhats") then
        droppinghats = true
        safeSetCore("SendNotification", {
        Title = "Loop Drop Enabled";
        Text = "Type ;unloopdhats to disable";
        })
    end
    if string.sub(msg, 1, 12) == (prefix.."unloopdhats") then
        droppinghats = false
        safeSetCore("SendNotification", {
        Title = "Loop Drop Disabled";
        Text = "Type ;loopdhats to enable.";
        })
    end
    if string.sub(msg, 1, 10) == (prefix.."loopdtool") then
        droppingtools = true
        safeSetCore("SendNotification", {
        Title = "Loop Drop Enabled";
        Text = "Type ;unloopdtool to disable";
        })
    end
    if string.sub(msg, 1, 12) == (prefix.."unloopdtool") then
        droppingtools = false
        safeSetCore("SendNotification", {
        Title = "Loop Drop Disabled";
        Text = "Type ;loopdtool to enable.";
        })
    end
    if string.sub(msg, 1, 10) == (prefix.."invisible") then -- Credit to Timeless
        local Local = lplayer
        local Char = Local.Character
        if not Char then
            local okChar, newChar = pcall(function() return Local.CharacterAdded:Wait() end)
            if okChar and newChar then Char = newChar end
        end
        if not Char or not Char:FindFirstChild("HumanoidRootPart") then
            safeSetCore("SendNotification", {
            Title = "Invisibility";
            Text = "No character yet - try again after respawning.";
            })
            return
        end
        touched = false
        -- Clean up any box left by a previous ;invisible run.
        if typeof(invisBox) == "Instance" and invisBox.Parent then invisBox:Destroy() end
        if typeof(invisBoxCon) == "RBXScriptConnection" then pcall(function() invisBoxCon:Disconnect() end) end
        local loc = Char.HumanoidRootPart.Position
        invisBox = Instance.new('Part',workspace)
        invisBox.Anchored = true
        invisBox.CanCollide = true
        invisBox.Size = Vector3.new(10,1,10)
        invisBox.Position = Vector3.new(0,10000,0)
        invisBoxCon = invisBox.Touched:Connect(function(part)
            if (part.Parent and part.Parent.Name == Local.Name) then
                if touched == false then
                    touched = true
                    task.wait(0.25)
                    local cur = Local.Character
                    local curRoot = cur and cur:FindFirstChild("HumanoidRootPart")
                    if cur and curRoot then
                        local no = curRoot:Clone()
                        curRoot:Destroy()
                        no.Parent = cur
                        cur:MoveTo(loc)
                    end
                    touched = false
                end
            end
        end)
        Char:MoveTo(invisBox.Position + Vector3.new(0,.5,0))
        safeSetCore("SendNotification", {
        Title = "Invisibility enabled!";
        Text = "Reset or use ;respawn to remove.";
        })
    end
    if string.sub(msg, 1, 6) == (prefix.."view ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 7))) do
            if game:GetService("Players")[v.Name].Character.Humanoid then
                game:GetService("Workspace").CurrentCamera.CameraSubject = game:GetService("Players")[v.Name].Character.Humanoid
            else
                game:GetService("Workspace").CurrentCamera.CameraSubject = game:GetService("Players")[v.Name].Character.Head
            end
        end
    end
    if string.sub(msg, 1, 7) == (prefix.."unview") then
        if lplayer.Character.Humanoid then
            game:GetService("Workspace").CurrentCamera.CameraSubject = lplayer.Character.Humanoid
        else
            game:GetService("Workspace").CurrentCamera.CameraSubject = lplayer.Character.Head
        end
    end
    if string.sub(msg, 1, 6) == (prefix.."goto ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 7))) do
            lplayer.Character.HumanoidRootPart.CFrame = game:GetService("Players")[v.Name].Character.HumanoidRootPart.CFrame
        end
    end
    if string.sub(msg, 1, 4) == (prefix.."fly") then
    repeat task.wait() until lplayer and lplayer.Character and lplayer.Character:FindFirstChild('HumanoidRootPart') and lplayer.Character:FindFirstChild('Humanoid')
    
    local T = lplayer.Character.HumanoidRootPart
    local CONTROL = {F = 0, B = 0, L = 0, R = 0}
    local lCONTROL = {F = 0, B = 0, L = 0, R = 0}
    local SPEED = speedget
    unbindRevizFlyKeys()
    
    local function fly()
        flying = true
        local BG = Instance.new('BodyGyro', T)
        local BV = Instance.new('BodyVelocity', T)
        BG.P = 9e4
        BG.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
        BG.CFrame = T.CFrame
        BV.Velocity = Vector3.new(0, 0.1, 0)
        BV.MaxForce = Vector3.new(9e9, 9e9, 9e9)
        task.spawn(function()
        repeat task.wait()
        if not BV.Parent then flying = false end -- character respawned
        local flyChar = lplayer.Character
        local flyHum = flyChar and flyChar:FindFirstChildOfClass("Humanoid")
        local flyCam = workspace.CurrentCamera
        if not flyHum or not flyCam or not BV.Parent then continue end
        flyHum.PlatformStand = true
        if CONTROL.L + CONTROL.R ~= 0 or CONTROL.F + CONTROL.B ~= 0 then
        SPEED = 50
        elseif not (CONTROL.L + CONTROL.R ~= 0 or CONTROL.F + CONTROL.B ~= 0) and SPEED ~= 0 then
        SPEED = 0
        end
        if (CONTROL.L + CONTROL.R) ~= 0 or (CONTROL.F + CONTROL.B) ~= 0 then
        BV.Velocity = ((flyCam.CFrame.LookVector * (CONTROL.F + CONTROL.B)) + ((flyCam.CFrame * CFrame.new(CONTROL.L + CONTROL.R, (CONTROL.F + CONTROL.B) * 0.2, 0).p) - flyCam.CFrame.p)) * SPEED
        lCONTROL = {F = CONTROL.F, B = CONTROL.B, L = CONTROL.L, R = CONTROL.R}
        elseif (CONTROL.L + CONTROL.R) == 0 and (CONTROL.F + CONTROL.B) == 0 and SPEED ~= 0 then
        BV.Velocity = ((flyCam.CFrame.LookVector * (lCONTROL.F + lCONTROL.B)) + ((flyCam.CFrame * CFrame.new(lCONTROL.L + lCONTROL.R, (lCONTROL.F + lCONTROL.B) * 0.2, 0).p) - flyCam.CFrame.p)) * SPEED
        else
        BV.Velocity = Vector3.new(0, 0.1, 0)
        end
        BG.CFrame = flyCam.CFrame
                until not flying
                CONTROL = {F = 0, B = 0, L = 0, R = 0}
                lCONTROL = {F = 0, B = 0, L = 0, R = 0}
                SPEED = 0
                BG:Destroy()
                BV:Destroy()
                local endChar = lplayer.Character
                local endHum = endChar and endChar:FindFirstChildOfClass("Humanoid")
                if endHum then endHum.PlatformStand = false end
            end)
        end
    -- WASD via UserInputService (deprecated Mouse.KeyDown replaced); keys are
    -- tracked so ;fly again or ;unfly releases the previous set.
    table.insert(revizFlyKeyConns, UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then return end
        local key = input.KeyCode
        if key == Enum.KeyCode.W then
            CONTROL.F = speedfly
        elseif key == Enum.KeyCode.S then
            CONTROL.B = -speedfly
        elseif key == Enum.KeyCode.A then
            CONTROL.L = -speedfly
        elseif key == Enum.KeyCode.D then
            CONTROL.R = speedfly
        end
    end))
    table.insert(revizFlyKeyConns, UserInputService.InputEnded:Connect(function(input)
        local key = input.KeyCode
        if key == Enum.KeyCode.W then
            CONTROL.F = 0
        elseif key == Enum.KeyCode.S then
            CONTROL.B = 0
        elseif key == Enum.KeyCode.A then
            CONTROL.L = 0
        elseif key == Enum.KeyCode.D then
            CONTROL.R = 0
        end
    end))
    fly()
    end
    if string.sub(msg, 1, 6) == (prefix.."unfly") then
        flying = false
        unbindRevizFlyKeys()
        local hum = lplayer.Character and lplayer.Character:FindFirstChildOfClass("Humanoid")
        if hum then hum.PlatformStand = false end
    end
    if string.sub(msg, 1, 6) == (prefix.."chat ") then
        sendChat((string.sub(msg, 7)))
    end
    if string.sub(msg, 1, 6) == (prefix.."spam ") then
        spamtext = (string.sub(msg, 7))
        spamming = true
    end
    if string.sub(msg, 1, 7) == (prefix.."unspam") then
        spamming = false
    end
    if string.sub(msg, 1, 10) == (prefix.."spamwait ") then
        spamdelay = tonumber(string.sub(msg, 11)) or 1
    end
    if string.sub(msg, 1, 8) == (prefix.."pmspam ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 9))) do
            pmspammed = v.Name
            spammingpm = true
        end
    end
    if string.sub(msg, 1, 9) == (prefix.."unpmspam") then
        spammingpm = false
    end
    if string.sub(msg, 1, 9) == (prefix.."cfreeze ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 10))) do
            anchorCharacter(v.Character, true)
        end
    end
    if string.sub(msg, 1, 11) == (prefix.."uncfreeze ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 12))) do
            anchorCharacter(v.Character, false)
        end
    end
    if string.sub(msg, 1, 9) == (prefix.."unlockws") then
        local a = game:GetService("Workspace"):GetChildren()
        for i = 1, #a do
            if a[i].ClassName == "Part" then
                a[i].Locked = false
            elseif a[i].ClassName == "Model" then
                local r = a[i]:GetChildren()
                for i = 1, #r do
                    if r[i].ClassName == "Part" then
                    r[i].Locked = false
                    end
                end
            end
        end
        safeSetCore("SendNotification", {
        Title = "Success!";
        Text = "Workspace unlocked. Use ;lockws to lock.";
        })
    end
    if string.sub(msg, 1, 7) == (prefix.."lockws") then
        local a = game:GetService("Workspace"):GetChildren()
        for i = 1, #a do
            if a[i].ClassName == "Part" then
                a[i].Locked = true
            elseif a[i].ClassName == "Model" then
                local r = a[i]:GetChildren()
                for i = 1, #r do
                    if r[i].ClassName == "Part" then
                    r[i].Locked = true
                    end
                end
            end
        end
    end
    if string.sub(msg, 1, 7) == (prefix.."btools") then
        local Clone_T = Instance.new("HopperBin",lplayer.Backpack)
        Clone_T.BinType = "Clone"
        local Destruct = Instance.new("HopperBin",lplayer.Backpack)
        Destruct.BinType = "Hammer"
        local Hold_T = Instance.new("HopperBin",lplayer.Backpack)
        Hold_T.BinType = "Grab"
    end
    if string.sub(msg, 1, 7) == (prefix.."pstand") then
        lplayer.Character.Humanoid.PlatformStand = true
    end
    if string.sub(msg, 1, 9) == (prefix.."unpstand") then
        lplayer.Character.Humanoid.PlatformStand = false
    end
    if string.sub(msg, 1, 10) == (prefix.."blockhead") then
        removeMesh(lplayer.Character.Head)
    end
    if string.sub(msg, 1, 4) == (prefix.."sit") then
        lplayer.Character.Humanoid.Sit = true
    end
    if string.sub(msg, 1, 10) == (prefix.."bringobj ") then
        bringobjName = string.sub(msg, 11)
        bringobjing = true
        safeSetCore("SendNotification", {
        Title = "BringObj";
        Text = "BringObj enabled. Type ;unbringobj to disable.";
        })
    end
    if string.sub(msg, 1, 11) == (prefix.."unbringobj") then
        bringobjing = false
        safeSetCore("SendNotification", {
        Title = "BringObj";
        Text = "BringObj disabled.";
        })
    end
    if string.sub(msg, 1, 7) == (prefix.."wsvis ") then
        vis = tonumber(string.sub(msg, 8)) or 0
        local a = game:GetService("Workspace"):GetDescendants()
        for i = 1, #a do
            if a[i].ClassName == "Part" then
                a[i].Transparency = vis
            elseif a[i].ClassName == "Model" then
                local r = a[i]:GetChildren()
                for i = 1, #r do
                    if r[i].ClassName == "Part" then
                    r[i].Transparency = vis
                    end
                end
            end
        end
    end
    if string.sub(msg, 1, 11) == (prefix.."hypertotal") then
        loadAsset("rbxassetid://1255063809")
        safeSetCore("SendNotification", {
        Title = "Success!";
        Text = "HyperTotal GUI Loaded!";
        })
    end
    if string.sub(msg, 1, 5) == (prefix.."cmds") then
        CMDSFRAME.Visible = true
    end
    if string.sub(msg, 1, 10) == (prefix.."rmeshhats") then
        for i,v in pairs(lplayer.Character:GetChildren()) do
            if (v:IsA("Accessory")) or (v:IsA("Hat")) then
                removeMesh(v.Handle)
            end
        end
    end
    if string.sub(msg, 1, 10) == (prefix.."blockhats") then
        for i,v in pairs(lplayer.Character:GetChildren()) do
            if (v:IsA("Accessory")) or (v:IsA("Hat")) then
                removeMesh(v.Handle)
            end
        end
    end
    if string.sub(msg, 1, 10) == (prefix.."rmeshtool") then
        for i,v in pairs(lplayer.Character:GetChildren()) do
            if (v:IsA("Tool")) then
                removeMesh(v.Handle)
            end
        end
    end
    if string.sub(msg, 1, 10) == (prefix.."blocktool") then
        for i,v in pairs(lplayer.Character:GetChildren()) do
            if (v:IsA("Tool")) then
                removeMesh(v.Handle)
            end
        end
    end
    if string.sub(msg, 1, 8) == (prefix.."spinner") then
        local p = Instance.new("RocketPropulsion")
        p.Parent = lplayer.Character.HumanoidRootPart
        p.Name = "Spinner"
        p.Target = limb(lplayer.Character, "Left Arm")
        p:Fire()
        safeSetCore("SendNotification", {
        Title = "Spinner enabled";
        Text = "Type ;nospinner to disable.";
        })
    end
    if string.sub(msg, 1, 10) == (prefix.."nospinner") then
        local root = lplayer.Character and lplayer.Character:FindFirstChild("HumanoidRootPart")
        local p = root and root:FindFirstChild("Spinner")
        if p then p:Destroy() end
    end
    if string.sub(msg, 1, 7) == (prefix.."reachd") then
        for i,v in pairs(game:GetService'Players'.LocalPlayer.Character:GetChildren())do
            if v:IsA("Tool") then
                local a = Instance.new("SelectionBox",v.Handle)
                a.Adornee = v.Handle
                v.Handle.Size = Vector3.new(0.5,0.5,60)
                v.GripPos = Vector3.new(0,0,0)
                lplayer.Character.Humanoid:UnequipTools()
            end
        end
        safeSetCore("SendNotification", {
        Title = "Reach applied!";
        Text = "Applied to equipped sword. Use ;noreach to disable.";
        })
    end
    if string.sub(msg, 1, 7) == (prefix.."reach ") then
        for i,v in pairs(game:GetService'Players'.LocalPlayer.Character:GetChildren())do
            if v:IsA("Tool") then
                handleSize = v.Handle.Size
                task.wait()
                local a = Instance.new("SelectionBox",v.Handle)
                a.Name = "a"
                a.Adornee = v.Handle
                v.Handle.Size = Vector3.new(0.5,0.5,tonumber(string.sub(msg, 8)) or 60)
                v.GripPos = Vector3.new(0,0,0)
                lplayer.Character.Humanoid:UnequipTools()
            end
        end
        safeSetCore("SendNotification", {
        Title = "Reach applied!";
        Text = "Applied to equipped sword. Use ;noreach to disable.";
        })
    end
    if string.sub(msg, 1, 8) == (prefix.."noreach") then
        for i,v in pairs(game:GetService'Players'.LocalPlayer.Character:GetChildren())do
            if v:IsA("Tool") and v.Handle then
                local marker = v.Handle:FindFirstChild("a")
                if marker then marker:Destroy() end
                if handleSize then v.Handle.Size = handleSize end
            end
        end
        safeSetCore("SendNotification", {
        Title = "Reach removed!";
        Text = "Removed reach from equipped sword.";
        })
    end
    if string.sub(msg, 1, 7) == (prefix.."rkill ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 8)))do
            lplayer.Character.Humanoid.Name = "1"
            local l = lplayer.Character["1"]:Clone()
            l.Parent = lplayer.Character
            l.Name = "Humanoid"
            task.wait(0.1)
            lplayer.Character["1"]:Destroy()
            game:GetService("Workspace").CurrentCamera.CameraSubject = lplayer.Character
            lplayer.Character.Animate.Disabled = true
            task.wait(0.1)
            lplayer.Character.Animate.Disabled = false
            lplayer.Character.Humanoid.DisplayDistanceType = "None"
            for i,v in pairs(game:GetService'Players'.LocalPlayer.Backpack:GetChildren())do
            lplayer.Character.Humanoid:EquipTool(v)
            end
            task.wait(0.1)
            lplayer.Character.HumanoidRootPart.CFrame = game:GetService("Players")[v.Name].Character.HumanoidRootPart.CFrame
            task.wait(0.2)
            lplayer.Character.HumanoidRootPart.CFrame = game:GetService("Players")[v.Name].Character.HumanoidRootPart.CFrame
            task.wait(0.5)
            lplayer.Character.HumanoidRootPart.CFrame = CFrame.new(Vector3.new(-100000,10,-100000))
            safeSetCore("SendNotification", {
            Title = "Tools needed!";
            Text = "You need a tool in your backpack for this command!";
            })
        end
    end
    if string.sub(msg, 1, 7) == (prefix.."tp me ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 8))) do
            lplayer.Character.HumanoidRootPart.CFrame = game:GetService("Players")[v.Name].Character.HumanoidRootPart.CFrame
        end
    end
    if string.sub(msg, 1, 8) == (prefix.."cbring ") then
        if (string.sub(msg, 9)) == "all" or (string.sub(msg, 9)) == "All" or (string.sub(msg, 9)) == "ALL" then
            cbringall = true
        else
            for i,v in pairs(GetPlayer(string.sub(msg, 9))) do
                brplr = v.Name
            end
        end
        cbring = true
    end
    if string.sub(msg, 1, 9) == (prefix.."uncbring") then
        cbring = false
        cbringall = false
    end
    if string.sub(msg, 1, 6) == (prefix.."swap ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 7))) do
            local NOWPLR = game:GetService("Players")[v.Name].Character.HumanoidRootPart.CFrame
            local NOW = lplayer.Character.HumanoidRootPart.CFrame
            lplayer.Character.Humanoid.Name = "1"
            local l = lplayer.Character["1"]:Clone()
            l.Parent = lplayer.Character
            l.Name = "Humanoid"
            task.wait(0.1)
            lplayer.Character["1"]:Destroy()
            game:GetService("Workspace").CurrentCamera.CameraSubject = lplayer.Character
            lplayer.Character.Animate.Disabled = true
            task.wait(0.1)
            lplayer.Character.Animate.Disabled = false
            lplayer.Character.Humanoid.DisplayDistanceType = "None"
            for i,v in pairs(game:GetService'Players'.LocalPlayer.Backpack:GetChildren())do
            lplayer.Character.Humanoid:EquipTool(v)
            end
            local function tp(player,player2)
            local char1,char2=player.Character,player2.Character
            if char1 and char2 then
            char1:MoveTo(char2.Head.Position)
            end
            end
            task.wait(0.1)
            lplayer.Character.HumanoidRootPart.CFrame = game:GetService("Players")[v.Name].Character.HumanoidRootPart.CFrame
            task.wait(0.2)
            lplayer.Character.HumanoidRootPart.CFrame = game:GetService("Players")[v.Name].Character.HumanoidRootPart.CFrame
            task.wait(0.5)
            lplayer.Character.HumanoidRootPart.CFrame = NOW
            task.wait(0.6)
            tp(lplayer, game:GetService("Players")[v.Name])
            task.wait(0.4)
            lplayer.Character.HumanoidRootPart.CFrame = NOWPLR
            safeSetCore("SendNotification", {
            Title = "Tools needed!";
            Text = "You need a tool in your backpack for this command!";
            })
        end
    end
    if string.sub(msg, 1, 8) == (prefix.."glitch ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 9))) do
            lplayer.Character.Humanoid.Name = "1"
            local l = lplayer.Character["1"]:Clone()
            l.Parent = lplayer.Character
            l.Name = "Humanoid"
            task.wait(0.1)
            lplayer.Character["1"]:Destroy()
            game:GetService("Workspace").CurrentCamera.CameraSubject = lplayer.Character
            lplayer.Character.Animate.Disabled = true
            task.wait(0.1)
            lplayer.Character.Animate.Disabled = false
            lplayer.Character.Humanoid.DisplayDistanceType = "None"
            for i,v in pairs(game:GetService'Players'.LocalPlayer.Backpack:GetChildren())do
            lplayer.Character.Humanoid:EquipTool(v)
            end
            lplayer.Character.HumanoidRootPart.CFrame = limb(game:GetService("Players")[v.Name].Character, "Left Arm").CFrame
            task.wait(0.3)
            lplayer.Character.HumanoidRootPart.CFrame = limb(game:GetService("Players")[v.Name].Character, "Left Arm").CFrame
            task.wait(0.4)
            b = Instance.new("BodyForce")
            b.Parent = lplayer.Character.HumanoidRootPart
            b.Name = "Glitch"
            b.Force = Vector3.new(100000000,5000,0)
            safeSetCore("SendNotification", {
            Title = "Tools needed!";
            Text = "You need a tool in your backpack for this command!";
            })
        end
    end
    if string.sub(msg, 1, 9) == (prefix.."unglitch") then
        local root = lplayer.Character and lplayer.Character:FindFirstChild("HumanoidRootPart")
        if root then
            local g = root:FindFirstChild("Glitch")
            if g then g:Destroy() end
            root.CFrame = CFrame.new(10000,0,10000)
            b = Instance.new("BodyForce")
            b.Parent = root
            b.Name = "unGlitch"
            b.Force = Vector3.new(0,-5000000,0)
            task.wait(2)
            local ug = root:FindFirstChild("unGlitch")
            if ug then ug:Destroy() end
        end
    end
    if string.sub(msg, 1, 9) == (prefix.."grespawn") then
        lplayer.Character.Humanoid.Health = 0
        task.wait(1)
        lplayer.Character.Head.CFrame = CFrame.new(1000000,0,1000000)
        limb(lplayer.Character, "Torso").CFrame = CFrame.new(1000000,0,1000000)
    end
    if string.sub(msg, 1, 9) == (prefix.."explorer") then
        loadDex()
        safeSetCore("SendNotification", {
        Title = "Success!";
        Text = "DEX Explorer has loaded.";
        })
    end
    if string.sub(msg, 1, 6) == (prefix.."anim ") then
        local Anim = Instance.new("Animation")
        Anim.AnimationId = "rbxassetid://"..(string.sub(msg, 7))
        local track = loadAnim(lplayer.Character.Humanoid, Anim)
        track:Play(.1, 1, 1)
    end
    if string.sub(msg, 1, 8) == (prefix.."animgui") then
        loadAsset("rbxassetid://1202558084")
        safeSetCore("SendNotification", {
        Title = "Success!";
        Text = "Energize Animations GUI has loaded.";
        })
    end
    if string.sub(msg, 1, 8) == (prefix.."savepos") then
        saved = lplayer.Character.HumanoidRootPart.CFrame
        safeSetCore("SendNotification", {
        Title = "Position Saved";
        Text = "Use ;loadpos to return to saved position.";
        })
    end
    if string.sub(msg, 1, 8) == (prefix.."loadpos") then
        if typeof(saved) == "CFrame" then
            local root = lplayer.Character and lplayer.Character:FindFirstChild("HumanoidRootPart")
            if root then root.CFrame = saved end
        else
            safeSetCore("SendNotification", {
            Title = "Load Position";
            Text = "No saved position. Use ;savepos first.";
            })
        end
    end
    if string.sub(msg, 1, 6) == (prefix.."bang ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 7))) do
            local Anim2 = Instance.new("Animation")
            Anim2.AnimationId = "rbxassetid://148840371"
            local track2 = loadAnim(lplayer.Character.Humanoid, Anim2)
            track2:Play(.1, 1, 1)
            bplrr = v.Name
            banpl = true
        end
    end
    if string.sub(msg, 1, 7) == (prefix.."unbang") then
        banpl = false
    end
    if string.sub(msg, 1, 10) == (prefix.."bringmod ") then
        bringmodName = string.sub(msg, 11)
        bringmoding = true
        safeSetCore("SendNotification", {
        Title = "BringMod";
        Text = "BringMod enabled. Type ;unbringmod to disable.";
        })
    end
    if string.sub(msg, 1, 11) == (prefix.."unbringmod") then
        bringmoding = false
        safeSetCore("SendNotification", {
        Title = "BringMod";
        Text = "BringMod disabled.";
        })
    end
    if string.sub(msg, 1, 8) == (prefix.."respawn") then
        local mod = Instance.new('Model', workspace) mod.Name = 're '..lplayer.Name
        local hum = Instance.new('Humanoid', mod)
        local ins = Instance.new('Part', mod) ins.Name = 'Torso' ins.CanCollide = false ins.Transparency = 1
        lplayer.Character = mod
    end
    if string.sub(msg, 1, 9) == (prefix.."shutdown") then
        -- The CharacterSoundEvent this used to fire was removed from the
        -- engine, and the old version left a permanent Stepped listener that
        -- errored every frame. Report instead of leaking the connection.
        safeSetCore("SendNotification", {
        Title = "Shutdown";
        Text = "Server shutdown no longer works - CharacterSoundEvent was removed by Roblox.";
        })
    end
    if string.sub(msg, 1, 8) == (prefix.."delobj ") then
        objtodel = (string.sub(msg, 9))
        for i,v in pairs(game:GetService("Workspace"):GetDescendants()) do
            if v.Name == objtodel then
                v:Destroy()
            end
        end
    end
    if string.sub(msg, 1, 8) == (prefix.."getplrs") then
        for i,v in pairs(game:GetService("Players"):GetPlayers())do
            print(v)
        end
        safeSetCore("SendNotification", {
        Title = "Printed";
        Text = "Players have been printed to console. (F9)";
        })
    end
    if string.sub(msg, 1, 9) == (prefix.."deldecal") then
        for i,v in pairs(game:GetService("Workspace"):GetDescendants())do
            if (v:IsA("Decal")) then
                v:Destroy()
            end
        end
    end
    if string.sub(msg, 1, 11) == (prefix.."opfinality") then
        loadAsset("rbxassetid://1294358929")
        safeSetCore("SendNotification", {
        Title = "Success!";
        Text = "OpFinality GUI has loaded.";
        })
    end
    if string.sub(msg, 1, 8) == (prefix.."remotes") then
        remotes = true
        added = true
        clearRemotes()
        onRemotes(game.DescendantAdded, function(rmt)
        if added == true then
        if remotes == true then
        if rmt:IsA("RemoteEvent") then
        print("A RemoteEvent was added!")
        print(" game." .. rmt:GetFullName() .. " | RemoteEvent")
        print(" game." .. rmt:GetFullName() .. " | RemoteEvent", 247, 0, 0, true)
        end end end
        end)
        onRemotes(game.DescendantAdded, function(rmtfnctn)
        if added == true then
        if remotes == true then
        if rmtfnctn:IsA("RemoteFunction") then
        warn("A RemoteFunction was added!")
        warn(" game." .. rmtfnctn:GetFullName() .. " | RemoteFunction")
        print(" game." .. rmtfnctn:GetFullName() .. " | RemoteFunction", 5, 102, 198, true)
        end end end
        end)
       
        onRemotes(game.DescendantAdded, function(bndfnctn)
        if added == true then
        if binds == true then
        if bndfnctn:IsA("BindableFunction") then
        print("A BindableFunction was added!")
        print(" game." .. bndfnctn:GetFullName() .. " | BindableFunction")
        print(" game." .. bndfnctn:GetFullName() .. " | BindableFunction", 239, 247, 4, true)
        end end end
        end)
       
        onRemotes(game.DescendantAdded, function(bnd)
        if added == true then
        if binds == true then
        if bnd:IsA("BindableEvent") then
        warn("A BindableEvent was added!")
        warn(" game." .. bnd:GetFullName() .. " | BindableEvent")
        print(" game." .. bnd:GetFullName() .. " | BindableEvent", 13, 193, 22, true)
        end end end
        end)
       
       
        if binds == true then
        for i,v in pairs(game:GetDescendants()) do
        if v:IsA("BindableFunction") then
        print(" game." .. v:GetFullName() .. " | BindableFunction")
        print(" game." .. v:GetFullName() .. " | BindableFunction", 239, 247, 4, true)
        end end
        for i,v in pairs(game:GetDescendants()) do
        if v:IsA("BindableEvent") then
        warn(" game." .. v:GetFullName() .. " | BindableEvent")
        print(" game." .. v:GetFullName() .. " | BindableEvent", 13, 193, 22, true)
        end end
        else
        print("Off")
        end
        if remotes == true then
        for i,v in pairs(game:GetDescendants()) do
        if v:IsA("RemoteFunction") then
        warn(" game." .. v:GetFullName() .. " | RemoteFunction")
        print(" game." .. v:GetFullName() .. " | RemoteFunction", 5, 102, 198, true)
        end end
        task.wait()
        for i,v in pairs(game:GetDescendants()) do
        if v:IsA("RemoteEvent") then
        print(" game." .. v:GetFullName() .. " | RemoteEvent")
        print(" game." .. v:GetFullName() .. " | RemoteEvent", 247, 0, 0, true)
        end end
        else
        print("Off")
        end
        safeSetCore("SendNotification", {
        Title = "Printing Remotes";
        Text = "Type ;noremotes to disable.";
        })
    end
    if string.sub(msg, 1, 10) == (prefix.."noremotes") then
        remotes = false
        added = false
        safeSetCore("SendNotification", {
        Title = "Printing Remotes Disabled";
        Text = "Type ;remotes to enable.";
        })
    end
    if string.sub(msg, 1, 10) == (prefix.."tpdefault") then
        spin = false
        followed = false
        traill = false
        noclip = false
        annoying = false
        hwalk = false
        cbringing = false
    end
    if string.sub(msg, 1, 8) == (prefix.."stopsit") then
        stopsitting = true
    end
    if string.sub(msg, 1, 6) == (prefix.."gosit") then
        stopsitting = false
    end
    if string.sub(msg, 1, 8) == (prefix.."version") then
        print(adminversion)
        safeSetCore("SendNotification", {
        Title = "Version";
        Text = adminversion;
        })
    end
    if string.sub(msg, 1, 8) == (prefix.."clicktp") then
        clickgoto = true
        safeSetCore("SendNotification", {
        Title = "Click TP";
        Text = "Press E to teleport to mouse position, ;noclicktp to stop";
        })
    end
    if string.sub(msg, 1, 9) == (prefix.."clickdel") then
        clickdel = true
        safeSetCore("SendNotification", {
        Title = "Click Delete";
        Text = "Press E to delete part at mouse, ;noclickdel to stop";
        })
    end
    if string.sub(msg, 1, 11) == (prefix.."noclickdel") then
        clickdel = false
        safeSetCore("SendNotification", {
        Title = "Click Delete";
        Text = "Click delete has been disabled.";
        })
    end
    if string.sub(msg, 1, 10) == (prefix.."noclicktp") then
        clickgoto = false
        safeSetCore("SendNotification", {
        Title = "Click TP";
        Text = "Click TP has been disabled.";
        })
    end
    if string.sub(msg, 1, 8) == (prefix.."toolson") then
        gettingtools = true
        safeSetCore("SendNotification", {
        Title = "Tools Enabled";
        Text = "Automatically colleting tools dropped.";
        })
    end
    if string.sub(msg, 1, 9) == (prefix.."toolsoff") then
        gettingtools = false
        safeSetCore("SendNotification", {
        Title = "Tools Disabled";
        Text = "Click TP has been disabled.";
        })
    end
    if string.sub(msg, 1, 10) == (prefix.."delcmdbar") then
        ScreenGui:Destroy()
    end
    if string.sub(msg, 1, 6) == (prefix.."reset") then
        lplayer.Character.Head:Destroy()
    end
    if string.sub(msg, 1, 7) == (prefix.."state ") then
        statechosen = tonumber(string.sub(msg, 8)) or 0
        changingstate = true
    end
    if string.sub(msg, 1, 9) == (prefix.."gravity ") then
        game:GetService("Workspace").Gravity = tonumber(string.sub(msg, 10)) or 196.2
    end
    if string.sub(msg, 1, 10) == (prefix.."looprhats") then
        removingmeshhats = true
    end
    if string.sub(msg, 1, 12) == (prefix.."unlooprhats") then
        removingmeshhats = false
    end
    if string.sub(msg, 1, 10) == (prefix.."looprtool") then
        removingmeshtool = true
    end
    if string.sub(msg, 1, 12) == (prefix.."unlooprtool") then
        removingmeshtool = false
    end
    if string.sub(msg, 1, 10) == (prefix.."givetool ") then
        for i,v in pairs(game:GetService("Players").LocalPlayer.Character:GetDescendants()) do
            if v:IsA("Tool") then
                for i,player in pairs(GetPlayer(string.sub(msg, 11))) do
                    v.Parent = player.Character
                end
            end
        end
    end
    if string.sub(msg, 1, 14) == (prefix.."givealltools ") then
        for i,v in pairs(game:GetService("Players").LocalPlayer.Backpack:GetDescendants()) do
            if v:IsA("Tool") then
                v.Parent = lplayer.Character
                task.wait()
                for i,player in pairs(GetPlayer(string.sub(msg, 15))) do
                    v.Parent = player.Character
                end
            end
        end
    end
    if string.sub(msg, 1, 5) == (prefix.."age ") then
        for i,player in pairs(GetPlayer(string.sub(msg, 6))) do
            sendChat(player.Name.." Account Age: "..player.AccountAge.." days!")
        end
    end
    if string.sub(msg, 1, 4) == (prefix.."id ") then
        for i,player in pairs(GetPlayer(string.sub(msg, 5))) do
            sendChat(player.Name.." Account ID: "..player.UserId)
        end
    end
    if string.sub(msg, 1, 6) == (prefix..".age ") then
        for i,player in pairs(GetPlayer(string.sub(msg, 7))) do
            safeSetCore("SendNotification", {
            Title = player.AccountAge.." Days";
            Text = "Account age of "..player.Name;
            })
        end
    end
    if string.sub(msg, 1, 5) == (prefix..".id ") then
        for i,player in pairs(GetPlayer(string.sub(msg, 6))) do
            safeSetCore("SendNotification", {
            Title = player.UserId.." ID";
            Text = "Account ID of "..player.Name;
            })
        end
    end
    if string.sub(msg, 1, 7) == (prefix.."gameid") then
        safeSetCore("SendNotification", {
        Title = "Game ID";
        Text = "Game ID: ".. game.GameId;
        })
    end
    if string.sub(msg, 1, 4) == (prefix.."pgs") then
        local pgscheck = pgsEnabled()
        if pgscheck == true then
            safeSetCore("SendNotification", {
            Title = "PGSPhysicsSolverEnabled";
            Text = "PGS is Enabled!";
            })
        else
            safeSetCore("SendNotification", {
            Title = "PGSPhysicsSolverEnabled";
            Text = "PGS is Disabled!";
            })
        end
    end
    if string.sub(msg, 1, 12) == (prefix.."removeinvis") then
        removedInvisParts = removedInvisParts or {}
        for i,v in pairs(game:GetService("Workspace"):GetDescendants()) do
            if v:IsA("Part") then
                if v.Transparency == 1 then
                    if v.Name ~= "HumanoidRootPart" then
                        if removedInvisParts[v] == nil then
                            removedInvisParts[v] = { parent = v.Parent, cframe = v.CFrame }
                            v.Parent = nil
                        end
                    end
                end
            end
        end
        safeSetCore("SendNotification", {
        Title = "RemoveInvis";
        Text = "Invisible parts removed. Type ;unremoveinvis to restore.";
        })
    end
    if string.sub(msg, 1, 14) == (prefix.."unremoveinvis") then
        restoreInvisParts()
    end
    if string.sub(msg, 1, 10) == (prefix.."removefog") then
        local lighting = game:GetService("Lighting")
        if fogOriginal == nil then
            fogOriginal = { start = lighting.FogStart, fogEnd = lighting.FogEnd }
        end
        lighting.FogStart = 0
        lighting.FogEnd = 9999999999999
        safeSetCore("SendNotification", {
        Title = "RemoveFog";
        Text = "Fog removed. Type ;unremovefog to restore.";
        })
    end
    if string.sub(msg, 1, 11) == (prefix.."unremovefog") then
        restoreFog()
    end
    if string.sub(msg, 1, 8) == (prefix.."disable") then
        lplayer.Character.Humanoid.Parent = lplayer
    end
    if string.sub(msg, 1, 7) == (prefix.."enable") then
        lplayer.Humanoid.Parent = lplayer.Character
    end
    if string.sub(msg, 1, 8) == (prefix.."prefix ") then
        prefix = (string.sub(msg, 9, 9))
        task.wait(0.1)
        change()
        task.wait(0.1)
        safeSetCore("SendNotification", {
        Title = "Prefix changed!";
        Text = "Prefix is now "..prefix..". Use ;resetprefix to reset to ;";
        })
    end
    if string.sub(msg, 1, 12) == (";resetprefix") then
        prefix = ";"
        task.wait(0.1)
        change()
        task.wait(0.1)
        safeSetCore("SendNotification", {
        Title = "Prefix changed!";
        Text = "Prefix is now "..prefix..". Make sure it's one key!";
        })
    end
    if string.sub(msg, 1, 10) == (prefix.."flyspeed ") then
        speedfly = tonumber(string.sub(msg, 11)) or 1
        task.wait()
        change()
    end
    if string.sub(msg, 1, 8) == (prefix.."carpet ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 9))) do
            local Anim3 = Instance.new("Animation")
            Anim3.AnimationId = "rbxassetid://282574440"
            local track3 = loadAnim(lplayer.Character.Humanoid, Anim3)
            track3:Play(.1, 1, 1)
            bplrr = v.Name
            banpl = true
        end
    end
    if string.sub(msg, 1, 9) == (prefix.."uncarpet") then
        banpl = false
    end
    if string.sub(msg, 1, 7) == (prefix.."stare ") then
        for i,v in pairs(GetPlayer(string.sub(msg, 8))) do
            staring = true
            stareplr = v
        end
    end
    if string.sub(msg, 1, 8) == (prefix.."unstare") then
        staring = false
    end
    if string.sub(msg, 1, 8) == (prefix.."logchat") then
        chatlogs = true
        safeSetCore("SendNotification", {
        Title = "LogChat enabled";
        Text = "Now logging all player chat.";
        })
    end
    if string.sub(msg, 1, 10) == (prefix.."unlogchat") then
        chatlogs = false
        safeSetCore("SendNotification", {
        Title = "LogChat disabled";
        Text = "Stopped logging all player chat.";
        })
    end
    if string.sub(msg, 1, 7) == (prefix.."fixcam") then
        -- camera reset (destroying CurrentCamera breaks the client)
        local cam = game:GetService("Workspace").CurrentCamera
        if cam then
            local char = lplayer and lplayer.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if hum then
                cam.CameraSubject = hum
            end
            cam.CameraType = Enum.CameraType.Custom
        end
        lplayer.CameraMinZoomDistance = 0.5
        lplayer.CameraMaxZoomDistance = 400
        lplayer.CameraMode = Enum.CameraMode.Classic
    end
    if string.sub(msg, 1, 8) == (prefix.."unstate") then
        changingstate = false
    end
    -- ===== newer client-sided commands =====
    if string.sub(msg, 1, #prefix + 6) == (prefix.."rejoin") then
        safeSetCore("SendNotification", {
        Title = "Rejoin";
        Text = "Rejoining the server...";
        })
        pcall(function()
            if type(queue_on_teleport) == "function" then
                pcall(queue_on_teleport, 'loadstring(game:HttpGet("'..REVIZ_REPO_BASE..'reviz.lua"))()')
            end
            local tpService = game:GetService("TeleportService")
            if game.JobId ~= "" then
                tpService:TeleportToPlaceInstance(game.PlaceId, game.JobId, lplayer)
            else
                tpService:Teleport(game.PlaceId, lplayer)
            end
        end)
    end
    if string.sub(msg, 1, #prefix + 9) == (prefix.."serverhop") then
        local requestFn = http_request or request or (syn and syn.request)
        if not requestFn then
            safeSetCore("SendNotification", {
            Title = "Serverhop";
            Text = "This executor has no http request function.";
            })
        else
            task.spawn(function()
                local ok, resp = pcall(requestFn, {
                    Url = "https://games.roblox.com/v1/games/"..game.PlaceId.."/servers/Public?sortOrder=Asc&limit=100",
                    Method = "GET",
                })
                local body = nil
                if ok and resp then
                    body = if type(resp) == "table" then (resp.Body or resp.body) else nil
                end
                if type(body) ~= "string" then
                    safeSetCore("SendNotification", {
                    Title = "Serverhop";
                    Text = "Could not fetch the server list.";
                    })
                    return
                end
                local okDecode, decoded = pcall(function()
                    return game:GetService("HttpService"):JSONDecode(body)
                end)
                local servers = okDecode and decoded and decoded.data
                if type(servers) ~= "table" then
                    safeSetCore("SendNotification", {
                    Title = "Serverhop";
                    Text = "Could not parse the server list.";
                    })
                    return
                end
                local candidates = {}
                for _, s in ipairs(servers) do
                    if s.id and s.id ~= game.JobId and s.playing and s.maxPlayers and s.playing < s.maxPlayers then
                        table.insert(candidates, s.id)
                    end
                end
                if #candidates == 0 then
                    safeSetCore("SendNotification", {
                    Title = "Serverhop";
                    Text = "No other servers with room were found.";
                    })
                    return
                end
                local target = candidates[math.random(1, #candidates)]
                pcall(function()
                    if type(queue_on_teleport) == "function" then
                        pcall(queue_on_teleport, 'loadstring(game:HttpGet("'..REVIZ_REPO_BASE..'reviz.lua"))()')
                    end
                    game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, target, lplayer)
                end)
            end)
        end
    end
    if string.sub(msg, 1, #prefix + 3) == (prefix.."fov") then
        local cam = game:GetService("Workspace").CurrentCamera
        local arg = string.sub(msg, #prefix + 4)
        local n = tonumber(arg and string.match(arg, "^%s*(%S+)") or nil)
        if cam then
            cam.FieldOfView = if n then math.clamp(n, 1, 120) else 70
        end
    end
    if string.sub(msg, 1, #prefix + 10) == (prefix.."fullbright") then
        local lighting = game:GetService("Lighting")
        if fogOriginal == nil and fullbrightOriginal == nil then
            fullbrightOriginal = {
                brightness = lighting.Brightness,
                ambient = lighting.Ambient,
                clock = lighting.ClockTime,
                fogEnd = lighting.FogEnd,
                fogStart = lighting.FogStart,
                shadows = lighting.GlobalShadows,
            }
        end
        lighting.Brightness = 1
        lighting.Ambient = Color3.new(1, 1, 1)
        lighting.ClockTime = 14
        lighting.FogEnd = 1e10
        lighting.FogStart = 0
        lighting.GlobalShadows = false
        safeSetCore("SendNotification", {
        Title = "Fullbright";
        Text = "Enabled. Type ;unfullbright to restore.";
        })
    end
    if string.sub(msg, 1, #prefix + 12) == (prefix.."unfullbright") then
        local o = fullbrightOriginal
        if o then
            pcall(function()
                local lighting = game:GetService("Lighting")
                lighting.Brightness = o.brightness
                lighting.Ambient = o.ambient
                lighting.ClockTime = o.clock
                lighting.FogEnd = o.fogEnd
                lighting.FogStart = o.fogStart
                lighting.GlobalShadows = o.shadows
            end)
            fullbrightOriginal = nil
        end
        safeSetCore("SendNotification", {
        Title = "Fullbright";
        Text = "Lighting restored.";
        })
    end
    if string.sub(msg, 1, #prefix + 3) == (prefix.."esp") and string.sub(msg, #prefix + 4, #prefix + 4) ~= " " then
        for _, p in ipairs(game:GetService("Players"):GetPlayers()) do
            if p ~= lplayer and p.Character and not p.Character:FindFirstChild("RevizESP") then
                local hl = Instance.new("Highlight")
                hl.Name = "RevizESP"
                hl.FillTransparency = 0.5
                hl.OutlineTransparency = 0
                hl.FillColor = Color3.fromRGB(255, 105, 150)
                hl.OutlineColor = Color3.new(1, 1, 1)
                hl.Parent = p.Character
            end
        end
        safeSetCore("SendNotification", {
        Title = "ESP";
        Text = "Player highlights enabled (client sided). ;unesp to remove.";
        })
    end
    if string.sub(msg, 1, #prefix + 5) == (prefix.."unesp") then
        for _, p in ipairs(game:GetService("Players"):GetPlayers()) do
            if p.Character then
                local hl = p.Character:FindFirstChild("RevizESP")
                if hl then hl:Destroy() end
            end
        end
    end
    if string.sub(msg, 1, #prefix + 7) == (prefix.."antiafk") then
        if antiafkConn then
            safeSetCore("SendNotification", {
            Title = "Anti-AFK";
            Text = "Already enabled. ;unantiafk to disable.";
            })
        else
            local okVu, vu = pcall(game.GetService, game, "VirtualUser")
            if okVu and vu then
                antiafkConn = on(lplayer.Idled, function()
                    pcall(function()
                        vu:CaptureController()
                        vu:ClickButton2(Vector2.new())
                    end)
                end)
                safeSetCore("SendNotification", {
                Title = "Anti-AFK";
                Text = "Enabled. ;unantiafk to disable.";
                })
            else
                safeSetCore("SendNotification", {
                Title = "Anti-AFK";
                Text = "VirtualUser is unavailable on this executor.";
                })
            end
        end
    end
    if string.sub(msg, 1, #prefix + 9) == (prefix.."unantiafk") then
        if antiafkConn then
            pcall(function() antiafkConn:Disconnect() end)
            antiafkConn = nil
            safeSetCore("SendNotification", {
            Title = "Anti-AFK";
            Text = "Disabled.";
            })
        end
    end
    if string.sub(msg, 1, #prefix + 6) == (prefix.."notify") then
        notificationsEnabled = not notificationsEnabled
        print("[reviz] notifications " .. (notificationsEnabled and "enabled" or "disabled"))
    end
    if string.sub(msg, 1, #prefix + 6) == (prefix.."unload") then
        local hook = RevizEnv.RevizAdminUnload
        if type(hook) == "function" then
            pcall(hook)
        end
        print("[reviz] unloaded")
    end
end

on(lplayer.Chatted, function(chat)
    local ok, err = pcall(Execute, chat)
    if not ok then
        warn("[reviz] command error: " .. tostring(err))
    end
end)

local function tp()
    for i, player in ipairs(game:GetService("Players"):GetPlayers()) do
        if player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
            if player.Name == brplr then
                player.Character.HumanoidRootPart.CFrame = lplayer.Character.HumanoidRootPart.CFrame + lplayer.Character.HumanoidRootPart.CFrame.LookVector * 2
            end
        end
    end
end
local function tpall()
    for i, player in ipairs(game:GetService("Players"):GetPlayers()) do
        if player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
            player.Character.HumanoidRootPart.CFrame = lplayer.Character.HumanoidRootPart.CFrame + lplayer.Character.HumanoidRootPart.CFrame.LookVector * 3
        end
    end
end
task.spawn(function()
    while revizAlive and task.wait(spamdelay) do
        if spamming == true then
            sendChat(spamtext)
        end
    end
end)
task.spawn(function()
    while revizAlive and task.wait(spamdelay) do
        if spammingpm == true then
            sendChat("/w "..pmspammed.." @@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@")
        end
    end
end)
task.spawn(function()
    while revizAlive and task.wait() do
        if cbring == true then
            tp()
        end
    end
end)
task.spawn(function()
    while revizAlive and task.wait() do
        if cbringall == true then
            tpall()
        end
    end
end)
task.spawn(function()
    while revizAlive and task.wait() do
        if bringobjing == true and bringobjName then
            for _, obj in ipairs(game:GetService("Workspace"):GetDescendants()) do
                if obj.Name == bringobjName and obj:IsA("BasePart") then
                    obj.CFrame = lplayer.Character.HumanoidRootPart.CFrame
                    obj.CanCollide = false
                    obj.Transparency = 0.7
                    task.wait()
                    obj.CFrame = limb(lplayer.Character, "Left Leg").CFrame
                    task.wait()
                    obj.CFrame = limb(lplayer.Character, "Right Leg").CFrame
                    task.wait()
                    obj.CFrame = lplayer.Character["Head"].CFrame
                end
            end
        end
    end
end)
task.spawn(function()
    while revizAlive and task.wait() do
        if bringmoding == true and bringmodName then
            for _, obj in ipairs(game:GetService("Workspace"):GetDescendants()) do
                if obj.Name == bringmodName then
                    for _, ch in pairs(obj:GetDescendants()) do
                        if ch:IsA("BasePart") then
                            ch.CFrame = lplayer.Character.HumanoidRootPart.CFrame
                            ch.CanCollide = false
                            ch.Transparency = 0.7
                            task.wait()
                            ch.CFrame = limb(lplayer.Character, "Left Leg").CFrame
                            task.wait()
                            ch.CFrame = limb(lplayer.Character, "Right Leg").CFrame
                            task.wait()
                            ch.CFrame = lplayer.Character["Head"].CFrame
                        end
                    end
                end
            end
        end
    end
end)

-- Map a single-character prefix to a KeyCode so the focus hotkey can use
-- UserInputService instead of the deprecated mouse.KeyDown.
local PREFIX_KEY_NAMES = {
    [";"] = "Semicolon", ["."] = "Period", [","] = "Comma", ["/"] = "Slash",
    ["\\"] = "BackSlash", ["-"] = "Minus", ["="] = "Equals", ["["] = "LeftBracket",
    ["]"] = "RightBracket", ["'"] = "Quote", ["`"] = "Backquote",
    ["1"] = "One", ["2"] = "Two", ["3"] = "Three", ["4"] = "Four", ["5"] = "Five",
    ["6"] = "Six", ["7"] = "Seven", ["8"] = "Eight", ["9"] = "Nine", ["0"] = "Zero",
}
local function prefixKeyCode()
    local p = tostring(prefix)
    if #p ~= 1 then return nil end
    local lower = string.lower(p)
    if PREFIX_KEY_NAMES[p] then
        return Enum.KeyCode[PREFIX_KEY_NAMES[p]]
    end
    local byte = string.byte(lower)
    if byte >= string.byte("a") and byte <= string.byte("z") then
        return Enum.KeyCode[string.upper(p)]
    end
    return nil
end

on(UserInputService.InputBegan, function(input, gameProcessed)
    if not revizAlive or gameProcessed then return end
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    if CMDBAR.Parent and input.KeyCode == prefixKeyCode() then
        CMDBAR:CaptureFocus()
    end
end)

CMDBAR.FocusLost:Connect(function(enterPressed)
    if enterPressed then
        local entry = CMDBAR.Text
        if string.sub(entry, 1, #prefix) ~= prefix then
            entry = prefix .. entry
        end
        local ok, err = pcall(Execute, entry)
        if not ok then
            warn("[reviz] command error: " .. tostring(err))
        end
        CMDBAR.Text = ""
    end
end)

task.wait(0.3)
safeSetCore("SendNotification", {
    Title = "Loaded successfully!";
    Text = "SakuraVibes999's Reviz Admin by sakuravibes999";
})
task.wait(0.1)
print("SakuraVibes999's Reviz Admin loaded! (by sakuravibes999)")
if true then
    warn("FE is Enabled (Filtering Enabled)")
    safeSetCore("SendNotification", {
        Title = "FE is Enabled";
        Text = "Filtering Enabled. Enjoy using SakuraVibes999's Reviz Admin!";
    })
else
    warn("FE is Disabled (Filtering Disabled) Consider using a different admin script.")
    safeSetCore("SendNotification", {
        Title = "FE is Disabled";
        Text = "Filtering Disabled. Consider using a different admin script.";
    })
end
 
local intro = newOwnedScreenGui()
local Frame = Instance.new("Frame")
local ImageLabel = Instance.new("ImageLabel")
intro.Name = "RevizAdminIntro"
parentGui(intro)
Frame.Parent = intro
Frame.BackgroundColor3 = Color3.new(1, 1, 1)
Frame.BackgroundTransparency = 1
Frame.Size = UDim2.new(1, 0, 0, 300)
Frame.Position = UDim2.new(0, 0, -0.4, 0)
ImageLabel.Parent = Frame
ImageLabel.BackgroundColor3 = Color3.new(1, 1, 1)
ImageLabel.BackgroundTransparency = 1
ImageLabel.Position = UDim2.new(0, 0, 0, 0)
ImageLabel.Size = UDim2.new(1, 0, 1, 0)
ImageLabel.Image = "http://www.roblox.com/asset/?id=1542162618"
Frame:TweenPosition(UDim2.new(0, 0, 0.2, 0), "Out", "Elastic", 3)
task.wait(3.01)
Frame:TweenPosition(UDim2.new(0, 0, 1.5, 0), "Out", "Elastic", 5)
task.wait(5.01)
intro:Destroy()