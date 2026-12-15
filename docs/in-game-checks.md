# In-game checks

Copy-paste commands for the open checks in `docs/metrics-catalogue.md` ("Needs in-game
verification"). They answer roadmap "Next" step 1. Every `/run` line fits in the chat box (under
255 characters). The hooks and test frames they create only last until `/reload`.

Every function used below is ✅ or 🆕 in the ForeverAPI reference (`d7ba56e`). Write the
answers in the "Result" lines, or paste the chat output back to the agent. Confirmed facts then
go into `../wow-addon-kit/flavors/forever/findings.md` too.

Start with the build number, so the results can be dated:

```
/dump GetBuildInfo()
```

Result (2026-12-15): `1.60.1`, build `71427`, `Dec 10 2026`, interface `16001`.

## 1. Blizzard's statistics

Open the Achievements window (`Y`), Statistics tab. Are the numbers filled in (deaths, quests,
gold looted, ...), or all `--` / `0`?

```
/dump GetStatistic(60)
/run local c=GetStatisticsCategoryList() print(#c, GetCategoryInfo(c[1]))
```

Result (build 71427): the Statistics window exists. Some stats show numbers, many `--`,
including every money stat. `GetStatistic` reads **52 of 197** stats with a value on this
character, money included (the window just doesn't show those). The full list, with IDs and the
command that lists them: `docs/game-statistics.md`.

Still open: the exact money text (coin icons, or plain numbers?):

```
/dump GetStatistic(328)
```

Result (build 71427): coin icons. `/dump` showed `30| 86| 86|` and `#GetStatistic(328)` is 144,
exactly the length of `30|TInterface\MoneyFrame\UI-GoldIcon:0:0:2:0|t 86|T…SilverIcon…|t 86|T…CopperIcon…|t`
(the game's coin text), and the icons render in chat. Note: the chat box turns a typed `|` into
`||`, so a `/run` can't search for `|` by typing it; use `string.char(124)`.

Icon for values from the game: `Interface\Glues\Common\Glues-WoW-Logo` shows in chat
(build 71427), and is the one picked. Shown with:

```
/run for _,x in ipairs({"Glues\\Common\\Glues-WoW-Logo","Glues\\MainMenu\\Glues-BlizzardLogo"})do local t="\124TInterface\\"..x print(x:match("[^\\]+$"),t..":16\124t",t..":24:48\124t")end
```

## 2. Jumps

```
/run hooksecurefunc("JumpOrAscendStart",function() print("jump","falling",IsFalling(),"swim",IsSwimming(),"fly",IsFlying(),"mount",IsMounted()) end)
```

Then try each of these, and note what's printed:

- one normal jump on the ground,
- press jump again while in the air,
- hold the jump key down,
- jump while swimming,
- press jump on a flying mount (ascend), on the ground and in the air.

What we want to learn: does a real jump print `falling false`, and do the other cases print
something that tells them apart?

Result:

## 3 and 4. Chat message formats, and when messages are secret

This prints every system, loot, money, skill, XP and reputation message, or `SECRET` when the
game hides the text from addons:

```
/run local f=CreateFrame("Frame") for _,e in ipairs({"SYSTEM","LOOT","MONEY","SKILL","COMBAT_XP_GAIN","COMBAT_FACTION_CHANGE"}) do f:RegisterEvent("CHAT_MSG_"..e) end f:SetScript("OnEvent",function(_,e,m) print(e,issecretvalue(m) and "SECRET" or m) end)
```

Then:

- `/roll` out of combat, `/roll` in combat, and `/roll` inside a dungeon,
- loot an item and some money, alone and in a group,
- kill something that gives XP, gain reputation, get a profession skill-up.

And the format strings the messages are built from:

```
/run for _,k in ipairs({"RANDOM_ROLL_RESULT","LOOT_ITEM_SELF","LOOT_ITEM_SELF_MULTIPLE","YOU_LOOT_MONEY","LOOT_MONEY_SPLIT"}) do print(k,_G[k]) end
/run for _,k in ipairs({"COMBATLOG_XPGAIN_FIRSTPERSON","FACTION_STANDING_INCREASED","SKILL_RANK_UP"}) do print(k,_G[k]) end
```

Result:

## 5. Hearthstone spell ID

```
/dump C_Spell.GetSpellInfo(8690)
/run local f=CreateFrame("Frame") f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED","player") f:SetScript("OnEvent",function(_,_,_,_,id) print("cast",issecretvalue(id) and "SECRET" or id) end)
```

Then use the hearthstone, and cast a spell in and out of combat. Which IDs print, and are any
`SECRET`?

Result:

## 6. Damage meter

```
/dump C_DamageMeter.IsDamageMeterAvailable()
/dump C_CVar.GetCVar("damageMeterEnabled")
/run local f=CreateFrame("Frame") f:RegisterEvent("PLAYER_REGEN_ENABLED") f:SetScript("OnEvent",function() local s=C_DamageMeter.GetCombatSessionFromType(1,0) local t=s and s.totalAmount print("fight",issecretvalue(t) and "SECRET" or t) end)
```

Then fight something, **with the game's damage meter window turned off** (the default). After
each fight a `fight` line prints the fight's total damage. A number is
what we want; `nil` means the game keeps no data while its meter is off; `SECRET` means the
numbers aren't readable yet at that moment. If you can, repeat with the damage meter turned on.

Result:

## 7. Position (distance travelled)

```
/dump UnitPosition("player")
```

Outdoors, then inside a dungeon. Four numbers outdoors means distance can be measured there.

Result:

## 8. Flights

At a flight master:

```
/run hooksecurefunc("TakeTaxiNode",function(i) print("taxi",i) end)
/dump FlightMapFrame and FlightMapFrame:IsShown(), TaxiFrame and TaxiFrame:IsShown()
```

Run the `/dump` while the flight map is open: which of the two windows is it? Then take a
flight: does `taxi` print?

Result:

## 9. Emotes

```
/run hooksecurefunc(C_ChatInfo,"PerformEmote",function(e,t) print("emote",e,t) end)
```

Then `/dance`, `/hug` with a target, and an emote from the emote menu. Does `emote` print for
each?

Result:

## Feature test (PRs #4, #6, #8, #9)

The numbered list the owner tests on `feat/game-statistics`. Build 71427.

| # | Check | Result |
|---|---|---|
| 1–3 | Ledger icon on the minimap, Titan Panel and the AddOns list | OK (2026-12-15) |
| 4–12 | Window: `/cl` and minimap toggle, X and Escape close, position kept over `/reload`, 9 categories, scrolling, "counted since" and zones tooltips | OK (2026-12-15) |
| 13–16 | Live session time, alt in the picker, "All characters" sum, two-click remove | OK (2026-12-15) |
| 17–28 | Counting: logins/reloads, gold, zones, fights, quests, instances (enter, reload inside, re-enter), level-up XP, deaths | open |
| 29–34 | Game statistics: kills, money, consumables match the game; logo only on game values; Deaths and bosses tooltips | open |
