-- Logic test for the skill badge tooltip (v1.83), run outside the game against the real client file:
--   lua test/skilltooltip.lua        (from the repo root)
--
-- Stubs the scoreboard (a copy of the game's GetSkillIconTooltip as a file local of
-- UpdateTeam_BackgroundColor, with its isPreGame) and GUIHoverTooltip. Proves which lines show
-- when, their colors, the three text layers lining up line for line, bots, other tooltips, a
-- wrapped text, a wrapper around the scoreboard method, and the fallbacks. It says nothing about
-- how it looks in game.

local kFile = "source/lua/SSM/SkillTooltip/Client.lua"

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

kTeam1Index, kTeam2Index = 1, 2
kGameState = { NotStarted = 1, WarmUp = 2, PreGame = 3, Countdown = 4, Started = 5 }
GUIItem = { Left = 0, Top = 0, Align_Min = 0 }
function Vector(x, y, z) return { x = x, y = y, z = z } end
function Color(r, g, b, a) return { r, g, b, a or 1 } end
kMarineTeamColor = 0x4DB1FF
kAlienTeamColor = 0xFFCA3A
-- No global ResolveLocalizedString: in the game it is a file local of GUIScoreboard.lua (v1.83
-- called it as a global and failed on every tooltip). Locale is the game's global lookup.
local kStrings = { SKILLTIER_SQUADLEADER = "Squad Leader" }
Locale = { ResolveString = function(key) return kStrings[key] end }

local Logged = {}
Shared = { Message = function(text) Logged[#Logged + 1] = text end }

local Hooks = {}
Event = { Hook = function(name, fn) Hooks[name] = fn end }
function Class_ReplaceMethod(className, methodName, method)
    local original = _G[className][methodName]
    assert(original ~= nil, methodName)
    _G[className][methodName] = method
    return original
end

local function NewItem()
    local item = { visible = true, text = "", font = "fonts/AgencyFB_small.fnt", scale = Vector(1, 1, 0),
        pos = Vector(0, 0, 0), color = Color(1, 1, 1, 1) }
    function item:SetAnchor() end
    function item:SetTextAlignmentX() end
    function item:SetTextAlignmentY() end
    function item:SetInheritsParentAlpha() end
    function item:SetIsVisible(v) self.visible = v end
    function item:SetFontName(f) self.font = f end
    function item:GetFontName() return self.font end
    function item:SetScale(s) self.scale = s end
    function item:GetScale() return self.scale end
    function item:SetText(t) self.text = t end
    function item:GetText() return self.text end
    function item:SetColor(c) self.color = c end
    function item:SetPosition(p) self.pos = p end
    function item:GetPosition() return self.pos end
    function item:AddChild(child) self.children = self.children or {}; self.children[#self.children + 1] = child end
    return item
end
function GetGUIManager() return { CreateTextItem = function() return NewItem() end } end

-- The game's tooltip: its SetText wraps long lines (here: a line over WrapAt characters).
local WrapAt = 400
local function WordWrap(_, text)
    local out = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        if #line > WrapAt then line = line:sub(1, WrapAt) .. "\n" .. line:sub(WrapAt + 1) end
        out[#out + 1] = line
    end
    return table.concat(out, "\n")
end
local function LoadTooltipClass()
    GUIHoverTooltip = {}
    function GUIHoverTooltip:SetText(text)
        self.tooltip:SetScale(Vector(1, 1, 0))
        self.tooltip:SetFontName("fonts/AgencyFB_small.fnt")
        local wrapped = WordWrap(self.tooltip, text)
        self.sizedFrom = wrapped
        self.tooltip:SetText(wrapped)
        self.tooltip:SetPosition(Vector(10, 10, 0))
    end
end
local function NewTooltip()
    local tip = setmetatable({ background = NewItem(), tooltip = NewItem() }, { __index = GUIHoverTooltip })
    tip.background:AddChild(tip.tooltip)
    return tip
end

-- A copy of the game's builder (GUIScoreboard.lua, build 346), as a file local with isPreGame.
local function LoadScoreboard()
    local isPreGame = false
    local function ResolveLocalizedString(key)
        if not key then return "" end
        return Locale.ResolveString(key) or key
    end
    local function GetSkillIconTooltip(skillIcon)
        local p = skillIcon.tooltipPlayer
        if not p then
            return skillIcon.tooltipText
        end
        local showAll = not (p.isMarine or p.isAlien) or isPreGame
        local lines = { skillIcon.tooltipText, string.format("Skill: %.0f", p.playerSkill) }
        if showAll or p.isMarine then lines[#lines + 1] = "Marine: " .. tostring(p.marineSkill) end
        if showAll or p.isAlien then lines[#lines + 1] = "Alien: " .. tostring(p.alienSkill) end
        if showAll or p.isLastComm then
            lines[#lines + 1] = ""
            lines[#lines + 1] = "Com Tier: " .. ResolveLocalizedString(p.comSkillTierName) .. " (" .. tostring(p.comSkillTier) .. ")"
            lines[#lines + 1] = string.format("Com Skill: %.0f", p.playerCommSkill)
            if showAll or p.isMarine then lines[#lines + 1] = "Marine: " .. tostring(p.marineCommSkill) end
            if showAll or p.isAlien then lines[#lines + 1] = "Alien: " .. tostring(p.alienCommSkill) end
        end
        return table.concat(lines, "\n")
    end
    GUIScoreboard = {}
    function GUIScoreboard:UpdateTeam_BackgroundColor(skillIcon)
        return GetSkillIconTooltip(skillIcon)
    end
    return function(value) isPreGame = value end, GetSkillIconTooltip
end

local SetPreGame, Vanilla
local function Load()
    Hooks, Logged = {}, {}
    SetPreGame, Vanilla = LoadScoreboard()
    LoadTooltipClass()
    dofile(kFile)
    Hooks.UpdateClient()
end

-- A player: field 2450 (offset +120), commander 1800 (offset -150).
local function Icon(team, lastComm)
    local p = { isMarine = team == 1, isAlien = team == 2, isLastComm = lastComm == true,
        playerSkill = team == 1 and 2570 or (team == 2 and 2330 or 2450), marineSkill = 2570, alienSkill = 2330,
        playerCommSkill = 1800, marineCommSkill = 1650, alienCommSkill = 1950,
        comSkillTierName = "SKILLTIER_SQUADLEADER", comSkillTier = 3 }
    return { tooltipText = "Skill Tier: Veteran (4)", tooltipPlayer = p }
end

local function Show(tip, icon)
    local text = GUIScoreboard.UpdateTeam_BackgroundColor({}, icon)
    tip:SetText(text)
    return text
end

local function Lines(text)
    local out = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do out[#out + 1] = line end
    return out
end

-- The three layers line up line for line, and together give the whole text.
local function LayersMatch(tip, text)
    local all = Lines(text)
    local w, m, a = Lines(tip.tooltip.text), Lines(tip.ssmMarineLines.text), Lines(tip.ssmAlienLines.text)
    if #w ~= #all or #m ~= #all or #a ~= #all then return false end
    for i, line in ipairs(all) do
        local filled = 0
        for _, layer in ipairs({ w, m, a }) do
            if layer[i] ~= "" then
                if layer[i] ~= line then return false end
                filled = filled + 1
            end
        end
        if filled ~= (line == "" and 0 or 1) then return false end
    end
    return true
end

local function LayerOf(tip, line)
    for _, entry in ipairs({ { tip.tooltip, "white" }, { tip.ssmMarineLines, "marine" }, { tip.ssmAlienLines, "alien" } }) do
        for _, l in ipairs(Lines(entry[1].text)) do
            if l == line then return entry[2] end
        end
    end
end

-- ---------------------------------------------------------------------------------------------
Load()
local tip = NewTooltip()
check(#Logged == 0, "installs without a log line")

-- A spectator or ready room player: everything, Skill is the average (white), at any time.
local text = Show(tip, Icon(0))
check(text == "Skill Tier: Veteran (4)\nSkill: 2450\nMarine: 2570\nAlien: 2330\n\nCom Tier: Squad Leader (3)\nCom Skill: 1800\nMarine: 1650\nAlien: 1950",
    "off a team, during a round: every line, as the game shows them")
check(text == Vanilla(Icon(0)), "off a team: the same text as the game's")
check(tip.sizedFrom == text, "the box is sized from the whole text")
check(LayersMatch(tip, text), "three layers line up line for line")
check(LayerOf(tip, "Skill: 2450") == "white" and LayerOf(tip, "Skill Tier: Veteran (4)") == "white", "average Skill and the tier in white")
check(LayerOf(tip, "Marine: 2570") == "marine" and LayerOf(tip, "Marine: 1650") == "marine", "Marine lines (field and commander) in the Marine color")
check(LayerOf(tip, "Alien: 2330") == "alien" and LayerOf(tip, "Alien: 1950") == "alien", "Alien lines (field and commander) in the Alien color")
check(LayerOf(tip, "Com Tier: Squad Leader (3)") == "white" and LayerOf(tip, "Com Skill: 1800") == "white", "Com Tier and Com Skill in white")
local function Same(c, r, g, b) return math.abs(c[1] - r / 255) < 1e-9 and math.abs(c[2] - g / 255) < 1e-9 and math.abs(c[3] - b / 255) < 1e-9 and c[4] == 1 end
check(Same(tip.ssmMarineLines.color, 0x4D, 0xB1, 0xFF) and Same(tip.ssmAlienLines.color, 0xFF, 0xCA, 0x3A), "v1.91: the game's kMarineTeamColor and kAlienTeamColor (the 346 browser's)")
check(tip.ssmMarineLines.visible and tip.ssmAlienLines.visible, "both color layers shown")
check(tip.ssmMarineLines.pos.x == 10 and tip.ssmMarineLines.pos.y == 10 and tip.ssmAlienLines.font == tip.tooltip.font,
    "color layers at the text's place, in its font")

-- Pregame on Marines: every line, Skill (the Marine skill) in the Marine color.
SetPreGame(true)
text = Show(tip, Icon(1))
check(text == Vanilla(Icon(1)), "pregame on a team: the same text as the game's")
check(#Lines(text) == 9 and LayerOf(tip, "Skill: 2570") == "marine", "pregame on Marines: all lines, Skill in the Marine color")
check(LayersMatch(tip, text), "pregame: layers line up")
text = Show(tip, Icon(2))
check(LayerOf(tip, "Skill: 2330") == "alien" and LayerOf(tip, "Alien: 2330") == "alien", "pregame on Aliens: Skill in the Alien color")
text = Show(tip, Icon(0))
check(LayerOf(tip, "Skill: 2450") == "white", "pregame off a team: Skill white")

-- During a round on a team: own side only, no Skill, no Com Skill.
SetPreGame(false)
text = Show(tip, Icon(1))
check(text == "Skill Tier: Veteran (4)\nMarine: 2570", "Marine during a round: the tier and the Marine line only")
check(LayerOf(tip, "Marine: 2570") == "marine" and LayersMatch(tip, text), "Marine line in the Marine color")
text = Show(tip, Icon(2))
check(text == "Skill Tier: Veteran (4)\nAlien: 2330", "Alien during a round: the tier and the Alien line only")
text = Show(tip, Icon(2, true))
check(text == "Skill Tier: Veteran (4)\nAlien: 2330\n\nCom Tier: Squad Leader (3)\nAlien: 1950",
    "Alien last commander during a round: no Skill, no Com Skill, Com Tier kept")
check(LayersMatch(tip, text) and LayerOf(tip, "Alien: 1950") == "alien" and LayerOf(tip, "Com Tier: Squad Leader (3)") == "white",
    "commander part colored, layers line up with the blank line")
text = Show(tip, Icon(1, true))
check(text == "Skill Tier: Veteran (4)\nMarine: 2570\n\nCom Tier: Squad Leader (3)\nMarine: 1650", "Marine last commander during a round")

-- A bot: the game's text, all white.
local bot = { tooltipText = "NS2 Bot" }
text = Show(tip, bot)
check(text == "NS2 Bot" and tip.tooltip.text == "NS2 Bot", "bot: the game's text")
check(not tip.ssmMarineLines.visible and not tip.ssmAlienLines.visible, "bot: no color layers")

-- Another tooltip (a badge's name) after a skill one: the color layers go.
Show(tip, Icon(0))
tip:SetText("Developer")
check(tip.tooltip.text == "Developer" and not tip.ssmMarineLines.visible and not tip.ssmAlienLines.visible,
    "another text: shown as given, no color layers")
local other = NewTooltip()
other:SetText("Some menu tooltip")
check(other.tooltip.text == "Some menu tooltip" and other.ssmMarineLines == nil, "other tooltips: untouched, nothing added")

-- A text the tooltip wraps: left white.
WrapAt = 20
text = Show(tip, Icon(0))
check(tip.tooltip.text ~= text and tip.tooltip.text:find("Com Tier: Squad Lead\ner (3)", 1, true) ~= nil, "wrapped: the tooltip keeps its own wrapped text")
check(not tip.ssmMarineLines.visible and not tip.ssmAlienLines.visible, "wrapped: no color layers")
WrapAt = 400

-- Our builder failing on a record: logged, and the game's own builder answers.
-- (a record %.0f cannot format: the game's builder fails on it too, as it would without SSM)
local odd = Icon(0)
odd.tooltipPlayer.playerSkill = "n/a"
Logged = {}
local ok = pcall(GUIScoreboard.UpdateTeam_BackgroundColor, {}, odd)
check(not ok, "the game's builder gets the record and fails as it would without SSM")
check(#Logged == 1 and Logged[1]:find("[NS2 SUD] skill tooltip:", 1, true) == 1, "our builder's error is logged")
for _ = 1, 5 do pcall(GUIScoreboard.UpdateTeam_BackgroundColor, {}, odd) end
check(#Logged == 1, "the same error is logged once, not every frame (v1.83a)")
Logged = {}

-- Another mod wrapping the scoreboard method first: still found.
Hooks, Logged = {}, {}
SetPreGame, Vanilla = LoadScoreboard()
LoadTooltipClass()
local inner = GUIScoreboard.UpdateTeam_BackgroundColor
GUIScoreboard.UpdateTeam_BackgroundColor = function(self, ...) return inner(self, ...) end
dofile(kFile)
Hooks.UpdateClient()
tip = NewTooltip()
check(Show(tip, Icon(1)) == "Skill Tier: Veteran (4)\nMarine: 2570" and #Logged == 0, "through another mod's wrapper")
SetPreGame(true)
check(Show(tip, Icon(1)):find("Com Tier: Squad Leader (3)", 1, true) ~= nil and #Logged == 0,
    "the tier name through the scoreboard's own ResolveLocalizedString, past the wrapper")
SetPreGame(false)

-- Waits for both classes.
Hooks, Logged = {}, {}
SetPreGame, Vanilla = LoadScoreboard()
GUIHoverTooltip = nil
dofile(kFile)
Hooks.UpdateClient()
check(#Logged == 0, "no tooltip class yet: waits quietly")
LoadTooltipClass()
Hooks.UpdateClient()
tip = NewTooltip()
check(Show(tip, Icon(1)) == "Skill Tier: Veteran (4)\nMarine: 2570", "installed once the class exists")

-- The game's function renamed or gone: one line, the game's tooltip untouched.
Hooks, Logged = {}, {}
LoadTooltipClass()
GUIScoreboard = { UpdateTeam_BackgroundColor = function(self, icon) return icon.tooltipText end }
dofile(kFile)
Hooks.UpdateClient()
Hooks.UpdateClient()
check(#Logged == 1 and Logged[1] == "[NS2 SUD] skill tooltip: the game's skill tooltip was not found, so it stays as it is",
    "not found: logged once")
tip = NewTooltip()
check(Show(tip, Icon(1)) == "Skill Tier: Veteran (4)" and tip.ssmMarineLines == nil, "not found: the game's tooltip as it is")

-- No debug library: one line.
Hooks, Logged = {}, {}
SetPreGame, Vanilla = LoadScoreboard()
LoadTooltipClass()
local savedDebug = debug
debug = nil
dofile(kFile)
Hooks.UpdateClient()
debug = savedDebug
check(#Logged == 1 and Logged[1] == "[NS2 SUD] skill tooltip: no debug library, so the game's tooltip stays as it is", "no debug library: logged once")
SetPreGame(false)
check(GUIScoreboard.UpdateTeam_BackgroundColor({}, Icon(1)) == Vanilla(Icon(1)), "no debug library: the game's text")

print(string.format("%d passed, %d failed", passes, failures))
os.exit(failures == 0 and 0 or 1)
