-- Logic test for Team Lock (v1.9), run from the repo root: lua test/teamlock.lua
-- Runs the real TeamLock/Server.lua and Strings.lua against stubbed game, Shine and SSM globals.

local passed, failed = 0, 0
local function check(cond, label)
    if cond then passed = passed + 1; print("PASS: " .. label)
    else failed = failed + 1; print("FAIL: " .. label) end
end

kTeam1Index, kTeam2Index, kTeamReadyRoom, kSpectatorIndex = 1, 2, 0, 3
kGameState = { NotStarted = 1, PreGame = 3, Countdown = 4, Started = 5, Team1Won = 6 }

local Now, State, Thunderdome = 0, 1, false
local Files, Hooks, Commands, Listed, Logged, Everyone = {}, {}, {}, {}, {}, {}
local Players, Admins, Languages, Joins = {}, {}, {}, {}
local TakesPlayer = false
local V2

function LoadConfigFile(name, default)
    if Files[name] == nil then Files[name] = default end
    return Files[name]
end
Shared = {
    GetTime = function() return Now end,
    GetThunderdomeEnabled = function() return Thunderdome end,
    Message = function(text) Logged[#Logged + 1] = text end
}
Server = {
    ForAllPlayers = function(fn) for _, p in ipairs(Players) do fn(p) end end,
    GetOwner = function(p) return p.client end
}

-- The game's join: records it and moves the player.
local function BaseJoinTeam(self, player, team, force, shineForce)
    Joins[#Joins + 1] = { player = player, team = team, force = force, shineForce = shineForce }
    player.team = team
    return true
end
local Gamerules
local function NewGamerules()
    NS2Gamerules = {
        JoinTeam = BaseJoinTeam,
        SetGameState = function(self, state) State = state end,
        GetGameState = function() return State end,
        EndGame = function() return "ended" end,
        ResetGame = function() end
    }
    Gamerules = setmetatable({}, { __index = function(_, key) return NS2Gamerules[key] end })
end
function GetGamerules() return Gamerules end
function Class_ReplaceMethod(className, methodName, method)
    local original = _G[className][methodName]
    _G[className][methodName] = method
    return original
end

local function Add(name, team, virtual)
    local p = { name = name, team = team, lines = {}, console = {} }
    p.GetTeamNumber = function() return p.team end
    p.client = { GetIsVirtual = function() return virtual == true end, player = p }
    Players[#Players + 1] = p
    return p
end

local function Load(config, v2)
    Now, State, Thunderdome, TakesPlayer = 1000, kGameState.PreGame, false, false
    Files = { ["SSM_TeamLock.json"] = config }
    Hooks, Commands, Listed, Logged, Everyone = {}, {}, {}, {}, {}
    Players, Admins, Languages, Joins = {}, {}, {}, {}
    V2 = v2
    Shine = { Plugins = { lockteamsv2 = v2 } }
    Event = { Hook = function(name, fn) Hooks[name] = fn end }
    SSM = {
        Strings = { en = {}, es = {}, pt = {} },
        AddChatCommand = function(word, fn) Commands[word] = fn end,
        ListCommand = function(usage, key) Listed[#Listed + 1] = usage .. "=" .. key end,
        IsAdmin = function(client, access) return client == nil or (Admins[client] == true and access == "sud_lock") end,
        LanguageOf = function(client) return client and Languages[client] or "en" end,
        Notify = function(client, text) table.insert(client.player.lines, text) end,
        NotifyAll = function(text) Everyone[#Everyone + 1] = text end,
        Print = function(client, text) if client then table.insert(client.player.console, text) else Logged[#Logged + 1] = "console: " .. text end end,
        Text = function(language, key, ...)
            return string.format(SSM.Strings[language][key] or SSM.Strings.en[key] or error("no text " .. key), ...)
        end,
        JoinPool_TakesPlayer = function() return TakesPlayer end
    }
    dofile("source/lua/SSM/Strings.lua")
    NewGamerules()
    dofile("source/lua/SSM/TeamLock/Server.lua")
end

local function Has(list, text)
    for _, line in ipairs(list) do
        if line:find(text, 1, true) then return true end
    end
    return false
end
local function Count(list, text)
    local n = 0
    for _, line in ipairs(list) do
        if line:find(text, 1, true) then n = n + 1 end
    end
    return n
end
local function Join(player, team, force, shineForce)
    return Gamerules:JoinTeam(player, team, force, shineForce)
end
local function Start()
    Gamerules:SetGameState(kGameState.Started)
end

-- Defaults ------------------------------------------------------------------------------------
Load()
local file = Files["SSM_TeamLock.json"]
check(file.Enabled == true and file.AutoLockOnStart == true and file.AutoLockOnlyWhenAdminOnline == false
    and file.EnabledOnThunderdome == false and file.JoinSpamAttempts == 5 and file.JoinSpamWindow == 5
    and file.MoveSpamJoinersToSpectator == true and file.ResetReminder == true, "config written with the defaults")
check(Has(Logged, "team lock: enabled: auto lock at round start on"), "load logged")
check(SSM.TeamLock_State() == "open", "pregame: open")
local spec = Add("Spec", kSpectatorIndex)
check(Join(spec, kTeam1Index) == true and spec.team == kTeam1Index, "open: anyone joins")

-- Round start locks, round end unlocks ------------------------------------------------------------
Load()
Start()
check(SSM.TeamLock_State() == "locked" and Has(Everyone, "Teams are now locked."), "round start: locked, everyone told")
check(Has(Logged, "team lock: teams locked"), "logged")
Gamerules:SetGameState(kGameState.Started)
check(Count(Everyone, "locked") == 1, "Started again: not said twice")
spec = Add("Spec", kSpectatorIndex)
local room = Add("Room", kTeamReadyRoom)
check(Join(spec, kTeam1Index) == false and spec.team == kSpectatorIndex, "locked: a spectator is refused")
check(Has(spec.lines, "A match is underway and teams are locked to keep it balanced.")
    and not Has(spec.lines, "!joinq"), "told why")
check(Join(room, kTeam2Index) == false and room.team == kTeamReadyRoom, "the ready room too")
TakesPlayer = true
Join(spec, kTeam2Index)
check(Has(spec.lines, "Press F4 or type !joinq to join the SUD Queue."), "the queue would take them: told how to join it")
TakesPlayer = false
check(Join(spec, kTeam1Index, true) == true and spec.team == kTeam1Index, "forced: goes through")
spec.team = kSpectatorIndex
check(Join(spec, kTeam1Index, nil, true) == true, "Shine's force (shuffles, sh_setteam): goes through")
spec.team = kSpectatorIndex
check(Join(spec, kTeamReadyRoom) == true and Join(spec, kSpectatorIndex) == true, "ready room and spectator: always")
local bot = Add("Bot", kTeamReadyRoom, true)
check(Join(bot, kTeam1Index) == true, "bots go through")
check(Gamerules:EndGame() == "ended", "EndGame still returns the game's result")
check(SSM.TeamLock_State() == "open" and Has(Everyone, "Teams are now unlocked."), "round end: unlocked, everyone told")
room.team = kTeamReadyRoom
check(Join(room, kTeam1Index) == true, "open again: joins")

-- Join spam -----------------------------------------------------------------------------------------
Load(); Start()
room = Add("Room", kTeamReadyRoom)
for _ = 1, 4 do Join(room, kTeam1Index); Now = Now + 0.5 end
check(room.team == kTeamReadyRoom and not Has(room.lines, "too many times"), "4 tries: still in the ready room")
Join(room, kTeam1Index)
check(room.team == kSpectatorIndex and Has(room.lines, "You tried to join too many times too quickly and were moved to spectator."),
    "5th try within 5 s: moved to spectator, told")
check(Joins[#Joins].team == kSpectatorIndex and not Joins[#Joins].force, "moved with the game's own join")
spec = Add("Spec", kSpectatorIndex)
for _ = 1, 6 do Join(spec, kTeam1Index) end
check(spec.team == kSpectatorIndex and not Has(spec.lines, "too many times"), "a spectator is not moved")
local slow = Add("Slow", kTeamReadyRoom)
for _ = 1, 6 do Join(slow, kTeam2Index); Now = Now + 2 end
check(slow.team == kTeamReadyRoom, "tries spread over more than 5 s: never moved")
local quick = Add("Quick", kTeamReadyRoom)
for _ = 1, 4 do Join(quick, kTeam1Index) end
Hooks.ClientDisconnect(quick.client)
Join(quick, kTeam1Index)
check(quick.team == kTeamReadyRoom, "a disconnect forgets the tries")
Load({ MoveSpamJoinersToSpectator = false }); Start()
room = Add("Room", kTeamReadyRoom)
for _ = 1, 8 do Join(room, kTeam1Index) end
check(room.team == kTeamReadyRoom, "MoveSpamJoinersToSpectator false: never moved")

-- Lifted for the SUD Queue -------------------------------------------------------------------------
Load(); Start()
spec = Add("Spec", kSpectatorIndex)
local ok, joined = SSM.TeamLock_WithLifted(function() return Join(spec, kTeam1Index) end)
check(ok and joined == true and spec.team == kTeam1Index, "lifted: the queue's join goes through")
check(SSM.TeamLock_State() == "locked" and Count(Everyone, "Teams are now") == 1, "and the lock is back, nothing said")
spec = Add("Spec2", kSpectatorIndex)
ok = SSM.TeamLock_WithLifted(function() error("boom") end)
check(ok == false and Join(spec, kTeam1Index) == false, "an error inside: lock back on")

-- Quiet lock and unlock (Auto Shuffle) --------------------------------------------------------------
Load()
check(SSM.TeamLock_Lock(true) == true and SSM.TeamLock_State() == "locked" and #Everyone == 0, "quiet lock: nothing said")
check(SSM.TeamLock_Lock(true) == false, "already locked: false")
check(SSM.TeamLock_Unlock(true) == true and #Everyone == 0, "quiet unlock: nothing said")
check(SSM.TeamLock_Unlock() == false, "already unlocked: false")

-- Round reset ---------------------------------------------------------------------------------------
Load(); Start()
Gamerules:ResetGame()
check(SSM.TeamLock_State() == "locked" and Has(Everyone, "Teams are still locked."), "reset: still locked, reminded")
Load({ ResetReminder = false }); Start()
Gamerules:ResetGame()
check(SSM.TeamLock_State() == "locked" and not Has(Everyone, "still locked"), "ResetReminder false: nothing said")
Load()
Gamerules:ResetGame()
check(not Has(Everyone, "still locked"), "reset while open: nothing said")

-- Auto lock settings ---------------------------------------------------------------------------------
Load({ AutoLockOnStart = false }); Start()
check(SSM.TeamLock_State() == "open", "AutoLockOnStart false: not locked")
Load({ AutoLockOnlyWhenAdminOnline = true }); Start()
check(SSM.TeamLock_State() == "open", "only with an admin online, none: not locked")
Load({ AutoLockOnlyWhenAdminOnline = true })
local admin = Add("Admin", kSpectatorIndex)
Admins[admin.client] = true
Start()
check(SSM.TeamLock_State() == "locked", "only with an admin online, one there: locked")

-- Commands ------------------------------------------------------------------------------------------
Load()
check(#Listed == 2 and Listed[1] == "!lock / sud_lock=cmd_lock" and Listed[2] == "!unlock / sud_unlock=cmd_unlock", "!help lists both")
local pub = Add("Pub", kSpectatorIndex)
admin = Add("Admin", kSpectatorIndex)
Admins[admin.client] = true
Commands.lock(pub.client)
check(SSM.TeamLock_State() == "open" and Has(pub.lines, "Only admins can lock or unlock the teams."), "!lock: not an admin, refused")
Commands.lock(admin.client)
check(SSM.TeamLock_State() == "locked" and Has(Everyone, "Teams are now locked."), "!lock: an admin locks, everyone told")
Commands.lock(admin.client)
check(Has(admin.lines, "The teams are already locked."), "!lock again: already")
Commands.unlock(admin.client)
check(SSM.TeamLock_State() == "open" and Has(Everyone, "Teams are now unlocked."), "!unlock")
Commands.unlock(admin.client)
check(Has(admin.lines, "The teams are already unlocked."), "!unlock again: already")
Hooks.Console_sud_lock(nil)
check(SSM.TeamLock_State() == "locked", "sud_lock from the server console")
Hooks.Console_sud_unlock(admin.client)
check(SSM.TeamLock_State() == "open" and #admin.console == 0, "sud_unlock by an admin: done, no reply")
Hooks.Console_sud_unlock(admin.client)
check(Has(admin.console, "already unlocked") and Has(admin.lines, "already unlocked"), "console reply in the console and chat")
Languages[pub.client] = "es"
Hooks.Console_sud_lock(pub.client)
check(Has(pub.console, "Solo los admins pueden bloquear o desbloquear los equipos."), "Spanish refusal")
Load(); Start()
spec = Add("Spec", kSpectatorIndex)
Languages[spec.client] = "pt"
Join(spec, kTeam1Index)
check(Has(spec.lines, "Há uma partida em andamento e os times estão travados"), "Portuguese refusal line")

-- Thunderdome and the off switch ----------------------------------------------------------------------
Load()
Thunderdome = true
Start()
check(SSM.TeamLock_State() == "missing", "Thunderdome: no lock")
admin = Add("Admin", kSpectatorIndex); Admins[admin.client] = true
Commands.lock(admin.client)
check(Has(admin.lines, "The team lock is off on Thunderdome games.") and SSM.TeamLock_State() == "missing", "Thunderdome: !lock says so")
spec = Add("Spec", kSpectatorIndex)
check(Join(spec, kTeam1Index) == true, "Thunderdome: joins go through")
Load({ EnabledOnThunderdome = true })
Thunderdome = true
Start()
check(SSM.TeamLock_State() == "locked", "EnabledOnThunderdome: locks there")
Load({ Enabled = false })
Start()
check(SSM.TeamLock_State() == "missing" and Has(Logged, "disabled (Enabled in SSM_TeamLock.json)"), "Enabled false: no lock, logged")
admin = Add("Admin", kSpectatorIndex); Admins[admin.client] = true
Commands.lock(admin.client)
check(Has(admin.lines, "The team lock is switched off on this server."), "Enabled false: !lock says so")
check(SSM.TeamLock_Lock(true) == false, "Enabled false: the queue cannot lock it either")

-- Lockteams V2 still running: stands down ------------------------------------------------------------
local v2Lines = {}
local function NewV2()
    local plugin = { Enabled = true, TeamLock = false, JoinAttempts = { x = 1 } }
    function plugin:LockTeams() self.TeamLock = true; v2Lines[#v2Lines + 1] = "lock" end
    function plugin:UnlockTeams() self.TeamLock = false; self.JoinAttempts = {}; v2Lines[#v2Lines + 1] = "unlock" end
    return plugin
end
Load(nil, NewV2())
Start()
check(V2.TeamLock == false and #Everyone == 0, "V2 running: round start leaves locking to it")
V2.TeamLock = true
check(SSM.TeamLock_State() == "locked", "state read from V2")
spec = Add("Spec", kSpectatorIndex)
check(Join(spec, kTeam1Index) == true, "V2 running: our refusal stands down (V2 refuses through Shine)")
spec.team = kSpectatorIndex
local seen
ok = SSM.TeamLock_WithLifted(function() seen = V2.TeamLock end)
check(ok and seen == false and V2.TeamLock == true, "lifted: V2's flag off during, back after")
check(SSM.TeamLock_Unlock(true) == true and V2.TeamLock == false and next(V2.JoinAttempts) == nil and #v2Lines == 0,
    "quiet unlock: V2's flag and tries, its line not sent")
check(SSM.TeamLock_Lock(true) == true and V2.TeamLock == true and #v2Lines == 0, "quiet lock: V2's flag")
admin = Add("Admin", kSpectatorIndex); Admins[admin.client] = true
Commands.unlock(admin.client)
check(V2.TeamLock == true and #admin.lines == 0, "chat !unlock: left to V2's own command, no reply")
Hooks.Console_sud_unlock(admin.client)
check(V2.TeamLock == false and v2Lines[1] == "unlock", "sud_unlock drives V2 (its own line)")
Hooks.Console_sud_lock(nil)
check(V2.TeamLock == true and v2Lines[2] == "lock", "sud_lock drives V2")
Gamerules:EndGame()
check(V2.TeamLock == true and #v2Lines == 2, "round end: V2 unlocks itself, not through us")
Gamerules:ResetGame()
check(not Has(Everyone, "still locked"), "reset: V2 reminds, not us")
V2.Enabled = false
check(SSM.TeamLock_State() == "open", "V2 disabled: our own lock again")

print(string.format("%d passed, %d failed", passed, failed))
