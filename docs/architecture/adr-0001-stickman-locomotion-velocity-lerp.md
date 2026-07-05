# ADR-0001: Stickman Locomotion — Velocity-Lerp Steering, No Hard Speed Clamp

## Status

Accepted

## Date

2026-07-05

## Last Verified

2026-07-05

## Decision Makers

Francesco Guidieri (approved resume + autonomous revision), gameplay-programmer +
systems-designer analysis (Movement GDD), prototyper (movement-arena validation run
2026-05-17), design-review finding 2026-05-17 (movement-review-log.md).

## Summary

The Movement GDD's original steering-force model (`apply_central_force((desired − current) × 700)`)
is numerically non-convergent at 60Hz and was proven broken by the `movement-arena` prototype.
We adopt the prototype-validated **velocity-lerp steering model**
(`linear_velocity = linear_velocity.lerp(desired_velocity, min(K·delta, 1))`, K = 10) as the
production locomotion model for all stickmen, and **remove the per-frame hard speed clamp**
(`V_MAX`) because under the lerp it is redundant as a safety and destroys weapon-knockback
differentiation (Pillar 2).

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.6 (validated on 4.6.2.stable, editor + Web/HTML5 export) |
| **Domain** | Physics |
| **Knowledge Risk** | LOW — `RigidBody2D.linear_velocity`, `lerp`, `apply_central_impulse` are stable APIs present since 4.0; Godot 4.6's Jolt-by-default change affects 3D physics only, 2D remains GodotPhysics2D |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`, `prototypes/movement-arena/REPORT.md` (empirical validation on 4.6.2) |
| **Post-Cutoff APIs Used** | None |
| **Verification Required** | Knockback-feel envelope (live-target shove distance) in the `combat-vertical-slice` prototype — see Validation Criteria |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | None |
| **Enables** | Future ADRs: stickman scene structure, Combat knockback magnitude calibration |
| **Blocks** | Movement system implementation stories (Sprint 1); Combat knockback tuning |
| **Ordering Note** | Combat's weapon knockback values (K_min/K_max per weapon) must be tuned against this model's decay envelope, not the force model's |

## Context

### Problem Statement

The Movement GDD (F1/Rule 2) specified input-to-motion translation via
`apply_central_force((desired_velocity − linear_velocity) × STEERING_STRENGTH)` with
`STEERING_STRENGTH = 700`. This is the explicit-Euler integration of the steering equation
`dv/dt = K(desired − v)`, which diverges when `K·dt > 2`. At 60Hz, `K·dt = 700 × 0.0167 ≈ 11.7`
— the body receives a Δv of ~3300 px/s in a single frame and shoots off-screen in ~2 frames.
The `movement-arena` prototype (2026-05-17) confirmed the defect empirically and validated a
working alternative. The GDD cannot go to implementation with a broken core formula; four other
GDD sections (Rule 3, Rule 5, Rule 7, F3, F4) were written assuming force-model semantics and
must be reconciled with whatever model replaces it.

Secondarily, the GDD's F4 hard speed clamp (`linear_velocity` clamped to 400 px/s every frame
in ACTIVE state) cancels weapon knockback on live stickmen within one frame: an 800 px/s mop
shove and a 2400 px/s bomb launch both become 400 px/s. This erases the knockback
differentiation that Pillar 2 ("Le Armi Sono il Dramma") depends on, and contradicts the GDD's
own Rule 7 and F3 (which describe a live stickman feeling a 1200 px/s hit over a sustained
window).

### Current State

No production Movement code exists yet (pre-production). The prototype
(`prototypes/movement-arena/stickman.gd`) uses the lerp model with K = 10 and was validated:
120 fps sustained (editor + Chrome HTML5, 4 stickmen), 0 NaN, 0 clipping, feel assessed
"all OK" with zero tuning iterations. The prototype retained the hard clamp but only ever
tested a single impulse magnitude, so it could not expose the differentiation problem.

### Constraints

- Web (HTML5) is the primary target: 60 fps in browser with 4 simultaneous `RigidBody2D` stickmen
- Physics ticks locked at 60Hz for MVP (Movement GDD Locked table)
- Knockback must coexist with input in the same velocity space (no artificial stun state — Movement Rule 7)
- Corpse physics must remain unconstrained for comedy reads (Movement Rule 6/DEAD state)
- MVP timeline: 4 weeks; the model must be the prototype-validated one, not a new unvalidated variant

### Requirements

- Input-driven speed converges to `MOVE_SPEED` (400 px/s) and never exceeds it
- Knockback impulses remain visible and proportional to magnitude on live targets (Pillar 2)
- No runaway velocity under chained knockbacks
- Deterministic, frame-rate-tolerant behavior at fixed 60Hz tick
- Per-stickman `_physics_process` cost ≤ 0.05 ms (Movement AC-M-P02)

## Decision

Adopt the **velocity-lerp steering model** for all stickman locomotion, and **remove the hard
speed clamp** in all states.

Per `_physics_process(delta)`, ACTIVE state only:

```gdscript
var desired_velocity := input_vector * MOVE_SPEED      # |input_vector| ≤ 1.0
var alpha := minf(STEERING_STRENGTH * delta, 1.0)      # STEERING_STRENGTH = 10 (range 8–15)
linear_velocity = linear_velocity.lerp(desired_velocity, alpha)
```

- **DEAD state skips the lerp entirely** (not "lerp toward zero" — a corpse must not brake
  itself). Only `linear_damp` decays corpse motion.
- **Knockback** continues to arrive as `apply_central_impulse(J)` after the lerp (Movement
  Rule 3, unchanged). The impulse lands un-attenuated on its first frame; on subsequent frames
  the lerp + damping bleed the excess geometrically (~25%/frame at defaults).
- **No hard clamp**: input-driven speed is bounded by construction (the lerp target has
  magnitude ≤ `MOVE_SPEED`); overspeed from knockback decays with combined rate
  ≈ `STEERING_STRENGTH + linear_damp` = 16/s.

### Architecture

```
Input / Bot AI ──input_vector──▶ ┌───────────────────────────────┐
                                 │ Movement (_physics_process)   │
H&D ──consume_knockback()──▶     │ 1. guard: velocity.is_finite  │
                                 │ 2. ACTIVE: velocity lerp (F1) │──▶ RigidBody2D.linear_velocity
Combat ──apply_external_─────▶   │ 3. apply knockback impulse    │        │
         impulse (corpses)       │    (no clamp in any state)    │        ▼
                                 └───────────────────────────────┘  Godot 2D solver
                                                                    (damping, contacts)
```

### Key Interfaces

```gdscript
# Unchanged from Movement GDD — this ADR changes internals, not contracts:
Movement.input_vector: Vector2                       # set by Input (player) / Bot AI (bots)
Movement.apply_external_impulse(impulse: Vector2)    # 1-arg method ON the stickman body (Rule 10)
Movement.get_state() -> State                        # ACTIVE | DEAD
HealthDamage.consume_knockback(self) -> Vector2      # pulled each frame

# Constants (registry):
MOVE_SPEED = 400.0          # px/s — lerp target = soft speed bound
STEERING_STRENGTH = 10.0    # 1/s lerp rate; alpha = min(K*delta, 1.0)
```

### Implementation Guidelines

- Order inside `_physics_process`: finite-velocity guard → (ACTIVE only) velocity lerp →
  knockback impulse. Never reorder impulse before lerp (would attenuate fresh knockback by
  one lerp step).
- Use `minf(STEERING_STRENGTH * delta, 1.0)` — the `minf` clamp keeps the model stable for
  any future K or tick-rate change.
- `gravity_scale = 0.0` on the stickman `RigidBody2D` (top-down 2D; Godot default 1.0 drops
  the body off-screen — prototype-confirmed).
- Teleports (spawn, reset) must use the freeze pattern:
  `freeze = true → set position/velocities → call_deferred(&"_unfreeze")`.
- **Designer rule of thumb** for Combat knockback tuning: live-target shove distance
  measured ≈ **J/20 px** at defaults (validation run 2026-07-05: 39/59/119 px for
  J = 800/1200/2400 — a consistent 0.79× of the continuous approximation
  `J / (STEERING_STRENGTH + linear_damp)`, i.e. the 60Hz discretization factor);
  corpse shove measured ≈ **0.87 × `J / linear_damp`** (`combat-vertical-slice`
  2026-07-05: launches 102–153 px, 3 consistent measurements) → **live/corpse
  differential ≈ 4× (measured)** — death launches read bigger, on purpose. The
  theoretical continuous ratio (≈ 2.9×) may be quoted only if labeled *theoretical*.

## Alternatives Considered

### Alternative 1: Keep the force model, retune into the stable region

- **Description**: keep `apply_central_force((desired − v) × K)` but lower K so `K·dt < 1`
  (K ≤ 60 at 60Hz).
- **Pros**: forces compose "purely" with the solver; no direct velocity writes.
- **Cons**: entirely unvalidated (prototype validated the lerp, not a retuned force model);
  convergence and damping interact less predictably; equivalent behavior to the lerp in the
  stable region anyway (the lerp IS the implicit integration of the same steering intent).
- **Estimated Effort**: new prototype cycle to validate (~1 session).
- **Rejection Reason**: PROCEED verdict explicitly locks the lerp approach
  (`REPORT.md`: "Lerp-based input-to-motion mapping — PROCEED locks this approach, not
  steering-force"). Re-validating a mathematically equivalent model wastes a prototype cycle.

### Alternative 2: Keep the hard speed clamp (with the lerp model)

- **Description**: retain `if ACTIVE and |v| > V_MAX: v = v.normalized() * V_MAX` after the lerp.
- **Pros**: absolute guarantee against overspeed; one line.
- **Cons**: erases weapon-knockback differentiation on live targets within one frame (800 and
  2400 px/s impulses become indistinguishable) — direct Pillar 2 violation; contradicts Rule 7's
  "feel the hit" window and F3's worked example; redundant as a safety because the lerp already
  removes a fixed fraction of any excess per frame (chained knockbacks converge, they cannot
  compound).
- **Estimated Effort**: none (it's removal we're deciding).
- **Rejection Reason**: harmful to a pillar, redundant as a safety. Walls bound the arena;
  nothing can leave the play space.

### Alternative 3: Excess-preserving steering (lerp only within the input envelope)

- **Description**: apply the lerp only to the component of velocity inside the `MOVE_SPEED`
  envelope, letting `linear_damp` alone decay knockback overspeed — maximizes knockback
  visibility on live targets (shove ≈ J/6 instead of J/16).
- **Pros**: biggest knockback drama for live stickmen; input never "fights" the launch.
- **Cons**: unvalidated; more complex; risks the inverse problem (knockback overwhelms control,
  breaking Rule 7's "can steer through it"); live/corpse differentiation disappears.
- **Estimated Effort**: ~0.5 session prototype variant.
- **Rejection Reason**: not validated by the prototype. **Retained as the designated fallback**
  if the `combat-vertical-slice` prototype shows the J/16 envelope is too weak for Pillar 2
  (Movement OQ-9).

## Consequences

### Positive

- Core locomotion formula is stable, prototype-validated, and frame-rate-tolerant
- Knockback magnitude differentiation preserved on live targets (Pillar 2)
- Corpse launches travel ~4× farther than live shoves for the same impulse (measured,
  `combat-vertical-slice` 2026-07-05) — death reads as spectacle (Pillar 4) with zero extra code
- Runaway-velocity scenario structurally impossible (geometric decay of excess)
- One constant fewer (`V_MAX` folded into `MOVE_SPEED`)

### Negative

- Live-target knockback displacement is modest (measured ≈ J/20: 2400 px/s roster max →
  ~120 px). If playtest wants "launched across the arena" for live targets, Combat must raise
  J values or we fall back to Alternative 3 (tracked as Movement OQ-9)
- Direct `linear_velocity` writes partially override solver state each frame — collision
  response quality relies on the write being *partial* (α < 1) and on 60Hz tick lock.
  The write lands in `_physics_process` (not `_integrate_forces`), one step behind the
  solver's contact pass — the 0-clipping result is prototype *evidence*, not an analytical
  guarantee (Movement Rule 2b documents this; AC-M-F08/F09 regression-cover it)
- Effective cruise speed sits slightly below `MOVE_SPEED` because damping opposes the lerp
  each step (prototype feel was validated with this interaction included; exact cruise speed
  is measured in playtest, not specified)

### Neutral

- `STEERING_STRENGTH` changes meaning: force coefficient (700, range 400–1500) → lerp rate
  per second (10, range 8–15). Registry and all GDD references updated.
- Rule 7's "feel the hit" window shortens from ~0.3–0.5s (force-model prose) to ~0.1–0.25s
  (measured decay at defaults). The prototype user judged the feel correct.

## Risks

| Risk | Probability | Impact | Mitigation |
|------|------------|--------|-----------|
| Live-target knockback too subtle for Pillar 2 at J/16 envelope | Medium | High (pillar) | Validate in `combat-vertical-slice`; fallback = Alternative 3; Combat can also raise J values (registry range extended to 2400) |
| Velocity writes degrade contact resolution in dense 4-body pile-ups | Low | Medium | Prototype showed 0 clipping with 4 stickmen; AC-M-E01/E02 regression-test it |
| Tick-rate change (browser throttle) shifts feel | Low | Low | 60Hz locked for MVP; `minf(K·dt, 1)` keeps model stable regardless |

## Performance Implications

| Metric | Before | Expected After | Budget |
|--------|--------|---------------|--------|
| CPU (frame time) | n/a (no production code) | ~0.005 ms/stickman (1 lerp + 1 impulse; prototype: 4 stickmen at 120 fps) | ≤ 0.05 ms/stickman (AC-M-P02) |
| Memory | n/a | No allocations in hot path (Vector2 value types) | 0 heap allocs (AC-M-P03) |
| Load Time | unchanged | unchanged | — |

## Migration Plan

Pre-production — no code migration; this is a design-document migration:

1. Movement GDD revised: Rule 2/5/6/7, F1/F3/F4, Tuning Knobs, ACs, constants (done with this ADR)
2. Registry updated: `movement_steering_force` expression, `movement_steering_strength` = 10,
   `movement_max_speed` semantics, `movement_combined_velocity` expression (done)
3. Combat GDD knockback magnitudes: re-check against the J/16 live-shove envelope during the
   `combat-vertical-slice` prototype — adjust weapon K values there, not before

**Rollback plan**: if `combat-vertical-slice` fails the knockback-feel gate, adopt
Alternative 3 (excess-preserving steering) via a superseding ADR; the interface contracts are
unchanged so only F1's internals and F3's envelope math move.

## Validation Criteria

- [x] **Addendum validation run 2026-07-05** (`movement-arena`, editor, RTX 4050): linear
      differentiation confirmed (39/59/119 px for J = 800/1200/2400 — perfectly proportional),
      no runaway under chained impulses, feel baseline unchanged, displacement a consistent
      0.79× of the continuous prediction (→ tuning formula J/20). See REPORT.md addendum.
- [x] `combat-vertical-slice` prototype (2026-07-05, PROCEED): Mocio combat loop validated —
      pacing confirmed by playtest, live shove ≈ J/20 in combat, corpse launch measured
      102–153 px (~0.87× of J/6, 3 consistent runs), live/corpse differential ≈ 4×, Alt 3
      fallback not triggered. **Knockback mechanism: RESOLVED. Pillar-2 spectacle
      (corpse-launch drama) remains an OPEN validation gate** (Movement OQ-9): inconclusive
      at placeholder fidelity — sign-off at the full-round playtest with SFX/VFX/camera shake;
      bomb-vs-mocio differentiation check moves there too (bomb not yet prototyped).
- [ ] AC-M-F11 (input speed bounded by MOVE_SPEED) and AC-M-F12 (knockback NOT hard-clamped,
      monotonic decay) pass in `tests/unit/movement/`
- [ ] AC-M-E01/E02 (wall press, 2-body pile-up: no clipping, no NaN) pass
- [ ] 60 fps sustained in Chrome with 4 stickmen + combat load (AC-M-P01 evidence)

## GDD Requirements Addressed

| GDD Document | System | Requirement | How This ADR Satisfies It |
|-------------|--------|-------------|--------------------------|
| `design/gdd/movement.md` | Movement | F1 — input-to-motion translation converging to MOVE_SPEED | Velocity-lerp model, unconditionally stable at 60Hz, prototype-validated |
| `design/gdd/movement.md` | Movement | Rule 7 — input never suppressed during knockback | Lerp keeps steering live during launch; excess decays geometrically |
| `design/gdd/movement.md` | Movement | Rule 6 — corpse physics unconstrained for comedy | DEAD skips lerp; damping-only decay → ~4× farther corpse launches (measured) |
| `design/gdd/weapons.md` | Weapons | Pillar 2 — per-weapon knockback must feel different | No hard clamp: shove distance ∝ impulse magnitude (≈ J/16 live) |
| `design/gdd/combat-hit-detection.md` | Combat | Knockback dispatch via H&D accumulate → Movement consume | Contract unchanged; only decay envelope semantics updated |

## Related

- `prototypes/movement-arena/REPORT.md` — empirical validation (PROCEED, 2026-05-17)
- `design/gdd/reviews/movement-review-log.md` — review that mandated this ADR (blocking items 1–2)
- Future ADR: stickman scene structure (RigidBody2D + visual child — unblocked 2026-07-05:
  Movement OQ-10 resolved, child rendering NOT reproduced on current driver; sibling-sync
  retained as documented fallback)
