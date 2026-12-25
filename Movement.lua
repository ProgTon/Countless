-- Time moving and standing, distance by way of travelling, and steps. Logic apart from the
-- events: Tracker.lua takes the position samples (the same ones Circles run uses) and calls in.
--
-- Way of travelling, checked in this order by Tracker.lua: on a flight path, in a vehicle, mounted,
-- swimming, on foot. A step between two samples counts for the way at its end, and is dropped
-- if it was faster than the way allows: that drops teleports and walking on a moving boat or
-- zeppelin (which would otherwise count as running).
--
-- Times run in Timers.lua's timers (ns.SetTimer): "on foot", "riding" (moving on a mount) and
-- "swimming", only while the player moves. None on a flight path or in a vehicle.
local _, ns = ...

ns.MOVE = {
  -- Yards per step on foot, for the estimated steps. Measured in game (2026-12-25): about 20 steps
  -- over 47 yards. A character covers far more ground per step than a person (0.83 before that).
  STRIDE = 2.4,
  -- yards per second, per way
  LIMIT = { foot = 15, swimming = 15, mounted = 40, vehicle = 40, flight = 150 },
}
local LIMIT = ns.MOVE.LIMIT

local DISTANCE = {
  foot = "distanceOnFoot",
  swimming = "distanceSwimming",
  mounted = "distanceMounted",
  vehicle = "distanceInVehicles",
  flight = "distanceFlown",
}
ns.MOVE.DISTANCE_IDS = { "distanceOnFoot", "distanceMounted", "distanceSwimming", "distanceInVehicles",
  "distanceFlown" }

local lastX, lastY, lastTime

-- Forgets the last sample (a loading screen, no position to read). The next sample only becomes
-- the new start.
function ns.MovementForget()
  lastX = nil
end

-- One position sample: x, y in yards (UnitPosition), the way of travelling and GetTime().
-- Adds the distance since the last sample to the way's total.
function ns.MovementSample(x, y, way, now)
  if lastX then
    local dx, dy, dt = x - lastX, y - lastY, now - lastTime
    local distance = math.sqrt(dx * dx + dy * dy)
    if distance > 0 and dt > 0 and distance <= LIMIT[way] * dt then
      ns.Add(DISTANCE[way], distance)
    end
  end
  lastX, lastY, lastTime = x, y, now
end

-- Runs the time of the way (foot, mounted, swimming) and stops the other two. A flight path or
-- a vehicle runs none.
function ns.MovementWay(way, now)
  ns.SetTimer("timeOnFoot", way == "foot", now)
  ns.SetTimer("timeRiding", way == "mounted", now)
  ns.SetTimer("timeSwimming", way == "swimming", now)
end

-- Stops all three (standing still, or a loading screen).
function ns.MovementStop(now)
  ns.SetTimer("timeOnFoot", false, now)
  ns.SetTimer("timeRiding", false, now)
  ns.SetTimer("timeSwimming", false, now)
end

-- Reading, for the window ----------------------------------------------------------------

-- All distances added up. nil if none of them was ever counted.
function ns.TotalDistance(charKey)
  local total
  for _, id in ipairs(ns.MOVE.DISTANCE_IDS) do
    local value = ns.GetStat(charKey, id)
    if value then
      total = (total or 0) + value
    end
  end
  return total
end

-- Estimated steps: distance on foot over the stride.
function ns.EstimatedSteps(charKey)
  local distance = ns.GetStat(charKey, "distanceOnFoot")
  return distance and math.floor(distance / ns.MOVE.STRIDE)
end

-- Time standing still: the time logged in since movement counting started, minus the three
-- moving times and the time on flight paths since the same moment (the flight timer is older:
-- stats.movementFrom is its value then). Never below 0. One character, or all added up.
function ns.StandingTime(charKey)
  local total
  for key, char in pairs(CountlessDB.chars) do
    local stats = type(char.stats) == "table" and char.stats
    local since = type(char.sinceTime) == "table" and char.sinceTime.timeOnFoot
    if stats and since and (charKey == nil or key == charKey) then
      local logged = (stats.sessionTime or 0) - since
      local moving = (stats.timeOnFoot or 0) + (stats.timeRiding or 0) + (stats.timeSwimming or 0)
        + math.max(0, (stats.timeOnFlights or 0) - (stats.movementFrom or 0))
      total = (total or 0) + math.max(0, logged - moving)
    end
  end
  return total
end
