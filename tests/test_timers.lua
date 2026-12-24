-- Time per level and the timed states (dead, AFK, resting, in instances, mounted, on flights).
-- Run from the repo root:
--   lua5.1 tests/test_timers.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
local game = dofile("tests/support/game.lua")

wow.clock = 1000
local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)

local function stat(id)
  return ns.char.stats[id] or 0
end
local function at(seconds)
  wow.clock = wow.clock + seconds
end
local function level(n)
  return (ns.char.stats.levelTimes or {})[tostring(n)] or 0
end
local function reset()
  for _, key in ipairs({ "dead", "afk", "resting", "inInstance", "mounted", "onTaxi" }) do
    game[key] = false
  end
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
end

t.test("new timers get their own since/sinceTime", function()
  for _, id in ipairs({ "timePerLevel", "timeDead", "timeAFK", "timeResting", "timeInInstances", "timeMounted",
    "timeOnFlights" }) do
    t.eq(ns.char.since[id] ~= nil, true, id .. " since")
    t.eq(ns.char.sinceTime[id] ~= nil, true, id .. " sinceTime")
  end
end)

t.test("dead: from PLAYER_DEAD to being alive; a ghost is still dead", function()
  game.dead = true
  wow.fire("PLAYER_DEAD")
  at(30)
  game.ghost = true
  wow.fire("PLAYER_ALIVE") -- released: still dead
  at(20)
  t.eq(ns.TimerRunning("timeDead"), true, "still running as a ghost")
  game.dead, game.ghost = false, false
  wow.fire("PLAYER_UNGHOST")
  t.eq(stat("timeDead"), 50, "30 + 20 seconds")
  t.eq(ns.TimerRunning("timeDead"), false, "stopped")
  wow.fire("PLAYER_UNGHOST")
  wow.fire("PLAYER_ALIVE")
  t.eq(stat("timeDead"), 50, "a second event adds nothing")
end)

t.test("a death the game resent at login still runs the dead timer", function()
  game.dead = true
  ns.char.stats.deaths = nil
  CountlessCharDB.dead = true
  wow.fire("PLAYER_LOGIN") -- reads the saved death: the first PLAYER_DEAD is a resend
  wow.fire("PLAYER_DEAD")
  t.eq(ns.TimerRunning("timeDead"), true, "running")
  game.dead = false
  wow.fire("PLAYER_ALIVE")
  CountlessCharDB.dead = nil
end)

t.test("AFK follows the player's flag; other units and secret values don't count", function()
  reset()
  local before = stat("timeAFK")
  game.afk = true
  wow.fire("PLAYER_FLAGS_CHANGED", "target")
  t.eq(ns.TimerRunning("timeAFK"), false, "another unit's flag is ignored")
  wow.fire("PLAYER_FLAGS_CHANGED", "player")
  at(60)
  game.afk = false
  wow.fire("PLAYER_FLAGS_CHANGED", "player")
  t.eq(stat("timeAFK") - before, 60, "a minute")
  game.afk = true
  wow.fire("PLAYER_FLAGS_CHANGED", "player")
  at(10)
  local secret = {}
  issecretvalue = function(v)
    return v == secret
  end
  game.afk = secret
  wow.fire("PLAYER_FLAGS_CHANGED", "player")
  issecretvalue = nil
  t.eq(ns.TimerRunning("timeAFK"), false, "a hidden flag stops the timer")
  t.eq(stat("timeAFK") - before, 70, "what ran before it hid is kept")
  game.afk = false
end)

t.test("resting and in instances", function()
  reset()
  local rest, inst = stat("timeResting"), stat("timeInInstances")
  game.resting = true
  wow.fire("PLAYER_UPDATE_RESTING")
  at(40)
  game.resting = false
  wow.fire("PLAYER_UPDATE_RESTING")
  t.eq(stat("timeResting") - rest, 40, "resting")
  game.inInstance = true
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  at(300)
  wow.fire("PLAYER_ENTERING_WORLD", false, false) -- another loading screen inside: no double count
  at(100)
  game.inInstance = false
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  t.eq(stat("timeInInstances") - inst, 400, "instance")
end)

t.test("mounted, and a flight with the late UnitOnTaxi", function()
  reset()
  local mounted, flights = stat("timeMounted"), stat("timeOnFlights")
  game.mounted = true
  wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
  at(60) -- riding
  wow.fire("PLAYER_CONTROL_LOST") -- take-off: UnitOnTaxi is still false
  at(0.5)
  game.onTaxi = true -- the answer arrives
  C_Timer.RunPending()
  t.eq(ns.TimerRunning("timeOnFlights"), true, "flight started")
  t.eq(ns.TimerRunning("timeMounted"), false, "mounted time stops on a flight")
  at(120)
  wow.fire("PLAYER_CONTROL_GAINED") -- landing: UnitOnTaxi is still true
  at(0.5)
  game.onTaxi = false
  C_Timer.RunPending()
  t.eq(ns.TimerRunning("timeOnFlights"), false, "flight ended")
  t.eq(ns.TimerRunning("timeMounted"), true, "mounted again")
  at(10)
  game.mounted = false
  wow.fire("PLAYER_MOUNT_DISPLAY_CHANGED")
  t.eq(stat("timeOnFlights") - flights, 120.5, "flight time")
  t.eq(stat("timeMounted") - mounted, 60.5 + 10, "riding, before and after, not the flight")
end)

t.test("a landing the game reports late ends the flight at the first step", function()
  reset()
  game.onTaxi = true
  wow.fire("PLAYER_CONTROL_LOST")
  C_Timer.RunPending()
  wow.fire("PLAYER_CONTROL_GAINED")
  C_Timer.RunPending() -- UnitOnTaxi is still true half a second after landing
  t.eq(ns.TimerRunning("timeOnFlights"), true, "still running")
  wow.fire("PLAYER_STARTED_MOVING")
  t.eq(ns.TimerRunning("timeOnFlights"), true, "moving on the flight itself changes nothing")
  game.onTaxi = false
  wow.fire("PLAYER_STARTED_MOVING")
  t.eq(ns.TimerRunning("timeOnFlights"), false, "stopped")
  wow.fire("PLAYER_STOPPED_MOVING")
end)

-- A /reload: the old Lua state's frames go quiet, the addon loads fresh on the same SavedVariables.
local function reload()
  wow.fire("PLAYER_LOGOUT")
  for _, f in ipairs(wow.frames) do
    f:UnregisterAllEvents()
  end
  ns = wow.loadAddon("Countless")
  wow.fire("ADDON_LOADED", "Countless")
  wow.fire("PLAYER_LOGIN")
end

t.test("a /reload in a running state adds the time up to it, reads the state again, and skips offline time", function()
  reset()
  game.resting = true
  wow.fire("PLAYER_UPDATE_RESTING")
  local before = stat("timeResting")
  at(25)
  reload() -- the logout flushes the running state
  t.eq(stat("timeResting") - before, 25, "added at logout")
  t.eq(ns.TimerRunning("timeResting"), false, "nothing runs in the new state until it is read")
  at(5000) -- time between the two states, or offline
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  t.eq(ns.TimerRunning("timeResting"), true, "still resting: read again")
  t.eq(stat("timeResting") - before, 25, "the gap isn't counted")
  at(10)
  game.resting = false
  wow.fire("PLAYER_UPDATE_RESTING")
  t.eq(stat("timeResting") - before, 35, "counting resumes")
end)

t.test("flushing twice doesn't double-count", function()
  reset()
  game.resting = true
  wow.fire("PLAYER_UPDATE_RESTING")
  local before = stat("timeResting")
  at(10)
  ns.FlushSession()
  ns.FlushSession()
  t.eq(stat("timeResting") - before, 10, "once")
  at(5)
  game.resting = false
  wow.fire("PLAYER_UPDATE_RESTING")
  t.eq(stat("timeResting") - before, 15, "plus the rest")
end)

t.test("time per level: the session's seconds go to the current level", function()
  reset()
  ns.FlushSession()
  local ten = level(10)
  at(100)
  ns.FlushSession()
  t.eq(level(10) - ten, 100, "level 10")
end)

t.test("a level-up flushes before the level changes", function()
  reset()
  ns.FlushSession()
  local ten, eleven = level(10), level(11)
  at(40)
  game.level = 11
  wow.fire("PLAYER_LEVEL_UP", 11)
  t.eq(level(10) - ten, 40, "the time so far stays on level 10")
  at(25)
  ns.FlushSession()
  t.eq(level(11) - eleven, 25, "the rest goes to level 11")
end)

t.test("the game's time on this level raises ours, never lowers it", function()
  reset()
  ns.FlushSession()
  local now = level(11)
  wow.fire("TIME_PLAYED_MSG", 100000, now + 500)
  t.eq(level(11), now + 500, "raised to the game's number")
  wow.fire("TIME_PLAYED_MSG", 100000, 10)
  t.eq(level(11), now + 500, "a lower number leaves ours")
  local secret = {}
  issecretvalue = function(v)
    return v == secret
  end
  wow.fire("TIME_PLAYED_MSG", 100000, secret)
  issecretvalue = nil
  t.eq(level(11), now + 500, "a hidden number is ignored")
  wow.fire("TIME_PLAYED_MSG", 100000)
  t.eq(level(11), now + 500, "a missing number is ignored")
end)

t.test("a character saved before this version has no time per level yet", function()
  ns.char.stats.levelTimes = nil
  ns.RaiseLevelTime(11, 300)
  t.eq(level(11), 300, "created by the raise")
end)

t.test("Time per level: the average of finished levels, one row per level, every character in the tooltip", function()
  local metric, key = ns.METRIC_BY_ID.timePerLevel, ns.charKey
  ns.char.level, ns.char.stats.levelTimes = 11, { ["11"] = 500 }
  t.eq(ns.GetStat(key, "timePerLevel"), 500, "nothing finished: the current level")
  t.eq(metric.details(nil, key)[1].value, ns.FormatDuration(500) .. " so far", "marked so far")
  ns.char.stats.levelTimes = { ["9"] = 3600, ["10"] = 1800, ["11"] = 60 }
  t.eq(ns.GetStat(key, "timePerLevel"), 2700, "finished levels only")
  local rows = metric.details(nil, key)
  t.eq(#rows, 3, "three levels")
  t.eq(rows[1].label .. rows[2].label .. rows[3].label, "Level 9Level 10Level 11", "in level order, not as text")
  t.eq(rows[1].value, "1h 0m", "level 9")
  CountlessDB.chars["Player-1-OTHER"] = { name = "Other Alt", level = 9, stats = { levelTimes = {
    ["8"] = 100, ["9"] = 7200 } } }
  CountlessDB.chars["Player-1-OLD"] = { name = "Old Timer", level = 60, stats = {} }
  rows = metric.details(nil, key)
  t.eq(#rows, 3, "still only this character's levels")
  t.eq(#rows[1].tooltip, 2, "but both characters at level 9")
  t.eq(rows[1].tooltip[1][1] .. rows[1].tooltip[1][2], "Other Alt2h 0m so far", "longest first")
  rows = metric.details(nil, nil)
  t.eq(#rows, 4, "all characters: 8 to 11")
  t.eq(rows[2].value, "1h 0m", "an unfinished level isn't averaged with finished ones")
  t.eq(ns.GetStat("Player-1-OLD", "timePerLevel"), nil, "no levels saved: no value")
  t.eq(#metric.details(nil, "Player-1-OLD"), 0, "and no rows")
  CountlessDB.chars["Player-1-OTHER"].level, CountlessDB.chars["Player-1-OTHER"].stats.levelTimes = 10, { ["9"] = 7200 }
  t.eq(metric.details(nil, nil)[1].value, "1h 30m", "the average of 1 and 2 hours")
  CountlessDB.chars["Player-1-OTHER"], CountlessDB.chars["Player-1-OLD"] = nil, nil
end)

t.test("a flight ends by itself when the check after landing came too early and the player stands still", function()
  reset()
  C_Timer.pending = {}
  game.onTaxi = true
  wow.fire("PLAYER_CONTROL_LOST")
  C_Timer.RunPending()
  wow.fire("PLAYER_CONTROL_GAINED")
  C_Timer.RunPending() -- still true half a second after landing
  t.eq(ns.TimerRunning("timeOnFlights"), true, "not over yet")
  game.onTaxi = false
  C_Timer.RunPending() -- the next look, no movement needed
  t.eq(ns.TimerRunning("timeOnFlights"), false, "over")
end)

t.test("Time dead stops when the game says alive only a moment after the event", function()
  reset()
  game.dead = true
  wow.fire("PLAYER_DEAD")
  wow.fire("PLAYER_UNGHOST") -- the answer is still "dead"
  game.dead = false
  C_Timer.RunPending()
  t.eq(ns.TimerRunning("timeDead"), false, "stopped")
end)

t.done()
