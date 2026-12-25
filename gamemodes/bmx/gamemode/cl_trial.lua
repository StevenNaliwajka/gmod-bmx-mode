--[[--------------------------------------------------------------------------
    gamemodes/bmx/gamemode/cl_trial.lua

    A time trial on the rider's screen (games/trial.lua is the game):

        the gates   two striped posts, a bar across the top with a board on it that
                    says START, 2, 3 ... FINISH to somebody riding up to it, and on
                    the floor a line and arrows the way through. The one to ride
                    through next is gold, the rest are grey.
        the clock   top centre, counting up in hundredths, with the gate you are
                    looking for, your faults, and the last run when there is one.

    NOTHING IS A MODEL. A gate is boxes and flat shapes put together here, the
    letters too (a 5 x 7 grid of squares each), so there is nothing to download.

    WHAT IT COSTS. Each gate is two meshes, gold and grey, made one gate a frame
    after the course arrives (never in the frame that first draws them) and kept
    until it goes. Drawing them is one call a gate, for the ones in front of you
    and nearer than RANGE. No course, no hooks. bmx_trial_gates 0 draws none.
----------------------------------------------------------------------------]]

BMX = BMX or {}
local T = BMX.Trial

T.RANGE = 7000             -- units from the eye

local cvOn       -- the server's bmx_trials, which the settings list mirrors here
function T.On()
    cvOn = cvOn or GetConVar("bmx_trials")
    return cvOn ~= nil and cvOn:GetBool()
end

local cvGates = CreateClientConVar("bmx_trial_gates", "1", true, false,
    "BMX: draw the gates of the time trial you are in.")

--------------------------------------------------------------------------
-- The shape of a gate: a list of flat pieces, each four corners and a colour,
-- in the gate's own axes: x the way through, y to the left, z up.
--------------------------------------------------------------------------
-- Five wide and seven high, a row to a number, the leftmost square the biggest bit.
local FONT = {
    A = { 14, 17, 17, 31, 17, 17, 17 }, F = { 31, 16, 16, 30, 16, 16, 16 }, H = { 17, 17, 17, 31, 17, 17, 17 },
    I = { 14, 4, 4, 4, 4, 4, 14 },      N = { 17, 25, 21, 19, 17, 17, 17 }, R = { 30, 17, 17, 30, 20, 18, 17 },
    S = { 15, 16, 16, 14, 1, 1, 30 },   T = { 31, 4, 4, 4, 4, 4, 4 },
    ["0"] = { 14, 17, 19, 21, 25, 17, 14 }, ["1"] = { 4, 12, 4, 4, 4, 4, 14 },   ["2"] = { 14, 17, 1, 6, 8, 16, 31 },
    ["3"] = { 31, 1, 2, 6, 1, 17, 14 },     ["4"] = { 2, 6, 10, 18, 31, 2, 2 },  ["5"] = { 31, 16, 30, 1, 1, 17, 14 },
    ["6"] = { 6, 8, 16, 30, 17, 17, 14 },   ["7"] = { 31, 1, 2, 4, 8, 8, 8 },    ["8"] = { 14, 17, 17, 14, 17, 17, 14 },
    ["9"] = { 14, 17, 17, 15, 1, 2, 12 },
}
local DOT = 2.6            -- units a square of a letter is

local GOLD = { post = { 255, 190, 40 }, band = { 44, 40, 34 }, board = { 255, 200, 50 }, ink = { 26, 24, 20 }, floor = { 255, 196, 40 } }
local GREY = { post = { 196, 202, 210 }, band = { 70, 76, 86 }, board = { 52, 58, 68 }, ink = { 226, 230, 236 }, floor = { 150, 156, 164 } }
local WHITE, BLACK = { 236, 238, 240 }, { 24, 25, 28 }

-- Light from above and a little from the front, so that a post has sides.
local SIDE = { top = 1, front = 0.92, back = 0.7, left = 0.8, right = 0.62, under = 0.5 }

function T.GatePieces(half, label, look)
    local out = {}
    local function piece(c, shade, ...)
        out[#out + 1] = { c = c, s = shade, ... }
    end
    local function box(x0, x1, y0, y1, z0, z1, c)
        piece(c, SIDE.front, { x0, y1, z0 }, { x0, y0, z0 }, { x0, y0, z1 }, { x0, y1, z1 })
        piece(c, SIDE.back,  { x1, y0, z0 }, { x1, y1, z0 }, { x1, y1, z1 }, { x1, y0, z1 })
        piece(c, SIDE.left,  { x1, y1, z0 }, { x0, y1, z0 }, { x0, y1, z1 }, { x1, y1, z1 })
        piece(c, SIDE.right, { x0, y0, z0 }, { x1, y0, z0 }, { x1, y0, z1 }, { x0, y0, z1 })
        piece(c, SIDE.top,   { x0, y1, z1 }, { x0, y0, z1 }, { x1, y0, z1 }, { x1, y1, z1 })
        piece(c, SIDE.under, { x1, y1, z0 }, { x1, y0, z0 }, { x0, y0, z0 }, { x0, y1, z0 })
    end

    -- The posts: outside the gate, so what is between them is what counts. Down past the
    -- ground, for a slope.
    local H, W = T.HEIGHT, 7
    for s = -1, 1, 2 do
        local y0, y1 = s > 0 and half or -half - W, s > 0 and half + W or -half
        box(-W / 2, W / 2, y0, y1, -T.BELOW, 0, look.band)
        for k = 0, 6 do
            box(-W / 2, W / 2, y0, y1, H * k / 7, H * (k + 1) / 7, k % 2 == 0 and look.post or look.band)
        end
    end
    box(-W / 2, W / 2, -half - W, half + W, H, H + 6, look.post)

    -- The board, and its word on the side a rider comes from.
    local wide = #label * 6 * DOT - DOT
    local bw, z0, z1 = wide / 2 + 10, H + 6, H + 6 + 7 * DOT + 10
    box(-2, 2, -bw, bw, z0, z1, look.board)
    if label == "FINISH" or label == "START" then
        -- A row of black and white squares over it: the line that has a clock on it.
        local n = 12
        for r = 0, 1 do
            for k = 0, n - 1 do
                box(-2, 2, bw - (k + 1) * 2 * bw / n, bw - k * 2 * bw / n, z1 + r * 6, z1 + (r + 1) * 6,
                    (k + r) % 2 == 0 and WHITE or BLACK)
            end
        end
    end
    local left, top = wide / 2, z1 - 5
    for i = 1, #label do
        for r, bits in ipairs(FONT[label:sub(i, i)]) do
            -- A run of squares in a row is one piece.
            local from
            for k = 0, 5 do
                local lit = k < 5 and math.floor(bits / 2 ^ (4 - k)) % 2 == 1
                if lit and not from then from = k end
                if from and not lit then
                    local ya, yb = left - ((i - 1) * 6 + from) * DOT, left - ((i - 1) * 6 + k) * DOT
                    local za, zb = top - r * DOT, top - (r - 1) * DOT
                    piece(look.ink, 1, { -2.4, ya, za }, { -2.4, yb, za }, { -2.4, yb, zb }, { -2.4, ya, zb })
                    from = nil
                end
            end
        end
    end

    -- On the floor: the line, and three arrow heads before it.
    piece(look.floor, 1, { -3, half, 1.5 }, { -3, -half, 1.5 }, { 3, -half, 1.5 }, { 3, half, 1.5 })
    local a = math.min(26, half * 0.6)
    for k = 1, 3 do
        local x = -14 - k * 22
        piece(look.floor, 1, { x - 14, a, 1.5 }, { x, 0, 1.5 }, { x + 9, 0, 1.5 }, { x - 5, a, 1.5 })
        piece(look.floor, 1, { x, 0, 1.5 }, { x - 14, -a, 1.5 }, { x - 5, -a, 1.5 }, { x + 9, 0, 1.5 })
    end
    return out
end

-- What the board of gate i says.
function T.LabelOf(course, i)
    if i == 1 then return "START" end
    if i == #course.gates and not course.loop and not course.open then return "FINISH" end
    return tostring(i - 1)
end

--------------------------------------------------------------------------
-- Meshes
--------------------------------------------------------------------------
local mat
function T.Warm()
    mat = mat or CreateMaterial("bmx_trial_gate", "UnlitGeneric", {
        ["$basetexture"] = "color/white", ["$vertexcolor"] = "1", ["$nocull"] = "1",
    })
end

local function build(g, label, look)
    local pieces = T.GatePieces(g.half, label, look)
    local im = Mesh(mat)
    local floor = math.floor
    mesh.Begin(im, MATERIAL_TRIANGLES, #pieces * 2)
    for _, p in ipairs(pieces) do
        local r, gr, b = floor(p.c[1] * p.s), floor(p.c[2] * p.s), floor(p.c[3] * p.s)
        for _, k in ipairs({ 1, 2, 3, 1, 3, 4 }) do
            local v = p[k]
            mesh.Position(Vector(g.x + v[1] * g.fx - v[2] * g.fy, g.y + v[1] * g.fy + v[2] * g.fx, g.z + v[3]))
            mesh.Color(r, gr, b, 255)
            mesh.AdvanceVertex()
        end
    end
    mesh.End()
    return im
end

local course = nil         -- { name, loop, open, gates }, each gate with .lit and .dim once made
T.run = nil                -- what the clock shows

local function free()
    if not course then return end
    for _, g in ipairs(course.gates) do
        if g.lit then g.lit:Destroy() g.dim:Destroy() g.lit, g.dim = nil, nil end
    end
end

function T.DrawGates()
    if not course or not cvGates:GetBool() then return end
    local eye, look = EyePos(), EyeVector()
    local ex, ey, ez, lx, ly, lz = eye.x, eye.y, eye.z, look.x, look.y, look.z
    local gates = course.gates
    local want = T.run and T.run.next or 0
    if want > #gates then want = 1 end         -- a loop: the start again
    local set, far = false, T.RANGE * T.RANGE
    for i = 1, #gates do
        local g = gates[i]
        if g.lit then
            local dx, dy, dz = g.x - ex, g.y - ey, g.z + 90 - ez
            local d2 = dx * dx + dy * dy + dz * dz
            -- Behind the eye by more than the gate is big: not on the screen.
            if d2 < far and dx * lx + dy * ly + dz * lz > -(g.half + 240) then
                if not set then set = true render.SetMaterial(mat) end
                (i == want and g.lit or g.dim):Draw()
            end
        end
    end
end

-- One gate a frame, then the hook is gone.
local function make()
    for i, g in ipairs(course and course.gates or {}) do
        if not g.lit then
            local label = T.LabelOf(course, i)
            g.lit, g.dim = build(g, label, GOLD), build(g, label, GREY)
            return
        end
    end
    hook.Remove("Think", "BMXMode.Trial.Make")
end

-- (the second argument is no "this is the skybox": on a map without a 3D one, as
-- petopia_bmx_fall, it is true in every frame, and the gates were never seen there)
local function drawHook(depth, _, sky3d)
    if not depth and not sky3d then T.DrawGates() end
end

function T.Shown() return course end           -- the course on show, or nil

net.Receive("bmx_trial_course", function()
    free()
    local c = { name = net.ReadString(), loop = net.ReadBool(), open = net.ReadBool(), gates = {} }
    for i = 1, net.ReadUInt(5) do
        local p, yaw, half = net.ReadVector(), net.ReadFloat(), net.ReadFloat()
        c.gates[i] = T.Gate(p.x, p.y, p.z, yaw, half)
    end
    course = #c.gates > 0 and c or nil
    if not course then
        T.run = nil
        hook.Remove("PostDrawOpaqueRenderables", "BMXMode.Trial")
        hook.Remove("Think", "BMXMode.Trial.Make")
        return
    end
    T.Warm()
    hook.Add("Think", "BMXMode.Trial.Make", make)
    hook.Add("PostDrawOpaqueRenderables", "BMXMode.Trial", drawHook)
end)

--------------------------------------------------------------------------
-- The clock
--------------------------------------------------------------------------
local IDLE, RUN, DONE, VOID = 0, 1, 2, 3
local HOLD = 4             -- seconds the time of a run stays up when no other has begun

local COL_BG   = Color(16, 18, 22, 205)
local COL_FG   = Color(232, 236, 242)
local COL_DIM  = Color(150, 158, 170)
local COL_GOLD = Color(255, 214, 90)

-- What the board of the gate to ride for says: "next: gate 2 of 5", "next: FINISH". The two
-- words stay English in every language, as on the boards (FONT has no other letters).
local function nextUp(gate)
    if not course then return "" end
    local n = #course.gates
    local label = gate > n and "START" or T.LabelOf(course, gate)
    if label == "START" then return BMX.L("next: START") end
    if label == "FINISH" then return BMX.L("next: FINISH") end
    return BMX.L("next: gate %s of %d", label, course.loop and n - 1 or n - 2)
end

-- The lines under the clock: made when a message comes or the language changes, and not
-- once a frame. `r.lap` is the last run there was a time for: { secs, best, gold }.
local function words()
    local r = T.run
    if not r then return end
    local lap = r.lap
    if r.shown then
        r.line = r.gold and BMX.L("your best so far") or BMX.L("your best %s", T.Format(lap.best))
    elseif r.from then
        r.line = nextUp(r.next)
        if r.faults == 1 then r.line = BMX.L("%s   %d fault", r.line, 1)
        elseif r.faults > 1 then r.line = BMX.L("%s   %d faults", r.line, r.faults) end
    else
        r.line = BMX.L("ride through START")
    end
    r.last = lap and (lap.gold and BMX.L("last %s", T.Format(lap.secs))
        or BMX.L("last %s   best %s", T.Format(lap.secs), T.Format(lap.best))) or nil
end
hook.Add("BMX_LanguageChanged", "BMXMode.Trial.Clock", words)

net.Receive("bmx_trial_run", function()
    local what = net.ReadUInt(2)
    local gate, faults, secs, best = net.ReadUInt(5), net.ReadUInt(8), net.ReadFloat(), net.ReadFloat()
    local old, now = T.run or {}, CurTime()
    local r = { next = gate, faults = faults, lap = old.lap }
    T.run = r
    if what == RUN then
        r.from = now - secs
        if old.next ~= gate then surface.PlaySound("buttons/blip1.wav") end
    elseif what == DONE then
        r.shown, r.till, r.gold = secs, now + HOLD, secs <= best
        r.lap = { secs = secs, best = best, gold = r.gold }
        surface.PlaySound("buttons/button17.wav")
    elseif what == VOID then
        surface.PlaySound("buttons/button10.wav")
    end
    words()
end)

local DIGIT = {}
for i = 0, 9 do DIGIT[i] = tostring(i) end

local function put(s, x, w, y, col)
    draw.SimpleText(s, "BMX.Big", x + w / 2, y, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
    return x + w
end

-- Each figure in a place of its own: the clock does not shiver as the hundredths go by,
-- and there is no new string every frame.
local function clock(cx, y, secs, col)
    local c = math.floor(math.max(0, secs) * 100 + 0.5)
    local m = math.floor(c / 6000)
    local x = cx - (m > 9 and 70 or 60)
    if m > 9 then x = put(DIGIT[math.floor(m / 10) % 10], x, 20, y, col) end
    x = put(DIGIT[m % 10], x, 20, y, col)
    x = put(":", x, 10, y, col)
    x = put(DIGIT[math.floor(c / 1000) % 6], x, 20, y, col)
    x = put(DIGIT[math.floor(c / 100) % 10], x, 20, y, col)
    x = put(".", x, 10, y, col)
    x = put(DIGIT[math.floor(c / 10) % 10], x, 20, y, col)
    put(DIGIT[c % 10], x, 20, y, col)
end

local cvHud
hook.Add("HUDPaint", "BMXMode.Trial.Clock", function()
    local r = T.run
    if not r or not course then return end
    cvHud = cvHud or GetConVar("bmx_hud")
    if cvHud and not cvHud:GetBool() then return end
    if BMX.CinematicActive and BMX.CinematicActive(LocalPlayer()) then return end
    local cx, now = ScrW() * 0.5, CurTime()
    if r.shown and now >= r.till then r.shown = nil words() end
    local last = not r.shown and r.last
    draw.RoundedBox(6, cx - 115, 10, 230, last and 68 or 54, COL_BG)
    if r.from then
        clock(cx, 11, now - r.from, COL_FG)
    elseif r.shown then
        clock(cx, 11, r.shown, r.gold and COL_GOLD or COL_FG)
    else
        clock(cx, 11, 0, COL_DIM)
    end
    draw.SimpleText(r.line, "BMX.Small", cx, 43, COL_DIM, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
    if last then draw.SimpleText(last, "BMX.Small", cx, 58, COL_DIM, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP) end
end)
