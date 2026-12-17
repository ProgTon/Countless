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

-- Reads every statistic once and stores the ones Countless shows. A statistic without a value
-- never erases one read before (the server may not have sent the statistics yet at login).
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
  for _, category in ipairs(GetStatisticsCategoryList() or {}) do
    for i = 1, GetCategoryNumAchievements(category) or 0 do
      local statID, name = GetAchievementInfo(category, i)
      local metric = statID and BY_STAT[statID]
      if metric then
        local v = ns.ParseStatistic(GetStatistic(statID), metric.format == "money")
        if v then
          game[metric.id] = v
        end
      elseif statID and ns.IsReadable(name) and type(name) == "string" then
        -- "Edwin VanCleef Kills (Deadmines)": one statistic per boss (English client names).
        local boss, place = name:match("^(.-) [Kk]ills %((.-)%)$")
        if boss then
          local v = ns.ParseStatistic(GetStatistic(statID))
          if v and v > 0 then
            game.bossKills = game.bossKills or {}
            game.bossKills[boss .. " (" .. place .. ")"] = v
          end
        end
      end
    end
  end
end
