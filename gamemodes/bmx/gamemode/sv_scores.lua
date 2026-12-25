--[[--------------------------------------------------------------------------
    gamemodes/bmx/gamemode/sv_scores.lua

    PERSONAL BESTS AND THE LEADERBOARD. Scoring already existed (points, combos)
    and then threw every number away the moment the combo banked. This keeps the
    ones worth coming back for, per player, per map, per vehicle (the worn ones,
    the skates, included):

        combo    the biggest banked combo (points, bonus included)
        trick    the biggest single trick
        grind    the longest grind (seconds)
        manual   the longest wheelie or stoppie (seconds)
        air      the biggest air under a scored landing (seconds)
        time     the fastest run of a time-trial course (seconds). THE ONE THAT IS
                 BETTER LOWER (S.Lower), and kept per course: see S.Key.

    WHERE IT HEARS ABOUT THEM. From the PUBLIC hooks (docs/MODDING.md), not from
    the bike's internals: BMX_TrickLanded and BMX_ComboBanked. That is on
    purpose. It makes this file the first customer of the modding API, so the
    day a hook's arguments change, this is what breaks first, in the offline
    suite, instead of a gamemode on somebody's server.

    WHAT IS KEPT: THE TOP TEN OF EACH STAT, and nothing else. A server with a
    few hundred regulars would otherwise write a few hundred records every time
    anyone landed anything. The price is stated plainly: a player who is not in
    the top ten of a stat has no saved best for it, only the best of this
    session, so a "NEW BEST" for them means "new best since you joined" until
    they make the table. Ten is the table the sign and the panel show, so
    nothing visible is lost.

    WHEN IT IS WRITTEN. Dirty flag, one write per 30 s at most, and once more on
    ShutDown. Never on the trick: a combo landing is the hottest moment on the
    server and file.Write is a disk write. A crash loses at most 30 s of bests.

    WHAT DOES NOT COUNT (S.Counts): a bot rider (bmx_bot_*, anything scripted),
    a noclipping rider, and a bike that is or was just in somebody's physgun. A
    leaderboard somebody can top by carrying a bike up a tower and dropping it
    is not a leaderboard. The trick bot is still welcome in a game (sv_games.lua
    asks for it explicitly); it just never lands in the table.
----------------------------------------------------------------------------]]

BMX = BMX or {}
BMX.Scores = BMX.Scores or {}
local S = BMX.Scores

util.AddNetworkString("bmx_newbest")
util.AddNetworkString("bmx_scores_req")
util.AddNetworkString("bmx_scores")

-- The wire carries an index into this list in three bits: add to the end, seven at most.
S.Stats  = { "combo", "trick", "grind", "manual", "air", "time" }
S.Labels = { combo = "Best combo", trick = "Best trick", grind = "Longest grind",
             manual = "Longest manual", air = "Biggest air", time = "Fastest time" }
-- Points, or seconds. The wire and the file keep the raw number; this is how
-- the HUD, the panel and the sign print it.
S.Units  = { combo = "pts", trick = "pts", grind = "s", manual = "s", air = "s", time = "s" }
S.Lower  = { time = true }        -- the smaller number wins
S.TopN      = 10
S.SaveEvery = 30           -- seconds between writes, at most
S.CarryGrace = 3           -- seconds a bike stays "carried" after the physgun lets go
S.Dir = "bmx/scores"

-- { bikes = { [bikeId] = { [stat] = { { sid=, name=, v= }, ... best first } } } }
S.data    = S.data or { bikes = {} }
S.session = S.session or {}    -- [sid][bikeId][stat] = best since this server started
S.dirty   = false

local isTime = { grind = true, manual = true, air = true, time = true }

-- Is `a` the better of the two at this stat? The one place that knows which way is up.
local function better(stat, a, b)
    if S.Lower[stat] then return a < b end
    return a > b
end

-- What a stat is filed under. A time is a time ON A COURSE, and two courses have nothing
-- to say to each other, so each has its own table: "time@hill". Asked for without a
-- course it is the one being played on this map (sv_trial.lua).
function S.Course()
    local c = BMX.Trial and BMX.Trial.Current and BMX.Trial.Current()
    return c and c.name or ""
end
function S.Key(stat, course)
    return stat == "time" and "time@" .. (course or S.Course()) or stat
end

local function round(stat, v)
    if isTime[stat] then return math.floor(v * 100 + 0.5) / 100 end
    return math.floor(v)
end

--------------------------------------------------------------------------
-- Persistence
--------------------------------------------------------------------------
function S.Path()
    -- A map name is a file name here, and a hostile or odd one must not be able
    -- to climb out of the folder.
    local map = tostring(game.GetMap() or "unknown"):gsub("[^%w_%-]", "_")
    return S.Dir .. "/" .. map .. ".json"
end

function S.Load()
    S.data = { bikes = {} }
    local raw = file.Read(S.Path(), "DATA")
    if not raw or raw == "" then return end
    local t = util.JSONToTable(raw)
    if type(t) ~= "table" or type(t.bikes) ~= "table" then
        ErrorNoHalt("[BMX] " .. S.Path() .. " is not a scores file; starting empty\n")
        return
    end
    S.data = t
end

function S.Save(force)
    if not force and not S.dirty then return false end
    file.CreateDir(S.Dir)
    file.Write(S.Path(), util.TableToJSON(S.data))
    S.dirty = false
    return true
end

--------------------------------------------------------------------------
-- What counts
--------------------------------------------------------------------------
-- `allowScripted`: a game that has invited a bot to play passes true for it.
function S.Counts(ply, bike, allowScripted)
    if not IsValid(ply) then return false, "no player" end
    if ply:IsBot() and not allowScripted then return false, "bot" end
    if ply.BMXScripted and not allowScripted then return false, "scripted" end
    -- Noclip OUT of a vehicle: the engine reports a seated player as MOVETYPE_NOCLIP,
    -- and every rider sits in the bike's pod (tests/test_scores.lua).
    if ply.GetMoveType and ply:GetMoveType() == MOVETYPE_NOCLIP
        and not (ply.InVehicle and ply:InVehicle()) then return false, "noclip" end
    if IsValid(bike) then
        if bike.BMXCarried then return false, "physgun" end
        if CurTime() < (bike.BMXCarriedUntil or 0) then return false, "physgun" end
    end
    return true
end

-- Held in a physgun, or dropped out of one a moment ago. Only an EMPTY bike
-- can be held (sv_seat.lua refuses a ridden one), so a pickup that this hook
-- sees on a ridden bike is one another hook already vetoed and is ignored.
hook.Add("PhysgunPickup", "BMX.Scores.Carry", function(ply, ent)
    if IsValid(ent) and ent.IsBMX and not IsValid(ent:GetDriver()) then
        ent.BMXCarried = true
    end
end)
hook.Add("PhysgunDrop", "BMX.Scores.Carry", function(ply, ent)
    if IsValid(ent) and ent.IsBMX then
        ent.BMXCarried = false
        ent.BMXCarriedUntil = CurTime() + S.CarryGrace
    end
end)

--------------------------------------------------------------------------
-- The tables
--------------------------------------------------------------------------
local function sidOf(ply)
    return ply:SteamID64() or ("bot:" .. ply:Nick())
end

local function list(bikeId, stat, create)
    local b = S.data.bikes[bikeId]
    if not b then
        if not create then return nil end
        b = {}
        S.data.bikes[bikeId] = b
    end
    local l = b[stat]
    if not l and create then l = {}; b[stat] = l end
    return l
end

local function sorted(l, stat)
    table.sort(l, function(a, b)
        if a.v ~= b.v then return better(stat, a.v, b.v) end
        return tostring(a.sid) < tostring(b.sid)    -- a tie is stable, not a coin flip
    end)
end

-- A player's best for a stat on a bike: the saved one if they are in the
-- table, and the session's, whichever is better. nil if they have none. `course` is for
-- "time" only (nil = the one being played), here and in Record and Top.
function S.Personal(ply, stat, bikeId, course)
    local sid, key = sidOf(ply), S.Key(stat, course)
    local best = ((S.session[sid] or {})[bikeId] or {})[key]
    local l = list(bikeId, key)
    if l then
        for _, e in ipairs(l) do
            if e.sid == sid and (not best or better(stat, e.v, best)) then best = e.v end
        end
    end
    return best
end

-- Record a value. Returns true if it beat the player's own best (a "NEW BEST").
function S.Record(ply, bikeId, stat, v, course)
    if not IsValid(ply) or type(v) ~= "number" or v ~= v then return false end
    v = round(stat, v)
    if v <= 0 then return false end

    local before = S.Personal(ply, stat, bikeId, course)
    local isNew = before == nil or better(stat, v, before)
    if not isNew then return false end

    local sid, key = sidOf(ply), S.Key(stat, course)
    S.session[sid] = S.session[sid] or {}
    S.session[sid][bikeId] = S.session[sid][bikeId] or {}
    S.session[sid][bikeId][key] = v

    local l = list(bikeId, key, true)
    local mine
    for _, e in ipairs(l) do if e.sid == sid then mine = e break end end
    if mine then
        mine.v, mine.name = v, ply:Nick()
    else
        l[#l + 1] = { sid = sid, name = ply:Nick(), v = v }
    end
    sorted(l, stat)
    while #l > S.TopN do table.remove(l) end
    S.dirty = true

    hook.Run("BMX_NewBest", ply, stat, v, bikeId)
    return true
end

-- A course is gone, or has other gates now: so are the times ridden on it.
function S.Forget(course)
    local key = S.Key("time", course)
    for _, perBike in pairs(S.data.bikes) do
        if perBike[key] then perBike[key], S.dirty = nil, true end
    end
    for _, bikes in pairs(S.session) do
        for _, perBike in pairs(bikes) do perBike[key] = nil end
    end
end

-- The table for a stat. bikeId nil = every bike, each player once at their best.
function S.Top(stat, bikeId, course)
    local key = S.Key(stat, course)
    if bikeId and bikeId ~= "" then
        local out = {}
        for i, e in ipairs(list(bikeId, key) or {}) do out[i] = e end
        return out
    end
    local best = {}
    for _, perBike in pairs(S.data.bikes) do
        for _, e in ipairs(perBike[key] or {}) do
            local cur = best[e.sid]
            if not cur or better(stat, e.v, cur.v) then best[e.sid] = e end
        end
    end
    local out = {}
    for _, e in pairs(best) do out[#out + 1] = e end
    sorted(out, stat)
    while #out > S.TopN do table.remove(out) end
    return out
end

--------------------------------------------------------------------------
-- Listening: the public hooks, and nothing else
--------------------------------------------------------------------------
-- WHAT THE TRICK WAS DONE ON: the entity to ask S.Counts about, and the id its
-- score is filed under. `bike` is what the hook handed over, or nil where a hook has
-- none (BMX_ComboBanked). A worn vehicle (the skates) has no entity: the addon hands
-- over the PLAYER, who has no BikeID, so every skate trick used to be filed as a
-- stock BMX one. What is worn is asked first, because a player getting on a bike has
-- both for a moment, and the chain banked in that moment is the skates'.
function S.VehicleOf(ply, bike)
    if IsValid(bike) and bike.BikeID then return bike, bike.BikeID end
    local worn = BMX.Worn and BMX.Worn.Of and BMX.Worn.Of(ply)
    if worn then return ply, worn.id end
    if not IsValid(bike) and IsValid(ply) and IsValid(ply.BMXBike) then bike = ply.BMXBike end
    return bike, (IsValid(bike) and bike.BikeID) or "stock"
end

local function celebrate(ply, stat, v)
    local idx = 1
    for i, s in ipairs(S.Stats) do if s == stat then idx = i end end
    net.Start("bmx_newbest")
        net.WriteUInt(idx, 3)
        net.WriteFloat(v)
    net.Send(ply)
end

local function note(ply, id, stat, v, course)
    if S.Record(ply, id, stat, v, course) then
        celebrate(ply, stat, round(stat, v))
        return true
    end
    return false
end
S.Note = note            -- a value from something that has no public hook (a time trial's)

-- Scoring off (bmx_scoring 0) never reaches here: the tricks do not fire.
hook.Add("BMX_TrickLanded", "BMX.Scores", function(ply, trick, points, bike)
    if not S.Counts(ply, bike) then return end
    local _, id = S.VehicleOf(ply, bike)
    note(ply, id, "trick", points)
    -- The extra fields the scoring puts on a trick: how long it was held, how
    -- long it was on a rail, how long the bike was up. Absent = not that kind.
    if trick.held  then note(ply, id, "manual", trick.held) end
    if trick.grind then note(ply, id, "grind", trick.grind) end
    if trick.air and trick.air > 0 then note(ply, id, "air", trick.air) end
end)

hook.Add("BMX_ComboBanked", "BMX.Scores", function(ply, chain, total)
    local bike, id = S.VehicleOf(ply)
    if not S.Counts(ply, bike) then return end
    note(ply, id, "combo", total)
end)

--------------------------------------------------------------------------
-- Writing it down: batched, and once on the way out.
--------------------------------------------------------------------------
timer.Create("BMX.Scores.Save", S.SaveEvery, 0, function() S.Save() end)
hook.Add("ShutDown", "BMX.Scores.Save", function() S.Save() end)

--------------------------------------------------------------------------
-- The wire. A client asks (the panel, a leaderboard sign) and is answered with
-- the top ten of every stat plus its own bests. Rate-limited per player,
-- because a sign on every client asks, and a client can ask in a loop.
--------------------------------------------------------------------------
-- `asked`: what the client called it, when that is not what it gets (below).
local function send(ply, bikeId, asked)
    net.Start("bmx_scores")
        net.WriteString(asked or bikeId or "")
        net.WriteString(S.Course())          -- which course the times are for, "" = none here
        for _, stat in ipairs(S.Stats) do
            local top = S.Top(stat, bikeId)
            net.WriteUInt(#top, 4)
            for _, e in ipairs(top) do
                net.WriteString(e.name or "?")
                net.WriteFloat(e.v)
                net.WriteBool(e.sid == sidOf(ply))
            end
            local mine
            local function mind(v)
                if v and (not mine or better(stat, v, mine)) then mine = v end
            end
            if bikeId and bikeId ~= "" then
                mind(S.Personal(ply, stat, bikeId))
            else
                for id in pairs(S.data.bikes) do
                    mind(S.Personal(ply, stat, id))
                end
                for _, perBike in pairs(S.session[sidOf(ply)] or {}) do mind(perBike[S.Key(stat)]) end
            end
            net.WriteFloat(mine or 0)        -- 0 = none
        end
    net.Send(ply)
end
S.Send = send

net.Receive("bmx_scores_req", function(_, ply)
    if not IsValid(ply) then return end
    if CurTime() < (ply.BMXScoresNext or 0) then return end
    ply.BMXScoresNext = CurTime() + 1
    -- A vehicle this server does not have (a sign from a dupe, an addon taken off) gets
    -- the every-vehicle table, under the name it was asked for by: the client keeps a
    -- table per name, and one that never came back would be asked for every second.
    local asked = string.sub(net.ReadString(), 1, 64)
    send(ply, BMX.Bikes[asked] and asked or "", asked)
end)

concommand.Add("bmx_scores_reset", function(ply)
    if IsValid(ply) and not ply:IsSuperAdmin() then return end
    S.data, S.session = { bikes = {} }, {}
    S.Save(true)
    BMX.Tell(ply, "scores for %s cleared", tostring(game.GetMap()))
end)

S.Load()
