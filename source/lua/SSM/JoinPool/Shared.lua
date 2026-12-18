-- Join Pool - network messages (server and client register them in the same order).
--
-- SSM_JoinPoolQueue: the client ids of everyone in the pool, as ",5,12r,15u,", sent to everyone when
-- the pool changes and every few seconds, so the scoreboard can label them. "r" / "u" after an id: ready / not yet,
-- while that player is asked to ready (v1.81b).
-- SSM_JoinPoolAttention: sent to the two players asked to type !readyq, to flash their window.
-- SSM_Heading (v1.81b): a short action request shown in big text in the middle of the screen for a
-- few seconds (the chat line with the details is sent too). v1.82: green, or magenta when `status`;
-- `sub`, when not empty, is a smaller magenta line under it. v1.91: parts of `sub` can be in a
-- team's color (SSM_JoinPool_ColorParts).
-- SSM_QueueStatus (v1.82): the status line under the top of the HUD while a short team is being
-- filled; empty text hides it. A "%d" in the text is the seconds left, counted down by the client
-- from `seconds`.

Shared.RegisterNetworkMessage("SSM_JoinPoolQueue", { clients = "string (512)" })
Shared.RegisterNetworkMessage("SSM_JoinPoolAttention", { seconds = "integer (0 to 255)" })
Shared.RegisterNetworkMessage("SSM_Heading", { text = "string (255)", sub = "string (255)", status = "boolean" })
Shared.RegisterNetworkMessage("SSM_QueueStatus", { text = "string (255)", seconds = "float (0 to 600 by 0.1)" })

-- v1.91 (author 2026-12-18): in the heading's smaller line, "{1}" starts Marine blue, "{2}" Alien
-- yellow and "{0}" goes back to magenta. Returns the parts in order as { text, team }, team nil
-- for magenta. The server only puts marks around team names, averages and the gap, never around a
-- player's name, so a name with braces cannot start a color.
function SSM_JoinPool_ColorParts(text)
    local parts, team, pos = {}, nil, 1
    while pos <= #text do
        local s, e, mark = text:find("{([012])}", pos)
        local piece = text:sub(pos, s and s - 1 or #text)
        if piece ~= "" then
            parts[#parts + 1] = { piece, team }
        end
        if not s then
            break
        end
        team = mark ~= "0" and tonumber(mark) or nil
        pos = e + 1
    end
    return parts
end
