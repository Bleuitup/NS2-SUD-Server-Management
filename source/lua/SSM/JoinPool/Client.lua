-- Join Pool - client side.
--
-- Three things the server cannot do on its own (the third, v1.81b: the on-screen heading, at the end):
--   * The scoreboard: players in the join pool show "SUD Queue" in the status column of the
--     spectator / ready room block, where it would otherwise say "Spectator" (or nothing).
--   * The taskbar: when a player is asked to type !readyq, their game window flashes, the same
--     call the game makes when a round is about to start (Client.WindowNeedsAttention).

-- While queued players are asked to ready (a pair offer, or a short team), everyone sees where
-- each one stands (v1.81b, author 2026-12-07): "SUD Queue - Ready" or "SUD Queue - Unready".
local kLabels = { [""] = "SUD Queue", r = "SUD Queue - Ready", u = "SUD Queue - Unready" }

local Queued = {}   -- [client index] = "" (in the queue), "r" (ready) or "u" (asked, not ready)

Client.HookNetworkMessage("SSM_JoinPoolQueue", function(message)
    Queued = {}
    for id, mark in string.gmatch(message.clients or "", "(%d+)([ru]?)") do
        Queued[tonumber(id)] = mark
    end
end)

Client.HookNetworkMessage("SSM_JoinPoolAttention", function()
    if Client.WindowNeedsAttention then
        Client.WindowNeedsAttention()
    end
end)

-- The scoreboard class only exists once the game's GUI scripts are loaded, and other mods may
-- rewrite the same status column, so the wrap goes in on the first client update after the class
-- exists, after the others.
local function LabelQueued(updateTeam, scores)
    if updateTeam.TeamNumber ~= kTeamReadyRoom or not next(Queued) then
        return
    end
    local rows = updateTeam.PlayerList
    scores = scores or (updateTeam.GetScores and updateTeam.GetScores())
    if not (rows and scores) then
        return
    end
    for i, record in ipairs(scores) do
        local row = rows[i]
        if not row then
            return
        end
        local mark = Queued[record.ClientIndex]
        if row.Status and mark then
            row.Status:SetText(kLabels[mark] or kLabels[""])
        end
    end
end

local hooked = false
Event.Hook("UpdateClient", function()
    if hooked or not GUIScoreboard then
        return
    end
    hooked = true

    local oldUpdateTeam
    oldUpdateTeam = Class_ReplaceMethod("GUIScoreboard", "UpdateTeam", function(self, updateTeam, scores, ...)
        local a, b, c = oldUpdateTeam(self, updateTeam, scores, ...)
        local ok, err = pcall(LabelQueued, updateTeam, scores)
        if not ok then
            Shared.Message("[NS2 SUD] Join Pool scoreboard: " .. tostring(err))
        end
        return a, b, c
    end)
end)

-- On-screen heading (v1.81b, author 2026-12-07): action requests (ready up, the waiting pick, the
-- admins' !okq) also show in big magenta text in the middle of the screen, like the game's own
-- centre notices, for kHeadingSeconds and then fade. A new heading replaces the one showing. The
-- chat line with the details comes too.
local kHeadingSeconds = 5
local kHeadingFade = 1
local kHeadingColor = { 1, 0, 1 }   -- the magenta of the [NS2 SUD] tag
local kHeadingY = 0.3               -- from the top, as a share of the screen height
local kHeadingScale = 1.25

local heading = nil   -- { item, shownAt }

local function HeadingItem()
    if heading and heading.item then
        return heading.item
    end
    local item = GUIManager:CreateTextItem()
    item:SetFontName(Fonts and Fonts.kAgencyFB_Large_Bordered or "fonts/AgencyFB_large_bordered.fnt")
    item:SetAnchor(GUIItem.Middle, GUIItem.Top)
    item:SetTextAlignmentX(GUIItem.Align_Center)
    item:SetTextAlignmentY(GUIItem.Align_Center)
    item:SetLayer(kGUILayerPlayerHUDForeground4)
    item:SetIsVisible(false)
    heading = { item = item }
    return item
end

local function PlaceHeading(item)
    local scale = GUIScale(kHeadingScale)
    item:SetScale(Vector(scale, scale, 0))
    item:SetPosition(Vector(0, Client.GetScreenHeight() * kHeadingY, 0))
end

Client.HookNetworkMessage("SSM_Heading", function(message)
    local ok, err = pcall(function()
        local item = HeadingItem()
        item:SetText(message.text or "")
        PlaceHeading(item)
        item:SetColor(Color(kHeadingColor[1], kHeadingColor[2], kHeadingColor[3], 1))
        item:SetIsVisible(true)
        heading.shownAt = Shared.GetTime(true)
    end)
    if not ok then
        Shared.Message("[NS2 SUD] heading: " .. tostring(err))
    end
end)

Event.Hook("UpdateClient", function()
    if not (heading and heading.shownAt) then
        return
    end
    local age = Shared.GetTime(true) - heading.shownAt
    local item = heading.item
    if age >= kHeadingSeconds + kHeadingFade then
        item:SetIsVisible(false)
        heading.shownAt = nil
    elseif age > kHeadingSeconds then
        local alpha = 1 - (age - kHeadingSeconds) / kHeadingFade
        item:SetColor(Color(kHeadingColor[1], kHeadingColor[2], kHeadingColor[3], alpha))
    end
end)
