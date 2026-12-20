# Changelog

## 1.1.3 - 2026-12-20
- Windows: the tool now finds your Downloads folder when Windows has moved it (OneDrive, another drive). It used the wrong folder ID, so "Install a downloaded build file" and the auto-install after the Build Planner download only looked in C:\Users\<you>\Downloads.
- Windows: "Install a downloaded build file" has a new last choice, "Not here - open my build's page to download it". With no download at all, it does this by itself: it opens your build's guide page and installs the Build Planner zip as soon as it lands.

## 1.1.2 - 2026-12-12
- Clearer about the Claude coach: it's a chat window you use next to the game (alt-tab or second screen), not something inside the game. New README section, and the `/poe2` walkthrough now explains this at the start and at launch, including how to paste items with Ctrl+C.
- Walkthrough mentions where the Passive Skill Tree / Build Planner is on a controller, not just the P key.

## 1.1.1 - 2026-12-12
- Safer updates: "Update this tool" now installs the tagged release (`v1.1.1` etc.) and checks the version before replacing anything, instead of taking whatever is on `main`.
- Linux: `build remove` only touches `.build` files, rejects wildcards and asks before deleting several files.
- Build install (both): builds with the same name in different folders of a zip are all kept ("SSF - Titan.build", "Trade - Titan.build") instead of overwriting each other; installed files always end in `.build`.
- Linux: "Install a downloaded build file" skips unrelated zips, picks the newest Build Planner download, and stops with a clear message if that download is incomplete; large zips and `.ZIP`/`.BUILD` names work.
- Linux: dragged-in paths with quotes or `%27`-style codes work for a friend's build.
- Linux: settings edits and the diagnostics report are written safely (no half-written file) and say clearly if `perl` is missing.
- Network test shows the HTTP status and reports server errors (e.g. maintenance) instead of "OK".
- Windows: the `POE2_STEAM` override now works, as the README says.
- Windows launcher returns exit code 1 when something fails (tested on Windows 11, PowerShell 5.1).
- Build install (both): Mac metadata files (`__MACOSX`, `._name`) in zips are ignored; the SSF tip spots names like `Titan (SSF)`.
- Repo: personal names removed from the files and from the git history.

## 1.1.0 - 2026-12-12
- New: **Fix a problem**. Pick what's wrong (crashes, stutter, lag, controller, build, filter, can't join friends, updates, sound) and get plain steps plus one-click fixes.
- New: **Diagnostics**. Checks Steam, the game, disk, RAM, graphics driver, settings, builds and filter, and scans the game's log for known errors. Saves `poe2-diagnostics.txt` to your Desktop with personal folder names removed.
- New: **Update this tool**. Checks GitHub once a day and updates with one click (Windows: download; Linux: git pull).
- New: individual fixes: clear shader cache, switch graphics mode (Vulkan/DirectX 12/11), reset all settings (kept as a backup).
- Changed: game settings edits share one safe routine (keeps encoding and line endings, keeps your original as a backup).

## 1.0.0 - 2026-12-12
- Setup wizard for Windows and Linux: league, class picker, Build Planner auto-install, friend's build link, NeverSink filter, launch, cheat sheet.
