-- The game's own statistics (Achievements -> Statistics), read into the character's game table:
-- lifetime numbers, some from before Countless was installed, and some Countless can't count
-- itself (kills: the combat log is closed). Which statistic feeds which metric: the game field
-- in Metrics.lua. Read at login, at logout and when the window opens; never in an event that
-- fires often.
local _, ns = ...

-- Statistic ID -> metric, for the metrics with a game field.
local BY_STAT = {}
for _, metric in ipairs(ns.METRICS) do
  if type(metric.game) == "number" then
    BY_STAT[metric.game] = metric
  end
end

local COIN_COPPER = { gold = 10000, silver = 100, copper = 1 }

-- GetStatistic text -> number, or nil when there's no value ("--", empty, secret).
--   "2966" -> 2966      "1,363 (Humanoid)" -> 1363 (the name is dropped)
--   money (isMoney): coin icons "30|T...GoldIcon...|t 86|T...SilverIcon...|t ..." -> copper;
--   without icons the numbers are read right to left as copper, silver, gold ("77 40" = 77s 40c).
function ns.ParseStatistic(text, isMoney)
  if not ns.IsReadable(text) or type(text) ~= "string" then
    return nil
  end
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  if isMoney then
    local copper, found = 0, false
    for amount, texture in text:gmatch("([%d,%.]+)%s*|T([^|]+)|t") do
      local tex = texture:lower()
      for coin, value in pairs(COIN_COPPER) do
        if tex:find(coin, 1, true) then
          copper = copper + tonumber((amount:gsub("[,%.]", ""))) * value
          found = true
        end
      end
    end
    if found then
      return copper
    end
    local numbers = {}
    for amount in text:gsub("|T[^|]*|t", " "):gmatch("%d+") do
      numbers[#numbers + 1] = tonumber(amount)
    end
    if #numbers == 0 or #numbers > 3 then
      return nil
    end
    local scale = 1
    for k = #numbers, 1, -1 do
      copper = copper + numbers[k] * scale
      scale = scale * 100
    end
    return copper
  end
  -- Digits with thousands separators (",", "." or a space), up to the first other character.
  local digits = text:match("^%s*(%d[%d,%. ]*)")
  return digits and tonumber((digits:gsub("[^%d]", "")))
end

-- Reads every statistic once through getStat (GetStatistic for this character,
-- GetComparisonStatistic for an inspected player) into the table game. A statistic without a
-- value never erases one read before (the server may not have sent the statistics yet at login).
local function ReadStatsInto(game, getStat)
  for _, category in ipairs(GetStatisticsCategoryList() or {}) do
    for i = 1, GetCategoryNumAchievements(category) or 0 do
      local statID, name = GetAchievementInfo(category, i)
      local metric = statID and BY_STAT[statID]
      if metric then
        local v = ns.ParseStatistic(getStat(statID), metric.format == "money")
        if v then
          game[metric.id] = v
        end
      elseif statID and ns.IsReadable(name) and type(name) == "string" then
        -- "Edwin VanCleef Kills (Deadmines)": one statistic per boss (English client names).
        local boss, place = name:match("^(.-) [Kk]ills %((.-)%)$")
        if boss then
          local v = ns.ParseStatistic(getStat(statID))
          if v and v > 0 then
            game.bossKills = game.bossKills or {}
            game.bossKills[boss .. " (" .. place .. ")"] = v
          end
        end
      end
    end
  end
end

function ns.ReadGameStats()
  local char = ns.char
  if not (char and GetStatisticsCategoryList and GetStatistic) then
    return
  end
  local game = char.game
  if type(game) ~= "table" then
    game = {}
    char.game = game
  end
  if GetPVPLifetimeStats then
    local honorKills = GetPVPLifetimeStats()
    if type(honorKills) == "number" and ns.IsReadable(honorKills) then
      game.honorKills = honorKills
    end
  end
  ReadStatsInto(game, GetStatistic)
end

-- Inspecting another player -----------------------------------------------------------------
-- Another player's game statistics, through the game's achievement comparison (the same
-- calls as Blizzard's Achievement window). Session only, never saved: ns.compared =
-- { guid, name, class, time, game = { [metric id] = value }, char }. Window.lua shows it as a
-- temporary entry (key ns.COMPARED_KEY) in the character picker.

ns.COMPARED_KEY = "compared"
local COMPARE_TIMEOUT = 5 -- seconds to wait for the server
local pending -- { guid, name, class } while waiting for INSPECT_ACHIEVEMENT_READY

-- Whether an inspected player can have a value for this stat: it has a statistic ID, or it's the
-- boss kills (read by statistic name). Not Honorable kills: they're not in the achievement
-- comparison Countless reads (the inspect window's honor data might have them, untested).
function ns.IsInspectable(metric)
  return type(metric.game) == "number" or metric.id == "bossKills"
end

local compareFrame = CreateFrame("Frame")

local function StopWaiting()
  pending = nil
  compareFrame:UnregisterEvent("INSPECT_ACHIEVEMENT_READY")
  -- Not while the game's own comparison is open: that one is the player's, not ours.
  if ClearAchievementComparisonUnit and not (AchievementFrameComparison and AchievementFrameComparison:IsShown()) then
    ClearAchievementComparisonUnit()
  end
end

-- The name as the player picker shows it: "First Last" (see Database.lua).
local function UnitFullName(unit)
  local first, surname = UnitName(unit)
  if type(first) ~= "string" or not ns.IsReadable(first) then
    return nil
  end
  if type(surname) == "string" and surname ~= "" and ns.IsReadable(surname) then
    return first .. " " .. surname
  end
  return first
end

compareFrame:SetScript("OnEvent", function(_, _, guid)
  -- Blizzard's Achievement window fires this event for its own comparisons too.
  if not (pending and ns.IsReadable(guid) and guid == pending.guid) then
    return
  end
  local who = pending
  local game = {}
  ReadStatsInto(game, GetComparisonStatistic)
  StopWaiting()
  ns.compared = {
    guid = who.guid, name = who.name, class = who.class, time = time(), game = game,
    char = { name = who.name, class = who.class, game = game, stats = {} }, -- what ns.LookupChar returns
  }
  ns.Print("Inspecting " .. who.name .. ".")
  if ns.ShowCompared then
    ns.ShowCompared()
  end
end)

-- Starts inspecting a unit (a player, not yourself). Prints why when it can't.
function ns.CompareWith(unit)
  if not (SetAchievementComparisonUnit and GetComparisonStatistic and unit and UnitExists(unit)) then
    ns.Print("Target a player first, then /cl inspect.")
    return false
  end
  if not UnitIsPlayer(unit) then
    ns.Print("You can only inspect players.")
    return false
  end
  if UnitIsUnit(unit, "player") then
    ns.Print("That's you: pick another player.")
    return false
  end
  if InCombatLockdown() then
    ns.Print("Can't inspect in combat.")
    return false
  end
  if CanInspect and not CanInspect(unit) then
    ns.Print("Can't inspect that player right now.")
    return false
  end
  if AchievementFrameComparison and AchievementFrameComparison:IsShown() then
    ns.Print("Close the game's achievement comparison first.")
    return false
  end
  local guid, name = UnitGUID(unit), UnitFullName(unit)
  if not (guid and name and ns.IsReadable(guid)) then
    ns.Print("Can't read that player.")
    return false
  end
  local _, class = UnitClass(unit)
  local request = { guid = guid, name = name, class = ns.IsReadable(class) and class or nil }
  pending = request
  compareFrame:RegisterEvent("INSPECT_ACHIEVEMENT_READY")
  SetAchievementComparisonUnit(unit)
  C_Timer.After(COMPARE_TIMEOUT, function()
    if pending == request then -- not a newer request for the same player
      StopWaiting()
      ns.Print("No answer from " .. name .. ": try again.")
    end
  end)
  return true
end

-- True while a comparison is waiting for the server (tests).
function ns.CompareWaiting()
  return pending ~= nil
end

-- Drops a request still waiting for the server, so its answer can't open the window again.
function ns.CancelInspect()
  if pending then
    StopWaiting()
  end
end

-- Forgets the compared player.
function ns.ClearCompared()
  ns.compared = nil
end
