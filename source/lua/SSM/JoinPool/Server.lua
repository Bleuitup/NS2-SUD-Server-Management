-- Join Pool - server side.
--
-- During a live 6v6 or 7v7 round, spectators and ready-room players type !joinq to wait for a
-- place. When two of them can join, one per team, and keep the average elo gap within the limit,
-- both are asked to type !readyq within 30 seconds; once both have, they are put on the teams that
-- keep the gap smallest. It replaces admins pairing joiners by hand. The work started as the
-- balanced queue of Lockteams v2 2.3 (never released), which is where the pair maths comes from.
--
-- Rules (the author's picks, 2026-11-21):
--   * Only during a live round (state Started): typing !joinq and then !readyq shows the player is
--     actually there. The pool is cleared when the round ends or resets.
--   * Only when the teams are the same size, one of TeamSizes (6v6 or 7v7; 1v1 to 7v7 since
--     v1.82). Uneven teams are left alone: they
--     usually mean someone crashed, and Saved Players then holds their body, which a joiner would
--     take over. Any held body (or bot) on a team pauses the pool the same way.
--   * Team averages: fielders at their field skill for that team, the commander at their
--     commander skill for that team (the game's own formulas). Joiners come in as fielders.
--     The commander is the one the game rates as such for the round (v1.7a): also while they are
--     out of the hive or command station, as alien commanders often are.
--   * The gap after the pair joins must be within MaxDifference (95; 75 until v1.7b), or, when the game is already
--     further apart than that, smaller than it is now and not past the limit on the other side
--     (v1.7a).
--   * Of all possible pairs, both ways round, the one with the smallest gap afterwards is picked.
--     Queue order only breaks ties.
--   * Everyone else gets one line naming the pair and the gap before and after; each of the two
--     gets a private line, and their game window flashes on the taskbar (client part).
--   * No pair before 30 s into the round (OfferDelaySeconds; author, 2026-11-21): !joinq works from
--     the start, but the best pair of everyone who asked is picked then, so it is not a race to
--     type !joinq first.
--   * 30 s to type !readyq (ReadySeconds). Whoever does not leaves the pool; whoever did stays.
--     When both are ready, the pair is checked again against the teams as they are then.
--   * Lockteams is required (author, 2026-11-21): the pool only runs while Lockteams v2 is loaded
--     and the teams are locked, because with open teams people come and go and break the pairing.
--     !joinq is refused otherwise. If the teams are unlocked mid-round the pool is kept but paused
--     (members are told once, a pending pair is cancelled) until they are locked again. For the
--     two joins the lock is lifted and put straight back, silently.
--   * Queued players are shielded from Shine's AFK kick while they wait (the !readyq deadline
--     catches anyone who walked away).
--   * Off on Thunderdome by default (author, 2026-11-21): EnabledOnThunderdome (false) turns it on
--     there; an admin's sud_joinpool on turns it on for the round.
--   * Commands: !joinq, !exitq, !listq, !readyq; sud_joinpool on|off for admins (this round only).
--   * The scoreboard shows "SUD Queue" in the status column of queued players (client part).
--   * F4 (v1.5, author 2026-11-26): a spectator pressing F4 (the game's ready room key) while
--     !joinq would take them joins the pool exactly as with !joinq and stays a spectator. Any
--     other time F4 works as usual. F4JoinsQueue (true) switches it off. The servers do not run
--     Shine-Epsilon's readyroomqueue, which uses the same key for player slots.
--   * Spectator hint (v1.5, author 2026-11-26): from 30 s into a live round and every 60 s after,
--     spectators who are not queued get "press F4 or type !joinq" privately, while the pool could
--     place them (CurrentTeams). Mid-round the only new spectators are people who just connected,
--     who may be away or alt-tabbed, hence the repeat. SpectatorHintEverySeconds 0 switches it off.
--   * Skill Requirement (v1.6): players it holds are refused !joinq and F4 (it says why), get no
--     spectator hint and are never picked.
--   * Uneven teams (v1.61a, author 2026-11-29): when one team has been short of players for more
--     than 5 s (UnevenDelaySeconds), whatever the sizes and whether someone crashed or left,
--     everyone queued gets 20 s (UnevenReadySeconds) to type !readyq, everyone is told the server
--     is working on it, and admins are told they will have to approve. The ready player who leaves
--     the smallest team gap is picked (MaxDifference does not apply); admins see the gap after
--     joining and one of them types !okq. One player at a time. A held [D/C] body counts as the
--     missing player, and an admin's !okq accepts that the joiner takes it over.
--     No admin online: the pick joins without approval, but nobody takes over a body that way.
--     Ready (v1.63, author 2026-12-02, after a live 8v7 where nobody typed !readyq): whoever
--     joins the pool once the teams are seen uneven (the 5 s included) counts as ready at once,
--     since they joined to fill the gap. Those already queued still have to say so, with !readyq
--     or F4 (spectator or ready room); F4 never takes anyone out of the pool.
--     The round-start wait is for pairs only.
--   * v1.81 (author, 2026-12-06, after reading the logs and the joiner's chat): ready players who
--     are not the pick are told who was picked instead, once per pick; the pick is told every
--     UnevenRepeatSeconds that they still wait for an admin; unlocking the teams during an
--     announced search tells everyone not queued that it is paused; for kPlacedGrace (3) seconds
--     after the queue places someone, their unforced moves to the ready room are refused; player
--     texts say "the ready room key (default F4)", since the key can be rebound.
--   * v1.81a (author, 2026-12-07, after an !afkq place on the 8v8 stayed open with admins busy):
--     an !okq typed before there is a pick is kept for the next pick; with no !okq
--     UnevenAutoSeconds (20) after the pick was shown, they join on their own if the gap after is
--     within MaxDifference and they take over no [D/C] body; each showing of the pick asks the
--     unready queue for a backup; the pick readying again is told they are the pick.
--   * v1.82 (author, 2026-12-07, after the Tram tests on the 8v8): the search for a replacement
--     runs UnevenSearchSeconds (25) from the moment it is announced, shown to everyone as a
--     countdown under the top of the HUD ("SUD Queue - Finding a Replacement in 18s"). The pick and
--     !okq only come once it is over ("Waiting 25 seconds to find an optimal match is a good and
--     reasonable price to pay for a balanced game"); an !okq before then is refused with the time
--     left (the v1.81a early !okq is gone). It ends early only when everyone who could join is in
--     the SUD Queue and ready: "SUD Queue - All specs are ready" shows for UnevenAllReadySeconds
--     (2) first, so players see it was sped up. The pick cannot approve themselves; with no other
--     admin online they count as no admin. The admins' !okq heading has the team averages after
--     joining under it. A round reset tells queued players the SUD Queue was cleared. Pairs run at
--     every size from 1v1 to 7v7 (author: "we never actually play 4v4, I need this to work in these
--     sizes so that we can test").

local kConfigFile = "SSM_JoinPool.json"
local kDefaultConfig = {
    Enabled = true,
    -- Off on Thunderdome unless this is true (an admin's sud_joinpool on still works there).
    EnabledOnThunderdome = false,
    MaxDifference = 95,   -- 75 until v1.7b (author, 2026-12-05); a server's existing file keeps its own
    ReadySeconds = 30,
    -- No pair is offered before this many seconds into the round, so the first two to type !joinq
    -- do not get in just for being first; the best pair of everyone who asked is picked then.
    OfferDelaySeconds = 30,
    -- Pairs run at these sizes (v1.82: 1 to 7, for tests with few players; 6 and 7 before). A
    -- server's existing file keeps its own list.
    TeamSizes = { 1, 2, 3, 4, 5, 6, 7 },
    -- A spectator's F4 joins the pool when !joinq would (false: F4 always works as usual).
    F4JoinsQueue = true,
    -- Spectators not in the pool are told how to join it this many seconds into a live round,
    -- then every SpectatorHintEverySeconds (0: never).
    SpectatorHintStartSeconds = 30,
    SpectatorHintEverySeconds = 60,
    -- Uneven teams (v1.61a): fill the short team after this many seconds; the admins' line and the
    -- calls for players repeat this often.
    UnevenFill = true,
    UnevenDelaySeconds = 5,
    UnevenRepeatSeconds = 30,
    -- v1.82: the search for a replacement lasts this long before the pick is shown (it replaces
    -- UnevenReadySeconds, 20, which a server's existing file may still have and which is ignored).
    -- It ends early when everyone who could join is queued and ready, after showing that for
    -- UnevenAllReadySeconds.
    UnevenSearchSeconds = 25,
    UnevenAllReadySeconds = 2,
    -- v1.81a: with admins online and no !okq, the pick joins on their own after this many seconds,
    -- if the gap after is within MaxDifference and they take over no [D/C] body (0: never).
    UnevenAutoSeconds = 20
}
-- How often the pool is looked at, and how often the queued list is re-sent to every client
-- (so players who connect later get it too).
local kEvaluateSeconds = 1
local kBroadcastSeconds = 5
local kAFKShieldSeconds = 10

local function Log(text)
    Shared.Message("[NS2 SUD] Join Pool: " .. text)
end

-- Config ------------------------------------------------------------------------------------

local Config = LoadConfigFile(kConfigFile)
if type(Config) ~= "table" then
    Config = {}
end
local configChanged = false
for key, value in pairs(kDefaultConfig) do
    if Config[key] == nil then
        Config[key] = value
        configChanged = true
    end
end
if configChanged then
    SaveConfigFile(kConfigFile, Config)
end

local function IsAllowedSize(size)
    for _, allowed in ipairs(Config.TeamSizes or {}) do
        if allowed == size then
            return true
        end
    end
    return false
end

-- State -------------------------------------------------------------------------------------

local Pool = {}           -- { steamId, since } in the order they asked
local Proposal = nil      -- the pair asked to type !readyq
local offThisRound = false
local onThisRound = false    -- an admin's sud_joinpool on: lifts the Thunderdome default this round
local lastEvaluate, lastBroadcast, lastShield = -math.huge, -math.huge, -math.huge
local poolChanged = true
local roundStartedAt = nil   -- Shared.GetTime() when the current round went live
local nextHintAt = nil       -- when the spectator hint is next due this round
local Uneven = nil           -- the fill of a short team in progress: short, ready, asked, shown...
local unevenSince, unevenShort, unknownSince = nil, nil, nil
local lastStatusText, lastStatusAt = nil, -math.huge   -- the status line last sent (v1.82)

-- Still inside the round-start wait (OfferDelaySeconds): seconds left, or nil.
local function OfferWaitLeft()
    if not roundStartedAt then
        return nil
    end
    local left = (Config.OfferDelaySeconds or 0) - (Shared.GetTime() - roundStartedAt)
    return left > 0 and left or nil
end

local function SteamIdOf(client)
    if client and not client:GetIsVirtual() then
        local steamId = client:GetUserId()
        if steamId and steamId > 0 then
            return steamId
        end
    end
end

local function FindClient(steamId)
    local found
    Server.ForAllPlayers(function(player)
        local client = Server.GetOwner(player)
        if not found and SteamIdOf(client) == steamId then
            found = client
        end
    end)
    return found
end

local function PoolIndex(steamId)
    for i, entry in ipairs(Pool) do
        if entry.steamId == steamId then
            return i
        end
    end
end

local function RemoveFromPool(steamId)
    local index = PoolIndex(steamId)
    if index then
        table.remove(Pool, index)
        poolChanged = true
        if Uneven then
            Uneven.ready[steamId], Uneven.asked[steamId] = nil, nil
        end
        return true
    end
    return false
end

local function IsBench(team)
    return team == kTeamReadyRoom or team == kSpectatorIndex
end

local function IsLive()
    local gamerules = GetGamerules and GetGamerules()
    return gamerules ~= nil and gamerules:GetGameStarted()
end

-- "missing" when Lockteams v2 is not loaded or not enabled, "open" when its teams are not locked,
-- "locked" otherwise.
local function LockState()
    local lockTeams = Shine and Shine.Plugins and Shine.Plugins.lockteamsv2
    if not (lockTeams and lockTeams.Enabled) then
        return "missing"
    end
    return lockTeams.TeamLock and "locked" or "open"
end

local function Say(client, key, ...)
    SSM.Notify(client, SSM.Text(SSM.LanguageOf(client), key, ...))
end

-- Action requests (v1.81b, author 2026-12-07): the chat line is green (Messages.lua), and the
-- ones Bleu picked (ready up, the waiting pick, the admins' !okq) also show a short heading in
-- the middle of the screen (client part). Status lines stay magenta.
local function SayAction(client, key, ...)
    SSM.NotifyAction(client, SSM.Text(SSM.LanguageOf(client), key, ...))
end

-- v1.82 (author 2026-12-07): headings are green, as action requests; `status` ones (the pick
-- waiting for an !okq) are magenta. `sub`: a smaller magenta line under it (the admins' elo line).
local function SendHeading(client, text, sub, status)
    Server.SendNetworkMessage(client, "SSM_Heading",
        { text = text:sub(1, 255), sub = (sub or ""):sub(1, 255), status = status == true }, true)
end

local function Heading(client, key, ...)
    SendHeading(client, SSM.Text(SSM.LanguageOf(client), key, ...))
end

local function StatusHeading(client, key, ...)
    SendHeading(client, SSM.Text(SSM.LanguageOf(client), key, ...), nil, true)
end

-- One line to every connected player in their own language, except the ones in `skip`.
local function SayToEveryone(skip, key, argsFor)
    Server.ForAllPlayers(function(player)
        local client = Server.GetOwner(player)
        local steamId = SteamIdOf(client)
        if steamId and not (skip and skip[steamId]) then
            local language = SSM.LanguageOf(client)
            SSM.Notify(client, SSM.Text(language, key, argsFor(language)))
        end
    end)
end

-- Skill -------------------------------------------------------------------------------------

-- A fielder's skill for a team: the game's ScoringMixin:GetPlayerTeamSkill, computed from the raw
-- fields so it works for players who are not on that team yet.
local function FieldSkill(player, team)
    if not (player.GetPlayerSkill and player.GetPlayerSkillOffset) then
        return nil
    end
    local skill = player:GetPlayerSkill()
    local offset = player:GetPlayerSkillOffset() or 0
    if type(skill) ~= "number" then
        return nil
    end
    return team == kTeam1Index and skill + offset or skill - offset
end

-- The team's commander for the round (v1.7a, author 2026-12-04, after a hopping alien commander
-- counted at field skill swung a 7v7 gap by about 300). Build 345's PlayerRanking keeps whoever
-- took the chair as the nominated commander until they are ejected, leave the team, disconnect or
-- the round ends; logging out of the hive or command station does not change it. nil when the
-- game has none (or an older build without it).
local function NominatedCommander(gamerules, teamNumber)
    local ranking = gamerules and gamerules.playerRanking
    local nominated = ranking and ranking.nominatedCommander
    return type(nominated) == "table" and nominated[teamNumber] or nil
end

local function IsSameClient(a, b)
    if a == b then
        return true
    end
    local ok, same = pcall(function() return a:GetUserId() ~= 0 and a:GetUserId() == b:GetUserId() end)
    return ok and same == true
end

-- What a player on a team counts for: the commander (in the chair, or the nominated one out of
-- it) at their commander skill for that team (ScoringMixin:GetCommanderTeamSkill), everyone else
-- at their field skill.
local function TeamMemberSkill(player, team, client, nominee)
    local commands = (player.isa and player:isa("Commander")) or (nominee ~= nil and IsSameClient(client, nominee))
    if commands and player.GetCommanderTeamSkill then
        return player:GetCommanderTeamSkill()
    end
    return FieldSkill(player, team)
end

-- { size, total } for a team, or nil when it cannot be judged (a held body, a bot, no skill).
-- skipHeld: held bodies are left out instead (they count as missing players).
local function ReadTeam(gamerules, teamNumber, skipHeld)
    local team = gamerules:GetTeam(teamNumber)
    if not team then
        return nil
    end
    local info = { size = 0, total = 0 }
    local ok = true
    local nominee = NominatedCommander(gamerules, teamNumber)
    team:ForEachPlayer(function(player)
        local client = Server.GetOwner(player)
        if skipHeld and client and SSM.SavedPlayers_IsPlaceholder and SSM.SavedPlayers_IsPlaceholder(client) then
            return
        end
        if not client or client:GetIsVirtual() then
            ok = false
            return
        end
        local skill = TeamMemberSkill(player, teamNumber, client, nominee)
        if not skill then
            ok = false
            return
        end
        info.size = info.size + 1
        info.total = info.total + skill
    end)
    return ok and info or nil
end

-- The gap is always marines minus aliens.
local function Gap(marines, aliens, marineAdd, alienAdd)
    local m = (marines.total + (marineAdd or 0)) / (marines.size + (marineAdd and 1 or 0))
    local a = (aliens.total + (alienAdd or 0)) / (aliens.size + (alienAdd and 1 or 0))
    return m - a
end

-- "+75 Marines", "+20 Aliens" or "0", in the given language.
local function FormatGap(language, gap)
    local rounded = math.floor(math.abs(gap) + 0.5)
    if rounded == 0 then
        return "0"
    end
    return string.format("+%d %s", rounded, SSM.Text(language, gap > 0 and "team_marines" or "team_aliens"))
end
SSM.JoinPool_FormatGap = FormatGap

-- Whether a pair moving the gap from `before` to `after` is allowed: within the limit, or, when
-- the game is already further apart, smaller than now without ending past the limit on the other
-- side (v1.7a: -287 Aliens to +148 Marines was allowed).
local function IsAcceptable(before, after)
    local limit = Config.MaxDifference
    if math.abs(after) <= limit then
        return true
    end
    return math.abs(before) > limit and math.abs(after) < math.abs(before) and (after > 0) == (before > 0)
end

-- Player slots: someone in the ready room already holds one; a spectator needs a free one, and
-- without reserved-slot access cannot use the reserved ones (vanilla GetCanJoinPlayingTeam, checked
-- here so a failed check does not pop a join error on the player's screen).
local function FreeSlots()
    local free = Server.GetMaxPlayers() - (Server.GetNumClientsTotal() - Server.GetNumSpectators())
    local reserved = Server.GetReservedSlotLimit and Server.GetReservedSlotLimit() or 0
    return free, free - reserved
end

local function CanSeat(candidates)
    local free, freeUnreserved = FreeSlots()
    local needed, neededUnreserved = 0, 0
    for _, candidate in ipairs(candidates) do
        if candidate.needsSlot then
            needed = needed + 1
            if not candidate.reserved then
                neededUnreserved = neededUnreserved + 1
            end
        end
    end
    return needed <= free and neededUnreserved <= freeUnreserved
end

-- The pool members who can be placed right now, in queue order.
local function Candidates()
    local list = {}
    for index, entry in ipairs(Pool) do
        local client = FindClient(entry.steamId)
        local player = client and client:GetControllingPlayer()
        local held = player and SSM.SkillRequirement_IsHeld and SSM.SkillRequirement_IsHeld(client)
        if player and not held and IsBench(player:GetTeamNumber()) then
            local marine, alien = FieldSkill(player, kTeam1Index), FieldSkill(player, kTeam2Index)
            if marine and alien then
                list[#list + 1] = {
                    steamId = entry.steamId, index = index, client = client, player = player,
                    marine = marine, alien = alien,
                    needsSlot = client:GetIsSpectator(),
                    reserved = GetHasReservedSlotAccess and GetHasReservedSlotAccess(entry.steamId) and true or false
                }
            end
        end
    end
    return list
end

local function GetIsThunderdome()
    return Shared.GetThunderdomeEnabled ~= nil and Shared.GetThunderdomeEnabled() == true
end

-- nil when the pool is on; "off" (config or an admin, this round) or "thunderdome" otherwise.
local function OffReason()
    if not Config.Enabled or offThisRound then
        return "off"
    end
    if GetIsThunderdome() and Config.EnabledOnThunderdome ~= true and not onThisRound then
        return "thunderdome"
    end
    return nil
end

-- The teams as they stand, if the pool may run now: live round, switched on, both teams the same
-- allowed size, nobody held or a bot. Returns marines, aliens or nil.
local function CurrentTeams()
    if OffReason() or not IsLive() or LockState() ~= "locked" then
        return nil
    end
    local gamerules = GetGamerules()
    local marines, aliens = ReadTeam(gamerules, kTeam1Index), ReadTeam(gamerules, kTeam2Index)
    if not (marines and aliens) or marines.size ~= aliens.size or not IsAllowedSize(marines.size) then
        return nil
    end
    return marines, aliens
end

-- The best way round for two candidates: marine, alien, gap after.
local function BestOrientation(first, second, marines, aliens)
    local gapA = Gap(marines, aliens, first.marine, second.alien)
    local gapB = Gap(marines, aliens, second.marine, first.alien)
    if math.abs(gapB) < math.abs(gapA) then
        return second, first, gapB
    end
    return first, second, gapA
end

-- The pair leaving the smallest gap, if it is allowed. Ties go to whoever has waited longest.
local function FindBestPair(marines, aliens)
    local list = Candidates()
    local before = Gap(marines, aliens)
    local best
    for i = 1, #list - 1 do
        for j = i + 1, #list do
            local first, second = list[i], list[j]
            if CanSeat({ first, second }) then
                local marine, alien, after = BestOrientation(first, second, marines, aliens)
                local better = not best or math.abs(after) < math.abs(best.after) - 1e-9
                    or (math.abs(math.abs(after) - math.abs(best.after)) <= 1e-9 and i + j < best.order)
                if better then
                    best = { marine = marine, alien = alien, after = after, order = i + j }
                end
            end
        end
    end
    if best and IsAcceptable(before, best.after) then
        best.before = before
        return best
    end
end

-- Network: who is queued (for the scoreboard) and the taskbar flash -------------------------

-- Where a queued player stands while they are asked to ready (v1.81b, author 2026-12-07: everyone
-- should see it on the scoreboard): "r" ready, "u" not yet, "" when nobody is asking them. Asked:
-- the two of a pending pair, and everyone the uneven fill asked.
local function ReadyMark(steamId)
    if Proposal and (Proposal.marine == steamId or Proposal.alien == steamId) then
        return Proposal.ready[steamId] and "r" or "u"
    end
    if Uneven and Uneven.asked[steamId] then
        return Uneven.ready[steamId] and "r" or "u"
    end
    return ""
end

-- ",5,12r,15u,": client ids, each with its ready mark.
local function EncodeQueue()
    local items = {}
    for _, entry in ipairs(Pool) do
        local client = FindClient(entry.steamId)
        if client then
            items[#items + 1] = { id = client:GetId(), mark = ReadyMark(entry.steamId) }
        end
    end
    table.sort(items, function(x, y) return x.id < y.id end)
    local parts = {}
    for i, item in ipairs(items) do
        parts[i] = item.id .. item.mark
    end
    return #parts > 0 and ("," .. table.concat(parts, ",") .. ",") or ""
end

local lastSentQueue = nil
local function BroadcastQueue(encoded)
    lastSentQueue = encoded
    Server.SendNetworkMessage("SSM_JoinPoolQueue", { clients = encoded }, true)
end

local function Flash(client)
    Server.SendNetworkMessage(client, "SSM_JoinPoolAttention", { seconds = Config.ReadySeconds }, true)
end

-- Ready room key grace (v1.81, author 2026-12-06, after a player placed by !okq pressed F4 two
-- seconds later and left the team): for kPlacedGrace seconds after the SUD Queue puts someone on a
-- team, their unforced moves to the ready room are refused (they are told once). Forced moves (an
-- admin's, !afkq) still work.
local kPlacedGrace = 3
local placedAt = {}   -- [client] = { at = time, told = bool }

local function MarkPlaced(client)
    if client then
        placedAt[client] = { at = Shared.GetTime() }
    end
end

-- Lockteams ---------------------------------------------------------------------------------

-- Runs `fn` with Lockteams v2's lock lifted if it is on, and puts it back afterwards, even if `fn`
-- fails. Done on the plugin's flag rather than its lock/unlock commands, which would announce both.
local function WithTeamsUnlocked(fn)
    local lockTeams = Shine and Shine.Plugins and Shine.Plugins.lockteamsv2
    local relock = lockTeams and lockTeams.Enabled and lockTeams.TeamLock
    if relock then
        lockTeams.TeamLock = false
    end
    local ok, result = pcall(fn)
    if relock then
        lockTeams.TeamLock = true
    end
    if not ok then
        Log("placing failed: " .. tostring(result))
        return false
    end
    return result
end

-- The proposal ------------------------------------------------------------------------------

local function ClearProposal()
    Proposal = nil
end

local function NamesOf(proposal)
    return proposal.marineName, proposal.alienName
end

local function Offer(pair)
    local seconds = Config.ReadySeconds
    Proposal = {
        marine = pair.marine.steamId, alien = pair.alien.steamId,
        marineName = pair.marine.player:GetName(), alienName = pair.alien.player:GetName(),
        before = pair.before, after = pair.after,
        ready = {}, expires = Shared.GetTime() + seconds
    }
    local marineName, alienName = NamesOf(Proposal)
    local skip = { [Proposal.marine] = true, [Proposal.alien] = true }

    SayToEveryone(skip, "joinpool_pair_public", function(language)
        return marineName, alienName, FormatGap(language, pair.before), FormatGap(language, pair.after), seconds
    end)

    local marineClient, alienClient = pair.marine.client, pair.alien.client
    SayAction(marineClient, "joinpool_pair_you", alienName, SSM.Text(SSM.LanguageOf(marineClient), "team_marines"), seconds)
    SayAction(alienClient, "joinpool_pair_you", marineName, SSM.Text(SSM.LanguageOf(alienClient), "team_aliens"), seconds)
    Heading(marineClient, "joinpool_heading_pair", seconds, SSM.Text(SSM.LanguageOf(marineClient), "team_marines"))
    Heading(alienClient, "joinpool_heading_pair", seconds, SSM.Text(SSM.LanguageOf(alienClient), "team_aliens"))
    Flash(marineClient)
    Flash(alienClient)

    Log(string.format("offered %s (Marines) and %s (Aliens), gap %.0f -> %.0f", marineName, alienName, pair.before, pair.after))
end

-- Moves the pair in. Ready-room players first (they already hold a slot), then spectators.
local function Place(marineClient, alienClient)
    local gamerules = GetGamerules()
    local order = {
        { client = marineClient, team = kTeam1Index },
        { client = alienClient, team = kTeam2Index }
    }
    table.sort(order, function(a, b)
        return (a.client:GetIsSpectator() and 1 or 0) < (b.client:GetIsSpectator() and 1 or 0)
    end)

    return WithTeamsUnlocked(function()
        local placed = {}
        for _, step in ipairs(order) do
            local player = step.client:GetControllingPlayer()
            local fromTeam = player and player:GetTeamNumber()
            local joined = player and gamerules:JoinTeam(player, step.team)
            if not joined then
                -- Undo the first join so the teams are not left uneven.
                for _, done in ipairs(placed) do
                    local back = done.client:GetControllingPlayer()
                    if back then
                        gamerules:JoinTeam(back, done.fromTeam, true)
                    end
                end
                return false
            end
            placed[#placed + 1] = { client = step.client, fromTeam = fromTeam }
        end
        return true
    end)
end

-- Both typed !readyq: check the pair again against the teams as they are now, then place them.
local function Complete()
    local proposal = Proposal
    ClearProposal()

    local marineClient, alienClient = FindClient(proposal.marine), FindClient(proposal.alien)
    local marines, aliens = CurrentTeams()
    local marinePlayer = marineClient and marineClient:GetControllingPlayer()
    local alienPlayer = alienClient and alienClient:GetControllingPlayer()

    local after, before
    if marines and marinePlayer and alienPlayer and IsBench(marinePlayer:GetTeamNumber()) and IsBench(alienPlayer:GetTeamNumber()) then
        local m, a = FieldSkill(marinePlayer, kTeam1Index), FieldSkill(alienPlayer, kTeam2Index)
        if m and a and CanSeat({
            { needsSlot = marineClient:GetIsSpectator(), reserved = GetHasReservedSlotAccess and GetHasReservedSlotAccess(proposal.marine) },
            { needsSlot = alienClient:GetIsSpectator(), reserved = GetHasReservedSlotAccess and GetHasReservedSlotAccess(proposal.alien) }
        }) then
            before = Gap(marines, aliens)
            after = Gap(marines, aliens, m, a)
        end
    end

    local marineName, alienName = NamesOf(proposal)

    if not after or not IsAcceptable(before, after) then
        for _, client in ipairs({ marineClient, alienClient }) do
            Say(client, "joinpool_cancel_you", Config.MaxDifference)
        end
        SayToEveryone({ [proposal.marine] = true, [proposal.alien] = true }, "joinpool_cancel_public", function()
            return marineName, alienName
        end)
        Log("pair no longer fits, cancelled")
        return
    end

    if not Place(marineClient, alienClient) then
        for _, client in ipairs({ marineClient, alienClient }) do
            Say(client, "joinpool_failed_you")
        end
        Log("pair could not be placed")
        return
    end

    RemoveFromPool(proposal.marine)
    RemoveFromPool(proposal.alien)
    MarkPlaced(marineClient)
    MarkPlaced(alienClient)

    SayToEveryone(nil, "joinpool_done", function(language)
        return marineName, alienName, FormatGap(language, after)
    end)
    Log(string.format("placed %s (Marines) and %s (Aliens), gap %.0f -> %.0f", marineName, alienName, before, after))
end

local function Expire()
    local proposal = Proposal
    ClearProposal()

    local marineName, alienName = NamesOf(proposal)
    local names = { [proposal.marine] = marineName, [proposal.alien] = alienName }
    local other = { [proposal.marine] = proposal.alien, [proposal.alien] = proposal.marine }
    local late = {}

    for _, steamId in ipairs({ proposal.marine, proposal.alien }) do
        local client = FindClient(steamId)
        if proposal.ready[steamId] then
            if client then
                Say(client, "joinpool_expired_other", names[other[steamId]])
            end
        else
            late[#late + 1] = names[steamId]
            RemoveFromPool(steamId)
            if client then
                Say(client, "joinpool_expired_you")
            end
        end
    end

    SayToEveryone({ [proposal.marine] = true, [proposal.alien] = true }, "joinpool_expired_public", function()
        return table.concat(late, ", ")
    end)
    Log("pair expired: " .. table.concat(late, ", "))
end

-- Keeps the pool honest: drops anyone who left the server or got on a team some other way.
local function Prune()
    for i = #Pool, 1, -1 do
        local client = FindClient(Pool[i].steamId)
        local player = client and client:GetControllingPlayer()
        if not (player and IsBench(player:GetTeamNumber())) then
            RemoveFromPool(Pool[i].steamId)
        end
    end
end

local function ClearPool(notifyKey)
    if notifyKey then
        for _, entry in ipairs(Pool) do
            local client = FindClient(entry.steamId)
            if client then
                Say(client, notifyKey)
            end
        end
    end
    Pool = {}
    Uneven, unevenSince, unknownSince = nil, nil, nil
    ClearProposal()
    poolChanged = true
end

local function ShieldFromAFKKick()
    local afkKick = Shine and Shine.Plugins and Shine.Plugins.afkkick
    if not (afkKick and afkKick.Enabled and afkKick.ResetAFKTime) then
        return
    end
    for _, entry in ipairs(Pool) do
        local client = FindClient(entry.steamId)
        if client then
            afkKick:ResetAFKTime(client, "NS2 SUD join pool")
        end
    end
end

-- Teams unlocked (or Lockteams gone) while people wait: keep them, cancel a pending pair, and
-- tell everyone in the pool once. Locked again: tell them the pool is running again.
local wasLocked = true
local function WatchLock()
    local locked = LockState() == "locked"
    if locked == wasLocked then
        return
    end
    wasLocked = locked
    if #Pool == 0 then
        return
    end
    if not locked and Proposal then
        ClearProposal()
    end
    for _, entry in ipairs(Pool) do
        local client = FindClient(entry.steamId)
        if client then
            Say(client, locked and "joinpool_relocked" or "joinpool_unlocked")
        end
    end
end

-- Uneven teams (v1.61a) ------------------------------------------------------------------------

-- One team short of players for UnevenDelaySeconds: everyone queued is asked to type !readyq, and
-- the ready player who leaves the smallest gap is put to the admins, who approve with !okq. No
-- admin online: the pick joins without it, but never into a held body.

local function IsPaused()
    return (SSMPause_GetIsGamePaused ~= nil and SSMPause_GetIsGamePaused() == true)
        or (SSMPause_GetIsGamePausing ~= nil and SSMPause_GetIsGamePausing() == true)
end

local function TeamName(language, team)
    return SSM.Text(language, team == kTeam1Index and "team_marines" or "team_aliens")
end

-- The clients who may approve: everyone who can use sud_joinpool.
local function AdminsOnline()
    local list = {}
    Server.ForAllPlayers(function(player)
        local client = Server.GetOwner(player)
        if SteamIdOf(client) and SSM.IsAdmin(client, "sud_joinpool") then
            list[#list + 1] = client
        end
    end)
    return list
end

-- The held body a joiner of that team would take over: { owner, name, class }, or nil.
local function BodyOn(team)
    return SSM.SavedPlayers_OldestHeld and SSM.SavedPlayers_OldestHeld(team) or nil
end

-- "off" (the queue may not run now), "unknown" (a team cannot be read this moment, or has a bot),
-- "even", or "uneven" with both teams and the short one. Held bodies count as missing players.
local function ReadSides()
    if Config.UnevenFill ~= true or OffReason() or not IsLive() or LockState() ~= "locked" or IsPaused() then
        return "off"
    end
    local gamerules = GetGamerules()
    local marines, aliens = ReadTeam(gamerules, kTeam1Index, true), ReadTeam(gamerules, kTeam2Index, true)
    if not (marines and aliens) then
        return "unknown"
    end
    if marines.size == aliens.size then
        return "even"
    end
    return "uneven", marines, aliens, marines.size < aliens.size and kTeam1Index or kTeam2Index
end

-- A spectator needs a free slot, counted as Saved Players counts them (every held body keeps its
-- slot), unless they take over a body. Someone in the ready room already holds one.
local function CanSeatOne(candidate, body)
    if body or not candidate.needsSlot then
        return true
    end
    local playing = SSM.SavedPlayers_HeldCount and SSM.SavedPlayers_HeldCount() or 0
    Server.ForAllPlayers(function(player)
        local client = Server.GetOwner(player)
        if client and not client:GetIsVirtual() and not client:GetIsSpectator() then
            playing = playing + 1
        end
    end)
    return playing < Server.GetMaxPlayers() and CanSeat({ candidate })
end

-- The ready player leaving the smallest gap (no limit: an admin decides), or nil and whether
-- anyone was ready. Ties go to whoever has waited longest.
local function FindBestSingle(marines, aliens, short)
    local body = BodyOn(short)
    local best, anyReady
    for _, candidate in ipairs(Candidates()) do
        if Uneven.ready[candidate.steamId] then
            anyReady = true
            if CanSeatOne(candidate, body) then
                local marineAdd = short == kTeam1Index and candidate.marine or nil
                local alienAdd = short == kTeam2Index and candidate.alien or nil
                local after = Gap(marines, aliens, marineAdd, alienAdd)
                if not best or math.abs(after) < math.abs(best.after) - 1e-9 then
                    best = { steamId = candidate.steamId, client = candidate.client, player = candidate.player,
                        name = candidate.player:GetName(), after = after, body = body,
                        -- The team averages after joining (v1.82: shown under the admins' heading).
                        marineAverage = (marines.total + (marineAdd or 0)) / (marines.size + (marineAdd and 1 or 0)),
                        alienAverage = (aliens.total + (alienAdd or 0)) / (aliens.size + (alienAdd and 1 or 0)) }
                end
            end
        end
    end
    return best, anyReady
end

-- What admins were shown still holds: the same player, the same body, the same gap.
local function SamePick(shown, best)
    return shown ~= nil and shown.steamId == best.steamId
        and (shown.body and shown.body.owner) == (best.body and best.body.owner)
        and FormatGap("en", shown.after) == FormatGap("en", best.after)
end

local function ReadyCount()
    local count = 0
    for _, entry in ipairs(Pool) do
        if Uneven.ready[entry.steamId] then
            count = count + 1
        end
    end
    return count
end

local function TellPick(best, marines, aliens, short, admins)
    for _, client in ipairs(admins) do
        local language = SSM.LanguageOf(client)
        SayAction(client, "joinpool_uneven_pick", marines.size, aliens.size, ReadyCount(), best.name,
            TeamName(language, short), FormatGap(language, best.after))
        if best.body then
            SSM.NotifyAction(client, SSM.Text(language, "joinpool_uneven_pick_body", best.body.name, best.body.class), true)
        end
        SSM.NotifyAction(client, SSM.Text(language, "joinpool_uneven_pick_okq"), true)
        SendHeading(client, SSM.Text(language, "joinpool_heading_okq", best.name, TeamName(language, short)),
            SSM.Text(language, "joinpool_heading_okq_elo",
                TeamName(language, kTeam1Index), math.floor(best.marineAverage + 0.5),
                TeamName(language, kTeam2Index), math.floor(best.alienAverage + 0.5),
                FormatGap(language, best.after)))
    end
end

-- Every ready player who is not the pick is told who was picked instead, once per pick (v1.81,
-- author 2026-12-06: they were told nothing). This includes whoever was the pick until now.
local function TellPassedOver(best, short)
    Uneven.passed = Uneven.passed or {}
    for _, entry in ipairs(Pool) do
        local id = entry.steamId
        if Uneven.ready[id] and id ~= best.steamId and Uneven.passed[id] ~= best.steamId then
            local client = FindClient(id)
            if client then
                Uneven.passed[id] = best.steamId
                Say(client, "joinpool_uneven_other_pick", best.name, TeamName(SSM.LanguageOf(client), short))
            end
        end
    end
end

-- Everyone queued who is not ready is asked to ready as the backup, with each showing of the pick
-- (v1.81a, author 2026-12-07: "so that we have a player ready as backup behind the primary
-- candidate"). Before, they were asked once when the fill started and never again while there
-- was a pick. A ready backup closer in elo becomes the pick; otherwise they are next if the pick
-- leaves the queue or the server.
local function AskBackup(best, short)
    local key = Config.F4JoinsQueue == true and "joinpool_uneven_backup" or "joinpool_uneven_backup_no_f4"
    for _, entry in ipairs(Pool) do
        local id = entry.steamId
        if not Uneven.ready[id] and id ~= best.steamId then
            local client = FindClient(id)
            if client then
                Uneven.asked[id] = true
                SayAction(client, key, best.name, TeamName(SSM.LanguageOf(client), short))
                Heading(client, Config.F4JoinsQueue == true and "joinpool_heading_backup" or "joinpool_heading_backup_no_f4")
            end
        end
    end
end

-- Puts a pick to the admins (again every UnevenRepeatSeconds), and tells the player each time
-- (v1.81: the repeat tells them they are still waiting) and the ready players passed over.
local function ShowPick(best, marines, aliens, short, admins, now)
    local old = Uneven.shown
    Uneven.shown = best
    Uneven.nextRepeat = now + Config.UnevenRepeatSeconds
    TellPick(best, marines, aliens, short, admins)
    local team = TeamName(SSM.LanguageOf(best.client), short)
    StatusHeading(best.client, "joinpool_heading_pick", team)
    if not old or old.steamId ~= best.steamId then
        Uneven.pickedAt = now
        SayAction(best.client, "joinpool_uneven_pick_you", team)
    else
        SayAction(best.client, "joinpool_uneven_pick_you_still", team)
    end
    TellPassedOver(best, short)
    AskBackup(best, short)
    Log(string.format("uneven %dv%d: %s is the pick for %s, gap after %.0f%s", marines.size, aliens.size, best.name,
        TeamName("en", short), best.after, best.body and (", takes over " .. best.body.name) or ""))
end

-- The pick joins, with Lockteams lifted for that join only. `adminName`: who approved, or nil;
-- `how`: what the log says instead of the default ("approved by ..." / "no admin online").
local function PlacePick(best, short, adminName, how)
    local joined = WithTeamsUnlocked(function()
        return (GetGamerules():JoinTeam(best.player, short))
    end)
    Uneven.shown = nil
    if not joined then
        Uneven.ready[best.steamId] = nil
        Say(best.client, "joinpool_failed_you")
        Log(best.name .. " could not be placed")
        return false
    end
    RemoveFromPool(best.steamId)
    MarkPlaced(best.client)
    SayToEveryone(nil, adminName and "joinpool_uneven_done_admin" or "joinpool_uneven_done", function(language)
        if adminName then
            return best.name, TeamName(language, short), adminName, FormatGap(language, best.after)
        end
        return best.name, TeamName(language, short), FormatGap(language, best.after)
    end)
    Log(string.format("placed %s (%s), gap %.0f, %s%s", best.name, TeamName("en", short), best.after,
        how or (adminName and ("approved by " .. adminName)) or "no admin online",
        best.body and (", into " .. best.body.name .. "'s body") or ""))
    return true
end

-- No admin answered (v1.81a, author 2026-12-07, after an 8v8 where an !afkq place stayed empty for
-- 43 s with admins online but fighting): the pick joins on their own UnevenAutoSeconds after they
-- were first shown, but only if the gap after is within MaxDifference, and never into a [D/C]
-- body, whose owner may come back. An [AFK] body was left by its owner for someone to take.
local function AutoJoins(best, now)
    local seconds = tonumber(Config.UnevenAutoSeconds) or 0
    return seconds > 0 and Uneven.pickedAt ~= nil and now - Uneven.pickedAt >= seconds
        and math.abs(best.after) <= Config.MaxDifference
        and (best.body == nil or best.body.afk == true)
end

-- Joined the pool after the teams were seen uneven (v1.63): they joined to fill the gap.
local function JoinedForGap(entry)
    return unevenSince ~= nil and entry.since >= unevenSince
end

local function NameOf(client)
    local player = client and client:GetControllingPlayer()
    return player and player:GetName() or "?"
end

-- Asks queued players who have not been asked yet (or everyone not ready, on a repeat). Those who
-- joined for the gap are ready without being asked.
local function AskQueue(short, now, again)
    for _, entry in ipairs(Pool) do
        local id = entry.steamId
        if not Uneven.ready[id] and (again or not Uneven.asked[id]) then
            local client = FindClient(id)
            if client then
                local team = TeamName(SSM.LanguageOf(client), short)
                if not Uneven.asked[id] and JoinedForGap(entry) then
                    Uneven.asked[id], Uneven.ready[id] = true, true
                    Say(client, "joinpool_uneven_auto_ready", team)
                    Log(NameOf(client) .. " is ready for the gap (joined the pool after the teams went uneven)")
                else
                    Uneven.asked[id] = true
                    SayAction(client, Config.F4JoinsQueue == true and "joinpool_uneven_ready" or "joinpool_uneven_ready_no_f4", team)
                    Heading(client, Config.F4JoinsQueue == true and "joinpool_heading_ready" or "joinpool_heading_ready_no_f4", team)
                    Flash(client)
                end
            end
        end
    end
end

-- Players who could still join the SUD Queue: people on the bench who are not in it, not held by
-- the Skill Requirement, and not someone whose own body is held (they get it back with !afkq or
-- by rejoining). Returns whether, and the client.
local function IsOutsider(player)
    local client = Server.GetOwner(player)
    local steamId = SteamIdOf(client)
    if not (steamId and IsBench(player:GetTeamNumber()) and not PoolIndex(steamId)) then
        return false
    end
    if SSM.SkillRequirement_IsHeld and SSM.SkillRequirement_IsHeld(client) then
        return false
    end
    if SSM.SavedPlayers_IsHeld and SSM.SavedPlayers_IsHeld(steamId) then
        return false
    end
    return true, client
end

local function AnyOutsider()
    local found = false
    Server.ForAllPlayers(function(player)
        if not found and IsOutsider(player) then
            found = true
        end
    end)
    return found
end

-- Asks everyone outside the SUD Queue to join it (green). The first time in a fill it also comes as
-- a heading (v1.81b, author 2026-12-07: the ideal match may be a spectator who has not queued).
local function TellOutsiders(short)
    local key = Config.F4JoinsQueue == true and "joinpool_uneven_hint" or "joinpool_uneven_hint_no_f4"
    local headingKey = Config.F4JoinsQueue == true and "joinpool_heading_join" or "joinpool_heading_join_no_f4"
    local withHeading = not Uneven.joinHeading
    Uneven.joinHeading = true
    Server.ForAllPlayers(function(player)
        local isOutsider, client = IsOutsider(player)
        if isOutsider then
            local team = TeamName(SSM.LanguageOf(client), short)
            SayAction(client, key, team)
            if withHeading then
                Heading(client, headingKey, team)
            end
        end
    end)
end

-- Everyone who could join is queued and ready (v1.82, author 2026-12-07: "When every possible
-- joiner is already queued AND READY, show it early"): nobody outside the SUD Queue could still
-- join it, and everyone in it is ready.
local function EveryoneReady()
    if #Pool == 0 or AnyOutsider() then
        return false
    end
    for _, entry in ipairs(Pool) do
        if not Uneven.ready[entry.steamId] then
            return false
        end
    end
    return true
end

-- The admins who may approve this pick: not the pick themselves (v1.82).
local function ApproversFor(admins, best)
    local list = {}
    for _, client in ipairs(admins) do
        if SteamIdOf(client) ~= best.steamId then
            list[#list + 1] = client
        end
    end
    return list
end

-- Nobody to pick: admins are told once, the bench is asked to queue, at most every repeat.
local function AskBench(short, admins, adminKey, now)
    if Uneven.toldAdmins ~= adminKey then
        Uneven.toldAdmins = adminKey
        for _, client in ipairs(admins) do
            Say(client, adminKey)
        end
    end
    if now < Uneven.nextBench then
        return
    end
    Uneven.nextBench = now + Config.UnevenRepeatSeconds
    TellOutsiders(short)
end

local function StopUneven(tellQueue)
    local old = Uneven
    Uneven, unevenSince, unknownSince = nil, nil, nil
    if not old then
        return
    end
    if tellQueue then
        for _, entry in ipairs(Pool) do
            local client = old.asked[entry.steamId] and FindClient(entry.steamId)
            if client then
                Say(client, "joinpool_uneven_over")
            end
        end
    end
end

local function StartUneven(short, now)
    Uneven = { short = short, ready = {}, asked = {}, nextRepeat = now + Config.UnevenRepeatSeconds, nextBench = now }
    if Proposal then
        for _, steamId in ipairs({ Proposal.marine, Proposal.alien }) do
            local client = FindClient(steamId)
            if client then
                Say(client, "joinpool_uneven_pair_off")
            end
        end
        ClearProposal()
        Log("teams went uneven, pair cancelled")
    end
end

-- The search (v1.82) starts here: UnevenSearchSeconds until the pick is shown.
local function Announce(marines, aliens, short, admins, now)
    Uneven.searchEndsAt = now + Config.UnevenSearchSeconds
    SayToEveryone(nil, "joinpool_uneven_public", function(language)
        return marines.size, aliens.size, TeamName(language, short)
    end)
    for _, client in ipairs(admins) do
        Say(client, "joinpool_uneven_admin", Config.UnevenSearchSeconds)
    end
    Log(string.format("uneven %dv%d, filling %s", marines.size, aliens.size, TeamName("en", short)))
end

local function EvaluateUneven(now)
    local state, marines, aliens, short = ReadSides()
    if state == "off" or state == "even" then
        -- Unlocked while the search was announced: everyone is told it is paused (v1.81). The
        -- queue itself hears it from WatchLock (joinpool_unlocked), so it is left out here.
        if state == "off" and Uneven and Uneven.announced and LockState() == "open" then
            local inPool = {}
            for _, entry in ipairs(Pool) do
                inPool[entry.steamId] = true
            end
            local team = Uneven.short
            SayToEveryone(inPool, "joinpool_uneven_unlocked", function(language)
                return TeamName(language, team)
            end)
            Log("uneven fill paused: teams unlocked")
        end
        StopUneven(state == "even")
        return
    end
    if state == "unknown" then
        -- A team can be unreadable for a moment; a bot or a lasting problem stops the fill.
        unknownSince = unknownSince or now
        if now - unknownSince > Config.UnevenDelaySeconds then
            StopUneven(true)
        end
        return
    end
    unknownSince = nil

    if not unevenSince or unevenShort ~= short then
        StopUneven(true)
        unevenSince, unevenShort = now, short
    end
    if now - unevenSince <= Config.UnevenDelaySeconds then
        return
    end
    if not Uneven then
        StartUneven(short, now)
    end

    local admins = AdminsOnline()
    -- Nobody to answer for a held body: wait for an admin, the owner, or the body to go.
    if #admins == 0 and BodyOn(short) then
        Uneven.shown = nil
        for _, entry in ipairs(Pool) do
            local client = not Uneven.asked[entry.steamId] and FindClient(entry.steamId)
            if client and not (Uneven.waiting and Uneven.waiting[entry.steamId]) then
                Uneven.waiting = Uneven.waiting or {}
                Uneven.waiting[entry.steamId] = true
                Say(client, "joinpool_uneven_no_admin")
            end
        end
        return
    end
    if not Uneven.announced then
        Uneven.announced = true
        Announce(marines, aliens, short, admins, now)
    end

    AskQueue(short, now, false)
    if #Pool == 0 then
        Uneven.shown, Uneven.allReadyAt = nil, nil
        AskBench(short, admins, "joinpool_uneven_none", now)
        return
    end
    -- With people queued, those outside the SUD Queue are still asked to join it, once (v1.81b);
    -- AskBench asks them when nobody is queued or ready.
    if not Uneven.toldOutsiders then
        Uneven.toldOutsiders = true
        if now >= Uneven.nextBench then
            Uneven.nextBench = now + Config.UnevenRepeatSeconds
            TellOutsiders(short)
        end
    end
    -- The search (v1.82): no pick before it is over, unless everyone who could join is queued and
    -- ready, which shows as "All specs are ready" for UnevenAllReadySeconds first.
    local left = Uneven.searchEndsAt - now
    if left > 0 then
        if not EveryoneReady() then
            Uneven.allReadyAt = nil
            return
        end
        if not Uneven.allReadyAt then
            Uneven.allReadyAt = now
            Log(string.format("everyone who could join is queued and ready: the search ends %d s early", math.ceil(left)))
        end
        if now - Uneven.allReadyAt < (tonumber(Config.UnevenAllReadySeconds) or 0) then
            return
        end
        Uneven.searchEndsAt = now
        Uneven.allReadyAt = nil
    end

    local best, anyReady = FindBestSingle(marines, aliens, short)
    if not best then
        Uneven.shown = nil
        AskBench(short, admins, anyReady and "joinpool_uneven_no_slot" or "joinpool_uneven_none", now)
        if now >= Uneven.nextRepeat then
            Uneven.nextRepeat = now + Config.UnevenRepeatSeconds
            AskQueue(short, now, true)
        end
        return
    end
    Uneven.toldAdmins = nil
    -- The pick cannot approve themselves (v1.82); with no other admin online it is as if none were.
    admins = ApproversFor(admins, best)

    if #admins == 0 and not best.body then
        PlacePick(best, short, nil)
    elseif not Uneven.shown or Uneven.shown.steamId ~= best.steamId
        or (Uneven.shown.body and Uneven.shown.body.owner) ~= (best.body and best.body.owner)
        or now >= Uneven.nextRepeat then
        ShowPick(best, marines, aliens, short, admins, now)
    elseif AutoJoins(best, now) then
        PlacePick(best, short, nil, string.format("no admin answered in %d s", Config.UnevenAutoSeconds))
    else
        -- Someone who got ready after the pick was shown hears about it now.
        TellPassedOver(Uneven.shown, short)
    end
end

-- !readyq (or F4, v1.63) from a queued player while a team is short. Returns whether it was one.
local function ReadyForUneven(client, steamId, how)
    if not Uneven then
        return false
    end
    if not PoolIndex(steamId) then
        Say(client, "joinpool_uneven_queue_first")
        return true
    end
    if not Uneven.asked[steamId] then
        return false
    end
    if not Uneven.ready[steamId] then
        Log(NameOf(client) .. " is ready for the gap with " .. how)
    end
    Uneven.ready[steamId] = true
    if Uneven.shown and Uneven.shown.steamId == steamId then
        -- The pick pressing the key again (v1.81a: "You are ready" read as "F4 does nothing").
        SayAction(client, "joinpool_uneven_pick_you_still", TeamName(SSM.LanguageOf(client), Uneven.short))
    else
        Say(client, "joinpool_uneven_ready_ok")
    end
    return true
end

-- !okq: an admin approves the pick they were shown. Anything that changed since is shown again.
local function Approve(client)
    if not SSM.IsAdmin(client, "sud_joinpool") then
        Say(client, "joinpool_ok_no_access")
        return
    end
    Prune()
    local state, marines, aliens, short = ReadSides()
    if not (Uneven and Uneven.shown and state == "uneven" and short == Uneven.short) then
        -- Before the search is over there is no pick to approve (v1.82, author 2026-12-07: "the
        -- !okq should only work after 25 seconds have passed"): refused, with the time left.
        local left
        if state == "uneven" and unevenSince and unevenShort == short then
            local endsAt = Uneven and Uneven.searchEndsAt
                or (unevenSince + Config.UnevenDelaySeconds + Config.UnevenSearchSeconds)
            left = endsAt - Shared.GetTime()
        end
        if left and left > 0 then
            Say(client, "joinpool_ok_wait", math.max(1, math.ceil(left - 1e-9)))
        else
            Say(client, "joinpool_ok_none")
        end
        return
    end
    local best = FindBestSingle(marines, aliens, short)
    if not best then
        Uneven.shown = nil
        Say(client, "joinpool_ok_none")
    elseif best.steamId == SteamIdOf(client) then
        -- The pick cannot approve themselves (v1.82).
        Say(client, "joinpool_ok_self")
    elseif not SamePick(Uneven.shown, best) then
        Say(client, "joinpool_ok_changed")
        ShowPick(best, marines, aliens, short, ApproversFor(AdminsOnline(), best), Shared.GetTime())
    elseif not PlacePick(best, short, NameOf(client)) then
        Say(client, "joinpool_ok_failed", best.name)
    end
end

local function Evaluate()
    Prune()
    WatchLock()
    EvaluateUneven(Shared.GetTime())

    if Proposal then
        local stillThere = FindClient(Proposal.marine) and FindClient(Proposal.alien)
        if not stillThere then
            -- One of them left the server: whoever is still here stays in the pool.
            local proposal = Proposal
            ClearProposal()
            for _, steamId in ipairs({ proposal.marine, proposal.alien }) do
                local client = FindClient(steamId)
                if client then
                    Say(client, "joinpool_partner_left")
                end
            end
        elseif Shared.GetTime() >= Proposal.expires then
            Expire()
        end
        return
    end

    if #Pool < 2 or OfferWaitLeft() then
        return
    end
    local marines, aliens = CurrentTeams()
    if not marines then
        return
    end
    local pair = FindBestPair(marines, aliens)
    if pair then
        Offer(pair)
    end
end

-- The status line (v1.82, author 2026-12-07): everyone sees where the search for a replacement
-- stands, magenta on a dark box just under the top of the HUD (client part). Returns the string key
-- and, while counting down, the seconds left; nil when there is nothing to show.
local function StatusNow(now)
    if not (Uneven and Uneven.announced and Uneven.searchEndsAt) then
        return nil
    end
    local left = Uneven.searchEndsAt - now
    if Uneven.allReadyAt and left > 0 then
        return "joinpool_status_all_ready"
    end
    if Uneven.shown then
        return "joinpool_status_waiting"
    end
    if left > 0 then
        return "joinpool_status_search", left
    end
    return "joinpool_status_looking"
end

-- Sent when it changes, and again every kBroadcastSeconds so players who connect later get it and
-- the countdown stays in step. The client counts down between messages ("%d" in the text).
local function BroadcastStatus(now)
    local key, left = StatusNow(now)
    local id = key or ""
    if id == lastStatusText and (id == "" or now - lastStatusAt < kBroadcastSeconds) then
        return
    end
    lastStatusText, lastStatusAt = id, now
    Server.ForAllPlayers(function(player)
        local client = Server.GetOwner(player)
        if SteamIdOf(client) then
            local text = key and SSM.Text(SSM.LanguageOf(client), key) or ""
            Server.SendNetworkMessage(client, "SSM_QueueStatus", { text = text:sub(1, 255), seconds = left or 0 }, true)
        end
    end)
end

-- The spectator hint: due SpectatorHintStartSeconds into the round, then every
-- SpectatorHintEverySeconds. A due hint is skipped (not held back) while the pool could not place
-- anyone, so nobody is told to queue for a game it would never fill.
local function HintSpectators(now)
    local every = Config.SpectatorHintEverySeconds
    if not roundStartedAt or type(every) ~= "number" or every <= 0 then
        return
    end
    nextHintAt = nextHintAt or roundStartedAt + (tonumber(Config.SpectatorHintStartSeconds) or 0)
    if now < nextHintAt then
        return
    end
    repeat
        nextHintAt = nextHintAt + every
    until nextHintAt > now
    if not CurrentTeams() then
        return
    end
    local key = Config.F4JoinsQueue == true and "joinpool_hint" or "joinpool_hint_no_f4"
    Server.ForAllPlayers(function(player)
        local client = Server.GetOwner(player)
        local steamId = SteamIdOf(client)
        if steamId and player:GetTeamNumber() == kSpectatorIndex and not PoolIndex(steamId)
            and not (SSM.SkillRequirement_IsHeld and SSM.SkillRequirement_IsHeld(client)) then
            SayAction(client, key)
        end
    end)
end

Event.Hook("UpdateServer", function()
    local ok, err = pcall(function()
        local now = Shared.GetTime()

        if IsLive() then
            roundStartedAt = roundStartedAt or now
        else
            roundStartedAt = nil
            nextHintAt = nil
        end

        HintSpectators(now)

        if (#Pool > 0 or Proposal) and not IsLive() then
            ClearPool("joinpool_round_over")
        end

        if now - lastEvaluate >= kEvaluateSeconds then
            lastEvaluate = now
            Evaluate()
        end
        BroadcastStatus(now)

        -- Also at once when someone's ready mark changes (v1.81b).
        local encoded = EncodeQueue()
        if poolChanged or encoded ~= lastSentQueue or now - lastBroadcast >= kBroadcastSeconds then
            poolChanged = false
            lastBroadcast = now
            BroadcastQueue(encoded)
        end

        if #Pool > 0 and now - lastShield >= kAFKShieldSeconds then
            lastShield = now
            ShieldFromAFKKick()
        end
    end)
    if not ok then
        Log("error: " .. tostring(err))
    end
end)

-- A new round starts with the pool switched back on.
local oldResetGame
oldResetGame = Class_ReplaceMethod("NS2Gamerules", "ResetGame", function(self, ...)
    oldResetGame(self, ...)
    offThisRound = false
    onThisRound = false
    -- A reset mid-round (sh_reset) tells whoever was queued (v1.82: they were dropped silently).
    ClearPool(#Pool > 0 and "joinpool_reset" or nil)
end)

-- Commands ----------------------------------------------------------------------------------

-- Whether !joinq would put this player in the pool (or tell them they are already in it).
local function TakesPlayer(player)
    return OffReason() == nil and IsLive() and IsBench(player:GetTeamNumber()) and LockState() == "locked"
end

-- !joinq, and F4 (viaF4: the "already in" line says how to leave).
local function JoinPoolRequest(client, viaF4)
    local steamId = SteamIdOf(client)
    local player = client and client:GetControllingPlayer()
    if not (steamId and player) then
        return
    end
    if viaF4 and PoolIndex(steamId) then
        -- While a team is short, F4 is the queued player's ready (v1.63).
        if not ReadyForUneven(client, steamId, "F4") then
            Say(client, "joinpool_already_f4", #Pool)
        end
        return
    end
    -- Players held by the skill requirement (v1.6) are told why there instead.
    if SSM.SkillRequirement_Refuse and SSM.SkillRequirement_Refuse(client) then
        return
    end
    local offReason = OffReason()
    if offReason == "off" then
        Say(client, "joinpool_off")
    elseif offReason == "thunderdome" then
        Say(client, "joinpool_thunderdome")
    elseif not IsLive() then
        Say(client, "joinpool_not_live")
    elseif not IsBench(player:GetTeamNumber()) then
        Say(client, "joinpool_on_team")
    elseif LockState() == "missing" then
        Say(client, "joinpool_no_lockteams")
    elseif LockState() == "open" then
        Say(client, "joinpool_not_locked")
    elseif PoolIndex(steamId) then
        Say(client, "joinpool_already", #Pool)
    else
        Pool[#Pool + 1] = { steamId = steamId, since = Shared.GetTime() }
        poolChanged = true
        local pairsPossible = CurrentTeams() ~= nil
        -- Only promise a pair when the sizes can give one (v1.61a).
        if pairsPossible then
            Say(client, "joinpool_added", #Pool, Config.MaxDifference)
        elseif not Uneven then
            -- While a team is short, the next check (within a second) tells them where they stand.
            Say(client, "joinpool_added_wait", #Pool)
        end
        local gamerules = GetGamerules()
        local sizes = {}
        for _, team in ipairs({ kTeam1Index, kTeam2Index }) do
            local count = 0
            gamerules:GetTeam(team):ForEachPlayer(function() count = count + 1 end)
            sizes[team] = count
        end
        Log(string.format("%s (%d) joined the pool with %s, %d waiting, teams %dv%d", player:GetName(), steamId,
            viaF4 and "F4" or "!joinq", #Pool, sizes[kTeam1Index], sizes[kTeam2Index]))
        local left = OfferWaitLeft()
        if left and pairsPossible then
            Say(client, "joinpool_wait_start", Config.OfferDelaySeconds, math.ceil(left))
        end
    end
end
SSM.AddChatCommand("joinq", function(client) JoinPoolRequest(client, false) end)
SSM.ListCommand("!joinq", "cmd_joinq")

-- F4 ------------------------------------------------------------------------------------------

-- F4 runs the game's "rr" console command ("readyroom" typed by hand does the same), whose
-- handler is private: it moves anyone who is not already in the ready room there with an
-- unforced JoinTeam. This file hooks the same two commands. The engine's order between the
-- game's handler and this one is not known, so both are handled:
--   * this hook first: the player is queued and marked, and the game's move that follows is
--     refused (they stay a spectator);
--   * the game's first: the move went through and was noted; this hook moves the player back to
--     spectator (forced, as Spectator On Connect does) and queues them.
-- Both happen within one command, so a mark or a note older than kF4Window is stale. Moves to the
-- ready room from other code (an admin's, another mod's) carry no mark and are never undone.
local kF4Window = 0.1
local f4Marks = {}         -- [client] = time: refuse this client's next unforced move to the ready room
local movedToReadyRoom = {}   -- [client] = time: last unforced move from spectator to the ready room

local function F4Applies(player)
    return Config.F4JoinsQueue == true and player ~= nil and TakesPlayer(player)
end

local oldJoinTeam
oldJoinTeam = Class_ReplaceMethod("NS2Gamerules", "JoinTeam", function(self, player, newTeamNumber, force, ...)
    -- Just placed by the SUD Queue: the ready room key does nothing for a moment (v1.81).
    if newTeamNumber == kTeamReadyRoom and not force and player then
        local owner = Server.GetOwner(player)
        local placed = owner and placedAt[owner]
        local team = player:GetTeamNumber()
        if placed and (team == kTeam1Index or team == kTeam2Index) then
            if Shared.GetTime() - placed.at <= kPlacedGrace then
                if not placed.told then
                    placed.told = true
                    Say(owner, "joinpool_placed_grace", kPlacedGrace)
                end
                return false
            end
            placedAt[owner] = nil
        end
    end
    if newTeamNumber ~= kTeamReadyRoom or force or not player or player:GetTeamNumber() ~= kSpectatorIndex then
        return oldJoinTeam(self, player, newTeamNumber, force, ...)
    end
    local client = Server.GetOwner(player)
    local now = Shared.GetTime()
    local mark = client and f4Marks[client]
    if mark then
        f4Marks[client] = nil
        if now - mark <= kF4Window then
            return false
        end
    end
    local result = { oldJoinTeam(self, player, newTeamNumber, force, ...) }
    if client and result[1] then
        movedToReadyRoom[client] = now
    end
    return (table.unpack or unpack)(result)
end)

local function OnReadyRoomCommand(client)
    local ok, err = pcall(function()
        local player = client and client:GetControllingPlayer()
        local now = Shared.GetTime()
        local movedAt = client and movedToReadyRoom[client]
        if client then
            movedToReadyRoom[client] = nil
        end
        if not player then
            return
        end
        local team = player:GetTeamNumber()
        if SSM.SavedPlayers_LeftByKey and SSM.SavedPlayers_LeftByKey(client, kF4Window) then
            -- This key press took them off their team to spectate (v1.82, Saved Players): not queued.
            return
        end
        if team == kSpectatorIndex then
            -- This hook runs first.
            if F4Applies(player) then
                f4Marks[client] = now
                JoinPoolRequest(client, true)
            end
        elseif team == kTeamReadyRoom and movedAt and now - movedAt <= kF4Window then
            -- The game's ran first and moved a spectator to the ready room: put them back.
            local gamerules = GetGamerules()
            if gamerules and Config.F4JoinsQueue == true and OffReason() == nil and IsLive()
                and LockState() == "locked" then
                gamerules:JoinTeam(player, kSpectatorIndex, true)
                JoinPoolRequest(client, true)
            end
        elseif team == kTeamReadyRoom and Config.F4JoinsQueue == true and Uneven then
            -- Queued in the ready room, where F4 does nothing: ready for the gap (v1.63).
            local steamId = SteamIdOf(client)
            if steamId and PoolIndex(steamId) then
                ReadyForUneven(client, steamId, "F4")
            end
        end
    end)
    if not ok then
        Log("F4 error: " .. tostring(err))
    end
end
Event.Hook("Console_rr", OnReadyRoomCommand)
Event.Hook("Console_readyroom", OnReadyRoomCommand)

-- Clients that leave take their marks with them.
Event.Hook("ClientDisconnect", function(client)
    f4Marks[client] = nil
    movedToReadyRoom[client] = nil
    placedAt[client] = nil
end)

SSM.AddChatCommand("exitq", function(client)
    local steamId = SteamIdOf(client)
    if not steamId then
        return
    end
    if RemoveFromPool(steamId) then
        if Proposal and (Proposal.marine == steamId or Proposal.alien == steamId) then
            local partner = FindClient(Proposal.marine == steamId and Proposal.alien or Proposal.marine)
            ClearProposal()
            if partner then
                Say(partner, "joinpool_partner_left")
            end
        end
        Say(client, "joinpool_left")
    else
        Say(client, "joinpool_not_in")
    end
end)
SSM.ListCommand("!exitq", "cmd_exitq")

SSM.AddChatCommand("listq", function(client)
    local names = {}
    for _, entry in ipairs(Pool) do
        local queued = FindClient(entry.steamId)
        local player = queued and queued:GetControllingPlayer()
        if player then
            names[#names + 1] = player:GetName()
        end
    end
    if #names == 0 then
        Say(client, "joinpool_list_empty")
    else
        Say(client, "joinpool_list", #names, table.concat(names, ", "))
    end
end)
SSM.ListCommand("!listq", "cmd_listq")

SSM.AddChatCommand("readyq", function(client)
    local steamId = SteamIdOf(client)
    if not (steamId and Proposal and (Proposal.marine == steamId or Proposal.alien == steamId)) then
        if not (steamId and ReadyForUneven(client, steamId, "!readyq")) then
            Say(client, "joinpool_ready_none")
        end
        return
    end
    Proposal.ready[steamId] = true
    if Proposal.ready[Proposal.marine] and Proposal.ready[Proposal.alien] then
        Complete()
    else
        local other = Proposal.marine == steamId and Proposal.alienName or Proposal.marineName
        Say(client, "joinpool_ready_wait", other)
    end
end)
SSM.ListCommand("!readyq", "cmd_ready")

SSM.AddChatCommand("okq", Approve)
SSM.ListCommand("!okq", "cmd_okq")

-- sud_joinpool on|off, this round only (the pool is on by default and every new round starts on).
-- Who: the server console and every Shine admin (SSM.IsAdmin: anyone in a Shine user group but
-- the skill requirement's allow group), with no config change (author, 2026-11-21: "naturally
-- Shine admins should have access"). Shine access to sud_joinpool also works, for anyone given it
-- explicitly.
local function IsShineAdmin(client)
    return SSM.IsAdmin(client, "sud_joinpool")
end
SSM.JoinPool_IsAdmin = IsShineAdmin

Event.Hook("Console_sud_joinpool", function(caller, word)
    local allowed = not caller or IsShineAdmin(caller)
    local function Reply(key)
        local text = SSM.Text(SSM.LanguageOf(caller), key)
        SSM.Print(caller, text)
        if caller then
            SSM.Notify(caller, text)
        end
    end
    if not allowed then
        Reply("joinpool_no_access")
        return
    end
    word = word and string.lower(word)
    if word == "off" then
        offThisRound = true
        ClearPool("joinpool_admin_off_you")
        SayToEveryone(nil, "joinpool_admin_off", function() end)
    elseif word == "on" then
        offThisRound = false
        onThisRound = true
        SayToEveryone(nil, "joinpool_admin_on", function() end)
    else
        Reply("joinpool_usage")
    end
end)
SSM.ListCommand("sud_joinpool", "cmd_sud_joinpool", true)

-- For the tests.
SSM.JoinPool_GetPool = function() return Pool end
SSM.JoinPool_GetProposal = function() return Proposal end
SSM.JoinPool_GetUneven = function() return Uneven end
SSM.JoinPool_GetConfig = function() return Config end
