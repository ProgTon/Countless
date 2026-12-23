-- Loot roll results: what the player rolled on group loot, and whether it won. From the game's
-- loot history (C_LootHistory), read when a drop is finished. Logic apart from the C_LootHistory
-- call; Tracker.lua feeds it on LOOT_HISTORY_UPDATE_DROP.
--
-- Saved in a character's stats.lootRolls, one table per kind, keyed by the number rolled:
--   lootRolls = { need = { [87] = { rolled, won } }, greed = { ... }, other = { ... } }
-- Need (main spec and off spec) is "need", Greed "greed", Transmog "other" (disenchant has no state
-- of its own: 🎮). Pass and NoRoll are never counted here (decision 2026-12-17: passes only
-- under Loot).
--
-- LOOT_HISTORY_UPDATE_DROP fires many times per drop (411 in the probe), so a drop is counted
-- once, when it has a winner or everyone passed. The drops counted are remembered as
-- "encounterID-lootListKey-startTime" in CountlessCharDB.lootDrops (the last 50), so a /reload
-- doesn't count them again.
local _, ns = ...

ns.LOOT_ROLLS = {
  KEEP = 50, -- drops remembered
}

-- EncounterLootDropRollState (Enum on Forever): the numbers from the reference.
local KIND_OF_STATE = { [0] = "need", [1] = "need", [2] = "other", [3] = "greed" }
ns.LOOT_ROLL_KINDS = { "need", "greed", "other" }

local seenNow = {} -- "encounterID-lootListKey-startTime" of drops counted or skipped in this session

-- Forgets what this session has already looked at (tests; the saved list still decides).
function ns.ForgetLootRollCache()
  seenNow = {}
end

local function Remembered(key)
  local list = CountlessCharDB.lootDrops
  if type(list) ~= "table" then
    return false
  end
  for i = 1, #list do
    if list[i] == key then
      return true
    end
  end
  return false
end

local function Remember(key)
  local list = CountlessCharDB.lootDrops
  if type(list) ~= "table" then
    list = {}
    CountlessCharDB.lootDrops = list
  end
  list[#list + 1] = key
  while #list > ns.LOOT_ROLLS.KEEP do
    table.remove(list, 1)
  end
end

-- Saves one roll of the player's.
function ns.AddLootRoll(kind, roll, won)
  local char = ns.char
  if not char then
    return
  end
  local all = char.stats.lootRolls
  if type(all) ~= "table" then
    all = {}
    char.stats.lootRolls = all
  end
  local rolls = all[kind]
  if type(rolls) ~= "table" then
    rolls = {}
    all[kind] = rolls
  end
  local entry = rolls[roll]
  if not entry then
    entry = { 0, 0 }
    rolls[roll] = entry
  end
  entry[1] = entry[1] + 1
  if won then
    entry[2] = entry[2] + 1
  end
end

-- True for a value the game hides (nil is not hidden).
local function Secret(v)
  return v ~= nil and not ns.IsReadable(v)
end

local function Number(v)
  return ns.IsReadable(v) and type(v) == "number" and v or nil
end

-- A drop's loot history changed. Nothing happens until the drop is finished and everything
-- needed is readable: a drop that can't be read yet is tried again on the next event for it.
function ns.OnLootHistoryDrop(encounterID, lootListKey)
  if not (ns.char and CountlessCharDB and C_LootHistory and C_LootHistory.GetSortedInfoForDrop) then
    return
  end
  encounterID, lootListKey = Number(encounterID), Number(lootListKey)
  if not (encounterID and lootListKey) then
    return
  end
  local quick = encounterID .. "-" .. lootListKey
  local ok, info = pcall(C_LootHistory.GetSortedInfoForDrop, encounterID, lootListKey)
  if not ok or type(info) ~= "table" then
    return
  end
  local winner, allPassed = info.winner, info.allPassed
  if Secret(winner) or Secret(allPassed) then
    return
  end
  if not winner and allPassed ~= true then
    return -- still being rolled for, or tied
  end
  local startTime = Number(info.startTime)
  local rollInfos = info.rollInfos
  if not (startTime and ns.IsReadable(rollInfos) and type(rollInfos) == "table") then
    return
  end
  -- The same IDs come again for the next kill of the same boss: the start time tells them apart.
  local key = quick .. "-" .. startTime
  if seenNow[key] then
    return
  end
  if Remembered(key) then
    seenNow[key] = true
    return
  end
  local own
  for _, entry in ipairs(rollInfos) do
    local isSelf = entry.isSelf
    if Secret(isSelf) then
      return -- can't tell which entry is the player's yet
    end
    if isSelf then
      own = entry
      break
    end
  end
  if own and (Secret(own.state) or Secret(own.roll) or Secret(own.isWinner)) then
    return -- try again on the next event
  end
  local kind = own and KIND_OF_STATE[own.state]
  if kind then
    local roll = Number(own.roll)
    if not roll then
      return -- the number may come with a later event
    end
    if roll >= 1 and roll <= 100 and roll == math.floor(roll) then
      ns.AddLootRoll(kind, roll, own.isWinner == true) -- no winner flag: lost
    end
  end
  Remember(key)
  seenNow[key] = true
end

-- Reading, for the window --------------------------------------------------------

-- The loot rolls of one character, or all characters merged (charKey nil):
-- { need = { [roll] = { rolled, won } }, greed = ..., other = ... }. A new table each time.
function ns.GetLootRolls(charKey)
  local merged = { need = {}, greed = {}, other = {} }
  local function Take(char)
    local all = type(char) == "table" and type(char.stats) == "table" and char.stats.lootRolls
    if type(all) ~= "table" then
      return
    end
    for _, kind in ipairs(ns.LOOT_ROLL_KINDS) do
      for roll, entry in pairs(type(all[kind]) == "table" and all[kind] or {}) do
        local into = merged[kind][roll]
        if not into then
          into = { 0, 0 }
          merged[kind][roll] = into
        end
        into[1], into[2] = into[1] + entry[1], into[2] + entry[2]
      end
    end
  end
  if charKey then
    Take(CountlessDB.chars[charKey])
  else
    for _, char in pairs(CountlessDB.chars) do
      Take(char)
    end
  end
  return merged
end

-- Totals of a kind (nil: all kinds): rolled, won.
function ns.LootRollTotals(rolls, kind)
  local rolled, won = 0, 0
  for _, k in ipairs(ns.LOOT_ROLL_KINDS) do
    if kind == nil or kind == k then
      for _, entry in pairs(rolls[k]) do
        rolled, won = rolled + entry[1], won + entry[2]
      end
    end
  end
  return rolled, won
end

-- How often a number came up over all kinds.
function ns.LootRollsOf(rolls, number)
  local n = 0
  for _, k in ipairs(ns.LOOT_ROLL_KINDS) do
    local entry = rolls[k][number]
    n = n + (entry and entry[1] or 0)
  end
  return n
end

-- The average roll over all kinds: nil if there are none.
function ns.LootRollAverage(rolls)
  local sum, n = 0, 0
  for _, k in ipairs(ns.LOOT_ROLL_KINDS) do
    for roll, entry in pairs(rolls[k]) do
      sum, n = sum + roll * entry[1], n + entry[1]
    end
  end
  return n > 0 and sum / n or nil
end

-- A kind in groups of ten: { label = "Rolled 1-10", value = "won 1 of 4", tooltip = per number },
-- only for the groups that have rolls.
function ns.LootRollRows(rolls, kind)
  local rows = {}
  for group = 0, 9 do
    local low, high = group * 10 + 1, group * 10 + 10
    local rolled, won, tooltip = 0, 0, {}
    for number = low, high do
      local entry = rolls[kind][number]
      if entry then
        rolled, won = rolled + entry[1], won + entry[2]
        tooltip[#tooltip + 1] = { tostring(number), "won " .. entry[2] .. " of " .. entry[1] }
      end
    end
    if rolled > 0 then
      rows[#rows + 1] = {
        label = "Rolled " .. low .. "-" .. high,
        value = "won " .. ns.FormatNumber(won) .. " of " .. ns.FormatNumber(rolled),
        tooltip = tooltip,
      }
    end
  end
  return rows
end
