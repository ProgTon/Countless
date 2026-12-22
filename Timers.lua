-- Time spent in a state (dead, AFK, resting, in an instance, mounted, on a flight path): each
-- state runs from the event that starts it to the one that ends it, and the seconds are added
-- when it stops or when ns.FlushSession runs (logout, /reload, the open window). No polling.
-- The states live in locals: after a login or /reload Tracker.lua reads every state again, so
-- time spent offline is never counted. Time per level is added by ns.FlushSession itself.
local _, ns = ...

local running = {} -- [metric id] = GetTime() the state's seconds are counted from

-- Starts (on) or stops (off) a state. Starting a running state or stopping a stopped one does
-- nothing, so repeated events never double-count.
function ns.SetTimer(id, on, now)
  local start = running[id]
  if on then
    if not start then
      running[id] = now
    end
  elseif start then
    ns.Add(id, math.max(0, now - start))
    running[id] = nil
  end
end

-- Adds the time so far to every running state and restarts it at now.
function ns.FlushTimers(now)
  for id, start in pairs(running) do
    if now > start then
      ns.Add(id, now - start)
      running[id] = now
    end
  end
end

-- Raises the seconds saved for a level to at least `seconds` (never lowers them). For the game's
-- own "time played this level", which covers the time before Countless was installed.
function ns.RaiseLevelTime(level, seconds)
  local char = ns.char
  if not (char and type(level) == "number" and type(seconds) == "number") then
    return
  end
  local times = char.stats.timePerLevel
  if not times then
    times = {}
    char.stats.timePerLevel = times
  end
  local key = tostring(level)
  if seconds > (times[key] or 0) then
    times[key] = seconds
  end
end

-- For tests: is this state running?
function ns.TimerRunning(id)
  return running[id] ~= nil
end
