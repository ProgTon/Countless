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

## Open questions

1. **Which metrics, and how is each tracked on Forever?** List candidates (jumps, `/roll`
   results, deaths, kills, gold earned and spent, distance, ...) with the event or hook each
   needs, verified against the ForeverAPI reference, and its cost.
2. **Account-wide or per character?** Probably both: per-character counts, with account totals.
3. **How are stats shown?** A window, the minimap/Titan tooltip, chat, or all three.
4. **Distance travelled:** track it too, or leave it to Azeroth Odometer (CurseForge)?

## Next

1. Answer open question 1: a metrics catalogue in this file, then pick the first batch.
