# Prototype: full-round

> **PROTOTYPE — NOT FOR PRODUCTION** (see `.claude/rules/prototype-code.md`)

## Hypothesis

A full round of Stickbrawl Arena — **4 stickmen (player + 3 chaser bots), all 4 weapons,
shrinking danger zone, complete round/match lifecycle (best-of-3)** — holds 60 fps in a
single scene and delivers the four pillars. Specifically, it produces the evidence for the
two open Movement GATEs:

- **G7 — Pillar-2 spectacle**: does the kill (corpse launch at ~4× live shove + kill-shot
  freeze) read as "a physical event you'd tell a friend about"?
- **G8 — Pillar-1 legibility**: is knockback still readable in a 4-stickman melee, as a
  third party (when you're NOT the one hit)?

Secondary questions: weapon rarity distribution feel (W-F7 roll), round pacing (Pillar 3),
and first live validation of the 2026-07-05 design revisions (bomb clamped linear flight +
dead-only AOE, banana peel arming delay, Mocio torque spin).

## How to run

See `HOW_TO_RUN.md`. Short version: open `project.godot` in Godot 4.6, F5.

Headless regression:
```
godot --headless --fixed-fps 60 --path . --script res://headless_fullround_test.gd
```
Expected: `[TEST] PASS — round win credited, KILL_SHOT observed en route to POST_ROUND,
rarity roll deterministic, bomb dead-only-AOE contract verified`.

## Status

**In progress** — code complete, headless auto-test PASS (2026-07-14). Awaiting the human
playtest that produces the G7/G8 verdicts (protocol in `HOW_TO_RUN.md`; results go to
`REPORT.md`).

## Findings

(To be filled after the playtest — see `REPORT.md`.)

- Headless: rarity roll deterministic for fixed seed; FSM transitions correct incl.
  KILL_SHOT time_scale 0.05; bomb dead-only-AOE contract holds (live target damaged via
  apply_damage chain, corpse impulse-only).
- Note from the auto-test: a corpse launched at J=2233 measured 167 px vs ~324-372 px
  open-field prediction — it hit a wall (settle 0.15s). Walled-arena corpse launches will
  often be wall-bounded; the spectacle question (G7) is therefore also about the wall THUD,
  not just distance.
