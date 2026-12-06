-- Logic test for the tournament mode ready labels (v1.81), run outside the game against the real
-- client file:
--   lua test/tournamentready.lua        (from the repo root)
--
-- Stubs the scoreboard, its GUI items and Shine's tournamentmode plugin. Proves the state kept from
-- Shine's three messages, when the prefix shows, the label dropped when there is no room, the row
-- shifted and put back, the reset at the countdown, and standing down for the UI mod. It says
-- nothing about how it looks in game.

local kFile = "source/lua/SSM/TournamentReady/Client.lua"

local failures, passes = 0, 0
local function check(condition, label)
    if condition then
        passes = passes + 1
    else
        failures = failures + 1
        print("FAIL: " .. label)
    end
end

-- Stubs ---------------------------------------------------------------------------------------

kTeamReadyRoom, kTeam1Index, kTeam2Index = 0, 1, 2
kGameState = { NotStarted = 1, WarmUp = 2, PreGame = 3, Countdown = 4, Started = 5 }
GUIItem = { Left = 0, Top = 0, Align_Min = 0, NotEqual = 1 }

function Vector(x, y, z) return { x = x, y = y, z = z } end
function Color(r, g, b, a) return { r, g, b, a } end

local kCharWidth = 8
local function NewItem(kind)
    local item = { kind = kind, visible = true, pos = Vector(0, 0, 0), size = Vector(0, 0, 0),
        scale = Vector(1, 1, 0), text = "", font = "fonts/AgencyFB_small.fnt" }
    function item:SetTexture(t) self.texture = t end
    function item:SetAnchor() end
    function item:SetStencilFunc() end
    function item:SetIsVisible(v) self.visible = v end
    function item:SetTextAlignmentX() end
    function item:SetTextAlignmentY() end
    function item:SetFontName(f) self.font = f end
    function item:GetFontName() return self.font end
    function item:SetScale(s) self.scale = s end
    function item:GetScale() return self.scale end
    function item:SetText(t) self.text = t end
    function item:GetText() return self.text end
    function item:SetColor(c) self.color = c end
    function item:GetTextWidth(t) return #t * kCharWidth end
    function item:GetTextHeight() return 20 end
    function item:SetSize(s) self.size = s end
    function item:GetSize() return self.size end
    function item:SetPosition(p) self.pos = p end
    function item:GetPosition() return self.pos end
    function item:SetTexturePixelCoordinates(a, b, c, d) self.coords = { a, b, c, d } end
    function item:AddChild(child) self.children = self.children or {}; self.children[#self.children + 1] = child end
    return item
end
GUIManager = {
    CreateGraphicItem = function() return NewItem("graphic") end,
    CreateTextItem = function() return NewItem("text") end
}

local State = kGameState.PreGame
function GetGameInfoEntity() return { GetState = function() return State end } end

local Hooks = {}
Event = { Hook = function(name, fn) Hooks[name] = Hooks[name] or {}; table.insert(Hooks[name], fn) end }
local function UpdateClient() for _, fn in ipairs(Hooks.UpdateClient or {}) do fn() end end

Shared = { Message = function(t) print("client: " .. t) end }

-- The tournament plugin with its own (no-op) receivers.
local Plugin = {
    ReceiveTeamReadyChange = function() end,
    ReceiveTeamReadyWaiting = function() end,
    ReceiveTeamPlayerNotReady = function() end
}
local TournamentOn = true
Shine = { IsExtensionEnabled = function(_, name) return name == "tournamentmode" and TournamentOn, Plugin end }

-- The scoreboard: vanilla's header row, name at x=10 and the badge after it.
local ScreenWidth = 1920
GUIScoreboard = { kPlayerItemWidth = 275, kTeamColumnSpacingX = 30, kScalingFactor = 1 }
function GUIScoreboard:GetTeamItemWidth() return 700 end
function GUIScoreboard:UpdateTeam(team)
    team.GUIs.TeamName:SetText(team.name)
    team.GUIs.TeamName:SetPosition(Vector(10, 5, 0))
    team.GUIs.TeamSkill:SetPosition(Vector(10 + #team.name * kCharWidth + 20, 5, 0))
end
function Class_ReplaceMethod(_, name, fn)
    local old = GUIScoreboard[name]
    GUIScoreboard[name] = fn
    return old
end

local function NewTeam(number, name, players)
    local skill = NewItem("graphic")
    skill:SetSize(Vector(30, 30, 0))
    return { TeamNumber = number, name = name, PlayerList = players or { {}, {} },
        GUIs = { Background = NewItem("graphic"), TeamName = NewItem("text"), TeamSkill = skill } }
end

dofile(kFile)
GUIScoreboard.screenWidth = ScreenWidth
UpdateClient()   -- installs the scoreboard wrap

local board = setmetatable({}, { __index = GUIScoreboard })
local marines = NewTeam(kTeam1Index, "Frontiersmen (6 Players)")
local aliens = NewTeam(kTeam2Index, "Kharaa (6 Players)")
local room = NewTeam(kTeamReadyRoom, "Ready Room (2 Players)")
local function Update()
    for _, team in ipairs({ marines, aliens, room }) do GUIScoreboard.UpdateTeam(board, team) end
end
local function Prefix(team) return team.ssmReadyPrefix end
local function Shows(team, label)
    local p = Prefix(team)
    return p ~= nil and p.glyph.visible and p.text.visible and p.text.text == label
end

-- Tests ---------------------------------------------------------------------------------------

Update()
check(Shows(marines, "[Not Ready]") and Shows(aliens, "[Not Ready]"), "pregame: both teams not ready at first")
check(Prefix(marines).glyph.texture == "ui/ssm_ready_icons.dds" and Prefix(marines).glyph.coords[1] == 64, "not ready: the cross cell of the mod's own sheet")
check(Prefix(room) == nil or not Prefix(room).glyph.visible, "the ready room gets no prefix")
check(marines.GUIs.TeamName:GetPosition().x > 10, "the team name is moved right to make room")
local shifted = marines.GUIs.TeamName:GetPosition().x - 10
check(math.abs(marines.GUIs.TeamSkill:GetPosition().x - (10 + #marines.name * kCharWidth + 20 + shifted)) < 0.01, "the badge moves by the same amount")

-- The first team to ready (TeamReadyWaiting), then the other (TeamReadyChange).
Plugin:ReceiveTeamReadyWaiting({ ReadyTeam = kTeam2Index, WaitingTeam = kTeam1Index })
Update()
check(Shows(aliens, "[Ready]") and Shows(marines, "[Not Ready]"), "first team ready: TeamReadyWaiting")
check(Prefix(aliens).glyph.coords[1] == 0 and Prefix(aliens).text.color[2] == 1, "ready: tick and green")
Plugin:ReceiveTeamReadyChange({ Team = kTeam1Index, IsReady = true })
Update()
check(Shows(marines, "[Ready]"), "second team ready: TeamReadyChange")

-- A player backing out of a ready team.
Plugin:ReceiveTeamPlayerNotReady({ Team = kTeam1Index, PlayerName = "Pepe" })
Update()
check(Shows(marines, "[Not Ready]") and Shows(aliens, "[Ready]"), "a player backing out: TeamPlayerNotReady")

-- Countdown: everything goes, and the row goes back where the host had it.
Plugin:ReceiveTeamReadyChange({ Team = kTeam1Index, IsReady = true })
State = kGameState.Countdown
UpdateClient()
Update()
check(not Prefix(marines).glyph.visible and not Prefix(aliens).glyph.visible, "countdown: no prefix")
check(marines.GUIs.TeamName:GetPosition().x == 10, "countdown: the name back at the host's x")
State = kGameState.PreGame
Update()
check(Shows(marines, "[Not Ready]") and Shows(aliens, "[Not Ready]"), "the next pregame starts from not ready (states dropped at the countdown)")

-- An empty team: no prefix.
local empty = NewTeam(kTeam1Index, "Frontiersmen (0 Players)", {})
GUIScoreboard.UpdateTeam(board, empty)
check(not (Prefix(empty) and Prefix(empty).glyph.visible), "an empty team: no prefix")

-- Not enough room before the player columns: the tick or cross alone.
GUIScoreboard.screenWidth = 1024
local long = NewTeam(kTeam1Index, "Frontiersmen (16 Players)")
GUIScoreboard.UpdateTeam(board, long)
check(Prefix(long).glyph.visible and not Prefix(long).text.visible, "narrow screen: the label is dropped, the glyph stays")
GUIScoreboard.screenWidth = ScreenWidth

-- No tournament mode: nothing, and the row is untouched.
TournamentOn = false
Update()
check(not Prefix(marines).glyph.visible and marines.GUIs.TeamName:GetPosition().x == 10, "no tournament mode: nothing drawn, row untouched")
TournamentOn = true

-- The UI mod still drawing them: this file stands down.
ImprovedTooltips = { kShowTournamentReadyLabels = true }
Update()
check(not Prefix(marines).glyph.visible and marines.GUIs.TeamName:GetPosition().x == 10, "Improved Tooltips still drawing them: none from here")
ImprovedTooltips = { kShowTournamentReadyLabels = false }
Update()
check(Prefix(marines).glyph.visible, "Improved Tooltips without them: drawn here")
ImprovedTooltips = nil

-- The host moving its own items (a team's skill changing) is followed, not overwritten.
marines.name = "Frontiersmen (7 Players)"
Update()
local nameX = marines.GUIs.TeamName:GetPosition().x
Update()
check(marines.GUIs.TeamName:GetPosition().x == nameX, "steady across updates (no creeping shift)")

-- A reloaded plugin is wrapped again.
Plugin = {
    ReceiveTeamReadyChange = function() end,
    ReceiveTeamReadyWaiting = function() end,
    ReceiveTeamPlayerNotReady = function() end
}
Update()
Plugin:ReceiveTeamReadyChange({ Team = kTeam2Index, IsReady = true })
Update()
check(Shows(aliens, "[Ready]"), "a reloaded plugin is wrapped again")

print(string.format("%d passed, %d failed", passes, failures))
os.exit(failures == 0 and 0 or 1)
