# Prototype Report: Movement + Arena

> **Status**: Authored 2026-05-10. Awaiting human run + observation. Sections marked `[FILL AFTER RUNNING]` need user input.

## Hypothesis

The Movement GDD's tuning values (steering-force pattern with `MOVE_SPEED=400`, `STEERING_STRENGTH=700`, `linear_damp=6.0`, `angular_damp=4.0`) will produce "Stick Fight feel" — controlled-chaotic movement that responds to WASD intent but obeys physics overlap with knockback. The Crayon Wobble Shader will run at 60 fps in browser with 4 simultaneous RigidBody2D stickmen + arena (per Movement OQ-3 + shader OQ-1 already validated). Per-`TileMapLayer` shared `wobble_phase` (Arena OQ-1) will read as "alive" not "uncanny" at `wobble_intensity=0.6`.

## Approach

### What we built

- 1280×720 arena scene with 4 perimeter `StaticBody2D` walls (90px inset)
- A `Polygon2D` floor with a checker-texture pattern as a TileMapLayer-stand-in (same shader, same UV displacement → same visual test)
- 4 chalk rings at quadrant centers as `Polygon2D` (broken-circle outlines)
- 1 player `RigidBody2D` capsule (60×90px) with steering-force movement (Movement GDD F1)
- `apply_central_impulse` test trigger on SPACE for ragdoll-feel testing
- Up to 3 additional bot stickmen spawnable on N for perf testing
- Crayon Wobble Shader applied to: stickman sprites, floor, chalk rings (per shader GDD per-instance phase)
- All Movement tuning knobs exposed as `@export` for in-editor iteration
- FPS counter HUD overlay
- Programmatic scene assembly in `main.gd` (no fragile hand-authored .tscn)

### Shortcuts taken

- Procedurally-drawn placeholder sprites (no hand-drawn art assets)
- Polygon2D-with-checker-texture instead of real TileMapLayer (same wobble visual; TileMapLayer test deferred until tile atlas exists)
- No bot AI — bots are static knockback targets
- No weapons / Combat dispatch — ragdoll feel tested only via debug-trigger impulse on SPACE
- Skipped error handling (production Stickman.gd already has the NaN guard from Movement E6)

### Time

- ~30 minutes of design synthesis + ~30 minutes of code authoring (single session, autonomous mode)
- Total: ~1 hour of "prototyper" effort

## Result

**[FILL AFTER RUNNING — Open Godot 4.6, import `prototypes/movement-arena/project.godot`, press F5, play for 2-5 minutes, return here]**

### Editor (desktop) observations

- FPS sustained: `[FILL]` (e.g., "60+ stable" or "drops to 45 with 4 stickmen")
- WASD feel: `[FILL]` (e.g., "responsive, slight floatiness on release", "snappy / digital", "sluggish / ice-skating")
- SPACE ragdoll feel: `[FILL]` (e.g., "tumbles ~1s and settles", "spins forever", "barely moves")
- Wall collision: `[FILL]` (any clipping? plausible bounce?)
- Stickman-stickman collision (with 4 bots active): `[FILL]`
- TileMapLayer-stand-in floor wobble at intensity 0.6: `[FILL]` (alive / uncanny / too subtle)

### Web (browser) observations

- FPS in Chrome: `[FILL]`
- FPS in Firefox: `[FILL]`
- First-load time: `[FILL]`
- Any visual glitches / shader compile stutters: `[FILL]`

### Tuning adjustments made (if any)

| Knob | Default | Final | Reason for change |
|---|---|---|---|
| `MOVE_SPEED` | 400 | `[FILL]` | `[FILL]` |
| `STEERING_STRENGTH` | 700 | `[FILL]` | `[FILL]` |
| `INITIAL_LINEAR_DAMP` | 6.0 | `[FILL]` | `[FILL]` |
| `INITIAL_ANGULAR_DAMP` | 4.0 | `[FILL]` | `[FILL]` |
| `FLOOR_WOBBLE_INTENSITY` | 0.6 | `[FILL]` | `[FILL]` |

## Metrics

`[FILL AFTER RUNNING]`

- Editor frame time average: `[FILL ms]`
- Web frame time average: `[FILL ms]`
- Editor frame time worst case (during 4-stickman + impulse): `[FILL ms]`
- Web frame time worst case: `[FILL ms]`
- Reset count (R presses to recover from edge cases): `[FILL]`
- Visible NaN/INF events: `[FILL]` (target: 0)
- Wall-clipping events: `[FILL]` (target: 0)

## Recommendation: [PROCEED / PIVOT / KILL]

**[FILL AFTER RUNNING]** — recommendation depends on the observations above.

### Suggested decision tree

- **PROCEED** if: feel is ≥80% "Stick Fight-like" with at most minor tuning adjustments, FPS holds 55+ in browser with 4 stickmen, no NaN/clipping bugs, floor wobble reads as "alive"
- **PIVOT** if: feel is fundamentally wrong (e.g., steering-force model needs replacement with `move_and_slide`-style approach), OR Web FPS drops below 30 with 4 stickmen, OR shader produces visible artifacts at intensity 0.6
- **KILL** if: physics-based ragdoll movement is fundamentally incompatible with the Web target — would force a different game (Arena's wobble + 4 RigidBody2D unable to hold 60fps even with conservative settings)

## If Proceeding

`[FILL AFTER RUNNING]` — what changes are needed for production:

- Production Movement system implementation per Movement GDD Section C (with the validated tuning values from above)
- Production Arena scene with real TileMapLayer + tile atlas (per Arena GDD Rule 9 asset constraints — 4px transparent border, 2px inter-tile padding)
- Hand-drawn stickman art per Art Bible 3.1 (replacing the procedural placeholder sprites)
- Architecture decisions (ADRs) needed:
  - Stickman scene structure (RigidBody2D + Sprite2D child + hitbox children — confirmed by prototype to work)
  - Shader material per-instance ownership pattern (`WobbleSprite.apply_to` helper — already validated)
  - Steering-force vs alternative input-to-motion mapping (PROCEED locks steering-force)
  - Collision layer assignments (Movement Rule 9 — 1=WORLD, 2=STICKMAN, 3=HAZARD, 4=PICKUP, 5=WEAPON_HITBOX per Combat extension)

Estimated production effort: 1 sprint (1-2 weeks) for core Movement + Arena minimal integration. Combat + Weapons integration follows separately.

## If Pivoting

`[FILL IF PIVOTING]`

Possible pivot directions:

- **Use `CharacterBody2D` instead of `RigidBody2D`** for stickmen — less authentic ragdoll but more controllable feel. Loss: knockback compounds and ragdoll comedy. Gain: easier tuning.
- **Drop steering-force, use direct velocity assignment**: `linear_velocity = input * MOVE_SPEED`. Loss: knockback fights input every frame, requires manual blending. Gain: snappier feel.
- **Lower the 4-stickman target** — if Web can only hold 60fps with 2 stickmen, scope MVP to 1v1 instead of 1v3.
- **Increase the wobble shader cost cap** — if shader is the bottleneck (not physics), reduce shader complexity (remove the `cos` term, simplify to single-axis displacement).

## If Killing

`[FILL IF KILLING]`

If Web cannot hold 60 fps with 4 RigidBody2D + the wobble shader at all: the entire game concept is on a Web target may need re-platforming (Steam-only? Native desktop only?). This is a Pillar-level decision — escalate to creative-director.

## Lessons Learned

`[FILL AFTER RUNNING]`

Discoveries that affect other systems / future work — examples:

- If steering-force tuning needs to be ≠ Movement GDD defaults: update `Tuning Knobs` section of Movement GDD with playtest-validated values, mark as "POST-PLAYTEST FINAL".
- If wobble at floor intensity 0.6 looks too subtle: revise `arena_floor_wobble_intensity` constant in registry.
- If Web FPS is tight even with 1 stickman: flag a `performance-analyst` consultation before adding Combat / Weapons systems.
- If wall-collision feels too bouncy: revise `physics_material.bounce` in Movement Rule 5 from 0.2 to lower.
- If the Polygon2D-floor stand-in produces visibly different wobble than a real TileMapLayer would: re-prototype with a real TileMap once tile atlas is authored.
