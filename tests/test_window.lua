-- The stats window and the formatting it uses, in a fake WoW API. Run from the repo root:
--   lua5.1 tests/test_window.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
local game = dofile("tests/support/game.lua")

local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)

local KEY = "Prixzy-Forever"

-- The shown row with this label, or nil.
local function row(label)
  for _, line in ipairs(ns.GetWindowParts().lines) do
    if line:IsShown() and line.label:GetText() == label then
      return line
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

t.test("the first category shows this character's stats", function()
  ns.ToggleWindow()
  local parts = ns.GetWindowParts()
  t.eq(#parts.categoryButtons, 9, "categories")
  t.eq(row("Sessions") ~= nil, true, "section header")
  t.eq(value("Logins"), "1", "logins")
  t.eq(value("UI reloads"), "0", "never counted shows 0")
  t.eq(parts.picker:GetText():find("Prixzy", 1, true) ~= nil, true, "picker shows the character")
  t.eq(parts.picker:GetText():find("this character", 1, true) ~= nil, true, "marked as this one")
  t.eq(parts.removeButton:IsShown(), false, "can't remove this character")
end)

t.test("switching category", function()
  local parts = ns.GetWindowParts()
  game.money = 15000
  wow.fire("PLAYER_MONEY")
  click(parts.categoryButtons[2]) -- Wealth
  t.eq(value("Gold earned"), "1g 0s 0c", "money")
  t.eq(value("Logins"), nil, "other category's rows are hidden")
  t.eq(parts.categoryButtons[2].selected:IsShown(), true, "selected")
  t.eq(parts.categoryButtons[1].selected:IsShown(), false, "not selected")
end)

t.test("keyed stats: count in the row, top names in the tooltip", function()
  local parts = ns.GetWindowParts()
  game.zone = "Westfall"
  wow.fire("ZONE_CHANGED_NEW_AREA")
  click(parts.categoryButtons[3]) -- Travel
  t.eq(value("Zones visited"), "2", "zones")
  wow.tooltip = {}
  local line = row("Zones visited")
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("Westfall | 1"), true, "zone with its count")
  t.eq(tooltipHas("counted since"), true, "start date")
  t.eq(tooltipHas("started later"), false, "one character")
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
  t.eq(parts.menuButtons[1].key, KEY, "this character first")
  t.eq(parts.menuButtons[2].key, "Alt-Forever", "then the others")
  t.eq(parts.menuButtons[3].key, false, "then all characters")
  t.eq(parts.menuButtons[2].text:GetText(), "Alt |cff888888Forever, level 20|r", "name, realm, level")
  click(parts.menuButtons[3])
  t.eq(parts.menu:IsShown(), false, "menu closed")
  t.eq(parts.picker:GetText(), "All characters", "picker")
  click(parts.categoryButtons[1])
  t.eq(value("Logins"), "5", "summed")
  wow.tooltip = {}
  local line = row("Logins")
  line:GetScript("OnEnter")(line)
  t.eq(tooltipHas("started later"), true, "some characters started later")
  click(parts.categoryButtons[2])
  t.eq(value("Most gold owned"), "99g 99s 99c |cff888888(Alt)|r", "record holder")
  t.eq(parts.removeButton:IsShown(), false, "nothing to remove")
end)

t.test("session time is live while the window is open", function()
  local parts = ns.GetWindowParts()
  click(parts.menuButtons[1]) -- back to this character
  click(parts.categoryButtons[9]) -- Time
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
  click(parts.menuButtons[2]) -- Alt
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
  t.eq(parts.picker:GetText():find("this character", 1, true) ~= nil, true, "back to this character")
  t.eq(parts.removeButton:IsShown(), false, "hidden again")
end)

t.test("a selected character that disappears falls back to this one", function()
  CountlessDB.chars["Gone-Forever"] = { name = "Gone", stats = {} } -- no realm, class or level
  local parts = ns.GetWindowParts()
  click(parts.picker)
  t.eq(parts.menuButtons[2].text:GetText(), "Gone |cff888888|r", "missing details don't break the menu")
  click(parts.menuButtons[2])
  CountlessDB.chars["Gone-Forever"] = nil
  ns.RefreshWindow()
  t.eq(parts.picker:GetText():find("this character", 1, true) ~= nil, true, "fallback")
end)

t.test("moving the window saves its position", function()
  local w = ns.GetWindowParts().window
  w:GetScript("OnDragStop")(w)
  t.eq(CountlessDB.settings.window.point, "CENTER", "saved")
end)

t.done()
