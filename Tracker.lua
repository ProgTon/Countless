-- Counting: the game events behind the metrics in Metrics.lua. Rare and moderate events only;
-- each handler does a few comparisons and additions and creates no tables.
local _, ns = ...

local frame = CreateFrame("Frame")
local handlers = {}

-- Spells cast: UNIT_SPELLCAST_SUCCEEDED for the player only (RegisterUnitEvent, so nearby units'
-- casts never reach the addon), on a frame of its own: PLAYER_LOGIN registers `handlers` with
-- RegisterEvent. The spell ID can be secret: counting doesn't read it; the hearthstone (8690) is
-- counted only when the ID is readable.
local HEARTHSTONE = 8690

-- Gathering. Each rank of a profession has its own spell ID (3564 and 8618 seen in game on Forever).
-- A rank not listed here is recognized by its name, which the game gives in the client's language for
-- both. A vein, herb or corpse is counted when the loot of the gathering cast opens (CountGathered),
-- so a cancelled or failed cast counts nothing.
local GATHER = {
  { stat = "oreVeinsMined", source = "^GameObject%-", spells = { 2575, 2576, 3564, 10248 } },
  { stat = "herbsPicked", source = "^GameObject%-", spells = { 2366, 2368, 3570, 11993 } },
  { stat = "creaturesSkinned", source = "^Creature%-", spells = { 8613, 8617, 8618, 10768 } },
  -- No stat: disenchanting loots an item too, which isn't opening it. The ID isn't verified on Forever.
  { source = "^Item%-", spells = { 13262 } },
}
local GATHER_WAIT = 3 -- seconds from the cast to its loot
local GATHER_KEEP = 20 -- the latest of each kind counted, saved, so a vein half mined before a /reload counts once
local CHESTS_KEEP = 20 -- the latest chests left with loot, saved, so emptying one later takes it back
local gathering, gatherTime -- the GATHER entry of the last gathering cast, until its loot is counted

-- The name of what an "Opening" cast is aimed at: the one place the game may name a chest. The spell
-- IDs were seen opening things on Forever; other ranks go by name.
local OPENING = { 3365, 6477 }
local OPENING_WAIT = 10 -- seconds from the start of the cast to its loot opening
local openingName, openingTime

local function SpellName(spellID)
  local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
  return ns.IsReadable(name) and name or nil
end

local kindBySpell = {} -- spell ID -> its GATHER entry or false, so each spell is looked up once
local function GatherKind(spellID)
  local kind = kindBySpell[spellID]
  if kind ~= nil then
    return kind
  end
  local name = SpellName(spellID)
  kind = false
  for _, entry in ipairs(GATHER) do
    for _, id in ipairs(entry.spells) do
      if id == spellID or (name and SpellName(id) == name) then
        kind = entry
      end
    end
  end
  if kind or name then -- without a name the answer may change once the game has it
    kindBySpell[spellID] = kind
  end
  return kind
end

local spellFrame = CreateFrame("Frame")
local function RememberOpening(target, spellID)
  if not ns.IsReadable(spellID) then
    return
  end
  local name = SpellName(spellID)
  for _, id in ipairs(OPENING) do
    if spellID == id or (name and SpellName(id) == name) then
      -- Also with no readable target: the name of an earlier cast mustn't go to this chest.
      openingName = ns.IsReadable(target) and type(target) == "string" and target ~= "" and target or nil
      openingTime = GetTime()
      return
    end
  end
end

spellFrame:SetScript("OnEvent", function(_, event, _, second, third, fourth)
  if event == "UNIT_SPELLCAST_SENT" then
    RememberOpening(second, fourth)
    return
  end
  local spellID = third
  ns.Add("spellsCast")
  if not ns.IsReadable(spellID) then
    return
  end
  if spellID == HEARTHSTONE then
    ns.Add("hearthstones")
  end
  local kind = GatherKind(spellID)
  if kind then
    gathering, gatherTime = kind, GetTime()
    ns.GatherCast() -- the cast can arrive after the loot opened
  end
end)

-- State for differences between events. Starts empty at login and /reload.
local lastXP, lastXPMax, lastMoney, lastZone, combatStart
local mounted -- IsMounted() at the last check, so a mount is counted once
local died -- true from PLAYER_DEAD until the character is alive again (this login only)
-- True from login or /reload while a counted death is still saved (CountlessCharDB.dead) until
-- the next PLAYER_DEAD or the character is alive: the game sends PLAYER_DEAD again for that
-- death when a dead character logs in. Any other PLAYER_DEAD is a new death.
local deathResent

-- Durability: one look a second after the last change (also at login and when gear changes, in case
-- the event doesn't fire then).
local durabilityWait
local function DurabilityLater()
  if not durabilityWait then
    durabilityWait = true
    C_Timer.After(1, function()
      durabilityWait = false
      ns.DurabilityLook()
    end)
  end
end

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
    if diff ~= 0 then
      ns.MoneyChanged(diff, GetTime()) -- gives it to a cause (Money.lua), once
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
-- or /reload (no last zone yet) isn't a change, but a zone seen for the first time this way
-- counts as one visit (older versions saved it as 0: those become 1 too).
-- That first zone is read only once the text has settled (PlaceChanged, below): right after a login
-- it can still be another zone's, which would count as a visit and then as a zone change.
local function TrackZone(settled)
  if not (lastZone or settled) then
    return
  end
  local zone = GetZoneText()
  if not ns.IsReadable(zone) or zone == "" or zone == lastZone then
    return
  end
  if not lastZone then
    local zones = ns.char.stats.zones
    if not (zones and (zones[zone] or 0) > 0) then
      ns.AddKeyed("zones", zone)
    end
  else
    ns.Add("zoneChanges")
    ns.AddKeyed("zones", zone)
  end
  lastZone = zone
end

-- Places visited: the zone's subzone, "Subzone, Zone". The zone text and the subzone text can each
-- lag the event (kit checks.md: stale after a loading screen and at ZONE_CHANGED_NEW_AREA), and
-- reading them early could save a place that doesn't exist ("Old subzone, New zone"). So the event
-- only starts a wait: a second later both are read (the zone too: its own early read can miss a
-- visit), and a newer event restarts the wait. No polling. The first place after a login or
-- /reload counts only if it's new.
local lastPlace
local function TrackPlace()
  local place = ns.PlaceName(GetZoneText(), GetSubZoneText())
  if place and place ~= lastPlace then
    ns.CountPlace(place, lastPlace == nil)
    lastPlace = place
  end
end
local placeWait = 0 -- counts the events; only the newest one's timer reads
local function PlaceChanged()
  placeWait = placeWait + 1
  local mine = placeWait
  C_Timer.After(1, function()
    if mine == placeWait then
      TrackZone(true)
      TrackPlace()
    end
  end)
end

-- Counts entering an instance. CountlessCharDB.instanceID remembers which one the character
-- is in, so a /reload or a login inside it isn't counted again. Leaving it dead (released to a
-- graveyard outside) remembers it in CountlessCharDB.leftDeadFrom: going back in is a corpse
-- run, counted on its own, not a new entry. A loading screen outside while alive (hearthstone,
-- flight, another instance) forgets it.
local function TrackInstance()
  local state = CountlessCharDB
  local inInstance, instanceType = IsInInstance()
  if not inInstance or instanceType == "none" then
    if UnitIsDeadOrGhost("player") then
      state.leftDeadFrom = state.instanceID or state.leftDeadFrom
    else
      state.leftDeadFrom = nil
    end
    state.instanceID = nil
    return
  end
  local name, _, _, _, _, _, _, instanceID = GetInstanceInfo()
  if instanceID ~= state.instanceID then
    state.instanceID = instanceID
    if instanceID == state.leftDeadFrom then
      ns.Add("corpseRuns")
    else
      ns.Add("instancesEntered")
      if ns.IsReadable(name) and name ~= "" then
        ns.AddKeyed("instances", name)
      end
    end
    state.leftDeadFrom = nil
  end
end

-- Time played (/played). RequestTimePlayed is answered by TIME_PLAYED_MSG, which the chat
-- prints like a typed /played, so it's asked once per login; after a /reload the total saved
-- at the reload's logout carries on from when it was saved (CountlessCharDB.playedAt).
-- Muting the chat frames for the answer broke a typed /played in game (Forever 1.60.1), so
-- the line is printed.
local playedTotal, playedAt -- the last /played total (seconds) and when it arrived (time())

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
  local now = time()
  char.game.sessionTime = playedTotal + math.max(0, now - playedAt)
  CountlessCharDB.playedAt = now -- when sessionTime was last brought up to date
end

-- Forgets the counted death (CountlessCharDB.dead) once the character is alive again.
-- PLAYER_ALIVE also fires on releasing to a ghost, which is still dead.
local function TrackAlive()
  if not UnitIsDeadOrGhost("player") then
    CountlessCharDB.dead = nil
    deathResent = nil
  end
end

-- When you play: seconds per day, hour of the day and weekday (local time), for the time
-- from..to (time() values). Split at every full hour; a flush covers a second or a session,
-- so this loops once per hour of the span at most.
local WEEKDAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }
local function AddPlayTime(from, to)
  while from < to do
    local t = date("*t", from)
    local stop = math.min(to, from + 3600 - (t.min * 60 + t.sec))
    local seconds = stop - from
    ns.AddKeyed("playDays", string.format("%04d-%02d-%02d", t.year, t.month, t.day), seconds)
    ns.AddKeyed("playHours", string.format("%02d:00", t.hour), seconds)
    ns.AddKeyed("playWeekdays", WEEKDAYS[t.wday], seconds)
    from = stop
  end
end

-- The login history: one entry per character per day, at the first login that day, with what
-- later features need to place any date in played time: Countless's own time logged in, the
-- /played total (filled in when it arrives) and the addon version. Never shown directly.
local function RecordLogin()
  local char = ns.char
  if type(char.history) ~= "table" then
    char.history = {}
  end
  local now = time()
  local day = date("%Y-%m-%d", now)
  if not char.history[day] then
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("Countless", "Version")
    char.history[day] = {
      time = now,
      own = type(char.stats.sessionTime) == "number" and char.stats.sessionTime or 0,
      level = char.level,
      version = version,
    }
  end
end

-- Adds the session time not yet counted to sessionTime, and updates the longest session.
-- Called on PLAYER_LOGOUT (which also fires on /reload); the window can call it before showing.
function ns.FlushSession()
  UpdatePlayed()
  local session = CountlessCharDB.session
  if not (ns.char and session.start) then
    return
  end
  ns.FlushTimers(GetTime())
  local elapsed = math.max(0, time() - session.start)
  local counted = session.counted or 0
  if elapsed > counted then
    ns.Add("sessionTime", elapsed - counted)
    if ns.char.level then
      ns.AddKeyed("levelTimes", tostring(ns.char.level), elapsed - counted)
    end
    AddPlayTime(session.start + counted, session.start + elapsed)
    session.counted = elapsed
  end
  ns.SetMax("longestSession", elapsed)
end

-- Time in a state (Timers.lua). Each reads the game's own answer for its state, so an event
-- that fires twice or in an odd order is harmless. A value the game hides (secret) stops the timer.
local function Flag(value)
  return ns.IsReadable(value) and value == true
end

local function UpdateDead()
  ns.SetTimer("timeDead", Flag(UnitIsDeadOrGhost("player")), GetTime())
end

local function UpdateAFK()
  ns.SetTimer("timeAFK", Flag(UnitIsAFK("player")), GetTime())
end

local function UpdateResting()
  ns.SetTimer("timeResting", Flag(IsResting()), GetTime())
end

local function UpdateInstance()
  local inInstance, instanceType = IsInInstance()
  ns.SetTimer("timeInInstances", Flag(inInstance) and instanceType ~= "none", GetTime())
end

-- On a flight path the character may also count as mounted: flights have their own timer.
local function UpdateMounted()
  ns.SetTimer("timeMounted", Flag(IsMounted()) and not Flag(UnitOnTaxi("player")), GetTime())
end

-- Distance flown: one position sample a second while the flight timer runs, and one more after it
-- stops. Feeds the distance only, never Circles run.
local flightSampling
local UpdateFlight
local function SampleFlight()
  local y, x = UnitPosition("player")
  if ns.IsReadable(x) and ns.IsReadable(y) then
    ns.MovementSample(x, y, "flight", GetTime())
  end
  UpdateFlight() -- the check after landing can come too early, so the flight's end is looked for here too
  if ns.TimerRunning("timeOnFlights") then
    C_Timer.After(1, SampleFlight)
  else
    flightSampling = nil
    ns.MovementForget()
  end
end

function UpdateFlight()
  ns.SetTimer("timeOnFlights", Flag(UnitOnTaxi("player")), GetTime())
  UpdateMounted()
  if ns.TimerRunning("timeOnFlights") and not flightSampling then
    flightSampling = true
    ns.MovementStop(GetTime())
    ns.MovementForget() -- the walk before the take-off isn't flight
    SampleFlight()
  end
end

-- Loot windows and fishing catches. LOOT_OPENED may not fire when auto loot empties the loot before
-- its window opens (the reference saw 648 LOOT_READY and 167 LOOT_OPENED): so whichever comes first
-- counts, once until the loot closes.
local lootCounted, catchCounted
-- The open loot: the object or item it comes from, or the corpse; whether a cast gathered it.
local openedSource, corpseSource, lootGathered
local openedItem -- the item ID, if the source is an item: it's gone once it's emptied, so read early
local openedName -- a chest's name, taken from the "Opening" cast when its loot opens
-- How many slots of the open loot still hold something (nil: the game never said), and the cleared ones.
local lootLeft, clearedSlots = nil, {}

-- Counts a loot source once for a stat, also when it's looted again later, and returns false then.
-- `remember` is the name it is remembered under, if not the stat's.
local function AddSourceOnce(stat, guid, remember)
  local seen = CountlessCharDB.gathered or {}
  CountlessCharDB.gathered = seen
  local prefix = (remember or stat) .. " "
  local key = prefix .. guid
  -- Each source has its own limit, so skinning or mining can't push the chests out.
  local count, oldest = 0, nil
  for i, old in ipairs(seen) do
    if old == key then
      return false
    elseif old:sub(1, #prefix) == prefix then
      count, oldest = count + 1, oldest or i
    end
  end
  if count >= GATHER_KEEP then
    table.remove(seen, oldest)
  end
  seen[#seen + 1] = key
  ns.Add(stat)
  return true
end

-- Remembers what the open loot comes from, as soon as it can be read: auto loot may have emptied the
-- slots when a gathering cast arrives after its loot.
-- Asked again at a later loot event while the game gives no ID.
local function LookUpItem()
  if openedItem or not (openedSource and openedSource:find("^Item%-") and C_Item and C_Item.GetItemIDByGUID) then
    return
  end
  local ok, id = pcall(C_Item.GetItemIDByGUID, openedSource)
  openedItem = ok and ns.IsReadable(id) and id or nil
end

local function RememberSource()
  LookUpItem()
  if openedSource or corpseSource or not (GetNumLootItems and GetLootSourceInfo) then
    return
  end
  for slot = 1, GetNumLootItems() do
    local guid = GetLootSourceInfo(slot)
    if ns.IsReadable(guid) and type(guid) == "string" then
      if guid:find("^GameObject%-") or guid:find("^Item%-") then
        openedSource = openedSource or guid
        if openedSource == guid and guid:find("^GameObject%-") and openingName then
          openedName = GetTime() - openingTime <= OPENING_WAIT and openingName or nil
          openingName = nil
        end
        LookUpItem()
      elseif guid:find("^Creature%-") then
        corpseSource = corpseSource or guid
      end
    end
  end
end

-- Only for loot from an object in the world: most loot is corpses, which need no count.
local function CountLeft()
  if not (openedSource and openedSource:find("^GameObject%-") and GetNumLootItems and LootSlotHasItem) then
    return
  end
  local left = 0
  for slot = 1, GetNumLootItems() do
    if not clearedSlots[slot] then
      local has = LootSlotHasItem(slot)
      if issecretvalue and issecretvalue(has) then -- nil is an answer: an empty slot
        lootLeft = nil
        return
      end
      -- A slot being rolled for in a group is locked: not the player's to take.
      if has and not (GetLootSlotInfo and Flag((select(6, GetLootSlotInfo(slot))))) then
        left = left + 1
      end
    end
  end
  lootLeft = left
end

-- A chest closed with something in it counts once; emptied later, it's forgiven. A chest that has
-- fallen off the list stays counted.
local function CountChestLeft(guid)
  if not lootLeft then
    return
  end
  local list = CountlessCharDB.chestsLeft or {}
  CountlessCharDB.chestsLeft = list
  local index
  for i, old in ipairs(list) do
    if old == guid then
      index = i
    end
  end
  if lootLeft > 0 and not index then
    ns.Add("chestsLeft")
    list[#list + 1] = guid
    if #list > CHESTS_KEEP then
      table.remove(list, 1)
    end
  elseif lootLeft == 0 and index then
    table.remove(list, index)
    if ns.char and (ns.char.stats.chestsLeft or 0) > 0 then
      ns.Add("chestsLeft", -1)
    end
  end
end

-- The kinds of chests and boxes this character has opened, for the unique stat, with how often and the
-- name if the game gave one: an item by its ID, a chest or quest object by the object ID in its GUID.
local function RememberKind(guid)
  local object = guid:match("^GameObject%-[^-]*%-[^-]*%-[^-]*%-[^-]*%-(%d+)%-")
  local kind, name
  if object then
    kind = "o" .. object
    name = openedName
  elseif openedItem then
    kind = "i" .. openedItem
    name = ns.ItemName(openedItem)
  end
  if kind and ns.char then
    ns.char.openedKinds = ns.char.openedKinds or {}
    local entry = ns.char.openedKinds[kind] or { count = 0 }
    ns.char.openedKinds[kind] = entry
    entry.count = entry.count + 1
    entry.name = name or entry.name
  end
end

-- Chests and boxes opened: a loot from an object in the world (a chest) or from an item (a lockbox, a
-- clam) that is no vein, herb or fishing catch. The game sends no CHAT_MSG_OPENING for the player's own
-- chests. Each object or item counts as opened once, as each has its own GUID (lockboxes and clams
-- don't stack); opening it again counts as reopened. Counted when the loot closes, because the
-- gathering cast can arrive after the loot opened.
local function CountOpened()
  if openedSource and not lootGathered and not catchCounted then
    local item = openedSource:find("^Item%-") ~= nil
    -- Items are remembered apart from chests (under an earlier stat's name), so each has its own 20.
    if not AddSourceOnce("containersOpened", openedSource, item and "uniqueContainers" or nil) then
      ns.Add("containersReopened")
    end
    RememberKind(openedSource)
    if not item then
      CountChestLeft(openedSource)
    end
  end
  openedSource, corpseSource, lootGathered, openedItem, openedName = nil, nil, nil, nil, nil
end

local function ForgetLoot()
  CountOpened()
  lootCounted, catchCounted = nil, nil
  lootLeft = nil
  for slot in pairs(clearedSlots) do
    clearedSlots[slot] = nil
  end
  gathering = nil -- a cast whose loot had nothing to count mustn't count the next loot
end
-- The loot's source says which vein, herb or corpse it is: a vein that takes several swings keeps
-- the same one, so it's counted once.
local function CountGathered()
  if not gathering or GetTime() - gatherTime > GATHER_WAIT then
    return
  end
  local guid = openedSource and openedSource:find(gathering.source) and openedSource
    or corpseSource and corpseSource:find(gathering.source) and corpseSource
  if guid then
    if gathering.stat then
      AddSourceOnce(gathering.stat, guid)
    end
    gathering, lootGathered = nil, true
  end
end

function ns.GatherCast()
  if lootCounted then -- a loot is open
    CountGathered()
  end
end

local function CountLoot()
  RememberSource()
  CountLeft()
  CountGathered()
  if not lootCounted then
    lootCounted = true
    ns.Add("lootWindows")
  end
  if not catchCounted and IsFishingLoot and Flag(IsFishingLoot()) then
    catchCounted = true
    ns.Add("fishingCatches")
  end
end

local function UpdateTimers()
  UpdateDead()
  UpdateAFK()
  UpdateResting()
  UpdateInstance()
  UpdateFlight()
end

function handlers.PLAYER_LOGIN()
  ns.InitCharacter()
  spellFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
  pcall(spellFrame.RegisterUnitEvent, spellFrame, "UNIT_SPELLCAST_SENT", "player")
  deathResent = CountlessCharDB.dead or nil
  for event in pairs(handlers) do
    if event ~= "PLAYER_LOGIN" then
      -- Registering an event a game update removed is an error: it must not stop the others.
      pcall(frame.RegisterEvent, frame, event)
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
    RecordLogin()
  elseif isReloadingUi then
    ns.Add("reloads")
  else
    ns.Add("loadingScreens")
  end
  mounted = IsMounted()
  if isInitialLogin then
    ns.MeterFreshLogin() -- sessions that already exist aren't this login's
    -- The meter may list them only after a moment.
    C_Timer.After(5, ns.ReadDamageMeter)
    C_Timer.After(30, ns.ReadDamageMeter)
  end
  ns.ReadDamageMeter()
  if isInitialLogin and InCombatLockdown() then
    ns.MeterFought() -- logged in mid-fight: what the listed ones don't have counts
  end
  -- Money and XP start from nothing at login and /reload (fresh Lua state); after other
  -- loading screens this catches up on anything PLAYER_MONEY didn't report, with no cause.
  ns.ClearMoneyContexts()
  ns.ClearMails()
  ForgetLoot()
  DurabilityLater()
  TrackMoney()
  if not lastXP then
    ResetXP()
  end
  ns.MovementForget()
  TrackZone()
  PlaceChanged()
  TrackInstance()
  TrackAlive()
  UpdateTimers()
  if isInitialLogin or isReloadingUi then
    -- The game's statistics may arrive from the server a little after login.
    C_Timer.After(5, ns.ReadGameStats)
    local game, savedAt = ns.char.game, CountlessCharDB.playedAt
    if not playedTotal and isReloadingUi and type(game) == "table" and game.sessionTime and savedAt
      and savedAt >= session.start then -- saved during this login, not an earlier one
      playedTotal, playedAt = game.sessionTime, savedAt
    end
    -- At login, and after a /reload that came before the answer to the login's request (then
    -- the /played line prints once more).
    if not playedTotal and RequestTimePlayed then
      RequestTimePlayed()
    end
  end
end

function handlers.PLAYER_LOGOUT()
  ns.FlushSession()
  ns.ReadGameStats()
end

-- Answers our request and a /played the player types alike.
function handlers.TIME_PLAYED_MSG(total, thisLevel)
  if type(total) == "number" and ns.IsReadable(total) then
    playedTotal, playedAt = total, time()
    UpdatePlayed()
    -- The game's time on this level covers what Countless missed: flush first, then raise.
    ns.FlushSession()
    if ns.IsReadable(thisLevel) then
      ns.RaiseLevelTime(ns.char.level, thisLevel)
    end
    -- The /played total at today's first login, for the login history.
    local entry = type(ns.char.history) == "table" and ns.char.history[date("%Y-%m-%d", playedAt)]
    if entry and not entry.played then
      entry.played = math.max(0, total - (playedAt - entry.time))
    end
  end
end

function handlers.PLAYER_LEVEL_UP(level)
  ns.FlushSession() -- the time so far belongs to the old level
  ns.Add("levelUps")
  ns.SetLevel(ns.char, level)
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

handlers.ZONE_CHANGED = PlaceChanged
handlers.ZONE_CHANGED_INDOORS = PlaceChanged

function handlers.ZONE_CHANGED_NEW_AREA()
  TrackZone()
  PlaceChanged()
end

function handlers.PLAYER_REGEN_DISABLED()
  combatStart = GetTime()
  ns.MeterFought()
end

function handlers.PLAYER_REGEN_ENABLED()
  if combatStart then
    local duration = GetTime() - combatStart
    ns.Add("fights")
    ns.Add("combatTime", duration)
    ns.SetMax("longestFight", duration)
    combatStart = nil
  end
  -- The game's damage meter (Damage.lua): now, and once more a second later for late data.
  ns.MeterFought()
  ns.ReadDamageMeter()
  C_Timer.After(1, ns.ReadDamageMeter)
end

-- The player cleared the meter: what was counted for its sessions no longer applies.
function handlers.DAMAGE_METER_RESET()
  ns.ForgetMeter()
end

function handlers.LOSS_OF_CONTROL_ADDED(unit)
  if unit == "player" then
    ns.Add("lossOfControl")
  end
end

-- Counts a death once. The game sends PLAYER_DEAD again when a character that died logs in
-- still dead, so CountlessCharDB.dead saves that this death was counted until the character is
-- alive again, and the first PLAYER_DEAD after such a login is skipped (deathResent). Every
-- other PLAYER_DEAD counts, so a death right after a resurrection is never missed, even when
-- no event said the character was alive again.
function handlers.PLAYER_DEAD()
  local state = CountlessCharDB
  UpdateDead() -- also for a death the game resent at login
  if deathResent then
    deathResent = nil
    return
  end
  state.dead = true
  died = true
  ns.Add("deaths")
  if IsInInstance() then
    ns.Add("instanceDeaths")
  end
  local zone = GetZoneText()
  if ns.IsReadable(zone) and zone ~= "" then
    ns.AddKeyed("deathZones", zone)
  end
  -- Level and place, and the log of the last deaths (Deaths.lua).
  local level = UnitLevel("player")
  if not (ns.IsReadable(level) and type(level) == "number") then
    level = ns.char.level
  end
  local subzone = GetSubZoneText()
  local place = ns.PlaceName(zone, subzone)
  if level then
    ns.AddKeyed("deathLevels", tostring(level))
  end
  if place then
    ns.AddKeyed("deathSubzones", place)
  end
  ns.RecordDeath(time(), level, zone, subzone, IsInInstance())
end

-- Whether the unit functions already give the new answer when PLAYER_ALIVE and PLAYER_UNGHOST fire
-- isn't known on Forever, so both look again a second later: a stale answer would leave Time dead running.
local function AliveLater(released)
  C_Timer.After(1, function()
    if released and UnitIsGhost("player") then
      ns.Add("spiritReleases")
    end
    TrackAlive()
    UpdateDead()
  end)
end

-- Fires when the spirit is released, and when a resurrection is taken before releasing (then
-- the character isn't a ghost). Also at other times, so only after a death seen this login.
function handlers.PLAYER_ALIVE()
  local unsureRelease = false
  if died then
    died = nil
    if UnitIsGhost("player") then
      ns.Add("spiritReleases")
    else
      unsureRelease = true
    end
  end
  TrackAlive()
  UpdateDead()
  AliveLater(unsureRelease)
end

function handlers.RESURRECT_REQUEST()
  ns.Add("resurrectOffers")
end

-- Fires once per equipment slot that changed.
function handlers.PLAYER_EQUIPMENT_CHANGED()
  ns.Add("gearChanges")
  DurabilityLater()
end

function handlers.LEARNED_SPELL_IN_SKILL_LINE()
  ns.Add("spellsLearned")
end

function handlers.BARBER_SHOP_OPEN()
  ns.Add("barberVisits")
end

function handlers.HEARTHSTONE_BOUND()
  ns.Add("hearthBinds")
end

function handlers.SCREENSHOT_SUCCEEDED()
  ns.Add("screenshots")
end

handlers.LOOT_READY = CountLoot
handlers.LOOT_OPENED = CountLoot
handlers.LOOT_CLOSED = ForgetLoot

function handlers.LOOT_SLOT_CLEARED(slot)
  -- Only while a loot is open: a late one mustn't empty a slot of the next chest.
  if lootCounted and ns.IsReadable(slot) and type(slot) == "number" then
    clearedSlots[slot] = true
    CountLeft()
  end
end

-- Chat messages (Messages.lua): the player's own loot, skill-ups and reputation changes.
function handlers.CHAT_MSG_LOOT(message)
  ns.OnLootMessage(message)
end

function handlers.CHAT_MSG_SKILL(message)
  ns.OnSkillMessage(message)
end

function handlers.CHAT_MSG_COMBAT_FACTION_CHANGE(message)
  ns.OnReputationMessage(message)
end

-- data.quantity is how many were made; at least one.
function handlers.TRADE_SKILL_ITEM_CRAFTED_RESULT(data)
  local quantity = ns.IsReadable(data) and type(data) == "table" and data.quantity
  ns.Add("itemsCrafted", ns.IsReadable(quantity) and type(quantity) == "number" and quantity >= 1 and quantity or 1)
end

function handlers.CHAT_MSG_CURRENCY()
  ns.Add("currencyRewards")
end

-- Mounting up; a flight path also changes the mount display, but isn't a mount summoned.
function handlers.PLAYER_MOUNT_DISPLAY_CHANGED()
  local now = IsMounted()
  if now and not mounted and not UnitOnTaxi("player") then
    ns.Add("mountsSummoned")
  end
  mounted = now
  UpdateMounted()
end

-- success is 1 for a kill, 0 for a wipe.
function handlers.ENCOUNTER_END(_, _, _, _, success)
  ns.Add("bossFights")
  if success == 1 then
    ns.Add("bossWins")
  else
    ns.Add("bossWipes")
  end
end

function handlers.LFG_PROPOSAL_SUCCEEDED()
  ns.Add("dungeonFinderGroups")
end

function handlers.LFG_COMPLETION_REWARD()
  ns.Add("dungeonFinderDone")
end

function handlers.READY_CHECK()
  ns.Add("readyChecks")
end

function handlers.GROUP_JOINED()
  ns.Add("groupsJoined")
end

function handlers.PARTY_INVITE_REQUEST()
  ns.Add("partyInvites")
end

-- Windows that give a change of money its cause (Money.lua). Each closes twice at times: closing
-- only sets a flag, so that's harmless.
local function MoneyWindow(context, isOpen)
  return function()
    local now = GetTime()
    if isOpen then
      ns.DropUnconfirmedMails(now) -- the mailbox is closed, and its confirm dialog with it
    end
    ns.MoneyContext(context, isOpen, now)
  end
end
handlers.MERCHANT_SHOW = MoneyWindow("merchant", true)
handlers.MERCHANT_CLOSED = MoneyWindow("merchant", false)
handlers.TRAINER_SHOW = MoneyWindow("trainer", true)
handlers.TRAINER_CLOSED = MoneyWindow("trainer", false)
handlers.AUCTION_HOUSE_SHOW = MoneyWindow("auction", true)
handlers.AUCTION_HOUSE_CLOSED = MoneyWindow("auction", false)

function handlers.QUEST_TURNED_IN(_, _, money)
  ns.Add("questsCompleted")
  if ns.IsReadable(money) then
    ns.MarkQuestMoney(money, GetTime())
  end
end

-- Each trade gets its own table, so a late message or timer can't count for the next one.
-- Completed: the game's "Trade complete." info message (ERR_TRADE_COMPLETE, in the client's
-- language). Cancelled: the window closed and no such message came within a second, so the
-- order of the two doesn't matter. TRADE_CLOSED can fire twice per close (51 vs 24 TRADE_SHOW
-- in the probe).
local trade
function handlers.TRADE_SHOW()
  ns.Add("trades")
  trade = { open = true }
end

-- The money both sides put in the trade window, kept in the trade's own table: by the time the
-- complete message comes the window is empty. What was there when either side last accepted is kept
-- apart (changing the money takes the acceptance back, and the last side's may come with no event of its
-- own): emptying the window doesn't change it, while a trade that fails and is changed gets a new one.
local function ReadTradeMoney()
  if trade and trade.open then
    local give, get = ns.TradeAmounts()
    if give then
      trade.give, trade.get = give, get
    end
  end
end
handlers.TRADE_MONEY_CHANGED = ReadTradeMoney

function handlers.TRADE_ACCEPT_UPDATE(player, target)
  ReadTradeMoney()
  if not trade then
    return
  end
  if player == 1 or player == true or target == 1 or target == true then
    local give, get = trade.give or 0, trade.get or 0
    -- Empty while an acceptance still stands: the trade went through, nobody took the money back.
    if not (trade.accepted and give == 0 and get == 0) then
      trade.agreed = { give = give, get = get }
    end
    trade.accepted = true
  else
    trade.accepted = nil
  end
end

function handlers.UI_INFO_MESSAGE(_, message)
  if trade and not trade.decided and ns.IsReadable(message) and ERR_TRADE_COMPLETE
      and message == ERR_TRADE_COMPLETE then
    trade.decided, trade.completed = true, true
    ns.Add("tradesCompleted")
    local moved = trade.agreed or trade
    if moved.give and moved.give > 0 then
      ns.Add("goldTradedAway", moved.give)
    end
    if moved.get and moved.get > 0 then
      ns.Add("goldFromTrades", moved.get)
    end
  end
end

function handlers.TRADE_CLOSED()
  local this = trade
  if not (this and this.open) then return end
  this.open = false
  C_Timer.After(1, function()
    if not this.decided then
      this.decided = true
      ns.Add("tradesCancelled")
    end
  end)
end

-- Loot roll results (LootRolls.lua): the game's loot history for a drop changed. Fires many times
-- per drop (411 in the probe); the handler counts a finished drop once.
function handlers.LOOT_HISTORY_UPDATE_DROP(encounterID, lootListKey)
  ns.OnLootHistoryDrop(encounterID, lootListKey)
end

-- /roll results (Rolls.lua): the player's own roll messages.
function handlers.CHAT_MSG_SYSTEM(message)
  ns.OnSystemMessage(message)
  ns.OnDuelMessage(message) -- duels you're in (Messages.lua)
end

-- Counted only; the message is never read or stored.
function handlers.CHAT_MSG_WHISPER()
  ns.Add("whispersReceived")
end
handlers.CHAT_MSG_BN_WHISPER = handlers.CHAT_MSG_WHISPER

function handlers.CHAT_MSG_WHISPER_INFORM()
  ns.Add("whispersSent")
end
handlers.CHAT_MSG_BN_WHISPER_INFORM = handlers.CHAT_MSG_WHISPER_INFORM

-- Own guild, say and yell messages: the 12th argument is the sender's GUID. It can be a secret
-- value (in instances or combat), and then the message isn't counted. Only counted, never read.
local function OwnMessage(id, ...)
  local guid = select(12, ...)
  if ns.IsReadable(guid) and guid == UnitGUID("player") then
    ns.Add(id)
  end
end
function handlers.CHAT_MSG_GUILD(...)
  OwnMessage("guildMessagesSent", ...)
end
function handlers.CHAT_MSG_SAY(...)
  OwnMessage("saysSent", ...)
end
function handlers.CHAT_MSG_YELL(...)
  OwnMessage("yellsSent", ...)
end

-- A new target (9,115 in the probe: a check and an addition).
function handlers.PLAYER_TARGET_CHANGED()
  if UnitExists("target") then
    ns.Add("targetsSelected")
  end
end

-- Need, greed, disenchant and pass, as the loot roll frame sends them (rollType 1, 2, 3, 0).
local ROLL_METRIC = { [0] = "rollsPass", [1] = "rollsNeed", [2] = "rollsGreed", [3] = "rollsDisenchant" }
-- One count per item: cancelling the bind-on-pickup dialog and choosing again replaces the first choice.
local rolledOn = {} -- [roll ID] = the metric counted for it
local function OnRollOnLoot(rollID, rollType)
  local id = ROLL_METRIC[rollType]
  if id and rollID ~= nil then
    if rolledOn[rollID] then
      ns.Add(rolledOn[rollID], -1)
    end
    rolledOn[rollID] = id
    ns.Add(id)
  end
end
function handlers.START_LOOT_ROLL(rollID)
  rolledOn[rollID] = nil -- a new item to roll on
end

-- Movement samples, a few a second and only while moving (PLAYER_STARTED_MOVING to
-- PLAYER_STOPPED_MOVING). Each sample reads the position and facing (nil inside instances, where
-- the game blocks them: then it stops until the next start) and feeds Circles.lua (circles run)
-- and Movement.lua (distance by the way of travelling, and the time moving). One C_Timer.After
-- chain at a time; it ends on the first sample after the player stops. No tables per sample.
local SAMPLE_EVERY = 0.25 -- seconds
local moving, sampling
-- After a loading screen in the middle of a move: true until a sample sees the player move, and the
-- last position and time before that.
local unsure, unsureX, unsureY, unsureTime

-- How the player is travelling now, checked in this order.
local function TravelWay()
  if Flag(UnitOnTaxi("player")) then
    return "flight"
  elseif Flag(UnitInVehicle("player")) then
    return "vehicle"
  elseif Flag(IsMounted()) then
    return "mounted"
  elseif Flag(IsSwimming()) then
    return "swimming"
  end
  return "foot"
end

local function SampleMovement()
  if not moving then
    sampling = nil
    return
  end
  local way = TravelWay()
  if way == "flight" then
    -- Flight paths have their own samples (SampleFlight): never Circles run, and no time moving.
    ns.MovementWay(way, GetTime())
    sampling = nil
    return
  end
  local y, x, _, mapID = UnitPosition("player")
  if ns.IsReadable(x) and ns.IsReadable(y) then
    local now = GetTime()
    ns.MovementSample(x, y, way, now)
    if unsure and unsureX and (x ~= unsureX or y ~= unsureY) then
      unsure = nil
      ns.MovementWay(way, unsureTime)
    end
    if unsure then
      unsureX, unsureY, unsureTime = x, y, now
    else
      ns.MovementWay(way, now)
    end
    local facing = GetPlayerFacing()
    if ns.IsReadable(facing) and ns.IsReadable(mapID) then
      local inARow = ns.CircleSample(x, y, facing, mapID, now)
      if inARow then
        ns.Add("circlesRun")
        ns.SetMax("circlesInARow", inARow)
      end
    else
      ns.ResetCircle()
    end
  else
    -- Hidden here (an instance, or secret): stop until the next PLAYER_STARTED_MOVING. The
    -- times keep running with the way read at the start, until the player stops.
    ns.ResetCircle()
    ns.MovementForget()
    sampling = nil
    return
  end
  C_Timer.After(SAMPLE_EVERY, SampleMovement)
end

function handlers.PLAYER_STARTED_MOVING()
  moving, unsure = true, nil
  if ns.TimerRunning("timeOnFlights") then
    UpdateFlight() -- in case UnitOnTaxi was still true at the check after landing
  end
  local way, now = TravelWay(), GetTime()
  ns.MovementWay(way, now) -- the way at the start; in an instance the only reading
  if not sampling then
    sampling = true
    SampleMovement()
  elseif way ~= "flight" then
    -- The chain from the last move is still pending (a stop and a start within 0.25 s): it will go on,
    -- but the stop forgot the position, so start the distance from here. Not a Circles run sample.
    local y, x = UnitPosition("player")
    if ns.IsReadable(x) and ns.IsReadable(y) then
      ns.MovementSample(x, y, way, now)
    end
  end
end

-- A last sample, so that a short move counts too; then the times stop and the next move starts
-- from where the player is then (a boat or an elevator may have carried a standing player).
function handlers.PLAYER_STOPPED_MOVING()
  moving, unsure = nil, nil
  local now = GetTime()
  local way = TravelWay()
  if way ~= "flight" then
    local y, x = UnitPosition("player")
    if ns.IsReadable(x) and ns.IsReadable(y) then
      ns.MovementSample(x, y, way, now)
    end
  end
  ns.MovementStop(now)
  ns.MovementForget()
end

-- A loading screen: the times stop, and the position before it isn't the start of the next move.
-- Whether the player still moves after it isn't known (the stop event may never come): the times
-- start again only once a sample sees another position.
function handlers.PLAYER_LEAVING_WORLD()
  unsure, unsureX = moving, nil
  ns.MovementStop(GetTime())
  ns.MovementForget()
end

function handlers.PLAYER_UNGHOST()
  TrackAlive()
  UpdateDead()
  AliveLater(false)
end

function handlers.PLAYER_FLAGS_CHANGED(unit)
  if unit == "player" then
    UpdateAFK()
  end
end

handlers.PLAYER_UPDATE_RESTING = UpdateResting

-- Control is lost and regained at take-off and landing, but UnitOnTaxi lags behind both
-- (findings, 2026-12-16): ask again half a second later, and once more in case that was too early.
local function CheckFlightLater()
  C_Timer.After(0.5, UpdateFlight)
  C_Timer.After(2, UpdateFlight)
end
handlers.PLAYER_CONTROL_LOST = CheckFlightLater
handlers.PLAYER_CONTROL_GAINED = CheckFlightLater

function handlers.QUEST_ACCEPTED()
  ns.Add("questsAccepted")
end

if RollOnLoot then
  hooksecurefunc("RollOnLoot", OnRollOnLoot)
end

-- Repair all: the loss of money it costs is the repair. With true the guild pays: nothing to mark.
if RepairAllItems then
  hooksecurefunc("RepairAllItems", function(guildBankRepair)
    if not guildBankRepair then
      local cost = GetRepairAllCost and GetRepairAllCost()
      ns.MarkRepair(ns.IsReadable(cost) and cost or nil, GetTime())
    end
  end)
end

-- Taking money from a mail. An auction sale's invoice says "seller"; anything else (an unreadable
-- invoice too) is "Gold from mail". The hook runs right after the call: the mail's data stays
-- until the server answers.
local function MailMoney(index)
  if GetInboxHeaderInfo then
    local money = select(5, GetInboxHeaderInfo(index)) -- packageIcon, stationeryIcon, sender, subject, money
    if ns.IsReadable(money) and type(money) == "number" then
      return money
    end
  end
  return nil
end
local function MarkMail(index, amount)
  local invoiceType = GetInboxInvoiceInfo and GetInboxInvoiceInfo(index)
  ns.MarkMail(ns.IsReadable(invoiceType) and invoiceType == "seller", amount, GetTime())
end
if TakeInboxMoney then
  hooksecurefunc("TakeInboxMoney", function(index)
    local money = MailMoney(index)
    MarkMail(index, money ~= 0 and money or nil) -- 0: there was money, so the amount is unknown
  end)
end
if AutoLootMailItem then -- also takes mails with only items
  hooksecurefunc("AutoLootMailItem", function(index)
    local money = MailMoney(index)
    if money ~= 0 then
      MarkMail(index, money)
    end
  end)
end

-- Jumps: JumpOrAscendStart fires on every press of the jump key (check 2, 2026-12-19). A press
-- counts only as a jump from the ground: not in the air (IsFalling), in water, flying (a guard: Forever has
-- no flying mounts), on a flight path or in a vehicle, where the key means something else. Holding the key counts once
-- per press the game reports. No allocation.
local function OnJump()
  if
    IsFalling()
    or IsSwimming()
    or IsFlying()
    or UnitOnTaxi("player")
    or UnitInVehicle("player")
  then
    return
  end
  ns.Add("jumps")
end
if JumpOrAscendStart then
  hooksecurefunc("JumpOrAscendStart", OnJump)
end

-- Items destroyed: the game's delete dialog (opened by dropping an item outside the bags) ends in
-- DeleteCursorItem. DELETE_ITEM_CONFIRM fires when the dialog opens, even if the player
-- cancels, so it isn't counted.
if DeleteCursorItem then
  hooksecurefunc("DeleteCursorItem", function()
    ns.Add("itemsDestroyed")
  end)
end

-- Emotes: the game's emote function is used for typed and menu emotes alike (check 9).
if C_ChatInfo and C_ChatInfo.PerformEmote then
  hooksecurefunc(C_ChatInfo, "PerformEmote", function(token, _, suppressMoveError)
    ns.CountEmote(token, suppressMoveError)
  end)
end

-- Mails sent: the hook remembers the recipient and the form; the success event (never seen firing) or the
-- loss of money (Money.lua) counts it once.
if SendMail then
  hooksecurefunc("SendMail", function(recipient)
    ns.OnSendMail(recipient, GetTime())
  end)
end
function handlers.MAIL_SHOW()
  ns.ForgetMailForm()
end
function handlers.MAIL_SEND_INFO_UPDATE()
  ns.RememberMailForm()
end
function handlers.SECURE_TRANSFER_CONFIRM_SEND_MAIL()
  ns.OnMailConfirm(GetTime())
end
function handlers.MAIL_SEND_SUCCESS()
  ns.OnMailSent(GetTime())
end
function handlers.MAIL_FAILED()
  ns.OnMailFailed(GetTime())
end

function handlers.UPDATE_INVENTORY_DURABILITY()
  DurabilityLater()
end

-- Quests abandoned: counted here as well as by the game's statistic.
if C_QuestLog and C_QuestLog.AbandonQuest then
  hooksecurefunc(C_QuestLog, "AbandonQuest", function()
    ns.Add("questsAbandoned")
  end)
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, ...)
  handlers[event](...)
end)
