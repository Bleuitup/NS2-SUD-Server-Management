-- Player Menu - client side (v1.62, author 2026-11-29).
--
-- Adds to the menu the scoreboard opens when you click a player:
--   * NS2Panel profile, after Steam profile. The game has the same button in the round end stats.
--   * Mute pings and Mute requests, after the game's own Mute voice and Mute text. All four are
--     separate. Kept in a file of our own because the game rewrites its file whole.
--   * Mutes are kept until you unmute (v1.82a, a player's request relayed by the author
--     2026-12-07: "remember player mutes of any kind and thus leave them on forever until further
--     notice"). Ours and the game's voice and text mutes, which the game keeps 6 hours: its
--     private mutedTime in Chat.lua is raised through debug upvalues, and mutes it loaded that
--     are still on are extended. Stored as an end time 100 years away, so older versions and the
--     game itself read them as still on.
--   * Sud Allow or Remove Sud Allow, only when the server sends the status (SSM_AllowStatus): to
--     admins who may use sud_allow, with the skill requirement on. The server checks again.
--
-- Texts follow the game's language setting.

local kMuteFile = "config://SSM_Mutes.json"
local kMuteSeconds = 100 * 365 * 24 * 3600   -- "forever": until unmuted
local kStatusSeconds = 15      -- an allow status older than this no longer counts
local kUnknownPingSeconds = 0.5 -- how long a new ping waits for the server to say whose it is
local kPanelURL = "https://ns2panel.com/player/%s"
local kMaxVoiceId = 255

local Texts = {
    en = { panel = "NS2Panel profile", mutePings = "Mute pings", unmutePings = "Unmute pings",
        muteRequests = "Mute requests", unmuteRequests = "Unmute requests",
        allow = "Sud Allow", disallow = "Remove Sud Allow" },
    es = { panel = "Perfil de NS2Panel", mutePings = "Silenciar pings", unmutePings = "Reactivar pings",
        muteRequests = "Silenciar pedidos", unmuteRequests = "Reactivar pedidos",
        allow = "Sud Allow", disallow = "Quitar Sud Allow" },
    pt = { panel = "Perfil no NS2Panel", mutePings = "Desativar pings", unmutePings = "Ativar pings",
        muteRequests = "Desativar pedidos", unmuteRequests = "Ativar pedidos",
        allow = "Sud Allow", disallow = "Remover Sud Allow" }
}

local function Text(key)
    local locale = Client.GetOptionString and Client.GetOptionString("locale", "enUS") or "enUS"
    local language = string.lower(string.sub(tostring(locale), 1, 2))
    return (Texts[language] or Texts.en)[key]
end

local lastError
local function Safely(fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then
        -- Some of these run every frame: the same error is only logged once.
        if tostring(result) ~= lastError then
            lastError = tostring(result)
            Shared.Message("[NS2 SUD] Player Menu: " .. lastError)
        end
        return nil
    end
    return result
end

-- Mutes ---------------------------------------------------------------------------------------

-- [steamId] = system time the mute ends.
local Mutes = { pings = {}, requests = {} }
local Told = {}   -- [client index] = steamId, request mutes the server knows

local function SaveMutes()
    local now = Shared.GetSystemTime()
    local data = {}
    for kind, list in pairs(Mutes) do
        data[kind] = {}
        for steamId, untilTime in pairs(list) do
            if untilTime > now then
                data[kind][tostring(steamId)] = untilTime
            end
        end
    end
    local file = io.open(kMuteFile, "w+")
    if file then
        file:write(json.encode(data, { indent = true }))
        io.close(file)
    end
end

local function LoadMutes()
    local file = GetFileExists(kMuteFile) and io.open(kMuteFile, "r")
    if not file then
        return
    end
    local data = json.decode(file:read("*all"))
    io.close(file)
    if type(data) ~= "table" then
        return
    end
    local now = Shared.GetSystemTime()
    local extended = false
    for kind, list in pairs(Mutes) do
        for steamId, untilTime in pairs(type(data[kind]) == "table" and data[kind] or {}) do
            steamId = tonumber(steamId)
            if steamId and type(untilTime) == "number" and untilTime > now then
                -- Mutes from before v1.82a (6 hours) still on are kept for good too.
                if untilTime < now + kMuteSeconds / 2 then
                    untilTime, extended = now + kMuteSeconds, true
                end
                list[steamId] = untilTime
            end
        end
    end
    if extended then
        SaveMutes()
    end
end
Safely(LoadMutes)

local function IsMuted(kind, clientIndex)
    if not next(Mutes[kind]) or not clientIndex then
        return false
    end
    local untilTime = Mutes[kind][GetSteamIdForClientIndex(clientIndex) or 0]
    return untilTime ~= nil and untilTime > Shared.GetSystemTime()
end

-- Tells the server about request mutes of players who are on now.
local function UpdateTold()
    if not next(Mutes.requests) and not next(Told) then
        return
    end
    local here = {}
    for _, info in ientitylist(Shared.GetEntitiesWithClassname("PlayerInfoEntity")) do
        local index = info.clientId
        here[index] = true
        local muted = IsMuted("requests", index)
        local told = Told[index] ~= nil and Told[index] == info.steamId
        if muted ~= told then
            Client.SendNetworkMessage("SSM_RequestMute", { clientIndex = index, muted = muted }, true)
            Told[index] = muted and info.steamId or nil
        end
    end
    for index in pairs(Told) do
        if not here[index] then
            Told[index] = nil
        end
    end
end

local function SetMuted(kind, steamId, muted)
    if not steamId or steamId == 0 or steamId == Client.GetSteamId() then
        return
    end
    Mutes[kind][steamId] = muted and Shared.GetSystemTime() + kMuteSeconds or nil
    Safely(SaveMutes)
    if kind == "requests" then
        Safely(UpdateTold)
    end
end

-- The game's voice and text mutes ------------------------------------------------------------

-- Chat.lua keeps them in file locals: mutedTime (6 hours), the mutedVoiceClients and
-- mutedTextClients tables ([steamId] = { isMuted, targetTime }) and SaveMutedPlayers. Found as
-- upvalues of its global functions, also through another mod's wrapper around them.
local function FindUpvalue(fn, name, depth, seen)
    if type(fn) ~= "function" or depth > 4 or seen[fn] then
        return nil
    end
    seen[fn] = true
    local inner = {}
    for i = 1, 255 do
        local upName, value = debug.getupvalue(fn, i)
        if upName == nil then
            break
        end
        if upName == name then
            return fn, i, value
        end
        if type(value) == "function" then
            inner[#inner + 1] = value
        end
    end
    for _, value in ipairs(inner) do
        local owner, index, found = FindUpvalue(value, name, depth + 1, seen)
        if owner then
            return owner, index, found
        end
    end
    return nil
end

local function GameUpvalue(name)
    for _, fn in ipairs({ ChatUI_SetClientMuted, ChatUI_SetSteamIdTextMuted, ChatUI_GetVoiceChannelForClient }) do
        local owner, index, value = FindUpvalue(fn, name, 1, {})
        if owner then
            return owner, index, value
        end
    end
    return nil
end

-- nil: not tried yet; true: done; false: gave up (logged once).
local gameMutesForever

local function KeepGameMutes()
    if gameMutesForever == false or type(ChatUI_SetClientMuted) ~= "function" then
        return
    end
    if not (debug and debug.getupvalue and debug.setupvalue) then
        gameMutesForever = false
        Shared.Message("[NS2 SUD] Player Menu: no debug library, so the game's voice and text mutes last 6 hours.")
        return
    end
    if not gameMutesForever then
        local owner, index, value = GameUpvalue("mutedTime")
        if not owner or type(value) ~= "number" then
            gameMutesForever = false
            Shared.Message("[NS2 SUD] Player Menu: the game's mute time was not found, so its voice and text mutes last 6 hours.")
            return
        end
        debug.setupvalue(owner, index, kMuteSeconds)
        gameMutesForever = true
    end
    -- Mutes the game loaded (6 hours, or set before this ran) that are still on.
    local now = Shared.GetSystemTime()
    local extended = false
    for _, name in ipairs({ "mutedVoiceClients", "mutedTextClients" }) do
        local _, _, list = GameUpvalue(name)
        for _, mute in pairs(type(list) == "table" and list or {}) do
            if type(mute) == "table" and mute.isMuted and type(mute.targetTime) == "number"
                and mute.targetTime > now and mute.targetTime < now + kMuteSeconds / 2 then
                mute.targetTime, extended = now + kMuteSeconds, true
            end
        end
    end
    if extended then
        local _, _, save = GameUpvalue("SaveMutedPlayers")
        if type(save) == "function" then
            save()
        end
    end
end

-- After the game read MutedPlayers.json (its LoadComplete hook was added before this file ran),
-- and on the first client update in case that came first. Running it again changes nothing.
Event.Hook("LoadComplete", function() Safely(KeepGameMutes) end)
local keptOnUpdate = false
Event.Hook("UpdateClient", function()
    if not keptOnUpdate and type(ChatUI_SetClientMuted) == "function" then
        keptOnUpdate = true
        Safely(KeepGameMutes)
    end
end)

-- For other mods (Blast to the Past's pings): whether this player muted that player's pings.
function SSM_GetPingsMuted(clientIndex)
    return IsMuted("pings", clientIndex)
end

local lastTold = -math.huge
Event.Hook("UpdateClient", function()
    local now = Shared.GetTime()
    if now - lastTold < 1 and now >= lastTold then
        return
    end
    lastTold = now
    Safely(UpdateTold)
end)

-- Pings ---------------------------------------------------------------------------------------

-- The game's ping slot (the commander's pings, and everyone's without Blast to the Past). The
-- screen, the minimap and the sound all read it from TeamInfo, so that is where a muted player's
-- ping is replaced with the last one that was not muted.

local Pinger   -- { time, clientIndex } of the latest ping

Client.HookNetworkMessage("SSM_TeamPing", function(message)
    Pinger = { time = message.time, clientIndex = message.clientIndex }
end)

local kNoPing = { time = 0, position = Vector(0, 0, 0) }

local function SamePing(a, b)
    return math.abs(a - b) < 0.2
end

-- The ping to show: { time, position }, or nil for what the game has. info.ssmPing is the ping
-- shown while the mutes say anything else than the game.
local function ShownPing(info, time, position)
    if not time or time <= 0 then
        return nil
    end

    local now = Shared.GetTime()
    local muting = next(Mutes.pings) ~= nil
    local shown = info.ssmPing
    local isNew = info.ssmPingSeen ~= time
    if isNew then
        info.ssmPingSeen, info.ssmPingSeenAt = time, now
    end
    if not muting and not shown then
        info.ssmPingSeenAt = now - kUnknownPingSeconds   -- already on screen, nothing to wait for
        return nil
    end

    if Pinger and SamePing(Pinger.time, time) then
        if IsMuted("pings", Pinger.clientIndex) then
            if not shown or SamePing(shown.time, time) then
                info.ssmPing = kNoPing
            end
            return info.ssmPing
        end
    elseif muting and now - info.ssmPingSeenAt < kUnknownPingSeconds and not (shown and shown.time == time) then
        return shown or kNoPing
    end

    if shown and shown.time ~= time and now - time > kCommanderPingDuration then
        return shown   -- over by now: bringing it back would only play its sound
    end
    if not muting then
        info.ssmPing = nil
        return nil
    end
    if not shown or shown.time ~= time then
        info.ssmPing = { time = time, position = Vector(position) }
    end
    return info.ssmPing
end

-- Requests ------------------------------------------------------------------------------------

-- The shout: a sound entity the server puts on the player who asks. The commander's alert and its
-- sound are stopped by the server.

local RequestSounds

local function GetRequestSounds()
    if not RequestSounds then
        RequestSounds = {}
        for id = 1, kMaxVoiceId do
            local data = GetVoiceSoundData(id)
            if data and string.find(tostring(EnumToString(kVoiceId, id)), "Request", 1, true) then
                if data.Sound and data.Sound ~= "" then
                    RequestSounds[data.Sound] = true
                end
                if data.SoundFemale then
                    RequestSounds[data.SoundFemale] = true
                end
            end
        end
    end
    return RequestSounds
end

local function IsMutedShout(effect)
    if effect.ssmMuted ~= nil then
        return effect.ssmMuted
    end
    if effect.assetIndex == 0 then
        return false
    end
    if not GetRequestSounds()[effect:GetSoundName()] then
        effect.ssmMuted = false
        return false
    end
    local parent = effect:GetParent()
    if not parent or not parent:isa("Player") then
        return false
    end
    effect.ssmMuted = IsMuted("requests", parent:GetClientIndex())
    return effect.ssmMuted
end

-- Sud Allow status ----------------------------------------------------------------------------

local Status   -- { at, allowed = { [client index] = true }, other = { ... } }

local function ReadIds(text)
    local ids = {}
    for id in string.gmatch(text or "", "%d+") do
        ids[tonumber(id)] = true
    end
    return ids
end

Client.HookNetworkMessage("SSM_AllowStatus", function(message)
    Status = { at = Shared.GetTime(), allowed = ReadIds(message.allowed), other = ReadIds(message.other) }
end)

-- "sud_allow", "sud_disallow" or nil when there is nothing to offer for that player.
local function AllowCommand(clientIndex, isSelf)
    if not Status or Shared.GetTime() - Status.at > kStatusSeconds or isSelf or Status.other[clientIndex] then
        return nil
    end
    return Status.allowed[clientIndex] and "sud_disallow" or "sud_allow"
end

-- The menu ------------------------------------------------------------------------------------

local function FindButton(menu, ...)
    local wanted = {}
    for _, text in ipairs({ ... }) do
        wanted[text] = true
    end
    for i, entry in ipairs(menu.links) do
        if not entry.isSeparator and wanted[entry.link:GetText()] then
            return i
        end
    end
end

local function HasPanelButton(menu)
    for _, entry in ipairs(menu.links) do
        if not entry.isSeparator and string.find(string.lower(entry.link:GetText() or ""), "ns2 ?panel") then
            return true
        end
    end
    return false
end

local function AddButtons(scoreboard)
    local menu = scoreboard.hoverMenu
    -- Other mods open this same menu for other things. Only the player menu has Steam profile.
    local profile = FindButton(menu, Locale.ResolveString("SB_MENU_STEAM_PROFILE"))
    if not profile then
        return
    end

    local clientIndex = scoreboard.hoverPlayerClientIndex
    local steamId = GetSteamIdForClientIndex(clientIndex) or 0
    if steamId == 0 then
        return
    end
    local isSelf = steamId == Client.GetSteamId()
    local like = menu.links[profile]
    local textColor = like.link:GetColor()

    local function Add(text, callback, index)
        menu:AddButton(text, like.bgColor, like.bgHighlightColor, textColor, callback, index)
    end

    if not HasPanelButton(menu) then
        Add(Text("panel"), function()
            Client.ShowWebpage(string.format(kPanelURL, steamId))
        end, profile + 1)
    end

    if not isSelf then
        local pings, requests = IsMuted("pings", clientIndex), IsMuted("requests", clientIndex)
        local index = FindButton(menu, Locale.ResolveString("SB_MENU_MUTE_TEXT"), Locale.ResolveString("SB_MENU_UNMUTE_TEXT"))
        if not index then
            menu:AddSeparator("ssmMutes")
            index = #menu.links
        end
        Add(Text(pings and "unmutePings" or "mutePings"), function()
            SetMuted("pings", steamId, not pings)
        end, index + 1)
        Add(Text(requests and "unmuteRequests" or "muteRequests"), function()
            SetMuted("requests", steamId, not requests)
        end, index + 2)
    end

    local command = AllowCommand(clientIndex, isSelf)
    if command then
        menu:AddSeparator("ssmAdmin")
        Add(Text(command == "sud_allow" and "allow" or "disallow"), function()
            Shared.ConsoleCommand(command .. " " .. tostring(steamId))
        end)
    end

    menu:Show()   -- places it again for its new size
end

local function MenuVisible(scoreboard)
    local menu = scoreboard.hoverMenu
    return menu ~= nil and menu.background ~= nil and menu.background:GetIsVisible() == true
end

-- The game's classes only exist once its scripts are loaded and other mods wrap them too, so
-- everything goes in on the first client update that finds them. GUIScoreboard loads later.
local hookedGame, hookedScoreboard = false, false

local function HookGame()
    hookedGame = true

    local oldTime, oldPosition
    local function Shown(info)
        return Safely(ShownPing, info, oldTime(info), oldPosition(info))
    end
    oldTime = Class_ReplaceMethod("TeamInfo", "GetPingTime", function(self)
        local shown = Shown(self)
        return shown and shown.time or oldTime(self)
    end)
    oldPosition = Class_ReplaceMethod("TeamInfo", "GetPingPosition", function(self)
        local shown = Shown(self)
        return shown and shown.position or oldPosition(self)
    end)

    for _, method in ipairs({ "OnUpdate", "OnProcessMove", "OnProcessSpectate" }) do
        local old
        old = Class_ReplaceMethod("SoundEffect", method, function(self, ...)
            if next(Mutes.requests) and Safely(IsMutedShout, self) then
                return
            end
            return old(self, ...)
        end)
    end
end

local function HookScoreboard()
    hookedScoreboard = true

    local oldSendKeyEvent
    oldSendKeyEvent = Class_ReplaceMethod("GUIScoreboard", "SendKeyEvent", function(self, key, down, ...)
        local wasVisible = MenuVisible(self)
        local result = oldSendKeyEvent(self, key, down, ...)
        if not wasVisible and MenuVisible(self) then
            Safely(AddButtons, self)
        end
        return result
    end)
end

Event.Hook("UpdateClient", function()
    if not hookedGame and TeamInfo and SoundEffect then
        HookGame()
    end
    if not hookedScoreboard and GUIScoreboard then
        HookScoreboard()
    end
end)

-- For the tests.
SSM_PlayerMenu = { SetMuted = SetMuted, IsMuted = IsMuted, KeepGameMutes = KeepGameMutes }
