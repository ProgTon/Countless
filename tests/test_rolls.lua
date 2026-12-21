-- /roll results: the roll message, saving, the numbers worked out from them and the Rolls
-- category, in a fake WoW API. Run from the repo root:
--   lua5.1 tests/test_rolls.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
dofile("tests/support/game.lua")

-- The client's format string (English); tests change it to other forms.
RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"

local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)

local KEY = "Player-1-0000000A" -- the GUID in tests/support/game.lua
local function rolls()
  return CountlessDB.chars[KEY].stats.rolls
end
local function roll(name, n, low, high)
  wow.fire("CHAT_MSG_SYSTEM", string.format("%s rolls %d (%d-%d)", name, n, low, high))
end
local function stat(id, key)
  return (ns.GetStat(key == nil and KEY or key or nil, id))
end

t.test("the pattern comes from the client's format string", function()
  local pattern, order = ns.RollPattern("%s rolls %d (%d-%d)")
  t.eq(pattern, "^(.+) rolls (%d+) %((%d+)%-(%d+)%)$", "English")
  t.eq(table.concat(order, ","), "1,2,3,4", "in order")
  local _, positional = ns.RollPattern("(%3$d-%4$d) %2$d: %1$s")
  t.eq(table.concat(positional, ","), "3,4,2,1", "positional arguments")
  t.eq(ns.RollPattern(nil), nil, "no format string")
  t.eq(ns.RollPattern("%s rolls"), nil, "not four values")
end)

t.test("the player's rolls are saved, by first name or with the surname", function()
  roll("Prixzy", 77, 1, 100)
  roll("Prixzy Ashveil", 1, 1, 100)
  roll("Prixzy", 100, 1, 100)
  roll("Prixzy-Forever", 50, 1, 100) -- the game never adds your own realm: someone else
  local r = rolls()["1-100"]
  t.eq(r.n, 3, "three rolls")
  t.eq(r[77], 1, "a 77")
  t.eq(r[1], 1, "a 1")
  t.eq(r[100], 1, "a 100")
  t.eq(r[50], nil, "not the namesake from another realm")
end)

t.test("other players' rolls, other messages and secret messages are ignored", function()
  roll("Somebody", 50, 1, 100)
  roll("Prixzyy", 50, 1, 100)
  roll("Prixzy Other", 50, 1, 100)
  wow.fire("CHAT_MSG_SYSTEM", "You are now away.")
  wow.fire("CHAT_MSG_SYSTEM", "Prixzy rolls 500 (1-100)") -- impossible
  local message = "Prixzy rolls 50 (1-100)"
  _G.issecretvalue = function(v)
    return v == message
  end
  wow.fire("CHAT_MSG_SYSTEM", message)
  _G.issecretvalue = nil
  t.eq(rolls()["1-100"].n, 3, "still three")
  t.eq(rolls()["1-100"][50], nil, "no 50")
end)

t.test("a positional format string (another language) works too", function()
  RANDOM_ROLL_RESULT = "%1$s würfelt. Ergebnis: %2$d (%3$d-%4$d)"
  ns.ResetRollPattern()
  wow.fire("CHAT_MSG_SYSTEM", "Prixzy würfelt. Ergebnis: 42 (1-100)")
  t.eq(rolls()["1-100"][42], 1, "counted")
  RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
  ns.ResetRollPattern()
end)

t.test("narrow ranges count each number; wide ranges keep a summary", function()
  roll("Prixzy", 700, 1, 1000)
  roll("Prixzy", 700, 1, 1000)
  roll("Prixzy", 5, 5, 5)
  roll("Prixzy", 1, 1, 100000)
  roll("Prixzy", 100000, 1, 100000)
  roll("Prixzy", 400, 1, 100000)
  t.eq(rolls()["1-1000"][700], 2, "1,000 numbers: per number")
  t.eq(rolls()["5-5"][5], 1, "one-number range")
  local wide = rolls()["1-100000"]
  t.eq(wide[400], nil, "no per-number counts")
  t.eq(wide.n, 3, "count")
  t.eq(wide.sum, 100401, "total")
  t.eq(wide.high, 100000, "highest")
  t.eq(wide.low, 1, "lowest")
  t.eq(wide.top, 1, "top hits")
  t.eq(wide.bottom, 1, "bottom hits")
end)

t.test("derived numbers: luck only from 1-100", function()
  t.eq(stat("rolls1to100"), 4, "rolls of 1-100")
  t.eq(stat("rolled1"), 1, "1s")
  t.eq(stat("rolled100"), 1, "100s")
  t.eq(stat("rolled77"), 1, "77s")
  t.eq(stat("rollAverage"), (77 + 1 + 100 + 42) / 4, "average")
  t.eq(stat("rollResults"), 4, "different numbers")
  t.eq(stat("rollRanges"), 3, "other ranges")
  t.eq(stat("rollsAll"), 10, "all rolls")
  local s = ns.RangeSummary("5-5", rolls()["5-5"])
  t.eq(s.top, 1, "a one-number range: its own summary only")
  t.eq(rolls()["1-100"][5], nil, "never a luck stat")
end)

t.test("the number of ranges is capped; 1-100 stays", function()
  local cap = ns.ROLLS.MAX_RANGES
  for i = 1, cap + 5 do
    roll("Prixzy", 2, 2, 2 + i)
  end
  local count = 0
  for _ in pairs(rolls()) do
    count = count + 1
  end
  t.eq(count, cap, "at most the cap")
  t.eq(rolls()["1-100"] ~= nil, true, "1-100 kept")
  t.eq(rolls()["1-1000"] ~= nil, true, "the most-used range kept")
end)

t.test("all characters: counts per number added up", function()
  CountlessDB.chars["Player-1-0000000B"] = {
    name = "Alt",
    stats = { rolls = { ["1-100"] = { n = 2, [77] = 2 }, ["1-100000"] = { n = 1, sum = 9, high = 9, low = 9 } } },
  }
  local merged = ns.GetRolls(nil)
  t.eq(merged["1-100"][77], 3, "77s added up")
  t.eq(merged["1-100"].n, 6, "rolls added up")
  t.eq(merged["1-100000"].low, 1, "lowest of both")
  t.eq(merged["1-100000"].high, 100000, "highest of both")
  t.eq(stat("rolled77", false), 3, "all characters' 77s")
  t.eq(stat("rollAverage", false), (77 + 1 + 100 + 42 + 77 * 2) / 6, "average of all rolls, not of averages")
  t.eq(rolls()["1-100"][77], 1, "merging doesn't change a character's own")
  CountlessDB.chars["Player-1-0000000B"] = nil
end)

t.test("no rolls: counts show 0, the average shows --", function()
  local saved = CountlessDB.chars[KEY].stats.rolls
  CountlessDB.chars[KEY].stats.rolls = nil
  t.eq(stat("rolls1to100"), nil, "nothing")
  local average = ns.METRIC_BY_ID.rollAverage
  t.eq(ns.HasValue(KEY, average, nil), false, "average: no value")
  t.eq(ns.HasValue(KEY, ns.METRIC_BY_ID.rolled1, nil), true, "a count: 0")
  CountlessDB.chars[KEY].stats.rolls = saved
end)

-- The window.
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
local function click(button)
  button:GetScript("OnClick")(button, "LeftButton")
end

t.test("the Rolls category: rows, numbers and ranges open", function()
  ns.ToggleWindow()
  local parts = ns.GetWindowParts()
  click(parts.categoryButtons[#parts.categoryButtons]) -- Rolls
  t.eq(row("Rolls").value:GetText(), "4", "rolls")
  t.eq(row("Average roll").value:GetText(), "55.0", "average, one decimal")
  t.eq(row("1s rolled").value:GetText(), "1", "1s")
  t.eq(row("Different numbers rolled").toggle:IsShown(), true, "opens")
  local before = #shownRows()
  click(row("Different numbers rolled"))
  t.eq(#shownRows(), before + 100, "every number of 1-100")
  t.eq(row("77").value:GetText(), "1", "a number's count")
  t.eq(row("50").value:GetText(), "0", "never rolled: 0")
  click(row("Different numbers rolled"))
  t.eq(#shownRows(), before, "closed again")
  click(row("Other ranges used"))
  t.eq(row("/roll 1000").value:GetText(), "2 rolls", "a range row")
  t.eq(row("/roll 5-5") ~= nil, true, "a range not starting at 1")
  local line = row("/roll 100000")
  line:GetScript("OnEnter")(line)
  local found = false
  for _, text in ipairs(wow.tooltip) do
    if tostring(text):find("Highest", 1, true) then
      found = true
    end
  end
  t.eq(found, true, "its tooltip has the details")
  line:GetScript("OnClick")(line, "RightButton")
  t.eq(ns.SummaryIDs()[9], nil, "right-click on a range row adds nothing to the summary")
  click(row("Other ranges used"))
  ns.ToggleWindow()
end)

t.done()
