-- Skill badge tooltip - client side (v1.83, the author's request 2026-12-11).
--
-- The tooltip on a scoreboard skill badge (the game's own, GetSkillIconTooltip in GUIScoreboard.lua)
-- is white text on black. Here:
--   - Marine lines (field and commander) in the Marine team color, kMarineTeamColor (#4DB1FF);
--     Alien lines in the Alien team color, kAlienTeamColor (#FFCA3A). v1.83 used the teal
--     kMarineTeamColorFloat and the orange kAlienFontColor; v1.91 (author 2026-12-18) moved to the
--     colors build 346's server browser gives player names, so every team color SSM shows matches.
--   - "Skill" is white when it is the average (a player on neither team) and in the side's color
--     when the game shows that side's skill there (a player on Marines or Aliens).
--   - Pregame, and any player on neither team: every line, as the game shows them ("since it's
--     pregame, players are subject to switch sides so it's better to keep all the info").
--   - During a round, a player on a team: only their own side. No "Skill" line, which repeats the
--     side's number, and no "Com Skill" in the commander part, which is the average ("during an
--     ongoing game I dont think there's a reason to show the skill of the other side, nor the
--     average of both sides"). "Com Tier" stays. The game already showed only the own side then.
--   - Bots: untouched.
--
-- How: the game builds the text in a file local, which UpdateTeam_BackgroundColor calls; that
-- upvalue is replaced (found through wrappers, 4 deep) with a builder that follows the rules above
-- and remembers the colored lines of the text it returned. GUIHoverTooltip:SetText is wrapped: when
-- it is given that text, the tooltip's own text item keeps the white lines and two more text items
-- on top hold the Marine and the Alien lines. Each of the three holds the whole text with the other
-- colors' lines left empty, so the game's own line spacing places every line where the single
-- white text had it, and the box is sized from the whole text as before. Any other text hides the
-- two items. A text the tooltip wraps differently is left white. No debug library, or the function
-- not found: one console line, and the game's tooltip stays as it is. An error: logged once, and
-- the game's own text is shown.

-- The game's team colors are 0xRRGGBB numbers (Globals.lua). Turned into a Color with plain maths,
-- so it needs no bit library.
local function ColorFromInt(value, fallback)
    if type(value) ~= "number" then
        value = fallback
    end
    return Color(math.floor(value / 65536) % 256 / 255, math.floor(value / 256) % 256 / 255, value % 256 / 255, 1)
end
local kMarineColor = ColorFromInt(kMarineTeamColor, 0x4DB1FF)
local kAlienColor = ColorFromInt(kAlienTeamColor, 0xFFCA3A)

local function Log(text)
    Shared.Message("[NS2 SUD] skill tooltip: " .. text)
end

-- Errors: each one once. The tooltip is rebuilt every frame it shows, and v1.83 printed its
-- error that often.
local logged = {}
local function LogOnce(text)
    text = tostring(text)
    if not logged[text] then
        logged[text] = true
        Log(text)
    end
end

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

-- The last text built here, and its lines as { text, color } (color nil = white).
local built = nil

local gameTooltip         -- the game's GetSkillIconTooltip
local preGameOwner, preGameIndex   -- its isPreGame upvalue

-- The tier names: the scoreboard's own ResolveLocalizedString is a file local too (v1.83 called a
-- global of that name, which does not exist in game, so every skill tooltip fell back to the
-- game's white text and logged an error each frame). Taken from the game's builder at install;
-- otherwise the game's Locale.ResolveString.
local resolveString = function(key)
    if not key then
        return ""
    end
    return Locale and Locale.ResolveString and Locale.ResolveString(key) or key
end

local function IsPreGame()
    if preGameOwner then
        local _, value = debug.getupvalue(preGameOwner, preGameIndex)
        return value == true
    end
    local gameInfo = GetGameInfoEntity and GetGameInfoEntity()
    return gameInfo ~= nil and gameInfo:GetState() <= kGameState.PreGame
end

-- The lines for player p, by the rules at the top.
local function BuildLines(skillIcon, p)
    local onTeam = p.isMarine or p.isAlien
    local full = not onTeam or IsPreGame()
    local own = p.isMarine and kMarineColor or (p.isAlien and kAlienColor or nil)

    local lines = { { skillIcon.tooltipText } }
    local function Add(text, color)
        lines[#lines + 1] = { text, color }
    end
    if full then
        Add(string.format("Skill: %.0f", p.playerSkill), own)
    end
    if full or p.isMarine then
        Add("Marine: " .. tostring(p.marineSkill), kMarineColor)
    end
    if full or p.isAlien then
        Add("Alien: " .. tostring(p.alienSkill), kAlienColor)
    end
    if full or p.isLastComm then
        Add("")
        Add("Com Tier: " .. resolveString(p.comSkillTierName) .. " (" .. tostring(p.comSkillTier) .. ")")
        if full then
            Add(string.format("Com Skill: %.0f", p.playerCommSkill))
        end
        if full or p.isMarine then
            Add("Marine: " .. tostring(p.marineCommSkill), kMarineColor)
        end
        if full or p.isAlien then
            Add("Alien: " .. tostring(p.alienCommSkill), kAlienColor)
        end
    end
    return lines
end

local function Joined(lines, color)
    local texts = {}
    for i, line in ipairs(lines) do
        texts[i] = (color == false or line[2] == color) and line[1] or ""
    end
    return table.concat(texts, "\n")
end

local function SkillTooltip(skillIcon, ...)
    local p = skillIcon and skillIcon.tooltipPlayer
    if p then
        local ok, lines = pcall(BuildLines, skillIcon, p)
        if ok then
            local text = Joined(lines, false)
            built = { text = text, lines = lines }
            return text
        end
        LogOnce(lines)
    end
    built = nil
    return gameTooltip(skillIcon, ...)
end

local function ColorItem(self, key)
    local item = self[key]
    if not item then
        item = GetGUIManager():CreateTextItem()
        item:SetAnchor(GUIItem.Left, GUIItem.Top)
        item:SetTextAlignmentX(GUIItem.Align_Min)
        item:SetTextAlignmentY(GUIItem.Align_Min)
        item:SetInheritsParentAlpha(true)
        self.background:AddChild(item)
        self[key] = item
    end
    return item
end

local function HideColors(self)
    if self.ssmMarineLines then
        self.ssmMarineLines:SetIsVisible(false)
        self.ssmAlienLines:SetIsVisible(false)
    end
end

local function ShowColors(self, text)
    if not (built and built.text == text and self.tooltip and self.background) then
        HideColors(self)
        return
    end
    -- Wrapped by the tooltip (a very long tier name): the lines no longer match, so all white.
    if self.tooltip:GetText() ~= text then
        HideColors(self)
        return
    end
    self.tooltip:SetText(Joined(built.lines, nil))
    for _, layer in ipairs({ { "ssmMarineLines", kMarineColor }, { "ssmAlienLines", kAlienColor } }) do
        local item = ColorItem(self, layer[1])
        item:SetFontName(self.tooltip:GetFontName())
        item:SetScale(self.tooltip:GetScale())
        item:SetPosition(self.tooltip:GetPosition())
        item:SetColor(layer[2])
        item:SetText(Joined(built.lines, layer[2]))
        item:SetIsVisible(true)
    end
end

local function Install()
    if not (debug and debug.getupvalue and debug.setupvalue) then
        Log("no debug library, so the game's tooltip stays as it is")
        return
    end
    local owner, index, original = FindUpvalue(GUIScoreboard.UpdateTeam_BackgroundColor, "GetSkillIconTooltip", 1, {})
    if not (owner and type(original) == "function") then
        Log("the game's skill tooltip was not found, so it stays as it is")
        return
    end
    gameTooltip = original
    preGameOwner, preGameIndex = FindUpvalue(original, "isPreGame", 1, {})
    local _, _, gameResolve = FindUpvalue(original, "ResolveLocalizedString", 1, {})
    if type(gameResolve) == "function" then
        resolveString = gameResolve
    end
    debug.setupvalue(owner, index, SkillTooltip)

    local oldSetText
    oldSetText = Class_ReplaceMethod("GUIHoverTooltip", "SetText", function(self, text, ...)
        local a, b, c = oldSetText(self, text, ...)
        local ok, err = pcall(ShowColors, self, text)
        if not ok then
            LogOnce(err)
            pcall(HideColors, self)
        end
        return a, b, c
    end)
end

-- Both classes exist once the game's GUI scripts are loaded: installed on the first client update
-- after that, as the ready labels are.
local installed = false
Event.Hook("UpdateClient", function()
    if installed or not (GUIScoreboard and GUIHoverTooltip) then
        return
    end
    installed = true
    local ok, err = pcall(Install)
    if not ok then
        Log(tostring(err))
    end
end)
