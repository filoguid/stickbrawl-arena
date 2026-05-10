# Input

> **Status**: In Design
> **Author**: Francesco Guidieri + game-designer (orchestrator)
> **Last Updated**: 2026-05-09
> **Implements Pillar**: Round Veloci, Decisioni Grosse (Pillar 3) — responsive input for time-critical decisions
> **System Layer**: Foundation
> **Priority Tier**: MVP

## Overview

The **Input** system is the keyboard/mouse-to-game-action mapping layer for Stickbrawl Arena. It defines the canonical action set (`move`, `attack`, `pause`), maps them to specific keys via Godot's `InputMap`, and provides aim resolution (mouse-screen-position → world-direction-vector relative to the player). The system is intentionally minimal: WASD-as-analog-stick movement, mouse-aim attack, automatic weapon pickup on contact, plus Esc for pause. No gamepad, no touch, no rebinding UI in MVP — keyboard/mouse only, fixed bindings, designed for desktop browser play.

## Player Fantasy

### Player Engagement: Direct (with infrastructure beneath)

Input is the most directly-felt system in the entire game. Every millisecond of input latency is felt as "the game is sluggish." Every dropped click is felt as "I can't trust my own hands." This system's job is to be **invisible by being instant**.

### Anchor Fantasy

> **"I move and the stickman moves. I click and the stickman swings. There is no lag, no menu, no question — just my will translated to violence."**

This is the visible-tip fantasy. Beneath it sits the boring infrastructure: action mapping, event polling, mouse-to-world coordinate translation. The infrastructure exists so the player never thinks about it — when input feels fluid, the player credits "the game feels good," not "the input system is well-designed."

### Pillar Anchor

- **Pillar 3 (Round Veloci, Decisioni Grosse) — primary**: in 2-3 minute rounds with decisions every ~10 seconds, input latency cuts directly into the player's decision budget. Input must respond on the next frame, never later.
- **Pillar 1 (Caos Leggibile) — supporting**: input must remain readable to the player even during physics chaos — pressing W must always move you up, even if your stickman is mid-ragdoll.

### Design Test

> **"If a tester says 'I pressed the key but nothing happened,' is the system at fault, or the player?"**

If the system can be at fault (input dropped, action consumed by another node, focus stolen by UI) — fix it. The system must never be the one losing the trust contract.

## Detailed Design

### Core Rules

**Rule 1 — Action Map**

The Input system defines exactly **6 input actions** in MVP, registered via Godot's `InputMap` (configured in `project.godot`):

| Action name | Type | Default key | Handled in |
|---|---|---|---|
| `move_left` | Button (WASD) | `A` | `_physics_process` via `Input.get_vector()` |
| `move_right` | Button (WASD) | `D` | `_physics_process` via `Input.get_vector()` |
| `move_up` | Button (WASD) | `W` | `_physics_process` via `Input.get_vector()` |
| `move_down` | Button (WASD) | `S` | `_physics_process` via `Input.get_vector()` |
| `attack` | Button (mouse) | Left Mouse Button | `_unhandled_input` event (just_pressed) |
| `pause` | Button (key) | `Escape` | `_unhandled_input` event (just_pressed) |

All action names use Godot's `StringName` form (`&"action_name"`) in hot paths to avoid per-frame string allocation.

**Rule 2 — Movement: Continuous Vector**

Player movement is sampled each `_physics_process(delta)` frame via `Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")`. This returns a `Vector2` in `[-1, 1]² ` representing intended movement direction. The Movement system consumes this vector — Input does NOT apply movement, it only reports intent.

**Rule 3 — Aim: Mouse-to-World Direction**

The aim direction is the unit vector from the player's world position to the mouse cursor's world position:

```
aim_direction = (mouse_world_position - player_world_position).normalized()
```

`mouse_world_position` is computed as `get_viewport().get_camera_2d().get_global_mouse_position()` (or equivalent for the project's camera setup — see Camera/View GDD when authored). Aim is sampled fresh each frame the Combat or Movement system asks for it; Input does not cache it.

**Rule 4 — Attack: Discrete Event**

Attack triggers on the rising edge of the attack action: `Input.is_action_just_pressed(&"attack")`. The Combat system polls this each frame and, when true AND the player has a weapon, fires the weapon. Holding the button does NOT auto-repeat in MVP (per "Minimal: 1-2 keys" choice).

**Rule 5 — Pickup: Automatic on Contact**

The Input system has no role in pickup — pickup is a **physics collision** event handled by the Stickman Spawning + Weapons systems. Input is mentioned here only to clarify the negative requirement: there is NO pickup key in MVP.

**Rule 6 — Pause: Captured Globally**

`pause` action triggers via `_unhandled_input(event)` at the root scene level. When pressed, the game tree is paused via `get_tree().paused = true` and the pause menu (V1 system) is shown. In MVP without a pause menu, `Esc` simply pauses/unpauses the game without UI feedback (development-time use).

**Rule 7 — Web Browser Quirk: Focus**

The Web export must capture browser focus on first user interaction (browser security policy). The Input system requires the canvas to have focus before any keyboard input is delivered. If the player tabs out and returns, focus must be re-grabbed on the next click.

### States and Transitions

The Input system is **stateless**. It does not have modes, contexts, or transitions. Every frame, every action is polled fresh.

The exception is the `pause` state, which is owned by the **Round State Machine**, not Input — Input merely emits the trigger event.

### Interactions with Other Systems

| Dependent System | Interface | Direction |
|---|---|---|
| **Movement (Ragdoll)** | Reads `Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")` each `_physics_process` | Pull |
| **Combat** | Reads `Input.is_action_just_pressed(&"attack")` each frame; reads `aim_direction` via helper function | Pull |
| **Round State Machine** | Listens for `pause` action via `_unhandled_input` and toggles `get_tree().paused` | Pull (via event) |
| **Main Menu (V1)** | Uses keyboard navigation (`ui_up`, `ui_down`, `ui_accept` — Godot defaults) for menu — separate from gameplay actions | N/A (uses Godot defaults) |
| **Settings/Pause Menu (V1)** | Will require rebinding UI in V1+ — out of MVP scope | N/A |

The Input system is **read-only** for all consumers — they pull, Input never pushes. No signals are emitted by the Input system itself in MVP.

## Formulas

### Formula 1 — Aim Direction

The `aim_direction` formula is defined as:

```
aim_direction = normalize(mouse_world_position - player_world_position)
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Mouse world position | `mouse_world_position` | Vector2 | unbounded (clamped to viewport) | Cursor position in world coordinates |
| Player world position | `player_world_position` | Vector2 | unbounded | Stickman center position in world coordinates |
| Aim direction | `aim_direction` | Vector2 | unit vector, length=1 | Normalized direction from player to cursor |

**Output Range**: `aim_direction.x` ∈ [-1, 1], `aim_direction.y` ∈ [-1, 1], with `aim_direction.length() = 1.0` always (unit vector).

**Edge case**: if `mouse_world_position == player_world_position` (cursor exactly on player), `normalize()` returns `Vector2.ZERO`. The Combat system MUST handle this — if attack is triggered with zero aim, default to `Vector2.RIGHT` (or last known aim, owner's choice — flag in Combat GDD).

**Worked example**: Player at `(400, 300)`, mouse cursor at `(450, 240)`:
- delta = `(50, -60)`
- length = `√(50² + 60²)` ≈ 78.1
- aim_direction = `(50/78.1, -60/78.1)` ≈ `(0.640, -0.768)` — pointing up-and-right.

### Formula 2 — Movement Intent (no math, contract only)

```
movement_intent = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down", deadzone)
```

Godot's built-in handles the deadzone (default 0.5 — irrelevant for keyboard since each key is full 0/1, but documented for completeness). The output is a `Vector2` with `length() ≤ 1.0`.

**Range**: `[-1, 1]² ` componentwise; magnitude ≤ 1.0 (Godot normalizes diagonal input).

## Edge Cases

### Browser focus loss

- **If the user tabs to another browser tab during play**: keyboard events stop being delivered to the Godot canvas. Movement vector goes to zero on next read. Resolution: this is correct behavior — the player isn't there. On focus return, input resumes immediately. Round State Machine may auto-pause on focus loss (V1 polish, out of MVP).

### Mouse leaves canvas

- **If the cursor leaves the game canvas while attack is held down**: the `attack` "is held" state may not be captured. In MVP, attack is `is_action_just_pressed` (rising edge only) so this is moot. If V1 adds held-attack, must handle `Input.is_action_pressed` resetting on canvas-leave.

### Simultaneous opposite movement keys

- **If the player presses both `move_left` and `move_right` simultaneously**: `Input.get_vector()` returns `0.0` on the X axis (they cancel). This is correct, intuitive behavior. Document as expected, not a bug.

### Rapid attack spam

- **If the player clicks the attack button at >60Hz (mouse macro / very fast user)**: `is_action_just_pressed` only fires once per frame. Excess clicks within the same frame are dropped. Resolution: this is correct rate limiting at the input layer; weapon-specific cooldowns are owned by the Weapons system.

### Pause during ongoing animation

- **If the player presses `pause` while a stickman is mid-ragdoll**: `get_tree().paused = true` freezes the entire game tree, including physics. Tween, Timer, and physics all stop. Resolution: standard Godot behavior — no special handling needed at the Input layer. Visual feedback (pause menu) is owned by the Round State Machine.

### Dual-focus issue (Godot 4.6 — relevant for V1 menus)

- **If a UI menu has keyboard focus but the player clicks the game canvas with the mouse**: in Godot 4.6, mouse-focus and keyboard-focus are separate. Input from clicking the canvas may not transfer keyboard focus back to the canvas. Resolution: explicitly call `grab_focus()` on the game's canvas root after the mouse click is handled. NOT a Foundation MVP concern (MVP has no menus), but document for V1.

### Rebind requested

- **If a user wants to remap WASD to arrow keys**: NOT supported in MVP. The InputMap is configured in `project.godot` and not editable at runtime. Document as a V1 feature.

### Multiple input devices simultaneously

- **If the player has both keyboard and gamepad connected and presses both simultaneously**: gamepad is ignored (no gamepad actions configured). Resolution: the InputMap simply doesn't bind gamepad buttons, so they produce no actions. No code needed.

## Dependencies

### Upstream (this system depends on)

**None.** Input is a Foundation-layer system.

### Downstream (systems that depend on this one)

| Dependent | Hard / Soft | Interface |
|---|---|---|
| **Movement (Ragdoll)** | Hard | Reads `Input.get_vector(...)` each `_physics_process` for movement intent |
| **Combat / Hit Detection** | Hard | Reads `Input.is_action_just_pressed(&"attack")` and the helper-resolved `aim_direction` |
| **Round State Machine** | Hard | Listens for `pause` action via `_unhandled_input` |
| **Main Menu (V1)** | Soft | Uses Godot's default `ui_*` actions (`ui_up`, `ui_accept`, etc.) — NOT the gameplay actions defined here |
| **Settings/Pause Menu (V1)** | Soft | Same — uses Godot defaults; will need rebinding UI in V1+ |

### Shared Resources

- **`InputHelper.aim_direction(player_position: Vector2) -> Vector2`** — utility function (location TBD in architecture phase) wrapping the mouse-to-world-direction calculation. Combat and any other system needing aim calls this helper.

## Tuning Knobs

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| **Movement deadzone** | float (Godot built-in) | 0.5 | 0.0 – 0.5 | <0.1: keyboard input becomes "twitchy" if a key sticks slightly | >0.5: keyboard becomes unresponsive (irrelevant for digital keys, included for gamepad-future-proofing) |

There are very few input-layer knobs because the system is intentionally minimal. Most "feel" knobs (movement speed, attack cooldown, aim sensitivity) live in the dependent systems (Movement, Combat, Weapons) — Input only delivers intent.

**Future V1 knobs** (out of MVP scope):
- Mouse sensitivity multiplier (if a settings menu exists)
- Per-action rebind table (if rebinding UI exists)

## Visual/Audio Requirements

This system has **no direct visual or audio requirements**. Input is invisible by design — the visible feedback to player input is owned by the consuming systems:

- **Movement**: animates the stickman based on input vector
- **Combat**: plays attack SFX and triggers the impact spike on hit
- **Pause**: shows the pause menu (V1 — Settings/Pause Menu system)

The Input system itself produces no SFX, no animations, no visual indicators.

**Negative requirement**: there is NO on-screen "input received" indicator (e.g., a key-glow on press). This would be a debugging tool only, not a player-facing feature.

## UI Requirements

The Input system has **no MVP UI requirements**. The system is invisible to the player.

**Future V1 UI requirements** (out of MVP scope):
- **Rebinding screen** (in Settings menu): allow the player to remap WASD / mouse / Esc to alternative keys. Requires `InputMap.action_erase_events()` + `InputMap.action_add_event()` at runtime, plus persistence via Save/Load.
- **Input prompt overlays** (tutorial / first-time onboarding): brief on-screen hints showing "WASD to move, Click to attack, Esc to pause" for the first 10 seconds of the first match. Owned by the HUD or Tutorial system, not Input itself.

These are documented here for traceability — when V1 design starts, the Settings menu and HUD GDDs should reference back to this system.

## Acceptance Criteria

### Functional

- **GIVEN** the game is running and the player presses `W`, **WHEN** any consuming system (e.g., Movement) calls `Input.get_vector(...)`, **THEN** the result has `y < 0` (negative-Y meaning up in Godot 2D).
- **GIVEN** the game is running and the player holds `A` and `D` simultaneously, **WHEN** `Input.get_vector(...)` is called, **THEN** the X component is exactly `0.0`.
- **GIVEN** the player's stickman is at world position `(400, 300)` and the mouse cursor is at world position `(450, 240)`, **WHEN** `aim_direction` is computed, **THEN** the result is approximately `(0.640, -0.768)` with `length() == 1.0` (within ±0.001).
- **GIVEN** the mouse cursor is exactly at the player's world position, **WHEN** `aim_direction` is computed, **THEN** the result is `Vector2.ZERO` and the consuming system (Combat) is responsible for the fallback (out of Input's scope).
- **GIVEN** the player presses `Escape`, **WHEN** the next frame is processed, **THEN** the `pause` action's `is_action_just_pressed` returns `true` exactly once on that frame, then `false` on subsequent frames until the next press.
- **GIVEN** the player clicks the left mouse button rapidly (e.g., 5 times in 100ms), **WHEN** the Combat system polls `is_action_just_pressed(&"attack")`, **THEN** the action returns `true` at most once per frame (max 60 times per second at 60fps).

### Performance

- **GIVEN** the game running at 60fps, **WHEN** input is sampled each frame in `_physics_process` and `_unhandled_input`, **THEN** the input system contributes ≤0.1ms to the frame budget (target: imperceptible).
- **GIVEN** the project uses `StringName` for all action names (`&"move_left"` etc.), **WHEN** profiled, **THEN** no per-frame string allocations are observed in the input hot path.

### Web-specific

- **GIVEN** the game is loaded in a browser tab and the canvas does not yet have focus, **WHEN** the player clicks the canvas, **THEN** focus is grabbed and subsequent keyboard input is delivered to Godot.
- **GIVEN** the player tabs to another browser tab during play, **WHEN** the player tabs back, **THEN** keyboard input resumes immediately on the first key press after canvas refocus.

## Open Questions

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-1 | Should `attack` be just-pressed (single click per swing) or held-pressed (auto-fire while held) for ranged weapons (slingshot)? | game-designer | Decide during Weapons GDD authoring — it depends on each weapon's identity (Pillar 2). Some may want auto-fire (slingshot rapid), others single-shot (bomb throw). | During Weapons GDD authoring |
| OQ-2 | Does the Web canvas need explicit click-to-focus on first load, or does Godot's HTML5 export handle it automatically? | technical-artist + gameplay-programmer | Test in HTML5 export during prototype (verified: Crayon shader prototype shows it works without manual handling, but a "Click to play" splash overlay is a common defensive pattern) | Prototype validation; document outcome here |
| OQ-3 | Should the pause action also be triggered on browser focus loss (tab away)? | game-designer | UX call — auto-pause on focus loss is friendly to players, but breaks "soak test" measurements. Defer decision to V1 with the Settings menu so the player can opt out. | V1 design phase |
| OQ-4 | When V1 adds rebinding, should the action map support multiple bindings per action (e.g., WASD AND arrow keys both bound to move)? | game-designer + ux-designer | Standard genre expectation is yes. Document V1 design with multi-bind support in the Settings/Pause Menu GDD. | V1 design phase |
