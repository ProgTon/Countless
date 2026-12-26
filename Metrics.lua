-- What Countless counts: the list of metrics, and the functions that change and read them.
-- No events here (Tracker.lua counts) and no UI.
--
-- Each metric has:
--   id       key in a character's stats table (and game table, see below)
--   category, section, label   where and how the window shows it
--   kind     "sum"   a number; all characters: added up
--            "max"   a record; all characters: the highest, and whose it is
--            "keyed" { [name] = count }; all characters: merged, counts added up
--            "average" worked out (compute), never added up: all characters' rolls are merged first
--   format   "number", "money" (copper), "time" (seconds), "decimal" or "distance" (yards)
--   game     the game's own statistic for it (an ID for GetStatistic), read by GameStats.lua
--            into the character's game table. Where the game has a value, the window shows
--            it: a lifetime number, from before Countless was installed.
--   gameOnly true if Countless can't count it itself (kills: the combat log is closed). Only the
--            game's value is read, never one an older version saved in the stats table.
--   gameSource  where the game's value comes from, for the tooltip, if not the statistics
--            (Time logged in: /played, read by Tracker.lua).
--   compute  function(rolls, charKey) for metrics worked out from saved data when shown (the
--            /roll results, Rolls.lua; time per level, Timers.lua; last deaths, Deaths.lua): gets one
--            character's rolls, or all characters' merged, and the character's key (nil: all characters). Returns the
--            value (nil: none yet). Never stored.
--   details  function(rolls, charKey) for metrics whose row opens to its own rows (numbers,
--            ranges, levels, deaths) instead of one row per character: returns { { label, value, tooltip } }.
--   noZero   true if no value shows "--", not 0 (an average of nothing).
--   note     extra tooltip line (a caveat the player should know).
--   nameFormat  how a "keyed" name is shown, if not as saved (string.format, e.g. "Level %s", or a function).
--   language "english" if it only works in an English game client (it matches English names);
--            "names" if it stores names in the client's language (zones). The window's tooltip
--            says so. Metrics without it work the same in every language.
local _, ns = ...

local function M(id, category, section, label, kind, format, game)
  return { id = id, category = category, section = section, label = label, kind = kind, format = format, game = game }
end

-- Only from the game's statistics.
local function G(id, category, section, label, kind, format, game)
  local metric = M(id, category, section, label, kind, format, game)
  metric.gameOnly = true
  return metric
end

-- Game statistic IDs: the ones that had a value on Forever (docs/game-statistics.md).
ns.METRICS = {
  M("logins", "Character", "Sessions", "Logins", "sum"),
  M("reloads", "Character", "Sessions", "UI reloads", "sum"),
  M("loadingScreens", "Character", "Sessions", "Loading screens", "sum"),
  M("levelUps", "Character", "Experience", "Level-ups", "sum"),
  M("xp", "Character", "Experience", "Experience gained", "sum"),
  M("gearChanges", "Character", "Gear", "Gear slots changed", "sum"),
  M("durabilityLost", "Character", "Gear", "Durability points lost", "sum"),
  M("itemsBroken", "Character", "Gear", "Items broken", "sum"),
  -- Messages.lua: reputation messages, in the client's language.
  M("repGained", "Character", "Reputation", "Reputation gained", "sum"),
  M("repLost", "Character", "Reputation", "Reputation lost", "sum"),
  M("barberVisits", "Character", "Other", "Barber shop visits", "sum"),
  G("timesCamped", "Character", "Other", "Times camped", "sum", nil, 64222),
  M("screenshots", "Character", "Other", "Screenshots taken", "sum"),

  -- Messages.lua: skill messages, in the client's language.
  M("skillUps", "Skills", "Skills", "Skill-ups", "sum"),
  M("spellsLearned", "Skills", "Skills", "Spells learned", "sum"),
  M("itemsCrafted", "Skills", "Professions", "Items crafted", "sum"),
  M("fishingCatches", "Skills", "Professions", "Fishing catches", "sum"),
  M("oreVeinsMined", "Skills", "Professions", "Ore veins mined", "sum"),
  M("herbsPicked", "Skills", "Professions", "Herbs picked", "sum"),
  M("creaturesSkinned", "Skills", "Professions", "Creatures skinned", "sum"),

  M("moneyEarned", "Wealth", "Gold", "Gold earned", "sum", "money"),
  M("moneySpent", "Wealth", "Gold", "Gold spent", "sum", "money"),
  M("mostMoney", "Wealth", "Gold", "Most gold owned", "max", "money", 334),
  G("goldAcquired", "Wealth", "Income", "Total gold acquired", "sum", "money", 328),
  G("goldLooted", "Wealth", "Income", "Gold looted", "sum", "money", 333),
  G("goldFromQuests", "Wealth", "Income", "Gold from quest rewards", "sum", "money", 326),
  G("goldFromVendors", "Wealth", "Income", "Gold from vendors", "sum", "money", 921),
  M("goldFromAuctions", "Wealth", "Income", "Gold from auction sales", "sum", "money"),
  M("goldFromMail", "Wealth", "Income", "Gold from mail", "sum", "money"),
  G("goldOnTravel", "Wealth", "Spending", "Gold spent on travel", "sum", "money", 1146),
  G("goldOnPostage", "Wealth", "Spending", "Gold spent on postage", "sum", "money", 1148),
  M("goldOnRepairs", "Wealth", "Spending", "Gold spent on repairs", "sum", "money"),
  M("goldAtVendors", "Wealth", "Spending", "Gold spent at vendors", "sum", "money"),
  M("goldOnTraining", "Wealth", "Spending", "Gold spent on training", "sum", "money"),
  M("goldAtAuction", "Wealth", "Spending", "Gold spent at the auction house", "sum", "money"),
  G("auctionPurchases", "Wealth", "Auction house", "Auction purchases", "sum", nil, 330),
  G("biggestBid", "Wealth", "Auction house", "Most expensive bid", "max", "money", 331),
  M("goldTradedAway", "Wealth", "Trades and mail", "Gold given in trades", "sum", "money"),
  M("goldFromTrades", "Wealth", "Trades and mail", "Gold received in trades", "sum", "money"),
  M("goldMailed", "Wealth", "Trades and mail", "Gold mailed", "sum", "money"),

  M("itemsLooted", "Loot", "Items", "Items looted", "sum"),
  M("lootQuality", "Loot", "Items", "Items looted by quality", "keyed"),
  M("itemsDestroyed", "Loot", "Items", "Items destroyed", "sum"),
  M("lootWindows", "Loot", "Loot", "Loot windows opened", "sum"),
  M("containersOpened", "Loot", "Loot", "Chests and boxes opened", "sum"),
  M("containersReopened", "Loot", "Loot", "Chests and boxes reopened", "sum"),
  -- Worked out when shown (compute), from the kinds each character has opened (Tracker.lua).
  M("containerKinds", "Loot", "Loot", "Unique chests and boxes opened", "keyed"),
  M("chestsLeft", "Loot", "Loot", "Chests left with loot", "sum"),
  M("currencyRewards", "Loot", "Loot", "Currency rewards", "sum"),
  M("rollsNeed", "Loot", "Group loot", "Need rolls", "sum"),
  M("rollsGreed", "Loot", "Group loot", "Greed rolls", "sum"),
  M("rollsDisenchant", "Loot", "Group loot", "Disenchant rolls", "sum"),
  M("rollsPass", "Loot", "Group loot", "Passed on loot", "sum"),

  M("rolls1to100", "Rolls", "Rolls (1-100)", "Rolls", "sum"), -- not "rolls": that's the saved table
  M("rollAverage", "Rolls", "Rolls (1-100)", "Average roll", "average", "decimal"),
  M("rolled1", "Rolls", "Rolls (1-100)", "1s rolled", "sum"),
  M("rolled100", "Rolls", "Rolls (1-100)", "100s rolled", "sum"),
  M("rolled77", "Rolls", "Rolls (1-100)", "77s rolled", "sum"),
  M("rollResults", "Rolls", "Rolls (1-100)", "Different numbers rolled", "sum"),
  M("rollRanges", "Rolls", "Other ranges", "Other ranges used", "sum"),
  -- Group loot, from the game's loot history (LootRolls.lua); worked out when shown (compute).
  M("lootRollNeed", "Rolls", "Loot rolls", "Need rolls", "sum"),
  M("lootRollNeedWon", "Rolls", "Loot rolls", "Need rolls won", "sum"),
  M("lootRollGreed", "Rolls", "Loot rolls", "Greed rolls", "sum"),
  M("lootRollGreedWon", "Rolls", "Loot rolls", "Greed rolls won", "sum"),
  M("lootRoll1", "Rolls", "Loot rolls", "Loot rolls of 1", "sum"),
  M("lootRoll100", "Rolls", "Loot rolls", "Loot rolls of 100", "sum"),
  M("lootRollAverage", "Rolls", "Loot rolls", "Average loot roll", "average", "decimal"),
  M("rollsAll", "Rolls", "All rolls", "All rolls", "sum"),

  M("zoneChanges", "Travel", "Zones", "Zone changes", "sum"),
  M("zones", "Travel", "Zones", "Zones visited", "keyed"),
  M("subzones", "Travel", "Zones", "Places visited", "keyed"),
  G("flights", "Travel", "Getting around", "Flight paths taken", "sum", nil, 349),
  M("hearthstones", "Travel", "Getting around", "Times hearthed", "sum", nil, 353),
  M("hearthBinds", "Travel", "Getting around", "Hearthstone bound", "sum"),
  G("magePortals", "Travel", "Getting around", "Mage portals taken", "sum", nil, 350),
  M("mountsSummoned", "Travel", "Getting around", "Mounts summoned", "sum"),
  -- Movement.lua. The total, steps and time standing are worked out when shown (compute).
  M("distance", "Travel", "Distance", "Distance travelled", "sum", "distance"),
  M("distanceOnFoot", "Travel", "Distance", "Distance on foot", "sum", "distance"),
  M("distanceMounted", "Travel", "Distance", "Distance mounted", "sum", "distance"),
  M("distanceSwimming", "Travel", "Distance", "Distance swimming", "sum", "distance"),
  M("distanceInVehicles", "Travel", "Distance", "Distance in vehicles", "sum", "distance"),
  M("distanceFlown", "Travel", "Distance", "Distance on flight paths", "sum", "distance"),
  M("steps", "Travel", "Distance", "Steps (estimated)", "sum"),
  M("jumps", "Travel", "Movement", "Jumps", "sum"),
  M("circlesRun", "Travel", "Movement", "Circles run", "sum"),
  M("circlesInARow", "Travel", "Movement", "Most circles in a row", "max"),

  M("fights", "Combat", "Fights", "Fights", "sum"),
  M("combatTime", "Combat", "Fights", "Time in combat", "sum", "time"),
  M("longestFight", "Combat", "Fights", "Longest fight", "max", "time"),
  M("lossOfControl", "Combat", "Fights", "Times crowd-controlled", "sum"),
  M("spellsCast", "Combat", "Fights", "Spells cast", "sum"),
  M("targetsSelected", "Combat", "Fights", "Targets selected", "sum"),
  -- From the game's damage meter (Damage.lua).
  M("damageDone", "Combat", "Damage and healing", "Damage done", "sum"),
  M("mostDamageFight", "Combat", "Damage and healing", "Most damage in one fight", "max"),
  M("overkill", "Combat", "Damage and healing", "Overkill damage", "sum"),
  M("spellDamage", "Combat", "Damage and healing", "Damage by spell", "keyed"),
  M("healingDone", "Combat", "Damage and healing", "Healing done", "sum"),
  M("absorbs", "Combat", "Damage and healing", "Damage absorbed", "sum"),
  M("damageTaken", "Combat", "Damage and healing", "Damage taken", "sum"),
  M("avoidableDamage", "Combat", "Damage and healing", "Avoidable damage taken", "sum"),
  M("interrupts", "Combat", "Damage and healing", "Spells interrupted", "sum"),
  M("dispels", "Combat", "Damage and healing", "Dispels", "sum"),
  G("kills", "Combat", "Kills", "Total kills", "sum", nil, 1197),
  G("xpKills", "Combat", "Kills", "Kills that gave experience or honor", "sum", nil, 1198),
  G("creatureKills", "Combat", "Kills", "Creatures killed", "sum", nil, 107),
  G("critterKills", "Combat", "Kills", "Critters killed", "sum", nil, 108),
  G("creatureTypes", "Combat", "Kills", "Creature types killed", "max", nil, 1337),
  G("killingBlows", "Combat", "Kills", "Killing blows", "sum", nil, 1487),
  G("worldKillingBlows", "Combat", "Kills", "Killing blows in the world", "sum", nil, 1488),
  -- From GetPVPLifetimeStats (GameStats.lua), not GetStatistic.
  G("honorKills", "Combat", "PvP", "Honorable kills", "sum"),
  M("duels", "Combat", "PvP", "Duels", "sum"),
  M("duelsWon", "Combat", "PvP", "Duels won", "sum"),

  M("deaths", "Deaths", "Deaths", "Deaths", "sum", nil, 60),
  M("instanceDeaths", "Deaths", "Deaths", "Deaths in instances", "sum"),
  M("deathZones", "Deaths", "Deaths", "Zones died in", "keyed"),
  -- Deaths.lua. "Last deaths" is worked out from the saved log when shown (compute, details).
  M("deathLevels", "Deaths", "Deaths", "Levels died at", "keyed"),
  M("deathSubzones", "Deaths", "Deaths", "Places died in", "keyed"),
  M("deathLog", "Deaths", "Deaths", "Last deaths", "sum"),
  M("spiritReleases", "Deaths", "Coming back", "Spirit releases", "sum"),
  M("resurrectOffers", "Deaths", "Coming back", "Resurrections offered", "sum"),

  M("questsAccepted", "Quests", "Quests", "Quests accepted", "sum"),
  M("questsCompleted", "Quests", "Quests", "Quests completed", "sum", nil, 98),
  M("questsAbandoned", "Quests", "Quests", "Quests abandoned", "sum", nil, 94),

  M("instancesEntered", "Dungeons and raids", "Instances", "Instances entered", "sum"),
  M("instances", "Dungeons and raids", "Instances", "Instances", "keyed"),
  -- Going back into the instance after dying in it and releasing outside (Tracker.lua).
  M("corpseRuns", "Dungeons and raids", "Instances", "Corpse runs back in", "sum"),
  G("dungeonsEntered", "Dungeons and raids", "Instances", "5-player dungeons entered", "sum", nil, 932),
  M("dungeonFinderGroups", "Dungeons and raids", "Instances", "Dungeon finder groups", "sum"),
  M("dungeonFinderDone", "Dungeons and raids", "Instances", "Dungeon finder dungeons completed", "sum"),
  M("readyChecks", "Dungeons and raids", "Instances", "Ready checks", "sum"),
  M("bossFights", "Dungeons and raids", "Bosses", "Boss fights", "sum"),
  M("bossWins", "Dungeons and raids", "Bosses", "Boss fights won", "sum"),
  M("bossWipes", "Dungeons and raids", "Bosses", "Boss fights lost", "sum"),
  -- Every "<Boss> kills (<Instance>)" statistic, collected by name (GameStats.lua).
  G("bossKills", "Dungeons and raids", "Bosses", "Different bosses killed", "keyed"),

  G("food", "Consumables", "Consumables", "Food eaten", "sum", nil, 347),
  G("drinks", "Consumables", "Consumables", "Beverages consumed", "sum", nil, 346),
  G("healthPotions", "Consumables", "Consumables", "Health potions consumed", "sum", nil, 345),
  G("manaPotions", "Consumables", "Consumables", "Mana potions consumed", "sum", nil, 922),
  G("elixirs", "Consumables", "Consumables", "Elixirs consumed", "sum", nil, 923),

  M("groupsJoined", "Social", "Groups", "Groups joined", "sum"),
  M("partyInvites", "Social", "Groups", "Group invites received", "sum"),
  M("emotesUsed", "Social", "Chat", "Emotes used", "sum"),
  M("emotes", "Social", "Chat", "Different emotes used", "keyed"),
  M("saysSent", "Social", "Chat", "Messages said", "sum"),
  M("yellsSent", "Social", "Chat", "Messages yelled", "sum"),
  M("whispersReceived", "Social", "Chat", "Whispers received", "sum"),
  M("whispersSent", "Social", "Chat", "Whispers sent", "sum"),
  M("guildMessagesSent", "Social", "Chat", "Guild messages sent", "sum"),
  M("mailsSent", "Social", "Mail", "Mails sent", "sum"),
  M("mailRecipients", "Social", "Mail", "Mails sent to", "keyed"),
  M("codMails", "Social", "Mail", "Cash on delivery mails sent", "sum"),
  M("mailItems", "Social", "Mail", "Items mailed", "sum"),
  M("trades", "Social", "Trading", "Trade windows opened", "sum"),
  M("tradesCompleted", "Social", "Trading", "Trades completed", "sum"),
  M("tradesCancelled", "Social", "Trading", "Trades cancelled", "sum"),

  M("sessionTime", "Time", "Sessions", "Time logged in", "sum", "time"),
  M("longestSession", "Time", "Sessions", "Longest session", "max", "time"),
  -- Seconds per day / hour / weekday (local time): the count is how many, the tooltip the most.
  M("playDays", "Time", "When you play", "Days played", "keyed", "time"),
  M("playHours", "Time", "When you play", "Hours of the day played", "keyed", "time"),
  M("playWeekdays", "Time", "When you play", "Weekdays played", "keyed", "time"),

  -- Timers (Timers.lua): running states added up in seconds, never polled.
  M("timePerLevel", "Time", "Time per level", "Time per level", "sum", "time"), -- from stats.levelTimes
  M("timeMounted", "Time", "Moving", "Time mounted", "sum", "time"),
  M("timeOnFoot", "Time", "Moving", "Time on foot", "sum", "time"),
  M("timeRiding", "Time", "Moving", "Time riding", "sum", "time"),
  M("timeSwimming", "Time", "Moving", "Time swimming", "sum", "time"),
  M("timeStanding", "Time", "Moving", "Time standing still", "sum", "time"),
  M("timeOnFlights", "Time", "Moving", "Time on flight paths", "sum", "time"),
  M("timeDead", "Time", "Other", "Time dead", "sum", "time"),
  M("timeAFK", "Time", "Other", "Time AFK", "sum", "time"),
  M("timeResting", "Time", "Other", "Time resting", "sum", "time"),
  M("timeInInstances", "Time", "Other", "Time in instances", "sum", "time"),
}

ns.METRIC_BY_ID = {}
for _, m in ipairs(ns.METRICS) do
  m.format = m.format or "number"
  ns.METRIC_BY_ID[m.id] = m
end
ns.METRIC_BY_ID.sessionTime.gameSource = "/played"
ns.METRIC_BY_ID.timesCamped.note = "How often you gathered around a campfire."
-- Where gold goes (Money.lua): one cause per change of money, so these never add up to more than
-- Gold earned and Gold spent.
ns.METRIC_BY_ID.goldOnRepairs.note = "Repair all, and one item at a time at a vendor. Repairs paid by a guild "
  .. "aren't counted."
ns.METRIC_BY_ID.goldAtVendors.note = "Anything else you pay while a vendor's window is open."
ns.METRIC_BY_ID.goldOnTraining.note = "Paid while a trainer's window is open."
ns.METRIC_BY_ID.goldAtAuction.note = "Bids, buyouts and deposits."
ns.METRIC_BY_ID.goldFromAuctions.note = "Money taken from a sale's mail; the mail's invoice must be readable."
ns.METRIC_BY_ID.goldFromMail.note = "Money taken from other mail, such as gold sent by a player or a refund."
ns.METRIC_BY_ID.goldTradedAway.note = "Counted for completed trades only, from the amounts in the trade window."
ns.METRIC_BY_ID.goldFromTrades.note = "Counted for completed trades only, from the amounts in the trade window."
ns.METRIC_BY_ID.honorKills.gameSource = "the game's PvP stats"
ns.METRIC_BY_ID.timePerLevel.note = "The average of the levels you finished; until then, the level you're on. "
  .. "Levels before Countless was installed are missing, except the level you were on when you first logged in."
ns.METRIC_BY_ID.timeDead.note = "Dead or a ghost."
ns.METRIC_BY_ID.timeAFK.note = "Not counted where the game hides your AFK flag."
ns.METRIC_BY_ID.timeResting.note = "In an inn or a city, where you rest."
ns.METRIC_BY_ID.timeMounted.note = "On a mount, not counting flight paths."
-- Damage and healing: the game's damage meter, the player's own entry.
for _, id in ipairs({ "damageDone", "mostDamageFight", "overkill", "spellDamage", "healingDone", "absorbs",
  "damageTaken", "avoidableDamage", "interrupts", "dispels" }) do
  ns.METRIC_BY_ID[id].note = "From the game's damage meter. Pets may or may not be included."
end
ns.METRIC_BY_ID.mostDamageFight.note = "From the game's damage meter: the biggest total in one of its fights."
ns.METRIC_BY_ID.spellDamage.note = "The 100 spells with the most damage; spell names show in your client's language."
ns.METRIC_BY_ID.spellDamage.nameFormat = function(key)
  return ns.SpellName(key)
end
ns.METRIC_BY_ID.spellDamage.details = function(_, charKey)
  return ns.SpellDamageRows(charKey)
end
-- Movement (Movement.lua): distance by the way of travelling, time moving and standing.
ns.METRIC_BY_ID.distance.compute = function(_, charKey)
  return ns.TotalDistance(charKey)
end
ns.METRIC_BY_ID.steps.compute = function(_, charKey)
  return ns.EstimatedSteps(charKey)
end
ns.METRIC_BY_ID.timeStanding.compute = function(_, charKey)
  return ns.StandingTime(charKey)
end
for _, id in ipairs({ "distanceOnFoot", "distanceMounted", "distanceSwimming", "distanceInVehicles",
  "distanceFlown" }) do
  ns.METRIC_BY_ID[id].note = "Worked out from where you were a few times a second while moving. "
    .. "Not counted where the game hides your position (dungeons), and teleports are left out."
end
ns.METRIC_BY_ID.distance.note = "All the ways added up."
ns.METRIC_BY_ID.distanceMounted.note = "Moving on a mount, not counting flight paths."
ns.METRIC_BY_ID.distanceInVehicles.note = "In a vehicle, as the game counts it."
ns.METRIC_BY_ID.distanceFlown.note = "Flight paths, from where you were once a second. Boats and zeppelins "
  .. "aren't counted."
ns.METRIC_BY_ID.steps.note = "An estimate: one step for every 2.4 yards on foot, about what a running "
  .. "character covers. The game has no step counter."
ns.METRIC_BY_ID.timeOnFoot.note = "Time spent moving on foot, from starting to stopping."
ns.METRIC_BY_ID.timeRiding.note = "Time spent moving on a mount, not counting flight paths."
ns.METRIC_BY_ID.timeSwimming.note = "Time spent moving while swimming."
ns.METRIC_BY_ID.timeStanding.note = "Time logged in, minus the time moving and on flight paths, from when Countless "
  .. "started counting movement. Time in vehicles and on boats, zeppelins and the tram counts as standing still."

-- Loot, skills, reputation and duels (Messages.lua).
ns.METRIC_BY_ID.itemsLooted.note = "Your own loot messages: stacks count as the number of items. "
  .. "Quest rewards and crafted items aren't looted."
ns.METRIC_BY_ID.lootQuality.nameFormat = function(key)
  return ns.QualityName(key)
end
ns.METRIC_BY_ID.fishingCatches.note = "Each time you looted a catch."
ns.METRIC_BY_ID.containersOpened.note = "Each chest, lockbox, clam or quest object once, even if you take nothing. "
  .. "Ore, herbs and fishing don't count."
ns.METRIC_BY_ID.containersReopened.note = "Each time you open a chest, lockbox, clam or quest object again."
ns.METRIC_BY_ID.containerKinds.note = "Different names, however often you opened them. A chest the game gave no "
  .. "name for is told apart by its type number."
-- An item's name in the client's language, or nil while the game doesn't know it.
function ns.ItemName(itemID)
  if not (C_Item and C_Item.GetItemNameByID) then
    return nil
  end
  local ok, name = pcall(C_Item.GetItemNameByID, itemID)
  return ok and ns.IsReadable(name) and name or nil
end

-- The one name a kind goes by, or nil: an item's from the game, else the one this character saved
-- (likeliest in the client's language), else any character's (the first in order, to stay the same).
local function KindName(kind)
  if kind:sub(1, 1) == "i" then
    local name = ns.ItemName(tonumber(kind:sub(2)))
    if name then
      return name
    end
  end
  local own = ns.char and ns.char.openedKinds and ns.char.openedKinds[kind]
  if own and own.name then
    return own.name
  end
  local first
  for _, char in pairs(CountlessDB.chars) do
    local entry = char.openedKinds and char.openedKinds[kind]
    if entry and entry.name and (not first or entry.name < first) then
      first = entry.name
    end
  end
  return first
end

-- { [name] = times opened }: kinds that share a name are one, also across characters.
ns.METRIC_BY_ID.containerKinds.language = "names" -- chest names, saved in the client's language
ns.METRIC_BY_ID.containerKinds.compute = function(_, charKey)
  local names = {}
  for _, char in pairs(charKey and { ns.LookupChar(charKey) } or CountlessDB.chars) do
    for kind, entry in pairs(char.openedKinds or {}) do
      local name = KindName(kind) or (kind:sub(1, 1) == "i" and "Item " or "Unnamed chest #") .. kind:sub(2)
      names[name] = (names[name] or 0) + entry.count
    end
  end
  return next(names) and names or nil
end
ns.METRIC_BY_ID.chestsLeft.note = "Chests and quest objects you closed with something still in them. "
  .. "Come back and empty one, and it no longer counts. A full bag counts too."
ns.METRIC_BY_ID.oreVeinsMined.note = "Each vein once, however many times you mine it."
ns.METRIC_BY_ID.herbsPicked.note = "Each herb once."
ns.METRIC_BY_ID.creaturesSkinned.note = "Each corpse once."
ns.METRIC_BY_ID.skillUps.language = "names" -- skill names in the client's language
ns.METRIC_BY_ID.skillUps.note = "Professions and weapon skills. A few may be missed: the game hides some "
  .. "messages in combat."
ns.METRIC_BY_ID.skillUps.details = function(_, charKey)
  return ns.BreakdownRows(charKey, "skillNames")
end
ns.METRIC_BY_ID.itemsCrafted.note = "Items made with a profession, by the number you get."
ns.METRIC_BY_ID.repGained.language = "names" -- faction names in the client's language
ns.METRIC_BY_ID.repGained.note = "From the game's reputation messages; open the row for each faction."
ns.METRIC_BY_ID.repGained.details = function(_, charKey)
  return ns.BreakdownRows(charKey, "repGainedBy")
end
ns.METRIC_BY_ID.repLost.language = "names"
ns.METRIC_BY_ID.repLost.details = function(_, charKey)
  return ns.BreakdownRows(charKey, "repLostBy")
end
ns.METRIC_BY_ID.duels.note = "Only duels you were in."
-- Mail and durability (Mail.lua, Durability.lua).
ns.METRIC_BY_ID.mailRecipients.nameFormat = function(key)
  return ns.MailRecipientName(key)
end
ns.METRIC_BY_ID.mailRecipients.note = "Who you mailed, from this character: at most 200 different pairs. Names stay "
  .. "in your own SavedVariables."
ns.METRIC_BY_ID.lootWindows.note = "Every time you open something to loot: corpses, chests, veins, herbs, "
  .. "fishing. Opening the same one again counts again."
ns.METRIC_BY_ID.mailsSent.note = "Counted when the game confirms the mail or the postage leaves your purse."
ns.METRIC_BY_ID.goldMailed.note = "Gold attached to mails. Cash on delivery isn't gold you sent; postage is in the "
  .. "game's own gold statistic."
ns.METRIC_BY_ID.durabilityLost.note = "Points your equipped items lost, from deaths and from fighting. Repairs and "
  .. "changing gear don't count."
ns.METRIC_BY_ID.itemsBroken.note = "Each time an equipped item reached 0 durability."
-- Activity counters (Activity.lua, Tracker.lua).
ns.METRIC_BY_ID.emotes.nameFormat = function(key)
  return ns.EmoteName(key)
end
ns.METRIC_BY_ID.emotesUsed.note = "Every emote you used: typed, from the menu or from a button."
ns.METRIC_BY_ID.emotes.note = "With how often you used each. At most 300 different ones."
ns.METRIC_BY_ID.saysSent.note = "Only counted, never read. Not counted where the game hides who said it."
ns.METRIC_BY_ID.yellsSent.note = ns.METRIC_BY_ID.saysSent.note
ns.METRIC_BY_ID.spellsCast.note = "Every spell that went off, including instant and automatic ones."
ns.METRIC_BY_ID.targetsSelected.note = "Each time you picked a new target."
ns.METRIC_BY_ID.subzones.language = "names" -- place names in the client's language
ns.METRIC_BY_ID.subzones.note = "Each time you entered a place: the area name in the zone, such as a town or a "
  .. "valley. Places you fly over count too. At most 1,500 different places."
ns.METRIC_BY_ID.zones.note = "Zones you fly over count too."
ns.METRIC_BY_ID.zoneChanges.note = ns.METRIC_BY_ID.zones.note
ns.METRIC_BY_ID.hearthstones.note = "The game's own number, with Countless's count from when it started."
ns.METRIC_BY_ID.questsAbandoned.note = "The game's own number, with Countless's count from when it started."
ns.METRIC_BY_ID.deathZones.language = "names" -- zone names in the client's language
ns.METRIC_BY_ID.deathSubzones.language = "names"
ns.METRIC_BY_ID.deathLevels.nameFormat = "Level %s"
ns.METRIC_BY_ID.bossKills.language = "english" -- "<Boss> kills (<Instance>)" statistic names
ns.METRIC_BY_ID.zones.language = "names"
ns.METRIC_BY_ID.instances.language = "names"

-- /roll metrics, worked out from the saved results (Rolls.lua) when shown.
local function Lucky(rolls)
  return rolls and rolls[ns.ROLLS.LUCKY]
end
local function LuckyCount(number)
  return function(rolls)
    local range = Lucky(rolls)
    return range and (range[number] or 0)
  end
end
local ROLL_COMPUTE = {
  rolls1to100 = function(rolls)
    local range = Lucky(rolls)
    return range and range.n
  end,
  rollAverage = function(rolls)
    local range = Lucky(rolls)
    if range and range.n > 0 then
      return ns.RangeSummary(ns.ROLLS.LUCKY, range).sum / range.n
    end
  end,
  rolled1 = LuckyCount(1),
  rolled100 = LuckyCount(100),
  rolled77 = LuckyCount(77),
  rollResults = function(rolls)
    local range = Lucky(rolls)
    if not range then
      return nil
    end
    local n = 0
    for number = 1, 100 do
      if range[number] then
        n = n + 1
      end
    end
    return n
  end,
  rollRanges = function(rolls)
    return rolls and #ns.OtherRanges(rolls)
  end,
  -- /roll and loot rolls together (the second argument is the character key, as for every compute).
  rollsAll = function(rolls, charKey)
    local loot = ns.LootRollTotals(ns.GetLootRolls(charKey))
    if not rolls and loot == 0 then
      return nil
    end
    local n = loot
    for _, range in pairs(rolls or {}) do
      n = n + range.n
    end
    return n
  end,
}
for id, compute in pairs(ROLL_COMPUTE) do
  ns.METRIC_BY_ID[id].compute = compute
end
ns.METRIC_BY_ID.rollAverage.noZero = true
ns.METRIC_BY_ID.rollsAll.note = "Your /roll results and the loot rolls (need, greed and transmog) added up."

-- Loot rolls (LootRolls.lua): what you rolled on group loot, from the game's loot history, once a
-- drop is finished. Passes are never counted here (they're under Loot).
local function LootCompute(read)
  return function(_, charKey)
    local rolls = ns.GetLootRolls(charKey)
    local value = read(rolls)
    return value
  end
end
local LOOT_COMPUTE = {
  lootRollNeed = LootCompute(function(rolls)
    local rolled = ns.LootRollTotals(rolls, "need")
    return rolled > 0 and rolled or nil
  end),
  lootRollNeedWon = LootCompute(function(rolls)
    local rolled, won = ns.LootRollTotals(rolls, "need")
    return rolled > 0 and won or nil
  end),
  lootRollGreed = LootCompute(function(rolls)
    local rolled = ns.LootRollTotals(rolls, "greed")
    return rolled > 0 and rolled or nil
  end),
  lootRollGreedWon = LootCompute(function(rolls)
    local rolled, won = ns.LootRollTotals(rolls, "greed")
    return rolled > 0 and won or nil
  end),
  lootRoll1 = LootCompute(function(rolls)
    return ns.LootRollTotals(rolls) > 0 and ns.LootRollsOf(rolls, 1) or nil
  end),
  lootRoll100 = LootCompute(function(rolls)
    return ns.LootRollTotals(rolls) > 0 and ns.LootRollsOf(rolls, 100) or nil
  end),
  lootRollAverage = LootCompute(function(rolls)
    return ns.LootRollAverage(rolls)
  end),
}
for id, compute in pairs(LOOT_COMPUTE) do
  ns.METRIC_BY_ID[id].compute = compute
end
ns.METRIC_BY_ID.lootRollAverage.noZero = true
-- Need and Greed open to groups of ten: "Rolled 1-10: won 1 of 4".
ns.METRIC_BY_ID.lootRollNeed.details = function(_, charKey)
  return ns.LootRollRows(ns.GetLootRolls(charKey), "need")
end
ns.METRIC_BY_ID.lootRollGreed.details = function(_, charKey)
  return ns.LootRollRows(ns.GetLootRolls(charKey), "greed")
end
for _, id in ipairs({ "lootRollNeed", "lootRollNeedWon", "lootRollGreed", "lootRollGreedWon", "lootRoll1",
  "lootRoll100", "lootRollAverage" }) do
  ns.METRIC_BY_ID[id].note = "Group loot rolls, counted when the roll is over. Need includes main and off spec; "
    .. "transmog counts in the 1s, 100s and the average only. Passes are under Loot."
end

local function Average(sum, n)
  return string.format("%.1f", sum / n)
end

-- Results opens to every number of 1-100 and how often it came up.
ns.METRIC_BY_ID.rollResults.details = function(rolls)
  local range = Lucky(rolls) or {}
  local rows = {}
  for number = 1, 100 do
    rows[number] = { label = tostring(number), value = ns.FormatNumber(range[number] or 0) }
  end
  return rows
end

-- Other ranges opens to one row per range: rolls, and the rest in its tooltip.
ns.METRIC_BY_ID.rollRanges.details = function(rolls)
  local rows = {}
  for _, r in ipairs(ns.OtherRanges(rolls)) do
    local s = r.summary
    local label = r.low == 1 and ("/roll " .. r.high) or ("/roll " .. r.low .. "-" .. r.high)
    rows[#rows + 1] = {
      label = label,
      value = ns.FormatNumber(s.n) .. (s.n == 1 and " roll" or " rolls"),
      tooltip = {
        { "Average", Average(s.sum, s.n) },
        { "Highest", ns.FormatNumber(s.high) },
        { "Lowest", ns.FormatNumber(s.low) },
        { "Rolled " .. ns.FormatNumber(r.high) .. " (the top)", ns.FormatNumber(s.top) },
        { "Rolled " .. ns.FormatNumber(r.low) .. " (the bottom)", ns.FormatNumber(s.bottom) },
      },
    }
  end
  return rows
end

-- Last deaths: the count of the saved deaths (at most 20), opening to one row each, newest first.
-- The compared player has none (Collect returns nothing for it).
ns.METRIC_BY_ID.deathLog.compute = function(_, charKey)
  local n = #ns.GetDeathLog(charKey)
  return n > 0 and n or nil
end
ns.METRIC_BY_ID.deathLog.details = function(_, charKey)
  local rows = {}
  for i, death in ipairs(ns.GetDeathLog(charKey)) do
    rows[i] = { label = ns.DescribeDeath(death, charKey == nil), value = ns.FormatDate(death.time) }
  end
  return rows
end

-- Time per level: the average, opening to one row per level (Timers.lua).
ns.METRIC_BY_ID.timePerLevel.noZero = true
ns.METRIC_BY_ID.timePerLevel.compute = function(_, charKey)
  return ns.AverageLevelTime(charKey)
end
ns.METRIC_BY_ID.timePerLevel.details = function(_, charKey)
  return ns.LevelTimeRows(charKey)
end

-- True in an English game client (enUS, enGB). Unknown (no GetLocale) counts as English.
function ns.IsEnglishClient()
  local locale = GetLocale and GetLocale()
  return locale == nil or locale:sub(1, 2) == "en"
end
ns.METRIC_BY_ID.levelUps.gameSource = "the character's level" -- Database.lua: ns.SetLevel

-- True if the addon can use the value (not nil, not secret). issecretvalue only exists in
-- clients with secret values; elsewhere every value is readable.
function ns.IsReadable(v)
  return v ~= nil and not (issecretvalue and issecretvalue(v))
end

-- Changing this character's stats. All do nothing before PLAYER_LOGIN (no ns.char yet).

function ns.Add(id, n)
  local char = ns.char
  if char then
    local stats = char.stats
    stats[id] = (stats[id] or 0) + (n or 1)
  end
end

function ns.SetMax(id, v)
  local char = ns.char
  if char then
    local stats = char.stats
    if v > (stats[id] or 0) then
      stats[id] = v
    end
  end
end

function ns.AddKeyed(id, name, n)
  local char = ns.char
  if char then
    local t = char.stats[id]
    if not t then
      t = {}
      char.stats[id] = t
    end
    t[name] = (t[name] or 0) + (n or 1)
  end
end

-- Reading stats, for the window.

-- A character's value for a metric: the game's lifetime number where it has one, otherwise
-- what Countless counted. The second value is true if it came from the game.
local function CharValue(char, metric, ownOnly)
  local v
  if not ownOnly and type(char.game) == "table" then
    v = char.game[metric.id]
  end
  if v ~= nil then
    return v, true
  end
  if metric.gameOnly then
    return nil, false
  end
  return char.stats and char.stats[metric.id], false
end

-- A character by key: one of CountlessDB.chars, or the compared player (ns.COMPARED_KEY: a
-- session-only entry that has only game statistics, see GameStats.lua).
function ns.LookupChar(key)
  if key == ns.COMPARED_KEY then
    return ns.compared and ns.compared.char
  end
  return CountlessDB.chars[key]
end

local function Collect(charKey, id, ownOnly)
  local metric = ns.METRIC_BY_ID[id]
  if metric.compute then
    if charKey and not CountlessDB.chars[charKey] then
      return nil
    end
    return metric.compute(ns.GetRolls(charKey), charKey), nil, false
  end
  if charKey then
    local char = ns.LookupChar(charKey)
    if not char then
      return nil
    end
    local v, fromGame = CharValue(char, metric, ownOnly)
    return v, nil, fromGame
  end
  local total, holder, anyGame
  for _, char in pairs(CountlessDB.chars) do
    local v, fromGame = CharValue(char, metric, ownOnly)
    if v ~= nil then
      anyGame = anyGame or fromGame
      if metric.kind == "sum" then
        total = (total or 0) + v
      elseif metric.kind == "max" then
        if total == nil or v > total then
          total, holder = v, char.name
        end
      else -- keyed: a new table, built only when shown
        total = total or {}
        for name, count in pairs(v) do
          total[name] = (total[name] or 0) + count
        end
      end
    end
  end
  return total, holder, anyGame or false
end

-- charKey = a key of CountlessDB.chars, or nil for all characters together.
-- Returns the value (number, or a { [name] = count } table for "keyed"; nil if never counted),
-- for a "max" metric over all characters the name of the character holding the record, and
-- true if (some of) it came from the game's statistics.
function ns.GetStat(charKey, id)
  return Collect(charKey, id, false)
end

-- Only what Countless counted itself, ignoring the game's statistics. Same returns.
function ns.GetOwnStat(charKey, id)
  return Collect(charKey, id, true)
end

-- When counting a metric started (a time() value), for the window's "counted since".
-- charKey = a key of CountlessDB.chars, or nil for all characters: then the earliest start,
-- and as a second value the latest (later than the first if some characters started later).
-- nil if no character has started counting it.
function ns.GetSince(charKey, id)
  if charKey then
    local char = ns.LookupChar(charKey)
    return char and char.since and char.since[id]
  end
  local earliest, latest
  for _, char in pairs(CountlessDB.chars) do
    local t = char.since and char.since[id]
    if t then
      if earliest == nil or t < earliest then
        earliest = t
      end
      if latest == nil or t > latest then
        latest = t
      end
    end
  end
  return earliest, latest
end

-- Coverage: the share (0 to 1) of /played time a stat has been counted for, from Countless's
-- own time logged in since the stat started (sinceTime) over the /played total. For all
-- characters (charKey nil), summed over the characters that have both. nil if unknown.
function ns.GetCoverage(charKey, id)
  local counted, played = 0, 0
  local function Add(char)
    local start = type(char.sinceTime) == "table" and char.sinceTime[id]
    local total = type(char.game) == "table" and char.game.sessionTime
    if start and type(total) == "number" and total > 0 then
      local own = type(char.stats) == "table" and char.stats.sessionTime or 0
      counted = counted + math.max(0, own - start)
      played = played + total
    end
  end
  if charKey then
    local char = ns.LookupChar(charKey)
    if char then
      Add(char)
    end
  else
    for _, char in pairs(CountlessDB.chars) do
      Add(char)
    end
  end
  if played <= 0 then
    return nil
  end
  return math.min(1, counted / played)
end

-- Coverage as text: "50%", "<1%" for a little, "100%".
function ns.FormatCoverage(share)
  local percent = math.floor(share * 100 + 0.5)
  if percent == 0 and share > 0 then
    return "<1%"
  end
  return percent .. "%"
end

-- Number of names in a "keyed" value (e.g. how many different zones).
function ns.CountKeys(t)
  local n = 0
  for _ in pairs(t or {}) do
    n = n + 1
  end
  return n
end
