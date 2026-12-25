--[[--------------------------------------------------------------------------
    gamemodes/bmx/gamemode/lang/zh_cn.lua

    BMX (MODE) IN SIMPLIFIED CHINESE (gmod_language zh-CN). A DRAFT: no native rider has
    read it through yet. A better word for anything here is welcome.

    Only what the gamemode itself says. These lines are added to the addon's own table
    (its lua/bmx/lang/zh_cn.lua, which says how a language file works and has the list of
    words both use), so a line the addon has already is not given twice.

    LEFT IN ENGLISH: the chat commands and the console's (/join, bmx_course), START and
    FINISH, which is what the boards on the gates say, SKATE, and in chat the names of
    tricks, as they are on the leaderboard and in SKATE's rules.

    WORDS USED HERE, besides the addon's
        game           比赛          lobby          等候室
        time trial     计时赛        course         赛道
        gate           计时门        checkpoint     检查点
        fault          失误          leaderboard    排行榜
        trick bot      花式机器人    navmesh        导航网格
----------------------------------------------------------------------------]]

if not BMX.AddLanguage then return end      -- an addon before 1.5: English only

BMX.AddLanguage("zh-cn", "简体中文 (zh-CN)", {

-- The scores: window, sign, banner -------------------------------------------
["Best combo"] = "最佳连招",
["Best trick"] = "最佳动作",
["Longest grind"] = "最长滑杆",
["Longest manual"] = "最长 Manual",
["Biggest air"] = "最长滞空",
["Fastest time"] = "最快时间",
["Scores"] = "成绩",
["Fastest time: %s"] = "最快时间：%s",
["%s pts"] = "%s 分",
["%.2f s"] = "%.2f 秒",
["NEW BEST"] = "新纪录",
["BMX scores: %s"] = "BMX 成绩：%s",
["Every vehicle"] = "所有车辆",
["%s  (you)"] = "%s（你）",
["asking the server..."] = "正在向服务器查询...",
["nobody yet"] = "还没有人上榜",
["yours: %s"] = "你的成绩：%s",
["yours: nothing yet"] = "你的成绩：暂无",

-- The game panel ---------------------------------------------------------------
["Trick Attack"] = "动作挑战",
["Combo Mambo"] = "连招曼波",
["Time Trial"] = "计时赛",
["lobby: %s"] = "等候室：%s",
["lobby: waiting for players"] = "等候室：等待玩家加入",
["go!"] = "开始！",
["no score"] = "没有人得分",
["%s sets a trick"] = "%s 出题",
["%s must land the %s"] = "%s 必须完成 %s",
["%s is the last one standing"] = "%s 坚持到了最后",
["nobody is left"] = "没有人留下",
["%s (setting)"] = "%s（出题）",
["%s (up)"] = "%s（跟做）",
["%s, a loop"] = "%s，环形赛道",
["%s  %d fault"] = "%s  %d 次失误",
["%s  %d faults"] = "%s  %d 次失误",
["no time yet"] = "暂无成绩",
["nobody finished"] = "没有人完赛",

-- The time trial's clock ---------------------------------------------------------
["ride through START"] = "骑过起点 START",
["next: START"] = "下一个：起点 START",
["next: FINISH"] = "下一个：终点 FINISH",
["next: gate %s of %d"] = "下一个：计时门 %s / %d",
["%s   %d fault"] = "%s   %d 次失误",
["%s   %d faults"] = "%s   %d 次失误",
["your best so far"] = "你目前的最佳成绩",
["your best %s"] = "你的最佳 %s",
["last %s"] = "上次 %s",
["last %s   best %s"] = "上次 %s   最佳 %s",

-- The bot joining ------------------------------------------------------------------
["rolled into the park"] = "来到了场地",
["%s rolled into the park."] = "%s 来到了场地。",

-- Games: what chat says ------------------------------------------------------------
["%s joined (%d)"] = "%s 加入了（%d 人）",
["%s left"] = "%s 离开了",
["%s wins!"] = "%s 获胜！",
["game over"] = "比赛结束",
["%s won %s."] = "%s 赢得了 %s。",
["that game is over"] = "那场比赛已经结束",
["it has already started"] = "比赛已经开始了",
["you are already in it"] = "你已经在比赛中了",
["it is full"] = "人数已满",
["it is not in the lobby"] = "比赛不在等候阶段",
["needs %d players"] = "需要 %d 名玩家",
["%s has begun: %s."] = "%s 开始了：%s。",
["%s has begun. Type /join to get in."] = "%s 开始了。输入 /join 加入。",
["%s opened a game of %s. Type /join to play: it begins in %d seconds."] = "%s 开了一场 %s。输入 /join 参加：%d 秒后开始。",
["There is a lobby open for %s. Type /join to play: it begins in %d seconds."] = "%s 的等候室已开放。输入 /join 参加：%d 秒后开始。",
["a %s game is already on (/games)"] = "已有一场 %s 在进行（/games）",
["no such game: %s"] = "没有这种比赛：%s",
["lobby open. It begins in %d seconds, or when you type /%s again."] = "等候室已开放。%d 秒后开始，或者再次输入 /%s 立即开始。",
["no game to join: /games lists them"] = "没有可加入的比赛：输入 /games 查看列表",
["cancelled: %s"] = "已取消：%s",
["no trick bot on this server"] = "本服务器没有花式机器人",
["%s. Get on a bike or a skateboard and type /skate bot again"] = "%s。请骑上自行车或踩上滑板，再输入 /skate bot",
["no bot: %s"] = "没有生成机器人：%s",
["you may not seat a bot (needs the \"BMX - Bot\" privilege)"] = "你不能让机器人参赛（需要“BMX - Bot”权限）",
["the trick bot does not play this one: SKATE is its game (/skate bot)"] = "花式机器人不玩这个：它只玩 SKATE（/skate bot）",
["games are admin-only here (bmx_games_admin_only)"] = "这里只有管理员可以开始比赛（bmx_games_admin_only）",
["usage: bmx_game_start %s"] = "用法：bmx_game_start %s",
["you are not in a game"] = "你不在比赛中",
["no game is on. /games lists them (bmx_game_start %s)"] = "当前没有比赛。输入 /games 查看列表（bmx_game_start %s）",
["%s (%s): %s"] = "%s（%s）：%s",
["lobby"] = "等候中",
["running"] = "进行中",
["done"] = "已结束",
["Games. Type one to open a lobby:"] = "比赛列表。输入其中一个即可开放等候室：",
["  /%s  %s: %s"] = "  /%s  %s：%s",
["Only admins open one here; anyone may /join."] = "这里只有管理员可以开始比赛；任何人都可以输入 /join 加入。",
["On now: %s, %s"] = "正在进行：%s，%s",
["On now: %s, %s (/leave to drop out)"] = "正在进行：%s，%s（输入 /leave 退出）",
["On now: %s, %s (/join to get in)"] = "正在进行：%s，%s（输入 /join 加入）",
["%s %d seconds."] = "%s限时 %d 秒。",
["Biggest total wins."] = "总分最高者获胜。",
["two minutes, every trick counts, the biggest total wins."] = "两分钟，每个动作都算分，总分最高者获胜。",
["Best single combo wins."] = "单次连招最高者获胜。",
["one minute, only your single best combo counts."] = "一分钟，只算你最好的一次连招。",

-- SKATE ------------------------------------------------------------------------------
["one lands a trick, the rest match it or take a letter. /skate bot plays the trick bot."] =
    "一人做出动作，其他人要跟做，失败就得一个字母。输入 /skate bot 与花式机器人对战。",
["%s set the %s"] = "%s 出的题是 %s",
["%s landed it"] = "%s 完成了",
["%s bailed the set; it passes"] = "%s 出题时摔车，轮到下一位",
["%s ran out of time to set; it passes"] = "%s 出题超时，轮到下一位",
["%s bailed: %s"] = "%s 摔车了：%s",
["%s bailed: %s  -- OUT"] = "%s 摔车了：%s  -- 出局",
["%s ran out of time: %s"] = "%s 超时了：%s",
["%s ran out of time: %s  -- OUT"] = "%s 超时了：%s  -- 出局",
["%s is on a %s, which cannot do a %s: set another"] = "%s 用的是%s，做不了 %s：请换一个动作",
["%s is on a %s, which cannot do a %s: set another. %s, the next one counts, whatever you ride"] =
    "%s 用的是%s，做不了 %s：请换一个动作。%s，无论你骑什么，下一个动作都算数",

-- Time trials --------------------------------------------------------------------------
["ride the gates of a course against the clock, the fastest run wins. /trial <course> picks one."] =
    "在赛道上依次穿过计时门，与时间赛跑，最快的一次获胜。输入 /trial <course> 选择赛道。",
["time trials are off on this server (bmx_trials 1 turns them on)"] = "本服务器已关闭计时赛（bmx_trials 1 可开启）",
["no course on this map yet: an admin marks one out with bmx_course start"] = "这张地图还没有赛道：管理员可以用 bmx_course start 标出一条",
["no such course: %s. Here: %s"] = "没有这条赛道：%s。这里有：%s",
["no such course: %s"] = "没有这条赛道：%s",
["the course is %s"] = "赛道是 %s",
["ride the course as often as you like, the fastest run wins. %d minutes."] = "赛道想骑几次都行，最快的一次获胜。限时 %d 分钟。",
["%s leads with %s"] = "%s 以 %s 领先",
["that run is off: %s. Back to the start."] = "这次成绩作废：%s。请回到起点。",
["noclip"] = "使用了 noclip（穿墙）",
["a physgun"] = "使用了物理枪",
["auto ride"] = "使用了自动骑行",
["you died"] = "你死了",
["another vehicle"] = "换了车",
["a teleport"] = "发生了传送",

-- Marking a course out (bmx_course) ------------------------------------------------------
["not a course"] = "不是赛道",
["a course's name is 1 to %d letters, numbers, - or _"] = "赛道名称须为 1 到 %d 个字母、数字、- 或 _",
["no gates"] = "没有计时门",
["it needs at least %d gates"] = "至少需要 %d 个计时门",
["more than %d gates"] = "计时门超过 %d 个",
["gate %d is damaged"] = "第 %d 个计时门的数据已损坏",
["this map has %d courses already: delete one (bmx_course delete <name>)"] = "这张地图已有 %d 条赛道：请先删除一条（bmx_course delete <name>）",
["that is all the gates a course may have (%d)"] = "一条赛道的计时门已达上限（%d）",
["not here"] = "不能放在这里",
["start marked. Go on and mark each checkpoint (bmx_course check), then bmx_course finish or loop."] =
    "已标出起点。接着标出每个检查点（bmx_course check），最后用 bmx_course finish 或 loop 结束。",
["mark the start first: bmx_course start"] = "请先标出起点：bmx_course start",
["it has its finish. bmx_course save <name>, or undo"] = "已经有终点了。用 bmx_course save <name> 保存，或用 undo 撤销",
["finish marked. bmx_course save <name> keeps it."] = "已标出终点。用 bmx_course save <name> 保存。",
["checkpoint %d marked."] = "已标出检查点 %d。",
["a loop needs a start and at least one checkpoint"] = "环形赛道需要一个起点和至少一个检查点",
["it has its finish already: bmx_course undo takes it back"] = "已经有终点了：用 bmx_course undo 撤销",
["a loop: through the start again is a lap. bmx_course save <name> keeps it."] = "环形赛道：再次穿过起点为一圈。用 bmx_course save <name> 保存。",
["nothing marked"] = "还没有标出任何计时门",
["nothing marked: bmx_course start"] = "还没有标出任何计时门：bmx_course start",
["%d gate(s) left"] = "剩余 %d 个计时门",
["it has no end yet: bmx_course finish, or bmx_course loop"] = "还没有终点：bmx_course finish 或 bmx_course loop",
["saved %s (%d gates). /trial %s plays it."] = "已保存 %s（%d 个计时门）。输入 /trial %s 开始比赛。",
["saved %s (%d gates). Time trials are off here: bmx_trials 1 turns them on."] = "已保存 %s（%d 个计时门）。这里已关闭计时赛：bmx_trials 1 可开启。",
["%s is gone, with its times"] = "%s 及其成绩已删除",
["no courses on this map yet"] = "这张地图还没有赛道",
["%s: %d gates"] = "%s：%d 个计时门",
["%s: %d gates (played next)"] = "%s：%d 个计时门（下一场使用）",
["%s: %d gates, a loop"] = "%s：%d 个计时门，环形赛道",
["%s: %d gates, a loop (played next)"] = "%s：%d 个计时门，环形赛道（下一场使用）",
["you may not change courses (needs the \"BMX - Courses\" privilege)"] = "你不能更改赛道（需要“BMX - Courses”权限）",
["that one is done standing on the map, by a player"] = "这个操作必须由玩家在地图上完成",
["not while you are in a time trial (/leave)"] = "你正在计时赛中，不能这样做（/leave）",

-- The trick bot, auto ride, the sign, tidying up --------------------------------------------
["%s landed a %s!"] = "%s 完成了 %s！",
["%s is riding"] = "%s 开始骑行",
["tricks: %s"] = "动作：%s",
["no free player slot"] = "没有空余的玩家位置",
["bots need a multiplayer game: start one with 2 or more players"] = "机器人需要多人游戏：请以 2 名或更多玩家开始游戏",
["could not create a bot"] = "无法创建机器人",
["could not create the bike"] = "无法创建车辆",
["there is no such vehicle"] = "没有这种车辆",
["the trick bot cannot ride this one (%s)"] = "花式机器人不会骑这种车（%s）",
["the bot is already riding for you"] = "机器人已经在替你骑行",
["the auto rider cannot ride this one"] = "自动骑手不会骑这种车",
["not during a game"] = "比赛中不能使用",
["look at a leaderboard sign first"] = "请先看向一块排行榜",
["stat: all, %s"] = "项目：all, %s",
["no such vehicle: %s. The sign shows every vehicle."] = "没有这种车辆：%s。排行榜将显示所有车辆。",
["scores for %s cleared"] = "已清除 %s 的成绩",
["cleared %d thing you spawned: nobody touched it for %d seconds."] = "已清理你生成的 %d 个物品：超过 %d 秒没有人碰过。",
["cleared %d things you spawned: nobody touched them for %d seconds."] = "已清理你生成的 %d 个物品：超过 %d 秒没有人碰过。",

-- Its settings, in the addon's Options pages --------------------------------------------------
["Bot riders"] = "机器人骑手",
["Bot name"] = "机器人名称",
["What a bot rider spawned with bmx_bot_spawn is called."] = "用 bmx_bot_spawn 生成的机器人骑手的名字。",
["Bot player model"] = "机器人玩家模型",
["The player model bot riders wear. Empty uses the default. The server must have the model installed."] =
    "机器人骑手使用的玩家模型。留空则使用默认模型。服务器必须已安装该模型。",
["Bot picture"] = "机器人头像",
["A picture for bot riders on the scoreboard and on the card shown as one joins: an https link to a PNG or JPG, or a material path. Empty shows none."] =
    "机器人骑手在计分板和加入提示卡上显示的图片：PNG 或 JPG 的 https 链接，或材质路径。留空则不显示。",
["Bots use the navmesh"] = "机器人使用导航网格",
["Bot riders route round the park on the map's navmesh (bmx_nav_build makes one) and pick their ramps and runways from it. Off, they ride in straight lines."] =
    "机器人骑手按地图的导航网格在场地里规划路线（bmx_nav_build 可生成），并据此选择坡道和助跑路线。关闭后只走直线。",
["Only admins start games"] = "仅管理员可开始比赛",
["Only admins may start a game of SKATE or another BMX game. Off lets any player start one."] =
    "只有管理员可以开始 SKATE 或其他 BMX 比赛。关闭后任何玩家都可以开始。",
["Time trials"] = "计时赛",
["Players can race the clock through gates (/trial) on a course an admin has marked out with bmx_course. Off until you have one."] =
    "玩家可以在管理员用 bmx_course 标出的赛道上穿过计时门，与时间赛跑（/trial）。有赛道之前请保持关闭。",
["Time trial length (minutes)"] = "计时赛时长（分钟）",
["How long a time trial lasts. Everybody rides the course as often as they like in it, and the fastest run wins."] =
    "一场计时赛持续多久。期间每个人想骑几次都行，最快的一次获胜。",
["Show time trial gates"] = "显示计时门",
["The gates of the time trial you are in, drawn on the course. Off, they still count: you just do not see them."] =
    "在赛道上绘制你所在计时赛的计时门。关闭后仍然有效，只是看不见。",
["Clear untouched spawns after (s)"] = "清理闲置物品（秒）",
["Anything a player spawned (props, park pieces, bikes, rentals) is removed once nobody has ridden, held, used, moved or stood on it for this many seconds. Leaderboard signs, filmer cams and a park that was loaded stay. 0 never clears."] =
    "玩家生成的任何东西（道具、场地道具、自行车、租赁车）如果在这么多秒内没有人骑过、拿过、使用过、移动过或站上去过，就会被移除。排行榜、摄影机和载入的场地会保留。0 为从不清理。",
})
