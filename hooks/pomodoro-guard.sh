#!/usr/bin/env bash
# pomodoro-guard.sh - UserPromptSubmit hook. Enforces the shared cross-agent
# Pomodoro clock: during a BREAK window the user's prompt is suppressed (exit 2 +
# stderr) so no agent answers them - it nudges them to go breathe/stretch.
#
# The break is for the USER, not the agents: this only gates new user prompts.
# Autonomous agent work already in flight is never interrupted.
#
# Soft lock: a prompt starting with "!pomodoro-override" (or "!דלג") bypasses
# the rest of the current break.
#
# FAIL-OPEN by design: any error -> allow the prompt. A break tool that eats
# real prompts on a bug is worse than one that occasionally misses a break.
#
# Wired as: UserPromptSubmit (no matcher). python3 reads the hook JSON from
# stdin directly and owns the exit code (0 = allow, 2 = block).
set -u
python3 -c '
import json, os, sys, time
sys.path.insert(0, os.path.expanduser("~/.claude/pomodoro"))
try:
    import pomodoro_lib as P
except Exception:
    sys.exit(0)  # lib missing -> allow

def allow():
    sys.exit(0)

def allow_with_context(msg):
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "UserPromptSubmit", "additionalContext": msg}}))
    sys.exit(0)

try:
    d = json.load(sys.stdin)
except Exception:
    allow()

prompt = (d.get("prompt") or "").strip()
low = prompt.lower()
t = P.now()
s = P.load()

# Whole system paused -> always allow.
if s.get("paused"):
    s["last_activity_epoch"] = t; P.save(s); allow()

# Emergency override keyword: bypass the rest of the current break.
if low.startswith("!pomodoro-override") or prompt.startswith("!דלג"):
    phase, _, _ = P.phase_at(s, t)
    if phase == "break":
        s["override_until_epoch"] = P.break_end_epoch(s, t)
    s["last_activity_epoch"] = t
    P.save(s)
    allow_with_context(
        "Pomodoro: the user prefixed an emergency OVERRIDE token "
        "(!pomodoro-override / !דלג) to bypass a forced break. That "
        "literal token is a control prefix, NOT part of the request - ignore it "
        "and answer the rest of the prompt normally.")

# Idle reset: long gap since the last prompt -> start a fresh hour now.
if s.get("cycle_start_epoch", 0) <= 0 or P.is_idle(s, t):
    s["cycle_start_epoch"] = t
    s["last_activity_epoch"] = t
    P.save(s)
    allow()

# Active override window -> allow.
if P.override_active(s, t):
    s["last_activity_epoch"] = t; P.save(s); allow()

phase, secs_left, _ = P.phase_at(s, t)
if phase == "work":
    s["last_activity_epoch"] = t; P.save(s); allow()

# BREAK: block the prompt. Do NOT bump last_activity (lets idle-reset forgive
# a user who goes silent through the break).
m = P.mins(secs_left)
resume = time.strftime("%H:%M", time.localtime(t + secs_left))
sys.stderr.write(
    "\n\U0001F9D8  POMODORO BREAK  -  agents are off the clock for ~%d more min "
    "(until ~%s).\n\n"
    "You worked a full hour across all your agents. Step away from the keyboard:\n"
    "  - Stand up, roll your shoulders, look ~6m away for 20 sec.\n"
    "  - Breathe: 4 sec in, 6 sec out, x5.\n"
    "  - Get water.\n\n"
    "I will not answer work questions until the break ends.\n"
    "Genuine emergency? Resend your prompt prefixed with:  !pomodoro-override\n"
    % (m, resume))
sys.exit(2)  # exit 2 on UserPromptSubmit suppresses the prompt; stderr shown to user
'
exit $?
