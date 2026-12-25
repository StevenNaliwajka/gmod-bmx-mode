--[[--------------------------------------------------------------------------
    The games (sv_games.lua, bmx/games/*): lobby and commands, the SKATE
    letter logic turn by turn, Trick Attack and Combo Mambo on their clocks,
    the exclusions, and the HUD wire.
----------------------------------------------------------------------------]]

local F = require("lib.fixture")

local function setup(n)
    local sv = F.server()
    local E = sv.env
    local players = {}
    for i = 1, n or 3 do players[i] = sv:player("P" .. i) end
    return sv, E, E.BMX.Games, players
end

local function land(E, ply, name, points, count)
    E.hook.Run("BMX_TrickLanded", ply, { name = name, count = count or 1, points = points or 100 }, points or 100)
end

local function bail(E, ply)
    E.hook.Run("BMX_Crashed", {}, ply, "impact", 0.5)
end

-- A SKATE lobby with everyone in and started.
local function skate(n, opts)
    local sv, E, G, p = setup(n)
    local g = G.Start("skate", p[1], opts)
    for i = 2, #p do g:Join(p[i]) end
    local ok, why = g:Begin()
    T.ok(ok, "began: " .. tostring(why))
    return sv, E, G, g, p
end

T.test("games: three games are registered, with their limits", function()
    local _, _, G = setup(0)
    T.eq(G.defs.skate.min, 2, "SKATE needs two")
    T.eq(G.defs.skate.max, 8, "and takes eight")
    T.ok(G.defs.attack and G.defs.mambo, "attack and mambo")
end)

T.test("games: start, join, leave and status through the commands", function()
    local sv, E, G, p = setup(3)
    sv:command("bmx_game_start", p[1], "skate")
    T.ok(G.Active() and G.Active().state == "lobby", "a lobby is open")
    T.ok(G.Active():Has(p[1]), "the host is in it")
    sv:command("bmx_game_join", p[2])
    T.ok(G.Active():Has(p[2]), "joined")
    sv:command("bmx_game_join", p[2])
    T.ok(p[2]._chat[#p[2]._chat]:find("already"), "twice is refused, and says why")

    sv:command("bmx_game_start", p[3], "attack")
    T.ok(p[3]._chat[#p[3]._chat]:find("already on"), "one game at a time")

    sv:command("bmx_game_start", p[1])         -- the host again: begin
    T.eq(G.Active().state, "running", "the host begins it early")
    sv:command("bmx_game_join", p[3])
    T.ok(not G.Active():Has(p[3]), "SKATE does not take latecomers")

    sv:command("bmx_game_leave", p[2])
    T.eq(G.Active().state, "done", "two players, one leaves: it is over")
    T.ok(G.Active().result.winner == p[1], "the one left wins")
    sv:command("bmx_game_status", p[1])
end)

T.test("games: a lobby with too few players is cancelled when its timer runs out", function()
    local sv, E, G, p = setup(1)
    G.Start("skate", p[1])
    sv:run(G.LobbyTime + 1)
    T.eq(G.Active(), nil, "gone")
end)

T.test("games: only admins start one when bmx_games_admin_only is set", function()
    local sv, E, G, p = setup(2)
    E.GetConVar("bmx_games_admin_only"):SetString("1")
    sv:command("bmx_game_start", p[1], "attack")
    T.eq(G.Active(), nil, "refused")
    p[2]._superadmin = true
    sv:command("bmx_game_start", p[2], "attack")
    T.ok(G.Active(), "an admin can")
end)

--------------------------------------------------------------------------
-- Telling the server, and the chat words
--------------------------------------------------------------------------
local function say(E, ply, text) return E.hook.Run("PlayerSay", ply, text, false) end
local function heard(ply, words)
    local n = 0
    for _, l in ipairs(ply._chat or {}) do if l:find(words, 1, true) then n = n + 1 end end
    return n
end

T.test("games: everybody is told a lobby is open, that it began and who won, and /join gets them in", function()
    local sv, E, G, p = setup(3)
    local bot = sv:player("Robot", { bot = true })
    T.eq(say(E, p[1], "/attack"), "", "a command is not shown as chat")
    T.ok(G.Active() and G.Active():Has(p[1]), "the lobby is open with the host in it")
    T.eq(heard(p[2], "P1 opened a game of Trick Attack"), 1, "a bystander hears of it")
    T.eq(heard(p[2], "/join"), 1, "and what to type")
    T.eq(heard(p[1], "P1 opened a game"), 0, "the host does not need telling")
    T.eq(#(bot._chat or {}), 0, "nor does a bot")
    say(E, p[2], "/join")
    T.ok(G.Active():Has(p[2]), "/join seats them")
    say(E, p[1], "/attack")
    T.eq(G.Active().state, "running", "the host again: begin")
    T.eq(heard(p[3], "Trick Attack has begun. Type /join"), 1, "still open to latecomers, and says so")
    say(E, p[3], "!JOIN ")
    T.ok(G.Active():Has(p[3]), "in")
    say(E, p[3], "/leave")
    T.ok(not G.Active():Has(p[3]), "and out")
    land(E, p[1], "Backflip", 500)
    sv:run(121)
    T.eq(heard(p[3], "P1 won Trick Attack"), 1, "who won, to somebody not in it")
    T.eq(heard(p[2], "P1 won Trick Attack"), 0, "its players hear that from the game")
    T.eq(#sv.errors, 0, table.concat(sv.errors, " | "))
end)

T.test("games: what is a chat command and what is somebody talking", function()
    local _, E, G, p = setup(1)
    local function parse(t)
        local c = G.ParseChat(t)
        return c and (c.cmd .. (c.id and (" " .. c.id) or "") .. (c.bot and " bot" or "")) or nil
    end
    for text, want in pairs({
        ["/games"] = "list", ["!game"] = "list", ["  /JOIN  "] = "join", ["!leave"] = "leave",
        ["/skate"] = "start skate", ["/Skate Bot"] = "start skate bot", ["!attack"] = "start attack",
        ["/mambo"] = "start mambo",
    }) do T.eq(parse(text), want, text) end
    for _, text in ipairs({ "", "join", "skate", "/", "//skate", "/skate park is great", "/skate park",
        "/join us", "lets /join", "/bike", "/vote bmx", "/skatebot", "/leave me alone", "/2" }) do
        T.eq(parse(text), nil, "ordinary chat: " .. text)
    end
    T.eq(G.ParseChat(nil), nil, "nothing")
    T.eq(say(E, p[1], "nice /skate spot"), nil, "and it goes through to the others")
    T.eq(G.Active(), nil, "with nothing started")
    -- A game another addon registers has its word at once.
    G.Register("horse", { name = "HORSE", min = 1, max = 2, methods = {} })
    T.eq(parse("/horse"), "start horse", "a registered game")
    G.Register("one_foot2", { name = "One Foot", min = 1, max = 2, methods = {} })
    T.eq(parse("/one_foot2"), "start one_foot2", "whatever its id is made of")
end)

T.test("games: /games lists every game with a line on it, and what is on now", function()
    local sv, E, G, p = setup(2)
    say(E, p[2], "/games")
    for id, def in pairs(G.defs) do
        T.ok(def.about and #def.about > 10, id .. " has a line about it")
        T.eq(heard(p[2], "/" .. id .. "  " .. def.name .. ": " .. def.about), G.Offered(id) and 1 or 0,
            id .. " is listed, if it is played here")
    end
    T.eq(heard(p[1], "Games."), 0, "to the one who asked only")
    say(E, p[1], "/mambo")
    say(E, p[2], "/games")
    T.eq(heard(p[2], "On now: Combo Mambo, P1 (/join to get in)"), 1, "and what is on")
end)

T.test("games: chat goes by the same rules as the commands: admin-only, and the bot privilege", function()
    local sv, E, G, p = setup(2)
    E.GetConVar("bmx_games_admin_only"):SetString("1")
    say(E, p[1], "/attack")
    T.eq(G.Active(), nil, "refused")
    T.eq(heard(p[1], "admin-only"), 1, "and told why")
    p[2]._superadmin = true
    say(E, p[2], "/attack")
    T.ok(G.Active(), "an admin can")
    say(E, p[1], "/join")
    T.ok(G.Active():Has(p[1]), "and anyone may join it")
    G.Retire(G.Active())

    E.GetConVar("bmx_games_admin_only"):SetString("0")
    local spawned = 0
    E.BMX.Bot.Spawn = function()
        spawned = spawned + 1
        return { ply = sv:player("Peter Griffin", { bot = true }) }
    end
    say(E, p[1], "/skate bot")
    T.eq(spawned, 0, "no bot for a player without the privilege")
    T.eq(G.Active(), nil, "and no lobby in its place")
    say(E, p[1], "/skate")
    say(E, p[1], "/skate bot")
    T.ok(spawned == 0 and G.Active().state == "lobby", "nor into the lobby they have open")
    G.Retire(G.Active())
    say(E, p[2], "/skate")
    say(E, p[2], "/skate bot")
    T.eq(spawned, 1, "an admin may, also into the lobby they have open")
    T.eq(#G.Active().players, 2, "it is seated")
    T.eq(G.Active().state, "lobby", "which seats it and does not begin")
    say(E, p[2], "/skate bot")
    T.eq(spawned, 1, "one is enough")
    T.eq(G.Active().state, "running", "again: begin")
end)

T.test("games: opening and leaving lobbies cannot fill the chat, and a lobby held back is told when it may be", function()
    local sv, E, G, p = setup(3)
    for _ = 1, 20 do
        say(E, p[1], "/attack")
        sv:run(0.3)
        say(E, p[1], "/leave")
        sv:run(0.3)
    end
    local n = heard(p[2], "opened a game")
    T.eq(n, 1, "twenty lobbies in 12 s: one line")
    say(E, p[3], "/skate")
    T.eq(heard(p[2], "P3 opened"), 0, "too soon after the last")
    sv:run(G.AnnounceEvery - 11)
    T.eq(heard(p[2], "P3 opened a game of SKATE"), 1, "told while it can still be joined")
    sv:run(5)
    T.eq(heard(p[2], "P3 opened a game of SKATE"), 1, "once")
end)

T.test("skate: the setter lands a trick and the followers must match it", function()
    local sv, E, G, g, p = skate(3)
    T.eq(g.phase, "set", "starts with a set")
    T.ok(g.setter == p[1], "by the first player")

    land(E, p[2], "Backflip")
    T.eq(g.phase, "set", "nobody else can set")

    land(E, p[1], "Air Time", 130)
    T.eq(g.phase, "set", "Air Time cannot be the call")
    land(E, p[1], "Backflip", 500)
    T.eq(g.phase, "follow", "set")
    T.eq(g.target.id, "backflip", "the trick id is the lower-cased name")
    T.ok(g.current == p[2], "the next player is up")

    land(E, p[3], "Backflip")
    T.ok(g.current == p[2], "out of turn does not count")
    land(E, p[2], "Frontflip")
    T.ok(g.current == p[2], "a different trick does not fail the attempt, it just does not match")
    land(E, p[2], "Backflip")
    T.ok(g.current == p[3], "matched: the next follower")
    land(E, p[3], "Backflip")
    T.eq(g.phase, "set", "round over")
    T.ok(g.setter == p[2], "the next player sets")
    T.eq(g.owed[p[2]] or 0, 0, "nobody got a letter")
    T.eq(g.owed[p[3]] or 0, 0, "nobody got a letter")
end)

T.test("skate: a bail is a letter, and the same count is required", function()
    local sv, E, G, g, p = skate(3)
    land(E, p[1], "Backflip", 1000, 2)
    T.eq(g.target.count, 2, "a double backflip is the call")
    land(E, p[2], "Backflip", 500, 1)
    T.ok(g.current == p[2], "one is not two")
    bail(E, p[2])
    T.eq(g.owed[p[2]], 1, "a bail is a letter")
    T.eq(g:Word(p[2]), "S", "the first letter")
    T.ok(g.current == p[3], "and it is the next one's go")
    bail(E, p[1])
    T.eq(g.owed[p[1]] or 0, 0, "the setter bailing in someone else's turn is nothing")
end)

T.test("skate: the setter who bails or times out sets nothing and takes no letter", function()
    local sv, E, G, g, p = skate(3)
    bail(E, p[1])
    T.ok(g.setter == p[2], "it passes on")
    T.eq(g.owed[p[1]] or 0, 0, "no letter")
    sv:run(g.setTime + 1)
    T.ok(g.setter == p[3], "a timeout passes it on too")
    T.eq(g.owed[p[2]] or 0, 0, "no letter for that either")
end)

T.test("games: the trick bot is not seated in a game it does not play", function()
    local sv, E, G, p = setup(1)
    p[1]._superadmin = true
    local spawned = 0
    E.BMX.Bot.Spawn = function() spawned = spawned + 1 return nil, "no" end
    for _, id in ipairs({ "attack", "mambo" }) do
        say(E, p[1], "/" .. id .. " bot")
        T.eq(G.Active(), nil, id .. ": no lobby with a bot that would sit there")
    end
    T.eq(spawned, 0, "and none was spawned")
    T.eq(heard(p[1], "SKATE is its game (/skate bot)"), 2, "told which game it does play")
end)

-- The crash itself, through the addon: BMX_Crash asks, and an addon may say no.
T.test("skate: a crash another addon vetoed is no letter, a real one is", function()
    local sv, E, G, g, p = skate(2)
    local bike = F.bike(sv)
    p[2]:EnterVehicle(bike:GetPod())
    land(E, p[1], "Backflip")
    T.ok(g.current == p[2], "p2 is up")
    -- Named to run after anything else, as another addon's hook may.
    E.hook.Add("BMX_Crash", "zz.NoCrashes", function() return false end)
    bike:Crash("impact", 0.5)
    T.eq(g.owed[p[2]] or 0, 0, "vetoed: nobody came off, so no letter")
    T.ok(g.current == p[2], "and it is still their go")
    E.hook.Remove("BMX_Crash", "zz.NoCrashes")
    bike:Crash("impact", 0.5)
    T.eq(g.owed[p[2]], 1, "a crash that happened is one letter")
end)

T.test("skate: a skater's bail is a bail: a letter for a follower, the turn for the setter", function()
    local sv, E, G, g, p = skate(3)
    local w = {}
    for i = 1, 2 do
        w[i] = E.BMX.Worn.Equip(p[i], "skates")
        T.ok(w[i], "P" .. i .. " is on skates")
    end
    local function skateBail(i) E.BMX.Skates.Bail(p[i], w[i], "fall", 0.6, E.Vector(300, 0, -200)) end
    skateBail(1)
    T.ok(g.setter == p[2], "the setter bailing passes the set on")
    T.eq(g.owed[p[1]] or 0, 0, "with no letter")
    land(E, p[2], "Soul Grind")
    T.ok(g.current == p[3], "p3 is up")
    land(E, p[3], "Soul Grind")
    T.ok(g.current == p[1], "then p1")
    w[1] = E.BMX.Worn.Equip(p[1], "skates") or p[1].BMXWorn
    skateBail(1)
    T.eq(g.owed[p[1]], 1, "a follower bailing takes a letter")
end)

T.test("skate: running out of time on a follow is a letter", function()
    local sv, E, G, g, p = skate(2)
    land(E, p[1], "360", 250)
    T.ok(g.current == p[2], "p2 is up")
    sv:run(g.tryTime + 1)
    T.eq(g.owed[p[2]], 1, "the clock gave them a letter")
    T.ok(g.setter == p[2], "and it is their turn to set")
end)

T.test("skate: spelling the word puts you out, and the last one standing wins", function()
    local sv, E, G, g, p = skate(3, { letters = "SK" })
    local ended, letters = nil, 0
    E.hook.Add("BMX_GameEnded", "t", function(game, result) ended = result end)
    E.hook.Add("BMX_GameLetter", "t", function() letters = letters + 1 end)

    land(E, p[1], "Backflip")          -- round 1: p1 sets
    bail(E, p[2])                      --   p2: S
    bail(E, p[3])                      --   p3: S
    T.ok(g.setter == p[2], "p2 sets next")
    land(E, p[2], "Barrel Roll")       -- round 2
    bail(E, p[3])                      --   p3: SK, out
    T.eq(g:Word(p[3]), "SK", "spelled it")
    T.eq(#g:Alive(), 2, "two left")
    T.ok(not ended, "still going")
    bail(E, p[1])                      --   p1: S
    T.ok(g.setter == p[1], "the dead are skipped: p1 sets")
    land(E, p[1], "360")               -- round 3: only p2 follows
    T.ok(g.current == p[2], "p2 is up")
    bail(E, p[2])                      --   p2: SK, out
    T.ok(ended, "the game ended")
    T.ok(ended.winner == p[1], "p1 is the last one standing")
    T.eq(letters, 5, "BMX_GameLetter fired for each letter")
    T.eq(g.state, "done", "state")
    T.eq(#ended.ranking, 3, "everyone ranked")
end)

T.test("skate: a player leaving mid-round does not stall it", function()
    local sv, E, G, g, p = skate(3)
    land(E, p[1], "Backflip")
    T.ok(g.current == p[2], "p2 is up")
    g:Leave(p[2])
    T.ok(g.current == p[3], "p3 is up instead")
    g:Leave(p[1])                      -- the setter leaves: the game has one player left
    T.eq(g.state, "done", "ended")
    T.ok(g.result.winner == p[3], "p3 wins")
end)

T.test("skate: noclip and bots do not play, unless the game invited the bot", function()
    local sv, E, G, g, p = skate(2)
    p[1]._moveType = E.MOVETYPE_NOCLIP
    land(E, p[1], "Backflip")
    T.eq(g.phase, "set", "a noclipper cannot set")
    p[1]._moveType = nil
    land(E, p[1], "Backflip")
    T.eq(g.phase, "follow", "but can once they are not")

    local sv2, E2, G2, p2 = setup(1)
    local bot = sv2:player("Peter Griffin", { bot = true })
    local g2 = G2.Start("skate", p2[1])
    g2:Join(bot)
    g2:Begin()
    land(E2, p2[1], "Backflip")
    T.ok(g2.current == bot, "the bot is up")
    land(E2, bot, "Backflip")
    T.eq(g2.phase, "follow", "an uninvited bot's landing does not count")
    bot.BMXGameBot = true
    land(E2, bot, "Backflip")
    T.eq(g2.phase, "set", "an invited one does")
end)

T.test("skate: an invited bot is told to do the call, and to set when it sets", function()
    local sv, E, G, p = setup(1)
    local bot = sv:player("Peter Griffin", { bot = true })
    bot.BMXGameBot = true
    local asked = {}
    E.BMX.Bot.brains[bot] = { ply = bot, props = {} }   -- no bike: Think will detach it, which is fine
    E.BMX.Bot.Perform = function(b, name) asked[#asked + 1] = name return true end
    E.BMX.Bot.Tricks = E.BMX.Bot.Tricks or {}
    for _, n in ipairs(E.BMX.Bot.TrickList) do E.BMX.Bot.Tricks[n] = E.BMX.Bot.Tricks[n] or function() end end

    local g = G.Start("skate", p[1])
    g.guests = { bot }
    g:Join(bot)
    g:Begin()
    land(E, p[1], "Backflip")
    T.ok(g.current == bot, "the bot is up")
    T.eq(asked[#asked], "Backflip", "and was sent to do a Backflip")

    land(E, bot, "Backflip")
    T.ok(g.setter == bot, "its turn to set")
    T.eq(#asked, 2, "and it was sent off")
    local known = false
    for _, n in ipairs(E.BMX.Bot.TrickList) do if n == asked[2] then known = true end end
    T.ok(known, "to a trick it knows: " .. tostring(asked[2]))

    -- The game sends the bot home when it is over.
    g:Leave(p[1])
    sv:run(G.DoneTime + 1)
    T.eq(G.Active(), nil, "slot free")
    T.ok(not bot.BMXGameBot, "bot released")
    T.ok(bot._kicked, "and sent home")
end)

T.test("attack: everyone scores for two minutes, combos pay their bonus, biggest wins", function()
    local sv, E, G, p = setup(2)
    local ended
    E.hook.Add("BMX_GameEnded", "t", function(_, r) ended = r end)
    local g = G.Start("attack", p[1])
    g:Join(p[2])
    g:Begin()
    land(E, p[1], "Backflip", 500)
    E.hook.Run("BMX_ComboBanked", p[1], { n = 2, base = 640, bonus = 640, total = 1280 }, 1280)
    land(E, p[2], "Backflip", 900)
    T.eq(g.totals[p[1]], 1140, "500 + the 640 bonus, not the chain's own points twice")
    T.eq(g.totals[p[2]], 900, "p2")
    sv:run(60)
    T.ok(not ended, "not over at one minute")
    local late = sv:player("Late")
    T.ok(g:Join(late), "Trick Attack takes latecomers")
    sv:run(61)
    T.ok(ended, "over at two minutes")
    T.ok(ended.winner == p[1], "p1 wins")
    T.eq(#ended.ranking, 3, "everyone is ranked")
    T.eq(ended.ranking[1].v, 1140, "best first")
    sv:run(G.DoneTime + 1)
    T.eq(G.Active(), nil, "then the slot is free")
end)

T.test("attack: a tie is a draw, and nobody scoring is not a win", function()
    local sv, E, G, p = setup(2)
    local g = G.Start("attack", p[1])
    g:Join(p[2])
    g:Begin()
    sv:run(121)
    T.eq(g.result.winner, nil, "no score, no winner")
    local g2
    sv:run(G.DoneTime + 1)
    g2 = G.Start("attack", p[1])
    g2:Join(p[2])
    g2:Begin()
    land(E, p[1], "Backflip", 300)
    land(E, p[2], "Backflip", 300)
    sv:run(121)
    T.eq(g2.result.winner, nil, "a tie is a draw")
end)

T.test("games: a new game over one still showing its result takes that one's screens and bot with it", function()
    local sv, E, G, p = setup(3)
    local bot = sv:player("Peter Griffin", { bot = true })
    bot.BMXGameBot = true
    local g = G.Start("skate", p[1])
    g.guests = { bot }
    g:Join(bot)
    g:Begin()
    g:Leave(bot)
    T.eq(g.state, "done", "over, its result up")
    local n = #sv.world.wire
    T.ok(G.Start("attack", p[2]), "somebody else opens the next one")
    local cleared = false
    for i = n + 1, #sv.world.wire do
        local m = sv.world.wire[i]
        if m.name == "bmx_game" and m.to == p[1] and m.items[1].value == "" then cleared = true end
    end
    T.ok(cleared, "the last game's panel is taken down")
    T.ok(bot._kicked, "and its bot sent home")
end)

T.test("mambo: only the single biggest banked combo counts", function()
    local sv, E, G, p = setup(2)
    local g = G.Start("mambo", p[1])
    g:Join(p[2])
    g:Begin()
    for _ = 1, 30 do land(E, p[1], "Hop", 10) end                 -- thirty small tricks
    E.hook.Run("BMX_ComboBanked", p[1], { n = 2, base = 100, bonus = 100, total = 200 }, 200)
    E.hook.Run("BMX_ComboBanked", p[2], { n = 3, base = 300, bonus = 600, total = 900 }, 900)
    E.hook.Run("BMX_ComboBanked", p[2], { n = 2, base = 50, bonus = 50, total = 100 }, 100)
    T.eq(g.totals[p[1]], 200, "p1: tricks do not count")
    T.eq(g.totals[p[2]], 900, "p2: the best, not the sum")
    sv:run(61)
    T.ok(g.result.winner == p[2], "p2 wins")
end)

T.test("games: a bot, a noclipper or a physgunned bike scores nothing in a timed game", function()
    local sv, E, G, p = setup(2)
    local g = G.Start("attack", p[1])
    g:Join(p[2])
    g:Begin()
    local bot = sv:player("Bot", { bot = true })
    g:Join(bot)
    land(E, bot, "Backflip", 500)
    p[1]._moveType = E.MOVETYPE_NOCLIP
    land(E, p[1], "Backflip", 500)
    p[1]._moveType = nil
    T.eq(g.totals[bot], 0, "the bot")
    T.eq(g.totals[p[1]], 0, "the noclipper")
    local bike = F.bike(sv)
    E.hook.Run("PhysgunPickup", sv:player("G"), bike)
    p[2].BMXBike = bike
    E.hook.Run("BMX_TrickLanded", p[2], { name = "Backflip", count = 1, points = 500 }, 500, bike)
    T.eq(g.totals[p[2]], 0, "a carried bike")
end)

T.test("games: the HUD gets a snapshot, and an empty one when it is over", function()
    local sv, E, G, p = setup(2)
    local g = G.Start("skate", p[1])
    g:Join(p[2])
    g:Begin()
    sv:run(1.2)
    local snaps = {}
    for _, m in ipairs(sv.world.wire) do
        if m.name == "bmx_game" then snaps[#snaps + 1] = m end
    end
    T.ok(#snaps >= 2, "sent to the players")
    local cl = F.client(sv.world)
    cl.localPlayer = p[1]
    for _, m in ipairs(snaps) do cl:deliver(m) end
    local s = cl.env.BMX.GameHUD.Get()
    T.eq(s.name, "SKATE", "title")
    T.eq(s.state, "running", "state")
    T.eq(#s.rows, 2, "a row each")
    cl.env.hook.Run("HUDPaint")
    local saw = false
    for _, t in ipairs(cl.texts) do if t == "P1" then saw = true end end
    T.ok(saw, "drawn")

    g:Leave(p[2])
    sv:run(G.DoneTime + 1)
    snaps = {}
    for _, m in ipairs(sv.world.wire) do if m.name == "bmx_game" then snaps[#snaps + 1] = m end end
    cl:deliver(snaps[#snaps])
    T.eq(cl.env.BMX.GameHUD.Get(), nil, "cleared at the end")
end)
