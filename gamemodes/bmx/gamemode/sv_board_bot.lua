--[[--------------------------------------------------------------------------
    sv_board_bot.lua

    THE BOT ON A SKATEBOARD (G23): bmx_bot_spawn skateboard, then bmx_bot_trick
    Kickflip, Manual or "50-50 Grind". The bot is sv_bot.lua's, and so are the
    riding helpers (rideLine, pace, openRun, layRail); this file adds three tricks
    that write the board's input record (BMX.Board.InputOf) the way a player's keys
    would, and the list a board's show runs in. A bike bot's list is unchanged.

    THESE ARE WRITTEN FROM THE PLANT, NOT PROVED ON A SERVER, like the other
    unrun headless cases: the kickflip and the manual ride the same code the
    offline suite rides (tests/test_board_flips.lua, test_board_grind.lua); the
    50-50 has to find a rail by timing a pop over it, which is the part to watch
    on the first live run (`bmx_bot_status` says what each one managed).
----------------------------------------------------------------------------]]

BMX = BMX or {}

-- This file lives in the gamemode (the bot does), and the skateboard lives in
-- the addon: an addon without G23, or a load order without the bot, loads
-- nothing here rather than erroring.
if not (BMX.Bot and BMX.Bot.Tricks and BMX.Board and BMX.Board.InputOf) then return end

local Bot = BMX.Bot
local B = BMX.Board
local T = Bot.Tricks

Bot.BoardTrickList = { "Kickflip", "Manual", "50-50 Grind" }

function Bot.TrickListFor(bike)
    if B.IsBoard and B.IsBoard(bike) then return Bot.BoardTrickList end
    return Bot.TrickList
end

local function tick() coroutine.yield() end

-- The board's own keys, on top of the standard fields Brain:set writes.
local function board(b, t)
    t = t or {}
    local bi = B.InputOf(b.bike.input)
    bi.fwd, bi.side = t.fwd or 0, t.side or 0
    bi.w, bi.s = t.w or false, t.s or false
    bi.jump, bi.alt, bi.grab = t.jump or false, t.alt or false, t.grab or false
    bi.duck, bi.swap = false, false
    bi.flickF, bi.flickS = 0, 0
end

local function paidLike(b, t0, word)
    for _, s in ipairs(b.scored) do
        if s.t >= t0 and s.name:find(word, 1, true) then return s end
    end
end

local function isBoard(b) return B.IsBoard and B.IsBoard(b.bike) end

-- STEERING A BOARD DOWN A LINE, for rideLine's `extra`. The bike's gains (Brain:steerLean) are
-- too quick for a deck that has to lean before it turns: at 175 u/s it wove 5 degrees either
-- side twice a second, and popped turning. Softer both ways: the heading, and the line itself.
local function boardLine(b, dir)
    local yaw = math.deg(math.atan2(dir.y, dir.x))
    return function(_, _, lateral)
        local err = math.AngleDifference(yaw - math.Clamp(lateral * 0.35, -12, 12), b:yaw())
        local w = b:st().angVel
        return { lean = math.Clamp(-err / 60 + (w and math.deg(w.z) or 0) / 260, -1, 1) }
    end
end

-- Up to `speed` along a clear run, returns the direction.
local function rollUp(b, speed)
    local dir, len = b:openRun(700)
    if not dir or len < 500 then return nil, "no room" end
    local ok, why = b:rideLine(b.bike:GetPos(), dir, speed, function() return b:speed() >= speed - 8 end, 10, boardLine(b, dir))
    if not ok then return nil, why end
    return dir
end

T["Kickflip"] = function(b)
    if not isBoard(b) then return false, "not a skateboard" end
    local dir, why = rollUp(b, 110)
    if not dir then return false, why end
    local t0 = CurTime()
    -- Crouch for a full pop while rolling, then release with A held.
    local t = CurTime()
    while CurTime() - t < B.Tune.crouchMax + 0.05 do
        if not b:riding() then return false, "off the bike" end
        b:set({})
        board(b, { jump = true })
        tick()
    end
    board(b, { side = -1 })
    b:set({})
    local tf = CurTime()
    while CurTime() - tf < 1.0 do
        if not b:riding() then return false, "off the bike" end
        board(b, { side = CurTime() - tf < 0.2 and -1 or 0 })
        tick()
    end
    board(b, {})
    b:waitLanded(0.4, 3)
    if paidLike(b, t0, "Kickflip") and b:riding() then return true end
    return false, "no kickflip scored"
end

T["Manual"] = function(b)
    if not isBoard(b) then return false, "not a skateboard" end
    local dir, why = rollUp(b, 100)
    if not dir then return false, why end
    local t0, t = CurTime(), CurTime()
    while CurTime() - t < 2.2 do
        if not b:riding() then return false, "off the bike" end
        local m = b:st().board and b:st().board.meter or 0
        b:set({})
        -- W lowers the meter, S raises it (a manual).
        board(b, { grab = true, w = m > 0.1, s = m < -0.1, fwd = m > 0.1 and 1 or (m < -0.1 and -1 or 0) })
        tick()
    end
    board(b, {})
    b:waitLanded(0.4, 3)
    if paidLike(b, t0, "Manual") and b:riding() then return true end
    return false, "no manual scored"
end

T["50-50 Grind"] = function(b)
    if not isBoard(b) then return false, "not a skateboard" end
    local dir, len = b:openRun(1100)
    if not dir or len < 900 then return false, "no room" end
    -- Rolling along the run first, and the rail laid on the line the board is then on: it may
    -- have had to turn onto the run, 25 units to one side of it.
    local turned, no = b:rideLine(b.bike:GetPos(), dir, 90, function()
        return b:speed() > 60 and math.abs(math.AngleDifference(dir:Angle().y, b:yaw())) < 4
    end, 6, boardLine(b, dir))
    if not turned then return false, no end
    local start = b.bike:GetPos()
    local ground = start - Vector(0, 0, BMX.RestHeight(b.bike:Cfg()))
    local e = b:layRail("Crank Grind", ground + dir * 700, dir)
    if not e then return false, "could not lay a rail" end
    local lo, hi = Bot.RailBounds(e)
    local railStart = (lo + hi) * 0.5 - dir * (math.abs((hi - lo):Dot(dir)) * 0.5)
    local speed = 170
    local t0 = CurTime()
    -- A FULL CROUCH, AND THE RAIL MET ON THE WAY DOWN. The rail's top is 18 up. A tenth of a
    -- second of crouch pops the board 12 and drove its nose into the rail's end: 60 misses in
    -- 60 tries on a real server (2026-12-25). Held for all of crouchMax it goes 26. The middle
    -- of the board comes over the rail's end just after the top of the pop, so the nose is
    -- above it already and the trucks come down onto it.
    local hold = B.Tune.crouchMax + 0.03
    local g = physenv.GetGravity():Length()
    local popV = B.PopSpeed(B.PopHeight(hold), g)
    local fly = 1.1 * popV / g
    local pressed
    local line = boardLine(b, dir)
    local ok, why = b:rideLine(start, dir, speed, function()
        local toRail = (railStart - b.bike:GetPos()):Dot(dir)
        local v = b:speed()
        if not pressed and toRail < v * hold + (v + popV * B.Tune.popForward) * fly then pressed = CurTime() end
        if pressed then board(b, { jump = true }) end           -- the crouch, still steering
        return pressed and CurTime() - pressed >= hold
    end, 12, function(t, along, lateral)
        -- Straight for the last of the crouch: what it is turning at as it pops, it goes on
        -- turning at in the air, and a board 20 degrees off the rail stands on it.
        if pressed and CurTime() - pressed > hold * 0.5 then return { lean = 0 } end
        return line(t, along, lateral)
    end)
    if not ok then
        board(b, {})
        return false, why
    end
    -- The pop: SPACE up until the board has left the ground, then down again, which arms the grind.
    local tp, flown = CurTime(), false
    while b:riding() and not b:st().grind and CurTime() - tp < 1.5 do
        flown = flown or not b:st().grounded
        if flown and b:st().grounded and CurTime() - tp > 0.3 then break end      -- down beside it
        b:set({})
        board(b, { jump = flown })
        tick()
    end
    if not b:st().grind then why = "came down off the rail" end
    -- Along it, the meter held near the middle, and popped off just before its end (SPACE up):
    -- ridden off the end, the back half of the board catches on it, stops dead and tips over.
    local railLen = math.abs((hi - lo):Dot(dir))
    local tg = CurTime()
    while b:st().grind and CurTime() - tg < 6 do
        local m = b:st().board and b:st().board.meter or 0
        local left = railLen - (b.bike:GetPos() - railStart):Dot(dir)
        b:set({})
        board(b, { jump = left > 12 + b:speed() * 0.03, side = m > 0.1 and -1 or (m < -0.1 and 1 or 0) })
        tick()
    end
    board(b, {})
    b:waitLanded(0.5, 3)
    if paidLike(b, t0, "50-50") and b:riding() then return true end
    return false, why or "no 50-50 scored"
end
