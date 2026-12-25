# Countless 1.0.0-beta.2

**Please update from beta.1:** it could count damage and healing again each time you logged back in.
Because those totals can't be corrected, this version starts them over, once.

This is still a beta. Much of it hasn't been tested in the game yet, so some counts may be wrong or
missing. Please report anything odd at https://github.com/ProgTon/Countless/issues.

### Added

- Inspecting a player has its own Summary picks. Right-click stats while inspecting to choose up
  to 8; your own Summary stays as it is.

### Changed

- While inspecting a player, only the game's statistics are listed. Categories it has nothing for
  are greyed out, and "Countless in numbers" is hidden.
- The character menu's "Compare with target" is now called "Inspect statistics" and has the
  Countless icon. It still shows when you have a player targeted.
- Stats are easier to find. A new Skills category holds skill-ups, spells learned, items crafted
  and fishing catches. Hearthstone bound is under Travel, durability and broken items under
  Character, and gold mailed under Wealth. Rolls comes right after Loot, and Loot starts with the
  items you looted. Your saved counts and Summary picks aren't affected.
- The Coming next page lists two new planned stats: your most flown routes and most visited flight
  masters.
- The Coming next page also lists a planned guild page, and stats per hour played.
- The Coming next page also lists dragging Summary tiles to reorder them.

### Fixed

- Damage, healing, absorbs, damage taken, interrupts, dispels, overkill and damage by spell could
  be counted again after logging out and back in. Those totals may be too high, so they start
  over from this version, for all your characters. "Most damage in one fight" stays.
- Money on the Summary is smaller, so it fits its box. A record no longer shows the character's
  name there; hover the box to see it.
- "Times camped" shows only the game's own number, which counts gathering around a campfire.
  Without one it showed how often you used `/camp` to log out.

Full history: CHANGELOG.md
