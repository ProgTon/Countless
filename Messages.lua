-- Counting from the game's chat messages: loot, skill-ups, reputation and duels. The messages
-- come in the client's language, so each one is read with a pattern built from the game's own
-- format string (Patterns.lua). A secret message (hidden from addons) is skipped; a string the
-- game doesn't have gives no pattern, and that stat stays at 0. Tracker.lua feeds these.
--
-- Breakdowns (skill-ups by skill, reputation by faction) are saved next to the stats as
-- stats.<name> = { [name] = amount } and shown when a row opens (ns.BreakdownRows).
local _, ns = ...

local function Text(message)
  return ns.IsReadable(message) and type(message) == "string" and message or nil
end

-- Loot ----------------------------------------------------------------------

-- The item's quality number as a string, "unknown" if the game can't say.
local function QualityKey(link)
  local ok, quality = pcall(C_Item.GetItemQualityByID, link)
  if ok and ns.IsReadable(quality) and type(quality) == "number" then
    return tostring(quality)
  end
  return "unknown"
end

-- The player's own loot messages, "You receive loot: [Item]x3." The stack form is tried first:
-- the plain pattern also matches "...x5." Items put straight into the bags (quest rewards,
-- crafted items) have their own strings and aren't looted. Item names and links are never saved.
function ns.OnLootMessage(message)
  message = Text(message)
  if not (message and C_Item and C_Item.GetItemQualityByID) then
    return
  end
  local pattern, order = ns.GlobalPattern("LOOT_ITEM_SELF_MULTIPLE", 2)
  local args = pattern and ns.MatchMessage(message, pattern, order)
  local link, count
  if args then
    link, count = args[1], tonumber(args[2])
  else
    pattern, order = ns.GlobalPattern("LOOT_ITEM_SELF", 1)
    args = pattern and ns.MatchMessage(message, pattern, order)
    link, count = args and args[1], 1
  end
  if not link then
    return
  end
  count = count and count >= 1 and count or 1
  ns.Add("itemsLooted", count)
  ns.AddKeyed("lootQuality", QualityKey(link), count)
end

-- Skills --------------------------------------------------------------------

-- "Your skill in %s has increased to %d." Weapon skills use the same string.
function ns.OnSkillMessage(message)
  message = Text(message)
  if not message then
    return
  end
  local pattern, order = ns.GlobalPattern("SKILL_RANK_UP", 2)
  local args = pattern and ns.MatchMessage(message, pattern, order)
  if args and args[1] then
    ns.Add("skillUps")
    ns.AddKeyed("skillNames", args[1])
  end
end

-- Reputation ------------------------------------------------------------------

-- "Reputation with %s increased by %d." The game sometimes adds a bonus to the end of the line, so
-- the end isn't required.
function ns.OnReputationMessage(message)
  message = Text(message)
  if not message then
    return
  end
  local pattern, order = ns.GlobalPattern("FACTION_STANDING_INCREASED", 2, true)
  local args = pattern and ns.MatchMessage(message, pattern, order)
  local metric, names = "repGained", "repGainedBy"
  if not args then
    pattern, order = ns.GlobalPattern("FACTION_STANDING_DECREASED", 2, true)
    args = pattern and ns.MatchMessage(message, pattern, order)
    metric, names = "repLost", "repLostBy"
  end
  local amount = args and tonumber(args[2])
  if args and args[1] and amount and amount > 0 then
    ns.Add(metric, amount)
    ns.AddKeyed(names, args[1], amount)
  end
end

-- Duels ---------------------------------------------------------------------

-- A duel's end is printed for everyone nearby: count it only when the player is the winner or the
-- loser. Both strings are "%1$s ... %2$s": argument 1 is the winner, 2 the loser. 🎮 (check 97)
function ns.OnDuelMessage(message)
  message = Text(message)
  if not message then
    return
  end
  local pattern, order = ns.GlobalPattern("DUEL_WINNER_KNOCKOUT", 2)
  local args = pattern and ns.MatchMessage(message, pattern, order)
  if not args then
    pattern, order = ns.GlobalPattern("DUEL_WINNER_RETREAT", 2)
    args = pattern and ns.MatchMessage(message, pattern, order)
  end
  if not args then
    return
  end
  local won = ns.IsPlayerName(args[1])
  if won or ns.IsPlayerName(args[2]) then
    ns.Add("duels")
    if won then
      ns.Add("duelsWon")
    end
  end
end

-- Reading breakdowns ------------------------------------------------------------

-- Rows for a row that opens by name: { label, value }, biggest first. statKey is the saved table
-- ("skillNames"); one character, or all characters added up (charKey nil). labelOf turns a saved
-- name into the text shown (default: as saved).
function ns.BreakdownRows(charKey, statKey, labelOf)
  local totals = {}
  local function Take(char)
    local t = type(char) == "table" and type(char.stats) == "table" and char.stats[statKey]
    for name, amount in pairs(type(t) == "table" and t or {}) do
      totals[name] = (totals[name] or 0) + amount
    end
  end
  if charKey then
    Take(ns.LookupChar(charKey))
  else
    for _, char in pairs(CountlessDB.chars) do
      Take(char)
    end
  end
  local entries = {}
  for name, amount in pairs(totals) do
    entries[#entries + 1] = { name = name, amount = amount }
  end
  table.sort(entries, function(a, b)
    if a.amount ~= b.amount then
      return a.amount > b.amount
    end
    return a.name < b.name
  end)
  local rows = {}
  for i, entry in ipairs(entries) do
    rows[i] = { label = labelOf and labelOf(entry.name) or entry.name, value = ns.FormatNumber(entry.amount) }
  end
  return rows
end

-- How a loot quality key is shown: "Epic", from the game's own quality names.
function ns.QualityName(key)
  local text = _G["ITEM_QUALITY" .. tostring(key) .. "_DESC"]
  if type(text) == "string" then
    return text
  end
  return key == "unknown" and "Unknown" or tostring(key)
end
