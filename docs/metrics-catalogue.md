# Countless metrics catalogue

Everything Countless could count on WoW Forever, how, and what it costs. Pick from here; record
the picks in `docs/roadmap.md`. Started 2026-12-15 against the ForeverAPI reference pinned in
`../wow-addon-kit/vendor/forever/VERSION` (`d7ba56e`, client 1.60.1).

## How to read this

**API**: what the ForeverAPI reference says about every event and function the metric needs.

| Mark | Meaning |
|---|---|
| ✅ | Verified in the Forever client by the ForeverAPI probe. |
| 🆕 | In the game, but not in Blizzard's docs (signature not documented). |
| 🎮 | Needs an in-game check before relying on it (hook behaviour, global strings, spell IDs). |

**Cost**: how often the events fire, from the probe's "seen" counts (one long play session).
Relative, not per second.

| Cost | Seen by the probe | What it means for the handler |
|---|---|---|
| Rare | under 100 | Anything goes. |
| Moderate | 100–2,000 | Keep it simple. |
| Frequent | 2,000–20,000 | Return early; no tables or string building. |
| Very frequent | over 20,000 | Avoid, or a few comparisons at most. |

## What Forever does not allow

These shape what can be counted at all.

1. **The combat log is closed to addons.** Registering `COMBAT_LOG_EVENT_UNFILTERED` or
   `COMBAT_LOG_EVENT` raises `ADDON_ACTION_FORBIDDEN` (reference: `restrictions.md`). Combat
   numbers come from the game's own damage meter instead (`C_DamageMeter`, see "Combat").
   What it doesn't cover (crits, dodges, killing blows) can't be counted.
2. **Secret values.** In combat many getters return values addons can't read (unit stats,
   spell cooldowns, `GetUnitSpeed`); `UnitHealth` and `UnitPower` are **always** secret. Some
   event arguments are secret too: the probe saw secret messages in `CHAT_MSG_SYSTEM`,
   `CHAT_MSG_SKILL`, `CHAT_MSG_PARTY` and `CHAT_MSG_GUILD`, and secret spell IDs in
   `UNIT_SPELLCAST_SUCCEEDED`. A metric that reads these must skip secret values, not error.
3. **Map restrictions** were active in the probe: `C_Map.GetPlayerMapPosition` gave no sample.
   `UnitPosition` and `GetPlayerFacing` work outdoors and on flight paths, but the map ID they
   return is always 0 (check 7, 2026-12-19); inside dungeons still to check.
4. **Combat lockdown**: Countless only reads; it never needs protected actions.

## Blizzard's own statistics (check first)

Forever has Blizzard's statistics API: `GetStatisticsCategoryList` returned 26 categories in
the probe, and `GetStatistic(id)` and `GetCategoryInfo(id)` exist (🆕, used by
`Blizzard_AchievementUI`). If the Forever servers fill these in, Countless gets lifetime
numbers for free, including from **before** it was installed (deaths, gold looted, quests,
...), and only has to count what Blizzard doesn't.

Checked in game (build 71427): yes, partly. `GetStatistic` gave a value for **52 of 197**
stats on one character: kills and killing blows (which addons can't count: the combat log is
closed), deaths, quests completed and abandoned, flights, hearthstone uses, most gold owned,
gold looted and from quests and vendors, food and potions, dungeons entered, boss kills,
profession skills. The rest read `--`. List with IDs: `docs/game-statistics.md`.

## Metrics by category

Categories follow the Statistics view the owner likes (categories on the left, sections with
right-aligned values). ★ = the first batch. Everything else is planned too, in the batches in
`docs/roadmap.md` (owner, 2026-12-16: track everything that can be tracked cheaply). Which rows
are built: the roadmap's batches. A row that isn't built says so ("Not built", or a later batch);
a "Built" note is only there where it adds something.

### Character

| Metric | How | API | Cost | Notes |
|---|---|---|---|---|
| ★ Logins | `PLAYER_LOGIN` | ✅ | Rare | |
| ★ UI reloads | `PLAYER_ENTERING_WORLD` (`isInitialLogin`, `isReloadingUi`) | ✅ | Rare | Args `b,b` seen. |
| Loading screens | `PLAYER_ENTERING_WORLD` (neither flag) | ✅ | Rare | |
| ★ Level-ups | `PLAYER_LEVEL_UP` | ✅ | Rare | |
| Time per level | `PLAYER_LEVEL_UP` + played time | ✅ | Rare | Built (C1): `FlushSession` adds the session's seconds under the current level; flushed before a level-up; `TIME_PLAYED_MSG`'s second value raises the current level. The row shows the average per finished level and opens to one row per level. Levels before Countless are missing. |
| ★ XP gained | `PLAYER_XP_UPDATE` + `UnitXP` / `UnitXPMax` (diff, carry over at level-up) | ✅ | Moderate | |
| Gear changes | `PLAYER_EQUIPMENT_CHANGED` | ✅ | Rare | |
| Spells learned | `LEARNED_SPELL_IN_SKILL_LINE` | ✅ | Rare | |
| Reputation changes | `CHAT_MSG_COMBAT_FACTION_CHANGE` | ✅ | Moderate | Built: reputation gained and lost, per faction (`FACTION_STANDING_INCREASED` / `_DECREASED`, end of line not required). |
| Barber shop visits | `BARBER_SHOP_OPEN` | ✅ | Rare | |
| Hearthstone bound | `HEARTHSTONE_BOUND` | ✅ | Rare | |
| Screenshots | `SCREENSHOT_SUCCEEDED` | ✅ | Rare | |

### Wealth

| Metric | How | API | Cost | Notes |
|---|---|---|---|---|
| ★ Gold earned / spent (total) | `PLAYER_MONEY` + `GetMoney` diff | ✅ | Moderate | The base for everything below. |
| ★ Most gold ever owned | `GetMoney` on `PLAYER_MONEY` | ✅ | Moderate | |
| ★ Gold looted | `CHAT_MSG_MONEY`, or money diff while a loot window is open | ✅ | Moderate | Not counted by Countless: the window shows the game's statistic (333). Own count: roadmap, open question 6. |
| Gold spent at vendors | any loss that isn't a repair while a merchant window is open (or closed less than 1 s ago) | ✅ | Rare | Built (C2, `Money.lua`). |
| Gold spent on repairs | `hooksecurefunc("RepairAllItems")` (not when the guild pays) marks the next loss for 2 s; `InRepairMode()` with a merchant open | 🆕 | Rare | Built (C2). 🎮 the hook fires and the guild argument. |
| Gold spent on training / at the auction house | a loss with a trainer / the auction house open | ✅ | Rare | Built (C2). Auction: bids, buyouts and deposits. |
| Gold spent on flights | money diff after `TakeTaxiNode` | 🆕 | Rare | Not built: the game's "Gold spent on travel" (1146) covers it. |
| Gold from quests | money diff on `QUEST_TURNED_IN` | ✅ | Rare | Not built: the game's statistic (326) covers it. |
| Gold from auction sales / from mail | a gain after `TakeInboxMoney` / `AutoLootMailItem` on a mail whose `GetInboxInvoiceInfo` is `"seller"` / any other mail; each gain is matched to the mail's amount (`GetInboxHeaderInfo`), never to an open mailbox (`MAIL_CLOSED` was never seen firing) | 🆕 | Rare | Built (C2). 🎮 the invoice's return values on Forever. A quest reward (`QUEST_TURNED_IN` money) is never mail. |
| Gold given / received in trades | `GetPlayerTradeMoney()` / `GetTargetTradeMoney()` read on `TRADE_MONEY_CHANGED` and `TRADE_ACCEPT_UPDATE` , added when the trade completes: what was there when either side last accepted | 🆕 | Rare | Built (C2). Never from the money difference. |
| Average gold per day | derived | | | Not built. |

### Loot and items

| Metric | How | API | Cost | Notes |
|---|---|---|---|---|
| ★ Items looted (by quality) | `CHAT_MSG_LOOT` (own loot), item link → quality | ✅ | Frequent | Built: `LOOT_ITEM_SELF_MULTIPLE` before `LOOT_ITEM_SELF`, the count is added, quality from `C_Item.GetItemQualityByID` (`unknown` if nil). Items pushed into the bags aren't looted. |
| Loot windows opened | `LOOT_READY` or `LOOT_OPENED`, once until `LOOT_CLOSED` | ✅ 🎮 | Moderate | With auto loot `LOOT_OPENED` may not fire (check 104). |
| Need / greed / pass rolls | `START_LOOT_ROLL`, hook `RollOnLoot` | ✅ / 🆕 | Rare | |
| Items destroyed | `hooksecurefunc("DeleteCursorItem")` | ✅ | Rare | `DELETE_ITEM_CONFIRM` only opens the dialog (it can be cancelled), so the delete itself is counted; the hook runs only on a confirmed destroy (check 61 OK, 2026-12-19). Built in PR #15 (owner, 2026-12-19). |
| Items used | hook `C_Container.UseContainerItem` | ✅ | Moderate | Not built: the hook also fires for selling and misses the action bar. |
| Chests and boxes opened (until 2026-12-25 "Things opened": chests, lockboxes, clams, quest objects) | `LOOT_READY` or `LOOT_OPENED` + `GetLootSourceInfo`, at `LOOT_CLOSED` | ✅ 🎮 | Moderate | Each `GameObject` or `Item` GUID once. Not ore, herbs or fishing. `CHAT_MSG_OPENING` isn't sent for the player's own chests (2026-12-25). |
| Chests and boxes reopened | the same, a GUID that was already counted | ✅ 🎮 | Moderate | The last 20 chests and the last 20 items are remembered; one forgotten counts as opened again. |
| Unique chests and boxes opened (names) | object ID from the `GameObject` GUID, name from the "Opening" cast's target (`UNIT_SPELLCAST_SENT`); `C_Item.GetItemIDByGUID` + `GetItemNameByID` for items | 🎮 | Moderate | Merged by name (one name per type across characters; chest names are in the client's language). A chest with no name goes by object ID. No backfill. Chest names and the item ID lookup need check 120. |
| Chests left with loot (forgiven if emptied later; full bags count) | `LOOT_SLOT_CLEARED` + `LootSlotHasItem`, at `LOOT_CLOSED` | ✅ 🎮 | Moderate | Chests and quest objects (`GameObject` loot that isn't ore, herbs or fishing). Order with auto loot needs check 119. |
| Currency gained | `CHAT_MSG_CURRENCY` | ✅ | Rare | |

### Travel

| Metric | How | API | Cost | Notes |
|---|---|---|---|---|
| ★ Jumps | `hooksecurefunc("JumpOrAscendStart")`, skip while falling, swimming, flying, on a flight path or in a vehicle | ✅ 🎮 | Moderate | Built. Fires on the key press: skip `IsFalling()` (mid-air) and `IsSwimming()` presses (check 2, 2026-12-19); `IsFlying()` is only a safety guard (no flying mounts on Forever). Holding the key: check 70. |
| ★ Flights taken | `TakeTaxiNode`, counted once `UnitOnTaxi` turns true (buying can fail) | 🆕 / ✅ | Rare | Not counted by Countless: the window shows the game's statistic (349). The hook fires for every flight, also an addon's own call (check 8, 2026-12-19). |
| Most flown routes, most visited flight masters | `TakeTaxiNode` hook + `TaxiNodeName` / `TaxiNodeGetType`, counted once `UnitOnTaxi` turns true | 🆕 / ✅ 🎮 | Rare | Planned after 1.0.0 (roadmap, "Flight routes and flight masters"). Two keyed stats, names in the client's language. |
| Time on flights | take-off to `PLAYER_CONTROL_GAINED` | ✅ | Rare | Built (C1): `UnitOnTaxi` is read 0.5 s after control is lost and regained (it lags, findings 2026-12-16). |
| ★ Zones visited / zone changes | `ZONE_CHANGED_NEW_AREA` + `GetZoneText` | ✅ | Moderate | Unique zones: a small set per character. |
| Subzones discovered | `ZONE_CHANGED` + `GetSubZoneText` | ✅ | Moderate | Built as "Places visited" ("Subzone, Zone", also `ZONE_CHANGED_INDOORS` and `_NEW_AREA`; read 1 s after the last event, because the zone and subzone texts can lag separately). At most 1,500 names. |
| Mounts summoned | `PLAYER_MOUNT_DISPLAY_CHANGED` + `IsMounted` | ✅ | Rare | |
| Time moving: on foot, mounted, swimming; time standing still | `IsMounted` / `IsSwimming` on movement start/stop; standing still = logged in − moving | ✅ | Very frequent | `PLAYER_STARTED_MOVING` fired 106,085 times in the probe: one clock read per event. Built (`Movement.lua`, roadmap batch E): `timeOnFoot`, `timeRiding`, `timeSwimming`, and `timeStanding` worked out when shown. |
| Hearthstone uses | `UNIT_SPELLCAST_SUCCEEDED` ("player", spell 8690) | ✅ | Frequent | Spell 8690, not secret (check 5, 2026-12-19). Built: Countless's own count beside the game's statistic. |
| Distance travelled | `UnitPosition` from the samples Circles run already takes while moving | ✅ 🎮 | Polling | Works outdoors (check 7); dungeons still to check. The map ID is always 0, so a loading screen resets the last sample. Built (`Movement.lua`), with the ways below. |
| Circles run / most in a row | `UnitPosition` + `GetPlayerFacing` sampled 4 times a second while moving (`C_Timer.After` chain from `PLAYER_STARTED_MOVING`); a net 360° turn while moving, within 30 yd, back near the start, in 30 s | ✅ 🎮 | Polling, only while moving | Built (`Circles.lua`). Nil in instances (Retail since 7.1; the ForeverAPI probe got nil with the Map restriction on). Check 7. |
| Distance by how: on foot, mounted, swimming, flight paths, boats/zeppelins/tram, vehicles | same samples, labelled by `UnitOnTaxi`, `UnitInVehicle`, `IsMounted`, `IsSwimming` (no flying mounts on Forever) | ✅ 🎮 | Polling | Built, except boats, zeppelins and the tram: no API says "on a transport", and a step faster than the way allows is dropped (so walking on a boat isn't running). |
| Steps (estimated) | distance on foot ÷ a stride length, from the same `UnitPosition` samples; only while not mounted, on a taxi or swimming | ✅ 🎮 | Polling | No step event exists. Built: distance on foot over 2.4 yards (check 116; other races: 117). |

### Combat

Damage meter addons on Forever work through the game's own damage meter, `C_DamageMeter` (✅).
The game records every fight as a session; its numbers are **secret during combat** (meters show
them live through widgets that accept secret values, without reading them) and **plain numbers
out of combat** (probe: `totalAmount=number` out of combat, `secret` in combat). So Countless
reads the meter on `PLAYER_REGEN_ENABLED` (and once more a second later): for each session
the meter still lists that isn't done yet, `C_DamageMeter.GetCombatSessionFromID(id, type)` per
`Enum.DamageMeterType` it counts, the player's own entry (`isLocalPlayer`), and adds the
*growth* since that session was last read (a session can span several fights, and a fight may
start no new session). One read per fight, per type: cheap. Built in `Damage.lua`.

Types available: `DamageDone`, `HealingDone`, `Absorbs`, `Interrupts`, `Dispels`,
`DamageTaken`, `AvoidableDamageTaken`, `Deaths`, `EnemyDamageTaken` (plus per-second variants).
Per source there's a per-spell breakdown (`combatSpells`: `spellID`, `totalAmount`,
`overkillAmount`, `creatureName`, per-target details).

Never register `DAMAGE_METER_COMBAT_SESSION_UPDATED`: the probe saw it 273,246 times.

| Metric | How | API | Cost | Notes |
|---|---|---|---|---|
| ★ Damage done (total, per fight, biggest fight) | damage meter, `DamageDone` | ✅ 🎮 | Rare | Built. "Most damage in one fight" is the biggest session total. Pets: 🎮 (included or not). |
| ★ Healing done, absorbs | `HealingDone`, `Absorbs` | ✅ 🎮 | Rare | Built. |
| ★ Damage taken, avoidable damage taken | `DamageTaken`, `AvoidableDamageTaken` | ✅ 🎮 | Rare | Built. "Avoidable": standing in fire. |
| Interrupts, dispels | `Interrupts`, `Dispels` | ✅ 🎮 | Rare | Built. |
| Top spell (by damage) | `combatSpells` of the player's source | ✅ 🎮 | Rare | Built as "Damage by spell": the 100 biggest, by spell ID, opens to one row per spell. |
| Overkill damage | `overkillAmount` per spell | ✅ 🎮 | Rare | Built (sum over the spells). |
| Enemies damaged by name | `EnemyDamageTaken`, per-target `unitName`, `isMob` | ✅ 🎮 | Rare | Close to "creatures fought"; not kills. Keyed by name: cap the table. Not built: what the entries mean isn't known (check 94). |
| Group members' deaths seen | `Deaths` | ✅ 🎮 | Rare | Not built, same reason. |
| ★ Time in combat / fights | `PLAYER_REGEN_DISABLED` → `PLAYER_REGEN_ENABLED` | ✅ | Moderate | |
| Longest fight | same | ✅ | Moderate | |
| Kills that gave XP | `CHAT_MSG_COMBAT_XP_GAIN` ("X dies, you gain …") | ✅ 🎮 | Moderate | Only while levelling; the combat log is closed, so no kill count at max level. Not built; the game's "Total kills" (1197) is shown. |
| Boss encounters / boss kills | `ENCOUNTER_START`, `ENCOUNTER_END` (success flag) | ✅ | Rare | |
| Times crowd-controlled | `LOSS_OF_CONTROL_ADDED` | ✅ | Moderate | |
| Targets selected | `PLAYER_TARGET_CHANGED` | ✅ | Frequent | Built (only when a target exists). |
| Spells cast | `UNIT_SPELLCAST_SUCCEEDED` (unit "player") | ✅ | Frequent | Built with `RegisterUnitEvent`, on its own frame. 15,305 in the probe; the spell ID can be secret: counting doesn't read it. |
| Honorable kills | `PLAYER_PVP_KILLS_CHANGED`, `GetPVPLifetimeStats` | ✅ | Rare | Lifetime numbers from the game. |
| Duels fought / won | `DUEL_REQUESTED`, `DUEL_FINISHED` + `CHAT_MSG_SYSTEM` winner text | ✅ 🎮 | Rare | Built from the winner text only (`DUEL_WINNER_KNOCKOUT`, `_RETREAT`; argument 1 is the winner, check 97), counted only when the player is the winner or loser. |

### Deaths

| Metric | How | API | Cost | Notes |
|---|---|---|---|---|
| ★ Deaths | `PLAYER_DEAD` | ✅ | Rare | |
| Deaths per zone / in instances | `PLAYER_DEAD` + `GetZoneText` / `IsInInstance` | ✅ | Rare | |
| Deaths per level / per subzone, last 20 deaths | `PLAYER_DEAD` + `UnitLevel`, `GetSubZoneText` | ✅ | Rare | Built (C3, `Deaths.lua`). The log keeps time, level, zone, subzone and whether in an instance; the cause isn't known yet. |
| Spirit releases / resurrections | `PLAYER_UNGHOST`, `PLAYER_ALIVE`, `RESURRECT_REQUEST` | ✅ | Rare | |
| Time spent dead | `PLAYER_DEAD` → `PLAYER_ALIVE` / `PLAYER_UNGHOST` | ✅ | Rare | Built (C1). |
| Durability points lost, items broken | `UPDATE_INVENTORY_DURABILITY` (one look after 1 s), `GetInventoryItemDurability` slots 1-19 | ✅ 🆕 | Moderate | Built (`Durability.lua`, check 103). Only while the same item stays in the slot. |
| Mails sent, mailed to, gold mailed, COD mails, items mailed | `hooksecurefunc("SendMail")`, `GetSendMailMoney/COD/Price`, `HasSendMailItem`, `MAIL_SEND_SUCCESS`, loss of money | ✅ 🆕 🎮 | Rare | Built (`Mail.lua`, check 102). Success event never seen firing: the loss of postage + gold counts it too. Recipients "You > Name", at most 200, only in your SavedVariables. |

### Quests

| Metric | How | API | Cost | Notes |
|---|---|---|---|---|
| ★ Quests accepted | `QUEST_ACCEPTED` | ✅ | Rare | |
| ★ Quests completed | `QUEST_TURNED_IN` (quest ID, XP, money) | ✅ | Rare | Args give XP and money directly. |
| Quests abandoned | hook `C_QuestLog.AbandonQuest` | ✅ 🎮 | Rare | Built beside the game's statistic. `QUEST_REMOVED`'s flag means "replay quest", not "abandoned". |

### Professions

| Metric | How | API | Cost | Notes |
|---|---|---|---|---|
| ★ Skill-ups | `CHAT_MSG_SKILL` | ✅ | Moderate | Built (`SKILL_RANK_UP`, weapon skills too, opens by skill). Message can be secret: skipped (a few may be missed). |
| Items crafted | `TRADE_SKILL_ITEM_CRAFTED_RESULT` (✅, 4 seen) | ✅ | Rare | Built: `data.quantity`, at least 1; not the chat message (4,402 in the probe, other players' too). |
| Ore veins mined, herbs picked, creatures skinned | `UNIT_SPELLCAST_SUCCEEDED` (player) + `GetLootSourceInfo` | 🎮 | Rare | Built (`Tracker.lua`): one per vein, herb or corpse, by the loot source's GUID, so several swings count once. Every client language. Mining 3564 and skinning 8618 seen on Forever. |
| Fish caught | `LOOT_READY` or `LOOT_OPENED` + `IsFishingLoot` | ✅ 🎮 | Frequent | Built. |

### Dungeons and raids

| Metric | How | API | Cost | Notes |
|---|---|---|---|---|
| ★ Instances entered | `PLAYER_ENTERING_WORLD` + `IsInInstance` / `GetInstanceInfo` | ✅ | Rare | |
| Dungeon finder groups | `LFG_PROPOSAL_SUCCEEDED`, `LFG_COMPLETION_REWARD` | ✅ | Rare | |
| Ready checks | `READY_CHECK` | ✅ | Rare | |

### Social

| Metric | How | API | Cost | Notes |
|---|---|---|---|---|
| ★ `/roll` results: every number per range, 1s and 100s, loot rolls (roadmap, 2026-12-17) | `CHAT_MSG_SYSTEM`; loot rolls: `LOOT_HISTORY_UPDATE_DROP`, `C_LootHistory.GetSortedInfoForDrop`, own name, `RANDOM_ROLL_RESULT` pattern | ✅ 🎮 | Moderate | Manual rolls built (`Rolls.lua`, Rolls category); secret messages skipped. Checks 71–74. Loot roll numbers and wins built (`LootRolls.lua`, check 101): need, greed (transmog counts in 1s, 100s and the average only), counted once when the drop is over. Only your own rolls. |
| ★ Emotes used, different emotes used (per emote) | `CHAT_MSG_TEXT_EMOTE` from the player, or hook `C_ChatInfo.PerformEmote` | ✅ | Rare | Built from the hook (fires for `/dance` and `/hug`, check 9). `READ` with `suppressMoveError` is the game's own animation when the map opens: skipped. At most 300 different. |
| Messages said / yelled | `CHAT_MSG_SAY`, `_YELL` (own) | ✅ | Moderate | Built. Count only; never store message text. Arg 12 (GUID) must be the player's and readable. |
| Whispers received | `CHAT_MSG_WHISPER`, `CHAT_MSG_BN_WHISPER` | ✅ | Rare | |
| Whispers sent | `CHAT_MSG_WHISPER_INFORM`, `CHAT_MSG_BN_WHISPER_INFORM` | ✅ | Rare | Count only. Built in PR #15 (owner, 2026-12-19). |
| Guild messages sent | `CHAT_MSG_GUILD` where arg 12 (sender GUID) is the player's | ✅ 🎮 | Moderate | Count only. Arg 12 can be secret: then not counted. 🎮 that own messages carry the player's GUID and how often it's secret. Built in PR #15 (owner, 2026-12-19). |
| Groups joined / left | `GROUP_JOINED`, `GROUP_LEFT` | ✅ | Rare | Joined only: leaving isn't counted (roadmap, batch B). |
| Party invites received | `PARTY_INVITE_REQUEST` | ✅ | Rare | |
| Trades (windows opened) | `TRADE_SHOW` | ✅ | Rare | |
| Trades completed / cancelled | `UI_INFO_MESSAGE` equal to `ERR_TRADE_COMPLETE` = completed; `TRADE_CLOSED` with no such message within 1 s = cancelled | ✅ | Rare | Works in every client language (the game's own string). In game (2026-12-19): "Trade complete." comes as `UI_INFO_MESSAGE` after both `TRADE_CLOSED`s (check 60 OK). Built in PR #15 (owner, 2026-12-19). |
| Times sat down | hook `SitStandOrDescendStart` | ✅ 🎮 | Rare | Not built: the key toggles, no way to tell sitting from standing. |
| T-bags, most t-bags in a row | hook `SitStandOrDescendStart`, rapid presses | ✅ 🎮 | Rare | Rules in the roadmap, batch E (owner, 2026-12-23). |

### Time

| Metric | How | API | Cost | Notes |
|---|---|---|---|---|
| ★ Played time | `RequestTimePlayed` → `TIME_PLAYED_MSG` | ✅ | Rare | Done: "Time logged in" shows /played. Prints the /played line once per login: muting the chat frames for the answer broke a typed /played. |
| ★ Session length, longest session | `PLAYER_LOGIN` → `PLAYER_LOGOUT` (`time()`) | ✅ | Rare | |
| Time AFK | `PLAYER_FLAGS_CHANGED` + `UnitIsAFK` | ✅ | Moderate | Built (C1). A secret flag stops the timer. |
| Time resting / in cities | `PLAYER_UPDATE_RESTING` + `IsResting` | ✅ | Rare | Built (C1). |
| Time in instances | `PLAYER_ENTERING_WORLD` + `IsInInstance` | ✅ | Rare | Built (C1). |
| Time mounted | `PLAYER_MOUNT_DISPLAY_CHANGED` + `IsMounted`, not `UnitOnTaxi` | ✅ | Rare | Built (C1). |
| Logouts via `/camp` | `PLAYER_CAMPING` | ✅ | Rare | Not counted. Not the game's "Times camped", which counts campfires. |

## Not possible on Forever (as far as we know)

- Crits, dodges, misses and kills per creature: the combat log is closed and the damage meter
  only has totals per fight and per spell. (Total kills and killing blows come from the game's
  statistics.)
- Anything from unit health or power (always secret).
- Other players' private data. Their game statistics are shown for the session only
  (`/cl compare`, never saved); Countless counters shared by the players
  themselves are a later release, with saved copies for guildmates only: roadmap, "Other
  players' statistics" and "Guild page".

## Storage and performance rules for every metric

- Counters and small keyed tables (`rolls[77] = n`, `emotes.dance = n`), never unbounded logs of
  events. The only lists: the login history, one small entry per day played
  (`char.history`, not capped), the last 20 deaths (`char.deathLog`) and the last 50 loot drops
  counted (`CountlessCharDB.lootDrops`).
- Stats live in the **account-wide** `CountlessDB`, one entry per character (keyed by GUID).
  Per-character SavedVariables (`CountlessCharDB`) are only loaded for the character that's
  logged in, so they can't feed an all-characters view; keep them for state that only matters
  to that character.
- Totals are worked out when shown: counters are summed, records keep the highest (and which
  character), sets are merged, averages come from the totals.
- Handlers for frequent events return early and allocate nothing.
- No `OnUpdate`. Timed sampling (distance) only through `C_Timer`, and only while moving.
- No chat message text is stored.

## Suggested first batch

The ★ rows above: cheap, and at least one in every category. Most are ✅; jumps and flights
use an undocumented function (🆕), and some need a small in-game check (🎮):
logins and reloads, level-ups and XP, gold earned/spent/looted and most gold owned, items
looted by quality, jumps, flights, zones, time in combat, damage/healing/damage taken (damage
meter), deaths, quests accepted and completed, profession skill-ups, instances entered,
`/roll` results (every number, 1s and 100s), emotes, played and session time.

## Needs in-game verification

Commands to run for each: `docs/in-game-checks.md`.

1. ~~Blizzard's statistics: is the Statistics tab populated?~~ Partly: 52 of 197 on one character (`docs/game-statistics.md`).
2. ~~`hooksecurefunc("JumpOrAscendStart")`: how to skip swimming and mid-air presses~~:
   `IsFalling()` and `IsSwimming()` tell them apart (2026-12-19). No flying mounts on Forever (owner, 2026-12-21).
3. Global strings: `RANDOM_ROLL_RESULT`, and the loot, money, XP and faction message formats.
4. When `CHAT_MSG_SYSTEM` messages are secret (combat? instances?).
5. ~~Spell IDs on Forever~~: the hearthstone is 8690, not secret (2026-12-19).
6. Damage meter: `C_DamageMeter.IsDamageMeterAvailable()` true, and is the session data kept
   when the game's damage meter window is off (`damageMeterEnabled` CVar, default `0`)? The
   `Current` session still holds the fight right after `PLAYER_REGEN_ENABLED`, with plain numbers.
   **Yes outdoors**, with the window off (2026-12-19); dungeon fights not tested yet.
7. ~~`UnitPosition` and `GetPlayerFacing` outside instances~~: both work outdoors and on flight
   paths; the map ID return is 0 (2026-12-19). Still open: in fights and dungeons.
