-- Logic test for Saved Players, run outside the game against the real mod files:
--   lua test/savedplayers.lua        (from the repo root)
--
-- Stubs a tiny server: clients, players that a client controls, teams, a 4-player cap, even
-- teams, a Lockteams-style lock, placeholder (virtual) clients. Proves who is kept, taking a body
-- over by joining, the slot rule, reconnecting straight back in (and Spectator On Connect leaving
-- them alone), sud_swap's access and results, stats following the person, the round reset, dead
-- players not kept and held bodies let go when they die (v1.3c), one scoreboard entry per body, and
-- held bodies let go when nobody human is on the server for 2 minutes.
-- It says nothing about the real engine hand-over, which only a server shows.

local kSharedFiles = { "source/lua/SSM/Messages.lua", "source/lua/SSM/Strings.lua", "source/lua/SSM/Commands.lua" }
local kFiles = { "source/lua/SSM/SpectatorOnConnect/Server.lua", "source/lua/SSM/SavedPlayers/Server.lua" }

local failures, passes = 0, 0
local function check(condition, label)
    if condition then
        passes = passes + 1
    else
        failures = failures + 1
        print("FAIL: " .. label)
    end
end

local function deepcopy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = deepcopy(v) end
    return out
end

-- ---------------------------------------------------------------------------------------------
-- Stubs

local Files = {}
local Now, SystemStart = 0, 1000000
local Hooks = {}
local Sent = {}       -- chat: { client or nil, text }
local Printed = {}    -- console replies: { client, text }
local SUDLog = {}     -- the mod's own log lines
local Players = {}    -- every player entity
local Infos = {}      -- every scoreboard entry: { player = the player it shows }
local Admins = {}     -- [steamId] = true
local Locked = false  -- Lockteams: unforced joins to a playing team are refused
local MaxPlayers = 4
local nextClientId = 1

kTeamReadyRoom, kTeam1Index, kTeam2Index, kSpectatorIndex = 0, 1, 2, 3
kGameState = { NotStarted = 1, Started = 5 }
Skulk = { kMapName = "skulk" }
PlayerInfoEntity = { kMapName = "playerinfo" }
function Vector() return {} end
function IsValid(obj) return obj ~= nil and not obj.destroyed end

function LoadConfigFile(name, default)
    if Files[name] then return deepcopy(Files[name]) end
    return default and deepcopy(default) or nil
end
function SaveConfigFile(name, data) Files[name] = deepcopy(data) end
function ServerAdminPrint(client, text) Printed[#Printed + 1] = { client = client, text = text } end
function BuildJoinErrorMessage() return {} end
function HasMixin(entity, name) return name == "Scoring" and entity.isPlayer == true end

-- Stats that follow the person: the real mixin copies a long list of fields, this one three.
ScoringMixin = { CopyPlayerDataFrom = function(self, other)
    self.score = other.score
    self.kills = other.kills
    self.skill = other.skill
end }

Shared = {
    GetTime = function() return Now end,
    GetSystemTime = function() return SystemStart + math.floor(Now) end,
    Message = function(text)
        if text:find("error") then print("server: " .. text) end
        if not text:find("^%[NS2 SUD%]") then Printed[#Printed + 1] = { client = nil, text = text } end
        if text:find("^%[NS2 SUD%]") then SUDLog[#SUDLog + 1] = text end
    end
}
Event = { Hook = function(name, fn)
    local previous = Hooks[name]
    Hooks[name] = previous and function(...) previous(...) return fn(...) end or fn
end }
function Class_ReplaceMethod(className, methodName, method)
    local original = _G[className][methodName]
    assert(original ~= nil, methodName)
    _G[className][methodName] = method
    return original
end
function SSMPause_ReplaceMethod(className, methodName, method)
    local container = _G[className]
    if container == nil or container[methodName] == nil then return nil end
    local original = container[methodName]
    container[methodName] = method
    return original
end
SSMPause_TriggerDisconnectPause = function() return false end

local Gamerules   -- the gamerules instance; the class tables are the globals Gamerules and NS2Gamerules

local function RemovePlayer(player)
    for i, p in ipairs(Players) do
        if p == player then table.remove(Players, i) return end
    end
end

local function NewEntity(team, className)
    local player = { team = team, className = className or "Marine", isPlayer = true, name = "",
                     score = 0, kills = 0, skill = 0, pres = 0 }
    player.GetTeamNumber = function(p) return p.team end
    player.GetName = function(p) return p.name end
    -- Like the game: names are made unique against every other player.
    player.SetName = function(p, name)
        for _, other in ipairs(Players) do
            if other ~= p and other.name == name then name = name .. " (2)" break end
        end
        p.name = name
    end
    player.GetClassName = function(p) return p.className end
    player.GetMapName = function(p) return string.lower(p.className) end
    player.SetResources = function(p, value) p.pres = value end
    player.isa = function(p, name)
        return (name == "Commander" and p.commander == true) or (name == "Spectator" and p.className == "Spectator")
    end
    player.GetIsAlive = function(p) return p.alive ~= false end
    player.GetResources = function(p) return p.pres end
    player.SetControllerClient = function(p, client) p.client = client; client.player = p end
    player.GetIsSpectator = function(p) return p.client ~= nil and p.client.spectator end
    player.RemoveSpectators = function() end
    player.GetPlayerInfo = function(p) return p.playerInfo end
    player.SetPlayerInfo = function(p, info)
        if info then p.playerInfo = info; info.player = p end
    end
    player.AddTimedCallback = function(p, fn) fn(p) end
    Players[#Players + 1] = player
    -- Like NS2Gamerules:OnEntityCreate -> MarineTeam:AddPlayer: every new Marines player checks
    -- for a free infantry portal.
    if team == kTeam1Index and MarineTeamObject then MarineTeamObject:CheckForFreeInfantryPortal() end
    return player
end

local function NewInfo()
    local info = {}
    Infos[#Infos + 1] = info
    return info
end

function CreateEntity(mapName, origin, team)
    if mapName == PlayerInfoEntity.kMapName then return NewInfo() end
    return NewEntity(team, "Skulk")
end
function DestroyEntity(entity)
    assert(not entity.destroyed, "an entity destroyed twice")
    entity.destroyed = true
    for i, info in ipairs(Infos) do
        if info == entity then table.remove(Infos, i) return end
    end
    -- A player takes its scoreboard entry with it, as Player:OnDestroy does.
    if entity.playerInfo and not entity.playerInfo.destroyed then DestroyEntity(entity.playerInfo) end
    RemovePlayer(entity)
end

local function NewClient(steamId, virtual)
    local client = { id = nextClientId, steamId = steamId, virtual = virtual == true, spectator = false }
    nextClientId = nextClientId + 1
    client.GetUserId = function(c) return c.steamId end
    client.GetIsVirtual = function(c) return c.virtual end
    client.GetId = function(c) return c.id end
    client.GetControllingPlayer = function(c) return c.player end
    client.GetIsSpectator = function(c) return c.spectator end
    client.SetIsSpectator = function(c, value) c.spectator = value end
    client.SetSpectatingPlayer = function(c, p) c.following = p end
    client.GetSpectatingPlayer = function(c) return c.following end
    return client
end

local function TeamCount(team)
    local count = 0
    for _, p in ipairs(Players) do if p.team == team then count = count + 1 end end
    return count
end

local function LoadServer()
    Hooks = {}
    SSM = nil
    Shine = {
        NotifyDualColour = function(_, client, _, _, _, _, _, _, _, text)
            Sent[#Sent + 1] = { client = client, text = text }
        end,
        HasAccess = function(_, client, command) return command == "sud_swap" and Admins[client.steamId] == true end,
        Hook = { Add = function(name, id, fn) if name == "PlayerSay" then ChatHook = fn end end }
    }

    Server = {
        GetOwner = function(player) return player.client end,
        ForAllPlayers = function(fn) for _, p in ipairs(Players) do fn(p) end end,
        GetMaxPlayers = function() return MaxPlayers end,
        SendNetworkMessage = function() end,
        AddVirtualClient = function()
            local client = NewClient(0, true)
            Gamerules:OnClientConnect(client)
            return client
        end,
        DisconnectClient = function(client)
            Gamerules:OnClientDisconnect(client)
        end
    }

    _G.Gamerules = {
        -- The engine counts every client that is not a spectator, placeholders included.
        GetCanJoinPlayingTeam = function(self, player)
            if player:GetIsSpectator() then
                local playing = 0
                for _, p in ipairs(Players) do
                    if p.client and not p.client.spectator then playing = playing + 1 end
                end
                if playing >= MaxPlayers then return false end
            end
            return true
        end
    }
    NS2Gamerules = setmetatable({
        GetGameState = function(self) return self.state end,
        GetGameStarted = function(self) return self.state == kGameState.Started end,
        OnClientConnect = function(self, client)
            local player = NewEntity(kTeamReadyRoom, "ReadyRoomPlayer")
            player:SetControllerClient(client)
            player.name = client.name or ("Player" .. client.steamId)
            player:SetPlayerInfo(NewInfo())
            return player
        end,
        OnClientDisconnect = function(self, client)
            local player = client.player
            if player then
                local pres = self.clientpres[client.steamId] or {}
                pres[player.team] = player.pres
                self.clientpres[client.steamId] = pres
                DestroyEntity(player)
            end
        end,
        GetCanJoinTeamNumber = function(self, player, team)
            if team == kTeam1Index and TeamCount(1) > TeamCount(2) then return false end
            if team == kTeam2Index and TeamCount(2) > TeamCount(1) then return false end
            return true
        end,
        JoinTeam = function(self, player, team, force)
            if Locked and not force and (team == 1 or team == 2) then return false end
            if team ~= kSpectatorIndex and not self:GetCanJoinPlayingTeam(player) then return false end
            if not force and not self:GetCanJoinTeamNumber(player, team) then return false end
            local client = player.client
            local newPlayer = NewEntity(team, team == 3 and "Spectator" or (team == 0 and "ReadyRoomPlayer" or "Marine"))
            newPlayer.name, newPlayer.score, newPlayer.kills, newPlayer.skill = player.name, player.score, player.kills, player.skill
            newPlayer:SetPlayerInfo(player.playerInfo)
            player.playerInfo = nil
            RemovePlayer(player)
            newPlayer:SetControllerClient(client)
            client.spectator = team == kSpectatorIndex
            return true, newPlayer
        end,
        ResetGame = function(self) end
    }, { __index = _G.Gamerules })
    -- The game's free IP rule: one IP below 9 players, 2 from 9, one more every 6 after that.
    FreeIPs = 0
    MarineTeam = {
        CheckForFreeInfantryPortal = function(self)
            local count = TeamCount(kTeam1Index)
            local wanted = count < 9 and 1 or 2 + math.floor((count - 9) / 6)
            if self.spawned < wanted then
                self.spawned = self.spawned + 1
                FreeIPs = FreeIPs + 1
            end
        end
    }
    MarineTeamObject = setmetatable({ spawned = 1 }, { __index = MarineTeam })
    local instance = setmetatable({ state = kGameState.NotStarted, clientpres = {} }, { __index = NS2Gamerules })
    GetGamerules = function() return instance end
    for _, file in ipairs(kSharedFiles) do dofile(file) end
    for _, file in ipairs(kFiles) do dofile(file) end
    Gamerules = instance
end

local function Run(seconds)
    local stop = Now + seconds
    while Now < stop do
        Now = Now + 0.5
        Hooks.UpdateServer(0.5)
    end
end

-- A human connects (landing as a spectator, Spectator On Connect) and joins a team.
local function Connect(steamId, name)
    local client = NewClient(steamId)
    client.name = name
    Gamerules:OnClientConnect(client)
    return client
end

local function Join(client, team)
    return Gamerules:JoinTeam(client.player, team, false)
end

local function Disconnect(client)
    Gamerules:OnClientDisconnect(client)
end

local function Swap(caller, a, b)
    Printed = {}
    Hooks.Console_sud_swap(caller, a, b)
    return Printed[#Printed] and Printed[#Printed].text
end

local function Body(name)
    for _, p in ipairs(Players) do if p.name == name then return p end end
end

-- A chat line typed by a client; true when the mod's router took it.
local function Chat(client, text)
    return ChatHook(client, { message = text }) == ""
end

-- The last private chat line to a client.
local function ToldLast(client)
    for i = #Sent, 1, -1 do
        if Sent[i].client == client then return Sent[i].text end
    end
end

local function SaidToAll(text)
    for _, line in ipairs(Sent) do
        if line.client == nil and line.text == text then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------------------------
-- Setup: 2v2, round not started

LoadServer()
Run(1)
local ana, bleu, juan, pepe = Connect(1, "Ana"), Connect(2, "Bleu"), Connect(3, "Juan"), Connect(4, "Pepe")
check(ana.spectator, "newcomers start as spectators (Spectator On Connect)")
Join(ana, 1) Join(juan, 2) Join(bleu, 1) Join(pepe, 2)
Run(6)
check(TeamCount(1) == 2 and TeamCount(2) == 2, "2v2")

Disconnect(pepe)
check(not SSM.SavedPlayers_IsHeld(4) and TeamCount(2) == 1, "nothing is kept before the round starts")
pepe = Connect(4, "Pepe")
Join(pepe, 2)

-- ---------------------------------------------------------------------------------------------
-- A disconnect mid-round on a pub

Gamerules.state = kGameState.Started
bleu.player.className = "JetpackMarine"
bleu.player.pres, bleu.player.score, bleu.player.kills, bleu.player.skill = 50, 10, 3, 2000
local bleuBody = bleu.player
Disconnect(bleu)
check(SSM.SavedPlayers_IsHeld(2), "a team player who disconnects mid-round is kept")
check(bleuBody.name == "[D/C] Bleu" and bleuBody.client.virtual and bleuBody.team == 1,
    "the body stays on its team as [D/C] Bleu, held by a placeholder")
check(SaidToAll("Bleu disconnected. Join the Marines to take their place."), "everyone is told where to join")
check(TeamCount(1) == 2, "the body still counts on its team")

-- What the Join Pool reads for the uneven fill (v1.61a).
local oldest = SSM.SavedPlayers_OldestHeld(1)
check(oldest and oldest.owner == 2 and oldest.name == "[D/C] Bleu" and oldest.class == "JetpackMarine", "OldestHeld: whose body and what it is")
check(SSM.SavedPlayers_OldestHeld(2) == nil, "OldestHeld: none on the other team")
check(SSM.SavedPlayers_HeldCount() == 1, "HeldCount")
check(SSM.SavedPlayers_IsPlaceholder(bleuBody.client) and not SSM.SavedPlayers_IsPlaceholder(ana), "IsPlaceholder: the placeholder, not a person")

-- The slot: the server is full (4 = 3 humans + the body), a spectator may only take the body.
local leo = Connect(5, "Leo")
check(leo.spectator, "Leo starts as a spectator")
check(Join(leo, 2) == false and leo.spectator, "the held slot cannot be used to join the other team")

-- Lockteams on: no takeover by joining.
Locked = true
check(Join(leo, 1) == false and bleuBody.client.virtual, "locked teams: joining is refused, body still held")
Locked = false

-- Taking over by joining (even teams would refuse 3v2, the body is not "one more").
Sent = {}
leo.player.score, leo.player.kills, leo.player.skill = 1, 0, 1500
-- Leo was following Bleu's teammate as a spectator, and the view is still set after the join (v1.81b).
leo.following = { name = "Teammate" }
local ok, now = Join(leo, 1)
check(ok and now == bleuBody and leo.player == bleuBody, "joining the Marines takes over the body")
check(SSM.SavedPlayers_OldestHeld(1) == nil and SSM.SavedPlayers_HeldCount() == 0, "taken over: nothing held any more")
check(bleuBody.className == "JetpackMarine" and bleuBody.pres == 50, "the gear and resources stay with the body")
check(bleuBody.name == "Leo" and bleuBody.score == 1 and bleuBody.skill == 1500, "the name and stats are Leo's")
check(not leo.spectator, "Leo no longer holds a spectator slot")
check(leo.following == nil, "v1.81b: the takeover clears the spectator view (no seeing through a teammate)")
check(not SSM.SavedPlayers_IsHeld(2), "the body is no longer held")
check(TeamCount(1) == 2 and #Players == 4, "no extra player left behind")
check(SaidToAll("Leo took Bleu's place."), "takeover line")

-- Bleu comes back: spectator as usual, then an admin swaps him back in.
bleu = Connect(2, "Bleu")
check(bleu.spectator and bleu.player.team == kSpectatorIndex, "the original lands in spectator once the body was taken")

check(Swap(ana, "Bleu", "Leo") == "Only admins, and commanders for their own team, can use sud_swap.", "no access for players")

Admins[1] = true
Sent = {}
check(Swap(ana, "leo", "bleu") == "Done.", "an admin swaps Bleu back in")
check(bleu.player == bleuBody and bleuBody.name == "Bleu", "Bleu plays his body again")
check(bleuBody.score == 10 and bleuBody.kills == 3 and bleuBody.skill == 2000, "Bleu's own stats are back")
check(leo.player.team == kSpectatorIndex and leo.spectator and leo.player.name == "Leo" and leo.player.score == 1 and leo.player.skill == 1500,
    "Leo is a spectator again with his own stats")
check(not bleu.spectator, "Bleu's spectator slot is released")
check(SaidToAll("Leo and Bleu swapped places."), "swap line")

-- ---------------------------------------------------------------------------------------------
-- Reconnecting while the body is still held

Sent = {}
local juanBody = juan.player
juanBody.className, juanBody.score = "Fade", 7
Disconnect(juan)
check(SSM.SavedPlayers_IsHeld(3), "Juan is kept")
juan = Connect(3, "Juan")
check(juan.player == juanBody and juanBody.name == "Juan" and juanBody.className == "Fade" and juanBody.score == 7,
    "reconnecting goes straight back into the body, with his own stats")
check(not juan.spectator, "Spectator On Connect leaves him alone")
check(not SSM.SavedPlayers_IsHeld(3) and #Players == 5, "no longer held, nothing left behind")
check(SaidToAll("Juan reconnected and is back in the game."), "reconnect line")
Run(6)
local toJuan = 0
for _, line in ipairs(Sent) do if line.client == juan then toJuan = toJuan + 1 end end
check(toJuan == 0, "no 'you start as a spectator' line for him")

-- ---------------------------------------------------------------------------------------------
-- Commanders, and sud_swap on a held body

Admins[1] = nil
local pepeBody = pepe.player
Disconnect(pepe)
check(SSM.SavedPlayers_IsHeld(4), "Pepe is kept")

ana.player.commander = true
check(Swap(ana, "Pepe", "Leo") == "Commanders can only swap a player on their team with a spectator or someone in the ready room.",
    "a Marine commander cannot fill an Alien body")
check(Swap(ana, "Bleu", "Juan") == "One of the two players must be a spectator or in the ready room.",
    "nor swap with the other team")
check(Swap(ana, "Bleu", "Leo") == "Done." and leo.player == bleuBody and bleu.player.team == kSpectatorIndex,
    "a commander swaps a teammate with a spectator")
Swap(ana, "Leo", "Bleu")
ana.player.commander = nil

check(Swap(nil, "Leo", "nobody") == "No player matches \"nobody\".", "unknown name")
check(Swap(nil, "e", "Leo"):find("^\"e\" matches more than one player"), "ambiguous name")
check(Swap(nil, "Leo", "Leo") == "Those are the same player.", "same player")

-- Never two players on teams, admins and the server console included.
local bleuTeamBefore, juanBefore = bleu.player, juan.player
check(Swap(nil, "Bleu", "Juan") == "One of the two players must be a spectator or in the ready room."
    and bleu.player == bleuTeamBefore and juan.player == juanBefore, "two players on teams: refused, nothing moves")
check(Swap(nil, "Bleu", "Pepe") == "One of the two players must be a spectator or in the ready room.",
    "a team player into a held body: refused")
check(Swap(nil, "Leo") == "Usage: sud_swap <player> <player> (a name, part of one, or a Steam ID)", "usage")

Sent = {}
check(Swap(nil, "Leo", "Pepe") == "Done." and leo.player == pepeBody and pepeBody.name == "Leo",
    "the server console puts a spectator into a held body")
check(not SSM.SavedPlayers_IsHeld(4) and SaidToAll("Leo took Pepe's place."), "and says so")

-- ---------------------------------------------------------------------------------------------
-- Scoreboard entries (v1.3c)

local function RowsFor(player)
    local count = 0
    for _, info in ipairs(Infos) do if info.player == player then count = count + 1 end end
    return count
end

-- Entries that show a player who is gone.
local function StaleRows()
    local count = 0
    for _, info in ipairs(Infos) do
        local found = false
        for _, p in ipairs(Players) do if p == info.player then found = true end end
        if not found then count = count + 1 end
    end
    return count
end

local juanBody2 = juan.player
local juanOldInfo = juanBody2.playerInfo
Disconnect(juan)
check(SSM.SavedPlayers_IsHeld(3), "Juan is kept again")
check(RowsFor(juanBody2) == 1 and juanBody2.playerInfo ~= juanOldInfo and juanOldInfo.destroyed,
    "the held body has one scoreboard entry of its own, Juan's old one is gone")
check(StaleRows() == 0, "no entry left for a player who is gone")
juan = Connect(3, "Juan")
check(juan.player == juanBody2 and RowsFor(juanBody2) == 1 and StaleRows() == 0,
    "back in: the body has one entry again, the [D/C] one is gone")

-- ---------------------------------------------------------------------------------------------
-- Dead players (v1.3c)

-- A held body that dies is let go, and the resources are kept for the original.
Disconnect(juan)
check(SSM.SavedPlayers_IsHeld(3), "Juan is kept, alive")
juanBody2.alive, juanBody2.pres = false, 40
Run(1)
check(not SSM.SavedPlayers_IsHeld(3) and Body("[D/C] Juan") == nil, "a held body that dies is let go")
check(Gamerules.clientpres[3][2] == 40, "its resources are kept for Juan")
check(StaleRows() == 0 and TeamCount(2) == 1, "nothing left behind, the slot is free")

-- Dead when disconnecting: not kept, but the pause still happens.
juan = Connect(3, "Juan")
check(juan.spectator, "Juan starts as a spectator now")
Join(juan, 2)
juan.player.alive, juan.player.pres = false, 25
local pausedFor
SSMPause_TriggerDisconnectPause = function(name, team) pausedFor = name .. "/" .. team return false end
Sent = {}
Disconnect(juan)
check(not SSM.SavedPlayers_IsHeld(3) and TeamCount(2) == 1, "a dead player who disconnects is not kept")
check(pausedFor == "Juan/2", "the disconnect pause is still asked for")
check(Gamerules.clientpres[3][2] == 25, "the game keeps their resources")
check(not SaidToAll("Juan disconnected. Join the Aliens to take their place."), "no 'take their place' line")
SSMPause_TriggerDisconnectPause = function() return false end

-- Waiting to respawn (a team spectator): not kept either.
juan = Connect(3, "Juan")
Join(juan, 2)
juan.player.className = "Spectator"
Disconnect(juan)
check(not SSM.SavedPlayers_IsHeld(3), "a player waiting to respawn is not kept")

-- Dies just before someone joins: the joiner just joins, the body is let go.
juan = Connect(3, "Juan")
Join(juan, 2)
local raceBody = juan.player
Disconnect(juan)
check(SSM.SavedPlayers_IsHeld(3), "Juan is kept")
raceBody.alive = false
local mia = Connect(6, "Mia")
local joined, miaPlayer = Join(mia, 2)
check(joined and miaPlayer ~= raceBody and miaPlayer.team == 2 and miaPlayer.name == "Mia",
    "joining a team whose held body just died: a normal join")
check(not SSM.SavedPlayers_IsHeld(3) and Body("[D/C] Juan") == nil and TeamCount(2) == 2, "the dead body is let go")

-- ---------------------------------------------------------------------------------------------
-- Commanders (v1.5)

-- Room for Leo on top of whoever is still around from the tests above.
local savedMaxPlayers = MaxPlayers
MaxPlayers = 16

-- Public game (the pause is not allowed): a commander who disconnects is not kept.
local leo = Connect(7, "Leo")
check(Join(leo, 1), "Leo joins the Marines")
leo.player.commander = true
local before = TeamCount(1)
Disconnect(leo)
check(not SSM.SavedPlayers_IsHeld(7) and Body("[D/C] Leo") == nil, "public game: a commander is not kept")
check(TeamCount(1) == before - 1, "the chair is free: nothing left on the team")

-- Where the game can pause: kept as before.
SSMPause_GetAllowedReason = function() return "password" end
leo = Connect(7, "Leo")
Join(leo, 1)
leo.player.commander = true
Disconnect(leo)
check(SSM.SavedPlayers_IsHeld(7), "passworded game: the commander is kept")
Gamerules:ResetGame()
SSMPause_GetAllowedReason = nil

-- Not a commander: kept in a public game, as before.
leo = Connect(7, "Leo")
Join(leo, 1)
Disconnect(leo)
check(SSM.SavedPlayers_IsHeld(7), "public game: a field player is still kept")
Gamerules:ResetGame()

-- KeepCommandersInPublicGames: kept everywhere.
check(Files["SSM_SavedPlayers.json"] == nil or Files["SSM_SavedPlayers.json"].KeepCommandersInPublicGames ~= true,
    "commanders are not kept in public games by default")
Files["SSM_SavedPlayers.json"] = { Enabled = true, KeepCommandersInPublicGames = true }
LoadServer()
Gamerules.state = kGameState.Started
leo = Connect(7, "Leo")
Join(leo, 1)
leo.player.commander = true
Disconnect(leo)
check(SSM.SavedPlayers_IsHeld(7), "KeepCommandersInPublicGames true: the commander is kept")
Gamerules:ResetGame()
Files["SSM_SavedPlayers.json"] = nil
LoadServer()
Gamerules.state = kGameState.Started
MaxPlayers = savedMaxPlayers

-- ---------------------------------------------------------------------------------------------
-- Nobody on the server (2026-12-05: a 2v0 round that never ended kept two bodies for 21 hours)

local function Logged(text)
    for _, line in ipairs(SUDLog) do if line:find(text, 1, true) then return true end end
    return false
end
local function Humans()
    local list = {}
    for _, p in ipairs(Players) do if p.client and not p.client.virtual then list[#list + 1] = p.client end end
    return list
end
local function EmptyServer()
    for _, client in ipairs(Humans()) do Disconnect(client) end
end

LoadServer()
Gamerules.state = kGameState.Started
Players, Infos = {}, {}
local bleu, rand = Connect(21, "Bleu"), Connect(22, "Rand")
Join(bleu, 1); Join(rand, 2)
local bleuBody = bleu.player
SUDLog = {}
EmptyServer()
check(SSM.SavedPlayers_IsHeld(21) and SSM.SavedPlayers_IsHeld(22) and #Humans() == 0, "both kept, nobody human left")
Run(119)
check(SSM.SavedPlayers_IsHeld(21) and SSM.SavedPlayers_IsHeld(22), "still kept just under 2 minutes")
Run(1.5)
check(not SSM.SavedPlayers_IsHeld(21) and not SSM.SavedPlayers_IsHeld(22), "after 2 minutes with nobody on: both let go")
check(Body("[D/C] Bleu") == nil and Body("[D/C] Rand") == nil and TeamCount(1) == 0 and TeamCount(2) == 0 and StaleRows() == 0, "the bodies and their entries are gone")
check(Logged("let go of Bleu's body (nobody on the server for 2 minutes, Marines)") and Logged("let go of Rand's body"), "logged")

-- Back within the 2 minutes: straight back in, and the wait starts over.
bleu, rand = Connect(21, "Bleu"), Connect(22, "Rand")
Join(bleu, 1); Join(rand, 2)
bleuBody = bleu.player
EmptyServer()
Run(100)
bleu = Connect(21, "Bleu")
check(bleu.player == bleuBody and SSM.SavedPlayers_IsHeld(22), "back in time: into the body, the other still kept")
Run(150)
check(SSM.SavedPlayers_IsHeld(22), "while a human is on, nothing is let go")
Disconnect(bleu)
Run(119)
check(SSM.SavedPlayers_IsHeld(21) and SSM.SavedPlayers_IsHeld(22), "the 2 minutes start over when the last one leaves")
Run(1.5)
check(not SSM.SavedPlayers_IsHeld(21) and not SSM.SavedPlayers_IsHeld(22), "then both are let go")

-- Someone only watching counts as someone on the server.
rand = Connect(22, "Rand")
Join(rand, 2)
local watcher = Connect(23, "Watcher")
Disconnect(rand)
Run(300)
check(SSM.SavedPlayers_IsHeld(22) and watcher.player.team ~= 1, "a spectator on the server: kept")
Disconnect(watcher)
Run(121)
check(not SSM.SavedPlayers_IsHeld(22), "gone once the spectator leaves too")
Gamerules:ResetGame()
Gamerules.state = kGameState.Started

-- ---------------------------------------------------------------------------------------------
-- Round reset

local anaBody = ana.player
Disconnect(ana)
check(SSM.SavedPlayers_IsHeld(1), "Ana is kept")
Gamerules:ResetGame()
check(not SSM.SavedPlayers_IsHeld(1) and Body("[D/C] Ana") == nil, "a round reset removes held bodies")
check(StaleRows() == 0, "and their scoreboard entries")

-- ---------------------------------------------------------------------------------------------
-- !afkq (v1.8)

Files["SSM_SavedPlayers.json"] = nil
LoadServer()
Players, Infos, Sent, SUDLog = {}, {}, {}, {}
Run(1)
local mia, tom, eva, kai = Connect(31, "Mia"), Connect(32, "Tom"), Connect(33, "Eva"), Connect(34, "Kai")
Join(mia, 1) Join(tom, 2) Join(eva, 1) Join(kai, 2)

check(Chat(mia, "!afkq") and ToldLast(mia) == "!afkq only works during a round." and mia.player.team == 1,
    "before the round: refused, typed line taken out of chat")

Gamerules.state = kGameState.Started
local miaBody = mia.player
miaBody.className = "JetpackMarine"
miaBody.pres, miaBody.score, miaBody.kills, miaBody.skill = 40, 7, 2, 1500
Chat(mia, "!afkq")
check(SSM.SavedPlayers_IsHeld(31) and miaBody.name == "[AFK] Mia" and miaBody.client.virtual and miaBody.team == 1,
    "the body stays on its team as [AFK] Mia, held by a placeholder")
check(miaBody.pres == 40 and miaBody.className == "JetpackMarine", "gear and resources stay with the body")
check(mia.player ~= miaBody and mia.player.team == kSpectatorIndex and mia.player.name == "Mia" and mia.spectator,
    "Mia spectates under her own name (v1.82: not the ready room)")
check(mia.player.score == 7 and mia.player.kills == 2 and mia.player.skill == 1500, "her stats go with her")
check(Gamerules.clientpres[31] == nil or (Gamerules.clientpres[31][1] or 0) == 0, "no resources saved for her twice")
check(RowsFor(mia.player) == 1 and RowsFor(miaBody) == 1 and StaleRows() == 0, "one scoreboard entry each")
check(SaidToAll("Mia went AFK. Join the Marines to take their place."), "everyone is told where to join")
check(ToldLast(mia) == "You are AFK. Your body stays in the game for someone to take over. Type !afkq again to get back in.",
    "Mia is told how to come back")
check(Logged("Mia went AFK (JetpackMarine, Marines)"), "logged")
check(SSM.SavedPlayers_OldestHeld(1).name == "[AFK] Mia", "the SUD Queue names it as shown")

-- Back with !afkq, past the lock.
Locked = true
Chat(mia, "!afkq")
check(mia.player == miaBody and miaBody.name == "Mia" and not SSM.SavedPlayers_IsHeld(31), "!afkq again: back in her body")
check(miaBody.score == 7 and miaBody.pres == 40, "same stats and resources")
check(RowsFor(miaBody) == 1 and StaleRows() == 0 and TeamCount(1) == 2, "one entry, no extra player on the team")
check(SaidToAll("Mia is back in the game."), "everyone is told")
Locked = false

-- Back by joining the team: her own body, not the one held longer.
Disconnect(eva)
check(SSM.SavedPlayers_IsHeld(33), "Eva's body held first")
Chat(mia, "!afkq")
Join(mia, 1)
check(mia.player == miaBody and SSM.SavedPlayers_IsHeld(33) and not SSM.SavedPlayers_IsHeld(31),
    "joining her team through the door: her own body, Eva's still held")
check(SaidToAll("Mia is back in the game."), "told as back, not as a takeover")
eva = Connect(33, "Eva")

-- Someone else takes it over; then Mia is told it is gone.
Chat(mia, "!afkq")
local ben = Connect(35, "Ben")
MaxPlayers = 8
Join(ben, 1)
check(ben.player == miaBody and miaBody.name == "Ben" and not SSM.SavedPlayers_IsHeld(31), "a joiner takes the AFK body over")
check(SaidToAll("Ben took Mia's place."), "said as a takeover")
Chat(mia, "!afkq")
check(ToldLast(mia) == "Your body was taken over or is gone. Join a team as usual." and mia.player.team == kSpectatorIndex,
    "Mia's !afkq then says it is gone")

-- sud_swap finds it by the name shown.
local tomBody = tom.player
Chat(tom, "!afkq")
check(Swap(nil, "[AFK] Tom", "Mia") == "Done." and mia.player == tomBody and tomBody.name == "Mia",
    "sud_swap finds [AFK] Tom by the name shown")

-- Refusals.
Chat(kai, "!afkq") -- Kai goes AFK
Chat(kai, "!afkq") -- and back
local kaiBody = kai.player
kaiBody.commander = true
Chat(kai, "!afkq")
check(kai.player == kaiBody and not SSM.SavedPlayers_IsHeld(34) and ToldLast(kai) == "Leave the command chair or hive first, then type !afkq.",
    "a commander is refused")
kaiBody.commander = false

local watcher2 = Connect(36, "Watch")
Chat(watcher2, "!afkq")
check(ToldLast(watcher2) == "Only players on Marines or Aliens can go AFK.", "a spectator who never went AFK is refused")

-- Dead: just spectator (v1.82; the ready room before).
kaiBody.alive = false
kaiBody.pres = 25
Chat(kai, "!afkq")
check(kai.player.team == kSpectatorIndex and not SSM.SavedPlayers_IsHeld(34), "dead: moved to spectator, nothing held")
check(ToldLast(kai) == "You were dead, so you are just spectating. The game keeps your resources for when you rejoin your team.",
    "and told so")
Chat(kai, "!afkq")
check(ToldLast(kai) == "Only players on Marines or Aliens can go AFK.", "nothing to go back to")

-- Played on the other team while the AFK body is held: not kept twice.
Join(kai, 2)
local evaBody = eva.player
Chat(eva, "!afkq")
Join(eva, 2)
check(eva.player.team == 2 and SSM.SavedPlayers_IsHeld(33), "Eva plays on the other team, her body still held")
Chat(eva, "!afkq")
check(ToldLast(eva) == "A body of yours is already held on the other team. Only one at a time.", "!afkq there is refused")
Disconnect(eva)
check(Logged("not kept Eva (a body of theirs is already held, Aliens)") and evaBody.name == "[AFK] Eva",
    "her disconnect is not kept; the first body stays")

-- Disconnecting while AFK, then reconnecting: straight back in.
eva = Connect(33, "Eva")
check(eva.player == evaBody and evaBody.name == "Eva", "reconnecting after AFK: back in the body")

-- Spanish, the round reset, and the switch.
SSM.SetLanguage(eva, "es")
Chat(eva, "!afkq")
check(ToldLast(eva) == "Estado: AFK. El cuerpo queda en la partida para que otro tome el lugar. Escribir !afkq de nuevo para volver.", "Spanish")
Gamerules:ResetGame()
check(not SSM.SavedPlayers_IsHeld(33) and Body("[AFK] Eva") == nil, "a round reset removes AFK bodies")
Chat(eva, "!afkq")
check(ToldLast(eva) == "Estado: AFK. El cuerpo queda en la partida para que otro tome el lugar. Escribir !afkq de nuevo para volver."
    or ToldLast(eva) == "Solo los jugadores de Marines o Aliens pueden ponerse AFK.", "after the reset nothing is remembered as gone")

Files["SSM_SavedPlayers.json"] = { Enabled = true, AfkEnabled = false }
LoadServer()
Run(1)
Gamerules.state = kGameState.Started
Chat(kai, "!afkq")
check(ToldLast(kai) == "!afkq is off on this server." and not SSM.SavedPlayers_IsHeld(34), "AfkEnabled false: off")
local helped = false
for _, line in ipairs(SSM_GetCommandLines("en")) do if line:find("!afkq", 1, true) then helped = true end end
check(helped, "!afkq is listed in !help")

-- v1.82: the ready room key (F4) on a team during a round does what !afkq does. The game's handler
-- is private; this stand-in has its shape (a tail call from ReadyRoom, called by the command
-- handler) and its file name, which is what the mod looks for on the call stack.
local PressReadyRoomKey = load([[
local function ReadyRoom(player)
    return GetGamerules():JoinTeam(player, kTeamReadyRoom)
end
local function OnCommandReadyRoom(client)
    ReadyRoom(client.player)
end
return OnCommandReadyRoom
]], "@lua/NS2ConsoleCommands_Server.lua")()

Files["SSM_SavedPlayers.json"] = nil
LoadServer()
Players, Infos, Sent, SUDLog = {}, {}, {}, {}
Run(1)
local zoe, max, liv = Connect(41, "Zoe"), Connect(42, "Max"), Connect(43, "Liv")
Join(zoe, 1) Join(max, 2) Join(liv, 1)
PressReadyRoomKey(zoe)
check(zoe.player.team == kTeamReadyRoom and not SSM.SavedPlayers_IsHeld(41), "F4 before the round: the ready room as usual")
Join(zoe, 1)
Gamerules.state = kGameState.Started
local zoeBody = zoe.player
PressReadyRoomKey(zoe)
check(SSM.SavedPlayers_IsHeld(41) and zoeBody.name == "[AFK] Zoe" and zoeBody.team == 1, "F4 in a round: the body is held as [AFK] Zoe")
check(zoe.player.team == kSpectatorIndex and zoe.spectator, "and Zoe spectates")
check(ToldLast(zoe) == "You left your team with the ready room key, so you are AFK: your body stays in the game for someone to take over. Type !afkq to get back in.",
    "she is told why and how to come back")
check(SaidToAll("Zoe went AFK. Join the Marines to take their place."), "everyone is told, as with !afkq")
check(SSM.SavedPlayers_LeftByKey(zoe), "the SUD Queue's F4 hook is told not to queue her")
Run(1)
check(not SSM.SavedPlayers_LeftByKey(zoe), "only for that key press")
Chat(zoe, "!afkq")
check(zoe.player == zoeBody and not SSM.SavedPlayers_IsHeld(41), "!afkq puts her back")

Gamerules:JoinTeam(max.player, kTeamReadyRoom)
check(max.player.team == kTeamReadyRoom and not SSM.SavedPlayers_IsHeld(42), "other unforced ready room moves (round end, sv_rrall) are left alone")
Join(max, 2)
max.player.alive = false
PressReadyRoomKey(max)
check(max.player.team == kSpectatorIndex and not SSM.SavedPlayers_IsHeld(42), "F4 while dead: spectator, nothing held")
Join(max, 2)
max.player.commander = true
PressReadyRoomKey(max)
check(max.player.team == kSpectatorIndex and not SSM.SavedPlayers_IsHeld(42), "F4 from the chair: spectator, nothing held")

Files["SSM_SavedPlayers.json"] = { Enabled = true, AfkEnabled = false }
LoadServer()
Gamerules.state = kGameState.Started
Join(max, 2)
PressReadyRoomKey(max)
check(max.player.team == kTeamReadyRoom and not SSM.SavedPlayers_IsHeld(42), "AfkEnabled false: F4 as usual")

-- ---------------------------------------------------------------------------------------------
-- No free infantry portal from our extra players (2026-12-11: a kept marine disconnect on a full
-- 8v8 counted 9 marines for a moment and the game gave Marines a second IP)

Files["SSM_SavedPlayers.json"] = nil
LoadServer()
Players, Infos, Sent, SUDLog = {}, {}, {}, {}
MaxPlayers = 40
Locked = false
Run(1)
local marines, aliens = {}, {}
for i = 1, 8 do
    marines[i] = Connect(500 + i, "M" .. i) Join(marines[i], 1)
    aliens[i] = Connect(600 + i, "A" .. i) Join(aliens[i], 2)
end
check(TeamCount(1) == 8 and TeamCount(2) == 8 and FreeIPs == 0, "8v8 set up, no free IP")
Gamerules.state = kGameState.Started
-- Each step on its own: the IP count goes back to where an 8-player team has it.
local function FreshIPs() MarineTeamObject.spawned, FreeIPs = 1, 0 end

FreshIPs()
Disconnect(marines[1])
check(SSM.SavedPlayers_IsHeld(501) and TeamCount(1) == 8, "a marine's disconnect is kept, 8 on Marines")
check(FreeIPs == 0, "the disconnect's stand-in gives no free IP")

local sub = Connect(700, "Sub")
FreshIPs()
Join(sub, 1)
check(not SSM.SavedPlayers_IsHeld(501) and sub.player.team == 1 and TeamCount(1) == 8, "a joiner takes the body over")
check(FreeIPs == 0, "the joiner's throwaway player gives no free IP")

FreshIPs()
Chat(marines[2], "!afkq")
check(SSM.SavedPlayers_IsHeld(502) and TeamCount(1) == 8, "!afkq holds the body")
check(FreeIPs == 0, "the !afkq stand-in gives no free IP")
FreshIPs()
Chat(marines[2], "!afkq")
check(not SSM.SavedPlayers_IsHeld(502) and marines[2].player.team == 1 and TeamCount(1) == 8, "!afkq again: back in")
check(FreeIPs == 0, "going back in gives no free IP")

local ninth = Connect(701, "Ninth")
FreshIPs()
Join(ninth, 1)
check(TeamCount(1) == 9 and FreeIPs == 1, "a real 9th marine still gets the game's free IP")

-- Switched off.
Files["SSM_SavedPlayers.json"] = { Enabled = false }
LoadServer()
Gamerules.state = kGameState.Started
Players = {}
local x = Connect(9, "X")
Join(x, 1)
Disconnect(x)
check(not SSM.SavedPlayers_IsHeld(9), "Enabled false: nobody is kept")

print(string.format("%d passed, %d failed", passes, failures))
os.exit(failures == 0 and 0 or 1)
