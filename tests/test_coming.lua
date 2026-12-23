-- The Hardcore teaser and the "Coming next" data. Run from the repo root:
--   lua5.1 tests/test_coming.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
dofile("tests/support/game.lua")

local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")

local LAUNCH = ns.HARDCORE_LAUNCH
local DAY, HOUR = 86400, 3600
local TAIL = " Countless will be counting your close calls."

t.test("launch is 2027-02-04 23:00 UTC", function()
  t.eq(LAUNCH, 1801782000, "constant")
  t.eq(os.date("!%Y-%m-%d %H:%M", LAUNCH), "2027-02-04 23:00", "the date")
end)

t.test("the teaser counts days up, then says within a day", function()
  t.eq(ns.HardcoreTeaser(LAUNCH - 44 * DAY, false), "Hardcore arrives in 44 days." .. TAIL, "44 days")
  t.eq(ns.HardcoreTeaser(LAUNCH - 43 * DAY - HOUR, false), "Hardcore arrives in 43 days." .. TAIL, "a day later")
  local dec22 = (math.floor(LAUNCH / DAY) - 44) * DAY -- midnight UTC
  t.eq(os.date("!%Y-%m-%d", dec22), "2026-12-22", "the date")
  for hour = 0, 23 do
    t.eq(ns.HardcoreTeaser(dec22 + hour * HOUR, false), "Hardcore arrives in 44 days." .. TAIL, "December 22")
  end
  t.eq(ns.HardcoreTeaser(LAUNCH - 48 * HOUR, false), "Hardcore arrives in 2 days." .. TAIL, "2 days")
  t.eq(ns.HardcoreTeaser(LAUNCH - 25 * HOUR, false), "Hardcore arrives tomorrow." .. TAIL, "25 hours")
  t.eq(ns.HardcoreTeaser(LAUNCH - 24 * HOUR - 1, false), "Hardcore arrives tomorrow." .. TAIL, "just over 24 hours")
  t.eq(ns.HardcoreTeaser(LAUNCH - 24 * HOUR, false), "Hardcore arrives within a day." .. TAIL, "24 hours")
  t.eq(ns.HardcoreTeaser(LAUNCH - 1, false), "Hardcore arrives within a day." .. TAIL, "1 second before")
  t.eq(ns.HardcoreTeaser(LAUNCH - 1, true), "Hardcore arrives within a day." .. TAIL, "Hardcore player")
end)

t.test("after launch: 'is here' for 7 days, only without a Hardcore character", function()
  t.eq(ns.HardcoreTeaser(LAUNCH, false), "Hardcore is here.", "at launch")
  t.eq(ns.HardcoreTeaser(LAUNCH + 7 * DAY - 1, false), "Hardcore is here.", "7 days minus a second")
  t.eq(ns.HardcoreTeaser(LAUNCH + 7 * DAY, false), nil, "7 days")
  t.eq(ns.HardcoreTeaser(LAUNCH + 7 * DAY + 1, false), nil, "7 days plus a second")
  t.eq(ns.HardcoreTeaser(LAUNCH + DAY, true), nil, "with a Hardcore character")
end)

t.test("a Hardcore character is any saved character on that ruleset", function()
  t.eq(ns.HasHardcoreCharacter(), false, "none")
  CountlessDB.chars["Player-1-HC"] = { ruleset = "Hardcore" }
  t.eq(ns.HasHardcoreCharacter(), true, "one")
  CountlessDB.chars["Player-1-HC"] = nil
end)

t.test("an entry without an address isn't a feedback link", function()
  local links = ns.FeedbackLinks()
  t.eq(#links, 2, "GitHub and CurseForge")
  t.eq(links[1].url, "https://github.com/ProgTon/Countless/issues", "GitHub issues")
  t.eq(links[2].url, "https://www.curseforge.com/wow/addons/countless", "the CurseForge page")
  local curse = ns.FEEDBACK[2]
  local url = curse.url
  curse.url = nil
  t.eq(#ns.FeedbackLinks(), 1, "no address: not shown")
  curse.url = url
  for _, entry in ipairs(ns.FEEDBACK) do
    t.eq(entry.url == nil or entry.url:find("^https://") ~= nil, true, "no guessed addresses")
  end
end)

t.test("every group of the coming list has items", function()
  t.eq(#ns.COMING > 0, true, "groups")
  for _, group in ipairs(ns.COMING) do
    t.eq(#group.items > 0, true, group.title)
    for _, item in ipairs(group.items) do
      t.eq(#item <= 70, true, "short enough to fit the page on one line: " .. item) -- the page is ~650 px wide
    end
  end
end)

t.test("the Hardcore tooltip before and after launch", function()
  local before = ns.HardcoreTooltipLines(LAUNCH - 1)
  t.eq(before[1], "Hardcore", "title")
  t.eq(before[2], "Coming with Hardcore on February 4", "before")
  t.eq(before[#before], "See Coming next for more", "pointer")
  t.eq(ns.HardcoreTooltipLines(LAUNCH)[2], "Coming in a later version of Countless", "after")
end)

t.done()
