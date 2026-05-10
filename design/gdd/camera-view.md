# Camera / View

> **Status**: In Design
> **Author**: Francesco Guidieri + game-designer (orchestrator)
> **Last Updated**: 2026-05-09
> **Implements Pillar**: Vittoria Che Si Sente (Pillar 4) + Caos Leggibile (Pillar 1)
> **System Layer**: Foundation
> **Priority Tier**: MVP

## Overview

The **Camera / View** system is the static, fixed-zoom 2D camera that frames every Stickbrawl Arena round, plus the controllers for **screen shake** (peripheral feedback on combat hits) and **kill-shot freeze** (`Engine.time_scale` slow-motion at the moment a round is won). The camera is intentionally non-tracking — every arena is designed to fit entirely within the viewport, so all 4 stickmen are always visible. The system's responsibilities are: (1) provide the static `Camera2D` setup, (2) expose a screen-shake helper that any system can trigger with magnitude/duration, and (3) own the time-scale freeze sequence triggered by the Round State Machine on round-won events.

## Player Fantasy

### Player Engagement: Indirect (with one direct moment)

The player never controls the camera. They can't pan, can't zoom, can't follow anyone. But in two specific moments, the camera makes its presence felt:

1. **On weapon impact** — a tiny shake gives every successful hit physical weight
2. **On kill-shot** — the entire game freezes into slow-motion for ~0.4 seconds, framing the moment of victory like a cinematic sting

### Anchor Fantasy

> **"The world holds its breath when you win."**

The kill-shot freeze is the camera's signature moment. When the final stickman falls, time itself slows down — physics drags, audio pitches down, the about-to-be-celebrated stickman is suspended mid-pose. The 400 milliseconds of slow-mo is the longest "pause" in the entire game, and it earns its weight by being reserved for that one moment.

### Pillar Anchor

- **Pillar 4 (Vittoria Che Si Sente) — primary**: the kill-shot freeze IS the visual mechanism that makes "the win must be a physical event" possible. Without it, victory is just a UI toast.
- **Pillar 1 (Caos Leggibile) — supporting**: the static camera and subtle hit-shake serve readability — players always see the whole arena and never lose orientation, but every hit registers in their peripheral vision.

### Design Test

> **"If we removed the kill-shot freeze, would the win still feel like a win?"**

If yes, we're under-using the freeze (or the freeze isn't doing its job — investigate). If no, we know the freeze is carrying the weight it should. The test should always answer "no — without the freeze, the win is a textbox."

## Detailed Design

### Core Rules

**Rule 1 — Static Camera2D**
- A single `Camera2D` node placed at the arena center is the active camera for the entire round.
- The camera does NOT follow any node. Position is fixed at the arena center; rotation is `0`.
- Zoom is fixed at the per-arena zoom level (set in the arena scene; see Tuning Knobs). Default zoom: `1.0` (1:1 pixels for arenas designed at viewport resolution).
- Each arena scene owns its own `Camera2D` instance — there is NOT a global singleton camera.

**Rule 2 — Screen Shake API**
- The Camera/View system exposes a static helper:
  ```
  CameraShake.shake(camera: Camera2D, magnitude_px: float, duration_s: float)
  ```
- Calling `shake(...)` adds an offset to the camera's `offset` property each frame, sampled from a 2D random unit vector × magnitude × decay envelope.
- The decay envelope is linear from `magnitude_px` at t=0 to `0` at t=`duration_s`.
- Multiple shake calls within one shake's duration **stack** (their displacement vectors add) — see Edge Cases for behavior.
- After the shake completes, `camera.offset` returns to `Vector2.ZERO`.

**Rule 3 — Kill-Shot Freeze (Slow-Motion)**
- On kill-shot trigger (signaled by Round State Machine), `Engine.time_scale` is set to `0.05` (5% speed).
- After **0.4 seconds of real time** (i.e., 0.4s wall-clock, NOT scaled time), `Engine.time_scale` is restored to `1.0`.
- During the freeze window, all physics, animations, and tweens slow proportionally (Godot built-in behavior of `time_scale`).
- **Audio behavior**: AudioStreamPlayer playback also slows (audio pitches down). This is intentional — the cinematic sting effect.
- The freeze also triggers a **stronger camera shake** (magnitude 8-12 px, duration 0.3s scaled) layered on top.

**Rule 4 — Freeze Sequence Owner**
- The Round State Machine OWNS the trigger of the freeze sequence — it knows when a round is won.
- The Camera/View system EXECUTES the freeze sequence — it manipulates `Engine.time_scale` and triggers the shake.
- This separation of concerns matters: the Camera does not detect "a round was won," it just provides the helper.

**Rule 5 — Web/Browser Behavior**
- `Engine.time_scale` works identically on Web/HTML5 export (verified in Godot 4.6 documentation).
- Audio pitch-down on slow-mo is browser-Web-Audio-API compatible.

### States and Transitions

The Camera/View system has **3 states**:

| State | Description | Entry trigger | Exit trigger |
|---|---|---|---|
| **Idle** | Camera at fixed position, no shake, time_scale=1.0 | Round start | Shake call OR freeze trigger |
| **Shaking** | Camera offset perturbed each frame, decay envelope active | `CameraShake.shake(...)` called | Decay envelope reaches 0 |
| **Freezing** | `Engine.time_scale = 0.05`, layered strong shake | Round State Machine signals kill-shot | 0.4s real-time elapsed |

States are **non-exclusive** — Shaking can occur during Idle (small hits) or layered onto Freezing (kill-shot stronger shake).

### Interactions with Other Systems

| Dependent System | Interface | Direction |
|---|---|---|
| **Combat / Hit Detection** | On weapon hit, calls `CameraShake.shake(camera, 3.0, 0.15)` (subtle 3px, 0.15s) | Push (Combat triggers) |
| **Round State Machine** | On kill-shot frame, calls `CameraView.kill_shot_freeze(camera)` which slows time + adds layered strong shake | Push (Round SM triggers) |
| **Pre/Post-Round Screens** | Reads camera state to know when freeze is complete (so victory animation can start AFTER time returns to 1.0) | Pull (poll a `is_freezing` flag or use a signal) |
| **Movement (Ragdoll Physics)** | No interaction — physics happens within the camera's frame, not affected by camera position | None |
| **Arena / Map Loader** | Each arena scene contains its own Camera2D positioned at the arena center | Composition |
| **HUD / UI** | The HUD lives on a `CanvasLayer` ABOVE the camera; HUD ignores camera offset (intentional — UI is stable per Art Bible 3.4) | None (decoupled) |

The system exposes **2 public methods** + **1 signal**:

```
CameraShake.shake(camera: Camera2D, magnitude_px: float, duration_s: float) -> void
CameraView.kill_shot_freeze(camera: Camera2D) -> void
signal freeze_completed  # emitted when time_scale returns to 1.0
```

## Formulas

### Formula 1 — Screen Shake Offset (per frame)

The `screen_shake_offset` formula is defined as:

```
remaining_t = max(0, duration_s - elapsed_s)
decay       = remaining_t / duration_s
random_dir  = Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized()
offset      = random_dir * magnitude_px * decay
camera.offset = sum_of_active_shakes_offsets
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Magnitude | `magnitude_px` | float (param) | 1.0 – 15.0 | Initial shake amplitude in pixels |
| Duration | `duration_s` | float (param) | 0.05 – 0.5 | Shake lifetime in scaled-time seconds |
| Elapsed | `elapsed_s` | float (state) | 0 – `duration_s` | Time since shake started |
| Decay factor | `decay` | float (derived) | 0.0 – 1.0 | Linear decay from 1.0 (start) to 0.0 (end) |
| Random direction | `random_dir` | Vector2 (per frame) | unit vector | Re-rolled each frame for natural shake |

**Output Range**: per-shake offset bounded by `[-magnitude_px, +magnitude_px]` on each axis. With multiple stacked shakes, the total `camera.offset` can exceed individual magnitudes (sum of vectors).

**Worked example**: A combat hit triggers `shake(camera, 3.0, 0.15)`. At t=0.075s (50% through):
- decay = (0.15 − 0.075) / 0.15 = 0.5
- random_dir = e.g., (0.6, -0.8) (re-rolled each frame)
- offset = (0.6, -0.8) × 3.0 × 0.5 = (0.9, -1.2) px

→ Camera offset for that frame is (0.9, -1.2) px. Next frame, random_dir re-rolls but decay is now ~0.42.

### Formula 2 — Kill-Shot Time-Scale Curve

The `kill_shot_time_scale` is a constant during the freeze window:

```
Engine.time_scale = 0.05  for t ∈ [0, 0.4s] (real time)
Engine.time_scale = 1.0   for t > 0.4s
```

**No interpolation**: snap from 1.0 → 0.05 at trigger, snap back from 0.05 → 1.0 at end. Smoothing the transition was tested mentally and rejected — the cinematic sting wants the sudden snap.

**Real-time vs scaled-time note**: The 0.4s duration MUST be measured in real time (wall clock), NOT scaled time. Otherwise at `time_scale = 0.05`, scaled-0.4s = real-8s of slow-motion, which is unbearable. Use a `Timer` with `process_callback = TIMER_PROCESS_IDLE` (which uses real time) OR a manual real-time tracker.

### Formula 3 — Stacked Shake Sum

When multiple shake calls are active simultaneously:

```
camera.offset(t) = sum_for_each_active_shake( random_dir_i * magnitude_i * decay_i )
```

Limits: no clamp on total sum. In the worst case (4 simultaneous hits + kill-shot), maximum stacked offset could reach ~25-30 px. This is acceptable as a brief peak — the decay envelopes ensure it returns to zero quickly.

## Edge Cases

### Multiple simultaneous shakes
- **If 3+ shake calls fire within one frame (e.g., 3 weapons hit simultaneously)**: their offsets stack additively per Formula 3. Maximum visual displacement may briefly reach ~10-15px even from "subtle" shakes. Resolution: this is acceptable — chaotic combat *should* feel more shaky than a single hit. No clamping needed.

### Shake during kill-shot freeze
- **If a small combat-hit shake is active when the kill-shot freeze begins**: both stack. The pre-existing 3px shake decays normally during slow-motion (it uses scaled time so decay is much slower). The 8-12px kill-shot shake adds on top. Resolution: this layering is intentional — the kill moment SHOULD have residual energy from the impacts that led to it.

### `Engine.time_scale` affects pre-existing Tweens
- **If a Tween is mid-flight when the kill-shot freeze starts**: the Tween slows to 5% as well. Tweens use scaled time by default in Godot. Resolution: intentional — animations slow with everything else, reinforcing the cinematic moment.
- **Exception**: any Tween marked with `set_process_mode(TWEEN_PROCESS_IDLE_PHYSICS_INDEPENDENT)` (real-time) ignores `time_scale`. Use this for the freeze-duration timer itself.

### Multiple kill-shot triggers (race condition)
- **If two stickmen die in the same frame**: the Round State Machine's win-detection logic is responsible for selecting one winner; the Camera/View system is not involved in arbitration. Resolution: Camera receives at most one `kill_shot_freeze()` call per round, by contract.

### Window resize during freeze
- **If the player resizes the browser window during the kill-shot freeze**: Godot reflows the viewport but `Engine.time_scale` and the freeze timer continue. Resolution: not a real concern (player won't resize at that 400ms moment), but document.

### Pause during freeze
- **If the player presses Esc to pause during the kill-shot freeze**: `get_tree().paused = true` halts the freeze timer (which uses idle process). When unpaused, the freeze continues from where it was. Resolution: this is correct behavior — the pause overrides cinematic effects.

### Camera offset persists if shake interrupted
- **If a shake is forcibly cancelled (e.g., scene transition before completion)**: `camera.offset` may be non-zero at scene end. Resolution: every scene's `_exit_tree()` MUST reset `camera.offset = Vector2.ZERO`, OR the new scene's camera uses its own fresh `Camera2D` (preferred — composition).

### Web audio API and time_scale
- **On HTML5/Web export, does AudioStreamPlayer pitch correctly with `time_scale`?**: per Godot 4.6 docs, yes — Web Audio API supports playback rate scaling. Verify in prototype if uncertain. Documented as Open Question OQ-1.

### Player at extreme corner with stacked shake
- **If a stickman near the arena boundary is shaken hard enough that the camera offset visually pushes scenery off-screen**: at max stacked shake (~25px) with default zoom, this is barely noticeable. With higher-magnitude shakes added in V1, may need clamping. Resolution: not an MVP concern; flag for V1.

## Dependencies

### Upstream (this system depends on)

**None.** Foundation-layer system.

### Downstream (systems that depend on this one)

| Dependent | Hard / Soft | Interface |
|---|---|---|
| **Combat / Hit Detection** | Hard | Calls `CameraShake.shake(camera, 3.0, 0.15)` on every weapon hit |
| **Round State Machine** | Hard | Calls `CameraView.kill_shot_freeze(camera)` on round-won frame; listens to `freeze_completed` signal |
| **Pre/Post-Round Screens** | Hard | Listens to `freeze_completed` to start victory animation AFTER time returns to 1.0 |
| **Arena / Map Loader** | Hard (composition) | Each arena scene contains its own `Camera2D` instance, positioned at arena center |
| **Movement (Ragdoll)** | None | Movement happens in world space, unaffected by camera position |
| **HUD / UI** | None | UI lives on `CanvasLayer`, ignores camera offset (Art Bible 3.4 stable-UI) |

### Shared Resources

- **`CameraShake.shake(camera, magnitude_px, duration_s)`** — static helper for screen shake
- **`CameraView.kill_shot_freeze(camera)`** — static helper for slow-mo freeze
- **`CameraView.freeze_completed`** — signal emitted when `Engine.time_scale` returns to 1.0

Location of these helpers TBD in architecture phase. Likely an autoload singleton `CameraView` with the static methods, OR a script attached to a per-arena Camera2D node.

### Cross-system constants registered

- `kill_shot_freeze_duration` = 0.4s (real-time)
- `kill_shot_time_scale` = 0.05
- `combat_hit_shake_magnitude` = 3.0 px
- `combat_hit_shake_duration` = 0.15s
- `kill_shot_shake_magnitude` = 10.0 px (mid of 8-12 range)
- `kill_shot_shake_duration` = 0.3s

## Tuning Knobs

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| **Camera zoom** | Vector2 (Camera2D.zoom) | (1.0, 1.0) | 0.7 – 1.3 | <0.7: arena occupies tiny fraction of screen, hard to read | >1.3: arena clips off-screen, breaks design assumption "all 4 stickmen visible" |
| **Combat hit shake magnitude** | float (px) | 3.0 | 1.0 – 6.0 | <1: shake imperceptible, hits feel weightless | >6: every hit is visually overwhelming, breaks Pillar 1 (Caos Leggibile) |
| **Combat hit shake duration** | float (s) | 0.15 | 0.05 – 0.3 | <0.05: shake is a blink, no peripheral impact | >0.3: residual shake from one hit overlaps the next, perpetual noise |
| **Kill-shot shake magnitude** | float (px) | 10.0 | 6.0 – 15.0 | <6: kill-shot doesn't feel "bigger" than a regular hit | >15: visually painful, distracts from the freeze itself |
| **Kill-shot shake duration** | float (s) | 0.3 | 0.2 – 0.5 | <0.2: shake ends before freeze, feels disconnected | >0.5: shake outlasts freeze, breaks rhythm |
| **Kill-shot freeze duration** | float (s, real time) | 0.4 | 0.2 – 0.8 | <0.2: blink-and-miss, no cinematic weight | >0.8: feels like a UI bug or stuck game |
| **Kill-shot time_scale** | float | 0.05 | 0.02 – 0.15 | <0.02: too slow, feels stuck | >0.15: barely slow-mo, doesn't read as "moment of triumph" |

**Knob interactions**:
- Hit shake magnitude × duration together set the perceived "punch" of weapon impacts. Consider tuning together — doubling magnitude AND halving duration produces similar peak displacement but different feel.
- Kill-shot freeze duration must always be ≥ shake duration, otherwise the shake is cut short by `time_scale` returning to 1.0.

## Visual/Audio Requirements

### Visual

The Camera/View system has minimal visual requirements of its own — it is a transformation layer, not a renderer:

- **Static framing**: each arena scene must be designed for the default zoom (1.0) so all gameplay fits in the 1024×576 viewport.
- **Shake legibility (Pillar 1)**: shake magnitude must NEVER push the camera so far that scenery clips off-screen. The 3px default and 10px kill-shot are well within budget for arenas with >50px boundary padding.
- **Kill-shot freeze visual (Pillar 4)**: the freeze itself doesn't add visual elements — it slows the existing scene. The accompanying trophy slam (Pre/Post-Round Screens system) IS the visual highlight; the camera just sets the stage.

### Audio

- **Kill-shot pitch-down**: when `Engine.time_scale = 0.05`, AudioStreamPlayer playback rate scales proportionally. The combat SFX leading into the kill-shot moment will pitch down to ~5% speed, producing a deep "groan" sound that emphasizes the moment. **This is desired, not a bug.**
- **Master volume during freeze**: NO ducking applied. The Audio system is unaware of camera state. If audio feels "too loud" during freeze, polish in V1.

> 📌 **Asset Spec Flag** — No assets specific to this system. The camera is invisible.

## UI Requirements

This system has **no UI requirements**. The camera is invisible to the player.

**Future V1 considerations** (out of MVP scope):
- **Accessibility option**: "reduce screen shake" toggle in Settings menu (multiply all shake magnitudes by 0.0–1.0). Players with motion sensitivity may need this. Tracked in Open Questions.
- **Accessibility option**: "skip kill-shot freeze" toggle (`Engine.time_scale` stays at 1.0 even on kill). Same audience.

## Acceptance Criteria

### Functional

- **GIVEN** an arena scene loaded with the player at world position `(400, 300)`, **WHEN** the round begins, **THEN** the camera is positioned at the arena center (NOT at the player's position) and remains stationary for the entire round.
- **GIVEN** a stickman is at the corner of the arena and another is at the opposite corner, **WHEN** observed at the default zoom of `1.0`, **THEN** both stickmen are visible on screen at the same time (validates "fits in viewport" assumption).
- **GIVEN** the Combat system calls `CameraShake.shake(camera, 3.0, 0.15)`, **WHEN** the next 9 frames pass (~0.15s at 60fps), **THEN** `camera.offset` perturbs each frame by a random direction of decreasing magnitude (3.0 → ~0 px), and after frame 9 `camera.offset == Vector2.ZERO`.
- **GIVEN** the Round State Machine calls `CameraView.kill_shot_freeze(camera)` at game-time t=0, **WHEN** real-time t=0.0s, **THEN** `Engine.time_scale == 0.05`. **WHEN** real-time t=0.4s, **THEN** `Engine.time_scale == 1.0` and the `freeze_completed` signal has been emitted exactly once.
- **GIVEN** two `CameraShake.shake()` calls fire on the same frame, **WHEN** the next frame is processed, **THEN** `camera.offset` is the vector sum of both shakes' independent random directions × decay × magnitude.

### Performance

- **GIVEN** the camera shake is active with up to 4 simultaneous stacked shakes, **WHEN** profiled on the WebGL 2 target, **THEN** the per-frame cost of camera offset computation is ≤0.05ms.
- **GIVEN** `Engine.time_scale = 0.05`, **WHEN** the game runs for the full 0.4s freeze, **THEN** physics, audio, and animations all proportionally slow without dropping frames or stuttering on browser hardware.

### Cross-system

- **GIVEN** the kill-shot freeze is in progress, **WHEN** the Pre/Post-Round Screens system polls or listens for `freeze_completed`, **THEN** it does NOT start the victory animation (trophy, dissolve) until `freeze_completed` fires.
- **GIVEN** a scene transition is requested mid-shake, **WHEN** the new scene loads, **THEN** `camera.offset` of the new scene's Camera2D is `Vector2.ZERO` (each scene owns its own camera).

### Visual quality (advisory, requires human sign-off)

- **GIVEN** a kill-shot is observed by a human reviewer, **WHEN** the freeze + shake completes and `freeze_completed` fires, **THEN** the lead designer confirms the moment "feels like a win" — passing the design test from Section "Player Fantasy". Sign-off captured in `production/qa/evidence/camera-killshot-signoff-[date].md`.

## Open Questions

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-1 | Does Web Audio API correctly pitch-down audio when `Engine.time_scale = 0.05` in HTML5 export? | technical-artist | Test in HTML5 prototype build with a music track + SFX during a forced kill-shot scenario | Before first MVP playtest |
| OQ-2 | Should the kill-shot freeze use a single central shake epicenter (e.g., on the killing weapon) instead of full-screen random shake? | game-designer + art-director | Visual feel test in MVP build — A/B compare central vs. full-screen | MVP playtest week |
| OQ-3 | Should there be a visual "vignette" applied during kill-shot freeze (subtle darkening of edges)? | art-director | Polish item — flag for V1 art-bible Section 7 (VFX) | V1 design |
| OQ-4 | Should the "reduce screen shake" accessibility option be MVP or V1? | accessibility-specialist (not yet on team) | Out of MVP scope per current decision; revisit if any playtester reports motion discomfort | V1 design |
| OQ-5 | If the player resizes the browser window during a round, should the camera/zoom adapt or stay fixed? | game-designer + ux-designer | Test with browser resize during play; document expected behavior | MVP playtest |
