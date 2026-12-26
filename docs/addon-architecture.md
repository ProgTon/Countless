# Countless architecture

Counts everything your character does, from jumps to /roll results.

## Files (load order, from `Countless.toc`)

| File | Role |
|---|---|
| `Database.lua` | SavedVariables defaults and migration (`ns.InitDB`), this character's entry (`ns.InitCharacter`, `ns.RemoveCharacter`). No UI. |
| `Metrics.lua` | The list of metrics (`ns.METRICS`; a `language` field marks English-only or name-storing metrics, `ns.IsEnglishClient`), changing stats (`ns.Add`, `ns.SetMax`, `ns.AddKeyed`) and reading them for one or all characters (`ns.GetStat`, `ns.GetOwnStat`, `ns.GetSince`). A metric with a `game` field also has the game's own statistic; `gameOnly` ones come only from there. No events, no UI. |
| `GameStats.lua` | The game's own statistics (`ns.ReadGameStats`, `ns.ParseStatistic`): reads `GetStatistic` for every metric with a `game` ID, plus every "<Boss> kills (<Instance>)" statistic, into the character's `game` table (one reader, `ReadStatsInto`, shared with inspecting). Also inspecting another player (`ns.CompareWith`, `ns.ClearCompared`, `ns.compared`, below). |
| `InspectButton.lua` | The "Stats" button under the game's inspect window, see "Inspecting another player". |
| `UI.lua` | Formatting (`ns.FormatCoins`, `ns.FormatNumber`, `ns.FormatDuration`, `ns.FormatDate`, `ns.ClassColored`) and frame helpers (`ns.CreateButton`, ...). |
| `Core.lua` | Event frame, `ADDON_LOADED`, `/countless` command. |
| `Circles.lua` | Circles run (`ns.CircleSample`, `ns.ResetCircle`, thresholds in `ns.CIRCLE`): spots a full circle from position and facing samples. Pure logic, no WoW API; fed by `Tracker.lua`. |
| `LootRolls.lua` | Group loot rolls from the loot history: `ns.OnLootHistoryDrop` counts a finished drop (winner known or everyone passed) once, remembering `encounterID-lootListKey-startTime` of the last 50 in `CountlessCharDB.lootDrops` (so a `/reload` doesn't count it again). Saved as `stats.lootRolls = { need/greed/other = { [roll] = { rolled, won } } }`; passes and "no roll" are never counted (passes are under Loot). Reading: `ns.GetLootRolls`, `LootRollTotals`, `LootRollsOf`, `LootRollAverage`, `LootRollRows` (groups of ten). |
| `Rolls.lua` | `/roll` results: the roll message's pattern built from the client's `RANDOM_ROLL_RESULT` (`ns.RollPattern`, every language, positional `%1$s` forms too), the player's own rolls saved per range (`ns.AddRoll`, `ns.OnSystemMessage`), and reading them for the window (`ns.GetRolls` merges all characters, `ns.RangeSummary`, `ns.OtherRanges`). Limits in `ns.ROLLS`. |
| `Deaths.lua` | Death details: the place name (`ns.PlaceName`: "Subzone, Zone", or the zone alone), the saved log of the last 20 deaths (`ns.RecordDeath`, `char.deathLog`, oldest dropped) and reading it for the window (`ns.GetDeathLog`: one character, or all merged by time with the name; `ns.DescribeDeath`). The "Last deaths" metric uses `compute`/`details` with the character key as their second argument. |
| `Money.lua` | Where gold goes and comes from: `ns.MoneyChanged(diff, now)` gives a change of money to one cause or none (contexts `ns.MoneyContext`, marks `ns.MarkRepair`, `ns.MarkMail`, `ns.MarkQuestMoney`, `ns.ClearMoneyContexts`), and `ns.TradeAmounts`. Pure logic. What matches nothing stays only in Gold earned and spent, so causes never add up to more than those. |
| `Timers.lua` | Time in a state (`ns.SetTimer(id, on, now)`, `ns.FlushTimers(now)`; state in locals, so a `/reload` or login reads every state again and offline time is never counted), `ns.RaiseLevelTime` for the game's own "time played this level", and reading the time per level for the window: `ns.AverageLevelTime` (finished levels; the current one while none is finished) and `ns.LevelTimeRows` (the row opens to one row per level instead of one per character; with all characters each level is their average, and each level's tooltip lists every character's time). |
| `Damage.lua` | The game's damage meter (`C_DamageMeter`): `ns.ReadDamageMeter` adds each session's *growth* (new amount minus what was counted for that session ID; a lower amount means a reset and counts all of it) for damage done, healing, absorbs, damage taken, avoidable damage, interrupts, dispels, overkill and per-spell damage (the 100 biggest, `char.stats.spellDamage`, keyed by spell ID). A session's spell list can hold one spell ID more than once (yours and your pet's), so `SumSpells` adds it up per ID before comparing; a list with anything hidden waits for the next read. Remembers every session the meter still lists in `CountlessCharDB.meter = { top, sessions = { [id] = counted } }` so neither a `/reload` nor a new login counts one again (the meter keeps sessions across logins; an empty list is ignored, as it may not be loaded yet, and an amount that reads 0 where one was counted is left as it was); a session that couldn't be read completely (secret values) is read again next time (no lost fights), a completely read one that is no longer the newest is `done` and never read again; right after a login the meter may be unavailable, or list nothing, only some sessions or sessions with no amounts yet, so from a fresh login (`ns.MeterFreshLogin`, also the schema 2 step on the character data) until the first fight (`ns.MeterFought`; saved as `CountlessCharDB.meterOld`, so a `/reload` doesn't end it) sessions not seen before are marked `baseline` (kept until read with an amount), sessions counted earlier aren't read and nothing is forgotten; reads at the login and 5 and 30 s later catch a list that arrives late. If it was never read before the first fight (`meterUnread`) and nothing is remembered, only the newest session counts. Only `ns.ForgetMeter` (`DAMAGE_METER_RESET`) or IDs starting over forget what was counted. Skips while `InCombatLockdown()`, when the meter is unavailable and for secret values. `ns.SpellName`, `ns.SpellDamageRows` for the window. |
| `Patterns.lua` | Turns the client's own format strings into Lua patterns: `ns.MessagePattern(format, nArgs, openEnd)` (any number of `%s`/`%d`, positional `%1$s`), `ns.MatchMessage` (allocates only on a match), and `ns.GlobalPattern(name, nArgs, openEnd)`, built once per global string; a missing string gives no pattern, so that stat stays 0. `ns.RollPattern` goes through it. |
| `Messages.lua` | Counting from chat messages: own loot (`ns.OnLootMessage`: stack form first, count added, quality from `C_Item.GetItemQualityByID`, never names or links), skill-ups, reputation gained/lost (open end: only when the last argument is a number), duels (own only). Breakdowns by skill and faction are saved in `stats.skillNames`, `repGainedBy`, `repLostBy` and read by `ns.BreakdownRows`. Secret messages are skipped. |
| `Mail.lua` | Mails sent: `ns.OnSendMail` (from the `SendMail` hook: recipient, `GetSendMailMoney/COD/Price`, `HasSendMailItem`; falls back to the form remembered on `MAIL_SEND_INFO_UPDATE`), `ns.OnMailSent` (`MAIL_SEND_SUCCESS`), `ns.OnMailFailed`, `ns.MailMoneyLoss` (Money.lua asks it first: the loss of postage + gold is the mail's). `ns.OnMailConfirm` (`SECURE_TRANSFER_CONFIRM_SEND_MAIL`, gold or items to a stranger) makes that mail wait 120 s instead of 5 for the player's confirmation; sending another mail or opening a merchant, trainer or auction window ends that wait (`ns.DropUnconfirmedMails`), so a purchase of the same amount isn't taken for a cancelled mail's postage. A success event goes to the mail whose money already left, else to the newest. A mail counts once, on whichever comes first within 5 s; a loss of money goes to the newest mail with that amount. Postage alone doesn't make the remembered form useful (only gold, COD and items do); `MAIL_SHOW` forgets it. Recipients typed in another case share one row. Recipients "Name > Name" capped at 200 (`ns.AddCapped`), saved only in SavedVariables. |
| `Durability.lua` | `ns.DurabilityLook`: equipped slots 1-19, an item counts only while the same item ID is in the slot; going up (repair) and a swap only remember; a hidden value keeps what was remembered; a look is also scheduled at login/reload and on `PLAYER_EQUIPMENT_CHANGED`; reaching 0 is "broken". |
| `Activity.lua` | Emotes (`ns.CountEmote(token, suppressMoveError)`, saved in upper case, `READ` from the map's animation skipped, at most 300 tokens; `emotesUsed` counts every one, also past that cap; for a character saved before it existed, `ns.InitCharacter` starts it at the saved emotes added up) and places visited (`ns.CountPlace(place, first)`, at most 1,500; the first place after a login or /reload counts only if new), both keyed; a new key over the cap isn't saved. `ns.EmoteName` shows "/dance". |
| `Coming.lua` | Data and pure logic for the Hardcore teaser and the "Coming next" page, no frames: the launch time (`ns.HARDCORE_LAUNCH`, 2027-02-04 23:00 UTC), the Dashboard's teaser line (`ns.HardcoreTeaser(now, hasHardcore)`: "Hardcore arrives in N days" until launch, "Hardcore is here" for 7 days after unless a saved character is Hardcore, then nothing), the planned-stats list (`ns.COMING`), the feedback addresses (`ns.FEEDBACK`, shown only when they have a `url`; `ns.FeedbackLinks`) and the Hardcore button's tooltip (`ns.HardcoreTooltipLines`). `ns.ServerNow` reads `GetServerTime`. |
| `Movement.lua` | Distance by the way of travelling, time moving and standing, steps: `ns.MovementSample(x, y, way, now)` (adds the step to the way's distance unless it was too fast), `ns.MovementWay` / `ns.MovementStop` (the three moving timers), `ns.MovementForget`, and the readings `ns.TotalDistance`, `ns.EstimatedSteps`, `ns.StandingTime`. Pure logic; see "Movement samples". |
| `Tracker.lua` | Counting: one event frame, one handler per game event. Also the movement samples (`SampleMovement`). |
| `Window.lua` | The stats window (`ns.ToggleWindow`), styled like the game's Achievements > Statistics window: character picker and Remove button on top, a Dashboard page first (called Summary until 2026-12-25; code and saved settings still say `summary`), laid out unlike the other pages (the tagline, 8 large tiles in two columns for the stats the player picks by right-clicking a stat row, saved in `CountlessDB.settings.summary`, and, under the heading "Countless in numbers", three boxes counting the stats: unique stats counted, counted by Countless, from the game; `ns.SummaryIDs`, `ns.ToggleSummary`, `ns.MetricCounts`; a tile opens its stat's category on click, right-click removes it; money is in a smaller font, and a record's holder is in the tile's tooltip, not on the tile; searching shows the usual rows; a stat row, not a character's or a detail row, has a small yellow star after its name when the stat is picked for the Dashboard in view), categories on the left, scrolling rows of stats on the right, tooltips with top names and "Counted since". A search box above the categories and a "Hide stats with no value" checkbox below them (see "Search and empty stats"). Clicking a stat row expands it into one row per character (in every view, the viewed character highlighted); a metric with `details` (the /roll Results and Other ranges rows) opens to its own rows instead (numbers 1-100, one row per range with a tooltip), for the character in view or all characters merged. After the real categories come two more buttons: **Hardcore** (greyed out, does nothing when clicked, tooltip from `ns.HardcoreTooltipLines`; not a metric, so search, counts and category indices don't change) and **Coming next**, which opens a page like the Dashboard's (`selectedCategory == COMING`): the planned stats from `ns.COMING`, then one read-only address box per feedback link (click selects all; typed or pasted text is undone; Escape, Enter, hiding the page and closing the window release the keyboard). `ns.RefreshWindow` shows exactly one of the Dashboard, "Coming next" and stats, and a search always shows stats. The Dashboard shows the Hardcore teaser line under the tagline when `ns.HardcoreTeaser` returns text, moving the tiles and counts down while it shows. 720 × 588, so all 16 buttons (Dashboard, 13 categories, Hardcore, Coming next) fit. Built on first open. |
| `Broker.lua` | Minimap button and LibDataBroker data source (Titan Panel). Needs `libs/`. |

All addon state lives in the shared namespace `ns` (the second value of `...`).

## Icon

`Media/icon.tga` (64x64, 32-bit uncompressed TGA): the minimap button and Titan Panel icon
(`Broker.lua`) and the AddOns list icon (`## IconTexture` in the `.toc`). An open ledger with a
bar chart and a quill. Drawn by `tools/icon/draw_icon.py` (Pillow), which also writes
`docs/images/icon-curseforge.png` (400x400) for the CurseForge project page; that one is
uploaded by hand. Change the icon by editing the script and rerunning it, not by hand.
`tests/test_icon.lua` checks both paths point at a valid texture.

## SavedVariables

- `CountlessDB` (account): `schemaVersion`, `settings.minimap` (LibDBIcon),
  `settings.window` (window position: `point`, `relativePoint`, `x`, `y`), `settings.hideEmpty`
  (the window hides stats with no value), `settings.summary` (the Dashboard page's stat IDs),
  `settings.inspectSummary` (the same for inspected players),
  `chars[player GUID] = { guid, name, realm, ruleset, class, level, stats, game, since,
  sinceTime, history, deathLog }` (`history`: the login history, one entry per day, see "Events and hooks"; `deathLog`: the last 20 deaths, `Deaths.lua`). `name` is the
  first name and surname ("First Last": on Forever, `UnitName("player")` returns the surname
  where Retail returns a realm), `realm` is `GetRealmName()`. Keyed by `UnitGUID("player")`,
  not by name: older versions used `"First-Realm"`, so characters with the same first name
  shared an entry, and a deleted character's stats would go to a new one with the same name.
  The first character with that first name and realm to log in moves an old entry to its GUID
  (`ns.InitCharacter`); others start fresh. Characters with the same name and realm are told
  apart in the window by their level. `ruleset` ("Normal", "PvP", "Roleplay", "Roleplay PvP")
  comes from `C_GameRules` (`ns.Ruleset`: `IsHardcoreActive`, `IsGameRuleActive` with
  `Enum.GameRule.PvPRuleset` / `RPRuleset`) and is shown in parentheses after every character
  name: realms don't separate rulesets on Forever. Every character's stats
  live here so the window can show any character or all of them. `stats[id]` is a number, or
  `{ [name] = count }` for "keyed" metrics (zones, instances). `stats.rolls` holds the /roll
  results, one table per range keyed `"min-max"`: up to 1,000 numbers wide, `{ n, last, [number] =
  count }`; wider, `{ n, last, sum, high, low, top, bottom }`. At most 50 ranges per character: a
  new one drops the least-used other range (fewest rolls, then oldest); `"1-100"` is never dropped.
  The Rolls metrics (`compute` in `Metrics.lua`) are worked out from it when shown, never stored. `game[id]`: the game's own statistic for the metric (same shapes), read by `GameStats.lua`; `game.sessionTime` is the /played total (`Tracker.lua`); `game.levelUps` is level − 1 (`ns.SetLevel` in `Database.lua`: every Forever character starts at level 1, no boosts), set at login for every saved character with a level and on level-up. `since[id]` is when the
  character started counting that metric (`time()`), set at login for every metric without one,
  so a metric added in a later version shows how far back its count goes (`ns.GetSince`). `sinceTime[id]` is Countless's own time logged in (`stats.sessionTime`) at that moment; the tooltip shows the stat's **coverage**, the time counted since then over the /played total ("50% of played time", `ns.GetCoverage`; all characters: summed over those with both). Stats that started with time logged in get 0; ones added later, before `sinceTime` existed, show no coverage.
- `CountlessCharDB` (character): `schemaVersion`, and tracking state that is never shown:
  `session = { start, counted }` (session time across `/reload`), `instanceID` (the instance
  the character is in, so a `/reload` or login inside it isn't a new entry), `leftDeadFrom` (the
  instance the character left dead, released to a graveyard outside: going back in is a corpse
  run, not an entry; forgotten at a loading screen outside while alive), `playedAt` (when
  `game.sessionTime` was last brought up to date, so a `/reload` carries it on), `dead` (this death
  is counted and the character hasn't been seen alive since; the game sends `PLAYER_DEAD` again
  when a character logs in as an unreleased corpse, in game check 28), `meter` (what was counted
  per damage meter session, `Damage.lua`), `meterOld`/`meterUnread` (no fight yet since the login, and the meter not yet read), `lootDrops` (the last 50 loot roll drops counted,
  `LootRolls.lua`) and `gathered` (the last 20 each of veins, herbs, corpses and chests counted, as "stat GUID").

Bump `ns.SCHEMA_VERSION` and add a migration step in `Database.lua` when the layout changes.
Schema 2 (account data): the damage meter totals and their `since`/`sinceTime` are cleared once (beta.1
could count them again after a login). Schema 3: the same for `containersOpened`, which missed chests before. Schema 5: saved data from schema 4 (never released), which counted every opening in `containersOpened` and each chest once in `uniqueContainers`, is split: the latter becomes `containersOpened`, the difference `containersReopened`, and Dashboard picks of the removed stat move to `containersOpened`. `containerKinds` (the unique stat) is worked out from each character's `openedKinds` (`o<object ID>` from the GUID, `i<item ID>` from `C_Item.GetItemIDByGUID` at loot time, each `{ count, name }`; a chest's name is the target of an "Opening" cast, `UNIT_SPELLCAST_SENT`) as `{ [name] = count }`, merged by name across characters.

## Events and hooks

| Event / hook | Where | Why |
|---|---|---|
| `ADDON_LOADED` | `Core.lua` | Load SavedVariables. |
| `PLAYER_LOGIN` | `Tracker.lua` | Set up this character's entry, then register the events below. |
| `PLAYER_ENTERING_WORLD` | `Tracker.lua` | Logins, reloads, session start, money and zone after a loading screen, instances entered and corpse runs back in. The first zone after a login or `/reload` counts as a visit if it has none yet. |
| `PLAYER_LOGOUT` | `Tracker.lua` | Add the session time (also fires on `/reload`), read the game's statistics. |
| `PLAYER_DEAD`, `PLAYER_ALIVE`, `PLAYER_UNGHOST`, `PLAYER_FLAGS_CHANGED` (player), `PLAYER_UPDATE_RESTING`, `PLAYER_MOUNT_DISPLAY_CHANGED`, `PLAYER_CONTROL_LOST/GAINED` (re-checked 0.5 s and 2 s later, and every second while the flight timer runs), `PLAYER_STARTED_MOVING` (only while the flight timer runs, in case the check after landing came too early), `PLAYER_ENTERING_WORLD` | `Tracker.lua` | Start and stop the timed states (`timeDead`, `timeAFK`, `timeResting`, `timeInInstances`, `timeMounted`, `timeOnFlights`), each reading the game's own answer (`UnitIsDeadOrGhost`, `UnitIsAFK`, `IsResting`, `IsInInstance`, `IsMounted` and not `UnitOnTaxi`, `UnitOnTaxi`). `ns.FlushSession` adds running states' time. A secret answer stops that timer. |
| `ns.FlushSession` (logout, `/reload`, every window refresh) | `Tracker.lua` | Running timed states (`ns.FlushTimers`), the same seconds as `sessionTime` under the current level (`stats.levelTimes`, keyed by level; `PLAYER_LEVEL_UP` flushes before the level changes; `TIME_PLAYED_MSG`'s second value raises the current level), time played per day, hour of the day and weekday (local time, split at full hours: `playDays`, `playHours`, `playWeekdays`). |
| First `PLAYER_ENTERING_WORLD` of a day, `TIME_PLAYED_MSG` | `Tracker.lua` | The login history (`char.history`, one entry per day: own time logged in, /played, level, version), for later features that need any date placed in played time. |
| `RequestTimePlayed` at login, `TIME_PLAYED_MSG` | `Tracker.lua` | The character's /played total, for "Time logged in" (below). |
| 5 s after login / `/reload` | `Tracker.lua` | Read the game's statistics (the server may send them a little after login). |
| `PLAYER_LEVEL_UP` | `Tracker.lua` | Level-ups, and the saved level (lifetime level-ups). |
| `PLAYER_XP_UPDATE` | `Tracker.lua` | XP gained (`UnitXP` difference; a drop means a level-up). |
| `MAIL_SEND_SUCCESS`, `MAIL_FAILED`, `MAIL_SHOW`, `MAIL_SEND_INFO_UPDATE`, `SECURE_TRANSFER_CONFIRM_SEND_MAIL`, hook `SendMail` | `Tracker.lua` → `Mail.lua` | Mails sent. The first two were never seen firing on Forever, so the loss of money counts a mail as well. `MAIL_SHOW` and `MAIL_SEND_INFO_UPDATE` forget and remember what the send form holds; the last event keeps a mail waiting for the player's confirmation. |
| `UPDATE_INVENTORY_DURABILITY` | `Tracker.lua` → `Durability.lua` | 1,288 seen; only schedules one look after 1 s (timer set once until it runs). |
| `PLAYER_MONEY` | `Tracker.lua` | Gold earned, spent, most owned (`GetMoney` difference). Each difference also goes once to `ns.MoneyChanged` (`Money.lua`), which gives it to one cause or none: repairs, vendors, training, the auction house (spending), auction sales, mail (income). Contexts come from `MERCHANT_`, `TRAINER_` and `AUCTION_HOUSE_` `SHOW`/`CLOSED` (kept for 1 s after closing; mail has none, because `MAIL_CLOSED` was never seen firing); marks from `hooksecurefunc` on `RepairAllItems` (with `GetRepairAllCost`), `TakeInboxMoney`, `AutoLootMailItem` (matched by the mail's own amount, `GetInboxHeaderInfo`) and from `QUEST_TURNED_IN`'s money. The catch-up in `PLAYER_ENTERING_WORLD` clears them first, so it has no cause. |
| `TRADE_MONEY_CHANGED`, `TRADE_ACCEPT_UPDATE` | `Tracker.lua` | The money both sides put in the trade (`ns.TradeAmounts`), kept in the trade's own table; what was there when either side last accepted is added to "Gold given/received in trades" when the trade completes (the last acceptance may have no event of its own, or one that comes when the window is already empty). |
| `ZONE_CHANGED_NEW_AREA` | `Tracker.lua` | Zone changes, zones visited (`GetZoneText`). The first zone after a login or `/reload` is read only by the 1 s check in the places row below, because the text is often still another zone's. |
| `UNIT_SPELLCAST_SUCCEEDED`, `UNIT_SPELLCAST_SENT` (player only, `RegisterUnitEvent` on a frame of their own; SENT only for the target name of an "Opening" cast) | `Tracker.lua` | Spells cast; hearthstone uses when the spell ID is readable and 8690. |
| `PLAYER_TARGET_CHANGED`, `CHAT_MSG_SAY`, `CHAT_MSG_YELL` | `Tracker.lua` | Targets selected; messages said and yelled (own GUID, count only). |
| `ZONE_CHANGED`, `ZONE_CHANGED_INDOORS`, `ZONE_CHANGED_NEW_AREA` | `Tracker.lua` | Places visited: the event only starts a 1 s wait (a newer event restarts it, the zone and subzone texts can each lag), then `GetZoneText` and `GetSubZoneText` are read and the zone visit is checked again; also at `PLAYER_ENTERING_WORLD`. The last event also counts zone changes at once. |
| `hooksecurefunc(C_ChatInfo, "PerformEmote")`, `hooksecurefunc(C_QuestLog, "AbandonQuest")` | `Tracker.lua` | Emotes used; quests abandoned (beside the game's statistic). |
| `PLAYER_REGEN_DISABLED` / `_ENABLED` | `Tracker.lua` | Fights, time in combat; both end the login's "old sessions" phase of the damage meter; `_ENABLED` also reads the damage meter (`Damage.lua`), again after 1 s. |
| `DAMAGE_METER_RESET` | `Tracker.lua` | Forgets what was counted from the meter. `DAMAGE_METER_COMBAT_SESSION_UPDATED` is never registered (273,246 in the probe). |
| `PLAYER_DEAD` | `Tracker.lua` | Deaths. Only the first `PLAYER_DEAD` after a login or `/reload` with `CountlessCharDB.dead` saved is skipped (the game resending that death); every other one counts, so a death right after a resurrection is counted even without an "alive" event. |
| `PLAYER_ALIVE`, `PLAYER_UNGHOST` | `Tracker.lua` | Alive again: clears `CountlessCharDB.dead`, and the skip above. Looked at again 1 s later (`AliveLater`: Time dead, spirit releases), in case the game's answer lags. |
| `QUEST_ACCEPTED`, `QUEST_TURNED_IN` | `Tracker.lua` | Quests accepted and completed. |
| `PLAYER_STARTED_MOVING` / `_STOPPED_MOVING`, `PLAYER_LEAVING_WORLD` | `Tracker.lua` | Movement samples and the moving timers, below. |
| `INSPECT_ACHIEVEMENT_READY` (registered only while waiting) | `GameStats.lua` | The other player's statistics are ready, see "Inspecting another player". Ignored unless the GUID is the one asked for. |
| `PLAYER_ENTERING_WORLD` (neither flag) | `Tracker.lua` | Loading screens. |
| `PLAYER_EQUIPMENT_CHANGED`, `LEARNED_SPELL_IN_SKILL_LINE`, `BARBER_SHOP_OPEN`, `HEARTHSTONE_BOUND`, `SCREENSHOT_SUCCEEDED` | `Tracker.lua` | Character counters, one per event. |
| `CHAT_MSG_LOOT`, `CHAT_MSG_SKILL`, `CHAT_MSG_COMBAT_FACTION_CHANGE`, `TRADE_SKILL_ITEM_CRAFTED_RESULT`, `CHAT_MSG_SYSTEM` (duel texts) | `Tracker.lua` → `Messages.lua` | Items looted (by quality), skill-ups, reputation, items crafted (`data.quantity`), duels. |
| `LOOT_READY`, `LOOT_OPENED`, `LOOT_SLOT_CLEARED`, `LOOT_CLOSED`, `CHAT_MSG_CURRENCY` | `Tracker.lua` | Loot windows and fishing catches (`IsFishingLoot`): the first of ready and opened counts, once until the loot closes (with auto loot `LOOT_OPENED` may not fire). Currency rewards (messages counted, not read). Chests and boxes opened (each GUID once) and reopened (every later opening of a remembered GUID; `gathered` keeps the last 20 objects under `containersOpened` and the last 20 items under `uniqueContainers`): a loot whose source is a `GameObject` (chests, quest objects) or an `Item` (lockboxes, clams) that no gathering or disenchanting cast took and that isn't fishing. The source is remembered when it can first be read (auto loot may empty the slots before the cast arrives); decided at `LOOT_CLOSED`, because the cast can come after the loot. `CHAT_MSG_OPENING` isn't used: the game doesn't send it for the player's own chests. Chests left with loot: for a `GameObject` source that counts as opened, the slots that still hold something (`LootSlotHasItem`, without the locked ones from `GetLootSlotInfo`; a slot `LOOT_SLOT_CLEARED` named is empty) are counted while the loot is open. Closed with any left: +1, and its GUID goes in `CountlessCharDB.chestsLeft` (last 20); closed empty while on that list: -1. Gathering: a mining, herb gathering or skinning cast (`UNIT_SPELLCAST_SUCCEEDED`, by rank spell ID or name) followed within 3 s by its loot counts the loot's source (`GetLootSourceInfo`: a `GameObject` for veins and herbs, a `Creature` for skinning) once, whether the cast or the loot comes first; `LOOT_CLOSED` drops an unused cast; the last 20 of each kind are kept in `CountlessCharDB.gathered`. A secret spell ID or GUID (restricted fights) counts nothing. |
| `hooksecurefunc("RollOnLoot")`, `START_LOOT_ROLL` | `Tracker.lua` | Need, greed, disenchant and pass (rollType 1, 2, 3, 0). One count per roll ID: choosing again (after cancelling the bind-on-pickup dialog) replaces the first choice; `START_LOOT_ROLL` forgets an ID that is used again. |
| `hooksecurefunc("JumpOrAscendStart")` + `IsFalling`, `IsSwimming`, `IsFlying`, `UnitOnTaxi`, `UnitInVehicle` | `Tracker.lua` | Jumps: a key press counts only from the ground (not in the air, in water, on a flight path or in a vehicle; `IsFlying` is a guard only, Forever has no flying mounts). Holding the key counts what the game reports per press (check 70). |
| `LOOT_HISTORY_UPDATE_DROP`, `C_LootHistory.GetSortedInfoForDrop` | `Tracker.lua` → `LootRolls.lua` | Fires many times per drop; counted once when finished. Secret fields: tried again on the next event. A drop is one table read, nothing else. |
| `CHAT_MSG_SYSTEM` + `RANDOM_ROLL_RESULT`, `UnitName` | `Tracker.lua` → `Rolls.lua` | The player's own `/roll` results (first name or "First Surname"); secret messages skipped. One pattern match per system message, no allocation unless it's a roll. |
| `hooksecurefunc("DeleteCursorItem")` | `Tracker.lua` | Items destroyed (the delete itself, not the confirm dialog). |
| `PLAYER_MOUNT_DISPLAY_CHANGED` + `IsMounted`, `UnitOnTaxi` | `Tracker.lua` | Mounts summoned (not mounted → mounted, not on a flight path). |
| `LOSS_OF_CONTROL_ADDED` (unit `"player"`) | `Tracker.lua` | Times crowd-controlled. |
| `PLAYER_DEAD`, `PLAYER_ALIVE` + `UnitIsGhost`, `RESURRECT_REQUEST` | `Tracker.lua` | Deaths in instances and per zone, per level (`deathLevels`) and per subzone (`deathSubzones`, "Subzone, Zone", names in the client's language), the log of the last 20 deaths (after the resent-death check), spirit releases (only after a death seen this login), resurrections offered. |
| `ENCOUNTER_END` | `Tracker.lua` | Boss fights, won (`success == 1`) or lost. |
| `LFG_PROPOSAL_SUCCEEDED`, `LFG_COMPLETION_REWARD`, `READY_CHECK` | `Tracker.lua` | Dungeon finder groups and completions, ready checks. |
| `GROUP_JOINED`, `PARTY_INVITE_REQUEST`, `TRADE_SHOW`, `CHAT_MSG_WHISPER`, `CHAT_MSG_BN_WHISPER`, `CHAT_MSG_WHISPER_INFORM`, `CHAT_MSG_BN_WHISPER_INFORM`, `CHAT_MSG_GUILD`, `TRADE_CLOSED`, `UI_INFO_MESSAGE` | `Tracker.lua` | Groups, invites, trade windows (completed when `UI_INFO_MESSAGE` is `ERR_TRADE_COMPLETE`, otherwise cancelled one second after `TRADE_CLOSED`; one table per trade guards against `TRADE_CLOSED` firing twice), whispers received and sent, own guild messages (sender GUID, arg 12, must be readable and the player's). Messages are counted, never read or stored. |
| `GetPVPLifetimeStats` | `GameStats.lua` | Honorable kills (the game's lifetime number), read with the statistics. |

## Inspecting another player

`InspectButton.lua` puts a "Stats" button under the bottom left of `InspectFrame` once
`Blizzard_InspectUI` has loaded (`ADDON_LOADED`). It remembers the GUID the window shows (on its
`OnShow`, and on `INSPECT_READY` for the window's own unit), so a later target change can't swap
the player: it then looks for another unit token (`UnitTokenFromGUID`) or says to target them
again.

`/cl inspect` or `/cl compare` (target a player) or the window's "Inspect target"
button (top right, enabled with another player targeted, updated on `PLAYER_TARGET_CHANGED`) calls `ns.CompareWith("target")`. It refuses (with a chat line) a
non-player, yourself, combat, a unit
`CanInspect` refuses, and while Blizzard's own achievement comparison is shown
(`AchievementFrameComparison:IsShown()`; the game has one comparison at a time). Otherwise it
calls `SetAchievementComparisonUnit`, registers `INSPECT_ACHIEVEMENT_READY` and waits up to 5 s.
When the event arrives with the asked-for GUID (Blizzard's window fires it too, for its own
comparisons), it reads every statistic with `GetComparisonStatistic` into `ns.compared = { guid,
name, class, time, game, char }`, clears the game's comparison and opens the window on it. No
range limit was seen (step 0, 2026-12-21). Never saved: `ns.compared` lives until the window closes (Escape too, not Alt+Z, which hides
the whole interface; a request still waiting is dropped, `ns.CancelInspect`) or `/reload`, so
`CountlessDB` never holds another player's data. `ns.LookupChar(ns.COMPARED_KEY)` returns
`ns.compared.char`, a character with only a `game` table, so the window's usual reading
(`ns.GetStat`, `ns.HasValue`) shows `--` for everything the game has no statistic for. It isn't
part of "All characters". The picker lists it under "Inspected (this session)"; its Remove button
becomes "Stop inspecting"; the picker button reads "Inspecting: <name>", the Dashboard heading asks
"How many times did <name>...?" without the Hardcore teaser; rows don't expand; a row's tooltip adds "You: <your value>".

While the inspected player is shown, only `ns.IsInspectable` metrics (a statistic ID, or the boss
kills) are listed and searched. A category without any is greyed and ignores clicks, and if it
was open the Dashboard is shown instead. The Dashboard has its own picks,
`settings.inspectSummary`, and hides "Countless in numbers".

## Movement samples (Circles run, distance, time moving)

From `PLAYER_STARTED_MOVING` until the first sample after `PLAYER_STOPPED_MOVING`, a
`C_Timer.After` chain reads `UnitPosition("player")` and `GetPlayerFacing()` every 0.25 s (one
chain at a time; none on a flight path) and passes them to `ns.CircleSample`. Nothing runs while
standing still, and a sample creates no tables. Unreadable values (nil inside instances, or
secret) forget the circle being run and end the chain until the next `PLAYER_STARTED_MOVING`,
so inside an instance it costs one read per start. A circle: the facing has turned a net 360° on samples
where the character moved at least 0.5 yards, it stayed within 30 yards of where the circle
started, is back within 10 yards of that spot, and took at most 30 seconds. A gap of over 2 s
between samples or a new map ID starts over and ends the streak (on Forever the map ID is always
0, check 7, so in practice the gap does it: a loading screen takes longer than 2 s). Stats: `circlesRun` (sum) and
`circlesInARow` (max).

The same samples feed `Movement.lua` (PR #48): the way of travelling is read
per sample (`TravelWay`: flight path, vehicle, mounted, swimming, on foot, in that order), the
step since the last sample is added to `distanceOnFoot` / `distanceMounted` / `distanceSwimming` /
`distanceInVehicles` / `distanceFlown` unless it was faster than the way allows (15 yd/s on foot or
swimming, 40 mounted or in a vehicle, 150 on a flight path: teleports and walking on a moving
boat or zeppelin are dropped), and the way's timer runs (`timeOnFoot`, `timeRiding`,
`timeSwimming` through `ns.SetTimer`; none for flight paths and vehicles). `PLAYER_STARTED_MOVING`
starts the timer for the way at that moment (in an instance, where the samples stop, that's the
only reading), `PLAYER_STARTED_MOVING` also takes a distance sample when the old chain is still pending (a stop and a start within 0.25 s), `PLAYER_STOPPED_MOVING` takes a last sample (so a short move counts), stops the
three timers and forgets the last position (a boat may carry a standing player), and
`PLAYER_LEAVING_WORLD` / `PLAYER_ENTERING_WORLD` stop and forget too. After a loading screen in the middle of a move, the times start again only once a sample sees another position: the stop event may never come (🎮). Flight paths have their own chain
(`SampleFlight`): one sample a second from the flight timer's start until one sample after it
stops, feeding `distanceFlown` only, never Circles run. Worked out when shown (`compute`): `distance`
(the five added up), `steps` (distance on foot over 2.4 yards, `ns.MOVE.STRIDE`), `timeStanding` (time logged in
since `sinceTime.timeOnFoot`, minus the three moving times and the flight time since
`stats.movementFrom`, the flight timer's value when movement counting started; never below 0; time in vehicles has no timer and counts as standing still, which the tooltip says).
Cost: about 2.4 µs per sample in a plain Lua run (no tables per sample), 4 samples a second only
while moving; the in-game measure is check 99.

## Time played

"Time logged in" shows the character's /played total once the character has logged in with
this version: `Tracker.lua` calls `RequestTimePlayed()` once per login and stores
`TIME_PLAYED_MSG`'s total in `game.sessionTime`, so it's shown like a game statistic (WoW logo;
the tooltip says "from /played" via the metric's `gameSource`, and has Countless's own count).
`ns.FlushSession` adds the time since the total arrived, so it stays live in the window and is
current at logout; `CountlessCharDB.playedAt` records when, so after a `/reload` the saved
total carries on without asking again (only if it was saved during this login). Characters
that haven't logged in since show Countless's own count.

The answer prints the /played line in chat once per login. Muting the chat frames for it
(unregistering `TIME_PLAYED_MSG` on them, then registering it again) left a typed /played
printing nothing in game (Forever 1.60.1), so the chat frames are left alone.

## Window art

The window reuses the game's Achievements window art by path (`Interface\AchievementFrame\UI-Achievement-*`),
with the sizes and texture coordinates of `Blizzard_AchievementUI.xml` (Retail source): `WoodBorder`
(backdrop edge, only with `BackdropTemplate`), `MetalBorder-Left/-Top/-Joint`, `WoodBorder-Corner`,
`Parchment` and `AchievementWatermark` (left), `Category-Background/-Highlight` (category buttons),
`StatsBackground` (right), `Stat-Buttons` (section banners and the light/dark row stripes),
`PlusMinus` (expand toggle), `RecentHeader` (title banner). The rock background is the atlas
`UI-Background-Rock-Brown` if `C_Texture.GetAtlasInfo` knows it, else a dark brown colour. A
missing file draws nothing; it doesn't error. None of this window art ships with the addon (only `Media/icon.tga` does).

Expanded stats (`expanded[metric id]`) last until `/reload`; they're not saved. With only one
character there is nothing to compare, so only rows with their own `details` (rolls, levels,
deaths, spells, ...) open. Those rows are built only while open: the window redraws every second.

In the window, a row whose value came from the game shows the World of Warcraft logo after
its name (`Interface\Glues\Common\Glues-WoW-Logo`, 28x14, a game texture referenced by path);
the tooltip's "Lifetime" line carries the same logo.

The game's statistics are also read when the window opens. A statistic that reads `--` never
erases a value read before. Where the game has a value for a metric, it's shown instead of
Countless's own count (a lifetime number); the tooltip shows Countless's count and since when.

Values that can be secret on Forever (money, XP, zone and instance names) go through
`ns.IsReadable` and are skipped when secret.

## Globals

`CountlessDB`, `CountlessCharDB`, `SLASH_COUNTLESS1`, `SLASH_COUNTLESS2`. Listed in `.luacheckrc`.
Named frames (globals made by `CreateFrame`): `CountlessWindow` (in `UISpecialFrames`, so
Escape closes it), `CountlessWindowScrollFrame` (older scroll templates need a name) and
`CountlessWindowSearchBox` (likewise for the search box template).

## Search and empty stats

**No value** (`ns.HasValue`): the stat shows `--`. That is a game-only statistic the game has
no value for, or a stat Countless hasn't started counting for the character (no `since`
entry: it hasn't logged in since the stat was added; for all characters, none has). A stat
Countless counts and that never happened shows 0, which is a value.

The search box (`SearchBoxTemplate` if `DoesTemplateExist` knows it, else a plain `EditBox`
with its own "Search" hint) matches its text, lowercased and trimmed, as plain text against
stat, section and category names. A section or category match shows all its stats. While
it has text, the right side shows the matches from every category under "Category: Section"
banners and no category button is lit. Clicking a category clears it. The text isn't saved.

"Hide stats with no value" (`settings.hideEmpty`, off by default) hides those rows, and the
per-character rows without a value under an expanded stat. A section with nothing left
loses its banner. With no rows at all, one grey line says why ("No stats match", "No
matching stats have a value yet", "No stats with a value yet").

## Category list and character menu

The category buttons sit in a clipping `ScrollFrame` between the search box and the checkbox
(`ns.CategoryScrollRange`): when more categories than fit are added, the list scrolls with the
mouse wheel and never covers the checkbox. Clicking a category also scrolls the stats to the
top. The character menu shows at most 16 rows; longer menus scroll with the mouse wheel or the
arrows at its right (the game's scroll-bar arrow art by path), and it opens scrolled so the
viewed character is in sight.

## Window refresh

The window redraws when it opens, on every category or character switch, and once a second
while it's open (`C_Timer.After` loop, stopped when it closes), so session time and gold stay
current. Each redraw first adds the session time so far (`ns.FlushSession`). Nothing in
`Tracker.lua` knows about the window.

## Known issues

- Every login prints the /played line in chat (the answer to Countless's request).
- A `/reload` before that answer arrives asks again, so the line prints once more.
- After a `/reload` as an unreleased corpse, if the character is resurrected and no event says
  so, the next death isn't counted (the first `PLAYER_DEAD` after that reload is taken for the
  game resending the old one).
- A corpse run is recognised by the instance's ID, which is the same for every run of that
  dungeon: dying, releasing, being resurrected by the spirit healer and coming back much later
  without any loading screen in between still counts as a corpse run.
- Session time is added at logout and `/reload`. After a crash, the time since the last of
  those is lost.
- A `/reload` during combat loses that fight (its start time is gone).
- XP that crosses more than one level in one update is undercounted.
- Circles run counts nothing where the game hides position or facing. Outdoors and on flight
  paths both are readable (check 7, 2026-12-19); in fights and inside instances still to check
  (check 7).
- `/roll` results the game hides from addons (secret messages, e.g. possibly in combat or in a
  dungeon: checks 71–74) aren't counted. Loot rolls are counted from the loot history
  (`LootRolls.lua`).
- Zone and instance names are in the client's language; switching language starts new entries.
- Boss kills are found by their English statistic names ("<Boss> kills (<Instance>)"); other
  client languages get no boss list.
- The game's money statistics are parsed from their coin icons (Forever's format, build 71427);
  plain "gold silver copper" numbers are a fallback.
