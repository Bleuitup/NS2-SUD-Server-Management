-- AFK off - server side (v1.81a).
--
-- On passworded and Thunderdome games, nobody is warned, moved or kicked for being AFK (author,
-- 2026-12-06: "in passworded games disable AFK kicking and moving to spectator and what not,
-- particularly if its paused"; Thunderdome "always", not only while paused). These are scrims and
-- matches: a player waiting for a pause to end, or for the other team, must not lose their slot.
--
-- How: Shine's afkkick plugin decides every warning, move to spectator or the ready room, AFK kick,
-- kick to make room for a connecting player and the AFK tag from how long each player has been
-- idle. Once a second this resets that time for everyone, the call the SUD Queue already uses for
-- queued players (Plugin:ResetAFKTime), so none of it is ever reached. Other plugins that ask
-- afkkick whether someone is AFK (the shuffle leaving AFK players out) get "no" as well.
--
-- The game's own AFK kick (auto_kick_afk_time) is switched off by afkkick when it is enabled, so
-- without afkkick nothing here applies. A password from the launch settings is invisible to the mod
-- (see Pause/Server.lua), so a server started with one is treated as public until a password is set
-- with sv_password, sh_password or !password.

local kConfigFile = "SSM_AfkOff.json"
local kDefaultConfig = { Enabled = true }
local kEverySeconds = 1

local Config = LoadConfigFile(kConfigFile, kDefaultConfig, true)
if type(Config) ~= "table" then
    Config = {}
end

local function Log(text)
    Shared.Message("[NS2 SUD] AFK off: " .. text)
end

local function GetIsThunderdome()
    return Shared.GetThunderdomeEnabled ~= nil and Shared.GetThunderdomeEnabled() == true
end

-- "password", "thunderdome" or nil.
local function Reason()
    if GetIsThunderdome() then
        return "thunderdome"
    end
    if SSM.HasPassword and SSM.HasPassword() then
        return "password"
    end
    return nil
end

local function GetAfkKick()
    local afkKick = Shine and Shine.Plugins and Shine.Plugins.afkkick
    if afkKick and afkKick.Enabled and afkKick.ResetAFKTime then
        return afkKick
    end
end

local active        -- the reason it applied at the last check, nil when it did not
local function Update()
    local reason = Reason()
    if reason ~= active then
        active = reason
        Log(reason and ("on (" .. (reason == "password" and "passworded game" or "Thunderdome") .. "): no AFK warnings, moves or kicks")
            or "off: AFK handling as usual")
    end
    if not reason then
        return
    end

    local afkKick = GetAfkKick()
    if not afkKick then
        return
    end
    Server.ForAllPlayers(function(player)
        local client = Server.GetOwner(player)
        if client and not client:GetIsVirtual() then
            afkKick:ResetAFKTime(client, "NS2 SUD: passworded or Thunderdome game")
        end
    end)
end

if Config.Enabled == true then
    local lastCheck = -math.huge
    Event.Hook("UpdateServer", function()
        -- The real clock, so it keeps running while the game is paused.
        local now = Shared.GetTime(true)
        if now - lastCheck < kEverySeconds then
            return
        end
        lastCheck = now
        local ok, err = pcall(Update)
        if not ok then
            Log("error: " .. tostring(err))
        end
    end)
end

Log(Config.Enabled == true
    and "enabled: no AFK warnings, moves or kicks in passworded and Thunderdome games"
    or ("disabled (Enabled in " .. kConfigFile .. ")"))
