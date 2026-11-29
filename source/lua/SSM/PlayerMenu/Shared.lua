-- Player Menu - network messages (server and client register them in the same order).
--
-- SSM_RequestMute (client to server): whether this player wants to hear that player's requests.
-- SSM_TeamPing (to the team): who placed the ping now in the game's one ping slot per team.
-- SSM_AllowStatus (only to admins who may use sud_allow, only with the skill requirement on): the
-- client ids of players in the allow group and of players in other Shine groups, as ",5,12,".

Shared.RegisterNetworkMessage("SSM_RequestMute", { clientIndex = "entityid", muted = "boolean" })
Shared.RegisterNetworkMessage("SSM_TeamPing", { clientIndex = "entityid", time = "time" })
Shared.RegisterNetworkMessage("SSM_AllowStatus", { allowed = "string (512)", other = "string (512)" })
