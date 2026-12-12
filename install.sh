#!/usr/bin/env bash
# Installs poe2-coach: the `poe2` CLI into ~/.local/bin and the Claude Code skill into ~/.claude/skills/poe2.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$HOME/.local/bin" "$HOME/.claude/skills" "${XDG_CONFIG_HOME:-$HOME/.config}/poe2-coach"
chmod +x "$here/bin/poe2"
ln -sfn "$here/bin/poe2" "$HOME/.local/bin/poe2"

skill="$HOME/.claude/skills/poe2"
if [ -e "$skill" ] && [ ! -L "$skill" ]; then
  mv "$skill" "$skill.bak.$(date +%s)"; echo "Backed up old skill folder to $skill.bak.*"
fi
ln -sfn "$here/skill" "$skill"

state="${XDG_CONFIG_HOME:-$HOME/.config}/poe2-coach/build.md"
[ -f "$state" ] || cp "$here/skill/build.template.md" "$state"

echo "Installed:"
echo "  CLI:   ~/.local/bin/poe2 -> $here/bin/poe2"
echo "  Skill: $skill -> $here/skill   (use /poe2 in Claude Code)"
echo "  State: $state   (your personal build notes; not in git)"
command -v poe2 >/dev/null || echo "Note: add ~/.local/bin to your PATH."
