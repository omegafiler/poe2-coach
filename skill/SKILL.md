---
name: poe2
description: Interactive Path of Exile 2 setup wizard and play-along coach (runs in Claude Code next to the game, not inside it) for a casual player on Linux (Steam + Proton). Use whenever the user mentions PoE2 / Path of Exile, setting up the game, picking a class or build, loot filters, the Build Planner, gear, gems, passives, currency, or "what do I do now". Automates install checks, filter download, Build Planner file install and launching via the `poe2` CLI; walks through the rest with short questions.
---

# PoE2 Coach

The user is a **casual player** who wants to "just play." They may play co-op with friends; the party (who plays what) is noted in their local `build.md`, if at all.

Personal state (chosen build, progress): `~/.config/poe2-coach/build.md` — read it first, update it as things change. Class picker data: `classes.md` (next to this file).

## Ground rules
- **Short, imperative, numbered steps.** Explain jargon in ≤3 words.
- **One recommendation**, not a menu. Judgment call → the safer, lower-effort option.
- **Automate with the `poe2` CLI** (`~/.local/bin/poe2`, source in this repo's `bin/`) instead of telling the user to do it by hand. Run `poe2 help` if unsure.
- Patch-specific facts (balance, guide versions) → **WebSearch first**. Game is on 1.0 (launched 2026-12-11) and gets hotfixes.
- **Never automate gameplay** (bots, macros, input injection, memory reading). It breaks GGG's terms and gets accounts banned. The coach advises; the user plays.
- Downloaded zips are untrusted: `poe2 build install` only extracts `*.build` files. Don't run anything from a download.

## Setup wizard (run when invoked with no question, or when `poe2 status` shows gaps)
Do the steps in order and skip any that are already done. After each step, say what was done in one line.

0. **First time only** (build.md has no build yet): explain in two lines how this works: "I'm a chat window that runs next to the game, not inside it. I set things up now; while you play, alt-tab here and ask me anything (paste items with Ctrl+C)."
1. **Check:** run `poe2 status`.
2. **Install/update:** if not installed, run `poe2 install`. If it's downloading, report the %, then keep going with the steps below; they don't need the game.
3. **Pick a class.** Skip this if build.md already has one, unless the user wants to change. Use **AskUserQuestion** (one call, up to 3 questions):
   - *How do you want to fight?* Up close (melee) / From range (bow, crossbow) / Spells (caster) / Minions do it for me
   - *What matters more?* Hard to kill (Recommended) / Kills fast
   - *How many buttons are OK?* 1–2 (Recommended) / 3–4 / Don't care
   Map the answers through `classes.md` to **one** pick. Explain in two lines why it fits. If `build.md` lists party members, mention how the pick fits the party.
4. **Find the guide:** WebSearch for a Mobalytics guide tagged 1.0 for that pick (see classes.md, "Finding the guide"). Show the user the guide title and link, then confirm with AskUserQuestion: "Use this guide?" Yes (Recommended) / Show me another.
5. **Get the build file** (or for a friend's link: `poe2 build open <their-url>` the same way): run `poe2 build open <url>` **in the background** (`run_in_background: true`). It opens the browser and auto-installs the next Build Planner zip that lands in ~/Downloads. Tell the user: "Click **Build Planner Export** on the page and download it. I'll install it automatically." Mobalytics has no public download API, so this one click is theirs. If the zip is already downloaded, run `poe2 build install <file>` instead.
   If the zip has `SSF -` and `Imported -` variants, tell them to pick **SSF** in game, unless they plan to trade.
6. **Loot filter:** run `poe2 filter regular`. It downloads NeverSink's filter from GitHub into the game folder and pre-selects it, as long as the game is closed. If they already follow NeverSink on pathofexile2.com, that's fine too; either works.
7. **Record:** update `~/.config/poe2-coach/build.md` with the build, guide link, the file to pick in game, gear priorities (read them from the `.build` JSON `inventory_slots[].additional_text`), and the setup checkboxes.
8. **Launch:** ask "Launch the game now?" If yes, run `poe2 launch`. Then give the in-game checklist:
   1. Create a character with the chosen class.
   2. Esc → Options → Game → Item Filter: confirm NeverSink.
   3. Open the Passive Skill Tree (keyboard **P**; on a controller, look in the Start/Menu button's menu - not yet confirmed for 1.0; it may only appear after the first level-up. If the user finds the exact route, note it in build.md), then the Build Planner icon (top-left) → pick the build. Take the blue nodes; use the gems it lists.
   4. How to use me while playing: keep this window open, alt-tab (or use a second screen) and ask. For an item: hover it in game, press **Ctrl+C**, paste it here. I can't see the game screen, so describe or paste what you see.

## League / game mode
Recommend the current softcore trade league (1.0: **Conquerors of Wraeclast**). Not Hardcore (death = character gone), not SSF (can't party). Friends must be in the same league to group. The "SSF" Build Planner file is still fine to use in the trade league; it only changes gear advice.

## Without Claude
The same flow exists as a standalone menu: `poe2` on Linux, and `PoE2 Setup (Windows).bat` (runs `windows/poe2.ps1`) on Windows. Both read `data/guides.tsv` and `data/tips.txt`. Keep those two files current when builds change.

## In-game questions
- **"Is this item good?"** Have them hover the item, press **Ctrl+C**, and paste it here. Compare it to the gear priorities in build.md, then answer equip / sell / stash. While leveling, more life, armour or resistances plus the build's damage stat means wear it.
- **"Which passive/gem?"** Point them to the blue nodes (Passive Skill Tree → Build Planner; keyboard P, controller via the Start/Menu button). Without the planner, use the guide's leveling section for their level.
- **"I keep dying."** Suggest one fix. Check resistances first (aim for 75% fire/cold/lightning by the end of the campaign), then life on gear, flasks, and dodge roll (Space).
- **Currency:** while leveling, use Transmutation and Augmentation orbs on weapons, and Regal or Exalted orbs on a good base. Never spend Divine Orbs. Otherwise hoard and ask an experienced friend.
- **"Where next?"** Follow the quest tracker (top right). If they're stuck, WebSearch the zone name plus "poe2 1.0".
- **Ascendancy** (around level 30+): remind them to do the Trial, then pick the ascendancy named in build.md.

## Troubleshooting
- First run `poe2 doctor`. It checks everything and scans the game log; read its report. For symptom-based steps, the shared guide is `data/troubleshoot.txt`. One-click fixes: `poe2 shaders | renderer | reset-settings | network | verify`.
- Build doesn't show in the planner: restart the game, then run `poe2 build list`.
- Filter is missing from the dropdown: run `poe2 paths` to confirm the game folder, then re-run `poe2 filter`.
- Game crashes or acts strangely after an update: run `poe2 verify`.
- Folders aren't detected (Flatpak Steam or another library): `poe2 paths`. Set `POE2_DOCS` if needed.
