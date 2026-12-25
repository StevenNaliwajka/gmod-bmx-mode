--[[--------------------------------------------------------------------------
    tests/modetour.lua

    WHAT THE GAMEMODE SAYS, SAID. Plays every game, marks a course out, asks for what is
    refused, opens the scores, stands at a sign, and writes down each line of chat and
    each text drawn or put in a panel, in order and once each:

        local seen = Tour({ wire = true, before = function(cl) ... end })
        seen[i] = { where = "skate", kind = "chat" | "draw" | "panel" | "console", text = }

    wire    the players' ChatPrint is the engine's, so a chat line goes over the net and
            is read by the client. Without it each line is what ChatPrint was handed.
    before  what is done to each client first: the language it reads.
    names   other names for the three players.

    It only uses what the gamemode has had since 1.1.0, so the same tour of that version
    gives the English to hold this one against (tests/modetour_en.lua).
----------------------------------------------------------------------------]]

local F = require("lib.fixture")

local LISTENS = { bmx_tell = "all", bmx_game = true, bmx_trial_course = true, bmx_trial_run = true, bmx_scores = true,
    bmx_newbest = true, bmx_bot_joined = "all" }

local function Tour(opts)
    opts = opts or {}
    local names = opts.names or { "Ann", "Bob", "Cat" }
    local seen, once, where = {}, {}, "?"
    local errors, clients = {}, {}
    local function note(kind, text)
        if type(text) ~= "string" or not text:find("[%a\128-\255]") or once[kind .. text] then return end
        once[kind .. text] = true
        seen[#seen + 1] = { where = where, kind = kind, text = text }
    end

    -- A client with the panels it needs and no more.
    local function client(world, me)
        local cl = F.client(world)
        local E = cl.env
        cl.localPlayer = me
        E.BMX.LocalBike = function() end                      -- the addon's own HUD is the addon's to test
        E.chat = { AddText = function(...)
            local line = {}
            for i = 1, select("#", ...) do local v = select(i, ...) if type(v) == "string" then line[#line + 1] = v end end
            note("chat", table.concat(line))
        end }
        local made = {}
        local any = { __index = function(_, k) if type(k) == "string" and k:match("^[A-Z]") then return function() end end end }
        local function new(class)
            local p = setmetatable({ class = class }, any)
            local function shows(_, t) note("panel", t) return new("?") end
            p.SetText, p.SetTitle, p.AddColumn, p.AddSheet = shows, shows, shows, shows
            function p:AddLine(...) for i = 1, select("#", ...) do note("panel", tostring((select(i, ...)))) end end
            function p:IsValid() return true end
            function p:IsHovered() return false end
            made[#made + 1] = p
            return p
        end
        E.vgui = { Create = new }
        E.cam.Start3D2D, E.cam.End3D2D = function() end, function() end
        E.EyeVector = function() return E.Vector(1, 0, 0) end
        E.CreateMaterial = function() return {} end
        E.render.SetMaterial = function() end
        E.Mesh = function() return { Draw = function() end, Destroy = function() end } end
        E.mesh = { Begin = function() end, Position = function() end, Color = function() end, AdvanceVertex = function() end, End = function() end }
        E.MATERIAL_TRIANGLES = 2
        cl.paintPanels = function()
            cl.texts = {}
            for _, p in ipairs(made) do local fn = rawget(p, "Paint") if fn then fn(p, 300, 92) end end
            for _, t in ipairs(cl.texts) do note("draw", t) end
        end
        if opts.before then opts.before(cl, E) end
        clients[#clients + 1] = cl
        return cl
    end

    -- A server with three players in it, a client of the first, and the way between them.
    local function stage(name, setup)
        where = name
        local sv = F.server()
        local E = sv.env
        local c = { sv = sv, E = E, B = E.BMX, G = E.BMX.Games, Tr = E.BMX.Trial }
        E.print = function(...) note("console", tostring((...))) end
        E.ErrorNoHalt = function() end
        if setup then setup(c) end
        local shim
        function c.player(nick, o)
            local p = sv:player(nick, o)
            shim = shim or p.ChatPrint
            -- (a reader of a translation: its game has said so, and nobody replaced its ChatPrint)
            if opts.wire then p.ChatPrint, p.BMXReadsTable = rawequal, true
            else p.ChatPrint = function(self, s) note("chat", s) return shim(self, s) end end
            return p
        end
        c.p = {}
        for i, n in ipairs(names) do c.p[i] = c.player(n) end
        c.cl = client(sv.world, c.p[1])
        local mine = setmetatable({ ChatPrint = function(_, s) note("chat", s) end }, { __index = c.p[1] })
        local at = #sv.world.wire
        local function to(m, ply)
            if type(m.to) == "table" and m.to[1] then
                for _, p in ipairs(m.to) do if p == ply then return true end end
                return false
            end
            return m.to == ply or m.to == "all" or m.to == nil
        end
        function c.see()
            while at < #sv.world.wire do
                at = at + 1
                local m = sv.world.wire[at]
                if LISTENS[m.name] == "all" or (LISTENS[m.name] and to(m, c.p[1])) then
                    c.cl.localPlayer = mine
                    c.cl:deliver(m)
                    c.cl.localPlayer = c.p[1]
                end
            end
            c.cl.texts = {}
            c.cl.env.hook.Run("HUDPaint")
            for _, t in ipairs(c.cl.texts) do note("draw", t) end
        end
        function c.run(secs) for _ = 1, math.ceil(secs / 0.25) do sv:run(0.25) c.see() end end
        function c.say(ply, text) E.hook.Run("PlayerSay", ply, text, false) c.see() end
        function c.command(name2, ply, ...) sv:command(name2, ply, ...) c.see() end
        function c.land(ply, trick, points, count)
            E.hook.Run("BMX_TrickLanded", ply, { name = trick, count = count or 1, points = points or 100 }, points or 100)
            c.see()
        end
        function c.crash(ply) E.hook.Run("BMX_Crashed", {}, ply, "impact", 0.5) c.see() end
        function c.tell(why) c.B.Tell(c.p[1], tostring(why)) c.see() end
        function c.done() for _, e in ipairs(sv.errors) do errors[#errors + 1] = where .. ": " .. e end end
        return c
    end
    local function on(c, ply, class, x)
        local bike = F.bike(c.sv, class, c.E.Vector(x or 0, 300, 20))
        ply:EnterVehicle(bike:GetPod())
        ply.BMXBike = bike
        return bike
    end
    local function hill(name, loop)
        return { name = name, loop = loop, gates = { { x = 0, y = 0, z = 0, yaw = 0, half = 96 }, { x = 500, y = 0, z = 0, yaw = 0, half = 96 },
            not loop and { x = 1000, y = 0, z = 0, yaw = 0, half = 96 } or nil } }
    end

    ----------------------------------------------------------------------
    -- The timed games and the words round every game
    ----------------------------------------------------------------------
    local c = stage("games")
    local a, b, d = c.p[1], c.p[2], c.p[3]
    c.say(a, "/join") c.say(a, "/leave") c.command("bmx_game_status", a)
    c.say(a, "/games")
    c.command("bmx_game_start", a, "chess") c.command("bmx_game_start", nil, "chess")
    c.command("bmx_game_start", a, "trial")
    c.tell(select(2, c.G.Start("chess", a)))
    c.say(a, "/skate bot")                                   -- no privilege
    c.say(b, "/attack") c.say(a, "/games") c.command("bmx_game_status", a) c.run(1)
    c.say(a, "/join") c.say(a, "/join") c.say(a, "/games") c.run(1)
    c.say(d, "/mambo")
    c.say(b, "/attack") c.say(d, "/games") c.command("bmx_game_status", a)
    c.tell(select(2, c.G.Active():Begin()))
    c.land(a, "Backflip", 1500) c.land(b, "Wheelie", 200) c.run(1)
    c.run(121)
    c.say(d, "/join") c.tell(select(2, c.G.Active():Join(d)))
    c.command("bmx_game_status", a)
    c.run(9)
    c.say(a, "/mambo") c.say(a, "/mambo")
    c.E.hook.Run("BMX_ComboBanked", a, { bonus = 10 }, 900) c.run(1) c.say(d, "/games") c.run(62) c.run(9)
    c.say(a, "/mambo") c.say(a, "/mambo") c.run(62) c.run(9)  -- nobody scores
    c.G.Start("attack", nil) c.G.nextAnnounce = 0 c.run(1)    -- a lobby with no host
    c.run(22)
    c.E.GetConVar("bmx_games_admin_only"):SetString("1")
    c.say(a, "/attack") c.say(a, "/games")
    c.G.Register("horse", { name = "HORSE", min = 1, max = 1, methods = {} })
    c.say(a, "/games")
    c.G.Active() c.G.Retire(c.G.Active() or { players = {} })
    c.G.nextAnnounce = 0
    c.G.Start("horse", a) c.say(b, "/join") c.G.Active():Begin() c.see()
    c.G.Active():Finish({}) c.run(1)
    c.done()

    ----------------------------------------------------------------------
    -- SKATE, by itself and with the bot
    ----------------------------------------------------------------------
    c = stage("skate")
    a, b, d = c.p[1], c.p[2], c.p[3]
    c.say(a, "/skate") c.say(a, "/skate") c.run(21)           -- alone: cancelled
    c.G.nextAnnounce = 0
    local g = c.G.Start("skate", a, { letters = "SK" })
    g:Join(b) g:Join(d) g:Begin() c.run(1) c.say(b, "/join")
    c.E.BMX.Scores.VehicleOf = (function(real) return function(ply)
        if ply == b and c.board then return c.board, "skateboard" end
        return real(ply)
    end end)(c.E.BMX.Scores.VehicleOf)
    c.board = c.sv.env.ents.Create(c.B.ClassFor("skateboard"))
    for _ = 1, 4 do c.land(a, "Backflip") c.run(0.5) end      -- turned down three times
    c.board = nil
    c.run(0.5) c.command("bmx_game_status", a)
    c.land(b, "Backflip") c.crash(d) c.run(1)                 -- one follows, one bails
    c.crash(b) c.run(1)                                       -- the setter bails
    c.run(46)                                                 -- the next runs out of time
    c.land(a, "Tailwhip", 100, 2) c.run(1)
    c.run(61)                                                 -- nobody follows
    for _ = 1, 30 do
        if g.state ~= "running" then break end
        if g.phase == "set" then c.land(g.setter, "Barspin") else c.crash(g.current) end
        c.run(0.5)
    end
    c.run(1)
    c.G.Retire(g)
    c.G.nextAnnounce = 0
    g = c.G.Start("skate", a, { letters = "S" }) g:Join(b) g:Begin() c.say(d, "/games") c.land(a, "360") c.run(31)
    c.G.Retire(g)
    c.G.nextAnnounce = 0
    g = c.G.Start("skate", a) g:Join(b) g:Begin() c.say(a, "/leave") c.run(1)
    g.players = {} g:Conclude() c.see()
    g.players = { a } g.state = "running" g.owed = { [a] = 5 } g:Conclude() c.run(1)
    c.done()

    c = stage("the bot")
    a, b = c.p[1], c.p[2]
    a._admin, a._superadmin = true, true
    a._eyeTrace = { Hit = true, HitPos = c.E.Vector(0, 0, 0), HitNormal = c.E.Vector(0, 0, 1) }
    b._eyeTrace = a._eyeTrace
    local Bot = c.B.Bot
    c.command("bmx_bot_spawn", b)
    c.command("bmx_bot_spawn", a, "nope") c.command("bmx_bot_spawn", a, "scooter")
    c.E.player.CreateNextBot = function() return c.E.NULL end
    c.command("bmx_bot_spawn", a) c.command("bmx_bot_spawn", nil)
    c.E.player.CreateNextBot = function(n) return c.sv:player(n, { bot = true }) end
    local create = c.E.ents.Create
    c.E.ents.Create = function() return c.E.NULL end
    c.command("bmx_bot_spawn", a)
    c.E.ents.Create = create
    local most = c.E.game.MaxPlayers
    c.E.game.MaxPlayers = function() return 1 end
    c.command("bmx_bot_spawn", a)
    c.E.game.MaxPlayers = most
    c.command("bmx_bot_spawn", a) c.run(2)
    c.cl.paintPanels()
    c.command("bmx_bot_trick", a, "nope")
    for _, brain in pairs(Bot.brains) do
        Bot.Perform(brain, "Wheelie")
        brain.jobDone(true)
        break
    end
    c.see()
    c.command("bmx_bot_remove", a)
    c.say(a, "/attack bot") c.say(a, "/attack") c.say(a, "/attack bot") c.G.Retire(c.G.Active())
    on(c, a, "bmx_scooter") c.say(a, "/skate bot") c.G.Retire(c.G.Active())
    c.B.Bot = nil c.say(a, "/skate bot") c.G.Retire(c.G.Active()) c.B.Bot = Bot
    c.say(b, "/skate") c.say(b, "/skate bot") c.G.Retire(c.G.Active())
    -- Auto ride, and why not
    local bike = a.BMXBike
    c.tell(select(2, c.E.hook.Run("BMX_AutoRideStart", a, bike)))
    c.G.nextAnnounce = 0
    local stock = on(c, b, "bmx_base", 400)
    c.G.Start("attack", b)
    c.tell(select(2, c.E.hook.Run("BMX_AutoRideStart", b, stock)))
    Bot.brains[b] = { ply = b }
    c.tell(select(2, c.E.hook.Run("BMX_AutoRideStart", b, stock)))
    Bot.brains[b] = nil
    c.done()

    ----------------------------------------------------------------------
    -- Time trials: marking a course out, and riding it
    ----------------------------------------------------------------------
    c = stage("marking a course")
    a, b = c.p[1], c.p[2]
    a._admin, a._superadmin = true, true
    local function course(...) c.command("bmx_course", a, ...) end
    c.E.GetConVar("bmx_trials"):SetString("1")
    c.command("bmx_course", b, "start") c.command("bmx_course", nil, "start") c.command("bmx_course", nil, "list")
    course() course("list") course("check") course("undo") course("save", "x") course("loop")
    c.say(a, "/trial")
    course("start") course("loop") course("save", "x") course("check") course("undo") course("check") course("finish")
    course("check") course("loop") course("save", "no spaces!") course("save", "hill")
    course("start") course("check") course("loop") course("save", "ring") course("list")
    c.E.GetConVar("bmx_trials"):SetString("0")
    course("start") course("check") course("loop") course("save", "ring2")
    course("delete", "ring2") course("delete", "ring2") course("show", "nope") course("show", "hill") c.run(0.5) course("hide")
    course("start")
    for _ = 1, 25 do course("check") end
    course("hide")
    local gate = c.Tr.Gate
    c.Tr.Gate = function() return nil end
    course("start")
    c.Tr.Gate = gate
    for _, bad in ipairs({ "x", { name = "a", gates = 1 }, { name = "a", gates = {} }, { name = "a", gates = { 1, 2 } } }) do
        c.tell(select(2, c.Tr.Course(bad)))
    end
    local many = hill("a")
    for i = 1, 30 do many.gates[i] = many.gates[1] end
    c.tell(select(2, c.Tr.Course(many)))
    for i = 1, 40 do c.Tr.courses[i] = hill("c" .. i) end
    c.tell(select(2, c.Tr.Put(hill("one-more"))))
    c.done()

    for _, loop in ipairs({ false, true }) do
        c = stage(loop and "a loop" or "time trial")
        a, b = c.p[1], c.p[2]
        c.E.GetConVar("bmx_trials"):SetString("1")
        c.E.GetConVar("bmx_trial_minutes"):SetString("1")
        c.Tr.Put(hill("hill", loop)) c.Tr.Put(hill("run-2"))
        c.say(a, "/games") c.say(a, "/trial nowhere") c.say(a, "/trial hill") c.say(a, "/trial nowhere") c.say(a, "/trial run-2") c.say(a, "/trial hill")
        c.say(b, "/join") c.run(1)
        local ride = { on(c, a, "bmx_base"), on(c, b, "bmx_cruiser", 400) }
        local x, speed = { -50, -400 }, { 300, 200 }
        for i = 1, 2 do
            ride[i].GetPos = function() return c.E.Vector(x[i], 0, 14) end
            ride[i]:GetPhysicsObject():EnableMotion(false)    -- (it goes where x says)
        end
        c.say(a, "/trial")
        a._admin = true c.command("bmx_course", a, "show", "hill")
        -- `secs` of riding, a tick at a time.
        local function go(secs)
            local before, stop = c.sv.world.time, c.sv.world.time + secs
            c.sv:run(secs + 1, function()
                local now = c.sv.world.time
                for i = 1, 2 do x[i] = x[i] + speed[i] * (now - before) end
                before = now
                c.see()
                return now >= stop
            end)
        end
        go(1) c.crash(a) go(1) c.crash(a) go(2.5) c.run(1)
        x[1] = -50 c.run(5) go(4.2) c.run(1)                  -- a faster one, with no fault
        x[1] = -50 c.run(5) go(1) speed[1] = 150 go(6) c.run(5) speed[1] = 300
        c.command("bmx_game_status", a)
        if not loop then
            local function off(how, undo) x[1] = -50 c.run(0.5) go(0.6) how() c.run(0.5) undo() c.run(0.5) end
            local function nothing() end
            off(function() x[1] = 900 end, nothing)
            off(function() a.BMXBike = ride[2] end, function() a.BMXBike = ride[1] end)
            off(function() ride[1].BMXCarried = true end, function() ride[1].BMXCarried = false end)
            local counts = c.G.Counts
            off(function() c.G.Counts = function() return false, "scripted" end end, function() c.G.Counts = counts end)
            off(function() c.G.Counts = function() return false, "noclip" end end, function() c.G.Counts = counts end)
            off(function() a.Alive = function() return false end end, function() a.Alive = nil end)
        else
            c.E.hook.Run("BMX_Crashed", {}, a, "impact", 0.5)
            x[1] = 10 c.run(0.5) x[1] = 450 go(1)
        end
        for _, r in ipairs(ride) do r:Remove() end
        a.BMXBike, b.BMXBike = nil, nil
        c.run(61)
        c.done()
    end
    c = stage("nobody finishes")
    c.E.GetConVar("bmx_trials"):SetString("1")
    c.E.GetConVar("bmx_trial_minutes"):SetString("1")
    c.Tr.Put(hill("hill"))
    c.say(c.p[1], "/trial") c.say(c.p[1], "/trial") c.run(61)
    c.done()

    ----------------------------------------------------------------------
    -- The scores, their window and their sign; tidying up
    ----------------------------------------------------------------------
    c = stage("scores")
    a, b = c.p[1], c.p[2]
    c.E.GetConVar("bmx_trials"):SetString("1")
    local CS = c.cl.env.BMX.Scores
    local function sign(stat)
        return setmetatable({
            GetPos = function() return a:GetPos() end, DrawModel = function() end,
            GetStat = function() return stat end, GetBike = function() return "" end,
            OBBMins = function() return c.cl.env.Vector(-24, -36, -2) end, OBBMaxs = function() return c.cl.env.Vector(24, 36, 2) end,
            LocalToWorld = function(_, v) return v end, LocalToWorldAngles = function(_, v) return v end,
        }, { __index = c.cl.env.scripted_ents.Get("bmx_leaderboard") })
    end
    local function look()
        for _, stat in ipairs(CS.Stats) do
            c.cl.texts = {}
            sign(stat):Draw()
            for _, t in ipairs(c.cl.texts) do note("draw", t) end
        end
        CS.OpenPanel()
        c.cl.paintPanels()
    end
    look()
    c.B.Scores.Send(a, "") c.see() look()
    c.Tr.Put(hill("hill"))
    for i, stat in ipairs(CS.Stats) do
        c.B.Scores.Note(a, "stock", stat, 1000 * i + 0.5, stat == "time" and "hill" or nil)
        c.B.Scores.Note(b, "stock", stat, 2000 * i, stat == "time" and "hill" or nil)
        c.see() c.run(4)
    end
    c.B.Scores.Send(a, "") c.see() look()
    c.sign = { IsValid = function() return true end, GetClass = function() return "bmx_leaderboard" end, SetStat = function() end, SetBike = function() end }
    a._admin, a._superadmin = true, true
    a._eyeTrace = { Hit = true, Entity = c.E.NULL }
    c.command("bmx_leaderboard_set", a)
    a._eyeTrace = { Hit = true, Entity = c.sign }
    c.command("bmx_leaderboard_set", a, "nope") c.command("bmx_leaderboard_set", a, "all", "nope")
    c.command("bmx_scores_reset", a) c.command("bmx_scores_reset", nil)
    where = "tidy"
    for n = 1, 2 do
        for i = 1, n do c.E.hook.Run("PlayerSpawnedSENT", a, F.bike(c.sv, "bmx_base", c.E.Vector(3000 + 200 * i, 3000 * n, 20))) end
        c.run(130)
    end
    c.done()

    for _, cl in ipairs(clients) do for _, e in ipairs(cl.errors) do errors[#errors + 1] = "client: " .. e end end
    return seen, errors, clients
end

return Tour
