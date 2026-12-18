-- Join Pool - client side.
--
-- Things the server cannot do on its own:
--   * The scoreboard: players in the join pool show "SUD Queue" in the status column of the
--     spectator / ready room block, where it would otherwise say "Spectator" (or nothing).
--   * The taskbar: when a player is asked to type !readyq, their game window flashes, the same
--     call the game makes when a round is about to start (Client.WindowNeedsAttention).
--   * The on-screen heading (v1.81b) and, while a short team is being filled, the status line
--     under the top of the HUD (v1.82), both at the end.

-- While queued players are asked to ready (a pair offer, or a short team), everyone sees where
-- each one stands (v1.81b, author 2026-12-07): "SUD Queue - Ready" or "SUD Queue - Unready".
-- v1.82 (author 2026-12-07: "to further convey status at a glance"): ready in green, unready in
-- dark orange; plain "SUD Queue" keeps the row's own color.
local kLabels = { [""] = "SUD Queue", r = "SUD Queue - Ready", u = "SUD Queue - Unready" }
local kLabelColors = { r = Color(0, 1, 0, 1), u = Color(1, 0.55, 0, 1) }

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

-- A row's status color as the game set it, kept the first time this file recolors it, so it can
-- be put back (rows are reused as players come and go).
local function SetStatusColor(row, color)
    if color then
        row.ssmStatusColor = row.ssmStatusColor or row.Status:GetColor()
        row.Status:SetColor(color)
    elseif row.ssmStatusColor then
        row.Status:SetColor(row.ssmStatusColor)
        row.ssmStatusColor = nil
    end
end

-- The scoreboard class only exists once the game's GUI scripts are loaded, and other mods may
-- rewrite the same status column, so the wrap goes in on the first client update after the class
-- exists, after the others.
local function LabelQueued(updateTeam, scores)
    if updateTeam.TeamNumber ~= kTeamReadyRoom then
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
        if row.Status then
            local mark = Queued[record.ClientIndex]
            if mark then
                row.Status:SetText(kLabels[mark] or kLabels[""])
            end
            SetStatusColor(row, mark and kLabelColors[mark] or nil)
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

-- On-screen heading (v1.81b, author 2026-12-07): action requests (ready up, the admins' !okq...)
-- also show in big text in the middle of the screen, like the game's own centre notices, for
-- kHeadingSeconds and then fade. A new heading replaces the one showing. The chat line with the
-- details comes too.
-- v1.82 (author 2026-12-07): green, as action requests are in chat, or magenta for a status (the
-- pick waiting for an !okq); the plain font of the game's team messages ("New exosuit modules:
-- refit at an Armory", AgencyFB Large at 1:1, no outline). An optional smaller magenta line goes
-- under it (the admins' team averages after joining). v1.91 (author 2026-12-18): in that line each
-- side and the gap take the team's color, the game's kMarineTeamColor and kAlienTeamColor (the
-- 346 server browser's), drawn as one text item per part, side by side, centered together.
local kHeadingSeconds = 5
local kHeadingFade = 1
local kActionColor = { 0, 1, 0 }   -- the green of action lines in chat
local kStatusColor = { 1, 0, 1 }   -- the magenta of the [NS2 SUD] tag
local kHeadingY = 0.3              -- from the top, as a share of the screen height
local kSubOffset = 38              -- the smaller line, this far below (at 1080p)

local heading = nil   -- { item, subs, subColors, color, shownAt }

-- The game's team colors are 0xRRGGBB numbers (Globals.lua); plain maths, no bit library.
local function ColorFromInt(value, fallback)
    if type(value) ~= "number" then
        value = fallback
    end
    return { math.floor(value / 65536) % 256 / 255, math.floor(value / 256) % 256 / 255, value % 256 / 255 }
end
local kSubTeamColors = { [1] = ColorFromInt(kMarineTeamColor, 0x4DB1FF), [2] = ColorFromInt(kAlienTeamColor, 0xFFCA3A) }

local function NewText(fontName, fallback)
    local item = GUIManager:CreateTextItem()
    item:SetFontName(Fonts and Fonts[fontName] or fallback)
    item:SetAnchor(GUIItem.Middle, GUIItem.Top)
    item:SetTextAlignmentX(GUIItem.Align_Center)
    item:SetTextAlignmentY(GUIItem.Align_Center)
    item:SetLayer(kGUILayerPlayerHUDForeground4)
    item:SetIsVisible(false)
    return item
end

local function HeadingItems()
    if not heading then
        heading = {
            item = NewText("kAgencyFB_Large", "fonts/AgencyFB_large.fnt"),
            subs = {},
            subColors = {}
        }
    end
    return heading
end

local function SetHeadingAlpha(alpha)
    local c = heading.color
    heading.item:SetColor(Color(c[1], c[2], c[3], alpha))
    for i, item in ipairs(heading.subs) do
        local s = heading.subColors[i] or kStatusColor
        item:SetColor(Color(s[1], s[2], s[3], alpha))
    end
end

local function HideSubs(from)
    for i = from, #heading.subs do
        heading.subs[i]:SetIsVisible(false)
    end
end

-- The smaller line: one text item per colored part, left-aligned one after the other, the whole
-- line centered.
local function ShowSub(text, y, scale)
    local parts = SSM_JoinPool_ColorParts and SSM_JoinPool_ColorParts(text) or { { text } }
    local widths, total = {}, 0
    for i, part in ipairs(parts) do
        local item = heading.subs[i]
        if not item then
            item = NewText("kAgencyFB_Medium", "fonts/AgencyFB_medium.fnt")
            item:SetTextAlignmentX(GUIItem.Align_Min)
            heading.subs[i] = item
        end
        item:SetText(part[1])
        item:SetScale(Vector(scale, scale, 0))
        widths[i] = item:GetTextWidth(part[1]) * scale
        total = total + widths[i]
    end
    local x = -total / 2
    heading.subColors = {}
    for i, part in ipairs(parts) do
        local item = heading.subs[i]
        item:SetPosition(Vector(x, y, 0))
        item:SetIsVisible(true)
        heading.subColors[i] = kSubTeamColors[part[2]] or kStatusColor
        x = x + widths[i]
    end
    HideSubs(#parts + 1)
end

Client.HookNetworkMessage("SSM_Heading", function(message)
    local ok, err = pcall(function()
        local items = HeadingItems()
        local scale = GUIScale(1)
        local y = Client.GetScreenHeight() * kHeadingY
        items.item:SetText(message.text or "")
        items.item:SetScale(Vector(scale, scale, 0))
        items.item:SetPosition(Vector(0, y, 0))
        ShowSub(message.sub or "", y + GUIScale(kSubOffset), scale)
        items.color = message.status and kStatusColor or kActionColor
        SetHeadingAlpha(1)
        items.item:SetIsVisible(true)
        items.shownAt = Shared.GetTime(true)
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
    if age >= kHeadingSeconds + kHeadingFade then
        heading.item:SetIsVisible(false)
        HideSubs(1)
        heading.shownAt = nil
    elseif age > kHeadingSeconds then
        SetHeadingAlpha(1 - (age - kHeadingSeconds) / kHeadingFade)
    end
end)

-- Status line (v1.82, author 2026-12-07): while a short team is being filled, everyone sees
-- "SUD Queue - Finding a Replacement in 18s" counting down, then "All specs are ready" or "Waiting
-- for an admin's !okq". Magenta (a status), the size of Shine's all talk line (AgencyFB Medium at
-- 1:1), on a black box at 70% like the Hive Spawn Selector's, just under the top bar of the HUD
-- (author: at the bottom it covered the weapon and ability bar). The server sends it when it
-- changes and every few seconds; a "%d" in the text is counted down here in between.
local kStatusY = 96                 -- centre of the line, from the top, at 1080p
local kStatusPadding = { 12, 3 }    -- box around the text, at 1080p
local kStatusBoxAlpha = 0.7

local status = nil   -- { box, text, template, endsAt, shown }

local function StatusItems()
    if status then
        return status
    end
    local box = GUIManager:CreateGraphicItem()
    box:SetColor(Color(0, 0, 0, kStatusBoxAlpha))
    box:SetAnchor(GUIItem.Middle, GUIItem.Top)
    box:SetLayer(kGUILayerPlayerHUDForeground4)
    box:SetIsVisible(false)
    local text = GUIManager:CreateTextItem()
    text:SetFontName(Fonts and Fonts.kAgencyFB_Medium or "fonts/AgencyFB_medium.fnt")
    text:SetAnchor(GUIItem.Middle, GUIItem.Center)
    text:SetTextAlignmentX(GUIItem.Align_Center)
    text:SetTextAlignmentY(GUIItem.Align_Center)
    text:SetColor(Color(kStatusColor[1], kStatusColor[2], kStatusColor[3], 1))
    box:AddChild(text)
    status = { box = box, text = text }
    return status
end

local function ShowStatusText(line)
    if line == status.shown then
        return
    end
    status.shown = line
    local scale = GUIScale(1)
    status.text:SetScale(Vector(scale, scale, 0))
    status.text:SetText(line)
    local width = status.text:GetTextWidth(line) * scale + 2 * GUIScale(kStatusPadding[1])
    local height = status.text:GetTextHeight(line) * scale + 2 * GUIScale(kStatusPadding[2])
    status.box:SetSize(Vector(width, height, 0))
    status.box:SetPosition(Vector(-width / 2, GUIScale(kStatusY) - height / 2, 0))
end

local function StatusLine()
    if not status.template:find("%d", 1, true) then
        return status.template
    end
    local left = math.max(0, math.ceil(status.endsAt - Shared.GetTime(true) - 1e-6))
    return (status.template:gsub("%%d", tostring(left)))
end

Client.HookNetworkMessage("SSM_QueueStatus", function(message)
    local ok, err = pcall(function()
        local items = StatusItems()
        local text = message.text or ""
        if text == "" then
            items.template = nil
            items.shown = nil
            items.box:SetIsVisible(false)
            return
        end
        items.template = text
        items.endsAt = Shared.GetTime(true) + (message.seconds or 0)
        ShowStatusText(StatusLine())
        items.box:SetIsVisible(true)
    end)
    if not ok then
        Shared.Message("[NS2 SUD] status: " .. tostring(err))
    end
end)

Event.Hook("UpdateClient", function()
    if not (status and status.template) then
        return
    end
    local ok, err = pcall(function() ShowStatusText(StatusLine()) end)
    if not ok then
        status.template = nil
        Shared.Message("[NS2 SUD] status: " .. tostring(err))
    end
end)
