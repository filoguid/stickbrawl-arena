# Stickman Spawning

> **Status**: In Design (pending review)
> **Author**: Francesco Guidieri + game-designer (orchestrator)
> **Last Updated**: 2026-07-16
> **Implements Pillar**: Caos Leggibile (Pillar 1) — primary; Round Veloci, Decisioni Grosse (Pillar 3) — supporting
> **System Layer**: Core Gameplay
> **Priority Tier**: MVP

## Overview

**Stickman Spawning** is the round-start factory that turns four abstract "slots" (1 player + 3 bots) into four fully-configured, physically-live `RigidBody2D` stickmen on the arena floor. It is the composition root: it instantiates the single shared stickman prefab four times, parents each instance under the arena scene root (so arena unload frees them — the contract `round-state-machine.md` Rule 3 relies on), positions and orients each one at its assigned spawn marker using the freeze-teleport pattern, and configures every other system's per-stickman starting state in one synchronous pass — Movement's velocity/rotation/state, Health & Damage's HP/knockback, Weapons' empty hands, Combat's Head/Body hitboxes, and the Crayon Wobble Shader's per-instance material. It also assigns the one axis that makes four physically-identical ragdolls readable at a glance: visual identity (fill color + head-fill pattern per Art Bible 3.1/4.3) and controller wiring (Input for the player, a Bot AI reference for the three bots). Mechanically it is a single public method, `Stickman_Spawner.spawn_all(spawn_points)`, called exactly once per round by the Round State Machine at `ROUND_INTRO` entry — but it is the reason four otherwise-interchangeable capsules become "the player" and "three bots you can tell apart," and the reason every round starts in exactly the same well-defined state regardless of how the previous round ended.

## Player Fantasy

### Player Engagement: Indirect

The player never sees "spawning" happen as a discrete event — RSM's expanding intro circle (per `round-state-machine.md` Rule 3) is the visible curtain-up moment, and by the time it starts expanding, all four stickmen already exist, frozen, at their marks. Stickman Spawning's entire contribution to player feel is negative-space: if it does its job, the player never questions "wait, which one is me?" for even a fraction of a second, every round, forever.

### Anchor Fantasy

> **"Four stickmen drop onto the page. You already know which one is you."**

There is no loading bar, no "choose your fighter" screen, no ambiguity. The instant the round-intro circle starts expanding, the pink hollow-headed stickman IS the player — not because a UI arrow points at it, not because of a tutorial popup, but because Mr. Sketch Pink is reserved (Art Bible 4.3) and the hollow-circle head-fill is reserved (Art Bible 3.1). Every round, this recognition has to be instant and wordless, because ten seconds later a bomb might go off and four ragdolls might be spinning across the arena at once — and the player still has to find themselves in that chaos in under half a second.

### Pillar Anchor

- **Pillar 1 (Caos Leggibile) — primary**: this system assigns the one visual axis (fill color + head-fill pattern) that lets the player find their own stickman inside a 4-body pile-up. If Spawning ever assigns the wrong color to the wrong controller, or lets two bots share a fill, the entire chaos-legibility contract of the game breaks at its root — before a single hit lands.
- **Pillar 3 (Round Veloci, Decisioni Grosse) — supporting**: `spawn_all()` is a single synchronous call with no async loading, no fade, no per-stickman animation. It has to complete inside one frame so the round-transition rhythm RSM owns (2.0s intro, auto-advance between rounds) never stalls waiting on this system.

### Design Test

> **"If two players swapped seats mid-round without warning, would either of them be confused about which stickman was theirs?"**

If the answer is "no, obviously not, look at the colors" — Spawning did its job. If the answer requires "well, check the HUD name tag" or "count from the left" — the visual-identity contract has failed, regardless of how correct the underlying physics and HP numbers are.

## Detailed Design

### Core Rules

**Rule 1 — Scope: Round-Start Only, No Mid-Round Respawn**

Stickman Spawning runs exactly once per round, at `ROUND_INTRO` entry. There is **no respawn** in MVP — Stickbrawl Arena is round-based elimination (per `game-concept.md`: last stickman standing wins the round; a dead stickman stays dead for the rest of that round). `spawn_all()` is never called again until the *next* round's `ROUND_INTRO`, at which point the arena (and every stickman parented to it) has already been unloaded and a brand-new set of four stickmen is created from scratch. This system owns zero logic for mid-round revival, partial respawn, or "spawn one replacement stickman" — those are explicitly out of scope and would require a GDD revision if ever added (tracked in Open Questions).

**Rule 2 — Public API**

Stickman Spawning exposes exactly three public members on the `Stickman_Spawner` node (naming matches the literal call sites already committed in `round-state-machine.md` Rule 3 and its Interactions table — see the naming note in Dependencies):

```gdscript
func spawn_all(spawn_points: Array[Marker2D]) -> Array[Stickman]
func get_all_stickmen() -> Array[Stickman]        # last-spawned roster, empty before first spawn_all()
func get_player_stickman() -> Stickman             # convenience accessor; slot 0 (Rule 6)
signal stickmen_spawned(stickmen: Array[Stickman]) # emitted at the end of spawn_all(), same frame
```

`spawn_all()` both returns the 4-element roster directly to its caller (RSM holds no reference of its own beyond the call) **and** caches it internally so `get_all_stickmen()` / `get_player_stickman()` stay valid for any system that did not receive the return value directly (HUD, Camera, VFX, Bot AI — none of these are called by RSM at spawn time). The `stickmen_spawned` signal lets systems that subscribe once (not per-round pull) receive the fresh roster without polling. This mirrors the signal-driven handoff pattern Arena (`arena_loaded`) and RSM (`round_started`) already use.

**Rule 3 — Trigger & Timing**

Per `round-state-machine.md` Rule 3, RSM's `ROUND_INTRO` state calls `Stickman_Spawner.spawn_all(arena_loader.get_stickman_spawn_points())` **after** awaiting `arena_loaded` for the current round — never before. Stickman Spawning does not itself listen for `arena_loaded`; it is a passive callee, invoked synchronously, and returns before RSM's next line of `ROUND_INTRO` logic (the intro-circle instantiation and `RigidBody2D.freeze = true` pass) executes. `spawn_all()` performs no async work (no `await`, no threaded loading) — this is a hard requirement, not an optimization, because RSM's `ROUND_INTRO` logic is written as straight-line synchronous code with no yield point after the `spawn_all()` call.

**Rule 4 — Shared Prefab, Per-Instance Configuration Only**

Per Movement Rule 8 (uniformity), all four stickmen are instantiated from the **same** `Stickman.tscn` `PackedScene` — there is no player-specific or bot-specific scene variant. `Stickman.tscn`'s node tree (owned jointly by Movement, Combat, and this GDD) is:

```
Stickman (RigidBody2D, Movement script — the stickman IS this node, per movement.md Rule 1)
├── CollisionShape2D (CapsuleShape2D ~60×90 px, Movement Rule 1)
├── Sprite2D (visible silhouette, Art Bible 3.1 — wobble material duplicated at spawn, Rule 9)
├── HeadHitbox (Area2D, CircleShape2D r=15px, Combat Rule 2)
├── BodyHitbox (Area2D, CapsuleShape2D 50×70px, Combat Rule 2)
└── HandAnchor (Node2D, held-weapon follow target, Rule 8b — new in this GDD)
```

Spawning's job is **never** to build this tree — it is authored once in the editor. Spawning's job is to `instantiate()` it four times and configure the per-instance fields listed in Rules 6–10. The only differences between the four resulting instances are: spawn position/facing (Rule 6), fill color + head-fill pattern (Rule 9), and controller source (Rule 10). Physics tuning (`MOVE_SPEED`, `linear_damp`, etc.), hitbox geometry, and hand-anchor offset are scene defaults — **Spawning never touches Movement's or Combat's tuning knobs** (this exact non-configuration boundary is already stated from Movement's side in `movement.md`'s Interactions table: "Spawning does not configure Movement parameters — those are scene-defaults").

**Rule 5 — Instantiation & Parenting**

For each of the 4 slots, Spawning calls `Stickman.tscn.instantiate()` and immediately adds the resulting node as a child of **the arena scene root** — never as a child of `Stickman_Spawner` itself, never as a sibling under some persistent "Stickmen" container that survives arena unload. This is the exact parenting contract `round-state-machine.md` Rule 3 pins down ("`spawn_all` MUST add each stickman as a child of the arena scene root... movement.md relies on [this] — when RSM unloads the arena at `POST_ROUND` exit, all stickman `RigidBody2D` nodes are freed with it"). Spawning holds no long-lived ownership of the nodes it creates beyond the cached array in Rule 2 — that array becomes stale (contains freed-instance references) the moment the arena is unloaded, and is fully replaced by the next round's `spawn_all()` call before anything reads it again (see Edge Case E10).

**Rule 6 — Stickman Slot Assignment (Formula F1)**

Each round, the 4 markers returned by `arena_loader.get_stickman_spawn_points()` are consumed in **array order** — element `i` of the returned array is assigned to stickman slot `i`. Slot indices are the canonical RSM convention (`round-state-machine.md` Rule 9): **slot 0 = player, slots 1–3 = bot_a/bot_b/bot_c**. This mapping is fixed and deterministic; see Formula F1 for the full derivation (it composes directly with Arena's already-registered `stickman_spawn_rotation` formula — no new RNG is introduced by this system).

**Rule 7 — Position, Facing & Physics Reset (Freeze-Teleport Pattern, with one deviation)**

For each stickman, Spawning applies Movement's documented freeze-teleport pattern (`movement.md` Edge Case E11) with one intentional deviation explained in Rule 11:

1. `freeze = true`
2. `global_position = spawn_marker.global_position`
3. `global_rotation = spawn_marker.facing_direction.angle()`
4. `linear_velocity = Vector2.ZERO`
5. `angular_velocity = 0.0`
6. **Deviation**: no `call_deferred(&"_unfreeze")` — freeze is left `true` (Rule 11).

`state` (Movement's `ACTIVE`/`DEAD` enum) requires no explicit set: every stickman is a brand-new node instance this round (Rule 5 — never a pooled/reused corpse), and `ACTIVE` is Movement's documented default at construction (`movement.md` States table: "Entry trigger: Spawn (default)"). Movement's downstream contract ("Spawning... sets `linear_velocity = ZERO`, `angular_velocity = 0`, state = `ACTIVE` at spawn") is therefore satisfied by steps 4–5 plus fresh instantiation, not by a redundant explicit state-setter call.

**Rule 8 — Health & Weapon State Reset**

Immediately after the physics reset (Rule 7), Spawning sets:

- `stickman.current_hp = MAX_HP` (100 — per `health-damage.md` Rule 1, and its own documented Spawning contract: "Initializes each spawned stickman with `current_hp = MAX_HP`, `pending_knockback = ZERO`")
- `stickman.pending_knockback = Vector2.ZERO`
- `stickman.held_weapon = null` (per `weapons.md`'s documented Spawning contract: "Stickmen spawn with `held_weapon = null`; weapons are NOT pre-attached")

No weapon is pre-attached to any stickman at spawn. Weapons enter play independently via the arena's chalk rings once `FIGHTING` begins (RSM `round_started` signal, per `weapons.md`).

**Rule 8b — Hitbox & Anchor Node Composition**

`HeadHitbox` and `BodyHitbox` (Combat Rule 2: `CircleShape2D` r=15px anchored ~20px above center; `CapsuleShape2D` 50×70px anchored ~5px below center; both layer `WEAPON_HITBOX` (5), `monitorable=true`/`monitoring=false`) are part of the shared `Stickman.tscn` prefab (Rule 4) — Spawning does not construct them per-instance, it merely brings four correctly-configured copies into existence by instantiating the prefab. No per-instance hitbox configuration is required or permitted; any stickman-to-stickman hitbox variance would violate Combat's flat-balance assumption.

`HandAnchor` — the node `weapons.md` Rule 3 refers to as "the end of the stickman's swing arm" but leaves as a provisional/unowned contract — is likewise part of the shared prefab: a `Node2D` at local offset `Vector2(25, -10)` (slightly forward-and-up of body center, roughly where an extended arm would terminate on the Art Bible 3.1 silhouette), rotating with the `RigidBody2D` root. Weapons reads this anchor's `global_position` each `_process` to position the held weapon's visible sprite. This GDD claims ownership of the `HandAnchor` name and default offset since no other authored GDD had pinned it down; the exact offset is a **feel knob** pending Weapons/Combat visual sign-off (see Tuning Knobs and Open Questions).

**Rule 9 — Visual Identity Assignment (Formula F2)**

Each slot receives a fixed fill color + head-fill pattern per Art Bible 3.1 (head-fill taxonomy) and Art Bible 4.3 (color semantics) — cited here, not redesigned:

| Slot | Controller | Head Fill (Art Bible 3.1) | Fill Color (Art Bible 4.3) |
|---|---|---|---|
| 0 (player) | Input | Hollow circle, outline only | Mr. Sketch Pink `#E8829A` (reserved — player-only) |
| 1 (bot_a) | Bot AI (forward contract, Rule 10) | Sparse cross-hatch (two diagonal strokes) | Sky Blue `#6BAED6` ("Bot Easy" visual, Art Bible 4.3) |
| 2 (bot_b) | Bot AI (forward contract, Rule 10) | Solid crayon fill, roughed edges | Leaf Green `#5BAD6F` ("Bot Medium" visual, Art Bible 4.3) |
| 3 (bot_c) | Bot AI (forward contract, Rule 10) | Solid fill + single thick eyebrow stroke | Deep Purple `#7B5EA7` ("Bot Hard" visual, Art Bible 4.3) |

**Important scope note**: per `game-concept.md`, MVP Bot AI runs a **single difficulty tier** for all three bots ("player + 3 AI bots at single difficulty, with basic behavior tree" — multiple difficulty tiers are explicitly out of MVP scope). The Easy/Medium/Hard labels above are **visual identity assignments only** in MVP — they give the player three instantly-distinguishable silhouettes, but do not yet correspond to three different AI behaviors. This is intentional forward-compatibility: when Bot AI's V1 difficulty tiers land, this same visual mapping can carry real behavioral meaning without an asset or Spawning change. Spawning applies each stickman's assigned fill color via the sprite's `modulate` (or a dedicated shader/material color uniform, TBD architecture phase) and selects the head-fill sprite variant/overlay per the table; both are set once, at spawn, and never change mid-round except via Health & Damage's own HP-state desaturation (`health-damage.md`: fill desaturates −15% Wounded, −30% Critical — that dynamic modulation is H&D/renderer-owned, not re-applied by Spawning).

Immediately after assigning the sprite, Spawning calls `WobbleSprite.apply_to(sprite)` (per `crayon-wobble-shader.md` Rule 3) to duplicate the shared `ShaderMaterial` and stamp a fresh random `wobble_phase` — this happens naturally every round because every stickman is a brand-new node (Rule 5), so no explicit "re-randomize" step is needed beyond calling the helper once per instance (see Edge Case E12).

**Rule 10 — Controller Assignment**

- **Slot 0 (player)**: Spawning marks the instance as player-controlled (e.g., a boolean flag or group membership such as `add_to_group(&"player_controlled")`). Movement's own `_physics_process` then pulls `Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")` directly (per Movement Rule 8) — Spawning does not poll Input itself, it only identifies *which* stickman is the player.
- **Slots 1–3 (bots)**: Spawning marks each instance with its bot slot identity (matching Rule 9's archetype table) so a not-yet-authored Bot AI system can find and drive it. Bot AI is **Not Started** in the systems index at the time of this GDD; the exact hand-off interface (a `bot_controller` node reference assigned by Spawning vs. Bot AI querying `get_all_stickmen()` itself and self-assigning) is a **provisional forward contract**, matching the precedent already set by `weapons.md` and `health-damage.md` for their own not-yet-authored dependents. Until Bot AI is authored, Movement's `input_vector` for bot stickmen simply reads `Vector2.ZERO` (no controller populated — matches Movement Edge Case E15's documented "no controller wired" fallback), which is an acceptable, harmless placeholder for isolated Spawning testing.

**Rule 11 — Post-Spawn Freeze Hold: Ownership of Unfreeze is RSM's, Not Spawning's**

This rule resolves a latent sequencing hazard between Movement's generic freeze-teleport pattern and RSM's `ROUND_INTRO` hold.

Movement's documented pattern (`movement.md` E11) ends with `call_deferred(&"_unfreeze")` — appropriate for a *generic* teleport where the body should resume simulating immediately. But `round-state-machine.md` Rule 3 explicitly re-asserts `RigidBody2D.freeze = true` on every stickman **immediately after** `spawn_all()` returns, to hold all four bodies visible-but-immovable for the 2.0s intro-circle animation; RSM does not unfreeze them until `FIGHTING` entry (Rule 4: "All `RigidBody2D.freeze = false`"). If Spawning's per-stickman configuration queued a deferred unfreeze (as the generic Movement pattern does), that deferred call would flush at end-of-frame — **after** RSM's own `freeze = true` line has already run in the same call stack — and would silently un-hold the bodies mid-intro, one frame after RSM believed it had frozen them.

**Resolution**: Rule 7 step 6 is explicit — Stickman Spawning's round-start configuration variant of the freeze-teleport pattern **omits** the `call_deferred(&"_unfreeze")` step entirely. Freeze remains `true` after `spawn_all()` returns. RSM's Rule 3 re-assertion of `freeze = true` is therefore a harmless no-op (the value was already true), and RSM's Rule 4 `freeze = false` at `FIGHTING` entry is the **only** place any stickman is unfrozen after spawn. This makes unfreeze ownership unambiguous: Spawning never unfreezes what it spawns; RSM always does, exactly once, at a well-known point in the state machine. This is a deliberate, documented deviation from `movement.md` E11's generic pattern for this one call site — see Open Questions for the recommended follow-up note to `movement.md`.

**Rule 12 — No Spawn Immunity**

There is no explicit invincibility window, immunity flag, or grace-period timer on a freshly spawned stickman. The **only** protection a spawned stickman has is structural: RSM's `ROUND_INTRO` state blocks all damage, weapon pickup, and bot evaluation (per `round-state-machine.md`'s State Permission Matrix — "Damage events: Blocked", "Weapon pickup/use: —" during `ROUND_INTRO`), and every `RigidBody2D` is physically frozen (Rule 11) for the same 2.0s window. By the time `FIGHTING` begins and the bodies unfreeze, damage and pickup become simultaneously possible for **every** stickman equally — there is no moment where one stickman can act while another is still "spawn-locked." Stickman Spawning itself implements zero immunity logic; the protection is an emergent property of RSM's state gating plus the freeze hold this GDD produces and preserves (Rule 11).

**Rule 13 — Corpse Cleanup Is Out of Scope**

Stickman Spawning owns creation only. It has no responsibility for, and contains no logic for, removing a dead stickman's node from the scene tree — neither immediately on death, nor at round end. A dead stickman's `RigidBody2D` (per Movement's `DEAD` state) continues to exist and ragdoll until the **arena scene itself is unloaded**, which frees every stickman parented to it (Rule 5's parenting contract; `round-state-machine.md` Rule 6's `POST_ROUND` exit sequence: `request_unload()` → await `arena_unloaded` → ... → `request_load` for the next round). Corpse lifecycle and cleanup are entirely owned by the Round State Machine / Arena unload path. Stickman Spawning's only relationship to a dead stickman is that its *next* call to `spawn_all()` (next round) creates a completely fresh instance — it never inspects, reuses, or explicitly frees the previous round's corpses.

### States and Transitions

These are Stickman Spawning's own bookkeeping states for a given stickman instance across a round — they are a documentation lens on top of, not a replacement for, Movement's own `ACTIVE`/`DEAD` state machine (`movement.md` States table).

| State | Description | Entry trigger | Exit trigger |
|---|---|---|---|
| `UNSPAWNED` | No node exists for this slot this round (previous round's instance, if any, was freed by arena unload) | Round has not yet reached `ROUND_INTRO`'s `spawn_all()` call, or the previous round ended | RSM calls `spawn_all()` |
| `SPAWNED_FROZEN` | Node instantiated, parented, positioned, and fully configured (Rules 5–10); `RigidBody2D.freeze = true` held (Rule 11); visible, immovable, not simulating | `spawn_all()` completes configuration for this slot | RSM's `FIGHTING` entry sets `freeze = false` |
| `HANDED_OFF` | Spawning's role for this instance is complete; the node is now live gameplay under Movement's own `ACTIVE`/`DEAD` ownership. Spawning retains only the cached roster reference (Rule 2) for query purposes. | RSM `FIGHTING` entry | Arena unload (round end) frees the node |

### Interactions with Other Systems

| Other System | Direction | Interface | Notes |
|---|---|---|---|
| **Arena / Map Loader** (upstream, hard) | Pull | `arena_loader.get_stickman_spawn_points() -> Array[Marker2D]` (called by RSM, passed into `spawn_all()`); each marker carries `facing_direction: Vector2` metadata | Spawning does not call Arena directly — RSM is the intermediary per its own Rule 3. Spawning trusts the array is already the correct per-round rotated 4-of-6 subset (Arena Formula F1 / `stickman_spawn_rotation`). |
| **Round State Machine** (upstream, hard — inverted, RSM is the caller) | Pull (called) | `Stickman_Spawner.spawn_all(spawn_points) -> Array[Stickman]`, called once at `ROUND_INTRO` entry, after `arena_loaded` | RSM also re-asserts `freeze = true` immediately after the call (Rule 11) and unfreezes at `FIGHTING` entry — Spawning does not manage unfreeze. |
| **Movement** (peer, hard composition) | Compose | The stickman scene's root node **is** the Movement `RigidBody2D` (per `movement.md` Rule 1). Spawning sets `linear_velocity = ZERO`, `angular_velocity = 0`, position, rotation, and freeze state (Rule 7); relies on Movement's default `ACTIVE` state at construction. | Spawning never touches Movement's tuning knobs (`MOVE_SPEED`, `linear_damp`, etc.) — those are scene defaults, confirmed from Movement's own side. |
| **Health & Damage** (peer, hard composition) | Compose | Sets `current_hp = MAX_HP`, `pending_knockback = Vector2.ZERO` on each stickman (Rule 8) | Matches H&D's own documented Spawning contract exactly. |
| **Weapons** (peer, hard composition) | Compose | Sets `held_weapon = null` on each stickman (Rule 8); the shared prefab's `HandAnchor` node (Rule 8b) is the follow target Weapons reads each `_process` for the held-weapon sprite | Matches Weapons' own documented Spawning contract; `HandAnchor` ownership is newly claimed by this GDD (previously provisional in `weapons.md`). |
| **Combat / Hit Detection** (peer, hard composition) | Compose | `HeadHitbox` + `BodyHitbox` (Combat Rule 2 geometry) exist as part of the shared prefab (Rule 8b) — Spawning brings four correctly-configured copies into existence via instantiation, performs no per-instance hitbox configuration | Matches Combat's own documented Spawning contract exactly. |
| **Crayon Wobble Shader** (peer, hard) | Push (call) | Calls `WobbleSprite.apply_to(sprite)` once per stickman at spawn (Rule 9) — duplicates the shared material, stamps a fresh `wobble_phase` | One-way; the shader is unaware of Spawning. |
| **Input** (downstream, soft) | None direct | Spawning marks slot 0 as player-controlled; Movement itself polls `Input.get_vector(...)` directly (Movement Rule 8) | Spawning never reads Input values — only assigns which stickman is the player. |
| **Bot AI** (downstream, hard — not yet authored) | Push (forward contract) | Spawning marks slots 1–3 with their bot archetype identity (Rule 9/10); exact hand-off interface (reference assignment vs. Bot AI self-querying `get_all_stickmen()`) is provisional pending Bot AI's own GDD | Until authored, bot `input_vector` reads `ZERO` (Movement E15 fallback) — harmless placeholder. |
| **HUD** (downstream, soft — not yet authored) | Pull | `get_player_stickman()` / `get_all_stickmen()` / `stickmen_spawned` signal give HUD (once authored) a way to bind health/weapon display to the correct node without polling RSM | HUD reads `current_hp`/`held_weapon` directly from the stickman node per H&D/Weapons' own interfaces — Spawning only provides node discovery. |
| **Camera / View** (downstream, none) | None | Camera is static per `movement.md`'s own note; Spawning's positioning has no camera-follow implication in MVP | No interface. |
| **VFX / Particles** (downstream, none in MVP) | None | No spawn-in particle effect owned by this system in MVP — the round's visual "reveal" is entirely RSM/Arena's expanding intro circle (`round-state-machine.md` Rule 3) | Documented as a negative requirement in Visual/Audio Requirements. |

## Formulas

### Formula F1 — Stickman Slot → Spawn Marker Assignment

The `stickman_slot_marker_assignment` formula is a direct 1:1 consumption of Arena's already-registered `stickman_spawn_rotation` formula — this GDD introduces no new randomness or rotation logic.

```
slot_marker(i, n) = arena_loader.get_stickman_spawn_points()[i]
```

where `get_stickman_spawn_points()` returns markers in the exact order produced by Arena's Formula F1 (registry `stickman_spawn_rotation`):

```
selected_indices(n) = [posmod(n * 2 + k, 6) for k in 0..3]
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Stickman slot index | `i` | int | 0–3 | 0 = player, 1–3 = bot_a/bot_b/bot_c (canonical RSM convention) |
| Round index | `n` | int | 0–2 (MVP best-of-3) | Passed through from RSM via Arena; Spawning does not read `n` directly — it consumes Arena's already-ordered array |
| Returned markers | — | `Array[Marker2D]`, length 4 | — | Arena's per-round active subset, already in `selected_indices(n)` order |

**Output Range**: exactly 4 distinct `Marker2D` references, each carrying `global_position` and `facing_direction` metadata (per `arena-map-loader.md` Rule 3).

**Worked example** (round n=0, standard rotation): `selected_indices(0) = {0,1,2,3}` → markers `A,B,C,D` → `slot_marker(0,0) = A` (player spawns at marker A), `slot_marker(1,0) = B` (bot_a at B), `slot_marker(2,0) = C` (bot_b at C), `slot_marker(3,0) = D` (bot_c at D).

**Worked example** (round n=1): `selected_indices(1) = {2,3,4,5}` → markers `C,D,E,F` → player now spawns at marker C (never the same corner as round 0), bot_a at D, bot_b at E, bot_c at F.

**Boundary**: if `get_stickman_spawn_points()` returns fewer than 4 elements (Arena queried before `arena_loaded`, per Arena's own edge-case handling), `slot_marker` is undefined for the missing indices and `spawn_all()` aborts per Edge Case E1 — this should never occur given RSM's documented await-before-call ordering (Rule 3).

### Formula F2 — Stickman Slot → Visual Archetype & Controller Assignment

The `stickman_slot_archetype_assignment` formula is a fixed lookup table, not a computed expression — locked for MVP determinism (see Rule 9 for the full table and Tuning Knobs for the randomization option).

```
archetype(i) = ARCHETYPE_TABLE[i]   # i ∈ {0,1,2,3}, table is the Rule 9 lookup
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Stickman slot index | `i` | int | 0–3 | Same convention as F1 |
| `ARCHETYPE_TABLE` | constant | Array[Dict] length 4 | fixed (Rule 9) | Maps slot → {controller, head_fill, fill_color} |

**Output Range**: one of exactly 4 fixed archetype records (Rule 9's table). No two slots ever resolve to the same fill color or head-fill pattern in MVP (the table is bijective by construction — 4 slots, 4 distinct rows).

**Worked example**: `archetype(0) = {controller: Input, head_fill: hollow_circle, fill_color: "#E8829A"}` (player). `archetype(2) = {controller: BotAI, head_fill: solid_fill, fill_color: "#5BAD6F"}` (bot_b, "Bot Medium" visual).

**Boundary**: `i` outside `[0,3]` is a programmer error (only 4 slots exist, per `rsm_stickman_count` = 4, Locked) — defensive `push_error` and no configuration applied for an out-of-range index.

### Formula F3 — Round-Start Reset Procedure

The `stickman_round_start_reset` procedure is the exact ordered sequence of field writes Spawning performs per stickman (documentation of the GDScript-level sequence — see Rule 7/8 prose for the narrative form):

```gdscript
func _configure_stickman(stickman: Stickman, marker: Marker2D, slot_i: int) -> void:
    stickman.freeze = true
    stickman.global_position = marker.global_position
    stickman.global_rotation = marker.facing_direction.angle()
    stickman.linear_velocity = Vector2.ZERO
    stickman.angular_velocity = 0.0
    stickman.current_hp = MAX_HP                # = 100, health-damage.md Rule 1
    stickman.pending_knockback = Vector2.ZERO
    stickman.held_weapon = null
    # state is ACTIVE by default (fresh instance, movement.md States table) — no explicit set
    # freeze intentionally remains TRUE here — no call_deferred(&"_unfreeze") (Rule 11)
    _apply_visual_identity(stickman, slot_i)      # Formula F2 / Rule 9
    WobbleSprite.apply_to(stickman.get_node(&"Sprite2D"))
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| `marker.global_position` | — | Vector2 | within arena footprint (1280×720) | Spawn position, per F1 |
| `marker.facing_direction` | — | Vector2 (unit) | any direction, magnitude 1.0 (or `ZERO` on the Arena fallback, per Arena Edge Cases) | Converted to initial `global_rotation` via `.angle()` |
| `MAX_HP` | constant | int | 100 (Locked, `health-damage.md`) | Initial HP |

**Output Range**: every stickman ends the procedure with `linear_velocity = ZERO`, `angular_velocity = 0`, `current_hp = 100`, `pending_knockback = ZERO`, `held_weapon = null`, `freeze = true`. This is an identical reset vector for all 4 slots — only position, rotation, and visual/controller identity (F1/F2) differ.

**Boundary**: `marker.facing_direction == Vector2.ZERO` (Arena's documented fallback when a marker's metadata is missing) produces `global_rotation = 0.0` via `Vector2.ZERO.angle()` (Godot returns `0.0` for a zero vector, not an error) — Spawning consumes this silently; it is Arena's authoring concern, not Spawning's, per the Bidirectional Consistency Note.

## Edge Cases

### E1 — `spawn_all()` receives fewer than 4 markers

- **If `arena_loader.get_stickman_spawn_points()` returns fewer than 4 elements** (should not occur given RSM's await-arena_loaded-first ordering, but defensively checked): `spawn_all()` aborts entirely — **no partial roster is spawned**. It logs a fatal error and returns an empty array. `STICKMAN_COUNT = 4` is Locked (registry `rsm_stickman_count`); a 3-stickman or 2-stickman round is not a supported degraded mode. This mirrors Arena's own "build is broken, no partial state" philosophy for missing critical resources.

### E2 — A spawn marker's `facing_direction` is missing or `Vector2.ZERO`

- **If a marker Spawning receives has no `facing_direction` metadata** (Arena's own Edge Case: "the loader logs a warning and assigns a fallback facing direction toward `ArenaCenter`"): Spawning consumes whatever value it receives — either the real fallback direction Arena already computed, or (defensively) `Vector2.ZERO` if Arena's fallback itself somehow failed, in which case F3's boundary applies (`global_rotation = 0.0`). Spawning performs no independent validation or correction of `facing_direction` — that responsibility belongs to Arena.

### E3 — `spawn_all()` called while a previous round's stickmen still exist

- **If `spawn_all()` is invoked and stale stickman nodes from a previous round are still parented under the (should-be-unloaded) arena root** (a developer/ordering defect — RSM's `POST_ROUND` exit is documented to unload-then-reload before `ROUND_INTRO`, per `round-state-machine.md` Rule 6): this is a violation of the calling contract, not a case Spawning silently tolerates. Spawning does not scan for or clean up orphaned prior-round instances — it simply instantiates 4 new ones, which would coexist with the stale ones (visually doubled stickmen, a clear and immediately-detectable bug). Treated as a defect to catch in integration testing (AC-SS-I01), not a runtime edge case Spawning is expected to self-heal.

### E4 — Crayon Wobble Shader resource missing or fails to compile at spawn time

- **If `WobbleSprite.apply_to(sprite)` cannot assign the shader material** (per `crayon-wobble-shader.md`'s own precedent — Arena's loader "logs an error per missing layer assignment but does NOT block load"): Spawning does not treat this as fatal. The stickman still spawns, fully configured otherwise, just visually un-shaded (flat, no wobble). This keeps development unblocked when the shader resource is mid-edit or temporarily broken, consistent with the shader GDD's own stated non-blocking failure mode.

### E5 — Stickman prefab instantiation fails (missing/corrupt `Stickman.tscn`)

- **If `Stickman.tscn.instantiate()` fails or the resource cannot be loaded**: this is a build-integrity defect equivalent to Arena's "missing `Arena.tscn`" case — the game cannot function without its one stickman prefab. `spawn_all()` logs a fatal error and returns an empty array (same abort path as E1). There is no retry policy defined at the Stickman Spawning layer; a build with a missing/corrupt stickman prefab is broken and RSM currently has no dedicated recovery signal for this failure mode (flagged as Open Question OQ-3, mirroring Arena's `arena_load_failed` precedent).

### E6 — Bot AI not yet authored

- **If Bot AI's controller-assignment interface does not yet exist** (true at the time of this GDD): Spawning still marks slots 1–3 with their archetype identity (Rule 9/10) — this has no dependency on Bot AI existing. The consequence of Bot AI's absence is entirely on Movement's side: bot `input_vector` defaults to `Vector2.ZERO` (Movement Edge Case E15's "no controller wired" fallback) and the bots simply do not move. This is an acceptable, harmless placeholder state for isolated Stickman Spawning testing and does not block this system's own acceptance criteria.

### E7 — Two spawn markers authored too close together

- **If the level designer places two of the 6 pool `StickmanSpawn_*` markers closer together than the stickman capsule width** (60 px): Arena's own Rule 5 only guarantees a 180 px hazard-exclusion radius around each spawn marker — it does **not** guarantee minimum spawn-to-spawn separation. Stickman Spawning performs no runtime collision-avoidance or overlap check between the 4 active spawn positions in MVP; if two active markers are authored too close, two stickmen may spawn overlapping (Godot's contact solver will separate them with a bounce on the first `FIGHTING` physics tick, per Movement Edge Case E2). This is an authoring assumption, not a runtime-enforced guarantee — flagged for level-design review of the canonical `Arena.tscn`, not a Spawning defect.

### E8 — Freeze-hold race between Spawning and RSM (resolved)

- **If Spawning's freeze-teleport pattern used the generic `call_deferred(&"_unfreeze")` step** (the naive application of `movement.md` E11): the deferred unfreeze would flush at end-of-frame, *after* RSM's own `freeze = true` re-assertion (Rule 3) in the same call stack, silently un-holding the ROUND_INTRO freeze one frame after RSM believed it was set. **Resolved by Rule 11**: Spawning's round-start configuration omits the deferred-unfreeze step entirely; freeze stays `true` until RSM explicitly clears it at `FIGHTING` entry. Documented here as the edge case this design decision exists to prevent — regression-covered by AC-SS-I02.

### E9 — No spawn immunity: vulnerability at the instant `FIGHTING` begins

- **If a player expects some grace period after `FIGHTING` starts**: there is none, by design (Rule 12). The instant all 4 bodies unfreeze, every stickman is simultaneously vulnerable to damage and able to pick up weapons. This is not an oversight — RSM's state-gating (damage/pickup blocked throughout `ROUND_INTRO`) plus the 2.0s frozen hold this system produces and preserves (Rule 11) together already prevent any pre-`FIGHTING` harm. Adding a *second* protection layer (an explicit immunity timer) inside Stickman Spawning would be redundant and was explicitly rejected for MVP scope.

### E10 — Cached roster staleness after arena unload

- **If a system calls `get_all_stickmen()` or `get_player_stickman()` after the arena has been unloaded but before the next round's `spawn_all()` has run** (e.g., during `POST_ROUND` or `MATCH_END`): the cached array still holds references to now-freed `RigidBody2D` instances. Callers must check `is_instance_valid()` before dereferencing, matching the defensive pattern `weapons.md` Edge Case E18 already establishes for a similar freed-instance scenario. Stickman Spawning does not proactively clear the cache on arena unload in MVP (it has no subscription to `arena_unloaded` in this GDD's scope) — the next `spawn_all()` call replaces the array wholesale before `FIGHTING` begins again, so the staleness window is bounded to the `POST_ROUND`/`MATCH_END`/`MATCH_SETUP` states, during which no gameplay system should be querying live stickman state anyway (per RSM's Permission Matrix — damage/pickup/AI are all Blocked in those states).

### E11 — Corpse persists into the next round's spawn call (should never happen)

- **If, due to a defect elsewhere, a dead stickman from the previous round were still parented under the arena root when the *next* round's `spawn_all()` runs**: this cannot occur under the documented RSM ordering (Rule 6's unload-before-reload sequencing frees every child of the arena root, dead or alive, before `ROUND_INTRO`'s `spawn_all()` call is ever reached). If observed, it is a Round State Machine or Arena Loader ordering defect, not a Stickman Spawning defect — this system has no corpse-detection logic of its own (Rule 13).

### E12 — Wobble phase re-randomization across rounds

- **Confirmed automatic, no special handling needed**: because every stickman is a brand-new instance each round (Rule 5 — arena unload frees the previous round's nodes; nothing is pooled or reset-in-place), each call to `WobbleSprite.apply_to(sprite)` in Rule 9 naturally stamps a fresh random `wobble_phase` for that instance. There is no risk of a stickman "remembering" last round's phase, mirroring Arena's own documented "fresh page" guarantee for its `TileMapLayer`s (`arena-map-loader.md` Visual Requirements).

## Dependencies

### Upstream (this system depends on)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Arena / Map Loader** | Hard | `get_stickman_spawn_points() -> Array[Marker2D]` (via RSM); markers carry `facing_direction` | Consumed as-is; Spawning does not validate Arena's rotation logic (Formula F1 composes with it). |
| **Round State Machine** | Hard (inverted — RSM is the caller) | `spawn_all(spawn_points) -> Array[Stickman]` called at `ROUND_INTRO` entry, after `arena_loaded` | RSM also owns the post-spawn freeze re-assertion and the `FIGHTING`-entry unfreeze (Rule 11). |
| **Movement** | Hard (composition) | The stickman scene root IS the Movement `RigidBody2D` (movement.md Rule 1); Spawning writes `linear_velocity`, `angular_velocity`, position, rotation, freeze | Spawning never configures Movement's tuning knobs. |
| **Health & Damage** | Hard (composition) | Sets `current_hp = MAX_HP`, `pending_knockback = ZERO` | Matches H&D's documented Spawning contract. |
| **Weapons** | Hard (composition) | Sets `held_weapon = null`; provides the `HandAnchor` node Weapons follows | Matches Weapons' documented Spawning contract; `HandAnchor` ownership newly claimed here. |
| **Combat / Hit Detection** | Hard (composition) | `HeadHitbox` + `BodyHitbox` exist in the shared prefab per Combat Rule 2 geometry | Matches Combat's documented Spawning contract. |
| **Crayon Wobble Shader** | Hard | `WobbleSprite.apply_to(sprite)` per stickman sprite | One-way; shader unaware of Spawning. |

### Downstream (systems that depend on this one)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Round State Machine** | Soft | Calls `spawn_all()` synchronously and proceeds; no signal dependency (return value is sufficient for RSM's own needs) | RSM does not subscribe to `stickmen_spawned` in its own documented contract — that signal is for other, non-caller systems. |
| **Bot AI** (not yet authored) | Hard (forward contract) | Must consume `get_all_stickmen()` / `stickmen_spawned` to find and drive slots 1–3; reads the Rule 9 archetype identity Spawning assigns | Provisional — exact hand-off interface pending Bot AI's own GDD. |
| **HUD** (not yet authored) | Soft (forward contract) | May use `get_player_stickman()` to bind health/weapon display without polling RSM | HUD reads HP/weapon state directly from the stickman node (H&D/Weapons interfaces), not through Spawning. |
| **Input** | None direct | Movement itself pulls from Input; Spawning only flags which stickman is player-controlled | No interface between Spawning and Input. |
| **Camera / View** | None | Camera is static (per Movement's own note) | No interface. |
| **VFX / Particles** | None in MVP | No spawn-in VFX owned by this system | Documented negative requirement. |

### Shared Resources

- **`Stickman_Spawner.spawn_all(spawn_points: Array[Marker2D]) -> Array[Stickman]`** — the canonical public entry point, called exactly once per round by RSM. Naming (`Stickman_Spawner`, not the PascalCase-without-underscore convention used elsewhere, e.g. `HealthDamage`, `CameraShake`) is preserved verbatim to match the literal call sites already committed in the Approved `round-state-machine.md` (Rule 3, Interactions table, Transition Table). Flagged as a minor naming-convention inconsistency for the architecture phase (see Open Questions) — not corrected here to avoid silently breaking an already-Approved GDD's documented interface.
- **`Stickman_Spawner.get_all_stickmen() -> Array[Stickman]`** and **`get_player_stickman() -> Stickman`** — query accessors for systems that do not receive the `spawn_all()` return value directly.
- **`signal stickmen_spawned(stickmen: Array[Stickman])`** — emitted once, synchronously, at the end of `spawn_all()`.
- **`Stickman.tscn`** — the single shared prefab (path TBD in architecture phase, likely `res://assets/characters/Stickman.tscn`), containing the node tree specified in Rule 4. Owned jointly by Movement (root + physics), Combat (hitboxes), Weapons (`HandAnchor`), and this GDD (spawn-time configuration contract). No other GDD may add nodes to this tree without updating this GDD's Rule 4 diagram.
- **`HandAnchor` node** (`Node2D`, local offset `Vector2(25, -10)`) — newly claimed by this GDD; `weapons.md` Rule 3 references "the hand anchor" without naming or placing it. Recommended follow-up: `weapons.md` should be updated to cite this GDD's `HandAnchor` node name/offset explicitly (see Open Questions).

### Registry Candidates

- `stickman_slot_marker_assignment` (formula, F1) — composes with the already-registered `stickman_spawn_rotation`.
- `stickman_slot_archetype_assignment` (formula, F2) — the fixed slot→archetype/controller/color table.
- `player_slot_index` = 0 (constant) — canonical convention already used informally by RSM (`round-state-machine.md` Rule 9's `_round_winner` int convention) and now formalized here.
- `stickman_hand_anchor_offset` = `(25, -10)` px (constant, feel knob) — the `HandAnchor` local position.

### Bidirectional Consistency Note

Status against currently-authored GDDs (verified 2026-07-16):

- **Movement** (✅ Approved): already documents the Spawning contract exactly (Interactions table: "Spawning does not configure Movement parameters"; Downstream table: "sets `linear_velocity = ZERO`, `angular_velocity = 0`, state = `ACTIVE` at spawn"; Bidirectional Consistency Note names Stickman Spawning as a pending forward reference). This GDD satisfies that contract as written. **No edit to `movement.md` required**, but Rule 11 introduces a deviation from its E11 pattern worth a follow-up note there (see Open Questions — not applied in this session, single-file scope).
- **Round State Machine** (✅ Approved): already calls `Stickman_Spawner.spawn_all(...)` and owns freeze/unfreeze exactly as this GDD assumes (Rule 3/4). **No edit required.**
- **Arena / Map Loader** (✅ Approved): already lists Stickman Spawning as a hard dependent consuming `get_stickman_spawn_points()`. **No edit required.**
- **Combat / Hit Detection** (✅ Approved): already documents the exact hitbox composition contract this GDD implements. **No edit required.**
- **Weapons** (✅ Approved): already documents `held_weapon = null` at spawn as a provisional contract; this GDD resolves the previously-unowned `HandAnchor` reference. **Recommended (not applied here, single-file scope)**: a future `weapons.md` revision could cite `HandAnchor` by name.
- **Health & Damage** (✅ Approved): already documents the exact HP/knockback-reset contract this GDD implements. **No edit required.**
- **Crayon Wobble Shader** (✅ Approved): already lists Stickman Spawning as a hard dependent calling `WobbleSprite.apply_to()`. **No edit required.**
- **Bot AI** (Not Started): will need to list Stickman Spawning as a hard upstream dependency once authored (consumer of `get_all_stickmen()` / archetype identity).
- **HUD** (Not Started): will need to list Stickman Spawning as a soft upstream dependency once authored (consumer of `get_player_stickman()`).

The systems-index already lists Stickman Spawning (#11) with dependencies "Arena, Movement" — this GDD's actual dependency set is broader (Arena, Movement, RSM, H&D, Weapons, Combat, Crayon Wobble Shader) and the index entry should be widened when the index is next updated (flagged, not edited here — single-file scope per task instruction).

## Tuning Knobs

Stickman Spawning has very few knobs of its own — most values it applies are owned and tuned by other systems (Movement's physics defaults, H&D's `MAX_HP`, Combat's hitbox geometry). Its own genuine tunable surface is small.

### Feel knobs

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| `stickman_hand_anchor_offset` | Vector2 (px, local) | `(25, -10)` | x: 15–35, y: −20–0 | Too close to center: held weapons visually clip into the body silhouette | Too far: held weapons look detached, "floating" away from the stickman |

### Gate knobs

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| `bot_archetype_assignment_mode` | enum {`FIXED`, `SHUFFLED_PER_MATCH`} | `FIXED` | — | N/A (binary choice) | `SHUFFLED_PER_MATCH` adds meta-variety (bots don't always look the same relative to each other match-to-match) at the cost of losing the "bot_a is always Sky Blue" mnemonic some players may build over many sessions; deferred to playtest feedback (Open Questions) |

### Locked (not knobs — change requires GDD revision)

| Locked value | Value | Reason it is locked |
|---|---|---|
| `STICKMAN_COUNT` (registry `rsm_stickman_count`) | 4 | Owned by RSM/game-concept (1 player + 3 bots). Changing ripples through Arena's spawn pool, RSM's win-crediting, and this GDD's slot table. |
| `player_slot_index` | 0 | RSM's `_round_winner` int convention and this GDD's F1/F2 both assume slot 0 = player. Changing requires coordinated revision across both GDDs. |
| Stickman prefab structure (Rule 4 node tree) | Single shared `Stickman.tscn` | Movement Rule 8 uniformity — no player-specific or bot-specific scene variants permitted. |
| `HeadHitbox` / `BodyHitbox` geometry | Combat Rule 2 (r=15px; 50×70px) | Owned and Locked by Combat — Spawning implements, never redefines. |
| `MAX_HP` at spawn | 100 | Owned and Locked by Health & Damage — Spawning implements, never redefines. |
| No auto-unfreeze after spawn-time freeze-teleport (Rule 11) | freeze stays `true` | Prevents the deferred-unfreeze race with RSM's own freeze re-assertion (E8). Changing this requires re-verifying RSM's `ROUND_INTRO`/`FIGHTING` freeze ownership. |
| No mid-round respawn | N/A | Round-based elimination per `game-concept.md`. A respawn mode would be a scope addition, not a tuning change. |

### Knob Interactions

- `bot_archetype_assignment_mode` interacts with Art Bible 4.3's semantic color rules only cosmetically — even under `SHUFFLED_PER_MATCH`, the fixed rule "player is always Mr. Sketch Pink, never a bot" (Art Bible 4.3 reserved-color rule) is never violated; only which of the three *bot* colors lands on which bot slot would vary.
- `stickman_hand_anchor_offset` has no interaction with Movement's physics knobs (it is a purely visual/composition offset, read by Weapons, never by the physics solver) — but it does interact with whichever weapon-sprite pivot convention Weapons/art eventually settle on; both should be tuned together during the Weapons visual pass.

## Visual/Audio Requirements

### Visual

**No spawn-in animation or VFX in MVP.** Stickmen appear frozen-but-fully-rendered the instant `spawn_all()` completes — there is no fade-in, no "poof" particle, no scale-up tween. The round's entire visual "reveal" beat belongs to RSM/Arena's expanding intro circle (`round-state-machine.md` Rule 3), which plays over the same 2.0s window the stickmen sit frozen. Stickman Spawning does not compete with or duplicate that reveal.

**Wobble intensity at spawn is baseline (1.0)** — Spawning never sets an elevated `wobble_intensity` at spawn time; that parameter is reserved for Combat's hit-spike (2.7) and death-dissolve (3.0) modulation per `crayon-wobble-shader.md`. A freshly spawned stickman wobbles at the same baseline amplitude as one that has been standing still for a minute.

**Visual identity assignment (Rule 9) is the single most important visual contract this system owns**: fill color + head-fill pattern must be applied correctly and distinctly to all 4 slots every round, with zero exceptions, per Art Bible 3.1/4.3 (cited, not redesigned by this GDD).

**Negative requirements (visual elements Stickman Spawning does NOT own)**:

| Visual element | Correct owner | Why not Stickman Spawning |
|---|---|---|
| Round-intro expanding circle | Round State Machine | RSM instantiates it independently at `ROUND_INTRO` entry (Rule 3) |
| HP-state fill desaturation (Wounded/Critical) | Health & Damage / renderer | Dynamic, HP-driven, re-evaluated continuously — not a one-time spawn assignment |
| Held-weapon sprite | Weapons | Weapons positions its own sprite each `_process` using the `HandAnchor` this GDD provides |
| Hit-spike / death-dissolve wobble modulation | Combat / Pre-Post-Round Screens | Both are runtime, event-driven modulations of the baseline this GDD sets |

### Audio

**Stickman Spawning owns zero audio events in MVP.** The `round_intro_scratch` sting that plays during the same window this system's spawn call occupies is owned and triggered by RSM (`round-state-machine.md` Rule 3), not by Spawning. There is no "stickman appears" SFX in MVP scope.

## UI Requirements

This system has **no direct UI requirements**. It never touches a `Control` node and never renders anything to the HUD `CanvasLayer`. Its only relevance to UI is indirect: HUD (once authored) may use `get_player_stickman()` to discover which node to bind its health/weapon display to, but HUD reads the actual displayed values (HP, held weapon) from Health & Damage and Weapons directly, per those systems' own documented interfaces — not from Stickman Spawning.

## Acceptance Criteria

### H1 — Functional Behavior (Logic, BLOCKING)

Test location: `tests/unit/stickman_spawning/` for **[pure logic]**; `tests/integration/stickman_spawning/` for **[sim]**

- **AC-SS-F01 — `spawn_all()` produces exactly 4 stickmen** [pure logic]: GIVEN 4 valid `Marker2D` inputs, WHEN `spawn_all()` runs, THEN the returned array has length 4 AND `get_all_stickmen()` returns the same 4 references.
- **AC-SS-F02 — Slot-to-marker assignment matches array order** [pure logic]: GIVEN 4 markers `[A, B, C, D]`, WHEN `spawn_all()` runs, THEN slot 0's `global_position == A.global_position`, slot 1 == B, slot 2 == C, slot 3 == D (Formula F1).
- **AC-SS-F03 — Facing direction applied as initial rotation** [pure logic]: GIVEN a marker with `facing_direction = Vector2(0, -1)` (pointing up), WHEN the stickman is configured, THEN `global_rotation ≈ facing_direction.angle()` (±0.001 rad).
- **AC-SS-F04 — Physics reset is exact** [pure logic]: GIVEN any prior residual `linear_velocity`/`angular_velocity` on a freshly instantiated node (should not occur, but tested defensively), WHEN `spawn_all()` configures it, THEN `linear_velocity == Vector2.ZERO` AND `angular_velocity == 0.0` exactly.
- **AC-SS-F05 — HP and weapon reset is exact** [pure logic]: GIVEN a configured stickman, THEN `current_hp == 100`, `pending_knockback == Vector2.ZERO`, `held_weapon == null`.
- **AC-SS-F06 — Freeze remains true after spawn** [pure logic]: GIVEN a configured stickman, WHEN `spawn_all()` returns, THEN `freeze == true` for all 4 stickmen (Rule 11 — no auto-unfreeze).
- **AC-SS-F07 — Visual identity assignment is bijective** [pure logic]: GIVEN all 4 slots configured, THEN all 4 fill colors are distinct AND all 4 head-fill patterns are distinct (Formula F2 table).
- **AC-SS-F08 — Player slot is always index 0** [pure logic]: GIVEN `spawn_all()` runs, THEN `get_player_stickman()` returns the same instance as `get_all_stickmen()[0]`, AND its fill color equals Mr. Sketch Pink `#E8829A`.
- **AC-SS-F09 — Hitboxes present with correct geometry** [static analysis + pure logic]: GIVEN a spawned stickman, THEN it has exactly one `HeadHitbox` (`CircleShape2D`, radius 15px ±0.01) and one `BodyHitbox` (`CapsuleShape2D`, 50×70px ±0.01) child, both on collision layer `WEAPON_HITBOX` (5), both `monitorable=true`/`monitoring=false`.
- **AC-SS-F10 — `HandAnchor` present at documented offset** [pure logic]: GIVEN a spawned stickman, THEN it has a `HandAnchor` `Node2D` child at local position `(25, -10)` (±0.5px, current tuning default).
- **AC-SS-F11 — `stickmen_spawned` signal fires with correct payload** [sim]: GIVEN `spawn_all()` is called, WHEN it completes, THEN `stickmen_spawned` fires exactly once with an array of 4 valid stickman references, in slot order.

### H2 — Cross-System Integration (Integration, BLOCKING)

Test location: `tests/integration/stickman_spawning/`

- **AC-SS-I01 — Stickmen are parented under the arena scene root** [sim]: GIVEN a loaded arena scene and `spawn_all()` is called, THEN all 4 returned stickman nodes have `get_parent() == arena_scene_root`, AND unloading the arena (`queue_free()` on the root + `tree_exited`) frees all 4 nodes (no orphans).
- **AC-SS-I02 — Freeze-hold survives RSM's re-assertion (E8 regression)** [sim]: GIVEN `spawn_all()` completes (freeze=true, no deferred unfreeze queued) and RSM's `ROUND_INTRO` Rule 3 immediately re-asserts `freeze = true`, WHEN one full frame (including the deferred-call flush point) elapses, THEN `freeze` is still `true` for all 4 stickmen — it must NOT flip to `false` from any queued deferred call originating in `spawn_all()`.
- **AC-SS-I03 — Wobble material is per-instance** [sim]: GIVEN 4 stickmen spawned in the same `spawn_all()` call, WHEN each sprite's `ShaderMaterial.get_shader_parameter("wobble_phase")` is queried, THEN no two of the 4 values are identical (matches `crayon-wobble-shader.md`'s own per-instance uniqueness acceptance criterion).
- **AC-SS-I04 — Player and bot instances are structurally identical** [static analysis]: GIVEN the 4 instantiated stickman nodes, WHEN their scene structure is compared (node names, child types, hitbox geometry, `HandAnchor` offset), THEN all 4 are structurally identical — only fill color, head-fill pattern, position/rotation, and controller-assignment flag differ (Movement Rule 8 uniformity, verified from the Spawning side).

### H3 — Edge Cases (Logic, BLOCKING)

- **AC-SS-E01 — Fewer than 4 markers aborts cleanly** [pure logic]: GIVEN `spawn_all()` is called with an array of length < 4, THEN it returns an empty array, logs a fatal error, AND no partial stickmen are added to the scene tree.
- **AC-SS-E02 — Missing `facing_direction` is consumed without crashing** [pure logic]: GIVEN a marker with `facing_direction == Vector2.ZERO`, WHEN the stickman is configured, THEN `global_rotation == 0.0` and no error/exception is raised (F3 boundary).
- **AC-SS-E03 — Missing shader resource does not block spawn** [sim]: GIVEN `WobbleSprite.apply_to()` fails (simulated missing shader resource), WHEN `spawn_all()` runs, THEN the stickman is still fully configured (position, HP, hitboxes, controller) and present in the returned array — only the visual wobble is absent.

### H4 — Performance (Advisory)

- **AC-SS-P01 — `spawn_all()` completes within one frame** (ADVISORY, manual smoke): GIVEN 4 stickmen are instantiated and fully configured, WHEN measured in a Web export on integrated-GPU mid-range hardware, THEN total `spawn_all()` execution time is < 5ms (well under the 16.6ms frame budget, leaving headroom for RSM's same-frame intro-circle setup). Evidence: `production/qa/smoke-[date].md`.

### H5 — Visual Quality (Advisory, ADVISORY GATE)

Evidence: screenshot + lead sign-off in `production/qa/evidence/`.

- **AC-SS-VQ01 — Player is instantly recognizable** (proxy + sign-off): GIVEN a screenshot of all 4 freshly spawned stickmen side by side, WHEN a first-time viewer is asked "which one is the player?" without prior instruction, THEN they correctly identify the hollow-headed pink stickman on first glance (target: 100% correct across a small informal sample, per Pillar 1's design test).
- **AC-SS-VQ02 — Three bots are mutually distinguishable** (proxy + sign-off): GIVEN the same screenshot, WHEN asked to describe each bot separately, THEN a viewer can articulate 3 distinct descriptions (color and/or head-fill) without needing to count position.

### Story Classification

| AC Group | Story Type | Gate Level | Test location |
|---|---|---|---|
| H1 (Functional Behavior) | Logic ([pure logic]/[static analysis]) + Integration ([sim]) | BLOCKING | `tests/unit/stickman_spawning/` + `tests/integration/stickman_spawning/` |
| H2 (Cross-System Integration) | Integration | BLOCKING | `tests/integration/stickman_spawning/` |
| H3 (Edge Cases) | Logic | BLOCKING | `tests/unit/stickman_spawning/edge_cases_test.gd` |
| H4 (Performance) | Config/Data (manual smoke) | ADVISORY | `production/qa/smoke-[date].md` |
| H5 (Visual Quality) | Visual/Feel | ADVISORY | `production/qa/evidence/` |

H1–H3 BLOCKING criteria must pass before this story is marked Done. H4–H5 ADVISORY criteria should be resolved before shipping the visual-legibility contract but do not block technical completion.

## Open Questions

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-1 | Should `bot_archetype_assignment_mode` default to `FIXED` or `SHUFFLED_PER_MATCH` for MVP? This GDD defaults to `FIXED` for determinism/testability, but shuffling might add welcome meta-variety across a long play session. | game-designer + playtest | Try `FIXED` for Sprint 1; gather informal playtest feedback on "do the bots feel too samey match-to-match" before considering the shuffle mode. | Sprint 1 Week 2 |
| OQ-2 | Is the `HandAnchor` offset `(25, -10)` px correct once actual weapon sprites exist? This GDD claims the value provisionally (Weapons left it unowned); it has not been visually validated against real weapon art. | game-designer + Weapons + art | Revisit during the Weapons visual pass / first asset-spec session for held-weapon sprites. | Sprint 1 Week 3 (Weapons asset spec) |
| OQ-3 | Should there be a dedicated `spawn_failed` signal (mirroring Arena's `arena_load_failed`) for RSM to listen to if `spawn_all()` aborts (E1/E5)? Currently RSM has no defined recovery path for a Stickman Spawning failure — it assumes `spawn_all()` always succeeds. | systems-designer + RSM owner | Requires a coordinated RSM revision (`round-state-machine.md`), out of this GDD's single-file scope. Flag for the next `round-state-machine.md` revision pass or architecture phase. | Architecture phase |
| OQ-4 | Should `movement.md`'s Bidirectional Consistency Note be amended to mention the round-start freeze-hold variant (Rule 11 of this GDD) as a documented deviation from its own E11 pattern? `movement.md` is Approved; this GDD does not edit it. | game-designer | Small addendum to `movement.md`'s Bidirectional Consistency Note next time that file is revised; low risk, non-blocking (the deviation is fully documented from this GDD's side already). | Next `movement.md` revision or `/consistency-check` pass |
| OQ-5 | Should `weapons.md` be updated to name the `HandAnchor` node explicitly, now that this GDD has claimed and placed it? `weapons.md` is Approved; this GDD does not edit it. | game-designer | Small addendum to `weapons.md` Rule 3, non-blocking. | Next `weapons.md` revision or `/consistency-check` pass |
| OQ-6 | Naming inconsistency: `Stickman_Spawner` (underscore) vs. the project's PascalCase class-naming convention (`technical-preferences.md`) and vs. other cross-system references like `HealthDamage`/`CameraShake`/`AudioBus` (no underscore). Preserved here to match RSM's already-Approved literal call sites. | lead-programmer + game-designer | Resolve during the architecture phase — either rename consistently everywhere (requires touching the Approved `round-state-machine.md`) or formally accept the underscore form as this system's canonical name. | Architecture phase |
| OQ-7 | Should the systems-index (#11) dependency list be widened from "Arena, Movement" to the full set this GDD actually depends on (Arena, Movement, RSM, H&D, Weapons, Combat, Crayon Wobble Shader)? | game-designer | Update `design/gdd/systems-index.md` in a follow-up pass — not edited in this session (single-file scope). | Immediately after this GDD's review |
| OQ-8 | Is a future mid-round respawn mode (battle-royale style, explicitly out of MVP scope per Rule 1 / `health-damage.md`'s own MVP note) worth designing a forward-compatible hook for now, or should it wait entirely for a V1+ GDD revision? | game-designer + producer | Defer — no MVP feature depends on it; revisit only if a V1+ game mode is greenlit. | V1 planning |
