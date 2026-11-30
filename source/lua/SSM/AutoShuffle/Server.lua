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
--   * !noshuffle (admins), while the counter runs: no shuffle this round, all talk stays on.
--   * Not on Thunderdome, not with a password.
--
-- The shuffle follows Shine's settings: what it does when a vote passes in the pregame, who it
-- leaves alone, how it blocks team swaps. With AutoShuffleAtRoundStart on, a passed vote would only
-- switch that off, so the teams are shuffled the way sh_enablerandom does.
--
-- The mod does not hold the round: the game alone starts its countdown 3 seconds after both chairs
-- are taken, so this needs Shine's tournamentmode (or its pregame) to wait longer than the counter.

local kConfigFile = "SSM_AutoShuffle.json"
local kDefaultConfig = { Enabled = false, Seconds = 10 }

local kCheckSeconds = 0.25
local kPluginNames = { "voterandom", "voterandomv2" }

local Config = LoadConfigFile(kConfigFile, kDefaultConfig, true)
if type(Config) ~= "table" then
    Config = {}
end
local seconds = math.max(1, math.floor(tonumber(Config.Seconds) or kDefaultConfig.Seconds))

local endsAt                -- when the running counter ends; nil when none runs
local shuffleTimeAtStart    -- the plugin's LastShuffleTime when the counter started
local queuedAtStart         -- whether a shuffle was already queued then
local done = false          -- this round had its shuffle, or will not have one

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

-- Humans on the server, and whether both teams have a human commander.
local function CountPlayers()
    local humans = 0
    local seated = {}
    Server.ForAllPlayers(function(player)
        local client = Server.GetOwner(player)
        if client and not client:GetIsVirtual() then
            humans = humans + 1
            if player:isa("Commander") then
                seated[player:GetTeamNumber()] = true
            end
        end
    end)
    return humans, seated[kTeam1Index] == true and seated[kTeam2Index] == true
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
        return
    end

    local humans, bothSeated = CountPlayers()
    if humans == 0 then
        done, endsAt = false, nil
        return
    end
    if done then
        return
    end

    local plugin = GetPlugin()
    local allowed = plugin and not GetIsThunderdome() and not (SSM.HasPassword and SSM.HasPassword())

    if not endsAt then
        if allowed and bothSeated and HasEnoughPlayers(plugin) then
            endsAt = now + seconds
            shuffleTimeAtStart = plugin.LastShuffleTime
            queuedAtStart = plugin.ShuffleOnNextRound
            SayToEveryone("autoshuffle_start", seconds)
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

    if now >= endsAt then
        -- Marked first: an error in Shine's plugin must not be repeated every check.
        done = true
        Stop()
        Shuffle(plugin)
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
        if not endsAt then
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
    and string.format("on: %d seconds after both teams have a commander, not on Thunderdome or with a password", seconds)
    or ("off (Enabled in " .. kConfigFile .. ")"))
