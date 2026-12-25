--[[--------------------------------------------------------------------------
    gamemodes/bmx/gamemode/sv_games.lua

    GAMES TO PLAY. The framework; the games themselves are small files in
    games/ (skate.lua, attack.lua, mambo.lua), each a state machine this
    file runs:

        lobby    people join; the host (or the lobby timer) begins it
        running  the game's own rules
        done     the result is shown for a few seconds, then the slot is free

        bmx_game_start skate|attack|mambo|trial [bot | <course>]
                      open a lobby and join it. Run it again as the host to
                      begin early. "bot" seats the trick bot (SKATE only); a time
                      trial takes the course to ride (sv_trial.lua).
        bmx_game_join   bmx_game_leave   bmx_game_status

    The same from chat (sh_games.lua says which words): /games, /skate, /attack,
    /mambo, /join, /leave. Both doors call one set of functions (G.Cmd*), so what
    a command refuses, chat refuses.

    THE WHOLE SERVER IS TOLD (G.Announce) that a lobby is open and what to type,
    that a game began and who won; what goes on inside a game is said to its
    players only (Base:Say).

    ONE GAME AT A TIME PER SERVER. It is a deliberate limit, not an oversight:
    two games would need two sets of "who is playing", and the HUD, the chat
    and the hooks would each have to be told which. A server that wants a
    tournament runs one after the other, and BMX_GameEnded is there to chain.

    HOW A GAME HEARS ABOUT TRICKS. The same PUBLIC hooks the leaderboard uses
    (BMX_TrickLanded, BMX_ComboBanked) plus BMX_Crashed (a bike) and
    BMX_WornBailed (the skates) for a bail. Nothing in a game reads a bike's
    internals, so every game works for every vehicle the registry will ever hold
    (G22), and a gamemode can run its own.

    WHAT COUNTS. The same rule as the scores (BMX.Scores.Counts): no bots, no
    noclip, no physgun-carried bikes. The one exception is a bot the GAME has
    invited (ply.BMXGameBot), which is how the trick bot is somebody to play.
    Its tricks never reach the leaderboard; they count here because the game
    asked for them.

    THE HUD is one generic panel (cl_games.lua) fed a snapshot the game builds
    (Game:Snapshot): a title, a clock, a message and rows. Adding a game never
    means touching the client.
----------------------------------------------------------------------------]]

BMX = BMX or {}
BMX.Games = BMX.Games or {}
local G = BMX.Games

util.AddNetworkString("bmx_game")

G.defs    = G.defs or {}     -- id -> definition { name, about, min, max, lateJoin, methods }
G.active  = nil
G.LobbyTime  = 20            -- seconds a lobby waits before it begins (or gives up)
G.DoneTime   = 8             -- seconds a result stays on screen
G.AnnounceEvery = 15         -- seconds between two games told to the whole server

local adminOnly = CreateConVar("bmx_games_admin_only", "0", bit.bor(FCVAR_ARCHIVE, FCVAR_NOTIFY, FCVAR_REPLICATED),
    "BMX: 1 = only admins may start a game (bmx_game_start); anyone may still join.")

--------------------------------------------------------------------------
-- The base every game inherits
--------------------------------------------------------------------------
local Base = {}
Base.__index = Base
G.Base = Base

-- A chat line to the game's players: English with %s and %d in it, and the values, each
-- reader's language at their end (the addon's BMX.Tell). A value that is a word of ours and
-- not a name goes as BMX.T(word).
function Base:Say(pattern, ...)
    local to = {}
    for _, p in ipairs(self.players) do
        if IsValid(p) and not p:IsBot() then to[#to + 1] = p end
    end
    BMX.TellAs("BMX " .. self.name, to, pattern, ...)
end

-- The line under the panel's title. `msg` is English, for whoever reads it here; the panel
-- gets what it was made of as well. (A game may also set `msg` itself.)
function Base:SetMsg(pattern, ...)
    self.msg, self.msgParts = BMXMode.Line(pattern, ...)
    self.msgOf = self.msg
end

function Base:Has(ply)
    for _, p in ipairs(self.players) do if p == ply then return true end end
    return false
end

function Base:Join(ply)
    if self.state == "done" then return false, BMX.L("that game is over") end
    if self.state == "running" and not self.def.lateJoin then return false, BMX.L("it has already started") end
    if self:Has(ply) then return false, BMX.L("you are already in it") end
    if #self.players >= self.def.max then return false, BMX.L("it is full") end
    self.players[#self.players + 1] = ply
    self:Say("%s joined (%d)", ply:Nick(), #self.players)
    if self.OnJoin then self:OnJoin(ply) end
    self.dirty = true
    return true
end

function Base:Leave(ply)
    for i, p in ipairs(self.players) do
        if p == ply then
            table.remove(self.players, i)
            if self.state ~= "done" then self:Say("%s left", ply:Nick()) end
            if self.OnLeave then self:OnLeave(ply, i) end
            self.dirty = true
            return true
        end
    end
    return false
end

-- The result: { winner = ply|nil, ranking = { { ply=, name=, text= }, ... } }
function Base:Finish(result)
    if self.state == "done" then return end
    self.state, self.doneAt, self.result = "done", CurTime(), result or {}
    self.dirty = true
    local w = self.result.winner
    if IsValid(w) then
        self:Say("%s wins!", w:Nick())
        G.Announce(self, "%s won %s.", w:Nick(), BMX.T(self.name))
    else
        self:Say("game over")
    end
    hook.Run("BMX_GameEnded", self, self.result)
end

function Base:Begin()
    if self.state ~= "lobby" then return false, BMX.L("it is not in the lobby") end
    if #self.players < self.def.min then
        return false, BMX.L("needs %d players", self.def.min)
    end
    self.state, self.beganAt = "running", CurTime()
    self.dirty = true
    hook.Run("BMX_GameStarted", self)
    G.Announce(self, G.JoinLine(self) or BMX.L("%s has begun: %s.", BMX.T(self.name), G.Names(self)))
    if self.OnBegin then self:OnBegin() end
    return true
end

-- Seconds left on the clock this game shows, or nil.
function Base:Clock() return nil end

-- Subclasses add `rows`; this is the frame around them.
function Base:Snapshot()
    return {
        id = self.id, name = self.name, state = self.state,
        left = self:Clock(), msg = self.msg or "", rows = self:Rows(),
        parts = self.msg ~= nil and self.msg == self.msgOf and self.msgParts or nil,
    }
end
function Base:Rows() return {} end

--------------------------------------------------------------------------
-- Registration and the running game
--------------------------------------------------------------------------
-- def = { name, about, min, max, lateJoin, methods }. `about` is its line in /games;
-- `methods` are the rules, over the Base ones. Optional:
--   on()          false = not played on this server now: in no list, and not started
--   ready(opts)   false and why, when it cannot start (a time trial with no course)
--   takes         "/<id> <word>" may name something (opts.arg); g:SetArg(word) changes it
--                 while the lobby is open
--   noBot         the trick bot has no idea how to play it
function G.Register(id, def)
    def.id = id
    G.defs[id] = def
end

function G.Active() return G.active end

local function newGame(id, opts)
    local def = G.defs[id]
    if not def then return nil end
    local g = setmetatable({
        id = id, name = def.name, def = def, opts = opts or {},
        state = "lobby", players = {}, lobbyUntil = CurTime() + G.LobbyTime,
    }, { __index = function(_, k) return def.methods[k] or Base[k] end })
    return g
end

function G.Names(g)
    local names = {}
    for _, p in ipairs(g.players) do names[#names + 1] = p:Nick() end
    return table.concat(names, ", ")
end

-- TELL THE SERVER. To everybody who is not in the game: its own players hear it from
-- Base:Say. A game's first line has to wait for AnnounceEvery since the last game's,
-- so somebody opening and leaving lobbies cannot fill the chat with them; the lines
-- after it (it began, who won) are one each and go with the first. A game that never
-- got its first line stays between its players. Returns whether it was said.
function G.Announce(g, pattern, ...)
    if not g.announced then
        local now = CurTime()
        if now < (G.nextAnnounce or 0) then return false end
        g.announced, G.nextAnnounce = true, now + G.AnnounceEvery
    end
    local to = {}
    for _, p in ipairs(player.GetAll()) do
        if not p:IsBot() and not g:Has(p) then to[#to + 1] = p end
    end
    BMX.Tell(to, pattern, ...)
    return true
end

-- How to get into it, or nil when nobody can any more.
function G.JoinLine(g)
    if g.state == "lobby" then
        local left = math.max(1, math.ceil(g.lobbyUntil - CurTime()))
        if IsValid(g.host) then
            return BMX.L("%s opened a game of %s. Type /join to play: it begins in %d seconds.",
                g.host:Nick(), BMX.T(g.name), left)
        end
        return BMX.L("There is a lobby open for %s. Type /join to play: it begins in %d seconds.", BMX.T(g.name), left)
    end
    if g.state == "running" and g.def.lateJoin then
        return BMX.L("%s has begun. Type /join to get in.", BMX.T(g.name))
    end
end

function G.Start(id, host, opts)
    if G.active and G.active.state ~= "done" then
        return nil, BMX.L("a %s game is already on (/games)", BMX.T(G.active.name))
    end
    if not G.Offered(id) then return nil, BMX.L("no such game: %s", tostring(id)) end
    local def = G.defs[id]
    if def.ready then
        local ok, why = def.ready(opts or {})
        if not ok then return nil, why end
    end
    -- The last one is over and still showing its result: its HUDs, gates and bots go now.
    if G.active then G.Retire(G.active) end
    local g = newGame(id, opts)
    G.active = g
    if g.OnCreate then g:OnCreate() end
    if IsValid(host) then g.host = host; g:Join(host) end
    g:Say("lobby open. It begins in %d seconds, or when you type /%s again.", G.LobbyTime, id)
    G.Announce(g, G.JoinLine(g))
    g.dirty = true
    return g
end

function G.Join(ply)
    local g = G.active
    if not g or g.state == "done" then return false, BMX.L("no game to join: /games lists them") end
    return g:Join(ply)
end

function G.Leave(ply)
    local g = G.active
    if not g or not g:Has(ply) then return false end
    g:Leave(ply)
    return true
end

-- Does this rider's trick count in a game? The scores' rule, with the one
-- exception: a bot the game itself invited.
function G.Counts(ply, bike)
    return BMX.Scores.Counts(ply, bike, ply.BMXGameBot == true)
end

--------------------------------------------------------------------------
-- The clock: lobby timer, each game's own Tick, the HUD, and tidying up.
--------------------------------------------------------------------------
local lastSend = 0

-- Everything here is the same for every player. What is one rider's own (the lap clock
-- of a time trial) goes to them by itself, when it happens and not once a second.
local function snapshotTo(g)
    local json = util.TableToJSON(g:Snapshot())
    for _, p in ipairs(g.players) do
        if IsValid(p) and not p:IsBot() then
            net.Start("bmx_game")
                net.WriteString(json)
            net.Send(p)
        end
    end
end

-- Told to leave the HUD alone: an empty snapshot clears it.
local function clearFor(ply)
    if not IsValid(ply) or ply:IsBot() then return end
    net.Start("bmx_game")
        net.WriteString("")
    net.Send(ply)
end

-- A game's slot is freed: clear every HUD, and send home any bot it invited
-- (the same tidy-up bmx_bot_remove does, for just those).
local function retire(g)
    for _, p in ipairs(g.players) do clearFor(p) end
    for _, p in ipairs(g.guests or {}) do
        if IsValid(p) and p.BMXGameBot then
            p.BMXGameBot = nil
            local b = BMX.Bot and BMX.Bot.brains[p]
            local bike = b and b.bike
            if b then BMX.Bot.Detach(b) end
            if IsValid(p) and p:IsBot() then p:Kick("BMX game over") end
            if IsValid(bike) and bike.BMXBotBike then SafeRemoveEntity(bike) end
        end
    end
    if g.OnRemove then g:OnRemove() end
    if G.active == g then G.active = nil end
end
G.Retire = retire

function G.Think()
    local g = G.active
    if not g then return end
    local now = CurTime()

    -- Opened too soon after the last one to be told: as soon as it may be, for as long
    -- as somebody could still join.
    if not g.announced and now >= (G.nextAnnounce or 0) then
        local line = G.JoinLine(g)
        if line then G.Announce(g, line) end
    end

    if g.state == "lobby" and now >= g.lobbyUntil then
        local ok, why = g:Begin()
        if not ok then
            g:Say("cancelled: %s", BMX.T(why))
            retire(g)
            return
        end
    end

    if g.state == "running" and g.Tick then g:Tick(now) end

    if g.state == "done" and now - g.doneAt >= G.DoneTime then
        retire(g)
        return
    end

    -- Once a second, and straight away when something changed.
    if g.dirty or now - lastSend >= 1 then
        g.dirty, lastSend = false, now
        snapshotTo(g)
    end
end
timer.Create("BMX.Games", 0.25, 0, G.Think)

--------------------------------------------------------------------------
-- Events from the public hooks, to the game
--------------------------------------------------------------------------
hook.Add("BMX_TrickLanded", "BMX.Games", function(ply, trick, points, bike)
    local g = G.active
    if not g or g.state ~= "running" or not g:Has(ply) or not g.OnTrick then return end
    if not G.Counts(ply, bike) then return end
    g:OnTrick(ply, trick, points, bike)
    g.dirty = true
end)

hook.Add("BMX_ComboBanked", "BMX.Games", function(ply, chain, total)
    local g = G.active
    if not g or g.state ~= "running" or not g:Has(ply) or not g.OnCombo then return end
    if not G.Counts(ply, (BMX.Scores.VehicleOf(ply))) then return end
    g:OnCombo(ply, chain, total)
    g.dirty = true
end)

-- A crash is a bail in SKATE. BMX_Crashed, not BMX_Crash: that one asks whether the
-- crash may happen, and another addon can answer no, so a letter given from it could
-- be for a crash that never was.
local function bailed(ply)
    local g = G.active
    if not g or g.state ~= "running" or not g:Has(ply) or not g.OnBail then return end
    g:OnBail(ply)
    g.dirty = true
end
hook.Add("BMX_Crashed", "BMX.Games", function(_, ply) bailed(ply) end)
-- The skates have no bike to crash: a skater's bail has its own hook.
hook.Add("BMX_WornBailed", "BMX.Games", function(ply) bailed(ply) end)

hook.Add("PlayerDisconnected", "BMX.Games", function(ply) G.Leave(ply) end)

--------------------------------------------------------------------------
-- Commands
--------------------------------------------------------------------------
-- A player, or the server console in English. The reason a function gave for refusing is
-- itself a line (BMX.L), and is said as it is: reply(ply, why).
local function reply(ply, pattern, ...) BMX.Tell(ply, pattern, ...) end

-- A bot for SKATE: the same one bmx_bot_spawn makes, put where the host looks, on what
-- the host is on, so that the one can match the other (sv_botride.lua). A host on foot
-- gets it on a BMX.
local function spawnBotFor(host)
    if not (BMX.Bot and BMX.Bot.Spawn) then return nil, BMX.L("no trick bot on this server") end
    local on, id = BMX.Scores.VehicleOf(host)
    local ride, cannot = "stock", nil
    if IsValid(on) then ride, cannot = BMX.Bot.RideFor(id) end
    if not ride then
        return nil, BMX.L("%s. Get on a bike or a skateboard and type /skate bot again", BMX.T(cannot))
    end
    local at, yaw = Vector(0, 0, 0), 0
    if IsValid(host) then
        local tr = host:GetEyeTrace()
        if tr.Hit then at = tr.HitPos end
        yaw = host:EyeAngles().y
    end
    local b, err = BMX.Bot.Spawn(at + Vector(0, 120, 0), yaw, ride)
    if not b then return nil, err end
    b.show = false                       -- it plays; it does not put on its show
    b.ply.BMXGameBot = true
    return b
end

local function ids()
    local out = {}
    for k in pairs(G.defs) do if G.Offered(k) then out[#out + 1] = k end end
    table.sort(out)
    return out
end

local function seatBot(g, host)
    local b, err = spawnBotFor(host)
    if not b then reply(host, "no bot: %s", BMX.T(err)) return end
    g.guests = { b.ply }
    g:Join(b.ply)
end

local NO_BOT = "you may not seat a bot (needs the \"BMX - Bot\" privilege)"
local NOT_FOR_BOTS = "the trick bot does not play this one: SKATE is its game (/skate bot)"

-- `arg` is what was typed after the game, for one that takes something.
function G.CmdStart(ply, id, bot, arg)
    local g = G.active
    -- A bot opponent is a bot spawn, so it needs the same privilege.
    local botOk = not bot or BMX.Can(ply, "BMX - Bot")
    -- The host running it again begins the lobby early, or seats the bot they did not
    -- ask for the first time.
    if g and g.state == "lobby" and IsValid(ply) and g.host == ply and (id == "" or id == g.id) then
        if bot and not g.guests then
            if not botOk then return reply(ply, NO_BOT) end
            if g.def.noBot then return reply(ply, NOT_FOR_BOTS) end
            return seatBot(g, ply)
        end
        if arg and g.SetArg then
            local ok, why = g:SetArg(arg)
            if not ok then reply(ply, why) end
            return
        end
        local ok, why = g:Begin()
        if not ok then reply(ply, why) end
        return
    end
    if IsValid(ply) and adminOnly:GetBool() and not ply:IsAdmin() then
        reply(ply, "games are admin-only here (bmx_games_admin_only)")
        return
    end
    if not G.Offered(id) then
        if G.defs[id] and G.defs[id].offLine then reply(ply, G.defs[id].offLine)
        else reply(ply, "usage: bmx_game_start %s", table.concat(ids(), "|")) end
        return
    end
    if bot and G.defs[id].noBot then return reply(ply, NOT_FOR_BOTS) end
    if not botOk then
        reply(ply, NO_BOT)
        return
    end
    local game, err = G.Start(id, ply, G.defs[id].takes and { arg = arg } or nil)
    if not game then reply(ply, err) return end
    if bot then seatBot(game, ply) end
end

function G.CmdJoin(ply)
    if not IsValid(ply) then return end
    local ok, why = G.Join(ply)
    if not ok then reply(ply, why) end
end

function G.CmdLeave(ply)
    if not IsValid(ply) then return end
    if not G.Leave(ply) then reply(ply, "you are not in a game") else clearFor(ply) end
end

function G.CmdStatus(ply)
    local g = G.active
    if not g then reply(ply, "no game is on. /games lists them (bmx_game_start %s)", table.concat(ids(), "|")) return end
    reply(ply, "%s (%s): %s", BMX.T(g.name), BMX.T(g.state), G.Names(g))
    for _, r in ipairs(g:Rows()) do reply(ply, "  %s  %s", r.name, BMX.T(r.text or "")) end
end

-- /games: what there is to play, a line on each, and what is on now.
function G.CmdList(ply)
    reply(ply, "Games. Type one to open a lobby:")
    for _, id in ipairs(ids()) do
        local def = G.defs[id]
        if def.about then reply(ply, "  /%s  %s: %s", id, BMX.T(def.name), BMX.T(def.about))
        else reply(ply, "  /%s  %s", id, BMX.T(def.name)) end
    end
    if IsValid(ply) and adminOnly:GetBool() and not ply:IsAdmin() then
        reply(ply, "Only admins open one here; anyone may /join.")
    end
    local g = G.active
    if g and g.state ~= "done" then
        local name, who = BMX.T(g.name), G.Names(g)
        if g:Has(ply) then reply(ply, "On now: %s, %s (/leave to drop out)", name, who)
        elseif G.JoinLine(g) then reply(ply, "On now: %s, %s (/join to get in)", name, who)
        else reply(ply, "On now: %s, %s", name, who) end
    end
end

concommand.Add("bmx_game_start", function(ply, _, args)
    local bot = args[2] == "bot"
    G.CmdStart(ply, string.lower(args[1] or ""), bot, not bot and args[2] or nil)
end)
concommand.Add("bmx_game_join", function(ply) G.CmdJoin(ply) end)
concommand.Add("bmx_game_leave", function(ply) G.CmdLeave(ply) end)
concommand.Add("bmx_game_status", function(ply) G.CmdStatus(ply) end)

-- The chat door (sh_games.lua). The line itself is not shown: it is a command.
hook.Add("PlayerSay", "BMXMode.Games", function(ply, text)
    local c = G.ParseChat(text)
    if not c then return end
    if c.cmd == "start" then G.CmdStart(ply, c.id, c.bot, c.arg)
    elseif c.cmd == "join" then G.CmdJoin(ply)
    elseif c.cmd == "leave" then G.CmdLeave(ply)
    else G.CmdList(ply) end
    return ""
end)

--------------------------------------------------------------------------
-- A timed game (Trick Attack, Combo Mambo): everybody scores for the same
-- clock and the biggest number wins. The two differ only in what a number is,
-- so this builds both; `score` says how an event adds to a player's total.
--------------------------------------------------------------------------
function G.Timed(id, def)
    def.methods = def.methods or {}
    -- Only SKATE tells the bot what to do: in one of these it would sit there with a 0.
    def.noBot = true
    local M = def.methods

    function M:OnCreate() self.totals = {} end
    function M:OnJoin(ply) self.totals[ply] = self.totals[ply] or 0 end
    function M:OnBegin()
        self.endsAt = CurTime() + def.seconds
        self:SetMsg("go!")
        self:Say("%s %d seconds.", BMX.T(def.blurb), def.seconds)
    end
    function M:Clock()
        if self.state == "running" then return math.max(0, self.endsAt - CurTime()) end
        if self.state == "lobby" then return math.max(0, self.lobbyUntil - CurTime()) end
        return nil
    end
    function M:OnTrick(ply, trick, points)
        if def.onTrick then self.totals[ply] = def.onTrick(self.totals[ply] or 0, points, trick) end
    end
    function M:OnCombo(ply, chain, total)
        if def.onCombo then self.totals[ply] = def.onCombo(self.totals[ply] or 0, chain, total) end
    end
    function M:Ranking()
        local out = {}
        for _, p in ipairs(self.players) do
            out[#out + 1] = { ply = p, name = p:Nick(), v = self.totals[p] or 0 }
        end
        table.sort(out, function(a, b)
            if a.v ~= b.v then return a.v > b.v end
            return a.name < b.name
        end)
        return out
    end
    function M:Rows()
        local rows = {}
        for i, r in ipairs(self:Ranking()) do
            rows[i] = { name = r.name, text = tostring(math.floor(r.v)), hi = i == 1 and r.v > 0 }
        end
        return rows
    end
    function M:Tick(now)
        if now >= self.endsAt then
            local rank = self:Ranking()
            local top = rank[1]
            local result = { ranking = rank }
            -- Nobody scored is not a win.
            if top and top.v > 0 and not (rank[2] and rank[2].v == top.v) then result.winner = top.ply end
            if top and top.v > 0 then self:SetMsg("%s: %s", top.name, tostring(math.floor(top.v)))
            else self:SetMsg("no score") end
            self:Finish(result)
        end
    end
    function M:OnLeave(ply)
        self.totals[ply] = nil
        if #self.players == 0 then self.state, self.doneAt = "done", 0 end
    end

    G.Register(id, def)
end

-- The games. After the framework so each can Register.
include("games/skate.lua")
include("games/attack.lua")
include("games/mambo.lua")
include("games/trial.lua")
