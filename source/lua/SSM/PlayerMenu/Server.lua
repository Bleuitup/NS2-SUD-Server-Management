-- Player Menu - server side (v1.62, author 2026-11-29): what the scoreboard menu's "Mute requests"
-- and "Mute pings" need from the server. Each player's mutes only change what they get themselves.
--
--   * Requests (medpack, ammo, order, structure, mist, drifter, harvester, weld, healing): the
--     game sends the commander's alert and its sound to one player at a time, and asks
--     GetCanPlayerHearPlayer each time. While a request is being sent, that answer follows the
--     listener's request mutes and not their voice mutes (author: the mutes are separate). Gags
--     and the rest of the game's and Shine's rules still apply. The shout itself is an entity
--     everyone nearby gets, so the client drops that one.
--   * Pings: the game keeps one ping per team and does not say whose it is, so the team is told.

local kMaxMutes = 64

local RequestMutes = {}   -- [listener's client id] = { [speaker's client id] = true }
local speaking = nil      -- the player whose voice menu command is being handled
local requesting = nil    -- the same player, when the command is a request

Server.HookNetworkMessage("SSM_RequestMute", function(client, message)
    if not client or client:GetIsVirtual() then
        return
    end
    local id = client:GetId()
    local list = RequestMutes[id]
    if not message.muted then
        if list then
            list[message.clientIndex] = nil
        end
        return
    end
    if not Server.GetClientById(message.clientIndex) then
        return
    end
    if not list then
        list = {}
        RequestMutes[id] = list
    end
    local count = 0
    for _ in pairs(list) do count = count + 1 end
    if count < kMaxMutes then
        list[message.clientIndex] = true
    end
end)

Event.Hook("ClientDisconnect", function(client)
    local id = client and client:GetId()
    if not id then
        return
    end
    RequestMutes[id] = nil
    for _, list in pairs(RequestMutes) do
        list[id] = nil
    end
end)

local function IsRequest(voiceId)
    local data = GetVoiceSoundData(voiceId)
    return data ~= nil and string.find(tostring(EnumToString(kVoiceId, voiceId)), "Request", 1, true) ~= nil
end

local function ListenerIdOf(player)
    local client = Server.GetOwner(player)
    return client and client:GetId()
end

-- Tells the team whose ping is in the slot. Someone's voice menu ping, or the commander's.
local function TellPinger(team)
    local pinger = speaking or (team.GetCommander and team:GetCommander())
    local client = pinger and Server.GetOwner(pinger)
    if not client then
        return
    end
    local message = { clientIndex = client:GetId(), time = team:GetCommanderPingTime() }
    team:ForEachPlayer(function(player)
        local other = Server.GetOwner(player)
        if other and not other:GetIsVirtual() then
            Server.SendNetworkMessage(other, "SSM_TeamPing", message, true)
        end
    end)
end

-- Shine wraps GetCanPlayerHearPlayer too and answers first when its wrap is the outer one, and
-- mods load in no set order (Shine also sets hooks up on its first update), so these go in a few
-- updates later, after everyone else's.
local kHookAtUpdate = 10
local updates = 0
Event.Hook("UpdateServer", function()
    if updates >= kHookAtUpdate then
        return
    end
    updates = updates + 1
    if updates < kHookAtUpdate then
        return
    end

    local oldVoice = CreateVoiceMessage
    function CreateVoiceMessage(player, voiceId, ...)
        local wasSpeaking, wasRequesting = speaking, requesting
        speaking = player
        requesting = IsRequest(voiceId) and player or nil
        local ok, err = pcall(oldVoice, player, voiceId, ...)
        speaking, requesting = wasSpeaking, wasRequesting
        if not ok then
            error(err, 0)
        end
    end

    local oldHear
    oldHear = Class_ReplaceMethod("NS2Gamerules", "GetCanPlayerHearPlayer", function(self, listener, speaker, ...)
        if not requesting or speaker ~= requesting or listener == speaker then
            return oldHear(self, listener, speaker, ...)
        end

        local index = speaker:GetClientIndex()
        local id = ListenerIdOf(listener)
        if id and RequestMutes[id] and RequestMutes[id][index] then
            return false
        end
        if not listener:GetClientMuted(index) then
            return oldHear(self, listener, speaker, ...)
        end
        -- Voice muted only: ask again as if it was not.
        listener:SetClientMuted(index, false)
        local ok, canHear = pcall(oldHear, self, listener, speaker, ...)
        listener:SetClientMuted(index, true)
        if not ok then
            error(canHear, 0)
        end
        return canHear
    end)

    local oldPing
    oldPing = Class_ReplaceMethod("PlayingTeam", "SetCommanderPing", function(self, ...)
        local before = self:GetCommanderPingTime()
        oldPing(self, ...)
        if self:GetCommanderPingTime() ~= before then
            local ok, err = pcall(TellPinger, self)
            if not ok then
                Shared.Message("[NS2 SUD] Player Menu: " .. tostring(err))
            end
        end
    end)
end)
