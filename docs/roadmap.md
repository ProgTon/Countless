# Countless roadmap

Decisions, open questions and next work. Update this file when a decision is made or a
question is answered.

## Goal

Track as many stats as possible without affecting performance. In the owner's words: "its about
as many stats as we can possibly cover without affecting performance. Im a huge data nerd and
would like to track things such as how many times ive jumped, to things such as how many times
ive rolled 77. The more metrics, the better."

## Decisions

| Date | Decision |
|---|---|
| 2026-12-15 | **Name: Countless.** Free on CurseForge and GitHub. Slash commands `/countless` and `/cl`. |
| 2026-12-15 | **Performance comes first.** A metric is only added if it can be tracked cheaply: events over polling, little work in frequent events, aggregated counts instead of logs, bounded SavedVariables. |
| 2026-12-15 | **Minimap button and Titan Panel support** from the start (kit `--minimap` extra). |
| 2026-12-15 | **Stats per character and in total.** Every character's stats are stored in the account-wide `CountlessDB` (per-character SavedVariables only load for the logged-in character). The window shows this character, any other character, or all characters: counters summed, records the highest with the character's name, sets merged. A character can be removed from the list. |
| 2026-12-15 | **UI like Retail's Statistics view:** a category list on the left; on the right, sections with one stat per row and the value right-aligned (money as gold/silver/copper). Categorized and clear. |
| 2026-12-15 | **Icon: an open ledger with a bar chart and a quill**, painted like the game's icons (`tools/icon/draw_icon.py`). Needs in game: the TGA loads, and the AddOns list shows `## IconTexture`. CurseForge image to upload: `docs/images/icon-curseforge.png`. |

## Open questions

1. **Which metrics first?** The catalogue is in `docs/metrics-catalogue.md` (how each is
   tracked, API status, cost). It suggests a first batch (★). Owner to pick.
2. ~~Account-wide or per character?~~ Both, see decisions (2026-12-15).
3. **How are stats shown?** A window, the minimap/Titan tooltip, chat, or all three.
4. **Distance travelled:** track it too, or leave it to Azeroth Odometer (CurseForge)?
5. **Blizzard's own statistics:** Forever has the statistics API (26 categories in the probe).
   If the Statistics tab is populated in game, show those too (lifetime numbers from before
   Countless was installed) and only count what the game doesn't? Needs an in-game look.

## Next

1. In game: the checks under "Needs in-game verification" in `docs/metrics-catalogue.md`,
   starting with the Statistics tab and the damage meter.
2. Pick the first batch (open question 1), then design the data layout and the window.
