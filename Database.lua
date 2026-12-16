-- SavedVariables: defaults and migration. No UI.
--
-- Account-wide (CountlessDB):
--   schemaVersion = number
--   settings = { debugMode = boolean, minimap = LibDBIcon table, window = position }
--   chars = { ["Name-Realm"] = { name, realm, class (file name, e.g. "MAGE"), level, stats, since } }
--     stats = { [metric id] = number, or { [name] = count } for "keyed" metrics (Metrics.lua) }
--     game = { [metric id] = number, or { [name] = count } }: the game's own statistics
--       (GameStats.lua), lifetime numbers shown instead of Countless's count where present.
--       sessionTime here is the /played total (Tracker.lua).
--     since = { [metric id] = time() this character started counting it }. Set at login for
--       every metric without one, so a metric added in a later version gets that version's
--       date: the window can say the count doesn't go back further.
--     Every character lives here, so the window can show any character or all of them.
-- Per character (CountlessCharDB): tracking state that only matters while this character
-- plays, never shown as a stat.
--   schemaVersion = number
--   session = { start = time(), counted = seconds already added to sessionTime }
--   instanceID = the instance the character is in (nil outside), so a /reload or a login
--     inside the same instance isn't counted as entering it again
--   playedAt = time() the /played total (game.sessionTime) was last brought up to date
local _, ns = ...

ns.SCHEMA_VERSION = 1

local ACCOUNT_DEFAULTS = {
  settings = {
    debugMode = false,
    minimap = { hide = false }, -- LibDBIcon position and visibility
    window = {}, -- stats window position: point, relativePoint, x, y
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

-- Upgrades saved data from older versions. Add a step for each SCHEMA_VERSION bump.
local function Migrate(db)
  local from = db.schemaVersion or ns.SCHEMA_VERSION
  -- if from < 2 then ... end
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

-- Called on PLAYER_LOGIN, when the character's name and realm are known. Sets ns.charKey and
-- ns.char (this character's entry in CountlessDB.chars), creating the entry the first time.
function ns.InitCharacter()
  local name = UnitName("player")
  local realm = GetRealmName()
  local key = name .. "-" .. realm
  local char = CountlessDB.chars[key]
  if type(char) ~= "table" then
    char = {}
    CountlessDB.chars[key] = char
  end
  char.name, char.realm = name, realm
  local _, classFile = UnitClass("player")
  char.class = classFile
  char.level = UnitLevel("player")
  if type(char.stats) ~= "table" then
    char.stats = {}
  end
  if type(char.since) ~= "table" then
    char.since = {}
  end
  local now = time()
  for _, metric in ipairs(ns.METRICS) do
    char.since[metric.id] = char.since[metric.id] or now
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
