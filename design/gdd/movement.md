# Movement (Ragdoll Physics)

> **Status**: In Design (revised 2026-07-05 — review blockers resolved, pending re-review)
> **Author**: Francesco Guidieri + game-designer (orchestrator) + systems-designer + gameplay-programmer + technical-artist + art-director (specialists per section)
> **Last Updated**: 2026-07-05 (physics model revised per ADR-0001 + prototype validation 2026-05-17)
> **Implements Pillar**: Caos Leggibile (Pillar 1) — primary; Round Veloci, Decisioni Grosse (Pillar 3) — supporting
> **System Layer**: Core Domain
> **Priority Tier**: MVP

## Overview

The **Movement (Ragdoll Physics)** system is the physics-driven motion layer for every stickman in Stickbrawl Arena. It reads movement intent from the **Input** system (player) or **Bot AI** (the 3 bots) — both expose the same `input_vector: Vector2` interface — and translates it into a per-frame velocity-lerp steering update on a single `RigidBody2D` per stickman each `_physics_process` (60Hz, per ADR-0001). It also reads accumulated knockback from **Health & Damage** via `consume_knockback()` each frame and applies it as a one-shot impulse. There is no walking animation system: physics IS the animation, and the Crayon Wobble Shader is the squash/stretch. The same Movement node is used by both player and bots — only the input source differs. Mechanically, this is the system that makes the game feel like *Stick Fight: The Game*: a single capsule body per stickman, velocity-steering input, free physical rotation (full ragdoll spin), no artificial stun state, and physics-driven tumbling that reads as comedy because of the wobble shader and the proportional angular response.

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
- **Pillar 3 (Round Veloci, Decisioni Grosse) — supporting**: traversal speed (MOVE_SPEED = 400 px/s) is calibrated to keep pace with the every-10-seconds decision cadence on a 1280×720 arena.

### Design Test

> **"If we replaced the ragdoll physics with rigid character-controller motion, would the player still tell their friend about the kill they just got?"**

If yes, the physics isn't pulling its weight. If no, we know the simulation is doing its emotional job — turning every kill into a small narrative.

## Detailed Design

### Core Rules

**Rule 1 — Body Model: Single RigidBody2D Capsule (MVP scope)**

Each stickman is a single `RigidBody2D` node with one `CapsuleShape2D` (~60×90 px). NOT a chain of joints — no `PinJoint2D` skeletal ragdoll in MVP. Stick Fight: The Game uses exactly this model: capsule physics body, sprite parented on top, "ragdoll feel" comes from rotation spin + velocity accumulation, not from articulated limbs. True skeletal ragdolls would multiply collision pair checks, risk jitter under high impulse, and offer no gameplay-meaningful improvement for top-down 2D. **V1 may consider articulated limbs; not MVP.**

**Body configuration (Locked)**: `gravity_scale = 0.0` — REQUIRED. This is a top-down 2D game: Godot 4's default `gravity_scale = 1.0` applies 980 px/s² downward and the body falls off-screen (prototype-confirmed 2026-05-17). Set on the stickman scene root; listed in the Locked tuning table.

The visible stickman `Sprite2D` is a child of the `RigidBody2D`. The body rotates freely (Rule 4); the sprite rotates with it (one unified silhouette per Art Bible 3.1). **Note (OQ-10, resolved 2026-07-05)**: the `movement-arena` prototype (May) had observed children of `PhysicsBody2D` not rendering under Compatibility on NVIDIA OpenGL and worked around it with a *sibling* visual. The minimal repro on 2026-07-05 (same GPU, driver 596.08, Godot 4.6.2) did NOT reproduce — child visuals render correctly. The child-visual structure above is viable; keep the sibling-sync pattern as a known fallback if the issue reappears on other drivers.

**Rule 2 — Movement Application: Velocity-Lerp Steering Pattern (Revised 2026-07-05, ADR-0001)**

On each `_physics_process(delta)`, **ACTIVE state only**:

```gdscript
var desired_velocity := input_vector * MOVE_SPEED   # input_vector ∈ [-1,1]² (Input or Bot AI)
var alpha := minf(STEERING_STRENGTH * delta, 1.0)
linear_velocity = linear_velocity.lerp(desired_velocity, alpha)
```

> **Why the previous steering-force model was replaced**: the original
> `apply_central_force((desired − current) × 700)` is the explicit-Euler integration of the
> steering equation and diverges when `K·dt > 2`. At 60Hz, `K·dt = 700 × 0.0167 ≈ 11.7` —
> Δv ≈ 3300 px/s in a single frame; the body shoots off-screen in ~2 frames. Confirmed and
> fixed by the `movement-arena` prototype (2026-05-17), which validated the lerp model above
> with `STEERING_STRENGTH = 10`. Full decision record: ADR-0001.

Rationale for the lerp (per ADR-0001):

- The lerp is the **unconditionally stable discrete integrator of the same steering intent**: `v += (desired − v) × min(K·dt, 1)` converges for any K and dt. Force-model and lerp express the same design ("velocity converges toward input intent"); only the lerp survives 60Hz integration at useful stiffness.
- Full direct assignment (`linear_velocity = desired`) snaps and cancels knockback the same frame → kills the ragdoll feel. The lerp is a *partial* assignment (α ≈ 0.167/frame at defaults): a knockback impulse survives as a decaying envelope over ~0.1–0.25s instead of being erased (see F3, Rule 7). Input AND knockback still coexist in the same velocity space.
- `apply_central_impulse(input)` per frame ice-skates (no correction at rest); pure drive force cannot hold a target speed without retuning. Both rejected, as before.
- The player guides; physics drives — the "controlled-chaotic" feel is preserved (prototype user assessment: "all OK", zero tuning iterations needed).

`STEERING_STRENGTH = 10` (unit: **lerp rate per second** — fraction of the velocity gap closed per frame ≈ K·dt) puts time-to-90%-of-target at ~12 frames (~0.2s) — responsive without snappy. Prototype-validated range 8–15 (5 = sluggish, 10 = responsive, 15 = snappy, 25 ≈ instant).

In **DEAD state the lerp is skipped entirely** — NOT lerped toward zero (a corpse must not brake itself). Only damping and impulses affect a corpse (E4, Rule 6).

**Rule 3 — Knockback Application: Single-Frame Impulse**

On each `_physics_process`, **after** the steering lerp (never before — the impulse must land un-attenuated on its first frame):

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

- Under the lerp model, input release decelerates via lerp-toward-zero AND damping combined: the stickman settles in roughly 0.25–0.4s (prototype-observed "natural slide-to-stop"). Crisp, not floaty.
- In DEAD state the lerp is skipped (Rule 2 / E4), so damping is the ONLY decay on corpse motion — a corpse launched at 2400 px/s slides ~400 px before settling (≈ J / linear_damp, predicted). Corpse launches travel ~3.3× farther than measured live shoves for the same impulse: death reads as spectacle, on purpose (Rule 6).
- For live stickmen, damping combines with the lerp into the knockback decay envelope (F3): shove distance ≈ J/20 at defaults (measured 2026-07-05) — the bigger the impulse, the longer and farther the slide, with perfectly linear scaling. Knockback magnitude remains the differentiator (Pillar 2).
- Note: because damping opposes the lerp each solver step, effective cruise speed under steady input sits somewhat below `MOVE_SPEED`. The prototype validated the *feel* with this interaction included; exact cruise speed is measured in playtest, not specified.

A two-regime damping model (high during input, low during ragdoll) was considered (systems-designer proposal) but rejected because the no-stun model (Rule 7) means there is no clean "ragdolled" state to switch on. Single regime keeps the system simple.

**Rule 6 — Speed Governance: Soft Convergence, No Hard Clamp (Revised 2026-07-05, ADR-0001)**

There is **no hard velocity clamp** in any state. Speed is governed by the lerp itself:

- **Input-driven speed** cannot exceed `MOVE_SPEED` — `desired_velocity` has magnitude ≤ `MOVE_SPEED` and the lerp only ever pulls velocity *toward* it.
- **Knockback overspeed** is temporary by construction: any velocity above the input envelope decays geometrically at ~25%/frame (lerp α ≈ 0.167 + damping), returning under `MOVE_SPEED` within ~0.1–0.25s depending on impulse size. Chained knockbacks cannot run away — each frame removes a fixed *fraction* of the excess, so they converge instead of compounding.
- **DEAD state**: the lerp is skipped (Rule 2 / E4), so corpse knockback is unconstrained except by `linear_damp` — corpses fly ~3.3× farther than live stickmen for the same impulse (measured live J/20 vs predicted corpse J/6). Death launches read bigger, on purpose.

The previous revision hard-clamped ACTIVE velocity to `V_MAX = 400` each frame. **Removed** (ADR-0001): with the lerp model the clamp is redundant as a safety (the lerp already bounds input-driven speed and bleeds overspeed) and harmful to Pillar 2 — it erased the difference between an 800 and a 2400 px/s knockback within one frame, making all weapons feel identical to a live target. Walls bound the arena; nothing can leave the play space. `V_MAX` no longer exists as a constant; `MOVE_SPEED` is the single speed constant.

**Rule 7 — No Artificial Stun State (input-during-knockback is preserved)**

Player input is NEVER suppressed by knockback. The lerp model handles "feeling stunned" naturally: when knockback applies a 1200 px/s impulse and `MOVE_SPEED` is 400 px/s, the ratio is 3:1 — the impulse dominates the velocity for ~0.1–0.25s while lerp + damping bleed it out, but the player can steer through it the whole time; their input meaningfully bends the trajectory even mid-launch. This matches Stick Fight's feel and avoids the fragility of explicit stun states (which interact badly with stun-during-stun, feel laggy rather than physical, and require extra state machine complexity). The knockback-feel window at final tuning is validated in the `combat-vertical-slice` prototype (OQ-2 / OQ-9).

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

> **Layer 5 (`WEAPON_HITBOX`)**: Combat / Hit Detection extends this table with layer 5 for weapon hitboxes — see `combat-hit-detection.md` Rule 10 for the mask-matrix additions (resolves Combat OQ-COM-10). The four layers above remain Movement-owned and locked; layer 5 is Combat-owned.

**Rule 10 — Hazard-Driven Knockback for Dead Bodies (Option C, hybrid)**

Health & Damage's `apply_damage()` silently ignores damage on a dead stickman (per H&D Edge Case "Damage to a dead stickman") — this is correct: corpses do not take damage. But corpses CAN react to physics impulses (e.g., a bomb explosion launching them).

**Resolution**: Movement **independently** subscribes to nearby explosion / hazard `Area2D` events when needed and applies impulses directly to its `RigidBody2D`, bypassing H&D. The contract:

- H&D owns damage state. Damage flows through `apply_damage`.
- Movement owns physics impulse application on the body. For dead stickmen, Movement receives impulses from hazard sources via a separate API (e.g., `Movement.apply_external_impulse(impulse)`) and applies them regardless of HP state.

For MVP this only matters for bombs (the only AOE source). Combat triggers `apply_central_impulse` directly on every stickman in the bomb radius, alive or dead. Live stickmen also receive damage via `apply_damage`; dead stickmen receive only the impulse. Documented in **Edge Cases E5**.

### States and Transitions

| State | Description | Entry trigger | Exit trigger |
|---|---|---|---|
| `ACTIVE` | Alive, accepts input; speed governed by lerp convergence (Rule 6) | Spawn (default) | `died` signal from H&D |
| `DEAD` | HP=0; ignores `input_vector`; steering lerp skipped entirely; still receives knockback impulses (damping-only decay) | H&D emits `died(victim=self, …)` | Round end (scene unload) |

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

### Formula F1 — Velocity-Lerp Steering (Revised 2026-07-05, ADR-0001)

The `movement_steering_force` registry formula (name retained for registry continuity) is defined as:

```
desired_velocity = input_vector * MOVE_SPEED
alpha            = min(STEERING_STRENGTH * delta, 1.0)
linear_velocity  = linear_velocity.lerp(desired_velocity, alpha)
```

Applied in ACTIVE state only; skipped entirely in DEAD (Rule 2).

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Input intent | `input_vector` | Vector2 | magnitude [0.0, 1.0] | Normalised intent from Input system or Bot AI |
| Move speed (target) | `MOVE_SPEED` | float (px/s) | [240, 600] (default 400) | Target velocity magnitude under steady input; soft speed bound |
| Steering rate | `STEERING_STRENGTH` | float (1/s) | [8, 15] (default 10) | Lerp rate per second — fraction of the velocity gap closed per frame ≈ K·dt (0.167 at defaults) |
| Time step | `delta` | float (s) | ~0.0167 (60Hz) | Physics tick |
| Current velocity | `linear_velocity` | Vector2 | unbounded (overspeed decays per Rule 6) | Body's current linear velocity — read AND written by the lerp |

**Output Range**: input-driven `linear_velocity` magnitude ∈ [0, MOVE_SPEED]; knockback may push it above temporarily (decays geometrically, Rule 6 / F3). Time to converge from rest to 90% of target ≈ `ln(10) / STEERING_STRENGTH` ≈ 0.23s ≈ 12–14 frames at defaults — responsive without snappy.

**Worked example**: input WASD diagonal `(0.707, 0.707)` from rest, `MOVE_SPEED = 400`, `STEERING_STRENGTH = 10`, `delta = 1/60`:
- desired_velocity = `(283, 283)` px/s; α = min(10 × 0.0167, 1.0) = 0.167
- frame 1: `lerp((0,0), (283,283), 0.167)` = `(47, 47)` px/s
- frame 2: `(47,47) + ((283,283) − (47,47)) × 0.167` ≈ `(86, 86)` px/s (damping slightly reduces each step)
- ~90% of target (≈ `(255, 255)`) reached by frame ~13 (~0.21s); at equilibrium `linear_velocity` cruises just below `desired_velocity` (lerp vs damping balance, Rule 5).

**Boundary**: input = `Vector2.ZERO` → desired_velocity = ZERO → the lerp decelerates toward zero at the same rate. Combined with `linear_damp = 6.0`, full stop in ~0.25–0.4s (prototype-observed "natural slide-to-stop").

**Stability**: the `min(K·delta, 1.0)` clamp makes the formula unconditionally stable for any `STEERING_STRENGTH` or tick rate. The previous force-model formulation (`apply_central_force((desired − current) × 700)`) diverged at 60Hz (K·dt ≈ 11.7 → Δv ≈ 3300 px/s in one frame) and was retired by ADR-0001 after prototype confirmation.

### Formula F2 — Knockback Impulse Application

```
J = HealthDamage.consume_knockback(self)   # Vector2, may be ZERO
if J != Vector2.ZERO:
    apply_central_impulse(J)
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Knockback impulse | `J` | Vector2 | magnitude [0, ~2400] px/s | Accumulated impulse from H&D `consume_knockback()` — roster max ≈ 2400 (bomb K_max, banana headshot per Weapons GDD) |

**Output Range**: applied impulse equals the consumed value exactly. No clamping in Movement (clamping is owned by Combat at impulse origin if needed). Multi-source knockbacks were already accumulated by H&D before consume.

**Worked example**: bomb knockback `(0, -1500)` + sword knockback `(400, 0)` accumulated in H&D for the same frame → `consume_knockback` returns `(400, -1500)` → `apply_central_impulse((400, -1500))` adds to current velocity in one physics step.

**Boundary**: J = ZERO → no impulse (early-exit). NaN/INF protection is at H&D's entry (per H&D Edge Case "Knockback vector with NaN/infinity"); Movement adds a defensive secondary check (Rule + Section E E6).

### Formula F3 — Combined Velocity Integration (Documentation Only; Revised 2026-07-05)

This formula describes the resulting `linear_velocity` after one frame, given input + knockback + damping under the lerp model. It is **NOT implemented as such** — Godot's solver handles damping; Movement's script applies the lerp (F1) and the impulse (F2). Documented so designers understand the interaction.

```
v(t + dt) ≈ lerp( ( v(t) + J ) × (1 − linear_damp × dt),
                  desired_velocity,
                  min(STEERING_STRENGTH × dt, 1) )
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Velocity at start of frame | `v(t)` | Vector2 | unbounded (overspeed decays per Rule 6) | — |
| Knockback impulse this frame | `J` | Vector2 | typically [0, ~2400] px/s | Single-frame, from F2 |
| Linear damp | `linear_damp` | float | 6.0 (Rule 5) | — |
| Time step | `dt` | float | ~0.01667s (60Hz) | — |
| Steering rate | `STEERING_STRENGTH` | float (1/s) | 10 (F1) | — |
| Input target | `desired_velocity` | Vector2 | magnitude ≤ MOVE_SPEED | from F1; treated as ZERO in DEAD (lerp skipped entirely) |

**Reading**: knockback adds *first*; damping attenuates everything; the lerp then pulls a fixed fraction (~16.7%/frame at defaults) back toward the input target. Knockback dominates instantly but the *excess* velocity above the input envelope loses ~25%/frame (lerp + damping combined) — ~85% gone in 0.12s, ~98% in 0.25s.

**Designer rule of thumb — knockback displacement**: the continuous approximation is `J / (STEERING_STRENGTH + linear_damp)` = J/16 px at defaults; **measured (prototype validation run 2026-07-05) it lands at a consistent 0.79× of that → use `J/20` for tuning**: J = 800 → ~40 px (measured 39); J = 1200 → ~60 px (measured 59); J = 2400 (roster max) → ~120 px (measured 119). The 0.79 factor is the 60Hz discretization of the decay (per-frame retention 0.75), identical across magnitudes — scaling is perfectly linear. For **corpses** (lerp skipped) ≈ `J / linear_damp` = J/6 px → ~3.3× farther than measured live shove (prediction only — corpse path not yet measured, no DEAD state in prototype). Combat's knockback magnitudes MUST be tuned against both knobs (see Knob Interactions); envelope adequacy for Pillar 2 is validated in `combat-vertical-slice` (OQ-9).

**Worked example**: `v(t) = (200, 0)`, `J = (800, 0)`, `desired_velocity = (−400, 0)` (player pressing back), `linear_damp = 6.0`, `STEERING_STRENGTH = 10`, `dt = 0.0167`:
- post-impulse: `(1000, 0)`
- post-damp: `1000 × (1 − 6.0 × 0.0167) = 1000 × 0.9 = (900, 0)`
- post-lerp (α = 0.167): `900 + (−400 − 900) × 0.167 ≈ (683, 0)`

→ One frame after a big knockback the player is still moving at ~683 px/s *against* their input — they FEEL the hit. Within ~4 frames the velocity re-enters the input envelope and the counter-steer owns the trajectory again (~0.07s to re-entry, ~0.25s to full reversal).

### Formula F4 — Speed Cap (REMOVED 2026-07-05, ADR-0001)

The previous revision hard-clamped ACTIVE-state velocity to `V_MAX = 400` px/s every frame. **Removed.** Under the velocity-lerp model (F1):

- input-driven speed is already bounded by `MOVE_SPEED` (the lerp target has magnitude ≤ MOVE_SPEED);
- knockback overspeed self-corrects geometrically (~25% of the excess removed per frame — see F3) instead of being erased in a single frame;
- the clamp destroyed weapon-knockback differentiation on live targets (an 800 and a 2400 px/s impulse both became 400 px/s after one frame), violating Pillar 2.

The runaway-velocity scenario the cap guarded against cannot occur under the lerp: each frame removes a fixed *fraction* of any excess, so chained knockbacks converge instead of compounding (E3). `V_MAX` no longer exists as a constant — `MOVE_SPEED` is the single speed constant (registry `movement_max_speed` documents it as the soft speed bound). Formula slot retained to avoid renumbering F5 references.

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

- **If a stickman is held against a `StaticBody2D` wall with the player pressing input toward it**: the lerp (F1) sets a velocity into the wall; Godot's contact solver removes the component along the wall's normal each step (prototype-confirmed: clean wall collisions, 0 clipping). Result: the stickman slides along the wall face if the input has a tangential component, or sits still if input is purely perpendicular. The capsule has Godot's default physics `margin` (0.04 px) to prevent exact coincident surfaces and micro-jitter. No special handling needed.

### E2 — Two stickmen head-on collision

- **If two stickmen at full speed close head-on**: Godot's `RigidBody2D` solver computes the bilateral impulse from both masses + restitution. Default `physics_material.bounce = 0.2` (slight bounce, not billiard, not sticky). Each gets a velocity reversal proportional to the closing speed — visually a comedic bump. Velocity components per body never become NaN. No special handling.

### E3 — Knockback arrives during an existing knockback

- **If a stickman is mid-launch from a previous knockback when a second one fires**: H&D accumulates via vector add before `consume_knockback`. Movement always sees a single net impulse per frame. Two opposite-direction knockbacks partially cancel — physically correct and readable ("I got hit from both sides"). Sequential same-direction knockbacks compound velocity → bigger launches → the excess decays geometrically via the lerp + damping (in ACTIVE, Rule 6) or persists longer under damping alone (in DEAD).

### E4 — HP = 0 (dead stickman) input

- **If a stickman is in DEAD state and the input source provides a non-zero `input_vector`**: Movement ignores it (Rule 7 / state transition). The velocity lerp is **skipped entirely** — NOT lerped toward zero, which would brake the corpse unnaturally fast and kill the comedy launch. Only knockback impulses (and damping) affect the body. The corpse continues to ragdoll until the round ends.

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

- **If the physics tick rate is changed from default 60Hz**: the lerp alpha `min(STEERING_STRENGTH × delta, 1.0)` scales with `delta`, so convergence *rate* is tick-rate-independent to first order; `apply_central_impulse` and damping behave as before. The system tolerates `physics_ticks_per_second` changes without retuning, but the *feel* (discretization of the decay envelope) will shift slightly. **Lock physics ticks at 60Hz for MVP** to avoid feel drift. Document in Tuning Knobs.

### E9 — Stickman in pit `Area2D`

- **If a stickman enters a pit `Area2D`**: Movement is NOT responsible. The Pit `Area2D` emits `body_entered(stickman)` to the Hazard / Danger Zone system, which calls `apply_damage` on H&D. Movement continues operating normally — the stickman has whatever velocity put them there. The pit-fall visual treatment (instakill vs animated drop) is owned by the Hazard system, not Movement.

### E10 — Browser tab loses focus during play

- **If the player tabs away during a high-speed knockback**: Web browser may throttle the tab. Godot's `_physics_process` continues at fixed step (60Hz) when in foreground; in a backgrounded tab, the engine loop slows or pauses. On return, physics resumes from where it stopped. No special Movement handling needed — Input system already handles the focus question (Input GDD Edge Case "Browser focus loss"). Auto-pause-on-focus-loss is V1 polish (Round State Machine concern).

### E11 — Stickman initialized with non-zero velocity at spawn

- **If Stickman Spawning instantiates a stickman scene that has residual `linear_velocity` from editor preview or scene reuse**: at spawn time, Stickman Spawning explicitly sets `linear_velocity = Vector2.ZERO`, `angular_velocity = 0.0`, state = `ACTIVE`. Movement does not auto-zero on instantiation — that contract is on Stickman Spawning. If violated, the stickman starts with stale momentum. Documented to enforce the spawn-time contract.

  **Reset/teleport pattern (prototype-validated, 2026-05-17)**: any teleport of an active `RigidBody2D` (spawn placement, round reset) MUST use the freeze pattern — `freeze = true` → set `global_position` / `linear_velocity = Vector2.ZERO` / `angular_velocity = 0.0` → `call_deferred(&"_unfreeze")`. Direct `global_position` assignment on an unfrozen body conflicts with the physics step (the solver may overwrite or fight the move). Stickman Spawning owns this pattern at spawn; documented here until the Stickman Spawning GDD is authored.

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

- `movement_max_speed` (MOVE_SPEED) = 400 px/s — lerp target; soft speed bound (no hard clamp, ADR-0001)
- `movement_steering_strength` = 10 (lerp rate per second — revised from 700 force-coefficient semantics, ADR-0001)
- `movement_linear_damp` = 6.0
- `movement_angular_damp` = 4.0
- `movement_gravity_scale` = 0.0 (Locked — top-down 2D)
- `movement_capsule_width` ≈ 60 px
- `movement_capsule_height` ≈ 90 px
- `body_thud_min_velocity` = 150 px/s (audio gate)

### Bidirectional Consistency Note

When the following GDDs are authored, they must mention Movement in their dependencies:

- **Bot AI** (not yet authored): must list Movement as Hard upstream — Bot AI populates `input_vector` for bot stickmen.
- **Combat / Hit Detection** (✅ authored 2026-05-10, verified 2026-07-05): lists Movement as Hard (corpse-knockback path via `apply_external_impulse`, Option C per Rule 10) and extends Rule 9 with layer 5 `WEAPON_HITBOX` (Combat Rule 10). Bidirectional link confirmed.
- **Stickman Spawning** (not yet authored): must list Movement as Hard composition — Spawning instantiates Movement nodes, sets initial state, and applies the freeze-teleport pattern (E11).
- **Round State Machine** (✅ authored 2026-05-10, verified 2026-07-05): lists Movement as "None directly" — RSM and Movement are decoupled via H&D's `died` signal, and RSM owns the lifecycle that creates/destroys Movement nodes. RSM also resolves Movement OQ-8 (browser focus auto-pause, RSM Rule 8 / E6). Bidirectional link confirmed.

The systems-index already lists Movement as a dependency for Combat, Stickman Spawning, Bot AI. ✓

The Input GDD already lists Movement as Hard downstream. ✓

The Health & Damage GDD already lists Movement as Hard downstream (`consume_knockback`). ✓

The Crayon Wobble Shader GDD does NOT explicitly list Movement, but the dependency is at the Sprite2D-child level (composition via Stickman Spawning's `WobbleSprite.apply_to(node)`). No update required.

## Tuning Knobs

All Movement values must be marked **PROVISIONAL — confirmed in playtest** until Sprint 1 / Week 1 of MVP. The "Stick Fight feel" is interactive: tuning these requires a working build to play against. Defaults were re-baselined by the `movement-arena` prototype validation (2026-05-17): `MOVE_SPEED = 400`, `STEERING_STRENGTH = 10` (lerp), `linear_damp = 6.0`, `angular_damp = 4.0` produced "all OK" feel with zero tuning iterations. Final confirmation still happens in the Week-1 playtest.

### Primary feel knobs (tune in playtest)

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| `MOVE_SPEED` | float (px/s) | **400** | 240–600 | <240: traversal too slow, breaks Pillar 3 (every-10s decision pacing) | >600: too fast for the 1280×720 arena, decisions feel rushed, collision pile-ups become chaotic |
| `STEERING_STRENGTH` | float (1/s, lerp rate) | **10** | 8–15 | <8: input feels sluggish ("ice-skating") — body lags behind WASD intent (prototype: 5 = sluggish) | >15: input feels snappy/digital, breaks the "controlled-chaotic" feel (prototype: 25 ≈ instant); also shortens knockback shove (F3) |
| `linear_damp` | float | **6.0** | 3.0–10.0 | <3.0: stickman slides after input release; corpse launches travel very far (corpse shove ≈ J/damp) | >10.0: stops too abruptly, kills slide-after-knockback comedy; corpses barely travel |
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
| `gravity_scale` | 0.0 | Top-down 2D — Godot default 1.0 adds 980 px/s² downward and drops the body off-screen (prototype-confirmed). Changing → different game. |
| Body model | Single `RigidBody2D` capsule | Coupled to MVP scope (no joint chains, no skeletal ragdoll). Changing → V1+. |
| Capsule shape | `CapsuleShape2D` ~60×90 px | Coupled to Art Bible 3.1 silhouette + Movement collision rule. |
| Number of states | 2 (`ACTIVE`, `DEAD`) | No `STUNNED` — input-during-knockback is the design (Rule 7). |
| `physics_ticks_per_second` | 60 (Godot default) | Locked to keep tuning stable across machines. |
| `lock_rotation` | `false` | Free physics rotation is the comedy primitive (per art-director Section V/A). |
| Collision layer system | 4 layers (WORLD, STICKMAN, HAZARD_TRIGGER, WEAPON_PICKUP) | Coupled to Arena/Map Loader Rule 9 + Combat assumptions. |

### Knob Interactions

- **`MOVE_SPEED` × `STEERING_STRENGTH` jointly determine convergence**: time to reach 90% of target speed from rest ≈ `ln(10) / STEERING_STRENGTH` ≈ 0.23s at K = 10 — independent of `MOVE_SPEED`. To feel snappier, raise `STEERING_STRENGTH`. To feel faster, raise `MOVE_SPEED`.
- **`STEERING_STRENGTH` + `linear_damp` jointly set the live knockback envelope**: live-target shove distance ≈ `J/20` at defaults (measured 2026-07-05; continuous approx `J / (K + damp)` × 0.79 — see F3). At defaults a 1500 px/s impulse shoves ~75 px, settling in ~0.3s; corpses (no lerp) travel ≈ `J / linear_damp` — ~250 px predicted for the same impulse. Raising either knob shortens live knockback: **Combat's weapon knockback values must be re-tuned if either changes.**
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

- **AC-M-F01 — Input W maps to upward velocity**: GIVEN player presses `W` only for one `_physics_process`, WHEN Movement reads `Input.get_vector(...)` and applies the steering lerp, THEN `linear_velocity.y < 0` within that frame (negative-Y = up in Godot 2D).
- **AC-M-F02 — All four cardinals map correctly**: GIVEN only `A` held → `linear_velocity.x < 0`; only `D` → `> 0`; only `S` → `linear_velocity.y > 0`. One parametric test covers all four.
- **AC-M-F03 — Knockback impulse applied with exact vector**: GIVEN `pending_knockback = Vector2(600, -900)`, WHEN Movement consumes and applies via `apply_central_impulse`, THEN the impulse vector matches `(600, -900)` ±0.001, AND `target.pending_knockback == Vector2.ZERO` after.
- **AC-M-F04 — Knockback field cleared (no double-apply)**: GIVEN `pending_knockback = Vector2(300, 0)` at frame N, WHEN frames N then N+1 process (no new knockback added), THEN frame N+1 applies `Vector2.ZERO`.
- **AC-M-F05 — Stickman decelerates to rest after input release**: GIVEN a stickman at full speed, WHEN player releases all keys, THEN `linear_velocity.length() < 5.0 px/s` within 0.5s, AND `< 1.0 px/s` within 1.0s. (Predicted ~0.25–0.4s at defaults — lerp-toward-zero + damping.)
- **AC-M-F06 — Free rotation: stickman spins on off-center impulse**: GIVEN an off-center impulse applied (`apply_impulse(offset, force)` with offset ≠ center), WHEN 10 frames pass, THEN `angular_velocity != 0.0`, AND no script force-resets `rotation`.
- **AC-M-F07 — Angular damping: rotation decays**: GIVEN `angular_velocity = 5.0 rad/s` set directly, WHEN 3.0s pass with no further impulses, THEN `abs(angular_velocity) < 0.2 rad/s`.
- **AC-M-F08 — Wall collision: no clipping**: GIVEN a stickman at max velocity toward a `StaticBody2D` wall, WHEN the collision occurs, THEN `global_position` does not intersect the wall's collision shape on any subsequent frame, AND `linear_velocity` is reflected/zeroed (not accumulated in-wall).
- **AC-M-F09 — Stickman-to-stickman collision**: GIVEN two stickmen on a collision course, WHEN they collide, THEN no shape overlap on subsequent frames, AND both have non-zero velocity post-collision (bounce), AND no NaN/INF in `linear_velocity`.
- **AC-M-F10 — Hazard Area2D entry: signal fires, Movement does NOT apply damage**: GIVEN a stickman enters a hazard `Area2D`, WHEN the `body_entered` signal fires, THEN the hazard's owner receives the signal, AND Movement's `_physics_process` path contains NO call to `apply_damage(...)` (verifiable by static analysis / grep).
- **AC-M-F11 — Input-driven speed bounded by MOVE_SPEED (soft cap via lerp)**: GIVEN a stickman in ACTIVE state at rest, WHEN maximum input (`|input_vector| = 1.0`) is held for 120 frames, THEN `linear_velocity.length() ≤ MOVE_SPEED × 1.05` on every frame (the lerp target bounds input-driven speed; no hard clamp exists).
- **AC-M-F12 — Knockback overspeed is NOT hard-clamped and decays monotonically**: GIVEN a stickman in ACTIVE state with `linear_velocity = (1200, 0)` set artificially and zero input, WHEN one `_physics_process` runs, THEN `linear_velocity.length() > 400` (no single-frame clamp — ADR-0001), AND on subsequent frames the magnitude decreases monotonically, returning below `MOVE_SPEED` within 30 frames.
- **AC-M-F13 — Gravity disabled (top-down)**: GIVEN a stickman at rest with zero input and no impulses, WHEN 120 frames pass, THEN `global_position` drift < 1 px (verifies `gravity_scale = 0.0`; Godot default 1.0 would displace it ~1000+ px).

### H2 — Death Behavior (Integration, BLOCKING)

Test location: `tests/integration/movement/death/`

- **AC-M-D01 — Dead stickman ignores player input**: GIVEN a stickman with `current_hp == 0` (state == DEAD), WHEN player holds `W/A/S/D`, THEN `linear_velocity` does not increase in the input direction (the velocity lerp is skipped in DEAD), AND `linear_velocity` continues to decay via `linear_damp` only.
- **AC-M-D02 — Dead stickman receives knockback via `apply_external_impulse`** (Option C resolution): GIVEN a stickman with `current_hp == 0`, WHEN `Movement.apply_external_impulse(Vector2(800, 0))` is called (e.g., by Combat for a bomb explosion), THEN `linear_velocity` changes by approximately +800 px/s on the X axis (corpse moves).
- **AC-M-D03 — Dead stickman's H&D apply_damage path remains a no-op**: GIVEN a stickman with `current_hp == 0`, WHEN `H&D.apply_damage(target, 50, BODY, Vector2(800, 0))` is called, THEN per H&D Edge Case "Damage to a dead stickman", no HP change, no `pending_knockback` update, no `died` re-fire. Movement does NOT receive a knockback via `consume_knockback` from this call. This validates the Option C separation.
- **AC-M-D04 — Dead stickman triggers hazard Area2D signals**: GIVEN a corpse `RigidBody2D` lying in or entering a hazard `Area2D`, WHEN physics processes, THEN the Area2D's `body_entered` fires (physics still active), AND any subsequent `apply_damage` from the hazard is no-opped by H&D, AND no second `died` signal fires.
- **AC-M-D05 — State transition preserves velocity**: GIVEN a stickman is mid-motion (`linear_velocity.length() > 100`) when H&D emits `died(victim=self, …)`, WHEN Movement transitions ACTIVE → DEAD, THEN `linear_velocity` is preserved (not zeroed by Movement), AND `angular_velocity` is preserved (not zeroed), AND physics continues simulating the corpse's momentum.

### H3 — Edge Cases (Logic, BLOCKING)

- **AC-M-E01 — Wall-press: no infinite velocity pile-up**: GIVEN a stickman held against a wall with input continuously pressing into it, WHEN 120 frames (2s) pass, THEN `linear_velocity.length() <= MOVE_SPEED × 1.1`, AND no clipping through the wall.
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
- **AC-M-VQ02 — Knockback reaction: stickman visibly "flies"**: GIVEN a knockback impulse magnitude ≥ 1200 px/s on a **live** stickman, WHEN recorded at 60fps, THEN displacement ≥ 50 px within 30 frames (0.5s) (measured 2026-07-05: ≈ J/20 ≈ 59 px per F3); for a **corpse**, the same impulse must show ≥ 150 px (predicted ≈ J/6 ≈ 200 px — corpse path not yet measured). Sign-off: clip in `production/qa/evidence/movement-knockback-feel.mp4`.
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
| OQ-1 | ~~Are the tuning defaults right for "Stick Fight feel"?~~ **PARTIALLY RESOLVED 2026-05-17**: `movement-arena` prototype re-baselined the defaults (`MOVE_SPEED = 400`, `STEERING_STRENGTH = 10` lerp, `linear_damp = 6.0`, `angular_damp = 4.0`) — feel assessed "all OK" with zero tuning iterations. Final confirmation with combat load in Week-1 playtest. | game-designer + playtest | Week-1 playtest with Combat hooked up. Mark final values in `Tuning Knobs`. | Sprint 1 Week 1 |
| OQ-2 | Is the "no artificial stun state" model (Rule 7, gameplay-programmer recommendation) correct, OR will playtest reveal that brief input suppression is necessary for big knockbacks to feel impactful? Note: the lerp model's knockback window (~0.1–0.25s) is shorter than the force-model prose assumed — validate together with OQ-9. | game-designer + gameplay-programmer + playtest | A/B test in Week 2 if first playtest reveals "I don't feel the hit". If yes, add a `STUNNED` state with `STUN_DURATION ≈ 0.2s`. Re-tune accordingly. | Sprint 1 Week 2 |
| OQ-3 | ~~Will 4 RigidBody2D hold 60 fps in browser?~~ **RESOLVED 2026-05-17**: `movement-arena` prototype sustained 120 fps (V-Sync-capped) in Chrome HTML5 with 4 stickmen, 0 NaN, 0 clipping. Caveat: headroom above the cap unmeasured; uncapped perf sweep recommended before Combat load (REPORT.md). | gameplay-programmer | Done. Follow-up: uncapped-FPS sweep with V-Sync disabled before `combat-vertical-slice`. | Resolved |
| OQ-4 | Should `THUD_MIN_VELOCITY = 150 px/s` produce SFX spam during normal play (stickmen brushing walls)? Untested without audio assets. | sound-designer + playtest | Try in Week 2 with placeholder thud SFX. If spammy, raise to 250–300. | Sprint 1 Week 2 |
| OQ-5 | The `LEAN_TORQUE` optional sway during input direction change — enable in MVP or defer? It costs almost nothing but might add jitter on rapid input changes. | gameplay-programmer + playtest | Implement disabled-by-default; enable in Week 2 if locomotion feels too rigid. | Sprint 1 Week 2 |
| OQ-6 | The `Movement.apply_external_impulse()` API for dead-body knockback (Option C, Rule 10): is "Combat enumerates RigidBody2D in bomb radius and calls this directly" the cleanest pattern, or should there be a hazard-event broadcast that Movement listens to? | systems-designer + gameplay-programmer | Resolved during Combat GDD authoring. Until then, MVP uses the direct-call pattern. | Combat GDD authoring (next system) |
| OQ-7 | If a future weapon class needs to KNOCK A LIVE STICKMAN WITHOUT DAMAGE (e.g., a "shove" weapon), should it use `apply_external_impulse` (bypassing H&D) or extend `apply_damage` to support `base_damage = 0` with a knockback? | game-designer | V1 weapons design. MVP weapons all damage on hit. Document for V1. | V1 weapons design |
| OQ-8 | ~~Browser tab background-throttling: auto-pause on focus loss?~~ **RESOLVED 2026-05-10 by RSM GDD**: RSM connects to `get_viewport().focus_exited` and auto-pauses in all pause-allowed states (RSM Rule 8 / E6 / AC-RSM-4.5-4.6). Enabled by default in MVP; V1 may add a Settings toggle (RSM OQ-RSM-05). | RSM (owner) | Done — see `round-state-machine.md`. | Resolved |
| OQ-9 | ~~Is the knockback envelope dramatic enough for Pillar 2?~~ **RESOLVED 2026-07-05 (mechanism + envelope)** by `combat-vertical-slice`: live shove ≈ J/20 confirmed in combat; corpse launch measured 102–153 px (~0.87× of J/6, 3 consistent measurements) → live/corpse differential ≈ 4×; pacing validated by playtest ("il ritmo è buono"); no weak-knockback complaint; ADR-0001 Alt 3 fallback NOT triggered. **Residual (not a physics question)**: corpse-launch *drama* was inconclusive at placeholder fidelity ("non saprei") — Pillar-2 spectacle sign-off moves to the full-round playtest once SFX/VFX/camera shake exist (tracked by AC-M-VQ04 + Weapons feel ACs). Emergent property to document in Combat GDD: chasing targets absorb knockback faster (their steering fights the shove; measured 21–26 px vs ~35 standing). | game-designer | Done — see `prototypes/combat-vertical-slice/REPORT.md`. | Resolved |
| OQ-10 | ~~Children of `PhysicsBody2D` not rendering under Compatibility on NVIDIA?~~ **RESOLVED 2026-07-05 — NOT reproduced**: minimal repro (frozen RigidBody2D + child Polygon2D) rendered correctly on the same GPU (RTX 4050, driver 596.08, Compatibility, Godot 4.6.2). The May occurrence was likely environmental (older driver?). Rule 1's child-visual structure is viable; sibling-sync retained as documented fallback if it reappears. | technical-artist | Done (repro in `movement-arena` main.gd, kept for regression). Re-check only if the issue reappears on other machines/drivers. | Resolved |
