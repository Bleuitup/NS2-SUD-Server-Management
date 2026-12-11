-- NS2 SUD saved players, server part. On every server.
--
-- Ported from Dragon's NSL Mod (lua/NSL/statesave/server.lua, https://github.com/xToken/NSL), first
-- for Blast to the Past, then moved here (author, 2026-11-20).
--
-- When a player on a team disconnects during a round, their player is not removed: it is handed to
-- a placeholder connection that sends no input and renamed "[D/C] Name". It stays where it was, on
-- its team, with its lifeform, upgrades, weapons, jetpack or Exo, health, energy, personal
-- resources, and the command chair. It can be killed. Where the pause is allowed (Pause/Server.lua)
-- the game pauses too.
--
-- Rules (the author's picks, 2026-11-20):
--   * The original reconnecting while the body is still held goes straight back into it, and
--     Spectator On Connect leaves them alone.
--   * Anyone who joins a team that holds a body takes it over, on every server. The original then
--     starts as a spectator as usual when they come back.
--   * sud_swap <player> <player> (console) puts a player into a held body (NSL's
--     sv_nslreplaceplayer), or swaps two connected players' places. One of the two is always a
--     spectator or in the ready room (author, 2026-11-20): never two players on teams. Shine
--     admins with sud_swap access and the server console can use it on any team. Commanders only
--     for their own team: a player on it (or a held body on it) with a spectator or someone in
--     the ready room.
--   * The body, with its gear and resources, stays where it is; the person moves. Scoreboard
--     stats and Hive skill follow the person (ScoringMixin's data), so team skill, Commander Match
--     and the end-of-round Hive report stay right.
--   * A held body keeps its player slot: only a takeover of that body may use it, so the player
--     cap holds. Lockteams still blocks joins that are not forced; sud_swap forces.
--   * Saved players left at round reset are removed.
--   * Only living players are kept, and a held body that dies is let go (v1.3c, author
--     2026-11-22): a corpse never becomes a respawning player while held, so whoever took it over
--     could not spawn. The original gets the resources back when they rejoin, as in the game.
--   * A held body has its own scoreboard entry, "[D/C] Name" (v1.3c); a takeover swaps it for
--     the person's.
--   * Nobody human on the server for kEmptyServerSeconds: every held body is let go (author,
--     2026-12-05). On 4 Dec a 2v0 round on the 8v8 never ended, and the two bodies it held kept the
--     server counting 2 players for about 21 hours, so its auto-stop never ran. With nobody on,
--     nobody can take a body over; the wait still lets a lone player drop and reconnect.
--   * A commander is only kept where the game can pause (Thunderdome, passworded) (v1.5, author
--     2026-11-26). Elsewhere a held commander blocks the chair or hive with nobody to pause the
--     game, so the game removes them as usual and someone else can take command at once. Whatever
--     they had is lost. KeepCommandersInPublicGames (false) keeps them everywhere.
--   * !afkq (v1.8, author 2026-12-05): a living player on a team during a round goes to the ready
--     room and their body is held as "[AFK] Name", the same way as a disconnect: anyone joining
--     that team takes it over, sud_swap works on it, it is let go if it dies. No pause. !afkq again
--     from the ready room or spectator puts them back in, past Lockteams, if nobody took it;
--     joining that team the usual way also gives them their own body first. A commander is
--     refused (leave the chair first). A dead player is just moved to the ready room, the game
--     keeping their resources. No limit on how often. AfkEnabled (true) is its off switch.
--   * v1.82 (author 2026-12-07: "In general it's a good thing if we get rid of the readyroom in most
--     cases except pregame"): !afkq sends the player straight to spectator, not the ready room (the
--     ready room only if the game refuses the spectator move). And the ready room key (F4, or
--     "readyroom" typed) on a team during a round does the same as !afkq: the body is held as
--     "[AFK] Name" and the player spectates. A dead player or a commander just goes to spectator,
--     with nothing held. Before the round, and on Thunderdome (where the game refuses the key),
--     F4 works as usual. AfkEnabled false leaves F4 alone too.
--
-- Left out of the port: NSL's referee list command and its bot-controller and virtual-move hooks,
-- which build 345 no longer needs (a placeholder has no bot attached, so vanilla gives it an empty
-- move and never kicks it). B2TP addition kept: the restored player takes over the reconnecting
-- client's scoreboard entry.

local kSettingsFile = "SSM_SavedPlayers.json"
local kDefaultSettings = {
    Enabled = true,                       -- false: disconnecting players are not kept, and no !afkq
    KeepCommandersInPublicGames = false,  -- true: commanders are kept where the game cannot pause
    AfkEnabled = true                     -- false: no !afkq
}

local settings = LoadConfigFile(kSettingsFile, kDefaultSettings, true)
if type(settings) ~= "table" or type(settings.Enabled) ~= "boolean" then
    settings = { Enabled = true }
end
if type(settings.KeepCommandersInPublicGames) ~= "boolean" then
    settings.KeepCommandersInPublicGames = false
end
if type(settings.AfkEnabled) ~= "boolean" then
    settings.AfkEnabled = true
end

local unpack = table.unpack or unpack

local kDisconnectTag = "[D/C] "
local kAfkTag = "[AFK] "
local kTeamNames = { [kTeam1Index] = "Marines", [kTeam2Index] = "Aliens" }

-- [steamId of the disconnected or AFK player] = { client = placeholder, name = their name, team,
-- at, tag = the name's tag }
local Held = {}
-- [steamId] = that person's ScoringMixin data while someone else plays their body.
local Stash = {}
-- [steamId] = true: went AFK this round and is not back in their body (to tell them it is gone).
local Afk = {}

local dontCreatePlayerOnConnect = false
local internalMove = false       -- our own JoinTeam calls: no takeover, no slot checks
local joiningHeldTeam = nil      -- team number a player is joining to take over a body

local function Log(text)
    Shared.Message("[NS2 SUD] saved players: " .. text)
end

-- No free infantry portal for our extra players (2026-12-11). Every Player created on Marines
-- runs MarineTeam:AddPlayer, which runs CheckForFreeInfantryPortal: a built IP for free whenever
-- the team's player count reaches the next step (9, then 15), at any point in the round. Our
-- stand-ins and a joiner's throwaway player sit on the team next to the held body for a moment,
-- so a kept disconnect with 8 marines counted 9 and gave Marines a second IP (8v8, ns2_veil,
-- 2026-12-11 04:00:38 UTC, reported by the Server Administration session from NS2+ stats).
-- While holdFreeIP is above 0 the check is skipped; by the next check the count is the real one
-- again (build 346 also re-checks every 10 s during a round).
local holdFreeIP = 0
local oldCheckForFreeIP
oldCheckForFreeIP = SSMPause_ReplaceMethod("MarineTeam", "CheckForFreeInfantryPortal", function(self, ...)
    if holdFreeIP > 0 then
        return
    end
    return oldCheckForFreeIP(self, ...)
end)

local function FreeIPBack(ok, ...)
    holdFreeIP = holdFreeIP - 1
    if not ok then
        error((...), 0)
    end
    return ...
end

local function WithoutFreeIP(fn, ...)
    holdFreeIP = holdFreeIP + 1
    return FreeIPBack(pcall(fn, ...))
end

local function SayAll(text)
    SSM.NotifyAll(text, false, true)
end

local function Reply(client, key, ...)
    SSM.Print(client, SSM.Text(SSM.LanguageOf(client), key, ...))
end

function SSM.SavedPlayers_IsHeld(steamId)
    return steamId ~= nil and Held[steamId] ~= nil
end

local function HeldCount()
    local count = 0
    for _ in pairs(Held) do
        count = count + 1
    end
    return count
end

-- The body held longest on a team, as the steamId it is held under.
local function OldestHeldOnTeam(teamNumber)
    local found, foundAt
    for steamId, held in pairs(Held) do
        if held.team == teamNumber and (not foundAt or held.at < foundAt) then
            found, foundAt = steamId, held.at
        end
    end
    return found
end

-- For the Join Pool's uneven fill (v1.61a).
function SSM.SavedPlayers_HeldCount()
    return HeldCount()
end

function SSM.SavedPlayers_IsPlaceholder(client)
    for _, held in pairs(Held) do
        if held.client == client then
            return true
        end
    end
    return false
end

-- The body a joiner of that team would take over, or nil: { owner, name, class, afk }. afk: left with !afkq (v1.81a).
function SSM.SavedPlayers_OldestHeld(teamNumber)
    local ownerId = OldestHeldOnTeam(teamNumber)
    local held = ownerId and Held[ownerId]
    local body = held and held.client:GetControllingPlayer()
    if not body then
        return nil
    end
    return { owner = ownerId, name = held.tag .. held.name, class = body:GetClassName(), afk = held.tag == kAfkTag }
end

local function GetHumanClient(player)
    local client = player and Server.GetOwner(player)
    if client and not client:GetIsVirtual() then
        return client
    end
end

-- The person's data (score, kills, Hive skill...): ScoringMixin's own copy function only assigns
-- fields, so it copies into and out of a plain table too, whatever this build's field list is.
local function Snapshot(entity)
    if not (entity and ScoringMixin and ScoringMixin.CopyPlayerDataFrom and HasMixin(entity, "Scoring")) then
        return nil
    end
    local data = {}
    ScoringMixin.CopyPlayerDataFrom(data, entity)
    return data
end

local function Apply(entity, data)
    if data and entity and HasMixin(entity, "Scoring") then
        ScoringMixin.CopyPlayerDataFrom(entity, data)
    end
end

-- A person's data: what is kept for them while someone else plays their body, else their player's.
local function PersonData(client, player)
    local steamId = client:GetUserId()
    local data = Stash[steamId]
    Stash[steamId] = nil
    return data or Snapshot(player)
end

local function RemoveCachedFlag(self)
    self.isCached = false
    return false
end

-- Gives a player a scoreboard entry and destroys the one it had, so each body has exactly one.
local function ReplacePlayerInfo(player, playerInfo)
    local old = player.playerInfo
    player.playerInfo = nil
    if old and old ~= playerInfo and IsValid(old) then
        DestroyEntity(old)
    end
    player:SetPlayerInfo(playerInfo)
end

-- Disconnect: keep the body ---------------------------------------------------------------------

local function StoreDisconnectedTeamPlayer(gamerules, client)

    local player = client:GetControllingPlayer()

    -- A player that was already saved (and restored less than 0.1 s ago) is not saved again.
    if not settings.Enabled or not player or player.isCached or not gamerules:GetGameStarted() then
        return
    end

    local teamNumber = player:GetTeamNumber()
    if teamNumber ~= kTeam1Index and teamNumber ~= kTeam2Index then
        return
    end

    local id = client:GetUserId()
    local name = player:GetName()

    -- One body per person (v1.8): someone whose AFK body is still held and who then played on the
    -- other team is not kept a second time.
    if Held[id] then
        Log(string.format("not kept %s (a body of theirs is already held, %s)", name, kTeamNames[teamNumber]))
        return
    end

    -- Only a living player is kept (v1.3c, author 2026-11-22). A dead one is a corpse that never
    -- turns into a respawning player while held: on the live 8v8 (2026-11-22) a player who died
    -- and then timed out was kept, and whoever took the body over could not spawn. The game keeps
    -- a dead player's resources for when they rejoin the team, and the pause still happens.
    if player:isa("Spectator") or not player:GetIsAlive() then
        Log(string.format("not kept %s (dead, %s)", name, kTeamNames[teamNumber]))
        if SSMPause_TriggerDisconnectPause then
            SSMPause_TriggerDisconnectPause(name, teamNumber)
        end
        return
    end

    -- A commander is only kept where the game can pause (v1.5, author 2026-11-26): in a public
    -- game a held commander would block the chair or hive for good. The game removes them as usual.
    if player:isa("Commander") and not settings.KeepCommandersInPublicGames
        and not (SSMPause_GetAllowedReason and SSMPause_GetAllowedReason()) then
        Log(string.format("not kept %s (commander, %s)", name, kTeamNames[teamNumber]))
        return
    end

    -- Stand-in for the disconnecting client, so the rest of the disconnect code removes this
    -- instead of the real player.
    local tempplayer = WithoutFreeIP(CreateEntity, Skulk.kMapName, Vector(0, 0, 0), teamNumber)

    dontCreatePlayerOnConnect = true
    local newclient = Server.AddVirtualClient()
    dontCreatePlayerOnConnect = false

    if not newclient then
        Log("could not create a placeholder for " .. name)
        if tempplayer then
            DestroyEntity(tempplayer)
        end
        return
    end

    -- The game logs the disconnecting client's round (Hive report) from the stand-in, so it gets
    -- their stats.
    Apply(tempplayer, Snapshot(player))

    player:RemoveSpectators(nil)
    player:SetControllerClient(newclient)
    tempplayer:SetControllerClient(client)

    player.isCached = true
    player:SetName(kDisconnectTag .. name)

    -- The body gets a scoreboard entry of its own, so it shows as "[D/C] Name" on its team
    -- (v1.3c). The disconnecting client's entry goes: the game only removes an entry with the
    -- player it points at, and this body stays.
    ReplacePlayerInfo(player, CreateEntity(PlayerInfoEntity.kMapName))

    Held[id] = { client = newclient, name = name, team = teamNumber, at = Shared.GetTime(true), tag = kDisconnectTag }

    Log(string.format("kept %s (%s, %s)", name, player:GetClassName(), kTeamNames[teamNumber]))

    local paused = SSMPause_TriggerDisconnectPause and SSMPause_TriggerDisconnectPause(name, teamNumber)
    if not paused then
        SayAll(string.format("%s disconnected. Join the %s to take their place.", name, kTeamNames[teamNumber]))
    end

end

local function CleanupVirtualClient(client)
    for id, held in pairs(Held) do
        if held.client == client then
            Held[id] = nil
        end
    end
end

local oldOnClientDisconnect
oldOnClientDisconnect = Class_ReplaceMethod("NS2Gamerules", "OnClientDisconnect", function(self, client, ...)
    if client then
        local ok, err = pcall(function()
            if client:GetIsVirtual() then
                CleanupVirtualClient(client)
            else
                StoreDisconnectedTeamPlayer(self, client)
            end
        end)
        if not ok then
            Log("error at disconnect: " .. tostring(err))
        end
    end
    return oldOnClientDisconnect(self, client, ...)
end)

-- A held body that died is let go (v1.3c): a corpse is no place to take. Its slot opens as for
-- any dead player, and the original gets the body's resources back when they rejoin that team,
-- the way the game keeps them for anyone who leaves.
local function ReleaseHeld(ownerId, why)
    local held = Held[ownerId]
    if not held then
        return
    end
    Held[ownerId] = nil

    local body = held.client:GetControllingPlayer()
    local gamerules = GetGamerules()
    if body and gamerules and gamerules.clientpres then
        gamerules.clientpres[ownerId] = gamerules.clientpres[ownerId] or {}
        gamerules.clientpres[ownerId][held.team] = body:GetResources()
    end
    if body then
        -- No longer kept from its ragdoll and the destruction checks.
        body.isCached = false
    end

    Server.DisconnectClient(held.client)
    Log(string.format("let go of %s's body (%s, %s)", held.name, why, kTeamNames[held.team]))
end

local function IsDead(player)
    return player:isa("Spectator") or not player:GetIsAlive()
end

local kDeadCheckSeconds = 0.5
local lastDeadCheck = -math.huge

-- Nobody human on the server this long: every held body is let go.
local kEmptyServerSeconds = 120
local emptySince

local function HasHumans()
    local found = false
    Server.ForAllPlayers(function(player)
        local client = Server.GetOwner(player)
        if client and not client:GetIsVirtual() then
            found = true
        end
    end)
    return found
end

local function ReleaseAll(why)
    local owners = {}
    for ownerId in pairs(Held) do
        owners[#owners + 1] = ownerId
    end
    for i = 1, #owners do
        local ok, err = pcall(ReleaseHeld, owners[i], why)
        if not ok then
            Log("error letting go of a body: " .. tostring(err))
        end
    end
end

Event.Hook("UpdateServer", function()
    local now = Shared.GetTime()
    if next(Held) == nil then
        emptySince = nil
        return
    end
    if now - lastDeadCheck < kDeadCheckSeconds then
        return
    end
    lastDeadCheck = now

    if HasHumans() then
        emptySince = nil
    else
        emptySince = emptySince or now
        if now - emptySince >= kEmptyServerSeconds then
            emptySince = nil
            ReleaseAll("nobody on the server for 2 minutes")
            return
        end
    end

    local dead = {}
    for ownerId, held in pairs(Held) do
        local body = held.client:GetControllingPlayer()
        if body and IsDead(body) then
            dead[#dead + 1] = ownerId
        end
    end
    for i = 1, #dead do
        local ok, err = pcall(ReleaseHeld, dead[i], "died")
        if not ok then
            Log("error letting go of a body: " .. tostring(err))
        end
    end
end)

-- Into a held body -----------------------------------------------------------------------------

-- Out of any spectator view (v1.81b, author 2026-12-07): two spectators on the 8v8 who took over
-- an [AFK] body through the SUD Queue saw the game through another marine, as if they were still
-- following him. The game's JoinTeam clears the client's followed player, but the old Spectator
-- can set it again before it is gone, and the takeover then hands the client a different body.
-- sud_swap has always cleared both (SwapPeople); a takeover now does too, at once and for a second
-- after, in case it comes back.
local kViewChecks, kViewCheckSeconds = 10, 0.1
local function ClearSpectating(client)
    if client.SetSpectatingPlayer then
        client:SetSpectatingPlayer(nil)
    end
    if client.SetIsSpectator then
        client:SetIsSpectator(false)
    end
end

local function WatchView(body, client, name)
    local checks = 0
    body:AddTimedCallback(function(self)
        checks = checks + 1
        if Server.GetOwner(self) ~= client then
            return false
        end
        local following = client.GetSpectatingPlayer and client:GetSpectatingPlayer()
        if following or (client.GetIsSpectator and client:GetIsSpectator()) then
            ClearSpectating(client)
            Log(name .. " was still in a spectator view after the takeover; cleared")
        end
        return checks < kViewChecks
    end, kViewCheckSeconds)
end

-- Puts a connected player into the body held under ownerId. joined: the player already joined
-- that team (a takeover on join); otherwise they are moved there first, forced, so the team and
-- the client agree. Returns true on success.
local function PutIntoBody(client, ownerId, joined)

    local held = Held[ownerId]
    local gamerules = GetGamerules()
    local body = held and held.client:GetControllingPlayer()
    local player = joined or client:GetControllingPlayer()
    if not (held and gamerules and body and player) then
        return false
    end
    -- Died since the last check: let go of it, and the player just joins as they asked.
    if IsDead(body) then
        ReleaseHeld(ownerId, "died")
        return false
    end

    local isOwner = client:GetUserId() == ownerId
    local name = player:GetName()

    if not joined then
        internalMove = true
        local ok, success, newPlayer = pcall(WithoutFreeIP, gamerules.JoinTeam, gamerules, player, body:GetTeamNumber(), true)
        internalMove = false
        if not ok then
            Log("error moving " .. name .. ": " .. tostring(success))
            return false
        end
        if not (success and newPlayer) then
            return false
        end
        player = newPlayer
    end

    -- The person's data before their throwaway player goes.
    local person = not isOwner and PersonData(client, player) or nil

    local playerInfo = player:GetPlayerInfo()
    player.playerInfo = nil

    body:SetControllerClient(client)
    player:SetControllerClient(held.client)
    player.isCached = true
    ClearSpectating(client)

    Held[ownerId] = nil
    if isOwner then
        Afk[ownerId] = nil
    end
    Server.DisconnectClient(held.client)

    -- The person's entry replaces the body's "[D/C]" or "[AFK]" one.
    ReplacePlayerInfo(body, playerInfo)
    -- Set directly: Player:SetName makes names unique, and the throwaway player may still carry
    -- this name, which would turn it into "Name (2)" (GitHub issue #1). It is already a valid name.
    body.name = name
    body.sendTechTreeBase = true
    body:AddTimedCallback(RemoveCachedFlag, 0.1)
    WatchView(body, client, name)

    if isOwner then
        Stash[ownerId] = nil
    else
        Stash[ownerId] = Snapshot(body)
        Apply(body, person)
    end

    Log(string.format("%s is now playing %s (%s)", name, isOwner and "their own body" or (held.name .. "'s body"), body:GetClassName()))
    return true

end

-- The original reconnecting: straight back in. Placeholders get no player of their own.
local oldOnClientConnect
oldOnClientConnect = Class_ReplaceMethod("NS2Gamerules", "OnClientConnect", function(self, client, ...)

    if client:GetIsVirtual() then
        if dontCreatePlayerOnConnect then
            return
        end
        for _, held in pairs(Held) do
            if held.client == client then
                return
            end
        end
    end

    local player = oldOnClientConnect(self, client, ...)

    if not client:GetIsVirtual() and Held[client:GetUserId()] then
        local ok, result = pcall(PutIntoBody, client, client:GetUserId())
        if ok and result then
            SayAll(string.format("%s reconnected and is back in the game.", player and player:GetName() or "A player"))
            return client:GetControllingPlayer()
        elseif not ok then
            Log("error restoring a player: " .. tostring(result))
        end
    end

    return player

end)

-- The body a player joining that team gets: their own if it is held there (v1.8: back from !afkq
-- through the door), else the one held longest.
local function BodyToTake(client, teamNumber)
    local own = Held[client:GetUserId()]
    if own and own.team == teamNumber then
        return client:GetUserId()
    end
    return OldestHeldOnTeam(teamNumber)
end

-- Joining a team that holds a body takes it over.
local oldJoinTeam

-- The joiner's new player and the body are both on the team until the takeover is done, so no
-- free IP for that moment.
local function TakeOver(self, client, ownerId, player, newTeamNumber, force, ...)

    joiningHeldTeam = newTeamNumber
    local results = { pcall(oldJoinTeam, self, player, newTeamNumber, force, ...) }
    joiningHeldTeam = nil
    if not results[1] then
        error(results[2], 0)
    end

    local success, newPlayer = results[2], results[3]
    if success and newPlayer and Held[ownerId] then
        local heldName = Held[ownerId].name
        local ok, moved = pcall(PutIntoBody, client, ownerId, newPlayer)
        if ok and moved then
            local now = client:GetControllingPlayer()
            if client:GetUserId() == ownerId then
                SayAll(string.format("%s is back in the game.", now:GetName()))
            else
                SayAll(string.format("%s took %s's place.", now:GetName(), heldName))
            end
            return success, now
        elseif not ok then
            Log("error in a takeover: " .. tostring(moved))
        end
    end

    return unpack(results, 2)

end

oldJoinTeam = Class_ReplaceMethod("NS2Gamerules", "JoinTeam", function(self, player, newTeamNumber, force, ...)

    local client = not internalMove and GetHumanClient(player)
    local ownerId = client and player:GetTeamNumber() ~= newTeamNumber and BodyToTake(client, newTeamNumber)
    if not ownerId then
        return oldJoinTeam(self, player, newTeamNumber, force, ...)
    end
    return WithoutFreeIP(TakeOver, self, client, ownerId, player, newTeamNumber, force, ...)

end)

-- Slots: a held body keeps its slot, and only a takeover of that body may use it.
local oldGetCanJoinPlayingTeam
oldGetCanJoinPlayingTeam = SSMPause_ReplaceMethod("Gamerules", "GetCanJoinPlayingTeam", function(self, player, ...)
    if internalMove or joiningHeldTeam then
        return true
    end

    local heldCount = HeldCount()
    if heldCount > 0 and player:GetIsSpectator() then
        local playing = heldCount
        Server.ForAllPlayers(function(other)
            local client = GetHumanClient(other)
            if client and not client:GetIsSpectator() then
                playing = playing + 1
            end
        end)
        if playing >= Server.GetMaxPlayers() then
            Server.SendNetworkMessage(player, "JoinError", BuildJoinErrorMessage(3), true)
            return false
        end
    end

    return oldGetCanJoinPlayingTeam(self, player, ...)
end)

-- Even teams: the held body already counts on its team, so taking it over is not "one more".
local oldGetCanJoinTeamNumber
oldGetCanJoinTeamNumber = SSMPause_ReplaceMethod("NS2Gamerules", "GetCanJoinTeamNumber", function(self, player, teamNumber, ...)
    if joiningHeldTeam and joiningHeldTeam == teamNumber then
        return true
    end
    return oldGetCanJoinTeamNumber(self, player, teamNumber, ...)
end)

-- Swapping two connected players ----------------------------------------------------------------

local function SwapPeople(client1, client2)
    local player1, player2 = client1:GetControllingPlayer(), client2:GetControllingPlayer()
    if not (player1 and player2) then
        return false
    end

    local data1, data2 = PersonData(client1, player1), PersonData(client2, player2)
    local name1, name2 = player1:GetName(), player2:GetName()

    client1:SetSpectatingPlayer(nil)
    client2:SetSpectatingPlayer(nil)

    player1:SetControllerClient(client2)
    player2:SetControllerClient(client1)

    client1:SetIsSpectator(player2:GetTeamNumber() == kSpectatorIndex)
    client2:SetIsSpectator(player1:GetTeamNumber() == kSpectatorIndex)

    -- The two names are only exchanged, so set them directly: Player:SetName makes names unique,
    -- and the first rename would clash with the other player still holding it (GitHub issue #1).
    player1.name, player2.name = name2, name1
    Apply(player2, data1)
    Apply(player1, data2)
    player1.sendTechTreeBase = true
    player2.sendTechTreeBase = true

    Log(string.format("%s and %s swapped places", name1, name2))
    return true
end

-- sud_swap --------------------------------------------------------------------------------------

-- A target: a held body (by its player's name or Steam ID) or a connected person.
local function FindTargets(text)
    local wanted = string.lower(text)
    local id = tonumber(text)
    local exact, partial = {}, {}

    -- tag: a held body's "[D/C] " or "[AFK] ", so the name as shown matches exactly too.
    local function Consider(target, name, tag)
        local lower = string.lower(name)
        if lower == wanted or (tag and string.lower(tag) .. lower == wanted) then
            exact[#exact + 1] = target
        elseif string.find(lower, wanted, 1, true) then
            partial[#partial + 1] = target
        end
    end

    for steamId, held in pairs(Held) do
        local target = { held = steamId, name = held.tag .. held.name, team = held.team }
        if id and id == steamId then
            return { target }
        end
        Consider(target, held.name, held.tag)
    end

    local byId
    Server.ForAllPlayers(function(player)
        local client = GetHumanClient(player)
        if client then
            local target = { client = client, name = player:GetName(), team = player:GetTeamNumber() }
            if id and id == client:GetUserId() then
                byId = target
            end
            Consider(target, player:GetName())
        end
    end)

    if byId then
        return { byId }
    end
    return #exact > 0 and exact or partial
end

local function FindTarget(caller, text)
    local found = FindTargets(text)
    if #found == 1 then
        return found[1]
    end
    if #found == 0 then
        Reply(caller, "swap_not_found", text)
    else
        local names = {}
        for i, target in ipairs(found) do
            names[i] = target.name
        end
        Reply(caller, "swap_ambiguous", text, table.concat(names, ", "))
    end
end

local function IsBench(team)
    return team == kTeamReadyRoom or team == kSpectatorIndex
end

-- "admin" for the server console and Shine admins with sud_swap access, else the commander's team.
local function GetSwapAccess(caller)
    if not caller then
        return "admin"
    end
    if Shine and Shine.HasAccess and Shine:HasAccess(caller, "sud_swap") then
        return "admin"
    end
    local player = caller:GetControllingPlayer()
    if player and player:isa("Commander") then
        return "commander", player:GetTeamNumber()
    end
end

local function OnSwap(caller, first, second)

    if not first or not second then
        Reply(caller, "swap_usage")
        return
    end

    local access, commanderTeam = GetSwapAccess(caller)
    if not access then
        Reply(caller, "swap_no_access")
        return
    end

    local a = FindTarget(caller, first)
    local b = a and FindTarget(caller, second)
    if not (a and b) then
        return
    end

    if (a.held and a.held == b.held) or (a.client and a.client == b.client) then
        Reply(caller, "swap_same")
        return
    end
    -- For everyone (author, 2026-11-20): never two players who are both on a team; one of them is
    -- a spectator or in the ready room. Held bodies are always on a team, so two of them never pass.
    if not (IsBench(a.team) or IsBench(b.team)) then
        Reply(caller, "swap_needs_bench")
        return
    end

    if access == "commander" then
        local allowed = (a.team == commanderTeam and IsBench(b.team)) or (b.team == commanderTeam and IsBench(a.team))
        if not allowed then
            Reply(caller, "swap_commander_rule")
            return
        end
    end

    local ok, result
    if a.held or b.held then
        local body, person = a.held and a or b, a.held and b or a
        local heldName = Held[body.held].name
        ok, result = pcall(PutIntoBody, person.client, body.held)
        if ok and result then
            local name = person.client:GetControllingPlayer():GetName()
            if person.client:GetUserId() == body.held then
                SayAll(string.format("%s is back in the game.", name))
            else
                SayAll(string.format("%s took %s's place.", name, heldName))
            end
        end
    else
        ok, result = pcall(SwapPeople, a.client, b.client)
        if ok and result then
            SayAll(string.format("%s and %s swapped places.", a.name, b.name))
        end
    end

    if not ok then
        Log("sud_swap error: " .. tostring(result))
    end
    Reply(caller, ok and result and "swap_done" or "swap_failed")

end

Event.Hook("Console_sud_swap", OnSwap)
SSM.ListCommand("sud_swap", "cmd_sud_swap", true)

-- !afkq (v1.8) ------------------------------------------------------------------------------------

local function Tell(client, key, ...)
    SSM.Notify(client, SSM.Text(SSM.LanguageOf(client), key, ...))
end

-- Moves a player off their team to spectator (v1.82), forced, as Spectator On Connect does; to
-- the ready room if the game refuses that. Returns success and the new player.
local function ToSpectator(gamerules, player)
    local ok, success, newPlayer = pcall(gamerules.JoinTeam, gamerules, player, kSpectatorIndex, true)
    if ok and success then
        return true, newPlayer
    end
    Log("spectator move refused (" .. tostring(success) .. "), using the ready room")
    ok, success, newPlayer = pcall(gamerules.JoinTeam, gamerules, player, kTeamReadyRoom, true)
    return ok and success, newPlayer
end

-- Holds the body as "[AFK] Name" and moves the person to spectator (v1.82; the ready room before).
-- The person gets a stand-in on their team first, a dead player of that team, which the game's own
-- forced move then replaces: that move does what leaving a team does (the round report's exit
-- time, the client's team). Returns true on success.
local function GoAfk(gamerules, client, player)

    local id, name, teamNumber = client:GetUserId(), player:GetName(), player:GetTeamNumber()
    local team = gamerules.GetTeam and gamerules:GetTeam(teamNumber)
    local mapName = team and team.GetSpectatorMapName and team:GetSpectatorMapName() or Skulk.kMapName

    dontCreatePlayerOnConnect = true
    local newclient = Server.AddVirtualClient()
    dontCreatePlayerOnConnect = false
    if not newclient then
        Log("could not create a placeholder for " .. name)
        return false
    end

    local stand = WithoutFreeIP(CreateEntity, mapName, Vector(0, 0, 0), teamNumber)
    if not stand then
        Server.DisconnectClient(newclient)
        return false
    end
    -- In the ready room they show as the lifeform they left, as with F4.
    stand.previousMapName = player:GetMapName()
    -- Set directly: the body still carries the name, and SetName would make it "Name (2)".
    stand.name = name
    Apply(stand, Snapshot(player))
    -- The resources stay with the body. The game saves the stand-in's as what the person had on
    -- that team, so a body taken over is not paid twice.
    stand:SetResources(0)

    local playerInfo = player:GetPlayerInfo()
    player.playerInfo = nil
    player:RemoveSpectators(nil)
    player:SetControllerClient(newclient)
    stand:SetControllerClient(client)
    stand:SetPlayerInfo(playerInfo)

    player.isCached = true
    player:SetName(kAfkTag .. name)
    ReplacePlayerInfo(player, CreateEntity(PlayerInfoEntity.kMapName))

    Held[id] = { client = newclient, name = name, team = teamNumber, at = Shared.GetTime(true), tag = kAfkTag }

    internalMove = true
    local ok, success = pcall(ToSpectator, gamerules, stand)
    internalMove = false
    if ok and success then
        Afk[id] = true
        Log(string.format("%s went AFK (%s, %s)", name, player:GetClassName(), kTeamNames[teamNumber]))
        return true
    end

    -- Undo: the person goes back into the body, as if they had joined the team.
    Log("could not move " .. name .. " off the team: " .. tostring(success))
    local now = client:GetControllingPlayer()
    if not (Held[id] and now and pcall(PutIntoBody, client, id, now)) then
        Log("could not put " .. name .. " back into their body")
    end
    return false

end

-- A living player on a team goes AFK (their body held), a dead one just spectates. doneKey: what
-- the player is told. Returns success and the player they control now.
local function LeaveTeam(gamerules, client, player, doneKey)
    local id, teamNumber = client:GetUserId(), player:GetTeamNumber()

    -- Dead: nothing to hold, just spectator. The game keeps their resources for that team.
    if IsDead(player) then
        local ok, success, newPlayer = pcall(ToSpectator, gamerules, player)
        if not ok then
            Log("error moving a dead player off the team: " .. tostring(success))
        end
        Tell(client, ok and success and "afk_dead" or "afk_failed")
        return ok and success, newPlayer
    end

    local ok, result = pcall(GoAfk, gamerules, client, player)
    if not ok then
        Log("error at !afkq: " .. tostring(result))
    end
    if ok and result then
        SayAll(string.format("%s went AFK. Join the %s to take their place.", Held[id].name, kTeamNames[teamNumber]))
        Tell(client, doneKey)
        return true, client:GetControllingPlayer()
    end
    Tell(client, "afk_failed")
    return false
end

local function OnAfk(client)

    if not client then
        return
    end
    if not (settings.Enabled and settings.AfkEnabled) then
        Tell(client, "afk_off")
        return
    end

    local gamerules = GetGamerules()
    local player = client:GetControllingPlayer()
    if not (gamerules and player and gamerules:GetGameStarted()) then
        Tell(client, "afk_not_live")
        return
    end

    local id = client:GetUserId()
    local teamNumber = player:GetTeamNumber()

    -- From the ready room or spectator: back into their own body.
    if teamNumber ~= kTeam1Index and teamNumber ~= kTeam2Index then
        if Held[id] then
            local ok, result = pcall(PutIntoBody, client, id)
            if ok and result then
                SayAll(string.format("%s is back in the game.", client:GetControllingPlayer():GetName()))
                return
            end
            if not ok then
                Log("error putting a player back: " .. tostring(result))
            end
        end
        Tell(client, Afk[id] and "afk_gone" or "afk_not_on_team")
        return
    end

    if Held[id] then
        Tell(client, "afk_already_held")
        return
    end
    if player:isa("Commander") then
        Tell(client, "afk_commander")
        return
    end

    LeaveTeam(gamerules, client, player, "afk_done")

end

SSM.AddChatCommand("afkq", OnAfk)
SSM.ListCommand("!afkq", "cmd_afkq")

-- The ready room key on a team (v1.82) ------------------------------------------------------------

-- F4 runs the game's "rr" console command (so does "readyroom" typed by hand), whose handler in
-- NS2ConsoleCommands_Server.lua is private and moves the player with an unforced JoinTeam. Other
-- unforced moves to the ready room (round end, sv_rrall, Shine's shuffle) must stay as they are, so
-- the move counts as the key only when that file is on the call stack. Its only other unforced
-- ready room move is a cheats-only debug command.
local function FromReadyRoomKey()
    if not (debug and debug.getinfo) then
        return false
    end
    for level = 3, 30 do
        local info = debug.getinfo(level, "S")
        if not info then
            return false
        end
        if type(info.source) == "string" and info.source:find("NS2ConsoleCommands_Server.lua", 1, true) then
            return true
        end
    end
    return false
end

-- [client] = time they left a team with the key: the SUD Queue's own F4 hook, which may run after
-- the game's, then sees a spectator pressing F4 and must not queue them (author: "No, just
-- spectator").
local leftByKey = {}
function SSM.SavedPlayers_LeftByKey(client, window)
    local at = client and leftByKey[client]
    return at ~= nil and Shared.GetTime() - at <= (window or 0.1)
end
Event.Hook("ClientDisconnect", function(client)
    leftByKey[client] = nil
end)

-- Returns whether this file handled it, then JoinTeam's results.
local function OnReadyRoomKey(gamerules, client, player)
    if Held[client:GetUserId()] then
        -- A body of theirs is already held (on the other team): the key works as usual.
        return false
    end
    leftByKey[client] = Shared.GetTime()
    if player:isa("Commander") then
        -- Nothing to hold for a commander: they just spectate.
        local success, newPlayer = ToSpectator(gamerules, player)
        return true, success, newPlayer
    end
    local success, newPlayer = LeaveTeam(gamerules, client, player, "afk_done_key")
    return true, success, newPlayer
end

local oldJoinTeamKey
oldJoinTeamKey = Class_ReplaceMethod("NS2Gamerules", "JoinTeam", function(self, player, newTeamNumber, force, ...)
    if newTeamNumber == kTeamReadyRoom and not force and not internalMove and player
        and settings.Enabled and settings.AfkEnabled then
        local team = player:GetTeamNumber()
        local client = (team == kTeam1Index or team == kTeam2Index) and GetHumanClient(player)
        if client and self:GetGameStarted() and FromReadyRoomKey() then
            local ok, handled, success, newPlayer = pcall(OnReadyRoomKey, self, client, player)
            if not ok then
                Log("error at the ready room key: " .. tostring(handled))
            elseif handled then
                return success, newPlayer
            end
        end
    end
    return oldJoinTeamKey(self, player, newTeamNumber, force, ...)
end)

-- Round reset: remove any saved players still waiting ---------------------------------------------

local oldResetGame
oldResetGame = Class_ReplaceMethod("NS2Gamerules", "ResetGame", function(self, ...)

    local result = { oldResetGame(self, ...) }

    local toDisconnect = {}
    for _, held in pairs(Held) do
        toDisconnect[#toDisconnect + 1] = held.client
    end
    Held = {}
    Stash = {}
    Afk = {}
    for i = 1, #toDisconnect do
        Server.DisconnectClient(toDisconnect[i])
    end
    if #toDisconnect > 0 then
        Log(string.format("round reset, removed %d saved players", #toDisconnect))
    end

    return unpack(result)

end)

-- A saved player's body is not removed by its ragdoll or by the destruction checks.
local oldRagdollMixinOnTag = RagdollMixin and RagdollMixin.OnTag
if oldRagdollMixinOnTag then
    function RagdollMixin:OnTag(tagName)
        if not (self.isCached and tagName == "destroy") then
            oldRagdollMixinOnTag(self, tagName)
        end
    end
end

local oldGetDestructionAllowed
oldGetDestructionAllowed = SSMPause_ReplaceMethod("Player", "GetDestructionAllowed",
    function(self, destructionAllowedTable)
        oldGetDestructionAllowed(self, destructionAllowedTable)
        destructionAllowedTable.allowed = destructionAllowedTable.allowed and not self.isCached
    end
)

Log(settings.Enabled and "on" or ("disconnecting players are not kept (" .. kSettingsFile .. ")"))
