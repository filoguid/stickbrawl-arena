# How to Run the Combat Vertical Slice Prototype

> **PROTOTYPE — NOT FOR PRODUCTION**
>
> Questions this prototype answers:
>
> - **Movement OQ-9**: is the live-target knockback envelope (~J/20) dramatic enough for Pillar 2?
> - **Weapons/Combat**: does 5-hits-to-kill Mocio pacing (0.45s cycle) feel right?
> - **First measurement of the corpse launch** (J/6 — DEAD skips the lerp)
> - **Headshot feel**: does 2.5× + bigger knockback reward aim?

## Prerequisites

- **Godot 4.6** installed
- No Web export needed for this run — editor only

## Run in editor

1. Launch Godot 4.6 → **Import Project** → select `prototypes/combat-vertical-slice/project.godot`
2. Press **F5**
3. You should see: the notebook arena (as movement-arena), your pink stickman on
   the left, a sky-blue bot on the right that walks toward you and stops at
   melee range. HUD shows FPS, Player HP, Bot HP, hit/kill counters.

## Controls

| Input | Effect |
|-------|--------|
| **WASD** | Move |
| **LMB (mouse)** | Mocio swing toward the mouse cursor (80° arc, 90 px reach, 0.45s cycle) |
| **T** | A/B swing mode: COMMITTED (GDD default, direction locks at click) vs MOUSE-TRACKING (arc follows the mouse during the 0.28s window) |
| **B** | Toggle bot chase on/off (off = standing target for clean measurements) |
| **K** | Respawn the bot (fresh 100 HP) |
| **R** | Reset both stickmen + counters |
| **SPACE** | Random self-knockback 1500 (movement feel regression) |

## Protocol (~15 min)

Watch the Output console for `[HIT]`, `[KILL]`, `[SHOVE]` lines.

1. **Combat pacing (the core loop)**: fight the chasing bot. Kill it 3-4 times
   (K to respawn). Does the 5-hit kill feel like a fight (not a chore, not
   instant)? Does the 0.45s swing cycle feel responsive?
2. **Knockback readability (OQ-9)**: does each hit visibly shove the bot? Does
   the shove read as "I hit them" even at ~26-35 px? Press **B** (bot stands),
   hit it once, read the `[SHOVE] LIVE` line — expect ~35 px for J=700.
3. **Corpse launch (the spectacle)**: on the killing blow, watch the corpse fly
   and tumble. The `[SHOVE] CORPSE` line should read ~100-117 px — ~4× the live
   shove. Does the kill feel like "a physical event you'd tell a friend about"
   (the game's Anchor Fantasy)?
4. **Headshot**: with the bot standing (B), aim the swing at the TOP of the
   capsule (the head end — it tumbles with rotation). `[HIT] loc=HEAD dmg=50`
   should fire → 2-hit kill. Does landing it feel earned?
5. **Chaos check**: turn chase back on (B), fight while both of you are moving,
   spam swings mid-knockback. Anything unreadable, unfair, or broken?
6. **A/B — swing aiming** (playtest question raised 2026-07-05): kill the bot a
   couple of times in COMMITTED mode (default), press **T**, kill it a couple of
   times in MOUSE-TRACKING mode. Which one feels better? Does tracking make the
   Mocio too strong / turn it into a lawnmower, or does committed feel clunky?
   The verdict feeds weapons.md Rule 4.

## Headless auto-test (already passing — regression check)

```
godot --headless --fixed-fps 60 --path . --script res://headless_combat_test.gd
```

Expected: `[TEST] PASS — 5 body hits killed the bot; corpse launched and settled`.

## What to report

Fill the `REPORT.md` results table: pacing verdict, knockback readability,
corpse-launch feel, headshot feel, any bugs. That report feeds the OQ-9 verdict
and the Combat/Weapons GDD reviews.

## Limitations (deliberate shortcuts)

- **Geometric arc test instead of Area2D** swing hitbox — same gameplay result;
  Area2D timing semantics are a production Combat concern
- **Bot is harmless** (chases, never attacks) — the question is weapon feel,
  not threat; bot AI has no GDD yet
- **No weapon pickup/drop/rings**, no Slingshot/Bomb/Banana, no Danger Zone
- **No audio** (mop slap SFX would strengthen the thwack — note for Audio)
- **Spin is a random-sign torque impulse** — production uses off-center impulses
  (weapons.md ±30 px offset)
- Placeholder rectangle visuals (same as movement-arena)
