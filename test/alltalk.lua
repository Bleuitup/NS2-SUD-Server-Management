-- Logic test for All Talk, run outside the game against the real mod file:
--   lua test/alltalk.lua        (from the repo root)
--
-- Stubs Shine's basecommands plugin, the move to the ready room and the server tick. Proves all talk
-- goes on when everyone is sent to the ready room after a round (not as the round ends) and at map
-- load (also when Shine's plugin enables late), is only turned off for Auto Shuffle, is never saved
-- to Shine's config, and is left alone on Thunderdome, without Shine and when switched off.
-- It says nothing about voice chat itself, which only a server shows.

local kServerFile = "source/lua/SSM/AllTalk/Server.lua"

local failures, passes = 0, 0
local function check(condition, label)
    if condition then
        passes = passes + 1
    else
        failures = failures + 1
        print("FAIL: " .. label)
    end
end

-- ---------------------------------------------------------------------------------------------
-- Stubs

local Files = {}
local Now = 0
local Hooks = {}
local Thunderdome = false
local Plugin              -- Shine's basecommands plugin, or nil
local PluginEnabled = true
local Notified = 0        -- Shine's "all talk enabled" lines
local NotifiedOff = 0     -- and its "all talk disabled" ones
local Saved = 0           -- writes to Shine's config file
local Moved = 0           -- vanilla moves to the ready room
local State = 1
local SecondsOver = 0

kGameState = { NotStarted = 1, WarmUp = 2, PreGame = 3, Countdown = 4, Started = 5, Team1Won = 6, Team2Won = 7, Draw = 8 }
SSM = {}

function LoadConfigFile(name, default)
    if Files[name] ~= nil then return Files[name] end
    return default
end

Shared = {
    GetTime = function() return Now end,
    GetThunderdomeEnabled = function() return Thunderdome end,
    Message = function(text) if text:find("error") then print("server: " .. text) end end
}

local function NewPlugin(allTalk)
    return {
        Config = { AllTalk = allTalk },
        IsAllTalkEnabled = function(self, type) return self.Config[type] end,
        SetAllTalkEnabled = function(self, type, enabled, dontSave)
            self.Config[type] = enabled
            if not dontSave then Saved = Saved + 1 end
        end,
        NotifyAllTalkState = function(self, type, enabled)
            if type == "AllTalk" and enabled then Notified = Notified + 1 end
            if type == "AllTalk" and not enabled then NotifiedOff = NotifiedOff + 1 end
        end
    }
end

local function Load()
    Hooks = {}
    Event = { Hook = function(name, fn) Hooks[name] = fn end }
    NS2Gamerules = {
        GetGameState = function() return State end,
        -- As the game's: 8 seconds after the win, everyone moves and the round resets.
        UpdateToReadyRoom = function(self, force)
            if State >= kGameState.Team1Won and (force or SecondsOver >= 8) then
                Moved = Moved + 1
                State = kGameState.NotStarted
                return "moved"
            end
        end
    }
    function Class_ReplaceMethod(className, methodName, method)
        local original = _G[className][methodName]
        _G[className][methodName] = method
        return original
    end
    dofile(kServerFile)
end

local function SetShine(present)
    if present then
        Shine = { IsExtensionEnabled = function(self, name)
            if name == "basecommands" and Plugin then return PluginEnabled, Plugin end
            return false
        end }
    else
        Shine = nil
    end
end

local function Run(seconds)
    local stop = Now + seconds
    while Now < stop do
        Now = Now + 0.5
        Hooks.UpdateServer()
    end
end

local function EndRound(state)
    State, SecondsOver = state or kGameState.Team1Won, 0
end

local function ToReadyRoom()
    SecondsOver = 8
    return NS2Gamerules.UpdateToReadyRoom(NS2Gamerules)
end

local function AllTalk()
    return Plugin and Plugin.Config.AllTalk
end

-- ---------------------------------------------------------------------------------------------
-- Map load, round end

SetShine(true)
Plugin = NewPlugin(false)
Load()
Run(2)
check(AllTalk() == true and Notified == 1, "a map load turns all talk on and Shine says so")
check(Saved == 0, "not saved to Shine's config file")

Run(10)
check(Notified == 1, "only once per map")

-- An admin turns it off: the mod leaves it off until the round ends.
Plugin.Config.AllTalk = false
Run(10)
check(AllTalk() == false, "turned off by an admin: stays off during the round")
EndRound()
SecondsOver = 7.9
NS2Gamerules.UpdateToReadyRoom(NS2Gamerules)
Run(5)
check(AllTalk() == false and Moved == 0, "not as the round ends")
check(ToReadyRoom() == "moved" and Moved == 1, "the move to the ready room still runs")
check(AllTalk() == true and Notified == 2, "the move to the ready room turns it on again")
for _, state in ipairs({ kGameState.Team2Won, kGameState.Draw }) do
    Plugin.Config.AllTalk = false
    EndRound(state)
    ToReadyRoom()
    check(AllTalk() == true, "also after state " .. state)
end
Notified = 2
Plugin.Config.AllTalk = false
State = kGameState.Started
NS2Gamerules.UpdateToReadyRoom(NS2Gamerules)
State = kGameState.NotStarted
NS2Gamerules.UpdateToReadyRoom(NS2Gamerules)
check(AllTalk() == false, "nothing during a round or before one")
EndRound()
NS2Gamerules.UpdateToReadyRoom(NS2Gamerules, true)
check(AllTalk() == true, "a forced move counts")
Notified = 2

-- Already on: nothing to say.
EndRound()
ToReadyRoom()
check(AllTalk() == true and Notified == 2, "already on: no second line")

-- Not turned off on its own.
Run(60)
check(AllTalk() == true, "not turned off on its own")

-- Auto Shuffle turns it off.
check(SSM.AllTalkOff("teams shuffled") == true, "AllTalkOff: says it turned it off")
check(AllTalk() == false and NotifiedOff == 1 and Saved == 0, "AllTalkOff: off, Shine says so, not saved")
check(SSM.AllTalkOff("teams shuffled") == false, "already off: says nothing changed")
check(NotifiedOff == 1, "already off: no second line")

-- And on when a commander leaves the chair after the shuffle (v1.7b).
local before = Notified
check(SSM.AllTalkOn("a commander left the chair") == true, "AllTalkOn: says it turned it on")
check(AllTalk() == true and Notified == before + 1 and Saved == 0, "AllTalkOn: on, Shine says so, not saved")
check(SSM.AllTalkOn("a commander left the chair") == false and Notified == before + 1, "already on: nothing")
SSM.AllTalkOff("both commanders back")
Run(60)
check(AllTalk() == false, "it stays off")
EndRound()
ToReadyRoom()
check(AllTalk() == true, "on again after the round")

-- Already on at map load (the admin left it on in Shine's config): no line.
Plugin = NewPlugin(true)
Notified = 0
Load()
Run(2)
check(AllTalk() == true and Notified == 0, "already on at map load: no line")

-- ---------------------------------------------------------------------------------------------
-- Shine's plugin enables late

Plugin = NewPlugin(false)
PluginEnabled = false
Notified = 0
Now = 0
Load()
Run(5)
check(AllTalk() == false, "plugin not enabled yet: nothing")
PluginEnabled = true
Run(2)
check(AllTalk() == true and Notified == 1, "turned on once the plugin enables")

-- Never enables: gives up quietly.
PluginEnabled = false
Plugin = NewPlugin(false)
Now = 0
Load()
Run(70)
PluginEnabled = true
Run(5)
check(AllTalk() == false, "after 60 s without the plugin, the map load leaves it alone")
EndRound()
ToReadyRoom()
check(AllTalk() == true, "the round's end still turns it on")

-- ---------------------------------------------------------------------------------------------
-- Left alone

-- Thunderdome.
Thunderdome = true
Plugin = NewPlugin(false)
Now = 0
Load()
Run(2)
EndRound()
ToReadyRoom()
check(AllTalk() == false, "Thunderdome: left alone")
Plugin.Config.AllTalk = true
check(SSM.AllTalkOff("x") == false, "Thunderdome: AllTalkOff says nothing changed")
check(AllTalk() == true, "Thunderdome: not turned off either")
Plugin.Config.AllTalk = false
check(SSM.AllTalkOn("x") == false and AllTalk() == false, "Thunderdome: not turned on by AllTalkOn")
Thunderdome = false

-- No Shine.
SetShine(false)
Now = 0
Load()
Run(2)
EndRound()
check(ToReadyRoom() == "moved", "without Shine: nothing breaks")
check(pcall(SSM.AllTalkOff, "x"), "without Shine: AllTalkOff does nothing")
check(SSM.AllTalkOn("x") == false, "without Shine: AllTalkOn does nothing")
SetShine(true)

-- Switched off.
Files["SSM_AllTalk.json"] = { Enabled = false }
Plugin = NewPlugin(false)
Now = 0
Load()
Run(2)
EndRound()
ToReadyRoom()
check(AllTalk() == false, "Enabled false: left alone")
Plugin.Config.AllTalk = true
SSM.AllTalkOff("x")
check(AllTalk() == true, "Enabled false: not turned off either")
Plugin.Config.AllTalk = false
check(SSM.AllTalkOn("x") == false and AllTalk() == false, "Enabled false: not turned on by AllTalkOn")

print(string.format("%d passed, %d failed", passes, failures))
os.exit(failures == 0 and 0 or 1)
