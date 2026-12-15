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

## Icon

`Media/icon.tga` (64x64, 32-bit uncompressed TGA): the minimap button and Titan Panel icon
(`Broker.lua`) and the AddOns list icon (`## IconTexture` in the `.toc`). An open ledger with a
bar chart and a quill. Drawn by `tools/icon/draw_icon.py` (Pillow), which also writes
`docs/images/icon-curseforge.png` (400x400) for the CurseForge project page; that one is
uploaded by hand. Change the icon by editing the script and rerunning it, not by hand.
`tests/test_icon.lua` checks both paths point at a valid texture.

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
