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
- A plain version tag (`v1.1.0`) is expected to become a **release** file. Tags containing
  `alpha` or `beta` become alpha/beta files (beta confirmed with Countless `v1.0.0-beta.1`, 2026-12-24).
- The CurseForge project description is edited on the site by hand. Keep its "Client languages"
  part the same as the README's (which stats only work in English, which store names in the
  client's language) whenever that list changes.

## Versioning

- Tags: `vMAJOR.MINOR.PATCH`, e.g. `v1.0.0`. A beta adds `-beta.N`, e.g. `v1.0.0-beta.1`.
- `## Version:` in `Countless.toc` is updated by hand to match (without the `v`).
- Minor for new features or behavior changes, patch for fixes only.

## Release steps

An agent may prepare steps 1–5 and suggest the version; the owner does 6–8.

1. Move `## [Unreleased]` entries in `CHANGELOG.md` to `## [x.y.z] - YYYY-MM-DD`.
   First release only: before 1.0.0 there's one entry per pull request. Add a
   `## [merge date #number]` entry for each one merged since the newest entry that changed
   something for players, move any lines under `[Unreleased]` into them, then put `## [x.y.z] - YYYY-MM-DD`
   with the line "First release." above those entries.
2. Replace the contents of `RELEASE_NOTES.md` with that version's section, under the heading
   `# Countless x.y.z`. If this is skipped, CurseForge shows the previous version's notes.
3. Set `## Version: x.y.z` in `Countless.toc`.
4. Update the status in `docs/roadmap.md` ("x.y.z released YYYY-MM-DD") and the kit's
   `PLAN.md` phase row (kit PR), so nothing still says "not released".
5. Refresh `ns.COMING` in `Coming.lua`: drop the stats this release built, add what's planned
   next. Run `../wow-addon-kit/scripts/check.sh`; test the deployed build in game.
6. Commit: `chore: release vx.y.z`, merge to `main`.
7. Tag and push: `git tag vx.y.z && git push origin vx.y.z`. **This publishes.**
   Without a computer: create the release on GitHub (Releases > Draft a new release) with the new
   tag on `main` and an empty description. That creates the tag, and the GitHub Action fills in the
   notes.
8. On CurseForge: check the new file (type, game version, changelog), download it, and confirm
   the ZIP holds one `Countless/` folder with only `Countless.toc`, `*.lua`, `Media/`, `libs/`
   (the four libraries in `.pkgmeta`; without them there is no minimap button),
   `CHANGELOG.md`, `RELEASE_NOTES.md`, `LICENSE`.

## Beta releases

A beta is for trying a version before it's released. Same steps as below, with `x.y.z-beta.N` as the
version. The tag name contains `beta`, so CurseForge marks the file as beta (only players who opted
in to betas get it from the CurseForge app) and the GitHub release is marked as a pre-release.
`RELEASE_NOTES.md` says it's a beta and what hasn't been tested. The first beta, `v1.0.0-beta.1`,
goes out before the `/probe` checks (owner, 2026-12-24).

## First release

1. Connect the CurseForge project's webhook to this GitHub repo. The project was created
   2026-12-22: https://www.curseforge.com/wow/addons/countless (also in `ns.FEEDBACK` in
   `Coming.lua`).
2. On the project page, upload the icon (`docs/images/icon-curseforge.png`) and paste the
   description (owner; the text is in the project files, `countless/curseforge-overview.md`).
3. Go through "Before the first release" in `docs/roadmap.md`.
4. Follow the release steps above for `v1.0.0-beta.1` first; it needs only steps 1 and 2 of this
   list. Then `v1.0.0` (or `v0.9.0`, see the roadmap decision of 2026-12-23) once step 3 is done.
