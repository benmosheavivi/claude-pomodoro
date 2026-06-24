---
name: pomodoro
description: "Control the cross-agent Pomodoro forced-break system (a shared 60-min-work / 10-min-break clock that all Claude Code agents obey, enforced by a UserPromptSubmit hook). Use when the user types /pomodoro or asks to check the break timer, pause/stop the breaks, resume them, skip the current break, or reset the hour. Triggers: 'pomodoro status', 'how long until my break', 'pause pomodoro / stop the breaks', 'resume pomodoro', 'skip this break', 'reset the timer', and Hebrew equivalents ('כמה זמן עד ההפסקה', 'עצור הפסקות', 'דלג על ההפסקה', 'אפס טיימר')."
---

# pomodoro

Manual control for the shared Pomodoro break system. Enforcement itself is automatic (a `UserPromptSubmit` hook blocks prompts during a break; a launchd ticker sends the macOS break banner). This skill is the on-demand control surface.

The clock is one shared anchor in `~/.claude/pomodoro/state.json` - all agents read it, so status/pause/skip/reset affect every agent at once.

## Usage

Run the control script and relay its one-line output to the user:

```bash
python3 ~/.claude/skills/pomodoro/scripts/pomodoro_ctl.py <command>
```

Commands:
- `status` - current phase (work/break), minutes left, and any override/pause flags. (Default if the user is vague.)
- `pause` - turn enforcement off entirely; no forced breaks until resumed.
- `resume` - re-enable enforcement and start a fresh hour now.
- `skip` - bypass the current (or imminent) break and keep working.
- `reset` - start a fresh 60-minute hour right now.

## Notes

- Default rhythm is 60 min work + 10 min break (70-min cycle), idle-reset after 30 min away. These live in `state.json` under `config` (`work_secs`, `break_secs`, `idle_reset_secs`) - edit there to retune.
- In-the-moment escape during a break without this skill: the user can resend their prompt prefixed with `!pomodoro-override` (Hebrew `!דלג`).
- Map natural language to a command (e.g. "stop nagging me" → `pause`, "I'm back" / "start over" → `reset`), run it, and report the result. Pick the obvious command yourself; only ask if genuinely ambiguous.
