-- Death details: level and place of each death, and the log of the last 20. Run from the repo root:
--   lua5.1 tests/test_deaths.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
local game = dofile("tests/support/game.lua")

wow.clock = 1000
local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)
local KEY = ns.charKey

local function stat(id)
  return ns.char.stats[id]
end
local function die(zone, subzone, level)
  game.zone, game.subzone, game.level = zone, subzone, level or game.level
  game.dead = true
  wow.fire("PLAYER_DEAD")
  game.dead = false
  wow.fire("PLAYER_ALIVE")
  wow.clock = wow.clock + 60
end

t.test("the new metrics get since/sinceTime", function()
  for _, id in ipairs({ "deathLevels", "deathSubzones", "deathLog" }) do
    t.eq(ns.char.since[id] ~= nil and ns.char.sinceTime[id] ~= nil, true, id)
  end
  t.eq(ns.METRIC_BY_ID.deathSubzones.language, "names", "names are in the client's language")
end)

t.test("a death saves its level, place and log entry", function()
  die("Redridge Mountains", "Lakeshire", 23)
  t.eq(stat("deathLevels")["23"], 1, "level")
  t.eq(stat("deathSubzones")["Lakeshire, Redridge Mountains"], 1, "place")
  local log = ns.char.deathLog
  t.eq(#log, 1, "one entry")
  t.eq(log[1].level, 23, "level in the log")
  t.eq(log[1].zone, "Redridge Mountains", "zone")
  t.eq(log[1].subzone, "Lakeshire", "subzone")
  t.eq(log[1].instance, nil, "not in an instance")
  t.eq(log[1].time, 1000, "when")
end)

t.test("no subzone: the zone alone; a subzone named like the zone isn't repeated", function()
  die("Elwynn Forest", "", 23)
  t.eq(stat("deathSubzones")["Elwynn Forest"], 1, "zone alone")
  die("Stormwind City", "Stormwind City", 23)
  t.eq(stat("deathSubzones")["Stormwind City"], 1, "not 'Stormwind City, Stormwind City'")
  t.eq(stat("deathLevels")["23"], 3, "three deaths at level 23")
end)

t.test("secret zone names: counted as a death, nothing else", function()
  local secret = {}
  issecretvalue = function(v)
    return v == secret
  end
  local before = #ns.char.deathLog
  local deaths = stat("deaths")
  game.zone, game.subzone = secret, secret
  game.dead = true
  wow.fire("PLAYER_DEAD")
  game.dead = false
  wow.fire("PLAYER_ALIVE")
  issecretvalue = nil
  t.eq(stat("deaths"), deaths + 1, "the death counts")
  t.eq(#ns.char.deathLog, before + 1, "and is logged")
  local last = ns.char.deathLog[#ns.char.deathLog]
  t.eq(last.zone, nil, "no zone")
  t.eq(last.subzone, nil, "no subzone")
  t.eq(ns.DescribeDeath(last), "Level 23", "described without a place")
  t.eq(stat("deathSubzones")["Stormwind City"], 1, "no place counted")
end)

t.test("a death in an instance is marked", function()
  game.inInstance, game.instanceID = true, 36
  die("Deadmines", "", 24)
  game.inInstance, game.instanceID = false, 0
  t.eq(ns.char.deathLog[#ns.char.deathLog].instance, true, "instance")
end)

t.test("a resent death at login adds nothing", function()
  local before, n = #ns.char.deathLog, stat("deaths")
  CountlessCharDB.dead = true
  wow.fire("PLAYER_LOGIN") -- reads the saved death
  game.dead = true
  wow.fire("PLAYER_DEAD") -- the game's resend
  game.dead = false
  wow.fire("PLAYER_ALIVE")
  CountlessCharDB.dead = nil
  t.eq(#ns.char.deathLog, before, "not logged twice")
  t.eq(stat("deaths"), n, "not counted twice")
end)

t.test("21 deaths keep the last 20", function()
  ns.char.deathLog = nil
  for i = 1, 21 do
    die("Duskwood", "Raven Hill", 30 + i)
  end
  local log = ns.char.deathLog
  t.eq(#log, 20, "capped")
  t.eq(log[1].level, 32, "the oldest was dropped")
  t.eq(log[20].level, 51, "the newest is last")
  local list = ns.GetDeathLog(KEY)
  t.eq(list[1].level, 51, "newest first")
  t.eq(list[20].level, 32, "oldest last")
end)

t.test("the Last deaths row counts them and opens to one row each, newest first", function()
  local metric = ns.METRIC_BY_ID.deathLog
  t.eq(ns.GetStat(KEY, "deathLog"), 20, "value")
  local rows = metric.details(nil, KEY)
  t.eq(#rows, 20, "rows")
  t.eq(rows[1].label, "Level 51, Raven Hill, Duskwood", "newest")
  t.eq(rows[1].value, ns.FormatDate(ns.char.deathLog[20].time), "date")
end)

t.test("all characters: merged by time, newest 20, with the name", function()
  local base = wow.clock + 1000
  CountlessDB.chars["Player-1-OTHER"] = {
    name = "Other Alt", level = 10, stats = {}, since = {}, sinceTime = {},
    deathLog = { { time = base, level = 9, zone = "Westfall", subzone = "Sentinel Hill" },
      { time = base - 100000, level = 5, zone = "Dun Morogh" } },
  }
  local list = ns.GetDeathLog(nil)
  t.eq(#list, 20, "capped")
  t.eq(list[1].name, "Other Alt", "the newest is the alt's")
  t.eq(list[2].name, ns.char.name, "then this character's")
  local rows = ns.METRIC_BY_ID.deathLog.details(nil, nil)
  t.eq(rows[1].label, "Other Alt: Level 9, Sentinel Hill, Westfall", "name first")
  t.eq(ns.GetStat(nil, "deathLog"), 20, "value over all")
  CountlessDB.chars["Player-1-OTHER"] = nil
end)

t.test("the compared player has no log; a character saved before this version has none either", function()
  ns.compared = { char = { name = "Them", game = {} } }
  t.eq(ns.GetStat(ns.COMPARED_KEY, "deathLog"), nil, "no value")
  t.eq(#ns.GetDeathLog(ns.COMPARED_KEY), 0, "empty")
  ns.compared = nil
  CountlessDB.chars["Player-1-OLD"] = { name = "Old Timer", level = 60, stats = { deaths = 7 } }
  t.eq(ns.GetStat("Player-1-OLD", "deathLog"), nil, "nothing logged")
  t.eq(#ns.GetDeathLog("Player-1-OLD"), 0, "empty")
  t.eq(#ns.GetDeathLog(nil), 20, "all characters unaffected")
  CountlessDB.chars["Player-1-OLD"] = nil
end)

t.test("the tooltip names levels 'Level N'", function()
  ns.ToggleWindow()
  local parts = ns.GetWindowParts()
  local index, seen = 0, {}
  for _, m in ipairs(ns.METRICS) do
    if not seen[m.category] then
      seen[m.category] = true
      index = index + 1
    end
    if m.id == "deathLevels" then
      break
    end
  end
  parts.categoryButtons[index]:GetScript("OnClick")(parts.categoryButtons[index])
  local line
  for _, l in ipairs(parts.lines) do
    if l:IsShown() and l.label:GetText() == "Levels died at" then
      line = l
    end
  end
  wow.tooltip = {}
  line:GetScript("OnEnter")(line)
  local found = false
  for _, text in ipairs(wow.tooltip) do
    if tostring(text):find("Level 23 | 4", 1, true) then
      found = true
    end
  end
  t.eq(found, true, "Level 23 with its count")
  ns.ToggleWindow()
end)

t.test("the window: the Last deaths row opens to its rows, with and without the character", function()
  local function shownRows()
    local list = {}
    for _, line in ipairs(ns.GetWindowParts().lines) do
      if line:IsShown() then
        list[#list + 1] = line
      end
    end
    return list
  end
  local function row(label)
    for _, line in ipairs(shownRows()) do
      if line.label:GetText() == label then
        return line
      end
    end
  end
  ns.ToggleWindow()
  local parts = ns.GetWindowParts()
  -- The category's button: categories come in the order of ns.METRICS.
  local index, seen = 0, {}
  for _, m in ipairs(ns.METRICS) do
    if not seen[m.category] then
      seen[m.category] = true
      index = index + 1
    end
    if m.id == "deathLog" then
      break
    end
  end
  parts.categoryButtons[index]:GetScript("OnClick")(parts.categoryButtons[index])
  t.eq(row("Last deaths").value:GetText(), "20", "count")
  t.eq(row("Last deaths").toggle:IsShown(), true, "opens")
  local before = #shownRows()
  local line = row("Last deaths")
  line:GetScript("OnClick")(line, "LeftButton")
  t.eq(#shownRows(), before + 20, "one row per death")
  t.eq(row("Level 51, Raven Hill, Duskwood") ~= nil, true, "the newest")
  line:GetScript("OnClick")(line, "LeftButton")
  t.eq(#shownRows(), before, "closed again")
  ns.ToggleWindow()
end)

t.done()
