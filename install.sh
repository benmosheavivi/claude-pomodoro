#!/usr/bin/env bash
# install.sh - installs the cross-agent Pomodoro forced-break system for Claude Code.
# Idempotent + safe to re-run. Uses $HOME paths, so it works for any user on macOS.
#
# What it does:
#   1. copies the skill, shared lib, and hook scripts into ~/.claude/...
#   2. registers UserPromptSubmit -> pomodoro-guard.sh and SessionStart ->
#      pomodoro-announce.sh in ~/.claude/settings.json (backs up first, never
#      clobbers existing hooks)
#   3. generates + loads a launchd ticker that fires the macOS break banner
#   4. seeds a fresh state.json if none exists
#
# Run from the repo root:   bash install.sh
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE="$HOME/.claude"
SKILL_DIR="$CLAUDE/skills/pomodoro"
LIB_DIR="$CLAUDE/pomodoro"
HOOKS="$CLAUDE/hooks"
SETTINGS="$CLAUDE/settings.json"
LABEL="com.claude-pomodoro"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

echo "Installing cross-agent Pomodoro into $CLAUDE ..."

# 1. copy files -------------------------------------------------------------
mkdir -p "$SKILL_DIR/scripts" "$LIB_DIR" "$HOOKS" "$HOME/Library/LaunchAgents"
cp "$REPO/skill/SKILL.md"               "$SKILL_DIR/SKILL.md"
cp "$REPO/skill/scripts/pomodoro_ctl.py" "$SKILL_DIR/scripts/pomodoro_ctl.py"
cp "$REPO/lib/pomodoro_lib.py"          "$LIB_DIR/pomodoro_lib.py"
cp "$REPO/hooks/pomodoro-guard.sh"      "$HOOKS/pomodoro-guard.sh"
cp "$REPO/hooks/pomodoro-announce.sh"   "$HOOKS/pomodoro-announce.sh"
cp "$REPO/hooks/pomodoro-tick.sh"       "$HOOKS/pomodoro-tick.sh"
chmod +x "$HOOKS/pomodoro-guard.sh" "$HOOKS/pomodoro-announce.sh" "$HOOKS/pomodoro-tick.sh"

# 2. seed state.json (fresh clock) if absent --------------------------------
if [ ! -f "$LIB_DIR/state.json" ]; then
  cat > "$LIB_DIR/state.json" <<'JSON'
{
  "version": 1,
  "cycle_start_epoch": 0,
  "last_activity_epoch": 0,
  "override_until_epoch": 0,
  "paused": false,
  "config": {
    "work_secs": 3600,
    "break_secs": 600,
    "idle_reset_secs": 1800
  }
}
JSON
  echo "  seeded fresh state.json"
fi

# 3. register hooks in settings.json ----------------------------------------
[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
cp "$SETTINGS" "$SETTINGS.bak.pomodoro"
python3 - "$SETTINGS" "$HOOKS" <<'PY'
import json, sys, os
settings, hooks_dir = sys.argv[1], sys.argv[2]
with open(settings) as f:
    s = json.load(f)
hooks = s.setdefault("hooks", {})
GUARD    = os.path.join(hooks_dir, "pomodoro-guard.sh")
ANNOUNCE = os.path.join(hooks_dir, "pomodoro-announce.sh")

def has(event, cmd):
    for grp in hooks.get(event, []):
        for h in grp.get("hooks", []):
            if h.get("command") == cmd:
                return True
    return False

if not has("UserPromptSubmit", GUARD):
    hooks.setdefault("UserPromptSubmit", []).append(
        {"hooks": [{"type": "command", "command": GUARD}]})
if not has("SessionStart", ANNOUNCE):
    hooks.setdefault("SessionStart", []).append(
        {"hooks": [{"type": "command", "command": ANNOUNCE}]})

with open(settings, "w") as f:
    json.dump(s, f, indent=2); f.write("\n")
print("  hooks registered (UserPromptSubmit + SessionStart)")
PY

python3 -c "import json; json.load(open('$SETTINGS'))" \
  && echo "  settings.json OK" \
  || { echo "  settings.json INVALID - restore from $SETTINGS.bak.pomodoro"; exit 1; }

# 4. generate + load launchd ticker -----------------------------------------
cat > "$PLIST" <<PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$HOOKS/pomodoro-tick.sh</string>
  </array>
  <key>StartInterval</key>
  <integer>60</integer>
  <key>RunAtLoad</key>
  <true/>
  <key>StandardErrorPath</key>
  <string>/tmp/pomodoro-tick.err</string>
  <key>StandardOutPath</key>
  <string>/tmp/pomodoro-tick.out</string>
</dict>
</plist>
PLISTEOF

launchctl unload "$PLIST" 2>/dev/null || true
launchctl load -w "$PLIST" 2>/dev/null \
  && echo "  launchd ticker loaded ($LABEL)" \
  || echo "  launchd load skipped (load manually: launchctl load -w $PLIST)"

echo ""
echo "Done. Backup of previous settings: $SETTINGS.bak.pomodoro"
echo "Start a NEW Claude Code session for the hooks to take effect."
echo "Control it anytime with the /pomodoro skill (status / pause / resume / skip / reset)."
