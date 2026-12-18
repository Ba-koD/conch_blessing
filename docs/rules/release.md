# Commit, packaging and release rules

Read before committing, pushing, packaging, publishing or writing a changelog.

Part of the documentation tiers described in `AGENTS.md`; record new rules of this kind here.

## Packaging and hooks

- Git hooks: `git config core.hooksPath .githooks`. `pre-push` runs `python3 generate_xml.py` (Pillow), amends changed generated files into `HEAD` and stops the push so it can be repeated.
- The Workshop package holds only what runs: `content/`, `resources/`, `scripts/` and the root files allowed in `.github/scripts/prepare_steam_workshop_upload.py` (a new root runtime file needs a packaging change). `EXCLUDE_PATHS` drops `scripts/dev`, unloaded modules and kept art; `release_lua.py` strips top-level `X._test = { ... }` tables (with test-related comments above them), lines ending in `-- dev-only` and `-- dev-only:begin`/`end` blocks. So runtime code never reads `_test` or requires `scripts.dev.*` directly; an unloaded module goes into `EXCLUDE_PATHS` or out of the repository (`tests/test_workshop_package.py`).
- `prepare_steam_workshop_upload.py` writes its resolved version into `metadata.xml` and ignores a version not above `--steam-version`; for a dry run use a repository copy or a synthetic lower Steam version with `--version` equal to the current one, and never leave an unauthorized version bump behind.
- Before publishing, reconcile every requested deliverable, every presentation the user asked to review and every required check with the release tree. A publish request does not cancel unfinished requested work: finish it first, or name what is unfinished before committing and ship the reduced scope only on the user's explicit word ("그만하고 커푸창" is one).
- Before publishing a runtime change, verify the artifact produced by the Workshop packager from the intended release tree. Run `tests/test_workshop_package.py` through the offline gate and, for an affected load, callback or feature path, exercise the staged Lua with the dev parts stripped and the normal runtime entry point. Check that its required generated files and assets are included. After upload, verify Steam's installed build and its logs when available. Developer-checkout results, staged-package results and installed-build results are distinct evidence.

## Commit And Changelog Style

- Commits follow `https://git.intp.me/`: `Type: English title` (an allowed capitalized type, 25-30 characters after `Type: `, no period), a blank line, Korean `- ` bullets saying what and why, no blank lines between them, each ending in a noun (`추가`, `수정`, `제거`, `전환`, `적용`, `정리`). No AI or tool markers and no `Co-authored-by` trailers.
- Before any `dev`→`main` merge, push or release-version decision, `git fetch origin` and compare `origin/main` and `origin/dev`. Never change `metadata.xml` versions in merges, pushes or ordinary commits unless the user asks; the publish workflow resolves the version.
- `Steam Workshop Publish` workflow: a manual `version` above the Workshop's is used as given; otherwise it publishes the committed version when it is above the Workshop's, else the Workshop's next patch. It edits `metadata.xml` in its workspace and commits it only after SteamCMD succeeds. It builds nothing: it stages committed runtime files on the self-hosted runner, so commit generated files first. `workshop_build_item` runs once with a single English base VDF (separate language VDFs overwrite the title). Its `changenote` input takes literal `\n` line breaks; empty uploads `Version <version>`.
- Changenotes: English typed lines (`Fix: Fix EID Bug`), a blank line, short Korean lines without bullets; concise and player-facing (tooling only when it changes the package or release). A `dev`→`main` merge request includes a changenote draft as a ready `changenote` value. Changelog drafts go in chat or ignored `.tmp/`, never tracked files.
- `커푸창` = commit the requested changes, push, run the publish workflow with a formatted changenote and verify the upload.
- Workshop title and description localization is edited in the Steam web UI (the Web API refuses it). Sources: `.github/workshop/descriptions/english.txt` and `koreana.txt`, with no raw external URLs (use Steam-native links).
