#!/usr/bin/env python3
"""Control surface for the cross-agent Pomodoro break system.

Usage:
  pomodoro_ctl.py status        # phase + minutes left + flags
  pomodoro_ctl.py pause         # disable enforcement entirely
  pomodoro_ctl.py resume        # re-enable (restarts the clock fresh)
  pomodoro_ctl.py skip          # bypass the current/upcoming break
  pomodoro_ctl.py reset         # start a fresh hour now
"""
import os, sys, glob, time

sys.path.insert(0, os.path.expanduser("~/.claude/pomodoro"))
import pomodoro_lib as P


def _clear_latches():
    for f in glob.glob(os.path.join(P.DIR, ".break-announced-*")) + \
             glob.glob(os.path.join(P.DIR, ".work-announced-*")):
        try:
            os.remove(f)
        except Exception:
            pass


def status():
    t = P.now()
    s = P.load()
    if s.get("paused"):
        return "⏸  Pomodoro PAUSED (enforcement off). `/pomodoro resume` to re-enable."
    if s.get("cycle_start_epoch", 0) <= 0 or P.is_idle(s, t):
        return "🕒 Pomodoro idle - clock starts on your next prompt (60 min work / 10 min break)."
    if P.override_active(s, t):
        left = P.mins(s["override_until_epoch"] - t)
        return "⏭  Override active (~%d min) - breaks bypassed." % left
    phase, secs_left, idx = P.phase_at(s, t)
    m = P.mins(secs_left)
    resume = time.strftime("%H:%M", time.localtime(t + secs_left))
    if phase == "work":
        return "💪 WORK - ~%d min until the next break (at ~%s). Hour #%d." % (m, resume, idx + 1)
    return "🧘 BREAK - ~%d min left (work resumes ~%s). Go stretch." % (m, resume)


def pause():
    s = P.load(); s["paused"] = True; P.save(s); _clear_latches()
    return "⏸  Pomodoro paused. No forced breaks until `/pomodoro resume`."


def resume():
    s = P.load()
    s["paused"] = False
    s["cycle_start_epoch"] = P.now()
    s["last_activity_epoch"] = P.now()
    s["override_until_epoch"] = 0
    P.save(s); _clear_latches()
    return "▶️  Pomodoro resumed - fresh hour started now."


def skip():
    t = P.now(); s = P.load()
    s["override_until_epoch"] = P.break_end_epoch(s, t)
    P.save(s)
    left = P.mins(s["override_until_epoch"] - t)
    return "⏭  Skipping this break - breaks bypassed for ~%d min." % left


def reset():
    s = P.load()
    s["cycle_start_epoch"] = P.now()
    s["last_activity_epoch"] = P.now()
    s["override_until_epoch"] = 0
    s["paused"] = False
    P.save(s); _clear_latches()
    return "🔄 Clock reset - fresh hour started now."


CMDS = {"status": status, "pause": pause, "resume": resume, "skip": skip, "reset": reset}

if __name__ == "__main__":
    cmd = (sys.argv[1] if len(sys.argv) > 1 else "status").lower()
    fn = CMDS.get(cmd)
    if not fn:
        print("unknown command %r. use: %s" % (cmd, ", ".join(CMDS)))
        sys.exit(1)
    print(fn())
