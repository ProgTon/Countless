-- /roll results: reading the game's roll message, saving each roll, and the numbers the window
-- shows. Pure logic apart from reading RANDOM_ROLL_RESULT; Tracker.lua feeds it.
--
-- Saved in a character's stats.rolls, one table per range, keyed "min-max":
--   rolls["1-100"] = { n = rolls, last = time() of the last roll, [number] = times rolled }
--     for ranges of up to MAX_NUMBERS numbers: a count per number (nothing is ignored).
--   rolls["1-100000"] = { n, last, sum, high, low, top = times rolled max, bottom = times rolled min }
--     for wider ranges, a summary instead of per-number counts.
-- At most MAX_RANGES ranges per character: a new range drops the least-used other range
-- (fewest rolls, then the oldest last roll). "1-100" is never dropped.
local _, ns = ...

ns.ROLLS = {
  MAX_NUMBERS = 1000, -- ranges up to this many numbers keep a count per number
  MAX_RANGES = 50,
  LUCKY = "1-100", -- the range the luck stats (1s, 100s, 77s, average) read
}
local R = ns.ROLLS

-- The pattern for the roll message, from the client's own format string (every language):
-- "%s rolls %d (%d-%d)" -> captures name, roll, min, max. Positional forms ("%1$s") are
-- supported. Returns the pattern and the order of name, roll, min and max among the captures.
function ns.RollPattern(format)
  if type(format) ~= "string" or format == "" then
    return nil
  end
  local order, nextArg = {}, 1
  local pattern = format:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
  -- Escaped specifiers now read "%%s", "%%d" or "%%1%$s".
  pattern = pattern:gsub("%%%%(%d?)%%?%$?([sd])", function(index, kind)
    local arg = tonumber(index) or nextArg
    nextArg = nextArg + 1
    order[#order + 1] = arg
    return kind == "s" and "(.+)" or "(%d+)"
  end)
  if #order ~= 4 then
    return nil
  end
  return "^" .. pattern .. "$", order
end

local pattern, order -- built on the first roll message
local function Match(message)
  if pattern == nil then
    pattern, order = ns.RollPattern(RANDOM_ROLL_RESULT)
    pattern = pattern or false
  end
  if not pattern then
    return nil
  end
  local c1, c2, c3, c4 = message:match(pattern)
  if not c4 then
    return nil -- not a roll message: nothing allocated
  end
  local args = { [order[1]] = c1, [order[2]] = c2, [order[3]] = c3, [order[4]] = c4 }
  return args[1], tonumber(args[2]), tonumber(args[3]), tonumber(args[4])
end

-- Forgets the built pattern (tests change RANDOM_ROLL_RESULT).
function ns.ResetRollPattern()
  pattern, order = nil, nil
end

-- True if the name in a roll message is the player: the first name or "First Surname"
-- (Forever characters have a surname). Not "First-Realm": the game never adds your own realm,
-- so that would be someone else with the same first name.
local function IsPlayer(name)
  local first, surname = UnitName("player")
  if not ns.IsReadable(first) or first == nil then
    return false
  end
  if name == first then
    return true
  end
  return ns.IsReadable(surname) and surname ~= nil and surname ~= "" and name == first .. " " .. surname
end

-- Drops the least-used range other than "1-100" when a new one would go over MAX_RANGES.
local function MakeRoom(rolls)
  local count, worstKey, worst = 0, nil, nil
  for key, range in pairs(rolls) do
    count = count + 1
    if key ~= R.LUCKY then
      if
        worst == nil
        or range.n < worst.n
        or (range.n == worst.n and (range.last or 0) < (worst.last or 0))
      then
        worstKey, worst = key, range
      end
    end
  end
  if count >= R.MAX_RANGES and worstKey then
    rolls[worstKey] = nil
  end
end

-- Saves one roll of the player's in this character's stats.rolls.
function ns.AddRoll(roll, low, high)
  local char = ns.char
  if not char then
    return
  end
  local rolls = char.stats.rolls
  if type(rolls) ~= "table" then
    rolls = {}
    char.stats.rolls = rolls
  end
  local key = low .. "-" .. high
  local range = rolls[key]
  if not range then
    MakeRoom(rolls)
    range = { n = 0 }
    rolls[key] = range
  end
  range.n = range.n + 1
  range.last = time()
  if high - low + 1 <= R.MAX_NUMBERS then
    range[roll] = (range[roll] or 0) + 1
  else
    range.sum = (range.sum or 0) + roll
    range.high = math.max(range.high or roll, roll)
    range.low = math.min(range.low or roll, roll)
    if roll == high then
      range.top = (range.top or 0) + 1
    end
    if roll == low then
      range.bottom = (range.bottom or 0) + 1
    end
  end
end

-- A CHAT_MSG_SYSTEM message: saves it if it's one of the player's own rolls. Secret messages
-- (hidden from addons) are skipped.
function ns.OnSystemMessage(message)
  if not ns.IsReadable(message) or type(message) ~= "string" then
    return
  end
  local name, roll, low, high = Match(message)
  if not (name and roll and low and high) or low > high or roll < low or roll > high then
    return
  end
  if IsPlayer(name) then
    ns.AddRoll(roll, low, high)
  end
end

-- Reading -------------------------------------------------------------------------------------

local function Bounds(key)
  local low, high = key:match("^(%d+)%-(%d+)$")
  return tonumber(low), tonumber(high)
end

-- One range's numbers: rolls, sum, highest, lowest, top hits, bottom hits.
function ns.RangeSummary(key, range)
  local low, high = Bounds(key)
  if range.sum then
    return {
      n = range.n,
      sum = range.sum,
      high = range.high,
      low = range.low,
      top = range.top or 0,
      bottom = range.bottom or 0,
    }
  end
  local s = { n = range.n, sum = 0, top = range[high] or 0, bottom = range[low] or 0 }
  for number, count in pairs(range) do
    if type(number) == "number" then
      s.sum = s.sum + number * count
      s.high = math.max(s.high or number, number)
      s.low = math.min(s.low or number, number)
    end
  end
  return s
end

-- Adds one character's rolls into a merged table (counts per number added up; summaries
-- combined).
local function Merge(into, rolls)
  for key, range in pairs(rolls) do
    local target = into[key]
    if not target then
      target = { n = 0 }
      into[key] = target
    end
    for k, v in pairs(range) do
      if k == "high" then
        target.high = math.max(target.high or v, v)
      elseif k == "low" then
        target.low = math.min(target.low or v, v)
      elseif k ~= "last" then
        target[k] = (target[k] or 0) + v
      end
    end
  end
end

-- The rolls of one character (charKey), or all characters merged (charKey nil). nil if none.
function ns.GetRolls(charKey)
  if charKey then
    local char = CountlessDB.chars[charKey]
    local rolls = char and type(char.stats) == "table" and char.stats.rolls
    return type(rolls) == "table" and rolls or nil
  end
  local merged
  for _, char in pairs(CountlessDB.chars) do
    local rolls = type(char.stats) == "table" and char.stats.rolls
    if type(rolls) == "table" then
      merged = merged or {}
      Merge(merged, rolls)
    end
  end
  return merged
end

-- The other ranges used, as { key, low, high, summary }, most rolls first.
function ns.OtherRanges(rolls)
  local list = {}
  for key, range in pairs(rolls or {}) do
    if key ~= R.LUCKY then
      local low, high = Bounds(key)
      if low then
        list[#list + 1] = { key = key, low = low, high = high, summary = ns.RangeSummary(key, range) }
      end
    end
  end
  table.sort(list, function(a, b)
    if a.summary.n ~= b.summary.n then
      return a.summary.n > b.summary.n
    end
    if a.low ~= b.low then
      return a.low < b.low
    end
    return a.high < b.high
  end)
  return list
end
