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
  local times = char.stats.levelTimes
  if not times then
    times = {}
    char.stats.levelTimes = times
  end
  local key = tostring(level)
  if seconds > (times[key] or 0) then
    times[key] = seconds
  end
end

-- Is this state running?
function ns.TimerRunning(id)
  return running[id] ~= nil
end

-- Reading the time per level, for the window. Saved as stats.levelTimes = { ["23"] = seconds }.
-- A level below the character's own is finished; the one it's on still counts ("so far").

local NAMES_MAX = 10 -- characters listed in a level's tooltip

-- Calls visit(level, seconds, finished, char) for each saved level of one character, or of all
-- (charKey nil).
local function EachLevelTime(charKey, visit)
  for key, char in pairs(CountlessDB.chars) do
    local times = (charKey == nil or key == charKey) and type(char.stats) == "table" and char.stats.levelTimes
    for name, seconds in pairs(type(times) == "table" and times or {}) do
      local level = tonumber(name)
      if level then
        visit(level, seconds, level < (char.level or 0), char)
      end
    end
  end
end

-- An average of the finished times, or of the unfinished ones while nothing is finished.
local function NewAverage()
  return { sum = 0, n = 0, openSum = 0, openN = 0 }
end
local function AddTime(average, seconds, finished)
  if finished then
    average.sum, average.n = average.sum + seconds, average.n + 1
  else
    average.openSum, average.openN = average.openSum + seconds, average.openN + 1
  end
end
-- Returns the seconds (nil: nothing saved) and whether they're from finished levels.
local function Result(average)
  if average.n > 0 then
    return average.sum / average.n, true
  elseif average.openN > 0 then
    return average.openSum / average.openN, false
  end
  return nil
end

-- The average time per finished level, or the current level's time so far while none is finished.
function ns.AverageLevelTime(charKey)
  local average = NewAverage()
  EachLevelTime(charKey, function(_, seconds, finished)
    AddTime(average, seconds, finished)
  end)
  return (Result(average))
end

local function TimeText(seconds, finished)
  return ns.FormatDuration(seconds) .. (finished and "" or " so far")
end

-- One row per level, lowest first: this character's time, or the average of all characters
-- (charKey nil). Each row's tooltip lists every character's time on that level, longest first.
function ns.LevelTimeRows(charKey)
  local levels, averages = {}, {}
  EachLevelTime(charKey, function(level, seconds, finished)
    if not averages[level] then
      averages[level] = NewAverage()
      levels[#levels + 1] = level
    end
    AddTime(averages[level], seconds, finished)
  end)
  table.sort(levels)
  local people = {} -- [level] = { { char, seconds, finished }, ... }
  EachLevelTime(nil, function(level, seconds, finished, char)
    if averages[level] then
      people[level] = people[level] or {}
      table.insert(people[level], { char = char, seconds = seconds, finished = finished })
    end
  end)
  local rows = {}
  for i, level in ipairs(levels) do
    local list = people[level]
    table.sort(list, function(a, b)
      if a.seconds ~= b.seconds then
        return a.seconds > b.seconds
      end
      return (a.char.name or "") < (b.char.name or "")
    end)
    local tooltip = {}
    for n = 1, math.min(NAMES_MAX, #list) do
      local one = list[n]
      tooltip[n] = { ns.ClassColored(one.char.name or "?", one.char.class), TimeText(one.seconds, one.finished) }
    end
    if #list > NAMES_MAX then
      tooltip[NAMES_MAX + 1] = { "and " .. (#list - NAMES_MAX) .. " more", "" }
    end
    rows[i] = { label = "Level " .. level, value = TimeText(Result(averages[level])), tooltip = tooltip }
  end
  return rows
end
