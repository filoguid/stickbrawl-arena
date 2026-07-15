# Prototype Report: full-round

> Status: **PLAYTESTED 2026-07-14** — code complete, headless auto-test PASS, first
> human playtest positive ("bello, mi piace"). G7/G8 formal sign-off pending the two
> specific gate questions (below).

## Hypothesis

A full round — 4 stickmen, 4 weapons, danger zone, round/match lifecycle — holds 60 fps
and delivers the pillars; specifically the kill reads as spectacle (GATE G7) and knockback
stays legible in a 4-stickman melee (GATE G8).

## Approach

Built on the `combat-vertical-slice` baseline (copied, not imported). Added: 3 chaser
bots on the same `input_vector` interface as the player; Slingshot / Bomb / Banana with
the revised weapons.md numbers (bomb = linear flight clamped at 480 px + visual arc,
fuse 1.2s from landing, dead-only AOE; banana = 3 dmg + kb 1600 direct, independent
BananaFloor with 0.3s arm delay, slip 1200 random-dir; slingshot = hold-aim at 50% speed,
550 px/s pellet, 3 ammo); Mocio spin via `apply_torque_impulse(±6000)`; 4 chalk rings
with the deterministic W-F7 rarity roll (seed = match_id·31 + round_n + 12345);
prototype-level danger zone (linear shrink, 5 HP/s DoT); minimal RSM
(ROUND_INTRO 2.0s → FIGHTING → KILL_SHOT time_scale 0.05 ×1.6s → POST_ROUND 3.0s →
best-of-3, simultaneous-death DRAW). ~2,100 lines GDScript across 8 scripts.

## Result

**Headless (measured 2026-07-14):**
- `[TEST] PASS` — round win credited through the full FSM path; KILL_SHOT freeze observed
  (time_scale 0.050); wins table increments; rarity roll deterministic for fixed seed
  (match_id=42, round 0 → [Mocio, Mocio, Bomb, Mocio]).
- Bomb dead-only-AOE contract verified live: alive dummy 100→22 HP via `apply_damage`
  (dmg 78, kb 1895 through the pending_knockback chain); dead dummy HP unchanged,
  impulse-only.
- Corpse launch at J=2233 measured 167 px vs ~324 px open-field prediction — **wall-
  bounded** (settle 0.15s). In this arena most big corpse launches will hit a wall;
  G7 therefore includes "does the wall THUD read as drama".

**Playtest (2026-07-14, Francesco):**
- **Overall verdict: POSITIVE** — "bello, mi piace". First session with the full loop
  (4 stickmen, weapons in rotation, zone, best-of-3): no complaints, no reported bugs,
  no unfair/unreadable moments surfaced spontaneously.
- **G7 kill spectacle: CLOSED — "Sì, ma solo con alcune armi"**. The kill reads as
  tell-a-friend spectacle with the drama weapons; not uniformly across the roster.
  Consistent with the W-F3 legibility decision (common weapons trade per-hit drama for
  cadence; bomb/banana/corpse-launch carry the spectacle). Action: per-weapon drama
  notes feed Audio/VFX GDDs (impact accents where the physics alone isn't enough) —
  NOT a knockback retune.
- **G8 melee legibility: CLOSED — "Quasi sempre"**. Readable in 1v1 and almost always
  in 3-4 melees at placeholder fidelity. Observation note carried to the full-fidelity
  playtest (impact stars + per-weapon SFX should close the residual gap).
- Pacing / danger-zone pressure: no negative signal
- Rarity feel: first roll [Mocio, Mocio, Banana, Slingshot] — in-distribution
- Bugs / unfair moments: none reported

## Metrics

- Headless FSM timings: ROUND_INTRO → FIGHTING at frame 122 (2.0s @60Hz ✓)
- Perf: [ ] (HUD FPS during worst moment — fill from playtest)
- Iterations to green test: 2 agent sessions (interrupted once by session limit)

## Recommendation: **PROCEED**

The mechanical half is proven (headless PASS: FSM, rarity determinism, dead-only AOE
contract), the revised 2026-07-05 design contracts survived contact with a real scene
without a single deviation, and the first human playtest of the complete loop is
positive with zero negative signals. Review mode lean → prototyper recommendation is
final. G7/G8 formal closure recorded separately once the two explicit gate questions
are answered (they gate OQ-9 closure, not this prototype's verdict).

## If Proceeding

- Danger Zone + Stickman Spawning + Bot AI need their GDDs next (this prototype used
  prototype-level stand-ins for all three)
- Production rewrite from scratch per prototype rules; the dead-only AOE, torque spin,
  bomb flight, and peel arm-delay implementations here are reference-only
- Wall-bounded corpse launches: consider whether G7 needs a wall-impact accent
  (SFX/VFX) — feed to Audio/VFX GDDs

## Lessons Learned

- The dead-only AOE contract is implementable exactly as specced — no edge case forced
  a deviation
- Corpse-launch distance predictions (0.87×J/6) assume open field; in a 1280×720 walled
  arena, launches above ~J=1200 routinely wall-out. The drama budget shifts to impact,
  spin, and the freeze — relevant to the G7 sign-off criteria
- 4 stickmen + projectiles + zone ran clean headless; windowed perf to confirm in playtest
