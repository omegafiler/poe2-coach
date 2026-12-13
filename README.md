# poe2-coach

Low-effort Path of Exile 2 setup for **Windows and Linux** (Steam). No Claude needed. An optional Claude Code skill adds a coach you can ask questions while you play (see [The Claude coach](#the-claude-coach-optional)).

Nothing here runs inside the game or touches it while it's running: the tools set up files and settings before you play, and the coach is a separate chat window.

It walks you through:
1. checking that the game is installed and updated (it can tell Steam to install, update or repair it)
2. **which league** (game mode) to play so you can party with friends
3. **picking a class** with 3 questions and recommending one beginner-friendly patch 1.0 build, or **using a build link a friend sent**
4. opening the build guide, then **auto-installing the Build Planner file** as soon as you download it, so the game highlights which passives to take, which gems to use and what gear stats to look for
5. installing the **NeverSink loot filter** and pre-selecting it
6. launching the game and showing a cheat sheet of the in-game buttons

When something goes wrong:
- **Fix a problem:** pick the symptom (crashes, stutter, lag, controller, build missing, filter, can't join friends...). You get plain steps and one-click fixes: repair game files, clear shader cache, switch graphics mode, reset settings, network test.
- **Diagnostics:** checks everything and reads the game's own log for known errors. It saves `poe2-diagnostics.txt` on your Desktop to send to a friend. Personal folder names are removed.
- **Update this tool:** the tool checks for a newer version once a day and installs the tagged release.

## Windows
1. Download this repo: green **Code** button → **Download ZIP**. Extract it anywhere.
2. Double-click **`PoE2 Setup (Windows).bat`** → choose **1) Full setup**.
   If Windows SmartScreen warns you, click **More info → Run anyway**. The script only touches your PoE2 folders.

## Linux
```bash
git clone https://github.com/omegafiler/poe2-coach ~/projects/poe2-coach
~/projects/poe2-coach/install.sh     # puts `poe2` in ~/.local/bin (+ Claude skill if you use Claude Code)
poe2                                  # menu -> 1) Full setup
```
Other commands: `poe2 fix | doctor | self-update | status | setup | league | build choose | build friend | build install [zip] | filter [level] | launch | verify | tips | paths`

Works with native, Flatpak and Snap Steam, and with Steam libraries on other drives. Needs `curl`, `unzip` and `perl`, which most distros include.

## The Claude coach (optional)
For people who use [Claude Code](https://claude.com/claude-code) on Linux. `install.sh` adds a `/poe2` skill to it.

- **Where it runs:** in a Claude Code terminal **next to the game** (alt-tab, or a second screen). It does not run inside the game, can't see your screen, and never presses buttons for you. That's on purpose: tools that read or control the game break GGG's rules and can get your account banned.
- **Setup:** type `/poe2` in Claude Code. It runs the same setup as the menu, but as a conversation: it asks 3 questions, finds a current guide, installs the build file and loot filter, and launches the game.
- **While you play:** switch to the Claude window and ask. For example:
  - *"Is this item good?"* In game, hover the item and press **Ctrl+C**, then paste it into Claude. It compares it with your build and says wear / sell / stash.
  - *"I keep dying"*, *"Which gem goes where?"*, *"Where do I go next?"*, *"What do I do with these orbs?"*
  - *"The game keeps crashing"*: it runs the diagnostics and the matching fix.
- **Memory:** your build, guide and progress are kept in `~/.config/poe2-coach/build.md` on your PC (never uploaded), so the coach picks up where you left off.

## Which league?
Make your character in **Conquerors of Wraeclast**, the normal 1.0 league. Don't use Hardcore (a death deletes your character) or Solo Self-Found (SSF characters can't party). Everyone in the group must be in the same league.

## What's automated and what isn't
| Step | Automated? |
|---|---|
| Install / update / verify / launch through Steam | yes |
| Loot filter: download and pre-select | yes (NeverSink's GitHub; sets `item_filter=` in the game config while the game is closed, after saving a backup) |
| Build Planner file install | yes, as soon as the download lands in your Downloads folder |
| Clicking "Build Planner Export" on Mobalytics | **no.** The site has no public download link, so you click once |
| Playing the game | **no, on purpose.** Bots and macros break GGG's terms and get accounts banned |

## Updating the build list
Recommended builds live in `data/guides.tsv` (tab-separated: style, focus, buttons, class, ascendancy, build, ease, url, why). Rows are ordered easiest-first, and ties go to the earlier row. Re-check the list after big patches.

## Game folders
- Windows: `Documents\My Games\Path of Exile 2\` (`BuildPlanner\` inside)
- Linux (Proton): `~/.local/share/Steam/steamapps/compatdata/2694490/pfx/drive_c/users/steamuser/Documents/My Games/Path of Exile 2/`

To override detection, set `POE2_STEAM`, `POE2_DOCS` and `POE2_DOWNLOADS`.

## Troubleshooting (the tool's "Fix a problem" covers much more)
- **Build doesn't show in the Build Planner:** restart the game. Then check **Check status** in the menu, which lists the installed build files.
- **The filter isn't selected:** in game, go to Options > Game > Item Filter and pick NeverSink. The tool saves your original settings as `poe2_production_Config.ini.bak-poe2coach`.
- **Linux, "settings folder doesn't exist yet":** launch the game once, then run the tool again. A build you downloaded earlier is installed automatically.
