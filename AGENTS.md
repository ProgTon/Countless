# Countless — agent notes

Follow the shared rules in `../wow-addon-kit/AGENTS.md`.

## Setup check (do this first)

This repo depends on the kit repo **in a sibling folder**:

```
<parent>/
├── Countless/        (this repo)
└── wow-addon-kit/    https://github.com/ProgTon/wow-addon-kit
```

1. If `../wow-addon-kit/AGENTS.md` doesn't exist, stop and get the kit before doing anything else:
   - locally: `git clone https://github.com/ProgTon/wow-addon-kit.git ../wow-addon-kit`
   - in a Claude Code cloud session: attach the `ProgTon/wow-addon-kit` repository (it's cloned
     next to this one).
2. If `../wow-addon-kit/vendor/forever/VERSION` doesn't exist, run
   `../wow-addon-kit/flavors/forever/update-api.sh` (downloads the Forever API reference).

Don't work around a missing kit by guessing its rules.

- **Target client:** WoW Forever (`## Interface: 16001`, Lua 5.1). Read
  `../wow-addon-kit/flavors/forever/README.md` and `findings.md` before using any WoW API.
- **Architecture:** `docs/addon-architecture.md` — read it first, and update it in the same
  change when behavior, files, SavedVariables or hooks change.
- **Releases:** `docs/release-workflow.md`. A pushed tag publishes to CurseForge.

## Current focus

Decisions, open questions and the next work are in `docs/roadmap.md`. Read it before
starting any task, and update it when a decision is made.

When a stat is planned, dropped or built, update the "Coming next" list players see in game
(`ns.COMING` in `Coming.lua`) in the same pull request, also when another open pull request
changes that list: resolve the conflict. Never put the line in an unrelated pull request.

## Checks

```sh
../wow-addon-kit/scripts/check.sh      # syntax, luacheck, LuaLS, plugin validator, tests
lua5.1 tests/test_addon.lua            # tests only (fake WoW API from the kit)
../wow-addon-kit/scripts/deploy.sh     # copy to the game for in-game testing
```

Tests use `../wow-addon-kit/testing/wowstub.lua`. A passing test means the code paths run,
not that the game behaves like the stubs: anything that depends on the client needs in-game testing.
