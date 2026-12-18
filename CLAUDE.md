# CLAUDE.md

Guidance for AI assistants and contributors working in this repository.

## What this is

**NS2 SUD Server Admin (SSM; the GitHub repo is still named NS2-SUD-Server-Management)** is a standalone Natural Selection 2 mod for administrative
quality of life on the NS2 Sudamerica server. **No gameplay changes, ever.** It is deliberately
not a Shine extension: the author finds standalone mods easier to debug.

`README.md` is the server-admin facing doc; this file is for development. The Workshop description
lives in `mod.settings` and is written for players, not coders.

## Layout

NS2 Launch Pad layout, matching the author's other mods:

```
mod.settings                       Workshop metadata and description (never put a backslash in it; Steam caps the description at 8000 characters, 7.5k at v1.82)
preview.jpg                        Workshop preview, 512x512 (author's GPT artwork; Launch Pad scales it to 512)
source/lua/entry/SSM.entry         entry: Shared, Server and Client (since v1.2: the pause, and Saved Players' client fix)
source/lua/SSM/Shared.lua          loads Pause/Shared.lua (server, client and predict)
source/lua/SSM/Client.lua          loads the client files (pause, Saved Players, Join Pool, Skill Requirement admin menu, Player Menu, ready labels, skill tooltip)
source/lua/SSM/Server.lua          loads the shared files, then each feature's server file
source/lua/SSM/Messages.lua        the mod's chat voice ([NS2 SUD], magenta), console print, languages
source/lua/SSM/Strings.lua         every private text in English, Spanish and Portuguese
source/lua/SSM/Commands.lua        chat command router (Shine PlayerSay), !help, !lang
source/lua/SSM/<Feature>/...       one folder per feature
test/matchesinarow.lua             logic test, runs outside the game (also !lang and !help)
test/spectatoronconnect.lua        logic test for Spectator On Connect
test/commmatch.lua                 logic test for Commander Match
test/pause.lua                     logic test for the pause's server part
test/savedplayers.lua              logic test for Saved Players (with Spectator On Connect)
test/joinpool.lua                  logic test for Join Pool
test/alltalk.lua                   logic test for All Talk
test/skillrequirement.lua          logic test for the Skill Requirement (with Join Pool)
test/playermenu.lua                logic test for the Player Menu (server and client)
test/autoshuffle.lua               logic test for Auto Shuffle
test/tournamentready.lua           logic test for the ready labels (client)
test/afkoff.lua                    logic test for AFK off
test/skilltooltip.lua              logic test for the skill badge tooltip (client)
test/teamlock.lua                  logic test for the Team Lock
source/ui/ssm_ready_icons.dds       tick and cross, 128x64 with mips (v1.81, cut from Improved Tooltips' sheet)
output/                            Launch Pad build output, gitignored
```

Build before publishing (no compile step): `rm -rf output && mkdir -p output && cp -r source/. output/`.
Launch Pad rewrites `mod.settings` on publish. Workshop id `3822092803` (`publish_id`, first published
2026-10-18). On that first publish Launch Pad refused the hand-written file; the author deleted it,
published, and the description was restored from git afterwards. Keep `image = "preview.jpg"` in it.

New features get their own folder under `lua/SSM/` and a line in `SSM/Server.lua`. Their chat
commands go through `SSM.AddChatCommand` and are listed for `!help` with `SSM.ListCommand`;
their private texts go in `Strings.lua` in all three languages. A feature that
needs client code or network messages adds `Client` / `Shared` (and `FileHooks` if needed) back to
the entry with matching loaders; network messages belong in a Shared script so server and client
register them in the same order.

## Feature: Matches In A Row

Counts rounds in a row and minutes played over them. `sud_streaks` (console) lists every
connected player with a count, ranked by rounds and by minutes; `!streakr` and `!streakm` (chat,
caller only) give the top 5 by rounds and by minutes. Built for a server with no
queue (16 players + 5 spectators) where players hand their slot to a spectator after 3-4 games.
Information only; never make it enforce anything.

**History:** v1 showed a `[3r 95m]` tag in front of names on the scoreboard. After feedback from
fellow admin LZZ the author scrapped the scoreboard entirely (2026-10-18), keeping only the
commands. Do not bring the tag back without being asked. The scoreboard code is in git history
(`6a4a488`) if it is ever wanted again, including how it coexisted with Devnull's Enhanced
ScoreBoard.

### Rules (agreed with the author, do not change without asking)

- A round counts for a player who was on Marines or Aliens at any moment of its first
  `GracePeriodSeconds` (120). Leaving and coming back later does not undo that, so hopping to the
  spectators mid-round cannot wipe a count.
- Anyone who first joins after the grace period is a **sub, and gets 0**: the round counts as one
  sat out. The author wants subbing in rewarded.
- Sitting a round out (spectator, ready room, absent) resets to 0.
- Rounds shorter than `MinimumRoundSeconds` (60, the author's pick: the threshold for skill
  changes) do not count as a round: no round count goes up and nobody is reset. Their time still
  counts: it is added to the minutes of anyone already on a run, even if it is under a minute.
  Time is kept in seconds and only rounded to minutes for display.
- Minutes are the player's own seconds on a team, summed over the rounds in the count. They are
  **not a tiebreak in the author's eyes**: with few games a night, equal rounds usually mean equal
  play, and minutes are what show a very short outlier round. (Ranking ties are still broken by
  the other value.)
- **Counts only change at round end**, because that is when the server decides who spectates.
- **Counts last one play session**: kept across map changes and restarts, dropped after
  `ForgetAfterMinutes` (60) with nobody playing a round. The author confirmed 60 minutes; rounds
  of 70+ minutes do happen, which is why activity is re-saved during rounds.
- **Command names are the author's pick**: `sud_` prefix for console commands (not Shine's
  `sh_`), chat command without the prefix. Names like `playerranks` were rejected because they
  read as skill ranks.
- **Asked mid-round, the commands show the ranking from the last finished round**, which falls
  out of counts only changing at round end. The author wants them answering at any time.
- **The commands are open to everyone**, for transparency. Ranked by rounds (ties by minutes,
  then name) and by minutes (ties by rounds, then name), connected players with a count only.
  **The console gets the full list** (the author: the console has room for all 16 players), one
  player per line. **Chat has one command per ranking** (1.0b, the author's pick, to save chat
  space): `!streakr` = top 5 by rounds, `!streakm` = top 5 by minutes, one player per chat line,
  because chat is small. `!streaks` was dropped before anyone used it. Each list shows only the value it is
  sorted by. Headers read "Players sorted by rounds played" / "... minutes played" (author's
  wording). Before any round, both commands answer the caller with one line instead.
- **The commands make no noise for others** (1.0b): no Shine admin-log line, and the typed
  chat command is dropped from public chat.
- **Every chat message from the mod uses the `[NS2 SUD]` tag in magenta** (`SSM.Notify` / `SSM.NotifyAll` in
  `Messages.lua`), the same magenta as Hive Spawn Selector's tag. One voice for all features;
  headers carry the tag, rows under them do not.
- **Action requests are green** (v1.81b, author 2026-12-07: "Status stays magenta, action requests
  are green"): `SSM.NotifyAction`, tag (0,255,0) and text (160,255,160), Shine only. Used by the
  SUD Queue for its requests to act (ready ask, backup ask, pair offer, the pick's lines, the
  admins' pick lines, the bench and spectator hints). Other features unchanged so far.

### How it works (`MatchesInARow/Server.lua`)

- Samples once a second from `Event.Hook("UpdateServer")`: who is on team 1/2, keyed by Steam ID
  (`client:GetUserId()`), bots skipped. Its own bookkeeping rather than `ScoringMixin` play
  time, so a disconnect mid-round loses nothing.
- Round start is seen in that loop (`GetGameStarted()` turning true). Round end is a post-wrap of
  `NS2Gamerules:EndGame` via `Class_ReplaceMethod`. A round that stops being Started without
  `EndGame` (reset, map change) is discarded.
- At round end the new count table is built from scratch out of the players who were there from
  the start; everyone else simply has no entry, which is what 0 is.
- The server Lua restarts on every map change, so counts are saved to
  `config://SSM_MatchesInARowData.json` (a list, because JSON object keys come back as strings)
  and loaded at startup. `ForgetAfterMinutes` is checked on load **and** at round start (the
  server can sit idle on one map for hours), measured from `LastActiveAt`. That is set and saved
  at round start, every `kActiveSaveSeconds` (300) during a round, and at round end, so a restart
  65 minutes into a 70-minute round still keeps the counts.
- **The commands are not Shine commands** (changed in 1.0b): Shine's `RunCommand` prints
  "X ran command ..." to every client with `sh_seelogechos` after each command, and there is no
  flag to stop it. `sud_streaks` is a plain game console command
  (`Event.Hook("Console_sud_streaks")`, works without Shine, prints with `ServerAdminPrint`, or
  `Shared.Message` from the server console). `!streakr` / `!streakm` (and with `/`) go through the
  shared chat router (`Commands.lua`, below). Chat lines are separate messages because a single
  chat message cannot hold line breaks.

## Shared: chat commands, !help and !lang (`Commands.lua`, `Messages.lua`, `Strings.lua`)

- **One chat router for every feature.** `Shine.Hook.Add("PlayerSay", "SSM_Chat", ...)` - not a
  Shine plugin, not Shine commands, so no admin-log line - matches `!word` or `/word` (any case,
  arguments after a space), runs the handler and returns `""` so nobody else sees the typed
  command. Unknown words are left alone. Never reuse a word another mod's chat command has
  (Shine's tournament mode owns `!ready` / `!rdy`). The hook is added on the first `UpdateServer`, because
  load order between mods is not guaranteed - the same opportunistic pattern Hive Spawn Selector
  uses for CustomSpawns.
- **`!help`** (author's request, 2026-11-16; first built as `!commands`, renamed because "!help" is shorter and everyone knows the word): one private chat
  line saying the list is in the console, and the list in the caller's console: every command
  registered with `SSM.ListCommand`, marked chat or console, `!help` and `!lang` included.
- **Private messages follow the player's language** (author's request, 2026-11-16): English,
  Spanish or Portuguese; everything else is English, and messages to everyone stay English.
  **The server cannot see the game's language** (client-side only; Shine translates on the
  client; the Hive data has no country), so the author chose **`!lang es|pt|br|en`**, remembered
  per Steam ID in `config://SSM_Languages.json` (string keys; English is not stored). The other
  options were a Steam-profile-country lookup (needs a Web API key, often wrong) and a client file
  sending the language (would end the "no client files" whitelist pitch).
- **Texts live in `Strings.lua`**, all three languages side by side; missing keys fall back to
  English. Spanish avoids "tú" and "vos" where it can (players from all over the region) and calls
  rounds in a row **"partidas sucesivas"** (the author's term); the round unit is `p`. Portuguese is
  Brazilian. Not reviewed by a native speaker yet.

## Feature: Spectator On Connect (`SpectatorOnConnect/Server.lua`)

Everyone who connects starts as a spectator instead of in the ready room. Built 2026-11-16,
released in v1.1 (2026-11-19).

- **Why:** the server caps non-spectators (16) and people in total (21), not spectators
  (the author: 12 players + 9 spectators is possible). Someone in the ready room uses one of the
  16, so a newcomer idling there could take the slot of a player who dropped mid-round. Joining
  a team from spectator is only let through while a player slot is free (vanilla
  `Gamerules:GetCanJoinPlayingTeam`).
- **Always**, pregame included (author's pick). Bots and clients the game already put in a
  spectator slot are left alone.
- **Not on Thunderdome** (author, 2026-11-21, v1.3b): `Shared.GetThunderdomeEnabled()` is checked at
  each connect, and on Thunderdome nobody is moved or told anything.
- **Not with a password** (author, 2026-12-06, v1.81a: "Ready room", asked with AFK off): `SSM.HasPassword()` at each connect; a passworded game is a scrim or match, so nobody is moved or told.
- **Map changes are exempt** (author's pick): every client reconnects then. Who is connected is
  saved every 5 s to `config://SSM_SpectatorOnConnectState.json` (anyone seen in the last 30 s, so
  clients dropped in the last frames of a map are not lost). If that save is under 2 minutes old
  when the map loads, those players land in the ready room on their first reconnect within 5
  minutes. A later reconnect (a crash) is moved like anyone else.
- **One private line** to the moved player, 5 s after connecting so it arrives in game, in their
  language: "You start as a spectator. Join a team when a player slot is free."
- Post-wrap of `NS2Gamerules:OnClientConnect` (which vanilla already uses to move spectator-slot
  clients); the move is `JoinTeam(player, kSpectatorIndex, true)`, which also calls
  `SetIsSpectator(true)` and so frees the player slot. Runs in a `pcall` so an error can never
  break a connect.
- The author will disable Shine-Epsilon readyroomqueue / Devnull AutoSpecKick if the live server
  runs them (AutoSpecKick could kick idle spectators, which every newcomer now is).

## Feature: Commander Match (`CommMatch/Server.lua`; built 2026-11-16, released in v1.1)

Before the round starts, when someone takes a command chair and the other team has no human
commander yet, everyone gets a chat message with the 5 players whose commander skill **for the
other team** is closest to the new commander's, with the signed gap. Information only.

### Rules (author's picks, 2026-11-16)

- **Off on Thunderdome by default** (author, 2026-11-21, v1.3b): `EnabledOnThunderdome` (false) in
  `SSM_CommMatch.json` turns it on there.
- **Everyone sees it** (`SSM.NotifyAll`, Shine broadcast).
- **Anyone connected can be listed**, any team, the commander's own team and spectators included.
  Bots never.
- **Players with a commander skill of exactly 0 are left out** (the Hive's "never commanded").
  Not the vanilla fallback to field skill. A new commander at 0 gets no message.
- **Cooldown per player, 30 s** (author, 2026-11-19; was 60 s server-wide): the same commander
  gets at most one list every 30 s on the same side. Switching side (Marine to Alien chair or back)
  skips it, and another player taking a chair is never held back by it ("we can always manually
  enforce"). Kept per Steam ID with the side of the last list.
- **Only the gap is shown**, not the skill numbers (`+` = above the commander, `-` = below).
  Sorted by smallest gap, ties by name.
- **Names in team colors (v1.91, author 2026-12-18,** asked through the Server Administration
  session to match build 346's server browser, `ns2-game` 942407d40 / 0817fe413): each row's
  name in the color of the team that player is on now, Marines `kMarineTeamColor` (77,177,255),
  Aliens `kAlienTeamColor` (255,202,58), anyone else white; the gap stays white. Rows go out as
  `SSM.NotifyRow` (Messages.lua): the name in Shine's prefix slot with its color, `" +12"` as the
  text (one leading space, so the line reads as before whether or not the chat adds a space after
  the prefix; not checked in game). `GetRows` returns `{ head, tail, team }`; `RowText` joins them
  for the console. Planned with `docs/Team-colors-mockup.png` (untracked).
- **Ignored players** (author, 2026-11-19, 1.1b): some players never command but carry a default
  commander skill, which the "exactly 0" rule cannot catch. Admins list their NS2 IDs
  (`client:GetUserId()`, numbers or numbers as text) in `IgnoredPlayers` in
  `config://SSM_CommMatch.json` (written empty on first run, read when the map loads). Ignored
  players are never listed. If one takes a chair, the list still goes out as for anyone (the
  author's pick, 2026-11-19; first built silent).
- **`!mycomm` and `!comm`** (author, 2026-11-27, v1.5): the same list on request, sent only to
  the caller (`SSM.Notify`, their `!lang` language), in any game state, no cooldown, off on
  Thunderdome unless `EnabledOnThunderdome`. `!mycomm` = the caller's own list: for their team's
  chair on Marines/Aliens, both chairs (Marine first) from spectator or the ready room (my pick,
  2026-11-27, not asked); ignored players get theirs too. `!comm` = the list for whoever sits in
  a chair, only when exactly one chair (bots included) is taken; otherwise a line saying none or
  both are taken. The chair broadcast stays English (`SSM.NotifyAll`).

### How it works (`CommMatch/Server.lua`)

- Per-team commander skill is the game's own formula (`ScoringMixin:GetCommanderTeamSkill`):
  Marines `commSkill + commSkillOffset`, Aliens `commSkill - commSkillOffset`. Computed from the
  raw fields so it works for players on any team. The skill fields carry over when a player is
  replaced (`ScoringMixin:CopyPlayerDataFrom`), so the Commander entity has them.
- Post-wrap of `CommandStructure:LoginPlayer` via `Class_ReplaceMethod`; it returns the new
  Commander entity. `CommandStation:LoginPlayer` overrides it but calls
  `CommandStructure.LoginPlayer` inside, so both chairs pass through. The feature runs in a
  `pcall` so an error can never break a login.
- **Only in pregame** (author, 2026-11-19): game state `NotStarted`, `WarmUp` or `PreGame`, never
  `Countdown` or later. **Forced logins are ignored**: at round start `NS2Gamerules:ResetGame`
  rebuilds the map and calls `commandStructure:LoginPlayer(player, true)` for both commanders
  while the state is still `PreGame` and the other chair is briefly empty, which made 1.1 post
  the list again at round start (fixed in 1.1b).

## Feature: Pause (`Pause/Shared.lua`, `Pause/Server.lua`, `Pause/Client.lua`; v1.2)

Ported from Dragon's NSL Mod (https://github.com/xToken/NSL, `lua/NSL/pause/*`), first for Blast
to the Past v3.01 (never released there), handed over to SSM on 2026-11-20 when the author moved
every QoL feature out of B2TP. The handover notes and the B2TP code as it was are in
`docs/handoff/td-pause-reconnect/`. Credit Dragon in the description (the author asked).

### Rules (author's picks, 2026-11-20)

- **Only on Thunderdome or with a server password.** Password = `sv_password`, Shine's
  `sh_password` or `!password`; all three call `Server.SetPassword`, which the mod wraps. The
  engine keeps the password across map changes but the server Lua does not, so it is saved to
  `config://SSM_PauseState.json` every 5 s and trusted on load only if under 120 s old (a restart
  drops a password set with `sv_password`; a quick restart could leave pausing on for one map).
  **A password from the launch settings is invisible** (no getter in the engine API).
- **Round-start line to everyone:** `THUNDERDOME DETECTED: PAUSE ENABLED` /
  `PASSWORDED GAME DETECTED: PAUSE ENABLED` (author's wording), from a post-wrap of
  `NS2Gamerules:SetGameState` on the change to Started.
- Pause rules as built for B2TP: any team player during a round, 5 s countdown, both teams ready
  to resume (toggle, 2 s per team), auto-resume 300 s, reminders every 30 s, 4 pauses per team per
  round, counts cleared at round reset, chair blocked while paused or pausing, log lines, no admin
  override. Pause on disconnect (default on) uses a team pause but pauses even with none left.
- `!pause` / `gpause` on a server where pausing is off answer privately; plain `pause` stays
  quiet (may be talk). Messages to everyone are English; private ones use `Strings.lua`.

### How it works

- **The machinery is installed on every server** and is inert unless paused: the three Player
  network fields (always, so client and server layouts match), the `Shared.GetTime` /
  `GetPreviousTime` replacement, input/move/buy blocks, entity freezing. Only the command and the
  disconnect pause check `SSMPause_GetAllowedReason()`. That is why there is no gate on clients:
  they follow the `gamepaused` field the server sets.
- Chat words go through vanilla `ProcessSayCommand` (every chat message reaches it), not the SSM
  router, so they work without Shine (Thunderdome). The router does not claim them, so with Shine
  they still pass through. Chat lines use `SSM.Notify` / `NotifyAll` with `always`, which fall back
  to the game's own chat (`[NS2 SUD]` as the name) without Shine.
- `SSMPause_ReplaceMethod` (Shared) replaces in a class and its derived classes and skips names
  missing in the build; Saved Players uses it too.

## Feature: Saved Players (`SavedPlayers/Server.lua`, `SavedPlayers/Client.lua`; v1.2)

NSL's statesave (`lua/NSL/statesave/server.lua`), same history as the pause. Server side, plus
one client fix (below).

### Rules (author's picks, 2026-11-20)

- **On every server**, Thunderdome, passworded or not.
- A team player disconnecting mid-round leaves their player as `[D/C] Name`, held by a virtual
  placeholder client: gear, lifeform, pres, health, chair. Killable. Removed at round reset.
- **Nobody human on the server for 2 minutes: every held body is let go** (author, 2026-12-05).
  On 4 Dec a 2v0 tram round on the 8v8 (Join Pool logged "uneven 2v0" at 03:26:54) never ended;
  Bleu and un random left at 03:32 and were kept, and the server's status counted the two bodies
  as players (`players=2`) until 00:25 the next night, so its auto-stop never ran. Vanilla ends a
  Started round within seconds when a team has 0 players, unless cheats are on or
  `preventGameEnd` is set. Confirmed from Shine's log: Bleu ran `sh_cheats 1` (03:26:36) and
  `sh_forceroundstart` (03:26:43) with nobody on Aliens, a test round. Shine logged the two
  disconnects as "NSPlayer [Ready Room]": the stand-in entity it sees has no name or team. The check runs with the dead-body check (`kEmptyServerSeconds` 120): no non-virtual
  client on any player means empty, so a spectator counts and bots or placeholders don't; the wait
  starts over when someone is on. `ReleaseHeld(ownerId, why)` is shared with the dead-body release.
- **Only living players are kept; a held body that dies is let go** (author, 2026-11-22, v1.3c).
  Live 8v8, 2026-11-22: godi died at 01:40:07, timed out, was kept at 01:40:15 as a dead Skulk;
  LZZ took it at 01:41:37 (log still said `Skulk`, so it never turned into an AlienSpectator under
  the placeholder) and could not spawn until F4 and rejoining. Exact engine step not verified.
  Now: `StoreDisconnectedTeamPlayer` skips `isa("Spectator")` or `not GetIsAlive()` (still asks
  for the disconnect pause); an `UpdateServer` check every 0.5 s and `PutIntoBody` let go of a
  dead held body (`ReleaseHeld`: writes the body's pres into `gamerules.clientpres[id][team]`,
  which vanilla `JoinTeam` gives back, clears `isCached`, disconnects the placeholder). A takeover
  that finds the body dead becomes a normal join.
- **Commanders only kept where the game can pause** (author, 2026-11-26, v1.5):
  `SSMPause_GetAllowedReason()` (Thunderdome or passworded, with the pause enabled). In a public
  game a held commander blocks the chair or hive with no pause to wait in, so
  `StoreDisconnectedTeamPlayer` returns before keeping them and the game's own disconnect removes
  them ("whatever they had is lost": author, "yes, absolutely"). `KeepCommandersInPublicGames`
  (false) keeps them everywhere. Untested in game: that the chair or hive frees at once.
- **`!afkq` (v1.8, author 2026-12-05; first asked as `!afk`, renamed "for consistency"):** a living
  player on Marines or Aliens during a round goes to the ready room and their body is held as
  `[AFK] Name` (`Held[id].tag`; disconnects carry `[D/C] `), the same as a disconnect. The author's
  picks: `!afkq` again from the bench puts them back (`PutIntoBody`, forced, past Lockteams) and
  joining that team gives them their own body first (`BodyToTake`, said as "is back in the game");
  commanders refused; a dead player just goes to the ready room (unforced, as F4, the game keeps
  their pres); no limit or cooldown; no pause. `AfkEnabled` (true) in `SSM_SavedPlayers.json`.
  How: `GoAfk` makes a placeholder and a stand-in for the person, a dead player of that team
  (`team:GetSpectatorMapName()`, `previousMapName` = the body's, so the ready room shows the
  lifeform as F4 would), hands the client and its scoreboard entry to the stand-in, gives the body
  a new `[AFK]` entry, then runs the game's own forced `JoinTeam(stand, kTeamReadyRoom)` (spawn
  spot, exit time, `SetClientTeamNumber`). The stand-in's pres are set to 0 so `clientpres` cannot
  pay a taken-over body twice. A failed move puts the person back into the body. `Afk[id]` only
  tells them "gone" later. One body per person: a disconnect while a body of theirs is already held
  is not kept (also guards the old disconnect path). Reconnecting while the AFK body is held puts
  them straight back in, as for a disconnect. The SUD Queue's uneven fill shows the body as
  `[AFK] Name` (`SavedPlayers_OldestHeld` now returns the tagged name; the string lost its literal
  `[D/C]`). Not checked in game: the stand-in's hand-over and the ready room spawn.
- **v1.82 (author 2026-12-07): spectator, and F4 = `!afkq`.** "when you do !afkq you get sent to
  spectator immediately, instead of readyroom. When you're playing and press F4 (readyroom) this
  also generates a D/C body in your place, and you get sent to the spectator as well"; "get rid
  of the readyroom in most cases except pregame". `ToSpectator` (forced `JoinTeam` to
  `kSpectatorIndex`, the ready room as fallback) for `GoAfk` and dead players; `LeaveTeam` is
  shared by `!afkq` and the key. The key: a second `NS2Gamerules:JoinTeam` wrap takes an unforced,
  non-internal move to the ready room by a human on team 1/2 in a started game when
  `FromReadyRoomKey()` finds `NS2ConsoleCommands_Server.lua` on the stack (levels 3-30). The
  game's private `ReadyRoom` tail-calls `JoinTeam`, but its caller `OnCommandReadyRoom` (same file)
  does not, so the file is on the stack (checked in the installed build). Its only other unforced
  ready room move is the cheats-only debug `switch`. Commanders just spectate; a body already held
  for them: not handled, the game's move goes through. The leaver is not queued (author: "No, just
  spectator"): `SSM.SavedPlayers_LeftByKey(client, kF4Window)` makes the Join Pool's F4 hook skip
  them. Off with `AfkEnabled` / `Enabled`. Not seen in game.
- **Scoreboard entry** (v1.3c): vanilla `Gamerules:OnClientDisconnect` compares
  `playerInfo.clientIndex`, a field `PlayerInfoEntity` never sets, so it never destroys anything;
  an entry goes when its player is destroyed (`Player:OnDestroy`) or is gone (`UpdateScore`). So
  the disconnecting client's entry outlived it, pointing at the held body, and after a takeover
  the body had two. Now the keep destroys that entry and gives the body a fresh one
  (`ReplacePlayerInfo`, shows `[D/C] Name` with a bot's steamId 0), and `PutIntoBody` destroys the
  body's entry before giving it the person's. Why v1.3b showed no `[D/C]` row is not known.
- **Spectator view cleared on takeover** (v1.81b, Server Administration report 2026-12-07 04:00
  UTC, 8v8 3v3 test): un random and Yakub, each from spectator, took over an `[AFK]` body through
  the SUD Queue and saw through takeshi, as if still following him. `PutIntoBody` now calls
  `ClearSpectating` (SetSpectatingPlayer(nil), SetIsSpectator(false), as `SwapPeople` always did)
  right after the hand-over, and `WatchView` re-checks every 0.1 s for 1 s and logs if it had to
  clear again. The cause is inferred (vanilla JoinTeam clears it; the old Spectator may set it
  again before it goes); only a Launch Pad test shows whether this fixes it.
- **Original reconnects while held: straight back in.** Spectator On Connect's `ShouldMove` asks
  `SSM.SavedPlayers_IsHeld(steamId)` and leaves them alone.
- **Anyone joining a team that holds a body takes it over** ("equivalent to sud_swap, to
  simplify"), on every server, the oldest body first. The original then lands in spectator as
  usual and gets back in through `sud_swap`.
- **`sud_swap <player> <player>`** (console): a player into a held body (NSL's
  `sv_nslreplaceplayer`), or two connected players swap places (not in NSL). **One target is
  always a spectator or in the ready room** (author, 2026-11-20): never two players on teams, so
  never two held bodies either. Access: server
  console and Shine admins with `sud_swap` (`Shine:HasAccess`, which does not need a registered
  command); commanders for their own team only, the other target a spectator or in the ready room.
  Targets by Steam ID, exact name, then unique partial name; ambiguity lists the matches.
- **The body stays, the person moves.** ScoringMixin data (score, kills, play times, Hive skill)
  follows the person: `ScoringMixin.CopyPlayerDataFrom` only assigns fields, so it copies into
  and out of a plain table. A person whose body someone else plays has theirs kept in `Stash` and
  gets it back when they get a body again. The disconnect stand-in gets the person's data first,
  because vanilla logs the disconnecting client's round from it.
- **Slots:** the engine counts the placeholder as a player. The mod also counts held bodies on
  top of the humans, so the cap holds whether or not the engine does. A join that takes over a
  body bypasses the slot check and even teams (`joiningHeldTeam`), because it adds nobody.
  Lockteams (Shine `JoinTeam` hook) still blocks unforced joins; `sud_swap` joins forced.

### How it works

- Wraps (all `Class_ReplaceMethod` on `NS2Gamerules` unless noted): `OnClientDisconnect` (keep
  the body, NSL), `OnClientConnect` (placeholders get no player; the original goes back in),
  `JoinTeam` (takeover after a successful join), `Gamerules.GetCanJoinPlayingTeam` and
  `GetCanJoinTeamNumber` (slots), `ResetGame`, `RagdollMixin.OnTag` and
  `Player.GetDestructionAllowed` (a held body is not removed).
- Two connected players swap by exchanging controllers, then fixing each client's spectator flag
  (`client:SetIsSpectator`, not `Player:SetIsSpectator`, which would JoinTeam), names and stats.
- **Names are assigned directly** (`.name`), not with `Player:SetName`, when a person moves into a
  body or two people swap: `SetName` makes names unique, and the other entity still holding the
  name turned the first one into "Name (2)" (GitHub issue #1, LZZ, found on the 8v8 test).
- **Client fix (`SavedPlayers/Client.lua`):** the use prompt (`actionIconGUI` plus
  `lastAlien/MarineActionFindTime`) is only set up by `AlienActionFinderMixin`,
  `MarineActionFinderMixin` and `ReadyRoomPlayer` when the entity is created as the local player,
  so a client handed an existing entity hit a nil every move (issue #1). A `LocalPlayerChanged`
  hook (the event the game runs `OnInitLocalClient` from) creates it for the new player, only when
  controlling (not first-person spectating), and destroys the one left on the previous player.
- **No free IP from our extra players** (v1.82a; bug report from the Server Administration
  session, 2026-12-11, 8v8 ns2_veil, build 346: pato timed out at 04:00:38 UTC and was kept, and
  in the same second NS2+ recorded an InfantryPortal "Built" with no "Placed"; Bleu saw the extra
  IP). `NS2Gamerules:OnEntityCreate` runs `team:AddPlayer` for every Player created on a team;
  `MarineTeam:AddPlayer` runs `CheckForFreeInfantryPortal`, which spawns a built IP whenever
  `spawnedInfantryPortal < GetInitialInfantryPortalCount(team:GetNumPlayers())` (1 below 9, 2
  from 9, one more every 6), with no time limit. The disconnect stand-in, the `!afkq` stand-in,
  a joiner's throwaway player before the takeover and the forced join in `PutIntoBody` each sat
  on the team next to the held body, so 8 marines counted 9. `CheckForFreeInfantryPortal` is
  wrapped (`SSMPause_ReplaceMethod`) and skipped while `holdFreeIP` > 0, set by `WithoutFreeIP`
  around those four. Build 346's `MarineTeam:Update` also re-checks every 10 s in a round, with
  the real count by then. Aliens have no such check.
- Untested in game: placeholders and the 21-person connection cap (a full server might keep the
  original from reconnecting), Thunderdome auto-concede, NS2+ stats, commander bodies.

## Feature: Join Pool (`JoinPool/Shared.lua`, `JoinPool/Server.lua`, `JoinPool/Client.lua`; branch `feat/join-pool`, 2026-11-21)

Players waiting to get into a live 6v6 or 7v7 type `!joinq`; when two of them can come in, one
per team, within the elo limit, they are asked to `!readyq` and placed. Replaces admins pairing
joiners by hand. The pair maths started as the balanced queue of Lockteams v2 2.3 (never released;
kept in `Shine-Lockteams-join-queue-2.3.bundle` next to the Lockteams repo, whose local `main` was
reset to GitHub's on 2026-11-21 at the author's request; Lockteams' `release/2.21` was kept).

### Rules (author's picks, 2026-11-21)

- **`!readyq`, not `!ready`** (author, 2026-11-21, v1.3c). v1.3b answered `!ready` only from a
  player with a pair waiting and let everyone else's through to Shine's tournament mode, but on
  the live 8v8 the pool's `!ready` still did not work: most likely Shine's own `!ready` handled the
  message first (Shine's command hook runs at max priority; with `SilentChatCommands` it stops the
  chain). Not confirmed in the logs. The router's `return false` pass-through was dropped with it.
  `!readyq` with nothing pending answers privately (`joinpool_ready_none`).
- **Off on Thunderdome by default** (author, 2026-11-21, v1.3b): `EnabledOnThunderdome` (false);
  an admin's `sud_joinpool on` lifts it for the round (`onThisRound`). `!joinq` there answers
  `joinpool_thunderdome`.
- **Limit 95 by default from v1.7b** (`MaxDifference`; author 2026-12-05, "defaults to 95 but can be changed"; the 8v8 set 95 in its file the same day, the 6v6 too at 19:41 UTC (author; `/home/tdserver/configs/SSM_JoinPool.json`, backup `.bak-20261205T194159Z`), and a file that has the key keeps it). It was 75, from the author's post-shuffle gap study (commander-elo
  shuffles, 8v8 pub: median gap 16, p90 53, p95 72). The gap after the pair joins must be within
  it; if the game is already further apart, any pair that makes it smaller is allowed, unless it
  ends past the limit on the other side (v1.7a, the author's pick 2026-12-04: a 7v7 at -287
  Aliens was offered a pair making it +148 Marines). The suggested cap on the two joiners' skill
  difference was not built.
- **Team averages:** fielders at their field skill for that team (`skill ± skillOffset`), the
  commander at their commander skill for that team (`ScoringMixin:GetCommanderTeamSkill`). Joiners
  are fielders. The new average is `(team sum + joiner) / (size + 1)`.
- **The commander (v1.7a, author 2026-12-04):** whoever is in the chair, or the team's
  `playerRanking.nominatedCommander` (build 345: kept from the chair login until eject, leaving
  the team, disconnect or round end; a hive or command station logout keeps it). Before, only
  `isa("Commander")` counted, so an alien commander out of the hive counted at field skill: on the
  8v8, 4 Dec, Starcetereus (field 2,798, comm 620) hopping out made a +24 7v7 read -287, and the
  pool offered a ~4,370 marine joiner three times, each in the second he left the hive. Compared as
  the same client, or by NS2 ID. Older builds without the field: chair only, as before.
- **Pairs at 1v1 to 7v7 from v1.82** (`TeamSizes`, author 2026-12-07: "while we never actually
  play 4v4, I need this to work in these sizes so that we can test"; 6v6 and 7v7 before; a server
  file with the key keeps its value, the 8v8 was set to 1-7 on 2026-12-07 23:11 UTC), both teams the same size. **Uneven teams are shelved:** they
  usually mean a crash, and Saved Players holds the body, which a joiner would take over (pairs
  only; v1.61a fills uneven teams with an admin's approval, below). Any
  virtual client on a team (held body, bot) pauses the pool. Idea for later (author): a joiner
  could `!readyq` to take the crashed player's place and give it back when they return.
- **Live rounds only** (game state Started): typing the commands shows the player is there. The
  pool empties when the round ends; `ResetGame` also switches an admin `off` back on.
- **Who:** spectators and the ready room. Spectators need a free player slot (reserved slots
  only with access), checked here without vanilla's join-error popup; ready-room players are seated
  first because they already hold one.
- **Best pair:** every pair, both ways round; smallest gap after wins; ties go to whoever waited
  longest (lowest sum of queue positions). One pair is asked at a time.
- **Messages:** everyone but the pair gets "X (Marines) and Y (Aliens) are the best suitable
  joiners. Elo difference now: +75 Marines. After joining: +20 Aliens. They have 30 seconds to type
  !readyq." (author's wording, tidied). The pair get a private line each. **Every line goes to each
  player in their own language**, the public ones too (sent one by one, so `!lang` applies),
  unlike the other features, where messages to everyone stay English.
- **No pair before 30 s into the round** (`OfferDelaySeconds`; author, 2026-11-21, v1.3a): `!joinq`
  works from the start, but nobody is offered until then, so the best pair of everyone who asked is
  picked, not the first two to type it ("otherwise it becomes a race"). Players who join the pool
  during the wait get `joinpool_wait_start` with the seconds left. The wait starts when the server
  first sees the round live, and again every round.
- **`!readyq` within 30 s** (`ReadySeconds`). Whoever does not type it leaves the pool; whoever
  did stays and can be paired again at once. When both are ready the pair is re-checked against
  the teams as they are (still even, allowed size, slots, limit); otherwise cancelled, both stay.
- **Lockteams is required** (author, 2026-11-21, after the first build ran without it): the pool
  only runs with Lockteams v2 loaded and enabled and its teams locked ("otherwise people can come
  and go all the time and mess it up"). `!joinq` is refused otherwise (`joinpool_no_lockteams`,
  `joinpool_not_locked`). **v1.9 (author 2026-12-16): the lock is the switch,** "lockteams on =
  sud queue is on and lockteams off = sud queue is totally off". Unlocked during a live round
  (`WatchLock`): an announced fill is called off for everyone outside the pool
  (`joinpool_uneven_unlocked`), then `ClearPool("joinpool_unlocked")` takes everyone out, told once,
  pending pair cancelled; locked again it starts empty, nothing said. Before v1.9: kept and paused,
  `joinpool_relocked` on relock (removed). `LockState()` = `SSM.TeamLock_State()` (see Team Lock;
  it reads Lockteams V2 while that plugin runs).
- **Lifting the lock for the joins:** the author's rule is "check its status, disable it, get them in, re-enable it".
  `SSM.TeamLock_WithLifted(fn)` (v1.9; before, `Shine.Plugins.lockteamsv2.TeamLock` set by hand):
  lifted for the joins, back after, even on error, silent.
- **Normal joins, not forced:** `NS2Gamerules:JoinTeam(player, team)`. A forced join spawns the
  player at once (`ReplaceRespawnPlayer`); unforced, they go through the respawn queue like anyone
  joining mid-round. If the second join fails, the first is moved back (forced, to where it was).
- **AFK kick:** queued players get `afkkick:ResetAFKTime` every 10 s, so Shine's kick-on-full
  never picks them while they wait. The `!readyq` deadline catches anyone who walked away.
- **Commands:** `!joinq`, `!exitq`, `!listq`, `!readyq` (chat router; the author: "!exitq is more
  language friendly"). `sud_joinpool on|off` (per round) was **removed in v1.9** (my proposal, the
  author approved 2026-12-16): `!unlock` is the switch. `!okq` access is unchanged: the server
  console and every Shine admin (`SSM.IsAdmin(client, "sud_joinpool")`: anyone with Shine user data
  but SudAllow; author: "naturally Shine admins should have access"), on the 8v8 the TrustedPlayer
  group too; explicit `sud_joinpool` access also works.
- **Scoreboard:** queued players show `SUD Queue` in the status column of the spectator / ready
  room block (author's label). From v1.81b, while asked to ready (pair offer, uneven fill:
  `ReadyMark`), `SUD Queue - Ready` / `SUD Queue - Unready` (author 2026-12-07); the list is
  `,5,12r,15u,` and is re-sent at once when a mark changes. **Heading** (v1.81b, author
  2026-12-07): `SSM_Heading`, short text in big magenta (AgencyFB large bordered, x1.25 GUIScale,
  30% down), 5 s then a 1 s fade, newest replaces; sent with the ready ask, backup ask, pair offer,
  the pick's line and the admins' `!okq` line (Bleu picked all three groups; the chat line still
  goes too). Not yet seen in game. **v1.82** (author 2026-12-07): Ready green (0,1,0), Unready
  dark orange (1,0.55,0); the heading green, `kAgencyFB_Large` at `GUIScale(1)` with no outline
  ("like the exo's respec at an armory text"), the pick's own heading magenta (`status`), and a
  magenta `kAgencyFB_Medium` sub line under the admins' `!okq` heading with both team averages
  after joining (`joinpool_heading_okq_elo`). **v1.91** (author 2026-12-18): in that line each side
  and the gap take the team's color (`kMarineTeamColor` / `kAlienTeamColor`); the server marks the
  parts with `{1}` / `{2}` ... `{0}` (`TeamMarked`; never around a player name), the template takes
  three ready parts in every language, `SSM_JoinPool_ColorParts` (JoinPool/Shared.lua) splits them
  and the client draws one text item per part, left-aligned side by side, centered together with
  `GetTextWidth`. An even result (0) stays magenta. Not seen in game: the parts lining up. **Status line** (`SSM_QueueStatus`, text template
  and seconds left; sent per language on change and every 5 s): magenta `kAgencyFB_Medium` on a
  black 70% box (the Hive Spawn Selector's), centered at `GUIScale(96)` under the top HUD bar (the
  author moved it there from the all talk line's spot near the bottom, which covered the weapon
  bar); `%d` counts down on the client. Search / all ready / waiting for `!okq` / still looking;
  hidden with no fill. **Taskbar:** the pair's game window flashes
  (`Client.WindowNeedsAttention`, the call the game uses when a round starts).
- **F4** (author, 2026-11-26, v1.5): a spectator's F4 does what `!joinq` does whenever `!joinq`
  would take them (`TakesPlayer`: pool on, live, locked, on the bench), and they stay a spectator;
  already in: `joinpool_already_f4` (how to leave). Otherwise F4 is untouched. `F4JoinsQueue`
  (true). No `readyroomqueue` on the servers ("this plugin replaces it").
- **Spectator hint** (author, 2026-11-26, v1.5): "Want to play? Press F4 or type !joinq to join the
  SUD Queue and wait for a place." privately to every spectator not in the pool, from 30 s into a
  live round and every 60 s after (`SpectatorHintStartSeconds`, `SpectatorHintEverySeconds`; 0 =
  off). The author's reasoning: mid-round, people only become spectators by connecting, and may be
  AFK or alt-tabbed, so it repeats. A due hint is skipped while `CurrentTeams()` is nil (unlocked,
  8v8, uneven, held body), so nobody is told to queue for a game the pool would not fill; v1.6's
  uneven fill will need to widen that. Without `F4JoinsQueue` it only names `!joinq`. Spanish has
  no "¿" (avoided in case the chat font lacks it).
- **Players see "SUD Queue"** (author, 2026-11-26, v1.5): every chat line, `!help` text and the
  Workshop description call it the SUD Queue in all three languages, matching the scoreboard and the
  flowchart. "Join pool" stays the code's and the docs' name.

### Uneven fill (v1.61a; agreed 2026-11-26, settled by the author 2026-11-29)

The case behind it: 8v8 pub, 2026-11-29, 7v8 after vicTTor left; Ktre could not get in until an
admin ran `sh_unlockteamsv2`.

- **Trigger:** one team short for more than `UnevenDelaySeconds` (5), any sizes, crashed or left.
  Short is counted in people: held bodies are missing players and stay out of the averages
  (`ReadTeam(..., true)`). A bot, or a team unreadable for 5 s, stops it.
- **Messages at the start:** everyone ("NS2 SUD is working on it"), admins (they will approve),
  queued players (`!readyq` within `UnevenReadySeconds`, 20, its own setting; pairs keep 30).
- **Both queued and ready** to be picked (they could be AFK). Late `!readyq` counts. Not being
  ready drops nobody from the pool. Leaving the pool clears ready.
- **Ready for the gap (v1.63, author 2026-12-02, relayed by the Server Administration session):**
  live 8v8 on v1.62, N4chen timed out, Pela and Jucaros134 queued with F4, neither typed
  `!readyq`, so no admin was ever asked; Yakult unlocked the teams, LZZ used `sh_setteam`. Now
  whoever joins the pool at or after `unevenSince` (the moment the gap is first seen, so the 5 s
  count) is ready when `AskQueue` reaches them (`JoinedForGap`), with their own line; leaving and
  rejoining during the gap counts too. Queued before: asked to `!readyq` or press F4 (the line
  without F4 when `F4JoinsQueue` is off); F4 is their `!readyq` as a spectator (both hook orders)
  and in the ready room, where the game's F4 does nothing. `!joinq` during a running fill skips the
  "when a place opens up" line. Readies are logged. The 20 s wait, the pick, `!okq`, bodies and the
  no-admin rules are unchanged. Not built (the author's optional ideas): keeping the fill or
  warning when the teams are unlocked, a clearer refusal while a held body takes the slot, logging
  sizes as "8v7 + 1 held".
- **v1.81b wait rule (author 2026-12-07):** "if there are people who could !joinq then wait for
  the 25 seconds always. However if all available specs are in the queue already then just show
  it earlier." `IsOutsider`: a bench human not in the pool, not Skill Requirement held, not the
  owner of a held body. The `UnevenReadySeconds` wait after `askedAt` only holds while
  `AnyOutsider()`. `TellOutsiders` asks them once when the queue is not empty (`toldOutsiders`;
  `AskBench` keeps asking every 30 s when nobody is queued or ready), heading the first time
  only. `TellAdminsWait`: `joinpool_uneven_admin_wait` once when the wait starts, and
  `joinpool_uneven_admin_soon` 5 s before the end; reset when the pool empties.
- **v1.82 search (author 2026-12-07):** "Waiting 25 seconds to find an optimal match is a good
  and reasonable price to pay for a balanced game", so the pick and `!okq` only come
  `UnevenSearchSeconds` (25) after the announcement (`Uneven.searchEndsAt`; pick 30 s after the
  leave with the 5 s detection). Early end only when `EveryoneReady()` (no outsider, pool not
  empty, every entry ready; the author's pick of "queued AND READY"), after a
  `UnevenAllReadySeconds` (2) "All specs are ready" flash ("to convey the process got sped up");
  a newcomer during the flash cancels it. `!okq` before the pick: refused with the seconds left
  (`joinpool_ok_wait`). Removed: `earlyOk` (v1.81a), `UnevenReadySeconds` (ignored in old files),
  the admins' wait/soon lines. The pick cannot `!okq` themselves (`joinpool_ok_self`); approvers
  are `ApproversFor(admins, best)`, so a pick who is the only admin is "no admin online". A round
  reset tells the pool it was cleared (`joinpool_reset`).
- **Pick:** smallest gap after joining, no `MaxDifference` (the pool may be one person), ties to
  whoever waited longest. Admins see the resulting team average difference.
- **`!okq`:** one admin, either team, `SSM.IsAdmin(client, "sud_joinpool")`, so TrustedPlayer yes
  and SudAllow no. No deny command; no answer leaves the gap open, the line repeats every
  `UnevenRepeatSeconds` (30). At `!okq` everything is recomputed: another pick, another body or
  another gap than the one shown is shown again and needs a new `!okq`.
- **v1.81a (author 2026-12-07, from the Server Administration session's report on an 8v8 `!afkq`
  place left open about 1 m 40 s on 2026-12-07 01:30 UTC; the author picked each option):**
  an `!okq` while the sides are uneven (`unevenSince` set, same short side) and nobody is shown
  is kept (`earlyOk`, `joinpool_ok_early`) and places the next pick, whoever, bodies included;
  cleared by `StopUneven` / `ClearPool`. `UnevenAutoSeconds` (20): no `!okq` that long after the
  pick was first shown (`Uneven.pickedAt`, reset when the pick changes) and `|after| <=
  MaxDifference` and no body or an `[AFK]` one (`SavedPlayers_OldestHeld` gives `afk`): placed
  with no approver (`AutoJoins`). Not changed: with no admin online an `[AFK]` body still blocks
  (only the timeout takes it). `AskBackup`: every `ShowPick` (new pick and each repeat) asks
  every unready queued player to `!readyq` as the backup (author: "so that we have a player
  ready as backup behind the primary candidate"). The pick readying again gets
  `joinpool_uneven_pick_you_still`, not "You are ready" (LZZ read that as "F4 does nothing").
  The same report's 129 -> 466 gap jump was Yakub taking the alien chair for 4 s: the game made
  him the nominated commander until N4chen sat again, so the reading followed the game's rule.
- **Held body:** the join takes it over (Saved Players' own JoinTeam wrap). "They take
  responsibility" (author), so it needs an admin. The approval names whose body and its class.
- **No admin online:** the pick joins without approval; with a held body on the short team nobody
  is asked and queued players are told why once. Teams can be locked with no admin online: the
  8v8's Lockteams has `AutoLockOnStart` on and locks every round without looking for admins
  (reported by the Server Administration session; code read in the 2.21 checkout).
- **One at a time**; the others keep ready while the team stays short. Queue empty or nobody ready:
  admins told once, the bench asked every 30 s.
- **Stops:** even, unlocked, paused or pausing, round end, pool off, Thunderdome. A pair offer
  pending when it starts is cancelled, both stay queued. No round-start wait.
- **Slots:** `CanSeatOne` also counts held bodies itself, because whether the engine counts the
  placeholder is not known. A takeover needs no free slot.
- The owner returning after the fill: spectator and `sud_swap`. `!swapq` is for a later version.
- `!joinq` / F4 at sizes with no pairing say "when a place opens up"; every pool join is logged.

### How it works

- `UpdateServer` once a second: drop pool members who left or got on a team, expire the pending
  pair, otherwise look for the best pair. Skill comes from the live entities.
- Network (`JoinPool/Shared.lua`): `SSM_JoinPoolQueue` (client ids as `,5,12,`, to everyone on
  change and every 5 s, so later connects get it) and `SSM_JoinPoolAttention` (to the pair).
  Client ids are `client:GetId()`, which is what the scoreboard's `ClientIndex` holds.
- `JoinPool/Client.lua` wraps `GUIScoreboard:UpdateTeam` on the first client update after the
  class exists, after the original has drawn the row, in a `pcall`.
- **F4:** the key runs the game's `rr` console command (`readyroom` too), whose handler is a
  private local in `NS2ConsoleCommands_Server.lua` that calls an unforced
  `JoinTeam(player, kTeamReadyRoom)` and tail-calls it (so no stack check). SSM hooks
  `Console_rr` and `Console_readyroom` and wraps `NS2Gamerules:JoinTeam`; the engine's order
  between the two handlers is unknown, so both are handled: SSM first marks the client and the
  game's move is refused; the game first is noted by the wrap (`movedToReadyRoom`) and undone
  (forced `JoinTeam` to spectator, as Spectator On Connect does). Marks and notes are only valid
  for 0.1 s (`kF4Window`), so moves from other code are never refused or undone.
- **New client files and network messages:** server and clients must run the same mod version.
  Publish before the server runs it.

### Not checked in game yet

- The scoreboard label and the flash; `!readyq` (v1.3c); the two joiners' respawn; Lockteams' own join-spam counter
  not firing on these joins.
- F4 (v1.5): which hook order the engine uses (both are handled), and that a spectator moved back
  after the game's handler ran first looks and spectates normally.

## Feature: All Talk (`AllTalk/Server.lua`; v1.4, released 2026-11-26)

Turns on Shine's all talk between rounds.

### Rules (author's picks, 2026-11-25)

- On when the game sends everyone to the ready room after a round, and at map load, only if it is
  off. Since v1.7 (author, 2026-11-30: on at round end was "a bit too soon"): a wrap of
  `NS2Gamerules:UpdateToReadyRoom`, which runs every tick and 8 s after the win (later with the
  concede scene) moves everyone and resets the round; the state leaving won/drawn is the sign.
- **Not turned off by the mod** (asked: off at round start, off only if SSM turned it on, or
  never; the author chose never), except by Auto Shuffle (v1.7, the author's request), through
  `SSM.AllTalkOff`. Otherwise an admin turns it off with `!alltalk`.
- Not on Thunderdome. `SSM_AllTalk.json` `Enabled` (true) is the off switch.

### How it works

- Shine's `basecommands` plugin, found with `Shine:IsExtensionEnabled("basecommands")`:
  `IsAllTalkEnabled("AllTalk")`, then `SetAllTalkEnabled("AllTalk", true, true)` (the third
  argument: not saved to Shine's config, so the admin's `AllTalk` there is untouched; Shine
  reloads it on a map change, hence the map-load rule) and `NotifyAllTalkState("AllTalk", true)`
  for Shine's own translated line. Same calls as `sh_alltalk`, which also fires Shine's
  `OnAllTalkStateChange` hook.
- Map load: `UpdateServer` tries once a second until the plugin is enabled, then stops; gives up
  after 60 s with a log line. No Shine: nothing happens.
- Not checked in game: Shine's line wording, and that the 8v8/6v6 Shine configs have
  `basecommands` enabled.

## Feature: Skill Requirement (`SkillRequirement/Server.lua`, `SkillRequirement/Client.lua`; v1.6, released 2026-11-27)

Off unless a server's `SSM_SkillRequirement.json` says `Enabled`. Players below `MinTier` (4) who
are not exempt stay in spectator. The per-server details (the allowed list, who is in the allow
group) live only in the server config and in `private/skill-requirement.md`, which git ignores: never
copy them into tracked files (author, 2026-11-27). Public text stays neutral; never obfuscate.

### Rules (author's picks, 2026-11-27)

- Tier = the scoreboard badge, `GetPlayerSkillTier(skill, player:GetIsRookie(), adagradSum)`,
  computed here (the game's `GetSkillTier()` caches its first answer).
- Exempt: bots, anyone `Shine:GetUserData` lists (any group), anyone with `sud_allowed`
  (`Shine:HasAccess`; SuperAdmins do NOT pass it, tested live, hence the user-list check), and
  players whose country code is on `AllowedCountries`.
- Country: ip-api.com (`fields=status,countryCode`), the same service Enhanced Scoreboard used
  (author: "do what Enhanced Scoreboard used"; OK to send IPs for this). Only for players below
  `MinTier` who are not exempt, only with a non-empty list; up to 3 tries 5 s apart; in memory for
  the map, never saved. No answer in `UnknownCountryHoldSeconds` (30): let through. Private
  addresses: let through.
- Hive skill -1 (not loaded): held, "please wait"; after `HiveSkillGiveUpSeconds` (60), "reconnect".
- Held players: every unforced `JoinTeam` out of spectator or the ready room is refused (forced
  moves go through). Restricted or never-loaded players in the ready room are forced to spectator
  (map change, shuffles). `!joinq` and F4 are refused; the spectator reminder skips them.
- Messages (author's wording): welcome in three lines once (5 s after connect), Spanish line on
  the first refusal (always in Spanish), then the tier line; welcome and Spanish remembered 12 h
  in `SSM_SkillRequirementState.json`. One refusal line a second at most. Admins get one line per
  player per map: name, `#id`, country code, tier, `sud_allow #id`. Nothing tells the player
  their country.
- Not on Thunderdome, not while the server has a password (`SSM.HasPassword`, from the pause).
- **Map-load log line** (v1.61a, suggested by the Server Administration session, author's OK 2026-11-28): `[NS2 SUD] Skill Requirement: on: tier N and up play, N countries exempt, allow group X; ...` or `off (Enabled is false in SSM_SkillRequirement.json)`. From the config only; Thunderdome and the password are checked live, not logged.
- **Quoted arguments and NS2Panel links** (v1.82a; bug report from the Server Administration
  session, 2026-12-09 00:15 UTC, 8v8: Bleu's Sud Allow button on agartha said "No player found",
  `sud_allow 807085119` from the server console worked). Shine's admin menu runs
  `sud_allow "807085119"` (`GetArgsFromRows` quotes it; a bot is its name with `\"` escaped), and
  the engine passes the quotes on: Shine strips them only for its own commands
  (`Shine.CommandUtil.AdjustArguments`), while SSM hooks `Console_sud_allow` directly. `Resolve`
  now strips one pair of surrounding quotes and unescapes `\"`, then takes `/player/<digits>` out
  of a text with no spaces (an NS2Panel link). The scoreboard menu's button never quoted, so it
  always worked.
- `sud_allow` / `sud_disallow <#id|name|Steam ID|NS2Panel link>` (console, admins): `#id` via
  `Shine.GetClientByID`, names and numbers via `Shine:GetClient`, offline by NS2 ID or
  `STEAM_0`. Creates `AllowGroup` if missing (whitelist, immunity 0, `sud_allowed` only), user
  note = name, `Shine:SaveUsers`. Never moves someone out of another group. Admin menu buttons
  "Sud Allow" / "Remove Sud Allow" (client, `Shine.AdminMenu:AddCommand`, category NS2 SUD).
- **`SSM.IsAdmin` (Commands.lua, v1.6):** admin = console or any Shine user whose group is not
  `SSM.AllowGroup`, or an explicit permission. Join Pool's `sud_joinpool` uses it. Before v1.6
  any Shine user counted, so SudAllow members (created live 2026-11-27) could run
  `sud_joinpool off` on v1.5. `sud_swap` uses `HasAccess("sud_swap")` and was never affected.

### Not checked in game yet

- The ip-api request from the server (`Shared.SendHTTPRequest`), the admin menu buttons, Shine's
  `#id` and name lookups, `SaveUsers` writing the live UserConfig.json, the welcome's line lengths.

## Feature: Player Menu (`PlayerMenu/Shared.lua`, `PlayerMenu/Server.lua`, `PlayerMenu/Client.lua`; v1.62)

Buttons in the menu the scoreboard opens on a click (the game's `GUIHoverMenu`).

### Rules (author's picks, 2026-11-29)

- **NS2Panel profile** back (Enhanced Scoreboard had it; the round-end stats still do), same URL.
- **Mutes are separate:** the game's voice and text, plus pings and requests. On every server.
- **Pings: all of them** (asked: Field Pings and "!" pings but never the commander's; the author:
  "All pings"), so the commander's too. A voice mute does not hide pings ("Separate").
- **Requests:** "mute ammo, meds, request orders etc and all commands that alert the commander
  somehow". Every voice id with "Request" in its name, so weld and alien healing too, which alert
  nobody (my pick). A voice mute no longer stops requests either (author confirmed: "Yes, separate").
- **Sud Allow by status**, for everyone who can use `sud_allow`, the TrustedPlayer group included,
  who also get the admin line about restricted players. The author first asked for admins and mods
  only and changed it on 2026-11-30 ("better more players can access this to moderate"); the
  `NoAllowGroups` setting built for that was removed before release. Only where the requirement is `Enabled` (the 8v8), shown while the server has
  a password too, not on Thunderdome.

### How it works

- **Menu:** a wrap of `GUIScoreboard:SendKeyEvent` adds the buttons when the menu goes from hidden
  to visible in that call and has the Steam profile button (Lifeform Picker and the round-end stats
  share the same `GUIHoverMenu`), then `Show()` again to place it for its new size. Colors come from
  the Steam profile button. VoteRandom adds its button the same way. `Shimizu Scoreboard` has its
  own menu and "Mute Calls"; not tried together.
- **Kept until unmuted** (v1.82a; a player asked, relayed by the author 2026-12-07: "remember
  player mutes of any kind and thus leave them on forever until further notice"). Ours: end time
  100 years away (`kMuteSeconds`); active entries from the 6-hour days are extended on load. The
  game's voice and text mutes: `Chat.lua` keeps them in file locals (`mutedTime` 6 h,
  `mutedVoiceClients` / `mutedTextClients` `[steamId] = { isMuted, targetTime }`,
  `SaveMutedPlayers`), saved to `MutedPlayers.json`. `KeepGameMutes` finds them as upvalues of
  `ChatUI_SetClientMuted` / `ChatUI_SetSteamIdTextMuted` / `ChatUI_GetVoiceChannelForClient`
  (through wrappers, 4 deep), sets `mutedTime` to 100 years and extends loaded mutes still on,
  then saves; at `LoadComplete` (the game's own hook loads the file first) and on the first
  `UpdateClient`. No `debug` or no `mutedTime`: logged once, the game's 6 h stay. Since the end
  times are in the game's own file, the mutes also hold on servers without SSM. Not seen in game:
  that the client has `debug.setupvalue` (Shine relies on it).
- **Mutes file:** `config://SSM_Mutes.json` on the client, until unmuted per Steam ID. The game's
  `MutedPlayers.json` is rewritten whole by the game.
- **Pings:** the team's slot does not say whose ping it is. `PlayingTeam:SetCommanderPing` is wrapped
  and the team gets `SSM_TeamPing` (voice menu: that player; otherwise the commander). The client
  wraps `TeamInfo:GetPingTime` / `GetPingPosition`, which the screen, minimap and sound all read
  (Blast to the Past's too), and keeps the last unmuted ping. With mutes set, a ping waits up to
  0.5 s for its message. Blast to the Past's own pings: it has to ask `SSM_GetPingsMuted`.
- **Requests:** the alert and its sound go one listener at a time through
  `NS2Gamerules:GetCanPlayerHearPlayer`. `CreateVoiceMessage` (global) is wrapped to know whose
  request is being sent; during it, the answer follows the request mutes (sent by the client as
  `SSM_RequestMute`, up to 64) and the listener's voice mute is lifted for the question, so gags and
  other rules still count. Installed at the tenth `UpdateServer`, so Shine's `ActivePre` hook on the
  same method (which answers first under all talk) is inside it. The shout is a `SoundEffect` entity
  on the player, which everyone near gets: the client skips it by sound name and parent.
- **Status:** `SSM_AllowStatus` from `SkillRequirement/Server.lua`, on change and every 5 s; the
  client drops it after 15 s.

### Not checked in game yet

- The menu's look and its edge placement with the extra rows; the wrapped `SoundEffect` methods
  being the ones the engine calls; the commander's alert and sound; the order `SSM_TeamPing` and
  the `TeamInfo` update arrive in; the tenth update coming after Shine's hooks.

## Feature: Auto Shuffle (`AutoShuffle/Server.lua`; v1.7)

Before a round, once both teams have a commander: 10 s counter, shuffle as if a vote had passed, all
talk off.

### Rules (author's request and agreed picks, 2026-11-30)

- Off by default (`Enabled` in `SSM_AutoShuffle.json`, `Seconds` 10), meant for the 8v8 only. Not on
  Thunderdome, not with a password.
- Human commanders only. One leaving cancels with a line; it starts over when both are seated.
- **Even and steady (v1.8, author 2026-12-05):** "only do that if the number of players is even",
  "once theres a stable even number of players", and "if the countdown is going, and the number of
  players is unstable, it resets". Agreed picks: counted are humans on Marines, Aliens and the ready
  room (who Shine's shuffle places; not spectators, not bots), and steady means unchanged for
  `kSteadySeconds` (5). Tracked every check in the pregame (`countSeen`, `countSince`), so a count
  already steady starts the counter at once when the second chair is taken. Odd with both chairs
  taken: `autoshuffle_wait_even` once per wait (said again after a chair is left and retaken). Any
  change while the counter runs (`countAtStart`): `autoshuffle_unsteady`, and no wait line after
  it; restarts once even and steady 5 s. One leaving and one joining between two checks is not seen.
- **At least 12 (v1.81, author 2026-12-06):** "only activate it if it would shuffle at least 12 players. Otherwise check every X seconds. Say every 10". `MinPlayers` (12) in `SSM_AutoShuffle.json`, the same count as the even rule (commanders included, so a 6v6 is enough; my reading), 0 = off. Below it with both chairs taken: `autoshuffle_wait_min` once per wait (said again after a chair is left and retaken, or after a canceled counter), and the number is only looked at every `RecheckSeconds` (10); the steady 5 s are still timed every check, so 12 steady players start the counter at the next look.
- Below the shuffle vote's own `MinPlayers` (Shine's count): nothing. Shine's "teams are close"
  check is skipped: shuffled every time, also when shuffled before the chairs were taken.
- Shuffled (or queued) by a vote or admin during the counter: no second shuffle, all talk off.
- The round's countdown first: dropped quietly. `!noshuffle` (admins): none this round, all talk stays; since v1.81 (author 2026-12-06, "suppose people hop in the chair and we wanted to disable auto shuffle") any time in the pregame until the shuffle, waits included, not only during the counter. After the shuffle, during a round or on the end screen it answers `autoshuffle_none`. No shuffle at all (an uneven count that never settles, `!noshuffle`, a countdown first): all talk stays on into the round; left to admins (author, 2026-12-06, "admins can handle it as we did before").
- Once per round: cleared when a round is won or drawn (not by a reset: the replay keeps its teams) or
  the server has no humans.
- `AutoShuffleAtRoundStart` on (a passed vote would only toggle it): shuffles as `sh_enablerandom`.
- **A commander backing out (v1.7b, author 2026-12-04, "akin to one of the comms backing out of the
  decision"):** after the shuffle (ours, or a vote/admin one during the counter) and before the round
  starts, a team without a human commander for 3 s (`kStepOutSeconds`; chair, team or server left)
  turns all talk on (`SSM.AllTalkOn`) and lifts Lockteams v2's lock if it is on. **The teams stay as
  they are** (the author: "it's just the teams would be unlocked and alltalk would be on to help
  coordinate"). Both chairs taken again: all talk off and the lock back on, each only if the mod
  changed it (`talkByUs`/`lockByUs`), no second shuffle. Repeats each time. Watched only once both
  chairs have been taken since the shuffle (`armed`), so a shuffle that moved a commander, or Shine's
  `IgnoreCommanders` off, does not set it off at once. The round starting leaves things as they are
  and stops the watch (so an admin force start while a commander is out keeps all talk on: left
  as is, the author 2026-12-04, "I think it has NEVER happened"; tournamentmode stops its countdown
  on an empty chair, so only `sh_forceroundstart` gets there); a reset and replayed round is not watched. One line to everyone naming only
  what changed (six texts); nothing changed: no line, logged. The lock is lifted and put back
  quietly with `SSM.TeamLock_Unlock(true)` / `TeamLock_Lock(true)` (v1.9; before, on Lockteams V2's
  `TeamLock` flag by hand), so only our line is said.

### How it works

- `Shine:IsExtensionEnabled` for `voterandom`, then `voterandomv2`. `Vote:Reset()` then
  `ApplyRandomSettings()`, what its vote's success runs; it follows `VotePassActions.PreGame`
  (`NEXT_ROUND` would only queue it). `LastShuffleTime` / `ShuffleOnNextRound` tell of other shuffles.
- Checked 4 times a second. Nothing holds the round: vanilla starts its countdown 3 s after both
  chairs are taken, so the server needs `tournamentmode` (or `pregame`) waiting longer.

### To check on the 8v8 before switching it on (read only, Server Administration session)

- `tournamentmode` on and its `CountdownTime`; `voterandom`'s `IgnoreCommanders` (off would move the
  commanders out of their chairs), `AutoShuffleAtRoundStart`, `VotePassActions.PreGame`,
  `MinPlayers`; `AllTalkPreGame`, `AllTalkLocal` and the game's `pregamealltalk`.
- In game: the lines, the shuffle with both commanders staying seated, all talk going off.

## Open threads (remind the author)

- **v1.8 released 2026-12-06** (Workshop 05:41 UTC, tag `v1.8` on `f6b6d4c`), not yet tried in game: `!afkq` (see Saved Players), and Auto Shuffle waiting for an even, steady number of players (see Auto Shuffle; only the 8v8 has Auto Shuffle on). To see in game: the hand-over to the ready room (lifeform shown, spawn spot, the client's team), the `[AFK]` row, coming back with `!afkq` on locked teams, a takeover, the uneven fill picking it up.
- **v1.91 released 2026-12-18** (author confirmed the Workshop publish; tag `v1.91` on `b47c141`; built on `feat/v1.91`, the author's request through the
  Server Administration session), not yet seen in game: the game's team colors (blue `#4DB1FF`, yellow `#FFCA3A`, as in
  build 346's server browser) for the skill tooltip, Commander Match names and the `!okq` heading's
  averages line. Description: one word pair changed (teal/orange to blue/yellow), same length. To
  see in game: the names' spacing in chat, the heading line's parts lining up.
- **v1.9 released 2026-12-17** (author confirmed the Workshop publish; tag `v1.9` on `53197f5`; built 2026-12-16 on `feat/v1.9`, the author's request), not yet seen in game: Team Lock
  (Lockteams V2 moved in), the SUD Queue off and emptied while the teams are unlocked,
  `sud_joinpool` removed (see Team Lock). Description at 7,986 characters counted with CRLF (14
  left); the Tik credit line "The team lock is based on Tik's [Shine] Lock Teams." approved by the author 2026-12-16. After publishing: Lockteams V2 off the 8v8
  (and the 6v6 if it runs it), and a look at the 6v6's `SSM_TeamLock.json`.
- **v1.83 published 2026-12-11, broken; v1.83a released 2026-12-11** (author confirmed both Workshop publishes; tags `v1.83` on `53df9b8`, `v1.83a` on `1498978`; 2026-12-11,
  the author's request): the skill badge tooltip in team colors, own side only during a round
  (see Skill tooltip). v1.83 on the 8v8 since the 17:17 UTC restart: all white, an error every
  frame (the tier name lookup, fixed in v1.83a). **v1.83a seen working in game** (author,
  2026-12-11, on the 8v8, version 1797009774). Getting a publish onto the 8v8: a service
  restart or a console `sh_changelevel` fetches the new Workshop version (v1.83a came in with
  `sh_changelevel ns2_tram` at 17:23 UTC, no restart); the automatic idle-cycle map changes did
  not (14:52-16:53 UTC kept the pre-v1.83 copy), per the Server Administration session. Description at
  7,800 characters, 200 left. To see in game: the colored lines sitting on the white ones, the
  teal and orange on the black, pregame against a round, a last commander.
- **v1.82a released 2026-12-11** (author confirmed the Workshop publish; tag `v1.82a` on `74a4738`), not yet seen in game (2026-12-07, a player's request relayed by the
  author): every mute kept until unmuted, the game's voice and text included (see Player Menu).
  To see in game: mute voice and text, reconnect after 6 h, still muted; `MutedPlayers.json`
  end times 100 years out. Also the Sud Allow / Remove Sud Allow admin menu buttons, broken
  since v1.6 (quoted argument), fixed on `fix/sud-allow-quotes` (see Skill Requirement). Also no
  free infantry portal from a kept marine body (`fix/free-ip`, see Saved Players); to see in
  game: a marine disconnect on a full 8v8, Marines still with one IP.
- **v1.82 released 2026-12-07** (author confirmed the Workshop publish; tag `v1.82` on `93fb28b`, from `feat/v1.82`), not yet seen in game (author's requests 2026-12-07 after
  the Tram test): `!afkq` and F4 on a team to spectator with a held body, pairs at 1v1 to 7v7, the
  25 s search with the status line and the "All specs are ready" early end, `!okq` only after
  it, no self-approval, green headings and the admins' elo line, colored Ready / Unready, the
  reset notice. Server files: the 8v8's `SSM_JoinPool.json` has `TeamSizes` `[1, 2, 3, 4, 5, 6, 7]` since
  2026-12-07 23:11 UTC (Server Administration session, at the author's request; backup
  `SSM_JoinPool.json.bak-<ts>-teamsizes`; v1.82 files confirmed, no SSM load errors); its unused
  `UnevenReadySeconds` is ignored.
  To see in game: the status line's place with the spectator and commander top bars, the
  heading's font, F4 on a team (stack check), the flash.
- **v1.81b released 2026-12-07** (author confirmed the Workshop publish; tag `v1.81b` on `3e686e4`, from `fix/takeover-view-ui`), not yet seen in game, from the Server Administration session's notes on Bleu's 8v8 test (04:00-04:11 UTC): a takeover from spectator clears the spectator view (see Saved Players); SUD Queue action requests green in chat and as an on-screen magenta heading; `SUD Queue - Ready` / `- Unready` on the scoreboard while asked to ready. The uneven fill also asks players outside the queue to join it at once, waits the 20 s only while one of them could still join, and tells admins when the pick comes (author's A/B/C case: A, the best match, a spectator not yet queued). To see with real players (the author tests it live, not on Launch Pad): a spectator following a teammate who takes over a held body, the view and controls; the heading's size and place; the green lines; the scoreboard label.
- **v1.81a released 2026-12-07** (author confirmed the Workshop publish; tag `v1.81a` on `bfede75`), not yet tried in game: AFK off in passworded and Thunderdome games (see AFK off) and Spectator On Connect off with a password. Also (2026-12-07, branch `fix/okq-timeout`) the SUD Queue fill: an early `!okq` is kept, the pick joins on their own after 20 s within 95 (not into `[D/C]` bodies), unready queued players are asked to be the backup, and the pick readying again is told they are the pick (see Uneven fill). To see in game: an `!afkq` place filled by the timeout, an early `!okq`, the backup line. New config file `SSM_AfkOff.json`. To see in game: a passworded game left idle past afkkick's warn time, paused and not, and a player joining it landing in the ready room.
- **v1.81 released 2026-12-06** (author confirmed the Workshop publish; tag `v1.81` on `926faf9`, built on `fix/queue-messages` and merged into `main`), not yet tried in game: SUD Queue messages and the 3 s grace, Skill Requirement log lines, the full `!mycomm` / `!comm` console list, the ready labels (the author removes them from Improved Tooltips), Auto Shuffle needing 12 players, `!noshuffle` any time before the shuffle, the shorter description. Changes image: `docs/SSM-changes-v1.81.png` (untracked). The queue part came from a review of the 8v8 logs since the SUD Queue began (notes in git-ignored `private/analysis/`). Rule from the author: whoever presses F4 or queues after a place opened is clearly ready; whoever queued before must show they are attentive. Pair offers still need `!readyq` from both (0 of 16 placed in the logs); F4 as the answer to a pair offer, and counting a player who queued just before the offer as ready, are open ideas, not agreed.
- **v1.7b released 2026-12-05** (Workshop 19:53 UTC, change note "1.7b", tag `v1.7b` on `dac2ca8`; includes the held-body release and the 95 default below), not yet tried in game: a commander leaving the chair after Auto Shuffle turns all talk on and unlocks Lockteams, both back on when both chairs are taken again (see Auto Shuffle). Needs Auto Shuffle on, so only the 8v8 for now. To see in game: the 3 s, the lines, Shine's all talk lines, Lockteams' lock flag being enough to block joins again.
- **Held bodies let go after 2 minutes with nobody on the server, released in v1.7b 2026-12-05**, not yet tried in game: after the 8v8 ran about 21 h on two held bodies (see Saved Players). Same day the author asked the Server Administration session to raise the 8v8's `MaxDifference` to 95 in `SSM_JoinPool.json` (a server setting, no code change); done 2026-12-05 19:38 UTC (backup `SSM_JoinPool.json.bak-20261205T193846Z`), and the 6v6 at 19:41 UTC (backup `.bak-20261205T194159Z`), both at the author's request. The code default is now 95 too (author picked it so the description could say "defaults to 95"); the description says 95, the default, each server can set its own.
- **v1.7a released 2026-12-04** (Workshop 03:34 UTC, change note "V 1.7a handling for off the chair comms", tag `v1.7a`), not yet tried in game: the SUD Queue's commander and over-limit fixes (see Join Pool). Reported by the Server Administration session from the 8v8's 4 Dec tram round; the author picked fixes 1 and 2, not the joiner skill cap.
- **v1.7 published and tagged 2026-12-03** (`9f11d2e`, merged into `main`; Workshop updated 05:43 UTC, change note "V 1.7"): Auto Shuffle, and all talk going on at the move to the ready room. **Auto Shuffle on on the 8v8 since 2026-12-03 05:58 UTC** (Server Administration session, with the author's OK there: `SSM_AutoShuffle.json` `{"Enabled":true,"Seconds":10}`, map reloaded, log line "auto shuffle: on"). The 8v8's values then: Shine tournamentmode on (CountdownTime 15, EveryoneReady false, ForceTeams true), pregame plugin off; voterandom on (IgnoreCommanders true, AutoShuffleAtRoundStart false, MinPlayers Shine's default, PreGame policy INSTANT, enforcement NONE); all talk forced on at service start. Tournamentmode only counts down once both commanders `!ready`, and its 15 s countdown keeps the state in pregame, so commanders readying within the 10 s get the shuffle during that countdown; ForceTeams only puts reconnecting players back on the team they last joined (after the shuffle). The author expected the countdown on the 8v8 on 2026-12-02 while it still ran v1.63. To see in game: the lines, both commanders staying seated, all talk off after the shuffle and on at the ready room move.
- **v1.63 published and tagged 2026-12-02** (`83582c1`, merged into `main`; Workshop updated 05:26 UTC, change note "v 1.63", Steam's copy identical to `output/`; first built as v1.62a): ready for the gap (see Uneven fill). Asked by the author through the Server Administration session after a live 8v7. To see in game: an F4 joiner during a gap picked without `!readyq`, F4 readying a player queued before, a held-body takeover, no admin online.
- **v1.62 published and tagged 2026-11-30** (`9fa45bf`, merged into `main`; Workshop updated 04:46 UTC, change note "V 1.62", Steam's copy identical to `output/`; includes v1.61a): the Player Menu. Blast to the Past v3.02 has its side for Mute pings (its session, 2026-11-29; built, not published, not checked from here). To test: both mods and a second player, since bots and oneself cannot be muted.

- **v1.61a released inside v1.62** (never published alone; it includes `fix/skill-log`, which was to be v1.6a): the uneven fill, and one server-log line at map load saying whether the Skill Requirement is on. To see in game: a 7v8 filled with `!okq`, a takeover of a [D/C] body through it (the riskiest part), a full server, the line lengths, and `!readyq` / `!okq` next to tournamentmode.
- **v1.6 published and tagged 2026-11-27** (merged into `main`; Workshop updated 13:20 by the page clock): the Skill Requirement and `SSM.IsAdmin`. The description section is the author's three bullets (no ip-api line, the author's choice; the README still explains the lookup). **On on the 8v8 since 2026-11-27 21:29 UTC** (Server Administration session, author's OK; only `Enabled` and `AllowedCountries` changed, backup `SSM_SkillRequirement.json.bak-20261127T212932Z`); the 6v6 is off. It logs no line at map load, unlike the pause and All Talk. To see in game: the ip-api answer, the admin menu buttons, `#id` and name lookups, `SaveUsers` on the live file, the welcome's line lengths, the "¿" in the chat font.
- **v1.4 published and tagged 2026-11-26** (merged into `main`; the Workshop description has the
  All talk section): All Talk on at round end and map load. To see in game: Shine's line, that it
  comes back on after a map change, and that the 8v8 and 6v6 Shine configs have `basecommands`
  enabled.
- **v1.3c published and tagged 2026-11-22** (`cd2cd59`, merged into `main`; Workshop updated
  5 min after the commit with the new description line; Launch Pad again only rewrote
  `mod.settings` line endings): Join Pool's `!readyq`; Saved Players keeps only living players
  and lets go of a held body that dies; held bodies have a `[D/C]` scoreboard entry. To see in
  game: `!readyq` on the 8v8 with tournamentmode, the `[D/C]` row, a takeover leaving one row,
  and a disconnect while dead (not kept, pres back on rejoin).
- **v1.3b published and tagged 2026-11-21** (`0991f31`, merged into `main`; Workshop updated
  21:24 UTC with the new description lines): on Thunderdome, Spectator On Connect moves nobody,
  Commander Match and Join Pool are off by default; Join Pool's `!ready` passes through unless the
  player has a pair waiting. Still to check in a real 6v6 Thunderdome match: matchmade players are
  placed on teams, and Shine tournamentmode's ready-up holds the round (enabled on the 6v6 by the
  Server Administration session after the NSL Mod was removed).
- **6v6 launcher patch:** `tdautomat.sh` forces the local `ShouldMove` in Spectator On Connect to
  false by name (an `sh_luarun` workaround from before 1.3b). Keep that local's name until the
  Server Administration session removes the patch (after a real match on 1.3b, with the author's
  OK).
- **v1.3a published and tagged 2026-11-21** (`aa0a124`, merged into `main`): the round-start wait,
  `OfferDelaySeconds` 30. Launch Pad's publish only rewrote `mod.settings` line endings (CRLF), no
  content change.
- **v1.3 (Join Pool) published and tagged 2026-11-21** (`19b0be7`, merged into `main`). The
  description says it is still being tested. The author retests it on the live 8v8. Still to check
  in game: the scoreboard label, the flash, the joiners' respawn, Lockteams' join-spam counter,
  and tournamentmode's `!ready`. Inert on the 6v6 unless it runs Lockteams.

- **v1.2b published and tagged 2026-11-21** (`ea109c6`, merged into `main`): the pause
  (Thunderdome and passworded games) and saved players (every server), with `sud_swap` (one
  target always on the bench) and the GitHub issue #1 fixes. First release with client files;
  description with the Dragon credit line approved by the author. An earlier v1.2 upload
  (Workshop, 2026-11-20 23:30 UTC, LZZ tested it on the 8v8) has no tag.
- **Issue #1 still open:** close it once a swap in game shows no script error and no "(2)". Still
  to check in game: the 21-person cap with a placeholder, Thunderdome auto-concede, NS2+ stats,
  commander bodies.

- **v1.1b published and tagged 2026-11-20** (`7927ba4`, `main`; the author: "this will all be
  1.1b", no separate 1.1a): Commander Match no longer posts at round start (forced re-logins
  ignored, pregame states only), and admins can ignore players by NS2 ID. That publish also
  carried the 1.1 description to the Workshop page.
- **v1.1 published and tagged 2026-11-19** (`0ad93c0`): Spectator On Connect, Commander Match,
  `!help`, `!lang`.
- Add the NS2 IDs to ignore to `SSM_CommMatch.json` on the live server.
- Spanish and Portuguese texts in `Strings.lua` not reviewed by a native speaker yet.
- AutoSpecKick off on the live server (the author's call).
- Commander Match should use the shared chat router if it ever gets commands.

Parked or dropped (2026-11-16):

- **Round credit - parked, not short term** (the author: "we don't play that many in a row").
  Idea: spectating a round takes 3 off the count instead of resetting to 0; the first 10 to
  connect in a fresh session start at -1 (seeders). Open questions if it returns: -3 from the
  current count or reset-then-3; who counts as sitting out; subs as -3; whether -3 stacks;
  minutes as a session total.
- **Extra badge - dropped.** (It was a Shine badge-config change, not a mod: badges without a
  column land in column 5.)
- **Player filter - shelved (2026-11-26).** The author's goal: only let play people who listen to
  calls, keeping out low-tier first-timers ("turbo green rookies"). Findings: the server has each
  player's Hive data shortly after connect (rookie flag = level < 10, level, skill, tier via
  `GetPlayerSkillTier`, adagrad; -1 until loaded); SSM could keep its own first-seen list of
  Steam IDs from the day it starts. Country: by IP needs a third-party GeoIP service (sends IPs
  out) or a bundled database; the Steam profile country needs `steam_web_api_key`, public
  profiles only, often empty; ping (Shine pingtracker) is a better region proxy. NS2 Panel has
  no API (HTML only, scraping needs the owner's OK) and its skill is Hive's anyway. "Listens to
  calls" can't be measured; options were a rookie/level/skill gate (stay spectator, chat line),
  first-visit probation for N rounds, an admin vouch list, or a mix. No vanilla veterans-only
  browser tag. UWE rules on restricting rookies not checked; raise with Ghoul (whitelisted mod).

## Planned (author's ideas, not built yet)

- **Join Pool: F4, uneven fills, `!swapq` (agreed 2026-11-26, planned v1.5 then v1.6; v1.6 became the Skill Requirement on 2026-11-27, so the rest goes in a later version).**
  Player-facing flowchart: Artifact "SUD Queue" (https://claude.ai/artifact/JaALukeggEjKynU6UheHNk).
  Everything only while Lockteams is locked; unlocked = anyone can join ("all bets are off").
  - **F4 (v1.5, built on `feat/f4-queue`):** a spectator's own F4 (`rr`) while the pool runs = `!joinq`; stays spectator;
    already queued: told `!exitq` leaves. Other moves to the ready room untouched. No
    `readyroomqueue` on the servers (Join Pool replaces it). `F4JoinsQueue` (true).
  - **Commander crash (v1.5, built on `feat/f4-queue`):** in public games (no pause) a disconnecting commander is not kept,
    so the chair/hive frees at once; they lose what they had (author: "absolutely"). Where the
    pause runs (Thunderdome, passworded) kept as now - assumed, confirm.
  - **Uneven fill (built, v1.61a; the section under Join Pool is what was built, this is the older plan):** teams short in people (held [D/C] = missing) for `UnevenDelaySeconds`
    (5), any sizes, one at a time. Queue empty: bench told "press F4 or type !joinq" (always say
    F4). Else everyone queued gets `UnevenReadySeconds` (20) to `!readyq`, together; late
    queuers asked too. Nobody: admins told, bench reminded. Else pick = smallest elo gap after
    joining (no 75 limit; held body's owner out of the average); others told they stay queued.
    Admin online: admins get "Teams are 6v5. 2 players in SUD Queue. Pepito is the closest ready
    elo match and would take over [D/C] Juan's Fade. Team elo gap after joining: +60 Aliens. Type
    !okq to fill Aliens." `!okq` (Shine admins, as `sud_joinpool`) re-checks, next-best if the
    pick is gone. No admin online: the pick joins on their own. Join = lock lifted, normal join;
    Saved Players' takeover hands over a held body (admins accept that with `!okq`). Offer ends
    on even teams, unlock, round end, pick leaving.
  - **`!swapq` (v1.6):** the player the joiner replaced (body owner, else the most recent to
    leave that team) types it from the bench: swap when the joiner next dies (default) or at once
    (`SwapBackImmediately`, false; `SwapPeople`). The joiner goes back into the pool (no order:
    the pick is by elo). Joiner already gone and team short: straight back in.
- Reminder messages so players learn the commands (now there is `!help` to point them to).

## Feature: Team Lock (`TeamLock/Server.lua`; v1.9)

Tik's [Shine] Lock Teams, re-uploaded with fixes by the author as [Shine] Lockteams V2 (Workshop
3730361484, repo `Shine-Lockteams`, live version 2.21 on `release/2.21`), moved into SSM on
2026-12-16 at the author's request so the lock and the SUD Queue are one switch. The author
approved my six answers: unlock empties the queue, relock starts empty; `sud_joinpool` removed;
`!lock` / `!unlock` and `sud_lock` / `sud_unlock` for `SSM.IsAdmin(client, "sud_lock")` (TrustedPlayer
yes, SudAllow no); V2's settings carried over in `SSM_TeamLock.json`, auto-lock on; V2 taken off
the servers once v1.9 is live (Server Administration session, the author's OK there); a credit
line for Tik in the description, "The team lock is based on Tik's [Shine] Lock Teams." (approved
2026-12-16).

- **Kept from V2 2.21:** refuses unforced joins to team 1/2 while locked (the `force` and Shine's
  `shineForce` arguments of `NS2Gamerules:JoinTeam` both count as forced; Shine's hook passes the
  same pair), `JoinSpamAttempts` (5) refusals within `JoinSpamWindow` (5) s move a non-spectator to
  spectator with the game's unforced join, lock at `Started` (`AutoLockOnStart`, optionally only
  with an admin online), unlock at `EndGame`, a round reset keeps the lock and says so
  (`ResetReminder`; V2's `ResetLockMsg`), tries forgotten on unlock and disconnect.
- **Changed:** SSM's voice (`[NS2 SUD]`; lines to everyone English, private ones per `!lang`);
  the refusal line points to `!joinq` / F4 when `SSM.JoinPool_TakesPlayer` says the queue would
  take them; bots let through (V2 refused them); off on Thunderdome unless `EnabledOnThunderdome`
  (V2 had no rule; matches the SUD Queue, my pick, not asked); "admin online" is `SSM.IsAdmin`
  (V2 used one `AdminGroup` name); V2's `ChatName`, `ChatMsg`, `JoinSpamSpectatorMsg` became texts.
- **Stands down while Lockteams V2 is loaded and enabled** (my choice, so publishing v1.9 before
  the plugin is taken off changes nothing): no own refusal, auto lock or reset line;
  `TeamLock_State` reads V2's `TeamLock`; quiet lock/unlock and `WithLifted` set V2's flag (unlock
  clears its `JoinAttempts`, as Auto Shuffle did); `sud_lock` / `sud_unlock` call its
  `LockTeams` / `UnlockTeams`; the chat words do nothing (V2's own Shine commands answer); `EndGame`
  leaves V2 to unlock itself.
- **API:** `SSM.TeamLock_State()` ("missing" / "open" / "locked"), `TeamLock_Lock(quiet)`,
  `TeamLock_Unlock(quiet)` (true when changed), `TeamLock_WithLifted(fn)` (pcall's results). Users:
  the SUD Queue, Auto Shuffle (a commander leaving after the shuffle unlocks quietly and relocks).
- Loaded last in `SSM/Server.lua`, so its `JoinTeam` wrap is the outermost and refuses before the
  other features' wraps run (Saved Players' takeover, the Skill Requirement).
- Not checked in game: everything; in particular the engine's join paths all going through
  `NS2Gamerules:JoinTeam`, Shine's shuffles passing `shineForce`, and the 6v6 (which did not run V2,
  as far as known) starting to lock its rounds with the defaults.

## Feature: AFK off (`AfkOff/Server.lua`; v1.81a)

The author, 2026-12-06: "in passworded games disable AFK kicking and moving to spectator and what not, particularly if its paused", then "passworded games can be paused anyways"; asked about Thunderdome, picked "always" (not only while paused). On while `SSM.HasPassword()` or Thunderdome; `Enabled` (true) in `SSM_AfkOff.json`.

- Shine's `afkkick` decides warnings, `WarnActions` moves (spectate, ready room), the AFK kick, `KickOnConnect` and the AFK tag from `LastMove` / `AFKAmount`. Once a second (real clock, `Shared.GetTime(true)`, so it runs while paused) every non-virtual client gets `afkKick:ResetAFKTime(client, "NS2 SUD: passworded or Thunderdome game")`, as Join Pool's `ShieldFromAFKKick` does. `IsAFKFor` (voterandom's AFK filter, `ForceEvenTeams_GetPlayers`) then says no as well.
- Why the pause mattered: afkkick keeps `local SharedTime = Shared.GetTime` from its load, and the pause blocks moves, so paused players can pile up idle time; which clock it captured depends on load order (not checked).
- Vanilla `auto_kick_afk_time`: afkkick replaces `AFKMixin` when enabled; without afkkick nothing here applies. NSL nils those config settings instead (`serversettings/server.lua`), not copied: `Server.SetConfigSetting` may write the server's file.
- One log line when it turns on or off. Not checked in game: the plugin's own state after a reset (`HasMoved` true), the AFK tag clearing.

## Feature: Ready labels (`TournamentReady/Client.lua`, `ui/ssm_ready_icons.dds`; v1.81)

Moved from Bleu's Improved Tooltips 1.21 (`ImprovedTooltips_TournamentReady.lua`) on 2026-12-06 at the author's request, so the UI mod can drop it ahead of the build 345 beta; the author takes it out of Improved Tooltips. Same behavior and layout rules (see the file's header). Differences: the scoreboard wrap goes in on the first `UpdateClient` after `GUIScoreboard` exists (as Join Pool's label) instead of a file hook; the config constants are locals; the icons are cells 5 and 6 of `bleu_tooltip_icons.dds` cut into their own sheet (`crop_dds.pl` in the session scratchpad: level 0 copied, mips rebuilt with a 2x2 box filter); it stands down while `ImprovedTooltips.kShowTournamentReadyLabels` is true, so players with an older Improved Tooltips see one set. Labels stay English, like the Improved Tooltips ones. Adds a client file and a texture: the mod already has client files since v1.2 (see Whitelisting).

## Feature: Skill tooltip (`SkillTooltip/Client.lua`; v1.83)

The tooltip on a scoreboard skill badge in team colors, and fewer lines during a round. The author
asked on 2026-12-11 after the Server Administration session found it is the game's own
(`GetSkillIconTooltip`, a file local of `GUIScoreboard.lua`, white text on `GUIHoverTooltip`'s
black). Planned with a mockup in the game's font (`docs/Skill-tooltip-colors-mockup.png`, untracked;
script `skilltip.ps1` in the session scratchpad).

### Rules (author's picks, 2026-12-11)

- **Colors:** Marine lines `kMarineTeamColor` (#4DB1FF), Alien lines `kAlienTeamColor` (#FFCA3A),
  field and commander alike, from v1.91 (author 2026-12-18: the colors build 346's server browser
  gives player names; converted from the 0xRRGGBB numbers with plain maths, no bit library). v1.83
  had `kMarineTeamColorFloat` (#4DDBFF, "akin to teal") and `kAlienFontColor` (#E69F37,
  "orangish"), picked from every Marine and Alien color in the game's code. Tier, Com Tier and Com
  Skill white. `kMarineTeamColor` is also the tooltip's border.
- **"Skill":** white when it is the average (player on neither team), the side's color on a team:
  `Scoreboard.lua` fills `Skill` with `marineSkill` / `alienSkill` for team 1 / 2.
- **Pregame: every line** ("players are subject to switch sides so it's better to keep all the
  info"), as the game's `showAll`. Off a team: every line at any time (the game's rule; not asked).
- **During a round on a team: own side only**, no "Skill" (it repeats the side's number: "This
  removes duplicity") and no "Com Skill" (the average: "I also dont see a reason to show the
  averaged skill"). Com Tier kept (my reading; it comes from the average commander skill, the
  author was told). The commander part shows as in the game: in the chair now or the last seen in
  that team's chair this round (`Scoreboard.lua` keeps it per client, cleared when the next
  round's countdown starts, only for the own team or while spectating; always in pregame).
- Bots (`tooltipPlayer` nil): the game's text.

### How it works

- `FindUpvalue` (copied from the Player Menu) finds `GetSkillIconTooltip` from
  `GUIScoreboard.UpdateTeam_BackgroundColor` through wrappers, 4 deep, and `debug.setupvalue`
  replaces it with `SkillTooltip`, which builds the lines (its own copy of the game's builder with
  the rules above, pregame from the game's own `isPreGame` upvalue) and remembers them. Its error:
  logged, the game's builder answers.
- `GUIHoverTooltip:SetText` is wrapped (`Class_ReplaceMethod`). Given the remembered text, the
  tooltip's own text item keeps the white lines, and two text items added to its background hold
  the Marine and the Alien lines, in the tooltip's font, scale and position. Each layer is the
  whole text with the other colors' lines empty, so the game's own line spacing lines them up and
  the box is sized from the whole text as before. Another text hides the two items; a text the
  tooltip wrapped (`GetText()` differs) stays white.
- Installed on the first `UpdateClient` with both classes. No `debug` library, or the function not
  found: one console line, nothing changed.
- **v1.83a: the tier name lookup.** On the 8v8 (2026-12-11, after the 17:17 UTC restart that
  brought v1.83) every skill tooltip stayed white and the client console printed
  `lua/SSM/SkillTooltip/Client.lua:98: attempt to call global 'ResolveLocalizedString'` every
  frame: in the game it is a file local of `GUIScoreboard.lua` (with a cache), not a global, so
  the builder failed on the Com Tier line and the game's text was shown. The test had defined it
  as a global. Now `resolveString` is the builder's own `ResolveLocalizedString` upvalue, taken at
  install, else `Locale.ResolveString`; errors are logged once each (`LogOnce`). The test keeps it
  a file local of the stand-in scoreboard, as in the game.
- Not seen in game: the layers lining up exactly, the colors on the tooltip, other scoreboard
  mods (Shimizu Scoreboard, Enhanced Scoreboard) replacing the builder or the tooltip.

## Testing

- `luac -p` every file (Lua 5.4 at `C:\Users\maost\AppData\Local\Programs\Lua\bin\`; NS2 runs
  LuaJIT/5.1, so this proves parsing only).
- `lua test/matchesinarow.lua` from the repo root runs the real server file against stubbed
  globals: counting rules, void and reset rounds, saving and loading, expiry, the long-round
  restart, top-5 limits and the commands, plus `!lang` (saving, reload, br, unknown, back to
  English, Spanish answers) and `!help`.
- `lua test/spectatoronconnect.lua`: who is moved, bots and spectator slots left alone, the
  delayed line in the player's language, someone leaving first, an error not breaking the
  connect, the map-change exemption (used once, window, old save, empty last frames), Thunderdome and a password (v1.81a).
- `lua test/commmatch.lua` does the same for Commander Match: who is listed, order and gaps, the
  cooldown, the other chair taken, round started, commander at 0, bots, no Shine, and an error
  not breaking the login; `!mycomm` (spectator, ready room, each team, mid-round, never
  commanded, nobody to list) and `!comm` (no chair, one, both, a never-commanded or bot
  commander), only the caller seeing it, Spanish, ignored players, Thunderdome, `!help`, the full console list (v1.81), names in team colors with white gaps (v1.91). 86 checks.
- `lua test/pause.lua`: when pausing is allowed (pub, password set and removed, remembered across
  a map change, not after a restart, Thunderdome, the off switch), the round-start line, pause and
  resume with their chat lines, the per-team limit and round reset, pause on disconnect, and the
  game-chat fallback without Shine. Not the frozen world itself.
- `lua test/joinpool.lua`: who is offered (sizes, held bodies, slots, limit and the far-apart rule), the gap maths with side offsets and commander skill, best pair and way round, the lines and the flash, `!ready`, the lock requirement (open, no lock, own lock, Lockteams V2 disabled), unlock mid-round (v1.9: everyone out, told once, pending pair cancelled, relock empty) and re-lock, the lift and restore, normal joins, the half-done undo, expiry, cancel on changed teams, the commands, round end, AFK shield, the admin switch, the round-start wait, Spanish, F4 (both hook orders, already in, every case where F4 stays as usual, other mods' moves, stale marks, ready room and team players, F4 joiners paired), the spectator hint (timing, who gets it, a new round, skipped while the pool cannot place anyone, the settings, Spanish), the uneven fill (trigger, messages, pick, approval, re-check, bodies, no admin, slots, every way it stops, one at a time), ready for the gap (v1.63: F4 and `!joinq` joiners ready, the 5 s window, queued-before players readying with F4 in both hook orders and in the ready room, no gap, `F4JoinsQueue` off, a held body, no admin, the log), the nominated commander out of the chair (v1.7a: by client, by NS2 ID, other team, none, older build, a broken entry), the over-limit flip, the queue lines and log, texts matching in three languages, v1.81 (passed-over line once per pick and to late readies, the pick's 30 s repeat, unlock during an announced search and before it, the 3 s ready room key grace after a gap fill and a pair, forced moves in the grace, players the queue did not place), v1.82 (status countdown, the all-ready flash and a newcomer during it, headings' status and sub line, self-approval, the reset notice, the F4 leaver not queued, the early `!okq` refusal); v1.9: no `sud_joinpool`, `!help` lists `!lock`; v1.91: the `!okq` averages line's team marks and how they split into parts. 432 checks.
- `lua test/savedplayers.lua`: who is kept, the held slot, Lockteams, taking over by joining
  (gear stays, name and stats follow the person), reconnecting straight back in with Spectator On
  Connect leaving them alone, `sud_swap` (access, commander rule, names, swap back with stats),
  round reset, the off switch, dead players not kept and a held body that dies let go with its
  pres kept (v1.3c), one scoreboard entry per body and none left over, commanders only kept where
  the pause is allowed or with `KeepCommandersInPublicGames` (v1.5), what the Join Pool reads (v1.61a), held bodies let go after 2 minutes with nobody on the server (the wait, reconnecting in time, starting over, a spectator counting), and `!afkq` (v1.8: the hold, the person in the ready room with their stats and entry, back by `!afkq` past the lock and through the door to their own body, takeover, "gone", `sud_swap` by the `[AFK]` name, commander and spectator refusals, dead players, one body per person, reconnecting, Spanish, reset, the switch, `!help`; v1.82: spectator instead of the ready room, F4 on a team through a stand-in for the game's file, commanders, dead players, pregame and other moves untouched; v1.82a: no free IP from the disconnect and `!afkq` stand-ins, a takeover or going back in, on an 8v8, each step on its own, while a real 9th marine still gets one). 146 checks. Not the engine hand-over
  itself.
- `lua test/alltalk.lua`: on at map load and at the move to the ready room (not at round end),
  Shine's line only when it changes, not saved, an admin's off kept until then, `AllTalkOff` and
  `AllTalkOn` (v1.7b) with what they return, the plugin enabling late or never, Thunderdome, no
  Shine, the off switch. 37 checks.
- `lua test/autoshuffle.lua`: when the counter starts, stops and starts over, what it runs, once per
  round, resets, other shuffles, minimum players, password, Thunderdome, plugins, errors,
  `!noshuffle`, settings, languages, and a commander leaving after the shuffle (v1.7b: the 3 s, who
  is told, the lock and all talk each way, only what changed, again and again, disconnects, a chair
  empty since the shuffle, the round starting, a reset round, Lockteams disabled or missing, a vote
  shuffle, languages), and the even, steady count (v1.8: odd waits with one line, the 5 s, a change
  cancels and restarts, spectators and bots not counted, the line again after a chair change,
  Spanish). Setup lets 5 s pass with 4 humans so older checks start at once. The older checks run with `MinPlayers` 0; the minimum (v1.81: below 12, the 10 s look, the line once and again after a chair change or a canceled counter, 12 already there, the minimum before the even line, other settings, a bad value, languages) and `!noshuffle` any time before the shuffle (v1.81: before the chairs, while waiting for 12 or an even number, twice, after the shuffle, mid-round, the end screen, the next round). 183 checks.
- `lua test/tournamentready.lua` (v1.81): the ready labels with a stubbed scoreboard and tournamentmode plugin: the three Shine messages, the tick/cross cells and colors, the ready room and empty teams left out, the row shifted and put back, the countdown dropping the states, the label dropped on a narrow screen, no tournament mode, standing down for Improved Tooltips, no creeping shift, a reloaded plugin. 19 checks.
- `lua test/skillrequirement.lua`: defaults (off), who is held (tiers, rookie, adagrad cap, MinTier),
  exemptions (user list, permission, bots), password and Thunderdome, Hive skill loading and never
  loading, the ready-room move, the country lookup (request, allowed, other, no lookup for T4,
  exempt or LAN, retries, the 30 s let-through), the messages and their once-only memory across a
  map change, admin lines, `SSM.IsAdmin`, `sud_allow` / `sud_disallow` (every case), Spanish, the
  SUD Queue refusal and reminder, the map-load log line, TrustedPlayer's access and the scoreboard button's
  status (v1.62), the held and left log lines (v1.81), quoted arguments from Shine's admin menu and
  NS2Panel links (v1.82a). 143 checks.
- `lua test/afkoff.lua` (v1.81a): AFK time reset once a second with a password and on Thunderdome, not in public games, bots left out, by the real clock while paused, new players, password removed, logged on change only, no afkkick, afkkick disabled then enabled, no Shine, no password check loaded, the off switch, an error. 21 checks.
- `lua test/playermenu.lua`: who gets a request (mutes, voice mutes, gags, errors, disconnects, the
  cap), whose ping is announced, the client's mutes (file, 6 h, telling the server), the ping shown,
  the shouts skipped, the menu's buttons next to other mods', Sud Allow by status, languages; mutes kept until unmuted (v1.82a: ours, old 6-hour ones, the game's voice and text through a stand-in Chat.lua, a wrapper, Chat.lua loading late, a replaced Chat.lua, no debug library). 129 checks.
- `lua test/skilltooltip.lua` (v1.83): the lines shown off a team, in pregame and during a round (own side, last commander, no Skill or Com Skill), their colors (v1.91: the game's kMarineTeamColor and kAlienTeamColor), the three layers lining up line for line, the box sized from the whole text, bots, other tooltips, a wrapped text, another mod's wrapper, waiting for the class, the function not found, no debug library, our builder's error; v1.83a: the tier name through the scoreboard's own file-local ResolveLocalizedString (no global), an error logged once. 40 checks.
- `lua test/teamlock.lua` (v1.9): defaults, round start and end, who is refused and who goes through (forced, Shine's force, bots, spectator and ready room), the lines in three languages and the queue hint, join spam (window, spectators, disconnect, the switch), the lift and an error in it, quiet lock and unlock, the reset reminder, auto lock settings, the commands and access, Thunderdome, the off switch, standing down for Lockteams V2 (state, lift, quiet, chat words, console, round end, reset, V2 disabled). 68 checks.
- Real behavior has to be checked on a server (Launch Pad listen server with Shine loaded). No
  test-only console commands.

## Whitelisting

**Whitelisted** (requested from Ghoul for v1.0b, granted by 2026-11-08). The Workshop description
says so in bold on its first line, as the author's other whitelisted mods do.

The request described the mod as server-side only, with no client files and no network messages.
Anything that would change that (bringing back the scoreboard tag, for example) is worth raising
with Ghoul rather than slipping into an update. Before it was whitelisted, running it on the live
server made the server unranked and switched off consistency checking, which let some players'
client mods desync and drop them.

**v1.2 changes that** (the pause adds Shared and Client files and three Player network fields).
The author decided on 2026-11-20 to go ahead and rewrite the description rather than ask first:
Dragon's NSL Mod is whitelisted and does the same, and Dragon is no longer around.

## Versioning

Letter steps for fixes to existing features (v1.0 -> v1.0a -> v1.0b), the author's choice; new features step the number (v1.1: Spectator On Connect, Commander Match, !help, !lang - agreed 2026-11-19; v1.2: pause and saved players; v1.3: Join Pool, agreed 2026-11-21; v1.3a: round-start wait; v1.3b: Spectator On Connect, Commander Match and Join Pool off on Thunderdome; v1.3c: `!readyq`, only living players kept, `[D/C]` scoreboard entry; v1.4: All Talk, released 2026-11-26; v1.5: F4 joins the pool, spectator hint, "SUD Queue" in chat, commanders not kept in public games, !mycomm and !comm, released 2026-11-27 (the Workshop change note says "V 1.6"; the build is v1.5); v1.6: Skill Requirement, and SSM.IsAdmin leaving out the allow group, released 2026-11-27 (change note "V 1.6 (for real_final_final_V3)"); v1.61a (the author's number): uneven teams filled from the Join Pool with an admin's `!okq`, pool joins logged, and the Skill Requirement's map-load log line, released inside v1.62; v1.62 (the author's number): the Player Menu, released 2026-11-30; v1.63 (the author's number): whoever joins the SUD Queue during a gap is ready, F4 readies those queued before, released 2026-12-02; v1.7: Auto Shuffle, and all talk on at the move to the ready room, released 2026-12-03; v1.7a: the SUD Queue counts the nominated commander at commander skill out of the chair, and refuses pairs tipping a far-apart gap past the limit the other way, released 2026-12-04; v1.7b (the author's number): a commander leaving the chair after Auto Shuffle turns all talk back on and unlocks the teams until both chairs are taken again, held bodies let go after 2 minutes with nobody on the server, the SUD Queue limit defaulting to 95, released 2026-12-05; v1.8: `!afkq`, and Auto Shuffle only with an even, steady number of players, released 2026-12-06; v1.81 (the author's number): SUD Queue messages for passed-over players, the waiting pick and an unlock mid-search, a 3 s ready room key grace after placement, "the ready room key (default F4)" in player texts, Skill Requirement held/left log lines, the full !mycomm / !comm list in the console, the ready labels moved from Improved Tooltips, Auto Shuffle only with at least 12 players, `!noshuffle` any time before the shuffle, released 2026-12-06; v1.81a: no AFK warnings, moves or kicks in passworded and Thunderdome games, and Spectator On Connect off with a password, the SUD Queue's early `!okq`, 20 s timeout and backup ask, released 2026-12-07; v1.81b: the takeover spectator view fix, green action lines and on-screen headings in the SUD Queue, Ready / Unready on the scoreboard, released 2026-12-07; v1.82: `!afkq` and the ready room key to spectator, the SUD Queue's 25 s search with a status line, pairs at 1v1 to 7v7, released 2026-12-07; v1.82a: mutes kept until unmuted, the Sud Allow admin menu buttons fixed, and no free IP from a kept marine body, released 2026-12-11; v1.83: the skill badge tooltip in team colors, own side only during a round, published 2026-12-11 but broken in game; v1.83a: its tier name lookup fixed and errors logged once, released 2026-12-11; v1.9: Team Lock, the SUD Queue off while the teams are unlocked, `sud_joinpool` removed, released 2026-12-17; v1.91 (my number, the author can change it): the game's team colors for the skill tooltip, Commander Match names and the `!okq` averages line, released 2026-12-18). Tag
`vX.Y` (annotated, `"vX.Y - Workshop release"`) only after the author says the Workshop publish
is live.
