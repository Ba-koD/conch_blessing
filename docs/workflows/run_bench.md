# Run an in-game bench

The user keeps the game running; you start benches without touching the game window (no computer use). Queue only while the game runs and is in a run (`isaac-ng.exe` is running and `log.txt` keeps growing).

Before each reload or bench, run `python tests/bench_evidence.py "<path to log.txt>"` on the current game log. Compare the latest logged Lua usage with this launch's reservation. STOP means missing evidence, a memory error, or at least 70% of the reservation in use. Check for a stale log and restart the game if memory is exhausted. Repeated reloads grow the heap. Reuse already loaded code when unchanged. This margin is a bench precaution and cannot guarantee free memory.

1. After any Lua change, queue a reload first: `__CBQ__CMD|luamod conch_blessing`, only when the runner is idle and the files it will load are in a known testable state. Check concurrent edits before reload: coordinate a single session to use the game queue, and wait for unfinished edits that could affect the result. Record other included changes when testing them together. A started bench must reach its END before reload. If a request was refused or its state is uncertain, queue `cb test status` and confirm the fresh `[ConchTest] idle`; never interrupt another session's bench. XML, ANM2, sound or spritesheet changes need a full game restart instead; ask the user and wait for it.
2. Queue the bench by appending a new line to `<Isaac install>/data/conch_blessing/save1.dat` (the game's `data` folder, not the mod folder). The game rewrites that file without a final newline, so write a newline before the command:
   ```
   printf '\n__CBQ__CMD|cb test <item> <case>\n' >> ".../The Binding of Isaac Rebirth/data/conch_blessing/save1.dat"
   ```
   From PowerShell (UTF-8 without BOM):
   ```
   [IO.File]::AppendAllText("...\The Binding of Isaac Rebirth\data\conch_blessing\save1.dat", "`n__CBQ__CMD|cb test <item> <case>`n")
   ```
   `scripts/dev/runtime_queue.lua` runs it during gameplay (dev checkout only).
3. Queue one bench at a time. Every queued line runs in the same poll, so wait for the first bench's END. If it performs a final restart, the END can precede the run's save loading; wait for the new run to be active and confirm a fresh `cb test status` idle before queueing the next bench. Appending commands during save loading can cause a JSON parse error.
4. Watch the game's log (`Documents/My Games/Binding of Isaac Repentance+/log.txt`) yourself:
   - Note its line count before queueing and read only lines after it; an older END further up must not match. If necessary identify your request with a unique `__CBQ__MSG|<label>` before its command in the same append. If two sessions' identical commands make the result ambiguous, report it as unverified and repeat with exclusive queue access.
   - Within about 10 seconds `[CB runtime] Executing command: <cmd>` must appear. If it does not, say so. After about 15 seconds remove only your still-unrun command line from `save1.dat`, when its identity is clear (leftover lines can cause a JSON error at game start). Preserve the save contents and other sessions' queued commands.
   - Bench lines are tagged `[ItemTest:<KEY>]`; wait for `== cb test <...> END: n PASS, n FAIL, n SKIP ==`. A bench that refuses to start logs `] Not started: <reason>` (`docs/rules/testing.md`) and no END: stop waiting, report it as not run with the reason, and rerun once the blocker is gone. Wait only on lines that really reach the log (`ConchBlessing.print` banners are console-only).
   - Use a bounded wait with stall detection (stop and report when the log has not grown for about 20 seconds while the bench should be running; the log going quiet right after END is normal). Tell the user in one line what runs and roughly how long it takes; never ask whether it finished.
5. Read every FAIL and SKIP line with its expected/actual values. A failed fixture proof (`require`) is a broken bench, not the item's failure.
6. Report PASS/FAIL/SKIP counts, actual observations and limitations. READY and GUARD never increase PASS. Report benches with no behaviour checks as MEASURED. Check the REVIEW and MANUAL lines, and record visual findings separately.

## Recording a visual case

After verifying the active slot 1 test run, exclusive queue access and the loaded Lua above, run this command **instead of appending the case yourself**. It verifies fresh idle, queues one case and records only the named Isaac window. A bench can restart the test run.

```powershell
python tests/record_bench.py "mjolnir techblood" --title (Get-Process isaac-ng).MainWindowTitle
```

The recorder prints a unique directory under `.tmp/` containing game.log, game.mp4 and selected PNGs. Use the game window title only. Never fall back to desktop capture. The test draws an ID and frame counter in the upper left during each LOOK interval. Review the PNGs around each transition and compare the corresponding render measurements. A missing ID, a zero-length interval or a mismatch invalidates the recording. Gaps mean the video missed renders. Use the in-game measurements for those frames and state which visual details remain unverified. To sample an existing clip again, run `python tests/bench_evidence.py <game.log> --video <game.mp4> --frames 12`. Use the log from that capture only.

Commands: `cb test` (everything), `cb test <key>` (an item's suite), `cb test <key> list` (its cases), `cb test <key> <case>`, `cb test latest` (rerun unresolved failures), `cb test latest list`. Writing or changing benches: `docs/rules/testing.md`.
