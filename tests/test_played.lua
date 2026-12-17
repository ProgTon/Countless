-- Time logged in from /played: asked once per login, chat frames left alone, carried over a
-- /reload, and the window showing the total. Run from the repo root:
--   lua5.1 tests/test_played.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
dofile("tests/support/game.lua")

-- A chat frame that prints /played, and the request API.
local chat = CreateFrame("Frame", "ChatFrame1")
chat.AddMessage = function() end
local printed = {}
chat:RegisterEvent("TIME_PLAYED_MSG")
chat:SetScript("OnEvent", function(_, _, total)
  printed[#printed + 1] = total
end)
local requests = 0
function RequestTimePlayed()
  requests = requests + 1
end
wow.clock = 1000
local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)

-- A /reload (or with login = true, logging out and in again): the old Lua state's frames go
-- quiet, the addon loads fresh on the same SavedVariables.
local function reload(login)
  if not login then -- a login's logout is fired by the test, at the time it happened
    wow.fire("PLAYER_LOGOUT")
  end
  for _, f in ipairs(wow.frames) do
    if f ~= chat then
      f:UnregisterAllEvents()
    end
  end
  ns = wow.loadAddon("Countless")
  wow.fire("ADDON_LOADED", "Countless")
  wow.fire("PLAYER_LOGIN")
  wow.fire("PLAYER_ENTERING_WORLD", login == true, not login)
end

-- Through ns.charKey, so the tests don't depend on how characters are keyed.
local KEY = ns.charKey
local function char()
  return CountlessDB.chars[KEY]
end

t.test("login asks for /played; chat frames are left alone", function()
  t.eq(requests, 1, "asked once")
  t.eq(chat:IsEventRegistered("TIME_PLAYED_MSG"), true, "chat still listens")
  wow.fire("TIME_PLAYED_MSG", 360000, 3600)
  t.eq(#printed, 1, "printed by the chat")
  t.eq(char().game.sessionTime, 360000, "total stored")
end)

t.test("a /played the player types prints and updates the total", function()
  wow.clock = 1100
  wow.fire("TIME_PLAYED_MSG", 360100, 3700)
  t.eq(#printed, 2, "printed")
  t.eq(char().game.sessionTime, 360100, "updated")
end)

t.test("the total keeps growing with the session; own count stays separate", function()
  wow.clock = 1400
  ns.FlushSession()
  t.eq(char().game.sessionTime, 360400, "total + time since it arrived")
  t.eq(char().stats.sessionTime, 400, "Countless's own count")
  local v, _, fromGame = ns.GetStat(KEY, "sessionTime")
  t.eq(v, 360400, "shown value")
  t.eq(fromGame, true, "marked as the game's")
  t.eq((ns.GetOwnStat(KEY, "sessionTime")), 400, "own value")
end)

t.test("reading the game's statistics doesn't erase it", function()
  ns.ReadGameStats()
  t.eq(char().game.sessionTime, 360400, "kept")
end)

t.test("a /reload doesn't ask again; the saved total carries on", function()
  reload() -- at 1400
  t.eq(requests, 1, "not asked")
  wow.clock = 1450
  ns.FlushSession()
  t.eq(char().game.sessionTime, 360450, "saved total + time since it was saved")
end)

t.test("other loading screens don't ask", function()
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  t.eq(requests, 1, "not asked")
end)

t.test("logout adds the time since the total arrived", function()
  wow.clock = 1500
  wow.fire("PLAYER_LOGOUT")
  t.eq(char().game.sessionTime, 360500, "up to logout")
end)

t.test("a /reload after a login without an answer doesn't carry an old total", function()
  wow.clock = 9000
  reload(true) -- log out and in again; no answer this time
  t.eq(requests, 2, "asked")
  wow.clock = 9100
  reload()
  t.eq(requests, 3, "the /reload asks again, since no answer came")
  wow.clock = 9200
  ns.FlushSession()
  t.eq(char().game.sessionTime, 360500, "old total kept as it was, not grown by the time offline")
  wow.fire("TIME_PLAYED_MSG", 360700, 200) -- the answer to the second request
  wow.clock = 9300
  ns.FlushSession()
  t.eq(char().game.sessionTime, 360800, "then it carries on from the answer")
  wow.clock = 9400
  reload()
  t.eq(requests, 3, "a later /reload doesn't ask: the total was saved this login")
end)

t.test("a secret total is skipped", function()
  _G.issecretvalue = function()
    return true
  end
  wow.fire("TIME_PLAYED_MSG", 1, 1)
  _G.issecretvalue = nil
  ns.FlushSession()
  t.eq(char().game.sessionTime, 360900, "unchanged: still the last readable total, carried on")
end)

t.test("the tooltip says the value is from /played", function()
  ns.ToggleWindow()
  local parts = ns.GetWindowParts()
  for _, b in ipairs(parts.categoryButtons) do
    b:GetScript("OnClick")(b) -- the last category, Time, stays selected
  end
  local line
  for _, l in ipairs(parts.lines) do
    if l:IsShown() and l.metric and l.label:GetText() == "Time logged in" then
      line = l
    end
  end
  t.eq(line ~= nil, true, "row found")
  wow.tooltip = {}
  line:GetScript("OnEnter")(line)
  local found = false
  for _, l in ipairs(wow.tooltip) do
    if tostring(l):find("Lifetime, from /played", 1, true) then
      found = true
    end
  end
  t.eq(found, true, "tooltip names /played")
end)

t.done()
