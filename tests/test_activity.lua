-- Emotes, says and yells, spells cast, targets, places visited, quests abandoned and hearthstones
-- (Activity.lua and the matching handlers in Tracker.lua). Run from the repo root:
--   lua5.1 tests/test_activity.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
local game = dofile("tests/support/game.lua")

C_ChatInfo = { PerformEmote = function() end }
C_QuestLog = { AbandonQuest = function() end }
local hasTarget = false
function UnitExists()
  return hasTarget
end

wow.clock = 1000
local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)
local function stat(id)
  return ns.char.stats[id] or 0
end
local SECRET = {}
local function secretValues(on)
  issecretvalue = on and function(v)
    return v == SECRET
  end or nil
end
local function emote(token, target, suppress)
  wow.callHooks("PerformEmote", token, target, suppress)
end

t.test("new metrics get since/sinceTime", function()
  for _, id in ipairs({ "emotes", "saysSent", "yellsSent", "spellsCast", "targetsSelected", "subzones" }) do
    t.eq(ns.char.since[id] ~= nil and ns.char.sinceTime[id] ~= nil, true, id)
  end
end)

t.test("emotes: counted by token, READ from the map's animation skipped", function()
  emote("DANCE", nil, false)
  emote("DANCE")
  emote("HUG", "Bob", false)
  emote("read", nil, true) -- the game's own animation when the map opens, in lower case too
  emote("READ", nil, false) -- the player typed /read
  emote("dance") -- a macro or another addon may pass lower case
  t.eq(ns.char.stats.emotes.DANCE, 3, "dance three times, however it was spelled")
  t.eq(ns.char.stats.emotes.dance, nil, "no second row")
  t.eq(ns.char.stats.emotes.HUG, 1, "hug")
  t.eq(ns.char.stats.emotes.READ, 1, "only the typed one")
  t.eq(ns.char.stats.emotesUsed, 5, "every emote in the total")
  t.eq(ns.METRIC_BY_ID.emotes.nameFormat("DANCE"), "/dance", "shown as /dance")
end)

t.test("emotes: secret or empty tokens are ignored; 300 different at most", function()
  secretValues(true)
  emote(SECRET)
  secretValues(false)
  emote("")
  emote(nil)
  ns.char.stats.emotes = {}
  for i = 1, 300 do
    ns.char.stats.emotes["E" .. i] = 1
  end
  local used = ns.char.stats.emotesUsed
  emote("NEWONE")
  t.eq(ns.char.stats.emotesUsed, used + 1, "but it counts in the total")
  t.eq(ns.char.stats.emotes.NEWONE, nil, "a new token over the cap isn't saved")
  emote("E5")
  t.eq(ns.char.stats.emotes.E5, 2, "an existing one still counts")
end)

t.test("says and yells: own only, secret GUID skipped", function()
  local me, other = game.guid, "Player-9-1"
  wow.fire("CHAT_MSG_SAY", "hi", "Prixzy", "", "", "", "", 0, 0, "", 0, 1, me)
  wow.fire("CHAT_MSG_SAY", "hi", "Bob", "", "", "", "", 0, 0, "", 0, 2, other)
  wow.fire("CHAT_MSG_YELL", "HEY", "Prixzy", "", "", "", "", 0, 0, "", 0, 3, me)
  wow.fire("CHAT_MSG_YELL", "HEY", "Bob", "", "", "", "", 0, 0, "", 0, 4, other)
  secretValues(true)
  wow.fire("CHAT_MSG_SAY", SECRET, SECRET, "", "", "", "", 0, 0, "", 0, 5, SECRET)
  secretValues(false)
  t.eq(stat("saysSent"), 1, "one say")
  t.eq(stat("yellsSent"), 1, "one yell")
end)

t.test("spells cast: each cast counts, a secret spell ID too; the hearthstone only when readable", function()
  wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 133)
  secretValues(true)
  wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-2", SECRET)
  secretValues(false)
  wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-3", 8690)
  t.eq(stat("spellsCast"), 3, "three casts")
  t.eq(stat("hearthstones"), 1, "one hearthstone")
  t.eq(ns.METRIC_BY_ID.hearthstones.gameOnly, nil, "no longer only the game's number")
end)

t.test("targets: counted when something is targeted, not when the target is cleared", function()
  hasTarget = true
  wow.fire("PLAYER_TARGET_CHANGED")
  wow.fire("PLAYER_TARGET_CHANGED")
  hasTarget = false
  wow.fire("PLAYER_TARGET_CHANGED")
  t.eq(stat("targetsSelected"), 2, "two")
end)

t.test("places: the subzone and zone, once per change, again a second later without double counting", function()
  game.zone, game.subzone = "Elwynn Forest", "Goldshire"
  wow.fire("ZONE_CHANGED")
  t.eq(ns.char.stats.subzones, nil, "nothing is read at the event itself")
  C_Timer.RunPending()
  t.eq(ns.char.stats.subzones["Goldshire, Elwynn Forest"], 1, "first visit")
  wow.fire("ZONE_CHANGED")
  C_Timer.RunPending()
  t.eq(ns.char.stats.subzones["Goldshire, Elwynn Forest"], 1, "the same place twice")
  game.subzone = "Northshire Valley"
  wow.fire("ZONE_CHANGED_INDOORS")
  C_Timer.RunPending()
  t.eq(ns.char.stats.subzones["Northshire Valley, Elwynn Forest"], 1, "another place")
  game.subzone = "Goldshire"
  wow.fire("ZONE_CHANGED")
  C_Timer.RunPending()
  t.eq(ns.char.stats.subzones["Goldshire, Elwynn Forest"], 2, "back again is a new visit")
  t.eq(ns.METRIC_BY_ID.subzones.language, "names", "language note")
end)

t.test("places: no subzone is the zone alone; secret names skipped; a stale read, then the fresh one", function()
  game.zone, game.subzone = "Stormwind City", ""
  wow.fire("ZONE_CHANGED_NEW_AREA")
  C_Timer.RunPending()
  t.eq(ns.char.stats.subzones["Stormwind City"], 1, "the zone alone")
  secretValues(true)
  game.zone, game.subzone = SECRET, SECRET
  wow.fire("ZONE_CHANGED")
  secretValues(false)
  game.zone, game.subzone = "Stormwind City", "Trade District"
  wow.fire("ZONE_CHANGED")
  C_Timer.RunPending()
  t.eq(ns.char.stats.subzones["Trade District, Stormwind City"], 1, "counted after the secret one")
  -- The text lags the event: the first read still says the old place, the re-read the new one.
  game.subzone = "Trade District"
  wow.fire("ZONE_CHANGED")
  game.subzone = "Old Town"
  C_Timer.RunPending()
  t.eq(ns.char.stats.subzones["Old Town, Stormwind City"], 1, "the read a second later catches it")
  t.eq(ns.char.stats.subzones["Trade District, Stormwind City"], 1, "the stale one isn't counted again")
end)

t.test("places: the zone changes first, the subzone text half a second later: only the real place is saved", function()
  ns.char.stats.subzones = {}
  game.zone, game.subzone = "Stormwind City", "Old Town"
  wow.fire("ZONE_CHANGED_NEW_AREA") -- still the old subzone text
  game.zone = "Duskwood" -- the zone text is already new, the subzone's still the old one
  wow.fire("ZONE_CHANGED") -- a newer event restarts the wait
  game.subzone = "Raven Hill"
  C_Timer.RunPending()
  local n = 0
  for place in pairs(ns.char.stats.subzones) do
    n = n + 1
    t.eq(place, "Raven Hill, Duskwood", "only the real place")
  end
  t.eq(n, 1, "one place")
end)

t.test("a stale zone text at ZONE_CHANGED_NEW_AREA: the zone visit is counted by the later read", function()
  game.zone, game.subzone = "Stormwind City", "Old Town"
  wow.fire("ZONE_CHANGED_NEW_AREA")
  C_Timer.RunPending() -- settled in Stormwind
  ns.char.stats.zones, ns.char.stats.zoneChanges = { ["Stormwind City"] = 3 }, 0
  wow.fire("ZONE_CHANGED_NEW_AREA") -- stale: the text still says Stormwind
  game.zone, game.subzone = "Westfall", "Sentinel Hill"
  C_Timer.RunPending()
  t.eq(ns.char.stats.zones["Westfall"], 1, "Westfall counted")
  t.eq(stat("zoneChanges"), 1, "one change")
end)

t.test("places: the first place after a /reload counts only if it's new; 1,500 places at most", function()
  ns.char.stats.subzones = { ["Old Town, Stormwind City"] = 4 }
  game.subzone = "Old Town"
  wow.fire("PLAYER_LOGIN") -- a fresh Lua state: no last place
  ns.InitCharacter()
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  t.eq(ns.char.stats.subzones["Old Town, Stormwind City"], 4, "a reload isn't a visit")
  local places = {}
  for i = 1, 1500 do
    places["P" .. i] = 1
  end
  ns.char.stats.subzones = places
  ns.CountPlace("Brand New, Zone")
  t.eq(ns.char.stats.subzones["Brand New, Zone"], nil, "over the cap")
  ns.CountPlace("P7")
  t.eq(ns.char.stats.subzones.P7, 2, "an old one still counts")
end)

t.test("quests abandoned: Countless counts it too, next to the game's number", function()
  wow.callHooks("AbandonQuest")
  t.eq(stat("questsAbandoned"), 1, "own count")
  t.eq(ns.METRIC_BY_ID.questsAbandoned.game, 94, "the game's statistic is still read")
  ns.char.game = { questsAbandoned = 12 }
  t.eq(select(1, ns.GetStat(ns.charKey, "questsAbandoned")), 12, "the game's number shows first")
  t.eq(select(1, ns.GetOwnStat(ns.charKey, "questsAbandoned")), 1, "Countless's own is available")
  ns.char.game = nil
end)

t.test("saved before the total of emotes existed: it starts at what the emotes add up to, once", function()
  local char = ns.char
  char.stats.emotes, char.stats.emotesUsed = { DANCE = 4, HUG = 1 }, nil
  char.since.emotes, char.sinceTime.emotes = 500, 60
  char.since.emotesUsed, char.sinceTime.emotesUsed = nil, nil
  ns.InitCharacter()
  t.eq(stat("emotesUsed"), 5, "the emotes added up")
  t.eq(char.since.emotesUsed, 500, "counted since the same moment")
  t.eq(char.sinceTime.emotesUsed, 60, "and the same coverage")
  emote("DANCE")
  char.stats.emotesUsed = 9 -- more than the kept emotes add up to (over the cap)
  ns.InitCharacter()
  t.eq(stat("emotesUsed"), 9, "not worked out again at the next login")
  char.stats.emotes, char.stats.emotesUsed, char.since.emotesUsed = nil, nil, nil
  ns.InitCharacter()
  t.eq(char.stats.emotesUsed, nil, "no emotes yet: nothing to start from")
  t.eq(char.since.emotesUsed ~= nil, true, "but counting has started")
end)

t.done()
