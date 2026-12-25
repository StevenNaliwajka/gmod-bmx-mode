--[[--------------------------------------------------------------------------
    gamemodes/bmx/gamemode/games/trial.lua

    TIME TRIAL: ride the course against the clock, as often as you like, until
    the time is up (bmx_trial_minutes). The fastest single run wins.

    THE CLOCK IS YOURS. It starts when you ride through the start gate and
    stops at the finish, whoever else is out there; a missed gate means going
    back for it, or back to the start, where the clock begins again.

    A CRASH IS A FAULT. It is counted and shown and adds nothing to the time:
    getting up has cost enough. Of two riders with the same time, the one with
    fewer faults in that run is ahead.

    WHAT ENDS A RUN with no time: getting on another vehicle (the times are kept
    per vehicle), noclip, a physgun, a teleport, dying (the spawn point may be
    a short cut), leaving the game. Falling off and getting back on does not. Only what is ridden goes through a gate: a
    bike that slides through the finish without its rider has not finished.

    WATCHED EVERY TICK, unlike the other games, which hear of tricks and look
    round four times a second: a hook that is there only while somebody rides.
    The crossing itself is worked out between two ticks (sh_trial.lua).

    The best times go to the leaderboard under "time", a table to each course
    and vehicle. A bot the game invited rides (the headless case does) but
    never reaches the table, as with every score.
----------------------------------------------------------------------------]]

local G = BMX.Games
local T = BMX.Trial

local HOOK = "BMXMode.Trial.Ride"

-- What a rider's client is told (cl_trial.lua reads it).
local IDLE, RUN, DONE, VOID = 0, 1, 2, 3

-- Further than this in one tick is not riding: a teleport, or put back at a spawn.
local TOP_SPEED, SLACK = 4000, 64

local WHY = { noclip = "noclip", physgun = "a physgun", scripted = "auto ride" }

local M = {}

function M:OnCreate()
    self.course = T.Get(T.CleanName(self.opts.arg)) or T.Current()
    self.runs = {}         -- [ply] = the run they are on, with where they were last tick
    self.best = {}         -- [ply] = { secs, faults, id }
    self:ShowCourse()
end

function M:ShowCourse() self:SetMsg(self.course.loop and "%s, a loop" or "%s", self.course.name) end

-- The host names another course while the lobby is open.
function M:SetArg(name)
    local c = T.Get(T.CleanName(name))
    if not c then return false, BMX.L("no such course: %s. Here: %s", tostring(name), T.Names()) end
    self.course, self.dirty = c, true
    self:ShowCourse()
    for _, p in ipairs(self.players) do T.SendCourse(p, c) end
    self:Say("the course is %s", c.name)
    return true
end

-- The clock on one rider's screen. `secs`: how long it has been running (RUN), or the
-- time it stopped at (DONE).
local function tell(ply, what, run, secs, best, faults)
    if not IsValid(ply) or ply:IsBot() then return end
    net.Start("bmx_trial_run")
        net.WriteUInt(what, 2)
        net.WriteUInt(run.next, 5)
        net.WriteUInt(math.min(faults or run.faults, 255), 8)
        net.WriteFloat(secs or 0)
        net.WriteFloat(best or 0)
    net.Send(ply)
end

function M:TellRun(ply, run)
    local b = self.best[ply]
    tell(ply, run.started and RUN or IDLE, run, run.started and CurTime() - run.started, b and b.secs)
end

function M:Void(ply, run, why)
    if run.started then
        T.Reset(run)
        tell(ply, VOID, run)
        if not ply:IsBot() then
            BMX.TellAs("BMX " .. self.name, ply, "that run is off: %s. Back to the start.", BMX.T(why))
        end
    end
    run.x = nil
end

-- What a tick of riding brought about, for the rider it was (self.rider).
function M:Event(kind, when, secs, faults)
    local ply, run = self.rider, self.runs[self.rider]
    if kind ~= "finish" then return self:TellRun(ply, run) end
    self.dirty = true
    secs = T.Round(secs)
    local mine, first = self.best[ply], self:Ranking()[1]
    if not mine or secs < mine.secs or (secs == mine.secs and faults < mine.faults) then
        mine = { secs = secs, faults = faults, id = run.id }
        self.best[ply] = mine
        if not first or not first.best or secs < first.best.secs then
            self:Say("%s leads with %s", ply:Nick(), T.Format(secs))
        end
    end
    tell(ply, DONE, run, secs, mine.secs, faults)
    -- Only while the gates kept under that name are the ones that were ridden.
    if T.Get(self.course.name) == self.course and BMX.Scores.Counts(ply, run.on) then
        BMX.Scores.Note(ply, run.id, "time", secs, self.course.name)
    end
end

function M:Ride(now)
    for _, ply in ipairs(self.players) do
        local run = self.runs[ply]
        local on, id = BMX.Scores.VehicleOf(ply)
        local ok, why = G.Counts(ply, on)
        if not ok then
            self:Void(ply, run, WHY[why] or why)
        elseif not ply:Alive() then
            self:Void(ply, run, "you died")
        elseif not IsValid(on) then
            run.x = nil            -- on foot: the clock goes on, the gates do not count
        else
            if run.started and run.id ~= id then self:Void(ply, run, "another vehicle") end
            run.id, run.on = id, on
            local p = on:GetPos()
            local x, y, z = p.x, p.y, p.z
            if run.x and now > run.t then
                local dx, dy, dz = x - run.x, y - run.y, z - run.z
                local far = TOP_SPEED * (now - run.t) + SLACK
                if dx * dx + dy * dy + dz * dz > far * far then
                    self:Void(ply, run, "a teleport")
                else
                    self.rider = ply
                    T.Step(run, self.course, run.t, run.x, run.y, run.z, now, x, y, z, self.event)
                end
            end
            if not run.x or now > run.t then run.x, run.y, run.z, run.t = x, y, z, now end
        end
    end
end

function M:OnJoin(ply)
    self.runs[ply] = T.NewRun()
    T.SendCourse(ply, self.course)
    if self.state == "running" then self:TellRun(ply, self.runs[ply]) end
end

function M:OnBegin()
    self.endsAt = CurTime() + T.cvMinutes:GetInt() * 60
    if T.current ~= self.course.name then
        T.current = self.course.name
        T.Save()
    end
    self:Say("ride the course as often as you like, the fastest run wins. %d minutes.", T.cvMinutes:GetInt())
    for _, p in ipairs(self.players) do self:TellRun(p, self.runs[p]) end
    self.event = function(...) self:Event(...) end       -- one, for the whole game
    hook.Add("Think", HOOK, function()
        if G.Active() ~= self or self.state ~= "running" then hook.Remove("Think", HOOK) return end
        self:Ride(CurTime())
    end)
end

function M:OnBail(ply)
    local run = self.runs[ply]
    if not run or not run.started then return end
    run.faults = run.faults + 1
    self:TellRun(ply, run)
end

function M:Ranking()
    local out = {}
    for _, p in ipairs(self.players) do
        out[#out + 1] = { ply = p, name = p:Nick(), best = self.best[p] }
    end
    table.sort(out, function(a, b)
        local x, y = a.best, b.best
        if x and y then
            if x.secs ~= y.secs then return x.secs < y.secs end
            if x.faults ~= y.faults then return x.faults < y.faults end
        elseif x or y then
            return x ~= nil
        end
        return a.name < b.name
    end)
    for _, r in ipairs(out) do
        local b = r.best
        r.v = b and b.secs or nil
        if not b then r.text, r.parts = BMXMode.Line("no time yet")
        elseif b.faults == 0 then r.text = T.Format(b.secs)
        else r.text, r.parts = BMXMode.Line(b.faults == 1 and "%s  %d fault" or "%s  %d faults", T.Format(b.secs), b.faults) end
    end
    return out
end

function M:Rows()
    local rows = {}
    for i, r in ipairs(self:Ranking()) do
        rows[i] = { name = r.name, text = r.text, parts = r.parts, hi = i == 1 and r.best ~= nil }
    end
    return rows
end

function M:Clock()
    if self.state == "running" then return math.max(0, self.endsAt - CurTime()) end
    if self.state == "lobby" then return math.max(0, self.lobbyUntil - CurTime()) end
end

function M:Tick(now)
    if now < self.endsAt then return end
    hook.Remove("Think", HOOK)
    local rank = self:Ranking()
    local a, b = rank[1] and rank[1].best, rank[2] and rank[2].best
    local result = { ranking = rank, course = self.course.name }
    -- Nobody got round is not a win, and level on time and faults is a draw.
    if a and not (b and b.secs == a.secs and b.faults == a.faults) then result.winner = rank[1].ply end
    if a then self:SetMsg("%s: %s", rank[1].name, T.Format(a.secs)) else self:SetMsg("nobody finished") end
    for _, p in ipairs(self.players) do T.SendCourse(p, nil) end       -- the gates and the clock go
    self:Finish(result)
end

function M:OnLeave(ply)
    self.runs[ply], self.best[ply] = nil, nil
    T.SendCourse(ply, nil)
    if #self.players == 0 then self.state, self.doneAt = "done", 0 end
end

function M:OnRemove()
    hook.Remove("Think", HOOK)
    for _, p in ipairs(self.players) do T.SendCourse(p, nil) end
end

G.Register("trial", {
    name = "Time Trial", min = 1, max = 8, lateJoin = true, methods = M, takes = "course", noBot = true,
    about = "ride the gates of a course against the clock, the fastest run wins. /trial <course> picks one.",
    on = T.On,
    offLine = "time trials are off on this server (bmx_trials 1 turns them on)",
    ready = function(opts)
        if #T.courses == 0 then
            return false, BMX.L("no course on this map yet: an admin marks one out with bmx_course start")
        end
        if opts.arg and not T.Get(T.CleanName(opts.arg)) then
            return false, BMX.L("no such course: %s. Here: %s", tostring(opts.arg), T.Names())
        end
        return true
    end,
})
