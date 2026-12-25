--[[--------------------------------------------------------------------------
    gamemodes/bmx/gamemode/sv_test_cases.lua

    The mode's cases for the BMX addon's headless suite (the addon's
    lua/bmx/sv_test.lua: bmx_test, or by name: bot_*, skate_*, trial_*). They
    register with the addon's BMX.Test the same way the addon's own cases do,
    so they run on a real server with the gamemode on.
----------------------------------------------------------------------------]]

local T = BMX.Test
if not T or not T.Case then return end


--------------------------------------------------------------------------
-- THE BOT (sv_bot.lua): every trick in its list, on a real server, judged by
-- the addon's own scoring rather than by what the bot thinks it did.
--
-- The bot is attached to the harness's own scripted rider and bike, so these
-- run exactly like any other case. Each trick finds its own room on the map,
-- its own launch (or puts a kicker down), and rides there itself.
--
-- PROPS ALLOWED HERE. The suite runs on gm_flatgrass, which has nothing to
-- jump or grind: these cases measure the bot's riding, so they let it put its
-- kicker and rail down (bmx_bot_props is 0 on a real server: there it rides
-- the map as it is, sv_botmap.lua; botmap_props_off below checks that).
--------------------------------------------------------------------------
local function botTrick(ctx, name, opts)
    opts = opts or {}
    local brain = BMX.Bot.Attach(ctx.bot, ctx.bike, {
        quiet = true, home = ctx.ground,
        allowSpawnRamp = opts.allowSpawnRamp ~= false, allowFindRamp = opts.allowFindRamp,
    })
    -- WITHIN TWO ATTEMPTS, as the bot's own show allows (it retries a miss).
    -- A real park and real physics vary run to run by a few units -- a grind's
    -- landing, a run-in's speed -- and one attempt measured that variance more
    -- than the bot. Both attempts are logged; two misses still fail the case.
    local result
    for attempt = 1, opts.attempts or 2 do
        result = nil
        BMX.Bot.Perform(brain, name, function(ok, why) result = { ok = ok, why = why } end)
        ctx:waitUntil(function() return result ~= nil end, opts.timeout or 70, name .. " finished")
        ctx:log(string.format("attempt %d: %s", attempt, result and (result.ok and "landed" or ("missed: " .. tostring(result.why))) or "no result"))
        if result and result.ok then break end
        -- Back on the bike before trying again.
        ctx:waitUntil(function() return IsValid(ctx.bike) and ctx.bike:GetDriver() == ctx.bot end, 12, "back on the bike")
    end
    for _, line in ipairs(brain.log) do ctx:log(line) end
    BMX.Bot.Detach(brain)
    ctx:input({})
    return result, brain
end

-- The tricks the bot does not land on a real server yet: run by name while
-- they are worked on, out of the full run until they pass. EMPTY THIS.
local BOT_WIP = {}
BMX.Bot.WIP = BOT_WIP

-- A grind is a hop onto a 2.8 u pipe from a bike that weaves a few units:
-- the bot rides by rather than force a hop it will miss, and tries again, so
-- a grind gets the third attempt the show would give it too.
local ATTEMPTS = { ["Crank Grind"] = 3, ["Double Peg Grind"] = 3 }

for _, name in ipairs(BMX.Bot.TrickList) do
    local tries = ATTEMPTS[name] or 2
    T.Case("bot_" .. name:lower():gsub("[^%w]+", "_"), { timeout = 85 * tries, wip = BOT_WIP[name],
        desc = "the bot lands a " .. name .. " within " .. tries .. " attempts, by the scoring's own account" },
    function(ctx)
        local r = botTrick(ctx, name, { attempts = tries })
        ctx:ok(r and r.ok, name .. " landed: " .. tostring(r and r.why or "no result"))
        ctx:ok(IsValid(ctx.bike:GetDriver()), "and the rider is still on the bike")
    end)
end

-- THE BOT ON A SKATEBOARD (sv_board_bot.lua): its own three tricks, on the harness's
-- own board. Three attempts, as a grind on a bike gets: a board's 50-50 has to find a
-- rail by timing a pop over it.
if BMX.Vehicles.skateboard then
    for _, name in ipairs(BMX.Bot.BoardTrickList or {}) do
        T.Case("bot_board_" .. name:lower():gsub("[^%w]+", "_"), { vehicle = "skateboard", timeout = 255,
            desc = "the bot lands a " .. name .. " on a skateboard within 3 attempts, by the scoring's own account" },
        function(ctx)
            local r, brain = botTrick(ctx, name, { attempts = 3 })
            ctx:ok(r and r.ok, name .. " landed: " .. tostring(r and r.why or "no result"))
            ctx:ok(IsValid(ctx.bike:GetDriver()), "and the rider is still on the board")
            local paid
            for _, s in ipairs(brain.scored) do if BMX.Bot.SameTrick(s.name, name) then paid = s end end
            ctx:ok(paid, "and it was paid as one: " .. tostring(paid and paid.points))
        end)
    end
end

--------------------------------------------------------------------------
-- FRAME AND BAR SPINS, AND POSES (G03, G17): the bot commands them off the
-- ramp the way the flips are, and the addon's own scoring is the judge. A
-- whip that came down out of line, or a pose held into the landing, bails
-- (the bike would not be rideable / the rider has no hands), so a landed
-- trick with the rider still aboard is the whole claim.
--------------------------------------------------------------------------
T.Case("tailwhip_lands", { timeout = 170,
    desc = "off the ramp case, a tailwhip is commanded: it completes, scores, and the bike lands rideable" },
function(ctx)
    local r, brain = botTrick(ctx, "Tailwhip")
    ctx:ok(r and r.ok, "tailwhip landed: " .. tostring(r and r.why or "no result"))
    ctx:ok(IsValid(ctx.bike:GetDriver()), "and the rider is still on the bike")
    local whip = brain.scored and brain:scoredSince(0, "Tailwhip")
    ctx:ok(whip and whip.points >= 600, "paid at least one turn's 600: " .. tostring(whip and whip.points))
    local a, b = BMX.PartsOffLine(ctx.bike.st)
    ctx:ok(a < 0.01 and b < 0.01, "and the frame is back in line (" .. tostring(a) .. ")")
end)

T.Case("superman_backflip_lands", { timeout = 170,
    desc = "off the ramp case, a backflip with a superman held through it: one compound trick, landed" },
function(ctx)
    local r, brain = botTrick(ctx, "Superman Backflip")
    ctx:ok(r and r.ok, "Backflip Superman landed: " .. tostring(r and r.why or "no result"))
    ctx:ok(IsValid(ctx.bike:GetDriver()), "and the rider is still on the bike")
    local c = brain:scoredSince(0, "Backflip Superman")
    ctx:ok(c and c.points > 500, "paid as both, with a compound bonus: " .. tostring(c and c.points))
end)

T.Case("bot_finds_a_ramp_in_the_world", { timeout = 170,
    desc = "with no kicker of its own allowed, the bot finds a ramp it was not told about and flips off it" },
function(ctx)
    -- A plain tilted plate, put down the way a map's ramp or a player's prop
    -- would be -- not through BMX.SpawnKicker, so nothing about it is known to
    -- the bot except what its traces find.
    local yaw, best = 0, 0
    for k = 0, 7 do
        local len = BMX.Launch.Runway(ctx.ground, BMX.Launch.DirOf(k * 45), 1800, { filter = { ctx.bike, ctx.bot } })
        if len > best then yaw, best = k * 45, len end
    end
    if best < 1700 then
        ctx:log(string.format("no 1700 u straight on %s to put a test ramp on (best %.0f): " ..
            "this case is for open ground, and is not run here", game.GetMap(), best))
        return
    end
    local dir = BMX.Launch.DirOf(yaw)
    -- A long, gentle ramp, the kind a park has: two big plates end to end at
    -- 14 degrees. (A short steep plate was tried first, and correctly turned
    -- down: it cannot give the air a flip needs.)
    local plates = {}
    local L = 379.6
    for i = 0, 1 do
        local plate = ents.Create("prop_physics")
        plate:SetModel("models/hunter/plates/plate8x8.mdl")
        local f = ctx.ground + dir * (650 + i * L * math.cos(math.rad(14))) + Vector(0, 0, i * L * math.sin(math.rad(14)))
        local centre, ang = BMX.Launch.KickerGeometry(f, yaw, L, 3.4, math.rad(14))
        plate:SetPos(centre)
        plate:SetAngles(ang)
        plate:Spawn()
        local pp = plate:GetPhysicsObject()
        if IsValid(pp) then pp:SetPos(centre) pp:SetAngles(ang) pp:EnableMotion(false) end
        plates[#plates + 1] = plate
    end
    local plate = plates[1]
    ctx:wait(0.2)
    ctx:log(string.format("plate put %.0f deg off, %.0f u of runway that way", yaw, best))

    local r, brain = botTrick(ctx, "Backflip", { allowSpawnRamp = false })
    local found = false
    for _, line in ipairs(brain.log) do if line:find("found a launch", 1, true) then found = true end end
    ctx:ok(found, "it found the plate with its own traces")
    ctx:ok(r and r.ok, "and backflipped off it: " .. tostring(r and r.why))
    for _, p in ipairs(plates) do SafeRemoveEntity(p) end
end)

T.Case("bot_spawns_named_and_dressed", { rider = false, timeout = 40,
    desc = "bmx_bot_spawn's bot has its name and model, sits on its bike, and rides" },
function(ctx)
    local oldName, oldModel = GetConVar("bmx_bot_name"):GetString(), GetConVar("bmx_bot_model"):GetString()
    RunConsoleCommand("bmx_bot_name", "BMX Show Bot")
    RunConsoleCommand("bmx_bot_model", "models/player/kleiner.mdl")
    ctx:wait(0.2)
    local b, err = BMX.Bot.Spawn(ctx.ground + Vector(0, 300, 0), 0)
    if not ctx:ok(b ~= nil, "spawned: " .. tostring(err)) then return end
    b.show = false
    ctx:wait(0.5)
    ctx:ok(b.ply:Nick() == "BMX Show Bot", "named by bmx_bot_name: " .. b.ply:Nick())
    ctx:ok(b.ply:GetModel() == "models/player/kleiner.mdl", "dressed by bmx_bot_model: " .. b.ply:GetModel())
    ctx:ok(b.bike:GetDriver() == b.ply, "sitting on its own bike")
    local result
    BMX.Bot.Perform(b, "Bunny Hop", function(ok, why) result = { ok = ok, why = why } end)
    ctx:waitUntil(function() return result ~= nil end, 25, "the hop finished")
    ctx:ok(result and result.ok, "and it rides: a bunny hop, " .. tostring(result and result.why))
    local bike, ply = b.bike, b.ply
    BMX.Bot.Detach(b)
    SafeRemoveEntity(bike)
    if IsValid(ply) then ply:Kick("test over") end
    RunConsoleCommand("bmx_bot_name", oldName)
    RunConsoleCommand("bmx_bot_model", oldModel)
end)

--------------------------------------------------------------------------
-- A GAME OF SKATE (sv_games.lua, bmx/games/skate.lua) between two bots: the
-- whole path on a real server -- bots invited to a lobby, the setter sent off
-- to land something, the scoring's own BMX_TrickLanded setting the trick, the
-- other bot sent after the same one, a letter for a miss -- to a result with
-- no Lua errors. It does not assert WHO wins, only that the game gets there:
-- two bots on a real map are not a deterministic match.
--
-- One letter ("S") so the first miss ends it, and generous clocks because a
-- bot has to ride to a ramp first (the bot_* cases above allow 90 s for one).
--------------------------------------------------------------------------
local function skateWithBots(ctx, ride)
    local G = BMX.Games
    if not ctx:ok(G and G.defs.skate, "the SKATE game is registered") then return end
    local a, why = BMX.Bot.Spawn(ctx.ground + Vector(0, 400, 0), 0, ride)
    local b = BMX.Bot.Spawn(ctx.ground + Vector(0, -400, 0), 0, ride)
    if not ctx:ok(a and b, "two bots spawned: " .. tostring(why)) then return end
    for _, bot in ipairs({ a, b }) do
        ctx:ok(bot.bike.BikeID == ride, "on a " .. ride .. ": " .. tostring(bot.bike.BikeID))
        bot.show = false                     -- they play, they do not put on their show
        bot.ply.BMXGameBot = true
    end
    ctx:wait(0.5)

    local ended, letters = nil, 0
    hook.Add("BMX_GameEnded", "BMX.Test.Skate", function(_, r) ended = r end)
    hook.Add("BMX_GameLetter", "BMX.Test.Skate", function() letters = letters + 1 end)

    local game = G.Start("skate", nil, { letters = "S", setTime = 60, tryTime = 60 })
    if not ctx:ok(game, "a lobby opened") then return end
    game.guests = { a.ply, b.ply }
    ctx:ok(game:Join(a.ply) and game:Join(b.ply), "both joined")
    ctx:ok(game:Begin(), "and it began")

    -- What the game said, in order: a set and a follow are its own words.
    local said = {}
    local say = game.Say
    game.Say = function(g, ...) said[#said + 1] = BMX.L(...) return say(g, ...) end
    local function heard(pat) for _, m in ipairs(said) do if m:find(pat) then return m end end end

    -- A TRICK SET AND FOLLOWED, on the game's own clocks. Then, since two bots that
    -- both land a Stoppie every time can trade them for as long as there is time
    -- (they did, once a seated rider's tricks counted: 2026-11-09), the try clock is
    -- cut to 2 s: the next follower runs out of time, takes the letter, and the game
    -- must end on it.
    ctx:waitUntil(function() return ended ~= nil or (heard(" set the ") and
        (heard(" landed it") or letters > 0)) end, 200, "a trick set and followed")
    ctx:log("set: " .. tostring(heard(" set the ")) .. "; followed: " .. tostring(heard(" landed it") or (letters > 0 and "a letter")))
    ctx:ok(heard(" set the "), "a trick was set")
    local set = (heard(" set the ") or ""):match(" set the (.+)$")
    ctx:ok(set and BMX.Bot.CanDo(BMX.Vehicles[ride], set) ~= false, "one a " .. ride .. " can do: " .. tostring(set))
    ctx:ok(heard(" landed it") or letters > 0, "and followed: landed, or a letter")
    game.tryTime = 2
    ctx:waitUntil(function() return ended ~= nil end, 150, "the game reached a result")
    ctx:log(string.format("SKATE result: winner %s, %d letter(s), state %s",
        ended and IsValid(ended.winner) and ended.winner:Nick() or "none", letters, game.state))
    ctx:ok(game.state == "done", "state is done")
    ctx:ok(ended and #ended.ranking == 2, "both are ranked")

    hook.Remove("BMX_GameEnded", "BMX.Test.Skate")
    hook.Remove("BMX_GameLetter", "BMX.Test.Skate")
    local bikes = { a.bike, b.bike }
    G.Retire(game)                           -- kicks the bots and takes their bikes
    for _, bike in ipairs(bikes) do SafeRemoveEntity(bike) end
end

T.Case("skate_game_with_bots", { rider = false, timeout = 380,
    desc = "two bots play SKATE to a result: a trick set, followed, and a letter or a win" },
function(ctx) skateWithBots(ctx, "stock") end)

T.Case("skate_game_with_board_bots", { rider = false, timeout = 380,
    desc = "the same on two skateboards: the bot comes on a board, and what it sets is a board trick" },
function(ctx) skateWithBots(ctx, "skateboard") end)

--------------------------------------------------------------------------
-- A TIME TRIAL (games/trial.lua) on a real server: three gates across the straight the
-- harness found, the harness's own rider through them at full pedal, and the time the
-- game gives held against the bike's own position tick by tick. What the offline suite
-- cannot say is whether the engine's positions and its clock belong to one another.
--
-- The course is put in the list by hand and taken out again: nothing of it is written
-- to the server's courses, and a scripted rider writes nothing to its scores.
--------------------------------------------------------------------------
T.Case("trial_times_a_ride", { timeout = 60,
    desc = "three gates on the straight: a ride through them is timed to within a tick of the bike's own path, and a crash is a fault" },
function(ctx)
    local G, Tr = BMX.Games, BMX.Trial
    local wasOn, wasCurrent = GetConVar("bmx_trials"):GetString(), Tr.current
    local X = { 120, 330, 540 }
    local gates = {}
    for i, x in ipairs(X) do
        gates[i] = { x = ctx.ground.x + x, y = ctx.ground.y, z = ctx.ground.z, yaw = 0, half = 200 }
    end
    local course, why = Tr.Course({ name = "headless", gates = gates })
    if not ctx:ok(course, "a course: " .. tostring(why)) then return end
    RunConsoleCommand("bmx_trials", "1")
    ctx:waitUntil(Tr.On, 3, "time trials to be on")
    Tr.courses[#Tr.courses + 1] = course
    Tr.current = course.name                     -- already the current one: nothing to save

    local game, no = G.Start("trial", nil, { arg = course.name })
    if ctx:ok(game, "a lobby opened: " .. tostring(no)) then
        ctx.bot.BMXGameBot = true                -- invited: a scripted rider counts for this game
        ctx:ok(game:Join(ctx.bot) and game:Begin(), "joined and begun")
        -- The case's own stopwatch: where the bike is each tick, and the line between two.
        local mine, px, pt = {}, nil, nil
        hook.Add("Think", "BMX.Test.Trial", function()
            if not IsValid(ctx.bike) then return end
            local x, now = ctx.bike:GetPos().x - ctx.ground.x, CurTime()
            if px and now > pt then
                for i, gx in ipairs(X) do
                    if not mine[i] and px < gx and x >= gx then mine[i] = pt + (now - pt) * (gx - px) / (x - px) end
                end
            end
            px, pt = x, now
        end)
        ctx:input({ throttle = 1 })
        ctx:waitUntil(function() return game.runs[ctx.bot].started ~= nil end, 15, "the start gate")
        hook.Run("BMX_Crashed", ctx.bike, ctx.bot, "test", 0)
        ctx:waitUntil(function() return game.best[ctx.bot] ~= nil end, 25, "the finish")
        hook.Remove("Think", "BMX.Test.Trial")
        ctx:input({ brakeRear = 1 })
        local best = game.best[ctx.bot]
        if ctx:ok(best and mine[1] and mine[3], "timed") then
            local real = mine[3] - mine[1]
            ctx:log(string.format("the game says %.2f s, the bike's own path %.4f s; a tick is %.4f", best.secs, real, engine.TickInterval()))
            ctx:ok(math.abs(best.secs - real) < 0.02, "the same time to a hundredth or so")
            ctx:ok(best.faults == 1, "with its one fault: " .. best.faults)
        end
        for _, e in ipairs(BMX.Scores.Top("time", nil, course.name)) do
            ctx:ok(false, "a scripted rider is on the leaderboard: " .. tostring(e.name))
        end
        ctx.bot.BMXGameBot = nil
        G.Retire(game)
    end

    for i, c in ipairs(Tr.courses) do if c == course then table.remove(Tr.courses, i) break end end
    Tr.current = wasCurrent
    RunConsoleCommand("bmx_trials", wasOn)
end)

T.Case("trial_course_survives_the_disk", { rider = false, timeout = 20,
    desc = "a course saved and read back through the engine's own JSON is the same course, a number for a name included" },
function(ctx)
    local Tr = BMX.Trial
    local dir, courses, current = Tr.Dir, Tr.courses, Tr.current
    Tr.Dir, Tr.courses, Tr.current = "bmx/test_courses", {}, nil
    local g = ctx.ground
    local ok, why = Tr.Put({ name = "2026", loop = true, gates = {
        { x = g.x, y = g.y, z = g.z, yaw = 359.9, half = 96 },
        { x = -12345.6, y = 0.1, z = 77.7, yaw = 90.5, half = 32 } } })
    ctx:ok(ok, "saved: " .. tostring(why))
    Tr.Load()
    local c = Tr.Get("2026")
    if ctx:ok(c, "read back under its name") then
        ctx:ok(c.loop == true and #c.gates == 2, "a loop of two gates")
        local b = c.gates[2]
        ctx:ok(math.abs(b.x + 12345.6) < 0.05 and math.abs(b.y - 0.1) < 0.05 and math.abs(b.yaw - 90.5) < 0.05,
            string.format("where they were put: %.2f %.2f, %.2f", b.x, b.y, b.yaw))
    end
    file.Delete(Tr.Path())
    Tr.Dir, Tr.courses, Tr.current = dir, courses, current
end)

--------------------------------------------------------------------------
-- THE MAP AS IT IS (sv_botmap.lua): with props off -- the default -- the bot
-- puts nothing down. On a flat map that is a miss for an air trick, and the
-- world is left as it was.
--------------------------------------------------------------------------
T.Case("botmap_props_off", { timeout = 120,
    desc = "with props off the bot puts no kicker or rail down: on a map with nothing to jump, the tailwhip is a miss and no prop appears" },
function(ctx)
    local before = #ents.FindByClass("prop_physics")
    local r, brain = botTrick(ctx, "Tailwhip", { allowSpawnRamp = false, attempts = 1 })
    ctx:ok(brain and not brain.allowSpawnRamp, "the brain was not allowed props")
    ctx:ok(#ents.FindByClass("prop_physics") == before, "no prop put down (" .. before .. " before, " ..
        #ents.FindByClass("prop_physics") .. " after)")
    if BMX.Bot.Map and BMX.Bot.Map.cat and #BMX.Bot.Map.cat.faces == 0 then
        ctx:ok(r and not r.ok, "nothing on this map for it: a miss (" .. tostring(r and r.why) .. ")")
    end
end)
