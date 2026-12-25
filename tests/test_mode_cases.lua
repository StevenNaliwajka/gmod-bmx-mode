--[[--------------------------------------------------------------------------
    The mode's headless cases (sv_test_cases.lua), run here on the shim's plant
    before a real server sees them: a case that cannot run at all is found now,
    not at the end of an hour on a server. What they MEASURE is the server's.
----------------------------------------------------------------------------]]

local F = require("lib.fixture")
local BF = require("lib.board")

-- As much of the addon's Ctx (sv_test.lua) as these cases use.
local function context(sv, bike, bot)
    local E = sv.env
    local C = { bike = bike, bot = bot, ground = E.Vector(0, 0, sv.world.groundZ), runway = 0, fails = {}, lines = {} }
    function C:ok(cond, msg) if not cond then self.fails[#self.fails + 1] = msg end return cond end
    function C:log(m) self.lines[#self.lines + 1] = m end
    function C:wait(s) local t = E.CurTime() + s while E.CurTime() < t do coroutine.yield() end end
    function C:waitUntil(fn, timeout, label)
        local t = E.CurTime() + (timeout or 10)
        while E.CurTime() < t do if fn() then return true end coroutine.yield() end
        return self:ok(false, "timed out waiting for " .. tostring(label))
    end
    function C:input(t) F.input(self.bike, t) end
    return C
end

local function run(sv, name, bike, bot)
    local case = sv.env.BMX.Test.cases[name]
    T.ok(case, name .. " is a case")
    local ctx = context(sv, bike, bot)
    local co = coroutine.create(case.fn)
    local ok, err = coroutine.resume(co, ctx)
    sv:run(case.timeout, function()
        if ok and coroutine.status(co) ~= "dead" then ok, err = coroutine.resume(co, ctx) end
        return not ok or coroutine.status(co) == "dead"
    end)
    T.ok(ok, name .. " ran: " .. tostring(err))
    T.eq(coroutine.status(co), "dead", name .. " finished inside its timeout")
    T.eq(#sv.errors, 0, table.concat(sv.errors, " | "))
    return ctx
end

T.test("cases: the bot on a skateboard has a case for each of its tricks, in the full run", function()
    local sv = F.server()
    local S = sv.env.BMX.Test
    for _, n in ipairs(sv.env.BMX.Bot.BoardTrickList) do
        local id = "bot_board_" .. n:lower():gsub("[^%w]+", "_")
        T.ok(S.cases[id], id)
        T.eq(S.cases[id].vehicle, "skateboard", "on a board")
        T.ok(not S.cases[id].wip, "not parked")
    end
    for _, id in ipairs({ "bot_board_kickflip", "bot_board_manual" }) do
        local sv2 = F.server()
        local e = BF.board(sv2)
        local ctx = run(sv2, id, e, F.scripted(sv2, e))
        T.eq(#ctx.fails, 0, id .. ": " .. table.concat(ctx.fails, " | "))
    end
end)

T.test("cases: two board bots play a game of SKATE to its end", function()
    local sv = F.server()
    local E = sv.env
    E.player.CreateNextBot = function(name) return sv:player(name, { bot = true }) end
    local ctx = run(sv, "skate_game_with_board_bots")
    T.eq(#ctx.fails, 0, table.concat(ctx.fails, " | ") .. " / " .. table.concat(ctx.lines, " / "))
end)

T.test("cases: a time trial ridden by the harness's own rider, and a course through the disk", function()
    local sv = F.server()
    local E = sv.env
    E.RunConsoleCommand = function(name, v) E.GetConVar(name):SetString(v) end
    E.file.Delete = function(name) sv.files[name] = nil end
    E.engine = E.engine or {}
    E.engine.TickInterval = E.engine.TickInterval or function() return sv.world.dt end
    local bike = F.bike(sv)
    local ctx = run(sv, "trial_times_a_ride", bike, F.scripted(sv, bike))
    T.eq(#ctx.fails, 0, table.concat(ctx.fails, " | ") .. " / " .. table.concat(ctx.lines, " / "))
    T.eq(#E.BMX.Trial.courses, 0, "and it leaves no course behind")
    T.eq(E.GetConVar("bmx_trials"):GetBool(), false, "nor the game switched on")
    local function kept()
        for name in pairs(sv.files) do if name:find("course", 1, true) or name:find("scores", 1, true) then return name end end
    end
    T.eq(kept(), nil, "nor a file")

    ctx = run(sv, "trial_course_survives_the_disk")
    T.eq(#ctx.fails, 0, table.concat(ctx.fails, " | "))
    T.eq(kept(), nil, "no file left either")
end)
