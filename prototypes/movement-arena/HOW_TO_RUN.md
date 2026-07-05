# How to Run the Movement+Arena Prototype

> **PROTOTYPE — NOT FOR PRODUCTION**
>
> This prototype answers questions from Movement and Arena GDDs:
>
> - **Movement OQ-1**: do `MOVE_SPEED=400`, `STEERING_STRENGTH=700`, `linear_damp=6.0`, `angular_damp=4.0` produce "Stick Fight feel"?
> - **Movement OQ-3**: 4 RigidBody2D + collision + Area2D in browser at 60 fps?
> - **Arena OQ-1**: per-`TileMapLayer` shared `wobble_phase` — acceptable or uncanny?

## Prerequisites

- **Godot 4.6** installed (https://godotengine.org/download)
- For HTML5 export: Web Export Templates installed (Editor → Manage Export Templates)

## Run in editor (desktop — feel + tuning iteration)

1. Launch Godot 4.6
2. **Import Project** → select `prototypes/movement-arena/project.godot`
3. Press **F5** (or click ▶) to run `main.tscn`
4. You should see:
   - 1280×720 viewport with notebook-cream background
   - 4 dark walls at the perimeter
   - Subtle wobbly checker pattern on the floor (TileMapLayer-stand-in)
   - 4 chalk rings at the quadrant centers (faint dark circles, also wobbling)
   - 1 pink stickman sprite (the player) in the center of the arena
   - FPS counter top-left, controls reminder bottom-left

## Controls

| Input | Effect |
|-------|--------|
| **WASD** | Move the stickman (velocity-lerp model, Movement F1 rev. ADR-0001) |
| **R** | Reset all stickmen to spawn positions, zero velocity |
| **SPACE** | Apply a random 1500 px/s impulse to the player (test ragdoll feel) |
| **1 / 2 / 3** | Fixed knockback toward arena center: 800 / 1200 / 2400 px/s (ADR-0001 validation — **release WASD first**, input pollutes the measurement) |
| **N** | Spawn an extra bot stickman (up to 3 — perf test for 4-stickman scene) |

## What to observe

### OQ-1 — "Stick Fight feel"

Subjective check. After playing for ~2 minutes:

- Does WASD movement feel **responsive but not snappy**? (the steering-force should reach `MOVE_SPEED` in ~6-10 frames)
- Does releasing keys produce a **natural slide-to-stop** over ~1.5 s?
- Does pressing SPACE produce a **visible launch + tumble**? Does the stickman come to rest in ~1.5-2 s after the impulse?
- Are walls and other stickmen **colliding plausibly** (no clipping, no NaN explosions)?

If feel is OFF, adjust the **@export Movement (velocity-lerp)** values on the Player node in the editor inspector and re-run:

| Knob | Default | Try if "too sluggish" | Try if "too snappy" |
|---|---|---|---|
| `MOVE_SPEED` | 400 | 500 | 300 |
| `STEERING_STRENGTH` | 10 (lerp rate 1/s) | 15 | 8 |
| `INITIAL_LINEAR_DAMP` | 6.0 | 4.0 | 8.0 |
| `INITIAL_ANGULAR_DAMP` | 4.0 | 2.5 | 6.0 |

Document the values that feel right for the "PROCEED" recommendation.

## ADDENDUM 2026-07-05 — ADR-0001 no-clamp validation (PENDING RUN)

The hard speed cap was removed from `stickman.gd` per ADR-0001 (Movement GDD F4
removal). The original 2026-05-17 run validated the lerp **with the cap still
active** and a single impulse magnitude — this addendum run validates the no-clamp
configuration. ~10 minutes, editor only (Web re-export not needed).

**Protocol** (release WASD before each measurement; watch the Output console):

1. **Differentiation (the F4 decision)**: from arena center-ish, press **1**, wait
   for settle, **R**, press **2**, wait, **R**, press **3**. The three launches must
   read *visibly different* (small nudge → solid shove → dramatic launch).
2. **Measurement vs prediction**: each impulse prints
   `[KB-TEST] J=… measured=… predicted=…`. Measured should be within ~±30% of
   predicted (50 / 75 / 150 px). This validates the F3 designer formula Combat
   will tune against.
3. **No runaway (chained knockbacks)**: hammer **3** rapidly 5–10 times. Velocity
   must stay bounded (launch, not teleport off-screen) and settle normally after.
4. **Feel regression**: 2 minutes of WASD + SPACE — stop/slide/wall feel must match
   the 2026-05-17 "all OK" baseline.
5. **OQ-10 child-rendering repro**: look at the top-left of the arena (150,150).
   **Purple square visible** = child-of-RigidBody2D renders → issue NOT reproduced
   (was it a driver/config fluke?). **Missing** = reproduced → production stickman
   scene must use the sibling-sync pattern. Console prints a reminder.

Record results in `REPORT.md` → "Addendum — 2026-07-05" section.

### OQ-3 — Web 60 fps with 4 stickmen

1. In editor, press **N** three times to spawn 3 bots (4 stickmen total).
2. The bots stay still (no input — `is_bot=true` and no AI).
3. Check the FPS counter top-left: should sustain 60 fps in editor.
4. **The real test is Web export** — see below.

### OQ-1b — Web export (the actual platform test)

1. Project → Export → Add → HTML5 (or "Web")
2. Configure export path: `prototypes/movement-arena/build_html5/index.html`
3. Click **Export Project**
4. Serve via local HTTP: `python -m http.server 8000` from inside `build_html5/`
5. Open `http://localhost:8000/index.html` in **Chrome** AND **Firefox**
6. With 4 stickmen + arena: should sustain 60 fps. Worst-case acceptable: occasional drops to 50+ on integrated GPU.

### OQ-Arena-1 — TileMapLayer single-phase wobble

The prototype uses a Polygon2D with checker texture as a TileMapLayer-stand-in. The wobble shader applies identically. Observe:

- Does the floor wobble at `intensity=0.6` look **subtle and "alive"**? (✅)
- Does it look **uncanny / strobing**? (❌)
- Does it look **too subtle to notice**? (❌)

Try changing the prototype's `FLOOR_WOBBLE_INTENSITY` constant in `main.gd` (line ~21) to 0.5 or 0.7 to compare.

## What to report

After running, open `REPORT.md` and fill in the `[FILL AFTER RUNNING]` sections.
Record:

- Final tuning values (if you adjusted any from defaults)
- FPS observations (editor + Web)
- Subjective feel notes (what felt right, what didn't)
- Any visible bugs (clipping, NaN, glitches)
- Recommendation: PROCEED / PIVOT / KILL

## Limitations

- **No combat** — weapon dispatch is not implemented. Use SPACE to test ragdoll-on-impulse only.
- **No bots AI** — bots stay still. Useful for perf testing collision but not for fight feel.
- **No Audio** — ignore audio integration; that's a separate concern.
- **Polygon2D floor** instead of real TileMapLayer — same shader, same UV displacement; the visual wobble is representative. Real TileMapLayer test will happen when arena tile assets exist.
- **Placeholder sprites** — procedurally drawn at runtime. Production will use hand-drawn assets per Art Bible 3.1.

## Cleanup

This prototype is **disposable**. When the production Movement + Arena systems are implemented, this directory can be deleted. Findings go into the GDDs / ADRs, NOT into refactored code.
