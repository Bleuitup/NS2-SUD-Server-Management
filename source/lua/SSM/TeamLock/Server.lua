-- Team Lock - server side (v1.9, author 2026-12-16).
--
-- Tik's [Shine] Lock Teams, as re-uploaded with fixes by Bleu as [Shine] Lockteams V2 (2.21),
-- brought into SSM so the lock and the SUD Queue are one switch: during a live round, teams locked
-- = the SUD Queue runs, teams unlocked = the SUD Queue is off (the author: "lockteams on = sud
-- queue is on and lockteams off = sud queue is totally off").
--
-- Rules (Lockteams V2's, kept; the author approved the plan 2026-12-16):
--   * While the teams are locked, nobody can join Marines or Aliens on their own: every join that
--     is not forced is refused with a private line (forced moves: admins' sh_setteam, shuffles,
--     sud_swap, the SUD Queue's own joins). Bots are let through (Lockteams refused them too; an
--     admin adding bots means it).
--   * Five refused tries within five seconds (JoinSpamAttempts, JoinSpamWindow) move a player in
--     the ready room to spectator (MoveSpamJoinersToSpectator).
--   * Locked automatically when a round starts (AutoLockOnStart; with AutoLockOnlyWhenAdminOnline,
--     only if an admin is online), unlocked when it ends. A round reset keeps the lock (a reset is
--     usually the same match replayed) and says so (ResetReminder).
--   * !lock / !unlock in chat, sud_lock / sud_unlock in the console, for admins (SSM.IsAdmin with
--     sud_lock: anyone in a Shine group but the skill requirement's allow group).
--   * Not on Thunderdome unless EnabledOnThunderdome (as the SUD Queue).
--   * One line to everyone when the lock changes, in English; private lines in the player's
--     language.
--
-- Lockteams V2 still running (Shine.Plugins.lockteamsv2 enabled): this feature stands down, so
-- publishing SSM before the plugin is taken off a server changes nothing there. The SUD Queue and
-- Auto Shuffle then read and lift that plugin's lock, as before v1.9; its own !lock and !unlock
-- answer, and sud_lock / sud_unlock drive it.

local kConfigFile = "SSM_TeamLock.json"
local kDefaultConfig = {
    Enabled = true,
    AutoLockOnStart = true,
    AutoLockOnlyWhenAdminOnline = false,
    EnabledOnThunderdome = false,
    JoinSpamAttempts = 5,
    JoinSpamWindow = 5,
    MoveSpamJoinersToSpectator = true,
    ResetReminder = true,
}
local kPermission = "sud_lock"
local unpack = table.unpack or unpack

local Config = LoadConfigFile(kConfigFile, kDefaultConfig, true)
if type(Config) ~= "table" then
    Config = {}
end
for key, value in pairs(kDefaultConfig) do
    if Config[key] == nil then
        Config[key] = value
    end
end

local function Log(text)
    Shared.Message("[NS2 SUD] team lock: " .. text)
end

local function GetIsThunderdome()
    return Shared.GetThunderdomeEnabled ~= nil and Shared.GetThunderdomeEnabled() == true
end

-- Lockteams V2, when it is loaded and enabled.
local function LockteamsV2()
    local plugin = Shine and Shine.Plugins and Shine.Plugins.lockteamsv2
    if plugin and plugin.Enabled then
        return plugin
    end
end

-- Our own lock runs: enabled, not standing down for Lockteams V2, not on Thunderdome (unless set).
local function OwnActive()
    if Config.Enabled ~= true or LockteamsV2() then
        return false
    end
    return not GetIsThunderdome() or Config.EnabledOnThunderdome == true
end

local locked = false
local lifted = 0           -- joins in progress with the lock lifted (the SUD Queue's)
local Attempts = {}        -- [client] = { times of refused joins }

local function SayAll(key)
    SSM.NotifyAll(SSM.Text("en", key))
end

local function Say(client, key, ...)
    SSM.Notify(client, SSM.Text(SSM.LanguageOf(client), key, ...))
end

-- Public API ---------------------------------------------------------------------------------

-- "missing" (no lock on this server: off, Thunderdome, or neither ours nor Lockteams V2),
-- "open" or "locked".
function SSM.TeamLock_State()
    local v2 = LockteamsV2()
    if v2 then
        return v2.TeamLock and "locked" or "open"
    end
    if not OwnActive() then
        return "missing"
    end
    return locked and "locked" or "open"
end

-- Locks or unlocks. quiet: no line to everyone, and for Lockteams V2 its flag is set directly
-- (its own methods announce). Returns true when it changed anything.
local function SetLocked(value, quiet)
    local v2 = LockteamsV2()
    if v2 then
        if (v2.TeamLock == true) == value then
            return false
        end
        if quiet then
            v2.TeamLock = value
            if not value and type(v2.JoinAttempts) == "table" then
                v2.JoinAttempts = {}
            end
        elseif value then
            v2:LockTeams()
        else
            v2:UnlockTeams()
        end
        return true
    end
    if not OwnActive() or locked == value then
        return false
    end
    locked = value
    if not value then
        Attempts = {}
    end
    if not quiet then
        SayAll(value and "teamlock_locked" or "teamlock_unlocked")
    end
    Log(value and "teams locked" or "teams unlocked")
    return true
end

function SSM.TeamLock_Lock(quiet)
    return SetLocked(true, quiet)
end

function SSM.TeamLock_Unlock(quiet)
    return SetLocked(false, quiet)
end

-- Runs fn with the lock lifted for it, and puts it back afterwards even if fn fails. Returns
-- pcall's results.
function SSM.TeamLock_WithLifted(fn)
    local v2 = LockteamsV2()
    if v2 then
        local relock = v2.TeamLock
        if relock then
            v2.TeamLock = false
        end
        local results = { pcall(fn) }
        if relock then
            v2.TeamLock = true
        end
        return unpack(results)
    end
    lifted = lifted + 1
    local results = { pcall(fn) }
    lifted = lifted - 1
    return unpack(results)
end

-- Joins ---------------------------------------------------------------------------------------

local function RecordRefusal(client, now)
    local list = Attempts[client]
    if not list then
        list = {}
        Attempts[client] = list
    end
    local window = tonumber(Config.JoinSpamWindow) or 5
    for i = #list, 1, -1 do
        if now - list[i] > window then
            table.remove(list, i)
        end
    end
    list[#list + 1] = now
    return #list
end

local function Refuses(player, newTeamNumber, force, shineForce)
    if force or shineForce or lifted > 0 or not locked or not OwnActive() then
        return false
    end
    if newTeamNumber ~= kTeam1Index and newTeamNumber ~= kTeam2Index then
        return false
    end
    local client = player and Server.GetOwner(player)
    if not client or client:GetIsVirtual() then
        return false
    end

    local tries = RecordRefusal(client, Shared.GetTime())
    local spam = tonumber(Config.JoinSpamAttempts) or 5
    local window = tonumber(Config.JoinSpamWindow) or 5
    if Config.MoveSpamJoinersToSpectator == true and spam > 0 and window > 0 and tries >= spam
        and player:GetTeamNumber() ~= kSpectatorIndex then
        Say(client, "teamlock_spam")
        local gamerules = GetGamerules()
        if gamerules then
            gamerules:JoinTeam(player, kSpectatorIndex)
        end
    elseif SSM.JoinPool_TakesPlayer and SSM.JoinPool_TakesPlayer(player) then
        Say(client, "teamlock_refused_queue")
    else
        Say(client, "teamlock_refused")
    end
    return true
end

local oldJoinTeam
oldJoinTeam = Class_ReplaceMethod("NS2Gamerules", "JoinTeam", function(self, player, newTeamNumber, force, shineForce, ...)
    local ok, refused = pcall(Refuses, player, newTeamNumber, force, shineForce)
    if not ok then
        Log("error: " .. tostring(refused))
    elseif refused then
        return false
    end
    return oldJoinTeam(self, player, newTeamNumber, force, shineForce, ...)
end)

-- Rounds -------------------------------------------------------------------------------------

local function AdminOnline()
    local found = false
    Server.ForAllPlayers(function(player)
        local client = Server.GetOwner(player)
        if client and not client:GetIsVirtual() and SSM.IsAdmin(client, kPermission) then
            found = true
        end
    end)
    return found
end

local oldSetGameState
oldSetGameState = Class_ReplaceMethod("NS2Gamerules", "SetGameState", function(self, state, ...)
    local before = self:GetGameState()
    oldSetGameState(self, state, ...)
    if state ~= kGameState.Started or before == kGameState.Started then
        return
    end
    local ok, err = pcall(function()
        if Config.AutoLockOnStart == true and OwnActive()
            and (Config.AutoLockOnlyWhenAdminOnline ~= true or AdminOnline()) then
            SetLocked(true)
        end
    end)
    if not ok then
        Log("error: " .. tostring(err))
    end
end)

local oldEndGame
oldEndGame = Class_ReplaceMethod("NS2Gamerules", "EndGame", function(self, ...)
    local results = { oldEndGame(self, ...) }
    -- Our own lock only: Lockteams V2 unlocks itself at the round's end.
    local ok, err = pcall(function()
        if OwnActive() then
            SetLocked(false)
        end
    end)
    if not ok then
        Log("error: " .. tostring(err))
    end
    return unpack(results)
end)

local oldResetGame
oldResetGame = Class_ReplaceMethod("NS2Gamerules", "ResetGame", function(self, ...)
    oldResetGame(self, ...)
    if locked and OwnActive() and Config.ResetReminder == true then
        SayAll("teamlock_still")
    end
end)

Event.Hook("ClientDisconnect", function(client)
    Attempts[client] = nil
end)

-- Commands -----------------------------------------------------------------------------------

-- value: true = lock, false = unlock. fromChat: Lockteams V2 answers its own !lock / !unlock,
-- so the chat words do nothing while it runs.
local function Command(client, value, fromChat)
    local function Reply(key)
        local text = SSM.Text(SSM.LanguageOf(client), key)
        if not fromChat then
            SSM.Print(client, text)
        end
        if client then
            SSM.Notify(client, text)
        end
    end
    if fromChat and LockteamsV2() then
        return
    end
    if client and not SSM.IsAdmin(client, kPermission) then
        Reply("teamlock_no_access")
        return
    end
    if SSM.TeamLock_State() == "missing" then
        Reply(GetIsThunderdome() and "teamlock_thunderdome" or "teamlock_off")
        return
    end
    if not SetLocked(value) then
        Reply(value and "teamlock_already_locked" or "teamlock_already_unlocked")
    end
end

SSM.AddChatCommand("lock", function(client) Command(client, true, true) end)
SSM.AddChatCommand("unlock", function(client) Command(client, false, true) end)
Event.Hook("Console_sud_lock", function(client) Command(client, true) end)
Event.Hook("Console_sud_unlock", function(client) Command(client, false) end)
SSM.ListCommand("!lock / sud_lock", "cmd_lock")
SSM.ListCommand("!unlock / sud_unlock", "cmd_unlock")

-- For the tests.
SSM.TeamLock_GetConfig = function() return Config end

Log(Config.Enabled == true
    and string.format("enabled: auto lock at round start %s; stands down while Lockteams V2 runs",
        Config.AutoLockOnStart == true and "on" or "off")
    or ("disabled (Enabled in " .. kConfigFile .. ")"))
