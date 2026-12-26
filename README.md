# Countless

How many times did I...? Counts everything your characters do, from jumps to rolls of 1 and 100.

For WoW Forever (Interface 16001).

## Usage

`/countless` (or `/cl`) opens the stats window; the minimap button does too. Pick a
character, or all of them, at the top, and a category on the left. Hover over a stat to see
since when it's been counted. Right-click a stat to put it on the Dashboard; a star marks the ones
already there. `/cl help` lists the other commands.
Click "Stats" under the game's inspect window, or target a player and type `/cl inspect`, to
see that player's game statistics, with yours when you hover (not saved; boss kills need an
English client). That view lists only what the game counts, and has its own Dashboard picks.
The "Coming next" page in the window lists the stats planned next. Missing a stat, or found a
bug? Open an issue at https://github.com/ProgTon/Countless/issues, or comment on
https://www.curseforge.com/wow/addons/countless.

## Client languages

Countless works in every client language. A few stats depend on names, and their tooltip in
the window says so:

| Stat | In other languages |
|---|---|
| Different bosses killed (Dungeons and raids) | English client only: found by the English names of the game's boss statistics. |
| Unique chests and boxes opened (the names in its tooltip) | Counted. Chest names are saved in your client's language, so after switching, two chest types with one name can count as two until both are opened again. |
| Places visited | Counted, with names in your client's language. Switching language starts new entries. |
| Skill-ups, Reputation gained and lost (the rows that open by skill or faction) | Counted, with names in your client's language. Switching language starts new entries. |
| Zones visited, Zones died in, Places died in, Instances | Counted, with names in your client's language. Switching language starts new entries. "Last deaths" shows the names as they were when you died. |

Everything else works the same in every language.
