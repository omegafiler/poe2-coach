# poe2-coach

Low-effort Path of Exile 2 setup for Linux (Steam + Proton), plus a Claude Code skill that walks a casual player through it and answers in-game questions.

## Install
```bash
git clone <this repo> ~/projects/poe2-coach
~/projects/poe2-coach/install.sh
```
This links `poe2` into `~/.local/bin` and the skill into `~/.claude/skills/poe2`. Your personal build notes live in `~/.config/poe2-coach/build.md` and are not stored in git.

## Use
In Claude Code, type **`/poe2`**. It checks your install and helps you pick a class with a few questions. Then it finds a patch-1.0 guide, installs the Build Planner file and the loot filter, and launches the game.

CLI on its own:
```
poe2 status                 install/update progress, builds, filters
poe2 install | verify       Steam install/update, or verify files
poe2 launch                 start the game
poe2 filter [level]         NeverSink filter from GitHub (soft|regular|semi-strict|strict|very-strict)
poe2 build open <url>       open a guide; auto-install the Build Planner zip you download
poe2 build install [file]   install a downloaded .zip/.build (default: newest in ~/Downloads)
poe2 build watch | list | remove <name>
poe2 paths
```

## What's automated and what isn't
| Step | Automated? |
|---|---|
| Install/update/verify via Steam, launch | yes (`steam://` URLs) |
| Loot filter download + pre-select | yes (NeverSink GitHub; sets `item_filter=` in config while game is closed, with a backup) |
| Build Planner file install | yes, as soon as the zip is downloaded |
| Clicking "Build Planner Export" on Mobalytics | no. There's no public API, so you click once |
| Picking class/build | guided by the `/poe2` skill |
| Playing the game | **no, on purpose.** Bots and macros break GGG's ToS and get accounts banned |

Game data folder (Proton): `~/.local/share/Steam/steamapps/compatdata/2694490/pfx/drive_c/users/steamuser/Documents/My Games/Path of Exile 2/`
