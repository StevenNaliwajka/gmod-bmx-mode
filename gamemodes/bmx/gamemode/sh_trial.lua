--[[--------------------------------------------------------------------------
    gamemodes/bmx/gamemode/sh_trial.lua

    TIME TRIALS, the half with no game in it: what a course is, when a gate has
    been ridden through, and how a time is kept and written. Plain numbers in,
    plain numbers out, so all of it is checked without a server.

    A COURSE is a name and a list of gates in order: { name, loop, gates }. The
    first is the start and the last is the finish; a `loop` has no finish of its
    own, the start is ridden through again.

    A GATE is a doorway standing on the ground: where its middle is (x, y, z),
    the heading it is ridden through (yaw) and how far it reaches to each side
    (half). As tall as it is drawn (HEIGHT): over the top is not through it.

    A CROSSING is found on the line between where the rider was a tick ago and
    where they are now, and so is the MOMENT of it. Timed by the tick it was
    noticed on, the same ride is up to 30 ms slower on a 33-tick server than
    on a 100-tick one, and two riders a hundredth apart are a coin toss.
----------------------------------------------------------------------------]]

BMX = BMX or {}
BMX.Trial = BMX.Trial or {}
local T = BMX.Trial

local floor, rad, cos, sin, huge = math.floor, math.rad, math.cos, math.sin, math.huge

T.HEIGHT       = 168       -- units: the underside of the bar across the top
T.BELOW        = 48        -- and this far under its middle, for a gate on a slope
T.MIN_HALF     = 32
T.MAX_HALF     = 512
T.DEFAULT_HALF = 96
T.MIN_GATES    = 2         -- a start and a finish; for a loop, the start and one more
T.MAX_GATES    = 24
T.MAX_COURSES  = 32
T.MAX_NAME     = 16
local WORLD    = 32768     -- no map is bigger

--------------------------------------------------------------------------
-- Gates and courses
--------------------------------------------------------------------------
local function number(v, lo, hi) return type(v) == "number" and v == v and v >= lo and v <= hi end

-- A gate from its numbers, with its heading worked out once. nil if they are no gate.
function T.Gate(x, y, z, yaw, half)
    if not (number(x, -WORLD, WORLD) and number(y, -WORLD, WORLD) and number(z, -WORLD, WORLD)
        and number(yaw, -36000, 36000) and number(half, T.MIN_HALF, T.MAX_HALF)) then return nil end
    local a = rad(yaw)
    return { x = x, y = y, z = z, yaw = yaw % 360, half = half, fx = cos(a), fy = sin(a) }
end

-- A name that is safe in a chat line, a console command and a file: lower case, or nil.
function T.CleanName(s)
    s = type(s) == "string" and s:lower() or ""
    if #s < 1 or #s > T.MAX_NAME or s:find("[^%w_%-]") or s == "bot" then return nil end
    return s
end

-- A course out of a file or a draft: a clean copy, or nil and what is wrong with it.
function T.Course(t)
    if type(t) ~= "table" then return nil, BMX.L("not a course") end
    local name = T.CleanName(t.name)
    if not name then return nil, BMX.L("a course's name is 1 to %d letters, numbers, - or _", T.MAX_NAME) end
    if type(t.gates) ~= "table" then return nil, BMX.L("no gates") end
    local n = #t.gates
    if n < T.MIN_GATES then return nil, BMX.L("it needs at least %d gates", T.MIN_GATES) end
    if n > T.MAX_GATES then return nil, BMX.L("more than %d gates", T.MAX_GATES) end
    local out = { name = name, loop = t.loop == true, gates = {} }
    for i = 1, n do
        local g = t.gates[i]
        g = type(g) == "table" and T.Gate(g.x, g.y, g.z, g.yaw, g.half) or nil
        if not g then return nil, BMX.L("gate %d is damaged", i) end
        out.gates[i] = g
    end
    return out
end

-- What a rider goes through in one run: a loop's start twice.
function T.Count(course) return #course.gates + (course.loop and 1 or 0) end

--------------------------------------------------------------------------
-- Riding through one
--------------------------------------------------------------------------
-- How far along the line from a to b (0..1) it goes through the gate the right way, or
-- nil: the wrong way, past a post or over the top.
function T.Cross(g, ax, ay, az, bx, by, bz)
    local da = (ax - g.x) * g.fx + (ay - g.y) * g.fy
    local db = (bx - g.x) * g.fx + (by - g.y) * g.fy
    if da >= 0 or db < 0 then return nil end
    local f = da / (da - db)
    local x, y, z = ax + (bx - ax) * f - g.x, ay + (by - ay) * f - g.y, az + (bz - az) * f - g.z
    local side = x * g.fy - y * g.fx
    if side > g.half or side < -g.half or z > T.HEIGHT or z < -T.BELOW then return nil end
    return f
end

-- A rider's run: `next` is the gate they are looking for (1 = the start), `started` when
-- they went through the start, nil while no clock is running.
function T.NewRun() return { next = 1, faults = 0 } end

function T.Reset(run) run.next, run.started, run.faults = 1, nil, 0 end

-- One tick of riding, from (ax, ay, az) at t0 to (bx, by, bz) at t1. What happened on the
-- way is told in order, on(kind, when, seconds, faults):
--
--   "start"    the clock is running from `when`
--   "gate"     the next one was gone through; run.next is the one after it
--   "finish"   `seconds` from start to finish, with `faults`. On a loop the next lap
--              starts at that same moment and "start" follows.
--
-- The start again at any time is a new start: somebody who missed a gate rides back and
-- goes again, and has nothing to type.
function T.Step(run, course, t0, ax, ay, az, t1, bx, by, bz, on)
    local gates = course.gates
    local n = T.Count(course)
    local done = -1            -- how far along this tick we have got
    for _ = 1, n + 1 do        -- more gates than that in one tick is not riding
        local want = run.next > #gates and 1 or run.next
        local f = T.Cross(gates[want], ax, ay, az, bx, by, bz)
        if f and f <= done then f = nil end
        local again = want ~= 1 and T.Cross(gates[1], ax, ay, az, bx, by, bz) or nil
        if again and again <= done then again = nil end
        if not f and not again then return end
        if again and again < (f or huge) then
            done = again
            run.next, run.started, run.faults = 2, t0 + (t1 - t0) * again, 0
            on("start", run.started)
        else
            done = f
            local when = t0 + (t1 - t0) * f
            if run.next == 1 then
                run.next, run.started, run.faults = 2, when, 0
                on("start", when)
            elseif run.next == n then
                local secs, faults = when - run.started, run.faults
                T.Reset(run)
                on("finish", when, secs, faults)
                if course.loop then
                    run.next, run.started = 2, when
                    on("start", when)
                end
            else
                run.next = run.next + 1
                on("gate", when)
            end
        end
    end
end

--------------------------------------------------------------------------
-- A time, written: 0:32.45. Kept to the hundredth, so what is shown is what is compared.
--------------------------------------------------------------------------
function T.Round(secs) return floor(secs * 100 + 0.5) / 100 end

function T.Format(secs)
    local c = floor(secs * 100 + 0.5)
    return string.format("%d:%02d.%02d", floor(c / 6000), floor(c / 100) % 60, c % 100)
end
