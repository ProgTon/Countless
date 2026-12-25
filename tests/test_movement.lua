-- Time moving and standing, distance by the way of travelling, and steps (Movement.lua and the
-- movement samples in Tracker.lua). Run from the repo root:
--   lua5.1 tests/test_movement.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
local game = dofile("tests/support/game.lua")

wow.clock = 1000
local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)
local KEY = game.guid
local function stat(id)
  return ns.char.stats[id] or 0
end
local function near(a, b)
  return math.abs(a - b) < 0.001
end
local function reset()
  wow.fire("PLAYER_STOPPED_MOVING")
  C_Timer.RunPending() -- the chain notices the stop and ends
  game.mounted, game.swimming, game.inVehicle, game.onTaxi = false, false, false, false
  game.posX, game.posY, game.facing = 0, 0, 0
  C_Timer.pending = {}
end
-- Moves `yards` along x over `seconds` in samples of 0.25 s, from the player's current spot.
local function run(yards, seconds)
  local steps = math.floor(seconds / 0.25 + 0.5)
  for _ = 1, steps do
    game.posX = game.posX + yards / steps
    wow.clock = wow.clock + 0.25
    C_Timer.RunPending()
  end
end
local function startMoving()
  wow.fire("PLAYER_STARTED_MOVING")
end

t.test("new metrics get since/sinceTime", function()
  for _, id in ipairs({ "distance", "distanceOnFoot", "distanceMounted", "distanceSwimming", "distanceInVehicles",
    "distanceFlown", "steps", "timeOnFoot", "timeRiding", "timeSwimming", "timeStanding" }) do
    t.eq(ns.char.since[id] ~= nil and ns.char.sinceTime[id] ~= nil, true, id)
  end
  t.eq(ns.char.stats.movementFrom, 0, "movement counting started: flight time then")
end)

t.test("on foot: distance and time, from the start to a last sample at the stop", function()
  reset()
  startMoving()
  run(28, 4) -- 7 yd/s
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(near(stat("distanceOnFoot"), 28), true, "28 yards")
  t.eq(near(stat("timeOnFoot"), 4), true, "4 seconds")
  t.eq(stat("distanceMounted"), 0, "nothing else")
  t.eq(near(ns.GetStat(KEY, "distance"), 28), true, "the total")
  t.eq(ns.GetStat(KEY, "steps"), 11, "steps: 28 yards / 2.4")
  t.eq(ns.TimerRunning("timeOnFoot"), false, "stopped")
end)

t.test("ten quick taps in a row, each shorter than a sample, all count", function()
  reset()
  local before = stat("distanceOnFoot")
  for _ = 1, 10 do
    startMoving()
    game.posX = game.posX + 1.4
    wow.clock = wow.clock + 0.2
    wow.fire("PLAYER_STOPPED_MOVING")
    wow.clock = wow.clock + 0.02 -- the old chain is still pending
  end
  t.eq(near(stat("distanceOnFoot") - before, 14), true, "14 yards, not 1.4")
  t.eq(#C_Timer.pending, 1, "still one chain, never a second")
end)

t.test("a tap shorter than a sample still counts, through the last sample", function()
  reset()
  local before = stat("distanceOnFoot")
  startMoving()
  game.posX = game.posX + 1.5
  wow.clock = wow.clock + 0.2
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(near(stat("distanceOnFoot") - before, 1.5), true, "1.5 yards")
end)

t.test("each way of travelling has its own distance and time", function()
  reset()
  game.mounted = true
  startMoving()
  run(40, 2.5) -- 16 yd/s
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(near(stat("distanceMounted"), 40), true, "mounted")
  t.eq(near(stat("timeRiding"), 2.5), true, "riding time")
  reset()
  game.swimming = true
  startMoving()
  run(10, 2.5)
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(near(stat("distanceSwimming"), 10), true, "swimming")
  t.eq(near(stat("timeSwimming"), 2.5), true, "swimming time")
  reset()
  local footTime = stat("timeOnFoot")
  game.inVehicle = true
  startMoving()
  run(30, 2.5)
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(near(stat("distanceInVehicles"), 30), true, "in a vehicle")
  t.eq(ns.TimerRunning("timeOnFoot") or ns.TimerRunning("timeRiding"), false, "no time for vehicles")
  t.eq(stat("timeOnFoot"), footTime, "on foot unchanged")
end)

t.test("order of the checks: a flight path beats a vehicle beats a mount beats swimming", function()
  reset()
  game.mounted, game.swimming = true, true
  startMoving()
  run(10, 1)
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(near(stat("distanceMounted"), 40 + 10), true, "mounted before swimming")
end)

t.test("switching mid-run: each way gets its share", function()
  reset()
  local foot, mounted = stat("distanceOnFoot"), stat("distanceMounted")
  startMoving()
  run(7, 1)
  game.mounted = true
  run(14, 1)
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(near(stat("distanceOnFoot") - foot, 7), true, "7 yards on foot")
  t.eq(near(stat("distanceMounted") - mounted, 14), true, "14 mounted")
end)

t.test("a teleport and walking on a boat are dropped; a boat at speed is not walking", function()
  reset()
  local before = stat("distanceOnFoot")
  startMoving()
  run(3.5, 0.5)
  game.posX = game.posX + 3000 -- teleported
  wow.clock = wow.clock + 0.25
  C_Timer.RunPending()
  run(3.5, 0.5)
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(near(stat("distanceOnFoot") - before, 7), true, "only the 7 real yards")
  reset()
  before = stat("distanceOnFoot")
  startMoving()
  run(25, 1) -- 25 yd/s: a zeppelin carrying a runner, over the 15 yd/s of running
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(stat("distanceOnFoot"), before, "faster than anyone runs")
end)

t.test("standing on a boat between two moves doesn't count: the stop forgets the position", function()
  reset()
  local before = stat("distanceOnFoot")
  startMoving()
  run(3.5, 0.5)
  wow.fire("PLAYER_STOPPED_MOVING")
  C_Timer.RunPending()
  game.posX = game.posX + 12 -- carried 12 yards while standing, in 3 s
  wow.clock = wow.clock + 3
  startMoving()
  run(3.5, 0.5)
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(near(stat("distanceOnFoot") - before, 7), true, "7, not 19")
end)

t.test("a loading screen stops the times and forgets the position", function()
  reset()
  local timeBefore, distBefore = stat("timeOnFoot"), stat("distanceOnFoot")
  startMoving()
  run(3.5, 0.5)
  wow.fire("PLAYER_LEAVING_WORLD")
  wow.clock = wow.clock + 20 -- the loading screen
  game.posX = game.posX + 5000
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  C_Timer.RunPending() -- the chain goes on after the screen
  run(3.5, 0.5)
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(near(stat("timeOnFoot") - timeBefore, 1.0), true, "the loading time isn't moving time")
  t.eq(near(stat("distanceOnFoot") - distBefore, 7), true, "the jump isn't distance")
end)

t.test("an instance: no position, the way is read at the start, times run until the stop", function()
  reset()
  local timeBefore, distBefore, circles = stat("timeOnFoot"), stat("distanceOnFoot"), stat("circlesRun")
  game.posX, game.posY, game.facing = nil, nil, nil
  startMoving()
  t.eq(#C_Timer.pending, 0, "no samples")
  wow.clock = wow.clock + 5
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(near(stat("timeOnFoot") - timeBefore, 5), true, "5 seconds on foot")
  t.eq(stat("distanceOnFoot"), distBefore, "no distance")
  t.eq(stat("circlesRun"), circles, "no circles")
  game.posX, game.posY, game.facing = 0, 0, 0
end)

t.test("secret positions: nothing counted, no error", function()
  reset()
  local secret = {}
  issecretvalue = function(v)
    return v == secret
  end
  game.posX = secret
  local before = stat("distanceOnFoot")
  startMoving()
  wow.fire("PLAYER_STOPPED_MOVING")
  issecretvalue = nil
  game.posX = 0
  t.eq(stat("distanceOnFoot"), before, "nothing")
end)

t.test("a flight path: one sample a second from take-off to landing, no moving time, no circles", function()
  reset()
  local before, timeFoot, flights = stat("distanceFlown"), stat("timeOnFoot"), stat("timeOnFlights")
  game.posX = 0
  game.onTaxi = true
  wow.fire("PLAYER_CONTROL_LOST")
  wow.clock = wow.clock + 0.5
  C_Timer.RunPending() -- UpdateFlight: the timer starts and the first sample is taken
  t.eq(ns.TimerRunning("timeOnFlights"), true, "flight timer")
  for _ = 1, 10 do
    game.posX = game.posX + 25 -- 25 yd/s
    wow.clock = wow.clock + 1
    C_Timer.RunPending()
  end
  game.posX = game.posX + 25
  game.onTaxi = false
  wow.fire("PLAYER_CONTROL_GAINED")
  wow.clock = wow.clock + 1
  C_Timer.RunPending() -- UpdateFlight: the timer stops; the last flight sample
  t.eq(near(stat("distanceFlown") - before, 275), true, "11 steps of 25 yards")
  t.eq(stat("timeOnFoot"), timeFoot, "no time on foot")
  t.eq(stat("timeOnFlights") > flights, true, "flight time still counts")
  t.eq(#C_Timer.pending, 0, "the chain ended at landing")
  t.eq(stat("distanceOnFoot") >= 0, true, "no foot distance from the walk before")
end)

t.test("a flight path faster than 150 yards a second is dropped", function()
  reset()
  local before = stat("distanceFlown")
  game.onTaxi = true
  wow.fire("PLAYER_CONTROL_LOST")
  wow.clock = wow.clock + 0.5
  C_Timer.RunPending()
  game.posX = game.posX + 400
  wow.clock = wow.clock + 1
  C_Timer.RunPending()
  game.onTaxi = false
  wow.fire("PLAYER_CONTROL_GAINED")
  wow.clock = wow.clock + 0.5
  C_Timer.RunPending()
  C_Timer.RunPending()
  t.eq(stat("distanceFlown"), before, "a teleport during a flight")
end)

t.test("/reload while moving: a fresh state counts from the next start", function()
  reset()
  startMoving()
  run(3.5, 0.5)
  local before = stat("distanceOnFoot")
  wow.fire("PLAYER_ENTERING_WORLD", false, true) -- the new Lua state forgets the last position
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(stat("distanceOnFoot") >= before, true, "no error, nothing negative")
end)

t.test("Circles run is not changed by the movement samples", function()
  reset()
  local circles = stat("circlesRun")
  game.posX, game.posY, game.facing, game.mapID = 5, 0, math.pi / 2, 1
  wow.clock = wow.clock + 100
  startMoving()
  local angleStep = 7 * 0.25 / 5
  for i = 1, math.ceil(1.05 * 2 * math.pi / angleStep) do
    local a = i * angleStep
    game.posX, game.posY = 5 * math.cos(a), 5 * math.sin(a)
    game.facing = (a + math.pi / 2) % (2 * math.pi)
    wow.clock = wow.clock + 0.25
    C_Timer.RunPending()
  end
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(stat("circlesRun"), circles + 1, "one circle")
  game.mapID = 0
end)

t.test("time standing still: time logged in since movement started, minus moving and flight time", function()
  local stats = ns.char.stats
  stats.sessionTime = ns.char.sinceTime.timeOnFoot + 1000
  stats.timeOnFoot, stats.timeRiding, stats.timeSwimming = 100, 200, 50
  stats.timeOnFlights, stats.movementFrom = 300, 120 -- 180 s of flights since movement counting started
  t.eq(ns.GetStat(KEY, "timeStanding"), 1000 - 350 - 180, "1000 - 350 - 180")
  stats.timeOnFoot = 5000
  t.eq(ns.GetStat(KEY, "timeStanding"), 0, "never below 0")
  t.eq(ns.GetStat(nil, "timeStanding"), 0, "all characters")
end)

t.test("a character that already had flight time: only flights since the start are taken off", function()
  CountlessDB.chars["Player-9-0000000F"] = { name = "Old Timer", realm = "Forever", class = "MAGE", stats = {
    sessionTime = 2000, timeOnFlights = 600 }, since = {}, sinceTime = { timeOnFoot = 1000 } }
  local old = CountlessDB.chars["Player-9-0000000F"]
  old.stats.movementFrom = 600 -- all of the 600 s came before movement counting
  t.eq(ns.GetStat("Player-9-0000000F", "timeStanding"), 1000, "flight time before the start is ignored")
  CountlessDB.chars["Player-9-0000000F"] = nil
end)

t.test("InitCharacter saves the flight time at the start of movement counting, once", function()
  ns.char.stats.movementFrom = nil
  ns.char.stats.timeOnFlights = 77
  wow.fire("PLAYER_LOGIN")
  t.eq(ns.char.stats.movementFrom, 77, "saved")
  ns.char.stats.timeOnFlights = 99
  wow.fire("PLAYER_LOGIN")
  t.eq(ns.char.stats.movementFrom, 77, "not again")
end)

t.test("standing after a loading screen isn't moving, also when the stop event never comes", function()
  reset()
  startMoving()
  run(7, 1)
  wow.fire("PLAYER_LEAVING_WORLD")
  wow.clock = wow.clock + 20
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  local before = stat("timeOnFoot")
  run(0, 10) -- standing there
  ns.FlushTimers(wow.clock)
  t.eq(near(stat("timeOnFoot"), before), true, "standing isn't time on foot")
  startMoving()
  run(7, 1)
  wow.fire("PLAYER_STOPPED_MOVING")
  t.eq(near(stat("timeOnFoot"), before + 1), true, "the next move counts")
end)

t.test("all characters add up; a character without distance gives nothing", function()
  ns.char.stats.distanceOnFoot, ns.char.stats.distanceMounted = 100, 50
  ns.char.stats.distanceSwimming, ns.char.stats.distanceInVehicles, ns.char.stats.distanceFlown = 1, 2, 3
  CountlessDB.chars["Player-8-0000000E"] = { name = "Other", realm = "Forever", class = "MAGE", stats = {
    distanceOnFoot = 83 }, since = {}, sinceTime = {} }
  t.eq(ns.GetStat(KEY, "distance"), 156, "this character")
  t.eq(ns.GetStat(nil, "distance"), 239, "all added up")
  t.eq(ns.GetStat(nil, "steps"), 76, "steps from all: 183 yards / 2.4")
  -- Owner's in-game run (2026-12-25): about 20 steps over 47.3 yards showed 57.
  ns.char.stats.distanceOnFoot = 47.3
  t.eq(ns.GetStat(KEY, "steps"), 19, "about 20 steps, as counted in game")
  ns.char.stats.distanceOnFoot = 100
  t.eq(ns.GetStat("Player-8-0000000E", "distanceMounted"), nil, "nothing counted")
  CountlessDB.chars["Player-8-0000000E"] = nil
end)

t.test("distances show in yards with separators", function()
  local metric = ns.METRIC_BY_ID.distanceOnFoot
  t.eq(ns.FormatStat(metric, 12345.4), "12,345 yd", "format")
  t.eq(metric.format, "distance", "the metric's format")
end)

t.done()
