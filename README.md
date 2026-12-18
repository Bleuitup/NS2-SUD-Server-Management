# NS2 SUD Server Admin

Server administration quality of life for the NS2 Sudamerica server. No gameplay changes.
Mostly server side: since v1.2 the pause also runs a small part on players' machines, so the game
clock can stand still for everyone. It does nothing unless the server pauses. Disconnected players
have one small client part too, which sets up the use prompt for a player who takes over a body.
The join pool (v1.3) has one as well: the `SUD Queue` label on the scoreboard and the taskbar flash.
The skill requirement (v1.6) adds two buttons to Shine's admin menu.
The scoreboard menu (v1.62) adds its buttons and the mutes behind them.

## Commands and language

- `!help` in chat lists every command of the mod in the player's console (and says so in
  chat).
- `!lang es`, `!lang pt` (or `!lang br`) and `!lang en` pick the language of the messages the mod
  sends to that player alone: English, Spanish or Portuguese. Remembered per Steam ID; English
  until set. Messages to everyone stay in English. The server cannot see the game's own language
  setting, which is why players pick it here.

Every chat command also works with `/`, and the typed command is hidden from everyone else. The
chat commands need Shine; console commands work without it. Languages are kept in
`SSM_Languages.json` in the server's config folder.

## Matches in a row

Built for a server with no queue, where players hand their slot to a waiting spectator after a few
games. The server counts how many rounds in a row each player has played and how many minutes they
played over them. Anyone can check:

- `!streakr` in chat gives the top 5 by rounds, and `!streakm` the top 5 by minutes (`/streakr`
  and `/streakm` work too). The answer is shown only to whoever typed it, and the typed command
  itself is hidden from everyone else:

  ```
  [NS2 SUD] Players sorted by rounds played
  1. Pepe  4r
  2. Bleu  4r
  3. Ana  3r
  4. Juan  3r
  5. Leo  2r
  ```

- `sud_streaks` in the console lists every player with a count, ranked both ways:

  ```
  Players sorted by rounds played
    1. Pepe  4r
    2. Bleu  4r
  ...

  Players sorted by minutes played
    1. Pepe  140m
    2. Bleu  128m
  ...
  ```

Only connected players are listed, and players at 0 are left out. Ties on rounds are broken by
minutes, and the other way round. Before any round has been counted, both commands say so in one
line. The console command works on its own; the chat commands need Shine. Nothing is enforced.

All of the mod's chat messages carry a magenta `[NS2 SUD]` tag. From v1.81b the SUD Queue's
action requests (type `!readyq` or press F4, the pick waiting for `!okq`, an admin's `!okq`, the
hints to join it) are green instead, tag and text, so they stand apart from status lines.

- A round counts when the player was on Marines or Aliens at any moment of its first 2 minutes.
- Joining later than that is subbing in, and counts as sitting the round out: back to 0.
- Sitting a round out (spectator, ready room, not connected) puts the count back to 0.
- Rounds shorter than 1 minute don't count as a round: no round counts go up and nobody is reset.
  The time played in them is still added to the minutes of anyone already on a run.
- Counts only change when a round ends.
- Counts survive map changes and restarts. After 60 minutes with nobody playing a round they are
  forgotten, so each play session starts fresh.

### Server settings

`SSM_MatchesInARow.json` in the server's config folder, created on first run:

| Setting | Default | Meaning |
| --- | --- | --- |
| `GracePeriodSeconds` | 120 | Being on a team this early in a round counts as playing it |
| `MinimumRoundSeconds` | 60 | Shorter rounds add minutes but not a round, and reset nobody |
| `ForgetAfterMinutes` | 60 | Counts are dropped after this long with nobody playing a round |

The counts themselves are kept in `SSM_MatchesInARowData.json` next to it.

## Spectator on connect

Everyone who connects starts as a spectator instead of in the ready room, and gets one private
line saying so. The server caps players who are not spectators (and people in total), so someone
idling in the ready room takes a player slot; starting everyone as a spectator keeps a slot freed
by a dropped player free until a spectator joins a team, which the game only allows while a
player slot is open.

- Always on, pregame included, except on Thunderdome and, from v1.81a, while the server has a
  password: there everyone lands in the ready room as usual.
- Map changes are the exception: players who were on the server when the map ended land in the
  ready room as usual. Who was connected is kept in `SSM_SpectatorOnConnectState.json`.
- Bots, and anyone the game already put in a spectator slot, are left alone.
- Plugins that kick idle spectators (Devnull's AutoSpecKick, for example) should be off, since
  every newcomer is now a spectator.

## Commander match

Before the round starts, when someone takes the Marine or Alien chair and the other team has no
commander yet, everyone gets a chat message with the 5 players whose commander skill for the other
team is closest to the new commander's, and the gap:

```
[NS2 SUD] Bleu took Marine commander. Closest alien commanders:
1. Juan  +0
2. Pepe  +10
3. Ana  -20
4. LZZ  -35
5. Leo  +400
```

- A Marine commander is compared with everyone's Alien commander skill, and the other way round,
  using the game's own per-team commander skill.
- Anyone connected can be listed, on any team (the commander's own included) or spectating.
  Bots and players with a commander skill of exactly 0 (never commanded) are left out.
- `+` means that player is above the new commander, `-` below.
- From v1.91 each listed name is in the color of the team that player is on at that moment: Marines
  blue, Aliens yellow (the game's team colors, as in build 346's server browser). Players in the
  ready room or spectating, and the gaps, stay white. The console list has no colors.
- At most one list every 30 seconds per commander on the same side. Switching between the Marine
  and Alien chair skips that wait, and another player taking a chair is never held back by it.
  Only in pregame: never during the countdown or when the round starts (the game logging the
  commanders back in at round start does not count).
- Off on Thunderdome unless `EnabledOnThunderdome` is set.
- Needs Shine for the chat message. Nothing is enforced.

### Chat commands

Only the player who types them sees the answer, in their `!lang` language, at any point in the
game (off on Thunderdome like the rest).

- `!mycomm`: your own list. On Marines or Aliens it is for your team's chair; from spectator or
  the ready room you get both, Marine first. `+` means that player is above you.
- `!comm`: the list again for whoever is in a command chair, only when exactly one chair is
  taken. With both taken, or none, it says so.
- From v1.81 both also print the full list in the caller's console (everyone who would be listed: not the ignored players, not those who never commanded, not bots), and a chat line says it is there.

### Server settings

`SSM_CommMatch.json` in the server's config folder, created on first run:

| Setting | Default | Meaning |
| --- | --- | --- |
| `EnabledOnThunderdome` | `false` | `true` also posts the list on Thunderdome games |
| `IgnoredPlayers` | `[]` | NS2 IDs left out of the lists, for players who never command but carry a default commander skill. If one takes a chair, the list still goes out |

For example `{ "IgnoredPlayers": [ 37745947, 12345678 ] }`. The NS2 ID is the number Shine and
the Hive use for a player (the one in Shine's `UserConfig.json`). Changes apply from the next map.

## Pause

A pause for Thunderdome and passworded games, ported from Dragon's NSL Mod.

- Only on Thunderdome servers, or while the server has a password. A password counts when it is
  set with `sv_password`, Shine's `sh_password` or `!password`; the mod remembers it across map
  changes. **A password from the server's launch settings cannot be seen by the mod.**
- When a round starts, everyone gets `THUNDERDOME DETECTED: PAUSE ENABLED` or
  `PASSWORDED GAME DETECTED: PAUSE ENABLED`.
- Any player on a team, during a round: `pause` or `!pause` in chat, or `gpause` in the console.
  After a countdown the game freezes; chat, voice, the scoreboard, the minimap and menus keep
  working. On a server without a password, `!pause` answers privately that pausing is not
  available there (plain `pause` stays quiet, since it may just be talk).
- To resume, someone on each team types `unpause` (or `!unpause`, `resume`, `!resume`); typing it
  again un-readies the team. The game resumes on its own after `AutoResumeAfter` seconds.
- Each team has `PausesPerTeam` pauses per round. The command chair cannot be entered or left
  while paused.
- When a team player disconnects, the game pauses by itself (`PauseOnDisconnect`). That uses one
  of the team's pauses, and pauses even when the team has none left.
- Works without Shine: the pause's chat lines fall back to the game's own chat.

### Server settings

`SSM_Pause.json` in the server's config folder, created on first run:

| Setting | Default | Meaning |
| --- | --- | --- |
| `PauseEnabled` | `true` | `false` turns the pause off everywhere, Thunderdome included |
| `PausesPerTeam` | 4 | Pauses per team per round |
| `PauseCountdown` | 5 | Seconds between pausing and the game freezing |
| `ResumeCountdown` | 5 | Seconds between both teams being ready and the game resuming |
| `AutoResumeAfter` | 300 | Seconds paused before the game resumes on its own; 0 = never |
| `ReadyReminderInterval` | 30 | Seconds between reminders of who still has to ready up |
| `PauseOnDisconnect` | `true` | Pause when a team player disconnects |

Whether the server has a password is kept in `SSM_PauseState.json` next to it.

## No AFK kicks in passworded and Thunderdome games

New in v1.81a. While the server has a password, and always on Thunderdome, nobody is warned, moved
to spectator or the ready room, or kicked for being AFK, paused or not.

- Shine's `afkkick` plugin makes all of those decisions from how long each player has been idle.
  Once a second SSM resets that time for every player (the plugin's own `ResetAFKTime`, the call
  the join pool uses for queued players), so none of them is reached, the AFK tag included, and
  other plugins asking `afkkick` (the shuffle leaving AFK players out) get "not AFK" too.
- It keeps running while the game is paused. The password is the one the pause sees: `sv_password`,
  `sh_password` or `!password`, not one from the launch settings.
- Without `afkkick` enabled nothing happens here. The game's own AFK kick is switched off by
  `afkkick` when it runs.

### Server settings

`SSM_AfkOff.json`, created on first run:

| Setting | Default | Meaning |
| --- | --- | --- |
| `Enabled` | `true` | `false` leaves AFK handling to Shine as usual, password or not |

## Disconnected players

On every server, ported from Dragon's NSL Mod.

- When a player on a team disconnects during a round, their player stays where it was as
  `[D/C] Name`, with its lifeform, upgrades, weapons, jetpack or Exo, health, personal resources
  and the command chair. It shows on the scoreboard as `[D/C] Name`. It can be killed.
- **Only a living player is kept, and a body that dies is let go** (v1.3c). The slot opens as
  for any dead player, and the original gets their resources back when they rejoin that team, as
  the game does for anyone who leaves. The disconnect pause still happens. (v1.3b kept a player
  who had just died; whoever took that body over could not spawn.)
- **They reconnect while it is still there:** they go straight back into it. Spectator on
  connect leaves them alone.
- **Someone joins that team:** they take the body over, with everything in it. Then the original
  starts as a spectator as usual when they come back.
- **`sud_swap <player> <player>`** in the console puts a player into a disconnected player's body,
  or swaps two connected players' places. A player is a name, part of one, or a Steam ID.
  - One of the two must be a spectator or in the ready room: it never swaps two players who are
    both on a team (or two disconnected bodies).
  - The server console and Shine admins with `sud_swap` in their group's commands can use it on
    any team. A group that allows everything already has it.
  - Commanders can swap a player on their own team (or a disconnected body on it) with a
    spectator or someone in the ready room.
- The body, with its gear and resources, stays where it is; the person moves. Scoreboard stats
  and Hive skill go with the person.
- A disconnected player's body keeps its player slot, so the player cap holds: the only way to
  use that slot is to take the body over. The team lock still blocks joining; `sud_swap` works on
  locked teams.
- Bodies nobody took are removed when the round resets, or once nobody is on the server for 2
  minutes.
- **A commander is only kept where the game can pause** (Thunderdome and passworded games, v1.5).
  In a public game a kept commander would block the chair or hive with no pause to wait in, so the
  game removes them as usual and someone else can take command right away. Whatever they had is
  lost.

A spectator who takes over a held body is taken out of the spectator view first (v1.81b): on the
8v8, two players who took over an `[AFK]` body from spectator kept seeing the game through the
teammate they had been following.

No free infantry portal from a kept body (v1.82a). The game gives Marines a free, built IP
whenever their player count reaches 9 (and 15), at any point in the round. Keeping a body, going
`!afkq`, taking a body over or going back into one briefly puts an extra player on the team, so
before v1.82a a kept marine disconnect on a full 8v8 gave Marines a second IP. Those moments are
now skipped; a real 9th marine still gets the IP.

### Going AFK: `!afkq` (v1.8)

- A living player on Marines or Aliens types `!afkq` during a round: they become a spectator
  (v1.82; the ready room before) and their body stays in the game as `[AFK] Name`, held exactly like a disconnected player's
  (gear, resources, slot; killable; let go if it dies, at round reset, or with nobody on the
  server for 2 minutes). Everyone is told which team to join to take their place. No pause.
- Anyone who joins that team takes the body over, and `sud_swap` works on it, as above.
- **`!afkq` again** from the ready room or spectator puts them back into their body if nobody took
  it, even with the teams locked. Joining that team the usual way also gives them their own body
  first. If it is gone they are told to join as usual. Disconnecting and reconnecting while it is
  held also puts them straight back in.
- A commander is refused (leave the chair or hive first). A dead player just becomes a spectator
  (v1.82); the game keeps their resources for when they rejoin that team. No limit on how often.
- **The ready room key (F4) does the same** (v1.82): pressed on Marines or Aliens during a round,
  a living player's body is held as `[AFK]` and they spectate; a dead player or a commander just
  spectates. They are not put in the SUD Queue. Before the round, and for moves to the ready room
  that do not come from the key (round end, admins, shuffles), nothing changes. Off with
  `AfkEnabled` or `Enabled`.

### Server settings

`SSM_SavedPlayers.json` in the server's config folder, created on first run:

| Setting | Default | Meaning |
| --- | --- | --- |
| `Enabled` | `true` | `false`: disconnecting players are not kept and `!afkq` is off (`sud_swap` still swaps players) |
| `KeepCommandersInPublicGames` | `false` | `true`: commanders are kept in public games too |
| `AfkEnabled` | `true` | `false`: `!afkq` is off |

## Join pool

During a live round with locked teams, players waiting to get in no longer need an admin to pair them.

- **`!joinq`** (spectators and the ready room, live rounds only) puts a player in the join pool.
  The scoreboard shows them as `SUD Queue`. While they are asked to ready (a pair offer, or a
  short team), it says `SUD Queue - Ready` or `SUD Queue - Unready` (v1.81b), for everyone to see. `!exitq` leaves it, `!listq` lists who is in it.
- **F4 from spectator does the same** (v1.5): whenever `!joinq` would take them, a spectator who
  presses F4 joins the pool and stays a spectator, instead of going to the ready room. Pressed again,
  it says how to leave. Any other time F4 works as usual, and moves to the ready room by an admin or
  another mod are never touched.
- **Spectators are reminded** (v1.5): from 30 seconds into a live round and every 60 seconds after,
  spectators who are not in the pool get a private line: "Want to play? Press the ready room key
  (default F4) or type !joinq to join the SUD Queue and wait for a place." Mid-round the only new spectators are people who just
  connected and may be away from the keyboard, hence the repeat. Only while the pool could place
  someone (locked, even teams at a size in `TeamSizes`, nobody held).
- Players see it as the **SUD Queue** in chat (since v1.5) and on the scoreboard, in all three
  languages; "join pool" is only this document's and the code's name for it. From v1.81 the chat says "the ready room key (default F4)",
  since players can bind it to another key.
- When two players in the pool can join, one per team, and keep the difference between the team
  averages within the limit (`MaxDifference`, 95 elo by default; 75 until v1.7b), everyone else sees who they are and the difference now and after, and
  the two are asked privately to type **`!readyq`** within 30 seconds. Their game window flashes on
  the taskbar.
- Team averages: fielders at their field skill for that team, commanders at their commander skill
  for that team. From v1.7a the commander is the one the game rates as commander for the round,
  also while they are out of the hive or command station. Marine and alien skill differ per
  player, so every pair is tried both ways round; the pair and way round that leaves the smallest
  difference wins. If the game is already further apart than the limit, a pair that brings it closer is
  allowed, but not one that tips it past the limit the other way (v1.7a).
- Once both typed `!readyq`, the pair is checked again against the teams as they are then and put
  in. They join like anyone else (respawn queue, no instant spawn). The lock is lifted for those
  two joins and put straight back, without a chat message.
- **Ready room key grace** (v1.81): for 3 seconds after the SUD Queue puts someone on a team (a
  pair or a gap fill), their ready room key (F4) does nothing and they are told so once. A habit
  press, or a key still held, no longer throws them off the team they just got. Forced moves (an
  admin's, `!afkq`) still work.
- **The team lock is the switch** (v1.9). Without a lock people come and go freely and break the
  pairing, so `!joinq` is refused unless the teams are locked (see Team lock). If the teams are
  unlocked mid-round, the SUD Queue is off: everyone in it is taken out and told once, a pair
  waiting on `!readyq` is cancelled, and a short-team search ends. Locked again, it starts empty.
  (Until v1.9 it kept everyone and paused, and needed [Shine] Lockteams V2.)
- **Not before 30 seconds into the round.** `!joinq` works from the start, but the first pair is only picked 30 seconds in, from everyone who asked by then, so it is not a race to type `!joinq` first. Players who join the pool earlier are told how long is left.
- Whoever does not type `!readyq` in time leaves the pool; whoever did stays and can be paired again.
- The command is `!readyq`, not `!ready`, so it never mixes with Shine's tournament mode ready-up
  (v1.3c: on the live 8v8, the pool's `!ready` did not get through).
- Pairs are only made with even teams at the sizes in `TeamSizes` (1v1 to 7v7 from v1.82, so it
  can be tested with few players; 6v6 and 7v7 before) and no disconnected body on a team. At other sizes
  `!joinq` and F4 still queue the player, who is told they will be asked when a place opens up
  (v1.61a). Every queue join is in the server log.
- **Uneven teams are filled** (v1.61a): see below.
- The pool empties when the round ends. A round reset empties it too, and from v1.82 tells those
  in it so. Players in it are not kicked by Shine's AFK kick while they
  wait; the 30-second `!readyq` deadline catches anyone who walked away.
- `sud_joinpool on|off`, the per-round switch, is gone from v1.9: `!unlock` switches the SUD
  Queue off for the rest of the round instead.

### Uneven teams

From v1.81b the requests to act also show as a short heading in the middle of the screen for about
5 seconds, besides the green chat line: the ready ask, the backup ask, a pair offer, the pick's
"waiting for an admin's `!okq`" and the admins' "type `!okq`". From v1.82 the heading is green, in
the game's large marine font without an outline; the pick's own "waiting" heading is magenta (it is
status), and the admins' heading has a magenta line under it with the team averages after joining
("After joining: Marines 1050 vs Aliens 1000 (+50 Marines)"). From v1.91 "Marines 1050" is in the
Marine blue, "Aliens 1000" in the Alien yellow, and the gap in the color of the team it favors.

From v1.82 everyone sees the search's status in magenta on a dark box under the top bar of the
screen: "SUD Queue - Finding a Replacement in 25s" counting down, "SUD Queue - All specs are
ready", "SUD Queue - Waiting for an admin's !okq" or "SUD Queue - Still looking for a
replacement". It goes when no fill is running. While players are asked to ready, the scoreboard's
`SUD Queue - Ready` is green and `SUD Queue - Unready` dark orange.

New in v1.61a. When one team has been short of players for more than 5 seconds, at any sizes and
whether someone crashed or left:

- Everyone is told the teams are uneven and the server is working on it, players in the pool are
  asked to type `!readyq` or press F4, and admins are told that they will be asked to approve once
  the search ends.
- **Players outside the pool** (v1.81b): spectators and the ready room are asked to press F4 or
  type `!joinq` as soon as the fill starts, also when the pool already has ready players (the
  best match may not have queued yet), the first time with an on-screen heading.
- **A 25-second search** (v1.82; `UnevenSearchSeconds`): the pick is only shown, and `!okq` only
  works, 25 seconds after the fill is announced, so the best match has time to queue. It ends
  early only when everyone who could join is queued **and** ready (not counting players held by
  the skill requirement or whose own body is held): the status shows "All specs are ready" for
  2 seconds (`UnevenAllReadySeconds`), then the pick. A newcomer to the bench during those 2
  seconds cancels it. (v1.81b waited 20 seconds only while someone outside the pool could still
  join, and showed the pick at once otherwise.)
- From v1.63, whoever joins the pool once the teams are seen uneven (the first 5 seconds
  included), with F4 or `!joinq`, counts as ready at once: they joined to fill the gap. Players
  already queued before still have to say so; for them F4 is the same as `!readyq`, as a spectator
  or in the ready room, and never takes them out of the pool. The server log says who got ready
  and how.
- The ready player who leaves the smallest difference between the team averages is picked. The
  limit does not apply. Admins see who it is and the difference after they join.
- **`!okq`** from any one admin (anyone in a Shine user group but SudAllow, on either team) lets them in,
  as a normal join with the lock lifted for it. If the pick or the difference changed since it was
  shown, it is shown again and needs another `!okq`. No answer leaves the place open; the line
  repeats every 30 seconds. From v1.81 the pick is also told every 30 seconds that they are still
  waiting for an admin.
- **`!okq` before the pick** (v1.82): refused, with the seconds left in the search. (v1.81a kept
  it and let the next pick in with it.)
- **The pick cannot approve themselves** (v1.82): their `!okq` is refused, other admins are asked,
  and if the pick is the only admin online the no-admin rules below apply.
- **No answer in 20 seconds** (v1.81a): the pick joins on their own, if the difference after
  joining is within `MaxDifference` (95) and they would not take over a disconnected player's
  body. Bodies left with `!afkq` can be taken this way. Past the limit, or into a `[D/C]` body,
  it still waits for an admin.
- **Backup** (v1.81a): each time the pick is announced (at first and every 30 seconds), everyone
  in the SUD Queue who is not ready is asked to type `!readyq` or press F4 to be the backup. A
  ready backup who is a closer match becomes the pick; otherwise they are next if the pick leaves.
  The pick pressing F4 or typing `!readyq` again is told they are the pick and wait for an admin.
- **Passed over** (v1.81): every ready player who is not the pick is told who was picked instead
  and that they stay in the SUD Queue, once per pick, also when they get ready after the pick was
  shown.
- A disconnected player's body counts as the missing player. The admins' line says whose body the
  joiner would take over and what it is. If the owner comes back first, nothing happens.
- **No admin online** (or only the pick, v1.82): the pick joins without approval, but nobody takes over a body that way.
- One player at a time. The others stay in the pool, and stay ready while the team is still short.
- With the pool empty or nobody ready, admins are told once and spectators and the ready room are
  asked to press F4 or type `!joinq` every 30 seconds. Not being ready drops nobody from the pool.
- A spectator needs a free player slot, unless they take over a body.
- It stops when the teams are even, the teams are unlocked, the game is paused or the round ends. A
  pair waiting on `!readyq` when the teams go uneven is cancelled; both stay in the pool. The
  round-start wait does not apply. A bot on a team stops it.
- **Unlocked mid-search** (v1.81): once everyone was told the server is working on it, unlocking
  the teams tells everyone not in the SUD Queue that the search is paused until the teams are
  locked again (the SUD Queue gets its own line, as before). Locked again with a team still short,
  the search starts over: announced again, and those queued are asked again.

### Server settings

`SSM_JoinPool.json` in the server's config folder, created on first run:

| Setting | Default | Meaning |
| --- | --- | --- |
| `Enabled` | `true` | `false`: the join pool is off |
| `EnabledOnThunderdome` | `false` | `true` also runs it on Thunderdome games (the team lock needs its own `EnabledOnThunderdome` too) |
| `MaxDifference` | `95` | largest team-average difference a pair may leave (75 until v1.7b; a server file that already has a value keeps it) |
| `ReadySeconds` | `30` | time the pair has to type `!readyq` |
| `OfferDelaySeconds` | `30` | no pair is offered before this many seconds into the round, so the best pair of everyone who asked is picked, not the first two |
| `TeamSizes` | `[1, 2, 3, 4, 5, 6, 7]` | team sizes (per team, both equal) pairs are made at (`[6, 7]` until v1.82; a server file that already has a value keeps it) |
| `F4JoinsQueue` | `true` | `false`: F4 always works as usual (the spectator reminder then only mentions `!joinq`) |
| `SpectatorHintStartSeconds` | `30` | seconds into a live round before the first spectator reminder |
| `SpectatorHintEverySeconds` | `60` | seconds between reminders; `0` switches them off |
| `UnevenFill` | `true` | `false`: uneven teams are left alone |
| `UnevenDelaySeconds` | `5` | how long teams must be uneven before the pool acts |
| `UnevenSearchSeconds` | `25` | length of the search before the pick is shown and `!okq` works (v1.82; replaces `UnevenReadySeconds`, which is ignored) |
| `UnevenAllReadySeconds` | `2` | how long "All specs are ready" shows before the pick when the search ends early (v1.82) |
| `UnevenRepeatSeconds` | `30` | how often the admins' line and the calls for players repeat |
| `UnevenAutoSeconds` | `20` | with no `!okq` in this many seconds, the pick joins on their own if the difference after is within `MaxDifference` and they take over no `[D/C]` body; `0`: always wait for an admin (v1.81a) |

## Team lock

New in v1.9: Tik's [Shine] Lock Teams (re-uploaded with fixes as [Shine] Lockteams V2) moved into
SSM, so the lock and the SUD Queue are one switch. During a live round, teams locked = the SUD
Queue runs; teams unlocked = the SUD Queue is off and empty.

- **Locked when a round starts, unlocked when it ends.** A round reset keeps the lock (a reset is
  usually the same match replayed) and says "Teams are still locked." Each change is one line to
  everyone.
- **While locked, nobody joins Marines or Aliens on their own.** The player gets a private line;
  when the SUD Queue would take them, it says to press F4 or type `!joinq`. Forced moves still
  work: an admin's `sh_setteam`, shuffles, `sud_swap`, `!afkq`, and the SUD Queue's own joins.
  Bots are let through.
- **Five tries within five seconds** from the ready room move the player to spectator.
- **`!lock`** / **`!unlock`** in chat, **`sud_lock`** / **`sud_unlock`** in the console: admins
  (anyone in a Shine user group but SudAllow, or with `sud_lock` access) and the server console.
- **Not on Thunderdome games** unless `EnabledOnThunderdome`.
- **Lockteams V2 still loaded and enabled:** SSM's lock stands down and works through that plugin
  instead (the SUD Queue and Auto Shuffle read and lift its lock; its own `!lock` / `!unlock`
  answer; `sud_lock` / `sud_unlock` drive it). So SSM v1.9 can go live before the plugin is taken
  off a server. Take it off afterwards: with both, there are two sets of lines and settings.

Settings in `config://SSM_TeamLock.json` (written on first run):

| Setting | Default | Meaning |
| --- | --- | --- |
| `Enabled` | `true` | `false`: no team lock (and so no SUD Queue) |
| `AutoLockOnStart` | `true` | lock when a round starts |
| `AutoLockOnlyWhenAdminOnline` | `false` | `true`: only auto-lock with an admin online |
| `EnabledOnThunderdome` | `false` | `true` also locks on Thunderdome games |
| `JoinSpamAttempts` | `5` | refused tries that move a ready-room player to spectator; `0` never |
| `JoinSpamWindow` | `5` | seconds those tries are counted over |
| `MoveSpamJoinersToSpectator` | `true` | `false`: never move them |
| `ResetReminder` | `true` | say "Teams are still locked." after a round reset |

## All talk

Turns on Shine's all talk (the same switch as `!alltalk` and `sh_alltalk`) so everyone can hear
each other between rounds.

- On when the game sends everyone to the ready room after a round, and when a map loads, if it is
  off. Shine shows its usual "all talk enabled" line. Before v1.7 it went on as soon as the round
  ended.
- The mod only turns it off after shuffling the teams (see Team shuffle). Otherwise it stays on until
  an admin turns it off with `!alltalk`. A commander leaving the chair after the shuffle turns it
  back on until both chairs are taken again (v1.7b).
- Not saved to Shine's config file, so Shine's own `AllTalk` setting stays as the admin set it.
  Shine reloads that on a map change, which is why the map load turns it back on.
- Not on Thunderdome games. Needs Shine with its `basecommands` plugin; without it nothing
  happens.

### Server settings

`SSM_AllTalk.json` in the server's config folder, created on first run:

| Setting | Default | Meaning |
| --- | --- | --- |
| `Enabled` | `true` | `false`: the mod never touches all talk |

## Team shuffle

New in v1.7, off unless a server turns it on. Before a round, once both teams have a commander, the
teams are shuffled with Shine's shuffle plugin (`voterandom` or `voterandomv2`).

- Everyone gets a line in their `!lang` language when the 10 seconds start. Bots in a chair do not
  count as commanders.
- A commander leaving the chair cancels it; it starts over once both chairs are taken again.
- **An even number of players** (v1.8): the 10 seconds only start once the players the shuffle
  places (humans on Marines, Aliens and in the ready room; not spectators or bots) are an even
  number that has not changed for 5 seconds. With an odd number, everyone gets one line saying the
  shuffle waits for an even, steady number (and the number now). If the number changes while the 10
  seconds run, they are canceled with a line, and start over once it is even and steady again.
- **At least 12 players** (v1.81): below `MinPlayers` (12) players the shuffle would place, counted the
  same way, the 10 seconds do not start. Everyone gets one line saying the shuffle waits for that many
  (and the number now), and the number is looked at again every `RecheckSeconds` (10). `MinPlayers` 0
  turns the minimum off.
- At the end it runs what Shine runs when a shuffle vote passes: the shuffle plugin's own pregame
  settings, chat lines, team swap blocking and vote cooldown. Votes already cast are cleared. If
  `AutoShuffleAtRoundStart` is on, where a passed vote would only switch that off, the teams are
  shuffled as `sh_enablerandom` does.
- Then Shine's all talk is turned off, unless `SSM_AllTalk.json` has `Enabled` off. Shine's pregame
  and local all talk are separate and not touched.
- Once per round. A round that is reset and replayed keeps its teams.
- It needs as many players as a shuffle vote does, but does not care how close the teams already are.
- If the teams are shuffled while the counter runs (a vote or an admin), it does not shuffle again but
  still turns all talk off.
- If a commander leaves the chair after the shuffle and before the round starts (v1.7b), and that team
  has no commander for 3 seconds, all talk goes back on and the teams are unlocked if they are
  locked, so players can sort it out. The teams stay as they are. When both chairs are taken
  again, all talk goes off and the teams are locked again, each only if the mod changed it, and
  nothing is shuffled again. Everyone gets a line each time. This starts once both chairs have been
  taken after the shuffle, and ends when the round starts.
- `!noshuffle` cancels it for that round and leaves all talk on: any time before the shuffle in the
  pregame (v1.81), also before the chairs are taken or while it waits for players, not only while the
  counter runs. Admins as for SSM's other commands, or the `sud_noshuffle` permission.
- Not on Thunderdome games and not while the server has a password.
- **It does not hold the round.** The game alone starts its countdown 3 seconds after both chairs are
  taken, which drops the counter. Shine's `tournamentmode` or `pregame` has to wait longer than that.

### Server settings

`SSM_AutoShuffle.json` in the server's config folder, created on first run:

| Setting | Default | Meaning |
| --- | --- | --- |
| `Enabled` | `false` | `true` turns the shuffle on for this server |
| `Seconds` | `10` | from both chairs being taken to the shuffle |
| `MinPlayers` | `12` | fewest players (teams and ready room) to shuffle; 0 = no minimum |
| `RecheckSeconds` | `10` | below `MinPlayers`, how often the number is looked at again |

## Skill requirement

New in v1.6, off unless a server turns it on. Players below a Hive skill tier stay in spectator:
they cannot go to the ready room, join a team or join the join pool. They can stay and spectate.

- The tier is the scoreboard badge (the game's own formula). Players at `MinTier` and above
  always play.
- Exempt: everyone in Shine's user file (admins, trusted players and the allow group), anyone
  with the `sud_allowed` permission, bots, and players from the countries on the server's
  `AllowedCountries` list.
- Country: looked up only for players below `MinTier` who are not exempt, and only when
  `AllowedCountries` has entries. The server sends the player's IP to
  [ip-api.com](https://ip-api.com) and gets back the 2-letter country code, which is kept in
  memory for that map only and never saved. No answer within `UnknownCountryHoldSeconds` lets the
  player through.
- Players whose Hive skill has not loaded yet (the game shows -1) wait in spectator with a
  "please wait" line, since team shuffles and balance need it. If it still has not loaded after
  `HiveSkillGiveUpSeconds`, the game has stopped trying and the line says to reconnect.
- Messages: a welcome once when a player is found below the requirement; on a refused move a
  line in Spanish first, once, then the skill line with the tier asked for; admins on the server
  get one line per player with the command to let them in. Welcome and Spanish line are
  remembered for 12 hours, so map changes do not repeat them.
- Moves an admin forces (`sh_setteam`, `sud_swap`) and shuffles still work. Restricted players
  found in the ready room, after a map change for example, are moved to spectator so a shuffle
  cannot place them.
- **Server log** (v1.81): a line the first time a player is held on a map ("held NAME (Steam ID): tier T, needs M", or "Hive skill never loaded"), and one when a held player leaves (minutes on the server, refused moves). No country is logged. Counting these lines gives how many people were held and how many left.
- Not on Thunderdome games, and not while the server has a password.
- From v1.6, "admin" for SSM's admin commands means anyone in a Shine user group except the
  allow group, so its members are ordinary players.

### Letting a player in

- `sud_allow <#id|name|Steam ID|NS2Panel link>` in the console adds the player to the allow group (`SudAllow`
  unless `AllowGroup` says otherwise), with their name as the note. `#id` is the number
  `sh_status` shows; players who are not on the server can be added by NS2 ID, `STEAM_0` ID or
  their NS2Panel link (`https://ns2panel.com/player/<NS2 ID>`).
  The group is created if it is missing, granting only `sud_allowed`. A player already in another
  Shine group is left alone, since they can already play.
- `sud_disallow <#id|name|Steam ID|NS2Panel link>` takes them out of the allow group again.
- Shine's admin menu has the same two buttons for the selected player: **Sud Allow** and
  **Remove Sud Allow** (Commands tab, NS2 SUD). Before v1.82a these always answered "No player
  found", because the menu sends the player in quotes.
- Shine's own `sh_setusergroup <player> SudAllow` works too.
- From v1.62 the scoreboard's player menu has the button that fits the player (see Scoreboard menu).

### Server settings

`SSM_SkillRequirement.json` in the server's config folder, created on first run:

| Setting | Default | Meaning |
| --- | --- | --- |
| `Enabled` | `false` | `true` turns the requirement on for this server |
| `MinTier` | `4` | lowest badge tier that plays (1 Recruit to 7 Sanji Survivor) |
| `AllowedCountries` | `[]` | 2-letter country codes whose players are exempt; empty means no lookups and nobody is exempt by country |
| `UnknownCountryHoldSeconds` | `30` | how long a player waits for the country answer before being let through |
| `HiveSkillGiveUpSeconds` | `60` | after this long with no Hive skill the line says to reconnect |
| `AllowGroup` | `"SudAllow"` | the Shine group `sud_allow` uses |

From v1.61a the server log has one line at map load saying whether it is on, with the tier, how many countries are on the list and the allow group.

`SSM_SkillRequirementState.json` remembers who has seen the welcome and the Spanish line (Steam
ID and time, kept 12 hours).

## Scoreboard menu

New in v1.62. Clicking a player on the scoreboard opens the game's own menu; these are added to it,
on every server:

- **NS2Panel profile**, after Steam profile. Not added when another mod already has one.
- **Mute pings** and **Mute requests**, after the game's Mute voice and Mute text. All four are
  separate. They only change what the player who set them gets, and are kept in `SSM_Mutes.json`
  on that player's machine.
- **Mutes stay on until unmuted** (v1.82a, a player's request): pings and requests, and the game's
  own voice and text mutes, which the game otherwise keeps for 6 hours. Mutes still on from before
  are kept too. They are saved with an end time 100 years away, so they also hold on servers without
  this mod. Unmute from the same menu while that player is on the server.
- Mute pings hides the game's pings (on screen, minimap and sound), the commander's included. Pings
  other mods add are up to those mods: a client function, `SSM_GetPingsMuted(clientIndex)`, tells
  them.
- Mute requests covers medpack, ammo, order, structure, weld, healing, mist, drifter and harvester
  requests: the voice line, and the alert and its sound when the player who set it commands. Taunts
  and the other voice lines are not requests. Automatic alerts (under attack, lost a soldier) stay.
- Muting someone's voice no longer stops their requests from reaching you as commander, which it
  does in the game. Gags still do.
- **Sud Allow** or **Remove Sud Allow**, only for players who can use `sud_allow`, only on servers
  with the skill requirement on and never on Thunderdome. Players in another Shine group and bots
  get no button. The server sends who is in the allow group only to those admins and checks again
  when the button is used.

Nothing to set up. The buttons follow the game's language (English, Spanish, Portuguese).

## Ready labels

New in v1.81, moved from Bleu's Improved Tooltips. While Shine's tournament mode waits for both teams to ready up, each team's scoreboard header starts with a tick and a green **[Ready]**, or a cross and a red **[Not Ready]**. They go when the round's countdown starts, and nothing shows without tournament mode.

- The state comes from Shine's own messages, which only report changes, so a player who connects during the pregame sees **[Not Ready]** for a team that already readied until the next change.
- The name and skill badge are moved right to make room, in whatever order the scoreboard (vanilla or Devnull's Enhanced Scoreboard) put them. With too little room before the player columns, only the tick or cross shows.
- A copy of Bleu's Improved Tooltips that still draws these labels takes precedence, so nobody sees two.
- The icons are the mod's own `ui/ssm_ready_icons.dds` (cut from the Improved Tooltips sheet). Nothing to set up.

## Skill tooltip

New in v1.83. The tooltip on a skill badge on the scoreboard (the game's own) shows Marine skill in
the game's Marine team color (blue, `kMarineTeamColor`) and Alien skill in its Alien team color
(yellow, `kAlienTeamColor`), the commander's too. Everything else stays white. These are the colors
build 346's server browser gives player names (from v1.91; v1.83 used teal and orange).

- **Before the round** (and for anyone on neither team, at any time): every line, as the game
  shows them. **Skill** is white when it is the average (a player on neither team), and in the
  side's color when the game shows that side's skill there (a player on a team).
- **During a round, a player on a team:** only their own side. The **Skill** line, which repeats
  that number, and **Com Skill**, the average commander skill, are left out; **Com Tier** stays.
- Bots and every other tooltip are unchanged. If the game's tooltip cannot be found (another mod
  replaced it, or a game update renamed it), the client console says so once and the tooltip
  stays as it is. Nothing to set up.
