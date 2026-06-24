#!/usr/bin/env bash
# uninstall.sh - removes the cross-agent Pomodoro system. Safe + idempotent.
# Unregisters the hooks from settings.json (backs up first), unloads the
# launchd ticker, and deletes the installed files.
set -euo pipefail

CLAUDE="$HOME/.claude"
SETTINGS="$CLAUDE/settings.json"
HOOKS="$CLAUDE/hooks"
LABEL="com.claude-pomodoro"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

echo "Uninstalling cross-agent Pomodoro ..."

# unload launchd ticker
launchctl unload "$PLIST" 2>/dev/null || true
rm -f "$PLIST"

# de-register hooks
if [ -f "$SETTINGS" ]; then
  cp "$SETTINGS" "$SETTINGS.bak.pomodoro-uninstall"
  python3 - "$SETTINGS" "$HOOKS" <<'PY'
import json, sys, os
settings, hooks_dir = sys.argv[1], sys.argv[2]
with open(settings) as f:
    s = json.load(f)
hooks = s.get("hooks", {})
targets = {os.path.join(hooks_dir, "pomodoro-guard.sh"),
           os.path.join(hooks_dir, "pomodoro-announce.sh")}
for event in ("UserPromptSubmit", "SessionStart"):
    grps = hooks.get(event)
    if not grps:
        continue
    kept = []
    for grp in grps:
        grp["hooks"] = [h for h in grp.get("hooks", []) if h.get("command") not in targets]
        if grp["hooks"]:
            kept.append(grp)
    if kept:
        hooks[event] = kept
    else:
        hooks.pop(event, None)
with open(settings, "w") as f:
    json.dump(s, f, indent=2); f.write("\n")
print("  hooks de-registered")
PY
fi

# remove files
rm -rf "$CLAUDE/skills/pomodoro" "$CLAUDE/pomodoro"
rm -f "$HOOKS/pomodoro-guard.sh" "$HOOKS/pomodoro-announce.sh" "$HOOKS/pomodoro-tick.sh"
echo "Done. State + scripts removed. Restart your Claude sessions."
