--[[--------------------------------------------------------------------------
    gamemodes/bmx/gamemode/cl_scores.lua

    The client half of sv_scores.lua:

        bmx_scores        a panel: the top ten of each stat on this map, with
                          your own best, for every vehicle or the one you pick
        NEW BEST banner   across the top of the screen when you beat yourself
        BMX.ScoresCache   (vehicle id, "" = every vehicle) the last table the server
                          sent for it, which the leaderboard sign
                          (entities/bmx_leaderboard) draws from

    THE BANNER IS ITS OWN HUDPaint HOOK, not code inside cl_hud.lua. It borrows
    that file's fonts and its bmx_hud switch and cinematic check, and nothing
    else, so the rider HUD can be redesigned (it is being, G21) without this
    needing to know, and the other way round.
----------------------------------------------------------------------------]]

BMX = BMX or {}
BMX.Scores = BMX.Scores or {}
local S = BMX.Scores

-- The same lists as the server's: the wire carries an index, not a name.
S.Stats  = { "combo", "trick", "grind", "manual", "air", "time" }
S.Labels = { combo = "Best combo", trick = "Best trick", grind = "Longest grind",
             manual = "Longest manual", air = "Biggest air", time = "Fastest time" }
S.Units  = { combo = "pts", trick = "pts", grind = "s", manual = "s", air = "s", time = "s" }

-- What the panel and a sign go through: no times on a server that has time trials off,
-- which is every one until an admin turns them on.
local WITHOUT = { "combo", "trick", "grind", "manual", "air" }
function S.Shown()
    return BMX.Trial and BMX.Trial.On and BMX.Trial.On() and S.Stats or WITHOUT
end

-- The stat's name over a table; a time's says which course (`c` = the table). A sign asks
-- every frame, so that one is made once and kept with the table.
function S.Title(stat, c)
    if stat == "time" and c and (c.course or "") ~= "" then
        c.timeTitle = c.timeTitle or BMX.L("Fastest time: %s", c.course)
        return c.timeTitle
    end
    return BMX.L(S.Labels[stat] or "Scores")
end

local COL_FG   = Color(232, 236, 242)
local COL_DIM  = Color(150, 158, 170)
local COL_GOLD = Color(255, 214, 90)

function S.Format(stat, v)
    if stat == "time" then return BMX.Trial.Format(v) end
    if S.Units[stat] == "s" then return BMX.L("%.2f s", v) end
    local s = tostring(math.floor(v))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return BMX.L("%s pts", (out:gsub("^,", "")))
end

-- The same for a row of a table, kept with it for the signs.
function S.RowText(stat, e)
    e.text = e.text or S.Format(stat, e.v)
    return e.text
end

--------------------------------------------------------------------------
-- The cache, and asking for it
--------------------------------------------------------------------------
-- A TABLE PER VEHICLE. There was one for everything, so two signs set to different
-- vehicles, or a sign and the panel's filter, took turns showing each other's scores.
--
--   S.caches[id] = { bike = id, course = "hill", at = CurTime(), stats = { combo = { top = { {name, v, mine} }, mine = v }, ... } }
--
-- id is the vehicle's, "" for every vehicle.
S.caches = S.caches or {}
S.wanted = S.wanted or {}       -- [id] = when somebody last said they are looking at it
S.askedAt = S.askedAt or {}     -- [id] = when it was last asked for
S.ASK_EVERY = 1.1               -- s: the server answers one request a second per player and
                                -- drops the rest, so one inside that is not sent
S.FRESH = 20                    -- s: a table on show is asked for again when it is this old
S.WANT_FOR = 3                  -- s: nobody has asked for this long: they have looked away

BMX.ScoresCache = function(bikeId) return S.caches[bikeId or ""] end

-- Of the tables somebody is looking at, the one asked for longest ago (never is
-- longest), so three signs and the panel each get their turn however old each is.
local function nextWanted(now)
    local pick, pickAt
    for id, t in pairs(S.wanted) do
        if now - t > S.WANT_FOR then
            S.wanted[id] = nil
        else
            local at = S.askedAt[id] or -math.huge
            if not pick or at < pickAt or (at == pickAt and id < pick) then pick, pickAt = id, at end
        end
    end
    return pick
end

-- "I am looking at this vehicle's table." Call it as often as you like (a sign does
-- every frame): it asks the server only when the table is older than `maxAge` seconds
-- (nil = whatever its age) and it is that table's turn.
function S.Request(bikeId, maxAge)
    bikeId = bikeId or ""
    local now = CurTime()
    local c = S.caches[bikeId]
    if c and maxAge and now - c.at < maxAge then return end
    S.wanted[bikeId] = now
    if now < (S.nextAsk or 0) then return end
    local id = nextWanted(now)
    if not id then return end
    S.nextAsk, S.askedAt[id] = now + S.ASK_EVERY, now
    net.Start("bmx_scores_req")
        net.WriteString(id)
    net.SendToServer()
end

net.Receive("bmx_scores", function()
    local c = { bike = net.ReadString(), course = net.ReadString(), at = CurTime(), stats = {} }
    for _, stat in ipairs(S.Stats) do
        local top = {}
        for i = 1, net.ReadUInt(4) do
            top[i] = { name = net.ReadString(), v = net.ReadFloat(), mine = net.ReadBool() }
        end
        c.stats[stat] = { top = top, mine = net.ReadFloat() }
    end
    S.caches[c.bike] = c
    S.wanted[c.bike] = nil
    hook.Run("BMX_ScoresUpdated", c)
end)

--------------------------------------------------------------------------
-- NEW BEST
--------------------------------------------------------------------------
local banner = nil     -- { stat, v, at, line }

-- What was put together in the last language is put together again.
hook.Add("BMX_LanguageChanged", "BMX.Scores", function()
    if banner then banner.line = nil end
    for _, c in pairs(S.caches) do
        c.timeTitle = nil
        for _, s in pairs(c.stats) do
            for _, e in ipairs(s.top) do e.text = nil end
        end
    end
end)

net.Receive("bmx_newbest", function()
    local stat = S.Stats[net.ReadUInt(3)] or "combo"
    banner = { stat = stat, v = net.ReadFloat(), at = CurTime() }
    -- Every table is stale now, not only the vehicle's own: the every-vehicle one has
    -- it too, and the message does not say which vehicle it was.
    for _, c in pairs(S.caches) do c.at = -math.huge end
    surface.PlaySound("buttons/button14.wav")
end)

hook.Add("HUDPaint", "BMX.NewBestPaint", function()
    local b = banner
    if not b then return end
    local age = CurTime() - b.at
    if age > 3.2 then banner = nil return end
    local cv = GetConVar("bmx_hud")
    if cv and not cv:GetBool() then return end
    if BMX.CinematicActive and BMX.CinematicActive(LocalPlayer()) then return end
    local a = 255 * (1 - math.max(0, (age - 2.4) / 0.8))
    local slide = math.min(1, age / 0.25)
    local y = ScrH() * 0.12 - (1 - slide) * 40
    draw.SimpleText(BMX.L("NEW BEST"), "BMX.Big", ScrW() * 0.5, y,
        Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    b.line = b.line or S.Title(b.stat) .. "  " .. S.Format(b.stat, b.v)
    draw.SimpleText(b.line, "BMX.Small",
        ScrW() * 0.5, y + 28, Color(COL_FG.r, COL_FG.g, COL_FG.b, a),
        TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

--------------------------------------------------------------------------
-- The panel
--------------------------------------------------------------------------
local frame

-- What the panel can be narrowed to: every vehicle, then each one a player can get,
-- the skates included, by name. EACH HAS ITS PICTURE (the spawn-menu one), as every
-- list a player picks from here does; "every vehicle" has the sign's own.
function S.Filters()
    local out = {}
    for _, id in ipairs(BMX.GettableIDs and BMX.GettableIDs() or BMX.BikeIDs()) do
        out[#out + 1] = { id = id, name = BMX.Bikes[id].printName or id, icon = BMX.Menu.IconFor(id) }
    end
    table.sort(out, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    table.insert(out, 1, { id = "", name = "Every vehicle", icon = "entities/bmx_leaderboard.png" })
    return out
end

local COL_ROW   = Color(36, 42, 50)
local COL_HOVER = Color(52, 60, 72)
local COL_PICK  = Color(74, 84, 100)
local ROW_H, PIC = 48, 40

local function fill(list, stat, c)
    list:Clear()
    local s = c and c.stats[stat]
    if not s then return end
    for i, e in ipairs(s.top) do
        list:AddLine(i, e.mine and BMX.L("%s  (you)", e.name) or e.name, S.RowText(stat, e))
    end
end

local function yours(c)
    if not c then return BMX.L("asking the server...") end
    local line = {}
    for _, stat in ipairs(S.Shown()) do
        local s = c.stats[stat]
        if s and s.mine > 0 then line[#line + 1] = S.Title(stat, c) .. " " .. S.Format(stat, s.mine) end
    end
    if #line == 0 then return BMX.L("yours: nothing yet") end
    return BMX.L("yours: %s", table.concat(line, "   "))
end

function S.OpenPanel()
    if IsValid(frame) then frame:Remove() end
    frame = vgui.Create("DFrame")
    frame:SetTitle(BMX.L("BMX scores: %s", game.GetMap()))
    frame:SetSize(math.min(800, ScrW() - 40), math.min(520, ScrH() - 40))
    frame:Center()
    frame:MakePopup()
    local filter = ""

    local mine = vgui.Create("DLabel", frame)
    mine:Dock(BOTTOM)
    mine:SetText("")
    mine:SetTall(34)          -- two lines: every stat and a course's name do not fit on one
    mine:SetWrap(true)

    -- The vehicles, down the left: a picture and a name each, one click.
    local side = vgui.Create("DPanel", frame)
    side:Dock(LEFT)
    side:DockMargin(0, 0, 6, 0)
    side:SetWide(220)
    side.Paint = function() end
    local scroll = vgui.Create("DScrollPanel", side)
    scroll:Dock(FILL)

    local sheet = vgui.Create("DPropertySheet", frame)
    sheet:Dock(FILL)
    local lists = {}
    for _, stat in ipairs(S.Shown()) do
        local l = vgui.Create("DListView", sheet)
        l:AddColumn("#"):SetFixedWidth(30)
        l:AddColumn(BMX.L("Rider"))
        l:AddColumn(S.Title(stat))
        lists[stat] = l
        sheet:AddSheet(S.Title(stat), l)
    end

    local function refresh()
        local c = BMX.ScoresCache(filter)
        for stat, l in pairs(lists) do fill(l, stat, c) end
        mine:SetText(yours(c))
    end

    for _, f in ipairs(S.Filters()) do
        local row = vgui.Create("DButton", scroll)
        row:Dock(TOP)
        row:DockMargin(0, 0, 0, 2)
        row:SetTall(ROW_H)
        row:SetText("")
        row.Paint = function(self, w, h)
            draw.RoundedBox(4, 0, 0, w, h, filter == f.id and COL_PICK or self:IsHovered() and COL_HOVER or COL_ROW)
            draw.SimpleText(BMX.L(f.name), "DermaDefaultBold", PIC + 14, h / 2, COL_FG, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        if f.icon then
            local pic = vgui.Create("DImage", row)
            pic:SetPos(4, 4)
            pic:SetSize(PIC, PIC)
            pic:SetImage(f.icon)
            pic:SetMouseInputEnabled(false)     -- the click is the row's
        end
        row.DoClick = function()
            filter = f.id
            surface.PlaySound("ui/buttonclick.wav")
            refresh()
        end
    end

    -- While it is open it is looking at the table it has selected, like a sign, and
    -- fills in when that one arrives. Not one for a sign behind it.
    side.Think = function() S.Request(filter, S.FRESH) end
    hook.Add("BMX_ScoresUpdated", "BMX.ScoresPanel", function(c)
        if not IsValid(frame) then hook.Remove("BMX_ScoresUpdated", "BMX.ScoresPanel") return end
        if c.bike == filter then refresh() end
    end)
    refresh()
    return frame
end

concommand.Add("bmx_scores", function() S.OpenPanel() end)
