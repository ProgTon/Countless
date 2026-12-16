-- Time logged in from /played: asking quietly at login, the chat frames muted only for our own
-- request, and the window showing the total. Run from the repo root:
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
-- Another addon's event frame: not a chat frame, so never muted.
local other = CreateFrame("Frame")
other.AddMessage = false -- the stub gives every frame every method; a real Frame has none
local otherGot = 0
other:RegisterEvent("TIME_PLAYED_MSG")
other:SetScript("OnEvent", function()
  otherGot = otherGot + 1
end)
local requests = 0
function RequestTimePlayed()
  requests = requests + 1
end
function GetFramesRegisteredForEvent(event)
  local list = {}
  for _, f in ipairs(wow.frames) do
    if f.events[event] then
      list[#list + 1] = f
    end
  end
  return unpack(list)
end

wow.clock = 1000
local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)

-- Through ns.charKey, so the tests don't depend on how characters are keyed.
local KEY = ns.charKey
local function char()
  return CountlessDB.chars[KEY]
end

t.test("login asks for /played without printing it", function()
  t.eq(requests, 1, "asked once")
  t.eq(chat:IsEventRegistered("TIME_PLAYED_MSG"), false, "chat muted while the request is out")
  wow.fire("TIME_PLAYED_MSG", 360000, 3600)
  t.eq(#printed, 0, "not printed")
  t.eq(otherGot, 1, "other addons still get it")
  t.eq(char().game.sessionTime, 360000, "total stored")
  C_Timer.RunPending() -- the unmute (and the 5 s statistics read, and the timeout)
  t.eq(chat:IsEventRegistered("TIME_PLAYED_MSG"), true, "chat listens again")
end)

t.test("a /played the player types still prints and updates the total", function()
  wow.clock = 1100
  wow.fire("TIME_PLAYED_MSG", 360100, 3700)
  t.eq(#printed, 1, "printed")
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

t.test("a /reload asks again; the answer never arrives: chat comes back after the timeout", function()
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  t.eq(requests, 2, "asked again")
  t.eq(chat:IsEventRegistered("TIME_PLAYED_MSG"), false, "muted")
  C_Timer.RunPending()
  t.eq(chat:IsEventRegistered("TIME_PLAYED_MSG"), true, "unmuted by the timeout")
end)

t.test("other loading screens don't ask", function()
  wow.fire("PLAYER_ENTERING_WORLD", false, false)
  t.eq(requests, 2, "not asked")
end)

t.test("logout adds the time since the total arrived", function()
  wow.clock = 1500
  wow.fire("PLAYER_LOGOUT")
  t.eq(char().game.sessionTime, 360500, "up to logout")
end)

t.test("a secret total is skipped", function()
  _G.issecretvalue = function()
    return true
  end
  wow.fire("TIME_PLAYED_MSG", 1, 1)
  _G.issecretvalue = nil
  wow.clock = 1500
  ns.FlushSession()
  t.eq(char().game.sessionTime, 360500, "unchanged")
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
