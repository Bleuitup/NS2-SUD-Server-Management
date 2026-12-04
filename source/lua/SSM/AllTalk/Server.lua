-- All Talk - server side.
--
-- Turns on Shine's all talk, the same switch as !alltalk and sh_alltalk, so everyone can hear
-- each other between rounds.
--
-- Rules (the author's picks, 2026-11-25):
--   * On when the game sends everyone to the ready room after a round, and when a map loads, if it
--     is off. Until v1.7 it was on as soon as the round ended, which the author found too soon.
--   * Only turned off by the mod when Auto Shuffle has shuffled the teams (v1.7). Otherwise an
--     admin does that with !alltalk. Auto Shuffle also turns it on when a commander steps out
--     after the shuffle, and off again when both chairs are taken (v1.7b).
--   * Not on Thunderdome: Thunderdome games are set up by their lobby.
--   * Needs Shine with its basecommands plugin (where all talk lives). Without it nothing happens.
--
-- The change is not saved to Shine's config file, so the admin's own AllTalk setting there stays
-- as it was. That is why a map change turns it off again (Shine reloads its config), and why the
-- map load turns it back on.

local kSettingsFile = "SSM_AllTalk.json"
local kDefaultSettings = { Enabled = true }   -- false: the mod never touches all talk

-- After a map loads, how often and for how long to look for Shine's plugin, which may enable
-- after this file runs.
local kMapLoadCheckSeconds = 1
local kMapLoadWaitSeconds = 60

local settings = LoadConfigFile(kSettingsFile, kDefaultSettings, true)
if type(settings) ~= "table" or type(settings.Enabled) ~= "boolean" then
    settings = { Enabled = true }
end

local function Log(text)
    Shared.Message("[NS2 SUD] all talk: " .. text)
end

local function GetIsThunderdome()
    return Shared.GetThunderdomeEnabled ~= nil and Shared.GetThunderdomeEnabled() == true
end

local function GetPlugin()
    if not (Shine and Shine.IsExtensionEnabled) then
        return nil
    end
    local enabled, plugin = Shine:IsExtensionEnabled("basecommands")
    if enabled and plugin and plugin.SetAllTalkEnabled and plugin.IsAllTalkEnabled then
        return plugin
    end
end

-- Turns all talk on if it is off. Returns false only while Shine's plugin is not there yet, and
-- second whether it was turned on now.
local function TurnOn(reason)
    if not settings.Enabled or GetIsThunderdome() then
        return true, false
    end

    local plugin = GetPlugin()
    if not plugin then
        return false, false
    end
    if plugin:IsAllTalkEnabled("AllTalk") then
        return true, false
    end

    -- true: not saved to Shine's config file.
    plugin:SetAllTalkEnabled("AllTalk", true, true)
    -- Shine's own "all talk enabled" line to everyone, in each player's Shine language.
    if plugin.NotifyAllTalkState then
        plugin:NotifyAllTalkState("AllTalk", true)
    end
    Log("on (" .. reason .. ")")
    return true, true
end

local function SafeTurnOn(reason)
    local ok, result = pcall(TurnOn, reason)
    if not ok then
        Log("error: " .. tostring(result))
        return true
    end
    return result
end

-- After a round: the game calls this every tick, and some seconds after the win (later with the
-- concede scene) it moves everyone to the ready room and resets the round.
local function IsRoundOver(gamerules)
    local state = gamerules:GetGameState()
    return state == kGameState.Team1Won or state == kGameState.Team2Won or state == kGameState.Draw
end

local oldUpdateToReadyRoom
oldUpdateToReadyRoom = Class_ReplaceMethod("NS2Gamerules", "UpdateToReadyRoom", function(self, ...)
    local wasOver = IsRoundOver(self)
    local result = { oldUpdateToReadyRoom(self, ...) }
    if wasOver and not IsRoundOver(self) then
        SafeTurnOn("back in the ready room")
    end
    return (table.unpack or unpack)(result)
end)

-- For Auto Shuffle: off until the next of the moments above. Shine says so when it was on.
-- Returns whether it was turned off now.
function SSM.AllTalkOff(reason)
    if not settings.Enabled or GetIsThunderdome() then
        return false
    end
    local ok, result = pcall(function()
        local plugin = GetPlugin()
        if not plugin or not plugin:IsAllTalkEnabled("AllTalk") then
            return false
        end
        plugin:SetAllTalkEnabled("AllTalk", false, true)
        if plugin.NotifyAllTalkState then
            plugin:NotifyAllTalkState("AllTalk", false)
        end
        Log("off (" .. reason .. ")")
        return true
    end)
    if not ok then
        Log("error: " .. tostring(result))
        return false
    end
    return result
end

-- For Auto Shuffle (v1.7b): on, as after a round. Returns whether it was turned on now.
function SSM.AllTalkOn(reason)
    local ok, ready, changed = pcall(TurnOn, reason)
    if not ok then
        Log("error: " .. tostring(ready))
        return false
    end
    return changed == true
end

-- Map load: once Shine's plugin is there, or give up after kMapLoadWaitSeconds.
local mapLoadStart
local lastMapLoadCheck = -math.huge
local mapLoadDone = not settings.Enabled

Event.Hook("UpdateServer", function()
    if mapLoadDone then
        return
    end

    local now = Shared.GetTime()
    mapLoadStart = mapLoadStart or now
    if now - lastMapLoadCheck < kMapLoadCheckSeconds then
        return
    end
    lastMapLoadCheck = now

    if SafeTurnOn("map loaded") then
        mapLoadDone = true
    elseif now - mapLoadStart >= kMapLoadWaitSeconds then
        mapLoadDone = true
        Log("Shine's basecommands plugin is not enabled, all talk left alone")
    end
end)

Log(settings.Enabled and "on back in the ready room after a round and at map load (Shine), not on Thunderdome"
    or ("switched off in " .. kSettingsFile))
