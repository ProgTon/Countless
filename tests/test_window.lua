-- The stats window and the formatting it uses, in a fake WoW API. Run from the repo root:
--   lua5.1 tests/test_window.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
local game = dofile("tests/support/game.lua")

-- The stub ignores SetPoint: keep each frame's and text's anchors, for the layout tests.
local function recordPoints(object)
  object.points = {}
  object.SetPoint = function(self, ...)
    self.points[#self.points + 1] = { ... }
  end
  return object
end
local StubCreateFrame = CreateFrame
function CreateFrame(...)
  local frame = recordPoints(StubCreateFrame(...))
  frame.CreateFontString = function(self)
    return recordPoints(wow.newObject(self))
  end
  return frame
end

local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)
C_Timer.RunPending() -- a second later: the login zone is read

local KEY = "Player-1-0000000A" -- the GUID in tests/support/game.lua

-- The shown row with this label, or nil.
local function row(label)
  for _, line in ipairs(ns.GetWindowParts().lines) do
    if line:IsShown() and line.label:GetText() == label then
      return line
    end
  end
end
-- The shown section header with this title, or nil.
local function header(title)
  for _, line in ipairs(ns.GetWindowParts().lines) do
    if line:IsShown() and not line.metric and line.title:GetText() == title then
      return line
    end
  end
end
-- The per-character rows shown under a stat's row, in order.
local function characterRows(label)
  local rows, found = {}, false
  for _, line in ipairs(ns.GetWindowParts().lines) do
    if line:IsShown() then
      if found and line.charKey then
        rows[#rows + 1] = line
      elseif found then
        break
      elseif line.metric and not line.charKey and line.label:GetText() == label then
        found = true
      end
    end
  end
  return rows
end
-- The shown menu entries' keys and header texts, in order: keys, false, or "# header".
local function menuList()
  local list = {}
  for _, b in ipairs(ns.GetWindowParts().menuButtons) do
    if b:IsShown() then
      list[#list + 1] = b.header and ("# " .. b.header) or b.key
    end
  end
  return list
end
-- The shown menu button for a character key (or false for all characters).
local function menuButton(key)
  for _, b in ipairs(ns.GetWindowParts().menuButtons) do
    if b:IsShown() and b.header == nil and b.key == key then
      return b
    end
  end
end
local function value(label)
  local line = row(label)
  return line and line.value:GetText()
end
local function click(button)
  button:GetScript("OnClick")(button)
end
local function tooltipHas(text)
  for _, line in ipairs(wow.tooltip) do
    if tostring(line):find(text, 1, true) then
      return true
    end
  end
  return false
end

t.test("number, time, money and name formatting", function()
  t.eq(ns.FormatNumber(1234567), "1,234,567", "millions")
  t.eq(ns.FormatNumber(999), "999", "hundreds")
  t.eq(ns.FormatNumber(0), "0", "zero")
  t.eq(ns.FormatNumber(-1234), "-1,234", "negative")
  t.eq(ns.FormatNumber(12.6), "13", "rounded")
  t.eq(ns.FormatDuration(5), "5s", "seconds")
  t.eq(ns.FormatDuration(65), "1m 5s", "minutes")
  t.eq(ns.FormatDuration(3700), "1h 1m", "hours")
  t.eq(ns.FormatDuration(90061), "1d 1h 1m", "days")
  t.eq(ns.FormatDuration(-3), "0s", "never negative")
  t.eq(ns.FormatCoins(12345), "1g 23s 45c", "without coin icons")
  C_CurrencyInfo = {
    GetCoinTextureString = function(copper)
      return "icons:" .. copper
    end,
  }
  t.eq(ns.FormatCoins(12345), "icons:12345", "with coin icons")
  C_CurrencyInfo = nil
  t.eq(ns.ClassColored("Prixzy", "MAGE"), "|cff3fc6eaPrixzy|r", "class colour")
  t.eq(ns.ClassColored("Odd", "NOPE"), "Odd", "unknown class")
  t.eq(ns.ClassColored("Odd", nil), "Odd", "no class")
end)

t.test("/countless opens and closes the window", function()
  SlashCmdList["COUNTLESS"]("")
  local parts = ns.GetWindowParts()
  t.eq(parts.window:IsShown(), true, "open")
  t.eq(UISpecialFrames[#UISpecialFrames], "CountlessWindow", "Escape closes it")
  SlashCmdList["COUNTLESS"]("")
  t.eq(parts.window:IsShown(), false, "closed")
  SlashCmdList["COUNTLESS"]("help")
  t.eq(wow.chat[#wow.chat]:find("open the stats window") ~= nil, true, "help")
end)

local function rightClick(line)
  line:GetScript("OnClick")(line, "RightButton")
end

local function tile(label)
  for _, t2 in ipairs(ns.GetWindowParts().summary.tiles) do
    if t2.metric and t2.label:GetText() == label then
      return t2
    end
  end
end

t.test("the window opens on the summary: tiles and metric counts", function()
  ns.ToggleWindow()
  local parts = ns.GetWindowParts()
  t.eq(parts.summaryButton.selected:IsShown(), true, "summary lit")
  t.eq(parts.categoryButtons[1].selected:IsShown(), false, "no category lit")
  t.eq(parts.summary.frame:IsShown(), true, "summary shown")
  t.eq(parts.scrollFrame:IsShown(), false, "stat rows hidden")
  t.eq(parts.summary.tagline:GetText(), "How many times did I...?", "tagline")
  t.eq(tile("Time logged in") ~= nil, true, "a default pick")
  t.eq(tile("Jumps").value:GetText(), "0", "picks are shown even without a value")
  local total, own, fromGame = ns.MetricCounts()
  t.eq(total, #ns.METRICS, "total")
  t.eq(own + fromGame >= total, true, "every metric is one or the other (or both)")
  t.eq(parts.summary.countsTitle:GetText(), "Countless in numbers", "counts have a title")
  local counts = parts.summary.counts
  t.eq(counts[1].label:GetText(), "Unique stats counted", "renamed")
  t.eq(counts[1].value:GetText(), ns.FormatNumber(total), "total shown")
  t.eq(counts[2].value:GetText(), ns.FormatNumber(own), "own shown")
  t.eq(counts[3].value:GetText(), ns.FormatNumber(fromGame), "from the game shown")
  wow.tooltip = {}
  counts[3]:GetScript("OnEnter")(counts[3])
  t.eq(tooltipHas("add up to more than the total"), true, "count tooltip")
  local deaths = tile("Deaths")
  wow.tooltip = {}
  deaths:GetScript("OnEnter")(deaths)
  t.eq(tooltipHas("Right-click to remove from the Dashboard"), true, "tile tooltip")
  deaths:GetScript("OnClick")(deaths, "LeftButton")
  t.eq(parts.summary.frame:IsShown(), false, "left-click opens the stat's category")
  t.eq(row("Deaths") ~= nil, true, "Deaths category")
  click(parts.summaryButton)
  t.eq(parts.summary.frame:IsShown(), true, "back")
end)

t.test("right-click adds a stat to the summary and removes it", function()
  local parts = ns.GetWindowParts()
  click(parts.categoryButtons[1])
  local line = row("Logins")
  wow.tooltip = {}
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("Right-click to show on the Dashboard"), true, "hint")
  rightClick(line)
  t.eq(#ns.SummaryIDs(), 8, "full: 8 defaults, not added")
  t.eq(wow.chat[#wow.chat]:find("at most 8", 1, true) ~= nil, true, "says why")
  click(parts.summaryButton)
  local deaths = tile("Deaths")
  deaths:GetScript("OnClick")(deaths, "RightButton")
  t.eq(tile("Deaths"), nil, "removed from the summary")
  t.eq(#CountlessDB.settings.summary, 7, "saved without it")
  t.eq(parts.summary.tiles[8].metric, nil, "an empty tile")
  t.eq(parts.summary.tiles[8].label:GetText():find("Right-click any stat", 1, true) ~= nil, true, "how to add")
  parts.summary.tiles[8]:GetScript("OnClick")(parts.summary.tiles[8], "RightButton") -- empty: nothing
  t.eq(#CountlessDB.settings.summary, 7, "unchanged")
  click(parts.categoryButtons[1])
  rightClick(row("Logins"))
  click(parts.summaryButton)
  t.eq(tile("Logins").value:GetText(), "1", "added, last")
  for _, id in ipairs(ns.SummaryIDs()) do
    ns.ToggleSummary(id)
  end
  t.eq(#ns.SummaryIDs(), 0, "emptied")
  ns.RefreshWindow()
  t.eq(parts.summary.tiles[1].label:GetText():find("Right-click any stat", 1, true) ~= nil, true, "first tile says how")
  CountlessDB.settings.summary = { "mountsSummoned", "emotes" }
  ns.RefreshWindow()
  t.eq(tile("Mounts summoned") ~= nil, true, "a saved pick stays, also when it's no longer a default")
  t.eq(tile("Different emotes used") ~= nil, true, "a renamed stat stays picked")
  t.eq(tile("Jumps"), nil, "the new default isn't added to saved picks")
  CountlessDB.settings.summary = { "noSuchStat", "logins" }
  ns.RefreshWindow()
  t.eq(tile("Logins") ~= nil, true, "unknown IDs skipped")
  ns.ToggleSummary("deaths")
  t.eq(CountlessDB.settings.summary[1], "logins", "unknown IDs dropped on change")
  CountlessDB.settings.summary = nil
  parts.searchBox:SetText("gold")
  parts.searchBox:GetScript("OnTextChanged")(parts.searchBox)
  t.eq(parts.summary.frame:IsShown(), false, "searching shows rows")
  ns.ClearSearch()
  ns.RefreshWindow()
  t.eq(parts.summary.frame:IsShown(), true, "summary again after the search")
  ns.ToggleWindow()
end)

t.test("a star marks the stats on the Dashboard", function()
  ns.ToggleWindow()
  local parts = ns.GetWindowParts()
  click(parts.categoryButtons[1])
  CountlessDB.settings.summary = { "deaths" }
  ns.RefreshWindow()
  local line = row("Logins")
  t.eq(line.star:IsShown(), false, "not picked")
  rightClick(line)
  t.eq(row("Logins").star:IsShown(), true, "picked")
  rightClick(row("Logins"))
  t.eq(row("Logins").star:IsShown(), false, "removed again")
  rightClick(row("Logins"))
  click(parts.categoryButtons[2])
  for _, shown in ipairs(parts.lines) do
    if shown:IsShown() and shown.metric then
      local picked = shown.metric.id == "deaths" or shown.metric.id == "logins"
      t.eq(shown.star:IsShown(), picked and not shown.charKey and not shown.detail, shown.label:GetText())
    end
  end
  parts.searchBox:SetText("logins")
  parts.searchBox:GetScript("OnTextChanged")(parts.searchBox)
  t.eq(row("Logins").star:IsShown(), true, "in search results too")
  ns.ClearSearch()
  CountlessDB.settings.summary = nil
  ns.ToggleWindow()
end)

t.test("the tooltip shows the share of played time a stat was counted for", function()
  ns.ToggleWindow()
  local parts = ns.GetWindowParts()
  click(parts.categoryButtons[1])
  local char = ns.char
  local savedGame = char.game
  char.game = { sessionTime = (char.stats.sessionTime or 0) * 2 + 7200 }
  local line = row("Logins")
  wow.tooltip = {}
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("% of played time)"), true, "coverage")
  char.game = savedGame
  wow.tooltip = {}
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("of played time"), false, "no /played: no coverage")
  char.stats.playHours = { ["21:00"] = 3700, ["08:00"] = 65 }
  click(parts.categoryButtons[13]) -- Time
  t.eq(value("Hours of the day played"), "2", "how many hours")
  line = row("Hours of the day played")
  wow.tooltip = {}
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("21:00 | 1h 1m"), true, "time per hour, most first")
  click(parts.summaryButton)
  ns.ToggleWindow()
end)

t.test("the first category shows this character's stats", function()
  ns.ToggleWindow()
  local parts = ns.GetWindowParts()
  click(parts.categoryButtons[1])
  t.eq(#parts.categoryButtons, 13, "categories")
  t.eq(header("Sessions") ~= nil, true, "section header")
  t.eq(row("Logins").toggle:IsShown(), false, "one character: nothing to expand")
  click(row("Logins"))
  t.eq(#characterRows("Logins"), 0, "clicking does nothing")
  t.eq(value("Logins"), "1", "logins")
  t.eq(value("UI reloads"), "0", "never counted shows 0")
  t.eq(parts.picker:GetText():find("Prixzy", 1, true) ~= nil, true, "picker shows the character")
  t.eq(parts.picker:GetText(), ns.ClassColored("Prixzy Ashveil", "MAGE"), "name only, no ruleset")
  t.eq(parts.removeButton:IsShown(), false, "can't remove this character")
end)

t.test("switching category", function()
  local parts = ns.GetWindowParts()
  game.money = 15000
  wow.fire("PLAYER_MONEY")
  click(parts.categoryButtons[3]) -- Wealth
  t.eq(value("Gold earned"), "1g 0s 0c", "money")
  t.eq(value("Logins"), nil, "other category's rows are hidden")
  t.eq(parts.categoryButtons[3].selected:IsShown(), true, "selected")
  t.eq(parts.categoryButtons[1].selected:IsShown(), false, "not selected")
end)

t.test("keyed stats: count in the row, top names in the tooltip", function()
  local parts = ns.GetWindowParts()
  game.zone = "Westfall"
  wow.fire("ZONE_CHANGED_NEW_AREA")
  click(parts.categoryButtons[6]) -- Travel
  t.eq(value("Zones visited"), "2", "zones")
  wow.tooltip = {}
  local line = row("Zones visited")
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("Westfall | 1"), true, "zone with its count")
  t.eq(tooltipHas("counted since"), true, "start date")
  t.eq(tooltipHas("started later"), false, "one character")
  t.eq(tooltipHas("Names are in your game client's language"), true, "language note")
end)

t.test("a long list stops at the top 10", function()
  for i = 1, 14 do
    ns.AddKeyed("zones", "Zone " .. i, i)
  end
  wow.tooltip = {}
  local line = row("Zones visited")
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("Zone 14 | 14"), true, "biggest first")
  t.eq(tooltipHas("Zone 4 |"), false, "cut off")
  t.eq(tooltipHas("and 6 more"), true, "rest counted")
end)

t.test("all characters: summed, records with their holder", function()
  CountlessDB.chars["Alt-Forever"] = {
    name = "Alt",
    realm = "Forever",
    class = "WARRIOR",
    level = 20,
    stats = { logins = 4, mostMoney = 999999 },
    since = { logins = 5000 },
  }
  local parts = ns.GetWindowParts()
  click(parts.picker)
  t.eq(parts.menu:IsShown(), true, "menu open")
  t.eq(table.concat(menuList(), "|", 1, 2), "# Normal|" .. KEY, "this character first in its ruleset")
  t.eq(menuButton(KEY).text:GetText():find("this character", 1, true) ~= nil, true, "marked in the menu")
  t.eq(menuButton(KEY).text:GetText():find("(Normal)", 1, true), nil, "the header names the ruleset")
  local list = menuList()
  t.eq(list[3], "# Unknown ruleset", "characters without a saved ruleset last")
  t.eq(list[4], "Alt-Forever", "under it")
  t.eq(list[5], false, "then all characters")
  t.eq(menuButton("Alt-Forever").text:GetText(), "Alt |cff888888Forever, level 20|r", "name, realm, level")
  click(menuButton(false))
  t.eq(parts.menu:IsShown(), false, "menu closed")
  t.eq(parts.picker:GetText(), "All characters", "picker")
  click(parts.categoryButtons[1])
  t.eq(value("Logins"), "5", "summed")
  wow.tooltip = {}
  local line = row("Logins")
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("started later"), true, "some characters started later")
  click(parts.categoryButtons[3])
  t.eq(value("Most gold owned"), "99g 99s 99c |cffd8d0c0(Alt)|r", "record holder")
  t.eq(parts.removeButton:IsShown(), false, "nothing to remove")
  click(parts.summaryButton)
  local gold = tile("Most gold owned")
  t.eq(gold.value:GetText(), "99g 99s 99c", "no name on the tile")
  wow.tooltip = {}
  gold:GetScript("OnEnter")(gold)
  t.eq(tooltipHas("Character: Alt"), true, "the holder is in the tooltip")
  local jumps = tile("Jumps")
  wow.tooltip = {}
  jumps:GetScript("OnEnter")(jumps)
  t.eq(tooltipHas("Character:"), false, "a sum has no holder")
end)

t.test("every row expands to each character's value, in every view", function()
  local parts = ns.GetWindowParts()
  click(parts.categoryButtons[1])
  t.eq(row("Logins").toggle:IsShown(), true, "two characters: can expand")
  t.eq(#characterRows("Logins"), 0, "collapsed at first")
  click(row("Logins"))
  local rows = characterRows("Logins")
  t.eq(#rows, 2, "one row per character")
  t.eq(rows[1].charKey, "Alt-Forever", "biggest first")
  t.eq(rows[1].label:GetText(), ns.ClassColored("Alt", "WARRIOR"), "class coloured name")
  t.eq(rows[1].value:GetText(), "4", "the character's value")
  t.eq(rows[2].charKey, KEY, "then the others")
  t.eq(rows[2].value:GetText(), "1", "this character's value")
  t.eq(value("Logins"), "5", "the stat's row still shows the total")
  t.eq(rows[1].viewed, false, "all characters: nobody highlighted")

  click(menuButton(KEY)) -- this character
  rows = characterRows("Logins")
  t.eq(#rows, 2, "still expanded for one character")
  t.eq(rows[2].viewed, true, "the viewed character is highlighted")
  t.eq(rows[1].viewed, false, "the other isn't")
  t.eq(value("Logins"), "1", "the stat's row shows the viewed character")

  wow.tooltip = {}
  rows[1]:GetScript("OnEnter")(rows[1])
  t.eq(tooltipHas("Alt"), true, "tooltip names the character")
  t.eq(tooltipHas("counted since 01 Jan 1970"), true, "and that character's start date")
  t.eq(tooltipHas("Click to"), false, "a character's row doesn't expand")

  click(parts.categoryButtons[3]) -- Wealth
  click(row("Most gold owned"))
  rows = characterRows("Most gold owned")
  t.eq(rows[1].charKey, "Alt-Forever", "records: highest first")
  t.eq(rows[1].value:GetText(), "99g 99s 99c", "no holder in a character's row")
  click(row("Gold looted"))
  rows = characterRows("Gold looted")
  t.eq(rows[1].value:GetText(), "|cff888888--|r", "no value from the game")
  t.eq(rows[2].value:GetText(), "|cff888888--|r", "none either")

  click(parts.categoryButtons[1])
  t.eq(#characterRows("Logins"), 2, "stays expanded after switching category")
  wow.tooltip = {}
  local line = row("Logins")
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("Click to hide the characters"), true, "tooltip says how to collapse")
  click(line)
  t.eq(#characterRows("Logins"), 0, "clicking again collapses")
  t.eq(value("UI reloads"), "0", "rows below move back up")
end)

t.test("namesakes are told apart by ruleset, and by level on the same one", function()
  local parts = ns.GetWindowParts()
  CountlessDB.chars["Player-3-0000000D"] = {
    name = "Prixzy Ashveil",
    realm = "Forever",
    ruleset = "PvP",
    class = "MAGE",
    level = 40,
    stats = { logins = 3 },
    since = {},
  }
  CountlessDB.chars["Player-2-0000000B"] = {
    name = "Prixzy Ashveil",
    realm = "Forever",
    ruleset = "Normal",
    class = "MAGE",
    level = 30,
    stats = { logins = 2 },
    since = {},
  }
  click(parts.categoryButtons[1])
  local wasCollapsed = #characterRows("Logins") == 0
  if wasCollapsed then
    click(row("Logins"))
  end
  local labels = {}
  for _, line in ipairs(characterRows("Logins")) do
    labels[line.charKey] = line.label:GetText()
  end
  local name = ns.ClassColored("Prixzy Ashveil", "MAGE")
  t.eq(labels[KEY], name .. " |cffd8d0c0(Normal)|r |cffd8d0c0level 10|r", "this one")
  t.eq(labels["Player-2-0000000B"], name .. " |cffd8d0c0(Normal)|r |cffd8d0c0level 30|r", "same ruleset: level")
  t.eq(labels["Player-3-0000000D"], name .. " |cffd8d0c0(PvP)|r", "other ruleset: no level needed")
  t.eq(labels["Alt-Forever"], ns.ClassColored("Alt", "WARRIOR"), "others unchanged")
  click(parts.picker)
  t.eq(table.concat(menuList(), ", ", 1, 6),
    "# Normal, " .. KEY .. ", Player-2-0000000B, # PvP, Player-3-0000000D, # Unknown ruleset",
    "grouped by ruleset in the game's order, this character first")
  t.eq(menuButton("Player-3-0000000D").text:GetText(),
    ns.ClassColored("Prixzy Ashveil", "MAGE") .. " |cff888888Forever, level 40|r", "no ruleset in the row")
  local headerButton = parts.menuButtons[4]
  headerButton:GetScript("OnClick")(headerButton)
  t.eq(parts.menu:IsShown(), true, "a header isn't clickable")
  click(parts.picker)
  if wasCollapsed then
    click(row("Logins"))
  end
  CountlessDB.chars["Player-2-0000000B"], CountlessDB.chars["Player-3-0000000D"] = nil, nil
  ns.RefreshWindow()
end)

t.test("the picker fits its text, up to a limit; the menu fits its widest row", function()
  local parts = ns.GetWindowParts()
  local fs = parts.picker:GetFontString()
  local widths, set = {}, {}
  parts.picker.SetWidth = function(_, w)
    widths[#widths + 1] = w
  end
  fs.SetWidth = function(_, w)
    set.text = w
  end
  fs.GetStringWidth = function()
    return 150
  end
  ns.RefreshWindow()
  t.eq(widths[#widths], 200, "short name: the minimum")
  fs.GetStringWidth = function()
    return 220
  end
  ns.RefreshWindow()
  t.eq(widths[#widths], 250, "grows with the text")
  fs.GetStringWidth = function()
    return 400
  end
  ns.RefreshWindow()
  t.eq(widths[#widths], 270, "stops before the title")
  t.eq(set.text, 250, "the text is cut off inside the button")
  parts.picker.SetWidth, fs.SetWidth, fs.GetStringWidth = nil, nil, nil

  local menuWidth
  parts.menu.SetWidth = function(_, w)
    menuWidth = w
  end
  click(parts.picker)
  t.eq(menuWidth, 260, "unknown text width: the minimum")
  click(parts.picker)
  parts.menu.SetWidth = nil
end)

t.test("session time is live while the window is open", function()
  local parts = ns.GetWindowParts()
  click(menuButton(KEY)) -- back to this character
  click(parts.categoryButtons[13]) -- Time
  wow.clock = wow.clock + 125
  C_Timer.RunPending()
  t.eq(value("Time logged in"), "2m 5s", "updated by the refresh loop")
  t.eq(#C_Timer.pending, 1, "one loop")
  parts.window:Hide()
  C_Timer.RunPending()
  t.eq(#C_Timer.pending, 0, "loop stops when closed")
  ns.ToggleWindow()
  ns.ToggleWindow()
  ns.ToggleWindow()
  C_Timer.RunPending()
  t.eq(#C_Timer.pending, 1, "reopening doesn't start a second loop")
end)

t.test("removing a character needs two clicks", function()
  local parts = ns.GetWindowParts()
  click(parts.picker)
  click(menuButton("Alt-Forever")) -- Alt
  t.eq(parts.removeButton:IsShown(), true, "shown for another character")
  click(parts.removeButton)
  t.eq(parts.removeButton:GetText(), "Click again to remove", "armed")
  t.eq(CountlessDB.chars["Alt-Forever"] ~= nil, true, "not yet")
  -- After a few seconds it disarms. Run only the disarm timer, not the refresh loop.
  C_Timer.RunPending()
  t.eq(parts.removeButton:GetText(), "Remove character", "disarmed")
  click(parts.removeButton)
  click(parts.removeButton)
  t.eq(CountlessDB.chars["Alt-Forever"], nil, "removed")
  t.eq(wow.chat[#wow.chat]:find("Removed Alt-Forever", 1, true) ~= nil, true, "confirmed in chat")
  t.eq(parts.picker:GetText():find("Prixzy", 1, true) ~= nil, true, "back to this character")
  t.eq(parts.removeButton:IsShown(), false, "hidden again")
end)

t.test("a selected character that disappears falls back to this one", function()
  CountlessDB.chars["Gone-Forever"] = { name = "Gone", stats = {} } -- no realm, class or level
  local parts = ns.GetWindowParts()
  click(parts.picker)
  t.eq(menuButton("Gone-Forever").text:GetText(), "Gone |cff888888|r", "missing details don't break the menu")
  click(menuButton("Gone-Forever"))
  click(parts.categoryButtons[1])
  click(row("Logins"))
  local rows = characterRows("Logins")
  t.eq(#rows, 2, "a character without details still gets a row")
  t.eq(rows[2].label:GetText(), "Gone", "named by its name")
  t.eq(rows[2].value:GetText(), "|cff888888--|r", "never counted on it: no value, not 0")
  t.eq(rows[2].viewed, true, "highlighted while viewed")
  CountlessDB.chars["Gone-Forever"] = nil
  ns.RefreshWindow()
  t.eq(parts.picker:GetText():find("Prixzy", 1, true) ~= nil, true, "fallback")
end)

local function search(text)
  local box = ns.GetWindowParts().searchBox
  box:SetText(text)
  box:GetScript("OnTextChanged")(box, true)
end
-- The shown section headers' titles, in order.
local function headers()
  local list = {}
  for _, line in ipairs(ns.GetWindowParts().lines) do
    if line:IsShown() and not line.metric and line.bannerMiddle:IsShown() then
      list[#list + 1] = line.title:GetText()
    end
  end
  return table.concat(list, " | ")
end

t.test("search shows matching stats from every category", function()
  local parts = ns.GetWindowParts()
  click(parts.categoryButtons[1])
  search("  GOLD ")
  t.eq(value("Gold earned") ~= nil, true, "a stat name matches, case and spaces ignored")
  t.eq(value("Gold looted") ~= nil, true, "in another section too")
  t.eq(value("Logins"), nil, "the category's other stats are hidden")
  t.eq(header("Wealth: Gold") ~= nil, true, "headers name the category")
  t.eq(parts.categoryButtons[1].selected:IsShown(), false, "no category lit while searching")

  search("deaths in")
  t.eq(headers(), "Deaths: Deaths", "one section")
  t.eq(value("Deaths in instances") ~= nil, true, "found")

  search("combat")
  t.eq(value("Critters killed") ~= nil, true, "a category name shows all its stats")
  t.eq(value("Fights") ~= nil, true, "every section of it")

  search("kills")
  t.eq(value("Total kills") ~= nil, true, "stat names")
  t.eq(value("Different bosses killed"), nil, "no match: hidden")
  t.eq(headers(), "Skills: Skills | Skills: Professions | Combat: Kills | Combat: PvP",
    "a category name match (Skills too), and Honorable kills")

  search("%(|r[")
  t.eq(parts.lines[1].title:GetText(), "|cff888888No stats match|r", "pattern characters are plain text")
  search("-")
  t.eq(value("5-player dungeons entered") ~= nil, true, "a dash matches literally")
  search("zzz")
  t.eq(headers(), "", "no sections")
  t.eq(parts.lines[1].title:GetText(), "|cff888888No stats match|r", "says so")
  t.eq(parts.lines[2]:IsShown(), false, "nothing else")

  search("gold")
  click(parts.categoryButtons[1])
  t.eq(parts.searchBox:GetText(), "", "clicking a category clears the search")
  t.eq(value("Logins") ~= nil, true, "and shows the category")
  t.eq(value("Gold earned"), nil, "not the results")
  t.eq(parts.categoryButtons[1].selected:IsShown(), true, "lit again")

  search("")
  t.eq(value("Logins") ~= nil, true, "an empty search shows the category")
end)

t.test("hiding stats with no value keeps zeros", function()
  local parts = ns.GetWindowParts()
  CountlessDB.settings.hideEmpty = false
  click(parts.categoryButtons[1])
  t.eq(parts.hideEmptyCheck:GetChecked(), false, "unchecked by default")
  t.eq(value("UI reloads"), "0", "a zero")
  click(parts.categoryButtons[3]) -- Wealth: the game's income statistics aren't read
  t.eq(value("Total gold acquired"), "|cff888888--|r", "shown while unchecked")

  parts.hideEmptyCheck:SetChecked(true)
  click(parts.hideEmptyCheck)
  t.eq(CountlessDB.settings.hideEmpty, true, "saved")
  t.eq(value("Total gold acquired"), nil, "-- is hidden")
  click(parts.categoryButtons[1])
  t.eq(value("UI reloads"), "0", "0 still shows")
  t.eq(value("Logins"), "1", "values show")
  t.eq(row("Logins").stripe:IsShown(), true, "striped")

  click(parts.categoryButtons[11]) -- Consumables: all from the game, none read
  t.eq(headers(), "", "an empty section loses its banner")
  t.eq(parts.lines[1].title:GetText(), "|cff888888No stats with a value yet|r", "says so")

  search("killing")
  t.eq(value("Killing blows"), nil, "search hides them too")
  t.eq(value("Killing blows in the world"), nil, "all of them")
  t.eq(parts.lines[1].title:GetText(), "|cff888888No matching stats have a value yet|r", "nothing left")

  search("")
  click(parts.categoryButtons[3])
  parts.hideEmptyCheck:SetChecked(false)
  click(parts.hideEmptyCheck)
  t.eq(CountlessDB.settings.hideEmpty, false, "saved off")
  t.eq(value("Total gold acquired"), "|cff888888--|r", "shown again")
end)

t.test("hiding empty stats in per-character rows", function()
  local parts = ns.GetWindowParts()
  CountlessDB.chars["Player-9-0000000F"] = {
    name = "Late Comer",
    realm = "Forever",
    class = "WARRIOR",
    stats = {},
    since = {}, -- hasn't logged in since these stats were added
  }
  click(parts.categoryButtons[1])
  if #characterRows("Logins") == 0 then
    click(row("Logins"))
  end
  local rows = characterRows("Logins")
  local last = rows[#rows]
  t.eq(last.charKey, "Player-9-0000000F", "no value sorts last")
  t.eq(last.value:GetText(), "|cff888888--|r", "shown as --")
  wow.tooltip = {}
  last:GetScript("OnEnter")(last)
  t.eq(tooltipHas("not counted yet"), true, "the tooltip says why")
  local before = #rows
  CountlessDB.settings.hideEmpty = true
  ns.RefreshWindow()
  rows = characterRows("Logins")
  t.eq(#rows, before - 1, "hidden with the toggle")
  t.eq(rows[#rows].value:GetText() ~= "|cff888888--|r", true, "counted ones stay")
  CountlessDB.settings.hideEmpty = false
  CountlessDB.chars["Player-9-0000000F"] = nil
  ns.RefreshWindow()
end)

t.test("clicking a category starts it at the top", function()
  local parts = ns.GetWindowParts()
  local scroll
  parts.scrollFrame.SetVerticalScroll = function(_, v)
    scroll = v
  end
  click(parts.categoryButtons[3])
  t.eq(scroll, 0, "scrolled to the top")
  parts.scrollFrame.SetVerticalScroll = nil
end)

t.test("the category list never reaches the checkbox: extra categories scroll", function()
  local parts = ns.GetWindowParts()
  -- Summary, the real categories, Hardcore and Coming next:
  t.eq(ns.CategoryScrollRange(#parts.categoryButtons + 3), 0, "today's buttons all fit")
  t.eq(ns.CategoryScrollRange(16), 0, "16 fit")
  t.eq(parts.categoryList.range, 0, "so the list doesn't scroll")
  t.eq(ns.CategoryScrollRange(17) > 0, true, "17 scroll instead of overlapping")
  t.eq(ns.CategoryScrollRange(30), ns.CategoryScrollRange(29) + 26, "a row further per category")
end)

t.test("a long character menu has a maximum height and scrolls", function()
  local parts = ns.GetWindowParts()
  for i = 1, 25 do
    CountlessDB.chars[string.format("Player-1-ALT%02d", i)] = {
      name = string.format("Alt%02d Test", i),
      realm = "Forever",
      ruleset = "Normal",
      class = "MAGE",
      stats = {},
    }
  end
  parts.menu:Hide()
  click(parts.picker)
  local shown = menuList()
  t.eq(#shown, 16, "16 rows at most")
  t.eq(parts.menu.up:IsShown(), false, "nothing above")
  t.eq(parts.menu.down:IsShown(), true, "more below")
  local wheel = parts.menu:GetScript("OnMouseWheel")
  wheel(parts.menu, -1)
  t.eq(menuList()[1] ~= shown[1], true, "the wheel scrolls")
  t.eq(parts.menu.up:IsShown(), true, "now something above")
  for _ = 1, 20 do
    wheel(parts.menu, -1)
  end
  local list = menuList()
  t.eq(#list, 16, "still 16 rows")
  t.eq(list[#list], false, "All characters is reachable at the end")
  t.eq(parts.menu.down:IsShown(), false, "nothing more below")
  click(menuButton("Player-1-ALT25"))
  t.eq(parts.menu:IsShown(), false, "picked")
  click(parts.picker)
  t.eq(menuButton("Player-1-ALT25") ~= nil, true, "reopens with the viewed character in sight")
  click(parts.menu.up)
  t.eq(parts.menu.down:IsShown(), true, "the arrow scrolls back up")
  t.eq(menuButton("Player-1-ALT25"), nil, "and the last rows are out of sight")
  parts.menu:Hide()
  for i = 1, 25 do
    CountlessDB.chars[string.format("Player-1-ALT%02d", i)] = nil
  end
  ns.RefreshWindow() -- the viewed character is gone: back to this one
end)

t.test("Time per level opens to one row per level, with the characters in the tooltip", function()
  local level = ns.char.level
  ns.char.level, ns.char.stats.levelTimes = 10, { ["9"] = 3600, ["10"] = 60 }
  ns.GetWindowParts().searchBox:SetText("time per level")
  ns.GetWindowParts().searchBox:GetScript("OnTextChanged")(ns.GetWindowParts().searchBox)
  local line = row("Time per level")
  t.eq(line.value:GetText(), "1h 0m", "the average")
  t.eq(line.toggle:IsShown(), true, "opens")
  t.eq(row("Level 9"), nil, "closed at first")
  line:GetScript("OnClick")(line, "LeftButton")
  t.eq(row("Level 9").value:GetText(), "1h 0m", "level 9")
  t.eq(row("Level 10").value:GetText(), "1m 0s so far", "the current level")
  wow.tooltip = {}
  row("Level 9"):GetScript("OnEnter")(row("Level 9"))
  t.eq(tooltipHas(ns.char.name), true, "this character's name")
  line:GetScript("OnClick")(line, "LeftButton")
  ns.char.level = level
  ns.ClearSearch()
end)

local function typeInto(box, text)
  box:SetText(text)
  box:GetScript("OnTextChanged")(box, true)
end

t.test("Hardcore: a grey button that does nothing, with a tooltip", function()
  local parts = ns.GetWindowParts()
  t.eq(#parts.categoryButtons, 13, "real categories unchanged")
  click(parts.summaryButton)
  click(parts.hardcoreButton)
  t.eq(parts.summary.frame:IsShown(), true, "still on the summary")
  t.eq(parts.hardcoreButton.selected:IsShown(), false, "never lit")
  click(parts.categoryButtons[1])
  click(parts.hardcoreButton)
  t.eq(parts.scrollFrame:IsShown(), true, "still on the category")
  t.eq(parts.categoryButtons[1].selected:IsShown(), true, "the category stays lit")
  t.eq(ns.METRIC_BY_ID.hardcore, nil, "not a metric")
  game.serverTime = ns.HARDCORE_LAUNCH - 100
  wow.tooltip = {}
  parts.hardcoreButton:GetScript("OnEnter")(parts.hardcoreButton)
  t.eq(tooltipHas("Coming with Hardcore on February 4"), true, "before launch")
  t.eq(tooltipHas("Deaths from falling and drowning"), true, "the Hardcore items")
  t.eq(tooltipHas("See Coming next for more"), true, "points to the page")
  game.serverTime = ns.HARDCORE_LAUNCH + 100
  wow.tooltip = {}
  parts.hardcoreButton:GetScript("OnEnter")(parts.hardcoreButton)
  t.eq(tooltipHas("Coming in a later version of Countless"), true, "after launch")
  game.serverTime = nil
end)

t.test("Coming next opens, search shows stats, clearing the search returns", function()
  local parts = ns.GetWindowParts()
  click(parts.comingButton)
  t.eq(parts.coming.frame:IsShown(), true, "page shown")
  t.eq(parts.summary.frame:IsShown(), false, "summary hidden")
  t.eq(parts.scrollFrame:IsShown(), false, "stats hidden")
  t.eq(parts.comingButton.selected:IsShown(), true, "lit")
  t.eq(parts.summaryButton.selected:IsShown(), false, "summary not lit")
  parts.searchBox:SetText("deaths")
  parts.searchBox:GetScript("OnTextChanged")(parts.searchBox)
  t.eq(parts.coming.frame:IsShown(), false, "page hidden while searching")
  t.eq(parts.scrollFrame:IsShown(), true, "results shown")
  t.eq(parts.comingButton.selected:IsShown(), false, "not lit while searching")
  parts.searchBox:SetText("")
  parts.searchBox:GetScript("OnTextChanged")(parts.searchBox)
  t.eq(parts.coming.frame:IsShown(), true, "back on the page")
  t.eq(parts.scrollFrame:IsShown(), false, "stats hidden again")
  click(parts.summaryButton)
  t.eq(parts.coming.frame:IsShown(), false, "the summary replaces it")
  t.eq(parts.summary.frame:IsShown(), true, "summary shown")
end)

t.test("Coming next: items share one indent, headings and boxes stay at the margin", function()
  local coming = ns.GetWindowParts().coming
  local function left(object) -- from the page's left edge, through the chain of anchors
    if object == coming.frame then
      return 0
    end
    local _, relative, _, x = unpack(object.points[1])
    return left(relative) + x
  end
  for _, text in ipairs(coming.texts) do
    t.eq(left(text), text:GetText():sub(1, 2) == "- " and 20 or 12, text:GetText())
  end
  for _, box in ipairs(coming.boxes) do
    t.eq(left(box), 12, box.url)
  end
end)

t.test("Coming next: only addresses that exist get a box, and typing can't change them", function()
  local parts = ns.GetWindowParts()
  t.eq(#parts.coming.boxes, 2, "GitHub and CurseForge")
  local box = parts.coming.boxes[1]
  t.eq(box:GetText(), "https://github.com/ProgTon/Countless/issues", "the address")
  typeInto(box, "https://github.com/ProgTon/Countless/issuesX")
  t.eq(box:GetText(), "https://github.com/ProgTon/Countless/issues", "typing is undone")
  typeInto(box, "")
  t.eq(box:GetText(), "https://github.com/ProgTon/Countless/issues", "deleting is undone")
  box:SetText("changed by the addon")
  box:GetScript("OnTextChanged")(box, false)
  t.eq(box:GetText(), "changed by the addon", "only typing is blocked")
  box:SetText("https://github.com/ProgTon/Countless/issues")
end)

t.test("Coming next: Escape, Enter, hiding the page and closing the window release the keyboard", function()
  local parts = ns.GetWindowParts()
  local box = parts.coming.boxes[1]
  local cleared = 0
  box.ClearFocus = function()
    cleared = cleared + 1
  end
  box:GetScript("OnEscapePressed")(box)
  t.eq(cleared, 1, "Escape")
  box:GetScript("OnEnterPressed")(box)
  t.eq(cleared, 2, "Enter")
  click(parts.comingButton)
  click(parts.summaryButton)
  t.eq(cleared, 3, "leaving the page")
  click(parts.comingButton)
  parts.window:Hide()
  t.eq(cleared >= 4, true, "closing the window")
  parts.window:Show()
  box.ClearFocus = nil
  click(parts.summaryButton)
end)

t.test("the summary shows the Hardcore teaser and moves the tiles down for it", function()
  local parts = ns.GetWindowParts()
  click(parts.summaryButton)
  local summary = parts.summary
  t.eq(summary.teaser:IsShown(), true, "teaser shown")
  t.eq(summary.teaser:GetText():find("Hardcore arrives in", 1, true) ~= nil, true, "text")
  t.eq(summary.shift > 0, true, "tiles moved down")
  game.serverTime = ns.HARDCORE_LAUNCH + 30 * 86400
  ns.RefreshWindow()
  t.eq(summary.teaser:IsShown(), false, "gone a week after launch")
  t.eq(summary.shift, 0, "tiles back in their old places")
  game.serverTime = ns.HARDCORE_LAUNCH + 100
  CountlessDB.chars["Player-1-HC"] = { ruleset = "Hardcore" }
  ns.RefreshWindow()
  t.eq(summary.teaser:IsShown(), false, "no 'is here' for a Hardcore player")
  CountlessDB.chars["Player-1-HC"] = nil
  ns.RefreshWindow()
  t.eq(summary.teaser:GetText(), "Hardcore is here.", "for everyone else")
  game.serverTime = nil
  ns.RefreshWindow()
  t.eq(summary.shift > 0, true, "and back before launch")
end)

t.test("a closed row with its own rows doesn't build them", function()
  local metric = ns.METRIC_BY_ID.skillUps
  local original, built = metric.details, 0
  metric.details = function(...)
    built = built + 1
    return original(...)
  end
  ns.char.stats.skillUps, ns.char.stats.skillNames = 2, { Mining = 2 }
  click(ns.GetWindowParts().categoryButtons[2])
  ns.RefreshWindow()
  t.eq(row("Skill-ups").canExpand, true, "can be opened")
  t.eq(built, 0, "not built while closed")
  click(row("Skill-ups"))
  t.eq(built > 0, true, "built when opened")
  t.eq(row("Mining").value:GetText(), "2", "its row shows")
  click(row("Skill-ups"))
  t.eq(row("Mining"), nil, "gone when closed")
  metric.details = original
  ns.char.stats.skillUps, ns.char.stats.skillNames = nil, nil
end)

t.test("moving the window saves its position", function()
  local w = ns.GetWindowParts().window
  w:GetScript("OnDragStop")(w)
  t.eq(CountlessDB.settings.window.point, "CENTER", "saved")
end)

t.done()
