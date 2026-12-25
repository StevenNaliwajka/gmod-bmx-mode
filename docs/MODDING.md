# BMX (Mode): hooks and commands

The gamemode's own public hooks, and its commands. Everything here is built on
the BMX vehicle addon's hooks (`BMX_TrickLanded`, `BMX_ComboBanked`,
`BMX_Crashed`, `BMX_WornBailed`, ...), documented in the addon's `docs/MODDING.md`.

## Hooks: scores and games

### `BMX_NewBest` (ply, stat, value, bikeId)

*Server.* A player beat their own best. `stat` is `combo`, `trick`, `grind`,
`manual`, `air` or `time`; `value` is points or seconds. `time` is a time trial's,
on the course being played, and the one where lower is better. Bots, noclip and
physgun-carried bikes never fire it (`BMX.Scores.Counts`). `bikeId` is the
vehicle's registered id, `skates` for a skater.

A game of your own (`BMX.Games.Register(id, def)`) is opened by `/<id>` in chat and
listed by `/games` with its `def.about`. Optional in `def`: `on()` (false = not
played on this server now), `ready(opts)` (false and why = cannot start), `takes`
(`/<id> <word>` arrives as `opts.arg`; `game:SetArg(word)` changes it in the lobby)
and `noBot` (`/<id> bot` is refused: only SKATE tells the trick bot what to do).

What a game says is English with `%s` and `%d` in it, and the values apart, so that each
player can read it in their own language (section 5 of the addon's `docs/MODDING.md`):
`game:Say("%s landed it", ply:Nick())` in its players' chat, and
`game:SetMsg("%s must land the %s", ply:Nick(), BMXMode.Trick(name))` for the line on the
panel. A row of `Rows()` that has words in it takes
`row.text, row.parts = BMXMode.Line("%s (up)", word)`. A plain string works everywhere too,
`game.msg` included; it is translated when a language has that exact text. Add your words
with `BMX.AddLanguage`.

### `BMX_GameStarted` (game)

*Server.* A SKATE / Trick Attack / Combo Mambo / Time Trial lobby began. `game.id`,
`game.players`.

### `BMX_GameEnded` (game, result)

*Server.* A game finished. `result.winner` is the winning player (nil for a
draw) and `result.ranking` the standings. A time trial's has `result.course`, and
each of its ranking `v`, the seconds (nil = never finished). Pay out here.

### `BMX_GameLetter` (game, ply, word, out)

*Server.* A SKATE player got a letter. `word` is what they have spelled so far;
`out` is true when it completes the word.


### Client

### `BMX_ScoresUpdated` (cache)

*Client.* The server answered a `bmx_scores` request. `cache.bike` is the vehicle
the table is for (`""` = every vehicle), `cache.course` the course its times are on.
`BMX.ScoresCache(id)` returns the last one for a vehicle, and `BMX.Scores.Request(id, maxAge)` asks for it when it is older
than that many seconds: call it for as long as you show the table.


## Commands

| Command | |
|---|---|
| `bmx_scores` (client) | The panel: top ten of each stat for this map. |
| `bmx_scores_reset` (superadmin) | Wipe this map's scores. |
| `bmx_game_start skate\|attack\|mambo [bot]` | Open a lobby; the host runs it again to begin. |
| `bmx_game_start trial [course]` | The same for a time trial, where `bmx_trials` is 1. In chat `/trial [course]`. |
| `bmx_course start\|check\|finish [width]` | Admin ("BMX - Courses"): mark a gate where you are, facing the way you face. |
| `bmx_course loop`, `undo`, `save <name>`, `delete <name>` | ...no finish but the start again; take one back; keep it; remove it and its times. |
| `bmx_course list`, `show <name>`, `hide` | Anybody: the courses here, and one's gates. |
| `bmx_trials 1`, `bmx_trial_minutes 5` | Time trials on (off by default), and how long one lasts. |
| `bmx_trial_gates 0` (client) | Do not draw the gates. |
| `bmx_game_join`, `bmx_game_leave`, `bmx_game_status` | |
| In chat: `/games`, `/skate`, `/attack`, `/mambo`, `/join`, `/leave` | The same, by the same rules. `/games` lists them, `/skate bot` seats the trick bot, `!` works as `/`. |
| `bmx_games_admin_only 1` | Only admins may start a game. |
| `bmx_leaderboard_set <stat\|all> [vehicle]` | Admin: on the leaderboard sign you are looking at. No vehicle = every one. |

Scores are saved to `data/bmx/scores/<map>.json`: the top ten of each stat, per
bike (times per course too, as `time@<course>`), written at most every 30 seconds and on shutdown.
