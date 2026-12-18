-- Logic test for Join Pool, run outside the game against the real mod files:
--   lua test/joinpool.lua        (from the repo root)
--
-- Stubs only the engine, vanilla and Shine globals the files touch. Proves who gets offered, the
-- gap maths, !readyq, the Lockteams lift, expiry and the commands; it says nothing about a real
-- server (spawning, the scoreboard, the taskbar flash).

local kSharedFiles = { "source/lua/SSM/Messages.lua", "source/lua/SSM/Strings.lua", "source/lua/SSM/Commands.lua" }
local kServerFile = "source/lua/SSM/JoinPool/Server.lua"
-- v1.9: SSM's own lock. With the Lockteams V2 stand-in below enabled it stands down and drives
-- that one, so the older checks read as before.
local kTeamLockFile = "source/lua/SSM/TeamLock/Server.lua"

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

kTeamReadyRoom, kTeam1Index, kTeam2Index, kSpectatorIndex = 0, 1, 2, 3

local Files, Now, Hooks, Notified, Net, Joins = {}, 0, {}, {}, {}, {}
local Players = {}
local MaxPlayers, Reserved = 16, 0
local Started = true
local ChatHook
local LockDuringJoin = {}

function LoadConfigFile(name) return Files[name] and deepcopy(Files[name]) or nil end
function SaveConfigFile(name, data) Files[name] = deepcopy(data) end

Shared = {
    GetTime = function() return Now end,
    GetSystemTime = function() return 1000000 + math.floor(Now) end,
    Message = function(t) if DEBUG then print(t) end end
}

local function OnTeam(team)
    local list = {}
    for _, p in ipairs(Players) do if p.team == team then list[#list + 1] = p end end
    return list
end

Server = {
    GetOwner = function(player) return player.client end,
    ForAllPlayers = function(fn) for _, p in ipairs(Players) do fn(p) end end,
    SendNetworkMessage = function(a, b, c)
        if type(a) == "string" then Net[#Net + 1] = { name = a, data = b } else Net[#Net + 1] = { client = a, name = b, data = c } end
    end,
    GetMaxPlayers = function() return MaxPlayers end,
    GetNumClientsTotal = function() return #Players end,
    GetNumSpectators = function() return #OnTeam(kSpectatorIndex) end,
    GetReservedSlotLimit = function() return Reserved end
}
function GetHasReservedSlotAccess() return false end
function ServerAdminPrint() end

Event = { Hook = function(name, fn)
    local previous = Hooks[name]
    Hooks[name] = previous and function(...) previous(...) return fn(...) end or fn
end }
function Class_ReplaceMethod(className, methodName, method)
    local original = _G[className][methodName]
    _G[className][methodName] = method
    return original
end

local LockTeams = { Enabled = true, TeamLock = true }
local AFKResets = {}
local Admins = {}
ShineUsers = {}
Shine = {
    NotifyDualColour = function(_, client, r, g, b, prefix, _, _, _, text)
        Notified[#Notified + 1] = { client = client, text = text, green = (r == 0 and g == 255 and b == 0) }
    end,
    Hook = { Add = function(name, id, fn) if name == "PlayerSay" then ChatHook = fn end end },
    HasAccess = function(_, client, access) return Admins[client] and access == "sud_joinpool" end,
    GetUserData = function(_, client) return ShineUsers[client] end,
    Plugins = {
        lockteamsv2 = LockTeams,
        afkkick = { Enabled = true, ResetAFKTime = function(_, client) AFKResets[client] = (AFKResets[client] or 0) + 1 end }
    }
}

local nextId = 0
local function NewPlayer(name, team, skill, offset, options)
    options = options or {}
    nextId = nextId + 1
    local client = {
        id = nextId, steamId = 1000 + nextId, virtual = options.virtual == true,
        GetIsVirtual = function(self) return self.virtual end,
        GetUserId = function(self) return self.steamId end,
        GetId = function(self) return self.id end,
        GetIsSpectator = function(self) return self.player.team == kSpectatorIndex end,
        GetControllingPlayer = function(self) return self.player end
    }
    local player = {
        name = name, team = team, client = client, skill = skill, offset = offset or 0,
        commander = options.commander == true, commSkill = options.commSkill or 0, commOffset = options.commOffset or 0,
        GetName = function(self) return self.name end,
        GetTeamNumber = function(self) return self.team end,
        GetPlayerSkill = function(self) return self.skill end,
        GetPlayerSkillOffset = function(self) return self.offset end,
        isa = function(self, class) return class == "Commander" and self.commander end,
        GetCommanderTeamSkill = function(self)
            local s = self.commSkill > 0 and self.commSkill or self.skill
            return self.team == kTeam1Index and s + self.commOffset or s - self.commOffset
        end
    }
    client.player = player
    Players[#Players + 1] = player
    return player
end

local Gamerules = {
    GetGameStarted = function() return Started end,
    GetTeam = function(_, number)
        return { ForEachPlayer = function(_, fn) for _, p in ipairs(OnTeam(number)) do fn(p) end end }
    end,
    -- Through NS2Gamerules, so the mod's JoinTeam wrap (F4) sees every move, as in the game.
    JoinTeam = function(self, ...) return NS2Gamerules.JoinTeam(self, ...) end
}
local function BaseJoinTeam(self, player, team, force)
    Joins[#Joins + 1] = { name = player.name, team = team, force = force }
    LockDuringJoin[#LockDuringJoin + 1] = LockTeams.TeamLock
    if self.failJoinTeam == team then return false end
    player.team = team
    return true, player
end
function GetGamerules() return Gamerules end
NS2Gamerules = { ResetGame = function() end, JoinTeam = BaseJoinTeam }

local function Say(player, text)
    return ChatHook(player.client, { message = text })
end

local function Run(seconds)
    local stop = Now + seconds
    repeat
        Now = Now + 0.5
        Hooks.UpdateServer()
    until Now >= stop
end

-- Most tests switch the round-start wait off (OfferDelaySeconds 0) so pairs are offered at once;
-- Reset(true) keeps the defaults, wait included.
local function Reset(defaults, config)
    Files, Now, Hooks, Notified, Net, Joins, Players, LockDuringJoin, AFKResets, Admins = {}, 0, {}, {}, {}, {}, {}, {}, {}, {}
    if not defaults then
        Files["SSM_JoinPool.json"] = { OfferDelaySeconds = 0 }
    end
    if config then
        Files["SSM_JoinPool.json"] = config
    end
    -- The gap tests were written for a limit of 75 (the default until v1.7b): pinned unless a test
    -- keeps the defaults or sets its own.
    local file = Files["SSM_JoinPool.json"]
    if file and file.MaxDifference == nil then
        file.MaxDifference = 75
    end
    -- Likewise the v1.81a timeout (the pick joining without an !okq): off unless a test sets it.
    if file and file.UnevenAutoSeconds == nil then
        file.UnevenAutoSeconds = 0
    end
    -- The fill tests were written for a 20 s wait with no "All specs are ready" pause (v1.82 made
    -- them 25 s and 2 s): pinned unless a test sets its own.
    if file and file.UnevenSearchSeconds == nil then
        file.UnevenSearchSeconds = 20
    end
    if file and file.UnevenAllReadySeconds == nil then
        file.UnevenAllReadySeconds = 0
    end
    nextId, MaxPlayers, Reserved, Started = 0, 16, 0, true
    LockTeams.TeamLock = true
    Gamerules.failJoinTeam = nil
    Gamerules.playerRanking = nil
    SSM = nil
    NS2Gamerules.JoinTeam = BaseJoinTeam
    for _, file in ipairs(kSharedFiles) do dofile(file) end
    dofile(kServerFile); dofile(kTeamLockFile)
    Hooks.UpdateServer()   -- installs the chat hook
end

local function TextsTo(player)
    local out = {}
    for _, n in ipairs(Notified) do if n.client == player.client then out[#out + 1] = n.text end end
    return out
end
local function Has(player, pattern)
    for _, text in ipairs(TextsTo(player)) do if text:find(pattern, 1, true) then return true end end
    return false
end

-- 6v6, every fielder 1000 (no offset). marinesBonus moves the marine average.
local function Teams(size, marineSkill, alienSkill)
    local m, a = {}, {}
    for i = 1, size do m[i] = NewPlayer("M" .. i, kTeam1Index, marineSkill or 1000) end
    for i = 1, size do a[i] = NewPlayer("A" .. i, kTeam2Index, alienSkill or 1000) end
    return m, a
end

-- ---------------------------------------------------------------------------------------------
-- Tests

-- Config file written with the defaults.
Reset(true)
check(Files["SSM_JoinPool.json"] and Files["SSM_JoinPool.json"].MaxDifference == 95, "config written with MaxDifference 95 (v1.7b)")
check(Files["SSM_JoinPool.json"].ReadySeconds == 30, "config ReadySeconds 30")
Reset(true, { MaxDifference = 75 })
check(Files["SSM_JoinPool.json"].MaxDifference == 75 and Files["SSM_JoinPool.json"].ReadySeconds == 30,
    "a server's own 75 is kept, missing keys filled in")

-- Not live: refused.
Reset(); Started = false
local m, a = Teams(6)
local s1 = NewPlayer("Spec1", kSpectatorIndex, 1000)
check(Say(s1, "!joinq") == "", "command swallowed")
check(Has(s1, "live round"), "not live: told so")
check(#SSM.JoinPool_GetPool() == 0, "not live: not added")

-- On a team: refused.
Reset(); m, a = Teams(6)
Say(m[1], "!joinq")
check(Has(m[1], "already on a team"), "team player refused")

-- A basic pair at 6v6, even teams.
Reset(); m, a = Teams(6)
local p1 = NewPlayer("Pepito", kSpectatorIndex, 1100)
local p2 = NewPlayer("Juancito", kTeamReadyRoom, 1100)
local other = NewPlayer("Watcher", kSpectatorIndex, 5000)
Say(p1, "!joinq")
check(Has(p1, "SUD Queue (1 waiting)"), "joinq reply with count")
Run(1.5)
check(SSM.JoinPool_GetProposal() == nil, "one player: no offer")
Say(p2, "!joinq")
Run(1.5)
local prop = SSM.JoinPool_GetProposal()
check(prop ~= nil, "two players at 6v6: offered")
check(Has(other, "are the best suitable joiners"), "public line to others")
check(not Has(p1, "best suitable joiners") and not Has(p2, "best suitable joiners"), "public line not to the pair")
check(Has(p1, "Type !readyq within 30 seconds") and Has(p2, "Type !readyq within 30 seconds"), "private line to both")
local flashes = 0
for _, n in ipairs(Net) do if n.name == "SSM_JoinPoolAttention" then flashes = flashes + 1 end end
check(flashes == 2, "taskbar flash sent to both")
local function LastQueue()
    local last
    for _, n in ipairs(Net) do if n.name == "SSM_JoinPoolQueue" then last = n.data.clients end end
    return last
end
check(LastQueue() == "," .. math.min(p1.client.id, p2.client.id) .. "u," .. math.max(p1.client.id, p2.client.id) .. "u,",
    "scoreboard list has both, marked unready while the pair is offered (v1.81b)")

Say(p1, "!readyq")
check(Has(p1, "Waiting for"), "first ready waits")
Run(0.5)
check(LastQueue():find("," .. p1.client.id .. "r,", 1, true) and LastQueue():find("," .. p2.client.id .. "u,", 1, true), "v1.81b: the ready one marked ready at once")
check(#Joins == 0, "nobody moved after one ready")
Say(p2, "!readyq")
check(#Joins == 2, "both moved after both ready")
check(Joins[1].name == "Juancito", "ready-room player placed before the spectator")
check(Joins[1].force == nil and Joins[2].force == nil, "joins are not forced (normal respawn)")
check(LockDuringJoin[1] == false and LockDuringJoin[2] == false, "lockteams lifted during the joins")
check(LockTeams.TeamLock == true, "lockteams lock restored")
check(#OnTeam(kTeam1Index) == 7 and #OnTeam(kTeam2Index) == 7, "now 7v7")
check(#SSM.JoinPool_GetPool() == 0, "pool empty after placing")
check(Has(other, "joined Marines and"), "done line to everyone")

-- The lock required: teams not locked, or no lock at all, and !joinq is refused.
Reset(); m, a = Teams(6)
LockTeams.TeamLock = false
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq")
check(Has(p1, "teams are not locked") and #SSM.JoinPool_GetPool() == 0, "teams open: refused")
-- v1.9: without Lockteams V2, SSM's own lock decides.
Shine.Plugins.lockteamsv2 = nil
Notified = {}
Say(p1, "!joinq")
check(Has(p1, "teams are not locked") and #SSM.JoinPool_GetPool() == 0, "own lock, open: refused (v1.9)")
LockTeams.Enabled = false
Shine.Plugins.lockteamsv2 = LockTeams
Say(p1, "!joinq")
check(#SSM.JoinPool_GetPool() == 0, "Lockteams V2 disabled, own lock open: refused")
SSM.TeamLock_Lock(true)
Say(p1, "!joinq")
check(#SSM.JoinPool_GetPool() == 1, "own lock locked: taken (v1.9)")
Say(p1, "!exitq")
LockTeams.Enabled = true
Files["SSM_TeamLock.json"] = { Enabled = false }
Shine.Plugins.lockteamsv2 = nil
dofile(kTeamLockFile)
Notified = {}
Say(p1, "!joinq")
check(Has(p1, "needs the team lock") and #SSM.JoinPool_GetPool() == 0, "no lock on the server: refused")
Files["SSM_TeamLock.json"] = nil
Shine.Plugins.lockteamsv2 = LockTeams

-- Unlocked mid-round (v1.9: "lockteams off = sud queue is totally off"): everyone taken out and
-- told once, the pending pair cancelled; locked again, it starts empty and runs.
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1000); p2 = NewPlayer("P2", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
check(SSM.JoinPool_GetProposal() ~= nil, "locked: offered")
LockTeams.TeamLock = false
Run(1.5)
check(SSM.JoinPool_GetProposal() == nil, "unlocked: pending pair cancelled")
check(#SSM.JoinPool_GetPool() == 0, "unlocked: everyone taken out (v1.9)")
check(Has(p1, "The teams were unlocked, so the SUD Queue is off and you are no longer in it.")
    and Has(p2, "the SUD Queue is off"), "unlocked: members told")
Run(5)
local offLines = 0
for _, text in ipairs(TextsTo(p1)) do if text:find("SUD Queue is off", 1, true) then offLines = offLines + 1 end end
check(offLines == 1 and SSM.JoinPool_GetProposal() == nil, "unlocked: told once, nobody offered")
Say(p1, "!readyq")
check(#Joins == 0, "unlocked: !readyq does nothing")
LockTeams.TeamLock = true
Run(1.5)
check(#SSM.JoinPool_GetPool() == 0 and SSM.JoinPool_GetProposal() == nil, "locked again: starts empty")
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
check(SSM.JoinPool_GetProposal() ~= nil, "locked again: !joinq works and they are offered")
Reset(); m, a = Teams(6)
LockTeams.TeamLock = false; Run(1.5); LockTeams.TeamLock = true; Run(1.5)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
check(not Has(p1, "SUD Queue is off"), "unlocked with nobody queued: nothing said")

-- Orientation and gap maths: marines average 1050, aliens 1000 (gap +50). Joiners 1400 and 600.
-- Strong one to aliens: (6*1050+600)/7 - (6*1000+1400)/7 = 6900/7 - 7400/7 = -71.4 (allowed).
-- Other way: (6*1050+1400)/7 - (6*1000+600)/7 = 7700/7 - 6600/7 = +157 (not).
Reset(); m, a = Teams(6, 1050, 1000)
p1 = NewPlayer("Strong", kSpectatorIndex, 1400); p2 = NewPlayer("Weak", kSpectatorIndex, 600)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
prop = SSM.JoinPool_GetProposal()
check(prop and prop.alienName == "Strong" and prop.marineName == "Weak", "picks the orientation with the smaller gap")
check(prop and math.abs(prop.after - (-500 / 7)) < 1e-6, "gap after computed from team sums")
check(prop and math.abs(prop.before - 50) < 1e-6, "gap before")
check(Has(m[1], "+50 Marines") and Has(m[1], "+71 Aliens"), "gap shown as +N Team")

-- Side skills: offsets used per team. Joiner X: skill 1000, offset +200 (marine 1200, alien 800).
Reset(); m, a = Teams(6)
local x = NewPlayer("X", kSpectatorIndex, 1000, 200); local y = NewPlayer("Y", kSpectatorIndex, 1000, 0)
Say(x, "!joinq"); Say(y, "!joinq"); Run(1.5)
prop = SSM.JoinPool_GetProposal()
-- X marine + Y alien: (6000+1200)/7 - (6000+1000)/7 = +28.6; Y marine + X alien: (7000)/7 - (6800)/7 = +28.6.
check(prop and math.abs(math.abs(prop.after) - 200 / 7) < 1e-6, "side offsets applied")

-- Over the limit: not offered.
Reset(); m, a = Teams(6)
p1 = NewPlayer("Huge", kSpectatorIndex, 2000); p2 = NewPlayer("Tiny", kSpectatorIndex, 0)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
-- Best: (6000+0)/7 - (6000+2000)/7 = -285: over 75.
check(SSM.JoinPool_GetProposal() == nil, "pair over the limit not offered")

-- Already over the limit: a pair that brings it closer is allowed.
Reset(); m, a = Teams(6, 1200, 1000)   -- gap +200
p1 = NewPlayer("A", kSpectatorIndex, 2000); p2 = NewPlayer("B", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
-- B marine, A alien: (7200+1000)/7 - (6000+2000)/7 = 8200/7 - 8000/7 = +28.6
prop = SSM.JoinPool_GetProposal()
check(prop and math.abs(prop.after - 200 / 7) < 1e-6, "far-apart game: closing pair offered")
Reset(); m, a = Teams(6, 1300, 1000)   -- gap +300
p1 = NewPlayer("A", kSpectatorIndex, 1000); p2 = NewPlayer("B", kSpectatorIndex, 1500)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
-- Best: A marine, B alien: (7800+1000)/7 - (6000+1500)/7 = 8800/7 - 7500/7 = 185.7 < 300 -> allowed.
prop = SSM.JoinPool_GetProposal()
check(prop and math.abs(prop.after - 1300 / 7) < 1e-6, "far-apart game: any improvement allowed even if still over 75")

-- Best pair out of three.
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1500); p2 = NewPlayer("P2", kSpectatorIndex, 1010); local p3 = NewPlayer("P3", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Say(p2, "!joinq"); Say(p3, "!joinq"); Run(1.5)
prop = SSM.JoinPool_GetProposal()
check(prop and ((prop.marineName == "P2" and prop.alienName == "P3") or (prop.marineName == "P3" and prop.alienName == "P2")), "picks the pair with the smallest gap")

-- Commanders count at commander skill.
Reset(); m, a = Teams(6)
m[1].commander = true; m[1].commSkill = 400   -- marines: (5*1000 + 400)/6 = 900, gap -100
p1 = NewPlayer("P1", kSpectatorIndex, 1000); p2 = NewPlayer("P2", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
prop = SSM.JoinPool_GetProposal()
check(prop and math.abs(prop.before - (-100)) < 1e-6, "commander counted at commander skill")

-- The nominated commander out of the chair still counts at commander skill (v1.7a).
local function NominatedCase(nominate)
    Reset(); m, a = Teams(6)
    a[1].skill = 1600; a[1].commSkill = 400   -- out of the hive: no Commander class
    Gamerules.playerRanking = { nominatedCommander = {} }
    nominate(a[1])
    p1 = NewPlayer("P1", kSpectatorIndex, 1000); p2 = NewPlayer("P2", kSpectatorIndex, 1000)
    Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
    return SSM.JoinPool_GetProposal()
end
-- Aliens: as commander (5*1000 + 400)/6 = 900, gap +100; as fielder (5*1000 + 1600)/6 = 1100, gap -100.
prop = NominatedCase(function(p) Gamerules.playerRanking.nominatedCommander[kTeam2Index] = p.client end)
check(prop and math.abs(prop.before - 100) < 1e-6, "nominated commander out of the hive: commander skill (v1.7a)")
prop = NominatedCase(function(p)
    Gamerules.playerRanking.nominatedCommander[kTeam2Index] = { GetUserId = function() return p.client.steamId end }
end)
check(prop and math.abs(prop.before - 100) < 1e-6, "nominated commander matched by NS2 ID")
prop = NominatedCase(function(p) Gamerules.playerRanking.nominatedCommander[kTeam1Index] = p.client end)
check(prop and math.abs(prop.before - (-100)) < 1e-6, "nominated for the other team: field skill")
prop = NominatedCase(function() end)
check(prop and math.abs(prop.before - (-100)) < 1e-6, "no nominated commander, nobody in the chair: field skill")
prop = NominatedCase(function() Gamerules.playerRanking = nil end)
check(prop and math.abs(prop.before - (-100)) < 1e-6, "no playerRanking (older build): chair only")
prop = NominatedCase(function(p) Gamerules.playerRanking.nominatedCommander[kTeam2Index] = { GetUserId = function() error("gone") end } end)
check(prop and math.abs(prop.before - (-100)) < 1e-6, "a broken nominee entry: field skill, no error")

-- Over the limit: a pair may close the gap but not tip it past the limit the other way (v1.7a).
Reset(); m, a = Teams(6, 1000, 1300)   -- gap -300
p1 = NewPlayer("Big", kSpectatorIndex, 3000); p2 = NewPlayer("Small", kSpectatorIndex, 150)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
-- Big marine, Small alien: (9000 - 7950)/7 = +150 (other side, past 75); the other way -664.
check(SSM.JoinPool_GetProposal() == nil, "far-apart game: a pair tipping it past the limit the other way is refused")
Reset(); m, a = Teams(6, 1000, 1300)
p1 = NewPlayer("Big", kSpectatorIndex, 2300); p2 = NewPlayer("Small", kSpectatorIndex, 150)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
-- (8300 - 7950)/7 = +50: past zero but within the limit.
prop = SSM.JoinPool_GetProposal()
check(prop and math.abs(prop.after - 50) < 1e-6, "far-apart game: tipping to the other side within the limit is allowed")

-- Team sizes: 1v1 to 7v7 run (v1.82; 6 and 7 only before), 8v8 does not, uneven does not.
for _, case in ipairs({ { 7, 7, true }, { 8, 8, false }, { 5, 5, true }, { 4, 4, true }, { 1, 1, true } }) do
    Reset(); Teams(case[1])
    p1 = NewPlayer("P1", kTeamReadyRoom, 1000); p2 = NewPlayer("P2", kTeamReadyRoom, 1000)
    Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
    check((SSM.JoinPool_GetProposal() ~= nil) == case[3], case[1] .. "v" .. case[2] .. (case[3] and " offered" or " not offered"))
end
Reset(); m, a = Teams(6); m[1].team = kSpectatorIndex
p1 = NewPlayer("P1", kTeamReadyRoom, 1000); p2 = NewPlayer("P2", kTeamReadyRoom, 1000)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
check(SSM.JoinPool_GetProposal() == nil, "uneven teams not offered")

-- A held body (virtual client) on a team pauses it.
Reset(); m, a = Teams(6); m[1].client.virtual = true
p1 = NewPlayer("P1", kTeamReadyRoom, 1000); p2 = NewPlayer("P2", kTeamReadyRoom, 1000)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
check(SSM.JoinPool_GetProposal() == nil, "held body on a team: not offered")

-- Slots: two spectators need two free player slots.
Reset(); m, a = Teams(6)
NewPlayer("RR1", kTeamReadyRoom, 1000); NewPlayer("RR2", kTeamReadyRoom, 1000); NewPlayer("RR3", kTeamReadyRoom, 1000)
MaxPlayers = 16   -- 12 on teams + 3 in the ready room = 15: one slot free
p1 = NewPlayer("S1", kSpectatorIndex, 1000); p2 = NewPlayer("S2", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
check(SSM.JoinPool_GetProposal() == nil, "two spectators, one free slot: not offered")

-- Expiry: one ready, the other not.
Reset(); m, a = Teams(6)
p1 = NewPlayer("Fast", kSpectatorIndex, 1000); p2 = NewPlayer("Slow", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
Say(p1, "!readyq")
Run(31)
local pool = SSM.JoinPool_GetPool()
check(#pool == 1 and pool[1].steamId == p1.client.steamId, "expired: the ready player stays, the other leaves")
check(Has(p2, "did not type !readyq in time"), "expired: told the slow one")
check(Has(p1, "Slow did not type !readyq"), "expired: told the ready one")
check(Has(m[1], "Not ready in time: Slow"), "expired: public line")
check(#Joins == 0, "expired: nobody moved")

-- Teams change before both are ready: cancelled, both stay.
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1000); p2 = NewPlayer("P2", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
a[1].skill = 0; a[2].skill = 0   -- aliens drop to 833: gap +167, pair cannot fix it below
Say(p1, "!readyq"); Say(p2, "!readyq")
check(#Joins == 2, "still placed when it improves an already-wide gap")
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1000); p2 = NewPlayer("P2", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
NewPlayer("M7", kTeam1Index, 1000)   -- now 7v6
Say(p1, "!readyq"); Say(p2, "!readyq")
check(#Joins == 0, "teams no longer even: cancelled")
check(Has(p1, "The teams changed") and #SSM.JoinPool_GetPool() == 2, "cancelled: both told and kept")

-- A join failing half way is undone.
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1000); p2 = NewPlayer("P2", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
Gamerules.failJoinTeam = SSM.JoinPool_GetProposal().alien == p1.client.steamId and kTeam2Index or kTeam2Index
Say(p1, "!readyq"); Say(p2, "!readyq")
check(#OnTeam(kTeam1Index) == 6 and #OnTeam(kTeam2Index) == 6, "half-done join undone")
check(LockTeams.TeamLock == true, "lock restored after a failure")

-- !exitq, !listq, !readyq with nothing pending.
Reset(); m, a = Teams(6)
p1 = NewPlayer("Ana", kSpectatorIndex, 1000)
Say(p1, "!listq"); check(Has(p1, "Nobody is in the SUD Queue"), "listq empty")
Say(p1, "!joinq"); Say(p1, "!listq"); check(Has(p1, "SUD Queue (1): Ana"), "listq names")
Say(p1, "!joinq"); check(Has(p1, "already in the SUD Queue"), "joinq twice")
check(Say(p1, "!readyq") == "" and Has(p1, "Nobody has asked you to type !readyq"), "readyq with nothing pending: private reply")
Say(p1, "!exitq"); check(Has(p1, "You left the SUD Queue") and #SSM.JoinPool_GetPool() == 0, "exitq")
Say(p1, "!exitq"); check(Has(p1, "not in the SUD Queue"), "exitq when not in")

-- Leaving during a proposal: the partner is told and stays.
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1000); p2 = NewPlayer("P2", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
Say(p1, "!exitq")
check(SSM.JoinPool_GetProposal() == nil and Has(p2, "other player left"), "exit during proposal: partner told")

-- Joining a team by hand removes you from the pool.
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); p1.team = kTeam1Index; Run(1.5)
check(#SSM.JoinPool_GetPool() == 0, "joined by hand: left the pool")

-- Round over clears the pool and says so.
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Started = false; Run(1)
check(#SSM.JoinPool_GetPool() == 0 and Has(p1, "round is over"), "round over clears the pool")

-- AFK shield.
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(11)
check((AFKResets[p1.client] or 0) >= 1, "queued player shielded from AFK kick")

-- The per-round switch is gone (v1.9): the team lock is the switch.
Reset(); m, a = Teams(6)
check(Hooks.Console_sud_joinpool == nil, "no sud_joinpool command (v1.9)")
local helpLines = table.concat(SSM_GetCommandLines("en"), "\n")
check(not helpLines:find("sud_joinpool", 1, true) and helpLines:find("!lock", 1, true) ~= nil,
    "!help lists !lock, not sud_joinpool")

-- Round-start wait (default 30 s): !joinq works at once, no pair before 30 s, then the best pair.
Reset(true)
check(Files["SSM_JoinPool.json"].OfferDelaySeconds == 30, "config OfferDelaySeconds 30")
m, a = Teams(6)
p1 = NewPlayer("Early1", kSpectatorIndex, 1500); p2 = NewPlayer("Early2", kSpectatorIndex, 1060)
Say(p1, "!joinq"); Say(p2, "!joinq")
check(#SSM.JoinPool_GetPool() == 2, "round start: !joinq accepted")
check(Has(p1, "Pairs are picked from 30 seconds") and Has(p1, "(30 s left)"), "round start: told about the wait")
Run(10)
check(SSM.JoinPool_GetProposal() == nil, "round start: no pair at 10 s")
p3 = NewPlayer("Later", kSpectatorIndex, 1000)
Say(p3, "!joinq")
check(Has(p3, "(20 s left)"), "wait line counts down")
Run(19)
check(SSM.JoinPool_GetProposal() == nil, "round start: no pair at 29 s")
Run(2)
prop = SSM.JoinPool_GetProposal()
check(prop and ((prop.marineName == "Early2" and prop.alienName == "Later") or (prop.marineName == "Later" and prop.alienName == "Early2")), "after 30 s: best pair of everyone, not the first two")
local p4 = NewPlayer("AfterWait", kSpectatorIndex, 1000)
Say(p4, "!joinq")
check(not Has(p4, "Pairs are picked from"), "after the wait: no wait line")
-- A new round starts the wait again.
Started = false; Run(1); Started = true
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(5)
check(SSM.JoinPool_GetProposal() == nil and Has(p1, "Pairs are picked from"), "new round: wait again")

-- Spanish texts.
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!lang es"); Say(p1, "!joinq")
check(Has(p1, "Está en la SUD Queue"), "Spanish reply")

-- Plain !ready is not the join pool's (Shine's tournament mode uses it): left alone, even from a
-- player with a pair waiting.
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
local before = #TextsTo(p1)
check(Say(p1, "!ready") == nil and #TextsTo(p1) == before, "!ready: not swallowed, no reply")
check(Say(m[1], "!ready") == nil, "a commander's !ready passes through")

-- Thunderdome: off by default, on with EnabledOnThunderdome.
Reset(); m, a = Teams(6)
Shared.GetThunderdomeEnabled = function() return true end
check(Files["SSM_JoinPool.json"].EnabledOnThunderdome == false, "config written with EnabledOnThunderdome false")
p1 = NewPlayer("P1", kSpectatorIndex, 1000); p2 = NewPlayer("P2", kSpectatorIndex, 1000)
Say(p1, "!joinq")
check(Has(p1, "off on Thunderdome games") and #SSM.JoinPool_GetPool() == 0, "Thunderdome: !joinq refused")
-- The setting: reload the server file with it on.
Reset(); m, a = Teams(6)
Files["SSM_JoinPool.json"] = { OfferDelaySeconds = 0, EnabledOnThunderdome = true }
SSM = nil
for _, file in ipairs(kSharedFiles) do dofile(file) end
dofile(kServerFile); dofile(kTeamLockFile)
Hooks.UpdateServer()
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq")
check(#SSM.JoinPool_GetPool() == 1, "Thunderdome: EnabledOnThunderdome true turns it on")
Shared.GetThunderdomeEnabled = nil

-- ---------------------------------------------------------------------------------------------
-- F4 (v1.5)

-- The game's private "rr" handler: anyone not in the ready room goes there, unforced.
local function GameReadyRoom(player)
    if player.team ~= kTeamReadyRoom then
        return Gamerules:JoinTeam(player, kTeamReadyRoom)
    end
end
-- F4, with the engine calling this mod's hook before or after the game's handler.
local function PressF4(player, gameFirst)
    if gameFirst then
        GameReadyRoom(player)
        Hooks.Console_rr(player.client)
    else
        Hooks.Console_rr(player.client)
        GameReadyRoom(player)
    end
end
local function InPool(player)
    for _, entry in ipairs(SSM.JoinPool_GetPool()) do
        if entry.steamId == player.client.steamId then return true end
    end
    return false
end

Reset(); m, a = Teams(6)
check(Files["SSM_JoinPool.json"].F4JoinsQueue == true, "config written with F4JoinsQueue true")
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
PressF4(p1, false)
check(InPool(p1) and p1.team == kSpectatorIndex, "F4, mod's hook first: in the pool, still a spectator")
check(Has(p1, "You are in the SUD Queue"), "F4 gives the !joinq line")
check(#Joins == 0, "the game's move to the ready room was refused")

p2 = NewPlayer("P2", kSpectatorIndex, 1000)
PressF4(p2, true)
check(InPool(p2) and p2.team == kSpectatorIndex, "F4, game's handler first: moved back, in the pool")
check(Joins[#Joins].team == kSpectatorIndex and Joins[#Joins].force == true, "moved back with a forced join")

Notified = {}
PressF4(p1, false)
check(Has(p1, "Type !exitq to leave it") and #SSM.JoinPool_GetPool() == 2 and p1.team == kSpectatorIndex,
    "F4 when already in: told how to leave, nothing changes")
Notified = {}
PressF4(p2, true)
check(Has(p2, "Type !exitq to leave it") and p2.team == kSpectatorIndex, "same with the game's handler first")

-- The pool does not take players: F4 works as usual, both orders.
local function UsualF4(label, setup, teardown)
    for _, gameFirst in ipairs({ false, true }) do
        Reset(); m, a = Teams(6)
        setup()
        local p = NewPlayer("P", kSpectatorIndex, 1000)
        PressF4(p, gameFirst)
        check(p.team == kTeamReadyRoom and not InPool(p), label .. (gameFirst and " (game first)" or " (mod first)"))
        if teardown then teardown() end
    end
end
UsualF4("teams unlocked: F4 goes to the ready room", function() LockTeams.TeamLock = false end)
UsualF4("round not live: F4 goes to the ready room", function() Started = false end)
UsualF4("Lockteams V2 disabled, own lock open: F4 goes to the ready room",
    function() LockTeams.Enabled = false end, function() LockTeams.Enabled = true end)
UsualF4("F4JoinsQueue false: F4 goes to the ready room", function()
    Files["SSM_JoinPool.json"] = { OfferDelaySeconds = 0, F4JoinsQueue = false }
    SSM = nil
    NS2Gamerules.JoinTeam = BaseJoinTeam
    for _, file in ipairs(kSharedFiles) do dofile(file) end
    dofile(kServerFile); dofile(kTeamLockFile)
    Hooks.UpdateServer()
end)

-- Moves to the ready room that are not the player's own F4 are left alone.
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Gamerules:JoinTeam(p1, kTeamReadyRoom)
check(p1.team == kTeamReadyRoom, "another mod's unforced move to the ready room goes through")
Now = Now + 1
Hooks.Console_rr(p1.client)
check(p1.team == kTeamReadyRoom and not InPool(p1), "a later F4 in the ready room does not undo it")

-- A mark the game's handler never used (it refused, as on Thunderdome) does not block later moves.
p2 = NewPlayer("P2", kSpectatorIndex, 1000)
Hooks.Console_rr(p2.client)
check(InPool(p2) and p2.team == kSpectatorIndex, "mod's hook alone: queued")
Now = Now + 1
Gamerules:JoinTeam(p2, kTeamReadyRoom)
check(p2.team == kTeamReadyRoom, "a stale mark does not block a later move")

-- Ready room players: F4 does nothing there (the game leaves them), and they are not queued.
p3 = NewPlayer("P3", kTeamReadyRoom, 1000)
PressF4(p3, false); PressF4(p3, true)
check(p3.team == kTeamReadyRoom and not InPool(p3), "F4 in the ready room: nothing")

-- Players on a team: F4 takes them to the ready room as usual.
PressF4(m[1], false)
check(m[1].team == kTeamReadyRoom and not InPool(m[1]), "F4 on a team: to the ready room, not queued")

-- F4 joiners are paired like anyone else.
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1000); p2 = NewPlayer("P2", kSpectatorIndex, 1000)
PressF4(p1, false); PressF4(p2, true)
Run(1.5)
check(SSM.JoinPool_GetProposal() ~= nil, "two F4 joiners are offered as a pair")

-- ---------------------------------------------------------------------------------------------
-- Spectator hint (v1.5)

local function Hints(player, pattern)
    local count = 0
    for _, text in ipairs(TextsTo(player)) do
        if text:find(pattern or "Want to play?", 1, true) then count = count + 1 end
    end
    return count
end

-- The round goes live at Reset (time 0): first hint at 30 s, then every 60 s.
Reset(); m, a = Teams(6)
check(Files["SSM_JoinPool.json"].SpectatorHintStartSeconds == 30 and Files["SSM_JoinPool.json"].SpectatorHintEverySeconds == 60,
    "config written with hint 30 s / 60 s")
local spec = NewPlayer("Spec", kSpectatorIndex, 1000)
local queued = NewPlayer("Queued", kSpectatorIndex, 1000)
local roomer = NewPlayer("Roomer", kTeamReadyRoom, 1000)
local bot = NewPlayer("Bot", kSpectatorIndex, 1000, 0, { virtual = true })
Say(queued, "!joinq")
Run(29.5)
check(Hints(spec) == 0, "no hint before 30 s")
Run(1)
check(Hints(spec) == 1, "hint at 30 s")
check(Has(spec, "Press the ready room key (default F4) or type !joinq to join the SUD Queue"), "hint names F4 and !joinq")
check(Hints(queued) == 0, "no hint to a spectator already queued")
check(Hints(roomer) == 0 and Hints(m[1]) == 0, "no hint to the ready room or team players")
check(Hints(bot) == 0, "no hint to bots")
Run(59)
check(Hints(spec) == 1, "no second hint before 90 s")
Run(1)
check(Hints(spec) == 2, "second hint at 90 s")
Run(120)
check(Hints(spec) == 4, "every 60 s after that")
Say(queued, "!exitq"); Say(spec, "!joinq")   -- alone in the pool, so no pair is offered
Run(60)
check(Hints(spec) == 4, "no more hints once queued")

-- A new round starts the count again.
Reset(); m, a = Teams(6)
spec = NewPlayer("Spec", kSpectatorIndex, 1000)
Run(40)
Started = false; Run(5); Started = true
Run(25)
check(Hints(spec) == 1, "new round: nothing before 30 s into it")
Run(6)
check(Hints(spec) == 2, "new round: hint 30 s into it")

-- Skipped while the pool could not place anyone, and the schedule keeps going.
local function NoHint(label, setup)
    Reset(); m, a = Teams(6)
    local p = NewPlayer("Spec", kSpectatorIndex, 1000)
    setup(p)
    Run(31)
    check(Hints(p) == 0, label)
    return p
end
NoHint("round not live: no hint", function() Started = false end)
NoHint("teams unlocked: no hint", function() LockTeams.TeamLock = false end)
NoHint("8v8: no hint", function() NewPlayer("M7", kTeam1Index, 1000); NewPlayer("A7", kTeam2Index, 1000)
    NewPlayer("M8", kTeam1Index, 1000); NewPlayer("A8", kTeam2Index, 1000) end)
NoHint("uneven teams: no hint", function() m[1].team = kSpectatorIndex end)
NoHint("held body on a team: no hint", function() m[1].client.virtual = true end)
local unlockedSpec = NoHint("unlocked at 30 s: skipped", function() LockTeams.TeamLock = false end)
LockTeams.TeamLock = true
Run(58)
check(Hints(unlockedSpec) == 0, "locked again: nothing until the next 60 s mark")
Run(2)
check(Hints(unlockedSpec) == 1, "locked again: hint at 90 s")

-- Settings and language.
local function Reload(config)
    Files["SSM_JoinPool.json"] = config
    Hooks = {}
    SSM = nil
    NS2Gamerules.JoinTeam = BaseJoinTeam
    for _, file in ipairs(kSharedFiles) do dofile(file) end
    dofile(kServerFile); dofile(kTeamLockFile)
    Hooks.UpdateServer()
end
Reset(); m, a = Teams(6)
spec = NewPlayer("Spec", kSpectatorIndex, 1000)
Reload({ OfferDelaySeconds = 0, SpectatorHintEverySeconds = 0 })
Run(200)
check(Hints(spec) == 0, "SpectatorHintEverySeconds 0: no hint")

Reset(); m, a = Teams(6)
spec = NewPlayer("Spec", kSpectatorIndex, 1000)
Reload({ OfferDelaySeconds = 0, F4JoinsQueue = false })
Run(31)
check(Has(spec, "Type !joinq to join the SUD Queue") and not Has(spec, "F4"), "F4JoinsQueue false: hint without F4")

Reset(); m, a = Teams(6)
spec = NewPlayer("Spec", kSpectatorIndex, 1000)
Say(spec, "!lang es")
Run(31)
check(Has(spec, "Para jugar: presione la tecla de sala de espera (F4 por defecto) o escriba !joinq"), "hint in Spanish")

-- Uneven teams (v1.61a) ------------------------------------------------------------------------

-- Marines one short: size - 1 against size. options: admin (default true), config, marine, alien.
local Admin
local function Short(size, options)
    options = options or {}
    local config = nil
    if options.config then
        config = { OfferDelaySeconds = 0 }
        for k, v in pairs(options.config) do config[k] = v end
    end
    Reset(false, config)
    ShineUsers = {}
    m, a = Teams(size, options.marine, options.alien)
    m[size].team = kSpectatorIndex
    m[size].client.steamId = 9000
    Admin = a[1]
    if options.admin ~= false then ShineUsers[Admin.client] = { Group = "Mod" } end
end
local function Count(player, pattern)
    local n = 0
    for _, text in ipairs(TextsTo(player)) do if text:find(pattern, 1, true) then n = n + 1 end end
    return n
end
local function U() return SSM.JoinPool_GetUneven() end
local function Shown() return U() and U().shown end
-- A held body on a team: a virtual client Saved Players knows about.
local function Hold(player, owner, class, afk)
    player.client.virtual = true
    local held = { player = player, owner = owner, class = class or "Fade" }
    SSM.SavedPlayers_IsPlaceholder = function(client) return client == held.player.client and client.virtual end
    SSM.SavedPlayers_HeldCount = function() return held.player.client.virtual and 1 or 0 end
    SSM.SavedPlayers_OldestHeld = function(team)
        if held.player.client.virtual and held.player.team == team then
            return { owner = held.owner, name = afk and "[AFK] Juan" or "[D/C] Juan", class = held.class, afk = afk }
        end
    end
    return held
end
local function NoHold()
    SSM.SavedPlayers_IsPlaceholder, SSM.SavedPlayers_HeldCount, SSM.SavedPlayers_OldestHeld = nil, nil, nil
end

-- Config.
Reset(true)
local cfg = Files["SSM_JoinPool.json"]
check(cfg.UnevenFill == true and cfg.UnevenDelaySeconds == 5 and cfg.UnevenSearchSeconds == 25 and cfg.UnevenAllReadySeconds == 2
    and cfg.UnevenRepeatSeconds == 30 and cfg.UnevenReadySeconds == nil, "config written with the uneven defaults (v1.82: 25 s search, 2 s all ready)")
check(#cfg.TeamSizes == 7 and cfg.TeamSizes[1] == 1 and cfg.TeamSizes[7] == 7, "config: TeamSizes 1 to 7 by default (v1.82)")
Reset(true, { TeamSizes = { 6, 7 } })
check(#Files["SSM_JoinPool.json"].TeamSizes == 2, "a server's own TeamSizes is kept")

-- 7v8, the whole way: 5 s, three messages, 20 s, smallest gap, admin, !okq.
Short(8)
local near = NewPlayer("Near", kSpectatorIndex, 1000)
local far = NewPlayer("Far", kSpectatorIndex, 2000)
local lazy = NewPlayer("Lazy", kSpectatorIndex, 1000)
Say(far, "!joinq"); Say(near, "!joinq"); Say(lazy, "!joinq")
check(Has(near, "When a place opens up") and not Has(near, "keep the teams within"), "uneven sizes: !joinq promises no pair")
Run(4.5)
check(not U() and not Has(m[1], "Teams are 7v8"), "nothing before 5 s")
Run(3)
check(U() ~= nil, "fill starts after 5 s")
check(Has(m[1], "Teams are 7v8. NS2 SUD is working on it: finding a player for Marines"), "everyone told the server is working on it")
check(Has(Admin, "asked to approve who joins, with !okq") and not Has(m[1], "asked to approve"), "only admins told they approve")
check(Has(near, "Marines need a player. Type !readyq or press the ready room key (default F4) if you can join. The pick comes when the search ends"), "queued players asked")
check(not Has(m[8], "Type !readyq"), "a spectator who is not queued is not asked to ready")
Say(far, "!readyq"); Say(near, "!readyq")
check(Has(near, "You are ready"), "ready answered")
Run(15)
check(not Shown(), "no pick before the 20 s are over, even with everyone who wants in ready")
Run(6)
check(Shown() and Shown().name == "Near", "the ready player leaving the smallest gap is the pick, not the first in the queue")
check(Has(Admin, "2 ready in the SUD Queue. Near is the closest elo match for Marines. Team average difference after joining: 0."), "admins see the pick and the gap after")
check(Has(Admin, "Type !okq to approve") and not Has(m[1], "Type !okq"), "only admins get the !okq line")
check(Has(near, "You are the closest match for Marines"), "the pick is told")
check(#Joins == 0, "nobody joins before the approval")
Run(10)
check(Count(Admin, "Near is the closest") == 1, "admin line not repeated early")
Run(21)
check(Count(Admin, "Near is the closest") == 2, "admin line repeated every 30 s")
check(#Joins == 0, "no answer: nobody joins")
Say(m[2], "!okq")
check(Has(m[2], "Only admins can approve") and #Joins == 0, "!okq from a player refused")
local okqReply = Say(Admin, "!okq")
check(okqReply == "", "!okq kept out of chat")
check(near.team == kTeam1Index, "approved: the pick is on the short team")
check(Joins[1].force == nil, "normal join, not forced")
check(LockDuringJoin[1] == false and LockTeams.TeamLock == true, "lock lifted for the join only")
check(Has(m[1], "Near joined Marines from the SUD Queue, approved by A1. Elo difference now: 0."), "everyone told who joined and who approved")
check(#SSM.JoinPool_GetPool() == 2, "the others stay queued")
Run(2)
check(U() == nil and Has(far, "No player is needed now"), "teams even: the fill ends, asked players told")
Say(Admin, "!okq")
check(Has(Admin, "no join waiting for approval"), "!okq with nothing pending")

-- Aliens short, MaxDifference does not apply, a pool of one.
Short(8); m[8].team = kTeam1Index; a[8].team = kSpectatorIndex
p1 = NewPlayer("Solo", kTeamReadyRoom, 5000)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21)
check(Shown() and Shown().name == "Solo", "a pool of one is offered, whatever the gap")
check(Has(Admin, "for Aliens. Team average difference after joining: +500 Aliens."), "gap after joining shown")
Say(Admin, "!okq")
check(p1.team == kTeam2Index, "and can be approved")

-- Side offsets decide the pick.
Short(8)
p1 = NewPlayer("AlienMain", kSpectatorIndex, 1000, -400); p2 = NewPlayer("MarineMain", kSpectatorIndex, 700, 300)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(7.5); Say(p1, "!readyq"); Say(p2, "!readyq"); Run(21)
check(Shown() and Shown().name == "MarineMain", "the pick uses the skill for the short team")

-- Any sizes and any gap, one at a time, the others still ready.
for _, sizes in ipairs({ { 3, 4 }, { 5, 6 }, { 6, 7 }, { 6, 8 }, { 9, 10 } }) do
    Short(sizes[2]); MaxPlayers = 30
    for i = sizes[1] + 1, sizes[2] do m[i].team = kSpectatorIndex end
    p1 = NewPlayer("P1", kSpectatorIndex, 1000); p2 = NewPlayer("P2", kSpectatorIndex, 1200)
    Say(p1, "!joinq"); Say(p2, "!joinq"); Run(7.5); Say(p1, "!readyq"); Say(p2, "!readyq"); Run(21)
    Say(Admin, "!okq")
    check(p1.team == kTeam1Index and p2.team == kSpectatorIndex, sizes[1] .. "v" .. sizes[2] .. ": one joins")
    if sizes[2] - sizes[1] == 2 then
        Run(2)
        check(Shown() and Shown().name == "P2", "still short: the next ready player is put to the admins without asking again")
        check(Count(m[1], "is working on it") == 1, "everyone told once")
        Say(Admin, "!okq")
        check(p2.team == kTeam1Index, "second approved")
    end
end

-- Not ready: never picked. Nobody ready: admins told once, bench asked at most every 30 s.
Short(8)
p1 = NewPlayer("Away", kSpectatorIndex, 1000)
local watcher = NewPlayer("Watcher", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(28.5)
check(not Shown() and #Joins == 0, "nobody ready: no pick")
check(Count(Admin, "Nobody in the SUD Queue is ready") == 1, "admins told nobody is ready")
check(Count(watcher, "Marines need a player. Press the ready room key (default F4) or type !joinq") == 1, "bench asked to queue")
check(not Has(p1, "Press the ready room key (default F4) or type !joinq to join"), "queued players are not asked to queue")
check(#SSM.JoinPool_GetPool() == 1, "not being ready does not drop anyone from the queue")
Run(20)
check(Count(watcher, "Marines need a player. Press the ready room key") == 2, "bench asked again 30 s after the first ask (v1.81b: asked at the start, queue or not)")
Run(15)
check(Count(watcher, "Marines need a player. Press the ready room key") == 2, "bench not asked again within 30 s")
check(Count(Admin, "Nobody in the SUD Queue is ready") == 1, "admins told only once")
check(Count(p1, "Type !readyq or press the ready room key (default F4) if you can join") >= 2, "queued players asked again")
Say(p1, "!readyq"); Run(1.5)
check(Shown() and Shown().name == "Away", "late !readyq still counts")

-- Empty queue, then someone queues after the search (v1.82: it counts from the announcement, not
-- from the first ask): picked as soon as they are ready.
Short(8)
watcher = NewPlayer("Watcher", kSpectatorIndex, 1000)
Run(8)
check(Has(watcher, "Press the ready room key (default F4) or type !joinq") and Has(Admin, "Nobody in the SUD Queue"), "empty queue: bench and admins told")
Run(30)
Say(watcher, "!joinq"); Run(1.5)
check(Shown() ~= nil and Shown().name == "Watcher", "queued after the search: picked at once (joined for the gap, so ready)")

-- !readyq without queuing, and with F4JoinsQueue off.
Short(8); Run(8)
watcher = NewPlayer("Watcher", kSpectatorIndex, 1000)
Say(watcher, "!readyq")
check(Has(watcher, "Join the SUD Queue first"), "!readyq without queuing: told to queue")
Short(8, { config = { F4JoinsQueue = false } })
watcher = NewPlayer("Watcher", kSpectatorIndex, 1000)
Run(8)
check(Has(watcher, "Marines need a player. Type !joinq") and not Has(watcher, "Press F4"), "F4JoinsQueue false: only !joinq named")

-- A closer player getting ready takes over the pick; the old one is told.
Short(8)
far = NewPlayer("Far", kSpectatorIndex, 1800); near = NewPlayer("Near", kSpectatorIndex, 1000)
Say(far, "!joinq"); Say(near, "!joinq"); Run(7.5); Say(far, "!readyq"); Run(21)
check(Shown().name == "Far", "Far is the pick, Near not ready")
Say(near, "!readyq")
Say(Admin, "!okq")
check(#Joins == 0 and Has(Admin, "That changed since it was shown"), "!okq on an outdated pick: shown again, nobody joins")
check(Shown().name == "Near" and Has(far, "Near is a closer elo match for Marines and was picked instead of you"), "new pick, old one told")
Say(Admin, "!okq")
check(near.team == kTeam1Index and far.team == kSpectatorIndex, "second !okq lets the new pick in")

-- Same pick, different gap: shown again.
Short(8)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21)
a[2].skill = 3000
Say(Admin, "!okq")
check(#Joins == 0 and Has(Admin, "after joining: +250 Aliens"), "gap changed since shown: shown again with the new gap")
Say(Admin, "!okq")
check(p1.team == kTeam1Index, "then approved")

-- The pick leaves the queue or the server.
Short(8)
p1 = NewPlayer("P1", kSpectatorIndex, 1000); p2 = NewPlayer("P2", kSpectatorIndex, 1100)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(7.5); Say(p1, "!readyq"); Say(p2, "!readyq"); Run(21)
Say(p1, "!exitq"); Run(1.5)
check(Shown() and Shown().name == "P2", "the pick left the queue: next closest")
for i, p in ipairs(Players) do if p == p2 then table.remove(Players, i) break end end
Run(1.5)
check(not Shown(), "the pick left the server: no pick")
Say(p1, "!joinq"); Run(1.5)
check(U().ready[p1.client.steamId], "leaving and rejoining the queue while a team is short: joined for the gap, ready (v1.63)")
Run(21)
check(Shown() and Shown().name == "P1", "and picked after the 20 s an empty queue restarts")

Short(8)
p1 = NewPlayer("P1", kSpectatorIndex, 1000); p2 = NewPlayer("P2", kSpectatorIndex, 1800)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(7.5); Say(p1, "!readyq"); Say(p2, "!readyq"); Run(21)
Say(p1, "!exitq"); Say(p1, "!joinq"); Run(1.5)
check(Shown() and Shown().name == "P1", "left and rejoined while others wait: ready again, and the closer pick (v1.63)")

-- Teams even out by themselves: over, and the 5 s start again.
Short(8)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21)
m[8].team = kTeam1Index; Run(1.5)
check(U() == nil and Has(p1, "No player is needed now"), "teams even: over")
Say(Admin, "!okq")
check(#Joins == 0, "!okq after that does nothing")
m[8].team = kSpectatorIndex; Run(3)
check(U() == nil, "uneven again: 5 s from the start")
Run(5)
check(U() ~= nil and not U().ready[p1.client.steamId], "a new gap asks again")

-- Short blips are ignored.
Short(8); Run(3); m[8].team = kTeam1Index; Run(1.5); m[8].team = kSpectatorIndex; Run(4)
check(U() == nil and not Has(m[1], "is working on it"), "uneven for less than 5 s at a time: nothing")

-- The other side becomes the short one.
Short(8); Run(8)
m[8].team = kTeam1Index; a[8].team = kSpectatorIndex; Run(1.5)
check(U() == nil, "the other team is short now: starts over")
Run(7)
check(U() and U().short == kTeam2Index, "and fills that one")

-- Unlocked, round over, switched off, paused, Thunderdome, config off.
local function Stops(label, change, undo)
    Short(8)
    p1 = NewPlayer("P1", kSpectatorIndex, 1000)
    Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21)
    check(Shown() ~= nil, label .. ": pick pending first")
    change(); Run(1.5)
    check(U() == nil, label .. ": the fill stops")
    Say(Admin, "!okq")
    check(#Joins == 0, label .. ": nobody joins")
    undo()
end
Stops("teams unlocked", function() LockTeams.TeamLock = false end, function() LockTeams.TeamLock = true end)
Stops("round over", function() Started = false end, function() Started = true end)
Stops("paused", function() SSMPause_GetIsGamePaused = function() return true end end, function() SSMPause_GetIsGamePaused = nil end)
Stops("pausing", function() SSMPause_GetIsGamePausing = function() return true end end, function() SSMPause_GetIsGamePausing = nil end)
Stops("Thunderdome", function() Shared.GetThunderdomeEnabled = function() return true end end, function() Shared.GetThunderdomeEnabled = nil end)
Stops("round reset", function() NS2Gamerules.ResetGame(Gamerules) end, function() end)
Short(8, { config = { UnevenFill = false } })
Run(30)
check(U() == nil and not Has(m[1], "is working on it"), "UnevenFill false: off")

-- A bot on a team, or a moment when a team cannot be read.
Short(8); a[3].client.virtual = true; Run(10)
check(U() == nil, "a bot on a team: no fill")
Short(8); Run(8); a[3].client.virtual = true; Run(2)
check(U() ~= nil, "a team unreadable for a moment: kept")
Run(8)
check(U() == nil, "for longer: stopped")

-- No round-start wait for gaps, only for pairs.
Reset(true); ShineUsers = {}; m, a = Teams(8); m[8].team = kSpectatorIndex
Run(8)
check(U() ~= nil, "no 30 s round-start wait for a gap")

-- A pair waiting for !readyq when the teams go uneven is cancelled; both stay queued.
Reset(); ShineUsers = {}; m, a = Teams(7); ShineUsers[a[1].client] = { Group = "Mod" }
p1 = NewPlayer("P1", kSpectatorIndex, 1000); p2 = NewPlayer("P2", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
check(SSM.JoinPool_GetProposal() ~= nil, "pair offered at 7v7")
m[7].team = kSpectatorIndex; Run(8)
check(SSM.JoinPool_GetProposal() == nil and Has(p1, "that pair is off") and #SSM.JoinPool_GetPool() == 2,
    "teams went uneven: pair off, both still queued")
check(Has(p1, "Type !readyq or press the ready room key (default F4) if you can join. The pick comes when the search ends"), "and asked for the gap")

-- Who is an admin: any Shine group but the allow group; explicit access counts.
Short(8, { admin = false })
ShineUsers[a[2].client] = { Group = "TrustedPlayer" }; ShineUsers[a[3].client] = { Group = "SudAllow" }; Admins[a[4].client] = true
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21)
check(Has(a[2], "Type !okq") and Has(a[4], "Type !okq") and not Has(a[3], "Type !okq"), "TrustedPlayer and explicit access asked, SudAllow not")
Say(a[3], "!okq")
check(#Joins == 0 and Has(a[3], "Only admins"), "SudAllow cannot approve")
Say(a[2], "!okq")
check(p1.team == kTeam1Index, "TrustedPlayer can, from the other team")

-- No admin online, nobody's body: the pick joins on their own.
Short(8, { admin = false })
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(10)
check(#Joins == 0, "no admin: still the 20 s")
Run(12)
check(p1.team == kTeam1Index and Has(m[1], "P1 joined Marines from the SUD Queue. Elo"), "no admin: the pick joins without approval")

-- The last admin leaves while the pick waits.
Short(8)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21)
ShineUsers = {}; Run(1.5)
check(p1.team == kTeam1Index, "last admin gone: the pick joins")

-- A held body counts as the missing player: 8v8 on the team lists, 7v8 in people.
Short(8); m[8].team = kTeam1Index
local held = Hold(m[8], 9000, "Fade")
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
m[8].skill = 9000
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21)
check(Shown() and Shown().body and Shown().body.owner == 9000, "held body: the pick would take it over")
check(Has(Admin, "Teams are 7v8") and Has(Admin, "They would take over [D/C] Juan (Fade)."), "admins are told whose body")
check(Has(Admin, "Team average difference after joining: 0."), "the owner stays out of the averages")
MaxPlayers = 16
held.owner = 9001
Say(Admin, "!okq")
check(#Joins == 0 and Has(Admin, "That changed since it was shown"), "another body than the one shown: shown again")
Say(Admin, "!okq")
check(p1.team == kTeam1Index, "approved, without a free slot: the body's slot is used")
NoHold()

-- The owner comes back: over.
Short(8); m[8].team = kTeam1Index; held = Hold(m[8], 9000)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21)
check(Shown() ~= nil, "pick pending for a body")
m[8].client.virtual = false; Run(1.5)
check(U() == nil and #Joins == 0, "the owner is back: the fill ends")
NoHold()

-- No admin online and a body: nobody takes it; an admin arriving starts it.
Short(8, { admin = false }); m[8].team = kTeam1Index; held = Hold(m[8], 9000)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(60)
check(#Joins == 0 and not Has(p1, "Type !readyq or press F4 within"), "no admin and a body: nobody asked, nobody joins")
check(Count(p1, "no admin is online") == 1, "queued players told why, once")
ShineUsers[a[1].client] = { Group = "Mod" }; Run(1.5)
check(Has(p1, "Type !readyq or press the ready room key (default F4) if you can join") and Has(m[1], "is working on it"), "an admin arrives: it starts")
Say(p1, "!readyq"); Run(21)
check(Shown() ~= nil, "and the pick is shown")
ShineUsers = {}; Run(3)
check(#Joins == 0 and not Shown(), "the admin leaves: nobody takes the body")
NoHold()

-- Player slots: a spectator needs a free one, the ready room does not.
Short(8); MaxPlayers = 15
near = NewPlayer("Near", kSpectatorIndex, 1000)
Say(near, "!joinq"); Run(7.5); Say(near, "!readyq"); Run(21)
check(not Shown() and Has(Admin, "there is no free player slot"), "no free slot: admins told, no pick")
local rr = NewPlayer("InReadyRoom", kTeamReadyRoom, 1500)
Say(rr, "!joinq"); Run(1.5); Say(rr, "!readyq"); Run(1.5)
check(Shown() and Shown().name == "InReadyRoom", "a ready-room player can still be picked")

-- A held body elsewhere keeps its slot.
Short(8); MaxPlayers = 16; NewPlayer("[D/C] Juan", kTeam2Index, 1000, 0, { virtual = true })
held = Hold(Players[#Players], 9000)
local oldTotal = Server.GetNumClientsTotal
-- The engine may or may not count the placeholder: the slot is kept either way.
Server.GetNumClientsTotal = function() return #Players - 1 end
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21)
check(not Shown(), "the other team's held body keeps its slot")
MaxPlayers = 17; Run(1.5)
check(Shown() and not Shown().body, "with a slot more: picked, no body to take over")
Server.GetNumClientsTotal = oldTotal
NoHold()

-- Players the skill requirement holds are never picked or asked to queue.
Short(8)
p1 = NewPlayer("Kept", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq")
SSM.SkillRequirement_IsHeld = function(client) return client == p1.client end
Run(21)
check(not Shown(), "held by the skill requirement: never picked")
Say(p1, "!exitq"); Notified = {}; Run(31)
check(not Has(p1, "Press F4"), "nor asked to queue")

-- A join that fails: told, not ready any more, the next one is shown.
Short(8)
near = NewPlayer("Near", kSpectatorIndex, 1000); far = NewPlayer("Far", kSpectatorIndex, 1500)
Say(near, "!joinq"); Say(far, "!joinq"); Run(7.5); Say(near, "!readyq"); Say(far, "!readyq"); Run(21)
Gamerules.failJoinTeam = kTeam1Index
Say(Admin, "!okq")
check(Has(near, "could not put you on the team") and Has(Admin, "could not put Near on the team"), "failed join: both told")
check(LockTeams.TeamLock == true and near.team == kSpectatorIndex, "locked again, still a spectator")
Gamerules.failJoinTeam = nil; Run(1.5)
check(Shown() and Shown().name == "Far", "the next ready player is shown")

-- 8v8: !joinq promises no pair, 7v7 does; the join is logged.
local LogLines = {}
local oldMessage = Shared.Message
Shared.Message = function(t) LogLines[#LogLines + 1] = t end
Reset(); m, a = Teams(8); MaxPlayers = 20
p1 = NewPlayer("P1", kSpectatorIndex, 1000); Say(p1, "!joinq")
check(Has(p1, "When a place opens up") and not Has(p1, "another player can join"), "8v8: no pair promised")
check(LogLines[#LogLines]:find("P1 (1017) joined the pool with !joinq, 1 waiting, teams 8v8", 1, true), "joining the pool is logged")
Reset(); m, a = Teams(7)
p1 = NewPlayer("P1", kSpectatorIndex, 1000); Say(p1, "!joinq")
check(Has(p1, "another player can join"), "7v7: the pair line as before")
PressF4(NewPlayer("P2", kSpectatorIndex, 1000), false)
check(LogLines[#LogLines]:find("joined the pool with F4, 2 waiting", 1, true), "F4 is logged as F4")
Shared.Message = oldMessage

-- Ready for the gap (v1.63) -------------------------------------------------------------------

-- The live case: 8v8, someone drops, two players queue with F4 and never type !readyq.
Short(8); Run(30)
local f4a = NewPlayer("Pela", kSpectatorIndex, 1000)
local f4b = NewPlayer("Jucaros", kSpectatorIndex, 1100)
PressF4(f4a, false); PressF4(f4b, true); Run(1.5)
check(InPool(f4a) and InPool(f4b) and f4a.team == kSpectatorIndex and f4b.team == kSpectatorIndex, "gap: F4 queues, both still spectators")
check(U().ready[f4a.client.steamId] and U().ready[f4b.client.steamId], "gap: F4 joiners ready without !readyq")
check(Has(f4a, "Marines need a player. You joined the SUD Queue to fill that place, so you already count as ready"),
    "gap: told they count as ready")
check(not Has(f4a, "When a place opens up") and not Has(f4a, "Type !readyq or press F4 within"), "gap: not told to ready up")
check(Count(f4a, "already count as ready") == 1, "gap: told once")
Run(21)
check(Shown() and Shown().name == "Pela" and Has(Admin, "2 ready in the SUD Queue. Pela is the closest"), "gap: the closer one is put to the admins")
Say(Admin, "!okq")
check(f4a.team == kTeam1Index and f4b.team == kSpectatorIndex and InPool(f4b), "gap: approved, the other stays queued")

-- !joinq counts too, also during the 5 s before the fill starts; before the gap does not.
Reset(); ShineUsers = {}; m, a = Teams(8); Admin = a[1]; ShineUsers[Admin.client] = { Group = "Mod" }
local before = NewPlayer("Before", kSpectatorIndex, 1000)
Say(before, "!joinq"); Run(3)
m[8].team = kSpectatorIndex; Run(2)
local during = NewPlayer("During", kSpectatorIndex, 1300)
Say(during, "!joinq")
check(Has(during, "When a place opens up"), "within the first 5 s: the usual line (nothing started yet)")
Run(5)
check(U() and U().ready[during.client.steamId] and not U().ready[before.client.steamId],
    "joined within the 5 s: ready; queued before the gap: not")
check(Has(during, "already count as ready") and Has(before, "Marines need a player. Type !readyq or press the ready room key (default F4) if you can join. The pick comes when the search ends"),
    "each told their own line")
MaxPlayers = 20
local after = NewPlayer("After", kTeamReadyRoom, 1500)
Say(after, "!joinq"); Run(1.5)
check(U().ready[after.client.steamId] and Has(after, "already count as ready") and not Has(after, "When a place opens up"),
    "!joinq from the ready room during the fill: ready, no pair line")
Run(21)
check(Shown() and Shown().name == "During", "the pick is among the ready ones only")

-- Queued before the gap: F4 is their ready, as a spectator (both hook orders) and in the ready room.
for _, gameFirst in ipairs({ false, true }) do
    Reset(); ShineUsers = {}; m, a = Teams(8); Admin = a[1]; ShineUsers[Admin.client] = { Group = "Mod" }
    before = NewPlayer("Before", kSpectatorIndex, 1000)
    Say(before, "!joinq"); Run(2)
    m[8].team = kSpectatorIndex; Run(8)
    check(not U().ready[before.client.steamId], "queued before: not ready yet")
    Notified = {}
    PressF4(before, gameFirst)
    check(U().ready[before.client.steamId] and InPool(before) and before.team == kSpectatorIndex,
        "queued before, F4 (game first " .. tostring(gameFirst) .. "): ready, still queued, still a spectator")
    check(Has(before, "You are ready") and not Has(before, "Type !exitq"), "F4 ready: the ready line, not the already-queued one")
    PressF4(before, gameFirst)
    check(InPool(before) and U().ready[before.client.steamId] and before.team == kSpectatorIndex, "F4 again: still queued and ready")
end
Reset(); ShineUsers = {}; m, a = Teams(8); Admin = a[1]; ShineUsers[Admin.client] = { Group = "Mod" }
local rrBefore = NewPlayer("RRBefore", kTeamReadyRoom, 1000)
Say(rrBefore, "!joinq"); Run(2)
m[8].team = kSpectatorIndex; Run(8)
PressF4(rrBefore, false)
check(U().ready[rrBefore.client.steamId] and rrBefore.team == kTeamReadyRoom and InPool(rrBefore), "queued in the ready room: F4 readies")
Say(rrBefore, "!exitq"); Notified = {}
PressF4(rrBefore, false)
check(not InPool(rrBefore) and #TextsTo(rrBefore) == 0, "ready room, not queued: F4 does nothing new")

-- No gap: F4 from a queued spectator is the old "already in" line.
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); PressF4(p1, false)
check(Has(p1, "already in the SUD Queue") and Has(p1, "Type !exitq"), "no gap: F4 says already queued")
p2 = NewPlayer("P2", kTeamReadyRoom, 1000)
Say(p2, "!joinq"); Notified = {}; PressF4(p2, false)
check(#TextsTo(p2) == 0 and InPool(p2), "no gap, ready room: F4 does nothing")

-- F4JoinsQueue false: the ask does not name F4, and F4 readies nobody.
Reset(false, { OfferDelaySeconds = 0, F4JoinsQueue = false }); ShineUsers = {}; m, a = Teams(8); Admin = a[1]; ShineUsers[Admin.client] = { Group = "Mod" }
before = NewPlayer("Before", kTeamReadyRoom, 1000)
Say(before, "!joinq"); Run(2)
m[8].team = kSpectatorIndex; Run(8)
check(Has(before, "Marines need a player. Type !readyq if you can join. The pick comes when the search ends") and not Has(before, "press F4"), "F4JoinsQueue false: !readyq only")
PressF4(before, false)
check(not U().ready[before.client.steamId], "F4JoinsQueue false: F4 does not ready")

-- A held body: an F4 joiner is ready and the admin's !okq hands it over.
Short(8); m[8].team = kTeam1Index; held = Hold(m[8], 9000, "Skulk"); Run(30)
p1 = NewPlayer("Ktre", kSpectatorIndex, 1000)
PressF4(p1, false); Run(21)
check(Shown() and Shown().body and Has(Admin, "They would take over [D/C] Juan (Skulk)."), "held body: the F4 joiner is put to the admins")
MaxPlayers = 16
Say(Admin, "!okq")
check(p1.team == kTeam1Index, "held body: approved, takes it over")
NoHold()

-- No admin online, nobody's body: an F4 joiner goes in without approval, at once once the search
-- is over (v1.82: the search counts from the announcement).
Short(8, { admin = false }); Run(30)
p1 = NewPlayer("Solo", kSpectatorIndex, 1000)
PressF4(p1, false); Run(1.5)
check(p1.team == kTeam1Index, "no admin: the ready F4 joiner joins")

-- No admin and a body: still nobody joins; told why, not told they are ready.
Short(8, { admin = false }); m[8].team = kTeam1Index; held = Hold(m[8], 9000); Run(30)
p1 = NewPlayer("Waiting", kSpectatorIndex, 1000)
PressF4(p1, false); Run(30)
check(#Joins == 0 and Has(p1, "no admin is online") and not Has(p1, "already count as ready"), "no admin and a body: nobody joins, told why")
ShineUsers[a[1].client] = { Group = "Mod" }; Run(1.5)
check(Has(p1, "already count as ready"), "an admin arrives: the F4 joiner is ready")
NoHold()

-- The log says who is ready and how.
LogLines = {}
Shared.Message = function(t) LogLines[#LogLines + 1] = t end
Reset(); ShineUsers = {}; m, a = Teams(8); Admin = a[1]; ShineUsers[Admin.client] = { Group = "Mod" }
before = NewPlayer("Before", kSpectatorIndex, 1000); local typer = NewPlayer("Typer", kSpectatorIndex, 1000)
Say(before, "!joinq"); Say(typer, "!joinq"); Run(2)
m[8].team = kSpectatorIndex; Run(8)
PressF4(before, false); Say(typer, "!readyq"); Say(typer, "!readyq")
during = NewPlayer("During", kSpectatorIndex, 1000); Say(during, "!joinq"); Run(1.5)
local function Logged(text) local n = 0 for _, l in ipairs(LogLines) do if l:find(text, 1, true) then n = n + 1 end end return n end
check(Logged("Before is ready for the gap with F4") == 1 and Logged("Typer is ready for the gap with !readyq") == 1,
    "log: ready with F4 or !readyq, once each")
check(Logged("During is ready for the gap (joined the pool after the teams went uneven)") == 1, "log: ready by joining")
Shared.Message = oldMessage

-- v1.81: ready players passed over are told who was picked, once; the pick hears every 30 s that
-- it still waits for an admin.
Short(8)
far = NewPlayer("Far", kSpectatorIndex, 1800); near = NewPlayer("Near", kSpectatorIndex, 1000)
Say(far, "!joinq"); Say(near, "!joinq"); Run(7.5); Say(far, "!readyq"); Say(near, "!readyq"); Run(21)
check(Shown().name == "Near" and Count(far, "Near is a closer elo match for Marines and was picked instead of you. You stay in the SUD Queue.") == 1,
    "passed over: told who was picked")
check(Count(near, "You are the closest match for Marines") == 1 and not Has(near, "You are still"), "the pick: told once at first")
check(not Has(near, "was picked instead of you"), "the pick: not told it was passed over")
Run(30)
check(Count(near, "You are still the closest match for Marines. Waiting for an admin to approve.") == 1, "30 s on: the pick told it still waits")
check(Count(far, "was picked instead of you") == 1, "passed over: not told again on the repeat")
Run(30)
check(Count(near, "You are still the closest match") == 2, "and again 30 s later")
local later = NewPlayer("Later", kSpectatorIndex, 2000)
Say(later, "!joinq"); Run(1)
check(Shown().name == "Near" and Has(later, "Near is a closer elo match for Marines and was picked instead of you"),
    "ready after the pick was shown: told at once")
local unready = NewPlayer("Unready", kSpectatorIndex, 2000)
check(not Has(unready, "picked instead"), "not queued: not told")

-- Teams unlocked during an announced search (v1.81, v1.9): everyone not queued is told the search
-- stopped; the queue is emptied and gets its own line.
Short(8)
p1 = NewPlayer("P1", kSpectatorIndex, 1000); watcher = NewPlayer("Watcher", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(7.5)
check(Has(m[1], "is working on it"), "search announced")
LockTeams.TeamLock = false; Run(1)
check(Has(m[1], "The teams were unlocked, so the SUD Queue stopped looking for a player for Marines.")
    and Has(watcher, "stopped looking for a player for Marines"), "unlock: everyone told the search stopped")
check(not Has(p1, "stopped looking") and Has(p1, "the SUD Queue is off and you are no longer in it"),
    "the queue gets its own line instead")
check(not U() and #SSM.JoinPool_GetPool() == 0, "fill stopped, queue emptied")
Run(5)
check(Count(m[1], "stopped looking") == 1, "told once")
Short(8)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(3)
LockTeams.TeamLock = false; Run(1)
check(not Has(m[1], "stopped looking"), "unlock before the announcement: nothing to take back")

-- v1.81: the ready room key does nothing for 3 s after the SUD Queue places someone.
Short(8)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21); Say(Admin, "!okq")
check(p1.team == kTeam1Index, "gap: placed")
PressF4(p1, true); PressF4(p1, false); Run(1); PressF4(p1, true)
check(p1.team == kTeam1Index, "F4 within 3 s of placement: stays on the team")
check(Count(p1, "You were just put on a team, so the ready room key does nothing for 3 seconds.") == 1, "told once")
Run(2.5)
PressF4(p1, true)
check(p1.team == kTeamReadyRoom, "after 3 s F4 works as usual")
Short(8)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21); Say(Admin, "!okq")
Gamerules:JoinTeam(p1, kTeamReadyRoom, true)
check(p1.team == kTeamReadyRoom, "a forced move in the grace still works")
Reset(); m, a = Teams(6)
p1 = NewPlayer("Pepito", kSpectatorIndex, 1100)
p2 = NewPlayer("Juancito", kTeamReadyRoom, 1100)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
Say(p1, "!readyq"); Say(p2, "!readyq")
check(p1.team ~= kSpectatorIndex and p2.team ~= kTeamReadyRoom, "pair: placed")
local p1Team = p1.team
PressF4(p1, true)
check(p1.team == p1Team and Has(p1, "the ready room key does nothing"), "pair: F4 right after placement does nothing")
check(m[1].team == kTeam1Index and (PressF4(m[1], true) or true) and m[1].team == kTeamReadyRoom, "players the queue did not place: F4 as usual")

-- Languages: no errors, right text.
for _, lang in ipairs({ "es", "pt" }) do
    Short(8)
    p1 = NewPlayer("P1", kSpectatorIndex, 1000)
    Say(p1, "!lang " .. lang); Say(Admin, "!lang " .. lang); Say(m[1], "!lang " .. lang)
    Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21)
    check(Has(p1, lang == "es" and "Falta un jugador en Marines. Para entrar, escribir !readyq o presionar la tecla de sala de espera (F4 por defecto). La elección llega al terminar la búsqueda."
        or "Falta um jogador nos Marines. Para entrar, digite !readyq ou aperte a tecla da sala de espera (F4 por padrão). A escolha sai quando a busca terminar."), lang .. ": ready ask names F4")
    local late = NewPlayer("Late", kSpectatorIndex, 1000)
    Say(late, "!lang " .. lang); Say(late, "!joinq"); Run(1.5)
    check(Has(late, lang == "es" and "ya cuenta como listo" or "já conta como pronto"), lang .. ": auto-ready line")
    check(Has(Admin, lang == "es" and "Diferencia promedio entre equipos" or "Diferença média entre os times"), lang .. ": admin line")
    Say(Admin, "!okq")
    check(Has(m[1], lang == "es" and "con la aprobación de A1" or "com a aprovação de A1"), lang .. ": done line")
end
-- v1.81b: action requests are green in chat and also come as an on-screen heading; status lines
-- stay magenta.
local function Green(player, pattern)
    for _, n in ipairs(Notified) do
        if n.client == player.client and n.text:find(pattern, 1, true) then return n.green end
    end
end
local function Headings(player)
    local out = {}
    for _, n in ipairs(Net) do
        if n.name == "SSM_Heading" and n.client == player.client then out[#out + 1] = n.data.text end
    end
    return out
end
local function HasHeading(player, text)
    for _, h in ipairs(Headings(player)) do if h == text then return true end end
    return false
end
Short(8, { config = { UnevenAutoSeconds = 0 } })
near = NewPlayer("Near", kSpectatorIndex, 1000); far = NewPlayer("Far", kSpectatorIndex, 1800)
Say(near, "!joinq"); Say(far, "!joinq"); Run(7.5)
check(Green(near, "Marines need a player. Type !readyq") == true, "green: the ready ask")
check(HasHeading(near, "Type !readyq or press F4 to join Marines"), "heading: the ready ask")
check(Green(m[1], "NS2 SUD is working on it") == false, "magenta: the public status line")
check(#Headings(m[1]) == 0, "no heading for status")
Say(near, "!readyq"); Run(21)
check(Green(near, "You are the closest match for Marines") == true and HasHeading(near, "You are the pick for Marines: waiting for an admin's !okq"), "green + heading: the pick")
check(Green(Admin, "Near is the closest elo match") == true and Green(Admin, "Type !okq to approve") == true, "green: the admins' lines")
check(HasHeading(Admin, "Near is the pick for Marines: type !okq to approve"), "heading: the admins' !okq")
check(Green(far, "to be the backup") == true and HasHeading(far, "Type !readyq or press F4 to be the backup"), "green + heading: the backup ask")
check(Green(near, "You are ready") == false, "magenta: a reply that needs nothing more")
Say(Admin, "!okq")
check(Green(m[1], "Near joined Marines from the SUD Queue") == false, "magenta: the result")
Reset(); m, a = Teams(6)
p1 = NewPlayer("Pepito", kSpectatorIndex, 1100); p2 = NewPlayer("Juancito", kTeamReadyRoom, 1100)
Say(p1, "!joinq"); Say(p2, "!joinq"); Run(1.5)
check(Green(p1, "Type !readyq within 30 seconds") == true and #Headings(p1) == 1 and Headings(p1)[1]:find("Type !readyq within 30 seconds to join ", 1, true) == 1, "green + heading: the pair offer")
Short(8); local bench = NewPlayer("Bench", kSpectatorIndex, 1000); Run(8)
check(Green(bench, "Press the ready room key (default F4) or type !joinq") == true and #Headings(bench) == 1
    and Headings(bench)[1] == "Marines need a player: press F4 or type !joinq", "green, and a heading the first time: the bench hint")
Run(31)
check(Count(bench, "Press the ready room key (default F4) or type !joinq") == 2 and #Headings(bench) == 1, "the repeat: chat only")
Say(p1, "!lang es"); Short(8)
p1 = NewPlayer("P1", kSpectatorIndex, 1000); Say(p1, "!lang es"); Say(p1, "!joinq"); Run(7.5)
check(HasHeading(p1, "Para entrar en Marines, escribir !readyq o presionar F4"), "heading in the player's language")

-- v1.81b (author 2026-12-07): A, the best match, is a spectator outside the SUD Queue; B and C are
-- queued and ready at once. A is asked to join, admins hear when the pick comes, and the 20 s wait
-- runs only while someone outside the queue could still join.
Short(8)
local B = NewPlayer("B", kSpectatorIndex, 1600); local C = NewPlayer("C", kSpectatorIndex, 1700)
local A = NewPlayer("A", kSpectatorIndex, 1000)
Say(B, "!joinq"); Say(C, "!joinq"); Run(7.5)
Say(B, "!readyq"); Say(C, "!readyq")
check(Has(A, "Marines need a player. Press the ready room key (default F4) or type !joinq") and HasHeading(A, "Marines need a player: press F4 or type !joinq"),
    "A: asked to join, with a heading, though B and C are ready")
check(not Has(B, "or type !joinq to join the SUD Queue"), "B: in the queue, not asked to join it")
check(Count(Admin, "Admins: in 20 seconds you will be asked to approve who joins, with !okq") == 1, "admins: told when the pick comes (v1.82)")
Run(13)
check(not Shown(), "20 s: still searching")
Run(1.5)
Say(A, "!joinq"); Run(1)
check(U().ready[A.client.steamId] and not Shown(), "A joins: ready at once; m[8] could still join, so the search goes on")
Run(5)
check(Shown() and Shown().name == "A", "search over: A, the closest match, is the pick")
check(not Has(Admin, "the pick is shown in"), "v1.82: no admin timing lines, the status line shows it")

-- Everyone on the bench is queued but not all ready: the whole search (v1.82, author: "When every
-- possible joiner is already queued AND READY, show it early").
Short(8)
B = NewPlayer("B", kSpectatorIndex, 1600); C = NewPlayer("C", kSpectatorIndex, 1700)
Say(B, "!joinq"); Say(C, "!joinq"); Say(m[8], "!joinq"); Run(7.5)
Say(B, "!readyq"); Run(1.5)
check(not Shown(), "everyone queued, not all ready: still searching")
Say(C, "!readyq"); Say(m[8], "!readyq"); Run(1.5)
check(Shown() and Shown().name == m[8].name, "everyone queued and ready: the search ends early (the closest match)")

-- The last one outside joins during the wait: shown then.
Short(8)
B = NewPlayer("B", kSpectatorIndex, 1600)
Say(B, "!joinq"); Run(7.5); Say(B, "!readyq"); Run(4)
check(not Shown(), "m[8] outside: waiting")
Say(m[8], "!joinq"); Run(1.5)
check(Shown() ~= nil, "the last one outside joined: the pick shows at once")

-- Someone whose own body is held does not count as able to join.
Short(8)
SSM.SavedPlayers_IsHeld = function(id) return id == 9000 end
B = NewPlayer("B", kSpectatorIndex, 1600)
Say(B, "!joinq"); Run(7.5); Say(B, "!readyq"); Run(1.5)
check(Shown() and Shown().name == "B", "a held body's owner on the bench is not waited for")

-- v1.81b: the scoreboard marks during the uneven fill.
Short(8)
near = NewPlayer("Near", kSpectatorIndex, 1000); far = NewPlayer("Far", kSpectatorIndex, 1800)
Say(near, "!joinq"); Say(far, "!joinq"); Run(1.5)
check(not LastQueue():find("[ru]"), "marks: plain SUD Queue before anyone is asked")
Run(6)
check(LastQueue():find("," .. near.client.id .. "u,", 1, true) and LastQueue():find("," .. far.client.id .. "u,", 1, true), "marks: asked players unready")
Say(near, "!readyq"); Run(1)
check(LastQueue():find("," .. near.client.id .. "r,", 1, true), "marks: ready")
m[8].team = kTeam1Index; Run(1.5)
check(not LastQueue():find("[ru]"), "marks: gone when the teams are even")
local late = NewPlayer("Late", kSpectatorIndex, 1000)
m[8].team = kSpectatorIndex; Run(7.5); Say(late, "!joinq"); Run(1)
check(LastQueue():find("," .. late.client.id .. "r,", 1, true), "marks: joined for the gap, ready at once")

-- v1.81a (author 2026-12-07, after an 8v8 where an !afkq place stayed empty): an early !okq is
-- kept, the pick joins on their own after 20 s within the limit, the queue is asked for a backup,
-- and the pick pressing the key again is told it is the pick.
Reset(true)
check(Files["SSM_JoinPool.json"].UnevenAutoSeconds == 20, "config: UnevenAutoSeconds 20 by default")
local kAuto = { UnevenAutoSeconds = 20, MaxDifference = 95 }

Short(8, { config = kAuto })
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21)
check(Shown() and Shown().name == "P1", "timeout: picked")
Run(15)
check(#Joins == 0, "timeout: nobody joins before 20 s")
Run(6)
check(p1.team == kTeam1Index and Has(m[1], "P1 joined Marines from the SUD Queue. Elo difference now: 0."), "timeout: no !okq in 20 s, the pick joins")

Short(8, { config = kAuto })
p1 = NewPlayer("Strong", kSpectatorIndex, 5000)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21); Run(40)
check(#Joins == 0, "timeout: a gap past 95 still waits for an admin")
Say(Admin, "!okq")
check(p1.team == kTeam1Index, "and !okq still lets them in")

Short(8, { config = kAuto }); m[8].team = kTeam1Index; Hold(m[8], 9000, "Skulk"); Run(30)
p1 = NewPlayer("Ktre", kSpectatorIndex, 1000)
PressF4(p1, false); Run(21)
check(Shown() and Shown().body, "timeout, [D/C] body: picked")
MaxPlayers = 16; Run(40)
check(#Joins == 0, "timeout: never into a [D/C] body")
NoHold()

Short(8, { config = kAuto }); m[8].team = kTeam1Index; Hold(m[8], 9000, "Skulk", true); Run(30)
p1 = NewPlayer("Ktre", kSpectatorIndex, 1000)
PressF4(p1, false); Run(1.5)
check(Shown() and Shown().body and Has(Admin, "They would take over [AFK] Juan (Skulk)."), "timeout, [AFK] body: picked")
MaxPlayers = 16; Run(20)
check(p1.team == kTeam1Index, "timeout: into an [AFK] body")
NoHold()

Short(8, { config = { UnevenAutoSeconds = 0 } })
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21); Run(60)
check(#Joins == 0, "UnevenAutoSeconds 0: always waits for !okq")

-- !okq before the search is over (v1.82, author 2026-12-07: "the !okq should only work after 25
-- seconds have passed"): refused with the time left, and not kept (the v1.81a early !okq is gone).
Short(8)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(7.5)
Say(Admin, "!okq")
check(Has(Admin, "No pick yet: the search ends in 20 seconds. Type !okq again then.") and #Joins == 0, "early !okq: refused with the time left")
Say(p1, "!readyq"); Run(21)
check(Shown() and Shown().name == "P1" and #Joins == 0, "early !okq: not kept, the pick waits for a new one")
Say(Admin, "!okq")
check(p1.team == kTeam1Index and Has(m[1], "P1 joined Marines from the SUD Queue, approved by A1."), "the !okq after the search lets them in")

Short(8)
Run(2); Say(Admin, "!okq")
check(Has(Admin, "No pick yet: the search ends in 24 seconds"), "!okq inside the first 5 s: the whole wait counted")

Reset(); m, a = Teams(6); ShineUsers[a[1].client] = { Group = "Mod" }; Run(8)
Say(a[1], "!okq")
check(Has(a[1], "no join waiting for approval"), "even teams: !okq still has nothing to approve")
ShineUsers = {}

-- Backup.
Short(8)
near = NewPlayer("Near", kSpectatorIndex, 1000); far = NewPlayer("Far", kSpectatorIndex, 1800)
Say(near, "!joinq"); Say(far, "!joinq"); Run(7.5); Say(near, "!readyq"); Run(21)
local kBackup = "Near is the pick for Marines. Type !readyq or press the ready room key (default F4) to be the backup if they can't join."
check(Shown().name == "Near" and Count(far, kBackup) == 1, "backup: the not-ready queue is asked with the pick")
check(not Has(near, "to be the backup"), "backup: not the pick")
Say(near, "!readyq")
check(Count(near, "You are still the closest match for Marines. Waiting for an admin to approve.") == 1
    and Count(near, "You are ready") == 1, "the pick readying again: told they are the pick")
Run(30)
check(Count(far, kBackup) == 2, "backup: asked again with the repeat")
Say(far, "!readyq")
check(U().ready[far.client.steamId] and Count(far, "You are ready") == 1, "backup: ready")
Run(30)
check(Count(far, kBackup) == 2, "backup: a ready backup is not asked again")
Say(near, "!exitq"); Run(1.5)
check(Shown() and Shown().name == "Far", "backup: the pick leaves, the backup is the pick")
Short(8, { config = { F4JoinsQueue = false } })
near = NewPlayer("Near", kSpectatorIndex, 1000); far = NewPlayer("Far", kSpectatorIndex, 1800)
Say(near, "!joinq"); Say(far, "!joinq"); Run(7.5); Say(near, "!readyq"); Run(21)
check(Has(far, "Near is the pick for Marines. Type !readyq to be the backup"), "backup: F4JoinsQueue false names only !readyq")

ShineUsers = {}

-- v1.82 ---------------------------------------------------------------------------------------
local function StatusTo(player)
    local last
    for _, n in ipairs(Net) do
        if n.name == "SSM_QueueStatus" and n.client == player.client then last = n.data end
    end
    return last
end
local function HeadingData(player, text)
    for _, n in ipairs(Net) do
        if n.name == "SSM_Heading" and n.client == player.client and n.data.text == text then return n.data end
    end
end

-- The defaults: 25 s search, then the pick; the status line counts it down for everyone.
local kDefaults = { UnevenSearchSeconds = 25, UnevenAllReadySeconds = 2 }
Short(8, { config = kDefaults })
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq"); Run(6)
check(StatusTo(m[1]) == nil or StatusTo(m[1]).text == "", "status: nothing before the search is announced")
Run(2)
local st = StatusTo(m[1])
check(st and st.text == "SUD Queue - Finding a Replacement in %ds" and st.seconds > 24 and st.seconds <= 25, "status: the countdown, to everyone (players on teams too)")
check(StatusTo(p1) and StatusTo(p1).text == st.text, "status: the queue sees it too")
Say(p1, "!readyq"); Run(18)
check(not Shown() and StatusTo(m[1]).text:find("Finding", 1, true), "status: still counting 18 s in")
check(StatusTo(m[1]).seconds <= 10.01, "status: re-sent so it stays in step")
Run(7)
check(Shown() and Shown().name == "P1", "25 s after the announcement: the pick")
check(StatusTo(m[1]).text == "SUD Queue - Waiting for an admin's !okq", "status: waiting for the !okq")
Say(Admin, "!okq")
Run(1)
check(p1.team == kTeam1Index and StatusTo(m[1]).text == "", "status: hidden once the teams are even")

-- Everyone who could join is queued and ready: "All specs are ready" for 2 s, then the pick.
Short(8, { config = kDefaults })
B = NewPlayer("B", kSpectatorIndex, 1600)
Say(B, "!joinq"); Say(m[8], "!joinq"); Run(7.5)
Say(B, "!readyq"); Run(1)
check(not Shown() and StatusTo(m[1]).text:find("Finding", 1, true), "one not ready: still searching")
Say(m[8], "!readyq"); Run(1)
check(not Shown() and StatusTo(m[1]).text == "SUD Queue - All specs are ready", "all ready: the flash first")
local okqEarly = Say(Admin, "!okq")
check(#Joins == 0 and Has(Admin, "No pick yet"), "during the flash: !okq still refused")
Run(2)
check(Shown() ~= nil and StatusTo(m[1]).text == "SUD Queue - Waiting for an admin's !okq", "then the pick, about 2 s later")

-- Someone outside comes along during the flash: back to the countdown.
Short(8, { config = kDefaults })
B = NewPlayer("B", kSpectatorIndex, 1600)
Say(B, "!joinq"); Say(m[8], "!joinq"); Run(7.5)
Say(B, "!readyq"); Say(m[8], "!readyq"); Run(1)
check(StatusTo(m[1]).text == "SUD Queue - All specs are ready", "flash")
local newcomer = NewPlayer("New", kSpectatorIndex, 1000); Run(2)
check(not Shown() and StatusTo(m[1]).text:find("Finding", 1, true), "a new spectator: the search goes on")

-- The admins' heading: green, with the team averages after joining under it; the pick's is magenta.
Short(8, { config = { UnevenAutoSeconds = 0 } })
p1 = NewPlayer("P1", kSpectatorIndex, 1400)
Say(p1, "!joinq"); Run(7.5); Say(p1, "!readyq"); Run(21)
local hd = HeadingData(Admin, "P1 is the pick for Marines: type !okq to approve")
-- Marines (7*1000 + 1400)/8 = 1050, Aliens 1000.
check(hd and hd.status == false and hd.sub == "After joining: {1}Marines 1050{0} vs {2}Aliens 1000{0} ({1}+50 Marines{0})", "admins: green heading, elo line under it, team parts marked (v1.91): " .. tostring(hd and hd.sub))

-- v1.91: how the client splits that line into colored parts (JoinPool/Shared.lua).
do
    local register = Shared.RegisterNetworkMessage
    Shared.RegisterNetworkMessage = function() end
    dofile("source/lua/SSM/JoinPool/Shared.lua")
    Shared.RegisterNetworkMessage = register
    local function Flat(parts)
        local out = {}
        for i, part in ipairs(parts) do out[i] = part[1] .. "|" .. tostring(part[2]) end
        return table.concat(out, ";")
    end
    check(Flat(SSM_JoinPool_ColorParts(hd.sub)) == "After joining: |nil;Marines 1050|1; vs |nil;Aliens 1000|2; (|nil;+50 Marines|1;)|nil",
        "parts: magenta, blue, magenta, yellow, magenta, blue, magenta: " .. Flat(SSM_JoinPool_ColorParts(hd.sub)))
    check(Flat(SSM_JoinPool_ColorParts("plain text")) == "plain text|nil", "no marks: one magenta part")
    check(#SSM_JoinPool_ColorParts("") == 0, "empty: no parts")
    check(Flat(SSM_JoinPool_ColorParts("{2}Aliens 900{0}")) == "Aliens 900|2", "marks at both ends: no empty parts")
    check(Flat(SSM_JoinPool_ColorParts("a {x} b")) == "a {x} b|nil", "other braces stay text")
end
-- The elo line takes three parts, already marked, in every language.
check(SSM.Text("en", "joinpool_heading_okq_elo", "{1}Marines 1000{0}", "{2}Aliens 1000{0}", "0") == "After joining: {1}Marines 1000{0} vs {2}Aliens 1000{0} (0)", "the three languages take three parts")
check(SSM.Text("es", "joinpool_heading_okq_elo", "A", "B", "C") == "Al entrar: A vs B (C)" and SSM.Text("pt", "joinpool_heading_okq_elo", "A", "B", "C") == "Depois de entrar: A vs B (C)", "Spanish and Portuguese")
local hp = HeadingData(p1, "You are the pick for Marines: waiting for an admin's !okq")
check(hp and hp.status == true and hp.sub == "", "the pick: a magenta (status) heading")
local ha = HeadingData(m[8], "Marines need a player: press F4 or type !joinq")
check(ha and ha.status == false, "join ask: green")

-- The pick cannot approve themselves; with no other admin they count as none.
Short(8, { config = { UnevenAutoSeconds = 0 } })
local adminPick = NewPlayer("AdminPick", kSpectatorIndex, 1000)
ShineUsers[adminPick.client] = { Group = "Mod" }
Say(adminPick, "!joinq"); Run(7.5); Say(adminPick, "!readyq"); Run(21)
check(Shown() and Shown().name == "AdminPick", "an admin can be the pick")
check(not HasHeading(adminPick, "AdminPick is the pick for Marines: type !okq to approve"), "the pick is not asked to approve themselves")
Say(adminPick, "!okq")
check(#Joins == 0 and Has(adminPick, "You are the pick, so another admin has to approve."), "the pick's own !okq: refused")
Say(Admin, "!okq")
check(adminPick.team == kTeam1Index, "another admin approves")
Short(8, { admin = false, config = { UnevenAutoSeconds = 0 } })
adminPick = NewPlayer("AdminPick", kSpectatorIndex, 1000)
ShineUsers[adminPick.client] = { Group = "Mod" }
Say(adminPick, "!joinq"); Run(7.5); Say(adminPick, "!readyq"); Run(21)
check(adminPick.team == kTeam1Index, "the pick is the only admin: joins as with no admin online")

-- A round reset tells the queue it was cleared.
Reset(); m, a = Teams(6)
p1 = NewPlayer("P1", kSpectatorIndex, 1000)
Say(p1, "!joinq")
NS2Gamerules.ResetGame(Gamerules)
check(#SSM.JoinPool_GetPool() == 0 and Has(p1, "The round was reset, so the SUD Queue was cleared."), "reset: queue cleared and told")
local resetLines = Count(p1, "The round was reset")
NS2Gamerules.ResetGame(Gamerules)
check(Count(p1, "The round was reset") == resetLines, "reset with nobody queued: nothing said")

-- A player who just left their team with F4 (Saved Players held their body and made them a
-- spectator, the game's handler running first) is not queued by the same key press.
Reset(); m, a = Teams(6)
local leaver = m[1]
leaver.team = kSpectatorIndex
SSM.SavedPlayers_LeftByKey = function(client) return client == leaver.client end
Hooks.Console_rr(leaver.client)
check(not InPool(leaver) and leaver.team == kSpectatorIndex, "left the team with F4: spectating, not queued")
SSM.SavedPlayers_LeftByKey = nil
PressF4(leaver, false)
check(InPool(leaver), "a later F4 from spectator queues them as usual")

ShineUsers = {}

-- Every new text exists in all three languages with the same placeholders.
do
    local f = io.open("source/lua/SSM/Strings.lua", "rb"); local src = f:read("*a"); f:close()
    local texts = {}
    for l, key, text in src:gmatch('\n(%a%a)%.([%w_]+) ?= ?"([^"\r\n]*)"') do
        texts[key] = texts[key] or {}; texts[key][l] = text
    end
    local function Places(text) local out = {} for p in (text or "none"):gmatch("%%[%a%%]") do out[#out + 1] = p end return table.concat(out) end
    local bad = {}
    for key, t in pairs(texts) do
        if key:find("^joinpool_uneven") or key:find("^joinpool_ok") or key:find("^joinpool_heading") or key:find("^joinpool_status") or key:find("^afk_") or key == "joinpool_reset" or key == "joinpool_added_wait" or key == "cmd_okq" or key == "cmd_ready" then
            if not (t.en and t.es and t.pt) or Places(t.en) ~= Places(t.es) or Places(t.en) ~= Places(t.pt) then bad[#bad + 1] = key end
        end
    end
    check(#bad == 0, "texts match in en, es and pt: " .. table.concat(bad, ", "))
end

print(string.format("%d passed, %d failed", passes, failures))
if failures > 0 then os.exit(1) end
