# Countless architecture

Counts everything your character does, from jumps to /roll results.

## Files (load order, from `Countless.toc`)

| File | Role |
|---|---|
| `Database.lua` | SavedVariables defaults and migration (`ns.InitDB`). No UI. |
| `UI.lua` | Formatting and frame helpers (`ns.FormatMoney`, `ns.CreateButton`, ...). |
| `Core.lua` | Event frame, `ADDON_LOADED`, `/countless` command. |
| `Broker.lua` | Minimap button and LibDataBroker data source (Titan Panel). Needs `libs/`. |

All addon state lives in the shared namespace `ns` (the second value of `...`).

## SavedVariables

- `CountlessDB` (account): `schemaVersion`, `settings.debugMode`, `settings.minimap` (LibDBIcon).
- `CountlessCharDB` (character): `schemaVersion`.

Bump `ns.SCHEMA_VERSION` and add a migration step in `Database.lua` when the layout changes.

## Events and hooks

| Event / hook | Where | Why |
|---|---|---|
| `ADDON_LOADED` | `Core.lua` | Load SavedVariables. |

## Globals

`CountlessDB`, `CountlessCharDB`, `SLASH_COUNTLESS1`, `SLASH_COUNTLESS2`. Listed in `.luacheckrc`.

## Known issues

None yet.
