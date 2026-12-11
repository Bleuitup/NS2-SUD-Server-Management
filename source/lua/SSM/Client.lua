-- NS2 SUD Server Admin - client entry (from v1.2): the pause, the use prompt for players who
-- take over a body that already existed (Saved Players), and Join Pool's scoreboard label and
-- taskbar flash; from v1.6 the skill requirement's admin menu buttons; from v1.62 the
-- scoreboard player menu's buttons and mutes. From v1.81 the tournament mode ready labels on the
-- scoreboard team headers (moved from Bleu's Improved Tooltips). From v1.83 the skill badge's tooltip in team colors.
Script.Load("lua/SSM/Pause/Client.lua")
Script.Load("lua/SSM/SavedPlayers/Client.lua")
Script.Load("lua/SSM/JoinPool/Client.lua")
Script.Load("lua/SSM/SkillRequirement/Client.lua")
Script.Load("lua/SSM/PlayerMenu/Client.lua")
Script.Load("lua/SSM/TournamentReady/Client.lua")
Script.Load("lua/SSM/SkillTooltip/Client.lua")
