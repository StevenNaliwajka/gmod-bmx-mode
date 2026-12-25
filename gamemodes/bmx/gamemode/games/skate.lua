--[[--------------------------------------------------------------------------
    gamemodes/bmx/gamemode/games/skate.lua

    SKATE (HORSE, with a different word): 2-8 players take turns.

        SET     the setter lands a trick. Whatever they land first becomes the
                trick to beat. If they bail or run out of time they set nothing,
                it passes on, and nobody gets a letter: a setter is not
                punished for being ambitious.
        FOLLOW  every other player, in order, gets ONE attempt to land the SAME
                trick (same trick id, on whatever they ride). Land it and
                you are safe. Bail, or run out of time, and you get a letter.
        ...and the next player in the order sets.

    Spell the whole word and you are out; the last one standing wins.

    "THE SAME TRICK" IS THE TRICK'S ID, which is its scoring name lower-cased
    ("backflip", "crank grind"), or the id a trick registered with once
    BMX.RegisterTrick exists. A rider who does the right trick and lands some
    OTHER trick first is not penalised: only a bail or the clock fails an
    attempt, so a follower can keep trying inside their time. The count has to
    match or beat: setting a double backflip needs two.

    "AIR TIME" CANNOT BE CALLED. It is paid on top of nearly every flip, so as
    the set it would mean "whatever the setter did"; it is ignored as a set,
    and a follower's flip still has to be the called one.

    A SET A FOLLOWER'S VEHICLE CANNOT DO IS TURNED DOWN, and everybody is told
    whose and why: a kickflip was a letter for everyone on a BMX. The setter
    keeps the rest of their time to land another. It asks the vehicle each
    player still in is on at that moment (sv_botride.lua); somebody on foot can
    get on anything in their thirty seconds, and a trick the registry does not
    know is let through. It is not a way to hide: a vehicle with no tricks at
    all (a penny-farthing) turns nothing down, and after EXCUSES sets in a row
    a rider is held to the next one, so a skateboard and a BMX with one trick
    between them still play to an end.

    THE BOT. A bot the game invited plays by the same rules, on a vehicle of the
    host's kind (sv_games.lua spawnBotFor). On its turn to set it picks a trick it
    knows on that vehicle, that the map has room for and everybody can follow, and
    rides off to do it; on its turn to follow it does the called one if it has it.
    If it does not, the clock gives it the letter, which is also what a human gets.
----------------------------------------------------------------------------]]

local G = BMX.Games

local LETTERS  = "SKATE"
local SET_TIME = 45        -- seconds the setter has to land something
local TRY_TIME = 30        -- seconds each follower has

local EXCUSES  = 3         -- sets in a row a player's vehicle may turn down
local BOT_REST  = 1.5      -- seconds a bot sits before it tries again
local BOT_LEAST = 5        -- and with less than this left it does not begin

-- What the bot may set: the tricks that are not a lottery on a bad map.
local BOT_SETS = { "Backflip", "Frontflip", "Barrel Roll", "360", "Wheelie",
                   "Stoppie", "Crank Grind", "Double Peg Grind", "Tailwhip", "Barspin",
                   "Kickflip", "Manual", "50-50 Grind" }       -- on a skateboard

-- The vehicle somebody is on this moment, or nil on foot.
local function ridden(ply)
    local on, id = BMX.Scores.VehicleOf(ply)
    return IsValid(on) and BMX.Vehicles[id] or nil
end

-- What a bot sets: only what this map has something for (the bot rides the
-- map as it is, sv_botmap.lua -- on a park of funboxes that is no flip).
-- `cannot(name)`: would the game turn it down? Rather one nobody can follow than none.
local function botSets(ply, cannot)
    local Bot = BMX.Bot
    local b = Bot.brains[ply]
    local bike = b and b.bike
    local here, known, out = {}, {}, {}
    for _, n in ipairs(Bot.TrickListFor(bike)) do here[n] = true end
    for _, n in ipairs(BOT_SETS) do
        if here[n] then
            known[#known + 1] = n
            if not cannot(n) then out[#out + 1] = n end
        end
    end
    if #out > 0 then return out end
    if #known > 0 then return known end
    return Bot.KnownFor(IsValid(bike) and bike:Bike() or nil)
end

local function idOf(trick)
    return trick.id or string.lower(trick.name or "")
end

local M = {}

function M:OnCreate()
    local o = self.opts
    self.letters = o.letters or LETTERS
    self.setTime = o.setTime or SET_TIME
    self.tryTime = o.tryTime or TRY_TIME
    self.owed    = {}        -- [ply] = letters so far
    self.phase   = "set"
    self.queue   = {}        -- followers still to attempt, in order
    self.target  = nil       -- { id, name, count }
    self.excused = {}        -- [ply] = sets in a row their vehicle has turned down
end

function M:Alive()
    local out = {}
    for _, p in ipairs(self.players) do
        if (self.owed[p] or 0) < #self.letters then out[#out + 1] = p end
    end
    return out
end

function M:Word(ply)
    return string.sub(self.letters, 1, self.owed[ply] or 0)
end

-- The player after `ply` in join order who is still in, wrapping round. `ply`
-- need not be in the game any more (a setter who just left).
function M:NextAfter(ply)
    local n = #self.players
    local at = 0
    for i, p in ipairs(self.players) do if p == ply then at = i end end
    for k = 1, n do
        local p = self.players[(at + k - 1) % n + 1]
        if p ~= nil and (self.owed[p] or 0) < #self.letters then return p end
    end
end

-- The bot's own name for a trick somebody set, if it has it on what it rides.
local function botNameFor(ply, trick)
    local Bot = BMX.Bot
    local b = Bot and Bot.brains[ply]
    if not b then return nil end
    for _, n in ipairs(Bot.KnownFor(IsValid(b.bike) and b.bike:Bike() or nil)) do
        if Bot.SameTrick(n, trick) then return n end
    end
end

-- Send the bot off, if it is a bot's turn. It only ever DOES something here; scoring
-- (the tricks it lands) comes back through the same hooks a human's do. Asked at the
-- start of a turn and again on every tick of the game, because a trick is paid while
-- the bot is still riding out of it: the bot that had just matched one is the next to
-- set, was still busy, and sat its whole turn out. And a miss is not the end of the
-- turn, for a bot as for anybody.
function M:DriveBot(now)
    local ply = self.phase == "set" and self.setter or self.phase == "follow" and self.current
    local b = ply and ply.BMXGameBot and BMX.Bot and BMX.Bot.brains[ply]
    if not b or b.job or now < (self.botNext or 0) or self.turnEnds - now < BOT_LEAST then return end
    local name
    if self.phase == "set" then
        local sets = botSets(ply, function(n) return self:CannotFollow(n) end)
        name = sets[math.random(#sets)]
    else
        name = botNameFor(ply, self.target.trick)
    end
    self.botNext = now + BOT_REST
    if name and BMX.Bot.Tricks[name] then BMX.Bot.Perform(b, name, nil) end
end

-- The first player still in, other than the setter, whose vehicle cannot do it.
-- `all`: the ones who have had their excuses too.
function M:CannotFollow(trick, all)
    if not (BMX.Bot and BMX.Bot.CanDo) then return nil end
    for _, p in ipairs(self:Alive()) do
        local def = p ~= self.setter and (all or (self.excused[p] or 0) < EXCUSES) and ridden(p)
        if def and BMX.Bot.CanDo(def, trick) == false then
            local _, n = BMX.Bot.NamesFor(def)
            if n > 0 then return p, def end
        end
    end
end

function M:StartSet(setter)
    self.phase, self.setter, self.target, self.queue = "set", setter, nil, {}
    self.turnEnds = CurTime() + self.setTime
    self:SetMsg("%s sets a trick", setter:Nick())
    self:Say("%s sets a trick", setter:Nick())
    self.botNext = 0
    self:DriveBot(CurTime())
end

function M:StartFollow()
    self.phase = "follow"
    self.queue = {}
    local p = self.setter
    for _ = 1, #self.players do
        p = self:NextAfter(p)
        if not p or p == self.setter then break end
        self.queue[#self.queue + 1] = p
    end
    self:NextFollower()
end

function M:NextFollower()
    local nxt = table.remove(self.queue, 1)
    if not nxt then return self:EndRound() end
    self.current = nxt
    self.turnEnds = CurTime() + self.tryTime
    self:SetMsg("%s must land the %s", nxt:Nick(), BMXMode.Trick(self.target.name))
    self:Say("%s must land the %s", nxt:Nick(), self.target.name)
    self.botNext = 0
    self:DriveBot(CurTime())
end

-- Everyone has had their go: the next player in the order sets.
function M:EndRound()
    if #self:Alive() <= 1 then return self:Conclude() end
    self:StartSet(self:NextAfter(self.setter) or self:Alive()[1])
end

function M:Conclude()
    local alive = self:Alive()
    local rank = {}
    for _, p in ipairs(self.players) do
        rank[#rank + 1] = { ply = p, name = p:Nick(), text = self:Word(p) }
    end
    local winner = #alive == 1 and alive[1] or nil
    if winner then self:SetMsg("%s is the last one standing", winner:Nick()) else self:SetMsg("nobody is left") end
    self:Finish({ winner = winner, ranking = rank })
end

-- How a letter was come by: what is said, and what is said when it was the last one.
local BAILED  = { "%s bailed: %s", "%s bailed: %s  -- OUT" }
local TOO_LATE = { "%s ran out of time: %s", "%s ran out of time: %s  -- OUT" }

function M:GiveLetter(ply, why)
    self.owed[ply] = (self.owed[ply] or 0) + 1
    local word = self:Word(ply)
    local out = self.owed[ply] >= #self.letters
    self:Say(why[out and 2 or 1], ply:Nick(), word)
    hook.Run("BMX_GameLetter", self, ply, word, out)
end

function M:OnBegin()
    self.owed = {}
    self:StartSet(self.players[1])
end

function M:OnTrick(ply, trick, points)
    if self.phase == "set" and ply == self.setter then
        if idOf(trick) == "air time" then return end
        -- One landing can pay several tricks, each on its own. It is turned down once:
        -- the others would use up the excuses, and stand as the set the moment they had.
        local same = self.refusedAt == CurTime()
        local who, def = self:CannotFollow(trick.name, same)
        if who and same then return end
        if who then
            self.refusedAt = CurTime()
            self.excused[who] = (self.excused[who] or 0) + 1
            local last = self.excused[who] >= EXCUSES
            local ride = BMX.T(def.printName or def.id)
            if last then
                self:Say("%s is on a %s, which cannot do a %s: set another. %s, the next one counts, whatever you ride",
                    who:Nick(), ride, trick.name, who:Nick())
            else
                self:Say("%s is on a %s, which cannot do a %s: set another", who:Nick(), ride, trick.name)
            end
            return
        end
        self.excused = {}
        self.target = { id = idOf(trick), trick = trick.name, name = trick.name, count = trick.count or 1 }
        if self.target.count > 1 then self.target.name = self.target.count .. "x " .. trick.name end
        self:Say("%s set the %s", ply:Nick(), self.target.name)
        self:StartFollow()
    elseif self.phase == "follow" and ply == self.current then
        if idOf(trick) == self.target.id and (trick.count or 1) >= self.target.count then
            self:Say("%s landed it", ply:Nick())
            self:NextFollower()
        end
    end
end

-- A bail ends an attempt; for the setter it ends the turn with no letter.
function M:OnBail(ply)
    if self.phase == "set" and ply == self.setter then
        self:Say("%s bailed the set; it passes", ply:Nick())
        self:EndRound()
    elseif self.phase == "follow" and ply == self.current then
        self:GiveLetter(ply, BAILED)
        self:NextFollower()
    end
end

function M:Tick(now)
    if now < (self.turnEnds or math.huge) then return self:DriveBot(now) end
    if self.phase == "set" then
        self:Say("%s ran out of time to set; it passes", self.setter:Nick())
        self:EndRound()
    elseif self.phase == "follow" then
        self:GiveLetter(self.current, TOO_LATE)
        self:NextFollower()
    end
end

function M:OnLeave(ply)
    self.owed[ply], self.excused[ply] = nil, nil
    if self.state == "lobby" then
        if #self.players == 0 then self.state, self.doneAt = "done", 0 end
        return
    end
    if self.state ~= "running" then return end
    if #self.players < 2 then return self:Conclude() end
    if ply == self.setter then
        -- Their turn passes, as if they had bailed the set.
        self:StartSet(self:Alive()[1])
    elseif ply == self.current then
        self:NextFollower()
    else
        for i, p in ipairs(self.queue) do if p == ply then table.remove(self.queue, i) break end end
    end
end

function M:Clock()
    if self.state == "lobby" then return math.max(0, self.lobbyUntil - CurTime()) end
    if self.state == "running" and self.turnEnds then return math.max(0, self.turnEnds - CurTime()) end
end

function M:Rows()
    local rows = {}
    for _, p in ipairs(self.players) do
        local out = (self.owed[p] or 0) >= #self.letters
        local what, hi = "%s", false
        if self.state == "running" and not out then
            if self.phase == "set" and p == self.setter then what, hi = "%s (setting)", true
            elseif self.phase == "follow" and p == self.current then what, hi = "%s (up)", true end
        end
        local text, parts = BMXMode.Line(what, self:Word(p))
        rows[#rows + 1] = { name = p:Nick(), text = text, parts = parts, out = out, hi = hi }
    end
    return rows
end

G.Register("skate", { name = "SKATE", min = 2, max = 8, methods = M,
    about = "one lands a trick, the rest match it or take a letter. /skate bot plays the trick bot." })
