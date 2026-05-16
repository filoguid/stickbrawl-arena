# Movement (Ragdoll Physics)

> **Status**: In Design
> **Author**: Francesco Guidieri + game-designer (orchestrator) + systems-designer + gameplay-programmer + technical-artist + art-director (specialists per section)
> **Last Updated**: 2026-05-10
> **Implements Pillar**: Caos Leggibile (Pillar 1) — primary; Round Veloci, Decisioni Grosse (Pillar 3) — supporting
> **System Layer**: Core Domain
> **Priority Tier**: MVP

## Overview

The **Movement (Ragdoll Physics)** system is the physics-driven motion layer for every stickman in Stickbrawl Arena. It reads movement intent from the **Input** system (player) or **Bot AI** (the 3 bots) — both expose the same `input_vector: Vector2` interface — and translates it into a steering force applied to a single `RigidBody2D` per stickman each `_physics_process` (60Hz). It also reads accumulated knockback from **Health & Damage** via `consume_knockback()` each frame and applies it as a one-shot impulse. There is no walking animation system: physics IS the animation, and the Crayon Wobble Shader is the squash/stretch. The same Movement node is used by both player and bots — only the input source differs. Mechanically, this is the system that makes the game feel like *Stick Fight: The Game*: a single capsule body per stickman, steering-force input, free physical rotation (full ragdoll spin), no artificial stun state, and physics-driven tumbling that reads as comedy because of the wobble shader and the proportional angular response.

## Player Fantasy

### Player Engagement: Both — direct (control) and indirect (simulation)

The player feels Movement directly via WASD — every keypress is a force vector pushed into the simulation. They feel it indirectly via the ragdoll knockback when a weapon connects with their stickman, and again when their hit launches a bot tumbling across the page. The simulation underneath is a co-author of every moment.

### Anchor Fantasy

> **"Four stickmen enter. Physics referees."**

The ragdoll isn't friction against the player — it's a co-author. Knockback isn't punishment, it's the game *finishing the sentence the player started*. When the killing bat-swing lands and the last bot cartwheels across the arena, bounces off a wall, knocks over a corpse mid-respawn, and skids to a stop with one limb up — the player didn't choreograph that. Physics did. But *they caused it*. The win is physical, visible, and **narratable** — the kind of moment players tell each other about.

This anchor sits alongside two tone framings used as voice anchors throughout the rules:

- *"You had a plan. Your stickman had a body."* — the comedic gap between WASD intent and physical outcome.
- *"You're not piloting a stickman. You're suggesting things to one."* — control is a negotiation, not a command. We defend "the controls feel loose" as a *feature*, not a bug.

### Pillar Anchor

- **Pillar 1 (Caos Leggibile) — primary**: every motion event is readable. A stickman spinning at 400°/s after a mop-hit communicates "catastrophic knockback" in a way no animation could. The wobble shader makes the chaos read as native to the world (per Pillar 1's "physics chaos as native, not engine glitch").
- **Pillar 4 (Vittoria Che Si Sente) — supporting**: the killing blow's tumble is the visible mechanism that makes "the win is a physical event" possible. The body broadcasts the result.
- **Pillar 2 (Le Armi Sono il Dramma) — supporting**: weapons translate input into spectacle via Movement. A bomb's knockback launches a stickman differently than a mop's nudge — the differentiation lives here.
- **Pillar 3 (Round Veloci, Decisioni Grosse) — supporting**: traversal speed (V_max ≈ 400 px/s) is calibrated to keep pace with the every-10-seconds decision cadence on a 1280×720 arena.

### Design Test

> **"If we replaced the ragdoll physics with rigid character-controller motion, would the player still tell their friend about the kill they just got?"**

If yes, the physics isn't pulling its weight. If no, we know the simulation is doing its emotional job — turning every kill into a small narrative.

## Detailed Design

### Core Rules

**Rule 1 — Body Model: Single RigidBody2D Capsule (MVP scope)**

Each stickman is a single `RigidBody2D` node with one `CapsuleShape2D` (~60×90 px). NOT a chain of joints — no `PinJoint2D` skeletal ragdoll in MVP. Stick Fight: The Game uses exactly this model: capsule physics body, sprite parented on top, "ragdoll feel" comes from rotation spin + velocity accumulation, not from articulated limbs. True skeletal ragdolls would multiply collision pair checks, risk jitter under high impulse, and offer no gameplay-meaningful improvement for top-down 2D. **V1 may consider articulated limbs; not MVP.**

The visible stickman `Sprite2D` is a child of the `RigidBody2D`. The body rotates freely (Rule 4); the sprite rotates with it (one unified silhouette per Art Bible 3.1).

**Rule 2 — Movement Application: Steering-Force Pattern**

On each `_physics_process(delta)`:

```gdscript
var desired_velocity = input_vector * MOVE_SPEED   # input_vector ∈ [-1,1]² (Input or Bot AI)
var steering = (desired_velocity - linear_velocity) * STEERING_STRENGTH
apply_central_force(steering)
```

This is the canonical Godot pattern for "physics body that obeys input". Rationale:

- Direct `linear_velocity = …` snaps and cancels prior physics → kills the ragdoll feel and would fight knockback every frame.
- `apply_central_impulse(input)` per frame is frame-rate-dependent and ice-skates → no correction force at rest.
- `apply_central_force(input * drive)` integrates with damping but cannot maintain a target speed without retuning.
- Steering-force `(desired - current) * stiffness` integrates smoothly, lets input AND knockback coexist additively in the same velocity space, and produces the "controlled-chaotic" feel reference. The player guides; physics drives.

`STEERING_STRENGTH ≈ 700` puts time-to-target-speed at ~6–10 frames (0.1–0.17s) — responsive without snappy.

**Rule 3 — Knockback Application: Single-Frame Impulse**

On each `_physics_process`, after computing input steering:

```gdscript
var k = HealthDamage.consume_knockback(self)
if k != Vector2.ZERO:
    apply_central_impulse(k)
```

`apply_central_impulse` (NOT force) is correct here because knockback is a single-frame event. It adds to whatever `linear_velocity` the solver already holds — preserving prior input-driven motion. The H&D system accumulates multi-source knockbacks via vector add before consume, so Movement always sees a single net impulse per frame.

**Rule 4 — Rotation: Free Physics Rotation**

`lock_rotation = false`. The stickman rotates freely in 2D — full end-over-end tumbling is REQUIRED, not a problem to suppress (per art-director Section V/A and Art Bible 3.1: "posture and ragdoll physics create the read, not anatomy").

`angular_damp = 4.0` is moderate — stickmen self-right within ~1 second during normal play, but receive satisfying spins on hits. The angular response is the primary visual channel for "that hit was big." Combat is responsible for applying off-center impulses (or a separate `apply_torque_impulse`) to produce intentional spin on hit.

**Rule 5 — Linear Damping**

`linear_damp = 6.0` (single regime — no state-driven switching). Justification:

- High enough that input release brings the stickman to ~rest in ~1.5s (input-driven motion is crisp).
- Low enough that knockback impulses produce visible slide before settling (the bigger the impulse, the longer the slide — knockback magnitude is the differentiator).
- Combined with `STEERING_STRENGTH = 700` and `MOVE_SPEED = 400`, equilibrium speed under steady input ≈ `MOVE_SPEED` (steering pulls velocity *toward* the target; damping doesn't fight the steering, it just ensures convergence).

A two-regime damping model (high during input, low during ragdoll) was considered (systems-designer proposal) but rejected because the no-stun model (Rule 7) means there is no clean "ragdolled" state to switch on. Single regime keeps the system simple.

**Rule 6 — Speed Cap (Soft, ACTIVE-only)**

```gdscript
if state == ACTIVE and linear_velocity.length() > V_MAX:
    linear_velocity = linear_velocity.normalized() * V_MAX
V_MAX = 400  # px/s
```

The cap applies only to the `ACTIVE` (alive) state. In `DEAD` state the cap is lifted — corpse knockback physics should be unconstrained for comedy reads. The cap is a direct assignment after force/impulse application, applied each `_physics_process`.

**Rule 7 — No Artificial Stun State (input-during-knockback is preserved)**

Player input is NEVER suppressed by knockback. The steering-force model handles "feeling stunned" naturally: when knockback applies a 1200 px/s impulse and `MOVE_SPEED` is 400 px/s, the ratio is 3:1 — the player feels the hit for ~0.3–0.5s as physics damps the knockback velocity, but they can still steer mid-air. This matches Stick Fight's feel and avoids the fragility of explicit stun states (which interact badly with stun-during-stun, feel laggy rather than physical, and require extra state machine complexity).

**Rule 8 — Player vs Bot Uniformity (Single Interface)**

The Movement node accepts `input_vector: Vector2` as input. Population of this vector:

- **Player stickman**: `input_vector = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")` per Input GDD.
- **Bot stickmen**: `input_vector = bot_ai.compute_intent_vector(self)` — Bot AI exposes the same shape.

No Movement logic branches on agent type. The only Movement-side difference is sprite color (Mr. Sketch Pink for player, bot-tier color for bots) and head fill pattern — both per Art Bible 3.1 / 4.3, owned by Stickman Spawning, not Movement.

**Rule 9 — Collision Layers**

Godot 32-layer collision system, four layers used:

| Layer | Bit | Purpose |
|---|---|---|
| `WORLD` | 1 | Walls + StaticBody2D arena boundaries |
| `STICKMAN` | 2 | All stickman RigidBody2D bodies |
| `HAZARD_TRIGGER` | 3 | Pit + spike `Area2D` (monitors only) |
| `WEAPON_PICKUP` | 4 | Weapon ring `Area2D` (monitors only) |

| Object | `collision_layer` | `collision_mask` |
|---|---|---|
| Wall `StaticBody2D` | WORLD (1) | — |
| Stickman `RigidBody2D` | STICKMAN (2) | WORLD (1) + STICKMAN (2) |
| Pit `Area2D` | HAZARD_TRIGGER (3) | STICKMAN (2) |
| Spike `Area2D` | HAZARD_TRIGGER (3) | STICKMAN (2) |
| Weapon ring `Area2D` | WEAPON_PICKUP (4) | STICKMAN (2) |

Stickmen physically collide with walls and each other. Hazards and weapon pickups only **monitor** stickmen via `Area2D` signals — they do not block movement.

**Rule 10 — Hazard-Driven Knockback for Dead Bodies (Option C, hybrid)**

Health & Damage's `apply_damage()` silently ignores damage on a dead stickman (per H&D Edge Case "Damage to a dead stickman") — this is correct: corpses do not take damage. But corpses CAN react to physics impulses (e.g., a bomb explosion launching them).

**Resolution**: Movement **independently** subscribes to nearby explosion / hazard `Area2D` events when needed and applies impulses directly to its `RigidBody2D`, bypassing H&D. The contract:

- H&D owns damage state. Damage flows through `apply_damage`.
- Movement owns physics impulse application on the body. For dead stickmen, Movement receives impulses from hazard sources via a separate API (e.g., `Movement.apply_external_impulse(impulse)`) and applies them regardless of HP state.

For MVP this only matters for bombs (the only AOE source). Combat triggers `apply_central_impulse` directly on every stickman in the bomb radius, alive or dead. Live stickmen also receive damage via `apply_damage`; dead stickmen receive only the impulse. Documented in **Edge Cases E5**.

### States and Transitions

| State | Description | Entry trigger | Exit trigger |
|---|---|---|---|
| `ACTIVE` | Alive, accepts input, speed cap enforced | Spawn (default) | `died` signal from H&D |
| `DEAD` | HP=0; ignores `input_vector`; still receives knockback impulses; speed cap lifted | H&D emits `died(victim=self, …)` | Round end (scene unload) |

Two states only — there is no `STUNNED` state (per Rule 7). State is stored on the Movement node and queried via a public `get_state() -> State` accessor.

Transitions:
- `ACTIVE → DEAD`: triggered by H&D's `died` signal. Movement preserves `linear_velocity` and `angular_velocity` at the moment of transition (no zeroing). Input is suppressed. The corpse physics body remains in the scene until the `Round State Machine` removes it (or the scene unloads at round end).

### Interactions with Other Systems

| Other System | Direction | Interface | Notes |
|---|---|---|---|
| **Input** (upstream, hard, player only) | Pull | `input_vector = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")` per `_physics_process` | Population of `input_vector` for the player stickman only. |
| **Bot AI** (upstream, hard, bots only) | Pull | `input_vector = bot_ai.compute_intent_vector(self)` per `_physics_process` | Population of `input_vector` for the 3 bot stickmen. Same shape as Input's output. |
| **Health & Damage** (upstream, hard) | Pull | `consume_knockback(self) -> Vector2` per `_physics_process` (clears H&D's `pending_knockback`); listens to `died(victim, killer, …)` signal for state transition | Knockback accumulation is owned by H&D; Movement only consumes. |
| **Combat / Hit Detection** (upstream, hard for dead-body knockback) | Push | `Movement.apply_external_impulse(impulse: Vector2)` — for hazard/explosion impulses on dead stickmen (Rule 10) | Live stickmen also receive damage via H&D; dead stickmen receive only the impulse. |
| **Arena / Map Loader** (peer, hard composition) | Compose | The arena's `StaticBody2D` walls (layer WORLD) and hazard `Area2D` (layer HAZARD_TRIGGER) are read by the physics solver via collision layer/mask | Movement does NOT call the arena directly; it just shares the physics world. |
| **Crayon Wobble Shader** (peer, soft) | None directly | The stickman's `Sprite2D` (child of the RigidBody2D) has the wobble shader. Movement does not touch shader uniforms — Combat owns the impact spike on hit. | Death dissolve: wobble ramps with alpha, owned by Pre/Post-Round Screens. |
| **Camera / View** (peer, soft) | None | Camera is static; Movement's position changes are not pushed to the camera. | Movement does NOT trigger screen shake — Combat does (per Camera GDD). |
| **Round State Machine** (downstream, hard) | Push | Movement emits NO signals of its own in MVP. RSM observes H&D's `died` signal directly. | RSM is responsible for unloading dead stickmen and the arena scene at round end. |
| **Stickman Spawning** (peer, hard composition) | Compose | At round start, Stickman Spawning instantiates each stickman scene at the marker position from `get_stickman_spawn_points()` and sets initial `linear_velocity = Vector2.ZERO`, `angular_velocity = 0.0`, state = `ACTIVE` | Spawning does not configure Movement parameters — those are scene-defaults. |
| **HUD / VFX** (downstream, none) | — | No interface | HUD is on a CanvasLayer above the world; VFX uses CPUParticles2D unshaded (per shader GDD). Neither interacts with Movement. |

## Formulas

### Formula F1 — Steering-Force Translation

The `movement_steering_force` formula is defined as:

```
desired_velocity = input_vector * MOVE_SPEED
steering         = (desired_velocity - linear_velocity) * STEERING_STRENGTH
apply_central_force(steering)
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Input intent | `input_vector` | Vector2 | magnitude [0.0, 1.0] | Normalised intent from Input system or Bot AI |
| Move speed (target) | `MOVE_SPEED` | float (px/s) | [240, 480] (default 400) | Target velocity magnitude under steady input |
| Steering stiffness | `STEERING_STRENGTH` | float | [400, 1500] (default 700) | Force coefficient — how aggressively velocity converges to desired |
| Current velocity | `linear_velocity` | Vector2 | unbounded (capped by F4) | Body's current linear velocity |
| Steering force | `steering` | Vector2 | unbounded | Applied via `apply_central_force` |

**Output Range**: `steering` is unbounded but typically in `[-2000, 2000]` px/s² per axis under normal conditions. Time to converge to `desired_velocity` from rest is approximately `1 / STEERING_STRENGTH × frames_per_second × tuning_factor`, which empirically lands at ~6–10 frames at default values (0.1–0.17s).

**Worked example**: input WASD diagonal `(0.707, 0.707)` from rest, `MOVE_SPEED = 400`, `STEERING_STRENGTH = 700`:
- desired_velocity = `(283, 283)` px/s
- steering at frame 0 = `(283, 283) × 700 = (198100, 198100)` units/s² (Godot integrates with mass = 1.0 default → acceleration ≈ 198100/s²×dt = 3300 px/s in one 60Hz frame, but capped by velocity convergence — body reaches ~283 px/s within ~10 frames)
- At equilibrium, `linear_velocity ≈ desired_velocity` and steering ≈ 0.

**Boundary**: input = `Vector2.ZERO` → desired_velocity = ZERO → steering pulls velocity toward zero (deceleration via the same formula). Combined with `linear_damp = 6.0`, full stop in ~1.5s.

### Formula F2 — Knockback Impulse Application

```
J = HealthDamage.consume_knockback(self)   # Vector2, may be ZERO
if J != Vector2.ZERO:
    apply_central_impulse(J)
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Knockback impulse | `J` | Vector2 | magnitude [0, ~2000] px/s | Accumulated impulse from H&D `consume_knockback()` |

**Output Range**: applied impulse equals the consumed value exactly. No clamping in Movement (clamping is owned by Combat at impulse origin if needed). Multi-source knockbacks were already accumulated by H&D before consume.

**Worked example**: bomb knockback `(0, -1500)` + sword knockback `(400, 0)` accumulated in H&D for the same frame → `consume_knockback` returns `(400, -1500)` → `apply_central_impulse((400, -1500))` adds to current velocity in one physics step.

**Boundary**: J = ZERO → no impulse (early-exit). NaN/INF protection is at H&D's entry (per H&D Edge Case "Knockback vector with NaN/infinity"); Movement adds a defensive secondary check (Rule + Section E E6).

### Formula F3 — Combined Velocity Integration (Documentation Only)

This formula describes the resulting `linear_velocity` after the physics solver integrates one frame, given input + knockback + damping. It is **NOT implemented** — Godot's solver handles it implicitly. Documented so designers understand the interaction.

```
v(t + dt) = ( v(t) + J ) × (1 - linear_damp × dt) + (steering / mass) × dt
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Velocity at start of frame | `v(t)` | Vector2 | unbounded (capped by F4 in ACTIVE) | — |
| Knockback impulse this frame | `J` | Vector2 | typically [0, ~2000] px/s | Single-frame, from F2 |
| Linear damp | `linear_damp` | float | 6.0 (Rule 5) | — |
| Time step | `dt` | float | ~0.01667s (60Hz) | — |
| Steering force | `steering` | Vector2 | from F1 | — |
| Mass | `mass` | float (kg) | 1.0 (default) | RigidBody2D.mass |

**Reading**: knockback adds *first*, then damping attenuates *both* prior velocity AND knockback in the same step, then steering corrects toward desired_velocity. This is why knockback feels physical (it dominates instantly) but doesn't paralyse the player (steering still pulls back).

**Worked example**: `v(t) = (200, 0)`, `J = (800, 0)`, `linear_damp = 6.0`, `steering = (-100, 0)` (player pressing back), `dt = 0.0167`, mass = 1.0:
- post-impulse: `(1000, 0)`
- post-damp: `1000 × (1 − 6.0 × 0.0167) = 1000 × 0.9 = (900, 0)`
- post-steering: `(900 + (-100 × 0.0167), 0) ≈ (898.3, 0)`

→ One frame after a big knockback, the player's counter-steer barely registers — they FEEL the hit. Over 30 frames (~0.5s), damping bleeds the knockback out and steering reasserts control.

### Formula F4 — Speed Cap (ACTIVE state only)

```
if state == ACTIVE and linear_velocity.length() > V_MAX:
    linear_velocity = linear_velocity.normalized() * V_MAX
V_MAX = 400  # px/s
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Pre-cap velocity | `linear_velocity` | Vector2 | any magnitude | Velocity before cap |
| Speed cap | `V_MAX` | float (px/s) | [300, 600] (default 400) | Max speed in ACTIVE state |

**Output Range**: `linear_velocity.length() ≤ V_MAX` after cap. In `DEAD` state the cap is bypassed (corpse can be launched at any speed for comedy reads).

**Worked example**: post-knockback velocity `(1200, 0)`, ACTIVE state → clamped to `(400, 0)`. Same scenario in DEAD state → uncapped, `(1200, 0)` preserved.

**Why a cap at all**: the steering-force model can produce runaway velocity if a knockback kicks the body to 1500 px/s and the player keeps holding input in the same direction — the steering force (target 400, current 1500) pulls *backward*, but slowly. The cap is a safety to keep ACTIVE players from being launched off-screen by chained knockbacks. In DEAD state we *want* that launch.

### Formula F5 — Body-Thud Audio Velocity Gate

The `body_thud_should_play` formula gates the body-thud-on-wall SFX (per art-director Section V/A):

```
should_play = collision_relative_velocity.length() >= THUD_MIN_VELOCITY
THUD_MIN_VELOCITY = 150  # px/s
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Collision relative velocity | — | float (px/s) | 0–unbounded | Magnitude of velocity component along collision normal at contact |
| Audible threshold | `THUD_MIN_VELOCITY` | float | [50, 400] (default 150) | Minimum impact to trigger SFX |

**Output Range**: boolean. Below threshold, no audio; above, play `body_thud` SFX at the collision position with volume scaled by `min(1.0, velocity / 600)`.

**Why**: prevents micro-collision spam (a stickman shuffling along a wall would otherwise fire dozens of thuds per second). Only meaningful impacts produce audio.

## Edge Cases

### E1 — Stickman wedged against wall while pressing into it

- **If a stickman is held against a `StaticBody2D` wall with the player pressing input toward it**: Godot's solver computes a reaction normal force that cancels the steering force component along the wall's normal. Result: the stickman slides along the wall face if the input has a tangential component, or sits still if input is purely perpendicular. The capsule has Godot's default physics `margin` (0.04 px) to prevent exact coincident surfaces and micro-jitter. No special handling needed.

### E2 — Two stickmen head-on collision

- **If two stickmen at full speed close head-on**: Godot's `RigidBody2D` solver computes the bilateral impulse from both masses + restitution. Default `physics_material.bounce = 0.2` (slight bounce, not billiard, not sticky). Each gets a velocity reversal proportional to the closing speed — visually a comedic bump. Velocity components per body never become NaN. No special handling.

### E3 — Knockback arrives during an existing knockback

- **If a stickman is mid-launch from a previous knockback when a second one fires**: H&D accumulates via vector add before `consume_knockback`. Movement always sees a single net impulse per frame. Two opposite-direction knockbacks partially cancel — physically correct and readable ("I got hit from both sides"). Sequential same-direction knockbacks compound velocity → bigger launches → handled by F4 cap (in ACTIVE) or unconstrained (in DEAD).

### E4 — HP = 0 (dead stickman) input

- **If a stickman is in DEAD state and the input source provides a non-zero `input_vector`**: Movement ignores it (Rule 7 / state transition). Steering force is set to zero this frame; only knockback impulses (and damping) affect the body. The corpse continues to ragdoll until the round ends.

### E5 — Dead stickman knockback (Option C hybrid)

- **If a bomb explodes near a dead stickman (HP=0)**: Combat enumerates all `RigidBody2D` stickmen in the bomb radius and calls `Movement.apply_external_impulse(impulse)` directly on each. For live stickmen Combat ALSO calls `apply_damage(...)` (which goes through H&D). For dead stickmen only the impulse fires — H&D's `apply_damage` would silently no-op anyway. The corpse ragdolls comically. Rule 10 documents this hybrid.

### E6 — NaN / infinite velocity propagation

- **If the body somehow ends up with NaN or infinite velocity** (developer error, plugin bug, physics-step degeneracy): Movement's `_physics_process` includes a defensive guard at the top:

```gdscript
if not linear_velocity.is_finite():
    linear_velocity = Vector2.ZERO
    push_error("Movement: non-finite velocity detected — reset to zero")
```

Last-resort safety. H&D performs a similar NaN check at impulse entry. Both layers must hold for full safety.

### E7 — Four simultaneous knockbacks (bomb hits all 4)

- **If a bomb explodes in the centre of a 4-stickman scrum**: each stickman's H&D `pending_knockback` accumulates from the bomb. In the same frame, Combat calls `apply_damage` on each (live), or just `apply_external_impulse` (dead). All four `_physics_process` calls run in the same physics step. The solver resolves the 4-body collision pile-up in one integrated step. Performance: 4 × force apply + 4 × impulse apply + 4 × cap check = ~12 ops, well under budget.

### E8 — Frame-rate dependence

- **If the physics tick rate is changed from default 60Hz**: `apply_central_force` and `apply_central_impulse` both scale by `delta` internally. Damping scales with `delta`. The speed cap (F4) is a direct assignment — frame-rate-independent. The system tolerates `physics_ticks_per_second` changes without retuning, but the *feel* (how snappy steering converges) will shift. **Lock physics ticks at 60Hz for MVP** to avoid feel drift. Document in Tuning Knobs.

### E9 — Stickman in pit `Area2D`

- **If a stickman enters a pit `Area2D`**: Movement is NOT responsible. The Pit `Area2D` emits `body_entered(stickman)` to the Hazard / Danger Zone system, which calls `apply_damage` on H&D. Movement continues operating normally — the stickman has whatever velocity put them there. The pit-fall visual treatment (instakill vs animated drop) is owned by the Hazard system, not Movement.

### E10 — Browser tab loses focus during play

- **If the player tabs away during a high-speed knockback**: Web browser may throttle the tab. Godot's `_physics_process` continues at fixed step (60Hz) when in foreground; in a backgrounded tab, the engine loop slows or pauses. On return, physics resumes from where it stopped. No special Movement handling needed — Input system already handles the focus question (Input GDD Edge Case "Browser focus loss"). Auto-pause-on-focus-loss is V1 polish (Round State Machine concern).

### E11 — Stickman initialized with non-zero velocity at spawn

- **If Stickman Spawning instantiates a stickman scene that has residual `linear_velocity` from editor preview or scene reuse**: at spawn time, Stickman Spawning explicitly sets `linear_velocity = Vector2.ZERO`, `angular_velocity = 0.0`, state = `ACTIVE`. Movement does not auto-zero on instantiation — that contract is on Stickman Spawning. If violated, the stickman starts with stale momentum. Documented to enforce the spawn-time contract.

### E12 — `apply_external_impulse` called on ACTIVE stickman

- **If Combat or another system calls `Movement.apply_external_impulse(impulse)` on a live stickman**: the impulse is applied directly via `apply_central_impulse` regardless of state. This bypasses H&D's knockback channel — useful for non-damaging physics interactions (e.g., a future "wind" hazard or non-damaging shove). For MVP, this API is used only for dead-body-knockback (Rule 10 / E5). **Convention**: damaging knockback ALWAYS goes through H&D's `apply_damage` → Movement's `consume_knockback`, never directly via `apply_external_impulse`. Code review enforces this.

### E13 — Round end with stickmen mid-flight

- **If the Round State Machine signals round-end while a stickman is mid-knockback**: Movement does not handle round-end directly. RSM unloads the arena scene (per Arena/Map Loader); when the scene exits the tree, the RigidBody2D nodes are freed by Godot. No memory leak. Movement does NOT need an explicit "stop" routine — the scene tear-down handles it.

### E14 — "Stickman Stuck" emergent state

- **If a bug or rare physics state leaves a stickman embedded in a wall or another stickman**: this is a defect, not a runtime edge case. Acceptance Criterion AC-M-VQ04 sets a target of "zero stuck stickmen across a 5-match playtest session." If observed, file a bug — likely a collision shape / margin / mass configuration issue, not a Movement design flaw.

### E15 — Input source not configured

- **If a Movement node's `input_vector` is never populated by an upstream system** (developer wiring error): Movement reads its own `input_vector` field, which defaults to `Vector2.ZERO`. The stickman simply doesn't move. Detection: warning log on first `_physics_process` if `input_vector` has been zero for >2s AND state is ACTIVE (proxy for "this stickman has no controller"). Defensive, debug-build only.

## Dependencies

### Upstream (this system depends on)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Input** | Hard (player only) | `input_vector = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")` per `_physics_process` | Player Movement nodes only. Bot Movement nodes use Bot AI instead. |
| **Bot AI** | Hard (bots only) | `input_vector = bot_ai.compute_intent_vector(self)` per `_physics_process` | Same shape as Input's output. Bot AI GDD will define this contract. |
| **Health & Damage** | Hard | `consume_knockback(self) -> Vector2` per `_physics_process`; subscribes to `died(victim, killer, …)` signal | H&D owns knockback accumulation; Movement only consumes. State transition to DEAD is driven by the `died` signal. |
| **Combat / Hit Detection** | Hard (for dead-body knockback path only) | `Movement.apply_external_impulse(impulse: Vector2)` — Combat enumerates RigidBody2D in bomb radius and calls this directly | Live stickmen also receive `apply_damage`; dead receive only this. Per Rule 10. |

### Downstream (systems that depend on this one)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Stickman Spawning** | Hard (composition) | Instantiates the Movement node as part of the stickman scene; sets `linear_velocity = ZERO`, `angular_velocity = 0`, state = `ACTIVE` at spawn | Spawning does not configure tuning knobs — those are scene-defaults on the prefab. |
| **Round State Machine** | Soft | Listens to H&D `died` signal directly (NOT through Movement). RSM reads arena scene structure and unloads at round end (which frees Movement's RigidBody2D). | Movement emits no signals of its own in MVP. |
| **Audio** (body-thud SFX) | Soft | Movement detects `body_entered` collision with `WORLD` layer at relative velocity ≥ 150 px/s and calls `AudioBus.play_sfx_2d(body_thud_sfx, global_position)` | Movement is the only system that owns "body hits wall" SFX. Hit-on-stickman SFX is Combat. |
| **VFX** | Soft (V1 polish, optional MVP) | Movement may emit `velocity_threshold_crossed(velocity)` signal for VFX dust/wind effects. Not required for MVP. | Particles do not inherit wobble shader (per shader GDD). |
| **HUD** | None | No interface | HUD reads HP from H&D, weapon from Weapons. Doesn't read Movement state. |
| **Crayon Wobble Shader** | None directly | Stickman `Sprite2D` has the wobble shader assigned via `WobbleSprite.apply_to(node)` at spawn (per shader GDD); Movement does not touch shader uniforms. Combat owns the impact spike on hit. | One-way — shader is unaware of Movement. |
| **Camera / View** | None | Camera is static; Movement's position changes are not pushed to the camera. | Combat triggers screen shake (per Camera GDD), not Movement. |
| **Arena / Map Loader** | None directly | Movement reads the arena's `StaticBody2D` walls + `Area2D` hazards via collision layer/mask — composed in the arena scene, not called explicitly. | Both share the physics world; no direct API. |

### Shared Resources

- **`Movement.apply_external_impulse(impulse: Vector2) -> void`** — public method on the Movement node. Used by Combat for hazard/explosion impulses on dead stickmen (Rule 10 / E5). Live stickmen also accept this call but should normally receive impulses via `apply_damage` → `consume_knockback` chain (E12 convention).
- **`Movement.get_state() -> State`** — accessor for `ACTIVE` / `DEAD`. Used by Bot AI (don't path-find for dead bodies), Stickman Spawning (initial state), and the editor inspector for debug.
- **`Movement.input_vector: Vector2`** — public field set by Input (player) or Bot AI (bots) each `_physics_process`. Movement reads this; whoever populates is the controller.

### Cross-system constants (registry candidates)

- `movement_max_speed` (V_MAX) = 400 px/s
- `movement_steering_strength` = 700
- `movement_linear_damp` = 6.0
- `movement_angular_damp` = 4.0
- `movement_capsule_width` ≈ 60 px
- `movement_capsule_height` ≈ 90 px
- `body_thud_min_velocity` = 150 px/s (audio gate)

### Bidirectional Consistency Note

When the following GDDs are authored, they must mention Movement in their dependencies:

- **Bot AI** (not yet authored): must list Movement as Hard upstream — Bot AI populates `input_vector` for bot stickmen.
- **Combat / Hit Detection** (not yet authored): must list Movement as Hard upstream — Combat calls `apply_external_impulse` for dead-body bomb knockback (Rule 10 hybrid).
- **Stickman Spawning** (not yet authored): must list Movement as Hard composition — Spawning instantiates Movement nodes and sets initial state.
- **Round State Machine** (not yet authored): must list Movement as Soft — RSM observes H&D's `died` signal (not Movement's), but RSM owns the lifecycle that creates/destroys Movement nodes.

The systems-index already lists Movement as a dependency for Combat, Stickman Spawning, Bot AI. ✓

The Input GDD already lists Movement as Hard downstream. ✓

The Health & Damage GDD already lists Movement as Hard downstream (`consume_knockback`). ✓

The Crayon Wobble Shader GDD does NOT explicitly list Movement, but the dependency is at the Sprite2D-child level (composition via Stickman Spawning's `WobbleSprite.apply_to(node)`). No update required.

## Tuning Knobs

All Movement values must be marked **PROVISIONAL — confirmed in playtest** until Sprint 1 / Week 1 of MVP. The "Stick Fight feel" is interactive: tuning these requires a working build to play against. The defaults are starting points derived from the systems-designer + gameplay-programmer analysis, not final.

### Primary feel knobs (tune in playtest)

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| `MOVE_SPEED` (V_MAX) | float (px/s) | **400** | 240–600 | <240: traversal too slow, breaks Pillar 3 (every-10s decision pacing) | >600: too fast for the 1280×720 arena, decisions feel rushed, collision pile-ups become chaotic |
| `STEERING_STRENGTH` | float | **700** | 400–1500 | <400: input feels sluggish ("ice-skating") — body lags behind WASD intent | >1500: input feels snappy/digital, breaks the "controlled-chaotic" feel; less daylight between input and physics |
| `linear_damp` | float | **6.0** | 3.0–10.0 | <3.0: stickman slides forever after input release, knockback chains compound dangerously | >10.0: stops too abruptly, kills slide-after-knockback comedy |
| `angular_damp` | float | **4.0** | 2.0–8.0 | <2.0: stickmen spin forever, can't read who's facing where | >8.0: rotation dies too fast, knockback spin barely registers (loses Pillar 1 readability proxy) |

### Knockback-related knobs

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| `mass` (RigidBody2D) | float | **1.0** | 0.5–2.0 | <0.5: stickman feels weightless; weak weapons launch them disproportionately | >2.0: knockback feels muted; weapons need to scale damage values up |
| `physics_material.bounce` | float | **0.2** | 0.0–0.5 | 0.0: stickmen stick on collision (no rebound) | >0.5: stickmen pinball excessively; pile-ups never resolve |

### Audio-related knob

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| `THUD_MIN_VELOCITY` | float (px/s) | **150** | 50–400 | <50: every wall-shuffle plays a thud; SFX spam | >400: only catastrophic impacts produce audio; subtle bumps go silent and feel weightless |

### Locked (not knobs — change requires GDD revision)

| Locked value | Value | Reason it is locked |
|---|---|---|
| Body model | Single `RigidBody2D` capsule | Coupled to MVP scope (no joint chains, no skeletal ragdoll). Changing → V1+. |
| Capsule shape | `CapsuleShape2D` ~60×90 px | Coupled to Art Bible 3.1 silhouette + Movement collision rule. |
| Number of states | 2 (`ACTIVE`, `DEAD`) | No `STUNNED` — input-during-knockback is the design (Rule 7). |
| `physics_ticks_per_second` | 60 (Godot default) | Locked to keep tuning stable across machines. |
| `lock_rotation` | `false` | Free physics rotation is the comedy primitive (per art-director Section V/A). |
| Collision layer system | 4 layers (WORLD, STICKMAN, HAZARD_TRIGGER, WEAPON_PICKUP) | Coupled to Arena/Map Loader Rule 9 + Combat assumptions. |

### Knob Interactions

- **`MOVE_SPEED` × `STEERING_STRENGTH` jointly determine convergence**: time to reach speed from rest is approximately `1 / STEERING_STRENGTH × tuning_factor` — independent of `MOVE_SPEED`. To feel snappier, raise `STEERING_STRENGTH`. To feel faster, raise `MOVE_SPEED`.
- **`linear_damp` × knockback magnitude jointly determine knockback duration**: a 1500 px/s impulse at `linear_damp = 6.0` decays to ~10% in ~0.4s; at `linear_damp = 3.0`, ~0.8s. Combat-side weapon knockback values must be tuned together with this knob.
- **`angular_damp` × Combat's torque magnitudes jointly determine spin duration**: same shape — Combat will need to tune torque magnitudes against this damp.
- **`mass` interacts with everything**: doubling mass halves the velocity response to the same impulse. If mass changes, all knockback values must scale accordingly. Recommend keeping mass at 1.0 in MVP.

### Tuning Workflow

1. **Sprint 1 implementation** lands defaults from this GDD.
2. **Week 1 prototype playtest** (joint with Arena Loader): play 5+ matches, record subjective feel notes ("too floaty / too snappy / too heavy / right"). Adjust `STEERING_STRENGTH` and `linear_damp` first.
3. **Week 2 calibration** with Combat hooked up: tune knockback magnitudes (Combat-owned) against `linear_damp`. Set body-thud audio gate by ear.
4. **Week 3-4 polish**: lock all values. Mark this Tuning Knobs table "POST-PLAYTEST FINAL" with the playtest-validated values.

The "Stick Fight feel" cannot be specified ahead of implementation — the GDD's defaults are a starting point, the playtest is the spec.

## Visual/Audio Requirements

### Visual

**The stickman tumbles.** Full end-over-end rotation is REQUIRED, not suppressed. Per Art Bible 3.1 ("posture and ragdoll physics create the read, not anatomy"), rotation IS the primary channel for communicating knockback magnitude. A stickman spinning at ~400°/s after a bat-hit communicates "catastrophic knockback" in a way no animation system could.

**Single Sprite2D, no articulation**: the four limbs are NOT separate visual elements in MVP. The stickman is one `Sprite2D` child of the `RigidBody2D` (per art-director). Justifications:
1. Art Bible 3.1's silhouette is drawn as a unified gesture (head + body stroke + four undifferentiated limb strokes); there is no anatomical articulation to preserve.
2. Articulating limbs require a `PinJoint2D` skeleton system out of MVP scope.
3. Physics rotation of the unified body produces the limb-reading the Art Bible intends — at 45° the body reads as tilted, at 90° as horizontal ragdoll, at 180° as inverted. The silhouette does the work.

**No motion blur — banned**: the Compatibility renderer + Pillar 1 (silhouette legibility at 32px) makes motion blur fatal. The 2px outline must remain crisp at all velocities. Speed reads from frame-to-frame position delta + rotation, not blur.

**No `AnimationPlayer` walking cycle**: physics IS the animation. The stickman sprite is a single static drawing. Movement state reads as:

| Player reads | Because physics provides |
|---|---|
| "Running" | Consistent directional velocity; low angular velocity; wobble at baseline 1.0 |
| "Knocked back" | High linear velocity + high angular velocity + Combat's wobble spike 1.0→2.7→1.0 over 0.3s on the struck stickman |
| "Sliding to rest" | Decreasing velocity + angular damping; wobble returns to 1.0 |
| "Dead" | No input forces, residual physics + Combat-driven wobble dissolve 1.0→3.0 + alpha 1.0→0.0 over 0.33s |

**Sprite asset constraint**: the stickman sprite must have a closed, fully opaque 2px outline drawn inside the 4px transparent border padding required by the Crayon Wobble Shader (per shader GDD Edge Cases). The outline must never be within 4px of the sprite canvas edge or the border padding swallows it during high-intensity UV displacement.

**Subtle sway during locomotion (optional, zero-cost)**: a small `apply_torque_impulse` at the moment of input direction change can produce a "leaning" sway in the direction of acceleration. This is physics, not animation — costs nothing and reinforces the "underdog scramble" feel. Tunable via an optional `LEAN_TORQUE` constant; can be enabled in playtest if locomotion feels too rigid.

**Visual contract with Combat (separation of concerns)**: Movement does NOT trigger:
- Wobble shader spike on hit (Combat owns this)
- Hit flash / color inversion (Combat owns this)
- Death dissolve animation (Pre/Post-Round Screens owns this)
- Camera shake (Combat triggers, per Camera GDD)
- Weapon held in hand (Weapons system owns the held-weapon Sprite2D)

**Negative requirements (visual elements Movement does NOT own)**:

| Visual element | Correct owner | Why not Movement |
|---|---|---|
| Dust cloud on landing | VFX system (CPUParticles2D) | Particles stay crisp; Movement emits an optional `landed(velocity)` signal, VFX subscribes |
| Motion blur | NOBODY in MVP — banned | Compatibility renderer + silhouette legibility |
| Drop shadow under feet | Environment art (V1) | Doesn't move with ragdoll rotation; rotating shadow is incoherent |
| Speed lines | VFX system | Same — Movement emits `velocity_threshold_crossed(velocity)` signal; VFX subscribes |

> **📌 Asset Spec Flag** — The stickman sprite (per agent type) is defined in Art Bible 3.1 and 4. After this GDD is approved, run `/asset-spec system:movement` to produce per-asset visual specs (4-archetype head fill patterns, 2px outline, 4px transparent border, color per agent type per Art Bible 4.3).

### Audio

**Movement owns exactly one audio event in MVP** (per art-director's negative-requirements rule).

| Event | SFX | Trigger | Notes |
|---|---|---|---|
| **Body-thud-on-wall** (or any `WORLD`-layer collision) | Soft cartoonish "bonk" / "thud" — padded, not violent | RigidBody2D `body_entered` collision with `WORLD` layer at relative velocity ≥ `THUD_MIN_VELOCITY` (150 px/s default) | Movement detects via the `body_entered` signal; calls `AudioBus.play_sfx_2d(body_thud_sfx, global_position)`. Volume scaled by `min(1.0, velocity / 600)`. Velocity gate (Formula F5) prevents micro-collision spam. |

**Audio events Movement does NOT own**:

| Event | Owner | Note |
|---|---|---|
| Weapon hit "thwack" / "boing" | Combat | Owns the hit event |
| Death sigh / dissolve | Pre/Post-Round Screens (per Audio GDD catalogue) | Plays during death dissolve animation |
| Weapon swing whoosh | Weapons | — |
| Victory / defeat stings | Round State Machine | — |
| Footstep SFX | Not in MVP | No "ground contact" event in physics-only animation. V1 candidate if needed. |
| Airborne wind / whoosh on high velocity | Not in MVP | V1 candidate; only if playtest reveals big knockbacks feel silent. |

**Boundary rule**: Movement owns physics collisions with the *environment* (walls, arena boundary, world-layer geometry). Combat owns physics interactions *between stickmen* (hits). The body-thud SFX is the only audio event that lives clearly in Movement's domain.

## UI Requirements

This system has **no UI requirements**.

Movement is in-world physics infrastructure — it never touches a `Control` node, never owns a HUD element, never renders a player-facing UI. The HUD (system #17) reads HP from H&D, weapon from Weapons — not from Movement.

**Negative UI requirement**: per Art Bible 3.4 (UI is stable, not wobbly), any future on-screen state indicator (e.g., a "stunned" overlay if a stun mechanic is added in V1) must use a separate `CanvasLayer` and explicitly NOT receive the wobble shader. Movement does not enforce this — control manifest convention does once architecture begins.

## Acceptance Criteria

> **Note on dead-body knockback (qa-lead OQ-MOVE-01)**: resolved via Option C hybrid (Rule 10 / E5). Combat calls `Movement.apply_external_impulse(impulse)` directly on dead stickmen for hazard/explosion impulses; H&D's `apply_damage` continues to no-op on corpses. AC-M-D02 is written under this resolution.

### H1 — Functional Behavior (Logic, BLOCKING)

Test location: `tests/unit/movement/`

- **AC-M-F01 — Input W maps to upward velocity**: GIVEN player presses `W` only for one `_physics_process`, WHEN Movement reads `Input.get_vector(...)` and applies the steering force, THEN `linear_velocity.y < 0` within that frame (negative-Y = up in Godot 2D).
- **AC-M-F02 — All four cardinals map correctly**: GIVEN only `A` held → `linear_velocity.x < 0`; only `D` → `> 0`; only `S` → `linear_velocity.y > 0`. One parametric test covers all four.
- **AC-M-F03 — Knockback impulse applied with exact vector**: GIVEN `pending_knockback = Vector2(600, -900)`, WHEN Movement consumes and applies via `apply_central_impulse`, THEN the impulse vector matches `(600, -900)` ±0.001, AND `target.pending_knockback == Vector2.ZERO` after.
- **AC-M-F04 — Knockback field cleared (no double-apply)**: GIVEN `pending_knockback = Vector2(300, 0)` at frame N, WHEN frames N then N+1 process (no new knockback added), THEN frame N+1 applies `Vector2.ZERO`.
- **AC-M-F05 — Stickman decelerates to rest after input release**: GIVEN a stickman at full speed, WHEN player releases all keys, THEN `linear_velocity.length() < 5.0 px/s` within 1.5s, AND `< 1.0 px/s` within 2.5s.
- **AC-M-F06 — Free rotation: stickman spins on off-center impulse**: GIVEN an off-center impulse applied (`apply_impulse(offset, force)` with offset ≠ center), WHEN 10 frames pass, THEN `angular_velocity != 0.0`, AND no script force-resets `rotation`.
- **AC-M-F07 — Angular damping: rotation decays**: GIVEN `angular_velocity = 5.0 rad/s` set directly, WHEN 3.0s pass with no further impulses, THEN `abs(angular_velocity) < 0.2 rad/s`.
- **AC-M-F08 — Wall collision: no clipping**: GIVEN a stickman at max velocity toward a `StaticBody2D` wall, WHEN the collision occurs, THEN `global_position` does not intersect the wall's collision shape on any subsequent frame, AND `linear_velocity` is reflected/zeroed (not accumulated in-wall).
- **AC-M-F09 — Stickman-to-stickman collision**: GIVEN two stickmen on a collision course, WHEN they collide, THEN no shape overlap on subsequent frames, AND both have non-zero velocity post-collision (bounce), AND no NaN/INF in `linear_velocity`.
- **AC-M-F10 — Hazard Area2D entry: signal fires, Movement does NOT apply damage**: GIVEN a stickman enters a hazard `Area2D`, WHEN the `body_entered` signal fires, THEN the hazard's owner receives the signal, AND Movement's `_physics_process` path contains NO call to `apply_damage(...)` (verifiable by static analysis / grep).
- **AC-M-F11 — Speed cap in ACTIVE state**: GIVEN a stickman in ACTIVE state with `linear_velocity = (1200, 0)` set artificially, WHEN F4 cap runs, THEN `linear_velocity.length() == 400` (= V_MAX).
- **AC-M-F12 — Speed cap LIFTED in DEAD state**: GIVEN a stickman in DEAD state with `linear_velocity = (1200, 0)` set artificially, WHEN F4 runs, THEN `linear_velocity` remains `(1200, 0)` (uncapped).

### H2 — Death Behavior (Integration, BLOCKING)

Test location: `tests/integration/movement/death/`

- **AC-M-D01 — Dead stickman ignores player input**: GIVEN a stickman with `current_hp == 0` (state == DEAD), WHEN player holds `W/A/S/D`, THEN `linear_velocity` does not increase in the input direction (steering force = ZERO this frame), AND `linear_velocity` may continue to decay via `linear_damp`.
- **AC-M-D02 — Dead stickman receives knockback via `apply_external_impulse`** (Option C resolution): GIVEN a stickman with `current_hp == 0`, WHEN `Movement.apply_external_impulse(Vector2(800, 0))` is called (e.g., by Combat for a bomb explosion), THEN `linear_velocity` changes by approximately +800 px/s on the X axis (corpse moves).
- **AC-M-D03 — Dead stickman's H&D apply_damage path remains a no-op**: GIVEN a stickman with `current_hp == 0`, WHEN `H&D.apply_damage(target, 50, BODY, Vector2(800, 0))` is called, THEN per H&D Edge Case "Damage to a dead stickman", no HP change, no `pending_knockback` update, no `died` re-fire. Movement does NOT receive a knockback via `consume_knockback` from this call. This validates the Option C separation.
- **AC-M-D04 — Dead stickman triggers hazard Area2D signals**: GIVEN a corpse `RigidBody2D` lying in or entering a hazard `Area2D`, WHEN physics processes, THEN the Area2D's `body_entered` fires (physics still active), AND any subsequent `apply_damage` from the hazard is no-opped by H&D, AND no second `died` signal fires.
- **AC-M-D05 — State transition preserves velocity**: GIVEN a stickman is mid-motion (`linear_velocity.length() > 100`) when H&D emits `died(victim=self, …)`, WHEN Movement transitions ACTIVE → DEAD, THEN `linear_velocity` is preserved (not zeroed by Movement), AND `angular_velocity` is preserved (not zeroed), AND physics continues simulating the corpse's momentum.

### H3 — Edge Cases (Logic, BLOCKING)

- **AC-M-E01 — Wall-press: no infinite force pile-up**: GIVEN a stickman held against a wall with input continuously pressing into it, WHEN 120 frames (2s) pass, THEN `linear_velocity.length() <= V_MAX × 1.1`, AND no clipping through the wall.
- **AC-M-E02 — Two stickmen collision: no NaN, no embedding**: GIVEN two stickmen initialized at the same `global_position`, WHEN 5 frames of physics resolve, THEN neither has NaN/INF in velocity, AND collision shapes do not overlap by frame 5.
- **AC-M-E03 — Four simultaneous knockbacks: correctness**: GIVEN four `apply_damage` calls add knockbacks to the same stickman in one frame (vectors sum to known total), WHEN Movement consumes, THEN the consumed vector equals the sum ±0.001, AND `pending_knockback == ZERO` after.
- **AC-M-E04 — Four simultaneous knockbacks on 4 stickmen: no crash**: GIVEN one bomb produces 16 knockback events (4 per stickman) in one frame, WHEN the frame completes, THEN no GDScript error, no engine crash, no assertion failure.
- **AC-M-E05 — NaN velocity protection**: GIVEN `linear_velocity` artificially set to a non-finite value, WHEN Movement's `_physics_process` runs, THEN the defensive guard fires, `linear_velocity` is reset to `ZERO`, and an error is logged.

### H4 — Performance (Mixed)

- **AC-M-P01 — 60 fps with 4 stickmen in browser** (Integration, manual smoke): GIVEN 4 active stickmen, all collision layers enabled, all hazards active, WHEN the scene runs for 10s in Web export on integrated-GPU mid-range hardware (Chrome/Firefox), THEN frame rate ≥ 60 fps sustained, AND no single frame > 33ms (2× budget). Evidence: `production/qa/smoke-[date].md` with browser DevTools profile.
- **AC-M-P02 — `_physics_process` budget per stickman ≤ 0.05ms** (Logic, headless): GIVEN one stickman running its full `_physics_process` (input read, knockback consume, force apply, cap), WHEN profiled headless over 600 frames, THEN average time ≤ 0.05ms, worst-case spike ≤ 0.2ms.
- **AC-M-P03 — No per-frame allocations in hot path** (Logic, static analysis + profile): GIVEN Movement running for 300 consecutive frames, WHEN Godot profiler monitors heap allocations, THEN zero new objects allocated in `_physics_process`. AND code uses `&"move_left"` etc. (StringName, no per-frame string allocation per Input GDD AC contract).

### H5 — Cross-System Integration (Integration, BLOCKING)

Test location: `tests/integration/movement/`

- **AC-M-I01 — Knockback consumed correctly**: GIVEN Combat applies knockback at frame N via `apply_damage(...)`, WHEN Movement processes frame N, THEN `target.pending_knockback == ZERO` is observable post-frame-N by other systems, AND a fresh knockback at frame N+1 is applied independently.
- **AC-M-I02 — Death event coordination**: GIVEN a stickman is mid-motion (non-zero velocity) when H&D emits `died`, WHEN Movement's `died` handler runs, THEN `linear_velocity` and `angular_velocity` are preserved, and physics continues.
- **AC-M-I03 — Input read with StringName** (static analysis): GIVEN Movement's `_physics_process`, WHEN code review or grep inspects the script, THEN all action names use `StringName` (`&"move_left"` etc.), AND no bare-string form (`"move_left"`) appears in any per-frame path.
- **AC-M-I04 — Player and bot use the same Movement code**: GIVEN a player Movement node and a bot Movement node (same scene tree shape), WHEN both run `_physics_process` with `input_vector` of the same value, THEN both produce identical resulting forces and impulses (verifiable by reading `linear_velocity` after one frame).

### H6 — Visual Quality (Advisory, ADVISORY GATE)

Evidence: screenshot or video clip + lead sign-off in `production/qa/evidence/`.

- **AC-M-VQ01 — Ragdoll feel: rest after input release** (proxy + sign-off): GIVEN a stickman at full speed with input released, WHEN 1.5s elapse, THEN `linear_velocity.length() < 5.0 px/s`. Lead records subjective feel ("natural / floaty / sticky") on a 3-point scale.
- **AC-M-VQ02 — Knockback reaction: stickman visibly "flies"**: GIVEN a knockback impulse magnitude ≥ 800 px/s, WHEN recorded at 60fps, THEN displacement ≥ 80 px within 30 frames (0.5s). Sign-off: clip in `production/qa/evidence/movement-knockback-feel.mp4`.
- **AC-M-VQ03 — Spin on off-center impact**: GIVEN an off-center impulse, WHEN the stickman is in motion, THEN `abs(angular_velocity) > 1.0 rad/s` AND lead judges "the stickman tumbled" in the recording.
- **AC-M-VQ04 — "Stick Fight feel" composite (per playtest)**: across a 5-match playtest session, target three proxies — average knockback displacement ≥ 60 px per hit, average time-in-motion (linear_velocity > 10 px/s) ≥ 40% of round duration, zero "stickman stuck" incidents. Document in `production/qa/playtest-[date].md`.

### Story Classification

| AC Group | Story Type | Gate Level | Test location |
|---|---|---|---|
| H1 (Functional Behavior) | Logic | BLOCKING | `tests/unit/movement/` |
| H2 (Death Behavior) | Integration | BLOCKING | `tests/integration/movement/death/` |
| H3 (Edge Cases) | Logic | BLOCKING | `tests/unit/movement/edge_cases_test.gd` |
| H4 (Performance) | Mixed (P02-P03 BLOCKING, P01 ADVISORY manual) | per-criterion | `tests/integration/movement/performance_test.gd` + smoke |
| H5 (Cross-System Integration) | Integration | BLOCKING | `tests/integration/movement/` |
| H6 (Visual Quality) | Visual/Feel | ADVISORY | `production/qa/evidence/` |

H1–H5 BLOCKING criteria must pass before this story is marked Done. H6 ADVISORY criteria block shipping the "Stick Fight feel" but do not block technical completion.

### QA Notes

- **Tuning values are PROVISIONAL** until Sprint 1 / Week 1 playtest. AC values that depend on tuning (e.g., 1.5s deceleration in F05) are tested against the *current* tuning at the time of test execution. If tuning changes, ACs are re-validated.
- **Visual quality criteria require human judgment** — there is no automated proxy for "feels like Stick Fight." The composite metrics in AC-M-VQ04 give measurable directional signals.
- **Headless tests do not test the full Web target**: AC-M-P01 must be performed manually on a real browser session on minimum-spec hardware. Headless covers correctness, not feel/perf.

## Open Questions

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-1 | Are `MOVE_SPEED = 400`, `STEERING_STRENGTH = 700`, `linear_damp = 6.0`, `angular_damp = 4.0` actually right for "Stick Fight feel"? Defaults are systems-designer + gameplay-programmer derivations on paper. Only playtest confirms. | game-designer + playtest | Sprint 1 / Week 1 prototype playtest with `/prototype movement-arena`. Adjust by ear. Mark final values in `Tuning Knobs`. | Sprint 1 Week 1 |
| OQ-2 | Is the "no artificial stun state" model (Rule 7, gameplay-programmer recommendation) correct, OR will playtest reveal that brief input suppression is necessary for big knockbacks to feel impactful? | game-designer + gameplay-programmer + playtest | A/B test in Week 2 if first playtest reveals "I don't feel the hit". If yes, add a `STUNNED` state with `STUN_DURATION ≈ 0.2s`. Re-tune accordingly. | Sprint 1 Week 2 |
| OQ-3 | Will 4 RigidBody2D + 4 stickmen-stickmen collisions + Area2D triggers actually hold 60 fps on integrated GPU in Chrome? gameplay-programmer says yes; technical-artist flagged shader perf as the larger risk. Movement physics is "trivially small" per the analysis, but unverified on the actual Web build. | gameplay-programmer | Joint prototype with Arena Loader (`/prototype movement-arena`) — measure frame time with all 4 stickmen active and bombs detonating. | Sprint 1 Week 1 |
| OQ-4 | Should `THUD_MIN_VELOCITY = 150 px/s` produce SFX spam during normal play (stickmen brushing walls)? Untested without audio assets. | sound-designer + playtest | Try in Week 2 with placeholder thud SFX. If spammy, raise to 250–300. | Sprint 1 Week 2 |
| OQ-5 | The `LEAN_TORQUE` optional sway during input direction change — enable in MVP or defer? It costs almost nothing but might add jitter on rapid input changes. | gameplay-programmer + playtest | Implement disabled-by-default; enable in Week 2 if locomotion feels too rigid. | Sprint 1 Week 2 |
| OQ-6 | The `Movement.apply_external_impulse()` API for dead-body knockback (Option C, Rule 10): is "Combat enumerates RigidBody2D in bomb radius and calls this directly" the cleanest pattern, or should there be a hazard-event broadcast that Movement listens to? | systems-designer + gameplay-programmer | Resolved during Combat GDD authoring. Until then, MVP uses the direct-call pattern. | Combat GDD authoring (next system) |
| OQ-7 | If a future weapon class needs to KNOCK A LIVE STICKMAN WITHOUT DAMAGE (e.g., a "shove" weapon), should it use `apply_external_impulse` (bypassing H&D) or extend `apply_damage` to support `base_damage = 0` with a knockback? | game-designer | V1 weapons design. MVP weapons all damage on hit. Document for V1. | V1 weapons design |
| OQ-8 | Browser tab background-throttling: should Round State Machine auto-pause on focus loss to prevent ragdoll state going stale during throttle? Out of MVP scope but flagged from Movement E10. | game-designer + RSM GDD author | RSM GDD authoring. Defer to V1 polish if not addressed during MVP. | RSM GDD or V1 |
