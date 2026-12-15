-- SavedVariables: defaults and migration. No UI.
--
-- Account-wide (CountlessDB):
--   schemaVersion = number
--   settings = { debugMode = boolean }
-- Per character (CountlessCharDB):
--   schemaVersion = number
local _, ns = ...

ns.SCHEMA_VERSION = 1

local ACCOUNT_DEFAULTS = {
  settings = {
    debugMode = false,
    minimap = { hide = false }, -- LibDBIcon position and visibility
  },
}

local CHAR_DEFAULTS = {}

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
