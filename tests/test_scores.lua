--[[--------------------------------------------------------------------------
    Personal bests and the leaderboard (sv_scores.lua): bests update and
    persist, the table sorts and caps, a write is batched, and nothing a bot,
    a noclipper or a physgun produced is counted.
----------------------------------------------------------------------------]]

local F = require("lib.fixture")
local gmod = require("lib.gmod")

local PATH = "bmx/scores/gm_flatgrass.json"

local function setup()
    local sv = F.server()
    local E = sv.env
    return sv, E, E.BMX.Scores
end

-- A trick as the scoring hands it to the public hook.
local function land(E, ply, trick, bike)
    E.hook.Run("BMX_TrickLanded", ply, trick, trick.points, bike)
end

local function newBests(sv)
    local n = 0
    for _, m in ipairs(sv.world.wire) do if m.name == "bmx_newbest" then n = n + 1 end end
    return n
end

T.test("scores: a landed trick sets the bests it carries, and tells the rider", function()
    local sv, E, S = setup()
    local bike = F.bike(sv)
    local ply = F.rider(sv, bike)
    land(E, ply, { name = "Backflip", count = 1, points = 500, air = 1.234 }, bike)
    T.eq(S.Personal(ply, "trick", "stock"), 500, "best trick")
    T.eq(S.Personal(ply, "air", "stock"), 1.23, "biggest air, to the hundredth")
    T.eq(S.Personal(ply, "manual", "stock"), nil, "no manual in a flip")
    T.eq(newBests(sv), 2, "a NEW BEST for each of the two")

    land(E, ply, { name = "Wheelie", count = 1, points = 90, held = 3.5 }, bike)
    T.eq(S.Personal(ply, "manual", "stock"), 3.5, "a wheelie is a manual")
    T.eq(S.Personal(ply, "trick", "stock"), 500, "and a smaller trick does not lower the best")

    land(E, ply, { name = "Crank Grind", count = 1, points = 140, grind = 2.25 }, bike)
    T.eq(S.Personal(ply, "grind", "stock"), 2.25, "grind seconds")
end)

-- The skates have no entity: the addon hands the hooks the player where a bike's trick
-- has its bike, and every skate score was filed as a stock BMX one.
T.test("scores: a skater's tricks, grinds, airs and combos are filed under skates, not the stock bike", function()
    local sv, E, S = setup()
    local ply = sv:player("Skater")
    local w = E.BMX.Worn.Equip(ply, "skates")
    T.ok(w, "on skates")
    -- Through the addon's own scoring for a wearer, the way a landing does it.
    w.proxy:AwardTricks({ { name = "Soul Grind", count = 1, points = 200, grind = 2.5 } })
    w.proxy:AwardTricks({ { name = "360", count = 1, points = 250, air = 0.8 } })
    E.BMX.ComboEnd(w.proxy, true)
    local paid = S.Personal(ply, "trick", "skates")
    T.ok(paid and paid >= 250, "best trick on skates: " .. tostring(paid))
    T.eq(S.Personal(ply, "grind", "skates"), 2.5, "the grind")
    T.eq(S.Personal(ply, "air", "skates"), 0.8, "the air")
    T.ok(S.Personal(ply, "combo", "skates"), "the banked combo")
    for _, stat in ipairs(S.Stats) do
        T.eq(S.Personal(ply, stat, "stock"), nil, "nothing on the stock bike: " .. stat)
    end
    T.eq(#S.Top("trick", "skates"), 1, "and it is on the skates' table")

    -- Getting on a bike closes the skates' chain while the player has both: it is theirs.
    E.BMX.ComboAdd(w.proxy, { { name = "Soul Grind", points = 5000 }, { name = "360", points = 5000 } })
    local bike = F.bike(sv)
    ply.BMXBike = bike
    E.BMX.Worn.Unequip(ply)
    T.eq(S.Personal(ply, "combo", "stock"), nil, "not the bike's combo")
    T.ok(S.Personal(ply, "combo", "skates") >= 10000, "the skates'")

    -- And on the bike it is the bike's again.
    E.hook.Run("BMX_ComboBanked", ply, { n = 2 }, 700)
    T.eq(S.Personal(ply, "combo", "stock"), 700, "a bike's combo stays the bike's")
end)

T.test("scores: a lower or equal result is not a new best", function()
    local sv, E, S = setup()
    local bike = F.bike(sv)
    local ply = F.rider(sv, bike)
    T.ok(S.Record(ply, "stock", "trick", 400), "first is a best")
    T.ok(not S.Record(ply, "stock", "trick", 400), "equal is not")
    T.ok(not S.Record(ply, "stock", "trick", 399), "lower is not")
    T.ok(S.Record(ply, "stock", "trick", 401), "higher is")
    T.ok(not S.Record(ply, "stock", "trick", 0), "nothing is not a score")
    T.ok(not S.Record(ply, "stock", "trick", 0 / 0), "NaN is not a score")
end)

T.test("scores: a banked combo is the combo best, and a bailed one is nothing", function()
    local sv, E, S = setup()
    local bike = F.bike(sv)
    local ply = F.rider(sv, bike)
    sv:run(0.5)
    -- End to end through the real scoring: two tricks, ride away clean.
    bike:AwardTricks({ { name = "Backflip", count = 1, points = 500 } })
    sv:run(0.3)
    bike:AwardTricks({ { name = "Crank Grind", count = 1, points = 140 } })
    sv:run(1.3)
    T.eq(S.Personal(ply, "combo", "stock"), 1280, "640 + the 640 bonus")

    bike:AwardTricks({ { name = "Backflip", count = 1, points = 500 } })
    bike:AwardTricks({ { name = "Barrel Roll", count = 1, points = 400 } })
    bike:Crash("impact", 0.5)
    T.eq(S.Personal(ply, "combo", "stock"), 1280, "a bailed combo changes nothing")
end)

T.test("scores: the same player on two bikes keeps two bests", function()
    local sv, E, S = setup()
    local ply = sv:player("Two")
    S.Record(ply, "stock", "trick", 300)
    S.Record(ply, "cruiser", "trick", 900)
    T.eq(S.Personal(ply, "trick", "stock"), 300, "stock")
    T.eq(S.Personal(ply, "trick", "cruiser"), 900, "cruiser")
    local all = S.Top("trick")
    T.eq(#all, 1, "every bike: a player once")
    T.eq(all[1].v, 900, "at their best")
end)

T.test("scores: the table sorts best first and keeps ten", function()
    local sv, E, S = setup()
    for i = 1, 12 do
        S.Record(sv:player("P" .. i), "stock", "trick", i * 100)
    end
    local top = S.Top("trick", "stock")
    T.eq(#top, 10, "capped at ten")
    T.eq(top[1].v, 1200, "best first")
    T.eq(top[10].v, 300, "the two lowest fell off")
    for i = 2, #top do T.ok(top[i - 1].v >= top[i].v, "sorted at " .. i) end

    -- A player in the table improving moves them; it does not add a row.
    local p3 = nil
    for _, p in ipairs(sv.players) do if p:Nick() == "P3" then p3 = p end end
    S.Record(p3, "stock", "trick", 5000)
    top = S.Top("trick", "stock")
    T.eq(#top, 10, "still ten")
    T.eq(top[1].name, "P3", "P3 is first")
    local n = 0
    for _, e in ipairs(top) do if e.name == "P3" then n = n + 1 end end
    T.eq(n, 1, "once")
end)

T.test("scores: someone outside the top ten still gets a session best", function()
    local sv, E, S = setup()
    for i = 1, 10 do S.Record(sv:player("P" .. i), "stock", "trick", 1000 + i) end
    local low = sv:player("Low")
    T.ok(S.Record(low, "stock", "trick", 50), "a first result is a best, even off the table")
    T.eq(S.Personal(low, "trick", "stock"), 50, "kept for the session")
    T.ok(not S.Record(low, "stock", "trick", 40), "and compared against")
    T.eq(#S.Top("trick", "stock"), 10, "though the table is untouched")
end)

T.test("scores: saved to data/bmx/scores/<map>.json and loaded again", function()
    local sv, E, S = setup()
    local ply = sv:player("Saver")
    S.Record(ply, "stock", "combo", 2000)
    T.ok(S.Save(), "a dirty table is written")
    T.ok(sv.files[PATH], "at the map's own file: " .. tostring(next(sv.files)))
    T.ok(not S.Save(), "and a clean one is not written again")

    local world = gmod.World()
    local sv2 = gmod.Realm(world, "server")
    sv2.files[PATH] = sv.files[PATH]
    sv2:boot()
    local top = sv2.env.BMX.Scores.Top("combo", "stock")
    T.eq(#top, 1, "one entry came back")
    T.eq(top[1].name, "Saver", "with the name")
    T.eq(top[1].v, 2000, "and the value")
    T.eq(top[1].sid, ply:SteamID64(), "and the account it belongs to")
end)

T.test("scores: a broken file starts empty and says so, rather than breaking the load", function()
    local world = gmod.World()
    local sv = gmod.Realm(world, "server")
    sv.files[PATH] = "{ this is not json"
    sv:boot()
    T.eq(#sv.env.BMX.Scores.Top("combo"), 0, "empty")
    T.ok(#sv.errors > 0, "and reported")
end)

T.test("scores: writes are batched every 30 s and once more on shutdown", function()
    local sv, E, S = setup()
    local ply = sv:player("Batch")
    S.Record(ply, "stock", "trick", 700)
    sv:run(10)
    T.eq(sv.files[PATH], nil, "nothing written inside the window: not on the trick")
    sv:run(21)
    T.ok(sv.files[PATH], "written once the 30 s are up")

    sv.files[PATH] = nil
    S.Record(ply, "stock", "trick", 800)
    E.hook.Run("ShutDown")
    T.ok(sv.files[PATH], "and on the way out, however recent")
    T.ok(sv.files[PATH]:find("800", 1, true), "with the latest")
end)

T.test("scores: a bot, a scripted rider, a noclipper and a physgun do not count", function()
    local sv, E, S = setup()
    local bike = F.bike(sv)

    local bot = sv:player("Bot", { bot = true })
    T.ok(not S.Counts(bot, bike), "a bot")
    local sc = sv:player("Scripted")
    sc.BMXScripted = true
    T.ok(not S.Counts(sc, bike), "a scripted rider")
    T.ok(S.Counts(bot, bike, true), "unless a game invited it")

    local nc = sv:player("Noclip")
    nc._moveType = E.MOVETYPE_NOCLIP
    local ok, why = S.Counts(nc, bike)
    T.ok(not ok and why == "noclip", "noclip")

    local human = sv:player("Human")
    T.ok(S.Counts(human, bike), "a plain rider")

    -- SEATED IS NOT NOCLIP. The engine reports a player in a vehicle as
    -- MOVETYPE_NOCLIP, and every rider sits in the bike's pod: read as noclip, no
    -- rider's trick counted in a game or a score on a real server (the gamemode's
    -- in-game suite, skate_game_with_bots, 2026-11-09). The shim says what the
    -- engine says.
    local seated = sv:player("Seated")
    seated._vehicle = bike
    seated._moveType = E.MOVETYPE_NOCLIP
    T.ok(S.Counts(seated, bike), "a rider in the seat, which the engine calls noclip")
    local gameBot = sv:player("GameBot", { bot = true })
    gameBot._vehicle = bike
    gameBot._moveType = E.MOVETYPE_NOCLIP
    T.ok(S.Counts(gameBot, bike, true), "and a game's own bot in the seat")
    E.hook.Run("PhysgunPickup", sv:player("Griefer"), bike)
    T.ok(not S.Counts(human, bike), "a bike held in the physgun")
    E.hook.Run("PhysgunDrop", sv:player("Griefer"), bike)
    T.ok(not S.Counts(human, bike), "and for a moment after it lets go")
    sv:run(S.CarryGrace + 0.5)
    T.ok(S.Counts(human, bike), "then it counts again")

    -- Through the hooks, which is what matters.
    land(E, bot, { name = "Backflip", count = 1, points = 999 }, bike)
    land(E, nc, { name = "Backflip", count = 1, points = 999 }, bike)
    T.eq(#S.Top("trick"), 0, "none of it reached the table")
    land(E, human, { name = "Backflip", count = 1, points = 10 }, bike)
    T.eq(#S.Top("trick"), 1, "a plain rider's did")
end)

T.test("scores: a ridden bike's physgun pickup (already refused) does not taint it", function()
    local sv, E, S = setup()
    local bike = F.bike(sv)
    local ply = F.rider(sv, bike)
    T.eq(E.hook.Run("PhysgunPickup", sv:player("Stranger"), bike), false, "refused while ridden")
    T.ok(not bike.BMXCarried, "so the rider is not marked as carried")
    T.ok(S.Counts(ply, bike), "and still counts")
end)

T.test("scores: the client panel, the banner and the sign's data load and read the wire", function()
    local sv, E, S = setup()
    local ply = sv:player("Wire")
    S.Record(ply, "stock", "trick", 1500)
    S.Record(ply, "stock", "air", 2.5)
    land(E, ply, { name = "Backflip", count = 1, points = 1600 })   -- a NEW BEST, with its banner

    local cl = F.client(sv.world)
    cl.localPlayer = ply
    S.Send(ply, "")
    S.Send(ply, "stock")
    for _, m in ipairs(sv.world.wire) do
        if m.name == "bmx_scores" then cl:deliver(m) end
        if m.name == "bmx_newbest" then cl:deliver(m) end
    end
    local c = cl.env.BMX.ScoresCache()
    T.ok(c, "a cache arrived")
    T.eq(c.stats.trick.top[1].name, "Wire", "the name")
    T.eq(c.stats.trick.top[1].v, 1600, "the value")
    T.ok(c.stats.trick.top[1].mine, "marked as yours")
    T.eq(c.stats.air.mine, 2.5, "your own best")
    cl.env.hook.Run("HUDPaint")
    local saw = false
    for _, t in ipairs(cl.texts) do if t == "NEW BEST" then saw = true end end
    T.ok(saw, "the NEW BEST banner is drawn")
    T.eq(cl.env.BMX.Scores.Format("air", 2.5), "2.50 s", "seconds")
    T.eq(cl.env.BMX.Scores.Format("trick", 1234567), "1,234,567 pts", "points, with commas")
end)

--------------------------------------------------------------------------
-- A table per vehicle: the signs and the panel do not share one
--------------------------------------------------------------------------
-- A client whose requests really go to the server and back, paced by its clock. Returns
-- the client, a `step(seconds)` that runs `think` every tenth of one, and what was asked.
local function link(sv, ply)
    local cl = F.client(sv.world)
    cl.localPlayer, sv.localPlayer = ply, ply
    local seen, asked = #sv.world.wire, {}
    local function step(secs, think)
        for _ = 1, math.floor(secs * 10 + 0.5) do
            sv.world.time = sv.world.time + 0.1
            think()
            while seen < #sv.world.wire do
                seen = seen + 1
                local m = sv.world.wire[seen]
                if m.name == "bmx_scores_req" then
                    asked[#asked + 1] = m.items[1].value
                    sv:deliver(m)
                elseif m.name == "bmx_scores" or m.name == "bmx_newbest" then
                    cl:deliver(m)
                end
            end
        end
    end
    return cl, step, asked
end

-- The sign's own client code on a stand-in entity: the harness makes entities on the
-- server only, and has no 3D2D.
local function sign(cl, bike)
    local V = cl.env.Vector
    local pos = cl.localPlayer:GetPos()
    cl.env.cam.Start3D2D = cl.env.cam.Start3D2D or function() end
    cl.env.cam.End3D2D = cl.env.cam.End3D2D or function() end
    return setmetatable({
        GetPos = function() return pos end,
        GetStat = function() return "trick" end,
        GetBike = function() return bike end,
        DrawModel = function() end,
        OBBMins = function() return V(-24, -36, -2) end,
        OBBMaxs = function() return V(24, 36, 2) end,
        LocalToWorld = function(_, v) return pos + v end,
        LocalToWorldAngles = function(_, a) return a end,
    }, { __index = cl.env.scripted_ents.Get("bmx_leaderboard") })
end

local function drawn(cl, e)
    cl.texts = {}
    e:Draw()
    return table.concat(cl.texts, "|")
end

T.test("scores: two signs on different vehicles and an every-vehicle one each show their own table", function()
    local sv, E, S = setup()
    local ply = sv:player("Reader")
    S.Record(sv:player("Roadie"), "road", "trick", 700)
    S.Record(sv:player("Stocker"), "stock", "trick", 300)
    S.Record(sv:player("Skater"), "skates", "trick", 100)
    local cl, step, asked = link(sv, ply)
    local signs = { sign(cl, "road"), sign(cl, "stock"), sign(cl, "") }
    local function think() for _, s in ipairs(signs) do s:Think() end end
    step(5, think)
    for _ = 1, 3 do
        local a, b, c = drawn(cl, signs[1]), drawn(cl, signs[2]), drawn(cl, signs[3])
        T.ok(a:find("Roadie") and not a:find("Stocker"), "the road sign: " .. a)
        T.ok(b:find("Stocker") and not b:find("Roadie"), "the stock sign: " .. b)
        T.ok(c:find("Roadie") and c:find("Stocker") and c:find("Skater"), "every vehicle: " .. c)
        step(15, think)
    end
    T.ok(#asked <= 3 * 3 + 1, "about three requests every 20 s, not one a second: " .. #asked)
    T.eq(#cl.errors, 0, table.concat(cl.errors, " | "))
end)

T.test("scores: a sign for a vehicle the server does not have shows every vehicle, and does not ask for ever", function()
    local sv, E, S = setup()
    local ply = sv:player("Reader")
    S.Record(sv:player("Roadie"), "road", "trick", 700)
    local cl, step, asked = link(sv, ply)
    local odd = sign(cl, "hoverbike")
    step(15, function() odd:Think() end)
    T.eq(#asked, 1, "asked once in 15 s")
    T.ok(drawn(cl, odd):find("Roadie"), "and it has something to show")
end)

T.test("scores: a new best makes every table stale, and the ones on show are asked for again", function()
    local sv, E, S = setup()
    local ply = sv:player("Reader")
    S.Record(ply, "road", "trick", 700)
    local cl, step, asked = link(sv, ply)
    local signs = { sign(cl, "road"), sign(cl, "") }
    local function think() for _, s in ipairs(signs) do s:Think() end end
    step(4, think)
    T.eq(#asked, 2, "one each")
    E.hook.Run("BMX_TrickLanded", ply, { name = "Backflip", points = 900 }, 900,
        F.bike(sv, "bmx_road"))
    step(4, think)
    T.eq(#asked, 4, "and both again at once, not 20 s later")
    T.ok(drawn(cl, signs[1]):find("900 pts"), "the vehicle's")
    T.ok(drawn(cl, signs[2]):find("900 pts"), "and the every-vehicle one")
end)

-- There is no vgui offline: a panel that takes any call and keeps what matters.
local function fakeVgui(cl)
    local made = {}
    cl.env.vgui = { Create = function(class, parent)
        local p = { class = class, parent = parent, lines = {} }
        function p:SetText(t) self.text = t end
        function p:SetImage(i) self.image = i end
        function p:SetSize(w, h) self.w, self.h = w, h end
        function p:Clear() self.lines = {} end
        function p:AddLine(...) self.lines[#self.lines + 1] = { ... } end
        function p:AddColumn(n) self.column = n return { SetFixedWidth = function() end } end
        function p:IsValid() return not self.gone end
        function p:Remove() self.gone = true end
        function p:IsHovered() return false end
        made[#made + 1] = setmetatable(p, { __index = function(_, k)
            if type(k) == "string" and k:match("^[A-Z]") and k ~= "Think" and k ~= "Paint" then
                return function() end
            end
        end })
        return p
    end }
    return made
end

T.test("scores: the panel narrows to a vehicle by picture and name, skates too, and keeps its own table", function()
    local sv, E, S = setup()
    local ply = sv:player("Reader")
    S.Record(sv:player("Roadie"), "road", "trick", 700)
    S.Record(sv:player("Skater"), "skates", "trick", 100)
    local cl, step = link(sv, ply)
    local made = fakeVgui(cl)
    cl.env.BMX.Scores.OpenPanel()

    -- The rows: a picture each, the name painted, and the click.
    local rows, tricks, thinkers = {}, nil, {}
    for _, p in ipairs(made) do
        if p.class == "DButton" then
            cl.texts = {}
            p:Paint(200, 48)
            rows[cl.texts[1]] = p
        end
        if p.class == "DImage" then p.parent.pic = p.image end
        if p.class == "DListView" and p.column == "Best trick" then tricks = p end
        if rawget(p, "Think") then thinkers[#thinkers + 1] = p end
    end
    T.ok(rows["Every vehicle"] and rows["Road Bike"] and rows["Inline skates"], "named, not ids, the skates too")
    T.eq(rows["Inline skates"].pic, "entities/weapon_bmx_skates.png", "with the picture")

    local road = sign(cl, "road")
    local function think() road:Think() for _, p in ipairs(thinkers) do p:Think() end end
    step(3, think)
    T.eq(#tricks.lines, 2, "every vehicle: both riders")
    -- Picked while the pace is busy: it is not lost, it comes when its turn does.
    rows["Inline skates"]:DoClick()
    T.eq(#tricks.lines, 0, "nothing of another vehicle's while it waits")
    step(3, think)
    T.eq(#tricks.lines, 1, "the skates' table")
    T.eq(tricks.lines[1][2], "Skater", "its rider")
    step(30, think)
    T.eq(tricks.lines[1][2], "Skater", "and the sign behind it does not change it")
    T.ok(drawn(cl, road):find("Roadie"), "nor it the sign")
    T.eq(#cl.errors, 0, table.concat(cl.errors, " | "))
end)

T.test("scores: a sign is set to a vehicle by id, and an unknown one is said and not passed over", function()
    local sv, E = setup()
    local ply = sv:player("Admin")
    ply._admin, ply._superadmin = true, true
    local e = E.ents.Create("bmx_leaderboard")
    e:Spawn()
    ply._eyeTrace = { Hit = true, Entity = e }
    sv:command("bmx_leaderboard_set", ply, "trick", "Skates")
    T.eq(e:GetStat() .. " " .. e:GetBike(), "trick skates", "any case")
    T.eq(#(ply._chat or {}), 0, "nothing to say about it")
    sv:command("bmx_leaderboard_set", ply, "all", "hoverbike")
    T.eq(e:GetBike(), "", "every vehicle")
    T.ok((ply._chat or {})[1] and ply._chat[1]:find("no such vehicle: hoverbike", 1, true), "and told so")
end)
