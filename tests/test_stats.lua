-- Counting and reading stats, in a fake WoW API. Run from the repo root:
--   lua5.1 tests/test_stats.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()

local game = dofile("tests/support/game.lua")

local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)
C_Timer.RunPending() -- a second later: the login zone is read

local KEY = "Player-1-0000000A" -- the GUID in tests/support/game.lua
local function stat(id)
  return CountlessDB.chars[KEY].stats[id]
end

t.test("login creates the character and counts a login", function()
  local char = CountlessDB.chars[KEY]
  t.eq(char.name, "Prixzy Ashveil", "first name and surname")
  t.eq(char.realm, "Forever", "realm")
  t.eq(char.class, "MAGE", "class")
  t.eq(char.level, 10, "level")
  t.eq(stat("logins"), 1, "logins")
  t.eq(stat("reloads"), nil, "reloads")
  t.eq(stat("mostMoney"), 5000, "money owned at login is a record")
  t.eq(stat("moneyEarned"), nil, "money owned at login isn't earned")
  t.eq(stat("zones")["Elwynn Forest"], 1, "login zone: one visit")
  t.eq(stat("zoneChanges"), nil, "login isn't a zone change")
end)

t.test("a /reload counts a reload, not a login", function()
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  t.eq(stat("logins"), 1, "logins")
  t.eq(stat("reloads"), 1, "reloads")
  t.eq(stat("zoneChanges"), nil, "zone changes")
end)

t.test("money earned, spent, and the most owned", function()
  game.money = 7000
  wow.fire("PLAYER_MONEY")
  game.money = 6500
  wow.fire("PLAYER_MONEY")
  t.eq(stat("moneyEarned"), 2000, "earned")
  t.eq(stat("moneySpent"), 500, "spent")
  t.eq(stat("mostMoney"), 7000, "most owned")
end)

t.test("XP gained, across a level-up", function()
  game.xp = 400
  wow.fire("PLAYER_XP_UPDATE", "player")
  t.eq(stat("xp"), 300, "within a level")
  wow.fire("PLAYER_XP_UPDATE", "target") -- other units are ignored
  t.eq(stat("xp"), 300, "other unit")
  game.level, game.xp, game.xpMax = 11, 50, 1200
  wow.fire("PLAYER_LEVEL_UP", 11)
  wow.fire("PLAYER_XP_UPDATE", "player")
  t.eq(stat("xp"), 300 + 600 + 50, "rest of the old level plus the new")
  t.eq(stat("levelUps"), 1, "level-ups")
  t.eq(CountlessDB.chars[KEY].level, 11, "level saved")
  game.xp = 150
  wow.fire("PLAYER_XP_UPDATE", "player")
  t.eq(stat("xp"), 1050, "uses the new level's max")
end)

t.test("zone changes and zones visited", function()
  game.zone = "Westfall"
  wow.fire("ZONE_CHANGED_NEW_AREA")
  wow.fire("ZONE_CHANGED_NEW_AREA") -- same zone again: not a change
  game.zone = ""
  wow.fire("ZONE_CHANGED_NEW_AREA") -- no name yet: ignored
  game.zone = "Elwynn Forest"
  wow.fire("ZONE_CHANGED_NEW_AREA")
  t.eq(stat("zoneChanges"), 2, "changes")
  t.eq(stat("zones")["Westfall"], 1, "Westfall")
  t.eq(stat("zones")["Elwynn Forest"], 2, "Elwynn: the login and coming back")
  t.eq(ns.CountKeys(stat("zones")), 2, "zones visited")
end)

t.test("a loading screen into a new zone counts once", function()
  game.zone = "Stormwind City"
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  wow.fire("ZONE_CHANGED_NEW_AREA")
  t.eq(stat("zoneChanges"), 3, "changes")
end)

t.test("fights and time in combat", function()
  wow.clock = 2000
  wow.fire("PLAYER_REGEN_DISABLED")
  wow.clock = 2030
  wow.fire("PLAYER_REGEN_ENABLED")
  wow.fire("PLAYER_REGEN_ENABLED") -- without a start: nothing
  t.eq(stat("fights"), 1, "fights")
  t.eq(stat("combatTime"), 30, "time")
  t.eq(stat("longestFight"), 30, "longest")
  wow.fire("PLAYER_REGEN_DISABLED")
  wow.clock = 2040
  wow.fire("PLAYER_REGEN_ENABLED")
  t.eq(stat("longestFight"), 30, "shorter fight: record kept")
end)

t.test("deaths and quests", function()
  game.dead = true
  wow.fire("PLAYER_DEAD")
  wow.fire("QUEST_ACCEPTED", 123)
  wow.fire("QUEST_ACCEPTED", 124)
  wow.fire("QUEST_TURNED_IN", 123, 500, 100)
  t.eq(stat("deaths"), 1, "deaths")
  t.eq(stat("questsAccepted"), 2, "accepted")
  t.eq(stat("questsCompleted"), 1, "completed")
end)

t.test("a death counts once: not again when the game resends it at login", function()
  -- Logging in still dead (as an unreleased corpse): the game sends PLAYER_DEAD again (in game,
  -- check 28). A /reload as a corpse or a ghost doesn't. PLAYER_LOGIN stands for a new login.
  wow.fire("PLAYER_LOGIN")
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  wow.fire("PLAYER_DEAD")
  wow.fire("PLAYER_ALIVE") -- released: a ghost, still dead
  t.eq(stat("deaths"), 1, "still one death")
  game.dead = false
  wow.fire("PLAYER_UNGHOST")
  game.dead = true
  wow.fire("PLAYER_DEAD")
  t.eq(stat("deaths"), 2, "the next death counts")
  game.dead = false
  wow.fire("PLAYER_ALIVE") -- resurrected by a spell
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  game.dead = true
  wow.fire("PLAYER_DEAD")
  t.eq(stat("deaths"), 3, "and the one after")
  -- Resurrected before releasing, with no event saying so, then dead again (in combat or not).
  game.dead = false
  game.dead = true
  wow.fire("PLAYER_DEAD")
  t.eq(stat("deaths"), 4, "a death right after a resurrection still counts")
  -- A /reload as that corpse: nothing is sent again, and the next death counts.
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  t.eq(stat("deaths"), 4, "the reload adds nothing")
  -- A login while alive after a death that was saved: the first PLAYER_DEAD is a new one.
  CountlessCharDB.dead = true
  game.dead = false
  wow.fire("PLAYER_LOGIN")
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  game.dead = true
  wow.fire("PLAYER_DEAD")
  t.eq(stat("deaths"), 5, "alive at login: not a resent death")
  game.dead = false
  wow.fire("PLAYER_ALIVE")
  CountlessDB.chars[KEY].stats.deaths = 1 -- as before, for the tests below
end)

t.test("instances: entering counts, a reload inside doesn't", function()
  game.inInstance, game.instanceName, game.instanceID = true, "The Deadmines", 36
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  t.eq(stat("instancesEntered"), 1, "entered once")
  game.inInstance = false
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  t.eq(CountlessCharDB.instanceID, nil, "outside")
  game.inInstance = true
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  t.eq(stat("instancesEntered"), 2, "entered again")
  t.eq(stat("instances")["The Deadmines"], 2, "per instance")
  game.inInstance = false
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
end)

t.test("a corpse run back into an instance is counted on its own", function()
  local entered = stat("instancesEntered")
  game.inInstance, game.instanceName, game.instanceID = true, "The Deadmines", 36
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  game.dead = true
  wow.fire("PLAYER_DEAD")
  game.inInstance = false -- released: the graveyard is outside
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  t.eq(CountlessCharDB.leftDeadFrom, 36, "left dead")
  wow.fire("PLAYER_ENTERING_WORLD", false, true) -- a /reload at the graveyard changes nothing
  t.eq(CountlessCharDB.leftDeadFrom, 36, "kept over a reload")
  game.inInstance = true -- ran back in as a ghost
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  t.eq(stat("instancesEntered"), entered + 1, "not a new entry")
  t.eq(stat("instances")["The Deadmines"], 3, "nor in the per-instance list")
  t.eq(stat("corpseRuns"), 1, "a corpse run")
  game.dead = false
  wow.fire("PLAYER_UNGHOST")

  -- Died, released, resurrected by the spirit healer, then walked back in: also a corpse run.
  game.dead = true
  wow.fire("PLAYER_DEAD")
  game.inInstance = false
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  game.dead = false
  wow.fire("PLAYER_UNGHOST")
  game.inInstance = true
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  t.eq(stat("corpseRuns"), 2, "back in after the spirit healer")

  -- Died, released, then a hearthstone (a loading screen outside, alive): next time is new.
  game.dead = true
  wow.fire("PLAYER_DEAD")
  game.inInstance = false
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  game.dead = false
  wow.fire("PLAYER_UNGHOST")
  wow.fire("PLAYER_ENTERING_WORLD", false, false) -- hearthed
  t.eq(CountlessCharDB.leftDeadFrom, nil, "forgotten")
  game.inInstance = true
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  t.eq(stat("instancesEntered"), entered + 2, "a new entry")
  t.eq(stat("corpseRuns"), 2, "not a corpse run")
  game.inInstance = false
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  ns.char.stats.deaths = 1 -- later tests expect one death
  ns.char.stats.deathZones, ns.char.stats.instanceDeaths = nil, nil
end)

t.test("rare events: one count each", function()
  local events = {
    PLAYER_EQUIPMENT_CHANGED = "gearChanges",
    LEARNED_SPELL_IN_SKILL_LINE = "spellsLearned",
    BARBER_SHOP_OPEN = "barberVisits",
    HEARTHSTONE_BOUND = "hearthBinds",
    SCREENSHOT_SUCCEEDED = "screenshots",
    PLAYER_CAMPING = "timesCamped",
    LOOT_OPENED = "lootWindows",
    CHAT_MSG_OPENING = "containersOpened",
    CHAT_MSG_CURRENCY = "currencyRewards",
    LFG_PROPOSAL_SUCCEEDED = "dungeonFinderGroups",
    LFG_COMPLETION_REWARD = "dungeonFinderDone",
    READY_CHECK = "readyChecks",
    GROUP_JOINED = "groupsJoined",
    PARTY_INVITE_REQUEST = "partyInvites",
    TRADE_SHOW = "trades",
    RESURRECT_REQUEST = "resurrectOffers",
  }
  for event, id in pairs(events) do
    wow.fire(event)
    t.eq(stat(id), 1, id)
  end
end)

t.test("loading screens: not logins or reloads", function()
  local before = stat("loadingScreens") or 0
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  t.eq(stat("loadingScreens"), before + 1, "loading screen")
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  t.eq(stat("loadingScreens"), before + 1, "a reload isn't one")
end)

t.test("whispers, from players and Battle.net friends", function()
  wow.fire("CHAT_MSG_WHISPER", "hi", "Someone")
  wow.fire("CHAT_MSG_BN_WHISPER", "hi", "Friend")
  t.eq(stat("whispersReceived"), 2, "both")
end)

t.test("whispers sent, to players and Battle.net friends", function()
  wow.fire("CHAT_MSG_WHISPER_INFORM", "hi", "Someone")
  wow.fire("CHAT_MSG_BN_WHISPER_INFORM", "hi", "Friend")
  t.eq(stat("whispersSent"), 2, "both")
end)

t.test("trades completed and cancelled, in either message order", function()
  _G.ERR_TRADE_COMPLETE = "Trade complete."
  local opened = stat("trades")
  -- Completed, message before the window closes; TRADE_CLOSED fires twice.
  wow.fire("TRADE_SHOW")
  wow.fire("UI_INFO_MESSAGE", 1, "Trade complete.")
  wow.fire("TRADE_CLOSED")
  wow.fire("TRADE_CLOSED")
  C_Timer.RunPending()
  -- Completed, message after the window closes.
  wow.fire("TRADE_SHOW")
  wow.fire("TRADE_CLOSED")
  wow.fire("UI_INFO_MESSAGE", 1, "Trade complete.")
  C_Timer.RunPending()
  -- Cancelled: closed twice, another info message, no "Trade complete."
  wow.fire("TRADE_SHOW")
  wow.fire("UI_INFO_MESSAGE", 1, "Something else")
  wow.fire("TRADE_CLOSED")
  wow.fire("TRADE_CLOSED")
  C_Timer.RunPending()
  -- A stray message with no trade open counts nothing.
  wow.fire("UI_INFO_MESSAGE", 1, "Trade complete.")
  _G.ERR_TRADE_COMPLETE = nil
  t.eq(stat("trades"), opened + 3, "opened")
  t.eq(stat("tradesCompleted"), 2, "completed")
  t.eq(stat("tradesCancelled"), 1, "cancelled")
end)

t.test("items destroyed: one per delete, not per dialog", function()
  wow.fire("DELETE_ITEM_CONFIRM", "Linen Cloth", 1, 0, 0) -- dialog opened, then cancelled
  wow.callHooks("DeleteCursorItem")
  t.eq(stat("itemsDestroyed"), 1, "only the delete")
end)

t.test("guild messages sent: own only, secret senders skipped", function()
  local function guild(guid)
    wow.fire("CHAT_MSG_GUILD", "hi", "Name", "", "", "", "", 0, 0, "", 0, 1, guid)
  end
  guild(UnitGUID("player"))
  guild("Player-1-0000000B")
  guild(nil)
  local own = UnitGUID("player")
  _G.issecretvalue = function(v) return v == own end -- the player's GUID, but secret
  guild(own)
  _G.issecretvalue = nil
  t.eq(stat("guildMessagesSent"), 1, "only the player's own")
end)

t.test("mounts summoned: once per mount, not flight paths", function()
  game.mounted = true
  wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
  wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED") -- still mounted
  game.mounted = false
  wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
  game.mounted, game.onTaxi = true, true
  wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
  game.mounted, game.onTaxi = false, false
  wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
  t.eq(stat("mountsSummoned"), 1, "one mount")
  game.mounted = true
  wow.fire("PLAYER_ENTERING_WORLD", false, true) -- a /reload while mounted
  wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
  t.eq(stat("mountsSummoned"), 1, "already mounted after the reload")
  game.mounted = false
  wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
end)

t.test("jumps: only presses from the ground", function()
  wow.callHooks("JumpOrAscendStart")
  wow.callHooks("JumpOrAscendStart")
  t.eq(stat("jumps"), 2, "two ground jumps")
  for _, state in ipairs({ "falling", "swimming", "flying", "onTaxi", "inVehicle" }) do
    game[state] = true
    wow.callHooks("JumpOrAscendStart")
    game[state] = false
    t.eq(stat("jumps"), 2, state .. " isn't counted")
  end
  wow.callHooks("JumpOrAscendStart")
  t.eq(stat("jumps"), 3, "a ground jump after them")
  t.eq(CountlessDB.chars[KEY].since.jumps ~= nil, true, "since is set on first login")
end)

t.test("boss fights won and lost", function()
  wow.fire("ENCOUNTER_END", 1, "Boss", 1, 5, 1)
  wow.fire("ENCOUNTER_END", 1, "Boss", 1, 5, 0)
  wow.fire("ENCOUNTER_END", 1, "Boss", 1, 5, 0)
  t.eq(stat("bossFights"), 3, "fights")
  t.eq(stat("bossWins"), 1, "won")
  t.eq(stat("bossWipes"), 2, "lost")
end)

t.test("crowd control on the player only", function()
  wow.fire("LOSS_OF_CONTROL_ADDED", "player", 1)
  wow.fire("LOSS_OF_CONTROL_ADDED", "target", 1)
  t.eq(stat("lossOfControl"), 1, "player")
end)

t.test("loot rolls by type", function()
  wow.callHooks("RollOnLoot", 7, 1)
  wow.callHooks("RollOnLoot", 8, 2)
  wow.callHooks("RollOnLoot", 9, 2)
  wow.callHooks("RollOnLoot", 10, 3)
  wow.callHooks("RollOnLoot", 11, 0)
  wow.callHooks("RollOnLoot", 12, 99) -- unknown type: ignored
  t.eq(stat("rollsNeed"), 1, "need")
  t.eq(stat("rollsGreed"), 2, "greed")
  t.eq(stat("rollsDisenchant"), 1, "disenchant")
  t.eq(stat("rollsPass"), 1, "pass")
end)

t.test("deaths: where, and spirit releases", function()
  local deaths = stat("deaths")
  game.zone = "Duskwood"
  wow.fire("PLAYER_ALIVE") -- alive again after the earlier test's death
  game.ghost, game.dead = true, true
  wow.fire("PLAYER_ALIVE") -- a ghost without a death seen: nothing
  wow.fire("PLAYER_DEAD")
  wow.fire("PLAYER_ALIVE") -- released
  wow.fire("PLAYER_ALIVE") -- again: counted once
  wow.fire("PLAYER_ENTERING_WORLD", false, true) -- a /reload as a ghost sends no PLAYER_DEAD
  game.ghost, game.dead = false, false
  wow.fire("PLAYER_UNGHOST") -- back at the corpse
  game.inInstance, game.instanceID = true, 36
  game.dead = true
  wow.fire("PLAYER_DEAD")
  game.dead = false
  wow.fire("PLAYER_ALIVE") -- resurrected before releasing
  game.inInstance, game.instanceID = false, 0
  t.eq(stat("deaths"), deaths + 2, "deaths")
  t.eq(stat("deathZones")["Duskwood"], 2, "per zone")
  t.eq(stat("instanceDeaths"), 1, "in instances")
  t.eq(stat("spiritReleases"), 1, "releases")
  game.zone = "Elwynn Forest"
  ns.char.stats.deaths = deaths -- later tests expect one death
end)

t.test("session time: reloads don't split a session", function()
  -- Logged in at clock 1000 (see the top). Reload at 1600, log out at 1900.
  wow.clock = 1600
  wow.fire("PLAYER_LOGOUT")
  t.eq(stat("sessionTime"), 600, "time after the reload")
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  wow.clock = 1900
  wow.fire("PLAYER_LOGOUT")
  t.eq(stat("sessionTime"), 900, "not counted twice")
  t.eq(stat("longestSession"), 900, "longest")
  -- Next login: a new session.
  wow.clock = 5000
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  wow.clock = 5100
  wow.fire("PLAYER_LOGOUT")
  t.eq(stat("sessionTime"), 1000, "added")
  t.eq(stat("longestSession"), 900, "record kept")
end)

t.test("when you play: seconds per day, hour and weekday, split at the hour", function()
  local function get(id, name)
    return (stat(id) or {})[name] or 0
  end
  -- The test clock is seconds since 1970-01-01 00:00 in the machine's time zone.
  local start = os.time({ year = 1970, month = 1, day = 1, hour = 2, min = 46, sec = 40 })
  local before = { get("playHours", "02:00"), get("playHours", "03:00"), get("playDays", "1970-01-01"),
    get("playWeekdays", "Thursday") }
  wow.clock = start
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  local entry = CountlessDB.chars[KEY].history["1970-01-01"]
  t.eq(entry ~= nil, true, "login history: today's entry")
  wow.fire("TIME_PLAYED_MSG", 50000, 1000)
  wow.clock = start + 1000 -- 03:03:20
  wow.fire("PLAYER_LOGOUT")
  t.eq(get("playHours", "02:00") - before[1], 800, "until the hour")
  t.eq(get("playHours", "03:00") - before[2], 200, "after it")
  t.eq(get("playDays", "1970-01-01") - before[3], 1000, "the day")
  t.eq(get("playWeekdays", "Thursday") - before[4], 1000, "1970-01-01 was a Thursday")
end)

t.test("login history: one entry per day, with /played at that login", function()
  local history = CountlessDB.chars[KEY].history
  local entry = history["1970-01-01"]
  t.eq(type(entry.own), "number", "own time logged in")
  t.eq(entry.level, 10, "level at the day's first login (the test's first login)")
  t.eq(type(entry.played), "number", "/played filled in when it arrived")
  t.eq(entry.played <= 50000, true, "as it was at that login, not later")
  local first = entry.time
  wow.clock = wow.clock + 60
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  t.eq(history["1970-01-01"].time, first, "a second login that day keeps the first")
  local n = 0
  for _ in pairs(history) do
    n = n + 1
  end
  t.eq(n >= 1, true, "entries per day")
end)

t.test("all characters: sums, records with their holder, merged keyed counts", function()
  CountlessDB.chars["Alt-Forever"] = {
    name = "Alt",
    realm = "Forever",
    stats = { deaths = 4, mostMoney = 99999, zones = { Westfall = 2, Duskwood = 1 } },
  }
  t.eq(ns.GetStat(nil, "deaths"), 5, "summed")
  local most, holder = ns.GetStat(nil, "mostMoney")
  t.eq(most, 99999, "record")
  t.eq(holder, "Alt", "record holder")
  local zones = ns.GetStat(nil, "zones")
  t.eq(zones.Westfall, 3, "merged")
  t.eq(ns.CountKeys(zones), 4, "all zones")
  t.eq(ns.GetStat(KEY, "deaths"), 1, "one character")
  t.eq(ns.GetStat("Alt-Forever", "logins"), nil, "never counted")
  t.eq(ns.GetStat(nil, "levelUps"), 10, "only one character has a level: 11 - 1")
end)

t.test("lifetime level-ups from the level, for every character", function()
  local v, _, fromGame = ns.GetStat(KEY, "levelUps")
  t.eq(v, 10, "level 11: 10 level-ups")
  t.eq(fromGame, true, "shown like a game value")
  t.eq((ns.GetOwnStat(KEY, "levelUps")), 1, "Countless's own count stays")
  -- An alt saved by an older version, with a level but no lifetime value yet: filled at login.
  CountlessDB.chars["Old-Forever"] = { name = "Old", level = 25, stats = { levelUps = 2 } }
  CountlessDB.chars["Bad-Forever"] = { name = "Bad", level = "x", stats = {} }
  ns.InitCharacter()
  t.eq((ns.GetStat("Old-Forever", "levelUps")), 24, "alt: 25 - 1")
  t.eq(ns.GetStat("Bad-Forever", "levelUps"), nil, "no usable level: no value")
  t.eq((ns.GetStat(nil, "levelUps")), 10 + 24, "all characters")
  game.level = 12
  wow.fire("PLAYER_LEVEL_UP", 12)
  t.eq((ns.GetStat(KEY, "levelUps")), 11, "goes up with a level-up")
  CountlessDB.chars["Old-Forever"], CountlessDB.chars["Bad-Forever"] = nil, nil
end)

t.test("removing a character", function()
  t.eq(ns.RemoveCharacter(KEY), false, "not the logged-in one")
  t.eq(ns.RemoveCharacter("Nobody-Forever"), false, "unknown")
  t.eq(ns.RemoveCharacter("Alt-Forever"), true, "removed")
  t.eq(CountlessDB.chars["Alt-Forever"], nil, "gone")
  t.eq(ns.GetStat(nil, "deaths"), 1, "totals without it")
end)

t.test("secret values are skipped, not errors", function()
  local before = { stat("moneyEarned"), stat("moneySpent"), stat("xp"), stat("zoneChanges") }
  _G.issecretvalue = function()
    return true
  end
  game.money, game.xp, game.zone = 1, 999, "Duskwood"
  wow.fire("PLAYER_MONEY")
  wow.fire("PLAYER_XP_UPDATE", "player")
  wow.fire("ZONE_CHANGED_NEW_AREA")
  _G.issecretvalue = nil
  t.eq(stat("moneyEarned"), before[1], "earned")
  t.eq(stat("moneySpent"), before[2], "spent")
  t.eq(stat("xp"), before[3], "xp")
  t.eq(stat("zoneChanges"), before[4], "zone changes")
  t.eq(ns.IsReadable(5), true, "readable again")
  t.eq(ns.IsReadable(nil), false, "nil")
end)

t.test("every metric gets a start date at the first login", function()
  local since = CountlessDB.chars[KEY].since
  for _, m in ipairs(ns.METRICS) do
    t.eq(since[m.id], 1000, m.id)
  end
  t.eq(ns.GetSince(KEY, "deaths"), 1000, "one character")
end)

t.test("a metric added later starts at the next login; old dates stay", function()
  table.insert(ns.METRICS, { id = "needRollsWon", kind = "sum", format = "number" })
  wow.clock = 90000
  ns.InitCharacter()
  local since = CountlessDB.chars[KEY].since
  t.eq(since.needRollsWon, 90000, "new metric")
  t.eq(since.deaths, 1000, "old metric")
  table.remove(ns.METRICS)
end)

t.test("coverage: the share of /played time a stat has been counted for", function()
  local char = CountlessDB.chars[KEY]
  t.eq(char.sinceTime.deaths, 0, "counted from the first login")
  local savedOwn, savedGame = char.stats.sessionTime, char.game
  char.stats.sessionTime = 3600
  char.game = { sessionTime = 7200 }
  t.eq(ns.GetCoverage(KEY, "deaths"), 0.5, "an hour of two")
  table.insert(ns.METRICS, { id = "newStat", kind = "sum", format = "number" })
  ns.InitCharacter()
  t.eq(char.sinceTime.newStat, 3600, "a stat added later starts at the time counted so far")
  t.eq(ns.GetCoverage(KEY, "newStat"), 0, "nothing yet")
  char.stats.sessionTime = 5400
  t.eq(ns.GetCoverage(KEY, "newStat"), 0.25, "half an hour of two")
  table.remove(ns.METRICS)
  char.since.newStat, char.sinceTime.newStat = nil, nil
  -- Saved before sinceTime existed: from the start if it started with time logged in.
  char.sinceTime.deaths = nil
  local late = char.since.questsAccepted
  char.sinceTime.questsAccepted, char.since.questsAccepted = nil, char.since.sessionTime + 60
  ns.InitCharacter()
  t.eq(char.sinceTime.deaths, 0, "old stat: from the start")
  t.eq(char.sinceTime.questsAccepted, nil, "added later, before sinceTime: unknown")
  t.eq(ns.GetCoverage(KEY, "questsAccepted"), nil, "no coverage")
  char.since.questsAccepted, char.sinceTime.questsAccepted = late, 0
  char.game = nil
  t.eq(ns.GetCoverage(KEY, "deaths"), nil, "no /played yet")
  CountlessDB.chars["Alt-Forever"] = {
    name = "Alt", stats = { sessionTime = 100 }, game = { sessionTime = 1000 }, sinceTime = { deaths = 0 },
  }
  char.game = { sessionTime = 7000 }
  char.stats.sessionTime = 900
  t.eq(ns.GetCoverage(nil, "deaths"), 0.125, "all characters: (900 + 100) of (7000 + 1000)")
  CountlessDB.chars["Alt-Forever"] = nil
  char.stats.sessionTime, char.game = savedOwn, savedGame
  t.eq(ns.FormatCoverage(0.5), "50%", "percent")
  t.eq(ns.FormatCoverage(0.001), "<1%", "a little")
  t.eq(ns.FormatCoverage(0), "0%", "none")
  t.eq(ns.FormatCoverage(1), "100%", "all")
end)

t.test("start dates over all characters: earliest and latest", function()
  CountlessDB.chars["Alt-Forever"] = { name = "Alt", stats = {}, since = { deaths = 500 } }
  CountlessDB.chars["Old-Forever"] = { name = "Old", stats = {} } -- from before start dates
  local earliest, latest = ns.GetSince(nil, "deaths")
  t.eq(earliest, 500, "earliest")
  t.eq(latest, 1000, "latest")
  t.eq(ns.GetSince(nil, "unknownMetric"), nil, "never started")
  t.eq(ns.GetSince("Old-Forever", "deaths"), nil, "character without dates")
  CountlessDB.chars["Alt-Forever"], CountlessDB.chars["Old-Forever"] = nil, nil
end)

t.test("characters are saved by GUID, so namesakes don't share stats", function()
  t.eq(CountlessDB.chars[KEY].guid, KEY, "GUID saved")
  t.eq(CountlessDB.chars["Prixzy-Forever"], nil, "no name key")
  game.guid = "Player-2-0000000B" -- same name and realm name, another character
  ns.InitCharacter()
  t.eq(ns.charKey, "Player-2-0000000B", "own key")
  t.eq(ns.char.stats.logins, nil, "own stats")
  t.eq(CountlessDB.chars[KEY].stats.logins ~= nil, true, "the other's stats untouched")
  CountlessDB.chars["Player-2-0000000B"] = nil
  game.guid = KEY
  ns.InitCharacter()
end)

t.test("an entry saved by name goes to the first namesake to log in", function()
  local mine = CountlessDB.chars[KEY]
  CountlessDB.chars[KEY] = nil
  CountlessDB.chars["Prixzy-Forever"] = mine
  mine.guid = nil
  ns.InitCharacter()
  t.eq(CountlessDB.chars[KEY], mine, "moved to the GUID")
  t.eq(CountlessDB.chars["Prixzy-Forever"], nil, "old key gone")
  t.eq(mine.guid, KEY, "GUID saved")
  game.guid = "Player-2-0000000B"
  ns.InitCharacter()
  t.eq(ns.char ~= mine, true, "the second namesake starts its own entry")
  t.eq(ns.char.stats.logins, nil, "with no stats")
  CountlessDB.chars["Player-2-0000000B"] = nil
  game.guid = KEY
  ns.InitCharacter()
  t.eq(ns.char, mine, "back")
end)

t.test("without a GUID, the name key is used", function()
  game.guid = nil
  ns.InitCharacter()
  t.eq(ns.charKey, "Prixzy Ashveil-Forever", "full name key")
  t.eq(ns.char.guid, nil, "no GUID")
  CountlessDB.chars["Prixzy Ashveil-Forever"] = nil
  game.guid = KEY
  ns.InitCharacter()
end)

t.test("a deleted character's stats don't go to a new one with the same name", function()
  game.guid = "Player-1-0000000C" -- same first name, surname and realm, new character
  ns.InitCharacter()
  t.eq(ns.char.name, "Prixzy Ashveil", "same name")
  t.eq(ns.char.stats.logins, nil, "own stats")
  CountlessDB.chars["Player-1-0000000C"] = nil
  game.guid = KEY
  ns.InitCharacter()
end)

t.test("names without a surname, or with a surname that is also the realm's name", function()
  game.surname = nil
  ns.InitCharacter()
  t.eq(ns.char.name, "Prixzy", "no surname")
  game.surname = "Forever"
  ns.InitCharacter()
  t.eq(ns.char.name, "Prixzy Forever", "surname same as the realm (Plutonius Forever in game)")
  game.surname = "Ashveil"
  ns.InitCharacter()
  t.eq(ns.char.name, "Prixzy Ashveil", "back")
end)

t.test("the ruleset is saved at login, named like the game's ruleset screen", function()
  t.eq(ns.char.ruleset, "Normal", "no PvP or RP rule (seen in game)")
  local cases = {
    { pvp = true, rp = false, want = "PvP" },
    { pvp = false, rp = true, want = "Roleplay" },
    { pvp = true, rp = true, want = "Roleplay PvP" },
  }
  for _, c in ipairs(cases) do
    game.pvp, game.rp = c.pvp, c.rp
    t.eq(ns.Ruleset(), c.want, c.want)
  end
  game.pvp, game.rp = false, false
  local rules = C_GameRules
  C_GameRules = nil
  t.eq(ns.Ruleset(), nil, "no game rules API: unknown")
  ns.InitCharacter()
  t.eq(ns.char.ruleset, "Normal", "an unknown ruleset keeps the saved one")
  C_GameRules = rules
end)

t.test("a character's existing stats survive a new login", function()
  local logins = stat("logins")
  ns.InitCharacter()
  t.eq(stat("logins"), logins, "kept")
end)

t.test("a stale zone text right after login isn't a visit or a zone change", function()
  local zones, changes = stat("zones"), stat("zoneChanges")
  C_Timer.pending = {}
  local fresh = dofile("../wow-addon-kit/testing/wowstub.lua") -- a new login has fresh Lua state
  local again = fresh.loadAddon("Countless")
  fresh.fire("PLAYER_LOGIN")
  game.zone, game.inInstance = "Dun Morogh", false
  fresh.fire("PLAYER_ENTERING_WORLD", true, false)
  fresh.fire("ZONE_CHANGED_NEW_AREA")
  local dun, iron = zones["Dun Morogh"], zones["Ironforge"] or 0
  game.zone = "Ironforge" -- the real one, a moment later
  C_Timer.RunPending()
  t.eq(again.char.stats.zones["Dun Morogh"], dun, "never there")
  t.eq(zones["Ironforge"], iron + 1, "the login zone, new: one visit")
  t.eq(stat("zoneChanges"), changes, "no change of zone")
end)

t.test("an event the game no longer has doesn't stop the others", function()
  C_Timer.pending = {}
  local fresh = dofile("../wow-addon-kit/testing/wowstub.lua")
  local create = CreateFrame
  function CreateFrame(...)
    local f = create(...)
    local register = f.RegisterEvent
    rawset(f, "RegisterEvent", function(self, event)
      if event == "BARBER_SHOP_OPEN" then
        error("unknown event")
      end
      register(self, event)
    end)
    return f
  end
  fresh.loadAddon("Countless")
  CreateFrame = create
  fresh.fire("PLAYER_LOGIN")
  local before = stat("readyChecks")
  fresh.fire("READY_CHECK")
  t.eq(stat("readyChecks"), before + 1, "still counted")
end)

t.test("a spirit release counts when the game says ghost a moment later", function()
  local before = stat("spiritReleases") or 0
  game.dead, game.ghost = true, false
  wow.fire("PLAYER_DEAD")
  wow.fire("PLAYER_ALIVE")
  game.ghost = true
  C_Timer.RunPending()
  t.eq(stat("spiritReleases"), before + 1, "released")
  game.dead, game.ghost = false, false
  wow.fire("PLAYER_UNGHOST")
end)

t.test("a loot roll cancelled at the bind dialog counts only the final choice", function()
  local need, greed = stat("rollsNeed") or 0, stat("rollsGreed") or 0
  wow.callHooks("RollOnLoot", 901, 1)
  wow.callHooks("RollOnLoot", 901, 2)
  t.eq(stat("rollsNeed") or 0, need, "need taken back")
  t.eq(stat("rollsGreed"), greed + 1, "greed")
  wow.fire("START_LOOT_ROLL", 901, 60000, 1) -- the ID used again for another item
  wow.callHooks("RollOnLoot", 901, 1)
  t.eq(stat("rollsNeed"), need + 1, "a new roll")
  t.eq(stat("rollsGreed"), greed + 1, "the old one stays")
end)

t.done()
