-- Loot roll results (LootRolls.lua): group loot rolls from the game's loot history. Run from the
-- repo root:
--   lua5.1 tests/test_lootrolls.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
dofile("tests/support/game.lua")

local drops = {} -- ["encounter-key"] = EncounterLootDropInfo
local SECRET = {}
C_LootHistory = {
  GetSortedInfoForDrop = function(encounterID, lootListKey)
    return drops[encounterID .. "-" .. lootListKey]
  end,
}
local function drop(encounterID, key, info)
  drops[encounterID .. "-" .. key] = info
  wow.fire("LOOT_HISTORY_UPDATE_DROP", encounterID, key)
end
-- A finished drop: our entry, and someone else's.
local function finished(own, extra)
  local info = {
    startTime = 500,
    allPassed = false,
    winner = { playerName = "Someone", isSelf = false, isWinner = true, state = 0, roll = 99 },
    rollInfos = {
      { isSelf = false, state = 0, roll = 99, isWinner = true },
      own,
    },
  }
  for k, v in pairs(extra or {}) do
    info[k] = v
  end
  return info
end
local function mine(state, roll, won)
  return { isSelf = true, state = state, roll = roll, isWinner = won }
end

local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)
local KEY = "Player-1-0000000A"
local function loot()
  return ns.char.stats.lootRolls
end
local function stat(id, key)
  return (ns.GetStat(key, id))
end

t.test("new metrics get since/sinceTime and sit in Rolls > Loot rolls", function()
  for _, id in ipairs({ "lootRollNeed", "lootRollNeedWon", "lootRollGreed", "lootRollGreedWon", "lootRoll1",
    "lootRoll100", "lootRollAverage" }) do
    t.eq(ns.char.since[id] ~= nil and ns.char.sinceTime[id] ~= nil, true, id)
    t.eq(ns.METRIC_BY_ID[id].section, "Loot rolls", id)
    t.eq(ns.METRIC_BY_ID[id].category, "Rolls", id)
  end
end)

t.test("a drop still being rolled for isn't counted; many events for a finished one count once", function()
  local open = finished(mine(0, 87, false), { winner = false, allPassed = false })
  open.winner = nil
  drop(1, 1, open)
  t.eq(loot(), nil, "not finished")
  drops["1-1"] = finished(mine(0, 87, true))
  for _ = 1, 20 do
    wow.fire("LOOT_HISTORY_UPDATE_DROP", 1, 1)
  end
  t.eq(loot().need[87][1], 1, "rolled once")
  t.eq(loot().need[87][2], 1, "won once")
end)

t.test("greed and transmog, lost and won", function()
  drop(1, 2, finished(mine(3, 12, false)))
  drop(1, 3, finished(mine(1, 87, false))) -- off spec need: need
  drop(1, 4, finished(mine(2, 100, true))) -- transmog: other
  t.eq(loot().greed[12][1], 1, "greed rolled")
  t.eq(loot().greed[12][2], 0, "greed lost")
  t.eq(loot().need[87][1], 2, "off spec need joins need")
  t.eq(loot().other[100][2], 1, "transmog won")
end)

t.test("pass, no roll and a drop without our entry are never counted", function()
  local before = ns.LootRollTotals(ns.GetLootRolls(KEY))
  drop(2, 1, finished(mine(5, nil, false))) -- pass
  drop(2, 2, finished(mine(4, nil, false))) -- no roll
  drop(2, 3, { startTime = 1, allPassed = true, rollInfos = { { isSelf = false, state = 5 } } })
  drop(2, 4, finished({ isSelf = false, state = 0, roll = 3, isWinner = false }))
  t.eq((ns.LootRollTotals(ns.GetLootRolls(KEY))), before, "nothing added")
end)

t.test("a tie, then the winner", function()
  local info = finished(mine(0, 50, false))
  info.winner, info.isTied = nil, true
  drop(3, 1, info)
  t.eq(loot().need[50], nil, "a tie isn't a result")
  drops["3-1"] = finished(mine(0, 50, true))
  wow.fire("LOOT_HISTORY_UPDATE_DROP", 3, 1)
  t.eq(loot().need[50][1], 1, "counted when decided")
  t.eq(loot().need[50][2], 1, "and won")
end)

t.test("secret values: tried again later, then counted once", function()
  issecretvalue = function(v)
    return v == SECRET
  end
  local info = finished(mine(0, SECRET, true))
  drop(4, 1, info)
  t.eq(loot().need[SECRET], nil, "nothing saved for a secret roll")
  local unreadableWinner = finished(mine(0, 20, true), { winner = SECRET })
  drop(4, 2, unreadableWinner)
  t.eq(loot().need[20], nil, "a secret winner field isn't a result")
  local unknownSelf = finished({ isSelf = SECRET, state = 0, roll = 21, isWinner = true })
  drop(4, 3, unknownSelf)
  t.eq(loot().need[21], nil, "can't tell which entry is ours")
  issecretvalue = nil
  for _, key in ipairs({ 1, 2, 3 }) do
    drops["4-" .. key] = finished(mine(0, 30 + key, true))
    wow.fire("LOOT_HISTORY_UPDATE_DROP", 4, key)
  end
  t.eq(loot().need[31][1], 1, "readable now: counted")
  t.eq(loot().need[33][1], 1, "all three")
  wow.fire("LOOT_HISTORY_UPDATE_DROP", 4, 1)
  t.eq(loot().need[31][1], 1, "never twice")
end)

t.test("/reload: counted drops aren't counted again; only the last 50 are remembered", function()
  local before = loot().need[31][1]
  wow.fire("PLAYER_ENTERING_WORLD", false, true)
  -- A fresh Lua state forgets the session's quick list: simulate with a new addon load of the same
  -- saved data by clearing the cache through a different key path (the saved list decides).
  ns.ForgetLootRollCache()
  wow.fire("LOOT_HISTORY_UPDATE_DROP", 4, 1)
  t.eq(loot().need[31][1], before, "the saved list says it was counted")
  for i = 1, 60 do
    drop(10, i, finished(mine(3, 5, false)))
  end
  t.eq(#CountlessCharDB.lootDrops, 50, "capped")
  t.eq(CountlessCharDB.lootDrops[50], "10-60-500", "the newest is last, keyed encounter-key-start")
end)

t.test("the same IDs with a new start time are a new kill: counted again", function()
  drop(20, 1, finished(mine(3, 44, true), { startTime = 1000 }))
  drop(20, 1, finished(mine(3, 44, false), { startTime = 2000 }))
  t.eq(loot().greed[44][1], 2, "both kills")
  t.eq(loot().greed[44][2], 1, "one won")
  wow.fire("LOOT_HISTORY_UPDATE_DROP", 20, 1)
  t.eq(loot().greed[44][1], 2, "and neither twice")
end)

t.test("everyone passed: nothing counted for us, but the drop is remembered", function()
  local before = #CountlessCharDB.lootDrops
  drop(21, 1, { startTime = 3000, allPassed = true, rollInfos = { { isSelf = true, state = 5 } } })
  t.eq(#CountlessCharDB.lootDrops, before + 1 > 50 and 50 or before + 1, "remembered")
  t.eq(CountlessCharDB.lootDrops[#CountlessCharDB.lootDrops], "21-1-3000", "by its key")
end)

t.test("our entry without a winner flag counts as rolled, not won", function()
  local info = finished({ isSelf = true, state = 0, roll = 61 })
  info.rollInfos[1].isSelf = nil -- someone else's entry without the flag doesn't stop the drop
  drop(22, 1, info)
  t.eq(loot().need[61][1], 1, "rolled")
  t.eq(loot().need[61][2], 0, "not won")
end)

t.test("a finished drop without our roll number yet waits; counted once when it comes", function()
  drop(23, 1, finished(mine(0, nil, true)))
  t.eq(loot().need[45], nil, "nothing yet")
  drops["23-1"] = finished(mine(0, 45, true))
  wow.fire("LOOT_HISTORY_UPDATE_DROP", 23, 1)
  wow.fire("LOOT_HISTORY_UPDATE_DROP", 23, 1)
  t.eq(loot().need[45][1], 1, "once")
end)

t.test("no loot history, missing events: no error", function()
  local saved = C_LootHistory
  C_LootHistory = nil
  wow.fire("LOOT_HISTORY_UPDATE_DROP", 9, 9)
  C_LootHistory = { GetSortedInfoForDrop = function() error("bad argument") end }
  wow.fire("LOOT_HISTORY_UPDATE_DROP", 9, 8)
  wow.fire("LOOT_HISTORY_UPDATE_DROP", SECRET, 1)
  C_LootHistory = saved
end)

t.test("numbers: totals, ones and hundreds, average, 'won' counts", function()
  ns.char.stats.lootRolls = {
    need = { [1] = { 2, 0 }, [87] = { 3, 1 }, [100] = { 1, 1 } },
    greed = { [1] = { 1, 0 }, [12] = { 4, 2 } },
    other = { [100] = { 1, 1 } },
  }
  t.eq(stat("lootRollNeed", KEY), 6, "need rolls")
  t.eq(stat("lootRollNeedWon", KEY), 2, "need won")
  t.eq(stat("lootRollGreed", KEY), 5, "greed rolls")
  t.eq(stat("lootRollGreedWon", KEY), 2, "greed won")
  t.eq(stat("lootRoll1", KEY), 3, "rolls of 1, all kinds")
  t.eq(stat("lootRoll100", KEY), 2, "rolls of 100, all kinds")
  local sum = 2 * 1 + 3 * 87 + 100 + 1 + 4 * 12 + 100
  t.eq(stat("lootRollAverage", KEY), sum / 12, "average")
  t.eq(stat("rollsAll", KEY), 12 + (ns.char.stats.rolls and 10 or 0), "all rolls include loot rolls")
end)

t.test("Need and Greed open to groups of ten, with each number in the tooltip", function()
  local rows = ns.METRIC_BY_ID.lootRollNeed.details(nil, KEY)
  t.eq(#rows, 3, "1-10, 81-90 and 91-100: only groups with rolls")
  t.eq(rows[1].label, "Rolled 1-10", "first group")
  t.eq(rows[1].value, "won 0 of 2", "value")
  t.eq(rows[2].label, "Rolled 81-90", "second group")
  t.eq(rows[2].value, "won 1 of 3", "won 1 of 3")
  t.eq(rows[2].tooltip[1][1], "87", "the number")
  t.eq(rows[2].tooltip[1][2], "won 1 of 3", "and its result")
  t.eq(rows[3].label, "Rolled 91-100", "third group")
  t.eq(ns.METRIC_BY_ID.lootRollGreed.details(nil, KEY)[2].label, "Rolled 11-20", "greed")
end)

t.test("all characters merge; a character with none gives nothing", function()
  CountlessDB.chars["Player-8-0000000E"] = { name = "Other", realm = "Forever", class = "MAGE", since = {},
    sinceTime = {}, stats = { lootRolls = { need = { [87] = { 2, 2 } }, greed = {}, other = {} } } }
  t.eq(stat("lootRollNeed", nil), 8, "need rolls of both")
  t.eq(stat("lootRollNeedWon", nil), 4, "won of both")
  t.eq(stat("lootRollGreed", "Player-8-0000000E"), nil, "nothing counted: no value")
  CountlessDB.chars["Player-8-0000000E"] = nil
end)

t.done()
