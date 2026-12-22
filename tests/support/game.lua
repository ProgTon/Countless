-- The parts of the game Countless reads, faked for tests. Load it after wowstub.lua:
--   local game = dofile("tests/support/game.lua")
-- Tests change the returned table, then fire events.
local game = {
  guid = "Player-1-0000000A",
  name = "Prixzy",
  surname = "Ashveil", -- UnitName's second value on Forever
  realm = "Forever",
  pvp = false, -- the ruleset's game rules
  rp = false,
  hardcore = false,
  level = 10,
  xp = 100,
  xpMax = 1000,
  money = 5000,
  zone = "Elwynn Forest",
  subzone = "", -- GetSubZoneText
  inInstance = false,
  instanceName = "",
  instanceID = 0,
  dead = false, -- dead or a ghost
  mounted = false,
  onTaxi = false,
  afk = false,
  resting = false,
  falling = false,
  swimming = false,
  flying = false,
  inVehicle = false,
  ghost = false,
  honorKills = 0,
  -- UnitPosition and GetPlayerFacing; nil like inside an instance
  posX = 0,
  posY = 0,
  mapID = 0,
  facing = 0,
  serverTime = nil, -- GetServerTime; nil: the stub's clock
}
function GetServerTime()
  return game.serverTime or time()
end
function UnitIsDeadOrGhost()
  return game.dead
end
function UnitIsAFK()
  return game.afk
end
function IsResting()
  return game.resting
end
function IsMounted()
  return game.mounted
end
function UnitOnTaxi()
  return game.onTaxi
end
function IsFalling()
  return game.falling
end
function IsSwimming()
  return game.swimming
end
function IsFlying()
  return game.flying
end
function UnitInVehicle()
  return game.inVehicle
end
function JumpOrAscendStart() end
function UnitIsGhost()
  return game.ghost
end
-- No target by default (tests/test_compare.lua fakes one).
function UnitExists()
  return false
end
function UnitIsPlayer()
  return false
end
function UnitIsUnit()
  return false
end
function InCombatLockdown()
  return false
end
function GetPVPLifetimeStats()
  return game.honorKills, 0
end
function RollOnLoot() end
function DeleteCursorItem() end
function UnitName()
  return game.name, game.surname
end
function UnitGUID()
  return game.guid
end
function GetRealmName()
  return game.realm
end
Enum = Enum or {}
Enum.GameRule = { HardcoreRuleset = 10, PvPRuleset = 213, RPRuleset = 214 }
C_GameRules = {
  IsHardcoreActive = function()
    return game.hardcore
  end,
  IsGameRuleActive = function(rule)
    if rule == Enum.GameRule.PvPRuleset then
      return game.pvp
    elseif rule == Enum.GameRule.RPRuleset then
      return game.rp
    end
    return false
  end,
}
function UnitClass()
  return "Mage", "MAGE", 8
end
function UnitLevel()
  return game.level
end
function UnitXP()
  return game.xp
end
function UnitXPMax()
  return game.xpMax
end
function GetMoney()
  return game.money
end
function GetZoneText()
  return game.zone
end
function GetSubZoneText()
  return game.subzone
end
function IsInInstance()
  if game.inInstance then
    return true, "party"
  end
  return false, "none"
end
function GetInstanceInfo()
  return game.instanceName, game.inInstance and "party" or "none", 1, "Normal", 5, 0, false, game.instanceID, 5
end

function UnitPosition()
  return game.posY, game.posX, 0, game.mapID
end
function GetPlayerFacing()
  return game.facing
end
C_Timer = {
  pending = {},
  -- Runs nothing by itself: tests call C_Timer.RunPending() to run what's due.
  After = function(_, fn)
    table.insert(C_Timer.pending, fn)
  end,
  RunPending = function()
    local due = C_Timer.pending
    C_Timer.pending = {}
    for _, fn in ipairs(due) do
      fn()
    end
  end,
}
C_ClassColor = {
  GetClassColor = function(classFile)
    if classFile == "MAGE" then
      return { r = 0.25, g = 0.78, b = 0.92 }
    end
  end,
}

return game
