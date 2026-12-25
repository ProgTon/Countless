-- Comparing with another player: the achievement comparison, the temporary picker entry and
-- what it shows. Run from the repo root:
--   lua5.1 tests/test_compare.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
dofile("tests/support/game.lua")

-- Fake statistics: the same table for you (GetStatistic) and for the other player.
local stats = {
  [130] = { { 60, "Total deaths" }, { 328, "Total gold acquired" }, { 94, "Quests abandoned" } },
  [140] = { { 63570, "Edwin VanCleef Kills (Deadmines)" } },
}
local GOLD = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
local SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t"
local mine = { [60] = "3", [328] = "30" .. GOLD .. " 86" .. SILVER, [94] = "--", [63570] = "1" }
local theirs = { [60] = "8", [328] = "6" .. GOLD .. " 13" .. SILVER, [94] = "--", [63570] = "--" }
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
  return mine[id]
end

-- The other player and the comparison calls.
local target = { exists = true, player = true, self = false, guid = "Player-6855-0437AA49", inspect = true }
local comparing, cleared = nil, 0
local combat = false
function UnitExists()
  return target.exists
end
function UnitIsPlayer()
  return target.player
end
function UnitIsUnit()
  return target.self
end
function InCombatLockdown()
  return combat
end
function CanInspect()
  return target.inspect
end
local realUnitName, realUnitGUID = UnitName, UnitGUID
function UnitName(unit)
  if unit == "target" then
    return "Dolf", "Redmane"
  end
  return realUnitName(unit)
end
function UnitGUID(unit)
  if unit == "target" then
    return target.guid
  end
  return realUnitGUID(unit)
end
function SetAchievementComparisonUnit(unit)
  comparing = unit
end
function ClearAchievementComparisonUnit()
  comparing = nil
  cleared = cleared + 1
end
function GetComparisonStatistic(id)
  return theirs[id]
end

local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)
C_Timer.RunPending()

local function lastChat()
  return wow.chat[#wow.chat]
end
local function row(label)
  for _, line in ipairs(ns.GetWindowParts().lines) do
    if line:IsShown() and line.label:GetText() == label then
      return line
    end
  end
end
local function tooltipHas(text)
  for _, line in ipairs(wow.tooltip) do
    if tostring(line.text or line[1] or line):find(text, 1, true) then
      return true
    end
  end
  return false
end
local function snapshot()
  local function copy(v)
    if type(v) ~= "table" then
      return v
    end
    local c = {}
    for k, x in pairs(v) do
      c[k] = copy(x)
    end
    return c
  end
  return copy(CountlessDB)
end
local function same(a, b)
  if type(a) ~= type(b) then
    return false
  end
  if type(a) ~= "table" then
    return a == b
  end
  for k, v in pairs(a) do
    if not same(v, b[k]) then
      return false
    end
  end
  for k in pairs(b) do
    if a[k] == nil then
      return false
    end
  end
  return true
end

t.test("refusals say why and ask for nothing", function()
  target.player = false
  t.eq(ns.CompareWith("target"), false, "a creature")
  t.eq(lastChat():find("only inspect players") ~= nil, true, "message")
  target.player, target.self = true, true
  t.eq(ns.CompareWith("target"), false, "yourself")
  target.self, combat = false, true
  t.eq(ns.CompareWith("target"), false, "in combat")
  combat, target.inspect = false, false
  t.eq(ns.CompareWith("target"), false, "can't inspect")
  target.inspect, target.exists = true, false
  t.eq(ns.CompareWith("target"), false, "no target")
  target.exists = true
  AchievementFrameComparison = { IsShown = function() return true end }
  t.eq(ns.CompareWith("target"), false, "the game's own comparison is open")
  AchievementFrameComparison = nil
  t.eq(comparing, nil, "nothing asked of the game")
  t.eq(ns.compared, nil, "nothing compared")
end)

t.test("an answer for another player is ignored", function()
  t.eq(ns.CompareWith("target"), true, "started")
  t.eq(comparing, "target", "asked the game")
  wow.fire("INSPECT_ACHIEVEMENT_READY", "Player-1-OTHER")
  t.eq(ns.compared, nil, "not ours")
  t.eq(ns.CompareWaiting(), true, "still waiting")
end)

local before
t.test("the answer is read, then the game's comparison is cleared", function()
  before = snapshot()
  local clearedBefore = cleared
  wow.fire("INSPECT_ACHIEVEMENT_READY", target.guid)
  t.eq(ns.compared.name, "Dolf Redmane", "name")
  t.eq(ns.compared.game.deaths, 8, "deaths")
  t.eq(ns.compared.game.goldAcquired, 61300, "money")
  t.eq(ns.compared.game.questsAbandoned, nil, "-- isn't stored")
  t.eq(ns.compared.game.bossKills, nil, "no boss kills")
  t.eq(cleared, clearedBefore + 1, "cleared")
  t.eq(comparing, nil, "released")
  t.eq(ns.CompareWaiting(), false, "done")
  C_Timer.RunPending() -- the time-out finds nothing waiting
  t.eq(lastChat():find("Inspecting Dolf Redmane") ~= nil, true, "chat line")
end)

t.test("your own statistics are read as before", function()
  ns.ReadGameStats()
  t.eq(ns.char.game.deaths, 3, "yours")
  t.eq(ns.char.game.bossKills["Edwin VanCleef (Deadmines)"], 1, "boss kills")
end)

t.test("the window opens on the compared player, with -- where the game has nothing", function()
  local parts = ns.GetWindowParts()
  t.eq(parts.window:IsShown(), true, "opened")
  t.eq(parts.picker:GetText():find("Inspecting: ") ~= nil, true, "picker")
  t.eq(parts.removeButton:GetText(), "Stop inspecting", "button")
end)

local function value(label)
  return row(label).value:GetText()
end
t.test("rows show their values, the tooltip shows yours", function()
  local parts = ns.GetWindowParts()
  for i, category in ipairs(parts.categoryButtons) do
    parts.categoryButtons[i]:GetScript("OnClick")(category)
    if row("Deaths") then
      break
    end
  end
  t.eq(value("Deaths"), "8", "their deaths")
  local line = row("Deaths")
  t.eq(line.toggle:IsShown(), false, "no per-character rows")
  wow.tooltip = {}
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("You: 3"), true, "yours")
  t.eq(tooltipHas("counted since"), false, "nothing about Countless counting")
  t.eq(tooltipHas("Right-click to"), true, "summary hint stays")
  local abandoned = ns.METRIC_BY_ID.questsAbandoned
  t.eq(ns.HasValue(ns.COMPARED_KEY, abandoned, nil), false, "no game value")
  t.eq(ns.HasValue(ns.COMPARED_KEY, ns.METRIC_BY_ID.jumps, nil), false, "Countless-only stat")
end)

t.test("nothing about the other player is saved", function()
  t.eq(same(snapshot(), before), true, "CountlessDB unchanged")
  local dump = tostring(next(CountlessDB.chars))
  t.eq(dump:find("OTHER") == nil and CountlessDB.chars[target.guid] == nil, true, "no entry")
  t.eq(CountlessDB.chars[ns.COMPARED_KEY], nil, "no compared entry")
end)

t.test("the menu lists the inspected player, without an inspect entry", function()
  local parts = ns.GetWindowParts()
  parts.picker:GetScript("OnClick")(parts.picker)
  local texts = {}
  for _, b in ipairs(parts.menuButtons) do
    if b:IsShown() then
      texts[#texts + 1] = b.text:GetText()
    end
  end
  local all = table.concat(texts, "|")
  t.eq(all:find("Inspected (this session)", 1, true) ~= nil, true, "section")
  t.eq(all:find("Inspect statistics", 1, true), nil, "no entry")
  parts.picker:GetScript("OnClick")(parts.picker)
end)

t.test("'Inspect target' inspects, and is greyed without a player target", function()
  local parts = ns.GetWindowParts()
  local button = parts.inspectButton
  local enabled
  button.SetEnabled = function(_, state)
    enabled = state
  end
  t.eq(button:GetText(), "Inspect target", "label")
  wow.fire("PLAYER_TARGET_CHANGED")
  t.eq(enabled, true, "a player")
  target.player = false
  wow.fire("PLAYER_TARGET_CHANGED")
  t.eq(enabled, false, "a creature")
  target.player, target.self = true, true
  wow.fire("PLAYER_TARGET_CHANGED")
  t.eq(enabled, false, "yourself")
  target.self = false
  ns.ClearCompared()
  comparing = nil
  button:GetScript("OnClick")(button)
  t.eq(comparing, "target", "asked the game")
  wow.fire("INSPECT_ACHIEVEMENT_READY", target.guid)
  t.eq(ns.compared ~= nil, true, "inspected")
end)

t.test("no answer: time out with a chat line", function()
  ns.ClearCompared()
  t.eq(ns.CompareWith("target"), true, "started")
  C_Timer.RunPending()
  t.eq(ns.CompareWaiting(), false, "gave up")
  t.eq(lastChat():find("No answer from Dolf Redmane") ~= nil, true, "message")
  t.eq(comparing, nil, "released")
end)

t.test("asking again: the first request's time-out doesn't end the second", function()
  ns.ClearCompared()
  ns.CompareWith("target")
  local firstTimeout = table.remove(C_Timer.pending)
  ns.CompareWith("target") -- the same player again
  firstTimeout()
  t.eq(ns.CompareWaiting(), true, "still waiting for the second")
  wow.fire("INSPECT_ACHIEVEMENT_READY", target.guid)
  t.eq(ns.compared and ns.compared.name, "Dolf Redmane", "answered")
  C_Timer.RunPending()
  ns.ClearCompared()
end)

t.test("stop inspecting goes back to your character", function()
  wow.fire("INSPECT_ACHIEVEMENT_READY", target.guid) -- too late: ignored
  t.eq(ns.compared, nil, "late answer ignored")
  ns.CompareWith("target")
  wow.fire("INSPECT_ACHIEVEMENT_READY", target.guid)
  local parts = ns.GetWindowParts()
  parts.removeButton:GetScript("OnClick")(parts.removeButton)
  t.eq(ns.compared, nil, "forgotten")
  t.eq(parts.picker:GetText():find("Inspecting") == nil, true, "picker back")
end)

t.test("/cl inspect starts inspecting, and /cl compare still does", function()
  SlashCmdList["COUNTLESS"]("compare")
  t.eq(comparing, "target", "old name")
  wow.fire("INSPECT_ACHIEVEMENT_READY", target.guid)
  ns.ClearCompared()
  SlashCmdList["COUNTLESS"]("inspect")
  t.eq(comparing, "target", "asked the game")
  wow.fire("INSPECT_ACHIEVEMENT_READY", target.guid)
  t.eq(ns.compared ~= nil, true, "compared")
end)

local function click(button, mouse)
  button:GetScript("OnClick")(button, mouse)
end
local function category(name)
  for _, button in ipairs(ns.GetWindowParts().categoryButtons) do
    if button.text:GetText() == name then
      return button
    end
  end
end
local function tileLabels()
  local labels = {}
  for _, tile in ipairs(ns.GetWindowParts().summary.tiles) do
    if tile.metric then
      labels[#labels + 1] = tile.label:GetText()
    end
  end
  return table.concat(labels, "|")
end

t.test("inspecting: only stats the game has for others", function()
  local parts = ns.GetWindowParts()
  click(category("Deaths"))
  t.eq(row("Deaths") ~= nil, true, "a game statistic")
  click(category("Character"))
  t.eq(row("Times camped") ~= nil, true, "the one game statistic")
  t.eq(row("Logins"), nil, "Countless-only, hidden whatever the checkbox says")
  t.eq(CountlessDB.settings.hideEmpty and true or false, false, "checkbox off")
  click(category("Combat"))
  t.eq(row("Total kills") ~= nil, true, "shown without a value")
  t.eq(row("Honorable kills"), nil, "the game only has your own")
  parts.searchBox:SetText("jumps")
  parts.searchBox:GetScript("OnTextChanged")(parts.searchBox)
  t.eq(row("Jumps"), nil, "search skips them too")
  ns.ClearSearch()
end)

t.test("inspecting: the heading names them, without your Hardcore teaser", function()
  local parts = ns.GetWindowParts()
  local teaser = ns.HardcoreTeaser
  ns.HardcoreTeaser = function()
    return "Hardcore arrives soon."
  end
  click(parts.summaryButton)
  local heading = parts.summary.tagline:GetText()
  t.eq(heading:find("Dolf Redmane", 1, true) ~= nil, true, "their name")
  t.eq(heading:find("did I", 1, true), nil, "not about you")
  t.eq(parts.summary.teaser:IsShown(), false, "no teaser")
  parts.removeButton:GetScript("OnClick")(parts.removeButton)
  click(parts.summaryButton)
  t.eq(parts.summary.tagline:GetText(), "How many times did I...?", "yours again")
  t.eq(parts.summary.teaser:IsShown(), true, "teaser back")
  ns.HardcoreTeaser = teaser
  ns.CompareWith("target")
  wow.fire("INSPECT_ACHIEVEMENT_READY", target.guid)
end)

t.test("inspecting: empty categories are grey and do nothing", function()
  ns.RefreshWindow()
  for _, name in ipairs({ "Skills", "Loot", "Rolls", "Social", "Time" }) do
    t.eq(category(name).unavailable, true, name)
  end
  t.eq(category("Character").unavailable, false, "has Times camped")
  click(category("Combat"))
  click(category("Time"))
  t.eq(category("Combat").selected:IsShown(), true, "the click did nothing")
  wow.tooltip = {}
  category("Time"):GetScript("OnEnter")(category("Time"))
  t.eq(tooltipHas("no statistics here"), true, "says why")
end)

t.test("inspecting: its own summary picks", function()
  local parts = ns.GetWindowParts()
  click(parts.summaryButton)
  t.eq(tileLabels():find("Total kills", 1, true) ~= nil, true, "inspect default")
  t.eq(tileLabels():find("Jumps", 1, true), nil, "not yours")
  t.eq(#ns.SummaryIDs(true), 8, "eight")
  for _, id in ipairs(ns.SummaryIDs(true)) do
    t.eq(ns.IsInspectable(ns.METRIC_BY_ID[id]), true, id)
  end
  t.eq(parts.summary.countsTitle:IsShown(), false, "no counts title")
  t.eq(parts.summary.counts[1]:IsShown(), false, "no counts")
  click(parts.summary.tiles[1], "RightButton")
  t.eq(#CountlessDB.settings.inspectSummary, 7, "removed from the inspect set")
  t.eq(CountlessDB.settings.summary, nil, "yours untouched")
  click(category("Character"))
  click(row("Times camped"), "RightButton")
  t.eq(CountlessDB.settings.inspectSummary[8], "timesCamped", "added by right-click")
  t.eq(row("Times camped").star:IsShown(), true, "starred from the inspect picks")
  ns.ToggleSummary("deaths", true) -- make room
  ns.ToggleSummary("jumps", true)
  t.eq(CountlessDB.settings.inspectSummary[8], nil, "a Countless-only stat can't be added")
  CountlessDB.settings.inspectSummary = nil
end)

t.test("your own view is unchanged after inspecting", function()
  local parts = ns.GetWindowParts()
  click(category("Deaths"))
  parts.removeButton:GetScript("OnClick")(parts.removeButton) -- Stop inspecting
  t.eq(category("Time").unavailable, false, "back")
  click(category("Character"))
  t.eq(row("Logins") ~= nil, true, "all rows")
  click(parts.summaryButton)
  t.eq(tileLabels():find("Jumps", 1, true) ~= nil, true, "your picks")
  t.eq(parts.summary.counts[1]:IsShown(), true, "counts")
  click(category("Time"))
  ns.CompareWith("target")
  wow.fire("INSPECT_ACHIEVEMENT_READY", target.guid)
  t.eq(parts.summary.frame:IsShown(), true, "opens on the summary")
  parts.picker:GetScript("OnClick")(parts.picker)
  for _, b in ipairs(parts.menuButtons) do
    if b:IsShown() and b.key == ns.charKey then
      click(b)
    end
  end
  click(category("Time"))
  parts.picker:GetScript("OnClick")(parts.picker)
  for _, b in ipairs(parts.menuButtons) do
    if b:IsShown() and b.key == ns.COMPARED_KEY then
      click(b)
    end
  end
  t.eq(parts.summary.frame:IsShown(), true, "an empty category falls back to the summary")
end)

t.test("inspecting in another language: boss kills say they need English", function()
  local parts = ns.GetWindowParts()
  t.eq(ns.compared ~= nil, true, "compared")
  local english = ns.IsEnglishClient
  ns.IsEnglishClient = function()
    return false
  end
  click(category("Dungeons and raids"))
  wow.tooltip = {}
  local line = row("Different bosses killed")
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("needs English"), true, "says why")
  t.eq(tooltipHas("No value for this player"), false, "not blamed on the player")
  click(parts.summaryButton)
  ns.IsEnglishClient = english
end)

t.test("closing the window ends inspecting", function()
  local parts = ns.GetWindowParts()
  ns.CompareWith("target")
  wow.fire("INSPECT_ACHIEVEMENT_READY", target.guid)
  t.eq(parts.window:IsShown(), true, "open")
  parts.window:Hide()
  t.eq(ns.compared, nil, "forgotten")
  ns.ToggleWindow()
  t.eq(parts.picker:GetText():find("Inspecting"), nil, "your own stats")
  t.eq(parts.summary.tagline:GetText(), "How many times did I...?", "your heading")
  ns.CompareWith("target")
  parts.window:Hide()
  t.eq(ns.CompareWaiting(), false, "request dropped")
  wow.fire("INSPECT_ACHIEVEMENT_READY", target.guid)
  t.eq(parts.window:IsShown(), false, "stays closed")
end)

t.done()
