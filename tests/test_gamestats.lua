-- The game's own statistics: parsing GetStatistic text, reading them in, and how the window
-- shows them next to Countless's own counts. Run from the repo root:
--   lua5.1 tests/test_gamestats.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
dofile("tests/support/game.lua")

-- A fake statistics API: two categories, values as the game formats them.
local GOLD = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
local SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
local COPPER = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"
local stats = {
  [130] = {
    { 60, "Total deaths", "3" },
    { 107, "Creatures killed", "2,966" },
    { 334, "Most gold ever owned", "15" .. GOLD .. " 50" .. SILVER .. " 18" .. COPPER },
    { 1337, "Different creature types killed", "8" },
    { 94, "Quests abandoned", "--" },
  },
  [140] = {
    { 63570, "Edwin VanCleef Kills (Deadmines)", "1" },
    { 1092, "Archmage Arugal kills (Shadowfang Keep)", "2" },
    { 6137, "Aku'mai kills (Blackfathom Deeps)", "--" },
    { 999, "Largest hit dealt", "--" },
  },
}
local values = {}
local function setStat(id, text)
  values[id] = text
end
for _, list in pairs(stats) do
  for _, s in ipairs(list) do
    setStat(s[1], s[3])
  end
end
function GetStatisticsCategoryList()
  return { 130, 140 }
end
function GetCategoryNumAchievements(category)
  return #stats[category], 0, 0
end
function GetAchievementInfo(category, i)
  local s = stats[category][i]
  return s[1], s[2]
end
function GetStatistic(id)
  return values[id]
end

local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)
local KEY = "Player-1-0000000A" -- the GUID in tests/support/game.lua
local function game(id)
  return CountlessDB.chars[KEY].game and CountlessDB.chars[KEY].game[id]
end

t.test("Times camped: only the game's number, never /camp logouts an older version saved", function()
  local char = CountlessDB.chars[KEY]
  char.stats.timesCamped = 7
  wow.fire("PLAYER_CAMPING")
  t.eq(ns.GetStat(KEY, "timesCamped"), nil, "nothing from the game: no value")
  t.eq(ns.GetStat(nil, "timesCamped"), nil, "all characters too")
  char.game.timesCamped = 3
  t.eq(ns.GetStat(KEY, "timesCamped"), 3, "the game's number")
  t.eq(ns.GetStat(nil, "timesCamped"), 3, "not added to the old count")
  char.game.timesCamped, char.stats.timesCamped = nil, nil
end)

t.test("parsing statistic text", function()
  local P = ns.ParseStatistic
  t.eq(P("2966"), 2966, "plain")
  t.eq(P("2,966"), 2966, "comma separator")
  t.eq(P("2.966"), 2966, "dot separator")
  t.eq(P("1363 (Humanoid)"), 1363, "with a name")
  t.eq(P("--"), nil, "no value")
  t.eq(P(""), nil, "empty")
  t.eq(P(nil), nil, "nil")
  t.eq(P("|cffffffff42|r"), 42, "coloured")
  t.eq(P("30" .. GOLD .. " 86" .. SILVER .. " 86" .. COPPER, true), 308686, "money with icons")
  t.eq(P("1" .. GOLD .. " 24" .. COPPER, true), 10024, "a coin left out (0 silver)")
  t.eq(P("1,234" .. GOLD, true), 12340000, "big gold")
  t.eq(P("30 86 86", true), 308686, "money without icons")
  t.eq(P("77 40", true), 7740, "silver and copper only")
  t.eq(P("--", true), nil, "no money")
  -- Exactly what Forever returned for GetStatistic(328), 30g 86s 86c (144 characters, build 71427).
  local forever = "30" .. GOLD .. " 86" .. SILVER .. " 86" .. COPPER
  t.eq(#forever, 144, "same length as in game")
  t.eq(P(forever, true), 308686, "Forever's money text")
  _G.issecretvalue = function()
    return true
  end
  t.eq(P("5"), nil, "secret")
  _G.issecretvalue = nil
end)

t.test("statistics are read 5 seconds after login", function()
  t.eq(game("deaths"), nil, "not yet")
  C_Timer.RunPending()
  t.eq(game("deaths"), 3, "deaths")
  t.eq(game("creatureKills"), 2966, "kills")
  t.eq(game("mostMoney"), 155018, "money")
  t.eq(game("questsAbandoned"), nil, "-- isn't stored")
  t.eq(game("bossKills")["Edwin VanCleef (Deadmines)"], 1, "boss by name")
  t.eq(game("bossKills")["Archmage Arugal (Shadowfang Keep)"], 2, "lower-case kills")
  t.eq(game("bossKills")["Aku'mai (Blackfathom Deeps)"], nil, "no kills, not listed")
end)

t.test("honorable kills come from the PvP lifetime stats", function()
  t.eq(game("honorKills"), 0, "read with the statistics")
  local original = GetPVPLifetimeStats
  GetPVPLifetimeStats = function()
    return 42, 0
  end
  ns.ReadGameStats()
  t.eq(game("honorKills"), 42, "updated")
  _G.issecretvalue = function()
    return true
  end
  ns.ReadGameStats()
  _G.issecretvalue = nil
  t.eq(game("honorKills"), 42, "a secret value is skipped")
  GetPVPLifetimeStats = nil
  ns.ReadGameStats()
  t.eq(game("honorKills"), 42, "no function: kept")
  GetPVPLifetimeStats = original
end)

t.test("a missing value never erases one read before", function()
  setStat(60, "--")
  ns.ReadGameStats()
  t.eq(game("deaths"), 3, "kept")
  setStat(60, "4")
  wow.fire("PLAYER_LOGOUT")
  t.eq(game("deaths"), 4, "read at logout")
end)

t.test("the game's number wins; Countless's own count stays readable", function()
  wow.fire("PLAYER_DEAD")
  local v, _, fromGame = ns.GetStat(KEY, "deaths")
  t.eq(v, 4, "game value")
  t.eq(fromGame, true, "from the game")
  t.eq((ns.GetOwnStat(KEY, "deaths")), 1, "own count")
  local q, _, qGame = ns.GetStat(KEY, "questsAccepted")
  t.eq(q, nil, "no game statistic for it")
  t.eq(qGame, false, "not from the game")
end)

t.test("all characters: game values where present, own counts elsewhere", function()
  CountlessDB.chars["Alt-Forever"] = { name = "Alt", stats = { deaths = 2, mostMoney = 999999 }, since = {} }
  local deaths, _, fromGame = ns.GetStat(nil, "deaths")
  t.eq(deaths, 4 + 2, "game 4 + Alt's own 2")
  t.eq(fromGame, true, "partly from the game")
  local most, holder = ns.GetStat(nil, "mostMoney")
  t.eq(most, 999999, "record")
  t.eq(holder, "Alt", "holder")
  CountlessDB.chars["Alt-Forever"] = nil
end)

local function value(label)
  for _, line in ipairs(ns.GetWindowParts().lines) do
    if line:IsShown() and line.metric and line.label:GetText() == label then
      return line.value:GetText(), line
    end
  end
end
local function tooltipHas(text)
  for _, line in ipairs(wow.tooltip) do
    if tostring(line):find(text, 1, true) then
      return true
    end
  end
  return false
end

t.test("the window: lifetime values, own counts in the tooltip, -- when missing", function()
  setStat(107, "3000")
  ns.ToggleWindow() -- reads the statistics on open
  local parts = ns.GetWindowParts()
  parts.categoryButtons[7]:GetScript("OnClick")(parts.categoryButtons[7]) -- Combat
  t.eq(value("Creatures killed"), "3,000", "read again on open")
  t.eq(value("Critters killed"), "|cff888888--|r", "game-only without a value")
  local _, kills = value("Creatures killed")
  local _, critters = value("Critters killed")
  t.eq(kills.gameIcon:IsShown(), true, "WoW logo next to a game value")
  t.eq(critters.gameIcon:IsShown(), false, "no logo without a value")
  local _, line = value("Creatures killed")
  wow.tooltip = {}
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("Lifetime, from the game's statistics"), true, "lifetime")
  t.eq(tooltipHas("counted since"), false, "no Countless count for kills")
  parts.categoryButtons[8]:GetScript("OnClick")(parts.categoryButtons[8]) -- Deaths
  t.eq(value("Deaths"), "4", "game value shown")
  t.eq(select(2, value("Deaths")).gameIcon:IsShown(), true, "logo on deaths")
  _, line = value("Deaths")
  wow.tooltip = {}
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("Lifetime, from the game's statistics"), true, "lifetime")
  t.eq(tooltipHas("Countless: 1, counted since"), true, "own count and since")
  parts.categoryButtons[10]:GetScript("OnClick")(parts.categoryButtons[10]) -- Dungeons and raids
  t.eq(value("Different bosses killed"), "2", "bosses")
  t.eq(select(2, value("Instances entered")).gameIcon:IsShown(), false, "no logo on Countless's own counts")
  t.eq(tooltipHas("|TInterface\\Glues\\Common\\Glues-WoW-Logo:14:28|t Lifetime"), true, "logo in the tooltip")
end)

t.test("English-only stats say so, louder in other languages", function()
  local _, line = value("Different bosses killed")
  wow.tooltip = {}
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("English game client only"), true, "no locale: English")
  GetLocale = function()
    return "deDE"
  end
  t.eq(ns.IsEnglishClient(), false, "German")
  wow.tooltip = {}
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("needs English"), true, "German client")
  GetLocale = function()
    return "enGB"
  end
  t.eq(ns.IsEnglishClient(), true, "British English")
  GetLocale = nil
  local _, entered = value("Instances entered")
  wow.tooltip = {}
  entered:GetScript("OnEnter")(entered)
  t.eq(tooltipHas("English"), false, "no note on other stats")
  -- Every stat that stores names (a "keyed" value of zone, instance or boss names) has a note.
  for _, id in ipairs({ "zones", "deathZones", "instances", "bossKills" }) do
    t.eq(ns.METRIC_BY_ID[id].language ~= nil, true, id .. " has a language note")
  end
end)

t.test("no statistics API: nothing breaks", function()
  local saved = GetStatisticsCategoryList
  GetStatisticsCategoryList = nil
  ns.ReadGameStats()
  GetStatisticsCategoryList = saved
  t.eq(game("deaths"), 4, "kept")
end)

t.done()
