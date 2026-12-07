-- Join Pool - network messages (server and client register them in the same order).
--
-- SSM_JoinPoolQueue: the client ids of everyone in the pool, as ",5,12r,15u,", sent to everyone when
-- the pool changes and every few seconds, so the scoreboard can label them. "r" / "u" after an id: ready / not yet,
-- while that player is asked to ready (v1.81b).
-- SSM_JoinPoolAttention: sent to the two players asked to type !readyq, to flash their window.
-- SSM_Heading (v1.81b): a short action request shown in big magenta text in the middle of the
-- screen for a few seconds (the chat line with the details is sent too).

Shared.RegisterNetworkMessage("SSM_JoinPoolQueue", { clients = "string (512)" })
Shared.RegisterNetworkMessage("SSM_JoinPoolAttention", { seconds = "integer (0 to 255)" })
Shared.RegisterNetworkMessage("SSM_Heading", { text = "string (255)" })
