# Roadmap

Goal: a solid, beginner-proof helper that stays correct for the **latest** Path of Exile 2 patch, on Windows and Linux, with or without Claude.

## Done
- **1.0** Setup wizard: league, class picker, Build Planner auto-install, NeverSink filter, launch (Windows + Linux)
- **1.1** Diagnostics report, "Fix a problem" guide with one-click fixes (repair files, clear shader cache, switch graphics mode, reset settings, network test), game-log scan for known errors, tool self-update, stale-data warning

## Next (1.2): stay current
- [ ] Per-patch checklist (`data/patch.txt`): what changed in the latest patch/hotfix that affects beginners (nerfed builds, renamed menus), shown in status
- [ ] Guide-link health check: flag guides whose pages moved (done by the maintainer from a script; sites block bots)
- [ ] `CHANGELOG.md` shown after an update ("what's new")
- [ ] Confirm the controller button for the Passive Tree / Build Planner in 1.0 and fix the cheat sheet

## Later
- Item check: paste an item (Ctrl+C in game) and get "keep / sell" based on the build's wanted stats (from the `.build` file)
- Act-by-act campaign tips: where to go, which bosses are hard and how to survive them
- Party helper: share your build + league with friends as a short text code
- Steam Deck notes (controls, performance settings)
- Endgame (Atlas) starter guide for when the campaign is done
- macOS support (the game has a Mac client since 1.0)

## Rules for changes
- Every change gets an independent code review before it's pushed.
- Shared data (`data/*.txt|tsv`) must stay ASCII and be read by both the Windows and Linux tools.
- Never automate gameplay: no bots, macros, or memory reading. That breaks GGG's terms of service.
