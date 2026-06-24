# claude-pomodoro

A cross-agent **forced-break** system for [Claude Code](https://claude.com/claude-code) on macOS.

One shared 60-min-work / 10-min-break clock that **every** Claude Code session on your Mac obeys. When the break starts, a `UserPromptSubmit` hook blocks your prompts (the break is for *you* - your agents keep running in the background) and a macOS banner tells you to step away. Resume automatically after 10 minutes.

> The break gates *new prompts from you*. Autonomous agent work already in flight is never interrupted.

## Quick start

Ask your Claude (in any project) to set it up, or run it yourself:

```bash
git clone https://github.com/benmosheavivi/claude-pomodoro.git
cd claude-pomodoro
bash install.sh
```

Then **start a new Claude Code session** so the hooks load. That's it.

To let your own Claude do it, just paste:

> Clone https://github.com/benmosheavivi/claude-pomodoro and run its install.sh, then tell me when it's active.

## Controlling it

The installer drops a `/pomodoro` skill. Type `/pomodoro` or just talk to your agent:

| You say | Effect |
|---|---|
| `/pomodoro` or "how long until my break" | **status** - phase + minutes left |
| "pause pomodoro" / "stop the breaks" | **pause** - enforcement off until resumed |
| "resume pomodoro" | **resume** - re-enable, fresh hour now |
| "skip this break" | **skip** - bypass the current break |
| "reset the timer" / "I'm back" | **reset** - fresh 60-min hour now |

In-the-moment emergency during a break: resend your prompt prefixed with `!pomodoro-override`.

## How it works

| Piece | Role |
|---|---|
| `~/.claude/pomodoro/state.json` | the one shared clock anchor (all agents read it) |
| `~/.claude/pomodoro/pomodoro_lib.py` | pure clock logic (phase = function of anchor + now) |
| `pomodoro-guard.sh` (UserPromptSubmit) | blocks your prompts during a break |
| `pomodoro-announce.sh` (SessionStart) | tells a freshly-opened agent it's break time |
| `pomodoro-tick.sh` (launchd, every 60s) | fires the macOS break/return banner even when you're away |
| `/pomodoro` skill | manual control surface |

**Fail-open by design:** any error in the hooks allows the prompt. A break tool that eats real prompts on a bug is worse than one that occasionally misses a break.

## Tuning

Edit `~/.claude/pomodoro/state.json` → `config`:
- `work_secs` (default 3600 = 60 min)
- `break_secs` (default 600 = 10 min)
- `idle_reset_secs` (default 1800 = 30 min; idle longer than this → fresh clock on your next prompt)

## Uninstall

```bash
bash uninstall.sh
```

Removes the files, de-registers the hooks (with a backup of `settings.json`), and unloads the launchd ticker.

## Requirements

macOS (uses `launchctl` + `osascript` for banners), Python 3, Claude Code.
