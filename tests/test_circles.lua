-- Circles run: the detector in Circles.lua, and the movement samples in Tracker.lua.
-- Run from the repo root:
--   lua5.1 tests/test_circles.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()

local game = dofile("tests/support/game.lua")

local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)

local KEY = "Player-1-0000000A"
local function stat(id)
  return CountlessDB.chars[KEY].stats[id]
end

local STEP = 0.25 -- seconds between samples, as in Tracker.lua
local now = 0

-- Feeds the detector samples along a circle of `radius` yards run at `speed` yards a second,
-- `laps` times (negative: clockwise), starting at angle `from`. Returns how many samples
-- completed a circle, and the last streak returned.
local function runCircle(radius, speed, laps, from, cx, cy, mapID)
  local direction = laps < 0 and -1 or 1
  local angleStep = speed * STEP / radius
  local steps = math.ceil(math.abs(laps) * 2 * math.pi / angleStep)
  local circles, last = 0, nil
  for i = 0, steps do
    local a = (from or 0) + direction * i * angleStep
    local x = (cx or 0) + radius * math.cos(a)
    local y = (cy or 0) + radius * math.sin(a)
    local facing = (a + direction * math.pi / 2) % (2 * math.pi)
    local inARow = ns.CircleSample(x, y, facing, mapID or 1, now)
    if inARow then
      circles, last = circles + 1, inARow
    end
    now = now + STEP
  end
  return circles, last
end

local function fresh()
  ns.ResetCircle()
  now = now + 100
end

t.test("one lap of a small circle counts one circle", function()
  fresh()
  local circles, streak = runCircle(5, 7, 1.05)
  t.eq(circles, 1, "circles")
  t.eq(streak, 1, "in a row")
end)

t.test("three laps in a row: a streak of 3", function()
  fresh()
  local circles, streak = runCircle(5, 7, 3.05)
  t.eq(circles, 3, "circles")
  t.eq(streak, 3, "in a row")
end)

t.test("clockwise counts too", function()
  fresh()
  t.eq((runCircle(8, 7, -1.05)), 1, "clockwise")
end)

t.test("a mounted circle (14 yards a second, radius 12) counts", function()
  fresh()
  t.eq((runCircle(12, 14, 1.05)), 1, "mounted")
end)

t.test("almost a full lap isn't a circle", function()
  fresh()
  t.eq((runCircle(5, 7, 0.9)), 0, "0.9 laps")
end)

t.test("turning on the spot doesn't count", function()
  fresh()
  local circles = 0
  for i = 0, 40 do
    if ns.CircleSample(0, 0, (i * 0.5) % (2 * math.pi), 1, now) then
      circles = circles + 1
    end
    now = now + STEP
  end
  t.eq(circles, 0, "turning in place")
end)

t.test("strafing back and forth doesn't count", function()
  fresh()
  local circles = 0
  for i = 0, 80 do
    local x = (i % 8 < 4) and (i % 4) * 1.5 or (4 - i % 4) * 1.5
    if ns.CircleSample(x, 0, 1, 1, now) then
      circles = circles + 1
    end
    now = now + STEP
  end
  t.eq(circles, 0, "strafing")
end)

t.test("a circle wider than 30 yards doesn't count", function()
  fresh()
  t.eq((runCircle(20, 7, 1.05)), 0, "40 yards across")
end)

t.test("a circle that takes over 30 seconds doesn't count", function()
  fresh()
  t.eq((runCircle(10, 1.5, 1.05)), 0, "slow walk")
end)

t.test("a spiral outwards doesn't count", function()
  fresh()
  local circles = 0
  for i = 0, 60 do
    local a = i * 0.15
    local r = 2 + i * 0.25
    if ns.CircleSample(r * math.cos(a), r * math.sin(a), (a + math.pi / 2) % (2 * math.pi), 1, now) then
      circles = circles + 1
    end
    now = now + STEP
  end
  t.eq(circles, 0, "spiral")
end)

t.test("a pause over 2 seconds starts over and ends the streak", function()
  fresh()
  runCircle(5, 7, 1.05)
  now = now + 3
  local circles, streak = runCircle(5, 7, 1.05)
  t.eq(circles, 1, "a new circle")
  t.eq(streak, 1, "streak started over")
end)

t.test("a map change starts over", function()
  fresh()
  runCircle(5, 7, 0.6, 0, 0, 0, 1)
  t.eq((runCircle(5, 7, 0.6, 0.6 * 2 * math.pi, 0, 0, 2)), 0, "half on each map")
end)

-- Tracker.lua: samples while moving, on a C_Timer.After chain.

local function moveAlong(radius, laps)
  local angleStep = 7 * STEP / radius
  local steps = math.ceil(laps * 2 * math.pi / angleStep)
  for i = 1, steps do
    local a = i * angleStep
    game.posX, game.posY = radius * math.cos(a), radius * math.sin(a)
    game.facing = (a + math.pi / 2) % (2 * math.pi)
    wow.clock = wow.clock + STEP
    C_Timer.RunPending()
  end
end

t.test("running in circles adds Circles run and Most circles in a row", function()
  game.posX, game.posY, game.facing, game.mapID = 5, 0, math.pi / 2, 1
  wow.clock = wow.clock + 100
  C_Timer.pending = {} -- the login's game statistics read
  wow.fire("PLAYER_STARTED_MOVING")
  t.eq(#C_Timer.pending, 1, "sampling")
  wow.fire("PLAYER_STARTED_MOVING")
  t.eq(#C_Timer.pending, 1, "still one chain")
  moveAlong(5, 2.05)
  t.eq(stat("circlesRun"), 2, "circles run")
  t.eq(stat("circlesInARow"), 2, "most in a row")
end)

t.test("stopping ends the samples", function()
  wow.fire("PLAYER_STOPPED_MOVING")
  C_Timer.RunPending()
  t.eq(#C_Timer.pending, 0, "chain ended")
end)

t.test("a shorter streak later keeps the record", function()
  wow.clock = wow.clock + 10
  game.posX, game.posY, game.facing = 5, 0, math.pi / 2
  wow.fire("PLAYER_STARTED_MOVING")
  moveAlong(5, 1.05)
  wow.fire("PLAYER_STOPPED_MOVING")
  C_Timer.RunPending()
  t.eq(stat("circlesRun"), 3, "circles run")
  t.eq(stat("circlesInARow"), 2, "record kept")
end)

t.test("no position (an instance) and flight paths: nothing counted", function()
  game.posX, game.posY, game.facing = nil, nil, nil
  wow.clock = wow.clock + 10
  wow.fire("PLAYER_STARTED_MOVING")
  t.eq(#C_Timer.pending, 0, "no position: no samples until the next start")
  t.eq(stat("circlesRun"), 3, "instance")
  wow.fire("PLAYER_STOPPED_MOVING")
  game.posX, game.posY, game.facing = 5, 0, 0
  game.onTaxi = true
  wow.fire("PLAYER_STARTED_MOVING")
  t.eq(#C_Timer.pending, 0, "no samples on a flight path")
  game.onTaxi = false
  wow.fire("PLAYER_STOPPED_MOVING")
end)

t.done()
