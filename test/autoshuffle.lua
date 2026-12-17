-- Logic test for Auto Shuffle, run outside the game against the real mod files:
--   lua test/autoshuffle.lua        (from the repo root)
--
-- Stubs the game state, players, the password, Shine's shuffle plugin and all talk. Proves when the
-- counter starts, stops and starts over, what it runs when it ends, once per round, !noshuffle, and
-- everything that keeps it off, and a commander leaving the chair after the shuffle (v1.7b). It says
-- nothing about Shine's shuffle itself or about whether the server's ready-up holds the round long
-- enough, which only a server shows.

local failures, passes = 0, 0
local function check(condition, label)
    if condition then
        passes = passes + 1
    else
        failures = failures + 1
        print("FAIL: " .. label)
    end
end

kTeam1Index, kTeam2Index, kTeamReadyRoom, kSpectatorIndex = 1, 2, 0, 3
kGameState = { NotStarted = 1, WarmUp = 2, PreGame = 3, Countdown = 4, Started = 5, Team1Won = 6, Team2Won = 7, Draw = 8 }

local Now, State, Password, Thunderdome = 0, 1, false, false
local Files, Hooks, Commands, Listed, Logged = {}, {}, {}, {}, {}
local Players, Admins, Languages = {}, {}, {}
local Plugin, PluginName, PluginEnabled
local AllTalkOffs, AllTalkOns, TalkOn, Lock, ShineMissing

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
function GetGamerules()
    return { GetGameState = function() return State end }
end

local function Add(name, team, comm, virtual)
    local p = { name = name, team = team, comm = comm, lines = {} }
    p.GetName = function() return name end
    p.GetTeamNumber = function() return p.team end
    p.isa = function(_, class) return class == "Commander" and p.comm == true end
    p.client = { GetIsVirtual = function() return virtual == true end, GetControllingPlayer = function() return p end, player = p }
    Players[#Players + 1] = p
    return p
end

local function NewPlugin()
    local plugin
    plugin = {
        Config = { AutoShuffleAtRoundStart = false, VoteCooldownInMinutes = 1 },
        ShufflePolicy = { INSTANT = "INSTANT" },
        instant = 0, applied = 0, resets = 0, NextVote = 0, count = 12,
        GetPlayerCountForVote = function(self) return self.count end,
        GetCurrentVoteConstraints = function() return { MinPlayers = 10 } end,
        ApplyRandomSettings = function(self)
            if self.fails then error("boom") end
            self.resetsFirst = self.resets == 1
            self.applied = self.applied + 1
            self.LastShuffleTime = Now
        end,
        Vote = { Reset = function() plugin.resets = plugin.resets + 1 end }
    }
    plugin.ShufflePolicyActions = { INSTANT = function(self) self.instant = self.instant + 1; self.LastShuffleTime = Now end }
    return plugin
end

local comm1, comm2, pub, pub2, bot
local function Reset(config)
    Now, State, Password, Thunderdome, ShineMissing = 1000, kGameState.NotStarted, false, false, false
    Files = { ["SSM_AutoShuffle.json"] = config }
    Hooks, Commands, Listed, Logged, Players, Admins, Languages = {}, {}, {}, {}, {}, {}, {}
    AllTalkOffs, AllTalkOns, TalkOn = 0, 0, true
    Lock = { Enabled = true, TeamLock = false, JoinAttempts = {} }
    Plugin, PluginName, PluginEnabled = NewPlugin(), "voterandom", true
    Event = { Hook = function(name, fn) Hooks[name] = fn end }
    SSM = {
        Strings = { en = {}, es = {}, pt = {} },
        AddChatCommand = function(word, fn) Commands[word] = fn end,
        ListCommand = function(usage, key) Listed[usage] = key end,
        IsAdmin = function(client, access) return Admins[client] == true and access == "sud_noshuffle" end,
        -- v1.9: the team lock's quiet lift and relock, as TeamLock/Server.lua does them for
        -- Lockteams V2 (the stand-in here); its own lock is tested in teamlock.lua.
        TeamLock_Unlock = function(quiet)
            local lock = Shine and Shine.Plugins and Shine.Plugins.lockteamsv2
            if not (quiet and lock and lock.Enabled and lock.TeamLock) then return false end
            lock.TeamLock = false
            lock.JoinAttempts = {}
            return true
        end,
        TeamLock_Lock = function(quiet)
            local lock = Shine and Shine.Plugins and Shine.Plugins.lockteamsv2
            if not (quiet and lock and lock.Enabled) or lock.TeamLock then return false end
            lock.TeamLock = true
            return true
        end,
        LanguageOf = function(client) return Languages[client] or "en" end,
        Notify = function(client, text) table.insert(client.player.lines, text) end,
        Text = function(language, key, ...)
            return string.format(SSM.Strings[language][key] or error("no text " .. language .. "." .. key), ...)
        end,
        HasPassword = function() return Password end,
        AllTalkOff = function()
            AllTalkOffs = AllTalkOffs + 1
            local changed = TalkOn
            TalkOn = false
            return changed
        end,
        AllTalkOn = function()
            AllTalkOns = AllTalkOns + 1
            local changed = not TalkOn
            TalkOn = true
            return changed
        end
    }
    dofile("source/lua/SSM/Strings.lua")
    Shine = { IsExtensionEnabled = function(_, name)
        if name == PluginName and not ShineMissing then return PluginEnabled, Plugin end
        return false
    end, Plugins = { lockteamsv2 = Lock } }
    comm1 = Add("Comm1", 1, false)
    comm2 = Add("Comm2", 2, false)
    pub = Add("Pub", 1, false)
    pub2 = Add("Pub2", 2, false)
    bot = Add("Bot", 2, false, true)
    dofile("source/lua/SSM/AutoShuffle/Server.lua")
    -- The player count seen as steady before each test (v1.8: even and steady for 5 s).
    if Hooks.UpdateServer then
        for _ = 1, 21 do Now = Now + 0.25; Hooks.UpdateServer() end
    end
end

local function Run(duration)
    local stop = Now + duration
    while Now < stop - 0.001 do
        Now = Now + 0.25
        if Hooks.UpdateServer then Hooks.UpdateServer() end
    end
end
local function Has(p, text)
    for _, line in ipairs(p.lines) do if line:find(text, 1, true) then return true end end
    return false
end
local function Count(p, text)
    local n = 0
    for _, line in ipairs(p.lines) do if line:find(text, 1, true) then n = n + 1 end end
    return n
end
local function Seat() comm1.comm, comm2.comm = true, true end
local function Shuffles() return Plugin.applied + Plugin.instant end
-- No minimum for the older checks, which run with 4 to 6 players (v1.81 added MinPlayers, default 12).
local kOn = { Enabled = true, Seconds = 10, MinPlayers = 0 }
local kOnDefault = { Enabled = true, Seconds = 10 }
local function AddRoom(n) for i = 1, n do Add("Room" .. i, kTeamReadyRoom) end end
local kStart = "Teams will be shuffled in 10 seconds"

-- Off by default.
Reset(nil)
check(Files["SSM_AutoShuffle.json"].Enabled == false and Files["SSM_AutoShuffle.json"].Seconds == 10 and Files["SSM_AutoShuffle.json"].MinPlayers == 12 and Files["SSM_AutoShuffle.json"].RecheckSeconds == 10, "config: off, 10 seconds, at least 12 players, looked at every 10 seconds")
Seat(); Run(30)
check(Shuffles() == 0 and #pub.lines == 0 and not Commands.noshuffle and not Listed["!noshuffle"], "off: nothing, not even the command")
check(Logged[1]:find("off (Enabled in SSM_AutoShuffle.json)", 1, true), "off: the log says so")

-- The normal case.
Reset(kOn)
check(Logged[1]:find("on: 10 seconds", 1, true), "on: the log says so")
Run(20)
check(#pub.lines == 0, "no commanders: nothing")
comm1.comm = true; Run(20)
check(#pub.lines == 0, "one commander: nothing")
comm1.comm, comm2.comm = false, true; Run(20)
check(#pub.lines == 0, "only the other one: nothing")
local spec = Add("Spec", kSpectatorIndex); local room = Add("Room", kTeamReadyRoom); Add("Room2", kTeamReadyRoom)
Run(5.25)
comm1.comm = true
Run(0.25)
check(Has(pub, kStart) and Has(comm1, kStart) and Has(spec, kStart) and Has(room, kStart), "both seated: everyone is told")
check(#bot.lines == 0, "bots are not")
Run(9.5)
check(Shuffles() == 0 and AllTalkOffs == 0, "nothing before 10 seconds")
Run(0.5)
check(Plugin.applied == 1 and Plugin.instant == 0, "after 10 seconds: what a passed vote runs")
check(Plugin.resetsFirst, "pending votes cleared first")
check(AllTalkOffs == 1, "then all talk off")
Run(60)
check(Shuffles() == 1 and Count(pub, kStart) == 1 and AllTalkOffs == 1, "once")
comm1.comm = false; Run(5); comm1.comm = true; Run(30)
check(Shuffles() == 1 and Count(pub, kStart) == 1, "later chair changes: no second shuffle")

-- Once per round: the next round is shuffled, a reset one is not.
State = kGameState.Countdown; Run(6); State = kGameState.Started; Run(600)
State = kGameState.NotStarted; Run(30)
check(Shuffles() == 1, "a round reset and replayed is not shuffled")
State = kGameState.Started; Run(60)
for i, state in ipairs({ kGameState.Team1Won, kGameState.Team2Won, kGameState.Draw }) do
    State = state; Run(8)
    comm1.comm, comm2.comm = false, false
    State = kGameState.NotStarted; Run(5)
    Seat(); Run(11)
    check(Shuffles() == 1 + i, "the next round is shuffled, after state " .. state)
    State = kGameState.Started; Run(60)
end
-- Chairs still reported taken in the end screen: nothing until the pregame.
State = kGameState.Team1Won; Run(30)
check(Shuffles() == 4, "not in the end screen")

-- The states it runs in.
for name, state in pairs(kGameState) do
    Reset(kOn); State = state; Seat(); Run(12)
    local pregame = name == "NotStarted" or name == "WarmUp" or name == "PreGame"
    check((Shuffles() == 1) == pregame, "state " .. name)
end
Reset(kOn); Seat(); Run(5); State = kGameState.PreGame; Run(6)
check(Shuffles() == 1 and Count(pub, kStart) == 1, "going from one pregame state to another keeps the counter")

-- The round starting first.
Reset(kOn); Seat(); Run(5); State = kGameState.Countdown; Run(6)
check(Shuffles() == 0 and AllTalkOffs == 0 and #pub.lines == 1, "the round's countdown drops it quietly")
State = kGameState.NotStarted; Run(30)
check(Shuffles() == 0, "and that round is not shuffled after a reset either")

State = kGameState.Started; Run(60); State = kGameState.Team1Won; Run(8); State = kGameState.NotStarted; Run(9)
check(Shuffles() == 0 and Count(pub, kStart) == 2, "the next round gets a counter of its own")
Run(2)
check(Shuffles() == 1, "and its shuffle")

-- A commander leaves.
Reset(kOn); Seat(); Run(5); comm2.comm = false; Run(0.25)
check(Has(pub, "A commander left the chair"), "commander leaves: everyone is told")
Run(30)
check(Shuffles() == 0 and Count(pub, "left the chair") == 1 and AllTalkOffs == 0, "and nothing is shuffled")
comm2.comm = true; Run(9)
check(Shuffles() == 0 and Count(pub, kStart) == 2, "it starts over")
Run(2)
check(Shuffles() == 1, "for the full time")
Reset(kOn); Seat(); Run(5)
table.remove(Players, 2); Run(0.5)
check(Has(pub, "left the chair"), "a commander disconnecting counts")
Reset(kOn); Seat(); Run(9.75); comm1.comm = false; Run(0.75)
check(Shuffles() == 0, "leaving in the last moment counts")

-- Bots in the chair.
Reset(kOn); comm1.comm, bot.comm = true, true; Run(30)
check(Shuffles() == 0 and #pub.lines == 0, "a bot commander does not count")

-- Minimum players.
Reset(kOn); Plugin.count = 9; Seat(); Run(30)
check(Shuffles() == 0 and #pub.lines == 0, "below the vote's minimum: nothing")
Plugin.count = 10; Run(11)
check(Shuffles() == 1, "at the minimum: yes")
Reset(kOn); Seat(); Run(5); Plugin.count = 9; Run(30)
check(Shuffles() == 0 and Has(pub, "The shuffle is canceled."), "dropping below it cancels")

-- Password and Thunderdome.
Reset(kOn); Password = true; Seat(); Run(30)
check(Shuffles() == 0 and #pub.lines == 0, "with a password: nothing")
Reset(kOn); Seat(); Run(5); Password = true; Run(30)
check(Shuffles() == 0 and Has(pub, "The shuffle is canceled."), "a password set meanwhile cancels")
Password = false; Run(11)
check(Shuffles() == 1, "and starts over without it")
Reset(kOn); Thunderdome = true; Seat(); Run(30)
check(Shuffles() == 0 and #pub.lines == 0, "Thunderdome: nothing")

-- The plugin.
Reset(kOn); PluginEnabled = false; Seat(); Run(30)
check(Shuffles() == 0 and #pub.lines == 0, "shuffle plugin disabled: nothing")
Reset(kOn); ShineMissing = true; Seat(); Run(30)
check(Shuffles() == 0 and #pub.lines == 0, "no shuffle plugin: nothing")
Reset(kOn); Shine = nil; Seat(); Run(30)
check(Shuffles() == 0, "no Shine: nothing")
Reset(kOn); PluginName = "voterandomv2"; Seat(); Run(11)
check(Shuffles() == 1, "VoteRandom v2 works too")

-- Auto shuffle at round start.
Reset(kOn); Plugin.Config.AutoShuffleAtRoundStart = true; Seat(); Run(11)
check(Plugin.instant == 1 and Plugin.applied == 0 and Plugin.resets == 1, "AutoShuffleAtRoundStart: shuffled as sh_enablerandom does")
check(Plugin.NextVote > Now and Plugin.NextVote <= Now + 60, "with the vote's cooldown")

-- Shuffled by someone else.
Reset(kOn); Plugin.LastShuffleTime = 900; Seat(); Run(11)
check(Plugin.applied == 1, "shuffled before the chairs: shuffled again")
Reset(kOn); Seat(); Run(5); Plugin.LastShuffleTime = Now; Run(30)
check(Shuffles() == 0 and AllTalkOffs == 1 and #pub.lines == 1, "shuffled during the counter: no second one, all talk off")
Reset(kOn); Seat(); Run(5); Plugin.LastShuffleTime = Now; comm1.comm = false; Run(30)
check(AllTalkOffs == 1 and not Has(pub, "left the chair"), "also when that shuffle moved a commander")
check(AllTalkOns == 0, "a chair empty since that shuffle is not a commander leaving")
comm1.comm = true; Run(1); comm1.comm = false; Run(3.25)
check(TalkOn and Has(pub, "A commander left the chair: all talk is on."), "once both chairs were taken, it is")
Reset(kOn); Seat(); Run(5); Plugin.ShuffleOnNextRound = true; Run(30)
check(Shuffles() == 0 and AllTalkOffs == 1, "queued by a vote during the counter: the same")
Reset(kOn); Plugin.ShuffleOnNextRound = true; Seat(); Run(11)
check(Shuffles() == 1, "queued before it: shuffled")

-- An error in the plugin.
Reset(kOn); Plugin.fails = true; Seat(); Run(60)
check(AllTalkOffs == 0 and Count(pub, kStart) == 1 and Logged[#Logged]:find("boom", 1, true), "an error: logged, once, all talk stays")

-- !noshuffle.
Reset(kOn)
local admin = Add("Admin", kSpectatorIndex); Admins[admin.client] = true
check(Listed["!noshuffle"] == "cmd_noshuffle", "listed in !help")
Seat(); Run(5)
Commands.noshuffle(pub.client)
check(Has(pub, "Only admins") and not Has(comm1, "Only admins"), "players cannot")
Run(0.5)
Commands.noshuffle(admin.client)
check(Has(pub, "Admin canceled the shuffle for this round.") and Has(comm1, "Admin canceled"), "admins can, everyone is told")
Run(30)
comm1.comm = false; Run(5); comm1.comm = true; Run(30)
check(Shuffles() == 0 and AllTalkOffs == 0 and Count(pub, kStart) == 1, "no shuffle for that round, all talk stays")
check(AllTalkOns == 0 and not Has(pub, "left the chair:"), "and nothing on a commander leaving")
State = kGameState.Started; Run(60); State = kGameState.Team1Won; Run(8); State = kGameState.NotStarted; Run(11)
check(Shuffles() == 1, "back the next round")

-- !noshuffle any time before the shuffle (v1.81).
local kNone = "There is no shuffle left to cancel this round."
Reset(kOn); admin = Add("Admin", kSpectatorIndex); Admins[admin.client] = true
Commands.noshuffle(admin.client)
check(Has(pub, "Admin canceled the shuffle for this round.") and not Has(admin, kNone), "before anyone is in a chair: canceled, everyone told")
Seat(); Run(30)
check(Shuffles() == 0 and not Has(pub, kStart), "then both chairs taken: no counter, no shuffle")
Commands.noshuffle(admin.client)
check(Has(admin, kNone) and Count(pub, "canceled the shuffle") == 1, "a second time: nothing left to cancel")
State = kGameState.Started; Run(60); State = kGameState.Team1Won; Run(8); State = kGameState.NotStarted; Run(11)
check(Shuffles() == 1, "back the next round")

Reset(kOnDefault); admin = Add("Admin", kSpectatorIndex); Admins[admin.client] = true
AddRoom(5); Run(5.25); Seat(); Run(0.25)
check(Has(pub, "at least 12 players"), "waiting for 12")
Commands.noshuffle(admin.client)
AddRoom(1); Run(30)
check(Has(pub, "Admin canceled") and Shuffles() == 0 and not Has(pub, kStart), "canceled while waiting for players: nothing once there are 12")

Reset(kOn); admin = Add("Admin", kSpectatorIndex); Admins[admin.client] = true
Add("R1", kTeamReadyRoom); Run(5.25); Seat(); Run(0.25)
Commands.noshuffle(admin.client)
Add("R2", kTeamReadyRoom); Run(30)
check(Has(pub, "Admin canceled") and Shuffles() == 0, "canceled while waiting for an even number: nothing once it is even")

Reset(kOn); admin = Add("Admin", kSpectatorIndex); Admins[admin.client] = true
Seat(); Run(11)
Commands.noshuffle(admin.client)
check(Has(admin, kNone) and not Has(pub, "Admin canceled"), "after the shuffle: nothing left to cancel")

Reset(kOn); admin = Add("Admin", kSpectatorIndex); Admins[admin.client] = true
State = kGameState.Started; Run(1)
Commands.noshuffle(admin.client)
check(Has(admin, kNone), "during a round: nothing to cancel")
State = kGameState.Team1Won; Run(1)
Commands.noshuffle(admin.client)
check(Count(admin, kNone) == 2, "on the end screen: nothing to cancel")
State = kGameState.NotStarted; Seat(); Run(11)
check(Shuffles() == 1, "and the next pregame shuffles as usual")

-- A commander leaving the chair after the shuffle (v1.7b).
local kOutBoth = "A commander left the chair: all talk is on and teams are unlocked."
local kOutTalk = "A commander left the chair: all talk is on."
local kOutLock = "A commander left the chair: teams are unlocked."
local kBackBoth = "Both teams have a commander again: all talk is off and teams are locked."
local kBackTalk = "Both teams have a commander again: all talk is off."
local kBackLock = "Both teams have a commander again: teams are locked."
local function Logs(text)
    for _, line in ipairs(Logged) do if line:find(text, 1, true) then return true end end
    return false
end
Reset(kOn); Seat(); Run(11)
check(Shuffles() == 1 and TalkOn == false, "shuffled, all talk off")
Lock.TeamLock = true; Lock.JoinAttempts = { x = 1 }
local spec2 = Add("Spec2", kSpectatorIndex)
comm2.comm = false; Run(2.75)
check(TalkOn == false and Lock.TeamLock and not Has(pub, "left the chair:"), "under 3 seconds: nothing")
comm2.comm = true; Run(1); comm2.comm = false; Run(2.75)
check(TalkOn == false and Lock.TeamLock, "back in time: the 3 seconds start over")
Run(0.5)
check(TalkOn and Lock.TeamLock == false and next(Lock.JoinAttempts) == nil, "3 seconds without a commander: all talk on, teams unlocked")
check(Has(pub, kOutBoth) and Has(comm1, kOutBoth) and Has(comm2, kOutBoth) and Has(spec2, kOutBoth), "everyone is told")
check(#bot.lines == 0, "bots are not")
check(Logs("auto shuffle: a commander left the chair after the shuffle, all talk on, teams unlocked"), "logged")
Run(60)
check(Count(pub, "left the chair:") == 1 and AllTalkOns == 1 and Shuffles() == 1, "once, and the teams stay")
comm2.comm = true; Run(0.25)
check(TalkOn == false and Lock.TeamLock and Has(pub, kBackBoth) and Has(spec2, kBackBoth), "both chairs again: all talk off, locked, everyone told")
check(Logs("auto shuffle: both commanders back, all talk off, teams locked"), "logged too")
Run(60)
check(Shuffles() == 1 and Count(pub, "again:") == 1 and Count(pub, kStart) == 1, "no second shuffle, said once")
comm1.comm = false; Run(3.25)
check(TalkOn and Lock.TeamLock == false and Count(pub, kOutBoth) == 2, "a second time: the same")
comm1.comm = true; Run(0.25)
check(TalkOn == false and Lock.TeamLock and Count(pub, kBackBoth) == 2, "and back")
table.remove(Players, 1); Run(3.25)
check(TalkOn and Count(pub, kOutBoth) == 3, "a commander disconnecting counts")

-- The round starting ends it, as things are.
State = kGameState.Countdown; Run(1); State = kGameState.Started; Run(5)
check(TalkOn and Lock.TeamLock == false and Count(pub, "again:") == 2, "round starts while out: left as it is")
State = kGameState.Team1Won; Run(8); State = kGameState.NotStarted
table.insert(Players, 1, comm1)
comm2.comm = false; Run(5); Seat(); Run(5); comm2.comm = false; Run(5)
check(Count(pub, kOutBoth) == 3 and Has(pub, "so the shuffle is canceled"), "next round before its shuffle: the counter's own rule")

-- A round reset and replayed: not watched any more.
Reset(kOn); Seat(); Run(11); Lock.TeamLock = true; comm2.comm = false; Run(3.25)
State = kGameState.Started; Run(5); State = kGameState.NotStarted
comm2.comm = true; Run(1); comm2.comm = false; Run(5)
check(TalkOn and Lock.TeamLock == false and not Has(pub, "again:") and Count(pub, kOutBoth) == 1, "a round reset and replayed: nothing")

-- Only what is there to change, and only back what the mod changed.
Reset(kOn); Seat(); Run(11); comm2.comm = false; Run(3.25)
check(TalkOn and Lock.TeamLock == false and Has(pub, kOutTalk) and not Has(pub, kOutBoth), "teams not locked: all talk only")
comm2.comm = true; Run(0.25)
check(TalkOn == false and Lock.TeamLock == false and Has(pub, kBackTalk), "back: all talk off, not locked")
Reset(kOn); Seat(); Run(11); TalkOn = true; Lock.TeamLock = true; comm2.comm = false; Run(3.25)
check(Lock.TeamLock == false and Has(pub, kOutLock), "all talk already on: unlocked only")
comm2.comm = true; Run(0.25)
check(TalkOn and Lock.TeamLock and Has(pub, kBackLock), "back: locked, all talk left on")
Reset(kOn); Seat(); Run(11); TalkOn = true; comm2.comm = false; Run(3.25)
check(not Has(pub, "left the chair:") and Logs("nothing to change"), "nothing to change: no line, logged")
comm2.comm = true; Run(0.25)
check(TalkOn and Lock.TeamLock == false and not Has(pub, "again:"), "and nothing when back")
Reset(kOn); Seat(); Run(11); Lock.TeamLock = true; comm2.comm = false; Run(3.25)
Lock.TeamLock = true; TalkOn = false
comm2.comm = true; Run(0.25)
check(not Has(pub, "again:") and Logs("both commanders back, nothing to change"), "an admin set both meanwhile: nothing to put back")
Reset(kOn); Seat(); Run(11); Lock.TeamLock = true; Lock.Enabled = false; comm2.comm = false; Run(3.25)
check(Lock.TeamLock and Has(pub, kOutTalk), "Lockteams disabled: its flag left alone")
Reset(kOn); Shine.Plugins = nil; Seat(); Run(11); comm2.comm = false; Run(3.25)
check(Has(pub, kOutTalk), "without Lockteams: all talk")
Reset(kOn); SSM.AllTalkOn = nil; Seat(); Run(11); Lock.TeamLock = true; comm2.comm = false; Run(3.25)
check(Has(pub, kOutLock), "without the All Talk module: the lock")

-- A shuffle by a vote during the counter is treated the same.
Reset(kOn); Seat(); Run(5); Plugin.LastShuffleTime = Now; Run(1); Lock.TeamLock = true
comm1.comm = false; Run(3.25)
check(Shuffles() == 0 and TalkOn and Lock.TeamLock == false and Has(pub, kOutBoth), "vote shuffle during the counter: the same")

-- The server empties.
Reset(kOn); Seat(); Run(11)
local all = Players
Players = { bot }; Run(5); Players = all; Run(16)
check(Shuffles() == 2, "an empty server starts over")

-- An even, steady number of players (v1.8).
local kWait = "The 10-second shuffle starts once there is a steady, even number of players (now 5)."
local kUnsteady = "The number of players changed, so the shuffle is canceled."
Reset(kOn); local r1 = Add("R1", kTeamReadyRoom); Run(5.25); Seat(); Run(0.25)
check(Has(pub, kWait) and Has(r1, kWait) and not Has(pub, kStart), "odd: everyone is told it waits, with the number")
Run(30)
check(Shuffles() == 0 and Count(pub, kWait) == 1, "odd: no counter, said once")
check(Logs("waiting for an even number of players (5)"), "logged")
local r2 = Add("R2", kTeamReadyRoom); Run(4.75)
check(not Has(pub, kStart), "even, but not yet steady for 5 seconds")
Run(0.5)
check(Has(pub, kStart), "even and steady 5 seconds: the counter starts")
Run(10.25)
check(Shuffles() == 1, "and the shuffle")

Reset(kOn); Seat(); Run(5)
local late = Add("Late", kTeamReadyRoom); Run(0.25)
check(Has(pub, kUnsteady) and not Has(pub, kWait), "someone joins during the counter: canceled, one line")
check(Logs("stopped, players 4 -> 5"), "logged")
Run(30)
check(Shuffles() == 0, "odd after that: no counter, no second line")
for i, p in ipairs(Players) do if p == late then table.remove(Players, i) break end end
Run(4.75)
check(Count(pub, kStart) == 1, "even again, not yet steady")
Run(0.5)
check(Count(pub, kStart) == 2, "even and steady again: the counter starts over")
Run(10.25)
check(Shuffles() == 1, "and shuffles")

Reset(kOn); Seat(); Run(5)
for i, p in ipairs(Players) do if p == pub2 then table.remove(Players, i) break end end
Add("New", kTeamReadyRoom); Run(10.5)
check(Shuffles() == 1 and not Has(pub, kUnsteady), "one out and one in between two checks: the number is the same, shuffled")

Reset(kOn); Seat(); Run(5)
Add("Watcher", kSpectatorIndex); Add("Bot2", 1, false, true); Run(5.5)
check(Shuffles() == 1 and not Has(pub, kUnsteady), "spectators and bots do not count")

Reset(kOn); Add("R1", kTeamReadyRoom); Run(5.25); Seat(); Run(1)
comm1.comm = false; Run(1); comm1.comm = true; Run(1)
check(Count(pub, kWait) == 2, "the wait line again after a chair was left and retaken")
pub.team = kSpectatorIndex; Run(4.75)
check(not Has(pub2, kStart), "a player going to spectator changes the number")
Run(0.5)
check(Has(pub2, kStart), "even and steady: starts")

Reset(kOn); Languages[comm1.client] = "es"; Add("R1", kTeamReadyRoom); Run(5.25); Seat(); Run(0.25)
check(Has(comm1, "El sorteo de 10 segundos empieza cuando haya un número par y estable de jugadores (ahora 5)."), "Spanish")

-- At least MinPlayers (v1.81): 12 by default, looked at every 10 seconds below that.
local kWaitMin = "The 10-second shuffle starts once there are at least 12 players (now 10)."
Reset(kOnDefault); AddRoom(6); Run(5.25); Seat(); Run(0.25)
check(Has(pub, kWaitMin) and Has(Players[#Players], kWaitMin) and not Has(pub, kStart), "10 players: everyone told it waits for 12, with the number")
check(Logs("waiting for at least 12 players (10)"), "logged")
check(Logs("at least 12 players (looked at every 10 seconds below that)"), "the map-load line has the minimum")
Run(60)
check(Shuffles() == 0 and Count(pub, kWaitMin) == 1, "below 12: no counter, said once")
AddRoom(2); Run(9.5)
check(not Has(pub, kStart), "12 players: not seen before the next look, 10 seconds after the last")
Run(0.75)
check(Has(pub, kStart), "12 players and steady by the next look: the counter starts")
Run(10.25)
check(Shuffles() == 1, "and shuffles")

Reset(kOnDefault); AddRoom(8); Run(5.25); Seat(); Run(0.25)
check(Has(pub, kStart) and not Has(pub, "at least 12 players"), "12 already there when the chairs are taken: starts at once, no wait line")

Reset(kOnDefault); AddRoom(7); Run(5.25); Seat(); Run(0.25)
check(Has(pub, "now 11).") and not Has(pub, "steady, even number"), "11 players: the minimum line, not the even one")
AddRoom(1); Run(10.25)
check(Has(pub, kStart), "12 by the next look, steady: starts")

Reset(kOnDefault); AddRoom(6); Run(5.25); Seat(); Run(5)
AddRoom(2); Run(2.5)
check(not Has(pub, kStart), "12 seen at the next look but only 2.5 s steady: waits for steady")
Run(2.75)
check(Has(pub, kStart), "then starts once steady 5 s")

Reset(kOnDefault); AddRoom(6); Run(5.25); Seat(); Run(1)
comm1.comm = false; Run(1); comm1.comm = true; Run(0.25)
check(Count(pub, kWaitMin) == 2, "a chair left and retaken: told again, looked at at once")

Reset(kOnDefault); AddRoom(8); Run(5.25); Seat(); Run(5)
for i = #Players, 1, -1 do if Players[i].team == kTeamReadyRoom then table.remove(Players, i) break end end
Run(0.5)
check(Has(pub, kUnsteady) and Has(pub, "now 11)."), "one leaves during the counter: canceled, and the minimum line")
Run(30)
check(Shuffles() == 0, "11: no shuffle")

Reset({ Enabled = true, Seconds = 10, MinPlayers = 6, RecheckSeconds = 3 }); Run(0); Seat(); Run(0.25)
check(Has(pub, "at least 6 players (now 4)"), "another minimum: told")
AddRoom(2); Run(2.75)
check(not Has(pub, kStart), "another recheck: not before 3 s")
Run(5.5)
check(Has(pub, kStart), "another minimum and recheck: kept")
Reset({ Enabled = true, Seconds = 10, MinPlayers = "x" }); AddRoom(6); Run(5.25); Seat(); Run(0.25)
check(Has(pub, kWaitMin), "a bad minimum falls back to 12")

Reset(kOnDefault); Languages[comm1.client], Languages[comm2.client] = "es", "pt"; AddRoom(6); Run(5.25); Seat(); Run(0.25)
check(Has(comm1, "cuando haya al menos 12 jugadores (ahora 10).") and Has(comm2, "quando houver pelo menos 12 jogadores (agora 10)."), "the minimum line in Spanish and Portuguese")

-- Settings.
Reset({ Enabled = true, Seconds = 20, MinPlayers = 0 }); Seat(); Run(19)
check(Shuffles() == 0 and Has(pub, "in 20 seconds"), "another length: told")
Run(2)
check(Shuffles() == 1, "another length: kept")
Reset({ Enabled = true, Seconds = "x", MinPlayers = 0 }); Seat(); Run(11)
check(Shuffles() == 1, "a bad length falls back to 10")
Reset({ Enabled = "yes" }); Seat(); Run(30)
check(Shuffles() == 0, "only true turns it on")

-- Languages.
Reset(kOn); Languages[comm1.client], Languages[comm2.client] = "es", "pt"; Seat(); Run(0.5)
check(Has(comm1, "Los equipos se sortean en 10 segundos") and Has(comm2, "Os times serão sorteados em 10 segundos") and Has(pub, kStart), "each in their own language")
Run(11); Lock.TeamLock = true; comm2.comm = false; Run(3.25)
check(Has(comm1, "Un comandante dejó la silla: el all talk está activado y los equipos están desbloqueados.") and Has(comm2, "Um comandante saiu da cadeira: o all talk está ligado e os times estão destravados."), "leaving the chair: each in their own language")
for key in pairs(SSM.Strings.en) do
    if key:find("^autoshuffle_") or key == "cmd_noshuffle" then
        local _, n = SSM.Strings.en[key]:gsub("%%", "")
        for _, language in ipairs({ "es", "pt" }) do
            local text = SSM.Strings[language][key]
            local _, m = (text or ""):gsub("%%", "")
            check(text and n == m, language .. "." .. key)
        end
    end
end

print(string.format("%d passed, %d failed", passes, failures))
if failures > 0 then os.exit(1) end
