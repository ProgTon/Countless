-- Counting: the game events behind the metrics in Metrics.lua. Rare and moderate events only;
-- each handler does a few comparisons and additions and creates no tables.
local _, ns = ...

local frame = CreateFrame("Frame")
local handlers = {}

-- State for differences between events. Starts empty at login and /reload.
local lastXP, lastXPMax, lastMoney, lastZone, combatStart

local function TrackMoney()
  local money = GetMoney()
  if not ns.IsReadable(money) then
    return
  end
  if lastMoney then
    local diff = money - lastMoney
    if diff > 0 then
      ns.Add("moneyEarned", diff)
    elseif diff < 0 then
      ns.Add("moneySpent", -diff)
    end
  end
  lastMoney = money
  ns.SetMax("mostMoney", money)
end

local function ResetXP()
  local xp = UnitXP("player")
  if ns.IsReadable(xp) then
    lastXP, lastXPMax = xp, UnitXPMax("player")
  end
end

-- Counts a zone change when the zone name differs from the last one. The first zone after login
-- or /reload (no last zone yet) isn't a change, but is still marked visited.
local function TrackZone()
  local zone = GetZoneText()
  if not ns.IsReadable(zone) or zone == "" or zone == lastZone then
    return
  end
  if not lastZone then
    local zones = ns.char.stats.zones
    if not (zones and zones[zone]) then
      ns.AddKeyed("zones", zone, 0)
    end
  else
    ns.Add("zoneChanges")
    ns.AddKeyed("zones", zone)
  end
  lastZone = zone
end

-- Counts entering an instance. CountlessCharDB.instanceID remembers which one the character
-- is in, so a /reload or a login inside it isn't counted again.
local function TrackInstance()
  local state = CountlessCharDB
  local inInstance, instanceType = IsInInstance()
  if not inInstance or instanceType == "none" then
    state.instanceID = nil
    return
  end
  local name, _, _, _, _, _, _, instanceID = GetInstanceInfo()
  if instanceID ~= state.instanceID then
    state.instanceID = instanceID
    ns.Add("instancesEntered")
    if ns.IsReadable(name) and name ~= "" then
      ns.AddKeyed("instances", name)
    end
  end
end

-- Time played (/played). RequestTimePlayed is answered by TIME_PLAYED_MSG, which every chat
-- frame registered for it prints. To ask quietly, those frames stop listening until the answer
-- has arrived (or PLAYED_TIMEOUT seconds have passed); a /played the player types still prints.
-- Only chat frames (frames with AddMessage) are muted: other addons still get the answer.
local PLAYED_TIMEOUT = 10
local playedTotal, playedAt -- the last /played total (seconds) and when it arrived (time())
local mutedFrames -- the chat frames that stopped listening, while a request is out

local function UnmuteChat()
  if mutedFrames then
    for _, f in ipairs(mutedFrames) do
      f:RegisterEvent("TIME_PLAYED_MSG")
    end
    mutedFrames = nil
  end
end

local function RequestPlayedQuietly()
  if not RequestTimePlayed then
    return
  end
  if not mutedFrames and GetFramesRegisteredForEvent then
    mutedFrames = {}
    for _, f in ipairs({ GetFramesRegisteredForEvent("TIME_PLAYED_MSG") }) do
      if f ~= frame and f.AddMessage then
        f:UnregisterEvent("TIME_PLAYED_MSG")
        mutedFrames[#mutedFrames + 1] = f
      end
    end
    C_Timer.After(PLAYED_TIMEOUT, UnmuteChat)
  end
  RequestTimePlayed()
end

-- The game's "Time logged in": the /played total plus the time since it arrived, kept in the
-- character's game table like the game's statistics (shown instead of Countless's own count).
local function UpdatePlayed()
  local char = ns.char
  if not (char and playedTotal) then
    return
  end
  if type(char.game) ~= "table" then
    char.game = {}
  end
  char.game.sessionTime = playedTotal + math.max(0, time() - playedAt)
end

-- Adds the session time not yet counted to sessionTime, and updates the longest session.
-- Called on PLAYER_LOGOUT (which also fires on /reload); the window can call it before showing.
function ns.FlushSession()
  UpdatePlayed()
  local session = CountlessCharDB.session
  if not (ns.char and session.start) then
    return
  end
  local elapsed = math.max(0, time() - session.start)
  local counted = session.counted or 0
  if elapsed > counted then
    ns.Add("sessionTime", elapsed - counted)
    session.counted = elapsed
  end
  ns.SetMax("longestSession", elapsed)
end

function handlers.PLAYER_LOGIN()
  ns.InitCharacter()
  for event in pairs(handlers) do
    if event ~= "PLAYER_LOGIN" then
      frame:RegisterEvent(event)
    end
  end
end

function handlers.PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)
  local session = CountlessCharDB.session
  if isInitialLogin or not session.start then
    session.start, session.counted = time(), 0
  end
  if isInitialLogin then
    ns.Add("logins")
  elseif isReloadingUi then
    ns.Add("reloads")
  end
  -- Money and XP start from nothing at login and /reload (fresh Lua state); after other
  -- loading screens this catches up on anything PLAYER_MONEY didn't report.
  TrackMoney()
  if not lastXP then
    ResetXP()
  end
  TrackZone()
  TrackInstance()
  if isInitialLogin or isReloadingUi then
    -- The game's statistics may arrive from the server a little after login.
    C_Timer.After(5, ns.ReadGameStats)
    RequestPlayedQuietly()
  end
end

function handlers.PLAYER_LOGOUT()
  ns.FlushSession()
  ns.ReadGameStats()
end

-- Answers our request and a /played the player types alike.
function handlers.TIME_PLAYED_MSG(total)
  if mutedFrames then
    -- Not in this event: a frame registered now might still get it.
    C_Timer.After(0, UnmuteChat)
  end
  if type(total) == "number" and ns.IsReadable(total) then
    playedTotal, playedAt = total, time()
    UpdatePlayed()
  end
end

function handlers.PLAYER_LEVEL_UP(level)
  ns.Add("levelUps")
  ns.char.level = level
end

function handlers.PLAYER_XP_UPDATE(unit)
  if unit ~= "player" then
    return
  end
  local xp = UnitXP("player")
  if not (ns.IsReadable(xp) and lastXP) then
    ResetXP()
    return
  end
  if xp > lastXP then
    ns.Add("xp", xp - lastXP)
  elseif xp < lastXP then
    -- Levelled up: the rest of the old level, plus what's into the new one.
    ns.Add("xp", math.max(0, (lastXPMax or lastXP) - lastXP) + xp)
  end
  lastXP, lastXPMax = xp, UnitXPMax("player")
end

handlers.PLAYER_MONEY = TrackMoney

handlers.ZONE_CHANGED_NEW_AREA = TrackZone

function handlers.PLAYER_REGEN_DISABLED()
  combatStart = GetTime()
end

function handlers.PLAYER_REGEN_ENABLED()
  if combatStart then
    ns.Add("fights")
    ns.Add("combatTime", GetTime() - combatStart)
    combatStart = nil
  end
end

function handlers.PLAYER_DEAD()
  ns.Add("deaths")
end

function handlers.QUEST_ACCEPTED()
  ns.Add("questsAccepted")
end

function handlers.QUEST_TURNED_IN()
  ns.Add("questsCompleted")
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, ...)
  handlers[event](...)
end)
