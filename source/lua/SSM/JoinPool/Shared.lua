-- Join Pool - network messages (server and client register them in the same order).
--
-- SSM_JoinPoolQueue: the client ids of everyone in the pool, as ",5,12r,15u,", sent to everyone when
-- the pool changes and every few seconds, so the scoreboard can label them. "r" / "u" after an id: ready / not yet,
-- while that player is asked to ready (v1.81b).
-- SSM_JoinPoolAttention: sent to the two players asked to type !readyq, to flash their window.
-- SSM_Heading (v1.81b): a short action request shown in big text in the middle of the screen for a
-- few seconds (the chat line with the details is sent too). v1.82: green, or magenta when `status`;
-- `sub`, when not empty, is a smaller magenta line under it.
-- SSM_QueueStatus (v1.82): the status line under the top of the HUD while a short team is being
-- filled; empty text hides it. A "%d" in the text is the seconds left, counted down by the client
-- from `seconds`.

Shared.RegisterNetworkMessage("SSM_JoinPoolQueue", { clients = "string (512)" })
Shared.RegisterNetworkMessage("SSM_JoinPoolAttention", { seconds = "integer (0 to 255)" })
Shared.RegisterNetworkMessage("SSM_Heading", { text = "string (255)", sub = "string (255)", status = "boolean" })
Shared.RegisterNetworkMessage("SSM_QueueStatus", { text = "string (255)", seconds = "float (0 to 600 by 0.1)" })
