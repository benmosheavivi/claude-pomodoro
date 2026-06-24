#!/usr/bin/env bash
# pomodoro-announce.sh - SessionStart hook. If a break is currently active when
# an agent session opens, inject context so the agent already knows (before the
# user's first prompt) that it's break time. Silent during work. Fail-open (exit 0).
#
# Wired as: SessionStart (appended alongside existing SessionStart hooks).
set -u
python3 -c '
import json, os, sys
sys.path.insert(0, os.path.expanduser("~/.claude/pomodoro"))
try:
    import pomodoro_lib as P
except Exception:
    sys.exit(0)

t = P.now()
s = P.load()
if s.get("paused") or s.get("cycle_start_epoch", 0) <= 0 or P.is_idle(s, t):
    sys.exit(0)
if P.override_active(s, t):
    sys.exit(0)

phase, secs_left, _ = P.phase_at(s, t)
if phase != "break":
    sys.exit(0)

m = P.mins(secs_left)
msg = (
    "POMODORO BREAK is active (~%d min left). The user is on a "
    "keyboard break - the UserPromptSubmit guard will block their prompts until "
    "the break ends. If they reach you, gently remind them to rest (breathe / "
    "stretch / water) rather than starting new work. They can force an answer in "
    "a real emergency by prefixing their prompt with !pomodoro-override." % m
)
print(json.dumps({"hookSpecificOutput": {
    "hookEventName": "SessionStart", "additionalContext": msg}}))
'
exit 0
