-- What Countless counts: the list of metrics, and the functions that change and read them.
-- No events here (Tracker.lua counts) and no UI.
--
-- Each metric has:
--   id       key in a character's stats table (and game table, see below)
--   category, section, label   where and how the window shows it
--   kind     "sum"   a number; all characters: added up
--            "max"   a record; all characters: the highest, and whose it is
--            "keyed" { [name] = count }; all characters: merged, counts added up
--   format   "number", "money" (copper) or "time" (seconds)
--   game     the game's own statistic for it (an ID for GetStatistic), read by GameStats.lua
--            into the character's game table. Where the game has a value, the window shows
--            it: a lifetime number, from before Countless was installed.
--   gameOnly true if Countless can't count it itself (kills: the combat log is closed).
--   gameSource  where the game's value comes from, for the tooltip, if not the statistics
--            (Time logged in: /played, read by Tracker.lua).
--   language "english" if it only works in an English game client (it matches English names);
--            "names" if it stores names in the client's language (zones). The window's tooltip
--            says so. Metrics without it work the same in every language.
local _, ns = ...

local function M(id, category, section, label, kind, format, game)
  return { id = id, category = category, section = section, label = label, kind = kind, format = format, game = game }
end

-- Only from the game's statistics.
local function G(id, category, section, label, kind, format, game)
  local metric = M(id, category, section, label, kind, format, game)
  metric.gameOnly = true
  return metric
end

-- Game statistic IDs: the ones that had a value on Forever (docs/game-statistics.md).
ns.METRICS = {
  M("logins", "Character", "Sessions", "Logins", "sum"),
  M("reloads", "Character", "Sessions", "UI reloads", "sum"),
  M("loadingScreens", "Character", "Sessions", "Loading screens", "sum"),
  M("timesCamped", "Character", "Sessions", "Times camped", "sum", nil, 64222),
  M("levelUps", "Character", "Experience", "Level-ups", "sum"),
  M("xp", "Character", "Experience", "Experience gained", "sum"),
  M("spellsLearned", "Character", "Experience", "Spells learned", "sum"),
  M("gearChanges", "Character", "Appearance", "Gear slots changed", "sum"),
  M("barberVisits", "Character", "Appearance", "Barber shop visits", "sum"),
  M("hearthBinds", "Character", "Other", "Hearthstone bound", "sum"),
  M("screenshots", "Character", "Other", "Screenshots taken", "sum"),

  M("moneyEarned", "Wealth", "Gold", "Gold earned", "sum", "money"),
  M("moneySpent", "Wealth", "Gold", "Gold spent", "sum", "money"),
  M("mostMoney", "Wealth", "Gold", "Most gold owned", "max", "money", 334),
  G("goldAcquired", "Wealth", "Income", "Total gold acquired", "sum", "money", 328),
  G("goldLooted", "Wealth", "Income", "Gold looted", "sum", "money", 333),
  G("goldFromQuests", "Wealth", "Income", "Gold from quest rewards", "sum", "money", 326),
  G("goldFromVendors", "Wealth", "Income", "Gold from vendors", "sum", "money", 921),
  G("goldOnTravel", "Wealth", "Spending", "Gold spent on travel", "sum", "money", 1146),
  G("goldOnPostage", "Wealth", "Spending", "Gold spent on postage", "sum", "money", 1148),
  G("auctionPurchases", "Wealth", "Auction house", "Auction purchases", "sum", nil, 330),
  G("biggestBid", "Wealth", "Auction house", "Most expensive bid", "max", "money", 331),

  M("lootWindows", "Loot", "Loot", "Loot windows opened", "sum"),
  M("containersOpened", "Loot", "Loot", "Things opened", "sum"),
  M("currencyRewards", "Loot", "Loot", "Currency rewards", "sum"),
  M("rollsNeed", "Loot", "Group loot", "Need rolls", "sum"),
  M("rollsGreed", "Loot", "Group loot", "Greed rolls", "sum"),
  M("rollsDisenchant", "Loot", "Group loot", "Disenchant rolls", "sum"),
  M("rollsPass", "Loot", "Group loot", "Passed on loot", "sum"),
  M("itemsDestroyed", "Loot", "Items", "Items destroyed", "sum"),

  M("zoneChanges", "Travel", "Zones", "Zone changes", "sum"),
  M("zones", "Travel", "Zones", "Zones visited", "keyed"),
  G("flights", "Travel", "Getting around", "Flight paths taken", "sum", nil, 349),
  G("hearthstones", "Travel", "Getting around", "Times hearthed", "sum", nil, 353),
  G("magePortals", "Travel", "Getting around", "Mage portals taken", "sum", nil, 350),
  M("mountsSummoned", "Travel", "Getting around", "Mounts summoned", "sum"),
  M("jumps", "Travel", "Movement", "Jumps", "sum"),
  M("circlesRun", "Travel", "Movement", "Circles run", "sum"),
  M("circlesInARow", "Travel", "Movement", "Most circles in a row", "max"),

  M("fights", "Combat", "Fights", "Fights", "sum"),
  M("combatTime", "Combat", "Fights", "Time in combat", "sum", "time"),
  M("longestFight", "Combat", "Fights", "Longest fight", "max", "time"),
  M("lossOfControl", "Combat", "Fights", "Times crowd-controlled", "sum"),
  G("kills", "Combat", "Kills", "Total kills", "sum", nil, 1197),
  G("xpKills", "Combat", "Kills", "Kills that gave experience or honor", "sum", nil, 1198),
  G("creatureKills", "Combat", "Kills", "Creatures killed", "sum", nil, 107),
  G("critterKills", "Combat", "Kills", "Critters killed", "sum", nil, 108),
  G("creatureTypes", "Combat", "Kills", "Creature types killed", "max", nil, 1337),
  G("killingBlows", "Combat", "Kills", "Killing blows", "sum", nil, 1487),
  G("worldKillingBlows", "Combat", "Kills", "Killing blows in the world", "sum", nil, 1488),
  -- From GetPVPLifetimeStats (GameStats.lua), not GetStatistic.
  G("honorKills", "Combat", "PvP", "Honorable kills", "sum"),

  M("deaths", "Deaths", "Deaths", "Deaths", "sum", nil, 60),
  M("instanceDeaths", "Deaths", "Deaths", "Deaths in instances", "sum"),
  M("deathZones", "Deaths", "Deaths", "Zones died in", "keyed"),
  M("spiritReleases", "Deaths", "Coming back", "Spirit releases", "sum"),
  M("resurrectOffers", "Deaths", "Coming back", "Resurrections offered", "sum"),

  M("questsAccepted", "Quests", "Quests", "Quests accepted", "sum"),
  M("questsCompleted", "Quests", "Quests", "Quests completed", "sum", nil, 98),
  G("questsAbandoned", "Quests", "Quests", "Quests abandoned", "sum", nil, 94),

  M("instancesEntered", "Dungeons and raids", "Instances", "Instances entered", "sum"),
  M("instances", "Dungeons and raids", "Instances", "Instances", "keyed"),
  -- Going back into the instance after dying in it and releasing outside (Tracker.lua).
  M("corpseRuns", "Dungeons and raids", "Instances", "Corpse runs back in", "sum"),
  G("dungeonsEntered", "Dungeons and raids", "Instances", "5-player dungeons entered", "sum", nil, 932),
  M("dungeonFinderGroups", "Dungeons and raids", "Instances", "Dungeon finder groups", "sum"),
  M("dungeonFinderDone", "Dungeons and raids", "Instances", "Dungeon finder dungeons completed", "sum"),
  M("readyChecks", "Dungeons and raids", "Instances", "Ready checks", "sum"),
  M("bossFights", "Dungeons and raids", "Bosses", "Boss fights", "sum"),
  M("bossWins", "Dungeons and raids", "Bosses", "Boss fights won", "sum"),
  M("bossWipes", "Dungeons and raids", "Bosses", "Boss fights lost", "sum"),
  -- Every "<Boss> kills (<Instance>)" statistic, collected by name (GameStats.lua).
  G("bossKills", "Dungeons and raids", "Bosses", "Different bosses killed", "keyed"),

  G("food", "Consumables", "Consumables", "Food eaten", "sum", nil, 347),
  G("drinks", "Consumables", "Consumables", "Beverages consumed", "sum", nil, 346),
  G("healthPotions", "Consumables", "Consumables", "Health potions consumed", "sum", nil, 345),
  G("manaPotions", "Consumables", "Consumables", "Mana potions consumed", "sum", nil, 922),
  G("elixirs", "Consumables", "Consumables", "Elixirs consumed", "sum", nil, 923),

  M("groupsJoined", "Social", "Groups", "Groups joined", "sum"),
  M("partyInvites", "Social", "Groups", "Group invites received", "sum"),
  M("whispersReceived", "Social", "Chat", "Whispers received", "sum"),
  M("whispersSent", "Social", "Chat", "Whispers sent", "sum"),
  M("guildMessagesSent", "Social", "Chat", "Guild messages sent", "sum"),
  M("trades", "Social", "Trading", "Trade windows opened", "sum"),
  M("tradesCompleted", "Social", "Trading", "Trades completed", "sum"),
  M("tradesCancelled", "Social", "Trading", "Trades cancelled", "sum"),

  M("sessionTime", "Time", "Sessions", "Time logged in", "sum", "time"),
  M("longestSession", "Time", "Sessions", "Longest session", "max", "time"),
  -- Seconds per day / hour / weekday (local time): the count is how many, the tooltip the most.
  M("playDays", "Time", "When you play", "Days played", "keyed", "time"),
  M("playHours", "Time", "When you play", "Hours of the day played", "keyed", "time"),
  M("playWeekdays", "Time", "When you play", "Weekdays played", "keyed", "time"),
}

ns.METRIC_BY_ID = {}
for _, m in ipairs(ns.METRICS) do
  m.format = m.format or "number"
  ns.METRIC_BY_ID[m.id] = m
end
ns.METRIC_BY_ID.sessionTime.gameSource = "/played"
ns.METRIC_BY_ID.honorKills.gameSource = "the game's PvP stats"
ns.METRIC_BY_ID.deathZones.language = "names" -- zone names in the client's language
ns.METRIC_BY_ID.bossKills.language = "english" -- "<Boss> kills (<Instance>)" statistic names
ns.METRIC_BY_ID.zones.language = "names"
ns.METRIC_BY_ID.instances.language = "names"

-- True in an English game client (enUS, enGB). Unknown (no GetLocale) counts as English.
function ns.IsEnglishClient()
  local locale = GetLocale and GetLocale()
  return locale == nil or locale:sub(1, 2) == "en"
end
ns.METRIC_BY_ID.levelUps.gameSource = "the character's level" -- Database.lua: ns.SetLevel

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

-- A character's value for a metric: the game's lifetime number where it has one, otherwise
-- what Countless counted. The second value is true if it came from the game.
local function CharValue(char, metric, ownOnly)
  local v
  if not ownOnly and type(char.game) == "table" then
    v = char.game[metric.id]
  end
  if v ~= nil then
    return v, true
  end
  return char.stats and char.stats[metric.id], false
end

-- A character by key: one of CountlessDB.chars, or the compared player (ns.COMPARED_KEY: a
-- session-only entry that has only game statistics, see GameStats.lua).
function ns.LookupChar(key)
  if key == ns.COMPARED_KEY then
    return ns.compared and ns.compared.char
  end
  return CountlessDB.chars[key]
end

local function Collect(charKey, id, ownOnly)
  local metric = ns.METRIC_BY_ID[id]
  if charKey then
    local char = ns.LookupChar(charKey)
    if not char then
      return nil
    end
    local v, fromGame = CharValue(char, metric, ownOnly)
    return v, nil, fromGame
  end
  local total, holder, anyGame
  for _, char in pairs(CountlessDB.chars) do
    local v, fromGame = CharValue(char, metric, ownOnly)
    if v ~= nil then
      anyGame = anyGame or fromGame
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
  return total, holder, anyGame or false
end

-- charKey = a key of CountlessDB.chars, or nil for all characters together.
-- Returns the value (number, or a { [name] = count } table for "keyed"; nil if never counted),
-- for a "max" metric over all characters the name of the character holding the record, and
-- true if (some of) it came from the game's statistics.
function ns.GetStat(charKey, id)
  return Collect(charKey, id, false)
end

-- Only what Countless counted itself, ignoring the game's statistics. Same returns.
function ns.GetOwnStat(charKey, id)
  return Collect(charKey, id, true)
end

-- When counting a metric started (a time() value), for the window's "counted since".
-- charKey = a key of CountlessDB.chars, or nil for all characters: then the earliest start,
-- and as a second value the latest (later than the first if some characters started later).
-- nil if no character has started counting it.
function ns.GetSince(charKey, id)
  if charKey then
    local char = ns.LookupChar(charKey)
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

-- Coverage: the share (0 to 1) of /played time a stat has been counted for, from Countless's
-- own time logged in since the stat started (sinceTime) over the /played total. For all
-- characters (charKey nil), summed over the characters that have both. nil if unknown.
function ns.GetCoverage(charKey, id)
  local counted, played = 0, 0
  local function Add(char)
    local start = type(char.sinceTime) == "table" and char.sinceTime[id]
    local total = type(char.game) == "table" and char.game.sessionTime
    if start and type(total) == "number" and total > 0 then
      local own = type(char.stats) == "table" and char.stats.sessionTime or 0
      counted = counted + math.max(0, own - start)
      played = played + total
    end
  end
  if charKey then
    local char = ns.LookupChar(charKey)
    if char then
      Add(char)
    end
  else
    for _, char in pairs(CountlessDB.chars) do
      Add(char)
    end
  end
  if played <= 0 then
    return nil
  end
  return math.min(1, counted / played)
end

-- Coverage as text: "50%", "<1%" for a little, "100%".
function ns.FormatCoverage(share)
  local percent = math.floor(share * 100 + 0.5)
  if percent == 0 and share > 0 then
    return "<1%"
  end
  return percent .. "%"
end

-- Number of names in a "keyed" value (e.g. how many different zones).
function ns.CountKeys(t)
  local n = 0
  for _ in pairs(t or {}) do
    n = n + 1
  end
  return n
end
