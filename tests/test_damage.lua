-- Damage, healing and the rest of the game's damage meter (Damage.lua).
-- Run from the repo root:
--   lua5.1 tests/test_damage.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
dofile("tests/support/game.lua")

-- A fake damage meter. sessions[id] = { [type number] = amount, spells = { { id, total, over } }, secret = bool }
local sessions, available, inCombat = {}, true, false
local SECRET = {}
local TYPE = { DamageDone = 0, HealingDone = 2, Absorbs = 4, Interrupts = 5, Dispels = 6, DamageTaken = 7,
  AvoidableDamageTaken = 8 }
Enum.DamageMeterType = TYPE
issecretvalue = function(v)
  return v == SECRET
end
function InCombatLockdown()
  return inCombat
end
C_Spell = { GetSpellName = function(id) return id == 133 and "Fireball" or nil end }
C_DamageMeter = {
  IsDamageMeterAvailable = function()
    return available, ""
  end,
  GetAvailableCombatSessions = function()
    local list = {}
    for id in pairs(sessions) do
      list[#list + 1] = { sessionID = id, name = "Combat " .. id, durationSeconds = 10 }
    end
    return list
  end,
  GetCombatSessionFromID = function(id, typeNumber)
    local s = sessions[id]
    local sources = { { isLocalPlayer = false, totalAmount = 999999 } }
    if s and s.noPlayer ~= true then
      sources[#sources + 1] = { isLocalPlayer = true, totalAmount = s[typeNumber] or 0 }
    end
    if s and s.secret then
      sources[#sources].totalAmount = SECRET
    end
    return { combatSources = sources, totalAmount = 0, maxAmount = 0 }
  end,
  GetCombatSessionSourceFromID = function(id)
    local s = sessions[id]
    local list = {}
    for _, spell in ipairs(s and s.spells or {}) do
      list[#list + 1] = { spellID = spell[1], totalAmount = spell[2], overkillAmount = spell[3] or 0 }
    end
    return { combatSpells = list, totalAmount = 0, maxAmount = 0 }
  end,
}

wow.clock = 1000
local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false) -- fresh login: no sessions yet

local function stat(id)
  return ns.char.stats[id] or 0
end
local function fightEnds()
  wow.fire("PLAYER_REGEN_DISABLED")
  wow.fire("PLAYER_REGEN_ENABLED")
  C_Timer.RunPending() -- the re-read a second later
end

t.test("new metrics get since/sinceTime and sit under Combat > Damage and healing", function()
  for _, id in ipairs({ "damageDone", "mostDamageFight", "overkill", "spellDamage", "healingDone", "absorbs",
    "damageTaken", "avoidableDamage", "interrupts", "dispels" }) do
    t.eq(ns.char.since[id] ~= nil, true, id .. " since")
    t.eq(ns.char.sinceTime[id] ~= nil, true, id .. " sinceTime")
    t.eq(ns.METRIC_BY_ID[id].section, "Damage and healing", id)
  end
end)

t.test("two fights add up", function()
  sessions[1] = { [0] = 500, [2] = 100, [4] = 20, [5] = 1, [6] = 2, [7] = 300, [8] = 50,
    spells = { { 133, 400, 30 }, { 116, 100, 0 } } }
  fightEnds()
  t.eq(stat("damageDone"), 500, "damage")
  t.eq(stat("healingDone"), 100, "healing")
  t.eq(stat("absorbs"), 20, "absorbs")
  t.eq(stat("interrupts"), 1, "interrupts")
  t.eq(stat("dispels"), 2, "dispels")
  t.eq(stat("damageTaken"), 300, "taken")
  t.eq(stat("avoidableDamage"), 50, "avoidable")
  t.eq(stat("overkill"), 30, "overkill")
  t.eq(stat("mostDamageFight"), 500, "most damage")
  t.eq(stat("spellDamage")["133"], 400, "spell")
  sessions[2] = { [0] = 200, spells = { { 133, 150, 5 } } }
  fightEnds()
  t.eq(stat("damageDone"), 700, "second fight added")
  t.eq(stat("mostDamageFight"), 500, "the record stays")
  t.eq(stat("spellDamage")["133"], 550, "spell grows")
  t.eq(stat("overkill"), 35, "overkill from the new session only")
end)

t.test("reading again adds nothing (the 1 s re-read, a fight with no new session)", function()
  local before = stat("damageDone")
  fightEnds()
  fightEnds()
  t.eq(stat("damageDone"), before, "unchanged")
end)

t.test("one session over two fights counts the growth only", function()
  sessions[2][0] = 350 -- same session, more damage
  fightEnds()
  t.eq(stat("damageDone"), 850, "+150")
  t.eq(stat("mostDamageFight"), 500, "350 < 500")
end)

t.test("/reload: the same session isn't counted again, new growth is", function()
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  fightEnds()
  t.eq(stat("damageDone"), 850, "nothing again")
  sessions[2][0] = 400
  fightEnds()
  t.eq(stat("damageDone"), 900, "growth after the reload")
end)

t.test("/reload where the meter forgot its sessions: new IDs count in full", function()
  sessions = { [1] = { [0] = 60 } } -- IDs started over: 1 < 2
  fightEnds()
  t.eq(stat("damageDone"), 960, "counted")
end)

t.test("a reset (DAMAGE_METER_RESET) with a reused ID counts it all", function()
  wow.fire("DAMAGE_METER_RESET")
  sessions = { [1] = { [0] = 40 } }
  fightEnds()
  t.eq(stat("damageDone"), 1000, "40 is new")
end)

t.test("a lower amount under the same ID counts as a reset too", function()
  sessions[1][0] = 30
  fightEnds()
  t.eq(stat("damageDone"), 1030, "all of 30 is new")
end)

t.test("a fresh login marks existing sessions as counted", function()
  sessions = { [4] = { [0] = 9999, spells = { { 133, 9999, 9999 } } } }
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  local before, over = stat("damageDone"), stat("overkill")
  fightEnds()
  t.eq(stat("damageDone"), before, "not added")
  t.eq(stat("overkill"), over, "overkill not added")
  sessions[5] = { [0] = 70 }
  fightEnds()
  t.eq(stat("damageDone"), before + 70, "the next one is")
end)

t.test("several new sessions at once are all counted", function()
  local before = stat("damageDone")
  sessions[6] = { [0] = 10 }
  sessions[7] = { [0] = 20 }
  fightEnds()
  t.eq(stat("damageDone"), before + 30, "both")
end)

t.test("in combat lockdown, an unavailable meter or secret amounts: nothing, then picked up later", function()
  local before = stat("damageDone")
  sessions[8] = { [0] = 100 }
  inCombat = true
  fightEnds()
  t.eq(stat("damageDone"), before, "in lockdown")
  inCombat, available = false, false
  fightEnds()
  t.eq(stat("damageDone"), before, "meter unavailable")
  available = true
  sessions[8].secret = true
  fightEnds()
  t.eq(stat("damageDone"), before, "secret")
  sessions[8].secret = nil
  fightEnds()
  t.eq(stat("damageDone"), before + 100, "readable after the next fight")
end)

t.test("no entry for the player: nothing added, no error", function()
  local before = stat("damageDone")
  sessions[9] = { noPlayer = true }
  fightEnds()
  t.eq(stat("damageDone"), before, "nothing")
end)

t.test("no damage meter at all: no error", function()
  local saved = C_DamageMeter
  C_DamageMeter = nil
  fightEnds()
  C_DamageMeter = saved
end)

t.test("101 spells keep the 100 biggest", function()
  ns.char.stats.spellDamage = nil
  local spells = {}
  for i = 1, 101 do
    spells[i] = { 1000 + i, i * 10, 0 }
  end
  sessions[10] = { [0] = 1, spells = spells }
  fightEnds()
  local n = 0
  for _ in pairs(ns.char.stats.spellDamage) do
    n = n + 1
  end
  t.eq(n, 100, "capped")
  t.eq(ns.char.stats.spellDamage["1001"], nil, "the lowest was dropped")
  t.eq(ns.char.stats.spellDamage["1101"], 1010, "the biggest stays")
end)

t.test("spell rows: biggest first, names from the game, an unknown spell by ID", function()
  ns.char.stats.spellDamage = { ["133"] = 500, ["99999"] = 900 }
  local rows = ns.SpellDamageRows(ns.charKey)
  t.eq(rows[1].label, "Spell 99999", "unknown spell")
  t.eq(rows[2].label, "Fireball", "named")
  t.eq(rows[2].value, "500", "amount")
  t.eq(ns.METRIC_BY_ID.spellDamage.nameFormat("133"), "Fireball", "tooltip name")
end)

t.test("two sessions secret when read are both counted later (no lost fights)", function()
  wow.fire("DAMAGE_METER_RESET")
  sessions = {}
  local before = stat("damageDone")
  sessions[1] = { [0] = 100, secret = true }
  sessions[2] = { [0] = 50, secret = true }
  fightEnds()
  t.eq(stat("damageDone"), before, "nothing readable yet")
  sessions[1].secret, sessions[2].secret = nil, nil
  sessions[3] = { [0] = 7 }
  fightEnds()
  t.eq(stat("damageDone"), before + 157, "all three")
  fightEnds()
  t.eq(stat("damageDone"), before + 157, "and only once")
end)

t.test("a finished session isn't read again, and the saved meter stays small", function()
  local before = stat("damageDone")
  sessions[1][0] = 999999 -- would count if it were read again
  fightEnds()
  t.eq(stat("damageDone"), before, "done sessions are skipped")
  t.eq(CountlessCharDB.meter.sessions[1].done, true, "marked done")
  t.eq(CountlessCharDB.meter.sessions[1].spells, nil, "no spell table kept")
  sessions[1][0] = 100
end)

t.test("sessions the meter dropped are forgotten", function()
  sessions[1], sessions[2] = nil, nil
  fightEnds()
  t.eq(CountlessCharDB.meter.sessions[1], nil, "gone")
  t.eq(CountlessCharDB.meter.sessions[3] ~= nil, true, "the rest stays")
end)

t.test("meter unavailable at login: the first real fight still counts", function()
  sessions = {}
  available = false
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  available = true
  local before = stat("damageDone")
  sessions[1] = { [0] = 80 }
  fightEnds()
  t.eq(stat("damageDone"), before + 80, "counted")
end)

t.test("login in combat lockdown: existing sessions stay old, the first new fight counts", function()
  sessions = { [4] = { [0] = 5000 } }
  inCombat = true
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  local before = stat("damageDone")
  inCombat = false
  fightEnds()
  t.eq(stat("damageDone"), before, "the old session isn't counted")
  sessions[5] = { [0] = 30 }
  fightEnds()
  t.eq(stat("damageDone"), before + 30, "the new one is")
end)

t.test("a session secret at login stays old once it becomes readable", function()
  wow.fire("DAMAGE_METER_RESET") -- a meter of its own
  sessions = { [4] = { [0] = 5000, secret = true } }
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  local before = stat("damageDone")
  sessions[4].secret = nil
  fightEnds()
  t.eq(stat("damageDone"), before, "not counted in full")
  sessions[5] = { [0] = 12 }
  fightEnds()
  t.eq(stat("damageDone"), before + 12, "the new session counts")
end)

t.test("a healer's session without damage is complete, also when the game gives no spell list", function()
  local spellSource = C_DamageMeter.GetCombatSessionSourceFromID
  C_DamageMeter.GetCombatSessionSourceFromID = function() end
  sessions = { [10] = { [2] = 500 } }
  wow.fire("PLAYER_ENTERING_WORLD", true, false) -- it existed before this login
  local before = stat("healingDone")
  sessions[10][2] = 550
  sessions[11] = { [2] = 100 }
  fightEnds()
  t.eq(stat("healingDone"), before + 150, "what both gained after the login counts")
  t.eq(CountlessCharDB.meter.sessions[10].done, true, "the finished one isn't read again")
  C_DamageMeter.GetCombatSessionSourceFromID = spellSource
end)

t.test("damage without a readable spell list is read again after the next fight", function()
  local spellSource = C_DamageMeter.GetCombatSessionSourceFromID
  C_DamageMeter.GetCombatSessionSourceFromID = function() end
  sessions[12] = { [0] = 40, spells = { { 133, 40 } } }
  sessions[13] = { [0] = 5 }
  local before, spell = stat("damageDone"), ns.char.stats.spellDamage and ns.char.stats.spellDamage["133"] or 0
  fightEnds()
  C_DamageMeter.GetCombatSessionSourceFromID = spellSource
  fightEnds()
  t.eq(stat("damageDone"), before + 45, "the damage counts once")
  t.eq(ns.char.stats.spellDamage["133"], spell + 40, "the spells are picked up later")
end)

local METER_STATS = { "damageDone", "healingDone", "absorbs", "interrupts", "dispels", "damageTaken",
  "avoidableDamage", "overkill" }
local function meterTotals()
  local out = {}
  for _, id in ipairs(METER_STATS) do
    out[#out + 1] = id .. "=" .. stat(id)
  end
  out[#out + 1] = "spell=" .. (ns.char.stats.spellDamage and ns.char.stats.spellDamage["133"] or 0)
  return table.concat(out, " ")
end
-- Two sessions with every kind of amount, counted once.
local function countedSessions()
  wow.fire("DAMAGE_METER_RESET")
  sessions = {}
  for id = 1, 2 do
    sessions[id] = { [0] = 50, [2] = 40, [4] = 30, [5] = 1, [6] = 1, [7] = 20, [8] = 10,
      spells = { { 133, 50, 3 } } }
  end
  fightEnds()
  return meterTotals()
end
local function login()
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  C_Timer.RunPending()
end

t.test("logging out and in counts nothing again", function()
  local before = countedSessions()
  login()
  fightEnds()
  t.eq(meterTotals(), before, "every meter stat")
end)

t.test("a login where the meter lists its sessions only later counts nothing again", function()
  local before = countedSessions()
  local kept = sessions
  sessions = {}
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  sessions = kept
  C_Timer.RunPending()
  fightEnds()
  t.eq(meterTotals(), before, "every meter stat")
end)

t.test("a login where the meter has no amounts yet counts nothing again", function()
  local before = countedSessions()
  local kept = sessions
  sessions = { [1] = {}, [2] = {} }
  login()
  sessions = kept
  fightEnds()
  t.eq(meterTotals(), before, "every meter stat")
end)

t.test("/reload counts nothing again", function()
  local before = countedSessions()
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  C_Timer.RunPending()
  fightEnds()
  t.eq(meterTotals(), before, "every meter stat")
end)

t.test("sessions from before Countless that the meter lists late aren't counted", function()
  wow.fire("DAMAGE_METER_RESET")
  CountlessCharDB.meter = nil
  sessions = {}
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  local before = stat("damageDone")
  sessions = { [7] = { [0] = 800 } }
  C_Timer.RunPending()
  fightEnds()
  t.eq(stat("damageDone"), before, "old")
  sessions[8] = { [0] = 25 }
  fightEnds()
  t.eq(stat("damageDone"), before + 25, "new")
end)

-- A character Countless remembers nothing about, after a fresh login with the meter not yet
-- available (seen in game: nothing was read at login, the old sessions came later).
local function loginUnavailable()
  wow.fire("DAMAGE_METER_RESET")
  sessions, available = {}, false
  login()
  available = true
end
local function reload()
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  C_Timer.RunPending()
end

t.test("meter unavailable at login, then /reload: old sessions aren't counted", function()
  loginUnavailable()
  local before = stat("damageDone")
  sessions = { [1] = { [0] = 836 } }
  reload()
  fightEnds()
  t.eq(stat("damageDone"), before, "old")
end)

t.test("first fight before the meter was ever read: only its session counts", function()
  loginUnavailable()
  local before = stat("damageDone")
  sessions = { [1] = { [0] = 836 } }
  wow.fire("PLAYER_REGEN_DISABLED")
  sessions[2] = { [0] = 50 }
  wow.fire("PLAYER_REGEN_ENABLED")
  C_Timer.RunPending()
  t.eq(stat("damageDone"), before + 50, "the fight")
end)

t.test("an old session listed before its amounts load isn't counted", function()
  wow.fire("DAMAGE_METER_RESET")
  sessions = { [1] = {} }
  login()
  local before = stat("damageDone")
  sessions[1][0] = 836
  fightEnds()
  t.eq(stat("damageDone"), before, "old")
end)

t.test("a partial list at login forgets nothing", function()
  local before = countedSessions()
  local all = sessions
  sessions = { [1] = all[1] }
  login()
  sessions = all
  fightEnds()
  t.eq(meterTotals(), before, "every meter stat")
end)

t.test("/reload with amounts that load later counts nothing again", function()
  local before = countedSessions()
  local all = sessions
  sessions = { [1] = {}, [2] = {} }
  reload()
  fightEnds()
  sessions = all
  fightEnds()
  t.eq(meterTotals(), before, "every meter stat")
end)

t.test("logging in during a fight counts what appears afterwards", function()
  countedSessions()
  local before = stat("damageDone")
  inCombat = true
  login()
  inCombat = false
  sessions[3] = { [0] = 50 }
  wow.fire("PLAYER_REGEN_ENABLED")
  C_Timer.RunPending()
  t.eq(stat("damageDone"), before + 50, "the fight")
end)

t.test("updated while playing, then /reload: what the meter already lists isn't counted", function()
  local saved, savedChar = CountlessDB.schemaVersion, CountlessCharDB
  wow.fire("DAMAGE_METER_RESET")
  CountlessCharDB = { schemaVersion = 1, session = savedChar.session }
  ns.InitDB()
  local before = stat("damageDone")
  sessions = { [1] = { [0] = 836 } }
  reload()
  fightEnds()
  t.eq(stat("damageDone"), before, "old")
  CountlessDB.schemaVersion, CountlessCharDB = saved, savedChar
end)

t.test("a reset event while the meter loads after a login counts nothing again", function()
  local before = countedSessions()
  local all = sessions
  sessions = {}
  wow.fire("PLAYER_ENTERING_WORLD", true, false)
  wow.fire("DAMAGE_METER_RESET")
  sessions = all
  C_Timer.RunPending()
  fightEnds()
  t.eq(meterTotals(), before, "every meter stat")
end)

t.test("IDs that start lower after a login: only the new session counts", function()
  wow.fire("DAMAGE_METER_RESET")
  sessions = {}
  for id = 1, 7 do
    sessions[id] = { [0] = 100 }
    fightEnds()
  end
  local before = stat("damageDone")
  sessions = { [1] = { [0] = 100 }, [2] = { [0] = 100 }, [3] = { [0] = 100 } }
  login()
  wow.fire("PLAYER_REGEN_DISABLED")
  sessions[4] = { [0] = 50 }
  wow.fire("PLAYER_REGEN_ENABLED")
  C_Timer.RunPending()
  t.eq(stat("damageDone"), before + 50, "the fight")
end)

t.test("data from 1.0.0-beta.1: the meter totals start over once, for every character", function()
  local function char()
    return { stats = { damageDone = 900, spellDamage = { ["133"] = 5 }, mostDamageFight = 300, deaths = 2 },
      since = { damageDone = 1, deaths = 1 }, sinceTime = { damageDone = 0, deaths = 0 } }
  end
  local saved = CountlessDB
  CountlessDB = { schemaVersion = 1, chars = { a = char(), b = char() } }
  ns.InitDB()
  for _, key in ipairs({ "a", "b" }) do
    local c = CountlessDB.chars[key]
    t.eq(c.stats.damageDone, nil, key .. " damage")
    t.eq(c.stats.spellDamage, nil, key .. " by spell")
    t.eq(c.since.damageDone, nil, key .. " since")
    t.eq(c.sinceTime.damageDone, nil, key .. " since time")
    t.eq(c.stats.mostDamageFight, 300, key .. " the biggest fight stays")
    t.eq(c.stats.deaths, 2, key .. " other stats stay")
  end
  CountlessDB.chars.a.stats.damageDone = 40
  ns.InitDB()
  t.eq(CountlessDB.chars.a.stats.damageDone, 40, "only once")
  CountlessDB = saved
end)

t.test("schema 3: Things opened starts over once; the meter totals only from schema 1", function()
  local saved = CountlessDB
  for from = 1, 2 do
    local function values() return { damageDone = 900, containersOpened = 3, deaths = 2 } end
    CountlessDB = { schemaVersion = from, chars = { a = { stats = values(), since = values(), sinceTime = values() } } }
    ns.InitDB()
    for _, field in ipairs({ "stats", "since", "sinceTime" }) do
      local got = CountlessDB.chars.a[field]
      t.eq(got.containersOpened, nil, field .. " of things opened from " .. from)
      t.eq(got.damageDone, from == 2 and 900 or nil, field .. " of damage from " .. from)
      t.eq(got.deaths, 2, field .. " of other stats stay")
    end
    CountlessDB.chars.a.stats.containersOpened = 4
    ns.InitDB()
    t.eq(CountlessDB.chars.a.stats.containersOpened, 4, "only once")
  end
  CountlessDB = saved
end)

t.test("schema 5: the unique chest stat becomes opened, the openings above it reopened", function()
  local saved = CountlessDB
  local function values(opened, unique) return { containersOpened = opened, uniqueContainers = unique } end
  CountlessDB = { schemaVersion = 4,
    settings = { summary = { "uniqueContainers", "deaths" }, inspectSummary = { "containersOpened",
      "uniqueContainers" } },
    chars = { a = { stats = values(5, 3), since = values(1, 1), sinceTime = values(0, 0) },
      b = { stats = values(2, 2) } } }
  ns.InitDB()
  local a, b = CountlessDB.chars.a, CountlessDB.chars.b
  t.eq(a.stats.containersOpened, 3, "opened")
  t.eq(a.stats.containersReopened, 2, "reopened")
  t.eq(a.since.containersReopened, 1, "reopened counted since the openings were")
  t.eq(a.sinceTime.containersReopened, 0, "and from the same played time")
  t.eq(b.stats.containersOpened, 2, "nothing reopened: opened")
  t.eq(b.stats.containersReopened, nil, "nothing reopened")
  for _, field in ipairs({ "stats", "since", "sinceTime" }) do
    t.eq(a[field].uniqueContainers, nil, field .. " of the unique stat is gone")
  end
  t.eq(table.concat(CountlessDB.settings.summary, " "), "containersOpened deaths", "a pick moves")
  t.eq(table.concat(CountlessDB.settings.inspectSummary, " "), "containersOpened", "no double pick")
  ns.InitDB()
  t.eq(a.stats.containersReopened, 2, "only once")
  CountlessDB = { schemaVersion = 3, chars = { a = { stats = values(3) } } }
  ns.InitDB()
  t.eq(CountlessDB.chars.a.stats.containersOpened, 3, "schema 3 already counted once")
  t.eq(CountlessDB.chars.a.stats.containersReopened, nil, "schema 3 counted no reopens")
  CountlessDB = saved
end)

t.test("DAMAGE_METER_COMBAT_SESSION_UPDATED is never registered", function()
  local f = io.open("Tracker.lua"):read("*a")
  t.eq(f:find("function handlers.DAMAGE_METER_COMBAT_SESSION_UPDATED", 1, true), nil, "no handler")
end)

t.test("the same spell twice in the list (yours and your pet's) is added up, and counts once per read", function()
  wow.fire("DAMAGE_METER_RESET")
  local spells, over = stat("spellDamage")["6603"] or 0, stat("overkill")
  sessions = { [1] = { [0] = 140, spells = { { 6603, 100, 2 }, { 6603, 40, 1 } } } }
  fightEnds() -- reads twice
  fightEnds()
  t.eq(stat("spellDamage")["6603"], spells + 140, "both entries, once")
  t.eq(stat("overkill"), over + 3, "overkill")
  sessions[1].spells = { { 6603, 100, 2 }, { 6603, 70, 1 } }
  fightEnds()
  t.eq(stat("spellDamage")["6603"], spells + 170, "only the pet's new 30")
end)
t.test("a spell list with one hidden entry waits for the next read", function()
  local before = stat("spellDamage")["6603"]
  sessions[1].spells = { { 6603, 100, 2 }, { 6603, SECRET, 1 } }
  fightEnds()
  t.eq(stat("spellDamage")["6603"], before, "nothing yet, and not taken for a reset")
  sessions[1].spells = { { 6603, 100, 2 }, { 6603, 90, 1 } }
  fightEnds()
  t.eq(stat("spellDamage")["6603"], before + 20, "the growth once readable")
end)
t.test("overkill with one hidden entry waits for the next read too", function()
  local before = stat("overkill")
  sessions[1].spells = { { 6603, 100, SECRET }, { 6603, 90, 1 } }
  fightEnds()
  t.eq(stat("overkill"), before, "nothing yet, and not taken for a reset")
  sessions[1].spells = { { 6603, 100, 2 }, { 6603, 90, 5 } }
  fightEnds()
  t.eq(stat("overkill"), before + 4, "the growth once readable")
end)

t.done()
