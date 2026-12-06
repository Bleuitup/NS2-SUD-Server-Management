-- Auto Shuffle - server side (v1.7).
--
-- Before a round, once both teams have a commander, a counter starts and everyone is told. When
-- it ends, the teams are shuffled with Shine's shuffle plugin, as if a shuffle vote had passed, and
-- all talk is turned off.
--
-- Rules (agreed with the author, 2026-11-30):
--   * Off until a server turns it on (Enabled in SSM_AutoShuffle.json).
--   * Human commanders only. One of them leaving the chair stops the counter; it starts over when
--     both chairs are taken again.
--   * Once per round. A round that is reset and replayed is not shuffled: its teams are set.
--   * Not below the shuffle vote's own minimum of players. Teams already close in skill are
--     shuffled too, and so are teams that were shuffled before the chairs were taken.
--   * Teams shuffled by a vote or an admin while the counter runs: no second shuffle, all talk off.
--   * The round's own countdown starting first drops the counter, and nothing is shuffled.
--   * !noshuffle (admins): no shuffle this round, all talk stays on. Since v1.81 (author 2026-12-06)
--     any time in the pregame before the shuffle, also while it waits for chairs or players, not
--     only while the counter runs.
--   * Not on Thunderdome, not with a password.
--   * An even number of players, steady (v1.8, author 2026-12-05): the counter only starts once the
--     humans on Marines, Aliens and in the ready room (who the shuffle places; spectators and bots
--     left out) are an even number that has not changed for kSteadySeconds. Both chairs taken with
--     an odd number: one line saying the shuffle waits for that. The number changing while the
--     counter runs stops it with a line; it starts over once the number is even and steady again.
--   * At least MinPlayers (12) of them (v1.81, author 2026-12-06: "only activate it if it would
--     shuffle at least 12 players. Otherwise check every X seconds. Say every 10"). Below that,
--     with both chairs taken: one line, and a fresh look every RecheckSeconds (10). 0 = no minimum.
--
-- A commander backing out (v1.7b, the author's pick 2026-12-04): after the shuffle and before the
-- round starts, once both chairs have been taken, a team without a commander for kStepOutSeconds
-- turns all talk back on and lifts Lockteams v2's lock if the teams are locked, so the players can
-- sort it out. The teams stay as they are. When both chairs are taken again, all talk goes off and
-- the lock goes back on, each only if the mod changed it. No second shuffle. The same after a vote
-- or an admin shuffled the teams during the counter.
--
-- The shuffle follows Shine's settings: what it does when a vote passes in the pregame, who it
-- leaves alone, how it blocks team swaps. With AutoShuffleAtRoundStart on, a passed vote would only
-- switch that off, so the teams are shuffled the way sh_enablerandom does.
--
-- The mod does not hold the round: the game alone starts its countdown 3 seconds after both chairs
-- are taken, so this needs Shine's tournamentmode (or its pregame) to wait longer than the counter.

local kConfigFile = "SSM_AutoShuffle.json"
local kDefaultConfig = { Enabled = false, Seconds = 10, MinPlayers = 12, RecheckSeconds = 10 }

local kCheckSeconds = 0.25
local kStepOutSeconds = 3
local kSteadySeconds = 5
local kPluginNames = { "voterandom", "voterandomv2" }

local Config = LoadConfigFile(kConfigFile, kDefaultConfig, true)
if type(Config) ~= "table" then
    Config = {}
end
local seconds = math.max(1, math.floor(tonumber(Config.Seconds) or kDefaultConfig.Seconds))
local minPlayers = math.max(0, math.floor(tonumber(Config.MinPlayers) or kDefaultConfig.MinPlayers))
local recheckSeconds = math.max(1, math.floor(tonumber(Config.RecheckSeconds) or kDefaultConfig.RecheckSeconds))

local endsAt                -- when the running counter ends; nil when none runs
local shuffleTimeAtStart    -- the plugin's LastShuffleTime when the counter started
local queuedAtStart         -- whether a shuffle was already queued then
local done = false          -- this round had its shuffle, or will not have one

-- Even and steady (v1.8).
local countSeen             -- humans the shuffle would place, as last seen
local countSince            -- when that number last changed
local countAtStart          -- the number when the counter started
local waitSaid = false      -- the "waiting for an even number" line was said for this wait

-- At least MinPlayers (v1.81).
local lookAgainAt           -- below the minimum: when to look again; nil when not waiting
local minSaid = false       -- the "waiting for more players" line was said for this wait

-- After the shuffle (v1.7b).
local shuffled = false      -- this pregame's teams were shuffled, by the counter or meanwhile
local armed = false         -- both chairs have been taken since
local emptySince            -- when a chair went empty; nil while both are taken
local steppedOut = false    -- a commander stepped out and the change is in place
local talkByUs = false      -- all talk was turned on for it
local lockByUs = false      -- the lock was lifted for it

local function Log(text)
    Shared.Message("[NS2 SUD] auto shuffle: " .. text)
end

local function GetIsThunderdome()
    return Shared.GetThunderdomeEnabled ~= nil and Shared.GetThunderdomeEnabled() == true
end

local function GetPlugin()
    if not (Shine and Shine.IsExtensionEnabled) then
        return nil
    end
    for _, name in ipairs(kPluginNames) do
        local enabled, plugin = Shine:IsExtensionEnabled(name)
        if enabled and plugin and plugin.ApplyRandomSettings and plugin.ShufflePolicyActions then
            return plugin
        end
    end
end

-- Everyone, each in their own language.
local function SayToEveryone(key, ...)
    local args = { ... }
    Server.ForAllPlayers(function(player)
        local client = Server.GetOwner(player)
        if client and not client:GetIsVirtual() then
            SSM.Notify(client, SSM.Text(SSM.LanguageOf(client), key, (table.unpack or unpack)(args)))
        end
    end)
end

local function IsPregame(state)
    return state == kGameState.NotStarted or state == kGameState.WarmUp or state == kGameState.PreGame
end

-- Humans on the server, whether both teams have a human commander, and how many humans the shuffle
-- would place (Marines, Aliens and the ready room).
local function CountPlayers()
    local humans, placed = 0, 0
    local seated = {}
    Server.ForAllPlayers(function(player)
        local client = Server.GetOwner(player)
        if client and not client:GetIsVirtual() then
            humans = humans + 1
            local team = player:GetTeamNumber()
            if team == kTeam1Index or team == kTeam2Index or team == kTeamReadyRoom then
                placed = placed + 1
            end
            if player:isa("Commander") then
                seated[team] = true
            end
        end
    end)
    return humans, seated[kTeam1Index] == true and seated[kTeam2Index] == true, placed
end

local function HasEnoughPlayers(plugin)
    return plugin:GetPlayerCountForVote() >= plugin:GetCurrentVoteConstraints().MinPlayers
end

local function Shuffle(plugin)
    if plugin.Vote and plugin.Vote.Reset then
        plugin.Vote:Reset()
    end
    if plugin.Config.AutoShuffleAtRoundStart then
        plugin.ShufflePolicyActions[plugin.ShufflePolicy.INSTANT](plugin)
        plugin.NextVote = Shared.GetTime() + (tonumber(plugin.Config.VoteCooldownInMinutes) or 0) * 60
    else
        plugin:ApplyRandomSettings()
    end
end

local function AllTalkOff()
    if SSM.AllTalkOff then
        SSM.AllTalkOff("teams shuffled")
    end
end

-- Lockteams v2, if it is loaded and enabled.
local function GetLockTeams()
    local lockTeams = Shine and Shine.Plugins and Shine.Plugins.lockteamsv2
    if lockTeams and lockTeams.Enabled then
        return lockTeams
    end
end

local function ResetStepOut()
    shuffled, armed, emptySince, steppedOut, talkByUs, lockByUs = false, false, nil, false, false, false
end

local function Shuffled()
    ResetStepOut()
    shuffled = true
end

-- One line to everyone about what changed, if anything.
local function SayChange(prefix, talk, lock)
    if talk and lock then
        SayToEveryone(prefix .. "_both")
    elseif talk then
        SayToEveryone(prefix .. "_alltalk")
    elseif lock then
        SayToEveryone(prefix .. "_lock")
    end
end

local function Changes(talk, lock, talkText, lockText)
    local parts = {}
    if talk then parts[#parts + 1] = talkText end
    if lock then parts[#parts + 1] = lockText end
    return #parts > 0 and (", " .. table.concat(parts, ", ")) or ", nothing to change"
end

local function StepOut()
    -- Marked first: an error must not be repeated every check.
    steppedOut = true
    talkByUs = SSM.AllTalkOn ~= nil and SSM.AllTalkOn("a commander left the chair") == true
    local lockTeams = GetLockTeams()
    if lockTeams and lockTeams.TeamLock then
        -- The plugin's flag, as its unlock does, without its English-only line: ours says it.
        lockTeams.TeamLock = false
        if type(lockTeams.JoinAttempts) == "table" then
            lockTeams.JoinAttempts = {}
        end
        lockByUs = true
    end
    SayChange("autoshuffle_out", talkByUs, lockByUs)
    Log("a commander left the chair after the shuffle" .. Changes(talkByUs, lockByUs, "all talk on", "teams unlocked"))
end

local function BothBack()
    local talk = talkByUs and SSM.AllTalkOff ~= nil and SSM.AllTalkOff("both commanders back") == true
    local lock = false
    local lockTeams = GetLockTeams()
    if lockByUs and lockTeams and not lockTeams.TeamLock then
        lockTeams.TeamLock = true
        lock = true
    end
    steppedOut, talkByUs, lockByUs = false, false, false
    SayChange("autoshuffle_back", talk, lock)
    Log("both commanders back" .. Changes(talk, lock, "all talk off", "teams locked"))
end

local function WatchStepOut(now, bothSeated)
    if not shuffled then
        return
    end
    if bothSeated then
        emptySince = nil
        armed = true
        if steppedOut then
            BothBack()
        end
        return
    end
    if not armed or steppedOut then
        return
    end
    emptySince = emptySince or now
    if now - emptySince >= kStepOutSeconds then
        StepOut()
    end
end

local function Stop(key, ...)
    endsAt = nil
    if key then
        SayToEveryone(key, ...)
    end
end

local function Update(now)
    local gamerules = GetGamerules()
    if not gamerules then
        return
    end

    local state = gamerules:GetGameState()
    if not IsPregame(state) then
        -- A round that started has its teams, even if it is reset and replayed. Once it has been
        -- won or drawn, the next one can be shuffled.
        local ended = state == kGameState.Team1Won or state == kGameState.Team2Won or state == kGameState.Draw
        if endsAt then
            Stop()
            Log("dropped, the round is starting")
        end
        done = not ended
        ResetStepOut()
        return
    end

    local humans, bothSeated, placed = CountPlayers()
    if humans == 0 then
        done, endsAt = false, nil
        countSeen, waitSaid = nil, false
        lookAgainAt, minSaid = nil, false
        ResetStepOut()
        return
    end
    if placed ~= countSeen then
        countSeen, countSince = placed, now
    end
    if done then
        WatchStepOut(now, bothSeated)
        return
    end

    local plugin = GetPlugin()
    local allowed = plugin and not GetIsThunderdome() and not (SSM.HasPassword and SSM.HasPassword())

    if not endsAt then
        if allowed and bothSeated and HasEnoughPlayers(plugin) then
            -- Below the minimum the number is only looked at every recheckSeconds.
            if lookAgainAt and now < lookAgainAt then
                return
            end
            if countSeen < minPlayers then
                lookAgainAt = now + recheckSeconds
                if not minSaid then
                    minSaid = true
                    SayToEveryone("autoshuffle_wait_min", seconds, minPlayers, countSeen)
                    Log(string.format("waiting for at least %d players (%d)", minPlayers, countSeen))
                end
                return
            end
            lookAgainAt = nil
            local even = countSeen % 2 == 0
            if even and now - countSince >= kSteadySeconds then
                endsAt = now + seconds
                shuffleTimeAtStart = plugin.LastShuffleTime
                queuedAtStart = plugin.ShuffleOnNextRound
                countAtStart = countSeen
                waitSaid = false
                minSaid = false
                SayToEveryone("autoshuffle_start", seconds)
            elseif not even and not waitSaid then
                waitSaid = true
                SayToEveryone("autoshuffle_wait_even", seconds, countSeen)
                Log(string.format("waiting for an even number of players (%d)", countSeen))
            end
        else
            waitSaid, minSaid, lookAgainAt = false, false, nil
        end
        return
    end

    if not allowed then
        Stop("autoshuffle_off")
        return
    end

    -- Shuffled by a vote or an admin in the meantime, or queued for the round start by a vote.
    if plugin.LastShuffleTime ~= shuffleTimeAtStart or (plugin.ShuffleOnNextRound and not queuedAtStart) then
        done = true
        Stop()
        Shuffled()
        AllTalkOff()
        Log("teams already shuffled during the counter")
        return
    end

    if not bothSeated then
        Stop("autoshuffle_no_commander")
        return
    end
    if not HasEnoughPlayers(plugin) then
        Stop("autoshuffle_off")
        return
    end
    -- Someone joined or left: the teams would not come out as planned.
    if countSeen ~= countAtStart then
        waitSaid = true
        Stop("autoshuffle_unsteady")
        Log(string.format("stopped, players %d -> %d", countAtStart, countSeen))
        return
    end

    if now >= endsAt then
        -- Marked first: an error in Shine's plugin must not be repeated every check.
        done = true
        Stop()
        Shuffle(plugin)
        Shuffled()
        AllTalkOff()
        Log("teams shuffled")
    end
end

if Config.Enabled == true then
    local lastCheck = -math.huge
    Event.Hook("UpdateServer", function()
        local now = Shared.GetTime()
        if now - lastCheck < kCheckSeconds then
            return
        end
        lastCheck = now
        local ok, err = pcall(Update, now)
        if not ok then
            endsAt = nil
            Log("error: " .. tostring(err))
        end
    end)

    SSM.AddChatCommand("noshuffle", function(client)
        local language = SSM.LanguageOf(client)
        if not SSM.IsAdmin(client, "sud_noshuffle") then
            SSM.Notify(client, SSM.Text(language, "autoshuffle_no_access"))
            return
        end
        -- Any time in the pregame until the shuffle (v1.81), not only while the counter runs.
        local gamerules = GetGamerules()
        local state = gamerules and gamerules:GetGameState()
        if done or not (endsAt or (state and IsPregame(state))) then
            SSM.Notify(client, SSM.Text(language, "autoshuffle_none"))
            return
        end
        done = true
        local player = client:GetControllingPlayer()
        local name = player and player:GetName() or "?"
        Stop("autoshuffle_stopped", name)
        Log("stopped for this round by " .. name)
    end)
    SSM.ListCommand("!noshuffle", "cmd_noshuffle")
end

Log(Config.Enabled == true
    and string.format("on: %d seconds after both teams have a commander, at least %d players (looked at every %d seconds below that), not on Thunderdome or with a password", seconds, minPlayers, recheckSeconds)
    or ("off (Enabled in " .. kConfigFile .. ")"))
