-- Logic test for AFK off (v1.81a), run outside the game against the real mod file:
--   lua test/afkoff.lua        (from the repo root)
--
-- Stubs the clock, the players, the password and Shine's afkkick plugin. Proves when the AFK time
-- is reset and for whom; it says nothing about afkkick itself, which only a server shows.

local failures, passes = 0, 0
local function check(condition, label)
    if condition then
        passes = passes + 1
    else
        failures = failures + 1
        print("FAIL: " .. label)
    end
end

local Now, RealNow, Password, Thunderdome = 0, 0, false, false
local Files, Hooks, Logged, Players, Resets

function LoadConfigFile(name, default)
    if Files[name] == nil then Files[name] = default end
    return Files[name]
end

local function Add(name, virtual)
    local client = { name = name, GetIsVirtual = function() return virtual == true end }
    local player = { client = client }
    Players[#Players + 1] = player
    return client
end

local AfkKick
local function Reset(config)
    Now, RealNow, Password, Thunderdome = 100, 100, false, false
    Files = { ["SSM_AfkOff.json"] = config }
    Hooks, Logged, Players, Resets = {}, {}, {}, {}
    AfkKick = {
        Enabled = true,
        ResetAFKTime = function(_, client, reason) Resets[client] = (Resets[client] or 0) + 1; AfkKick.reason = reason end
    }
    Shared = {
        GetTime = function(real) if real then return RealNow end return Now end,
        GetThunderdomeEnabled = function() return Thunderdome end,
        Message = function(text) Logged[#Logged + 1] = text end
    }
    Server = {
        ForAllPlayers = function(fn) for _, p in ipairs(Players) do fn(p) end end,
        GetOwner = function(p) return p.client end
    }
    Event = { Hook = function(name, fn) Hooks[name] = fn end }
    SSM = { HasPassword = function() return Password end }
    Shine = { Plugins = { afkkick = AfkKick } }
    dofile("source/lua/SSM/AfkOff/Server.lua")
end

-- Seconds of real time; paused says whether the game clock stands still meanwhile.
local function Run(seconds, paused)
    local stop = RealNow + seconds
    while RealNow < stop - 0.001 do
        RealNow = RealNow + 0.25
        if not paused then Now = Now + 0.25 end
        if Hooks.UpdateServer then Hooks.UpdateServer() end
    end
end
local function Logs(text)
    for _, line in ipairs(Logged) do if line:find(text, 1, true) then return true end end
    return false
end

-- Defaults.
Reset(nil)
check(Files["SSM_AfkOff.json"].Enabled == true, "config: on by default")
check(Logs("enabled: no AFK warnings, moves or kicks in passworded and Thunderdome games"), "the map-load line")

-- A public game: nothing.
local a, b = Add("A"), Add("B")
local bot = Add("Bot", true)
Run(10)
check(next(Resets) == nil, "public game: nobody's AFK time is touched")
check(not Logs("off: AFK handling as usual"), "public game from the start: no extra log line")

-- A password: everyone's AFK time is reset once a second, bots left out.
Password = true; Run(10)
check(Resets[a] == 10 and Resets[b] == 10, "with a password: everyone, once a second")
check(Resets[bot] == nil, "not bots")
check(AfkKick.reason == "NS2 SUD: passworded or Thunderdome game", "the reason afkkick records")
check(Logs("on (passworded game): no AFK warnings, moves or kicks"), "logged")

-- Paused: the game clock stands still, the resets go on by the real clock.
Run(10, true)
check(Resets[a] == 20, "paused: still once a second")

-- Spectators and the ready room are players too.
local spec = Add("Spec"); Run(3)
check(Resets[spec] == 3, "someone who just joined is covered from the next second")

-- The password removed: back to normal.
Password = false; Run(10)
check(Resets[a] == 23, "password removed: nothing more")
local n = 0
for _, line in ipairs(Logged) do if line:find("off: AFK handling as usual", 1, true) then n = n + 1 end end
check(n == 1, "logged when it changes, not every second")

-- Thunderdome, always.
Reset(nil); Thunderdome = true; local t = Add("T"); Run(5)
check(Resets[t] == 5 and Logs("on (Thunderdome)"), "Thunderdome: reset, with or without a pause")

-- No afkkick, or afkkick disabled: nothing to do, no error.
Reset(nil); Password = true; local c = Add("C")
Shine.Plugins.afkkick = nil; Run(3)
check(next(Resets) == nil and not Logs("error"), "no afkkick: nothing, no error")
Shine.Plugins.afkkick = AfkKick; AfkKick.Enabled = false; Run(3)
check(next(Resets) == nil, "afkkick disabled: nothing")
AfkKick.Enabled = true; Run(1)
check(Resets[c] == 1, "afkkick enabled later: picked up")
Shine = nil; Run(2)
check(not Logs("error"), "no Shine at all: no error")

-- Without the pause file (no SSM.HasPassword): only Thunderdome counts.
Reset(nil); SSM.HasPassword = nil; local d = Add("D"); Run(3)
check(next(Resets) == nil and not Logs("error"), "no password check available: treated as public")

-- The off switch.
Reset({ Enabled = false }); Password = true; Add("E"); Run(5)
check(Hooks.UpdateServer == nil and next(Resets) == nil, "Enabled false: nothing hooked")
check(Logs("disabled (Enabled in SSM_AfkOff.json)"), "and the log says so")

-- An error in afkkick is logged, not thrown.
Reset(nil); Password = true; Add("F")
AfkKick.ResetAFKTime = function() error("boom") end
Run(2)
check(Logs("error:") and Logs("boom"), "an error is logged")

print(string.format("%d passed, %d failed", passes, failures))
os.exit(failures == 0 and 0 or 1)
