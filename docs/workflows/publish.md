# 커푸창: commit, push, publish

`커푸창` means: commit the requested changes, push them, run the `Steam Workshop Publish` workflow with a changenote, and verify the upload. Do it only when the user says so.

1. `git fetch origin` and check the branch is current with `origin/main`. If the full suite of every item this change touches has not run since its last edit, run it now (`docs/rules/testing.md`, scope) and stop on a failure.
2. Stage only the requested changes. Other sessions may leave unrelated edits in the tree: stage by file, or by hunk where one file mixes the requested hunks with someone else's (`git add -p` is interactive and unavailable to agents: write `git diff -- <file> > part.patch`, cut it to the requested hunks, `git apply --cached part.patch`), never `git add -A` blindly. Check `git diff --cached --stat` (no whole-file line-ending changes) and `git diff --cached` for every mixed file.
   Then set the rest aside so checks and hooks see only what will be committed: `git stash push --keep-index --include-untracked -m "unrelated work"`. Run `python check_all.py` on that tree; it rewrites stale generated files, and those belonging to this change are staged too.
3. Commit with exactly two `-m` flags in the format of `docs/rules/release.md` (`Type: English title` of 25-30 characters, Korean noun-ending bullets, no AI trailers). The `commit-msg` hook rejects a wrong format.
4. Push. The `pre-push` hook runs `python3 generate_xml.py` (needs Pillow) and refuses while anything is staged; if it amends generated files into HEAD it stops the push: check the amended HEAD (`git show --stat HEAD`) and push again. Then `git stash pop`; a conflict in generated files is settled by rerunning `python3 generate_xml.py` on the restored tree, never by hand. Keep the stash window short, because other sessions keep editing the tree; report it if the pop does not apply cleanly.
5. Run the workflow with a changenote: English typed lines, a blank line, short Korean lines, `\n` for line breaks:
   ```
   gh workflow run steam_workshop_publish.yml --ref main -f visibility=public -f 'changenote=Feat: ...\n\n...'
   ```
6. `gh run list --workflow steam_workshop_publish.yml --limit 1` for its id, then `gh run watch <id> --exit-status`.
7. The workflow commits the resolved version to `main`: `git fetch origin && git merge --ff-only origin/main` (with local changes present, a plain `git pull` may refuse).
8. Report the commit, the run result and the published version.
