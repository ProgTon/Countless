# Game statistics on Forever

The statistics the game itself keeps (Achievements → Statistics), as addons read them with
`GetStatistic(id)`. One character, client 1.60.1 build 71427, 2026-12-15: **52 of 197** had a
value; the other 145 returned `--` (not tracked by the server, or never happened). Other
characters may have values in other stats.

Listed with:

```
/run local n,f=0,0 for _,c in ipairs(GetStatisticsCategoryList())do for i=1,GetCategoryNumAchievements(c)do local d,m=GetAchievementInfo(c,i)if d then n=n+1 local v=GetStatistic(d)if v~="--"then f=f+1 print(d,m,v)end end end end print(f,"of",n)
```

Notes:

- Money stats (marked 💰) printed as `gold silver copper` numbers, e.g. `30 86 86` = 30g 86s 86c:
  the coin icons were lost when the chat text was copied. The real string has the game's coin
  icons (`docs/in-game-checks.md` check 1, kit `findings.md`); `ns.ParseStatistic` reads both.
- The Statistics window shows `--` for money stats that `GetStatistic` returns values for: the
  window doesn't show money, the data is there (check 30 matched Countless with `GetStatistic`,
  2026-12-19).
- Some values carry a name: `1363 (Humanoid)`, `1 (Portal to Darnassus)`.
- Killing blows and kills are here, though addons can't count them (the combat log is closed).

| ID | Statistic | Value |
|---|---|---|
| 64222 | Times camped | 16 |
| 107 | Creatures killed | 2966 |
| 1337 | Different creature types killed | 8 |
| 1336 | Creature type killed the most | 1363 (Humanoid) |
| 108 | Critters killed | 17 |
| 328 | Total gold acquired 💰 | 30 86 86 |
| 753 | Average gold earned per day 💰 | 93 54 |
| 333 | Gold looted 💰 | 5 61 68 |
| 326 | Gold from quest rewards 💰 | 9 36 55 |
| 330 | Auction purchases | 22 |
| 331 | Most expensive bid on auction 💰 | 1 5 24 |
| 921 | Gold from vendors 💰 | 15 88 63 |
| 1146 | Gold spent on travel 💰 | 1 11 81 |
| 1148 | Gold spent on postage 💰 | 77 40 |
| 334 | Most gold ever owned 💰 | 15 50 18 |
| 1524 | Cooking skill | 120 |
| 1745 | Cooking Recipes known | 34 |
| 281 | First Aid skill | 50 |
| 1748 | First Aid Manuals learned | 10 |
| 63570 | Edwin VanCleef Kills (Deadmines) | 1 |
| 63571 | Rath'mael Kills (Ruins of Lordaeron) | 2 |
| 1092 | Archmage Arugal kills (Shadowfang Keep) | 1 |
| 6137 | Aku'mai kills (Blackfathom Deeps) | 1 |
| 345 | Health potions consumed | 12 |
| 922 | Mana potions consumed | 3 |
| 923 | Elixirs consumed | 1 |
| 346 | Beverages consumed | 37 |
| 347 | Food eaten | 100 |
| 1537 | Highest Mining skill | 153 |
| 3216 | Smelting Recipes learned | 18 |
| 1541 | Highest Skinning skill | 208 |
| 1487 | Total Killing Blows | 2068 |
| 1488 | World Killing Blows | 1842 |
| 1489 | Continent with the most Killing Blows | 1519 (Eastern Kingdoms) |
| 529 | Most factions at Honored or higher | 2 |
| 1466 | Most Alliance factions at Exalted | 4 |
| 931 | Total factions encountered | 9 |
| 932 | Total 5-player dungeons entered | 13 |
| 1197 | Total kills | 2983 |
| 1198 | Total kills that grant experience or honor | 2543 |
| 60 | Total deaths | 3 |
| 98 | Quests completed | 291 |
| 95 | Average quests completed per day | 291 |
| 94 | Quests abandoned | 5 |
| 1199 | Professions learned | 2 |
| 1201 | Professions at maximum skill | 2 |
| 1200 | Secondary skills at maximum skill | 2 |
| 1202 | Weapon skills at maximum skill | 5 |
| 349 | Flight paths taken | 51 |
| 350 | Mage Portals taken | 1 |
| 1339 | Mage portal taken most | 1 (Portal to Darnassus) |
| 353 | Number of times hearthed | 20 |
