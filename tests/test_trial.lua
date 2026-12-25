--[[--------------------------------------------------------------------------
    Time trials (sh_trial.lua, sv_trial.lua, games/trial.lua, cl_trial.lua):
    when a gate counts and to what moment, marking a course out and keeping it,
    a whole game with its faults and its voided runs, the times table where the
    lowest wins, and what the rider's screen shows.
----------------------------------------------------------------------------]]

local F = require("lib.fixture")

local PATH = "bmx/courses/gm_flatgrass.json"

-- START at x = 0, gate 1 at 500, FINISH at 1000, all ridden along +x.
local function line(name, loop)
    return { name = name or "hill", loop = loop, gates = {
        { x = 0, y = 0, z = 0, yaw = 0, half = 96 },
        { x = 500, y = 0, z = 0, yaw = 0, half = 96 },
        not loop and { x = 1000, y = 0, z = 0, yaw = 0, half = 96 } or nil,
    } }
end

local function setup(opts)
    local sv = F.server(opts)
    local E = sv.env
    E.GetConVar("bmx_trials"):SetString("1")
    return sv, E, E.BMX.Trial, E.BMX.Games
end

local function heard(ply, words)
    local n = 0
    for _, l in ipairs(ply._chat or {}) do if l:find(words, 1, true) then n = n + 1 end end
    return n
end

-- A player on a bike that is wherever `at(t)` says it is: the ride is exact, so what is
-- measured is the timing and not the plant.
local function rider(sv, name, at, class)
    local bike = F.bike(sv, class)
    local ply = F.rider(sv, bike, { name = name })
    bike.GetPos = function() return sv.env.Vector(at(sv.world.time)) end
    return ply, bike
end

-- Straight along x at `speed`, from x0, setting off at t0.
local function along(speed, x0, t0)
    return function(t) return x0 + speed * math.max(0, t - (t0 or 0)), 0, 14 end
end

local function game(sv, ...)
    local G = sv.env.BMX.Games
    local p = { ... }
    local g, why = G.Start("trial", p[1])
    T.ok(g, "opened: " .. tostring(why))
    for i = 2, #p do g:Join(p[i]) end
    local ok, no = g:Begin()
    T.ok(ok, "began: " .. tostring(no))
    return g
end

--------------------------------------------------------------------------
-- Gates and the clock, on plain numbers
--------------------------------------------------------------------------
T.test("trial: a gate counts the right way, between its posts and under its bar, and no other way", function()
    local _, _, Tr = setup()
    local g = Tr.Gate(100, 0, 10, 0, 96)
    T.eq(Tr.Cross(g, 90, 0, 20, 110, 0, 20), 0.5, "through it, and half way along")
    T.eq(Tr.Cross(g, 110, 0, 20, 90, 0, 20), nil, "backwards")
    T.eq(Tr.Cross(g, 80, 0, 20, 90, 0, 20), nil, "not there yet")
    T.eq(Tr.Cross(g, 110, 0, 20, 120, 0, 20), nil, "past it already")
    T.ok(Tr.Cross(g, 90, 95, 20, 110, 95, 20), "just inside a post")
    T.eq(Tr.Cross(g, 90, 97, 20, 110, 97, 20), nil, "just outside it")
    T.eq(Tr.Cross(g, 90, -97, 20, 110, -97, 20), nil, "either side")
    T.eq(Tr.Cross(g, 90, 0, 200, 110, 0, 200), nil, "over the top")
    T.eq(Tr.Cross(g, 90, 0, -60, 110, 0, -60), nil, "on a floor below")
    -- Turned: north is through, and its sides are east and west.
    local n = Tr.Gate(0, 0, 0, 90, 96)
    T.ok(Tr.Cross(n, 50, -10, 0, 50, 10, 0), "a gate facing north")
    T.eq(Tr.Cross(n, -10, -5, 0, 10, -5, 0), nil, "ridden along is not through")
    -- A tick that stops on the line and one that starts there are one crossing.
    T.ok(Tr.Cross(g, 90, 0, 0, 100, 0, 0) and not Tr.Cross(g, 100, 0, 0, 110, 0, 0), "once, not twice or never")
end)

T.test("trial: the same ride takes the same time at 33, 66 and 100 ticks", function()
    local times = {}
    for _, rate in ipairs({ 33, 66, 100 }) do
        local sv, E, Tr = setup({ dt = 1 / rate })
        Tr.Put(line())
        -- Setting off and speeding up, through the gates off any tick's beat.
        local ply = rider(sv, "Ann", function(t) return -137.3 + 90 * t + 21 * t * t, 10 * math.sin(t), 14 end)
        local g = game(sv, ply)
        local got
        local ev = g.Event
        g.Event = function(self, kind, when, secs, faults)
            if kind == "finish" then got = secs end
            return ev(self, kind, when, secs, faults)
        end
        sv:run(12, function() return got ~= nil end)
        T.ok(got, "finished at " .. rate)
        times[#times + 1] = got
        T.eq(#sv.errors, 0, table.concat(sv.errors, " | "))
    end
    -- x(t) = -137.3 + 90 t + 21 t^2: the times it is at 0 and at 1000.
    local function at(x) return (-90 + math.sqrt(8100 + 84 * (x + 137.3))) / 42 end
    local true_ = at(1000) - at(0)
    for i, t in ipairs(times) do
        T.ok(math.abs(t - true_) < 0.001, string.format("run %d: %.5f, really %.5f", i, t, true_))
    end
end)

T.test("trial: a missed gate is not a finish, and the start again is a new run", function()
    local _, _, Tr = setup()
    local c = Tr.Course(line())
    local said, run, t = {}, Tr.NewRun(), 0
    local x, y = -10, 0
    local function to(nx, ny)
        Tr.Step(run, c, t, x, y, 14, t + 1, nx, ny, 14, function(k, w, s) said[#said + 1] = k .. (s and string.format(" %.2f", s) or "") end)
        x, y, t = nx, ny, t + 1
    end
    to(10, 0)                    -- the start
    to(10, 200) to(700, 200)     -- round the outside of gate 1
    to(700, 0) to(1010, 0)       -- and through the finish
    T.eq(table.concat(said, ","), "start", "no finish without gate 1")
    T.eq(run.next, 2, "still looking for it")
    to(1010, 300) to(-10, 300) to(-10, 0)
    to(10, 0)
    T.eq(table.concat(said, ","), "start,start", "through the start again: a new clock")
    to(510, 0) to(1010, 0)
    T.ok(said[4] and said[4]:find("^finish"), "and all of it in order: " .. table.concat(said, ","))
    T.eq(run.started, nil, "the clock is stopped")
    -- One long tick through the lot is still in order, each at its own moment.
    said, run = {}, Tr.NewRun()
    Tr.Step(run, c, 0, -100, 0, 14, 1.2, 1100, 0, 14, function(k, w, s) said[#said + 1] = string.format("%s %.2f", k, s or w) end)
    T.eq(table.concat(said, ","), "start 0.10,gate 0.60,finish 1.00", "interpolated")
end)

T.test("trial: watching a rider makes no garbage, tick after tick", function()
    local _, _, Tr = setup()
    local c, run = Tr.Course(line()), Tr.NewRun()
    local function on() end
    local function ride(n)
        for i = 1, n do
            local x = i % 1200 - 100
            Tr.Step(run, c, i, x, 0, 14, i + 1, x + 1, 0, 14, on)
        end
    end
    ride(5000)
    collectgarbage() collectgarbage("stop")
    local before = collectgarbage("count")
    ride(20000)
    local made = collectgarbage("count") - before
    collectgarbage("restart")
    T.ok(made < 16, string.format("%.1f KB over 20000 ticks", made))
end)

T.test("trial: on a loop the start is the finish, and the next lap starts there", function()
    local _, _, Tr = setup()
    local c = Tr.Course(line("oval", true))
    local run, laps, starts = Tr.NewRun(), {}, 0
    local pts = { { -50, 0 }, { 50, 0 }, { 450, 0 }, { 550, 0 }, { 550, 400 }, { -50, 400 }, { -50, 0 }, { 50, 0 },
        { 450, 0 }, { 550, 0 }, { 550, 400 }, { -50, 400 }, { -50, 0 }, { 50, 0 } }
    for i = 2, #pts do
        Tr.Step(run, c, i - 1, pts[i - 1][1], pts[i - 1][2], 0, i, pts[i][1], pts[i][2], 0, function(k, _, s)
            if k == "finish" then laps[#laps + 1] = s elseif k == "start" then starts = starts + 1 end
        end)
    end
    T.eq(#laps, 2, "two laps")
    T.eq(starts, 3, "and into the third")
    T.eq(laps[1], 6, "six seconds round")
    T.eq(laps[2], 6, "and again, nothing lost between them")
end)

T.test("trial: a time is written in minutes, seconds and hundredths", function()
    local _, _, Tr = setup()
    T.eq(Tr.Format(32.449), "0:32.45", "to the nearest")
    T.eq(Tr.Format(59.996), "1:00.00", "over the minute, not 0:60.00")
    T.eq(Tr.Format(725.3), "12:05.30", "minutes")
    T.eq(Tr.Format(Tr.Round(32.4549)), "0:32.45", "what is kept is what is shown")
end)

--------------------------------------------------------------------------
-- Courses: marked out, kept, and read back with care
--------------------------------------------------------------------------
T.test("trial: an admin marks a course out where they ride, and it is there after a restart", function()
    local sv, E, Tr = setup()
    local a, b = sv:player("Admin"), sv:player("Bob")
    a._admin, a._superadmin = true, true
    local pos, yaw = E.Vector(0, 0, 0), 30
    a.GetPos = function() return pos end
    a.EyeAngles = function() return E.Angle(20, yaw, 0) end
    local function cmd(...) sv:command("bmx_course", a, ...) end

    sv:command("bmx_course", b, "start")
    T.eq(heard(b, "needs the \"BMX - Courses\" privilege"), 1, "not for everybody")
    cmd("check")
    T.eq(heard(a, "mark the start first"), 1, "in order")
    cmd("start", "300")
    pos = E.Vector(800, 20, 0) cmd("check")
    pos = E.Vector(900, 20, 0) cmd("check")
    cmd("undo")
    cmd("save", "hill")
    T.eq(heard(a, "it has no end yet"), 1, "not without a finish")
    pos, yaw = E.Vector(1600, 0, 0), 90
    cmd("finish")
    cmd("save", "Bad Name!")
    T.eq(#Tr.courses, 0, "nor under a name that is no name")
    cmd("save", "Hill")
    local c = Tr.Get("hill")
    T.ok(c, "saved, lower case")
    T.eq(#c.gates, 3, "three gates: one was taken back")
    T.eq(c.gates[1].half, 150, "as wide as asked")
    T.eq(c.gates[1].yaw, 30, "facing the way they faced")
    T.eq(c.gates[3].yaw, 90, "each its own way")
    T.eq(c.gates[2].x, 800, "where they stood")
    T.ok(sv.files[PATH], "written")

    -- On a bike it is the bike's heading and place, not where the rider looks.
    local bike = F.bike(sv, nil, E.Vector(0, 5000, 14))
    a:EnterVehicle(bike:GetPod())
    cmd("start")
    T.eq(Tr.drafts[a].gates[1].y, 5000, "the bike's place")
    T.ok(math.abs(Tr.drafts[a].gates[1].yaw) < 1 or Tr.drafts[a].gates[1].yaw > 359, "and heading")
    T.ok(Tr.drafts[a].gates[1].z < 2, "down on the ground: " .. Tr.drafts[a].gates[1].z)

    Tr.Load()
    T.eq(#Tr.courses, 1, "read back")
    T.eq(#Tr.Get("hill").gates, 3, "whole")
    T.eq(Tr.Get("hill").gates[2].x, 800, "with its numbers")
    T.eq(#sv.errors, 0, table.concat(sv.errors, " | "))
    sv:command("bmx_course", b, "list")
    T.eq(heard(b, "hill: 3 gates"), 1, "anybody may ask what there is")
    cmd("delete", "hill")
    T.eq(#Tr.courses, 0, "deleted")
end)

T.test("trial: a damaged file costs the damaged course and no other, and says so", function()
    local sv, E, Tr = setup()
    local function load(raw)
        sv.files[PATH], sv.errors = raw, {}
        while #sv.errors > 0 do table.remove(sv.errors) end
        Tr.Load()
        return #Tr.courses
    end
    local ok = '{"name":"good","gates":[{"x":0,"y":0,"z":0,"yaw":0,"half":96},{"x":9,"y":0,"z":0,"yaw":0,"half":96}]}'
    T.eq(load("not json {"), 0, "nonsense")
    T.eq(load('{"courses":7}'), 0, "the wrong shape")
    for what, bad in pairs({
        ["a gate off the world"] = '{"name":"x","gates":[{"x":1e9,"y":0,"z":0,"yaw":0,"half":96},{"x":9,"y":0,"z":0,"yaw":0,"half":96}]}',
        ["a gate a mile wide"] = '{"name":"x","gates":[{"x":0,"y":0,"z":0,"yaw":0,"half":90000},{"x":9,"y":0,"z":0,"yaw":0,"half":96}]}',
        ["a gate of words"] = '{"name":"x","gates":[{"x":"a","y":0,"z":0,"yaw":0,"half":96},{"x":9,"y":0,"z":0,"yaw":0,"half":96}]}',
        ["one gate"] = '{"name":"x","gates":[{"x":0,"y":0,"z":0,"yaw":0,"half":96}]}',
        ["no gates"] = '{"name":"x"}',
        ["a name that climbs"] = '{"name":"../x","gates":[]}',
        ["the same name again"] = ok,
        ["a number"] = "7",
    }) do
        T.eq(load('{"courses":[' .. ok .. "," .. bad .. "]}"), 1, what .. " is left out, the good one is not")
        T.ok(Tr.Get("good"), "the good one")
    end
    T.eq(E.BMX.Trial.Current().name, "good", "and it is the one that is played")
    local many = {}
    for i = 1, 60 do many[i] = (ok:gsub("good", "c" .. i)) end
    T.eq(load('{"courses":[' .. table.concat(many, ",") .. "]}"), Tr.MAX_COURSES, "no more than there may be")
end)

--------------------------------------------------------------------------
-- The game
--------------------------------------------------------------------------
T.test("trial: off until an admin turns it on: in no list, no chat word, and a command says how", function()
    local sv = F.server()
    local E = sv.env
    local G = E.BMX.Games
    E.BMX.Trial.Put(line())
    local p = sv:player("Ann")
    T.eq(E.GetConVar("bmx_trials"):GetDefault(), "0", "off as it ships")
    T.eq(G.ParseChat("/trial"), nil, "somebody talking")
    E.hook.Run("PlayerSay", p, "/games", false)
    T.eq(heard(p, "/trial"), 0, "not in the list")
    sv:command("bmx_game_start", p, "trial")
    T.eq(G.Active(), nil, "not started")
    T.eq(heard(p, "bmx_trials 1"), 1, "and the console says what turns it on")
    E.GetConVar("bmx_trials"):SetString("1")
    E.hook.Run("PlayerSay", p, "/games", false)
    T.eq(heard(p, "/trial  Time Trial"), 1, "in the list")
    T.eq(E.hook.Run("PlayerSay", p, "/trial", false), "", "a command")
    T.eq(G.Active() and G.Active().id, "trial", "and it opens")
end)

T.test("trial: a course is picked by name, changed while the lobby is open, and one that is not there is said", function()
    local sv, E, Tr, G = setup()
    local p = sv:player("Ann")
    p._admin, p._superadmin = true, true
    local function say(t) return E.hook.Run("PlayerSay", p, t, false) end
    say("/trial")
    T.eq(G.Active(), nil, "no course, no game")
    T.eq(heard(p, "no course on this map yet"), 1, "and why")
    Tr.Put(line("hill")) Tr.Put(line("run-2"))
    say("/trial nowhere")
    T.eq(heard(p, "no such course: nowhere. Here: hill, run-2"), 1, "what there is")
    say("/trial bot")
    T.eq(G.Active(), nil, "the trick bot does not race")
    T.eq(heard(p, "SKATE is its game"), 1, "and says so")
    say("/trial run-2")
    T.eq(G.Active().course.name, "run-2", "by name")
    say("/trial hill")
    T.eq(G.Active().state, "lobby", "still the lobby")
    T.eq(G.Active().course.name, "hill", "another course")
    say("/trial")
    T.eq(G.Active().state, "running", "the host again: begin")
    T.eq(Tr.Current().name, "hill", "and it is the one played next, too")
    Tr.Load()
    T.eq(Tr.Current().name, "hill", "after a restart as well")
end)

T.test("trial: lowest time wins, faults are counted, and the bests are filed by vehicle and course", function()
    local sv, E, Tr, G = setup()
    Tr.Put(line())
    local S = E.BMX.Scores
    local a = rider(sv, "Ann", along(200, -100, 1))
    local b, bbike = rider(sv, "Bob", along(250, -100, 1), "bmx_cruiser")
    local c = sv:player("Cat")                          -- never gets round
    local ended
    E.hook.Add("BMX_GameEnded", "t", function(_, r) ended = r end)
    local bests = {}
    E.hook.Add("BMX_NewBest", "t", function(p, stat, v, id) bests[#bests + 1] = p:Nick() .. " " .. stat .. " " .. v .. " " .. id end)
    E.GetConVar("bmx_trial_minutes"):SetString("1")
    local g = game(sv, a, b, c)
    sv:run(2.5)
    E.hook.Run("BMX_Crashed", bbike, b, "impact", 0.5)
    sv:run(8)
    T.eq(g.best[a].secs, 5, "1000 u at 200 u/s")
    T.eq(g.best[b].secs, 4, "and at 250")
    T.eq(g.best[b].faults, 1, "with a fault")
    T.eq(g.best[a].faults, 0, "and without")
    T.eq(g:Rows()[1].name, "Bob", "the faster first")
    T.eq(g:Rows()[1].text, "0:04.00  1 fault", "as it reads")
    T.eq(g:Rows()[3].text, "no time yet", "and somebody who has none is last")
    table.sort(bests)
    T.eq(table.concat(bests, ", "), "Ann time 5 stock, Bob time 4 cruiser", "a new best each")
    T.eq(S.Personal(a, "time", "stock"), 5, "filed under the bike")
    T.eq(S.Personal(b, "time", "cruiser", "hill"), 4, "and the course")
    T.ok(not ended, "it runs for its minute")
    sv:run(52)
    T.ok(ended, "over")
    T.ok(ended.winner == b, "the lowest time wins")
    T.eq(ended.course, "hill", "and on what")
    T.eq(#ended.ranking, 3, "everyone ranked")
    local before = g.best[a].secs
    sv:run(G.DoneTime + 1)
    T.eq(G.Active(), nil, "the slot is free")
    T.eq(sv.env.hook.GetTable and sv.env.hook.GetTable().Think and sv.env.hook.GetTable().Think["BMXMode.Trial.Ride"], nil,
        "and nothing watches every tick any more")
    T.eq(before, 5, "and nothing moved")
    T.eq(#sv.errors, 0, table.concat(sv.errors, " | "))
end)

T.test("trial: another vehicle, noclip, a teleport and leaving end a run; a fall does not", function()
    local sv, E, Tr = setup()
    Tr.Put(line())
    local x, moving = -50, true
    local function at() return x, 0, 14 end
    local ply, bike = rider(sv, "Ann", at)
    local bob = rider(sv, "Bob", function() return -50, 500, 14 end)
    local g = game(sv, ply, bob)
    local run = g.runs[ply]
    -- Ride to `to` at 300 u/s.
    local function ride(to) sv:run(20, function() x = math.min(to, x + 300 * sv.world.dt) return x >= to end) sv:run(0.05) end
    local function again() x = -50 bike.GetPos = function() return E.Vector(at()) end sv:run(0.1) ride(100) T.ok(run.started, "off again") end

    ride(100)
    T.ok(run.started, "a run is on")
    E.hook.Run("BMX_Crashed", bike, ply, "impact", 0.5)
    ply:ExitVehicle()
    ply.BMXBike = nil
    sv:run(2)
    T.ok(run.started, "thrown off: the clock goes on")
    T.eq(run.faults, 1, "a fault")
    x = 600
    sv:run(0.2)
    T.eq(run.next, 2, "and a bike that slides through by itself has not gone through")
    x = 300
    ply:EnterVehicle(bike:GetPod())
    ply.BMXBike = bike
    sv:run(0.2)
    ride(1100)
    T.ok(g.best[ply] and g.best[ply].faults == 1, "back on, and it still finishes")

    again()
    x = 900 sv:run(0.1)
    T.eq(run.started, nil, "a teleport ends it")
    T.eq(heard(ply, "that run is off: a teleport"), 1, "and says so")
    again()
    local other = F.bike(sv, "bmx_cruiser", E.Vector(0, 900, 20))
    other.GetPos = bike.GetPos
    ply.BMXBike = other
    sv:run(0.1)
    T.eq(run.started, nil, "another vehicle ends it")
    ply.BMXBike = bike
    again()
    ply:ExitVehicle()
    ply.BMXBike, ply._moveType = nil, E.MOVETYPE_NOCLIP
    sv:run(0.1)
    T.eq(run.started, nil, "noclip ends it")
    T.eq(heard(ply, "that run is off"), 3, "each said once")
    ply._moveType = nil

    -- Killed on the way and put back at the spawn, which may be half way round.
    ply:EnterVehicle(bike:GetPod())
    ply.BMXBike = bike
    again()
    ply:ExitVehicle()
    ply.BMXBike, ply.Alive = nil, function() return false end
    sv:run(0.1)
    T.eq(run.started, nil, "dying ends it")
    T.eq(heard(ply, "that run is off: you died"), 1, "and says so")
    ply.Alive = nil

    sv:command("bmx_game_leave", ply)
    T.eq(g.runs[ply], nil, "left: nothing kept")
    T.eq(g.state, "running", "and the others ride on")
    sv:run(1)
    T.eq(#sv.errors, 0, table.concat(sv.errors, " | "))
end)

T.test("trial: a bot the game invited is timed, and is not on the leaderboard", function()
    local sv, E, Tr = setup()
    Tr.Put(line())
    local bike = F.bike(sv)
    local bot = F.scripted(sv, bike)
    bike.GetPos = function() return E.Vector(along(300, -100)(sv.world.time)) end
    local g = game(sv, sv:player("Host"), bot)
    sv:run(1)
    T.eq(g.runs[bot].started, nil, "an uninvited one goes through nothing")
    bot.BMXGameBot = true
    bike.GetPos = function() return E.Vector(along(300, -100, 1.1)(sv.world.time)) end
    sv:run(6)
    T.ok(g.best[bot], "timed")
    T.eq(#E.BMX.Scores.Top("time"), 0, "but no score")
end)

--------------------------------------------------------------------------
-- The table of times
--------------------------------------------------------------------------
T.test("scores: a lower time is the better one, everywhere a table is made", function()
    local sv, E, Tr = setup()
    local S = E.BMX.Scores
    Tr.Put(line("hill")) Tr.Put(line("zoo"))
    local a, b = sv:player("Ann"), sv:player("Bob")
    T.ok(S.Record(a, "stock", "time", 40.004, "hill"), "a first time")
    T.ok(not S.Record(a, "stock", "time", 41, "hill"), "slower is not a best")
    T.ok(not S.Record(a, "stock", "time", 40, "hill"), "nor is the same")
    T.ok(S.Record(a, "stock", "time", 38.5, "hill"), "faster is")
    T.eq(S.Personal(a, "time", "stock", "hill"), 38.5, "kept")
    S.Record(a, "cruiser", "time", 50, "hill")
    S.Record(b, "stock", "time", 39, "hill")
    S.Record(b, "stock", "time", 12, "zoo")
    local top = S.Top("time", "stock", "hill")
    T.eq(top[1].name .. top[2].name, "AnnBob", "lowest first")
    local all = S.Top("time", nil, "hill")
    T.eq(#all, 2, "every vehicle: each once")
    T.eq(all[1].v, 38.5, "at their fastest, not their slowest")
    T.eq(#S.Top("time", nil, "zoo"), 1, "another course is another table")
    for i = 1, 12 do S.Record(sv:player("P" .. i), "stock", "time", 60 + i, "hill") end
    top = S.Top("time", "stock", "hill")
    T.eq(#top, 10, "ten are kept")
    T.eq(top[10].v, 68, "and it is the slowest that go")
    S.Record(a, "stock", "trick", 100) S.Record(a, "stock", "trick", 900)
    T.eq(S.Personal(a, "trick", "stock"), 900, "a trick is still better bigger")

    S.Save(true)
    S.Load()
    T.eq(S.Top("time", "stock", "hill")[1].v, 38.5, "saved and read back")
    -- New gates under an old name, and a course that is gone.
    local moved = line("hill")
    moved.gates[2].x = 600
    Tr.Put(moved)
    T.eq(#S.Top("time", nil, "hill"), 0, "times on other gates are not times on these")
    T.eq(S.Personal(a, "time", "stock", "hill"), nil, "nor this session's")
    T.eq(#S.Top("time", nil, "zoo"), 1, "the other course keeps its own")
end)

T.test("scores: times reach the panel and the sign with their course, and only where time trials are on", function()
    local sv, E, Tr = setup()
    local S = E.BMX.Scores
    Tr.Put(line("hill"))
    local a, b = sv:player("Ann"), sv:player("Bob")
    S.Note(a, "stock", "time", 72.31, "hill")
    S.Note(a, "cruiser", "time", 80, "hill")
    S.Note(b, "stock", "time", 65.2, "hill")
    local cl = F.client(sv.world)
    cl.localPlayer = a
    S.Send(a, "")
    for _, m in ipairs(sv.world.wire) do
        if (m.name == "bmx_scores" or m.name == "bmx_newbest") and m.to == a then cl:deliver(m) end
    end
    local CS = cl.env.BMX.Scores
    local c = cl.env.BMX.ScoresCache()
    T.eq(c.course, "hill", "which course")
    T.eq(c.stats.time.top[1].name, "Bob", "the faster first")
    T.ok(math.abs(c.stats.time.mine - 72.31) < 0.01, "your own best is your lowest: " .. c.stats.time.mine)
    T.eq(CS.Format("time", 72.31), "1:12.31", "as a time")
    T.eq(CS.Title("time", c), "Fastest time: hill", "titled with it")
    cl.env.hook.Run("HUDPaint")
    T.ok(table.concat(cl.texts, "|"):find("Fastest time  1:20.00", 1, true), "the banner: " .. table.concat(cl.texts, "|"))
    -- The sign, on the times: its own client code on a stand-in for the entity.
    local CE = cl.env
    CE.cam.Start3D2D, CE.cam.End3D2D = function() end, function() end
    local e = setmetatable({
        GetPos = function() return a:GetPos() end, DrawModel = function() end,
        GetStat = function() return "time" end, GetBike = function() return "" end,
        OBBMins = function() return CE.Vector(-24, -36, -2) end, OBBMaxs = function() return CE.Vector(24, 36, 2) end,
        LocalToWorld = function(_, v) return v end, LocalToWorldAngles = function(_, v) return v end,
    }, { __index = CE.scripted_ents.Get("bmx_leaderboard") })
    cl.texts = {}
    e:Draw()
    T.eq(table.concat(cl.texts, "|"), "Fastest time: hill|1.|Bob|1:05.20|2.|Ann|1:12.31", "the sign: the course, and lowest first")
    local function shown()
        local out = {}
        for _, s in ipairs(CS.Shown()) do out[s] = true end
        return out
    end
    T.ok(shown().time, "with the rest")
    E.GetConVar("bmx_trials"):SetString("0")
    T.ok(not shown().time and shown().air, "and not where they are off")
end)

--------------------------------------------------------------------------
-- The rider's screen
--------------------------------------------------------------------------
-- A client that makes and draws meshes: what was built and which were drawn.
local function screen(sv, ply)
    local cl = F.client(sv.world)
    cl.localPlayer = ply
    local E = cl.env
    local M = { made = 0, drawn = {}, alive = 0, verts = 0 }
    E.MATERIAL_TRIANGLES = E.MATERIAL_TRIANGLES or 2
    E.CreateMaterial = function(name) return { name = name } end
    E.render.SetMaterial = function(m) assert(m, "a material that was made") end
    E.EyeVector = function() return cl.eyeVector or E.Vector(1, 0, 0) end
    E.Mesh = function()
        M.made, M.alive = M.made + 1, M.alive + 1
        local m = { id = M.made }
        function m:Draw() M.drawn[#M.drawn + 1] = self.id end
        function m:Destroy() assert(not self.gone, "destroyed twice") self.gone = true M.alive = M.alive - 1 end
        return m
    end
    E.mesh = { Begin = function(_, _, n) M.want, M.got = n * 3, 0 end, Position = function(v) assert(v.x == v.x) M.got = M.got + 1 end,
        Color = function(r, g, b) assert(r >= 0 and r <= 255 and g <= 255 and b <= 255) end,
        AdvanceVertex = function() end, End = function() assert(M.want == M.got, "vertices promised and given") M.verts = M.verts + M.got end }
    local seen = #sv.world.wire
    function M.sync()
        while seen < #sv.world.wire do
            seen = seen + 1
            local m = sv.world.wire[seen]
            if m.to == ply and (m.name == "bmx_trial_course" or m.name == "bmx_trial_run" or m.name == "bmx_game") then cl:deliver(m) end
        end
    end
    function M.draw()
        M.drawn = {}
        E.hook.Run("PostDrawOpaqueRenderables", false, true, false)      -- the world, on a map without a 3D skybox
        return M.drawn
    end
    function M.clock()
        cl.texts = {}
        E.hook.Run("HUDPaint")
        return table.concat(cl.texts, " ")
    end
    return cl, M
end

T.test("trial: the gates are drawn: made a gate a frame and never in a draw, the next one lit", function()
    local sv, E, Tr = setup()
    Tr.Put(line())
    local ply = rider(sv, "Ann", along(400, -100, 1))
    local cl, M = screen(sv, ply)
    cl.eyePos, cl.eyeVector = E.Vector(-300, 0, 60), E.Vector(1, 0, 0)
    game(sv, ply)
    M.sync()
    T.eq(#M.draw(), 0, "nothing on the first frame")
    T.eq(M.made, 0, "and nothing made in it")
    cl.env.hook.Run("Think")
    T.eq(M.made, 2, "one gate, lit and not")
    for _ = 1, 5 do cl.env.hook.Run("Think") end
    T.eq(M.made, 6, "all three, and then no more")
    T.ok(M.verts < 12000, "small: " .. M.verts .. " corners")
    -- Made in pairs, the lit one first: 1 2, 3 4, 5 6.
    T.eq(table.concat(M.draw(), " "), "1 4 6", "START is lit")
    sv:run(1.6) M.sync()
    T.eq(table.concat(M.draw(), " "), "2 3 6", "through it: the next one is")
    cl.eyeVector = E.Vector(-1, 0, 0)
    cl.eyePos = E.Vector(400, 0, 60)
    T.eq(table.concat(M.draw(), " "), "2 3", "what is well behind you is not drawn")
    cl.eyeVector, cl.eyePos = E.Vector(1, 0, 0), E.Vector(-9000, 0, 60)
    T.eq(#M.draw(), 0, "nor what is too far to see")
    cl.eyePos = E.Vector(-300, 0, 60)
    cl.env.GetConVar("bmx_trial_gates"):SetString("0")
    T.eq(#M.draw(), 0, "one switch turns them off")
    cl.env.GetConVar("bmx_trial_gates"):SetString("1")
    sv:command("bmx_game_leave", ply)
    M.sync()
    T.eq(#M.draw(), 0, "gone when you leave")
    T.eq(M.alive, 0, "and not one mesh kept")
end)

T.test("trial: the clock counts up in hundredths on the rider's screen and stops on the server's time", function()
    local sv, E, Tr = setup()
    Tr.Put(line())
    local ply, bike = rider(sv, "Ann", along(400, -100, 1))
    local cl, M = screen(sv, ply)
    game(sv, ply)
    M.sync()
    T.ok(M.clock():find("0 : 0 0 . 0 0 ride through START", 1, true), "waiting: " .. M.clock())
    local shown = 0
    sv:run(1.1, function() M.sync() end)
    for _ = 1, 100 do
        sv:tick() M.sync()
        local run = sv.env.BMX.Games.Active().runs[ply]
        if run.started then
            local want = Tr.Format(sv.world.time - run.started):gsub(".", "%0 ")
            if M.clock():find(want, 1, true) then shown = shown + 1 end
        end
    end
    T.ok(shown >= 50, "the hundredths of the run, frame by frame: " .. shown)
    T.ok(M.clock():find("next: FINISH", 1, true) or M.clock():find("next: gate 1 of 1", 1, true), "and what to ride for: " .. M.clock())
    E.hook.Run("BMX_Crashed", bike, ply, "impact", 0.5)
    M.sync()
    T.ok(M.clock():find("1 fault", 1, true), "a fault, at once")
    sv:run(2) M.sync()
    T.ok(M.clock():find("0 : 0 2 . 5 0 your best so far", 1, true), "1000 u at 400: " .. M.clock())
    sv:run(5) M.sync()
    T.ok(M.clock():find("0 : 0 0 . 0 0 ride through START last 0:02.50", 1, true), "then ready for another: " .. M.clock())
    cl.env.GetConVar("bmx_hud"):SetString("0")
    T.eq(M.clock(), "", "bmx_hud 0 hides it")
end)

T.test("trial: every word a gate can say has its letters, and its posts stand outside the way through", function()
    local sv, _, Tr = setup()
    local cl = F.client(sv.world)
    local P = cl.env.BMX.Trial
    local look = { post = { 1, 1, 1 }, band = { 1, 1, 1 }, board = { 1, 1, 1 }, ink = { 9, 9, 9 }, floor = { 1, 1, 1 } }
    for _, label in ipairs({ "START", "FINISH", "1", "9", "10", "23" }) do
        for _, half in ipairs({ Tr.MIN_HALF, 96, Tr.MAX_HALF }) do
            local ink = 0
            for _, p in ipairs(P.GatePieces(half, label, look)) do
                if p.c == look.ink then ink = ink + 1 end
                for _, v in ipairs({ p[1], p[2], p[3], p[4] }) do
                    T.ok(v[3] < 2 or v[3] >= Tr.HEIGHT or math.abs(v[2]) >= half, "nothing stands in the gate")
                end
            end
            T.ok(ink >= 5, label .. " is written: " .. ink)
        end
    end
end)
