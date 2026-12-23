-- Where and when the character died: the place name, and the log of the last deaths. Pure logic
-- apart from saving to ns.char; Tracker.lua calls it on PLAYER_DEAD.
--
-- char.deathLog = { { time, level, zone, subzone, instance }, ... } oldest first, at most
-- ns.DEATH_LOG_MAX. `cause` is reserved for later (what killed the character: needs in-game
-- answers first), so a saved death may gain that field without a migration.
local _, ns = ...

ns.DEATH_LOG_MAX = 20

-- The place name ("Places visited", deaths): "Subzone, Zone", or the zone alone when there is no
-- subzone (or it is the zone's name).
-- nil if the zone can't be read.
function ns.PlaceName(zone, subzone)
  if not (ns.IsReadable(zone) and type(zone) == "string" and zone ~= "") then
    return nil
  end
  if ns.IsReadable(subzone) and type(subzone) == "string" and subzone ~= "" and subzone ~= zone then
    return subzone .. ", " .. zone
  end
  return zone
end

-- Saves a death in this character's log, dropping the oldest beyond the limit.
-- zone, subzone: names or nil (unreadable); level: number or nil.
function ns.RecordDeath(time, level, zone, subzone, instance)
  local char = ns.char
  if not char then
    return
  end
  local log = char.deathLog
  if type(log) ~= "table" then
    log = {}
    char.deathLog = log
  end
  log[#log + 1] = {
    time = time,
    level = level,
    zone = ns.IsReadable(zone) and zone ~= "" and zone or nil,
    subzone = ns.IsReadable(subzone) and subzone ~= "" and subzone or nil,
    instance = instance and true or nil,
  }
  while #log > ns.DEATH_LOG_MAX do
    table.remove(log, 1)
  end
end

local function Newer(a, b)
  if a.time ~= b.time then
    return a.time > b.time
  end
  return (a.key or "") < (b.key or "")
end

-- The last deaths, newest first, at most ns.DEATH_LOG_MAX. charKey: one character; nil: all
-- characters merged by time, each death with `name` (the character's) added. Built when called.
-- The compared player (ns.COMPARED_KEY) has none. Returns an empty list if there are none.
function ns.GetDeathLog(charKey)
  local list = {}
  local function Collect(key, char)
    for _, death in ipairs(type(char.deathLog) == "table" and char.deathLog or {}) do
      if type(death) == "table" and type(death.time) == "number" then
        list[#list + 1] = { time = death.time, level = death.level, zone = death.zone, subzone = death.subzone,
          instance = death.instance, name = char.name, key = key }
      end
    end
  end
  if charKey then
    local char = CountlessDB.chars[charKey]
    if char then
      Collect(charKey, char)
    end
  else
    for key, char in pairs(CountlessDB.chars) do
      Collect(key, char)
    end
  end
  table.sort(list, Newer)
  for i = ns.DEATH_LOG_MAX + 1, #list do
    list[i] = nil
  end
  return list
end

-- One death as a row's text: "Level 23, Lakeshire, Redridge Mountains" (the parts known).
-- withName: put the character's name first, for the all-characters view.
function ns.DescribeDeath(death, withName)
  local parts = {}
  if death.level then
    parts[#parts + 1] = "level " .. death.level
  end
  local place = ns.PlaceName(death.zone, death.subzone)
  if place then
    parts[#parts + 1] = place
  end
  local text = #parts > 0 and table.concat(parts, ", ") or "Unknown place"
  text = text:sub(1, 1):upper() .. text:sub(2)
  if withName and death.name then
    text = death.name .. ": " .. text
  end
  return text
end
