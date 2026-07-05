# Combat Vertical Slice Prototype

> **PROTOTYPE — NOT FOR PRODUCTION**

## Hypothesis being tested

The first combat loop — **Mocio (mop) vs 1 bot** through the full designed chain
(Combat dispatch → H&D `apply_damage` → `pending_knockback` → Movement consume,
on the ADR-0001 velocity-lerp model) — delivers **Pillar 2: Le Armi Sono il
Dramma**. Specifically:

1. 5-body-hits-to-kill pacing (20 HP × 5 = 100) feels right at 0.45s swing cycle
2. The J/20 live-target shove reads as satisfying knockback (Movement OQ-9)
3. The killing blow's corpse launch (J/6 envelope, lerp off) reads as spectacle
4. The headshot (2.5×, kb 1050) rewards aim

## How to run

See `HOW_TO_RUN.md`. Short version: open `project.godot` in Godot 4.6, F5.
WASD move, **LMB swing toward the mouse**, B toggles bot chase, K respawns the
bot, R resets, SPACE self-knockback.

Headless auto-test of the damage chain (no feel, logic only):

```
godot --headless --fixed-fps 60 --path . --script res://headless_combat_test.gd
```

## Status

**In progress** — harness built + headless chain test PASS (2026-07-05).
Manual feel run: pending.

## Findings

See `REPORT.md`. Headless so far: 5 body hits kill exactly; headshot path
correct (50 dmg, kb 1050); corpse launch measured 102 px vs 117 predicted (J/6);
chasing targets absorb knockback faster than standing ones (their steering
fights the shove) — an emergent property worth a design note.

## Baseline

Copied from `prototypes/movement-arena/` (validated 2026-05-17 + 2026-07-05):
stickman velocity-lerp movement, arena, Crayon Wobble shader. Combat numbers
from `design/gdd/weapons.md` (Mocio), `design/gdd/health-damage.md` (H&D-lite).
