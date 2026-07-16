# Weapon Spawning

> **Status**: Draft (authored 2026-07-16 — pending `/design-review`)
> **Author**: game-designer (orchestrator)
> **Last Updated**: 2026-07-16
> **Implements Pillar**: Le Armi Sono il Dramma (Pillar 2) — primary; Round Veloci, Decisioni Grosse (Pillar 3) — primary
> **System Layer**: Feature
> **Priority Tier**: MVP

## Overview

**Weapon Spawning** is the round-start orchestration layer that turns Arena's static marker pool into the 4 live, pickupable weapons a round actually plays with. It owns the `WeaponManager` node — the system that, on Round State Machine's `round_started` signal, consumes exactly the 4 active `WeaponSpawn_*` markers Arena / Map Loader already selected (`get_weapon_spawn_points()`), rolls a weapon type per ring by calling Weapons' rarity-weighted formula (W-F7) against Arena's per-round seed (`get_round_seed(round_n)`, F4), instantiates the 4 weapon scenes at those positions, mounts their rarity halos, and wires each ring's pickup `Area2D` (Arena Rule 10) to a claim handler that hands off to Weapons' pickup semantics (weapons.md Rule 2) and — critically — marks that ring **one-shot depleted** the instant a weapon is claimed. This GDD does NOT own weapon behavior (swing/fire/throw, consume rules, per-weapon damage/knockback — all weapons.md Rules 1-9), does NOT own marker geometry or the spatial adjacency constraint (all arena-map-loader.md Rules 3-4, F1-F2), and does NOT own mid-round drop-on-death loot (weapons.md Rule 9 creates those independently, outside this system's ring registry). What it uniquely owns is the **lifecycle glue between the two**: which of the 6 markers are "live" this round, what each one currently holds, whether it has already been claimed, and — the defining MVP ruling — that a claimed ring stays empty for the rest of the round. A round ships with exactly 4 weapons on the page, full stop; that fixed supply is Weapon Spawning's contribution to Pillar 3's "every 10 seconds a decision" cadence and to Pillar 2's loot drama.

## Player Fantasy

### Player Engagement: Indirect (the orchestration is invisible; its consequence is not)

The player never perceives "Weapon Spawning" as a system — they perceive 4 halo-lit chalk rings appearing the instant the intro circle finishes expanding, and they perceive, a beat later, that one of those rings is now just a faded scuff because somebody else got there first. The system is felt entirely through its two visible outputs: the reveal (a promise) and the depletion (a consequence).

### Anchor Fantasy

> **"Four rings light up. Only four. The moment you grab one, a light goes out somewhere on the page — and it isn't coming back on."**

This is the scarcity half of Pillar 2's loot drama that weapons.md's per-weapon identities don't cover on their own: the RACE. Every weapon on the floor is a promise made exactly once per round. Committing to a corner isn't just "will I get there in time" — it's "once I take this, that corner is dead for everyone, including me, for the next two minutes." A player who watches a rival scoop the Epic halo they were running toward doesn't get a consolation re-roll. That ring is a chalk scuff now. The tension isn't renewable; it is the round's entire loot supply, spent as it's claimed.

### Pillar Anchor

- **Pillar 3 (Round Veloci, Decisioni Grosse) — primary**: fixed, non-renewing supply is what makes the loot-race decision *big*. If a depleted ring silently refilled, "which ring do I run for" would degrade into "which ring do I stand near" — the decision would stop costing anything. Scarcity is what makes the choice matter.
- **Pillar 2 (Le Armi Sono il Dramma) — primary (supporting weapons.md)**: the rarity roll (W-F7, called by this system once per ring) is what decides whether a round has a bomb on the page at all. Weapon Spawning is the system that actually rolls the dice and reveals the result, round after round.
- **Pillar 1 (Caos Leggibile) — supporting**: a ring's state (holds a weapon / depleted / never rolled this round) must be legible from the world alone — no UI counter, no text. The halo's presence or absence IS the information.

### Design Test

> **"If a player watches a rival grab the ring they were running for, do they immediately understand — without any UI — that spot is done for this round?"**

If yes, the depletion visual (halo gone, ring reverts to the same faint scuff treatment as a never-rolled marker) is doing its job. If a player keeps circling back to a claimed ring "just in case," the no-refill rule isn't reading and the depletion visual needs to escalate (see OQ-WS-06).

## Detailed Design

### Core Rules

**Rule 1 — System Boundary (read this before anything else)**

Weapon Spawning is the **orchestrator**, not a data owner. It has no formulas of its own for marker selection (that's arena-map-loader.md F1/F2) and no formulas of its own for rarity weighting (that's weapons.md W-F7). Its only original contributions are: (a) the sequencing that calls those two systems in the right order at the right signal, (b) the per-ring **claim state** (UNCLAIMED / DEPLETED) that neither Arena nor Weapons tracks today, and (c) the **no-refill policy** that governs what happens after depletion. The `WeaponManager` node described in weapons.md's Shared Resources section ("owns the spawn flow at `round_started`... location TBD in architecture phase") is claimed here — see Dependencies' Bidirectional Consistency Note for the exact wording change this implies in weapons.md.

**Rule 2 — Ring Pool Consumption (pure read, no re-derivation)**

On `round_started(round_index)` (from Round State Machine, per RSM Rule 4 — emitted at `FIGHTING` entry, guaranteed to fire only after Arena has finished loading, per RSM Rule 3's arena-await ordering):

1. `WeaponManager` calls `arena_loader.get_weapon_spawn_points() -> Array[Marker2D]`. This always returns exactly 4 markers when Arena is `Loaded` (arena-map-loader.md AC-H2.4); Weapon Spawning does not re-validate adjacency or re-roll marker selection — that already happened inside Arena's Rule 4.
2. For each of the 4 returned markers, `WeaponManager` creates one `RingState` entry (Rule 4 / Shared Resources) with `status = UNCLAIMED` and `weapon_type` unset.

**Rule 3 — Per-Ring Rarity Roll Orchestration**

Immediately after Rule 2:

1. `WeaponManager` calls `arena_loader.get_round_seed(round_index) -> int` (Arena Formula F4 — the exact same seed Weapons' own W-F7 worked example is built on).
2. `WeaponManager` calls `Weapons.roll_ring_types(seed, 4) -> Array[int]` — the named, callable contract this GDD depends on for weapons.md's W-F7 math, including the ≥1-Mocio override (weapons.md W-F7's override is applied INSIDE this call; Weapon Spawning trusts the returned array already satisfies "at least 1 Mocio" and performs no override logic of its own).
3. The returned 4-element array is assigned index-for-index to the 4 `RingState` entries created in Rule 2, in the same order `get_weapon_spawn_points()` returned the markers.

**Rule 4 — Weapon Instantiation & Halo Mount**

For each `RingState` (in any order — the 4 rings are independent):

1. `WeaponManager` resolves the weapon scene for `ring.weapon_type` via `Weapons.get_scene_for_type(type) -> PackedScene` (a small lookup Weapons exposes; the actual `.tscn` resources and their internal wiring remain entirely Weapons' domain).
2. Instantiates the scene, sets `global_position = ring.marker.global_position`, and stores the instance on `ring.weapon_instance`.
3. Constructs the rarity halo — a programmatic `Polygon2D` per weapons.md's Rarity halo behavior table (Common Chalk White `#E8E3D8` 35% 1.5px / Rare Sky Blue `#6BAED6` 40% 2px / Epic Deep Purple `#7B5EA7` 40% 3px; Burnt Gold Legendary is RESERVED and must never be constructed in MVP — there is no roll outcome that produces it, per weapons.md W-F7's weight table having 0% Legendary weight) — and wires it via `WobbleSprite.apply_to()`, storing the reference on `ring.halo`.
4. Connects `ring.marker`'s child `PickupArea` (`Area2D`, per Arena Rule 10 — layer `WEAPON_PICKUP(4)`, mask `STICKMAN(2)`, `monitoring = true` because this marker is one of the 4 active ones) `body_entered` signal to a single `WeaponManager`-owned handler bound to this `ring` (Rule 5).

**Rule 5 — Pickup Trigger Handoff (the Area2D → Weapons bridge)**

`WeaponManager`, not the weapon instance itself, is the direct listener on the ring's physical pickup trigger. On `PickupArea.body_entered(body)`:

```
if ring.status != UNCLAIMED: return          # already depleted — no-op, no error (E2 / Rule 6)
if not body.is_stickman_active():            # defensive; mask already filters to STICKMAN(2)
    return
ring.status = DEPLETED                       # atomic: set BEFORE calling into Weapons
Weapons.attach_pickup(body, ring.weapon_instance)   # realizes weapons.md Rule 2's pickup semantics
_deplete_ring_visuals(ring)                  # Rule 6
```

This is the exact moment weapons.md Rule 2 describes ("a stickman walks into a chalk-ring `Area2D`... weapon is attached, `held_weapon` is set") — Weapon Spawning is the system that receives the physical signal and calls into Weapons' contract; Weapons never listens to the ring `Area2D` directly. Setting `ring.status = DEPLETED` **before** calling `Weapons.attach_pickup` makes the guard atomic within a single callback and resolves the same-frame race (E2) identically to weapons.md's own `picked_up` flag precedent (weapons.md E8 / AC-CE-06).

**Rule 6 — Ring Depletion (one-shot, immediate, two-layer visual)**

The instant `ring.status` becomes `DEPLETED`:

1. `ring.halo.queue_free()` — the rarity halo disappears immediately (matches weapons.md's own halo table: "On pickup → halo hides").
2. The underlying Arena chalk-ring `Line2D` (arena-map-loader.md Rule 2) reverts to the **same visual treatment Arena already uses for a never-rolled inactive ring** — `modulate.a = 0.25`, effective stroke 0.8px (arena-map-loader.md's existing inactive-ring spec, reused rather than duplicated). This requires Weapon Spawning to hold a reference to that `Line2D` node — see Dependencies' Bidirectional Consistency Note for the small Arena-side exposure this implies.
3. `ring.weapon_instance` remains alive and owned by the stickman going forward (per weapons.md Rule 3's composition model) — Weapon Spawning's registry keeps only `status` and `weapon_type` for the depleted ring; it does not retain or manage the weapon instance after handoff.

A depleted ring visually reads identically to "this location didn't roll this round" — deliberately. The player does not need to distinguish "never had anything" from "had something, someone took it"; both mean the same thing going forward: nothing here.

**Rule 7 — No-Refill Policy (MVP, Locked)**

A `DEPLETED` ring does **not** receive a new weapon before `round_ended`. This is the central design ruling of this system:

- A round has exactly 4 round-start weapons, period. Once claimed, that supply line is closed for the rest of the round — the only remaining weapon supply is drop-on-death loot (weapons.md Rule 9), which is a wholly separate, unlimited-instance mechanic (Rule 9 below).
- **Why no refill (justification)**: refilling a depleted ring would convert a scarce, one-time decision ("do I commit to this corner") into a renewable resource ("I can camp this corner"). That collapses Pillar 3's every-10-seconds-a-decision cadence into a non-decision (why choose between rings if the one you already lost will come back?), and it creates a snowballing-power dominant strategy risk: a stickman camping a favorable ring (say, the corner that rolled Bomb) could re-arm indefinitely after every throw, breaking the "variety beats balance" trade-off weapons.md's Pillar 2 anchor depends on (a weapon's downside — ammo depletion, one-shot consumption, self-risk — only matters if losing it is a real loss). Frustra-balance framing: the bomb's danger (friendly fire, short fuse) is only a meaningful counterweight to its power if picking it up again isn't free.
- This is explicitly a MVP scope ruling, not a permanent one — see OQ-WS-01 for the V1 reconsideration path.

**Rule 8 — Round-End Cleanup**

On `round_ended(round_index)` (RSM Rule 5, emitted at `KILL_SHOT` entry — before the cinematic freeze, same timing weapons.md's own cleanup already relies on):

1. For every `RingState` still `UNCLAIMED`: `queue_free()` the `weapon_instance` and the `halo` (mirrors weapons.md's own round-end cleanup for held/dropped weapons — an unclaimed round-start weapon is functionally "dropped, never picked up").
2. Disconnect every `PickupArea.body_entered` connection this `WeaponManager` made in Rule 4 (regression guard against duplicate connections when Arena re-instantiates the same `Arena.tscn` next round, per arena-map-loader.md Rule 4's "the loader re-instantiates it each round").
3. Clear the ring registry to empty. The next `round_started` rebuilds it from scratch via Rules 2-4 — no state persists between rounds, matching every other MVP system's round-boundary contract (weapons.md's own "no weapon state persists between rounds," RSM's per-round arena reload).

**Rule 9 — Drop-on-Death Loot Is Out of Scope (explicit non-ownership)**

Weapons Rule 9 already fully specifies mid-round drop-on-death chalk rings: when a stickman dies holding a weapon, that weapon is placed on the floor at the death position as a new, ad hoc pickupable ring, using the same halo rarity as its original spawn. **This is not a "refill" of a depleted round-start ring** — it is an entirely independent, uncapped-instance mechanic owned end-to-end by weapons.md (creation, halo, pickup contract, and its own `_on_round_ended()` cleanup). Weapon Spawning's ring registry (Rules 2-8) tracks ONLY the 4 round-start markers; it has no entries for, and no authority over, drop-on-death instances. A depleted round-start ring and a freshly-dropped corpse-loot ring can coexist in the same round without interacting — one is permanently empty (Rule 7), the other is a brand-new, independently-lived object.

### States and Transitions

Each `RingState` (one per active round-start marker, exactly 4 per round) has 2 states:

| State | Description | Entry trigger | Exit trigger |
|---|---|---|---|
| `UNCLAIMED` | Weapon instantiated, halo visible, `PickupArea.monitoring == true` (set by Arena, per Rule 10 on the active marker) | Round-start instantiation (Rule 4) | Successful pickup claim (Rule 5) → `DEPLETED`; OR `round_ended` (registry cleared, Rule 8) |
| `DEPLETED` | Weapon claimed; halo freed; ring visually reverted to Arena's inactive-scuff treatment; no future claim possible this round | Pickup claim (Rule 5) | `round_ended` (registry cleared, Rule 8) — no in-round exit back to `UNCLAIMED` (Rule 7) |

No third state exists in MVP. There is no `RESPAWNING` or `COOLDOWN` intermediate state, because Rule 7 guarantees `DEPLETED` is terminal for the round.

### Interactions with Other Systems

| Other System | Direction | Interface | Notes |
|---|---|---|---|
| **Arena / Map Loader** (upstream, hard) | Pull | `get_weapon_spawn_points() -> Array[Marker2D]` (4 active markers, Rule 2); `get_round_seed(round_n) -> int` (F4, Rule 3); each marker's child `PickupArea` `Area2D` (Arena Rule 10, `body_entered` signal, Rule 5) | Weapon Spawning never re-derives marker selection or seed math — pure consumption. New small ask: the marker's chalk-ring `Line2D` (Arena Rule 2) must be reachable so Rule 6 can revert it on depletion — see Bidirectional Consistency Note. |
| **Weapons** (bidirectional, hard) | Pull + Push | Pull: `Weapons.roll_ring_types(seed, count) -> Array[int]` (W-F7, Rule 3); `Weapons.get_scene_for_type(type) -> PackedScene` (Rule 4). Push: `Weapons.attach_pickup(stickman, weapon_instance)` (Rule 5, realizes weapons.md Rule 2's pickup semantics). | Weapons retains 100% ownership of per-weapon behavior, the rarity math, and drop-on-death (Rule 9). Weapon Spawning owns none of that — it only calls in and hands off. |
| **Round State Machine** (upstream, hard) | Pull (signal) | `round_started(round_index)` triggers Rules 2-4; `round_ended(round_index)` triggers Rule 8 | Weapon Spawning is now the direct listener of both signals for weapon-spawn purposes; weapons.md's own text describing itself as the direct listener needs a routing correction (see Bidirectional Consistency Note). |
| **Crayon Wobble Shader** (downstream, hard composition) | Push | Each rarity halo `Polygon2D` is wired via `WobbleSprite.apply_to()` at mount time (Rule 4) | Standard wobble integration, identical pattern to weapons.md's own halo wiring. |
| **Bot AI** (downstream, soft, not yet authored) | Pull | `WeaponSpawning.get_ring_states() -> Array[RingState]` (NEW, Shared Resources) — exposes marker position, `weapon_type`, and `status` for all 4 round-start rings | Provisional contract; lets bots path toward a specific weapon type or avoid an already-`DEPLETED` ring instead of blindly beelining for a stale position. |
| **HUD** (none) | — | No interface | HUD reads `held_weapon` from Weapons, not from this system. |

## Formulas

### Formula WS-F1 — Round-Start Orchestration Sequence & Timing Budget

Not a mathematical formula in the Combat/Movement sense — a fixed, ordered procedure with an allocated wall-clock budget, decomposed so the existing 50ms ceiling (weapons.md's provisional AC-WP-03, whose ownership moves to this GDD's WS8) is traceable step by step:

| Step | Action (Rule) | Budget | Rationale |
|---|---|---|---|
| 1 | Consume `get_weapon_spawn_points()` | ≤ 2 ms | Array read, no allocation beyond the returned array |
| 2 | Consume `get_round_seed()` + `Weapons.roll_ring_types(seed, 4)` | ≤ 3 ms | RNG seed + 4 rolls, O(1) |
| 3 | Instantiate 4 weapon `PackedScene`s | ≤ 30 ms | Dominant cost — `instantiate()` × 4 |
| 4 | Mount 4 rarity halos (`Polygon2D` construction + `WobbleSprite.apply_to()`) | ≤ 10 ms | Shader material duplication × 4 |
| 5 | Connect 4 `PickupArea.body_entered` signals | ≤ 2 ms | Signal connection, O(1) |
| 6 | Reserve / slack | ≤ 3 ms | Buffer before the ceiling |
| **Total** | | **50 ms** | = `weapon_spawn_round_start_budget_ms` |

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Per-step budget | — | float (ms) | see table | Design-intent allocation, not yet empirically measured (OQ-WS-05) |
| Total budget | `weapon_spawn_round_start_budget_ms` | float (ms) | 50 (default) | Gate knob — see Tuning Knobs |

**Boundary**: if step 3 alone (scene instantiation) exceeds 30ms on target hardware, the overage eats directly into the 3ms slack reserve first; if the total still exceeds 50ms, this is a performance regression to fix, not a design change (see WS8 / OQ-WS-05).

### Formula WS-F2 — Ring State Transition (pure logic)

```
ring_status(ring) ∈ {UNCLAIMED, DEPLETED}

on Arena.PickupArea(ring).body_entered(body):
    if ring_status(ring) != UNCLAIMED: return         # E2 / E10 guard — idempotent, not just single-use
    if not body.is_stickman_active(): return           # defensive; mask (STICKMAN=2) already filters this
    ring_status(ring) = DEPLETED                        # atomic — set before handoff
    Weapons.attach_pickup(body, ring.weapon_instance)    # weapons.md Rule 2 pickup semantics
    _deplete_ring_visuals(ring)                          # Rule 6: halo hide + Arena scuff revert
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Ring status | `ring_status` | enum | {UNCLAIMED, DEPLETED} | Per-`RingState`, round-scoped (Rule 8 clears it) |
| Claimant body | `body` | RigidBody2D | any stickman on `STICKMAN(2)` | Whichever stickman's capsule first overlaps `PickupArea` |

**Output**: exactly 0 or 1 `Weapons.attach_pickup` call per ring per round. Once `DEPLETED`, further `body_entered` signals on the same ring are silently discarded for the remainder of the round (no re-arm, per Rule 7).

**Worked example — race (E2)**: 2 stickmen enter the same `UNCLAIMED` ring's `PickupArea` in the same physics frame. Godot fires `body_entered` once per overlapping body; the handler runs for stickman A first (signal-emission order, engine-internal), sets `ring_status = DEPLETED`, and calls `attach_pickup(A, ...)`. The handler then runs for stickman B; the guard's first line (`if ring_status(ring) != UNCLAIMED: return`) short-circuits — B gets nothing this frame. Matches weapons.md AC-CE-06 exactly, verified from the ring-registry side.

### Formula WS-F3 — Expected Per-Round Rarity Outcome (derived from weapons.md W-F7)

This is not a new roll formula — it restates the round-level aggregate that emerges from calling W-F7 once per ring, 4 times, because that aggregate is a property of THIS system's orchestration cadence (4 independent calls per round), not of any single roll:

```
E[count_type] = 4 × weight_type
P(≥1 Bomb per round) = 1 - (1 - weight_bomb)^4
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Rings rolled per round | 4 | int (locked) | 4 | = `arena_active_per_round` (Arena-owned constant) |
| Per-type weight | `weight_type` | float | see weapons.md W-F7 | 0.50 Mocio / 0.175 Slingshot / 0.175 Banana / 0.15 Bomb |

**Output** (worked example, weights from weapons.md W-F7):

| Type | Weight | E[count] per round |
|---|---|---|
| Mocio | 0.50 | 2.0 |
| Slingshot | 0.175 | 0.7 |
| Banana | 0.175 | 0.7 |
| Bomb | 0.15 | 0.6 |

`P(≥1 Bomb per round) = 1 - 0.85⁴ ≈ 48.05%` — matches weapons.md's own framing exactly ("some rounds have 0 bombs, some have 2 — the variance is intentional"). The ≥1-Mocio override (applied inside `Weapons.roll_ring_types`, per Rule 3) means the true observed `E[Mocio count]` is slightly above 2.0 in practice (any round that would have rolled 0 Mocios gets one forced in), but this is not separately re-derived here — it is weapons.md's contract to honor.

**Worked example (seed reuse, weapons.md W-F7)**: `round_n=0, match_id=42` → `arena_rng_seed = 42×31 + 0 + 12345 = 13647` (Arena F4) → `Weapons.roll_ring_types(13647, 4)` → `[MOCIO, BANANA, SLINGSHOT, BOMB]` (weapons.md's own worked example, reused here verbatim for cross-doc traceability — Weapon Spawning must reproduce this exact array given this exact seed).

## Edge Cases

### E1 — `round_started` fires while Arena has not finished loading

RSM Rule 3 guarantees `ROUND_INTRO` awaits `arena_loaded` before it can exit to `FIGHTING` (where `round_started` is emitted), so this should be structurally impossible in the intended flow. Defensively: if `get_weapon_spawn_points()` ever returns an empty array at this point (per arena-map-loader.md's own contract for non-`Loaded` states), `WeaponManager` creates zero `RingState` entries, logs an error, and the round proceeds with no round-start weapons rather than crashing. This round is degraded, not fatal — drop-on-death loot (Rule 9) still functions independently.

### E2 — Simultaneous multi-stickman pickup race at the same ring

Resolved by WS-F2's atomic status guard: the first `body_entered` callback to run (signal-emission order, engine-internal, not strictly deterministic across frames in pathological cases) wins; every subsequent same-frame signal for that ring sees `DEPLETED` and is discarded. Identical resolution pattern to weapons.md's own `picked_up` flag (weapons.md E8 / AC-CE-06) — the two systems independently arrived at the same idempotent-flag solution because they're solving the same class of problem from different layers.

### E3 — Degenerate rarity roll (0 Mocios across the 4 rings)

Handled entirely inside `Weapons.roll_ring_types` (weapons.md W-F7's override clause), NOT by Weapon Spawning. This system trusts the contract and performs no override logic of its own (AC-WSP-05 asserts the trust boundary holds).

### E4 — All 4 rings deplete before the round naturally ends

Allowed and expected, especially in a long, cautious round. Once all 4 `RingState` entries are `DEPLETED` (Rule 7), no further round-start weapons exist; the only remaining supply is drop-on-death loot (Rule 9). `get_ring_states()` still returns 4 entries (all `DEPLETED`) — the registry does not shrink, it just reports an exhausted pool. This is a deliberate late-round pressure valve: as the fixed supply dries up, drop-on-death becomes the primary loot economy, which naturally favors whoever is still landing kills.

### E5 — Bot AI queries ring state before `round_started` has fired

`get_ring_states()` returns an empty array with a warning logged, mirroring Arena's own pre-`Loaded` query contract (arena-map-loader.md AC-H2.1/H2.2). Bot AI must not assume ring data exists before observing `round_started` (or, more simply, before its own `FIGHTING`-state evaluation begins, per RSM's State Permission Matrix which blocks Bot AI evaluation outside `FIGHTING`).

### E6 — Weapon scene fails to instantiate (missing/corrupt resource)

`WeaponManager` logs an error for that ring and leaves it without a `weapon_instance` — that ring effectively spawns nothing this round. Rule 7's no-refill policy still applies: this is not retried mid-round. The round proceeds with fewer than 4 round-start weapons rather than crashing. This is a development-time defect (a broken weapon scene reference), not a runtime scenario expected once the 4 weapon scenes are stable assets.

### E7 — Halo fails to mount (Crayon Wobble Shader resource missing or fails to compile)

Following Arena's own precedent for the identical failure mode (arena-map-loader.md: "the arena still functions visually as un-shaded... intentional: the shader is the visual signature, not a gameplay-critical path"), the weapon still instantiates and is fully pickupable; only the halo visual is skipped, with a warning logged. Rarity is still communicated by the weapon's own base sprite silhouette (per weapons.md's per-weapon visual identity) even without the color-coded ring.

### E8 — Two same-type weapons spawn in the same round (e.g., 2 Bombs)

Each `RingState` and its `weapon_instance` are fully independent — no shared state across rings. This is expected under W-F7's independent per-ring rolls and is explicitly sanctioned by weapons.md E6 ("no shared state" for same-type duplicates); Weapon Spawning's registry design (one `RingState` struct per ring, no cross-ring references) already satisfies this without special-casing.

### E9 — `round_ended` fires mid-orchestration

Given WS-F1's synchronous ≤50ms budget and RSM's linear FSM (round_started and round_ended are never emitted in the same physics frame under normal play — a kill would have to happen inside the same frame the round starts, before any combat is even possible), this is vanishingly unlikely. Defensively: if `round_ended` fires before all 4 rings finish Rule 4's instantiation, `WeaponManager` aborts any remaining un-instantiated rings and immediately runs Rule 8's cleanup path on whatever partial registry exists — no orphaned weapon or halo outlives the round.

### E10 — Drop-on-death loot does not interact with this system's registry

Explicit non-interaction, per Rule 9: a `DEPLETED` round-start ring and a freshly-created drop-on-death ring (weapons.md Rule 9) can coexist, even at similar or identical world positions (e.g., a stickman dies standing on the depleted ring's old spot), without any cross-talk. Weapons' own `_on_round_ended()` handles drop-on-death cleanup independently of this GDD's Rule 8.

## Dependencies

### Upstream (this system depends on)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Arena / Map Loader** | Hard | `get_weapon_spawn_points() -> Array[Marker2D]` (Rule 2); `get_round_seed(round_n) -> int` (F4, Rule 3); each marker's `PickupArea` `Area2D` (Rule 10, signal source for Rule 5); marker's chalk-ring `Line2D` (Rule 2) for depletion revert (Rule 6) | No re-derivation of marker selection or seed math. New small ask: Arena must expose the `Line2D` reference alongside the marker (see Bidirectional Consistency Note). |
| **Weapons** | Hard | `roll_ring_types(seed, count) -> Array[int]` (W-F7, Rule 3); `get_scene_for_type(type) -> PackedScene` (Rule 4); `attach_pickup(stickman, weapon_instance)` (Rule 5) | Weapon Spawning calls in; it never reimplements rarity math, weapon scene wiring, or pickup semantics. |
| **Round State Machine** | Hard | `round_started(round_index)` (Rules 2-4); `round_ended(round_index)` (Rule 8) | Weapon Spawning is now the direct signal listener for weapon-spawn orchestration (see Bidirectional Consistency Note — weapons.md currently claims this role). |

### Downstream (systems that depend on this one)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Weapons** | Hard (reverse direction) | Receives `attach_pickup(stickman, weapon_instance)` calls (Rule 5) | Weapons' own drop-on-death mechanic (Rule 9) is independent and does not call back into Weapon Spawning. |
| **Bot AI** | Soft (not yet authored) | `WeaponSpawning.get_ring_states() -> Array[RingState]` (NEW) | Provisional contract for ring-aware pathing / target selection. |
| **HUD** | None | No interface | Reads `held_weapon` from Weapons, not from this system. |
| **Crayon Wobble Shader** | Hard (composition) | Rarity halo `Polygon2D` wired via `WobbleSprite.apply_to()` (Rule 4) | Standard integration. |

### Shared Resources

- **`WeaponManager`** — the node this GDD claims ownership of (superseding weapons.md's provisional "location TBD" note). Listens to RSM's `round_started`/`round_ended`; owns the per-round ring registry; connects each active ring's `PickupArea.body_entered`; calls into Weapons' contract on claim.
- **`RingState`** — `{ marker: Marker2D, weapon_type: int, status: UNCLAIMED | DEPLETED, weapon_instance: Weapon, halo: Polygon2D }`. Exactly 4 exist per round, cleared at `round_ended` (Rule 8).
- **`WeaponSpawning.get_ring_states() -> Array[RingState]`** — NEW public query API for Bot AI (and any future debug/HUD tooling); returns the current 4-entry registry regardless of claim status.

### Cross-system constants (registry candidates)

- `weapon_spawn_round_start_budget_ms` = 50 (gate knob; supersedes the implicit budget in weapons.md's provisional AC-WP-03)
- `weapon_spawn_refill_enabled` = false (Locked; MVP no-refill ruling, Rule 7)

### Bidirectional Consistency Note

When this GDD is reviewed and approved, the following existing documents need small, non-breaking updates to stay consistent — none of these change any numeric value or formula, they only correct *ownership/routing* language written before this system existed:

- **weapons.md**:
  - Rule 8's framing ("RSM signals `round_started` (Weapons spawn the 4 weapons via Rule 8)") should be corrected: Weapon Spawning is the direct listener and orchestrator; Weapons retains ownership of the W-F7 math, the per-weapon scene/data contract, and drop-on-death (Rule 9), all of which are unaffected.
  - The Interactions table's **Round State Machine** row should note Weapon Spawning as the direct `round_started`/`round_ended` recipient for spawn/cleanup purposes, with Weapons as the downstream contract Weapon Spawning calls into.
  - Shared Resources' **`WeaponManager`** line ("location TBD in architecture phase") should point to this GDD as the owner.
  - **AC-WP-03** ("Round-start spawn ≤ 50ms wall-clock") — test ownership moves to this GDD's WS8 group (`AC-WSP-17`); weapons.md should note the reassignment or retire the AC to avoid a duplicate/orphaned test target.
  - A small new "Public exposure" line for W-F7, naming the callable contract `roll_ring_types(seed, count) -> Array[int]` explicitly (mirroring how Arena F4 names `get_round_seed`), would remove the ambiguity this GDD had to resolve by inference (see OQ-WS-03).
- **arena-map-loader.md**: mostly already conforms — its own Visual/Audio negative-requirements section already states "Weapon rarity halos on chalk rings: owned by Weapon Spawning," anticipating this system correctly. One small addition needed: the chalk-ring `Line2D` child (Rule 2) should be exposed alongside each `WeaponSpawn_*` marker (e.g., a named child sibling to `PickupArea`) so this GDD's Rule 6 can toggle its opacity on depletion without a new bespoke Arena API method.
- **round-state-machine.md**: the Interactions table's **Weapons** row ("Emits `round_started`... Weapons spawn 4 weapons via W-F7... Emits `round_ended`... Weapons cleanup") should rename the direct recipient to Weapon Spawning, with Weapons noted as the data/behavior contract Weapon Spawning calls into. No timing, signal name, or numeric change.
- **systems-index.md**: row #14 ("Weapon Spawning") status should move from "Not Started" to "Designed (pending review)" with the Design Doc column populated (`design/gdd/weapon-spawning.md`).
- **design/registry/entities.yaml**: the two new constants above are not yet present and should be added on next registry sync.

## Tuning Knobs

### Primary knob (tune in playtest / perf profiling)

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| `weapon_spawn_round_start_budget_ms` | gate | 50 ms | 20-100 ms | <20ms risks flaky perf-test failures on lower-end hardware even when the real feel is fine (no headroom for GC/driver jitter) | >100ms risks a visible stutter right as `FIGHTING` begins, undercutting Pillar 3's tempo at the exact moment the round is supposed to snap into gear |

### Locked (not knobs — change requires GDD revision)

| Locked value | Value | Reason |
|---|---|---|
| `weapon_spawn_refill_enabled` | `false` | Rule 7 — scarcity is a deliberate Pillar 3 driver. Refilling a depleted ring mid-round would let a stickman farm a favorable position repeatedly, turning a scarce resource into an infinite one and collapsing the loot-race decision. Changing this requires re-balancing weapons.md's rarity weights (which assume a fixed 4-per-round total) alongside the drop-on-death supply. |
| Ring claim arbitration = first `body_entered` in signal-emission order wins | Locked | Matches weapons.md E8's precedent exactly. A different arbitration rule (e.g., closest-to-marker-center) adds complexity with no demonstrated player benefit at MVP scope. |
| Ring registry size = 4 per round | Locked (Arena-owned, referenced here) | Equals `arena_active_per_round`; not this GDD's knob. |
| Depletion visual = reuse of Arena's existing inactive-scuff treatment | Locked | No new art asset required; reinforces "never had it / had it and it's gone" as the same legible signal (Rule 6). |

### Knob Interactions

- `weapon_spawn_round_start_budget_ms` × RSM's `ROUND_INTRO_DURATION` (2.0s): the orchestration must complete well inside the very first physics frame of `FIGHTING`. At 50ms out of a 2.0s intro window there is no visible coupling risk today; if `ROUND_INTRO_DURATION` is ever shortened dramatically in tuning, re-examine this budget's margin.
- `weapon_spawn_refill_enabled` × weapons.md's rarity weights (W-F7): if refill were ever enabled post-MVP, the rarity weights would need independent re-derivation, since they currently assume a fixed, non-renewing total of 4 weapons per round rather than an open-ended stream.

### Tuning Workflow

1. **Sprint 1 Week 1** — implement the orchestration; verify the 50ms budget empirically via the dedicated perf runner (WS8) rather than by feel — this system has no moment-to-moment "feel" to tune, only a timing ceiling.
2. **Sprint 1 Week 3-4 playtest** — observe whether the depletion visual (Rule 6) reads clearly to players who watch a rival claim a ring they were running for (Design Test). If not, revisit OQ-WS-06 before considering any code change.

## Visual/Audio Requirements

### Visual

- **Reveal timing**: halos mount in the same orchestration pass that instantiates the weapons (Rule 4), which completes well before `FIGHTING`'s first visible frame (within the `ROUND_INTRO` → `FIGHTING` cut). There is no separate fade-in for the halo at MVP — RSM's expanding intro circle (RSM Rule 3, owned by RSM, not this system) already provides the round's "reveal" beat; the 4 halos are simply present and lit the instant the player gains control.
- **Depletion timing**: halo removal and the underlying ring's revert-to-scuff (Rule 6) happen in the same frame `ring.status` flips to `DEPLETED` — no fade-out, matching the instantaneous nature of weapons.md's own "chalk ring's visual disappears" phrasing for pickup.
- **Depletion visual = reuse, not a new asset**: a depleted ring looks EXACTLY like a never-rolled inactive ring (arena-map-loader.md's existing `modulate.a = 0.25`, 0.8px effective stroke). This is a deliberate simplification — the player only ever needs to know "is there a weapon here," never "did this location ever have one."
- **Layering**: the rarity halo (Tier 4, z-index 5, per weapons.md's halo spec) sits visually above Arena's own chalk-ring `Line2D` (also Tier 4, z-index 5) at the SAME marker position — both elements share the marker's `global_position` as their origin; the halo is the outer glow, the chalk scrawl is the inner mark. No z-fighting is expected since Weapon Spawning mounts the halo strictly after Arena's own ring node already exists in the scene tree (later sibling wins tie-broken z-index in Godot's default draw order).

### Audio

Weapon Spawning owns **no audio**. The round-start weapon reveal is silent — no "weapons appear" sting, no per-ring chime — matching Arena's own precedent (no loading cue, no drop-in sting for a system with no perceptible duration). The pickup event's `pickup_shing` SFX (weapons.md Audio summary) continues to be Weapons' responsibility, triggered from within `attach_pickup` (Rule 5), not from this system's `_deplete_ring_visuals` call.

## UI Requirements

This system has **no UI requirements**.

**Negative UI requirement**: there is no on-screen "N weapons remaining" counter, no ring-status list, no minimap pip for claimed/unclaimed rings. Per Art Bible 3.4 (UI is stable, not wobbly) and Pillar 1 (chaos must read from the world, not a HUD overlay), ring depletion is communicated entirely through the world (halo gone / scuff visual) — never through UI. Bot AI's `get_ring_states()` query (Dependencies) is an internal decision-making API, not a player-facing display; if a future debug overlay wants to visualize it, that is a tooling concern outside this GDD's scope.

## Acceptance Criteria

### WS1 — Ring Pool Consumption (Logic, BLOCKING)

Test location: `tests/unit/weapon_spawning/ring_pool_test.gd`

- **AC-WSP-01** [pure logic]: GIVEN Arena's `get_weapon_spawn_points()` returns 4 markers at `round_started`, WHEN `WeaponManager`'s orchestration runs, THEN exactly 4 `RingState` entries exist, one per returned marker, each with `status == UNCLAIMED`.
- **AC-WSP-02** [pure logic]: GIVEN Arena is NOT `Loaded` (E1), WHEN `round_started` fires anyway, THEN `get_weapon_spawn_points()` returns an empty array and `WeaponManager` creates zero `RingState` entries, logging an error rather than crashing.

### WS2 — Rarity Roll Orchestration (Logic, BLOCKING)

Test location: `tests/unit/weapon_spawning/rarity_orchestration_test.gd`

- **AC-WSP-03** [pure logic]: GIVEN `round_n=0, match_id=42` (Arena F4 → seed 13647), WHEN `WeaponManager` calls `Weapons.roll_ring_types(arena_loader.get_round_seed(0), 4)`, THEN the returned array equals weapons.md's worked example exactly: `[MOCIO, BANANA, SLINGSHOT, BOMB]`.
- **AC-WSP-04** [pure logic]: GIVEN the same `(round_n, match_id)` seed rolled twice in the same test run, WHEN both rolls are compared, THEN the two 4-element arrays are identical (determinism — replay-stability).
- **AC-WSP-05** [pure logic]: GIVEN any returned rarity array from `roll_ring_types`, WHEN inspected, THEN it always contains at least 1 `MOCIO` — confirms Weapon Spawning trusts the override baked into the Weapons contract and performs no override logic of its own.

### WS3 — Instantiation & Halo Mount (Integration, BLOCKING)

Test location: `tests/integration/weapon_spawning/instantiation_test.gd`

- **AC-WSP-06**: GIVEN a 4-element rarity array and 4 markers, WHEN Rule 4 runs, THEN exactly 4 weapon scene instances exist, each positioned at its marker's `global_position`, each with a mounted rarity-colored halo matching weapons.md's halo color table (Common/Rare/Epic — never Legendary/Burnt Gold in MVP).
- **AC-WSP-07**: GIVEN round-start orchestration completes, WHEN each ring's `PickupArea.body_entered` signal is inspected, THEN it is connected to exactly one `WeaponManager` handler — no duplicate connections across consecutive rounds (regression guard for Rule 8's cleanup).

### WS4 — Pickup Handoff & Depletion (Integration, BLOCKING)

Test location: `tests/integration/weapon_spawning/depletion_test.gd`

- **AC-WSP-08**: GIVEN a stickman with `held_weapon == null` enters an `UNCLAIMED` ring's `PickupArea`, WHEN `body_entered` fires, THEN `ring.status` becomes `DEPLETED` within the same callback, `Weapons.attach_pickup` is called exactly once with `(stickman, ring.weapon_instance)`, AND both the halo and the Arena chalk-ring visual are hidden/reverted within the same frame.
- **AC-WSP-09** (race, E2): GIVEN 2 stickmen enter the same `UNCLAIMED` ring's `PickupArea` in the same physics frame, WHEN both `body_entered` signals fire, THEN exactly 1 pickup handoff occurs — matches weapons.md AC-CE-06 from the ring-registry side.
- **AC-WSP-10**: GIVEN a ring already `DEPLETED`, WHEN a second stickman later overlaps the same (now-empty) `PickupArea`, THEN no pickup handoff fires and no error is logged (the guard is idempotent, not single-use).

### WS5 — No-Refill Policy (Logic, BLOCKING)

Test location: `tests/unit/weapon_spawning/no_refill_test.gd`

- **AC-WSP-11** [pure logic]: GIVEN a ring transitions to `DEPLETED` mid-round, WHEN the round continues to its natural end, THEN no new `RingState` is ever created for that marker before `round_ended` — the round-start registry never exceeds 4 entries (drop-on-death rings, per E10, are excluded from this count — they belong to Weapons' own registry).
- **AC-WSP-12**: GIVEN all 4 rings reach `DEPLETED` before the round ends (E4), WHEN `get_ring_states()` is queried, THEN all 4 entries report `status == DEPLETED` and no error occurs.

### WS6 — Round-End Cleanup (Integration, BLOCKING)

Test location: `tests/integration/weapon_spawning/cleanup_test.gd`

- **AC-WSP-13**: GIVEN any mix of `UNCLAIMED`/`DEPLETED` rings, WHEN RSM emits `round_ended`, THEN `WeaponManager` `queue_free`s every still-instantiated weapon and halo belonging to an `UNCLAIMED` ring, disconnects all `PickupArea` signal connections it made, and clears the ring registry to empty.
- **AC-WSP-14**: GIVEN 3 sequential round cycles (best-of-3), WHEN the ring registry is inspected immediately after each `round_ended`, THEN it is empty every time — no leaked `RingState` entries or duplicate signal connections accumulate across rounds.

### WS7 — Cross-System Integration (Integration, BLOCKING)

Test location: `tests/integration/weapon_spawning/integration_test.gd`

- **AC-WSP-15**: spy on `Weapons.roll_ring_types` and `Weapons.attach_pickup`; GIVEN a full round-start-to-pickup sequence, THEN both are called with the exact arguments Rules 3 and 5 specify.
- **AC-WSP-16** (soft, provisional Bot AI contract): GIVEN `get_ring_states()` is called mid-round, THEN it returns an `Array[RingState]` of length 4 regardless of claim status, with each entry's `weapon_type` and `status` readable.

### WS8 — Performance (Mixed)

- **AC-WSP-17** (Logic, BLOCKING — supersedes weapons.md's provisional AC-WP-03): GIVEN `round_started` fires, WHEN the full Rules 2-4 orchestration completes, THEN total elapsed wall-clock time ≤ `weapon_spawn_round_start_budget_ms` (50 ms default).
- **AC-WSP-18** (ADVISORY, manual smoke): GIVEN a full 3-round match observed in Chrome on integrated GPU, WHEN round transitions are observed, THEN no visible stutter or frame-time spike coincides with weapon spawn (subsumed into the existing Weapons AC-WP-04 60fps smoke check — no new dedicated smoke test required).

### Story Classification

| Group | Story Type | Gate Level | Test location |
|---|---|---|---|
| WS1 (Ring Pool Consumption) | Logic | BLOCKING | `tests/unit/weapon_spawning/ring_pool_test.gd` |
| WS2 (Rarity Roll Orchestration) | Logic | BLOCKING | `tests/unit/weapon_spawning/rarity_orchestration_test.gd` |
| WS3 (Instantiation & Halo Mount) | Integration | BLOCKING | `tests/integration/weapon_spawning/instantiation_test.gd` |
| WS4 (Pickup Handoff & Depletion) | Integration | BLOCKING | `tests/integration/weapon_spawning/depletion_test.gd` |
| WS5 (No-Refill Policy) | Logic | BLOCKING | `tests/unit/weapon_spawning/no_refill_test.gd` |
| WS6 (Round-End Cleanup) | Integration | BLOCKING | `tests/integration/weapon_spawning/cleanup_test.gd` |
| WS7 (Cross-System Integration) | Integration | BLOCKING | `tests/integration/weapon_spawning/integration_test.gd` |
| WS8 (Performance) | Mixed (P17 BLOCKING, P18 ADVISORY manual) | per-criterion | perf-runner + `production/qa/smoke-[date].md` |

### QA Notes

- **`weapon_spawn_round_start_budget_ms` is a design-intent value, not yet empirically measured** (unlike Movement/Weapons' prototype-validated numbers) — see OQ-WS-05.
- **This GDD's tests must NOT re-test weapons.md's own contracts** (rarity math correctness, per-weapon damage/knockback, pickup consume rules) — those remain weapons.md's test suite. WS-group tests assert only the orchestration and depletion behavior unique to this system.
- **AC-WSP-03's worked example is intentionally identical to weapons.md's own W-F7 worked example** — this is a deliberate cross-doc traceability choice, not a coincidence; if weapons.md's worked example ever changes, this AC must be updated in lockstep.

## Open Questions

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-WS-01 | Should ring refill ever be reconsidered for V1 (e.g., a slow re-roll timer per depleted ring)? | creative-director + game-designer | Out of MVP scope by design (Rule 7). Revisit only if playtest shows rounds regularly end with an exhausted round-start pool and stagnant late-round pacing that drop-on-death loot doesn't compensate for. | V1 design |
| OQ-WS-02 | Exact hand-off mechanism for Arena's chalk-ring `Line2D` reference (exposed child node vs a new bespoke Arena API method) so Rule 6's depletion revert can toggle it. | gameplay-programmer + game-designer | Resolve during architecture phase; flagged in the Bidirectional Consistency Note above as a small Arena-side addition. | Sprint 1 architecture |
| OQ-WS-03 | Should weapons.md formally name the `roll_ring_types(seed, count) -> Array[int]` contract (currently W-F7 is described mathematically without a named callable)? | systems-designer | Propose a small "Public exposure" addendum to weapons.md's W-F7, mirroring Arena F4's own precedent (`get_round_seed`). | Next weapons.md revision pass |
| OQ-WS-04 | Should `get_ring_states()` expose `weapon_type` to Bot AI unconditionally, or gate it behind a visibility/proximity check so bots don't read as omniscient loot-magnets to a watching human player? | ai-programmer + game-designer | Defer to Bot AI GDD authoring; consider a partial-knowledge model (position always known, rarity only within a visibility radius) vs full omniscience for MVP simplicity. | Bot AI GDD authoring |
| OQ-WS-05 | Is the 50ms round-start orchestration budget (WS-F1) realistic once real weapon scenes (full sprite + shader wiring, not prototype stand-ins) are instantiated? | gameplay-programmer | Measure empirically in Sprint 1 implementation via the dedicated perf runner; the value is currently a design intent, not a prototype-validated number. | Sprint 1 Week 1 |
| OQ-WS-06 | Is halo-disappears-plus-scuff-reversion (Rule 6) legible enough on its own, or does the no-refill scarcity need an additional, brief "spot closed" cue to read clearly in the moment? | art-director + game-designer | Default to no new VFX/SFX (avoid Pillar 1 clutter). Revisit only if the first playtest shows players repeatedly re-checking a depleted ring "just in case" (Design Test failure signal). | Sprint 1 Week 3-4 playtest |
