-- Loot, fishing, skill-ups, crafting, reputation and duels: the chat messages (Messages.lua,
-- Patterns.lua). Run from the repo root:
--   lua5.1 tests/test_messages.lua
local wow = dofile("../wow-addon-kit/testing/wowstub.lua")
local t = wow.runner()
dofile("tests/support/game.lua")

-- The client's format strings (English).
local function Strings(strings)
  for name, text in pairs(strings) do
    _G[name] = text
  end
end
local ENGLISH = {
  LOOT_ITEM_SELF = "You receive loot: %s.",
  LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d.",
  SKILL_RANK_UP = "Your skill in %s has increased to %d.",
  FACTION_STANDING_INCREASED = "Reputation with %s increased by %d.",
  FACTION_STANDING_DECREASED = "Reputation with %s decreased by %d.",
  DUEL_WINNER_KNOCKOUT = "%1$s has defeated %2$s in a duel.",
  DUEL_WINNER_RETREAT = "%2$s has fled from %1$s and has lost the duel.",
  ITEM_QUALITY1_DESC = "Common",
  ITEM_QUALITY4_DESC = "Epic",
}
Strings(ENGLISH)

local qualities = { ["|Hitem:1|h[Linen Cloth]|h"] = 1, ["|Hitem:2|h[Epic Thing]|h"] = 4 }
C_Item = { GetItemQualityByID = function(link) return qualities[link] end }
local fishing = false
function IsFishingLoot() return fishing end

local ns = wow.loadAddon("Countless")
wow.fire("ADDON_LOADED", "Countless")
wow.fire("PLAYER_LOGIN")
wow.fire("PLAYER_ENTERING_WORLD", true, false)
local KEY = "Player-1-0000000A"
local function stat(id) return ns.char.stats[id] or 0 end
local function reset() ns.ResetPatterns() end
local SECRET = {}

t.test("new metrics get since/sinceTime", function()
  for _, id in ipairs({ "itemsLooted", "lootQuality", "fishingCatches", "skillUps", "itemsCrafted", "repGained",
    "repLost", "duels", "duelsWon", "oreVeinsMined", "herbsPicked", "creaturesSkinned" }) do
    t.eq(ns.char.since[id] ~= nil and ns.char.sinceTime[id] ~= nil, true, id)
  end
end)

t.test("the generic pattern builder: any number of arguments, positional, missing strings", function()
  local p, order = ns.MessagePattern("Hello %s, you have %d", 2)
  t.eq(p, "^Hello (.+), you have (%d+)$", "pattern")
  t.eq(table.concat(order, ","), "1,2", "order")
  order = select(2, ns.MessagePattern("%2$s then %1$d", 2))
  t.eq(table.concat(order, ","), "2,1", "positional order")
  t.eq(ns.MessagePattern("only %s", 2), nil, "wrong number of arguments")
  t.eq(ns.MessagePattern(nil, 1), nil, "missing")
  t.eq(ns.MessagePattern("", 1), nil, "empty")
  t.eq(ns.MessagePattern("a %d done.", 1, true), "^a (%d+)", "open end stops after the last number")
  t.eq(ns.MessagePattern("a %s done.", 1, true), "^a (.+) done%.$", "a name last keeps the end")
  local args = ns.MatchMessage("x y", ns.MessagePattern("%s %d y", 2))
  t.eq(args, nil, "doesn't match: no allocation, nil")
end)

t.test("loot: a single item, a stack, by quality", function()
  wow.fire("CHAT_MSG_LOOT", "You receive loot: |Hitem:1|h[Linen Cloth]|h.")
  t.eq(stat("itemsLooted"), 1, "single")
  wow.fire("CHAT_MSG_LOOT", "You receive loot: |Hitem:1|h[Linen Cloth]|hx5.")
  t.eq(stat("itemsLooted"), 6, "a stack adds its count, not 1 (and isn't counted twice)")
  wow.fire("CHAT_MSG_LOOT", "You receive loot: |Hitem:2|h[Epic Thing]|h.")
  t.eq(ns.char.stats.lootQuality["1"], 6, "common")
  t.eq(ns.char.stats.lootQuality["4"], 1, "epic")
  t.eq(ns.QualityName("4"), "Epic", "name from the game")
  t.eq(ns.METRIC_BY_ID.lootQuality.nameFormat("1"), "Common", "tooltip name")
end)

t.test("loot: quality unknown is kept apart; no names or links are saved", function()
  wow.fire("CHAT_MSG_LOOT", "You receive loot: |Hitem:99|h[Mystery]|h.")
  t.eq(ns.char.stats.lootQuality["unknown"], 1, "unknown")
  t.eq(ns.QualityName("unknown"), "Unknown", "shown")
  for key in pairs(ns.char.stats.lootQuality) do
    t.eq(key:find("Hitem", 1, true), nil, "no link as a key: " .. key)
  end
end)

t.test("loot: other players' loot, items pushed into the bags, secret messages", function()
  local before = stat("itemsLooted")
  wow.fire("CHAT_MSG_LOOT", "Someone receives loot: |Hitem:1|h[Linen Cloth]|h.")
  wow.fire("CHAT_MSG_LOOT", "You receive item: |Hitem:1|h[Linen Cloth]|h.")
  issecretvalue = function(v) return v == SECRET end
  wow.fire("CHAT_MSG_LOOT", SECRET)
  issecretvalue = nil
  t.eq(stat("itemsLooted"), before, "none counted")
end)

t.test("loot: German-style positional format and a missing string", function()
  Strings({ LOOT_ITEM_SELF_MULTIPLE = "Ihr erhaltet Beute: %2$dx %1$s.", LOOT_ITEM_SELF = "Ihr erhaltet Beute: %s." })
  reset()
  local before = stat("itemsLooted")
  wow.fire("CHAT_MSG_LOOT", "Ihr erhaltet Beute: 3x |Hitem:1|h[Leinenstoff]|h.")
  t.eq(stat("itemsLooted"), before + 3, "positional stack")
  Strings({ LOOT_ITEM_SELF = false, LOOT_ITEM_SELF_MULTIPLE = false })
  reset()
  wow.fire("CHAT_MSG_LOOT", "anything")
  t.eq(stat("itemsLooted"), before + 3, "no string: no error, no count")
  Strings(ENGLISH)
  reset()
end)

t.test("fishing: a loot window from fishing", function()
  local windows = stat("lootWindows")
  fishing = true
  wow.fire("LOOT_OPENED")
  wow.fire("LOOT_CLOSED")
  fishing = false
  wow.fire("LOOT_OPENED")
  t.eq(stat("fishingCatches"), 1, "one catch")
  t.eq(stat("lootWindows") - windows, 2, "two windows")
end)

t.test("skill-ups, by skill, weapon skills too; secret messages skipped", function()
  wow.fire("CHAT_MSG_SKILL", "Your skill in Herbalism has increased to 76.")
  wow.fire("CHAT_MSG_SKILL", "Your skill in Herbalism has increased to 77.")
  wow.fire("CHAT_MSG_SKILL", "Your skill in Daggers has increased to 5.")
  issecretvalue = function(v) return v == SECRET end
  wow.fire("CHAT_MSG_SKILL", SECRET)
  issecretvalue = nil
  wow.fire("CHAT_MSG_SKILL", "You have learned a new spell.")
  t.eq(stat("skillUps"), 3, "three")
  local rows = ns.METRIC_BY_ID.skillUps.details(nil, KEY)
  t.eq(rows[1].label, "Herbalism", "biggest first")
  t.eq(rows[1].value, "2", "twice")
  t.eq(rows[2].label, "Daggers", "weapon skill")
end)

t.test("items crafted: the quantity, at least one", function()
  wow.fire("TRADE_SKILL_ITEM_CRAFTED_RESULT", { quantity = 3 })
  wow.fire("TRADE_SKILL_ITEM_CRAFTED_RESULT", { quantity = 0 })
  wow.fire("TRADE_SKILL_ITEM_CRAFTED_RESULT", {})
  wow.fire("TRADE_SKILL_ITEM_CRAFTED_RESULT")
  t.eq(stat("itemsCrafted"), 6, "3 + 1 + 1 + 1")
end)

t.test("reputation: gained and lost, with a bonus at the end of the line", function()
  wow.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Stormwind increased by 12.")
  wow.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Stormwind increased by 8 (+2 bonus).")
  wow.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Ironforge decreased by 5.")
  wow.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Darnassus increased by 0.")
  t.eq(stat("repGained"), 20, "gained")
  t.eq(stat("repLost"), 5, "lost")
  local rows = ns.METRIC_BY_ID.repGained.details(nil, KEY)
  t.eq(rows[1].label, "Stormwind", "faction")
  t.eq(rows[1].value, "20", "amount")
  t.eq(ns.METRIC_BY_ID.repLost.details(nil, KEY)[1].label, "Ironforge", "lost by faction")
  t.eq(ns.METRIC_BY_ID.repGained.language, "names", "language note")
end)

t.test("reputation with the faction last in the string keeps its end", function()
  Strings({ FACTION_STANDING_INCREASED = "+%2$d Ruf bei %1$s erhöht." })
  reset()
  wow.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "+15 Ruf bei Sturmwind erhöht.")
  t.eq(ns.char.stats.repGainedBy["Sturmwind"], 15, "the name, not 'Sturmwind erhöht.'")
  Strings(ENGLISH)
  reset()
end)

t.test("duels: own duels only, as winner or loser, both ways to win", function()
  wow.fire("CHAT_MSG_SYSTEM", "Prixzy has defeated Bob in a duel.")
  wow.fire("CHAT_MSG_SYSTEM", "Bob has defeated Prixzy Ashveil in a duel.")
  wow.fire("CHAT_MSG_SYSTEM", "Bob has defeated Carl in a duel.") -- not ours
  wow.fire("CHAT_MSG_SYSTEM", "Prixzy has fled from Bob and has lost the duel.") -- positional: Bob wins
  wow.fire("CHAT_MSG_SYSTEM", "Bob has fled from Prixzy and has lost the duel.") -- we win
  t.eq(stat("duels"), 4, "four of ours")
  t.eq(stat("duelsWon"), 2, "two won")
end)

t.test("a hidden or missing craft result still counts one item, without an error", function()
  local hidden = setmetatable({}, { __index = function() error("read a secret value") end })
  local saved = issecretvalue
  issecretvalue = function(v) return v == hidden end
  local before = stat("itemsCrafted")
  wow.fire("TRADE_SKILL_ITEM_CRAFTED_RESULT", hidden)
  wow.fire("TRADE_SKILL_ITEM_CRAFTED_RESULT", nil)
  issecretvalue = saved
  t.eq(stat("itemsCrafted"), before + 2, "one each")
end)

t.test("the roll pattern still works through the shared builder", function()
  RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
  ns.ResetRollPattern()
  wow.fire("CHAT_MSG_SYSTEM", "Prixzy rolls 77 (1-100)")
  t.eq(ns.char.stats.rolls["1-100"][77], 1, "counted")
end)

t.test("a character's details for a compared player or an unknown key are empty", function()
  t.eq(#ns.BreakdownRows("nope", "skillNames"), 0, "no rows")
end)

t.test("auto loot that empties the loot before the window opens still counts, once", function()
  local windows, catches = stat("lootWindows"), stat("fishingCatches")
  wow.fire("LOOT_CLOSED")
  fishing = true
  wow.fire("LOOT_READY", true) -- no LOOT_OPENED
  wow.fire("LOOT_READY", true)
  wow.fire("LOOT_CLOSED")
  wow.fire("LOOT_CLOSED")
  t.eq(stat("lootWindows"), windows + 1, "one loot")
  t.eq(stat("fishingCatches"), catches + 1, "one catch")
  wow.fire("LOOT_READY", false)
  wow.fire("LOOT_OPENED", false, false)
  wow.fire("LOOT_CLOSED")
  t.eq(stat("lootWindows"), windows + 2, "ready and opened are one loot")
  t.eq(stat("fishingCatches"), catches + 2, "and one catch")
  fishing = false
end)

t.test("gathering: one count per vein, herb or corpse, only after a gathering cast", function()
  local names = { [2575] = "Mining", [2366] = "Herb Gathering", [8613] = "Skinning", [9999] = "Mining" }
  C_Spell = C_Spell or {}
  local savedName = C_Spell.GetSpellName
  C_Spell.GetSpellName = function(id) return names[id] or (id == 3564 and "Mining") or (id == 8618 and "Skinning") end
  local source
  function GetNumLootItems() return 2 end
  function GetLootSourceInfo(slot) return slot == 2 and source or nil end
  local function cast(id) wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", id) end
  local function loot(guid)
    source = guid
    wow.fire("LOOT_READY", true)
    wow.fire("LOOT_OPENED", true, false)
    wow.fire("LOOT_CLOSED")
  end

  loot("GameObject-0-1-0-1-1731-0000000001")
  t.eq(stat("oreVeinsMined"), 0, "loot without a gathering cast")
  for _ = 1, 4 do -- four swings on one vein
    cast(3564)
    loot("GameObject-0-1-0-1-1731-000000000A")
  end
  t.eq(stat("oreVeinsMined"), 1, "one vein")
  cast(9999) -- a rank not listed, known by its name
  loot("GameObject-0-1-0-1-1731-000000000B")
  t.eq(stat("oreVeinsMined"), 2, "second vein")
  cast(2366)
  loot("GameObject-0-1-0-1-1617-000000000C")
  t.eq(stat("herbsPicked"), 1, "one herb")
  cast(8618)
  loot("Creature-0-1-0-1-1195-000000000D")
  cast(8618)
  loot("Creature-0-1-0-1-1195-000000000D")
  t.eq(stat("creaturesSkinned"), 1, "one corpse")
  cast(3564) -- mining a golem's corpse is not a vein
  loot("Creature-0-1-0-1-1195-000000000E")
  t.eq(stat("oreVeinsMined"), 2, "corpses aren't veins")
  cast(3564)
  wow.clock = wow.clock + 10
  loot("GameObject-0-1-0-1-1731-000000000F")
  t.eq(stat("oreVeinsMined"), 2, "a cast long ago counts nothing")
  cast(8618) -- the skinning loot had nothing to count: the next corpse looted isn't skinned
  wow.fire("LOOT_CLOSED")
  loot("Creature-0-1-0-1-1195-000000000G")
  t.eq(stat("creaturesSkinned"), 1, "a leftover cast counts nothing")

  source = "GameObject-0-1-0-1-1731-000000000H" -- the cast arrives after its loot opened
  wow.fire("LOOT_READY", true)
  cast(3564)
  wow.fire("LOOT_CLOSED")
  t.eq(stat("oreVeinsMined"), 3, "either order counts")
  loot("GameObject-0-1-0-1-2843-000000000I")
  t.eq(stat("oreVeinsMined"), 3, "and the cast is used up: the next chest isn't a vein")
  C_Spell.GetSpellName, GetNumLootItems, GetLootSourceInfo = savedName, nil, nil
end)

t.test("things opened: chests and items with loot, not gathering, fishing or corpses", function()
  C_Spell = C_Spell or {}
  local savedName = C_Spell.GetSpellName
  C_Spell.GetSpellName = function() end
  CountlessCharDB.gathered, ns.char.stats.containersOpened = nil, nil
  ns.char.stats.containersReopened = nil
  local sources = {}
  function GetNumLootItems() return #sources end
  function GetLootSourceInfo(slot) return sources[slot] end
  local function cast(id) wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", id) end
  local function loot(...)
    sources = { ... }
    wow.fire("LOOT_READY", true)
    wow.fire("LOOT_OPENED", true, false)
    wow.fire("LOOT_READY", true) -- as recorded in game for a chest
    sources = {}
    wow.fire("LOOT_CLOSED")
    wow.fire("LOOT_CLOSED")
  end
  local function opened(expected, again, what)
    t.eq(stat("containersOpened"), expected, what)
    t.eq(stat("containersReopened") or 0, again, what .. " (reopened)")
    wow.clock = wow.clock + 10
  end

  cast(3365)
  loot("GameObject-0-1-0-1-2843-00000000A1", "GameObject-0-1-0-1-2843-00000000A1")
  opened(1, 0, "a chest, several items")
  loot("GameObject-0-1-0-1-2843-00000000A1")
  opened(1, 1, "the same chest again")
  loot("GameObject-0-1-0-1-2843-00000000A2")
  opened(2, 1, "another chest")
  loot("Item-1-0-00000000B1")
  loot("Item-1-0-00000000B1")
  opened(3, 2, "a lockbox or clam opened again")
  loot("Creature-0-1-0-1-1195-00000000C1")
  loot()
  opened(3, 2, "a corpse, an empty loot")

  cast(3564)
  loot("GameObject-0-1-0-1-1731-00000000D1")
  opened(3, 2, "a vein")
  cast(3564)
  loot("GameObject-0-1-0-1-1731-00000000D1")
  opened(3, 2, "the same vein, next swing")
  sources = { "GameObject-0-1-0-1-1731-00000000D2" }
  wow.fire("LOOT_READY", true)
  cast(3564) -- after its loot opened
  wow.fire("LOOT_CLOSED")
  opened(3, 2, "a vein whose cast comes late")
  local ore, skinned = stat("oreVeinsMined"), stat("creaturesSkinned")
  sources = { "GameObject-0-1-0-1-1731-00000000D3" }
  wow.fire("LOOT_READY", true)
  sources = {} -- auto loot emptied it before the cast
  cast(3564)
  wow.fire("LOOT_CLOSED")
  opened(3, 2, "a vein already emptied when its cast comes")
  t.eq(stat("oreVeinsMined"), ore + 1, "it's a vein")
  sources = { "Creature-0-1-0-1-1195-00000000D4" }
  wow.fire("LOOT_READY", true)
  sources = {}
  cast(8618)
  wow.fire("LOOT_CLOSED")
  t.eq(stat("creaturesSkinned"), skinned + 1, "a corpse already emptied when its cast comes")
  opened(3, 2, "a skinned corpse")
  cast(13262)
  loot("Item-1-0-00000000B2")
  opened(3, 2, "a disenchanted item")

  fishing = true
  loot("GameObject-0-1-0-1-35591-00000000E1")
  fishing = false
  opened(3, 2, "a fishing bobber")
  issecretvalue = function(v) return v == SECRET end
  loot(SECRET)
  issecretvalue = nil
  opened(3, 2, "a hidden source")
  wow.fire("CHAT_MSG_OPENING", "Someone opens a chest.", "Someone")
  opened(3, 2, "the opening message isn't counted")

  for i = 1, 30 do
    cast(3564)
    loot("GameObject-0-1-0-1-1731-0000000F" .. i)
  end
  loot("GameObject-0-1-0-1-2843-00000000A1")
  opened(3, 3, "a chest is remembered after many veins")
  for i = 1, 20 do
    loot("GameObject-0-1-0-1-2843-000000AA" .. i)
  end
  loot("GameObject-0-1-0-1-2843-00000000A1")
  opened(24, 3, "forgotten after 20 other chests")
  C_Spell.GetSpellName, GetNumLootItems, GetLootSourceInfo = savedName, nil, nil
end)

t.test("chests left with loot: counted once, forgiven when emptied later", function()
  C_Spell = C_Spell or {}
  local savedName = C_Spell.GetSpellName
  C_Spell.GetSpellName = function() end
  CountlessCharDB.gathered, CountlessCharDB.chestsLeft, ns.char.stats.chestsLeft = nil, nil, nil
  local slots, source = {}, nil -- slots[n] = "item", "locked" or false (emptied)
  function GetNumLootItems() return #slots end
  function GetLootSourceInfo(slot) return slots[slot] and source or nil end
  function LootSlotHasItem(slot) return slots[slot] ~= false end
  function GetLootSlotInfo(slot) return 1, "Thing", 1, nil, 1, slots[slot] == "locked" end
  local function chest(n) return "GameObject-0-1-0-1-2843-00000000F" .. n end
  local function open(guid, ...)
    source, slots = guid, { ... }
    wow.fire("LOOT_READY", true)
    wow.fire("LOOT_OPENED", false, false)
    wow.fire("LOOT_READY", true)
  end
  local function take(slot)
    slots[slot] = false
    wow.fire("LOOT_SLOT_CLEARED", slot)
  end
  local function close()
    wow.fire("LOOT_CLOSED")
    wow.fire("LOOT_CLOSED")
    wow.clock = wow.clock + 10
  end
  local function left(expected, what) t.eq(stat("chestsLeft"), expected, what) end

  open(chest(1), "item", "item")
  take(1)
  take(2)
  close()
  left(0, "emptied")
  open(chest(2), "item", "item")
  take(1)
  close()
  left(1, "one item left, closed twice")
  open(chest(2), "item")
  close()
  left(1, "the same chest, still with loot")
  open(chest(3), "item")
  close()
  left(2, "another chest")
  open(chest(2), "item")
  take(1)
  close()
  left(1, "emptied later: forgiven")
  open(chest(2), "item")
  take(1)
  close()
  left(1, "only once")

  source, slots = chest(4), { "item", "item" } -- auto loot: no window
  wow.fire("LOOT_READY", true)
  take(1)
  take(2)
  close()
  left(1, "auto loot")
  open(chest(5), "item")
  wow.fire("LOOT_SLOT_CLEARED", 1) -- the game still says the slot holds something
  wow.fire("LOOT_READY", true)
  close()
  left(1, "a cleared slot is empty")
  wow.fire("LOOT_SLOT_CLEARED", 1) -- late, after its loot closed: not the next chest's slot
  CountlessCharDB.chestsLeft = {}
  open(chest(0), "item")
  close()
  left(2, "a late slot event")
  ns.char.stats.chestsLeft = 1
  CountlessCharDB.chestsLeft = { chest(2) }
  open(chest(6), "locked")
  close()
  left(1, "a slot being rolled for")

  wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 3564)
  open("GameObject-0-1-0-1-1731-00000000F7", "item")
  close()
  open("Creature-0-1-0-1-1195-00000000F8", "item")
  close()
  open("Item-1-0-00000000F9", "item")
  close()
  local savedFishing = fishing
  fishing = true
  open("GameObject-0-1-0-1-35591-00000000FA", "item")
  close()
  fishing = savedFishing
  left(1, "a vein, a corpse, a clam, a catch")

  local has = LootSlotHasItem
  LootSlotHasItem = function(slot) return slots[slot] or nil end -- nil for an empty slot
  CountlessCharDB.chestsLeft = { chest(7) }
  open(chest(7), false, "item")
  take(2)
  close()
  left(0, "nil means empty: forgiven")
  open(chest(7), false, "item")
  close()
  left(1, "nil means empty: the other slot is left")
  LootSlotHasItem = has

  issecretvalue = function(v) return v == SECRET end
  LootSlotHasItem = function() return SECRET end
  open(chest(1), "item")
  close()
  left(1, "a secret answer counts nothing")
  open(chest(3), "item")
  close()
  left(1, "and forgives nothing")
  LootSlotHasItem, issecretvalue = has, nil

  local info = GetLootSlotInfo
  GetLootSlotInfo = nil
  open(chest(8), "item")
  close()
  left(2, "no GetLootSlotInfo: still counted")
  GetLootSlotInfo = info
  LootSlotHasItem = nil
  open(chest(9), "item")
  close()
  left(2, "no LootSlotHasItem")
  LootSlotHasItem = has

  for n = 1, 25 do
    open("GameObject-0-1-0-1-2843-000000AA" .. n, "item")
    close()
  end
  t.eq(#CountlessCharDB.chestsLeft, 20, "the latest 20 are kept")
  ns.char.stats.chestsLeft = 0
  open("GameObject-0-1-0-1-2843-000000AA25", "item")
  take(1)
  close()
  left(0, "never below 0")

  C_Spell.GetSpellName, GetNumLootItems, GetLootSourceInfo = savedName, nil, nil
  LootSlotHasItem, GetLootSlotInfo = nil, nil
end)

t.test("unique chests and boxes: one per name, with how often each was opened", function()
  local sources = {}
  function GetNumLootItems() return #sources end
  function GetLootSourceInfo(slot) return sources[slot] end
  C_Item = C_Item or {}
  C_Spell = C_Spell or {}
  local savedID, savedName, savedSpell = C_Item.GetItemIDByGUID, C_Item.GetItemNameByID, C_Spell.GetSpellName
  local items = { ["Item-1-0-A"] = 5523, ["Item-1-0-B"] = 5523, ["Item-1-0-C"] = 7973 }
  local names = { [5523] = "Small Clam", [7973] = "Big Clam" }
  C_Item.GetItemIDByGUID = function(guid) return items[guid] end
  C_Item.GetItemNameByID = function(id) return names[id] end
  C_Spell.GetSpellName = function(id) return (id == 3365 or id == 6477 or id == 9999) and "Opening" or "Heal" end
  local function loot(guid)
    sources = { guid }
    wow.fire("LOOT_READY", true)
    sources = {}
    wow.fire("LOOT_CLOSED")
    wow.clock = wow.clock + 20
  end
  local function sent(target, id) wow.fire("UNIT_SPELLCAST_SENT", "player", target, "Cast-1", id) end
  ns.char.openedKinds = nil
  local function kinds() return ns.GetStat(nil, "containerKinds") end
  local function count() return ns.CountKeys(kinds()) end
  t.eq(kinds(), nil, "nothing yet")
  sent("Battered Chest", 3365)
  loot("GameObject-0-1-0-1-2843-000000K1")
  loot("GameObject-0-1-0-1-2843-000000K2")
  t.eq(kinds()["Battered Chest"], 2, "the name is kept for the next of its type")
  sent("Friend", 2050)
  loot("GameObject-0-1-0-1-106319-000000K3")
  t.eq(kinds()["Unnamed chest #106319"], 1, "another spell's target isn't a name")
  sent("Battered Chest", 9999)
  loot("GameObject-0-1-0-1-111-000000K4")
  t.eq(kinds()["Battered Chest"], 3, "two types with one name are one; another rank goes by name")
  t.eq(count(), 2, "names")
  sent("Old", 3365)
  wow.clock = wow.clock + 20
  loot("GameObject-0-1-0-1-222-000000K5")
  t.eq(kinds()["Unnamed chest #222"], 1, "a cast long ago")
  loot("Item-1-0-A")
  loot("Item-1-0-B")
  loot("Item-1-0-C")
  t.eq(kinds()["Small Clam"], 2, "clams of one name")
  t.eq(kinds()["Big Clam"], 1, "another clam")
  loot("Item-1-0-D")
  t.eq(count(), 5, "an item the game gives no ID for")
  CountlessDB.chars.other = { stats = {}, openedKinds = { i5523 = { count = 3 }, i9 = { count = 1 } } }
  t.eq(kinds()["Small Clam"], 5, "all characters: added up")
  t.eq(kinds()["Item 9"], 1, "an item with no name")
  t.eq(ns.CountKeys(ns.GetStat("other", "containerKinds")), 2, "one character")
  CountlessDB.chars.other = nil
  local function fresh() ns.char.openedKinds = nil end
  fresh() -- the window stays open long after the cast
  sent("Slow Chest", 3365)
  sources = { "GameObject-0-1-0-1-333-000000K6" }
  wow.fire("LOOT_READY", true)
  wow.clock = wow.clock + 60
  wow.fire("LOOT_CLOSED")
  t.eq(kinds()["Slow Chest"], 1, "named when its loot opened")
  wow.clock = wow.clock + 20
  for _, target in ipairs({ "", false }) do
    fresh()
    sent("A Door", 3365)
    sent(target or nil, 3365)
    loot("GameObject-0-1-0-1-444-000000K7")
    t.eq(kinds()["A Door"], nil, "an Opening cast with no target clears the earlier one")
  end
  fresh()
  ns.char.openedKinds = { o555 = { count = 1 }, o666 = { count = 1, name = "Kiste" } }
  CountlessDB.chars.other = { stats = {}, openedKinds = { o555 = { count = 2, name = "Crate" },
    o666 = { count = 1, name = "Chest" } } }
  t.eq(kinds()["Crate"], 3, "one character's name serves all")
  t.eq(ns.GetStat("other", "containerKinds")["Kiste"], 1, "this character's language wins, in every view")
  t.eq(kinds()["Kiste"], 2, "one type, two languages: listed once")
  t.eq(count(), 2, "names")
  CountlessDB.chars.other = nil
  fresh() -- the ID only comes at the second event
  sources = { "Item-1-0-LATE" }
  wow.fire("LOOT_READY", true)
  items["Item-1-0-LATE"] = 7973
  wow.fire("LOOT_OPENED", true, false)
  wow.fire("LOOT_CLOSED")
  t.eq(kinds()["Big Clam"], 1, "asked again")
  C_Item.GetItemNameByID, C_Spell.GetSpellName = savedName, savedSpell
  C_Item.GetItemIDByGUID, GetNumLootItems, GetLootSourceInfo = savedID, nil, nil
end)

t.done()
