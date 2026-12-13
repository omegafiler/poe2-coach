#!/usr/bin/env bash
# Installs poe2-coach: the `poe2` CLI into ~/.local/bin, and (if Claude Code is installed) the skill into ~/.claude/skills/poe2.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$HOME/.local/bin" "${XDG_CONFIG_HOME:-$HOME/.config}/poe2-coach"
chmod +x "$here/bin/poe2"
ln -sfn "$here/bin/poe2" "$HOME/.local/bin/poe2"

for dep in curl unzip perl; do
  command -v "$dep" >/dev/null || echo "Note: '$dep' is not installed; some features need it (install it with your package manager)."
done

skill="$HOME/.claude/skills/poe2"
if [ -d "$HOME/.claude" ] || command -v claude >/dev/null; then
  mkdir -p "$HOME/.claude/skills"
  if [ -e "$skill" ] && [ ! -L "$skill" ]; then
    bak="$skill.bak.$(date +%s)"; mv "$skill" "$bak"; echo "Backed up old skill folder to $bak"
  fi
  ln -sfn "$here/skill" "$skill"
  skill_msg="  Skill: $skill -> $here/skill   (use /poe2 in Claude Code)"
else
  skill_msg="  Skill: skipped (Claude Code not found; the poe2 menu works without it - re-run install.sh after installing Claude Code to add /poe2)"
fi

state="${XDG_CONFIG_HOME:-$HOME/.config}/poe2-coach/build.md"
[ -f "$state" ] || cp "$here/skill/build.template.md" "$state"

echo "Installed:"
echo "  CLI:   ~/.local/bin/poe2 -> $here/bin/poe2"
echo "$skill_msg"
echo "  State: $state   (your personal build notes; not in git)"
command -v poe2 >/dev/null || echo "Note: add ~/.local/bin to your PATH."
