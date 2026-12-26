--[[--------------------------------------------------------------------------
    What the bot can ride and what a vehicle can do (sv_botride.lua), and the
    three things that ask it: auto ride, the bot's spawn and seat, and SKATE
    turning down a set somebody's vehicle cannot do.
----------------------------------------------------------------------------]]

local F = require("lib.fixture")
local BF = require("lib.board")

-- The addon says which family a trick belongs to from 1.5 (BMX.TricksFor). On one
-- before that, stand in for it the way it reads there: what is on the skateboard's own
-- list is the board's, bar the 360 every vehicle spins, and a stoppie takes a front brake.
local function server()
    local sv = F.server()
    local B = sv.env.BMX
    if not B.TricksFor then
        local board = {}
        for _, id in ipairs(B.Vehicles.skateboard.tricks) do board[id] = id ~= "spin360" end
        B.TricksFor = function(def)
            local out = {}
            for _, id in ipairs(B.TrickOrder) do
                if B.VehicleAllows(def, id) and (not board[id] or (def and def.input == "board"))
                    and not (id == "stoppie" and def and def.input == "bike_rearonly") then
                    out[#out + 1] = B.Tricks[id]
                end
            end
            return out
        end
    end
    return sv, sv.env, B.Bot
end

local function heard(ply, words)
    local n = 0
    for _, l in ipairs(ply._chat or {}) do if l:find(words, 1, true) then n = n + 1 end end
    return n
end

local function land(E, ply, name, count)
    E.hook.Run("BMX_TrickLanded", ply, { name = name, count = count or 1, points = 100 }, 100, ply.BMXBike)
end

local function on(sv, ply, id)
    local bike = id == "skateboard" and BF.board(sv, sv.env.Vector(0, 300, 20)) or F.bike(sv, sv.env.BMX.ClassFor(id))
    ply:EnterVehicle(bike:GetPod())
    T.eq(ply.BMXBike, bike, ply:Nick() .. " is on the " .. id)
    return bike
end

--------------------------------------------------------------------------
-- What it rides
--------------------------------------------------------------------------
T.test("botride: every vehicle there is, ridden or refused", function()
    local _, E, Bot = server()
    local rides = { stock = true, mini = true, cruiser = true, road = true, fixie = true, city = true,
        ebike = true, emoto = true, moped = true, dh = true, fourbar = true, highpivot = true, twinlink = true,
        skateboard = true,
        penny = false, unicycle = false, tandem = false, scooter = false, dirtbike = false,
        skates = false, testcart = false }
    local seen = 0
    for id, def in pairs(E.BMX.Vehicles) do
        local ok, why = Bot.CanRide(def)
        if rides[id] ~= nil then
            seen = seen + 1
            T.eq(ok, rides[id], id .. ": " .. tostring(why))
        end
        if not ok then T.ok(why and why:find(def.printName, 1, true), id .. " is named in the refusal: " .. tostring(why)) end
    end
    T.ok(seen >= 18, "the registry has them: " .. seen)
    T.eq((Bot.CanRide(nil)), false, "no vehicle at all")
end)

T.test("botride: the bot spawns on what is asked for, or not at all", function()
    local sv, E, Bot = server()
    local a = sv:player("Admin")
    a._admin, a._superadmin = true, true
    local made = 0
    E.player.CreateNextBot = function(name) made = made + 1 return sv:player(name, { bot = true }) end
    local b, why = Bot.Spawn(E.Vector(0, 0, 0), 0, "skateboard")
    T.ok(b, "a board bot: " .. tostring(why))
    T.eq(b.bike.BikeID, "skateboard", "on a skateboard")
    T.eq(Bot.Spawn(E.Vector(0, 200, 0), 0).bike.BikeID, "stock", "none named: the stock bike")
    local before = #E.player.GetAll()
    for _, id in ipairs({ "penny", "scooter", "skates", "nosuchthing" }) do
        local none, no = Bot.Spawn(E.Vector(0, 0, 0), 0, id)
        T.eq(none, nil, id .. " is refused")
        T.ok(no and #no > 10, "and says why: " .. tostring(no))
    end
    T.eq(#E.player.GetAll(), before, "and no bot is left standing there")
    sv:command("bmx_bot_spawn", a, "penny")
    T.eq(heard(a, "no bot: the trick bot cannot ride this one (Penny-Farthing)"), 1, "said to whoever asked")
    T.eq(made, 2, "two bots in all")
end)

T.test("botride: what a bot rides against each host", function()
    local _, E, Bot = server()
    T.eq(Bot.RideFor("skateboard"), "skateboard", "a board for a board")
    T.eq(Bot.RideFor("cruiser"), "cruiser", "the same bike for a bike")
    local moto = Bot.RideFor("dirtbike")
    T.ok(moto and E.BMX.Vehicles[moto].family == "moto", "one of the family it can ride for a dirt bike: " .. tostring(moto))
    for _, id in ipairs({ "scooter", "skates", "penny", "unicycle", "tandem" }) do
        local r, why = Bot.RideFor(id)
        T.eq(r, nil, "nothing for the " .. id)
        T.ok(why and why:find("cannot ride", 1, true), tostring(why))
    end
end)

--------------------------------------------------------------------------
-- What a vehicle can do
--------------------------------------------------------------------------
T.test("botride: a scored name is taken apart into the tricks in it", function()
    local _, _, Bot = server()
    local function parts(n)
        local p, all = Bot.TrickParts(n)
        return table.concat(p, "+") .. (all and "" or "?")
    end
    T.eq(parts("360"), "360", "a name that is not its id")
    T.eq(parts("Barrel Roll"), "barrel roll", "two words")
    T.eq(parts("Backflip Superman"), "backflip+superman", "a compound")
    T.eq(parts("2x Tailwhip to Barspin"), "barspin+tailwhip", "a count and a joint")
    T.eq(parts("Switch Kickflip"), "kickflip", "how it was ridden")
    T.eq(parts("Fakie Nollie Heelflip"), "heelflip", "both")
    T.eq(parts("Nose Manual"), "nose manual", "the longer name, not the one inside it")
    T.eq(parts("Air Time"), "?", "not a registered trick")
    T.eq(parts("Kickflip Deluxe"), "kickflip?", "somebody else's trick is not a kickflip")
    T.ok(Bot.SameTrick("Superman Backflip", "Backflip Superman"), "either way round")
    T.ok(not Bot.SameTrick("Backflip", "Frontflip"), "two tricks")
    T.ok(Bot.SameTrick("50-50 Grind", "50-50"), "the board's 50-50, as the bot lists it and as it is paid")
    T.ok(Bot.SameTrick("50-50 Grind", "Switch 50-50") and not Bot.SameTrick("50-50 Grind", "Boardslide"), "and no other grind")
end)

T.test("botride: can this vehicle do that trick: yes, no, and no idea", function()
    local _, E, Bot = server()
    local V = E.BMX.Vehicles
    T.eq(Bot.CanDo(V.stock, "Backflip"), true, "a flip on a BMX")
    T.eq(Bot.CanDo(V.stock, "360"), true, "a 360")
    T.eq(Bot.CanDo(V.stock, "Backflip Superman"), true, "a compound")
    T.eq(Bot.CanDo(V.stock, "Kickflip"), false, "no kickflip on a BMX")
    T.eq(Bot.CanDo(V.skateboard, "Switch Kickflip"), true, "one on a board")
    T.eq(Bot.CanDo(V.skateboard, "Backflip"), false, "no backflip on a board")
    T.eq(Bot.CanDo(V.skateboard, "Backflip Superman"), false, "nor half of one")
    T.eq(Bot.CanDo(V.stock, "Triple Lindy"), nil, "no idea")
    -- An addon that cannot say: only a vehicle's own list says no.
    E.BMX.TricksFor = nil
    T.eq(Bot.CanDo(V.skateboard, "Backflip"), false, "still on its own list")
    T.eq(Bot.CanDo(V.stock, "Kickflip"), true, "and a BMX is not refused")
end)

T.test("botride: the show, and so auto ride, leaves out what the vehicle cannot do", function()
    local sv, E, Bot = server()
    E.GetConVar("bmx_bot_props"):SetString("1")        -- every trick, whatever the map has
    local function has(bike, name)
        for _, n in ipairs(Bot.TrickListFor(bike)) do if n == name then return true end end
        return false
    end
    local stock, city = F.bike(sv), F.bike(sv, "bmx_city", E.Vector(0, 200, 20))
    T.ok(has(stock, "Stoppie") and has(stock, "Backflip") and has(stock, "X-Up"), "a BMX does it all")
    T.ok(not has(city, "Stoppie"), "no stoppie without a front brake")
    T.ok(has(city, "Wheelie") and has(city, "Bunny Hop"), "but the rest")
    -- The tandem has a bike's controls and not one trick: auto ride would ride it round
    -- and round failing them.
    T.ok(not Bot.AutoRide.CanRide(F.bike(sv, "bmx_tandem", E.Vector(0, 400, 20))), "not the tandem")
    T.ok(Bot.AutoRide.CanRide(stock) and Bot.AutoRide.CanRide(BF.board(sv, E.Vector(0, 600, 20))), "a BMX and a board")
    T.ok(not Bot.AutoRide.CanRide(nil), "nor nothing")
end)

--------------------------------------------------------------------------
-- SKATE
--------------------------------------------------------------------------
local function seat(id)
    local sv, E, Bot = server()
    local host = sv:player("Host")
    host._admin, host._superadmin = true, true
    if id == "skates" then E.BMX.Worn.Equip(host, "skates") elseif id then on(sv, host, id) end
    E.player.CreateNextBot = function(name) return sv:player(name, { bot = true }) end
    E.hook.Run("PlayerSay", host, "/skate bot", false)
    local g = E.BMX.Games.Active()
    local bot = g and g.guests and g.guests[1]
    return sv, E, Bot, host, bot, g
end

T.test("skate: the bot comes on what its host is on, and one it cannot ride is said, not swapped for a BMX", function()
    local function ride(id)
        local _, _, Bot, host, bot = seat(id)
        return bot and Bot.brains[bot].bike.BikeID or nil, host
    end
    T.eq((ride(nil)), "stock", "on foot: a BMX")
    T.eq((ride("cruiser")), "cruiser", "a cruiser")
    T.eq((ride("skateboard")), "skateboard", "a skateboard")
    for _, id in ipairs({ "scooter", "skates" }) do
        local got, host = ride(id)
        T.eq(got, nil, "no bot against the " .. id)
        T.eq(heard(host, "no bot: the trick bot cannot ride this one"), 1, "and says so")
        T.eq(heard(host, "/skate bot again"), 1, "and what to do")
    end
end)

T.test("skate: a board bot sets board tricks and follows them, a BMX bot BMX ones", function()
    local function asks(id, theirSet, others)
        local sv, E, Bot, host, bot, g = seat(id)
        local asked = {}
        Bot.Perform = function(_, name) asked[#asked + 1] = name return true end
        g:Begin()
        land(E, host, theirSet)
        T.eq(g.phase, "follow", theirSet .. " stands")
        T.ok(g.current == bot, "the bot is up")
        T.eq(asked[1], theirSet, "and goes to do it")
        for _ = 1, 40 do                               -- its own set, many times: it is drawn at random
            g:StartSet(bot)
            local ok = false
            for _, n in ipairs(others) do if asked[#asked] == n then ok = true end end
            T.ok(ok, id .. " bot sets " .. tostring(asked[#asked]))
        end
        T.eq(#sv.errors, 0, table.concat(sv.errors, " | "))
    end
    asks("skateboard", "Kickflip", { "Kickflip", "Manual", "50-50 Grind" })
    asks("stock", "Backflip", { "Backflip", "Frontflip", "Barrel Roll", "360", "Wheelie", "Stoppie",
        "Crank Grind", "Double Peg Grind", "Tailwhip", "Barspin" })
end)

-- The trick it matched is paid while the bot is still riding out of it, and its own set
-- comes straight after: it was too busy to be told, and sat the whole turn out.
T.test("skate: a bot busy when its turn comes goes when it is free, and tries again after a miss", function()
    local sv, E, Bot, host, bot, g = seat("stock")
    local b, asked = Bot.brains[bot], {}
    Bot.Perform = function(_, name) asked[#asked + 1] = name return true end
    g:Begin()
    land(E, host, "Backflip")
    b.job = coroutine.create(function() while true do coroutine.yield() end end)
    land(E, bot, "Backflip")
    T.ok(g.phase == "set" and g.setter == bot, "the bot's set")
    sv:run(1)
    T.eq(#asked, 1, "still riding out of the last one")
    b.job = nil
    sv:run(0.5)
    T.eq(#asked, 2, "then it goes")
    sv:run(3)
    T.ok(#asked >= 3, "and again, that one having come to nothing: " .. #asked)
end)

T.test("skate: a set a follower's vehicle cannot do is turned down, with whose and why", function()
    local sv, E = server()
    local G = E.BMX.Games
    local a, b, c = sv:player("Ann"), sv:player("Bob"), sv:player("Cat")
    local g = G.Start("skate", a)
    g:Join(b) g:Join(c)
    on(sv, a, "skateboard")
    on(sv, b, "stock")                                 -- Cat is on foot
    g:Begin()
    land(E, a, "Kickflip")
    T.eq(g.phase, "set", "turned down")
    T.eq(g.owed[b] or 0, 0, "nobody pays for it")
    T.eq(heard(c, "Bob is on a BMX, which cannot do a Kickflip"), 1, "everybody hears whose and why")
    T.ok(g.turnEnds > sv.world.time, "the setter has the rest of their time")
    land(E, a, "360")
    T.eq(g.phase, "follow", "one they both have stands")
    -- The same the other way round, a compound, and a trick nobody has heard of.
    g:StartSet(b)
    land(E, b, "Backflip Superman")
    T.eq(g.phase, "set", "half of it is enough to turn it down")
    land(E, b, "Triple Lindy")
    T.eq(g.phase, "follow", "an unknown trick is let through")
    -- Somebody on foot can get on anything; somebody who is out does not follow.
    g:StartSet(a)
    b:ExitVehicle()
    land(E, a, "Kickflip")
    T.eq(g.phase, "follow", "nobody in the way now")
    T.eq(#sv.errors, 0, table.concat(sv.errors, " | "))
end)

T.test("skate: a vehicle cannot hide its rider for ever, and one with no tricks at all does not", function()
    local sv, E = server()
    local G = E.BMX.Games
    local a, b = sv:player("Ann"), sv:player("Bob")
    local g = G.Start("skate", a)
    g:Join(b)
    on(sv, a, "skateboard")
    on(sv, b, "stock")
    g:Begin()
    for i = 1, 3 do
        land(E, a, "Kickflip")
        T.eq(g.phase, "set", "turned down, time " .. i)
        T.eq(heard(b, "the next one counts"), i == 3 and 1 or 0, "with a warning on the last")
        sv:run(0.5)
    end
    land(E, a, "Kickflip")
    T.eq(g.phase, "follow", "the fourth stands")
    g:StartSet(a)
    land(E, a, "Kickflip")
    T.eq(g.phase, "set", "and the count starts again")

    local sv2, E2 = server()
    local c, d = sv2:player("Cy"), sv2:player("Di")
    local g2 = E2.BMX.Games.Start("skate", c)
    g2:Join(d)
    on(sv2, d, "penny")
    g2:Begin()
    land(E2, c, "Backflip")
    T.eq(g2.phase, "follow", "a penny-farthing turns nothing down")
end)

T.test("skate: one landing that pays several tricks is turned down once", function()
    local sv, E = server()
    local a, b = sv:player("Ann"), sv:player("Bob")
    local g = E.BMX.Games.Start("skate", a)
    g:Join(b)
    on(sv, a, "skateboard")
    on(sv, b, "stock")
    g:Begin()
    for i = 1, 3 do
        land(E, a, "Kickflip") land(E, a, "Heelflip")          -- the same tick
        T.eq(g.phase, "set", "landing " .. i .. ": neither stands")
        T.eq(g.excused[b], i, "and it is one excuse")
        sv:run(0.5)
    end
    -- What everybody can do still stands, whatever it was landed with.
    g:StartSet(a)
    g.excused = {}
    land(E, a, "Kickflip") land(E, a, "360")
    T.eq(g.target and g.target.name, "360", "the one in it that can be followed is the set")
end)
