# Arena / Map Loader

> **Status**: Approved (2026-07-05 — lean re-check passed; see review log)
> **Author**: Francesco Guidieri + game-designer (orchestrator) + level-designer + technical-artist (specialists TBD per section)
> **Last Updated**: 2026-07-05
> **Implements Pillar**: Le Armi Sono il Dramma (primary), Round Veloci, Decisioni Grosse (primary), Caos Leggibile (supporting), Vittoria Che Si Sente (supporting)
> **System Layer**: Core Domain
> **Priority Tier**: MVP

## Overview

The **Arena / Map Loader** is the system that materializes the playable space at the start of every round — it loads the hand-crafted arena scene (a `TileMapLayer`-based environment with hand-traced rectangular walls backed by `StaticBody2D` collision, hazard polygons with `Area2D` triggers, and chalk-circle weapon-spawn rings with `Area2D` pickups — per Art Bible Section 3.2 and Rule 10), wires it to the Crayon Wobble Shader at the per-`TileMapLayer` material level (`wobble_intensity ≈ 0.6`, see registry), and exposes a fixed set of named **spawn-point markers** that downstream systems (Stickman Spawning, Weapons, Danger Zone, Bot AI) read to position entities and to compute danger-zone geometry. Mechanically it is a thin layer — for MVP scope (1 hand-crafted map per `design/gdd/game-concept.md`), it loads exactly one Godot `PackedScene` per round and provides a typed query API (`get_stickman_spawn_points()`, `get_weapon_spawn_points()`, `get_arena_bounds()`, `get_round_seed()`). But for the player it is the entire stage: every chase, every loot grab, every "I can't believe I won that with a mop" moment happens *inside* the geometry this loader paints onto the page. Without it there is no space; with it, the four pillars (Caos Leggibile, Le Armi Sono il Dramma, Round Veloci, Vittoria Che Si Sente) all have somewhere to play out.

## Player Fantasy

### Player Engagement: Both

The Arena / Map Loader is invisible infrastructure (the player never thinks "the loader did its job") — but the geometry it produces is the most-engaged surface in the game. Across a 5-10 match session, every player's brain is silently building a map: where the chalk-ring in the corner is, which corridor pinches closest past the always-visible pit (hazards are never hidden — Rule 5's "never blind" principle — but respecting them is a learned skill), which route is shortest from the spawn corner to the rare-weapon zone. The loader doesn't ask for engagement; it produces a space that *earns* engagement match after match.

### Anchor Fantasy

> **"The page knows where the good stuff is — and it wants you to find it before the others do."**

The arena is not a neutral grid. It is a **doodled co-conspirator**: a notebook page that an excited 8-year-old drew with hidden favorites — the chalk-ring in the upper-left corner that always seems to spawn the rare drops, the corridor between the two pit hazards that nobody else seems to notice. When a player commits a full sprint to a corner because they *know* the page will reward them, and they get there a half-second before two converging bots and the felt-tip glow of a Burnt Gold legendary halo blooms onto the chalk ring — that is the loader doing its emotional job. The player feels they have **befriended the page**.

### Pillar Anchor

- **Pillar 2 (Le Armi Sono il Dramma) — primary**: weapon-spawn locations are the loader's most player-visible output. Every chalk ring on the floor is a promise of drama. The arena is the stage on which weapons enter; without legible spawn-point geometry, weapons don't get their drama beat.
- **Pillar 3 (Round Veloci, Decisioni Grosse) — primary**: the arena's compact footprint and visible spawn rings are what make the every-10-seconds decision possible. The player can *see* the choice ("do I commit to the corner ring or play it safe?"). The loader's geometry IS the decision surface.
- **Pillar 1 (Caos Leggibile) — supporting**: the arena reads under chaos because Tier 3-4 elements (walls, ground, chalk rings) stay visually quiet (per Art Bible 3.5) and never compete with Tier 1-2 (weapons, characters). The loader respects the hierarchy by what it draws and what it does not.
- **Pillar 4 (Vittoria Che Si Sente) — supporting**: the arena is *also* the surface on which the post-round trophy scrawl lands and the dissolved corpse of the loser drifts apart. The loader provides the page on which the win is celebrated.

### Design Test

Use this one question to evaluate any arena-related decision (layout, spawn-point placement, hazard geometry, loading flow):

> **"Does this decision give the page a personality the player can learn — or does it make the arena into anonymous geometry?"**

If the decision is the kind a returning player can remember, exploit, and feel rewarded for noticing — keep it. If it is invisible, neutral, or randomized away from learnability — reconsider.

## Detailed Design

### Core Rules

**Rule 1 — Single Authored Scene**

The MVP arena is authored as a single Godot 4.6 `PackedScene` (`Arena.tscn`). The loader does not compose pieces — it loads one scene per round. Procedural composition is explicit non-MVP scope.

**Rule 2 — Three-Layer TileMapLayer Split**

The arena scene contains exactly three `TileMapLayer` nodes, in z-order:

| Layer | Contents | Art Bible Tier | z-index | Wobble Intensity |
|---|---|---|---|---|
| `TML_Floor` | Notebook-paper floor tiles | Tier 4 | 0 | 0.6 |
| `TML_Walls` | Hand-traced rectangular walls | Tier 3 | 10 | 0.6 |
| `TML_Hazards` | Hazard rims (pit borders, spike-zone overlays) | Tier 3 | 20 | 0.6 |

Chalk rings, scuff marks, and individual hazard polygons are NOT on a `TileMapLayer` — they are loose nodes positioned relative to spawn-point markers (tile-grid alignment would compromise spawn-point precision). Their visual tiers differ by element:

- **Chalk rings + scuff marks**: `Line2D` outlines (see Visual/Audio Requirements) — Tier 4, z-index 5, low visual weight.
- **Individual hazard polygons** (pit pentagons, spike triangles): `Polygon2D` nodes — **Tier 3, z-index 20, full legibility**, matching the `TML_Hazards` row in the table above. Hazards are never visually quiet: Pillar 1 (Caos Leggibile) requires hazards to read instantly under chaos.

These visual nodes are strictly separate from the collision nodes defined in Rule 10 — a hazard's `Polygon2D` draws it; its `Area2D` (Rule 10) detects it.

**Rule 3 — Spawn-Point Taxonomy (typed Marker2D set)**

The loader exposes a fixed set of named `Marker2D` nodes via a typed query API. For MVP:

| Marker group | Count | Purpose | Owner |
|---|---|---|---|
| `StickmanSpawn_A`…`StickmanSpawn_F` | 6 | Pool of stickman start positions; loader picks 4 per round via the F1 rotation pattern (pure modular arithmetic on the round index — no RNG involved) | Stickman Spawning |
| `WeaponSpawn_01`…`WeaponSpawn_06` | 6 | Pool of chalk-ring weapon spawn locations; loader activates 4 per round via F2 rejection sampling, RNG seeded by **Formula F4** (`arena_rng_seed(round_n, match_id) = match_id * 31 + round_n + SEED_BIAS`) — never by round index alone | Weapons |
| `ArenaCenter` | 1 | Single point used as the seed for Danger Zone shrink geometry; MUST equal `get_arena_bounds().get_center()` (Rule 6) | Danger Zone |
| `SafeCorridorHint_N`/`E`/`S`/`W` | 4 | **Normalized direction vectors** (unit length), each pointing inward from its wall toward the playable area; exposed as Bot AI traversal cost hints | Bot AI |

Each `StickmanSpawn` marker carries a `facing_direction: Vector2` metadata field so a stickman never spawns with their back to the arena centre.

**Authoring requirement — subset variety (canonical arena)**: the 6 `WeaponSpawn_*` markers of the canonical `Arena.tscn` MUST be placed such that **at least 8 of the C(6,4) = 15 possible 4-subsets** satisfy Formula F2 (all pairwise distances > `D_min`). This floor (`ARENA_MIN_VALID_SUBSETS = 8`) guarantees per-round subset variety (see AC-H7.1), not mere feasibility. It is enforced by the runtime authoring validation in `Arena.tscn._ready()` (see Formula F2, Authoring guarantee): fewer than 8 valid subsets refuses the `Loaded` state.

**Rule 4 — Per-Round Spawn Selection (deterministic + seeded)**

At each round start, the loader:
1. Reads `round_n` (round index) and `match_id` from the Round State Machine (which sources `match_id` from Save/Load).
2. Seeds an RNG with **Formula F4**: `arena_rng_seed(round_n, match_id) = (match_id * 31 + round_n) + SEED_BIAS`. The seed is never derived from the round index alone — Weapons' rarity roll (weapons.md Formula W-F7) consumes this exact seed via `get_round_seed()`, so replay determinism depends on the full F4 derivation.
3. Selects 4 of the 6 `StickmanSpawn` markers via a rotating pattern (round 1 = A,B,C,D; round 2 = C,D,E,F; round 3 = E,F,A,B) so a player who won from a top-left spawn does not win from the same corner twice.
4. Selects 4 of the 6 `WeaponSpawn` markers via rejection-sampling shuffle (Formula F2): **no two active rings within 200 px of each other in the same round.** This guarantees weapon dispersal. Inactive rings render as faint chalk scuffs, not full chalk rings, so the player learns "this corner *can* hold loot" without seeing it activate every round. The arena scene's `_ready()` runs an authoring-time validation that at least `ARENA_MIN_VALID_SUBSETS = 8` valid 4-subsets exist (Rule 3 authoring requirement); if validation fails, the loader logs an error and the level designer must adjust ring positions.

**Rule 5 — Hazard Layout (MVP arena)**

Exactly **2 pits + 2 spike clusters**. Placement constraints:
- No hazard within 180 px of any active stickman spawn (no spawn-deaths).
- Pits placed off critical traversal corridors but visible from them (player must *choose* to cross near a pit, never be forced through one blind).
- Spike clusters at corridor junctions (punish straight-line rushes; pillar 3 supports tempo interruption).
- No hazard may block the only route between two arena quadrants.

Hazards use the Art Bible 3.2 visual vocabulary: pits = rough pentagon with dashed inner stroke, spike clusters = group of acute triangles (the only acute triangles in the entire game per shape-grammar reservation).

Hazard collision detection (node type, layer/mask, signal contract) is specified in **Rule 10** — the placement constraints above are purely spatial.

**Rule 6 — Spatial Footprint**

Arena outer footprint: **1280 × 720 px** at the game's 1× reference resolution (matches default browser viewport). Usable play area after wall inset: ~1100 × 580 px (90 px inset per side horizontally, 70 px per side vertically: 1280 − 2×90 = 1100; 720 − 2×70 = 580).

**Coordinate frame (pinned — Danger Zone consumes this)**: `get_arena_bounds()` returns `Rect2(position = (0, 0), size = (1280, 720))` — origin at the **top-left** of the footprint. The `ArenaCenter` marker MUST sit at `bounds.get_center()` = (640, 360); `get_arena_center() == get_arena_bounds().get_center()` is an API invariant (asserted at load).

Justification: the usable diagonal is sqrt(1100² + 580²) ≈ 1244 px ≈ **~21 body-lengths** at the 60 px ragdoll body width. A full sprint corner-to-corner takes ~3–4 s, so in a 10-second decision window the player can cross the arena ~2× — keeping pace with Pillar 3.

**Rule 7 — Topology**

The MVP arena is laid out as a **figure-eight**: an outer perimeter (safe but slow), one diagonal shortcut crossing centre (fast but exposed), and two lateral mid-corridors. One single elevated platform (passable in both directions) is the asymmetric feature that rewards positional knowledge. No cul-de-sacs (camping kills the every-10-seconds cadence).

**Rule 8 — Shader Material Application (TileMapLayer-specific)**

Each `TileMapLayer` in the arena assigns a duplicated `ShaderMaterial` in its own `_ready()` via the dedicated helper:

```gdscript
WobbleArena.apply_to_layer(TML_Floor,   0.6)
WobbleArena.apply_to_layer(TML_Walls,   0.6)
WobbleArena.apply_to_layer(TML_Hazards, 0.6)
```

`WobbleArena.apply_to_layer(layer: TileMapLayer, intensity: float)` is a separate helper from `WobbleSprite.apply_to(node)` (per Crayon Wobble Shader GDD) — it duplicates the shared shader material, sets a per-layer `wobble_phase = randf_range(0.0, TAU)`, and sets `wobble_intensity` to the passed value. Loose visual nodes (chalk-ring `Line2D`s per Rule 2, hazard `Polygon2D`s) use the standard `WobbleSprite.apply_to()` helper.

The two helpers exist as separate functions because a `TileMapLayer` operates on an atlas with `TEXTURE_PIXEL_SIZE` relative to the atlas, while a `Sprite2D` operates on a single quad — same parameter contract, different node identity.

**Rule 9 — Asset Pipeline Constraints**

Tile atlases used by `TML_Floor`, `TML_Walls`, `TML_Hazards` must satisfy:
- **≥ 2 px inter-tile padding** (per Crayon Wobble Shader Edge Cases — confirmed safety margin under default `wobble_intensity=0.6`).
- **Max atlas dimensions: 2048 × 2048** (WebGL 2 broad hardware compatibility floor).
- **Recommended tile size: 32×32 or 64×64 px** (64 preferred for floor — visible wobble detail; 32 acceptable for walls).
- **Format: PNG with alpha; import settings `Repeat: Disabled`, `Filter: Linear`, `Mipmaps: Off`.** Mipmaps must be off — they produce seam artifacts at non-integer scale and waste memory.
- **4 px transparent border on the outer edge of the atlas sheet** (per shader GDD).

**Rule 10 — Collision Bodies & Layers (implements Movement Rule 9)**

The authoritative layer/mask table is **Movement GDD Rule 9 (Locked)** — the four layers `WORLD(1)`, `STICKMAN(2)`, `HAZARD_TRIGGER(3)`, `WEAPON_PICKUP(4)` are Movement-owned and locked; this rule implements the Arena side of that contract. All collision nodes below are children of the arena scene (`Arena.tscn`) and are **strictly separate from the visual nodes** — Rule 2's `TileMapLayer`s and loose `Line2D`/`Polygon2D` decorations carry no collision; the physics nodes below render nothing.

| Element | Physics node | `collision_layer` | `collision_mask` | `monitoring` | Owner node (in `Arena.tscn`) |
|---|---|---|---|---|---|
| Walls | `StaticBody2D` + `RectangleShape2D` segments | `WORLD` (1) | 0 (none) | n/a | `Walls/WallBody_*` — one `StaticBody2D` per wall segment |
| Pit hazards (×2) | `Area2D` + `CollisionPolygon2D` | `HAZARD_TRIGGER` (3) | `STICKMAN` (2) | `true` | `Hazards/Pit_*` |
| Spike clusters (×2) | `Area2D` + `CollisionPolygon2D` | `HAZARD_TRIGGER` (3) | `STICKMAN` (2) | `true` | `Hazards/Spikes_*` |
| Weapon rings (×6) | `Area2D` + `CircleShape2D` | `WEAPON_PICKUP` (4) | `STICKMAN` (2) | `true` (active rings) | `WeaponSpawn_*/PickupArea` — child of each ring marker |

- **Walls are explicit `StaticBody2D` segments, NOT TileSet physics layers.** Decision (MVP): hand-placed `RectangleShape2D` segments are transparent in the scene tree, hand-placeable by the level designer, and trivially verifiable in tests; TileSet physics layers hide collision inside atlas metadata. `collision_mask = 0` — walls detect nothing; stickmen detect walls (Movement Rule 9: stickman mask = WORLD(1) + STICKMAN(2)).
- **Hazard `Area2D`s monitor, never block**: each emits `body_entered(body)` / `body_exited(body)` for stickman bodies; the **Hazard / Danger Zone system** is the consumer of these signals (the loader wires nothing — the `Area2D` nodes live in the scene; downstream systems connect after `arena_loaded`). A stickman passes through a hazard area physically unimpeded.
- **Weapon-ring `Area2D`s** implement the pickup contract Weapons expects (weapons.md Rule 2: "a stickman walks into a chalk-ring `Area2D`"): one `Area2D` per `WeaponSpawn_*` marker, all 6 present in the scene. The loader sets `monitoring = true` on the 4 active rings and `monitoring = false` on the 2 inactive rings immediately after spawn selection (Rule 4), so inactive scuffs never fire pickup signals.
- **Layer validation at load**: `Arena.tscn._ready()` asserts every collision node carries exactly the layer/mask assignments above; any mismatch is an authoring error → `arena_load_failed`.

### States and Transitions

The Arena / Map Loader has a small, explicit state machine:

| State | Description | Entry trigger | Exit trigger |
|---|---|---|---|
| `Idle` | No arena loaded; loader is waiting | System start | `request_load(arena_id)` from Round State Machine |
| `Loading` | `PackedScene` is being loaded; shader materials being assigned to TileMapLayers | Receipt of `request_load` | All three `TML_*.material` are assigned and ready signal fires |
| `Loaded` | Arena instantiated, spawn markers query API is live, downstream systems can read | Internal load complete | `request_unload()` from Round State Machine |
| `Unloading` | Arena scene being removed from the tree, materials freed | Receipt of `request_unload` | Scene queue_free completes |

Transitions are linear: `Idle → Loading → Loaded → Unloading → Idle`. No skip-states. The loader emits two signals: `arena_loaded(arena_id: StringName)` (for downstream systems to begin querying) and `arena_unloaded()` (for cleanup).

A best-of-3 match performs Loading → Loaded → Unloading three times (once per round). Even though the scene is the same `Arena.tscn`, the loader re-instantiates it each round so the round-seeded spawn selection (Rule 4) re-runs and the wobble shader's `wobble_phase` is re-randomized — keeping the visual personality fresh.

**Loading strategy (MVP)**: synchronous `load()` + `instantiate()`. This is acceptable against the < 100 ms load AC (AC-H5.2) because the `PackedScene` resource enters Godot's resource cache on the first `request_load` of the match (RSM `MATCH_SETUP`); rounds 2–3 re-instantiate from the cached resource, paying only instantiation cost. `load_threaded_request` is explicitly NOT needed for the MVP single-arena scope.

### Interactions with Other Systems

| Other System | Direction | Interface | Notes |
|---|---|---|---|
| **Crayon Wobble Shader** (upstream, hard) | Loader reads | Three `TileMapLayer.material` properties assigned via `WobbleArena.apply_to_layer()`; chalk rings and hazard polygons assigned via `WobbleSprite.apply_to()` | Loader is the system that wires the shader to environment geometry. If the shader resource is renamed/moved, the loader breaks. |
| **Round State Machine** (downstream, hard) | Loader emits | `request_load(arena_id)` and `request_unload()` are RSM-issued; `arena_loaded` and `arena_unloaded` signals are loader-issued | RSM owns the round lifecycle; loader is a service it calls. |
| **Stickman Spawning** (downstream, hard) | Loader exposes | `get_stickman_spawn_points() -> Array[Marker2D]` returns the 4 active markers for the current round | Stickman Spawning reads `facing_direction` metadata on each marker. |
| **Weapons** (downstream, hard — weapons.md, includes weapon spawning) | Loader exposes | `get_weapon_spawn_points() -> Array[Marker2D]` (4 active rings); `get_round_seed(round_n: int) -> int` (F4 seed, consumed by rarity roll W-F7); ring `Area2D` `body_entered` pickup signals (Rule 10); `get_arena_bounds()` (projectile despawn) | Inactive rings (the 2 that did not roll this round) render as faint scuffs and have `monitoring` disabled; not exposed via the API. |
| **Danger Zone** (downstream, hard) | Loader exposes | `get_arena_center() -> Vector2` and `get_arena_bounds() -> Rect2`; hazard `Area2D` `body_entered`/`body_exited` signals (Rule 10) | Danger Zone uses the centre as the shrink-toward point and the bounds to clamp its starting boundary. Bounds contract: origin (0,0), `center == bounds.get_center()` (Rule 6). The Hazard/Danger Zone system is the consumer of hazard trigger signals. |
| **Bot AI** (downstream, soft) | Loader exposes | `get_safe_corridor_hints() -> Array[Vector2]` returns the 4 cardinal hint vectors | Soft because Bot AI works without these (just less efficient pathing). |
| **HUD** (downstream, none) | — | No interface | HUD is on a `CanvasLayer` above the world; arena loader never touches HUD. |
| **VFX / Particles** (orthogonal) | — | No interface | Particles do not inherit the wobble shader (per shader GDD); arena loader does not interact with VFX. |

## Formulas

The Arena / Map Loader's mathematical content is selection logic and geometric validation. Four formulas are defined.

### Formula F1 — Stickman Spawn Rotation by Round Index

The `stickman_spawn_rotation` formula selects 4 of the 6 stickman pool markers per round, rotating by a step of 2 every round so the same player never starts from the same corner twice in a best-of-3.

```
first_index(n) = posmod(n * 2, 6)
selected_indices(n) = [ posmod(first_index(n) + k, 6) for k in 0..3 ]
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Round index | n | int | 0–unbounded | Round number from Round State Machine (0-based: round 1 = n=0) |
| Step | (constant) | int | 2 (fixed) | Rotation step per round; chosen so cycle length = 3 (= 6/2) |
| first_index | — | int | 0–5 | First marker in the 4-slot window |
| selected_indices | — | int[4] | each in 0–5 | Four consecutive marker indices (mod 6) → A..F |

**Output Range**: Always exactly 4 distinct indices in `[0, 5]`. Cycle length = 3 (the pattern repeats every 3 rounds — for MVP best-of-3 this means each round of a single match has a unique spawn set).

**Implementation note**: `posmod(n * 2, 6)` is used (not Godot's `%` operator) because `%` returns negative results for negative operands. Although `n` should never be negative, `posmod` is a defensive guard.

**Worked example**:

| n | first_index | selected_indices | Spawn markers |
|---|---|---|---|
| 0 | 0 | {0,1,2,3} | A,B,C,D |
| 1 | 2 | {2,3,4,5} | C,D,E,F |
| 2 | 4 | {4,5,0,1} | E,F,A,B |
| 3 | 0 | {0,1,2,3} | A,B,C,D (cycle repeats) |

### Formula F2 — Weapon Ring Activation Eligibility

The `weapon_ring_eligibility` formula tests whether a candidate pair of weapon ring positions may both be active in the same round.

```
dist(ring_i, ring_j) = sqrt((ring_i.x - ring_j.x)² + (ring_i.y - ring_j.y)²)
is_eligible_pair(ring_i, ring_j) = dist(ring_i, ring_j) > D_min
D_min = 200  [px]
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Ring A position | ring_i | Vector2 | within usable area ~1100×580 px | Candidate ring's pixel position |
| Ring B position | ring_j | Vector2 | within usable area ~1100×580 px | Candidate ring's pixel position |
| Min separation | D_min | float (constant) | 200 px (fixed) | Minimum pairwise distance for two rings to coexist active |
| Distance | dist | float | 0–unbounded | Euclidean distance |
| Eligibility | — | bool | {true, false} | Whether this pair may both be active |

**Output Range**: boolean. The strict `>` means a pair at exactly 200 px is **not** eligible — the threshold is exclusive.

**Application**: rejection-sampling shuffle. The selection process is:
1. Shuffle indices 0..5 with the round-seeded RNG (Formula F4).
2. Iterate the shuffled order; accept a ring only if it is eligible against every already-accepted ring (Formula F2 evaluated pairwise).
3. Continue until 4 rings are accepted or the iteration exhausts (only 6 candidates).
4. If fewer than 4 are accepted, retry the shuffle. Cap retries at **100 attempts** (`f2_retry_cap`). On retry exhaustion, run the **deterministic fallback**: enumerate all C(6,4) = 15 possible 4-subsets, compute each subset's minimum pairwise distance, and select the subset that **maximizes that minimum** (max–min). Tie-break: among tied subsets, pick the one with the lexicographically lowest sorted marker indices (e.g., {0,1,2,4} beats {0,1,3,5}). The fallback always emits a warning to the Godot output log noting retry exhaustion; **additionally**, if the chosen subset's minimum pairwise distance is ≤ `D_min` (i.e., the fallback returned an F2-violating subset), it emits `push_warning` naming the subset and the violating distance — downstream consumers (Weapons) still receive 4 rings, but the round is flagged as dispersal-degraded.

**Authoring guarantee** (enforced in `Arena.tscn._ready()`): a runtime assertion enumerates the 15 possible 4-subsets and verifies that **at least `ARENA_MIN_VALID_SUBSETS = 8`** satisfy F2 (Rule 3 authoring requirement). If fewer, the loader emits an error log and refuses to enter `Loaded` state. The floor of 8 guarantees per-round subset variety (AC-H7.1), not mere feasibility; the level designer must place the 6 rings accordingly.

**Zero-distance assertion**: `Arena.tscn._ready()` also asserts that all pairwise distances between the 6 ring markers are `> 0` (no two rings authored at identical pixel positions). Violations are scene authoring errors and must fail the load.

**Worked example**: ring_i = (150, 150), ring_j = (400, 400). dist = sqrt(250² + 250²) ≈ 354 px > 200 → eligible (true). ring_i = (150, 150), ring_k = (300, 250). dist = sqrt(150² + 100²) ≈ 180 px → not eligible (false).

### Formula F3 — Hazard Placement Validation (authoring-time)

The `hazard_placement_validity` formula validates that a candidate hazard position satisfies the spawn-exclusion constraint. Run at **authoring time** during arena scene construction; the MVP arena does not place hazards procedurally at runtime.

```
min_dist(pos, S) = min over m in S of dist(pos, m)
is_hazard_position_valid(pos, S) = min_dist(pos, S) >= R_excl
R_excl = 180  [px]
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Candidate position | pos | Vector2 | within usable area | Where the level designer wants to place a hazard |
| Spawn marker set | S | Vector2[6] | all 6 stickman markers | Full pool, not just per-round active 4 |
| Exclusion radius | R_excl | float (constant) | 180 px (fixed) | = 3 × stickman body width (60 px) |
| min_dist | — | float | 0–unbounded | Distance to nearest spawn marker |
| Validity | — | bool | {true, false} | Whether the candidate position is allowed |

**Output Range**: boolean. `>=` (inclusive) — a candidate at exactly 180 px is the boundary and is permitted.

**Geometric note**: with 6 spawn markers each "consuming" π × 180² ≈ 101,800 px² of forbidden circle, the worst-case forbidden area (no overlap) is ~611,000 px², compared with the ~638,000 px² usable play area. In practice spawn markers are spread, so overlap reduces the forbidden region significantly. The level designer must verify by inspection that hazard placement remains possible after the 6 spawns are placed.

**Worked example**: Candidate pit at arena centre (640, 360). Spawn marker A at (150, 150). dist ≈ sqrt(490² + 210²) ≈ 533 px ≫ 180 → valid (assuming all other markers also farther than 180 px).

### Formula F4 — Per-Round RNG Seed

The `arena_rng_seed` formula derives the deterministic seed used by Formula F2's rejection-sampling shuffle.

```
arena_rng_seed(round_n, match_id) = (match_id * 31 + round_n) + SEED_BIAS
SEED_BIAS = 12345  [arbitrary non-zero constant]
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Round index | round_n | int | 0–2 (MVP best-of-3) | Round number from Round State Machine |
| Match ID | match_id | int | 0–unbounded | Monotonic counter from save data; increments per started match |
| Seed bias | SEED_BIAS | int (constant) | 12345 (fixed) | Guarantees seed ≠ 0 even at degenerate (round=0, match=0) input |
| Seed | — | int (Godot RNG seed) | nonzero, 64-bit | Passed to `RandomNumberGenerator.seed` |

**Output Range**: nonzero int64. Identical inputs (same round_n + match_id) always yield identical seeds (determinism). Different (round_n, match_id) pairs yield distinct seeds within the int64 space.

**Why this structure**: multiplying `match_id` by 31 (a small prime) before adding `round_n` (small int 0–2) avoids collision between adjacent matches and rounds. Adding `SEED_BIAS` ensures the (0, 0) degenerate case does not produce seed = 0, which has implementation-dependent behaviour in Godot's RNG. Knuth multiplicative hashing was considered (P_mix = 2654435761) but is overkill for the small value range used here.

**Worked example**:

| round_n | match_id | seed |
|---|---|---|
| 0 | 0 | 0 + 12345 = 12345 |
| 0 | 1 | 31 + 12345 = 12376 |
| 1 | 1 | 32 + 12345 = 12377 |
| 2 | 1 | 33 + 12345 = 12378 |
| 0 | 42 | 1302 + 12345 = 13647 |

All distinct. None are zero.

**Public exposure**: the loader exposes F4 via **`get_round_seed(round_n: int) -> int`** — Weapons calls this to seed its W-F7 rarity roll (weapons.md), guaranteeing that Arena's ring selection and Weapons' rarity assignment derive from the same deterministic seed. `match_id` is the value the RSM provided at `request_load` time; before any load request (no `match_id` known), the method returns `0` with a warning (see Edge Cases).

## Edge Cases

### State machine misuse

- **If `request_load(arena_id)` is called while the loader is in `Loading` or `Loaded`**: the call is rejected (returns false / no-op) and an error is logged. The Round State Machine must call `request_unload()` first. The loader does NOT silently re-load — that would risk leaking the previous arena instance.
- **If `request_unload()` is called while in `Idle`**: the call is a no-op (no error). Useful for defensive Round State Machine cleanup.
- **If a downstream system calls a query API (`get_stickman_spawn_points()`, `get_weapon_spawn_points()`, `get_arena_center()`, `get_arena_bounds()`, `get_safe_corridor_hints()`, `get_round_seed()`) while the loader is in `Idle`, `Loading`, or `Unloading`**: the API returns an empty array / `Vector2.ZERO` / `Rect2()` / `0` (for `get_round_seed`, when no `match_id` has ever been provided) and emits a warning log. Downstream systems must subscribe to `arena_loaded` before querying. The Round State Machine guarantees this ordering by emitting its own state-change signals after the loader's `arena_loaded`.

### Missing or corrupt resources

- **If the `Arena.tscn` scene file is missing or fails to instantiate**: the loader emits a fatal error log, transitions back to `Idle`, and emits a `arena_load_failed(reason: String)` signal that the Round State Machine listens for to abort the round. No retry — the build is broken.
- **If the Crayon Wobble Shader resource (`crayon_wobble.gdshader`) is missing or fails to compile**: the `WobbleArena.apply_to_layer()` helper logs an error per missing layer assignment but does NOT block load — the arena still functions visually as un-shaded, allowing development work to proceed without the shader. This is intentional: the shader is the visual signature, not a gameplay-critical path.
- **If a required `Marker2D` is missing from the scene** (e.g., `StickmanSpawn_C` removed by accident): scene `_ready()` assertion fails, the load is aborted, and a clear error message names the missing marker. Authoring-time defect; must be caught before runtime.

### TileMapLayer authoring violations

- **If a tile atlas has < 2 px inter-tile padding**: visible bleed appears between tiles when the wobble shader displaces sampling coords near tile edges. Detection: visual review at 4× zoom during asset import. Resolution: re-export the atlas with correct padding. The loader does NOT detect this at runtime — it is enforced by asset-pipeline review (per Crayon Wobble Shader GDD Edge Cases).
- **If a tile atlas exceeds 2048×2048 px**: the texture may fail to load on older WebGL 2 hardware. The Godot import system does not warn about this. Detection: target-platform smoke test on integrated-GPU hardware. Resolution: split the atlas or downscale tile resolution.

### Spawn / weapon ring authoring violations

- **If two `WeaponSpawn` markers are authored at identical positions** (Vector2 distance = 0): the zero-distance assertion in `Arena.tscn._ready()` fires; the loader refuses to enter `Loaded` state. Authoring error; must be fixed before runtime.
- **If the 6 weapon ring positions cluster such that fewer than `ARENA_MIN_VALID_SUBSETS = 8` valid 4-subsets satisfy F2's `D_min = 200 px`**: the runtime authoring guarantee assertion fires (per Formula F2's Authoring guarantee); the loader logs an error and refuses to enter `Loaded` state.
- **If a `StickmanSpawn` marker's `facing_direction` metadata is missing or `Vector2.ZERO`**: the loader logs a warning and assigns a fallback facing direction toward `ArenaCenter`. The match still proceeds, but the player may spawn facing a wall. Detection: warning log; ideally fixed in scene authoring.

### Round / match index edge cases

- **Round 4 or higher (tiebreaker scenarios — non-MVP but possible if added later)**: F1's modular arithmetic handles any positive integer cleanly, but the cycle length is 3 — round 3 and round 0 use the same spawn set. Documented limitation; if a tiebreaker round is ever added, accept that spawn assignments will not be visibly different from round 0. A future fix would be to extend the rotation step or the pool.
- **`match_id` overflow**: F4's seed formula uses int64, which gives ~9.2 × 10¹⁸ matches before overflow — practically unreachable. No mitigation needed.

### Window / viewport mismatch

- **If the browser viewport is rendered at a non-1× scale (e.g., user has DPI scaling, or the Godot viewport is not exactly 1280×720)**: the arena footprint of 1280×720 px is the *content* size; Godot's viewport stretch settings determine how it is presented. The recommended mode is **`viewport` stretch with `keep_height` aspect** (configured in Project Settings > Display > Stretch). The loader does not compensate for viewport size at runtime — it relies on the project-level stretch settings. Documented for the architecture phase to be encoded as an ADR.

### Hot-reload and editor-time edge cases

- **If the developer hot-reloads `Arena.tscn` in the editor while a match is in progress**: all materials reset to declared defaults (per shader GDD); spawn point queries continue to work. Development quirk; no shipped fix needed. Documented so the developer doesn't panic.
- **If the developer modifies a `Marker2D` position in the editor while paused**: the change takes effect on the next round load, not immediately (the loader caches the round-active set after seed roll). Acceptable — the alternative (live update) would mid-round-teleport stickmen, which is worse.

### Best-of-3 same-arena re-instantiation

- **If memory is not released cleanly between round 1 and round 2** (a bug in the Unloading state): repeated load cycles within a match could leak the arena scene instance. Detection: memory profiler shows growth between rounds. Mitigation: the loader's `Unloading` state must call `queue_free()` on the arena root and await the `tree_exited` signal before transitioning to `Idle`. Acceptance Criterion will assert no memory growth across 3 sequential round loads (best-of-3 simulated).

### Empty arena (degenerate state, dev-only)

- **If a developer loads an arena with 0 weapon rings or 0 stickman spawn markers**: the authoring assertion fails (`Arena.tscn._ready()` requires exactly 6 of each). The arena cannot enter `Loaded` state. This is a development guardrail — once the canonical `Arena.tscn` is built, this case should not arise.

## Dependencies

### Upstream (this system depends on)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Crayon Wobble Shader** | Hard | Loader assigns the duplicated `ShaderMaterial` to all three `TileMapLayer` nodes via `WobbleArena.apply_to_layer(layer, intensity)`; loose visual nodes (chalk-ring `Line2D`s per Rule 2, hazard `Polygon2D`s) use `WobbleSprite.apply_to(node)`. Reads the constant `arena_floor_wobble_intensity = 0.6` from registry. | If the shader resource is renamed/moved, the arena scene breaks. The shader does not need to know about the arena (one-way). |
| **Round State Machine** | Hard (inverted — RSM owns timing, loader is a service) | RSM calls `request_load(arena_id)` and `request_unload()`; loader emits `arena_loaded(arena_id)` and `arena_unloaded()` signals. RSM also provides `round_index` for F1 spawn rotation and (via Save/Load) the `match_id` for F4 seed derivation. | RSM must be authored as the loader's caller — see Bidirectional Consistency below. |
| **Save/Load** | Soft (indirect, via Round State Machine) | Loader does not call Save/Load directly — it receives `match_id` as a parameter. | Documented for traceability. |

### Downstream (systems that depend on this one)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Stickman Spawning** | Hard | Calls `get_stickman_spawn_points() -> Array[Marker2D]` after `arena_loaded` signal. Reads `facing_direction` metadata on each marker. | Must subscribe to `arena_loaded` before querying. |
| **Weapons** (weapons.md — includes weapon spawning) | Hard | Calls `get_weapon_spawn_points() -> Array[Marker2D]` (4 active rings); calls `get_round_seed(round_n: int) -> int` (F4 seed consumed by rarity formula W-F7); consumes ring `Area2D` `body_entered` pickup signals (Rule 10); reads `get_arena_bounds()` for projectile despawn. Inactive rings (the 2 not rolled) are not exposed and have `monitoring` disabled. | Adjacency constraint (F2) is owned by the loader — Weapons consumes the rolled list. Rarity-weighted assignment is Weapons-owned (W-F7). Verified bidirectional: weapons.md lists Arena as Hard upstream. |
| **Danger Zone** | Hard | Calls `get_arena_center() -> Vector2` (shrink-toward point) and `get_arena_bounds() -> Rect2` (clamp the starting boundary); the Hazard/Danger Zone system consumes hazard `Area2D` `body_entered`/`body_exited` signals (Rule 10). | Danger Zone GDD (not yet written) will define the shrink curve from these inputs. Bounds contract pinned in Rule 6: origin (0,0), `center == bounds.get_center()`. |
| **Bot AI** | Soft | Calls `get_safe_corridor_hints() -> Array[Vector2]` for traversal cost weighting. | Soft because Bot AI works without these (less efficient pathing). |
| **HUD** | None | No interface. | HUD is on a `CanvasLayer` above the world; loader never touches HUD. |
| **VFX / Particles** | Negative (orthogonal) | No interface. | Particles do NOT inherit the wobble shader (per shader GDD); the loader does not interact with VFX. |
| **Combat / Hit Detection** | None | No interface. | Combat reads/writes shader uniforms on hit-receiver sprites (per shader GDD), not on arena geometry. |

### Shared Resources

- **`WobbleArena.apply_to_layer(layer: TileMapLayer, intensity: float)`** — helper introduced by this GDD. Location TBD in architecture phase. Mirrors `WobbleSprite.apply_to(node)` (per shader GDD) but for `TileMapLayer` nodes. Must duplicate the shared `ShaderMaterial`, set per-layer `wobble_phase = randf_range(0.0, TAU)`, and set `wobble_intensity` to the passed value. **Owned by**: this GDD.
- **`Arena.tscn`** — the canonical MVP arena scene file. Path TBD in architecture phase (likely `res://assets/arenas/arena_01/Arena.tscn`). Must contain: the three `TileMapLayer` nodes; the wall `StaticBody2D` + `RectangleShape2D` segments on `WORLD(1)`, mask 0 (Rule 10); six `StickmanSpawn_*` markers; six `WeaponSpawn_*` markers, each with a `PickupArea` `Area2D` on `WEAPON_PICKUP(4)`, mask `STICKMAN(2)` (Rule 10); the `ArenaCenter` marker at `bounds.get_center()` (Rule 6); the four `SafeCorridorHint_*` normalized direction vectors (Rule 3); the four hazard `Area2D` nodes on `HAZARD_TRIGGER(3)`, mask `STICKMAN(2)` (Rule 10); and the hand-placed hazard `Polygon2D` + chalk-ring `Line2D` visual decorations (Rule 2, Visual/Audio Requirements). **Owned by**: this GDD.

### Bidirectional Consistency Note

Status of the bidirectional rule against currently-authored GDDs (verified 2026-07-05):
- **Crayon Wobble Shader** ✓ lists Arena / Map Loader as a hard dependent.
- **Round State Machine** ✓ authored and conforms: lists Arena as hard bidirectional (calls `request_load`/`request_unload` in `MATCH_SETUP`/`POST_ROUND`; listens for `arena_loaded`/`arena_unloaded`/`arena_load_failed`; provides `round_index` + `match_id` for F1/F4).
- **Weapons** ✓ authored and conforms: weapons.md lists Arena as Hard upstream (`get_weapon_spawn_points()`, F4 seed for W-F7, `get_arena_bounds()`); this doc lists Weapons as Hard downstream (table above).
- **Movement** ✓ owns the Locked collision-layer table (Movement Rule 9) that this doc's Rule 10 implements.
- **Stickman Spawning** (not yet authored): must list Arena / Map Loader as a hard dependent (consumer of `get_stickman_spawn_points`).
- **Danger Zone** (not yet authored): must list Arena / Map Loader as a hard dependent (bounds/center + hazard `Area2D` signals per Rule 10).
- **Bot AI** (not yet authored): must list Arena / Map Loader as a soft dependent (uses corridor hints if available).

The systems-index already lists Arena / Map Loader as a dependency for downstream systems #11, #14, #15, #16. ✓

**Action**: no updates required to the shader, Weapons, RSM, or Movement GDDs (verified above) or to systems-index. Future GDDs (Stickman Spawning, Danger Zone, Bot AI) must respect the bidirectional rule when authored.

## Tuning Knobs

All knobs are exposed as exported constants in the loader's GDScript code (`@export` or `const` per architecture decision in a future ADR). Designer-tunable values are kept tight — most arena geometry is locked because it is hand-authored, not formula-driven.

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| `D_min` (Formula F2 adjacency cutoff) | float (px) | 200 | 150–250 | <150 px: rings can be visually clustered, weapons lose dispersal pillar value (Pillar 2 weakens) | >250 px: valid 4-subsets drop below the `ARENA_MIN_VALID_SUBSETS = 8` floor on the current footprint — the authoring guarantee refuses load; near the floor, the max–min enumeration fallback (F2 step 4) triggers and warns every round |
| `R_excl` (Formula F3 hazard exclusion radius) | float (px) | 180 | 120–240 | <120 px (= 2 body-widths): risk of spawn-deaths if a stickman drifts immediately into a hazard | >240 px: usable hazard placement area shrinks to near-zero on the 1100×580 play area; level-design freedom collapses |
| `SEED_BIAS` (Formula F4 zero-guard constant) | int | 12345 | any positive non-zero int | 0: F4 degenerate at (round=0, match=0); some Godot RNG behaviours may invoke OS entropy on seed=0 | very large: harmless — int64 has headroom |
| `f2_retry_cap` (Formula F2 rejection-sampling retry limit) | int | 100 | 20–500 | <20: rejection sampling may give up before exploring valid permutations; fallback path triggers more often than necessary | >500: in pathological scenes (clustered rings) the loader stalls visibly during load |
| `arena_floor_wobble_intensity` | float (multiplier) | 0.6 | 0.5–0.7 | Owned by shader GDD; this loader reads the registry value. **Do not redefine here.** | — |

### Locked (not knobs — change requires GDD revision)

The following values are intentionally NOT tuning knobs because they shape the system's identity. Changing any of these requires a GDD revision and a `/propagate-design-change` pass:

| Locked value | Value | Reason it is locked |
|---|---|---|
| Stickman spawn pool size | 6 | Coupled to F1 rotation step (2) and active count (4) — the 6/4/2 trio gives cycle length 3 = best-of-3 round count. |
| Stickmen active per round | 4 | Equals player count (1 + 3 bots) per game-concept. |
| Weapon ring pool size | 6 | Provides 6-choose-4 = 15 permutation space for per-round variation; smaller pool collapses variety. |
| Weapon rings active per round | 4 | Loot drama (Pillar 2) is calibrated to "always 4 weapons"; reducing makes some rounds starved, increasing makes loot trivial. |
| Hazard count | 2 pits + 2 spike clusters | Tested for the 4-stickman MVP arena. Higher counts violate Pillar 1 (legibility). |
| F1 rotation step | 2 | Coupled to pool size 6 — yields cycle length 3 = best-of-3 match. Other steps (1, 3) break the per-round-distinct property. |
| Arena footprint | 1280 × 720 px | Calibrated to the 60 px ragdoll body width and 2-3 min round length. Changes ripple to camera, danger zone, AI traversal estimates. |
| TileMapLayer count | 3 (Floor / Walls / Hazards) | Calibrated to Art Bible tier hierarchy and draw-call budget. |
| Min valid weapon-ring 4-subsets (`ARENA_MIN_VALID_SUBSETS`) | 8 (of 15) | Guarantees per-round subset variety (Rule 3 authoring requirement, AC-H7.1) — mere feasibility (≥1) would let consecutive rounds repeat identical ring sets. Registry candidate: `arena_min_valid_subsets`. |
| Collision layer/mask assignments (Rule 10) | Per Movement Rule 9 | Movement-owned and Locked — Arena implements, never redefines. Changing requires a Movement GDD revision. |

### Knob Interactions

- `D_min` and the locked weapon-ring pool size (6) jointly determine whether F2 can find a valid 4-subset. On a 1100×580 area, lowering D_min loosens the constraint (more valid arrangements); raising it tightens. **Authoring rule**: every `Arena.tscn` must include a runtime self-test that verifies at least `ARENA_MIN_VALID_SUBSETS = 8` valid 4-subsets exist at the current `D_min` (per Formula F2's authoring guarantee).
- `R_excl` interacts with the locked spawn pool size (6) and arena footprint (1280×720). Increasing `R_excl` shrinks usable hazard area faster than linearly because spawn-exclusion circles overlap. The 638,000 px² of usable area minus the 611,000 px² worst-case exclusion is the headroom — the level designer must check that hazard placement remains possible before tuning `R_excl` up.
- `SEED_BIAS` and `f2_retry_cap` are independent — changing one does not affect the other.

### Tuning Workflow

- `D_min` and `R_excl` are tuned during MVP playtests (week 3-4), not during prototype. Adjust based on observed weapon dispersal feel and hazard fairness reports from playtesters.
- `SEED_BIAS` and `f2_retry_cap` should not be tuned in production — they are defensive constants. If the system requires changing them at runtime, that signals a deeper authoring or scene-content problem.
- `arena_floor_wobble_intensity` is owned by the shader GDD; tuning happens there.

## Visual/Audio Requirements

### Visual responsibilities owned by the loader

- **Wobble phase re-randomization on each instantiation**: every round, the loader re-instantiates `Arena.tscn`. The `WobbleArena.apply_to_layer()` call in each `TileMapLayer._ready()` sets `wobble_phase = randf_range(0.0, TAU)`. The "fresh page" feeling on round 2 vs round 1 is a *passive consequence* of correct re-instantiation, not a loader-authored behaviour. If the arena scene were ever reused via `reset()` instead of `queue_free()` + reload, this effect breaks silently. **Authoring contract**: the loader MUST re-instantiate per round, never reset-in-place.
- **Inactive chalk-ring scuff rendering**: the 2 inactive `WeaponSpawn` markers that did not roll this round must render as visually distinct from the 4 active rings. Spec:
  - **Active ring**: full chalk-circle scrawl per Art Bible 3.2 — never filled, slightly broken, Crayon Black `#1A1A2E` outline, 1.5 px stroke (Tier 4 floor, z-index 5), wobble intensity 0.6.
  - **Inactive ring**: same `Line2D` node (Rule 2), but `modulate.a = 0.25` (25% opacity), width reduced to 0.8 px effective. Wobble unchanged — the scuff still breathes, just quietly.
  - Read: "this spot has been drawn before, but not today."
  - Loader sets active/inactive state immediately after spawn selection (Section C, Rule 4 step 3); does NOT defer this to Weapon Spawning.
- **Hazard inner-stroke initial state**: hazard polygons (pits, spike clusters) render their proximity-triggered red inner-stroke (`#D94F3D`, Art Bible 4 + 3.5) at **zero opacity on load**. Loader sets `inner_stroke_opacity = 0.0` as a shader parameter on each hazard `Polygon2D` at instantiation time.

### What the loader does NOT own (negative requirements)

To prevent scope creep during implementation, the following are explicitly NOT loader responsibilities:

- **Pre-round expanding circle (Art Bible 2.2)**: owned by the Round State Machine. Loader exposes `get_arena_center()` and `get_arena_bounds()` so RSM can position/scale the animation; loader does not instantiate, own, or animate the circle.
- **Page-edge darkening during Danger Zone closing (Art Bible 2.4)**: owned by the Danger Zone system. Loader provides bounds; Danger Zone owns the overlay/shader.
- **Hazard proximity-triggered inner-stroke changes**: owned by the Hazard / Danger Zone system. Loader sets initial state (zero opacity); all subsequent state transitions are owned elsewhere.
- **Weapon rarity halos on chalk rings**: owned by Weapon Spawning. Loader owns ring position and initial visual state; halos sit on top.
- **All VFX on or near arena geometry** (impact stars, death dissolves, particles): owned by VFX system. Loader provides arena as a passive surface.

### Asset implications

- **Chalk-ring `Line2D` source geometry** (per Rule 2): each of the 6 `WeaponSpawn` markers is accompanied by a pre-authored `Line2D` child node (`width = 1.5`, `closed = true`) whose points define the broken chalk-circle outline per Art Bible 3.2. Hand-authored point arrays inside `Arena.tscn` (no separate asset file).
- **Hazard geometry nodes**: pits (rough pentagon + inset dashed inner-stroke `Polygon2D`) and spike clusters (acute triangle groups) are `Polygon2D` nodes inside `Arena.tscn`. The "rough" quality is hand-authored vertex placement, not a separate sprite.
- **Optional spike-tip texture overlays** (V1 polish, not MVP): `env_spike_tip_crayon_small.png` (up to 3 variants for visual diversity). Not required for MVP.

> **📌 Asset Spec Flag** — Visual requirements for the Arena / Map Loader are defined here. After the Art Bible is fully approved, run `/asset-spec system:arena-map-loader` to produce per-asset visual descriptions and import-setting specifications (atlas padding, filter/repeat, format).

### Audio responsibilities

**The loader owns no audio.**

- The pre-round chalk-circle scratch SFX accompanying the expanding circle (Art Bible 2.2) is owned by the Round State Machine — it triggers the SFX at the moment it animates the circle.
- **Music track specification — config ownership only**: each arena scene exposes `@export var music_track: AudioStream` on its root. After `arena_loaded` fires, the Round State Machine reads this property and calls `AudioBus.play_music(arena.music_track)`. The loader specifies WHICH track; it never calls `AudioBus` directly. (This split is documented in the Audio GDD's Interactions table.)
- No loading cue, no drop-in sting — the loader is thin infrastructure with no perceptible load duration warranting an audio event.

## UI Requirements

This system has **no UI requirements**.

The Arena / Map Loader is in-world infrastructure — it never touches a `Control` node, never owns a HUD element, never displays a player-facing UI. The HUD (system #17) is on a `CanvasLayer` above the world and reads from Health & Damage / Round State Machine / Weapons, not from the arena loader.

**Negative UI requirement**: per Art Bible 3.4 (UI is stable, not wobbly), any future feature that puts UI text on the arena floor (e.g., a debug overlay, a tutorial pointer) must use a separate `CanvasLayer` and explicitly NOT receive the wobble shader. The loader does not enforce this — it is enforced by control manifest convention once architecture begins.

## Acceptance Criteria

### H1 — State Machine Transitions

- **AC-H1.1**: GIVEN the loader is in `Idle`, WHEN `request_load("arena_01")` is called, THEN the loader transitions to `Loading` within the same frame and the state accessor returns `Loading`.
- **AC-H1.2**: GIVEN the loader is in `Loading` and `Arena.tscn` is valid (all required markers present), WHEN all three `TileMapLayer` materials are assigned by `WobbleArena.apply_to_layer()`, THEN the loader transitions to `Loaded` and emits `arena_loaded("arena_01")`.
- **AC-H1.3**: GIVEN the loader is in `Loaded`, WHEN `request_unload()` is called, THEN the loader transitions to `Unloading` and emits `arena_unloaded()` before the arena root node is freed.
- **AC-H1.4**: GIVEN the loader is in `Unloading`, WHEN the arena root receives `tree_exited` (confirming `queue_free()` completed), THEN the loader transitions to `Idle`.
- **AC-H1.5**: GIVEN the loader is in `Loading` or `Loaded`, WHEN `request_load()` is called again, THEN the call returns false / no-ops, no state change occurs, and an error is logged.
- **AC-H1.6**: GIVEN the loader is in `Idle`, WHEN `request_unload()` is called, THEN no state change occurs, no signal is emitted, no error is logged.
- **AC-H1.7**: GIVEN the loader is in `Loading` and `Arena.tscn` is absent from the filesystem, WHEN the load attempt completes, THEN the loader emits `arena_load_failed(reason)` with non-empty `reason`, transitions to `Idle`, and does NOT emit `arena_loaded`.

### H2 — Query API by State

- **AC-H2.1**: GIVEN the loader is in `Idle`, `Loading`, or `Unloading`, WHEN any of `get_stickman_spawn_points()`, `get_weapon_spawn_points()`, `get_safe_corridor_hints()` is called, THEN the return value is an empty `Array` AND a warning is logged.
- **AC-H2.2**: GIVEN the loader is in `Idle`, `Loading`, or `Unloading`, WHEN `get_arena_center()` is called THEN it returns `Vector2.ZERO`; WHEN `get_arena_bounds()` is called THEN it returns `Rect2()`. Both with warning logs.
- **AC-H2.3**: GIVEN the loader is in `Loaded` (any round), WHEN `get_stickman_spawn_points()` is called, THEN the return is an `Array[Marker2D]` of exactly 4 elements, each with non-zero `facing_direction` metadata.
- **AC-H2.4**: GIVEN the loader is in `Loaded`, WHEN `get_weapon_spawn_points()` is called, THEN the return is an `Array[Marker2D]` of exactly 4 elements.
- **AC-H2.5**: GIVEN the loader is in `Loaded` with `Arena.tscn` at 1× reference resolution, WHEN `get_arena_bounds()` is called, THEN the result is a `Rect2` with size `(1280, 720)`.
- **AC-H2.6**: GIVEN the loader is in `Loaded`, WHEN `get_safe_corridor_hints()` is called, THEN the return is an `Array[Vector2]` of exactly 4 elements, each of unit length (`length()` == 1.0 ± 0.001) and pointing inward (positive dot product with the vector from its wall midpoint toward `ArenaCenter`).

### H3 — Formula Correctness

- **AC-H3.1**: GIVEN `round_n = 0`, WHEN F1 is computed, THEN `selected_indices = [0,1,2,3]`; `get_stickman_spawn_points()` returns markers `A,B,C,D` (any order).
- **AC-H3.2**: GIVEN `round_n = 1`, WHEN F1 is computed, THEN `selected_indices = [2,3,4,5]`; markers `C,D,E,F`.
- **AC-H3.3**: GIVEN `round_n = 2`, WHEN F1 is computed, THEN `selected_indices = [4,5,0,1]`; markers `E,F,A,B`.
- **AC-H3.4**: GIVEN `round_n = 3`, WHEN F1 is computed, THEN `selected_indices = [0,1,2,3]` (cycle repeats from round 0).
- **AC-H3.5**: GIVEN ring_i = `(150, 150)` and ring_j = `(400, 400)` (distance ≈ 354 px), WHEN F2 is evaluated, THEN returns `true`.
- **AC-H3.6**: GIVEN ring_i = `(150, 150)` and ring_k = `(300, 250)` (distance = 180.28 px), WHEN F2 is evaluated, THEN returns `false`.
- **AC-H3.7**: GIVEN ring_i = `(0, 0)` and ring_j = `(120, 160)` (distance = exactly 200 px via 3-4-5 triangle), WHEN F2 is evaluated, THEN returns `false` (boundary is exclusive: `>`, not `>=`).
- **AC-H3.8**: GIVEN ring_i = `(0, 0)` and ring_j = `(120, 161)` (distance = sqrt(120²+161²) ≈ 200.85 px), WHEN F2 is evaluated, THEN returns `true`.
- **AC-H3.9**: GIVEN candidate hazard at `(0, 0)` and nearest spawn at `(180, 0)` (distance = exactly 180 px), WHEN F3 is evaluated, THEN returns `true` (boundary is inclusive: `>=`).
- **AC-H3.10**: GIVEN candidate hazard at `(0, 0)` and nearest spawn at `(179, 0)` (distance = 179 px), WHEN F3 is evaluated, THEN returns `false`.
- **AC-H3.11**: GIVEN `round_n = 0, match_id = 0`, WHEN F4 is computed, THEN returns `12345` (never zero).
- **AC-H3.12**: GIVEN `round_n = 1, match_id = 1`, WHEN F4 is computed, THEN returns `(31 + 1) + 12345 = 12377`.
- **AC-H3.13**: GIVEN the five worked-example pairs (0,0), (0,1), (1,1), (2,1), (0,42), WHEN all F4 seeds are computed, THEN all five values are distinct and none equals zero.
- **AC-H3.14**: GIVEN the loader is in `Loaded` with any valid `Arena.tscn`, WHEN `get_weapon_spawn_points()` is called, THEN the 4 returned markers have all 6 pairwise distances strictly greater than 200 px.

### H4 — Authoring Assertions (Broken Arena Scenes)

> **Testability dependency**: H4 criteria require pre-authored broken-variant scenes in `tests/fixtures/arena/` (e.g., `Arena_missing_spawn_C.tscn`, `Arena_zero_distance_rings.tscn`, `Arena_clustered_rings.tscn`). The level-designer must produce these fixtures before sprint start, OR the programmer exposes a test-only load path that accepts an injected `PackedScene`.

- **AC-H4.1**: GIVEN a test scene identical to `Arena.tscn` with `StickmanSpawn_C` removed, WHEN `request_load()` is called, THEN the loader does NOT enter `Loaded`, emits `arena_load_failed(reason)` with `reason` containing `"StickmanSpawn_C"`.
- **AC-H4.2**: GIVEN a test scene with one `WeaponSpawn_*` marker removed (5 instead of 6), WHEN `request_load()` is called, THEN the loader does NOT enter `Loaded` and emits `arena_load_failed`.
- **AC-H4.3**: GIVEN a test scene where `WeaponSpawn_01` and `WeaponSpawn_02` are at identical positions, WHEN `request_load()` is called, THEN the loader does NOT enter `Loaded` and emits `arena_load_failed` with reason referencing zero-distance.
- **AC-H4.4**: GIVEN a test scene where all 6 weapon rings are within a 100 px radius cluster (no valid 4-subset satisfies F2's `D_min = 200 px`), WHEN `request_load()` is called, THEN the loader does NOT enter `Loaded` and emits `arena_load_failed` with reason referencing the adjacency constraint.
- **AC-H4.5**: GIVEN a test scene with the `ArenaCenter` marker removed, WHEN `request_load()` is called, THEN the loader does NOT enter `Loaded` and emits `arena_load_failed`.
- **AC-H4.6**: GIVEN a test scene with all four `SafeCorridorHint_*` markers removed, WHEN `request_load()` is called, THEN the loader does NOT enter `Loaded` and emits `arena_load_failed`.
- **AC-H4.7**: GIVEN a test scene where `StickmanSpawn_A.facing_direction` is missing or `Vector2.ZERO`, WHEN `request_load()` completes, THEN the loader enters `Loaded`, a *warning* (not error) is logged, and `get_stickman_spawn_points()` returns spawn `A` with a non-zero fallback direction toward `ArenaCenter`.

### H5 — Performance

- **AC-H5.1 (ADVISORY — manual/windowed smoke, NOT headless CI)**: GIVEN the loader is in `Loaded` with `Arena.tscn` instantiated and shader active, no stickmen or weapons present, in a WINDOWED (non-headless) run, WHEN `Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)` is sampled for one frame, THEN the count is ≤ 18. (The draw-call monitor reports nothing meaningful headless — this criterion runs in the windowed smoke, evidence in `production/qa/smoke-[date].md`.)
- **AC-H5.2 (automated, headless)**: GIVEN a headless test that calls `request_load()` and waits for `arena_loaded`, WHEN the wall-clock duration from request to signal is measured, THEN it does not exceed 100 ms.
- **AC-H5.3 (manual smoke, browser)**: GIVEN the game running in Chrome or Firefox on integrated-GPU mid-range hardware (e.g., Intel Iris Xe), WHEN the arena is observed for 60 seconds with no other systems active, THEN sustained frame time does not exceed 16.7 ms (60 fps floor); spikes above 16.7 ms occur ≤ 3 times/second on average. *Tooling: Godot Debugger > Monitors panel + browser-side SpectorJS.*
- **AC-H5.4**: GIVEN a test that completes 3 sequential Idle → Loaded → Idle cycles within a single match, WHEN `Performance.get_monitor(Performance.MEMORY_STATIC_MAX)` is sampled after each full cycle, THEN the peak after cycle 3 does not exceed the peak after cycle 1 by more than 512 KB.
- **AC-H5.5**: GIVEN the three tile atlases used by `TML_Floor`, `TML_Walls`, `TML_Hazards`, WHEN each atlas image is measured (automated import metadata check OR manual inspection), THEN each is ≤ 2048×2048 px AND has ≥ 2 px inter-tile padding AND has a 4 px transparent outer border.

### H6 — Cross-System Integration

- **AC-H6.1**: GIVEN a test double for Stickman Spawning that calls `get_stickman_spawn_points()` immediately on scene start (before `arena_loaded` fires), WHEN the result is evaluated, THEN it is an empty array AND a warning is logged.
- **AC-H6.2**: GIVEN Stickman Spawning connects to the `arena_loaded` signal and queries inside the callback, WHEN a round load completes, THEN the callback receives exactly 4 `Marker2D` instances with non-null global positions.
- **AC-H6.3**: GIVEN the loader is in `Loaded` after a valid round load, WHEN all five query methods are called in sequence, THEN: spawn points = 4 elements; weapon points = 4 elements; center = non-zero `Vector2`; bounds = `Rect2(size=(1280,720))`; corridor hints = 4 non-zero vectors.

### H7 — Best-of-3 Round Re-instantiation

- **AC-H7.1**: GIVEN two sequential round loads with `(round_n=0, match_id=1)` and `(round_n=1, match_id=1)`, WHEN `get_weapon_spawn_points()` is called after each load, THEN the two returned 4-marker sets are not identical (at least one marker differs).
- **AC-H7.2**: GIVEN three sequential round loads with `round_n = 0, 1, 2` for the same match, WHEN `get_stickman_spawn_points()` is called after each, THEN all three sets of 4 markers are mutually distinct (no two rounds share the same 4-marker set).
- **AC-H7.3**: GIVEN two sequential round loads (same arena), WHEN the `wobble_phase` shader uniform is read from each `TileMapLayer.material` after each load, THEN the values from round 1 differ from round 0 for at least one of the three layers (confirms `randf_range(0.0, TAU)` is called fresh per round).
- **AC-H7.4**: GIVEN three complete Idle → Loaded → Idle cycles, WHEN the scene tree is inspected after the third cycle, THEN no arena-related nodes (`Arena`, `TML_*`, `StickmanSpawn_*`, `WeaponSpawn_*`, `ArenaCenter`, `SafeCorridorHint_*`) remain in the scene tree.

### Visual Quality (advisory — human sign-off required)

These criteria cannot be reduced to automated assertions. They require human review.

- **AC-VQ.1**: GIVEN the loader is in `Loaded` in a running browser build, WHEN the arena is observed for 2 seconds, THEN all three `TileMapLayer` surfaces (floor, walls, hazard rims) exhibit visible crayon-wobble animation. Sign-off: lead technical artist, screenshot in `production/qa/evidence/arena-wobble-[date].png`.
- **AC-VQ.2**: GIVEN the loader is in `Loaded` (2 of 6 weapon rings inactive this round), WHEN the arena is observed in a running build, THEN the 2 inactive ring positions are visibly dimmer/faded compared to the 4 active rings. Sign-off: lead artist with screenshot.
- **AC-VQ.3**: GIVEN `Arena.tscn` running in Chrome at 1× resolution with wobble shader active, WHEN floor and wall tiles are observed at 4× zoom, THEN no color fringing or neighbouring-tile bleed is visible at tile seams. Sign-off: technical artist.

### Story Classification and Gate Level

| AC Group | Story Type | Gate Level | Test location |
|---|---|---|---|
| H1 (State Machine) | Logic | BLOCKING | `tests/unit/arena_loader/state_machine_test.gd` |
| H2 (Query API) | Logic | BLOCKING | `tests/unit/arena_loader/query_api_test.gd` |
| H3 (Formula Correctness) | Logic | BLOCKING | `tests/unit/arena_loader/formulas_test.gd` |
| H4 (Authoring Assertions) | Integration | BLOCKING | `tests/integration/arena_loader/broken_scenes_test.gd` |
| H5 (Performance) | Integration | BLOCKING (automated parts) + ADVISORY (manual smoke) | `tests/integration/arena_loader/performance_test.gd` + `production/qa/smoke-[date].md` |
| H6 (Cross-System) | Integration | BLOCKING | `tests/integration/arena_loader/cross_system_test.gd` |
| H7 (Re-instantiation) | Integration | BLOCKING | `tests/integration/arena_loader/reinstantiation_test.gd` |
| VQ (Visual Quality) | Visual/Feel | ADVISORY | `production/qa/evidence/` |

H1–H7 BLOCKING criteria must pass before this story is marked Done. VQ ADVISORY criteria block shipping the visual identity but do not block technical completion of the loader.

### QA Notes

- **Boundary value 200 px (AC-H3.7)**: tests must use coordinates that produce analytically exact integer distances (e.g., the 3-4-5 triangle scaled to (120, 160) → exactly 200.0 px). Float-equality safety is critical — implementation uses strict `>`, so tests at exactly 200.0 must observe `false`.
- **Headless 60 fps (AC-H5.2 vs H5.3)**: headless Godot does not drive a real GPU. The 60 fps requirement is split: automated headless verifies load-time only (< 100 ms); the 60 fps frame-time requirement is a manual smoke check on minimum-spec browser hardware, evidence saved as a smoke-test report.
- **Broken-scene fixtures (H4)**: prerequisite — level-designer authors `tests/fixtures/arena/` variants OR programmer exposes a test-only load path. Resolve before sprint start.

## Open Questions

These questions cannot be answered at the design level — they require validation in prototyping or sprint setup.

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-1 | Does the per-`TileMapLayer` shared `wobble_phase` produce an acceptable arena floor wobble at `intensity = 0.6`, or does it look uncanny (whole floor breathing in lockstep)? Inherited from Crayon Wobble Shader GDD OQ-2. | art-director + technical-artist | Grey-box test: arena scene with default + low intensity, visual review at 1× and 4× zoom | Week 1-2 of MVP |
| OQ-2 | How do we author the broken-arena test fixtures required by AC-H4? Two options: (a) level-designer hand-authors `tests/fixtures/arena/Arena_*.tscn` variants, or (b) programmer exposes a test-only load path that accepts an injected `PackedScene` so each test can construct its broken case in code. | gameplay-programmer + qa-lead | Decide before sprint start; whichever is chosen becomes a story prerequisite. | Sprint 1 planning |
| OQ-3 | Does Godot's `posmod()` behave identically across all platforms (especially Web HTML5 export under WebGL 2)? F1 relies on it for spawn rotation. | gameplay-programmer | Smoke-test on Chrome and Firefox with `round_n` = 0..10 and verify rotation pattern. Should be deterministic — `posmod` is GDScript stdlib, but verify HTML5 export hasn't introduced quirks. | Sprint 1 implementation |
| OQ-4 | Are 1280×720 and 200 px / 180 px / 6-pool numbers actually right at playtest? They are level-designer + systems-designer validated *on paper*; only playtest will confirm round pacing and weapon dispersal feel. | game-designer + playtests | First playtest session week 3-4 of MVP; observe match pacing, time-to-traverse, weapon-grab cadence. | Week 3-4 of MVP |
| OQ-5 | ~~Jolt vs GodotPhysics `Area2D` signal timing?~~ **RESOLVED 2026-07-05 (review): false premise.** Godot 4.6's Jolt-by-default applies to **3D only** — this project's 2D physics is GodotPhysics2D regardless (see `docs/engine-reference/godot/VERSION.md` + ADR-0001 Engine Compatibility). No Jolt comparison is needed. Residual (narrower): fast-moving bodies can tunnel any Area2D — covered by the standard CCD consideration in Combat's projectile rules, not an Arena question. | — | Closed — no action. | Resolved |
| OQ-6 | Should the inactive-ring scuff opacity (`modulate.a = 0.25`) and effective stroke (0.8 px) be tuned during the first playtest, or are these defensible defaults? | art-director + playtests | Ship default; surface in the first playtest report whether players notice or are confused. | Week 3 of MVP |
