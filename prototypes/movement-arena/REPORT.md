# Prototype Report: Movement + Arena

> **Status**: Authored 2026-05-10. Run + observation completed 2026-05-17. Verdict: **PROCEED**.
> **Addendum 2026-07-05**: ADR-0001 no-clamp validation run COMPLETED — **ADR-0001 CONFIRMED** (see bottom). OQ-10 NOT reproduced.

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

Run executed 2026-05-17 in Godot 4.6.2.stable editor + Chrome HTML5 export. Recommendation: **PROCEED** (details below).

### Editor (desktop) observations

- FPS sustained: **120 stable** (V-Sync capped to 120 Hz monitor refresh, 8.33 ms/frame). Never observed drop, including during 4-stickman + SPACE impulse stress. The 30-60 fps oscillation reported in the prior handoff (2026-05-16) on the same RTX 4050 was NOT reproduced — possibly an intermittent editor-only artifact or environmental factor in the earlier session.
- WASD feel: **responsive**, natural slide-to-stop. No floatiness or ice-skating reported. User assessment: "all OK".
- SPACE ragdoll feel: **launch + tumble + settle** as intended. Visible impulse response.
- Wall collision: **clean** — no clipping, no NaN explosions, plausible bounce.
- Stickman-stickman collision (with 4 bots active): **clean** — plausible push, no overlap.
- TileMapLayer-stand-in floor wobble at intensity 0.6: **alive** (visible-but-subtle). Reads correctly against the cream notebook background.

### Web (browser) observations

- FPS in Chrome: **120 stable** (1 stickman AND 4 stickmen — capped by V-Sync). No drop observed.
- FPS in Firefox: **not tested** (deferred — Chrome pass deemed representative for Step 1 validation; recommend a Firefox regression test before declaring production-ready).
- First-load time: **not measured** (no observable delay reported; user did not flag any first-load issue).
- Any visual glitches / shader compile stutters: **none reported**.

### Tuning adjustments made (if any)

| Knob | Default (GDD) | Final (prototype) | Reason for change |
|---|---|---|---|
| `MOVE_SPEED` | 400 | 400 | no change |
| `STEERING_STRENGTH` | 700 (GDD F1) | **10** (lerp model) | GDD value with `apply_central_force` semantics produces ~4666 px/s velocity change per frame at 60 Hz — body shoots off-screen in ~2 frames. Prototype code (`stickman.gd`) uses `linear_velocity.lerp(desired_velocity, alpha)` with `alpha = min(STEERING_STRENGTH * delta, 1.0)`. Movement GDD F1 **must be revised**. |
| `INITIAL_LINEAR_DAMP` | 6.0 | 6.0 | no change |
| `INITIAL_ANGULAR_DAMP` | 4.0 | 4.0 | no change |
| `FLOOR_WOBBLE_INTENSITY` | 0.6 | 0.6 | no change — reads "alive" at this value |

## Metrics

Captured 2026-05-17. V-Sync ENABLED throughout — frame time floor = monitor refresh period.

- Editor frame time average: **8.33 ms** (120 fps, V-Sync cap)
- Web frame time average: **8.33 ms** (Chrome, 120 fps, V-Sync cap)
- Editor frame time worst case (during 4-stickman + SPACE impulse): **8.33 ms** (no observed drop — never broke the cap)
- Web frame time worst case (Chrome, 4 stickmen): **8.33 ms** (no observed drop)
- Reset count (R presses): not tracked
- Visible NaN/INF events: **0** ✓
- Wall-clipping events: **0** ✓

> **Caveat**: V-Sync is enabled, so headroom above 120 fps is invisible. Uncapped FPS would be a more rigorous stress test before adding Combat / Weapons / Bot AI systems. Recommend disabling V-Sync and re-running with 4 stickmen + SPACE during a follow-up perf sweep.

## Recommendation: **PROCEED**

All four PROCEED criteria from the decision tree are met:

1. **Feel ≥80% Stick Fight-like with at most minor tuning**: ✓ — user reported all six interaction tests (WASD, SPACE, R, N, walls, inter-stickman) as "all OK" with zero tuning iteration needed during the run.
2. **FPS holds 55+ in browser with 4 stickmen**: ✓ (with caveat) — 120 fps V-Sync-capped sustained in Chrome with 4 stickmen. Headroom above the cap is not measured; see Metrics caveat.
3. **No NaN/clipping bugs**: ✓ — 0 NaN events, 0 clipping events observed.
4. **Floor wobble reads as "alive"**: ✓ — intensity 0.6 confirmed visually correct (subtle but visible).

**Residual risks** (do not block PROCEED but must be tracked):

- Movement GDD F1 formula is broken (see Tuning table). Production implementation MUST use the lerp pattern, not `apply_central_force` with `STEERING_STRENGTH=700`. Movement GDD must be revised in `/design-review`.
- Firefox not tested this session — accept as known unknown; schedule Firefox regression test before Polish phase.
- Uncapped FPS performance ceiling unknown (V-Sync was on). Schedule a follow-up perf sweep with V-Sync disabled + 4 stickmen + SPACE + Combat-equivalent load to find the real frame-time budget.

### Suggested decision tree

- **PROCEED** if: feel is ≥80% "Stick Fight-like" with at most minor tuning adjustments, FPS holds 55+ in browser with 4 stickmen, no NaN/clipping bugs, floor wobble reads as "alive"
- **PIVOT** if: feel is fundamentally wrong (e.g., steering-force model needs replacement with `move_and_slide`-style approach), OR Web FPS drops below 30 with 4 stickmen, OR shader produces visible artifacts at intensity 0.6
- **KILL** if: physics-based ragdoll movement is fundamentally incompatible with the Web target — would force a different game (Arena's wobble + 4 RigidBody2D unable to hold 60fps even with conservative settings)

## If Proceeding

Required follow-up actions before production code begins:

**Design corrections (blocking — must happen in `/design-review` of Movement GDD)**:

- Movement GDD **Section D Formula 1 MUST be revised**. Replace the `apply_central_force` model with the lerp pattern:
  ```gdscript
  var desired_velocity := input_vector * MOVE_SPEED
  var alpha := minf(STEERING_STRENGTH * delta, 1.0)
  linear_velocity = linear_velocity.lerp(desired_velocity, alpha)
  ```
  Rebase `STEERING_STRENGTH` semantics from "force multiplier" to "lerp alpha rate per second". Validated default range: **8-15** (prototype used 10).
- Movement GDD **Rule 1 (Body Model) MUST add** explicit `gravity_scale = 0.0` on RigidBody2D. Top-down 2D requires it; Godot 4 default is 1.0 which causes the body to fall off-screen.
- Movement GDD (or Stickman Spawning GDD when authored) **MUST document the reset/teleport pattern**: `freeze = true → global_position = X → linear_velocity = Vector2.ZERO → call_deferred(&"_unfreeze")`. Direct `global_position` assignment on an active RigidBody2D conflicts with the physics step.

**Cross-GDD consistency**:

- Weapons GDD narrative references to `STEERING_STRENGTH = 700` are now narratively stale but not formula inputs. No immediate action required, but flag in `/consistency-check`.

**Production scope (after Movement GDD revised)**:

- Production Movement system implementation per Movement GDD Section C (with revised F1)
- Production Arena scene with real TileMapLayer + tile atlas (per Arena GDD Rule 9 asset constraints — 4 px transparent border, 2 px inter-tile padding)
- Hand-drawn stickman art per Art Bible 3.1 (replacing the procedural Polygon2D placeholder)

**Architecture decisions (ADRs) needed**:

- Stickman scene structure (RigidBody2D + Polygon2D visual child + future hitbox children — confirmed working by prototype)
- Shader material per-instance ownership pattern (`WobbleSprite.apply_to` helper — already validated)
- **Lerp-based input-to-motion mapping** (PROCEED locks this approach, not steering-force)
- Collision layer assignments (Movement Rule 9 — 1=WORLD, 2=STICKMAN, 3=HAZARD, 4=PICKUP, 5=WEAPON_HITBOX per Combat extension)

**Follow-up validation**:

- 30-minute Firefox regression test before Polish phase
- Uncapped-FPS perf sweep with V-Sync disabled to measure real frame-time budget

Estimated production effort: 1 sprint (1-2 weeks) for core Movement + Arena minimal integration after Movement GDD F1 revision. Combat + Weapons integration follows separately.

## If Pivoting

**N/A** — PROCEED recommended. Pivot directions retained below for future reference if a regression invalidates the PROCEED.

- Use `CharacterBody2D` instead of `RigidBody2D` for stickmen — less authentic ragdoll, more controllable.
- Drop steering-force, use direct velocity assignment: `linear_velocity = input * MOVE_SPEED`.
- Lower the 4-stickman target — scope MVP to 1v1 if Web FPS regresses with Combat load.
- Reduce wobble shader complexity (remove `cos` term, single-axis displacement) if shader becomes a bottleneck.

## If Killing

**N/A** — PROCEED recommended. Kill criteria (re-platform off Web) would only apply if 4×RigidBody2D + wobble shader cannot hold 60 fps in Web — not observed this session.

## Lessons Learned

Discoveries from the 2026-05-17 validation run that affect other systems / future work:

1. **Movement GDD F1 bug CONFIRMED**. `STEERING_STRENGTH = 700` with `apply_central_force(steering)` overshoots massively at 60 Hz. Working alternative (used in `stickman.gd`): `linear_velocity.lerp(desired, alpha)` with `alpha = min(STEERING_STRENGTH * delta, 1.0)` and `STEERING_STRENGTH = 10`. Movement GDD Section D Formula 1 + Tuning Knobs section both need rewrite. Flag for `/design-review` as a blocking finding.

2. **Movement GDD Rule 1 missing `gravity_scale = 0.0`**. Without explicit override, the stickman falls 980 px/s². Add to Rule 1 (Body Model).

3. **Reset/teleport pattern** (`freeze=true → set position → call_deferred unfreeze`) is non-obvious and was discovered during prototyping. Document in Movement GDD or Stickman Spawning GDD when authored.

4. **RTX 4050 + Compatibility renderer + 4 RigidBody2D + 6 wobble-shader instances = 120 fps stable** (V-Sync capped). The 30-60 fps oscillation flagged in the 2026-05-16 handoff was not reproduced — likely an intermittent or environmental factor in the prior run. Recommend revisiting if regressions occur after Combat / Weapons load is added.

5. **Web Export Templates for Godot 4.6.2 require manual install on this network**. The in-engine mirror fetch returned "Non ci sono mirror disponibili" (possibly firewall, DNS, or upstream issue). Workaround: download `Godot_v4.6.2-stable_export_templates.tpz` from the GitHub release manually and use "Installa da file". Document for future prototyper agents and `/prototype` skill.

6. **Web export defaults to project root if path is not explicitly set to a subdirectory**. The first export produced `prototypes/movement-arena/Movement+Arena Prototype.{html,wasm,pck,js,...}` rather than a `build_html5/` subdirectory, polluting the prototype source. Recommend: `/prototype` skill should default the export path to `build_html5/index.html` and bake this into the prototype scaffolding template.

7. **Polygon2D-based stand-in geometry** (floor, chalk rings, wall visuals, stickman body) all render correctly through the Crayon Wobble Shader in both Compatibility renderer and Chrome Web export. Visual identity holds. Real TileMapLayer + hand-drawn art tests deferred to production phase as planned.

8. **V-Sync was enabled throughout this run** — true headroom above 120 fps is not measured. Recommended: a separate uncapped-FPS perf sweep (V-Sync = "Disabled" in Project Settings) before Combat / Weapons integration, to find the true frame-time budget for adding load.

9. **Firefox not tested**. Chrome pass deemed representative for Step 1 (PROCEED gate). Schedule Firefox regression before Polish phase, since Firefox historically diverges from Chrome on shader compile timing and Wasm performance.

10. **The `wobble_sprite.gd` helper** (`WobbleSprite.apply_to(node, intensity, phase_seed)`) successfully encapsulates the per-instance shader material ownership pattern. Promote to production as the canonical pattern in the upcoming Shader Material ADR.

---

## Addendum — 2026-07-05: ADR-0001 no-clamp validation (PENDING RUN)

**Why**: the 2026-05-17 PROCEED run validated the velocity-lerp model **with the
hard speed cap still active** (`stickman.gd` clamped to `V_MAX=400` after the lerp)
and with a single test impulse magnitude (SPACE, 1500). The Movement GDD revision +
ADR-0001 (2026-07-05) removed the cap — a configuration never observed. This
addendum closes that gap before `combat-vertical-slice` builds on it.

**Harness changes** (this is a validation addendum to the same hypothesis, not a
feature extension — per prototype rules the findings feed the GDD/ADR):

- `stickman.gd`: hard cap removed (per ADR-0001); knockback displacement
  measurement added (prints measured vs predicted `J/(K+damp)` on settle).
- `main.gd`: keys **1/2/3** → fixed impulses 800/1200/2400 px/s toward arena
  center; OQ-10 minimal repro (frozen RigidBody2D + child Polygon2D at 150,150).
- Protocol: `HOW_TO_RUN.md` → "ADDENDUM 2026-07-05".

**Results** (run 2026-07-05, Godot 4.6.2.stable editor, RTX 4050 Laptop, NVIDIA 596.08, Compatibility):

| Check | Expected | Observed |
|---|---|---|
| Differentiation 800/1200/2400 visibly different | nudge → shove → launch | ✅ user-confirmed distinct; scaling perfectly linear (39 × 1.5 ≈ 59, 39 × 3 ≈ 119) |
| Measured displacement J=800 | ~50 px (±30%) | **39 px** (settle 18f / 0.30s) |
| Measured displacement J=1200 | ~75 px (±30%) | **59 px** (settle 20f / 0.33s) |
| Measured displacement J=2400 | ~150 px (±30%) | **119 px** (repeat: 113 px; settle 22f / 0.37s) |
| Chained key-3 hammering | bounded, settles, no runaway/NaN | ✅ bounded, settles on its own, stays in arena |
| WASD/stop/wall feel vs 2026-05-17 baseline | unchanged "all OK" | ✅ unchanged |
| OQ-10: purple square (child of RigidBody2D) visible? | reproduces = MISSING | **VISIBLE → NOT reproduced** (child of RigidBody2D renders fine on same GPU/renderer, driver 596.08) |

**Verdict**: **CONFIRM ADR-0001.** Linear differentiation restored (the F4 clamp's
Pillar 2 damage is gone), no runaway under chained impulses, feel baseline intact.

**Measured correction to the F3 rule of thumb**: all three measurements land at a
consistent **0.79× of the continuous prediction** J/(K+damp). This is the expected
discretization factor (per-frame retention 0.75 at 60Hz), not noise — the identical
ratio across magnitudes *confirms* the decay model. Practical tuning formula for
Combat: **live shove ≈ J/20 px** (J=800→~40, 1200→~60, 2400→~120). F3, ADR-0001 and
the registry updated with the measured factor. Corpse path (predicted ≈ J/6) NOT
measured — no DEAD state in this prototype; validate in `combat-vertical-slice`.

**FPS observation (secondary)**: long stretches locked at exactly 60 fps
(16.66 ms = half of the 120Hz V-Sync cap) alternating with 120 fps stretches.
Same family as the 2026-05-16 "RTX 4050 oscillation" note — V-Sync halving or
laptop power management. **Meets the 60 fps target throughout**; characterize in
the planned uncapped (V-Sync off) perf sweep before Combat load.

**Note**: this run does NOT answer OQ-9 (is the envelope dramatic *enough* for
Pillar 2) — that needs weapons context and stays with `combat-vertical-slice`.
This run answered "does the mechanism behave as ADR-0001 predicts": yes.
