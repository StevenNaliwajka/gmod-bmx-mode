--[[--------------------------------------------------------------------------
    gamemodes/bmx/gamemode/sh_games.lua

    THE GAMES FROM CHAT, the half with no game in it: what a chat line asks
    for. The console commands (sv_games.lua) were the only door, and a player
    who has not read the README does not know they are there.

        /games                  the list, a line on each, and what is on now
        /skate  /attack  /mambo open a lobby (the host again: begin early)
        /skate bot              ...with the trick bot in it
        /trial [course]         ...on that course, where time trials are on
        /join   /leave

    "!" works as "/" does, any case, spaces around it ignored. Every game that
    registers (G.Register) has its id as a word, so a new one needs nothing
    here; one that is switched off on this server (G.Offered) has none. A line
    with anything else in it is somebody talking and goes through.
----------------------------------------------------------------------------]]

BMX = BMX or {}
BMX.Games = BMX.Games or {}
local G = BMX.Games

G.defs = G.defs or {}     -- id -> definition; the server fills it (sv_games.lua)

local WORDS = { games = "list", game = "list", join = "join", leave = "leave" }

-- Is it played here? One with no switch of its own always is.
function G.Offered(id)
    local def = G.defs[id]
    return def ~= nil and (not def.on or def.on() == true)
end

-- { cmd = "list"|"join"|"leave" } or { cmd = "start", id =, bot = true|false, arg = }, or nil
-- for a line that is not one of ours.
function G.ParseChat(text)
    if type(text) ~= "string" then return nil end
    local word, gap, rest = text:lower():match("^%s*[/!]([%w_]+)(%s*)([%w_%-]*)%s*$")
    if not word or (rest ~= "" and gap == "") then return nil end
    if WORDS[word] then
        return rest == "" and { cmd = WORDS[word] } or nil
    end
    local def = G.defs[word]
    if def and G.Offered(word) and (rest == "" or rest == "bot" or def.takes) then
        local bot = rest == "bot"
        return { cmd = "start", id = word, bot = bot, arg = not bot and rest ~= "" and rest or nil }
    end
    return nil
end
