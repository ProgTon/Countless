# Countless release workflow

Publishing is automatic and **triggered only by pushing a git tag**. Everything that leads to
a pushed tag needs the owner's explicit approval (see `../wow-addon-kit/AGENTS.md`).

## How publishing works

- A webhook connects this GitHub repo to the Countless CurseForge project.
- Pushing a tag makes CurseForge build a ZIP from that commit. Pushes without a tag don't build.
- `.pkgmeta` packages the files as `Countless/` and leaves out development files (docs, tests,
  agent and tool config, dotfiles).
- The CurseForge changelog for each file is `RELEASE_NOTES.md` (`manual-changelog` in `.pkgmeta`):
  the notes for that version only. `CHANGELOG.md` keeps the full history.
- A plain version tag (`v0.2.0`) is expected to become a **release** file. Tags containing
  `alpha` or `beta` are expected to become alpha/beta files (not used so far; verify the file
  type on CurseForge after first use).
- The CurseForge project description is edited on the site by hand. Keep its "Client languages"
  part the same as the README's (which stats only work in English, which store names in the
  client's language) whenever that list changes.

## Versioning

- Tags: `vMAJOR.MINOR.PATCH`, e.g. `v0.1.0`.
- `## Version:` in `Countless.toc` is updated by hand to match (without the `v`).
- Before 1.0: minor for new features or behavior changes, patch for fixes only.

## Release steps

An agent may prepare steps 1–5 and suggest the version; the owner does 6–8.

1. Move `## [Unreleased]` entries in `CHANGELOG.md` to `## [x.y.z] - YYYY-MM-DD`.
2. Replace the contents of `RELEASE_NOTES.md` with that version's section, under the heading
   `# Countless x.y.z`. If this is skipped, CurseForge shows the previous version's notes.
3. Set `## Version: x.y.z` in `Countless.toc`.
4. Update the status in `docs/roadmap.md` ("x.y.z released YYYY-MM-DD") and the kit's
   `PLAN.md` phase row (kit PR), so nothing still says "not released".
5. Refresh `ns.COMING` in `Coming.lua`: drop the stats this release built, add what's planned
   next. Run `../wow-addon-kit/scripts/check.sh`; test the deployed build in game.
6. Commit: `chore: release vx.y.z`, merge to `main`.
7. Tag and push: `git tag vx.y.z && git push origin vx.y.z`. **This publishes.**
8. On CurseForge: check the new file (type, game version, changelog), download it, and confirm
   the ZIP holds one `Countless/` folder with only `Countless.toc`, `*.lua`, any images,
   `CHANGELOG.md`, `RELEASE_NOTES.md`, `LICENSE`.

## First release

1. Create the CurseForge project and connect its webhook to this GitHub repo. Then put the
   project's address in `ns.FEEDBACK` in `Coming.lua` (its CurseForge entry has no `url` until
   then, so the "Coming next" page shows only GitHub).
2. Follow the release steps above for `v0.1.0`.
