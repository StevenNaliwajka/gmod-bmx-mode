--[[--------------------------------------------------------------------------
    The gamemode in the player's language (sh_text.lua, lang/zh_cn.lua).

    THE WHOLE GAMEMODE IS PLAYED (tests/modetour.lua) as it was in 1.1.0, in a made-up
    language that marks every letter it is asked for, in Chinese, on an addon with no
    translation in it, and by players with a % in their names; and what it says is held
    against what 1.1.0 said (tests/modetour_en.lua). The addon's test_lang.lua does the
    same for the addon.
----------------------------------------------------------------------------]]

local F = require("lib.fixture")
local gmod = require("lib.gmod")
local Read = require("lib.luaread")
local H = require("lib.hud")
local Tour = require("modetour")
local ENGLISH = require("modetour_en")

local CODE = "zh-cn"

-- LEFT IN ENGLISH ON PURPOSE. Everything else has a Chinese line.
local KEPT = {
    ["SKATE"] = "the game's name, and the word it spells",
    ["BMX"] = "the name of the thing",
    ["BMX Cruiser"] = "the name of the thing",
    ["bmx_course start | check | finish | loop | undo | save <name> | list | show <name> | hide | delete <name>"] = "what to type",
}

--------------------------------------------------------------------------
-- The made-up language: a mark after every letter, placeholders left alone
--------------------------------------------------------------------------
local MARK = "\204\129"
local function marked(key)
    key = key:gsub("^%l+::", "")
    local out, i = {}, 1
    while i <= #key do
        local a, b = key:find("^%%[%+%-]?%d?%d?%.?%d?[sdf%%]", i)
        if a then out[#out + 1] = key:sub(a, b) i = b + 1
        else
            local c = key:sub(i, i)
            out[#out + 1] = c:match("%a") and c .. MARK or c
            i = i + 1
        end
    end
    return table.concat(out)
end
local function unmark(s) return (s:gsub(MARK, "")) end

local function speak(cl, code) cl.env.GetConVar("bmx_language"):SetString(code) end

-- Each tour is made once.
local tours = {}
local function tour(which)
    if tours[which] then return tours[which] end
    local t = { asked = {} }
    local opts = { wire = which ~= "plain" }
    if which == "xx" then
        opts.before = function(cl)
            cl.env.BMX.AddLanguage("xx", "Marked", setmetatable({}, { __index = function(_, k)
                if type(k) ~= "string" then return nil end
                t.asked[k] = true
                return marked(k)
            end }))
            speak(cl, "xx")
        end
    elseif which == CODE then
        opts.before = function(cl) speak(cl, CODE) end
    end
    t.seen, t.errors, t.clients = Tour(opts)
    tours[which] = t
    return t
end

local function sorted(t)
    local out = {}
    for k in pairs(t) do out[#out + 1] = k end
    table.sort(out)
    return out
end
local function none(list, msg)
    table.sort(list)
    T.eq(#list, 0, msg .. ":\n       " .. table.concat(list, "\n       ", 1, math.min(#list, 20)))
end

-- Two tours' texts, as sets: said by one and not by the other. The vehicles' names, which
-- the scores window lists, are the addon's and not in the list of 1.1.0's.
local function same(seen, want, msg)
    local names = {}
    for _, def in pairs(tour("plain").clients[1].env.BMX.Bikes) do names[def.printName] = true end
    local have, wanted, wrong = {}, {}, {}
    for _, s in ipairs(seen) do if not (s.kind == "draw" and names[s.text]) then have[s.kind .. ": " .. s.text] = true end end
    for _, s in ipairs(want) do
        local kind, text = s[1] or s.kind, s[2] or s.text
        if not (kind == "draw" and names[text]) then wanted[kind .. ": " .. text] = true end
    end
    for k in pairs(have) do if not wanted[k] then wrong[#wrong + 1] = "new      " .. k end end
    for k in pairs(wanted) do if not have[k] then wrong[#wrong + 1] = "missing  " .. k end end
    none(wrong, msg)
end

--------------------------------------------------------------------------
-- English
--------------------------------------------------------------------------
T.test("mode lang: in English every chat line and every text on the screen is what it was in 1.1.0", function()
    T.ok(#ENGLISH > 290, "there is something to hold it against: " .. #ENGLISH)
    local t = tour("plain")
    none(t.errors, "errors")
    same(t.seen, ENGLISH, "handed to ChatPrint, as another addon hears it")
    local en = tour("en")
    none(en.errors, "errors")
    same(en.seen, ENGLISH, "over the net, as a player reads it")
end)

T.test("mode lang: an addon with no translation in it: the gamemode loads and says the same English", function()
    local GONE = { "L", "LC", "T", "Tell", "TellAll", "TellAs", "TrickText", "AddLanguage", "LangPhrase", "LangPanel", "Lang" }
    table.insert(gmod.EXTRA_BOOT, 1, function(_, env)
        T.ok(env.BMX.L and env.BMX.T and env.BMX.AddLanguage, "it was there to take away")
        for _, k in ipairs(GONE) do env.BMX[k] = nil end
    end)
    local ok, err = pcall(function()
        local sv, world = F.server()
        local cl = F.client(world)
        for _, r in ipairs({ sv, cl }) do
            T.ok(r.env.BMXMode.AddonReady(), "the addon will do")
            T.eq(r.env.BMX.AddLanguage, nil, "and still has no languages")
            T.eq(#r.errors, 0, table.concat(r.errors, " | "))
        end
        local B, p = sv.env.BMX, sv:player("Ann")
        T.eq(B.L("%d of them", 3), "3 of them", "filled in") T.eq(B.L("100%"), "100%", "left alone")
        T.eq(B.L("%d of them", "many"), "%d of them", "no error for a wrong value")
        B.Tell(p, "%s: %s", B.T("Skateboard"), 5) B.Tell(p, "100%s") B.TellAs("BMX X", { p, sv.env.NULL }, "hello") B.TellAll("all")
        T.eq(table.concat(p._chat, "/"), "[BMX] Skateboard: 5/[BMX] 100%s/[BMX X] hello/[BMX] all", "chat")
        local seen, errors = Tour({})
        none(errors, "errors")
        same(seen, ENGLISH, "a whole tour of it")
    end)
    table.remove(gmod.EXTRA_BOOT, 1)
    if not ok then error(err, 0) end
end)

T.test("mode lang: players named 100%s, %d%d and % break nothing, in any language", function()
    local names = { "100%s", "%d%d", "%" }
    local as = { Ann = names[1], Bob = names[2], Cat = names[3] }
    local function theirs(text) return (text:gsub("%f[%a]%a+%f[%A]", as)) end
    local want = {}
    for i, s in ipairs(ENGLISH) do want[i] = { s[1], theirs(s[2]) } end
    local seen, errors = Tour({ wire = true, names = names })
    none(errors, "errors")
    -- (a name with no letter in it is not written down by itself)
    for i = #want, 1, -1 do if not want[i][2]:find("%a") then table.remove(want, i) end end
    same(seen, want, "the same lines, with their names in them")
    seen, errors = Tour({ wire = true, names = names, before = function(cl) speak(cl, CODE) end })
    none(errors, "errors in Chinese")
    local all = {}
    for _, s in ipairs(seen) do all[s.text] = true end
    for _, line in ipairs({ "[BMX SKATE] %d%d 必须完成 Backflip", "[BMX SKATE] %d%d 完成了", "%d%d 必须完成 后空翻", "100%s（你）" }) do
        T.ok(all[line], "said: " .. line)
    end
end)

--------------------------------------------------------------------------
-- Nothing is said past L
--------------------------------------------------------------------------
-- What is a value and not a word of ours: names, courses, ids, commands and tricks.
local VALUES = { "Ann", "Bob", "Cat", "Peter Griffin", "hill", "nowhere", "nope", "chess", "horse", "HORSE", "gm_flatgrass",
    "attack", "mambo", "skate", "trial" }

T.test("mode lang: every text and chat line goes through the language, but for names, commands and tags", function()
    local t = tour("xx")
    none(t.errors, "errors")
    local en = {}
    for _, s in ipairs(tour("en").seen) do en[#en + 1] = { s.kind, s.text } end
    local plain, past = {}, {}
    for i, s in ipairs(t.seen) do plain[i] = { kind = s.kind, text = unmark(s.text) } end
    same(plain, en, "marked, and with the marks taken off the same")
    local tricks = { "Bunny Hop", "Combo", "Double Peg Grind", "Crank Grind", "Superman Backflip" }
    for _, def in pairs(t.clients[1].env.BMX.Tricks) do tricks[#tricks + 1] = def.name end
    table.sort(tricks, function(a, b) return #a > #b end)
    for _, s in ipairs(t.seen) do
        if s.kind ~= "console" then
            local rest = s.text:gsub("^%[BMX[^%]]*%] ", ""):gsub("%a" .. MARK, "\1")
            if s.kind == "chat" then
                for _, n in ipairs(tricks) do rest = rest:gsub(n:gsub("%p", "%%%0"), "") end
                rest = rest:gsub("combo, trick, grind, manual, air, time", "")
            end
            for _, v in ipairs(VALUES) do rest = rest:gsub("%f[%w]" .. v .. "%f[%W]", "") end
            rest = rest:gsub("%f[%w]run%-2", ""):gsub("ring2?", ""):gsub("%d+x ", ""):gsub("^SK?%f[%W]", ""):gsub("^SKATE$", "")
                :gsub(": SK?%f[%W]", ""):gsub("  SK?$", "")
            if rest:find("%a") then past[#past + 1] = s.where .. " (" .. s.kind .. "): " .. unmark(s.text) .. "   left: " .. rest:gsub("\1", "") end
        end
    end
    none(past, "said in English whatever the player reads")
end)

local TEXT = { L = 1, T = 1, Tell = 2, TellAs = 3, TellAll = 1, reply = 2, Say = 1, SetMsg = 1, Line = 1, Announce = 2 }
local function translates(name) return TEXT[name] ~= nil end

local sources
local function eachSource(fn)
    if not sources then
        sources = {}
        for _, root in ipairs(BMX_SUITE.roots) do
            local p = io.popen('find "' .. root .. '" -name "*.lua" | sort')
            for path in p:lines() do
                local rel = path:sub(#root + 2)
                if not rel:find("^lang/") and rel ~= "sv_test_cases.lua" then
                    local fh = assert(io.open(path, "r"))
                    local tokens = Read.Tokens(fh:read("*a"))
                    fh:close()
                    sources[#sources + 1] = { rel = rel, tokens = tokens, calls = Read.Calls(tokens) }
                end
            end
            p:close()
        end
        T.ok(#sources >= 25, "the source is there to read: " .. #sources)
    end
    for _, s in ipairs(sources) do fn(s.rel, s.tokens, s.calls) end
end

-- What answers a player says no with a reason that is itself a line; what these files
-- refuse is read by the bot's own log or as a code.
local INNER = { ["sv_bot.lua"] = true, ["sv_board_bot.lua"] = true, ["sv_botnav.lua"] = true, ["sv_botmap.lua"] = true, ["sv_scores.lua"] = true }
-- The console's: it stays English.
local CONSOLE = { ["sv_botmap.lua"] = true }

T.test("mode lang: the source hands no words of its own to the chat, a panel or a draw call", function()
    local SINKS = { SetText = 1, SetTitle = 1, AddColumn = 1, AddSheet = 1, SimpleText = 1, DrawText = 1, SetTooltip = 1, AddText = "all" }
    local past = {}
    eachSource(function(rel, tokens, calls)
        for _, c in ipairs(calls) do
            if c.last == "ChatPrint" and rel ~= "sh_text.lua" then past[#past + 1] = rel .. ":" .. c.line .. " ChatPrint: BMX.Tell says it" end
            local which = SINKS[c.last]
            for n, arg in ipairs(which and c.args or {}) do
                if which == "all" or n == which then
                    for _, s in ipairs(Read.Strings(tokens, arg[1], arg[2], translates)) do
                        if s.v:find("%a") then past[#past + 1] = rel .. ":" .. s.line .. " " .. c.name .. " \"" .. s.v .. "\"" end
                    end
                end
            end
            -- A line is one pattern: never put together from a name and some words.
            local n = TEXT[c.last]
            if n and c.args[n] and not CONSOLE[rel] then
                for i = c.args[n][1], c.args[n][2] do
                    if tokens[i].kind == "op" and tokens[i].v == ".." then past[#past + 1] = rel .. ":" .. c.line .. " " .. c.name .. ": joined with .." end
                end
            end
        end
        if not INNER[rel] then
            for i = 1, #tokens - 3 do
                if tokens[i].v == "return" and (tokens[i + 1].v == "nil" or tokens[i + 1].v == "false")
                    and tokens[i + 2].v == "," and tokens[i + 3].kind == "string" then
                    past[#past + 1] = rel .. ":" .. tokens[i].line .. " refuses with \"" .. tokens[i + 3].v .. "\""
                end
            end
        end
    end)
    none(past, "said in English whatever the player reads")
end)

--------------------------------------------------------------------------
-- The Chinese
--------------------------------------------------------------------------
-- The gamemode's own table, as its file gives it, and the two together as a player has them.
local function own()
    local got
    for _, root in ipairs(BMX_SUITE.roots) do
        local fn = loadfile(root .. "/lang/zh_cn.lua")
        if fn then
            setfenv(fn, { BMX = { AddLanguage = function(code, name, words) got = { code = code, name = name, words = words } end } })()
        end
    end
    return got
end
local function both() return tour(CODE).clients[1].env.BMX.Lang.Tables[CODE] end

-- Every English text the gamemode can say: what the tour asked for, what the source hands
-- over, and its settings rows, which the addon's Options pages show.
local function usedKeys()
    local used = {}
    for k in pairs(tour("xx").asked) do used[k] = "shown" end
    eachSource(function(rel, tokens, calls)
        for _, c in ipairs(calls) do
            local n = TEXT[c.last]
            local arg = n and not CONSOLE[rel] and c.args[n]
            if arg then
                for _, s in ipairs(Read.Strings(tokens, arg[1], arg[2], translates)) do
                    if s.v ~= "all" then used[s.v] = used[s.v] or (rel .. ":" .. s.line) end
                end
            end
        end
        if rel == "sh_settings.lua" then
            for i, tok in ipairs(tokens) do
                if (tok.v == "label" or tok.v == "help") and tokens[i + 1].v == "=" then used[tokens[i + 2].v] = "a setting" end
            end
            used["Bot riders"] = "its page"
        end
    end)
    return used
end

T.test("mode lang zh-CN: every line of the gamemode's is still a text of the gamemode's, and none is the addon's", function()
    local mine = own()
    T.eq(mine.code, CODE, "for the game's Chinese")
    local addon = {}
    local fn = assert(loadfile(gmod.ROOT .. "/lua/bmx/lang/zh_cn.lua"))
    setfenv(fn, { BMX = { AddLanguage = function(_, name, words) addon = words T.eq(mine.name, name, "by the same name") end } })()
    local used, stale, twice = usedKeys(), {}, {}
    for key in pairs(mine.words) do
        if not used[key] then stale[#stale + 1] = key end
        if addon[key] then twice[#twice + 1] = key end
    end
    none(stale, "translated, and nowhere in the gamemode (did its English change?)")
    none(twice, "in the addon's table already")
end)

T.test("mode lang zh-CN: every text the gamemode shows has a line, or is on the list of those kept in English", function()
    local zh, used = both(), usedKeys()
    local names = {}
    for _, def in pairs(tour(CODE).clients[1].env.BMX.Bikes) do names[def.printName] = true end
    local missing, idle = {}, {}
    for key, at in pairs(used) do
        local words = key:gsub("%%[%.%d]*[sdf]", ""):find("%a")
        -- A trick that has no line is one riders say in English; a vehicle's name is the addon's.
        if words and not zh[key] and not KEPT[key] and not key:find("^trick::") and not names[key] and key ~= "HORSE" and key ~= "Marked" then
            missing[#missing + 1] = key .. "   (" .. at .. ")"
        end
    end
    none(missing, "no Chinese for")
    for key in pairs(KEPT) do if zh[key] or not used[key] then idle[#idle + 1] = key end end
    none(idle, "kept in English, but gone or translated")
end)

T.test("mode lang zh-CN: placeholders, UTF-8, commands and the words on the boards are as the English has them", function()
    local Lang, bad = tour(CODE).clients[1].env.BMX.Lang, {}
    for key, text in pairs(own().words) do
        local function wrong(why) bad[#bad + 1] = why .. ": " .. key end
        if type(text) ~= "string" or text == "" or text == key then wrong("no translation")
        else
            local rest = text:gsub("[%z\1-\127]", ""):gsub("[\194-\223][\128-\191]", "")
                :gsub("[\225-\236\238\239][\128-\191][\128-\191]", ""):gsub("\224[\160-\191][\128-\191]", "")
                :gsub("\237[\128-\159][\128-\191]", ""):gsub("\240[\144-\191][\128-\191][\128-\191]", "")
            if rest ~= "" then wrong("not UTF-8") end
            if text:find("%c") or text:match("^%s*") ~= key:match("^%s*") or text:find("%s$") then wrong("a stray space or control character") end
            local a, b = Lang.Placeholders(key), Lang.Placeholders(text)
            if not a or not b or table.concat(a, ",") ~= table.concat(b, ",") then wrong("placeholders") end
            for spec in key:gmatch("%%%.%df") do if not text:find(spec, 1, true) then wrong("lost " .. spec) end end
            for _, pattern in ipairs({ "bmx_[%w_]+", "%f[%w/]/[%a%%]+", "%f[%u]START%f[%U]", "%f[%u]FINISH%f[%U]", "%f[%u]SKATE%f[%U]", "<%a+>", "BMX %- %a+", "%-%- " }) do
                for word in key:gmatch(pattern) do if not text:find(word, 1, true) then wrong("lost " .. word) end end
            end
        end
    end
    none(bad, "wrong lines")
end)

T.test("mode lang zh-CN: a Chinese player's game: in Chinese, with names, tricks and commands as they are", function()
    local t = tour(CODE)
    none(t.errors, "errors")
    local all = {}
    for _, s in ipairs(t.seen) do all[s.text] = true end
    local missing = {}
    for _, line in ipairs({
        "[BMX] Bob 开了一场 动作挑战。输入 /join 参加：20 秒后开始。", "[BMX SKATE] Bob 用的是滑板，做不了 Backflip：请换一个动作",
        "[BMX SKATE] 已取消：需要 2 名玩家", "Cat 必须完成 2x 甩尾", "[BMX SKATE] Cat 必须完成 2x Tailwhip", "S（出题）",
        "[BMX] 没有生成机器人：花式机器人不会骑这种车（滑板车）。请骑上自行车或踩上滑板，再输入 /skate bot",
        "[BMX Time Trial] 这次成绩作废：换了车。请回到起点。", "下一个：终点 FINISH   2 次失误", "0:03.33  2 次失误", "hill，环形赛道",
        "新纪录", "最快时间：hill", "Ann（你）", "Peter Griffin 来到了场地。", "[BMX] Peter Griffin 完成了 Wheelie！",
        "[BMX] 已清理你生成的 2 个物品：超过 120 秒没有人碰过。", "[BMX]   /attack  动作挑战：两分钟，每个动作都算分，总分最高者获胜。",
        "公路车", "所有车辆", "1,000 分", "3000.50 秒",
    }) do if not all[line] then missing[#missing + 1] = line end end
    none(missing, "not said")
    local cl = t.clients[1]
    T.eq(cl.env.BMX.Scores.Labels.combo, "Best combo", "the tables are still English")
    T.eq(cl.env.BMX.Settings.Get("bmx_trials").label, "Time trials", "and so are the rows")
    T.eq(cl.env.BMX.Scores.Filters()[1].name, "Every vehicle", "and the list")
end)

-- An estimate, on the safe side: a Chinese character is one em, a Latin letter Arial's.
local function width(spec, text)
    local latin = text:gsub("[\194-\244][\128-\191]+", "")
    local _, wide = text:gsub("[\225-\239][\128-\191][\128-\191]", "")
    return (H.TextSize(spec, latin)) + math.ceil(wide * spec.size * H.EM)
end

T.test("mode lang zh-CN: it fits the clock, the game panel, the sign and the window's tabs", function()
    local cl = tour(CODE).clients[1]
    local L, fonts, over = cl.env.BMX.L, cl.fonts, {}
    local function fits(text, font, room)
        local w = width(fonts[font] or font, text)
        if w > room then over[#over + 1] = text .. " is " .. w .. " px in " .. room end
    end
    for _, line in ipairs({ L("ride through START"), L("%s   %d faults", L("next: FINISH"), 12), L("%s   %d faults", L("next: START"), 12),
        L("%s   %d faults", L("next: gate %s of %d", "22", 22), 12), L("your best so far"), L("your best %s", "10:01.23"),
        L("last %s   best %s", "10:01.23", "10:01.23") }) do fits(line, "BMX.Small", 230) end
    for _, name in ipairs({ "Trick Attack", "Combo Mambo", "Time Trial" }) do fits(L(name), "BMX.Small", 270 - 24 - 80) end
    for _, msg in ipairs({ L("lobby: waiting for players"), L("%s must land the %s", "Somebody", "2x 双脱手"), L("%s is the last one standing", "Somebody"),
        L("nobody finished") }) do fits(msg, "BMX.Small", 270 - 24) end
    local tabs = 0
    for _, stat in ipairs(cl.env.BMX.Scores.Stats) do
        fits(cl.env.BMX.Scores.Title(stat), "BMX.Sign.Title", 700)
        tabs = tabs + width({ size = 13 }, cl.env.BMX.Scores.Title(stat)) + 30
    end
    T.ok(tabs < 800 - 226 - 20, "the tabs side by side: " .. tabs)
    fits(L("Fastest time: %s", ("m"):rep(16)), "BMX.Sign.Row", 700)
    fits(L("rolled into the park"), "BMXBotCardLine", 320 - 16 - 64 - 12)
    none(over, "too wide")
end)

--------------------------------------------------------------------------
-- Every frame
--------------------------------------------------------------------------
-- Everything on the screen at once, on a client: a game panel, a clock, a banner, a sign.
local function screen()
    local sv, world = F.server()
    local cl = F.client(world)
    local E = cl.env
    local me = sv:player("Ann")
    cl.localPlayer = me
    E.EyeVector = function() return E.Vector(1, 0, 0) end
    E.CreateMaterial = function() return {} end
    E.BMX.LocalBike = function() end
    E.cam.Start3D2D, E.cam.End3D2D = function() end, function() end
    local function send(name, ...)
        local items = {}
        for i, v in ipairs({ ... }) do items[i] = v end
        cl:deliver({ name = name, items = items })
    end
    local function s(v) return { kind = "String", value = v } end
    local function u(v, bits) return { kind = "UInt", bits = bits, value = v } end
    local function f(v) return { kind = "Float", value = v } end
    local function b(v) return { kind = "Bool", value = v } end
    local pos = {}
    for i = 1, 3 do
        pos[#pos + 1] = { kind = "Vector", value = E.Vector(500 * i, 0, 0) }
        pos[#pos + 1] = f(0) pos[#pos + 1] = f(96)
    end
    send("bmx_trial_course", s("hill"), b(false), b(false), u(3, 5), unpack(pos))
    send("bmx_trial_run", u(2, 2), u(1, 5), u(1, 8), f(12), f(10))        -- a lap done, not the best
    send("bmx_trial_run", u(1, 2), u(2, 5), u(2, 8), f(1), f(10))         -- and off again
    send("bmx_newbest", u(2, 3), f(1500))
    send("bmx_game", s(E.util.TableToJSON({ id = "skate", name = "Trick Attack", state = "running", left = 30, msg = "Ann must land the Backflip",
        parts = { "%s must land the %s", "Ann", { trick = "Backflip" } }, rows = { { name = "Ann", text = "SK (up)", parts = { "%s (up)", "SK" } } } })))
    local S = E.BMX.Scores
    S.caches[""] = { bike = "", course = "hill", at = E.CurTime(), stats = { time = { mine = 0, top = { { name = "Bob", v = 65.2 } } },
        combo = { mine = 5, top = { { name = "Ann", v = 5000, mine = true } } } } }
    local stat = "time"
    local sign = setmetatable({
        GetPos = function() return me:GetPos() end, DrawModel = function() end, GetStat = function() return stat end, GetBike = function() return "" end,
        OBBMins = function() return E.Vector(-24, -36, -2) end, OBBMaxs = function() return E.Vector(24, 36, 2) end,
        LocalToWorld = function(_, v) return v end, LocalToWorldAngles = function(_, v) return v end,
    }, { __index = E.scripted_ents.Get("bmx_leaderboard") })
    return cl, E, function()
        cl.texts = {}
        E.hook.Run("HUDPaint")
        for _, name in ipairs({ "time", "combo", "air" }) do stat = name sign:Draw() end
        return "|" .. table.concat(cl.texts, "|") .. "|"
    end
end

T.test("mode lang: a frame puts no words together: the clock, the panel, the banner and the sign keep theirs", function()
    local cl, E, frame = screen()
    speak(cl, CODE)
    local first = frame()
    for _, text in ipairs({ "下一个：计时门 1 / 1   2 次失误", "上次 0:12.00   最佳 0:10.00", "Ann 必须完成 后空翻", "SK（跟做）", "动作挑战", "新纪录",
        "最佳动作  1,500 分", "最快时间：hill", "5,000 分", "还没有人上榜" }) do T.ok(first:find("|" .. text .. "|", 1, true), "on the screen: " .. text .. " in " .. first) end
    local filled, real = 0, E.BMX.L
    E.BMX.L = function(text, ...) if select("#", ...) > 0 then filled = filled + 1 end return real(text, ...) end
    local wasLine, wasFormat = E.BMXMode.ReadLine, E.BMX.Trial.Format
    E.BMXMode.ReadLine = function(...) filled = filled + 1 return wasLine(...) end
    E.BMX.Trial.Format = function(...) filled = filled + 1 return wasFormat(...) end
    for _ = 1, 20 do T.eq(frame(), first, "the same frame") end
    T.eq(filled, 0, "and nothing made for it")
    T.eq(#cl.errors, 0, table.concat(cl.errors, " | "))
end)

T.test("mode lang: another language shows at once, in what is on the screen already", function()
    local cl, _, frame = screen()
    speak(cl, "en")
    local english = frame()
    for _, text in ipairs({ "next: gate 1 of 1   2 faults", "last 0:12.00   best 0:10.00", "Ann must land the Backflip", "SK (up)", "Trick Attack",
        "NEW BEST", "Best trick  1,500 pts", "Fastest time: hill", "5,000 pts", "nobody yet" }) do
        T.ok(english:find("|" .. text .. "|", 1, true), "in English: " .. text .. " in " .. english)
    end
    speak(cl, CODE)
    local chinese = frame()
    local left = chinese:gsub("Ann", ""):gsub("Bob", ""):gsub("SK", ""):gsub("hill", "")
    T.eq(left:match("%a[%a ]*"), nil, "all of it Chinese: " .. chinese)
    speak(cl, "en")
    T.eq(frame(), english, "and back")
    T.eq(#cl.errors, 0, table.concat(cl.errors, " | "))
end)

T.test("mode lang: a broken snapshot or translation is never an error in the panel", function()
    local cl, E, frame = screen()
    E.BMX.AddLanguage("bad", "Bad", { ["%s must land the %s"] = "%d %d %q", ["%s (up)"] = 7, ["%s rolled into the park."] = "nobody" })
    speak(cl, "bad")
    T.ok(frame():find("Ann must land the Backflip", 1, true), "the English")
    for _, g in ipairs({ { name = "X", state = "lobby" }, { state = "running", msg = "50% done", rows = { { name = "A" }, { name = "B", text = "100%", parts = "x" } } },
        { msg = "m", parts = {}, state = "lobby" }, { msg = "m", parts = { "%s and %s", "one" } } }) do
        cl:deliver({ name = "bmx_game", items = { { kind = "String", value = E.util.TableToJSON(g) } } })
        frame()
    end
    local said
    E.chat = { AddText = function(...) local out = {} for _, v in ipairs({ ... }) do if type(v) == "string" then out[#out + 1] = v end end said = table.concat(out) end }
    local panel = setmetatable({}, { __index = function() return function() end end })
    E.vgui = { Create = function() return panel end }
    cl:deliver({ name = "bmx_bot_joined", items = { { kind = "Entity", value = E.NULL }, { kind = "String", value = "Peter" } } })
    T.eq(said, "Peter rolled into the park.", "a line that lost the name")
    T.eq(#cl.errors, 0, table.concat(cl.errors, " | "))
end)

T.test("mode lang: a game of another addon's, with plain strings for its lines, still works", function()
    local sv = F.server()
    local G = sv.env.BMX.Games
    local a = sv:player("Ann")
    G.Register("horse", { name = "HORSE", min = 1, max = 2, methods = { Rows = function() return { { name = "Ann", text = "H" } } end } })
    local g = G.Start("horse", a)
    g:Say("100% ready, " .. a:Nick())
    T.eq(a._chat[#a._chat], "[BMX HORSE] 100% ready, Ann", "said as it stands")
    g:SetMsg("%s sets a trick", "Ann")
    T.eq(g:Snapshot().msg, "Ann sets a trick", "the English") T.eq(g:Snapshot().parts[1], "%s sets a trick", "and its parts")
    g.msg = "my own line"
    T.eq(g:Snapshot().msg, "my own line", "a message it set itself") T.eq(g:Snapshot().parts, nil, "goes without the last one's parts")
end)
