-- Circles run: spots the player running in circles, from position and facing samples that
-- Tracker.lua takes while the player moves. Pure logic: no events, no WoW API.
--
-- One circle: the facing has turned a full 360 degrees (net, so turning back undoes it) on
-- samples where the player also moved, the player stayed within MAX_RADIUS yards of where the
-- circle started, is back within CLOSE_DISTANCE yards of that spot, and it took at most
-- MAX_TIME seconds. Turning on the spot doesn't count (no movement), and neither does strafing
-- (no turning). The next circle starts where one ends, carrying any turn past 360 degrees.
local _, ns = ...

local TWO_PI = 2 * math.pi

ns.CIRCLE = {
  MIN_STEP = 0.5, -- yards moved since the last sample for its turn to count
  MAX_RADIUS = 30, -- yards from the circle's start
  CLOSE_DISTANCE = 10, -- yards from the start when the turn reaches 360 degrees
  MAX_TIME = 30, -- seconds for one circle
  PAUSE = 2, -- seconds without a sample (standing still, a loading screen) start over
}
local C = ns.CIRCLE

-- The circle being run. startX is nil when there is none yet.
local startX, startY, startTime, turn
local lastX, lastY, lastFacing, lastTime, lastMap
local streak = 0 -- circles in a row since the last start-over

local function StartAt(x, y, now)
  startX, startY, startTime, turn = x, y, now, 0
end

-- Forgets the circle being run and the streak. Called when position or facing can't be read.
function ns.ResetCircle()
  startX, lastTime = nil, nil
  streak = 0
end

-- Takes one sample: map coordinates in yards (UnitPosition), facing in radians
-- (GetPlayerFacing), the map ID (UnitPosition's 4th value) and the time (GetTime).
-- Returns the number of circles in a row when this sample completes one, else nil.
function ns.CircleSample(x, y, facing, mapID, now)
  if not lastTime or now - lastTime > C.PAUSE or mapID ~= lastMap then
    lastX, lastY, lastFacing, lastTime, lastMap = x, y, facing, now, mapID
    streak = 0
    StartAt(x, y, now)
    return nil
  end
  local dx, dy = x - lastX, y - lastY
  local moved = dx * dx + dy * dy >= C.MIN_STEP * C.MIN_STEP
  local delta = facing - lastFacing
  if delta > math.pi then
    delta = delta - TWO_PI
  elseif delta < -math.pi then
    delta = delta + TWO_PI
  end
  lastFacing, lastTime = facing, now
  if not moved then
    return nil -- turning without moving: ignored; position stays the last real step
  end
  lastX, lastY = x, y
  turn = turn + delta

  local sx, sy = x - startX, y - startY
  local fromStart = sx * sx + sy * sy
  if fromStart > C.MAX_RADIUS * C.MAX_RADIUS or now - startTime > C.MAX_TIME then
    streak = 0
    StartAt(x, y, now)
    return nil
  end
  if math.abs(turn) < TWO_PI then
    return nil
  end
  if fromStart > C.CLOSE_DISTANCE * C.CLOSE_DISTANCE then
    -- A full turn that ended somewhere else: a spiral or a wide curve, not a circle.
    streak = 0
    StartAt(x, y, now)
    return nil
  end
  local rest = turn > 0 and turn - TWO_PI or turn + TWO_PI
  StartAt(x, y, now)
  turn = rest
  streak = streak + 1
  return streak
end
