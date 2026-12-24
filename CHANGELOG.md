# Changelog

All notable changes to **Countless** are documented in this file.

## [Unreleased]

### Added

- Mail (Social): mails sent, who you mailed (this character to a name, at most 200), gold mailed,
  cash on delivery mails and items mailed. Counted when the game confirms the mail or the
  postage leaves your purse. Names stay on your computer.
- Durability points lost and items broken (Deaths > Coming back). Repairs and changing gear don't
  count.
- Loot rolls (Rolls): need and greed rolls and how many you won, your 1s and 100s and the
  average loot roll; Need and Greed open to groups of ten. Counted once when the roll is over;
  passes stay under Loot. Loot rolls are included in All rolls.
- Movement: distance travelled (Travel): on foot, mounted, swimming, in vehicles and on flight
  paths, the total and estimated steps; time on foot, riding and swimming, and time standing
  still (Time). Worked out from where you are a few times a second while you move; not counted
  where the game hides your position (dungeons), and teleports are left out. Boats, zeppelins
  and the tram aren't counted. Counted from now on.
- Activity counters: emotes used, and how many different ones (hover for each, shown as /dance),
  messages said and yelled, spells cast and targets selected (Combat), places visited (Travel: the
  area names inside zones, in your client's language), and Countless's own count of quests
  abandoned and times hearthed next to the game's numbers. Counted from now on.
- Loot and skills: items looted (Loot) and by quality, fishing catches; skill-ups (opens by
  skill, weapon skills too), items crafted and reputation gained and lost (opens by faction)
  under Character; duels and duels won under Combat. Counted from now on. Skill, faction and
  quality names show in your client's language. A few skill-ups may be missed: the game hides
  some messages in combat.
- Damage and healing (Combat): damage done, most damage in one fight, overkill, damage by spell
  (opens to your biggest 100 spells), healing done, damage absorbed, damage taken, avoidable
  damage taken, spells interrupted and dispels, from the game's own damage meter. Counted from now
  on; the numbers may include or leave out pets.
- Death details (Deaths): the levels and places you died in, and "Last deaths", your last 20
  deaths with level, place and date (click the row to open it; with all characters selected
  it merges them, newest first, with the name). Counted from now on. Places are in your client's
  language.
- Where your gold goes and comes from (Wealth): gold spent on repairs, at vendors, on training
  and at the auction house; gold from auction sales and from mail; gold given and received in
  trades. Each change of money counts for at most one of them, so they never add up to more
  than Gold earned and Gold spent. Counted from now on.
- Time stats (Time category): time per level, time dead, AFK, resting, in instances, mounted
  and on flight paths. Click "Time per level" to see each level, and hover a level to compare
  your characters on it. Counted from now on; levels before Countless was installed are missing
  from "Time per level" (except the one you're on, which takes the game's own number).
- A "Coming next" page at the bottom of the category list: the stats planned next, and where to
  send a stat request or a bug report. Addresses sit in boxes you can click and copy with
  Ctrl+C.
- A greyed-out **Hardcore** category with a tooltip about what's coming, and a countdown line on
  the Summary page until Hardcore starts on February 4. The window is a little taller to fit
  both.
- Compare with another player: target a player and type `/cl compare`, or pick "Compare with
  target" at the bottom of the window's character menu. The window shows their game statistics
  (deaths, quests, kills, gold, flights and the rest the game keeps) as "Compared: <name>", with
  `--` where the game has no statistic; hover a stat to see yours. Not saved: gone after `/reload`.
  Boss kill statistics still need an English client.
- Stats that depend on the client language say so in their tooltip: "Different bosses killed"
  only works in an English client (and says so in red in other languages); zone and instance
  names (Zones visited, Zones died in, Instances) are in the client's language. The
  README lists them too.
- When you play: days played, hours of the day and weekdays, each with the time played (Time →
  When you play; hover for the most played). Compare characters by expanding the row.
- Each stat's tooltip says how much of the character's played time it has been counted for,
  e.g. "counted since 16 Dec 2026, 20:53 (50% of played time)". Stats added in a later version
  count from that version, so their share starts lower.
- A Summary page, the first thing the window shows: up to 8 stats you choose as large tiles
  (right-click any stat to add it, right-click a tile to remove it, click a tile to open its
  category), and how many unique stats Countless counts, how many it counts itself and how many
  come from the game.
- Rolls: a new category for your `/roll` results. Rolls of 1-100: how many, the average, 1s,
  100s and 77s, and how often each number came up (click "Different numbers rolled"). Other
  ranges (`/roll 1000`, `/roll 5-5`, ...) get a row each with their average, highest and lowest.
  Works in every client language. Only your own rolls.
- Jumps: counts every jump from the ground (Travel → Movement). Presses in the air, in water,
  on a flight path and in a vehicle don't count.
- Circles run: counts how many times you run in a circle, and the most circles in a row
  (Travel → Movement). Turning on the spot and strafing don't count. Outdoors only: the game
  hides position and facing inside dungeons.
- First version: `/countless` (or `/cl`) command, saved settings, minimap button and Titan Panel support.
- A search box in the stats window: type part of a stat's name to see matching stats from
  every category. A section or category name shows all of its stats.
- "Hide stats with no value" checkbox in the window, saved across logins. It hides stats that
  show `--`; a 0 still shows (no deaths is a number too).
- A stat Countless hasn't started counting on a character (one that hasn't logged in since the
  stat was added) shows `--` instead of 0.
- Level-ups shows a lifetime number for every character: its level − 1, with the WoW logo. The
  tooltip gives Countless's own count too.
- More stats, per character: loading screens, spells learned, gear slots changed, barber shop
  visits, hearthstone bound, screenshots, times camped; loot windows opened, things opened
  (lockboxes and the like), currency rewards, need/greed/disenchant rolls and passes, items destroyed; mounts
  summoned; longest fight, times crowd-controlled, honorable kills (from the game); deaths in
  instances, zones died in, spirit releases, resurrections offered; dungeon finder groups and
  completions, ready checks, boss fights won and lost; groups joined, group invites, whispers
  received and sent, guild messages sent (counted only, never stored), trade windows opened, trades completed and cancelled. New Loot and Social categories.
- An icon (an open ledger with a bar chart) for the minimap button, Titan Panel and the AddOns list.
- Counts, per character: logins, UI reloads, level-ups, experience gained, gold earned and spent,
  most gold owned, zone changes and zones visited, fights and time in combat, deaths, quests
  accepted and completed, instances entered (and which), time logged in and longest session.
- A stats window that looks like the game's Achievements > Statistics window: bronze category
  buttons on parchment on the left, banner headers and striped rows on the right.
  Show this character, another one, or all characters together (records show whose they are).
  Click a stat to compare it across characters: each character's value, highest first.
  Hover over a stat to see since when it's been counted, and for lists such as zones the top
  entries. Remove characters you no longer play. Opens with `/countless`, `/cl` or the minimap
  button; Escape closes it.
- Shows the game's own lifetime statistics where it keeps them, including from before Countless
  was installed: kills, killing blows, bosses, gold looted, flights, hearthstones, quests
  abandoned, food and potions (new Consumables category). Where Countless counts the same thing
  (deaths, quests completed, most gold owned), the game's number is shown and Countless's own
  count is in the tooltip. A small World of Warcraft logo marks every value that comes from the
  game.
- "Time logged in" shows each character's full /played time once you've logged into it with
  Countless. It's read at login, so the /played line shows in chat once per login.
- "Corpse runs back in" (Dungeons and raids): going back into an instance after dying in
  it and releasing outside. It no longer counts as entering the instance again.

### Changed

- New description in the AddOns list: "How many times did I...? Counts everything your
  characters do, from jumps to rolls of 1 and 100."

### Fixed

- A death is counted once. Logging in or reloading while dead no longer counts it again.
- Characters with the same first name no longer share (and overwrite) each other's stats. Each
  character is now saved under its own ID, so a new character never gets the stats of a
  deleted one with the same name. Stats saved before this go to the first of them to log in.
  The window shows first name and surname with the ruleset in parentheses, e.g.
  "Plutonius Forever (Normal)", and the level when two characters share both. The character
  menu groups characters under their ruleset.
- A death right after a resurrection is always counted, in combat or not, even if the game
  didn't say the character was alive again.
- The zone you log in to counts as one visit, not 0.
- "Time logged in" no longer stays stuck when you `/reload` right after logging in, before the
  /played answer arrives: Countless asks again (one more /played line in chat).
- Clicking a category shows it from the top, not at the old scroll position.
- The character menu stops at 16 rows and scrolls (mouse wheel or the arrows), so it no longer
  runs off the screen with many characters.
- The category list stops above "Hide stats with no value": if more categories are added than
  fit, the list scrolls with the mouse wheel instead of covering the checkbox.

## Build history before 1.0.0

How Countless was put together before its first release: every merged pull request, newest first,
with the date it was merged (Swedish time) and its number. What the addon does is described above.

- 2026-12-23 (#55) Count all emotes, clearer stat texts, and fixes from the repo review
- 2026-12-23 (#54) Remaining stats merged; first release planned as 1.0.0
- 2026-12-23 (#50) Count mails sent and durability lost
- 2026-12-23 (#49) Count loot roll results
- 2026-12-23 (#48) Distance by way of travelling, time moving and standing, steps
- 2026-12-23 (#47) Emotes, says and yells, spells cast, targets and places visited
- 2026-12-23 (#46) Items looted, fishing, skill-ups, crafting, reputation and duels
- 2026-12-23 (#45) Damage, healing and more from the game's damage meter
- 2026-12-23 (#53) Check 64 (language note) passed on 2026-12-21
- 2026-12-23 (#52) Keep the Coming next list in step with the roadmap
- 2026-12-23 (#51) Plan counting t-bags
- 2026-12-22 (#44) Bring roadmap, release notes and catalogue in line with what's built
- 2026-12-22 (#43) Record passed checks and drop the ones automated tests prove
- 2026-12-22 (#42) Link the CurseForge page on Coming next
- 2026-12-22 (#41) Death details (levels, places and the last 20 deaths)
- 2026-12-22 (#40) Where gold goes and comes from (repairs, vendors, training, auctions, mail, trades)
- 2026-12-22 (#39) Time per level and time dead, AFK, resting, in instances, mounted, on flights
- 2026-12-22 (#38) Hardcore teaser, greyed-out Hardcore category and Coming next page
- 2026-12-22 (#37) Plan a Coming next page with feedback links
- 2026-12-21 (#36) Plan a Hardcore teaser and disabled category
- 2026-12-21 (#35) Plan a Hardcore category
- 2026-12-21 (#34) Leftovers after the /roll and compare merges
- 2026-12-21 (#31) Compare with another player's game statistics
- 2026-12-21 (#30) Count /roll results in a Rolls category
- 2026-12-21 (#33) PR template and a release step for status
- 2026-12-21 (#32) Bring docs in line with what's built and tested (2026-12-21)
- 2026-12-21 (#29) No flying mounts on Forever, drop that jump check
- 2026-12-21 (#28) Count jumps from the ground
- 2026-12-21 (#26) Stat ideas inbox (other players' statistics)
- 2026-12-21 (#27) Plans after the 2026-12-21 merges and the 2026-12-19 test run
- 2026-12-21 (#21) Say which stats depend on the client language
- 2026-12-21 (#25) Bring the roadmap up to date with decisions and check results
- 2026-12-21 (#23) Coverage of played time, when you play, login history
- 2026-12-21 (#22) Summary page with chosen stats and metric counts
- 2026-12-21 (#20) Count circles run and the most in a row
- 2026-12-21 (#19) Review findings (corpse runs, deaths after a resurrection, menu and category list)
- 2026-12-21 (#18) Search box and hide-empty-stats toggle in the window
- 2026-12-21 (#15) Count rare events (batch B)
- 2026-12-19 (#13) Plan tracking every catalogue stat
- 2026-12-17 (#17) Add the "How many times did I...?" tagline
- 2026-12-16 (#16) Lifetime level-ups from the character's level
- 2026-12-16 (#14) Count a death once, not again on login or reload while dead
- 2026-12-16 (#12) Save characters by GUID, show full name and ruleset
- 2026-12-16 (#11) Fill Time logged in from /played
- 2026-12-16 (#10) Statistics-style window with per-character rows
- 2026-12-16 (#9) Show the game's own statistics
- 2026-12-16 (#6) Statistics-style stats window
- 2026-12-16 (#4) Count the first metrics per character
- 2026-12-15 (#8) Addon icon
- 2026-12-15 (#7) VS Code tasks for check.sh and deploy.sh
- 2026-12-15 (#5) Player-facing README without the kit link
- 2026-12-15 (#3) Cover every category in the first batch
- 2026-12-15 (#2) Metrics catalogue and Statistics-style UI decision
- 2026-12-15 (#1) Set up Countless from the wow-addon-kit template
