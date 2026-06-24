#!/usr/bin/env bash
# pomodoro-tick.sh - run every 60s by a launchd LaunchAgent (NOT a Claude hook).
# Fires a macOS banner the moment a break begins / ends, even when the user is idle
# or away from the keyboard (the break is for them). One-shot per cycle via latch
# files so it dings once, not every minute. Silent + exit 0 on any error/idle.
set -u

note() {
  # $1=title  $2=text  $3=subtitle
  osascript >/dev/null 2>&1 <<NOTIF
display notification "$2" with title "$1" subtitle "$3" sound name "Submarine"
NOTIF
}

action="$(python3 -c '
import os, sys, glob
sys.path.insert(0, os.path.expanduser("~/.claude/pomodoro"))
try:
    import pomodoro_lib as P
except Exception:
    sys.exit(0)

t = P.now()
s = P.load()

# Nothing to announce if paused, clock never started, or the user is idle/away
# (a stale clock will reset on his next prompt - no point dinging).
if s.get("paused") or s.get("cycle_start_epoch", 0) <= 0 or P.is_idle(s, t):
    sys.exit(0)
if P.override_active(s, t):
    sys.exit(0)

phase, secs_left, idx = P.phase_at(s, t)
latch_dir = P.DIR

def latch(kind, i):
    return os.path.join(latch_dir, ".%s-announced-%d" % (kind, i))

def fired(path):
    try:
        open(path, "x").close(); return False   # created -> not fired before
    except FileExistsError:
        return True
    except Exception:
        return True  # cannot latch -> stay silent to avoid repeat spam

# Clean up old latches (keep current + previous cycle).
try:
    for f in glob.glob(os.path.join(latch_dir, ".break-announced-*")) + \
             glob.glob(os.path.join(latch_dir, ".work-announced-*")):
        try:
            i = int(f.rsplit("-", 1)[1])
            if i < idx - 1:
                os.remove(f)
        except Exception:
            pass
except Exception:
    pass

m = P.mins(secs_left)
if phase == "break":
    if not fired(latch("break", idx)):
        print("BREAK\t%d" % m)
elif phase == "work" and idx >= 1:
    # entered a work phase that follows a break (not the very first hour)
    if not fired(latch("work", idx)):
        print("WORK\t%d" % m)
')"

[ -z "$action" ] && exit 0
kind="${action%%	*}"
mins="${action#*	}"
if [ "$kind" = "BREAK" ]; then
  note "🧘 Pomodoro break - 10 min" "Stand up, breathe, stretch, water. Agents keep working; you rest." "~$mins min left"
elif [ "$kind" = "WORK" ]; then
  note "✅ Break over - back to work" "Your agents are answering again." "next break in ~$mins min"
fi
exit 0
