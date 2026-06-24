"""Shared state + clock logic for the cross-agent Pomodoro break system.

One shared clock lives in ~/.claude/pomodoro/state.json. Every agent reads it,
so all sessions on this Mac agree on whether "now" is WORK or BREAK. The clock
is a pure function of one anchor (cycle_start_epoch) and wall-clock now.

FAIL-OPEN by design: callers treat any error here as "allow / do nothing".
"""
import json, os, time, math

DIR = os.path.expanduser("~/.claude/pomodoro")
STATE = os.path.join(DIR, "state.json")

DEFAULT = {
    "version": 1,
    "cycle_start_epoch": 0,      # 0 = clock not started yet
    "last_activity_epoch": 0,    # last user prompt from any agent
    "override_until_epoch": 0,   # breaks bypassed while now < this
    "paused": False,             # whole system off when True
    "config": {
        "work_secs": 3600,       # 60 min work
        "break_secs": 600,       # 10 min break  -> 70 min cycle
        "idle_reset_secs": 1800, # >30 min idle -> fresh clock on next prompt
    },
}


def now():
    return int(time.time())


def load():
    try:
        with open(STATE) as f:
            s = json.load(f)
    except Exception:
        s = {}
    out = dict(DEFAULT)
    out.update({k: s[k] for k in s if k in DEFAULT and k != "config"})
    cfg = dict(DEFAULT["config"])
    if isinstance(s.get("config"), dict):
        cfg.update({k: s["config"][k] for k in s["config"] if k in cfg})
    out["config"] = cfg
    return out


def save(s):
    try:
        os.makedirs(DIR, exist_ok=True)
        tmp = STATE + ".tmp"
        with open(tmp, "w") as f:
            json.dump(s, f, indent=2)
            f.write("\n")
        os.replace(tmp, STATE)  # atomic; safe under concurrent agents
    except Exception:
        pass


def cycle_len(s):
    c = s["config"]
    return c["work_secs"] + c["break_secs"]


def is_idle(s, t):
    """True if the gap since the last prompt means the clock is stale."""
    la = s.get("last_activity_epoch", 0)
    if la <= 0:
        return True
    return (t - la) > s["config"]["idle_reset_secs"]


def phase_at(s, t):
    """Return (phase, secs_left_in_phase, cycle_index).

    phase is 'work' or 'break'. Before the clock starts -> work.
    """
    cs = s.get("cycle_start_epoch", 0)
    if cs <= 0:
        return ("work", s["config"]["work_secs"], 0)
    clen = cycle_len(s)
    delta = t - cs
    idx = delta // clen
    inc = delta % clen
    w = s["config"]["work_secs"]
    if inc < w:
        return ("work", w - inc, idx)
    return ("break", clen - inc, idx)


def break_end_epoch(s, t):
    """Epoch at which the current cycle's break ends (work resumes)."""
    cs = s.get("cycle_start_epoch", 0)
    if cs <= 0:
        return t
    clen = cycle_len(s)
    inc = (t - cs) % clen
    return t + (clen - inc)


def override_active(s, t):
    return t < s.get("override_until_epoch", 0)


def mins(secs):
    return max(1, int(math.ceil(secs / 60.0)))
