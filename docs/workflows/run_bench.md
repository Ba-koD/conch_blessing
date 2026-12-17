# Run an in-game bench

The user keeps the game running; you start benches without touching the game window (no computer use). Queue only while the game runs and is in a run (`isaac-ng.exe` is running and `log.txt` keeps growing).

1. After any Lua change, queue a reload first: `__CBQ__CMD|luamod conch_blessing`, and only once the bench before it has printed its END: a reload in the middle of a bench cuts it short and leaves the game in that bench's state. XML, ANM2, sound or spritesheet changes need a full game restart instead; ask the user and wait for it.
2. Queue the bench by appending a new line to `<Isaac install>/data/conch_blessing/save1.dat` (the game's `data` folder, not the mod folder). The game rewrites that file without a final newline, so write a newline before the command:
   ```
   printf '\n__CBQ__CMD|cb test <item> <case>\n' >> ".../The Binding of Isaac Rebirth/data/conch_blessing/save1.dat"
   ```
   From PowerShell (UTF-8 without BOM):
   ```
   [IO.File]::AppendAllText("...\The Binding of Isaac Rebirth\data\conch_blessing\save1.dat", "`n__CBQ__CMD|cb test <item> <case>`n")
   ```
   `scripts/dev/runtime_queue.lua` runs it during gameplay (dev checkout only).
3. Queue one bench at a time. Every queued line runs in the same poll, so wait for the first bench's END before queueing the next.
4. Watch the game's log (`Documents/My Games/Binding of Isaac Repentance+/log.txt`) yourself:
   - Note its line count before queueing and read only lines after it; an older END further up must not match.
   - Within about 10 seconds `[CB runtime] Executing command: <cmd>` must appear. If it does not, say so; a line still unrun after about 15 seconds is removed from `save1.dat`, because a leftover line breaks the next game start ("Failed to convert the JSON string to a Lua table"). Other sessions queue lines too: say whose line you removed.
   - Bench lines are tagged `[ItemTest:<KEY>]`; wait for `== cb test <...> END: n PASS, n FAIL, n SKIP ==`. Wait only on lines that really reach the log (`ConchBlessing.print` banners are console-only).
   - Use a bounded wait with stall detection (stop and report when the log has not grown for about 20 seconds while the bench should be running; the log going quiet right after END is normal). Tell the user in one line what runs and roughly how long it takes; never ask whether it finished.
5. Read every FAIL and SKIP line with its expected/actual values. A failed fixture proof (`require`) is a broken bench, not the item's failure.
6. Report PASS/FAIL/SKIP counts, what each failure means, and what the bench cannot show (visual checks are LOOK lines the user judges).
   - A bench with `  MEASURED: no checks` under its END only records: its PASS lines are its fixture. Report what it recorded, never that it passed; a suite lists such benches on a `MEASURED` line and leaves their PASS out of its total (user: "다 pass로 처리하는거야?").

Commands: `cb test` (everything), `cb test <key>` (an item's suite), `cb test <key> list` (its cases), `cb test <key> <case>`, `cb test latest` (rerun unresolved failures), `cb test latest list`. Writing or changing benches: `docs/rules/testing.md`.
