-- Logic test for the Player Menu (v1.62), run outside the game against the real mod files:
--   lua test/playermenu.lua        (from the repo root)
--
-- Stubs only the engine, vanilla and Shine globals the files touch. Proves who gets a request and
-- whose ping is shown, the saved mutes and the menu's buttons; it says nothing about a real game
-- (how the menu looks, the shout's sound entity, the order network messages arrive in).

local kServerFile = "source/lua/SSM/PlayerMenu/Server.lua"
local kClientFile = "source/lua/SSM/PlayerMenu/Client.lua"

local failures, passes = 0, 0
local function check(condition, label)
    if condition then
        passes = passes + 1
    else
        failures = failures + 1
        print("FAIL: " .. label)
    end
end

-- Shared stubs --------------------------------------------------------------------------------

local Now, SystemTime = 100, 1000000
local kYear = 365 * 24 * 3600
local Hooks, MessageHooks, Sent, Logged = {}, {}, {}, {}

Event = { Hook = function(name, fn)
    local previous = Hooks[name]
    Hooks[name] = previous and function(...) previous(...) fn(...) end or fn
end }
Shared = {
    GetTime = function() return Now end,
    GetSystemTime = function() return SystemTime end,
    Message = function(text) Logged[#Logged + 1] = text end
}
function Class_ReplaceMethod(className, methodName, method)
    local original = _G[className][methodName]
    assert(original, className .. "." .. methodName)
    _G[className][methodName] = method
    return original
end

local kVoices = { "None", "Ping", "RequestWeld", "MarineRequestMedpack", "MarineTaunt", "Mac_RequestAmmo",
    "AlienRequestHealing", "AlienRequestDrifter", "MarineCovering" }
kVoiceId = {}
for i, name in ipairs(kVoices) do
    kVoiceId[name], kVoiceId[i] = i, name
end
local SoundData = {
    [kVoiceId.Ping] = {},
    [kVoiceId.RequestWeld] = { Sound = "weld", SoundFemale = "weld_female" },
    [kVoiceId.MarineRequestMedpack] = { Sound = "medpack", SoundFemale = "medpack_female" },
    [kVoiceId.MarineTaunt] = { Sound = "taunt" },
    [kVoiceId.Mac_RequestAmmo] = { Sound = "mac_ammo" },
    [kVoiceId.AlienRequestHealing] = { Sound = "need_healing" },
    [kVoiceId.AlienRequestDrifter] = { Sound = "follow_me" },
    [kVoiceId.MarineCovering] = { Sound = "covering" }
}
function GetVoiceSoundData(id) return SoundData[id] end
function EnumToString(enum, id) return enum[id] or "nil" end
kCommanderPingDuration = 15
function Vector(x, y, z)
    if type(x) == "table" then return { x = x.x, y = x.y, z = x.z } end
    return { x = x, y = y, z = z }
end

-- Server --------------------------------------------------------------------------------------

local Clients = {}

local function NewPlayer(id, team, virtual)
    local client = { GetId = function() return id end, GetIsVirtual = function() return virtual == true end }
    local player = { client = client, team = team, muted = {},
        GetClientIndex = function() return id end,
        GetClientMuted = function(self, index) return self.muted[index] == true end,
        SetClientMuted = function(self, index, muted) self.muted[index] = muted end }
    Clients[id] = client
    return player
end

Server = {
    HookNetworkMessage = function(name, fn) MessageHooks[name] = fn end,
    GetClientById = function(id) return Clients[id] end,
    GetOwner = function(player) return player.client end,
    SendNetworkMessage = function(client, name, message, reliable)
        Sent[#Sent + 1] = { client = client, name = name, message = message, reliable = reliable }
    end
}

local comm, medic, spammer, bot
local Team, gamerules, heard, hearError, voiceError
local Gagged = {}

local function LoadServer()
    Hooks, MessageHooks, Sent, Logged, Clients, Gagged = {}, {}, {}, {}, {}, {}
    hearError, voiceError = nil, nil
    comm, medic, spammer = NewPlayer(1, 1), NewPlayer(2, 1), NewPlayer(3, 1)
    bot = NewPlayer(4, 1, true)
    Team = { pingTime = 0, commander = comm, players = { comm, medic, spammer, bot },
        GetCommander = function(self) return self.commander end,
        ForEachPlayer = function(self, fn) for _, p in ipairs(self.players) do fn(p) end end }
    PlayingTeam = {
        GetCommanderPingTime = function(self) return self.pingTime end,
        SetCommanderPing = function(self, position)
            if self.pingTime + 3 < Now then self.pingTime, self.position = Now, position end
        end }
    setmetatable(Team, { __index = PlayingTeam })
    NS2Gamerules = { GetCanPlayerHearPlayer = function(self, listener, speaker)
        if hearError then error("hear") end
        if Gagged[speaker] then return false end
        return not listener:GetClientMuted(speaker:GetClientIndex())
    end }
    gamerules = setmetatable({}, { __index = NS2Gamerules })
    -- The game's: the alert (and its sound) to every teammate who can hear the speaker.
    function CreateVoiceMessage(player, voiceId)
        heard = {}
        if voiceError then error("voice") end
        if voiceId == kVoiceId.Ping then
            Team:SetCommanderPing("there")
            return
        end
        for _, p in ipairs(Team.players) do
            heard[p] = gamerules:GetCanPlayerHearPlayer(p, player)
        end
    end
    dofile(kServerFile)
    for _ = 1, 9 do Hooks.UpdateServer() end
end

local function Mute(listener, index, muted)
    MessageHooks.SSM_RequestMute(listener.client, { clientIndex = index, muted = muted })
end
local function Hear(listener, speaker, voiceId)
    CreateVoiceMessage(speaker, voiceId)
    return heard[listener]
end

LoadServer()
local gameVoice = CreateVoiceMessage
Hooks.UpdateServer()
check(CreateVoiceMessage ~= gameVoice, "server hooks go in at the tenth update, after Shine's")
local hookedVoice = CreateVoiceMessage
Hooks.UpdateServer()
check(CreateVoiceMessage == hookedVoice, "server hooks go in once")

local medpack = kVoiceId.MarineRequestMedpack
check(Hear(comm, spammer, medpack) == true, "no mutes: the commander gets the request")
Mute(comm, 3, true)
check(Hear(comm, spammer, medpack) == false, "muted: the commander does not get the request")
check(heard[medic] == true, "muted by one player: the others still get it")
for _, name in ipairs({ "RequestWeld", "Mac_RequestAmmo", "AlienRequestHealing", "AlienRequestDrifter" }) do
    check(Hear(comm, spammer, kVoiceId[name]) == false, name .. " is a request")
end
for _, name in ipairs({ "MarineTaunt", "MarineCovering" }) do
    check(Hear(comm, spammer, kVoiceId[name]) == true, name .. " is not a request")
end
check(Hear(comm, medic, medpack) == true, "other players' requests still arrive")
check(gamerules:GetCanPlayerHearPlayer(comm, spammer) == true, "a request mute does not mute the voice")
Mute(comm, 3, false)
check(Hear(comm, spammer, medpack) == true, "unmuted: requests again")

comm.muted[3] = true
check(Hear(comm, spammer, medpack) == true, "voice muted only: requests still arrive")
check(comm.muted[3] == true, "the voice mute is put back")
check(gamerules:GetCanPlayerHearPlayer(comm, spammer) == false, "voice muted: no voice")
check(Hear(comm, spammer, kVoiceId.MarineTaunt) == false, "voice muted: other voice lines as the game has them")
Gagged[spammer] = true
check(Hear(comm, spammer, medpack) == false, "a gag still stops requests")
check(comm.muted[3] == true, "gagged: the voice mute is put back")
Gagged = {}
hearError = true
check(not pcall(CreateVoiceMessage, spammer, medpack) and comm.muted[3] == true, "an error puts the voice mute back")
hearError = nil
Mute(comm, 3, true)
check(Hear(comm, spammer, medpack) == false, "both muted: no requests")
comm.muted[3] = nil

voiceError = true
check(not pcall(CreateVoiceMessage, spammer, medpack), "an error in the game's code is passed on")
voiceError = nil
check(gamerules:GetCanPlayerHearPlayer(comm, spammer) == true, "after an error no request is left open")

Mute(spammer, 3, true)
check(Hear(spammer, spammer, medpack) == true, "nobody loses their own request")
Mute(comm, 99, true)
Clients[99] = true
check(Hear(comm, medic, medpack) == true, "an unknown client id is ignored")
local late = NewPlayer(99, 1)
Team.players[#Team.players + 1] = late
check(Hear(comm, late, medpack) == true, "a mute for someone not here is not kept for later")
Mute(bot, 3, true)
check(Hear(bot, spammer, medpack) == true, "bots have no mutes")

Hooks.ClientDisconnect(spammer.client)
check(Hear(comm, spammer, medpack) == true, "the mute goes with the muted player")
Mute(comm, 3, true)
Hooks.ClientDisconnect(comm.client)
check(Hear(comm, spammer, medpack) == true, "the mutes go with the player who set them")

for id = 100, 170 do
    NewPlayer(id, 1)
    Mute(comm, id, true)
end
local kept = 0
for id = 100, 170 do
    local p = NewPlayer(id, 1)
    Team.players = { comm, p }
    if Hear(comm, p, medpack) == false then kept = kept + 1 end
end
check(kept == 64, "a player can mute at most 64 others")

LoadServer()
Hooks.UpdateServer()
CreateVoiceMessage(medic, kVoiceId.Ping)
check(#Sent == 3 and Sent[1].name == "SSM_TeamPing" and Sent[1].reliable == true, "a ping: the team's three humans are told")
check(Sent[1].message.clientIndex == 2 and Sent[1].message.time == Now, "a voice menu ping: the player who pinged")
Sent = {}
Now = Now + 1
Team:SetCommanderPing("elsewhere")
check(#Sent == 0, "a ping the game refuses (too soon) is not announced")
Now = Now + 5
Team:SetCommanderPing("elsewhere")
check(#Sent == 3 and Sent[1].message.clientIndex == 1, "any other ping: the commander")
Sent, Now, Team.commander = {}, Now + 5, nil
Team:SetCommanderPing("start")
check(#Sent == 0 and Team.pingTime == Now, "no commander: nobody to name, the ping goes out")

-- Client --------------------------------------------------------------------------------------

Server, CreateVoiceMessage, NS2Gamerules, PlayingTeam = nil, nil, nil, nil

local SavedFiles, Infos, Opened, Commands, Locale_, realOpen, realClose = {}, {}, {}, {}, "enUS", io.open, io.close
local DecodeResult
json = {
    encode = function(data) DecodeResult = data return "json" end,
    decode = function(text) return text == "json" and DecodeResult or nil end
}
io.open = function(path, mode)
    if string.sub(path, 1, 9) ~= "config://" then return realOpen(path, mode) end
    return { path = path,
        write = function(_, text) SavedFiles[path] = text end,
        read = function() return SavedFiles[path] end }
end
io.close = function(file) if type(file) ~= "table" then return realClose(file) end end
function GetFileExists(path) return SavedFiles[path] ~= nil end
function GetSteamIdForClientIndex(index)
    for _, info in ipairs(Infos) do if info.clientId == index then return info.steamId end end
end
function ientitylist(list) return ipairs(list) end
Shared.GetEntitiesWithClassname = function() return Infos end
Shared.ConsoleCommand = function(text) Commands[#Commands + 1] = text end
local strings = { SB_MENU_STEAM_PROFILE = "Steam profile", SB_MENU_MUTE_TEXT = "Mute text", SB_MENU_UNMUTE_TEXT = "Unmute text" }
Locale = { ResolveString = function(key) return strings[key] or key end }
Client = {
    HookNetworkMessage = function(name, fn) MessageHooks[name] = fn end,
    SendNetworkMessage = function(name, message) Sent[#Sent + 1] = { name = name, message = message } end,
    GetSteamId = function() return 5001 end,
    GetOptionString = function() return Locale_ end,
    ShowWebpage = function(url) Opened[#Opened + 1] = url end
}

local function LoadClient()
    Hooks, MessageHooks, Sent, Logged, Commands, Opened = {}, {}, {}, {}, {}, {}
    TeamInfo = { GetPingTime = function(self) return self.time end, GetPingPosition = function(self) return self.position end }
    SoundEffect = { GetSoundName = function(self) return self.sound end, GetParent = function(self) return self.parent end }
    for _, method in ipairs({ "OnUpdate", "OnProcessMove", "OnProcessSpectate" }) do
        SoundEffect[method] = function(self) self.played = (self.played or 0) + 1 end
    end
    GUIScoreboard = nil
    Infos = { { clientId = 1, steamId = 5001 }, { clientId = 2, steamId = 5002 }, { clientId = 3, steamId = 5003 },
        { clientId = 4, steamId = 0 } }
    dofile(kClientFile)
    Hooks.UpdateClient()
end
local function Tick(seconds)
    Now = Now + (seconds or 1.1)
    Hooks.UpdateClient()
end
local SetMuted
local function Start()
    SavedFiles = {}
    LoadClient()
    SetMuted = SSM_PlayerMenu.SetMuted
end

-- Mutes.
Start()
check(SSM_GetPingsMuted(2) == false, "nobody is ping muted to start with")
SetMuted("pings", 5002, true)
check(SSM_GetPingsMuted(2) == true and SSM_GetPingsMuted(3) == false, "a ping mute is that player's only")
check(SSM_PlayerMenu.IsMuted("requests", 2) == false, "a ping mute is not a request mute")
check(SSM_GetPingsMuted(nil) == false and SSM_GetPingsMuted(77) == false, "unknown players are not muted")
SetMuted("pings", 0, true)
SetMuted("pings", 5001, true)
check(SSM_GetPingsMuted(4) == false and SSM_GetPingsMuted(1) == false, "bots and oneself cannot be muted")
check(#Sent == 0, "ping mutes stay on this machine")
LoadClient()
check(SSM_GetPingsMuted(2) == true, "mutes are kept across a map change")
SystemTime = SystemTime + 6 * 3600 + 10
check(SSM_GetPingsMuted(2) == true, "still muted after 6 hours (v1.82a: until unmuted)")
SystemTime = SystemTime + 10 * kYear
check(SSM_GetPingsMuted(2) == true, "and after 10 years")
LoadClient()
check(SSM_GetPingsMuted(2) == true, "and after loading again")
SetMuted("pings", 5002, false)
LoadClient()
check(SSM_GetPingsMuted(2) == false, "until unmuted")
SavedFiles["config://SSM_Mutes.json"] = "broken"
LoadClient()
check(#Logged == 0 and SSM_GetPingsMuted(2) == false, "a broken file starts empty")

-- Mutes kept until unmuted (v1.82a): ours from before, and the game's voice and text mutes.
Start()
DecodeResult = { pings = { ["5003"] = SystemTime + 3600 }, requests = { ["5002"] = SystemTime - 5 } }
SavedFiles["config://SSM_Mutes.json"] = "json"
LoadClient()
check(type(DecodeResult.pings) == "table" and (DecodeResult.pings["5003"] or 0) > SystemTime + 50 * kYear,
    "a 6-hour mute from before is saved again for good")
SystemTime = SystemTime + 7200
check(SSM_GetPingsMuted(3) == true and SSM_PlayerMenu.IsMuted("requests", 2) == false,
    "it outlasts its 6 hours; one already over stays over")

-- A stand-in for the game's Chat.lua: the same locals, kept 6 hours.
local kChatSource = [[
local mutedClients, mutedTextClients, mutedVoiceClients = {}, {}, {}
local mutedTime = 6 * 3600
local saves = 0
local function SaveMutedPlayers() saves = saves + 1 end
function ChatUI_SetClientMuted(index, setMute)
    mutedClients[index] = setMute
    local steamId = GetSteamIdForClientIndex(index)
    mutedVoiceClients[steamId] = mutedVoiceClients[steamId] or {}
    mutedVoiceClients[steamId].isMuted = setMute
    mutedVoiceClients[steamId].targetTime = setMute and Shared.GetSystemTime() + mutedTime or 0
    SaveMutedPlayers()
end
function ChatUI_SetSteamIdTextMuted(steamId, setMute)
    mutedTextClients[steamId] = mutedTextClients[steamId] or {}
    mutedTextClients[steamId].isMuted = setMute
    mutedTextClients[steamId].targetTime = setMute and Shared.GetSystemTime() + mutedTime or 0
    SaveMutedPlayers()
end
function ChatUI_GetVoiceChannelForClient(index) return mutedVoiceClients[GetSteamIdForClientIndex(index)] end
return { voice = mutedVoiceClients, text = mutedTextClients, saves = function() return saves end }
]]
local function LoadChat(wrapped)
    local chat = load(kChatSource, "@lua/Chat.lua")()
    if wrapped then
        for _, name in ipairs({ "ChatUI_SetClientMuted", "ChatUI_SetSteamIdTextMuted", "ChatUI_GetVoiceChannelForClient" }) do
            local inner = _G[name]
            _G[name] = function(...) return inner(...) end
        end
    end
    return chat
end
local function NoChat()
    ChatUI_SetClientMuted, ChatUI_SetSteamIdTextMuted, ChatUI_GetVoiceChannelForClient = nil, nil, nil
end
local function Forever(mute) return mute and mute.isMuted == true and mute.targetTime > SystemTime + 50 * kYear end

local chat = LoadChat()
chat.voice[5002] = { isMuted = true, targetTime = SystemTime + 3600 }
chat.voice[5004] = { isMuted = true, targetTime = SystemTime - 1 }
chat.text[5003] = { isMuted = true, targetTime = SystemTime + 100 }
chat.text[5005] = { isMuted = false, targetTime = 0 }
Start()
check(Forever(chat.voice[5002]) and Forever(chat.text[5003]), "the game's voice and text mutes still on are kept for good")
check(chat.voice[5004].targetTime == SystemTime - 1 and chat.text[5005].isMuted == false and chat.text[5005].targetTime == 0,
    "ones over or unmuted are left alone")
check(chat.saves() == 1, "and the game's file is saved once")
ChatUI_SetClientMuted(3, true)
ChatUI_SetSteamIdTextMuted(5002, true)
check(Forever(chat.voice[5003]) and Forever(chat.text[5002]), "new voice and text mutes are for good")
ChatUI_SetClientMuted(3, false)
check(chat.voice[5003].isMuted == false and chat.voice[5003].targetTime == 0, "unmuting still works")
local saves = chat.saves()
Hooks.LoadComplete()
Tick()
check(chat.saves() == saves, "running again changes nothing")
check(#Logged == 0, "nothing logged")

chat = LoadChat(true)
chat.text[5002] = { isMuted = true, targetTime = SystemTime + 3600 }
Start()
ChatUI_SetClientMuted(2, true)
check(Forever(chat.text[5002]) and Forever(chat.voice[5002]), "found through another mod's wrapper")

NoChat()
Start()
chat = LoadChat()
chat.voice[5003] = { isMuted = true, targetTime = SystemTime + 3600 }
Hooks.LoadComplete()
check(Forever(chat.voice[5003]) and #Logged == 0, "the game's chat loaded after the first update: done at load complete")

NoChat()
ChatUI_SetClientMuted = function() end
ChatUI_SetSteamIdTextMuted = function() end
Start()
Tick() Hooks.LoadComplete()
check(#Logged == 1 and Logged[1]:find("mute time was not found", 1, true), "a replaced Chat.lua: logged once, nothing breaks")

chat = LoadChat()
local realDebug = debug
debug = nil
Start()
debug = realDebug
ChatUI_SetClientMuted(3, true)
check(#Logged == 1 and Logged[1]:find("no debug library", 1, true) and not Forever(chat.voice[5003]),
    "no debug library: logged once, the game's 6 hours stay")
NoChat()

-- Telling the server about request mutes.
Start()
SetMuted("requests", 5003, true)
check(#Sent == 1 and Sent[1].name == "SSM_RequestMute" and Sent[1].message.clientIndex == 3 and Sent[1].message.muted == true,
    "a request mute is sent at once")
Tick() Tick()
check(#Sent == 1, "and only once")
SetMuted("requests", 5003, false)
check(#Sent == 2 and Sent[2].message.muted == false, "an unmute is sent")
SetMuted("requests", 5003, true)
LoadClient()
Tick()
check(#Sent == 1 and Sent[1].message.clientIndex == 3, "after a map change it is sent again")
table.remove(Infos, 3)
Tick()
Infos[#Infos + 1] = { clientId = 9, steamId = 5003 }
Tick()
check(#Sent == 2 and Sent[2].message.clientIndex == 9, "when they reconnect it is sent for their new id")
Infos[#Infos].steamId = 5009
Tick()
check(#Sent == 2, "someone else with that id is not muted")

-- Pings.
local function Info(time)
    return setmetatable({ time = time, position = Vector(time, 0, 0) }, { __index = TeamInfo })
end
local function Ping(info, index)
    info.time, info.position = Now, Vector(Now, 0, 0)
    if index then MessageHooks.SSM_TeamPing({ clientIndex = index, time = Now }) end
end
Start()
Now = 1000
local info = Info(0)
check(info:GetPingTime() == 0, "no ping yet: the game's answer")
Ping(info, 2)
check(info:GetPingTime() == 1000 and info:GetPingPosition().x == 1000, "no mutes: the ping shows at once")
SetMuted("pings", 5002, true)
check(info:GetPingTime() == 0, "muting takes the ping off the screen")
Now = 1005
Ping(info, 3)
check(info:GetPingTime() == 1005 and info:GetPingPosition().x == 1005, "another player's ping shows")
Now = 1010
Ping(info, 2)
check(info:GetPingTime() == 1005 and info:GetPingPosition().x == 1005, "a muted ping leaves the last one up")
Now = 1030
SetMuted("pings", 5002, false)
check(info:GetPingTime() == 1005, "unmuting later does not bring an old ping (and its sound) back")
Now = 1040
Ping(info, 2)
check(info:GetPingTime() == 1040, "unmuted: their pings show again")

SetMuted("pings", 5003, true)
check(info:GetPingTime() == 1040, "muting someone else does not touch the ping on screen")
Now = 1050
Ping(info, nil)
check(info:GetPingTime() == 1040, "with mutes, a ping waits to know whose it is")
MessageHooks.SSM_TeamPing({ clientIndex = 3, time = 1050.02 })
check(info:GetPingTime() == 1040, "it was the muted player's")
Now = 1060
Ping(info, nil)
check(info:GetPingTime() == 1040, "unknown: waits")
Now = 1060.6
check(info:GetPingTime() == 1060, "still unknown after half a second: shows")
Now = 1070
Ping(info, nil)
info:GetPingTime()
MessageHooks.SSM_TeamPing({ clientIndex = 2, time = 1070 })
check(info:GetPingTime() == 1070, "known and not muted: shows")

Start()
Now = 2000
info = Info(1995)
check(info:GetPingTime() == 1995, "a ping from before")
SetMuted("pings", 5002, true)
check(info:GetPingTime() == 1995, "muting someone does not hide a ping already up")

Start()
Now = 3000
SetMuted("pings", 5002, true)
info = Info(0)
Ping(info, 2)
check(info:GetPingTime() == 0 and info:GetPingPosition().x == 0, "the first ping of the round by a muted player: nothing")
SetMuted("pings", 5002, false)
check(info:GetPingTime() == 3000, "unmuted while it is still up: it shows")

-- Requests: the shout.
local function Shout(sound, index, notPlayer)
    local parent = index and { isa = function() return not notPlayer end, GetClientIndex = function() return index end }
    return setmetatable({ sound = sound, parent = parent, assetIndex = 7 }, { __index = SoundEffect })
end
Start()
local effect = Shout("medpack", 3)
effect:OnUpdate()
check(effect.played == 1, "no mutes: the shout plays")
SetMuted("requests", 5003, true)
for _, sound in ipairs({ "medpack", "medpack_female", "weld", "mac_ammo", "need_healing", "follow_me" }) do
    effect = Shout(sound, 3)
    effect:OnUpdate() effect:OnProcessMove() effect:OnProcessSpectate()
    check(effect.played == nil, sound .. " by a muted player does not play")
end
for _, sound in ipairs({ "taunt", "covering", "footstep" }) do
    effect = Shout(sound, 3)
    effect:OnUpdate() effect:OnProcessMove() effect:OnProcessSpectate()
    check(effect.played == 3, sound .. " still plays")
end
effect = Shout("medpack", 2)
effect:OnUpdate()
check(effect.played == 1, "other players' shouts play")
effect = Shout("medpack", 3, true)
effect:OnUpdate()
check(effect.played == 1, "the same sound on something that is not a player plays")
effect = Shout("medpack", nil)
effect:OnUpdate()
effect.parent = Shout("medpack", 3).parent
effect:OnUpdate()
check(effect.played == 1, "a sound without its player yet is checked again")
effect = Shout("medpack", 3)
effect.assetIndex = 0
effect:OnUpdate()
effect.assetIndex = 7
effect:OnUpdate()
check(effect.played == 1, "a sound not set yet is checked again")

-- The menu.
local Scoreboard, opensAs
local function Menu()
    local menu = { links = {}, shows = 0, visible = false }
    menu.background = { GetIsVisible = function() return menu.visible end }
    function menu:AddButton(text, bg, highlight, color, callback, index)
        local button = { link = { GetText = function() return text end, GetColor = function() return "white" end },
            bgColor = bg, bgHighlightColor = highlight, color = color, callback = callback }
        table.insert(self.links, index or #self.links + 1, button)
    end
    function menu:AddSeparator(name) self.links[#self.links + 1] = { isSeparator = true, name = name } end
    function menu:Show() self.visible, self.shows = true, self.shows + 1 end
    return menu
end
local function OpenPlayerMenu(scoreboard, extra)
    local menu, steamId = scoreboard.hoverMenu, GetSteamIdForClientIndex(scoreboard.hoverPlayerClientIndex)
    menu.links = {}
    menu:AddButton("Name", "none", "none", "white")
    menu:AddButton("Steam profile", "half", "bright", "white")
    if extra then menu:AddButton(extra, "half", "bright", "white") end
    if steamId ~= 5001 then
        menu:AddSeparator("muteOptions")
        menu:AddButton("Mute voice", "half", "bright", "white")
        menu:AddButton("Mute text", "half", "bright", "white")
    end
    menu:Show()
end
local function StartMenu()
    Start()
    GUIScoreboard = { SendKeyEvent = function(self)
        if opensAs then opensAs(self) end
        return "handled"
    end }
    Hooks.UpdateClient()
end
local function Click(index, opener)
    Scoreboard = setmetatable({ hoverMenu = Menu(), hoverPlayerClientIndex = index }, { __index = GUIScoreboard })
    opensAs = opener or OpenPlayerMenu
    return Scoreboard:SendKeyEvent("mouse", true)
end
local function Rows()
    local out = {}
    for _, entry in ipairs(Scoreboard.hoverMenu.links) do out[#out + 1] = entry.isSeparator and "-" or entry.link:GetText() end
    return table.concat(out, "|")
end
local function Press(text)
    for _, entry in ipairs(Scoreboard.hoverMenu.links) do
        if not entry.isSeparator and entry.link:GetText() == text then entry.callback() return true end
    end
    return false
end

StartMenu()
check(Click(2) == "handled", "the scoreboard's own answer is passed on")
check(Rows() == "Name|Steam profile|NS2Panel profile|-|Mute voice|Mute text|Mute pings|Mute requests", "the menu of another player: " .. Rows())
local panel = Scoreboard.hoverMenu.links[3]
check(panel.bgColor == "half" and panel.bgHighlightColor == "bright" and panel.color == "white", "the buttons look like the game's")
check(Scoreboard.hoverMenu.shows == 2, "the menu is placed again for its new size")
Press("NS2Panel profile")
check(Opened[1] == "https://ns2panel.com/player/5002", "NS2Panel opens that player's page")
opensAs = nil
Scoreboard:SendKeyEvent("mouse", false)
check(Rows() == "Name|Steam profile|NS2Panel profile|-|Mute voice|Mute text|Mute pings|Mute requests", "nothing is added twice")

Press("Mute pings")
check(SSM_GetPingsMuted(2) == true and not SSM_PlayerMenu.IsMuted("requests", 2), "Mute pings mutes the pings only")
Press("Mute requests")
check(SSM_PlayerMenu.IsMuted("requests", 2), "Mute requests mutes the requests")
Click(2)
check(Rows():find("Mute text|Unmute pings|Unmute requests", 1, true), "muted: the buttons unmute")
Press("Unmute pings")
check(SSM_GetPingsMuted(2) == false and SSM_PlayerMenu.IsMuted("requests", 2), "Unmute pings leaves the requests muted")
Click(3)
check(Rows():find("Mute pings|Mute requests", 1, true), "another player's buttons are their own")

Click(1)
check(Rows() == "Name|Steam profile|NS2Panel profile", "on yourself: only NS2Panel")
Click(4)
check(Rows() == "Name|Steam profile|-|Mute voice|Mute text", "bots: nothing added")
Click(2, function(s) OpenPlayerMenu(s, "NS2 Panel Profile") end)
check(Rows() == "Name|Steam profile|NS2 Panel Profile|-|Mute voice|Mute text|Mute pings|Unmute requests", "another mod's NS2Panel button is not repeated")
local opened = function(s) s.hoverMenu.links = {} s.hoverMenu:AddButton("Select a lifeform", "a", "b", "c") s.hoverMenu:Show() end
Click(2, opened)
check(Rows() == "Select a lifeform", "another mod's menu is left alone")
Click(2, function(s)
    s.hoverMenu:AddButton("Name", "n", "n", "w")
    s.hoverMenu:AddButton("Steam profile", "n", "n", "w")
    s.hoverMenu:Show()
end)
check(Rows() == "Name|Steam profile|NS2Panel profile|-|Mute pings|Unmute requests", "no Mute text in the menu: the mutes get their own block")
check(#Logged == 0, "no errors")

-- Sud Allow.
StartMenu()
Click(2)
check(not Rows():find("Sud Allow", 1, true), "no status from the server: no Sud Allow button")
local function Status(allowed, other) MessageHooks.SSM_AllowStatus({ allowed = allowed, other = other }) end
Status("", "1")
Click(2)
check(Rows():find("Mute requests|-|Sud Allow", 1, true), "a player in no group: Sud Allow")
Press("Sud Allow")
check(Commands[1] == "sud_allow 5002", "it runs sud_allow with their ID")
Status("2", "1")
Click(2)
check(Rows():find("|-|Remove Sud Allow", 1, true), "in the allow group: Remove Sud Allow")
Press("Remove Sud Allow")
check(Commands[2] == "sud_disallow 5002", "it runs sud_disallow with their ID")
Status("", "1,2")
Click(2)
check(not Rows():find("Sud Allow", 1, true), "in another group: no button")
Click(1)
check(not Rows():find("Sud Allow", 1, true), "not on yourself")
Status("", "")
Click(1)
check(not Rows():find("Sud Allow", 1, true), "not on yourself, in no group either")
Now = Now + 14
Click(2)
check(Rows():find("Sud Allow", 1, true), "a status under 15 s old counts")
Now = Now + 2
Click(2)
check(not Rows():find("Sud Allow", 1, true), "an old status does not (no longer an admin)")

-- Languages.
Locale_ = "esES"
Click(2)
check(Rows():find("Perfil de NS2Panel", 1, true) and Rows():find("Silenciar pings|Silenciar pedidos", 1, true), "Spanish")
Locale_ = "ptBR"
Click(2)
check(Rows():find("Perfil no NS2Panel", 1, true) and Rows():find("Desativar pings|Desativar pedidos", 1, true), "Portuguese")
Locale_ = "deDE"
Click(2)
check(Rows():find("NS2Panel profile", 1, true), "any other language: English")
check(#Logged == 0, "no errors at the end")

print(string.format("%d passed, %d failed", passes, failures))
os.exit(failures == 0 and 0 or 1)
