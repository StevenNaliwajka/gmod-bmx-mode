--[[--------------------------------------------------------------------------
    gamemodes/bmx/gamemode/sh_text.lua

    TEXT IN THE PLAYER'S LANGUAGE, by the addon's own layer (its bmx/sh_lang.lua): the
    English is the key and stays where it is, the client looks it up as it is drawn, and
    a chat line goes over as its pattern and values (BMX.Tell). The gamemode's Chinese is
    lang/zh_cn.lua.

    AN ADDON OLDER THAN 1.5 HAS NO SUCH LAYER. The functions the gamemode uses are then
    made here and say the plain English, so nothing else in it has to ask.

    A LINE ON THE GAME PANEL (cl_games.lua) is the same for all its players, who may read
    different languages, so the snapshot has it both ways: in English, as it always did,
    and as what it was made of.
----------------------------------------------------------------------------]]

if not BMX.L then
    local function fill(text, ...)
        if select("#", ...) == 0 then return text end
        local ok, line = pcall(string.format, text, ...)
        return ok and line or text
    end
    BMX.L = fill
    function BMX.T(text) return tostring(text) end
    function BMX.TrickText(name) return tostring(name) end
    function BMX.TellAs(tag, ply, pattern, ...)
        local line = "[" .. tag .. "] " .. fill(tostring(pattern), ...)
        if IsValid(ply) then
            ply:ChatPrint(line)
        elseif type(ply) == "table" and ply ~= NULL then
            for _, p in ipairs(ply) do if IsValid(p) then p:ChatPrint(line) end end
        else
            print(line)
        end
    end
    function BMX.Tell(ply, pattern, ...) return BMX.TellAs("BMX", ply, pattern, ...) end
    function BMX.TellAll(pattern, ...) return BMX.TellAs("BMX", player.GetAll(), pattern, ...) end
end

-- A trick's name among the values of BMXMode.Line: drawn in the reader's language, and
-- English everywhere else (SKATE uses it as an id).
function BMXMode.Trick(name) return { trick = name } end

-- Server: a line in English, and { pattern, value, value... } for the snapshot. A value is
-- a name, a number or a BMXMode.Trick.
function BMXMode.Line(pattern, ...)
    local n = select("#", ...)
    local parts, shown = { pattern }, {}
    for i = 1, n do
        local v = select(i, ...)
        parts[i + 1] = v
        shown[i] = type(v) == "table" and v.trick or v
    end
    return BMX.L(pattern, unpack(shown, 1, n)), parts
end

-- Client: that line in the player's language. With no parts (another addon's game, a plain
-- word) the text itself is looked up.
function BMXMode.ReadLine(text, parts)
    if type(parts) ~= "table" or type(parts[1]) ~= "string" then return BMX.L(text) end
    local values = {}
    for i = 2, #parts do
        local v = parts[i]
        values[i - 1] = type(v) == "table" and BMX.TrickText(v.trick) or v
    end
    return BMX.L(parts[1], unpack(values))
end
