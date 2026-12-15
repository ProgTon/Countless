-- What Countless counts: the list of metrics, and the functions that change and read them.
-- No events here (Tracker.lua counts) and no UI.
--
-- Each metric has:
--   id       key in a character's stats table
--   category, section, label   where and how the window shows it
--   kind     "sum"   a number; all characters: added up
--            "max"   a record; all characters: the highest, and whose it is
--            "keyed" { [name] = count }; all characters: merged, counts added up
--   format   "number", "money" (copper) or "time" (seconds)
local _, ns = ...

local function M(id, category, section, label, kind, format)
  return { id = id, category = category, section = section, label = label, kind = kind, format = format }
end

ns.METRICS = {
  M("logins", "Character", "Sessions", "Logins", "sum"),
  M("reloads", "Character", "Sessions", "UI reloads", "sum"),
  M("levelUps", "Character", "Experience", "Level-ups", "sum"),
  M("xp", "Character", "Experience", "Experience gained", "sum"),

  M("moneyEarned", "Wealth", "Gold", "Gold earned", "sum", "money"),
  M("moneySpent", "Wealth", "Gold", "Gold spent", "sum", "money"),
  M("mostMoney", "Wealth", "Gold", "Most gold owned", "max", "money"),

  M("zoneChanges", "Travel", "Zones", "Zone changes", "sum"),
  M("zones", "Travel", "Zones", "Zones visited", "keyed"),

  M("fights", "Combat", "Fights", "Fights", "sum"),
  M("combatTime", "Combat", "Fights", "Time in combat", "sum", "time"),

  M("deaths", "Deaths", "Deaths", "Deaths", "sum"),

  M("questsAccepted", "Quests", "Quests", "Quests accepted", "sum"),
  M("questsCompleted", "Quests", "Quests", "Quests completed", "sum"),

  M("instancesEntered", "Dungeons and raids", "Instances", "Instances entered", "sum"),
  M("instances", "Dungeons and raids", "Instances", "Instances", "keyed"),

  M("sessionTime", "Time", "Sessions", "Time logged in", "sum", "time"),
  M("longestSession", "Time", "Sessions", "Longest session", "max", "time"),
}

ns.METRIC_BY_ID = {}
for _, m in ipairs(ns.METRICS) do
  m.format = m.format or "number"
  ns.METRIC_BY_ID[m.id] = m
end

-- True if the addon can use the value (not nil, not secret). issecretvalue only exists in
-- clients with secret values; elsewhere every value is readable.
function ns.IsReadable(v)
  return v ~= nil and not (issecretvalue and issecretvalue(v))
end

-- Changing this character's stats. All do nothing before PLAYER_LOGIN (no ns.char yet).

function ns.Add(id, n)
  local char = ns.char
  if char then
    local stats = char.stats
    stats[id] = (stats[id] or 0) + (n or 1)
  end
end

function ns.SetMax(id, v)
  local char = ns.char
  if char then
    local stats = char.stats
    if v > (stats[id] or 0) then
      stats[id] = v
    end
  end
end

function ns.AddKeyed(id, name, n)
  local char = ns.char
  if char then
    local t = char.stats[id]
    if not t then
      t = {}
      char.stats[id] = t
    end
    t[name] = (t[name] or 0) + (n or 1)
  end
end

-- Reading stats, for the window.
-- charKey = a key of CountlessDB.chars, or nil for all characters together.
-- Returns the value (number, or a { [name] = count } table for "keyed"; nil if never counted)
-- and, for a "max" metric over all characters, the name of the character holding the record.
function ns.GetStat(charKey, id)
  local metric = ns.METRIC_BY_ID[id]
  if charKey then
    local char = CountlessDB.chars[charKey]
    return char and char.stats and char.stats[id]
  end
  local total, holder
  for _, char in pairs(CountlessDB.chars) do
    local v = char.stats and char.stats[id]
    if v ~= nil then
      if metric.kind == "sum" then
        total = (total or 0) + v
      elseif metric.kind == "max" then
        if total == nil or v > total then
          total, holder = v, char.name
        end
      else -- keyed: a new table, built only when shown
        total = total or {}
        for name, count in pairs(v) do
          total[name] = (total[name] or 0) + count
        end
      end
    end
  end
  return total, holder
end

-- When counting a metric started (a time() value), for the window's "counted since".
-- charKey = a key of CountlessDB.chars, or nil for all characters: then the earliest start,
-- and as a second value the latest (later than the first if some characters started later).
-- nil if no character has started counting it.
function ns.GetSince(charKey, id)
  if charKey then
    local char = CountlessDB.chars[charKey]
    return char and char.since and char.since[id]
  end
  local earliest, latest
  for _, char in pairs(CountlessDB.chars) do
    local t = char.since and char.since[id]
    if t then
      if earliest == nil or t < earliest then
        earliest = t
      end
      if latest == nil or t > latest then
        latest = t
      end
    end
  end
  return earliest, latest
end

-- Number of names in a "keyed" value (e.g. how many different zones).
function ns.CountKeys(t)
  local n = 0
  for _ in pairs(t or {}) do
    n = n + 1
  end
  return n
end
