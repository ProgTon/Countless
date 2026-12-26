-- SavedVariables: defaults and migration. No UI.
--
-- Account-wide (CountlessDB):
--   schemaVersion = number
--   settings = { minimap = LibDBIcon table, window = position,
--     hideEmpty = boolean (the window hides stats with no value),
--     summary = { metric id, ... } (up to 8, the summary page's stats; nil: the default pick),
--     inspectSummary = the same for inspected players, only stats the game has for them }
--   chars = { [player GUID] = { guid, name, realm, ruleset, class (file name, e.g. "MAGE"), level, stats,
--     game, since, sinceTime, history, deathLog } }
--     name = first name and surname ("First Last"; Forever characters have both).
--     ruleset = "Normal", "PvP", "Roleplay" or "Roleplay PvP", the names on Forever's ruleset
--       choice screen (ns.Ruleset); nil if unknown.
--     Keyed by GUID, not name, so a deleted character's stats never go to a new character
--     with the same name. Older versions keyed entries "First-Realm" (first name only); the
--     first character with that first name and realm to log in takes the entry over.
--     stats = { [metric id] = number, or { [name] = count } for "keyed" metrics (Metrics.lua) }
--     game = { [metric id] = number, or { [name] = count } }: the game's own statistics
--       (GameStats.lua), lifetime numbers shown instead of Countless's count where present.
--       sessionTime here is the /played total (Tracker.lua).
--     since = { [metric id] = time() this character started counting it }. Set at login for
--       every metric without one, so a metric added in a later version gets that version's
--       date: the window can say the count doesn't go back further.
--     history = { ["YYYY-MM-DD"] = { time, own, played, level, version } }: one entry per day,
--       at the first login that day (Tracker.lua RecordLogin): time(), Countless's own time
--       logged in then, the /played total then (filled in when it arrives), level, addon
--       version. Lets later features place any date in played time (time per level, coverage).
--     deathLog = { { time, level, zone, subzone, instance }, ... }: the last 20 deaths, oldest
--       first (Deaths.lua). A `cause` field is reserved for later (what killed the character).
--     sinceTime = { [metric id] = Countless's own time logged in (stats.sessionTime) when the
--       character started counting it }, for "coverage": the share of the character's /played
--       time the stat has been counted for (ns.GetCoverage). Metrics that started with
--       sessionTime get 0; ones added later before sinceTime existed have none (no coverage).
--     Every character lives here, so the window can show any character or all of them.
-- Per character (CountlessCharDB): tracking state that only matters while this character
-- plays, never shown as a stat.
--   schemaVersion = number
--   session = { start = time(), counted = seconds already added to sessionTime }
--   instanceID = the instance the character is in (nil outside), so a /reload or a login
--     inside the same instance isn't counted as entering it again
--   leftDeadFrom = the instance the character left dead (released outside): going back in is a
--     corpse run, not a new entry
--   playedAt = time() the /played total (game.sessionTime) was last brought up to date
--   dead = true while a counted death isn't over, so the game sending it again doesn't count
--   meter = what was counted per damage meter session (Damage.lua)
--   lootDrops = the last 50 loot roll drops counted (LootRolls.lua)
--   gathered = the last 20 each of veins, herbs, corpses and chests counted, "stat GUID" (Tracker.lua)
--   (each character in chars also has openedKinds = { ["o<object ID>" or "i<item ID>"] = { count, name } })
--   chestsLeft = the GUIDs of the last 20 chests closed with loot left in them (Tracker.lua)
local _, ns = ...

ns.SCHEMA_VERSION = 5

-- The damage meter totals that 1.0.0-beta.1 could count again after a login (schema 2 starts them
-- over). "Most damage in one fight" is a maximum, so it couldn't grow that way.
local RECOUNTED = { "damageDone", "healingDone", "absorbs", "interrupts", "dispels", "damageTaken",
  "avoidableDamage", "overkill", "spellDamage" }
-- Before schema 3 "Chests and boxes opened" didn't count chests: it starts over, so "counted since" is right.
local OPENED = { "containersOpened" }

local ACCOUNT_DEFAULTS = {
  settings = {
    minimap = { hide = false }, -- LibDBIcon position and visibility
    window = {}, -- stats window position: point, relativePoint, x, y
    hideEmpty = false, -- the window hides stats with no value ("--")
  },
  chars = {},
}

local CHAR_DEFAULTS = {
  session = {},
}

-- Adds missing keys from defaults without overwriting saved values.
local function ApplyDefaults(target, defaults)
  for k, v in pairs(defaults) do
    if type(v) == "table" then
      if type(target[k]) ~= "table" then
        target[k] = {}
      end
      ApplyDefaults(target[k], v)
    elseif target[k] == nil then
      target[k] = v
    end
  end
end

-- Every character starts these stats over, with a new "counted since".
local function StartOver(db, ids)
  for _, char in pairs(db.chars) do
    for _, field in ipairs({ "stats", "since", "sinceTime" }) do
      if type(char) == "table" and type(char[field]) == "table" then
        for _, id in ipairs(ids) do
          char[field][id] = nil
        end
      end
    end
  end
end

-- Schema 4 (never released) counted every opening in "Chests and boxes opened" and each chest once in
-- a "unique" stat: that one is now "opened", and the openings above it are "reopened".
local function SplitReopened(db)
  for _, char in pairs(db.chars) do
    local stats = type(char) == "table" and char.stats
    local once = type(stats) == "table" and stats.uniqueContainers
    if once then
      local again = (stats.containersOpened or 0) - once
      stats.containersOpened = once
      if again > 0 then
        stats.containersReopened = again
        -- Counted since the openings they were part of, not since the next login.
        for _, field in ipairs({ "since", "sinceTime" }) do
          if type(char[field]) == "table" then
            char[field].containersReopened = char[field].containersOpened
          end
        end
      end
    end
    for _, field in ipairs({ "stats", "since", "sinceTime" }) do
      if type(char) == "table" and type(char[field]) == "table" then
        char[field].uniqueContainers = nil
      end
    end
  end
  -- A Dashboard pick of the unique stat moves to "opened", unless that's picked already.
  for _, set in ipairs({ "summary", "inspectSummary" }) do
    local picks = type(db.settings) == "table" and db.settings[set]
    if type(picks) == "table" then
      local picked = {}
      for _, id in ipairs(picks) do
        picked[id] = true
      end
      for i = #picks, 1, -1 do
        if picks[i] == "uniqueContainers" then
          if picked.containersOpened then
            table.remove(picks, i)
          else
            picks[i] = "containersOpened"
          end
        end
      end
    end
  end
end

-- Upgrades saved data from older versions. Add a step for each SCHEMA_VERSION bump.
local function Migrate(db)
  local from = db.schemaVersion or ns.SCHEMA_VERSION
  -- The character data: what the meter already lists isn't new. Also at the first load ever
  -- (no version yet), which may be a /reload after installing while playing.
  if db == CountlessCharDB and (from < 2 or not db.schemaVersion) then
    ns.MeterFreshLogin()
  end
  if type(db.chars) == "table" then -- the account data
    if from < 2 then
      StartOver(db, RECOUNTED)
    end
    if from < 3 then
      StartOver(db, OPENED)
    elseif from == 4 then
      SplitReopened(db)
    end
  end
  db.schemaVersion = math.max(from, ns.SCHEMA_VERSION)
end

-- Called on ADDON_LOADED, when SavedVariables are available.
function ns.InitDB()
  CountlessDB = CountlessDB or {}
  CountlessCharDB = CountlessCharDB or {}
  Migrate(CountlessDB)
  Migrate(CountlessCharDB)
  ApplyDefaults(CountlessDB, ACCOUNT_DEFAULTS)
  ApplyDefaults(CountlessCharDB, CHAR_DEFAULTS)
end

-- The player's first name and surname, "First Last". On Forever, UnitName's second value is
-- the surname (Retail returns the realm there, nil for "player"; seen in game 2026-12-16:
-- "Plutonius", "Forever"). Without a surname, just the first name. Don't compare it with the
-- realm: a surname can be the same word as the realm name.
local function PlayerName()
  local first, surname = UnitName("player")
  if type(surname) == "string" and surname ~= "" then
    return first .. " " .. surname, first
  end
  return first, first
end

-- The character's ruleset, read from the game rules and named like the game's ruleset choice
-- screen: "Roleplay PvP", "PvP", "Roleplay", or "Normal" when none of those is active
-- ("Hardcore" too, though Forever offers none yet). Seen in game 2026-12-16: on Normal the
-- hardcore, PvP and RP rules were all false; on PvP only the PvP rule, on Roleplay only the RP
-- rule; on Roleplay PvP both. nil if the game rules can't be read.
function ns.Ruleset()
  local rules = C_GameRules
  local gameRule = Enum and Enum.GameRule
  if type(rules) ~= "table" or type(rules.IsGameRuleActive) ~= "function" or type(gameRule) ~= "table" then
    return nil
  end
  if rules.IsHardcoreActive and rules.IsHardcoreActive() then
    return "Hardcore"
  end
  local pvp = gameRule.PvPRuleset and rules.IsGameRuleActive(gameRule.PvPRuleset)
  local rp = gameRule.RPRuleset and rules.IsGameRuleActive(gameRule.RPRuleset)
  if pvp and rp then
    return "Roleplay PvP"
  elseif pvp then
    return "PvP"
  elseif rp then
    return "Roleplay"
  end
  return "Normal"
end

-- Saves a character's level, and its lifetime level-ups: every Forever character starts at
-- level 1 (no boosts), so level - 1 is exact. Kept with the game's values (char.game), so the
-- window shows it like them.
function ns.SetLevel(char, level)
  if type(level) ~= "number" or level < 1 then
    return
  end
  char.level = level
  if type(char.game) ~= "table" then
    char.game = {}
  end
  char.game.levelUps = level - 1
end

-- Called on PLAYER_LOGIN, when the character's name and realm are known. Sets ns.charKey and
-- ns.char (this character's entry in CountlessDB.chars), creating the entry the first time.
function ns.InitCharacter()
  local chars = CountlessDB.chars
  local realm = GetRealmName()
  local name, first = PlayerName()
  local oldKey = first .. "-" .. realm -- the key older versions used
  local key = UnitGUID("player") or (name .. "-" .. realm)
  local char = chars[key]
  if type(char) ~= "table" and key ~= oldKey and type(chars[oldKey]) == "table" then
    -- Saved by a version that keyed characters by name: move it to this character's GUID. Any
    -- other character with the same name and realm then starts its own entry.
    char = chars[oldKey]
    chars[oldKey] = nil
    chars[key] = char
  end
  if type(char) ~= "table" then
    char = {}
    chars[key] = char
  end
  char.guid, char.name, char.realm = UnitGUID("player"), name, realm
  char.ruleset = ns.Ruleset() or char.ruleset
  local _, classFile = UnitClass("player")
  char.class = classFile
  ns.SetLevel(char, UnitLevel("player"))
  -- Characters saved by older versions get theirs from their saved level.
  for _, other in pairs(chars) do
    if type(other) == "table" and not (type(other.game) == "table" and other.game.levelUps) then
      ns.SetLevel(other, other.level)
    end
  end
  if type(char.stats) ~= "table" then
    char.stats = {}
  end
  if type(char.since) ~= "table" then
    char.since = {}
  end
  if type(char.sinceTime) ~= "table" then
    char.sinceTime = {}
  end
  local now = time()
  local counted = type(char.stats.sessionTime) == "number" and char.stats.sessionTime or 0
  local sessionSince = char.since.sessionTime -- when time logged in started counting
  -- The total of emotes came after the count per emote: start it at what those add up to, counted
  -- since the same moment.
  if char.since.emotesUsed == nil and type(char.stats.emotes) == "table" then
    local used = 0
    for _, count in pairs(char.stats.emotes) do
      used = used + count
    end
    char.stats.emotesUsed = used
    char.since.emotesUsed, char.sinceTime.emotesUsed = char.since.emotes, char.sinceTime.emotes
  end
  for _, metric in ipairs(ns.METRICS) do
    local id = metric.id
    if char.since[id] == nil then
      char.since[id] = now
      char.sinceTime[id] = counted
    elseif char.sinceTime[id] == nil and sessionSince and char.since[id] <= sessionSince then
      char.sinceTime[id] = 0 -- counted from the start, like time logged in
    end
  end
  -- Movement counting started now (Movement.lua): the time on flight paths is older, so remember
  -- what it was, to work out the time standing still from the same moment.
  if char.stats.movementFrom == nil then
    char.stats.movementFrom = type(char.stats.timeOnFlights) == "number" and char.stats.timeOnFlights or 0
  end
  ns.charKey, ns.char = key, char
end

-- Removes a character's stats. The logged-in character can't be removed (its stats are
-- still being counted). Returns true if a character was removed.
function ns.RemoveCharacter(key)
  if key == ns.charKey or CountlessDB.chars[key] == nil then
    return false
  end
  CountlessDB.chars[key] = nil
  return true
end
