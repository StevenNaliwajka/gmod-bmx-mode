--[[--------------------------------------------------------------------------
    gamemodes/bmx/gamemode/sv_trial.lua

    THE COURSES of a map, and marking one out. The game that is ridden on them
    is games/trial.lua; what a gate and a run are is sh_trial.lua.

    An admin rides (or walks) the course and marks it as they go, each gate put
    where they are and facing the way they face:

        bmx_course start [width]     the start gate, here
        bmx_course check [width]     the next checkpoint, here
        bmx_course finish [width]    the finish, here
        bmx_course loop              no finish: the start is ridden through again
        bmx_course undo              take the last one back
        bmx_course save <name>       keep it for this map
        bmx_course list              the courses here (anybody may ask)
        bmx_course show <name>       see one's gates;  bmx_course hide
        bmx_course delete <name>

    Only the one marking it sees a draft. Saving over a name replaces it, and
    the times ridden on the old one go with it: they were for other gates.

    KEPT IN data/bmx/courses/<map>.json, written when one is saved. A file is
    not trusted: each course in it is checked (BMX.Trial.Course), a damaged one
    is left out with a line in the console and the rest still load.

    OFF UNTIL AN ADMIN TURNS IT ON (bmx_trials 1): off, the game is in no list
    and has no chat word, but courses can be marked out ready for it.
----------------------------------------------------------------------------]]

BMX = BMX or {}
local T = BMX.Trial

util.AddNetworkString("bmx_trial_course")
util.AddNetworkString("bmx_trial_run")

local FLAGS = bit.bor(FCVAR_ARCHIVE, FCVAR_NOTIFY, FCVAR_REPLICATED)
local cvOn = CreateConVar("bmx_trials", "0", FLAGS,
    "BMX: 1 = time trials (/trial) can be played, on a course an admin has marked out (bmx_course).")
T.cvMinutes = CreateConVar("bmx_trial_minutes", "5", FLAGS,
    "BMX: minutes a time trial lasts. Everybody rides the course as often as they like in it.", 1, 30)

function T.On() return cvOn:GetBool() end

T.Dir = "bmx/courses"
T.courses = T.courses or {}      -- in name order
T.current = T.current or nil     -- the name of the one last played
T.drafts = T.drafts or {}        -- [ply] = { gates, loop, done }

--------------------------------------------------------------------------
-- The store
--------------------------------------------------------------------------
function T.Path()
    return T.Dir .. "/" .. tostring(game.GetMap() or "unknown"):gsub("[^%w_%-]", "_") .. ".json"
end

local function byName(a, b) return a.name < b.name end

function T.Get(name)
    for _, c in ipairs(T.courses) do if c.name == name then return c end end
end

-- The course a game is ridden on when nobody says which: the last one played, or the first.
function T.Current() return T.Get(T.current) or T.courses[1] end

function T.Load()
    T.courses, T.current = {}, nil
    local raw = file.Read(T.Path(), "DATA")
    if not raw or raw == "" then return end
    local t = util.JSONToTable(raw)
    if type(t) ~= "table" or type(t.courses) ~= "table" then
        ErrorNoHalt("[BMX] " .. T.Path() .. " is not a courses file; no courses here\n")
        return
    end
    for i, c in ipairs(t.courses) do
        local course, why = T.Course(c)
        if course and T.Get(course.name) then course, why = nil, "a second one called " .. course.name end
        if #T.courses >= T.MAX_COURSES then break end
        if course then
            T.courses[#T.courses + 1] = course
        else
            ErrorNoHalt("[BMX] " .. T.Path() .. ": course " .. i .. " left out: " .. why .. "\n")
        end
    end
    table.sort(T.courses, byName)
    T.current = type(t.current) == "string" and t.current or nil
end

function T.Save()
    local out = { current = T.current, courses = {} }
    for i, c in ipairs(T.courses) do
        local gates = {}
        for k, g in ipairs(c.gates) do
            gates[k] = { x = g.x, y = g.y, z = g.z, yaw = g.yaw, half = g.half }
        end
        out.courses[i] = { name = c.name, loop = c.loop, gates = gates }
    end
    file.CreateDir(T.Dir)
    file.Write(T.Path(), util.TableToJSON(out))
end

function T.Remove(name)
    for i, c in ipairs(T.courses) do
        if c.name == name then
            table.remove(T.courses, i)
            BMX.Scores.Forget(name)
            T.Save()
            return true
        end
    end
    return false
end

-- Keep a course. true, or nil and why not.
function T.Put(t)
    local course, why = T.Course(t)
    if not course then return nil, why end
    local old = T.Get(course.name)
    if not old and #T.courses >= T.MAX_COURSES then
        return nil, BMX.L("this map has %d courses already: delete one (bmx_course delete <name>)", T.MAX_COURSES)
    end
    if old then T.Remove(course.name) end
    T.courses[#T.courses + 1] = course
    table.sort(T.courses, byName)
    T.Save()
    return course
end

--------------------------------------------------------------------------
-- The wire: the gates a player is shown (none = take them away)
--------------------------------------------------------------------------
-- `open`: a draft with no finish yet, so its last gate is not called one.
function T.SendCourse(ply, course, open)
    if not IsValid(ply) or ply:IsBot() then return end
    local gates = course and course.gates or {}
    net.Start("bmx_trial_course")
        net.WriteString(course and course.name or "")
        net.WriteBool(course ~= nil and course.loop == true)
        net.WriteBool(open == true)
        net.WriteUInt(#gates, 5)
        for _, g in ipairs(gates) do
            net.WriteVector(Vector(g.x, g.y, g.z))
            net.WriteFloat(g.yaw)
            net.WriteFloat(g.half)
        end
    net.Send(ply)
end

--------------------------------------------------------------------------
-- Marking one out
--------------------------------------------------------------------------
local function reply(ply, pattern, ...) BMX.Tell(ply, pattern, ...) end

-- Where the player is, on the ground, and the way they are going: their vehicle's when
-- they are on one, because a rider looks round.
local function here(ply)
    local on = BMX.Scores.VehicleOf(ply)
    local riding = IsValid(on) and on ~= ply
    local from = riding and on:GetPos() or ply:GetPos()
    local yaw = (riding and on:GetAngles() or ply:EyeAngles()).y
    local tr = util.TraceLine({ start = from + Vector(0, 0, 8), endpos = from - Vector(0, 0, 400),
        filter = { ply, riding and on or nil }, mask = MASK_PLAYERSOLID })
    return tr.Hit and tr.HitPos or from, yaw
end

local function place(ply, d, width)
    if #d.gates >= T.MAX_GATES then
        return nil, BMX.L("that is all the gates a course may have (%d)", T.MAX_GATES)
    end
    local pos, yaw = here(ply)
    local half = math.Clamp((tonumber(width) or T.DEFAULT_HALF * 2) / 2, T.MIN_HALF, T.MAX_HALF)
    local g = T.Gate(math.floor(pos.x * 10 + 0.5) / 10, math.floor(pos.y * 10 + 0.5) / 10,
        math.floor(pos.z * 10 + 0.5) / 10, math.floor(yaw * 10 + 0.5) / 10, half)
    if not g then return nil, BMX.L("not here") end
    d.gates[#d.gates + 1] = g
    return g
end

local function draw(ply, d) T.SendCourse(ply, #d.gates > 0 and d or nil, not d.done) end

local SUB = {}

function SUB.start(ply, arg)
    local d = { name = "", gates = {}, loop = false }
    local g, why = place(ply, d, arg)
    if not g then return reply(ply, why) end
    T.drafts[ply] = d
    draw(ply, d)
    reply(ply, "start marked. Go on and mark each checkpoint (bmx_course check), then bmx_course finish or loop.")
end

local function nextGate(ply, arg, last)
    local d = T.drafts[ply]
    if not d then return reply(ply, "mark the start first: bmx_course start") end
    if d.done then return reply(ply, "it has its finish. bmx_course save <name>, or undo") end
    local g, why = place(ply, d, arg)
    if not g then return reply(ply, why) end
    d.done = last
    draw(ply, d)
    if last then reply(ply, "finish marked. bmx_course save <name> keeps it.")
    else reply(ply, "checkpoint %d marked.", #d.gates - 1) end
end
function SUB.check(ply, arg) nextGate(ply, arg, false) end
function SUB.finish(ply, arg) nextGate(ply, arg, true) end

function SUB.loop(ply)
    local d = T.drafts[ply]
    if not d or #d.gates < T.MIN_GATES then return reply(ply, "a loop needs a start and at least one checkpoint") end
    if d.done then return reply(ply, "it has its finish already: bmx_course undo takes it back") end
    d.loop, d.done = true, true
    draw(ply, d)
    reply(ply, "a loop: through the start again is a lap. bmx_course save <name> keeps it.")
end

function SUB.undo(ply)
    local d = T.drafts[ply]
    if not d then return reply(ply, "nothing marked") end
    if d.loop then d.loop = false else table.remove(d.gates) end
    d.done = false
    if #d.gates == 0 then T.drafts[ply] = nil end
    draw(ply, d)
    reply(ply, "%d gate(s) left", #d.gates)
end

function SUB.save(ply, arg)
    local d = T.drafts[ply]
    if not d then return reply(ply, "nothing marked: bmx_course start") end
    if not d.done then return reply(ply, "it has no end yet: bmx_course finish, or bmx_course loop") end
    local course, why = T.Put({ name = arg, loop = d.loop, gates = d.gates })
    if not course then return reply(ply, why) end
    T.drafts[ply] = nil
    T.SendCourse(ply, nil)
    if T.On() then reply(ply, "saved %s (%d gates). /trial %s plays it.", course.name, #course.gates, course.name)
    else reply(ply, "saved %s (%d gates). Time trials are off here: bmx_trials 1 turns them on.", course.name, #course.gates) end
end

function SUB.delete(ply, arg)
    local name = T.CleanName(arg)
    if name and T.Remove(name) then reply(ply, "%s is gone, with its times", name)
    else reply(ply, "no such course: %s", tostring(arg)) end
end

function SUB.show(ply, arg)
    local c = T.Get(T.CleanName(arg))
    if not c then return reply(ply, "no such course: %s", tostring(arg)) end
    T.SendCourse(ply, c)
end

function SUB.hide(ply)
    T.drafts[ply] = nil
    T.SendCourse(ply, nil)
end

function T.Names()
    local out = {}
    for i, c in ipairs(T.courses) do out[i] = c.name end
    return table.concat(out, ", ")
end

function SUB.list(ply)
    if #T.courses == 0 then return reply(ply, "no courses on this map yet") end
    for _, c in ipairs(T.courses) do
        local up = c == T.Current()
        reply(ply, c.loop and (up and "%s: %d gates, a loop (played next)" or "%s: %d gates, a loop")
            or (up and "%s: %d gates (played next)" or "%s: %d gates"), c.name, #c.gates)
    end
end

local FREE = { list = true, show = true, hide = true }       -- anybody, and changes nothing
local HANDS = { start = true, check = true, finish = true, loop = true, undo = true, save = true, show = true, hide = true }

concommand.Add("bmx_course", function(ply, _, args)
    local sub = string.lower(args[1] or "")
    if not SUB[sub] then
        return reply(ply, "bmx_course start | check | finish | loop | undo | save <name> | list | show <name> | hide | delete <name>")
    end
    if not FREE[sub] and not BMX.Can(ply, "BMX - Courses") then
        return reply(ply, "you may not change courses (needs the \"BMX - Courses\" privilege)")
    end
    if HANDS[sub] and not IsValid(ply) then return reply(ply, "that one is done standing on the map, by a player") end
    -- The gates of the game somebody is riding are the ones they see.
    local g = BMX.Games and BMX.Games.Active()
    if HANDS[sub] and g and g.id == "trial" and g:Has(ply) then
        return reply(ply, "not while you are in a time trial (/leave)")
    end
    SUB[sub](ply, args[2])
end)

hook.Add("PlayerDisconnected", "BMXMode.Trial", function(ply) T.drafts[ply] = nil end)

T.Load()
