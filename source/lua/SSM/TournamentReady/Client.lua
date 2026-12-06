-- Tournament ready labels - client side (v1.81, moved here from Bleu's Improved Tooltips 1.21 at the
-- author's request, 2026-12-06, so the UI mod can drop it ahead of the build 345 beta).
--
-- While Shine's tournament mode waits for both teams to ready up, each team's scoreboard header is
-- prefixed with its state:
--
--   [tick]  [Ready]      Frontiersmen (6 Players)  [skill badge]
--   [cross] [Not Ready]  Kharaa       (6 Players)  [skill badge]
--
-- Green text for ready, red for not; the tick and cross carry the meaning for red/green colorblind
-- players. Gone once the round's countdown starts, and nothing at all without tournament mode.
--
-- Where the state comes from: Shine broadcasts it only as changes, through three tournamentmode
-- messages, and its client half keeps none of it, so this file keeps its own table:
--   TeamReadyChange { Team, IsReady }        both directions, but only sent when the OTHER team
--                                            is already ready;
--   TeamReadyWaiting { ReadyTeam, Waiting }  the first team to ready (settles both teams);
--   TeamPlayerNotReady { Team, PlayerName }  a player on a ready team backing out (the only word
--                                            that the team is no longer ready).
-- The plugin's receivers are wrapped rather than the raw network messages: those only exist once the
-- plugin has loaded, and Shine looks receivers up on the plugin table at call time, so a wrapper put
-- in later still runs. A client that connects mid-pregame does not learn a team is already ready
-- until the next change (Shine sends no current state); it shows the cross until then.
--
-- Laying out the row: the prefix goes at the front of the header and the host's name and skill
-- badge are only ever shifted right by its width, read back from where the host put them, because
-- vanilla lays the row out name-then-badge (and caches the badge x) while Devnull's Enhanced
-- Scoreboard lays it out badge-then-name. The row is measured: if glyph, label, name and badge do
-- not fit before the player columns, the label is dropped and the tick or cross alone is kept.
--
-- While a copy of Bleu's Improved Tooltips that still draws these labels is loaded
-- (ImprovedTooltips.kShowTournamentReadyLabels true), this file draws nothing, so nobody gets two.

local kTexture = "ui/ssm_ready_icons.dds"
local kReadyCoords = { 0, 0, 64, 64 }       -- cell 0: tick
local kNotReadyCoords = { 64, 0, 128, 64 }  -- cell 1: cross

local kReadyText = "[Ready]"
local kNotReadyText = "[Not Ready]"
local kReadyColor = Color(0, 1, 0, 1)
local kNotReadyColor = Color(1, 0, 0, 1)

-- Fractions of the label's measured text height: glyph size (the cells ink 6..52 of 64, so 0.92
-- lines the plate up with the cap height), glyph to label, label to the team name.
local kGlyphHeightScale = 0.92
local kGlyphGap = 0.3
local kLabelGap = 0.5

local readyStates = {}   -- [team number] = true / false
local hookedPlugin

local function UIModDrawsThem()
    return ImprovedTooltips ~= nil and ImprovedTooltips.kShowTournamentReadyLabels == true
end

local function GetTournamentPlugin()
    if not (Shine and Shine.IsExtensionEnabled) then
        return nil
    end
    local enabled, plugin = Shine:IsExtensionEnabled("tournamentmode")
    return enabled and plugin or nil
end

local kReceivers = {
    ReceiveTeamReadyChange = function(data)
        if data.Team then
            readyStates[data.Team] = data.IsReady == true
        end
    end,
    ReceiveTeamReadyWaiting = function(data)
        if data.ReadyTeam then
            readyStates[data.ReadyTeam] = true
        end
        if data.WaitingTeam then
            readyStates[data.WaitingTeam] = false
        end
    end,
    ReceiveTeamPlayerNotReady = function(data)
        if data.Team then
            readyStates[data.Team] = false
        end
    end
}

-- Once per plugin instance (a reloaded plugin is wrapped again). A Shine version without one of
-- these receivers simply leaves it unwrapped.
local function EnsurePluginHook(plugin)
    if hookedPlugin == plugin then
        return
    end
    for name, apply in pairs(kReceivers) do
        local original = plugin[name]
        if original then
            plugin[name] = function(self, data, ...)
                original(self, data, ...)
                if data then
                    apply(data)
                end
            end
        end
    end
    hookedPlugin = plugin
end

-- Shine empties its own ready table when the game starts and resends nothing, so anything held here
-- is stale from the countdown on. Checked every client update, scoreboard open or not, so a round
-- reset while nobody looked at the board does not leave both teams reading [Ready].
Event.Hook("UpdateClient", function()
    if not next(readyStates) then
        return
    end
    local gameInfo = GetGameInfoEntity and GetGameInfoEntity()
    if gameInfo and gameInfo:GetState() >= kGameState.Countdown then
        readyStates = {}
    end
end)

-- The plugin, only while a pregame is waiting on it.
local function GetWaitingPlugin()
    local gameInfo = GetGameInfoEntity and GetGameInfoEntity()
    if not gameInfo or gameInfo:GetState() > kGameState.PreGame then
        return nil
    end
    local plugin = GetTournamentPlugin()
    if plugin then
        EnsurePluginHook(plugin)
    end
    return plugin
end

-- Where the player column headers start, unscaled (vanilla's formula, which Devnull's keeps).
local function GetColumnStartX(self)
    if GUIScoreboard.screenWidth < 1280 then
        return GUIScoreboard.kPlayerItemWidth
    end
    return self:GetTeamItemWidth() - GUIScoreboard.kTeamColumnSpacingX * 10
end

-- Whatever x we did not write last frame is the host's, and becomes the new base.
local function TrackBase(layout, item, baseKey, setKey)
    local x = item:GetPosition().x
    if layout[setKey] == nil or math.abs(x - layout[setKey]) > 0.01 then
        layout[baseKey] = x
    end
    return layout[baseKey]
end

-- Made once per team header, as children of its background (so a rebuilt scoreboard takes them).
local function GetPrefix(team)
    if not team.ssmReadyPrefix then
        local background = team.GUIs and team.GUIs.Background
        if not background then
            return nil
        end
        local glyph = GUIManager:CreateGraphicItem()
        glyph:SetTexture(kTexture)
        glyph:SetAnchor(GUIItem.Left, GUIItem.Top)
        -- The scoreboard clips its contents; every item in it uses this stencil function.
        glyph:SetStencilFunc(GUIItem.NotEqual)
        glyph:SetIsVisible(false)
        background:AddChild(glyph)

        local text = GUIManager:CreateTextItem()
        text:SetAnchor(GUIItem.Left, GUIItem.Top)
        text:SetTextAlignmentX(GUIItem.Align_Min)
        text:SetTextAlignmentY(GUIItem.Align_Min)
        text:SetStencilFunc(GUIItem.NotEqual)
        text:SetIsVisible(false)
        background:AddChild(text)

        team.ssmReadyPrefix = { glyph = glyph, text = text }
        team.ssmReadyLayout = {}
    end
    return team.ssmReadyPrefix
end

local function HidePrefix(team)
    local prefix = team.ssmReadyPrefix
    if prefix then
        prefix.glyph:SetIsVisible(false)
        prefix.text:SetIsVisible(false)
    end
end

-- The label in the team name's own font and scale, whatever scoreboard set it.
local function MatchFont(text, nameItem)
    local fontName = nameItem:GetFontName()
    if fontName then
        text:SetFontName(fontName)
    end
    text:SetScale(nameItem:GetScale())
end

-- Positions and shows what fits; returns how far the row moves right. Scaled pixels throughout.
local function LayOutPrefix(team, nameItem, nameY, rowStart, rightmost, limit, isReady)
    local prefix = GetPrefix(team)
    if not prefix then
        return 0
    end
    local label = isReady and kReadyText or kNotReadyText
    local coords = isReady and kReadyCoords or kNotReadyCoords

    MatchFont(prefix.text, nameItem)
    prefix.text:SetText(label)
    prefix.text:SetColor(isReady and kReadyColor or kNotReadyColor)

    local textHeight = nameItem:GetTextHeight(label) * nameItem:GetScale().x
    local labelWidth = prefix.text:GetTextWidth(label) * prefix.text:GetScale().x
    local glyphSize = textHeight * kGlyphHeightScale
    local glyphGap = textHeight * kGlyphGap
    local labelGap = textHeight * kLabelGap

    local withText = glyphSize + glyphGap + labelWidth + labelGap
    local glyphOnly = glyphSize + labelGap
    local showText = rightmost + withText <= limit

    prefix.glyph:SetSize(Vector(glyphSize, glyphSize, 0))
    prefix.glyph:SetPosition(Vector(rowStart, nameY + (textHeight - glyphSize) * 0.5, 0))
    prefix.glyph:SetTexturePixelCoordinates(coords[1], coords[2], coords[3], coords[4])
    prefix.glyph:SetIsVisible(true)

    if showText then
        prefix.text:SetPosition(Vector(rowStart + glyphSize + glyphGap, nameY, 0))
        prefix.text:SetIsVisible(true)
    else
        prefix.text:SetIsVisible(false)
    end
    return showText and withText or glyphOnly
end

local function MarkTeam(self, updateTeam)
    local gui = updateTeam.GUIs
    if not (gui and gui.TeamName and gui.TeamSkill) then
        return
    end
    local nameItem, badgeItem = gui.TeamName, gui.TeamSkill
    if not GetPrefix(updateTeam) then
        return
    end

    local layout = updateTeam.ssmReadyLayout
    local nameBase = TrackBase(layout, nameItem, "nameBase", "nameSet")
    local badgeBase = TrackBase(layout, badgeItem, "badgeBase", "badgeSet")
    local nameY = nameItem:GetPosition().y
    local badgeY = badgeItem:GetPosition().y
    local nameWidth = nameItem:GetTextWidth(nameItem:GetText()) * nameItem:GetScale().x
    local rowStart = math.min(nameBase, badgeBase)
    local rightmost = math.max(nameBase + nameWidth, badgeBase + badgeItem:GetSize().x)
    local limit = GetColumnStartX(self) * GUIScoreboard.kScalingFactor

    local teamNumber = updateTeam.TeamNumber
    local isPlayingTeam = teamNumber == kTeam1Index or teamNumber == kTeam2Index
    -- An empty team cannot be ready; the host hides its badge for the same reason.
    local hasPlayers = updateTeam.PlayerList ~= nil and #updateTeam.PlayerList > 0

    local shift = 0
    if isPlayingTeam and hasPlayers and not UIModDrawsThem() and GetWaitingPlugin() then
        shift = LayOutPrefix(updateTeam, nameItem, nameY, rowStart, rightmost, limit, readyStates[teamNumber] == true)
    else
        HidePrefix(updateTeam)
    end

    -- Only ever a shift off the host's positions; at zero both go back exactly where the host had them.
    layout.nameSet = nameBase + shift
    layout.badgeSet = badgeBase + shift
    nameItem:SetPosition(Vector(layout.nameSet, nameY, 0))
    badgeItem:SetPosition(Vector(layout.badgeSet, badgeY, 0))
end

-- The scoreboard class only exists once the game's GUI scripts are loaded: wrapped on the first
-- client update after that, as Join Pool's scoreboard label is.
local hooked = false
Event.Hook("UpdateClient", function()
    if hooked or not GUIScoreboard then
        return
    end
    hooked = true

    local oldUpdateTeam
    oldUpdateTeam = Class_ReplaceMethod("GUIScoreboard", "UpdateTeam", function(self, updateTeam, ...)
        local a, b, c = oldUpdateTeam(self, updateTeam, ...)
        local ok, err = pcall(MarkTeam, self, updateTeam)
        if not ok then
            Shared.Message("[NS2 SUD] ready labels: " .. tostring(err))
        end
        return a, b, c
    end)
end)
