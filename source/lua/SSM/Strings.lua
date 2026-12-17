-- NS2 SUD Server Admin - every text the mod sends to a single player, in English, Spanish and
-- Portuguese. Missing keys fall back to English. Messages to everyone (Commander Match, the pause,
-- saved players) stay in English and are not here.
--
-- Spanish avoids both "tú" and "vos" where it can, since players come from all over the region;
-- "rounds in a row" is "partidas sucesivas" (the author's term).

local en = SSM.Strings.en
local es = SSM.Strings.es
local pt = SSM.Strings.pt

-- !lang
en.lang_set = "Server messages will now be in English."
es.lang_set = "Los mensajes del servidor ahora estarán en español."
pt.lang_set = "As mensagens do servidor agora estarão em português."

en.lang_usage = "To pick the language of server messages: !lang es, !lang pt or !lang en"
es.lang_usage = "Para elegir el idioma de los mensajes del servidor: !lang es, !lang pt o !lang en"
pt.lang_usage = "Para escolher o idioma das mensagens do servidor: !lang es, !lang pt ou !lang en"

-- !help
en.commands_chat = "All server commands are listed in your console."
es.commands_chat = "La lista de comandos del servidor está en la consola."
pt.commands_chat = "A lista de comandos do servidor está no console."

en.commands_header = "NS2 SUD server commands"
es.commands_header = "Comandos del servidor NS2 SUD"
pt.commands_header = "Comandos do servidor NS2 SUD"

en.commands_chat_tag = "chat"
es.commands_chat_tag = "chat"
pt.commands_chat_tag = "chat"

en.commands_console_tag = "console"
es.commands_console_tag = "consola"
pt.commands_console_tag = "console"

en.cmd_help = "This list, in the console"
es.cmd_help = "Esta lista, en la consola"
pt.cmd_help = "Esta lista, no console"

en.cmd_lang = "Language of server messages: es, pt or en"
es.cmd_lang = "Idioma de los mensajes del servidor: es, pt o en"
pt.cmd_lang = "Idioma das mensagens do servidor: es, pt ou en"

en.cmd_streakr = "Top 5 players by rounds in a row"
es.cmd_streakr = "Top 5 de jugadores por partidas sucesivas"
pt.cmd_streakr = "Top 5 de jogadores por partidas seguidas"

en.cmd_streakm = "Top 5 players by minutes played over those rounds"
es.cmd_streakm = "Top 5 de jugadores por minutos jugados en esas partidas"
pt.cmd_streakm = "Top 5 de jogadores por minutos jogados nessas partidas"

en.cmd_sud_streaks = "Every player, ranked by rounds in a row and by minutes"
es.cmd_sud_streaks = "Todos los jugadores, por partidas sucesivas y por minutos"
pt.cmd_sud_streaks = "Todos os jogadores, por partidas seguidas e por minutos"

-- Matches in a row
en.streaks_rounds_header = "Players sorted by rounds played"
es.streaks_rounds_header = "Jugadores por partidas sucesivas"
pt.streaks_rounds_header = "Jogadores por partidas seguidas"

en.streaks_minutes_header = "Players sorted by minutes played"
es.streaks_minutes_header = "Jugadores por minutos jugados"
pt.streaks_minutes_header = "Jogadores por minutos jogados"

-- Short unit after the number: 4r / 140m.
en.streaks_rounds_unit = "r"
es.streaks_rounds_unit = "p"
pt.streaks_rounds_unit = "p"

en.streaks_minutes_unit = "m"
es.streaks_minutes_unit = "m"
pt.streaks_minutes_unit = "m"

en.streaks_nobody = "No rounds have been counted yet this session."
es.streaks_nobody = "Todavía no se contó ninguna partida en esta sesión."
pt.streaks_nobody = "Nenhuma partida foi contada ainda nesta sessão."

-- Spectator on connect
en.spectator_joined = "You start as a spectator. Join a team when a player slot is free."
es.spectator_joined = "Ingresaste como espectador. Cuando se libere un lugar de jugador, ya se puede entrar a un equipo."
pt.spectator_joined = "Você entrou como espectador. Entre em um time quando houver uma vaga de jogador livre."

-- Commander Match: !mycomm and !comm. The list posted when someone takes a chair goes to
-- everyone and stays in English; these answers go to one player.
en.cmd_mycomm = "The 5 players whose commander skill is closest to yours, for the other team. Everyone in the console"
es.cmd_mycomm = "Los 5 jugadores con la habilidad de comandante más cercana a la suya, para el otro equipo. Todos en la consola"
pt.cmd_mycomm = "Os 5 jogadores com a habilidade de comandante mais próxima da sua, para o outro time. Todos no console"

en.cmd_comm = "The same list for whoever is in the command chair, when only one chair is taken"
es.cmd_comm = "La misma lista para quien esté en la silla de comandante, cuando hay una sola ocupada"
pt.cmd_comm = "A mesma lista para quem estiver na cadeira de comandante, quando só uma está ocupada"

en.comm_mine_marine = "If you command Marines, closest alien commanders:"
es.comm_mine_marine = "Si comanda Marines, los comandantes alien más cercanos:"
pt.comm_mine_marine = "Se você comandar Marines, os comandantes alien mais próximos:"

en.comm_mine_alien = "If you command Aliens, closest marine commanders:"
es.comm_mine_alien = "Si comanda Aliens, los comandantes marine más cercanos:"
pt.comm_mine_alien = "Se você comandar Aliens, os comandantes marine mais próximos:"

en.comm_seated_marine = "%s is Marine commander. Closest alien commanders:"
es.comm_seated_marine = "%s es comandante Marine. Comandantes alien más cercanos:"
pt.comm_seated_marine = "%s é comandante Marine. Comandantes alien mais próximos:"

en.comm_seated_alien = "%s is Alien commander. Closest marine commanders:"
es.comm_seated_alien = "%s es comandante Alien. Comandantes marine más cercanos:"
pt.comm_seated_alien = "%s é comandante Alien. Comandantes marine mais próximos:"

-- After !mycomm or !comm (v1.81): the full list went to the console.
en.comm_console = "The full list, with everyone who has commanded, is in your console."
es.comm_console = "La lista completa, con todos los que han comandado, está en la consola."
pt.comm_console = "A lista completa, com todos que já comandaram, está no console."

en.comm_no_skill = "You have never commanded, so there is nothing to compare."
es.comm_no_skill = "Todavía no comandó ninguna partida, así que no hay con qué comparar."
pt.comm_no_skill = "Você ainda não comandou, então não há com o que comparar."

en.comm_seated_no_skill = "%s has never commanded, so there is nothing to compare."
es.comm_seated_no_skill = "%s todavía no comandó ninguna partida, así que no hay con qué comparar."
pt.comm_seated_no_skill = "%s ainda não comandou, então não há com o que comparar."

en.comm_nobody_listed = "Nobody else on the server has commanded yet."
es.comm_nobody_listed = "Nadie más en el servidor comandó todavía."
pt.comm_nobody_listed = "Ninguém mais no servidor comandou ainda."

en.comm_no_chair = "Nobody is in a command chair."
es.comm_no_chair = "No hay nadie en una silla de comandante."
pt.comm_no_chair = "Não há ninguém em uma cadeira de comandante."

en.comm_both_chairs = "Both command chairs are taken, so there is no list."
es.comm_both_chairs = "Las dos sillas de comandante están ocupadas, así que no hay lista."
pt.comm_both_chairs = "As duas cadeiras de comandante estão ocupadas, então não há lista."

en.comm_off = "Commander match is off on Thunderdome games."
es.comm_off = "La comparación de comandantes está desactivada en Thunderdome."
pt.comm_off = "A comparação de comandantes está desligada no Thunderdome."

-- Pause (Thunderdome and passworded games)
en.cmd_pause = "Pause the game (Thunderdome and passworded games)"
es.cmd_pause = "Pausar la partida (Thunderdome y partidas con contraseña)"
pt.cmd_pause = "Pausar a partida (Thunderdome e partidas com senha)"

en.cmd_unpause = "Ready your team to resume a paused game"
es.cmd_unpause = "Marcar al equipo como listo para reanudar"
pt.cmd_unpause = "Marcar o time como pronto para retomar"

en.pause_unavailable = "Pausing is only available on Thunderdome and passworded games."
es.pause_unavailable = "La pausa solo está disponible en Thunderdome y en partidas con contraseña."
pt.pause_unavailable = "A pausa só está disponível no Thunderdome e em partidas com senha."

en.pause_none_left = "Your team is out of pauses."
es.pause_none_left = "A tu equipo no le quedan pausas."
pt.pause_none_left = "Seu time não tem mais pausas."

-- sud_swap (console)
en.cmd_sud_swap = "sud_swap <player> <player>: put a player into a disconnected player's place, or swap a player with a spectator (admins; commanders on their own team)"
es.cmd_sud_swap = "sud_swap <jugador> <jugador>: poner a un jugador en el lugar de uno desconectado, o intercambiar a un jugador con un espectador (admins; comandantes en su propio equipo)"
pt.cmd_sud_swap = "sud_swap <jogador> <jogador>: colocar um jogador no lugar de um desconectado, ou trocar um jogador com um espectador (admins; comandantes no próprio time)"

en.swap_usage = "Usage: sud_swap <player> <player> (a name, part of one, or a Steam ID)"
es.swap_usage = "Uso: sud_swap <jugador> <jugador> (un nombre, parte de uno o un Steam ID)"
pt.swap_usage = "Uso: sud_swap <jogador> <jogador> (um nome, parte de um ou um Steam ID)"

en.swap_no_access = "Only admins, and commanders for their own team, can use sud_swap."
es.swap_no_access = "Solo los admins, y los comandantes para su propio equipo, pueden usar sud_swap."
pt.swap_no_access = "Só admins, e comandantes para o próprio time, podem usar sud_swap."

en.swap_not_found = "No player matches \"%s\"."
es.swap_not_found = "Ningún jugador coincide con \"%s\"."
pt.swap_not_found = "Nenhum jogador corresponde a \"%s\"."

en.swap_ambiguous = "\"%s\" matches more than one player: %s"
es.swap_ambiguous = "\"%s\" coincide con más de un jugador: %s"
pt.swap_ambiguous = "\"%s\" corresponde a mais de um jogador: %s"

en.swap_same = "Those are the same player."
es.swap_same = "Es el mismo jugador."
pt.swap_same = "É o mesmo jogador."

en.swap_needs_bench = "One of the two players must be a spectator or in the ready room."
es.swap_needs_bench = "Uno de los dos jugadores tiene que ser espectador o estar en la sala de espera."
pt.swap_needs_bench = "Um dos dois jogadores precisa ser espectador ou estar na sala de espera."

en.swap_commander_rule = "Commanders can only swap a player on their team with a spectator or someone in the ready room."
es.swap_commander_rule = "Los comandantes solo pueden intercambiar a un jugador de su equipo con un espectador o alguien en la sala de espera."
pt.swap_commander_rule = "Comandantes só podem trocar um jogador do próprio time com um espectador ou alguém na sala de espera."

en.swap_done = "Done."
es.swap_done = "Listo."
pt.swap_done = "Pronto."

en.swap_failed = "The swap did not work. The server log has the details."
es.swap_failed = "El intercambio no funcionó. El log del servidor tiene los detalles."
pt.swap_failed = "A troca não funcionou. O log do servidor tem os detalhes."

-- !afkq (Saved Players, v1.8)
en.cmd_afkq = "Spectate and leave your body in the game for someone to take over (the ready room key on a team does the same during a round); type it again to get back in"
es.cmd_afkq = "Pasar a espectador y dejar el cuerpo en la partida para que otro tome el lugar (la tecla de sala de espera en un equipo hace lo mismo durante una partida); escribirlo de nuevo para volver"
pt.cmd_afkq = "Virar espectador e deixar o corpo no jogo para outro assumir (a tecla da sala de espera num time faz o mesmo durante uma partida); digitar de novo para voltar"

en.afk_done = "You are AFK. Your body stays in the game for someone to take over. Type !afkq again to get back in."
es.afk_done = "Estado: AFK. El cuerpo queda en la partida para que otro tome el lugar. Escribir !afkq de nuevo para volver."
pt.afk_done = "Você está AFK. Seu corpo fica no jogo para outro assumir. Digite !afkq de novo para voltar."

en.afk_done_key = "You left your team with the ready room key, so you are AFK: your body stays in the game for someone to take over. Type !afkq to get back in."
es.afk_done_key = "Salió del equipo con la tecla de sala de espera, así que quedó AFK: el cuerpo queda en la partida para que otro tome el lugar. Escribir !afkq para volver."
pt.afk_done_key = "Você saiu do time com a tecla da sala de espera, então está AFK: seu corpo fica no jogo para outro assumir. Digite !afkq para voltar."

en.afk_dead = "You were dead, so you are just spectating. The game keeps your resources for when you rejoin your team."
es.afk_dead = "Sin vida en ese momento: solo pasó a espectador. El juego guarda los recursos para cuando vuelva al equipo."
pt.afk_dead = "Você estava morto, então só virou espectador. O jogo guarda seus recursos para quando voltar ao time."

en.afk_commander = "Leave the command chair or hive first, then type !afkq."
es.afk_commander = "Primero salir de la silla o de la colmena, y luego escribir !afkq."
pt.afk_commander = "Saia primeiro da cadeira ou da colmeia, depois digite !afkq."

en.afk_not_live = "!afkq only works during a round."
es.afk_not_live = "!afkq solo funciona durante una partida."
pt.afk_not_live = "!afkq só funciona durante uma partida."

en.afk_not_on_team = "Only players on Marines or Aliens can go AFK."
es.afk_not_on_team = "Solo los jugadores de Marines o Aliens pueden ponerse AFK."
pt.afk_not_on_team = "Só jogadores de Marines ou Aliens podem ficar AFK."

en.afk_gone = "Your body was taken over or is gone. Join a team as usual."
es.afk_gone = "Otro jugador tomó el cuerpo, o ya no está. Entrar a un equipo como siempre."
pt.afk_gone = "Seu corpo foi assumido por outro ou não existe mais. Entre num time como sempre."

en.afk_already_held = "A body of yours is already held on the other team. Only one at a time."
es.afk_already_held = "Ya hay un cuerpo propio guardado en el otro equipo. Solo uno a la vez."
pt.afk_already_held = "Já há um corpo seu guardado no outro time. Só um por vez."

en.afk_failed = "That did not work. The server log has the details."
es.afk_failed = "No funcionó. El log del servidor tiene los detalles."
pt.afk_failed = "Não funcionou. O log do servidor tem os detalhes."

en.afk_off = "!afkq is off on this server."
es.afk_off = "!afkq está desactivado en este servidor."
pt.afk_off = "!afkq está desativado neste servidor."

-- Join Pool. Team names stay as the game shows them in every language.
en.team_marines = "Marines"
es.team_marines = "Marines"
pt.team_marines = "Marines"

en.team_aliens = "Aliens"
es.team_aliens = "Aliens"
pt.team_aliens = "Aliens"

en.cmd_joinq = "Wait in the SUD Queue during a live round with the teams locked (spectators and ready room). As a spectator, the ready room key (default F4) does the same"
es.cmd_joinq = "Esperar en la SUD Queue durante una partida en curso con los equipos bloqueados (espectadores y sala de espera). Como espectador, la tecla de sala de espera (F4 por defecto) hace lo mismo"
pt.cmd_joinq = "Esperar na SUD Queue durante uma partida em andamento com os times travados (espectadores e sala de espera). Como espectador, a tecla da sala de espera (F4 por padrão) faz o mesmo"

en.cmd_exitq = "Leave the SUD Queue"
es.cmd_exitq = "Salir de la SUD Queue"
pt.cmd_exitq = "Sair da SUD Queue"

en.cmd_listq = "Who is in the SUD Queue"
es.cmd_listq = "Quién está en la SUD Queue"
pt.cmd_listq = "Quem está na SUD Queue"

en.cmd_ready = "Confirm when the SUD Queue asks you to. When a team is short, the ready room key (default F4) does the same"
es.cmd_ready = "Confirmar cuando la SUD Queue lo pida. Si falta un jugador en un equipo, la tecla de sala de espera (F4 por defecto) hace lo mismo"
pt.cmd_ready = "Confirmar quando a SUD Queue pedir. Se faltar um jogador num time, a tecla da sala de espera (F4 por padrão) faz o mesmo"

en.joinpool_off = "The SUD Queue is switched off."
es.joinpool_off = "La SUD Queue está desactivada."
pt.joinpool_off = "A SUD Queue está desligada."

en.joinpool_thunderdome = "The SUD Queue is off on Thunderdome games."
es.joinpool_thunderdome = "La SUD Queue está desactivada en las partidas de Thunderdome."
pt.joinpool_thunderdome = "A SUD Queue está desligada nas partidas do Thunderdome."

en.joinpool_not_live = "The SUD Queue only runs during a live round."
es.joinpool_not_live = "La SUD Queue solo funciona con una partida en curso."
pt.joinpool_not_live = "A SUD Queue só funciona com uma partida em andamento."

en.joinpool_on_team = "You are already on a team."
es.joinpool_on_team = "Ya está en un equipo."
pt.joinpool_on_team = "Você já está em um time."

en.joinpool_no_lockteams = "The SUD Queue needs the team lock, which is off on this server."
es.joinpool_no_lockteams = "La SUD Queue necesita el bloqueo de equipos, que está desactivado en este servidor."
pt.joinpool_no_lockteams = "A SUD Queue precisa da trava de times, que está desligada neste servidor."

en.joinpool_not_locked = "The teams are not locked, so you can join a team directly. The SUD Queue only runs while the teams are locked."
es.joinpool_not_locked = "Los equipos no están bloqueados, así que se puede entrar a un equipo directamente. La SUD Queue solo funciona con los equipos bloqueados."
pt.joinpool_not_locked = "Os times não estão travados, então dá para entrar em um time direto. A SUD Queue só funciona com os times travados."

en.joinpool_unlocked = "The teams were unlocked, so the SUD Queue is off and you are no longer in it. You can join a team directly."
es.joinpool_unlocked = "Se desbloquearon los equipos, así que la SUD Queue está desactivada y ya no está en ella. Se puede entrar a un equipo directamente."
pt.joinpool_unlocked = "Os times foram destravados, então a SUD Queue está desligada e você não está mais nela. Dá para entrar em um time direto."

en.joinpool_already ="You are already in the SUD Queue (%d waiting)."
es.joinpool_already = "Ya está en la SUD Queue (%d esperando)."
pt.joinpool_already = "Você já está na SUD Queue (%d esperando)."

en.joinpool_already_f4 = "You are already in the SUD Queue (%d waiting). Type !exitq to leave it."
es.joinpool_already_f4 = "Ya está en la SUD Queue (%d esperando). Escriba !exitq para salir."
pt.joinpool_already_f4 = "Você já está na SUD Queue (%d esperando). Digite !exitq para sair."

-- Every 60 s during a live round, to spectators who are not queued (v1.5).
en.joinpool_hint = "Want to play? Press the ready room key (default F4) or type !joinq to join the SUD Queue and wait for a place."
es.joinpool_hint = "Para jugar: presione la tecla de sala de espera (F4 por defecto) o escriba !joinq y espere un lugar en la SUD Queue."
pt.joinpool_hint = "Quer jogar? Aperte a tecla da sala de espera (F4 por padrão) ou digite !joinq para entrar na SUD Queue e esperar uma vaga."

en.joinpool_hint_no_f4 = "Want to play? Type !joinq to join the SUD Queue and wait for a place."
es.joinpool_hint_no_f4 = "Para jugar: escriba !joinq y espere un lugar en la SUD Queue."
pt.joinpool_hint_no_f4 = "Quer jogar? Digite !joinq para entrar na SUD Queue e esperar uma vaga."

en.joinpool_added = "You are in the SUD Queue (%d waiting). When you and another player can join and keep the teams within %d elo, you will be asked to type !readyq."
es.joinpool_added = "Está en la SUD Queue (%d esperando). Cuando haya otro jugador con quien entrar manteniendo los equipos a menos de %d de elo, se pedirá escribir !readyq."
pt.joinpool_added = "Você está na SUD Queue (%d esperando). Quando você e outro jogador puderem entrar mantendo os times a menos de %d de elo, vamos pedir para digitar !readyq."

en.joinpool_wait_start = "Pairs are picked from %d seconds into the round, so everyone has time to join the SUD Queue (%d s left)."
es.joinpool_wait_start = "Los pares se eligen a partir de los %d segundos de partida, para que todos tengan tiempo de entrar a la SUD Queue (faltan %d s)."
pt.joinpool_wait_start = "Os pares são escolhidos a partir dos %d segundos de partida, para que todos tenham tempo de entrar na SUD Queue (faltam %d s)."

en.joinpool_left ="You left the SUD Queue."
es.joinpool_left = "Salió de la SUD Queue."
pt.joinpool_left = "Você saiu da SUD Queue."

en.joinpool_not_in = "You are not in the SUD Queue."
es.joinpool_not_in = "No está en la SUD Queue."
pt.joinpool_not_in = "Você não está na SUD Queue."

en.joinpool_list = "SUD Queue (%d): %s"
es.joinpool_list = "SUD Queue (%d): %s"
pt.joinpool_list = "SUD Queue (%d): %s"

en.joinpool_list_empty = "Nobody is in the SUD Queue."
es.joinpool_list_empty = "No hay nadie en la SUD Queue."
pt.joinpool_list_empty = "Não há ninguém na SUD Queue."

en.joinpool_ready_none = "Nobody has asked you to type !readyq."
es.joinpool_ready_none = "No hay ningún pedido de !readyq pendiente."
pt.joinpool_ready_none = "Ninguém pediu para você digitar !readyq."

en.joinpool_ready_wait = "Ready. Waiting for %s."
es.joinpool_ready_wait = "Listo. Esperando a %s."
pt.joinpool_ready_wait = "Pronto. Esperando %s."

en.joinpool_pair_public = "%s (Marines) and %s (Aliens) are the best suitable joiners. Elo difference now: %s. After joining: %s. They have %d seconds to type !readyq."
es.joinpool_pair_public = "%s (Marines) y %s (Aliens) son los jugadores más adecuados para entrar. Diferencia de elo ahora: %s. Después de entrar: %s. Tienen %d segundos para escribir !readyq."
pt.joinpool_pair_public = "%s (Marines) e %s (Aliens) são os jogadores mais adequados para entrar. Diferença de elo agora: %s. Depois de entrar: %s. Eles têm %d segundos para digitar !readyq."

en.joinpool_pair_you = "You and %s can join now, you on %s. Type !readyq within %d seconds."
es.joinpool_pair_you = "Hay lugar para entrar junto con %s, en %s. Para entrar, escribir !readyq en los próximos %d segundos."
pt.joinpool_pair_you = "Você e %s podem entrar agora, você nos %s. Digite !readyq nos próximos %d segundos."

en.joinpool_done = "%s joined Marines and %s joined Aliens. Elo difference now: %s."
es.joinpool_done = "%s entró a Marines y %s entró a Aliens. Diferencia de elo ahora: %s."
pt.joinpool_done = "%s entrou nos Marines e %s entrou nos Aliens. Diferença de elo agora: %s."

en.joinpool_cancel_you = "The teams changed, so that join would no longer keep them within %d elo. You stay in the SUD Queue."
es.joinpool_cancel_you = "Los equipos cambiaron y esa entrada ya no los mantendría a menos de %d de elo. Sigue en la SUD Queue."
pt.joinpool_cancel_you = "Os times mudaram e essa entrada já não os manteria a menos de %d de elo. Você continua na SUD Queue."

en.joinpool_cancel_public = "The teams changed, so %s and %s will not join after all."
es.joinpool_cancel_public = "Los equipos cambiaron, así que %s y %s finalmente no entran."
pt.joinpool_cancel_public = "Os times mudaram, então %s e %s não vão entrar afinal."

en.joinpool_failed_you = "The server could not put you on the team. You stay in the SUD Queue."
es.joinpool_failed_you = "El servidor no pudo hacer la entrada a los equipos. Sigue en la SUD Queue."
pt.joinpool_failed_you = "O servidor não conseguiu colocar você no time. Você continua na SUD Queue."

en.joinpool_expired_you = "You did not type !readyq in time and left the SUD Queue. Type !joinq to wait again."
es.joinpool_expired_you = "No se escribió !readyq a tiempo y salió de la SUD Queue. Con !joinq se vuelve a esperar."
pt.joinpool_expired_you = "Você não digitou !readyq a tempo e saiu da SUD Queue. Digite !joinq para esperar de novo."

en.joinpool_expired_other = "%s did not type !readyq in time. You stay in the SUD Queue."
es.joinpool_expired_other = "%s no escribió !readyq a tiempo. Sigue en la SUD Queue."
pt.joinpool_expired_other = "%s não digitou !readyq a tempo. Você continua na SUD Queue."

en.joinpool_expired_public = "Not ready in time: %s. Looking for another pair."
es.joinpool_expired_public = "No confirmaron a tiempo: %s. Buscando otro par."
pt.joinpool_expired_public = "Não confirmaram a tempo: %s. Procurando outro par."

en.joinpool_partner_left = "The other player left the SUD Queue. You stay in it."
es.joinpool_partner_left = "El otro jugador salió de la SUD Queue. Sigue en ella."
pt.joinpool_partner_left = "O outro jogador saiu da SUD Queue. Você continua nela."

en.joinpool_round_over = "The round is over, so the SUD Queue was cleared."
es.joinpool_round_over = "La partida terminó, así que se vació la SUD Queue."
pt.joinpool_round_over = "A partida terminou, então a SUD Queue foi esvaziada."

-- Skill Requirement (v1.6). The welcome and the refusals never name a region (author,
-- 2026-11-27). skill_spanish is sent in Spanish to everyone, so it is only in es.
en.cmd_sud_allow = "sud_allow <#id|name|Steam ID|NS2Panel link>: let a player play even below the skill requirement (admins)"
es.cmd_sud_allow = "sud_allow <#id|nombre|Steam ID|enlace de NS2Panel>: dejar jugar a alguien aunque no llegue al nivel pedido (admins)"
pt.cmd_sud_allow = "sud_allow <#id|nome|Steam ID|link do NS2Panel>: deixar alguém jogar mesmo abaixo do nível pedido (admins)"

en.cmd_sud_disallow = "sud_disallow <#id|name|Steam ID|NS2Panel link>: undo sud_allow (admins)"
es.cmd_sud_disallow = "sud_disallow <#id|nombre|Steam ID|enlace de NS2Panel>: deshacer sud_allow (admins)"
pt.cmd_sud_disallow = "sud_disallow <#id|nome|Steam ID|link do NS2Panel>: desfazer sud_allow (admins)"

en.skill_welcome_1 = "Welcome to NS2 SUD! Games here are semi-competitive, and most of our players speak Spanish or Portuguese, so it is hard for them to guide newcomers in English during a round."
es.skill_welcome_1 = "Bienvenido a NS2 SUD! Las partidas aquí son semicompetitivas y la mayoría de los jugadores habla español o portugués, así que es difícil guiar a los nuevos en inglés durante una partida."
pt.skill_welcome_1 = "Bem-vindo ao NS2 SUD! As partidas aqui são semicompetitivas e a maioria dos jogadores fala espanhol ou português, então é difícil orientar novatos em inglês durante uma partida."

en.skill_welcome_2 = "The NA and EU 10v10 servers are a great place to learn the game, and our Discord (in the server name) has tutorials and game guides."
es.skill_welcome_2 = "Los servidores 10v10 de NA y EU son un gran lugar para aprender el juego, y nuestro Discord (en el nombre del servidor) tiene tutoriales y guías del juego."
pt.skill_welcome_2 = "Os servidores 10v10 de NA e EU são um ótimo lugar para aprender o jogo, e nosso Discord (no nome do servidor) tem tutoriais e guias do jogo."

en.skill_welcome_3 = "You're welcome to stay and spectate, and we hope to see you on a team here soon!"
es.skill_welcome_3 = "Puede quedarse como espectador, y esperamos que pronto juegue en un equipo aquí."
pt.skill_welcome_3 = "Fique à vontade para assistir como espectador. Esperamos ver você num time aqui em breve!"

es.skill_spanish = "¿Habla español? Avise en el chat y un admin puede darle acceso para jugar."

en.skill_too_low = "Your Hive skill isn't high enough to play on this server yet. We ask for a tier %d badge (%s, Hive skill above %s), and our Discord has guides to help you get there."
es.skill_too_low = "Su habilidad Hive todavía no alcanza para jugar en este servidor. Pedimos una insignia de nivel %d (%s, habilidad Hive mayor a %s), y nuestro Discord tiene guías que le pueden ayudar a llegar."
pt.skill_too_low = "Sua habilidade Hive ainda não é suficiente para jogar neste servidor. Pedimos uma insígnia de nível %d (%s, habilidade Hive acima de %s), e nosso Discord tem guias para ajudar você a chegar lá."

en.skill_loading = "You can't join a team yet because your Hive skill hasn't loaded, and team shuffles and balance need it. Please wait a few seconds."
es.skill_loading = "Todavía no puede unirse a un equipo porque su habilidad Hive no cargó, y el sorteo y el balance de equipos la necesitan. Espere unos segundos."
pt.skill_loading = "Você ainda não pode entrar num time porque sua habilidade Hive não carregou, e o sorteio e o balanço dos times precisam dela. Aguarde alguns segundos."

en.skill_failed = "Your Hive skill didn't load. Reconnect to the server to try again."
es.skill_failed = "Su habilidad Hive no cargó. Vuelva a conectarse al servidor para intentarlo de nuevo."
pt.skill_failed = "Sua habilidade Hive não carregou. Reconecte ao servidor para tentar de novo."

en.skill_checking = "You can't join a team just yet: the server is still checking your account. Please wait a few seconds."
es.skill_checking = "Todavía no puede unirse a un equipo: el servidor sigue revisando su cuenta. Espere unos segundos."
pt.skill_checking = "Você ainda não pode entrar num time: o servidor ainda está verificando sua conta. Aguarde alguns segundos."

en.skill_admin = "%s (%s, T%d) is restricted. To let them play: sud_allow %s, or Sud Allow in the admin menu."
es.skill_admin = "%s (%s, T%d) está restringido. Para que pueda jugar: sud_allow %s, o Sud Allow en el menú de admin."
pt.skill_admin = "%s (%s, T%d) está restrito. Para deixar jogar: sud_allow %s, ou Sud Allow no menu de admin."

en.skill_admin_country = "%s (%s, %s, T%d) is restricted. To let them play: sud_allow %s, or Sud Allow in the admin menu."
es.skill_admin_country = "%s (%s, %s, T%d) está restringido. Para que pueda jugar: sud_allow %s, o Sud Allow en el menú de admin."
pt.skill_admin_country = "%s (%s, %s, T%d) está restrito. Para deixar jogar: sud_allow %s, ou Sud Allow no menu de admin."

en.allow_no_access = "Only admins can use sud_allow and sud_disallow."
es.allow_no_access = "Solo los admins pueden usar sud_allow y sud_disallow."
pt.allow_no_access = "Só admins podem usar sud_allow e sud_disallow."

en.allow_no_shine = "Shine's user list isn't available, so nothing was changed."
es.allow_no_shine = "La lista de usuarios de Shine no está disponible, así que no se cambió nada."
pt.allow_no_shine = "A lista de usuários do Shine não está disponível, então nada foi alterado."

en.allow_usage = "Usage: sud_allow <#id|name|Steam ID>. The #id is the number sh_status shows."
es.allow_usage = "Uso: sud_allow <#id|nombre|Steam ID>. El #id es el número que muestra sh_status."
pt.allow_usage = "Uso: sud_allow <#id|nome|Steam ID>. O #id é o número que o sh_status mostra."

en.disallow_usage = "Usage: sud_disallow <#id|name|Steam ID>. The #id is the number sh_status shows."
es.disallow_usage = "Uso: sud_disallow <#id|nombre|Steam ID>. El #id es el número que muestra sh_status."
pt.disallow_usage = "Uso: sud_disallow <#id|nome|Steam ID>. O #id é o número que o sh_status mostra."

en.allow_not_found = "No player found. Use the #id from sh_status, a name, a Steam ID or an NS2Panel link."
es.allow_not_found = "No se encontró al jugador. Use el #id de sh_status, un nombre, un Steam ID o un enlace de NS2Panel."
pt.allow_not_found = "Jogador não encontrado. Use o #id do sh_status, um nome, um Steam ID ou um link do NS2Panel."

en.allow_already = "%s is already in %s."
es.allow_already = "%s ya está en %s."
pt.allow_already = "%s já está em %s."

en.allow_other_group = "%s is in the Shine group %s, so they can already play. Nothing was changed."
es.allow_other_group = "%s está en el grupo de Shine %s, así que ya puede jugar. No se cambió nada."
pt.allow_other_group = "%s está no grupo do Shine %s, então já pode jogar. Nada foi alterado."

en.allow_done = "%s can now play here (added to %s)."
es.allow_done = "%s ya puede jugar aquí (agregado a %s)."
pt.allow_done = "%s já pode jogar aqui (adicionado a %s)."

en.allow_you = "An admin let you play on this server. Welcome!"
es.allow_you = "Un admin le dio acceso para jugar en este servidor. Bienvenido."
pt.allow_you = "Um admin liberou você para jogar neste servidor. Bem-vindo!"

en.disallow_not_in = "%s is not in %s."
es.disallow_not_in = "%s no está en %s."
pt.disallow_not_in = "%s não está em %s."

en.disallow_other_group = "%s is in the Shine group %s, not %s. Nothing was changed."
es.disallow_other_group = "%s está en el grupo de Shine %s, no en %s. No se cambió nada."
pt.disallow_other_group = "%s está no grupo do Shine %s, não em %s. Nada foi alterado."

en.disallow_done = "%s was removed from %s."
es.disallow_done = "%s fue quitado de %s."
pt.disallow_done = "%s foi removido de %s."

-- Uneven teams (v1.61a).
en.joinpool_added_wait = "You are in the SUD Queue (%d waiting). When a place opens up, you will be asked to type !readyq."
es.joinpool_added_wait = "Está en la SUD Queue (%d esperando). Cuando haya un lugar, se pedirá escribir !readyq."
pt.joinpool_added_wait = "Você está na SUD Queue (%d esperando). Quando houver uma vaga, vamos pedir para digitar !readyq."

en.joinpool_uneven_public = "Teams are %dv%d. NS2 SUD is working on it: finding a player for %s in the SUD Queue."
es.joinpool_uneven_public = "Los equipos están %dv%d. NS2 SUD está buscando un jugador para %s en la SUD Queue."
pt.joinpool_uneven_public = "Os times estão %dv%d. O NS2 SUD está procurando um jogador para %s na SUD Queue."

en.joinpool_uneven_admin = "Admins: in %d seconds you will be asked to approve who joins, with !okq (sooner if everyone who could join is queued and ready)."
es.joinpool_uneven_admin = "Admins: en %d segundos se les pedirá aprobar quién entra, con !okq (antes si todos los que pueden entrar están en la cola y listos)."
pt.joinpool_uneven_admin = "Admins: em %d segundos vamos pedir para vocês aprovarem quem entra, com !okq (antes se todos que podem entrar estiverem na fila e prontos)."

en.joinpool_uneven_ready = "%s need a player. Type !readyq or press the ready room key (default F4) if you can join. The pick comes when the search ends."
es.joinpool_uneven_ready = "Falta un jugador en %s. Para entrar, escribir !readyq o presionar la tecla de sala de espera (F4 por defecto). La elección llega al terminar la búsqueda."
pt.joinpool_uneven_ready = "Falta um jogador nos %s. Para entrar, digite !readyq ou aperte a tecla da sala de espera (F4 por padrão). A escolha sai quando a busca terminar."

en.joinpool_uneven_ready_no_f4 = "%s need a player. Type !readyq if you can join. The pick comes when the search ends."
es.joinpool_uneven_ready_no_f4 = "Falta un jugador en %s. Para entrar, escribir !readyq. La elección llega al terminar la búsqueda."
pt.joinpool_uneven_ready_no_f4 = "Falta um jogador nos %s. Para entrar, digite !readyq. A escolha sai quando a busca terminar."

en.joinpool_uneven_backup = "%s is the pick for %s. Type !readyq or press the ready room key (default F4) to be the backup if they can't join."
es.joinpool_uneven_backup = "%s es quien entra en %s. Para quedar de reserva por si no puede entrar, escribir !readyq o presionar la tecla de sala de espera (F4 por defecto)."
pt.joinpool_uneven_backup = "%s é quem entra nos %s. Para ficar de reserva caso não possa entrar, digite !readyq ou aperte a tecla da sala de espera (F4 por padrão)."

en.joinpool_uneven_backup_no_f4 = "%s is the pick for %s. Type !readyq to be the backup if they can't join."
es.joinpool_uneven_backup_no_f4 = "%s es quien entra en %s. Para quedar de reserva por si no puede entrar, escribir !readyq."
pt.joinpool_uneven_backup_no_f4 = "%s é quem entra nos %s. Para ficar de reserva caso não possa entrar, digite !readyq."

en.joinpool_uneven_auto_ready = "%s need a player. You joined the SUD Queue to fill that place, so you already count as ready: no need to type !readyq."
es.joinpool_uneven_auto_ready = "Falta un jugador en %s. Como entró a la SUD Queue para cubrir ese lugar, ya cuenta como listo: no hace falta escribir !readyq."
pt.joinpool_uneven_auto_ready = "Falta um jogador nos %s. Como você entrou na SUD Queue para preencher essa vaga, já conta como pronto: não precisa digitar !readyq."

en.joinpool_uneven_ready_ok = "You are ready. The player who keeps the teams closest is picked."
es.joinpool_uneven_ready_ok = "Listo. Entra quien deje los equipos más parejos."
pt.joinpool_uneven_ready_ok = "Pronto. Entra quem deixar os times mais equilibrados."

en.joinpool_uneven_queue_first = "Join the SUD Queue first: press the ready room key (default F4) or type !joinq from spectator or the ready room."
es.joinpool_uneven_queue_first = "Primero hay que entrar a la SUD Queue: tecla de sala de espera (F4 por defecto) o !joinq, como espectador o en la sala de espera."
pt.joinpool_uneven_queue_first = "Entre primeiro na SUD Queue: tecla da sala de espera (F4 por padrão) ou !joinq, como espectador ou na sala de espera."

en.joinpool_uneven_pick = "Teams are %dv%d. %d ready in the SUD Queue. %s is the closest elo match for %s. Team average difference after joining: %s."
es.joinpool_uneven_pick = "Los equipos están %dv%d. %d listos en la SUD Queue. %s es quien mejor encaja por elo en %s. Diferencia promedio entre equipos después de entrar: %s."
pt.joinpool_uneven_pick = "Os times estão %dv%d. %d prontos na SUD Queue. %s é quem melhor encaixa por elo nos %s. Diferença média entre os times depois de entrar: %s."

en.joinpool_uneven_pick_body = "They would take over %s (%s)."
es.joinpool_uneven_pick_body = "Tomaría el lugar de %s (%s)."
pt.joinpool_uneven_pick_body = "Assumiria o lugar de %s (%s)."

en.joinpool_uneven_pick_okq = "Type !okq to approve."
es.joinpool_uneven_pick_okq = "Escriba !okq para aprobar."
pt.joinpool_uneven_pick_okq = "Digite !okq para aprovar."

en.joinpool_uneven_pick_you = "You are the closest match for %s. Waiting for an admin to approve."
es.joinpool_uneven_pick_you = "Es quien mejor encaja en %s. Falta que un admin lo apruebe."
pt.joinpool_uneven_pick_you = "Você é quem melhor encaixa nos %s. Falta um admin aprovar."

-- Repeated every UnevenRepeatSeconds while the admins have not approved (v1.81).
en.joinpool_uneven_pick_you_still = "You are still the closest match for %s. Waiting for an admin to approve."
es.joinpool_uneven_pick_you_still = "Sigue siendo quien mejor encaja en %s. Falta que un admin lo apruebe."
pt.joinpool_uneven_pick_you_still = "Você continua sendo quem melhor encaixa nos %s. Falta um admin aprovar."

-- To ready players who are not the pick, once per pick (v1.81).
en.joinpool_uneven_other_pick = "%s is a closer elo match for %s and was picked instead of you. You stay in the SUD Queue."
es.joinpool_uneven_other_pick = "%s encaja mejor por elo en %s y fue elegido en su lugar. Sigue en la SUD Queue."
pt.joinpool_uneven_other_pick = "%s encaixa melhor por elo nos %s e foi escolhido no seu lugar. Você continua na SUD Queue."

-- To everyone not queued, when the teams are unlocked during an announced search (v1.81).
en.joinpool_uneven_unlocked = "The teams were unlocked, so the SUD Queue stopped looking for a player for %s."
es.joinpool_uneven_unlocked = "Se desbloquearon los equipos, así que la SUD Queue dejó de buscar un jugador para %s."
pt.joinpool_uneven_unlocked = "Os times foram destravados, então a SUD Queue parou de procurar um jogador para os %s."

-- Ready room key pressed within the grace after the SUD Queue placed them (v1.81).
en.joinpool_placed_grace = "You were just put on a team, so the ready room key does nothing for %d seconds."
es.joinpool_placed_grace = "Acaba de entrar a un equipo, así que la tecla de sala de espera no hace nada durante %d segundos."
pt.joinpool_placed_grace = "Você acabou de entrar em um time, então a tecla da sala de espera não faz nada por %d segundos."

en.joinpool_uneven_none = "Nobody in the SUD Queue is ready to join yet."
es.joinpool_uneven_none = "Todavía no hay nadie listo para entrar en la SUD Queue."
pt.joinpool_uneven_none = "Ainda não há ninguém pronto para entrar na SUD Queue."

en.joinpool_uneven_no_slot = "Players in the SUD Queue are ready, but there is no free player slot."
es.joinpool_uneven_no_slot = "Hay jugadores listos en la SUD Queue, pero no queda ningún slot de jugador libre."
pt.joinpool_uneven_no_slot = "Há jogadores prontos na SUD Queue, mas não há slot de jogador livre."

en.joinpool_uneven_hint = "%s need a player. Press the ready room key (default F4) or type !joinq to join the SUD Queue."
es.joinpool_uneven_hint = "Falta un jugador en %s. Presione la tecla de sala de espera (F4 por defecto) o escriba !joinq para entrar a la SUD Queue."
pt.joinpool_uneven_hint = "Falta um jogador nos %s. Aperte a tecla da sala de espera (F4 por padrão) ou digite !joinq para entrar na SUD Queue."

en.joinpool_uneven_hint_no_f4 = "%s need a player. Type !joinq to join the SUD Queue."
es.joinpool_uneven_hint_no_f4 = "Falta un jugador en %s. Escriba !joinq para entrar a la SUD Queue."
pt.joinpool_uneven_hint_no_f4 = "Falta um jogador nos %s. Digite !joinq para entrar na SUD Queue."

en.joinpool_uneven_no_admin = "A disconnected player's place can only be taken with an admin's approval, and no admin is online. You stay in the SUD Queue."
es.joinpool_uneven_no_admin = "El lugar de un jugador desconectado solo se toma con la aprobación de un admin, y no hay ninguno conectado. Sigue en la SUD Queue."
pt.joinpool_uneven_no_admin = "O lugar de um jogador desconectado só pode ser assumido com a aprovação de um admin, e não há nenhum online. Você continua na SUD Queue."

en.joinpool_uneven_pair_off = "The teams are no longer even, so that pair is off. You stay in the SUD Queue."
es.joinpool_uneven_pair_off = "Los equipos ya no están parejos, así que ese par queda sin efecto. Sigue en la SUD Queue."
pt.joinpool_uneven_pair_off = "Os times já não estão iguais, então esse par foi cancelado. Você continua na SUD Queue."

en.joinpool_uneven_over = "No player is needed now. You stay in the SUD Queue."
es.joinpool_uneven_over = "Ya no falta ningún jugador. Sigue en la SUD Queue."
pt.joinpool_uneven_over = "Já não falta nenhum jogador. Você continua na SUD Queue."

en.joinpool_uneven_done = "%s joined %s from the SUD Queue. Elo difference now: %s."
es.joinpool_uneven_done = "%s entró a %s desde la SUD Queue. Diferencia de elo ahora: %s."
pt.joinpool_uneven_done = "%s entrou nos %s pela SUD Queue. Diferença de elo agora: %s."

en.joinpool_uneven_done_admin = "%s joined %s from the SUD Queue, approved by %s. Elo difference now: %s."
es.joinpool_uneven_done_admin = "%s entró a %s desde la SUD Queue, con la aprobación de %s. Diferencia de elo ahora: %s."
pt.joinpool_uneven_done_admin = "%s entrou nos %s pela SUD Queue, com a aprovação de %s. Diferença de elo agora: %s."

en.joinpool_ok_no_access = "Only admins can approve a join with !okq."
es.joinpool_ok_no_access = "Solo los admins pueden aprobar una entrada con !okq."
pt.joinpool_ok_no_access = "Só admins podem aprovar uma entrada com !okq."

en.joinpool_ok_none = "There is no join waiting for approval."
es.joinpool_ok_none = "No hay ninguna entrada esperando aprobación."
pt.joinpool_ok_none = "Não há nenhuma entrada esperando aprovação."

en.joinpool_ok_changed = "That changed since it was shown. Here it is again:"
es.joinpool_ok_changed = "Eso cambió desde que se mostró. Ahora es así:"
pt.joinpool_ok_changed = "Isso mudou desde que foi mostrado. Agora é assim:"

-- On-screen headings for action requests (v1.81b): short, the chat line has the details.
en.joinpool_heading_ready = "Type !readyq or press F4 to join %s"
es.joinpool_heading_ready = "Para entrar en %s, escribir !readyq o presionar F4"
pt.joinpool_heading_ready = "Para entrar nos %s, digite !readyq ou aperte F4"

en.joinpool_heading_ready_no_f4 = "Type !readyq to join %s"
es.joinpool_heading_ready_no_f4 = "Para entrar en %s, escribir !readyq"
pt.joinpool_heading_ready_no_f4 = "Para entrar nos %s, digite !readyq"

en.joinpool_heading_backup = "Type !readyq or press F4 to be the backup"
es.joinpool_heading_backup = "Para quedar de reserva, escribir !readyq o presionar F4"
pt.joinpool_heading_backup = "Para ficar de reserva, digite !readyq ou aperte F4"

en.joinpool_heading_backup_no_f4 = "Type !readyq to be the backup"
es.joinpool_heading_backup_no_f4 = "Para quedar de reserva, escribir !readyq"
pt.joinpool_heading_backup_no_f4 = "Para ficar de reserva, digite !readyq"

en.joinpool_heading_pair = "Type !readyq within %d seconds to join %s"
es.joinpool_heading_pair = "Escribir !readyq en los próximos %d segundos para entrar en %s"
pt.joinpool_heading_pair = "Digite !readyq nos próximos %d segundos para entrar nos %s"

en.joinpool_heading_pick = "You are the pick for %s: waiting for an admin's !okq"
es.joinpool_heading_pick = "Es quien entra en %s: falta el !okq de un admin"
pt.joinpool_heading_pick = "Você é quem entra nos %s: falta o !okq de um admin"

en.joinpool_heading_okq = "%s is the pick for %s: type !okq to approve"
es.joinpool_heading_okq = "%s entra en %s: escriba !okq para aprobar"
pt.joinpool_heading_okq = "%s entra nos %s: digite !okq para aprovar"

en.joinpool_heading_join = "%s need a player: press F4 or type !joinq"
es.joinpool_heading_join = "Falta un jugador en %s: presionar F4 o escribir !joinq"
pt.joinpool_heading_join = "Falta um jogador nos %s: aperte F4 ou digite !joinq"

en.joinpool_heading_join_no_f4 = "%s need a player: type !joinq"
es.joinpool_heading_join_no_f4 = "Falta un jugador en %s: escribir !joinq"
pt.joinpool_heading_join_no_f4 = "Falta um jogador nos %s: digite !joinq"

en.joinpool_ok_failed = "The server could not put %s on the team."
es.joinpool_ok_failed = "El servidor no pudo poner a %s en el equipo."
pt.joinpool_ok_failed = "O servidor não conseguiu colocar %s no time."

-- v1.82: !okq before the search is over, and from the pick.
en.joinpool_ok_wait = "No pick yet: the search ends in %d seconds. Type !okq again then."
es.joinpool_ok_wait = "Todavía no hay a quién aprobar: la búsqueda termina en %d segundos. Escribir !okq de nuevo entonces."
pt.joinpool_ok_wait = "Ainda não há quem aprovar: a busca termina em %d segundos. Digite !okq de novo então."

en.joinpool_ok_self = "You are the pick, so another admin has to approve."
es.joinpool_ok_self = "Es quien entra, así que tiene que aprobar otro admin."
pt.joinpool_ok_self = "Você é quem entra, então outro admin precisa aprovar."

-- v1.82: a round reset clears the SUD Queue.
en.joinpool_reset = "The round was reset, so the SUD Queue was cleared. Press the ready room key (default F4) or type !joinq once the round starts."
es.joinpool_reset = "Se reinició la partida, así que se vació la SUD Queue. Presionar la tecla de sala de espera (F4 por defecto) o escribir !joinq cuando empiece la partida."
pt.joinpool_reset = "A partida foi reiniciada, então a SUD Queue foi esvaziada. Aperte a tecla da sala de espera (F4 por padrão) ou digite !joinq quando a partida começar."

-- v1.82: under the admins' !okq heading: team averages after joining, and the gap.
en.joinpool_heading_okq_elo = "After joining: %s %d vs %s %d (%s)"
es.joinpool_heading_okq_elo = "Al entrar: %s %d vs %s %d (%s)"
pt.joinpool_heading_okq_elo = "Depois de entrar: %s %d vs %s %d (%s)"

-- v1.82: the status line under the top of the HUD while a short team is filled (%d: seconds left).
en.joinpool_status_search = "SUD Queue - Finding a Replacement in %ds"
es.joinpool_status_search = "SUD Queue - Buscando reemplazo en %ds"
pt.joinpool_status_search = "SUD Queue - Procurando substituto em %ds"

en.joinpool_status_all_ready = "SUD Queue - All specs are ready"
es.joinpool_status_all_ready = "SUD Queue - Todos los espectadores están listos"
pt.joinpool_status_all_ready = "SUD Queue - Todos os espectadores estão prontos"

en.joinpool_status_waiting = "SUD Queue - Waiting for an admin's !okq"
es.joinpool_status_waiting = "SUD Queue - Esperando el !okq de un admin"
pt.joinpool_status_waiting = "SUD Queue - Aguardando o !okq de um admin"

en.joinpool_status_looking = "SUD Queue - Still looking for a replacement"
es.joinpool_status_looking = "SUD Queue - Todavía buscando reemplazo"
pt.joinpool_status_looking = "SUD Queue - Ainda procurando substituto"

en.cmd_okq = "Approve the SUD Queue player who fills a short team (admins)"
es.cmd_okq = "Aprobar al jugador de la SUD Queue que completa un equipo (admins)"
pt.cmd_okq = "Aprovar o jogador da SUD Queue que completa um time (admins)"

-- Auto Shuffle (v1.7).
en.autoshuffle_start = "Both teams have a commander. Teams will be shuffled in %d seconds."
es.autoshuffle_start = "Los dos equipos tienen comandante. Los equipos se sortean en %d segundos."
pt.autoshuffle_start = "Os dois times têm comandante. Os times serão sorteados em %d segundos."

en.autoshuffle_no_commander = "A commander left the chair, so the shuffle is canceled. It starts over once both teams have a commander."
es.autoshuffle_no_commander = "Un comandante dejó la silla, así que el sorteo se cancela. Vuelve a empezar cuando los dos equipos tengan comandante."
pt.autoshuffle_no_commander = "Um comandante saiu da cadeira, então o sorteio foi cancelado. Ele recomeça quando os dois times tiverem comandante."

en.autoshuffle_wait_even = "Both teams have a commander. The %d-second shuffle starts once there is a steady, even number of players (now %d)."
es.autoshuffle_wait_even = "Los dos equipos tienen comandante. El sorteo de %d segundos empieza cuando haya un número par y estable de jugadores (ahora %d)."
pt.autoshuffle_wait_even = "Os dois times têm comandante. O sorteio de %d segundos começa quando houver um número par e estável de jogadores (agora %d)."

en.autoshuffle_wait_min = "Both teams have a commander. The %d-second shuffle starts once there are at least %d players (now %d)."
es.autoshuffle_wait_min = "Los dos equipos tienen comandante. El sorteo de %d segundos empieza cuando haya al menos %d jugadores (ahora %d)."
pt.autoshuffle_wait_min = "Os dois times têm comandante. O sorteio de %d segundos começa quando houver pelo menos %d jogadores (agora %d)."

en.autoshuffle_unsteady = "The number of players changed, so the shuffle is canceled. It starts over once the number is even and steady."
es.autoshuffle_unsteady = "Cambió el número de jugadores, así que el sorteo se cancela. Vuelve a empezar cuando el número sea par y estable."
pt.autoshuffle_unsteady = "O número de jogadores mudou, então o sorteio foi cancelado. Ele recomeça quando o número for par e estável."

en.autoshuffle_off = "The shuffle is canceled."
es.autoshuffle_off = "El sorteo se cancela."
pt.autoshuffle_off = "O sorteio foi cancelado."

en.autoshuffle_stopped = "%s canceled the shuffle for this round."
es.autoshuffle_stopped = "%s canceló el sorteo en esta partida."
pt.autoshuffle_stopped = "%s cancelou o sorteio nesta partida."

en.autoshuffle_no_access = "Only admins can use !noshuffle."
es.autoshuffle_no_access = "Solo los admins pueden usar !noshuffle."
pt.autoshuffle_no_access = "Só admins podem usar !noshuffle."

en.autoshuffle_none = "There is no shuffle left to cancel this round."
es.autoshuffle_none = "No queda ningún sorteo por cancelar en esta partida."
pt.autoshuffle_none = "Não há nenhum sorteio para cancelar nesta partida."

-- v1.7b: a commander left the chair after the shuffle, and both chairs taken again.
en.autoshuffle_out_both = "A commander left the chair: all talk is on and teams are unlocked."
es.autoshuffle_out_both = "Un comandante dejó la silla: el all talk está activado y los equipos están desbloqueados."
pt.autoshuffle_out_both = "Um comandante saiu da cadeira: o all talk está ligado e os times estão destravados."

en.autoshuffle_out_alltalk = "A commander left the chair: all talk is on."
es.autoshuffle_out_alltalk = "Un comandante dejó la silla: el all talk está activado."
pt.autoshuffle_out_alltalk = "Um comandante saiu da cadeira: o all talk está ligado."

en.autoshuffle_out_lock = "A commander left the chair: teams are unlocked."
es.autoshuffle_out_lock = "Un comandante dejó la silla: los equipos están desbloqueados."
pt.autoshuffle_out_lock = "Um comandante saiu da cadeira: os times estão destravados."

en.autoshuffle_back_both = "Both teams have a commander again: all talk is off and teams are locked."
es.autoshuffle_back_both = "Los dos equipos vuelven a tener comandante: el all talk está desactivado y los equipos están bloqueados."
pt.autoshuffle_back_both = "Os dois times têm comandante de novo: o all talk está desligado e os times estão travados."

en.autoshuffle_back_alltalk = "Both teams have a commander again: all talk is off."
es.autoshuffle_back_alltalk = "Los dos equipos vuelven a tener comandante: el all talk está desactivado."
pt.autoshuffle_back_alltalk = "Os dois times têm comandante de novo: o all talk está desligado."

en.autoshuffle_back_lock = "Both teams have a commander again: teams are locked."
es.autoshuffle_back_lock = "Los dos equipos vuelven a tener comandante: los equipos están bloqueados."
pt.autoshuffle_back_lock = "Os dois times têm comandante de novo: os times estão travados."

en.cmd_noshuffle = "Cancel the auto shuffle for this round, any time before it happens (admins)"
es.cmd_noshuffle = "Cancelar el sorteo automático en esta partida, en cualquier momento antes de que ocurra (admins)"
pt.cmd_noshuffle = "Cancelar o sorteio automático nesta partida, a qualquer momento antes de acontecer (admins)"

-- Team Lock (v1.9). Lines to everyone stay English; private ones follow !lang.
en.teamlock_locked = "Teams are now locked."
es.teamlock_locked = "Los equipos están bloqueados."
pt.teamlock_locked = "Os times estão travados."

en.teamlock_unlocked = "Teams are now unlocked."
es.teamlock_unlocked = "Los equipos están desbloqueados."
pt.teamlock_unlocked = "Os times estão destravados."

en.teamlock_still = "Teams are still locked."
es.teamlock_still = "Los equipos siguen bloqueados."
pt.teamlock_still = "Os times continuam travados."

en.teamlock_refused = "A match is underway and teams are locked to keep it balanced."
es.teamlock_refused = "Hay una partida en curso y los equipos están bloqueados para mantenerla equilibrada."
pt.teamlock_refused = "Há uma partida em andamento e os times estão travados para mantê-la equilibrada."

en.teamlock_refused_queue = "A match is underway and teams are locked to keep it balanced. Press F4 or type !joinq to join the SUD Queue."
es.teamlock_refused_queue = "Hay una partida en curso y los equipos están bloqueados para mantenerla equilibrada. Presionar F4 o escribir !joinq para entrar a la SUD Queue."
pt.teamlock_refused_queue = "Há uma partida em andamento e os times estão travados para mantê-la equilibrada. Aperte F4 ou digite !joinq para entrar na SUD Queue."

en.teamlock_spam = "You tried to join too many times too quickly and were moved to spectator."
es.teamlock_spam = "Demasiados intentos de entrar en poco tiempo: pasó a espectador."
pt.teamlock_spam = "Você tentou entrar vezes demais em pouco tempo e foi movido para espectador."

en.teamlock_no_access = "Only admins can lock or unlock the teams."
es.teamlock_no_access = "Solo los admins pueden bloquear o desbloquear los equipos."
pt.teamlock_no_access = "Só admins podem travar ou destravar os times."

en.teamlock_off = "The team lock is switched off on this server."
es.teamlock_off = "El bloqueo de equipos está desactivado en este servidor."
pt.teamlock_off = "A trava de times está desligada neste servidor."

en.teamlock_thunderdome = "The team lock is off on Thunderdome games."
es.teamlock_thunderdome = "El bloqueo de equipos está desactivado en las partidas de Thunderdome."
pt.teamlock_thunderdome = "A trava de times está desligada nas partidas do Thunderdome."

en.teamlock_already_locked = "The teams are already locked."
es.teamlock_already_locked = "Los equipos ya están bloqueados."
pt.teamlock_already_locked = "Os times já estão travados."

en.teamlock_already_unlocked = "The teams are already unlocked."
es.teamlock_already_unlocked = "Los equipos ya están desbloqueados."
pt.teamlock_already_unlocked = "Os times já estão destravados."

en.cmd_lock = "Lock the teams; the SUD Queue runs while they are locked (admins)"
es.cmd_lock = "Bloquear los equipos; la SUD Queue funciona mientras estén bloqueados (admins)"
pt.cmd_lock = "Travar os times; a SUD Queue funciona enquanto estiverem travados (admins)"

en.cmd_unlock = "Unlock the teams; this switches the SUD Queue off and empties it (admins)"
es.cmd_unlock = "Desbloquear los equipos; esto desactiva y vacía la SUD Queue (admins)"
pt.cmd_unlock = "Destravar os times; isso desliga e esvazia a SUD Queue (admins)"
