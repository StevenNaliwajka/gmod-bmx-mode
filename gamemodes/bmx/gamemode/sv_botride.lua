--[[--------------------------------------------------------------------------
    gamemodes/bmx/gamemode/sv_botride.lua

    WHAT THE BOT CAN RIDE, AND WHAT A VEHICLE CAN DO. One answer to each, for
    everything that asks: auto ride (sv_autoride.lua), bmx_bot_spawn, the bot
    a SKATE game seats (sv_games.lua) and SKATE's own check of a set trick
    (games/skate.lua). They each had their own idea, or none: the bot always
    came on a stock BMX, so whoever hosted on a skateboard played somebody who
    could match nothing.

        Bot.CanRide(def)       true, or false and why
        Bot.RideFor(id)        what a bot rides against somebody on `id`
        Bot.CanDo(def, name)   true, false, or nil for "no idea"

    THREE ANSWERS, NOT TWO. A trick reaches a game as the name the scoring gave
    it, and that is not the registry's id ("360" is spin360) and not always one
    trick ("Backflip Superman", "2x Tailwhip to Barspin", "Switch Kickflip").
    Bot.CanDo takes the name apart into the registered ones in it. A name with
    anything else in it (another addon's trick) is nil, and nobody is refused on
    a nil: a set that was fine and is turned down is worse than a hard one let
    through.

    An addon without BMX.TricksFor (before 1.5) cannot say which family a trick
    belongs to, so there only a vehicle's own list says no: a skateboard still
    refuses a Backflip, a BMX does not refuse a Kickflip.
----------------------------------------------------------------------------]]

BMX = BMX or {}
local Bot = BMX.Bot
if not (Bot and Bot.TrickList) then return end

-- The input maps (the addon's sh_vehicles.lua and friends) the bot's brain
-- knows how to drive.
Bot.RideMaps = { bike = true, road = true, bike_rearonly = true, ebike = true, board = true }

--------------------------------------------------------------------------
-- A trick's name, taken apart
--------------------------------------------------------------------------
-- Every registered name, longest first ("nose manual" before "manual"), with each
-- lower-cased. Made again when a trick has been registered since.
local byLength, madeFor = {}, -1
local function registered()
    if madeFor ~= #BMX.TrickOrder then
        byLength, madeFor = {}, #BMX.TrickOrder
        for i, id in ipairs(BMX.TrickOrder) do byLength[i] = BMX.Tricks[id].name:lower() end
        table.sort(byLength, function(a, b)
            if #a ~= #b then return #a > #b end
            return a < b
        end)
    end
    return byLength
end

-- How it was ridden, how many and how two are joined: not tricks. Nor is "grind" on its own:
-- the bot's list has a "50-50 Grind", which the addon pays as a "50-50".
local GLUE = { ["switch"] = true, ["fakie"] = true, ["nollie"] = true, ["to"] = true, ["late"] = true,
               ["grind"] = true }

-- The registered names in a scored one, sorted, and whether that was all of it.
function Bot.TrickParts(name)
    local s = tostring(name or ""):lower()
    -- "Fakie" is a trick on a fixie and a way of riding on a board: only alone is it
    -- the trick.
    s = " " .. (s:match("^switch (.+)$") or s:match("^fakie (.+)$") or s) .. " "
    local parts = {}
    for _, n in ipairs(registered()) do
        local from = 1
        while true do
            local i, j = s:find(n, from, true)
            if not i then break end
            -- A whole word of it: "360" is not in "1360".
            if s:sub(i - 1, i - 1):find("%w") or s:sub(j + 1, j + 1):find("%w") then
                from = i + 1
            else
                parts[#parts + 1] = n
                s = s:sub(1, i - 1) .. "|" .. s:sub(j + 1)
                from = i + 1
            end
        end
    end
    for word in s:gmatch("[^%s|]+") do
        if not GLUE[word] and not word:find("^%d+x$") then return parts, false end
    end
    table.sort(parts)
    return parts, #parts > 0
end

-- The same trick, whichever way round it was put together: the bot's "Superman
-- Backflip" scores as "Backflip Superman".
function Bot.SameTrick(a, b)
    if tostring(a):lower() == tostring(b):lower() then return true end
    local pa, wa = Bot.TrickParts(a)
    local pb, wb = Bot.TrickParts(b)
    return wa and wb and table.concat(pa, "|") == table.concat(pb, "|")
end

--------------------------------------------------------------------------
-- What a vehicle can do
--------------------------------------------------------------------------
-- { [lower-cased name] = true }, by name because two tricks can share one (a bike's
-- 50-50 and a scooter's), and how many.
function Bot.NamesFor(def)
    local out, n = {}, 0
    local function add(t)
        out[t.name:lower()] = true
        n = n + 1
    end
    if BMX.TricksFor then
        for _, t in ipairs(BMX.TricksFor(def)) do add(t) end
    else
        for _, id in ipairs(BMX.TrickOrder) do
            if BMX.VehicleAllows(def, id) then add(BMX.Tricks[id]) end
        end
    end
    return out, n
end

function Bot.CanDo(def, name)
    local parts, all = Bot.TrickParts(name)
    if not all then return nil end
    local names = Bot.NamesFor(def)
    for _, p in ipairs(parts) do if not names[p] then return false end end
    return true
end

local function isBoard(def) return def ~= nil and def.input == "board" end

-- Everything the bot knows how to do that this vehicle can, whatever the map has. A
-- name the registry does not have (Bunny Hop, Combo) stays: nothing says it cannot.
function Bot.KnownFor(def)
    local out = {}
    for _, list in ipairs(isBoard(def) and { Bot.BoardTrickList or {} } or { Bot.TrickList, Bot.PoseTricks or {} }) do
        for _, n in ipairs(list) do
            if Bot.CanDo(def, n) ~= false then out[#out + 1] = n end
        end
    end
    return out
end

-- May the bot ride it? Its controls have to be ones the brain drives, and there has to
-- be at least one trick in it: the tandem has a bike's controls and no tricks at all.
function Bot.CanRide(def)
    if not def then return false, BMX.L("there is no such vehicle") end
    local map = BMX.InputMaps[def.input or "bike"]
    if map and Bot.RideMaps[map.id] and not def.worn then
        for _, n in ipairs(Bot.KnownFor(def)) do
            if Bot.CanDo(def, n) then return true end
        end
    end
    return false, BMX.L("the trick bot cannot ride this one (%s)", BMX.T(def.printName or def.id or "?"))
end

-- What a bot rides to play somebody on the vehicle `id`: the same one, or one of its
-- family that shares its tricks (a dirt bike's rider gets an e-bike). nil and why when
-- there is none, never a BMX in its place.
function Bot.RideFor(id)
    local host = BMX.Vehicles[id]
    local ok, why = Bot.CanRide(host)
    if ok then return id end
    if not host then return nil, why end
    for _, other in ipairs(BMX.BikeIDs()) do
        local def = BMX.Vehicles[other]
        if def.family == host.family and (not BMX.VehicleEnabled or BMX.VehicleEnabled(other)) and Bot.CanRide(def) then
            for _, n in ipairs(Bot.KnownFor(def)) do
                if Bot.CanDo(def, n) and Bot.CanDo(host, n) then return other end
            end
        end
    end
    return nil, why
end
