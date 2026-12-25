# BMX (Mode)

The gamemode for the **BMX** vehicle addon: `gamemodes/bmx`, shown in the
gamemode list as **BMX (Mode)**. It derives from sandbox, so the spawn menu,
the physgun and the BMX park-piece tool all still work, and adds what a BMX
server plays:

- **Games**: SKATE, Trick Attack and Combo Mambo. Type `/games` in chat
  (`/skate`, `/attack`, `/mambo`, `/join`, `/leave`), or `bmx_game_start ...`.
- **Time trials** (`/trial`): ride a course of gates against the clock. Off until
  an admin marks a course out and turns them on: see "Time trials" below.
- **Scores**: personal bests per player, per vehicle, per map, and a leaderboard
  sign (`bmx_scores`, `bmx_leaderboard_set`).
- **The trick bot**: `bmx_bot_spawn`, Peter Griffin by default.

## Official server

**Petopia**, Peter Griffin's Garry's Mod server, is the official BMX server:

    connect gmod.naliwajka.com:27015

Paste that into the Garry's Mod console (~), or find "Petopia" in the server
browser. Type `/vote bmx` in chat to switch it to BMX.

Found a bug or have an idea? [Open an issue on GitHub](https://github.com/StevenNaliwajka/gmod-bmx-mode/issues).

## The three pieces

| Piece | Repository | What it is |
|---|---|---|
| **BMX** | [gmod-bmx](https://github.com/StevenNaliwajka/gmod-bmx) | The vehicle mod (Workshop 3814420080). Bikes, physics, tricks, combos, park pieces, cameras, replays. Works on any gamemode. |
| **BMX (Mode)** | [gmod-bmx-mode](https://github.com/StevenNaliwajka/gmod-bmx-mode) (this) | The gamemode. |
| **petopia_bmx_fall** | [petopia_bmx_fall](https://github.com/StevenNaliwajka/petopia_bmx_fall) | The map: an original BSP of the park, plus its city. |

This gamemode **needs the BMX addon** (1.1.0 or later) and uses only its
public API: the `BMX_*` hooks, `BMX.Settings`, `BMX.AddPrivilege`,
`BMX.Launch` and `BMX.Test`. Without the addon it loads and says so, and does
nothing else. It plays on any map; `bmx.txt` suggests it for
`petopia_bmx_fall` and `gm_skatepark`.

## Layout

```
gamemodes/bmx/bmx.txt                       the gamemode's manifest (base sandbox)
gamemodes/bmx/gamemode/shared.lua           GM table, DeriveGamemode, the file lists
gamemodes/bmx/gamemode/init.lua, cl_init.lua
gamemodes/bmx/gamemode/sh_text.lua          text in the player's language (the addon's BMX.L and BMX.Tell); plain English on an addon before 1.5
gamemodes/bmx/gamemode/lang/zh_cn.lua       the gamemode's Simplified Chinese, a draft
gamemodes/bmx/gamemode/sh_settings.lua      its rows in the addon's Options > BMX, and "BMX - Bot"
gamemodes/bmx/gamemode/sh_games.lua         the chat words for them: /games, /skate, /join...
gamemodes/bmx/gamemode/sv_games.lua         the game runner; the games themselves are in games/
gamemodes/bmx/gamemode/games/               skate.lua (SKATE), attack.lua (Trick Attack), mambo.lua (Combo Mambo), trial.lua (Time Trial)
gamemodes/bmx/gamemode/sh_trial.lua         what a course, a gate and a run are, and when a gate is crossed
gamemodes/bmx/gamemode/sv_trial.lua         marking courses out (bmx_course), saved to data/bmx/courses/<map>.json
gamemodes/bmx/gamemode/cl_trial.lua         the gates in the world and the lap clock
gamemodes/bmx/gamemode/sv_scores.lua        personal bests, saved to data/bmx/scores/<map>.json
gamemodes/bmx/gamemode/sv_bot.lua           the trick bot
gamemodes/bmx/gamemode/sv_board_bot.lua     ...its skateboard tricks (when the addon has the skateboard)
gamemodes/bmx/gamemode/sv_botride.lua       ...what it can ride, and which tricks each vehicle can do
gamemodes/bmx/gamemode/sv_botnav.lua        ...routed on the navmesh (the addon's bmx_nav_build)
gamemodes/bmx/gamemode/sv_botmap.lua        ...riding the map as it is: its ramps and ledges, found once per map
gamemodes/bmx/gamemode/sv_botavatar.lua     ...its picture (bmx_bot_avatar); cl_botavatar.lua draws it
gamemodes/bmx/gamemode/sv_autoride.lua      the addon's auto ride (O), driven by the bot's brain
gamemodes/bmx/gamemode/sv_tidy.lua          clears away what players spawned and left alone (not signs, cams or a loaded park)
gamemodes/bmx/gamemode/sv_test_cases.lua    the mode's cases in the addon's headless suite (bmx_test bot_*, skate_*, trial_*)
gamemodes/bmx/gamemode/cl_games.lua, cl_scores.lua
gamemodes/bmx/entities/entities/bmx_leaderboard/
```

## Running it

First the BMX addon: subscribe to
[BMX on the Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3814420080)
(item 3814420080; a server adds it to its `host_workshop_collection`), or clone
<https://github.com/StevenNaliwajka/gmod-bmx> into `garrysmod/addons/gmod-bmx`.

On a server with the BMX addon installed, put this repository's `gamemodes/bmx`
into `garrysmod/gamemodes/` (or the whole repository into `garrysmod/addons/`)
and start with `+gamemode bmx`. Clients get the Lua from the server; they need
the BMX addon from the Workshop.

## Tests

    lua5.1 tests/run.lua

runs this repository's tests on the BMX addon's offline harness: the addon's
GMod shim boots the real addon, then this gamemode on top. It finds the addon
at `$BMX_ADDON`, else `../gmod-bmx`, else `tests/.addon`, so clone the addon
beside this repository first:

    git clone https://github.com/StevenNaliwajka/gmod-bmx ../gmod-bmx

The cases that need a real server (the bot, SKATE, time trials) run with the addon's
headless suite (`bmx_test bot_*`, `skate_*`, `trial_*`) on a server where this gamemode is on.

## Time trials

An admin marks a course out by riding or walking it, each gate put where they
are and facing the way they face, then turns the game on:

```
bmx_course start            the start gate, here (add a width in units: start 300)
bmx_course check            a checkpoint, as many as you like (24 gates in all)
bmx_course finish           the finish, or  bmx_course loop  to lap through the start
bmx_course save hill        kept for this map; undo, list, show, hide and delete work too
bmx_trials 1                (server) off until you turn it on
```

`/trial` then opens a lobby, `/trial hill` on that course. For
`bmx_trial_minutes` (5) everybody rides it as often as they like and the fastest
run wins. The clock starts at the start gate and stops at the finish, worked out
between server ticks, so the tickrate does not change a time. A crash is counted
as a fault and adds nothing; another vehicle, noclip or a teleport ends the run.
Fastest times are kept per course and vehicle, on the scores window and the
leaderboard sign, lowest first.

## The trick bot

An admin (or the server console) can put a bot rider on a bike that rides
around and does tricks on its own:

```
bmx_bot_spawn [vehicle]               a bot where you are looking, on stock, cruiser, skateboard...
bmx_bot_trick Backflip                every bot does that trick next
bmx_bot_status                        what each bot has tried and landed
bmx_bot_remove                        every bot rider gone, with its bikes and ramps
bmx_bot_map                           the ramps and ledges it found on this map, and its show here
```

`bmx_bot_auto 1` (server config) keeps one riding the whole time, with no
admin needed: the server spawns it at a spawn point whenever a player is on,
puts it back if it is removed, takes it away when the last player leaves, and
never lets it take the last free player slot. Only the riders it spawned
itself are counted, so an admin's `bmx_bot_spawn` bots are left alone.

It works through Bunny Hop, Wheelie, Stoppie, Combo, Backflip, Frontflip,
Barrel Roll, 360, Crank Grind, Double Peg Grind, Tailwhip, Barspin and the
poses (Superman, No-Hander, Can-Can, X-Up, Tabletop, Turndown), announces each
landing in chat, and gets back on after a crash. It drives the bike exactly the
way a player's keys do, and each trick counts only if the addon's own scoring
pays it.

**Auto ride.** Any player riding a bike can press `O` (the addon's auto ride
key; also `bmx_autoride`, or the button in the `/bike` window) and the bot's
own brain takes their bike, with them on it: the same routes, ramps, rails and
show of tricks as Peter, getting unstuck and back on after a fall the same way.
`O` again, or any ride key, and the bars are theirs on that keypress. It is
quiet (no chat line per trick), never counts towards scores, is not allowed
during a game the player is in, and takes only what the bot can ride: bikes
with the bike's controls and the skateboard, and there only the tricks that
vehicle can do. One it cannot ride (the scooter, the skates, the unicycle, the
penny-farthing, the tandem, the dirt bike) is refused, by auto ride and by
`bmx_bot_spawn` alike. In SKATE the bot comes on what the host is on. `bmx_autoride_allow 0` (server)
turns it off.

**It rides the map as it is.** By default the bot puts nothing down: it jumps
the map's own ramps and grinds the map's own ledges. Once per map it looks the
park over (`bmx_bot_map` lists what it found): ramp faces of 12-40 degrees that
end in a deck to land on (a funbox's sides), with a straight run-up in front,
and long ledges a bunny hop reaches (10-32 u high, like a planting bed's kerb).
It takes them in turn, so the show goes round the whole park, and learns
from each one: the air a ramp actually gives, and how far a ledge's hop came
down to one side. **A trick the map has nothing for is left out of the show**
rather than tried and missed: a funbox gives about 0.85 s of air, which is a
whip, a bar spin or a pose but not a flip, a roll or a 360 (those need 1.1 s
or more), and a crank grind needs a pipe a hop reaches. On petopia_bmx_fall
that is thirteen tricks off eight funbox faces and seven kerbed beds.
`bmx_bot_props 1` lets it put its own kicker or rail down where the map has
none (and so do the whole list); it takes them away afterwards.
Every trick is a case in the headless suite (`bmx_test bot_*`), ridden on a
real server (on gm_flatgrass, with its own kicker and rail).

`bmx_bot_name` (default `Peter Griffin`) and `bmx_bot_model` name and dress
it. **The model is not part of this addon**, which ships no content that is
not its own: mount a player model on your server (from the Workshop, say) and
point `bmx_bot_model` at it. Players need it too, so add the Workshop item
with `resource.AddWorkshop`.


**On a navmesh** (the addon's `bmx_nav_build` makes one; a map can ship its
`maps/<map>.nav`), the bot routes round the park instead of riding straight
at things: an A* path with the corners taken slow, replanned once if it gets
stuck. It picks its ramps from every launch on the map, by height and angle,
by how far they are on the mesh, by how recently it used them, and by what
they have actually done for it -- a ramp it has missed off more often than it
has landed off is dropped (and with `bmx_bot_props 1` it then puts a kicker
down on the best long runway the mesh knows instead). Its routes keep a bike's
width off kerbs and pillars. Flat tricks and rails get a catalogued runway
it can ride straight into, along the park's axes where it can.
`bmx_bot_nav 0` turns all of this off.

`bmx_bot_avatar` gives bot riders a picture: an https link to a PNG or JPG
(or a material path). Every scoreboard draws it over the bot's blank Steam
avatar, and a card with it pops up as the bot joins. Like the model, the
picture is not part of this gamemode: host one and point the setting at it.

## License

MIT (see [LICENSE](LICENSE)).
