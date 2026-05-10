# Health & Damage

> **Status**: In Design
> **Author**: Francesco Guidieri + game-designer (orchestrator)
> **Last Updated**: 2026-05-10
> **Implements Pillar**: Caos Leggibile (Pillar 1) — death must be readable
> **System Layer**: Core Domain
> **Priority Tier**: MVP

## Overview

The **Health & Damage** system is the data model that tracks every stickman's hit points (HP), applies damage from incoming weapon hits with location-based multipliers (head vs. body), tracks knockback impulse for the Movement system to consume, and emits a death event when HP reaches zero. It is purely a state container — Combat sends damage events into it, Movement reads knockback out of it, Round State Machine listens for death. The system has one player-facing decision baked in: **headshots deal 2.5× damage**, making aim precision a meaningful skill axis on top of pure positioning.

## Player Fantasy

### Player Engagement: Both — direct (HP awareness, headshot satisfaction) + indirect (death event plumbing)

The HP itself is invisible until the player is hit; the player feels Health & Damage in two specific moments:
1. **The moment of getting hit** — number ticks down (HUD), stickman fill desaturates (visual), audio thump, sometimes ragdoll knockback. The player learns "I got hit hard" or "barely a graze."
2. **The moment of landing a headshot** — bigger damage tick, more pronounced feedback, satisfaction of precision rewarded. The player feels "I aimed and it counted."

### Anchor Fantasy

> **"A clean shot to the head is twice as satisfying as a body hit, and you know it the moment it lands."**

The headshot is the system's signature moment. The 2.5× damage multiplier exists not just for tactical depth but for **emotional payoff** — the player who aimed carefully gets visibly rewarded. The HUD bar drops further, the audio is meatier, the kill comes faster. Headshots aren't a hidden statistic; they're a reading of the chaos: "did I aim well, or just spam?"

### Pillar Anchor

- **Pillar 1 (Caos Leggibile) — primary**: every damage event is readable. The player ALWAYS knows why they died — the HUD bar tracks every tick, hit feedback is per-event, no silent damage. No "mystery deaths."
- **Pillar 2 (Le Armi Sono il Dramma) — supporting**: headshot multiplier creates a per-weapon identity axis — precise weapons (slingshot, ranged) reward aim; AOE/messy weapons (bomb, mocio sweep) ignore headshots. Future Weapons GDD owns the per-weapon damage values, but this system defines the multiplier that makes weapons feel different.

### Design Test

> **"If a player loses 100 HP in 10 seconds, can they reconstruct WHEN each hit happened from memory of the round?"**

If yes — the system passes Pillar 1. Each hit was visible enough (HUD tick + audio + visual feedback) that the player knows their own death story. If no, hits are too small/silent and we need bigger feedback moments.

## Detailed Design

### Core Rules

**Rule 1 — HP Container**

Each stickman has a single integer field: `current_hp`. Initial value at spawn: `MAX_HP = 100`. Range: `[0, 100]`. HP is bounded — it cannot exceed `MAX_HP` (no temporary buffs in MVP) and cannot go below 0 (clamped on damage application).

**Rule 2 — Damage Application**

Damage events are received via a single method:

```
apply_damage(target: Stickman, base_damage: int, hit_location: HitLocation, knockback: Vector2) -> DamageResult
```

Where `HitLocation` is an enum: `HEAD` | `BODY`. The system applies the **headshot multiplier** to compute final damage:

```
final_damage = base_damage * (HEADSHOT_MULTIPLIER if hit_location == HEAD else 1.0)
target.current_hp = max(0, target.current_hp - final_damage)
```

`HEADSHOT_MULTIPLIER = 2.5` (see Tuning Knobs).

The returned `DamageResult` includes: `final_damage`, `was_headshot: bool`, `was_lethal: bool`, `current_hp_after`, allowing the caller (Combat) to trigger appropriate feedback (impact spike, audio, VFX).

**Rule 3 — Knockback Impulse**

The system stores the most recent knockback vector applied to each stickman in a `pending_knockback: Vector2` field. The Movement system reads and CLEARS this field each `_physics_process` frame:

```
function consume_knockback(target) -> Vector2:
    var k = target.pending_knockback
    target.pending_knockback = Vector2.ZERO
    return k
```

If multiple damage events hit a stickman in the same frame, knockback impulses **accumulate** (vector add) before Movement consumes them. This is desired — a simultaneous bomb explosion + sword hit should feel cumulative.

**Rule 4 — Headshot Hit Detection (interface contract)**

The Combat system is responsible for determining `hit_location` (HEAD vs BODY) at the time of collision. Health & Damage does NOT compute this — it consumes the determination. The contract: each stickman has TWO collision shapes — a `HeadHitbox` (small circle at the head sprite) and a `BodyHitbox` (capsule covering body+limbs). When a weapon's collider overlaps a stickman, Combat checks which hitbox was hit FIRST (head priority over body if both overlap simultaneously). The result is passed as `hit_location` to `apply_damage()`.

**Rule 5 — Death Event**

When `current_hp` reaches 0, the system emits a single `died` signal exactly once per stickman per round:

```
signal died(victim: Stickman, killer: Stickman, was_headshot: bool, killing_blow_damage: int)
```

The signal is emitted **after** the HP value is updated to 0. Round State Machine listens for this signal to track surviving stickmen and detect win conditions.

**Rule 6 — Damage Sources**

Per the user's decision, damage in MVP comes ONLY through `apply_damage()`. Sources:

| Source | Caller | Notes |
|---|---|---|
| Weapon hit | Combat / Hit Detection | Standard damage flow |
| Bomb explosion | Combat | AOE damage; ignores headshot multiplier (treated as BODY hit always) |
| Danger Zone (DoT) | Danger Zone system | Applies fixed `DANGER_ZONE_TICK_DAMAGE` every `DANGER_ZONE_TICK_INTERVAL` seconds. Always BODY (DoT is environmental, not aimed). |
| Pit fall (V1+) | Out of MVP scope | Could be added as instakill via `apply_damage(target, MAX_HP, BODY, ZERO)`; flagged in Open Questions. |

NO healing, NO regeneration, NO temporary HP buffs in MVP.

**Rule 7 — Lethal Damage Cap**

`current_hp` clamps at 0 — no negative HP. Overkill damage (e.g., body hit with 250 base = 250 final on a 30-HP target) is wasted. Returned `DamageResult.final_damage` reports the actual applied amount (capped to remaining HP), NOT the raw computed value. This matters for stat tracking (e.g., a 30-HP kill from a 250-damage hit logs as a 30 damage delta, not 250).

### States and Transitions

Per-stickman HP states, derived from `current_hp` (no separate state machine — these are computed properties):

| State | Condition | Visual cue (Art Bible 4.3) |
|---|---|---|
| **Full** | `current_hp == MAX_HP` (100) | Health bar Leaf Green `#5BAD6F`; stickman fill at full saturation |
| **Healthy** | `MAX_HP > current_hp >= 50` (50-99) | Health bar Leaf Green; stickman fill normal |
| **Wounded** | `50 > current_hp >= 25` | Health bar Sunshine Yellow `#F2C94C`; player stickman fill desaturates by –15% |
| **Critical** | `25 > current_hp > 0` | Health bar Crayon Red `#D94F3D` + ±1px pulse wobble at 4Hz; player stickman fill desaturates by –30% |
| **Dead** | `current_hp == 0` | Death dissolve animation triggered (Art Bible 2.6) |

Transitions are pure function of `current_hp` value — there is NO explicit state machine. Each system that displays state (HUD, character renderer) computes it from the HP value.

### Interactions with Other Systems

| System | Interface | Direction |
|---|---|---|
| **Combat / Hit Detection** | Calls `apply_damage(target, damage, hit_location, knockback)` per weapon hit. Receives `DamageResult`. | Push (Combat → H&D) |
| **Movement (Ragdoll)** | Calls `consume_knockback(target)` each `_physics_process` to apply knockback impulse | Pull (Movement reads) |
| **Round State Machine** | Listens to `died(...)` signal to track surviving stickmen and detect win conditions | Pull (signal) |
| **Danger Zone** | Calls `apply_damage(target, DANGER_ZONE_TICK_DAMAGE, BODY, ZERO)` every tick on stickmen outside boundary | Push |
| **HUD** | Reads `current_hp` and `MAX_HP` to render health bar; reads HP state for color (Full/Wounded/Critical) | Pull |
| **Stickman Spawning** | Initializes each spawned stickman with `current_hp = MAX_HP`, `pending_knockback = ZERO` | Push (init) |
| **Camera/View** (indirect) | NOT directly called. Combat triggers camera shake on hit; H&D doesn't know about camera. | None |
| **Audio** (indirect) | NOT directly called. Combat plays hit SFX with intensity proportional to `DamageResult.final_damage`; H&D doesn't know about audio. | None |
| **VFX** (indirect) | NOT directly called. Combat triggers wobble intensity spike; H&D doesn't know about VFX. | None |

The system exposes:
- `apply_damage(target, base_damage, hit_location, knockback) -> DamageResult` — the ONLY way to deal damage
- `consume_knockback(target) -> Vector2` — Movement reads here
- `get_hp(target) -> int` — accessor for HUD
- `signal died(victim, killer, was_headshot, killing_blow_damage)` — emitted on death

## Formulas

### Formula 1 — Damage Application with Headshot Multiplier

The `damage_application` formula is defined as:

```
multiplier = HEADSHOT_MULTIPLIER if hit_location == HEAD else 1.0
final_damage = round(base_damage * multiplier)
new_hp = max(0, current_hp - final_damage)
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Base damage | `base_damage` | int | 1 – 100 (per weapon) | Raw weapon damage from Weapons GDD |
| Hit location | `hit_location` | enum | HEAD or BODY | Determined by Combat hitbox detection |
| Headshot multiplier | `HEADSHOT_MULTIPLIER` | float | 2.5 (constant) | Multiplier applied on HEAD hits |
| Current HP | `current_hp` | int | 0 – 100 | Stickman HP before this hit |
| Final damage | `final_damage` | int | 1 – 250 | Computed damage applied (clamped to remaining HP for overkill) |
| New HP | `new_hp` | int | 0 – 100 | HP after damage applied |

**Output Range**: `new_hp ∈ [0, current_hp]`. `final_damage ∈ [1, 250]` for the computed value, but `actual_damage_dealt = current_hp - new_hp` is bounded by remaining HP.

**Example 1 — Body hit, non-lethal**: 
- base_damage = 20 (mocio body hit), hit_location = BODY, current_hp = 100
- multiplier = 1.0 → final_damage = 20
- new_hp = max(0, 100 - 20) = 80 → stickman goes Full → Healthy

**Example 2 — Headshot, near-lethal**:
- base_damage = 20 (mocio HEADSHOT this time), hit_location = HEAD, current_hp = 60
- multiplier = 2.5 → final_damage = 50
- new_hp = max(0, 60 - 50) = 10 → stickman goes Wounded → Critical

**Example 3 — Body hit, kills**:
- base_damage = 20, hit_location = BODY, current_hp = 15
- multiplier = 1.0 → final_damage = 20
- new_hp = max(0, 15 - 20) = 0 → DEATH (signal `died` fires; actual_damage_dealt = 15, NOT 20)

### Formula 2 — Knockback Accumulation

When multiple knockback impulses arrive in the same `_physics_process` frame:

```
pending_knockback = pending_knockback + new_knockback
```

Vector add. NO clamping in MVP (see Edge Cases for the "stack of impulses" scenario).

**Example**: stickman is hit by mocio (knockback 600 px/s pointing right) and bomb (knockback 1500 px/s pointing up) in the same frame:
- after mocio: pending_knockback = (600, 0)
- after bomb: pending_knockback = (600, -1500)  *(negative-Y = up in Godot 2D)*
- Movement consumes (600, -1500) on next physics frame and clears the field

### Formula 3 — HP State Derivation (computed property)

```
state(current_hp) =
    Full     if current_hp == 100
    Healthy  if 50 ≤ current_hp < 100
    Wounded  if 25 ≤ current_hp < 50
    Critical if 0 < current_hp < 25
    Dead     if current_hp == 0
```

This is a pure function — no internal state stored. HUD and character renderer compute on every read.

### Constants summary

| Constant | Value | Purpose |
|---|---|---|
| `MAX_HP` | 100 | Initial HP at spawn |
| `HEADSHOT_MULTIPLIER` | 2.5 | Damage multiplier for HEAD hits |
| `WOUNDED_THRESHOLD` | 50 | HP below which "Wounded" state begins |
| `CRITICAL_THRESHOLD` | 25 | HP below which "Critical" state begins (red bar + pulse) |
| `DANGER_ZONE_TICK_DAMAGE` | TBD in Danger Zone GDD | DoT damage per tick outside boundary |
| `DANGER_ZONE_TICK_INTERVAL` | TBD in Danger Zone GDD | Seconds between DoT ticks |

## Edge Cases

### Damage to a dead stickman

- **If `apply_damage()` is called on a stickman with `current_hp == 0`**: the call is silently ignored. `current_hp` stays at 0, `pending_knockback` is NOT updated, no `died` signal re-fires. The returned `DamageResult` has `final_damage=0, was_lethal=false`. Resolution: post-death physics is owned by Movement (the corpse can still ragdoll on knockback, but H&D doesn't track it).

### Two simultaneous lethal hits in same frame

- **If two damage events kill the same stickman in the same frame (e.g., bomb + mocio overlap)**: the first event drops HP to 0 and emits `died` once. The second event is ignored per Edge Case "Damage to a dead stickman." The kill is attributed to the FIRST hit's `killer`. Resolution: this is acceptable — exact attribution is a minor concern in MVP. Round State Machine treats it as one death.

### Headshot on a bomb explosion

- **If a bomb's AOE overlaps a stickman's HeadHitbox**: the Combat system MUST classify bomb hits as `BODY` (not HEAD), regardless of geometric overlap. Headshot multipliers apply only to *aimed* weapons. This is a contract enforced by Combat, not by H&D — but documented here so consistency is bidirectional.

### Body hitbox + Head hitbox overlap simultaneously (geometric tie)

- **If a weapon's collider overlaps BOTH HeadHitbox and BodyHitbox at the exact same frame (e.g., a fast horizontal swing crosses both hitboxes)**: head wins. Combat's hit detection prioritizes HEAD over BODY when both overlap. Rationale: rewarding the lucky-and-precise hit feels better than punishing it.

### Negative damage value (developer error)

- **If `apply_damage()` is called with `base_damage <= 0`**: the call is silently ignored (no HP change, no signal emission). This catches programmer errors without crashing. Log a warning in debug builds.

### Very large damage value (e.g., 999)

- **If `base_damage = 999`**: final damage clamps to remaining HP via `max(0, current_hp - final_damage)`. No special handling needed beyond the existing clamp. Useful for V1+ instakill mechanics (pit fall).

### Knockback applied to a dead stickman

- **If `apply_damage()` is called on a dead stickman (HP=0)**: per the first edge case, the call is silently ignored — INCLUDING the knockback. If we want corpses to still react to nearby explosions, that's a separate "dead-body knockback" system (out of MVP scope). Resolution: corpses are inert in MVP. They dissolve via Pre/Post-Round Screens animation, then are removed.

### Round ends before death animation completes

- **If a stickman dies but the round-state-machine win condition triggers immediately (e.g., dying stickman was the second-to-last)**: `died` signal fires for the dying stickman, then Round State Machine signals "round over" and starts the kill-shot freeze (per Camera/View). The death dissolve animation continues during the freeze (slowed by `Engine.time_scale = 0.05`). Resolution: this layering is intentional — the cinematic moment shows the death AND the survivor's victory pose simultaneously. Already documented in Camera/View edge cases.

### Player respawns mid-round (NOT in MVP)

- **MVP NOTE**: there is NO respawn during a round. Once you die, you're out. If a future V1+ mode adds respawning (battle royale style), HP must reset via `current_hp = MAX_HP, pending_knockback = ZERO`. Out of scope.

### `pending_knockback` not consumed (Movement system stalls)

- **If Movement crashes or stalls and never calls `consume_knockback()`**: `pending_knockback` accumulates indefinitely (every hit adds to it). The first time Movement recovers, an enormous knockback fires. Resolution: for MVP this is undefined behavior tolerated only in development. In production, Movement is robust enough that this won't happen. Document for future-proofing.

### Initial HP differs across stickmen

- **If a future weapon-class or difficulty system needs different initial HPs (e.g., player at 120 HP vs bots at 80)**: the system supports per-stickman `MAX_HP` via constructor parameter. NOT used in MVP (all stickmen at 100), but the data model is ready. Documented as future-proofing.

### `apply_damage` from a null/invalid killer

- **If the killer reference is null (e.g., Danger Zone DoT — no specific stickman is the killer)**: `DamageResult.killer = null`. The `died` signal handles this case — the win-condition logic in Round State Machine attributes "death by environment" rather than crediting another stickman. This matters for stat tracking ("KOs by player" should NOT include zone deaths).

### Knockback vector with NaN/infinity

- **If `apply_damage()` receives a knockback with NaN or infinite components (programmer error)**: the system performs `pending_knockback = pending_knockback + knockback`. NaN propagates and breaks Movement. Resolution: `apply_damage` validates the knockback vector at entry — if `is_finite()` fails, log an error and zero the vector. Defensive programming, debug-build assertion in release.

## Dependencies

### Upstream (this system depends on)

**None.** Pure data model — no upstream dependencies.

### Downstream (systems that depend on this one)

| Dependent | Hard / Soft | Interface |
|---|---|---|
| **Combat / Hit Detection** | Hard | Calls `apply_damage(target, base_damage, hit_location, knockback) -> DamageResult` per hit; provides hit_location classification |
| **Movement (Ragdoll)** | Hard | Calls `consume_knockback(target) -> Vector2` each `_physics_process`; receives accumulated impulse |
| **Round State Machine** | Hard | Listens to `died(victim, killer, was_headshot, killing_blow_damage)` signal |
| **Danger Zone** | Hard | Calls `apply_damage(target, DANGER_ZONE_TICK_DAMAGE, BODY, ZERO)` per stickman per tick |
| **HUD** | Hard | Reads `current_hp` and derives state for color (Full/Wounded/Critical per Art Bible 4.3) |
| **Stickman Spawning** | Hard | Initializes per-stickman HP at spawn (`current_hp = MAX_HP`, `pending_knockback = ZERO`) |
| **Save/Load** | Soft | Reads `total_damage_dealt` / `total_kos` (V1 — for Stat Tracking expansion). MVP doesn't track these. |

### Shared Resources

- **`HealthDamage`** — autoload or service object (location TBD in architecture phase) holding the `apply_damage`, `consume_knockback`, `get_hp`, and `died` signal.
- **`HitLocation`** enum — defined here, used by Combat to classify hits.
- **`DamageResult`** struct — returned from `apply_damage`, contains `final_damage`, `was_headshot`, `was_lethal`, `current_hp_after`.

### Cross-system constants registered

- `max_hp` = 100 (per-stickman initial HP)
- `headshot_multiplier` = 2.5 (damage multiplier on HEAD hits)
- `wounded_threshold` = 50 (HP below which Wounded state begins)
- `critical_threshold` = 25 (HP below which Critical state begins)

### Bidirectional consistency

- Combat GDD (when written) MUST list "depends on Health & Damage" and document the `apply_damage` call signature with `hit_location`.
- HUD GDD (when written) MUST reference the HP state thresholds defined here, NOT redefine them.
- Danger Zone GDD MUST own its DoT damage value (`DANGER_ZONE_TICK_DAMAGE`) but call into this system's `apply_damage`.

## Tuning Knobs

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| **`MAX_HP`** | int | 100 | 50 – 200 | <50: rounds end too fast, no comebacks possible | >150: rounds drag, weapons feel weak relative to HP pool |
| **`HEADSHOT_MULTIPLIER`** | float | 2.5 | 1.5 – 4.0 | <1.5: aim precision feels unrewarded; headshot mechanic is invisible | >4.0: any headshot kills instantly; degenerate strategy = camp + headshot only |
| **`WOUNDED_THRESHOLD`** | int (HP) | 50 | 30 – 70 | <30: Wounded barely visible, color transition too late | >70: Wounded shows on minor scratches, loses urgency signal |
| **`CRITICAL_THRESHOLD`** | int (HP) | 25 | 10 – 35 | <10: Critical barely registers before death | >35: Critical shows too early, "I'm dying" alarm fires too long |

**Knob interactions**:
- `HEADSHOT_MULTIPLIER × base_damage` (per-weapon, owned by Weapons GDD): the actual headshot damage is the product. If a weapon's `base_damage` is already 50, a 2.5× headshot = 125 = guaranteed kill from full HP. Tuning the multiplier alone won't fix that — coordinate with weapon-specific damage values.
- `MAX_HP / average_weapon_damage`: target ratio is ~5 (5 body hits to kill). If average weapon damage is 20 and MAX_HP is 100 → 5 body hits ✓. If we change MAX_HP to 80, the same weapons now kill in 4 hits — round shorter, may feel rushed.
- `WOUNDED_THRESHOLD` and `CRITICAL_THRESHOLD` should always have meaningful HP gap (≥15 HP) to give players a "warning state" before death. Critical-with-1-HP-warning is too late.

**Tuning workflow**: these values should be tuned via MVP playtests, NOT before. Default values are starting points. Track in a CSV "playtest log" what HP scale, multiplier, and weapon damages produced the most fun matches.

## Visual/Audio Requirements

### Visual Requirements

The Health & Damage system itself doesn't render anything — but it triggers conditions that DEPENDENT systems must visualize. This section captures the **visual contract** between H&D and its consumers.

**Per-hit feedback (Combat is the trigger; H&D is the source of truth)**:

| Event | Visual feedback | Owner system |
|---|---|---|
| **Body hit (final_damage applied)** | Hand-drawn impact star (Art Bible 2.3) at hit point. Wobble shader intensity spike on the struck stickman (1.0 → 2.7 → 1.0 over 0.3s). | Combat triggers; VFX & Camera execute |
| **Head hit (was_headshot=true)** | Larger impact star (1.4× normal size). Stickman head outline flashes Sunshine Yellow for 4 frames. Wobble spike LARGER (1.0 → 3.0 → 1.0 over 0.3s) on the struck stickman. | Combat triggers; VFX execute |
| **Damage tick (any HP loss)** | HUD health bar animates from old value to new value over 0.15s ease-out (per HUD GDD when written). The bar color may change mid-animation when crossing thresholds (e.g., 60→40 = Green→Yellow). | HUD |
| **State transition** (Full → Healthy → Wounded → Critical) | Player stickman fill saturation drops on each transition: -0% (Full/Healthy), -15% (Wounded), -30% (Critical) per Art Bible 4.3. Bar pulse begins at Critical. | Stickman renderer |
| **Death (`died` signal)** | Death dissolve animation (Art Bible 2.6) — stickman outline drifts apart into disconnected crayon strokes over 20 frames before fading. Wobble intensity ramps 1.0 → 3.0 alongside alpha 1.0 → 0.0. | Pre/Post-Round Screens |

**Hitbox visualization (debug only)**:
- HeadHitbox and BodyHitbox should be visible in DEBUG builds (toggleable with a key) so designers can verify hit detection. Render as outlined shapes (Crayon Red for HeadHitbox, Worn Navy for BodyHitbox). Hidden in production builds.

### Audio Requirements

| Event | Audio feedback | Owner system |
|---|---|---|
| **Body hit** | Generic weapon-specific hit SFX (mop slap, hammer thud, etc. per Audio GDD). Volume modulated by `final_damage / MAX_HP` ratio (small hit = quieter, big hit = louder). | Combat → Audio |
| **Head hit** | Layered: weapon-hit SFX (as above) + a **headshot accent** — short percussive "ping" or "doink" SFX, distinctive enough to register through chaos. The headshot accent is 1 specific SFX in the Audio catalog. | Combat → Audio |
| **Critical state entry** (HP crosses 25 threshold) | Brief low-volume "heartbeat" loop on the SFX bus — only audible to the player (their own stickman), not to other stickmen. Subtle: -12 dB, ~60 BPM. Adds tension. | HUD → Audio (V1 polish; could be MVP if simple) |
| **Death (`died` signal)** | Stickman dissolve sigh (per Audio GDD catalog). Plays at the death position. Pitched-down automatically if death occurs during kill-shot freeze (Camera/View). | Pre/Post-Round Screens → Audio |

**Note**: H&D itself does NOT call into Audio. It just emits `died` and returns `DamageResult`. Combat and HUD route the audio calls.

> 📌 **Asset Spec Flag** — Visual/Audio requirements for damage feedback are defined here. After the Art Bible audio sections (5+) are written and the Combat GDD is authored, run `/asset-spec system:health-damage` to produce per-event asset descriptions (impact star variants, headshot accent SFX, dissolve SFX duration, etc.) for the asset pipeline.

## UI Requirements

The Health & Damage system itself has NO UI surfaces — it's pure data. But it FEEDS the HUD (in-match UI), which IS a UI system.

**HUD requirements driven by H&D** (these belong to the future HUD GDD; documented here for traceability):

| HUD element | Driven by | Behavior |
|---|---|---|
| **Player health bar** | `current_hp / MAX_HP` ratio | Horizontal bar, fill width = HP%; color from state (Full=Green, Wounded=Yellow, Critical=Red) per Art Bible 4.3 |
| **Player health bar pulse** | State == Critical | ±1px wobble animation at 4Hz, only when state is Critical (NOT in higher states) |
| **Player health bar damage flash** | On `apply_damage` event affecting player | Brief Crayon Red overlay on the bar for 6 frames, then fades to the new state color |
| **Other stickmen health bars** | Other stickmen's HP | Smaller bars above each enemy stickman (mini-bars), only visible if HP < MAX_HP. Hide at full HP to reduce visual clutter. |
| **Death icon overlay (V1+)** | `died` signal fired for any stickman | Crayon-X overlay on the dead stickman's position for 1 second. Out of MVP scope. |

> **📌 UX Flag — Health & Damage**: This system contributes to the HUD which is a UI system. In Phase 4 (Pre-Production), run `/ux-design` to create a UX spec for the in-match HUD that consolidates all health-bar behaviors specified here PLUS the round timer (from Round State Machine) and the weapon-held icon (from Weapons). Stories that implement the HUD should cite `design/ux/hud.md` (when written), not this GDD directly.

## Acceptance Criteria

### Functional

- **GIVEN** a freshly-spawned stickman with `current_hp = 100`, **WHEN** `apply_damage(target, 20, BODY, Vector2(600, 0))` is called, **THEN** `current_hp == 80`, `pending_knockback == Vector2(600, 0)`, and the returned `DamageResult` has `final_damage=20, was_headshot=false, was_lethal=false, current_hp_after=80`.

- **GIVEN** a stickman with `current_hp = 100`, **WHEN** `apply_damage(target, 20, HEAD, ZERO)` is called, **THEN** `current_hp == 50` (because 20 × 2.5 = 50), and `DamageResult.was_headshot == true`.

- **GIVEN** a stickman with `current_hp = 15`, **WHEN** `apply_damage(target, 20, BODY, ZERO)` is called, **THEN** `current_hp == 0`, `DamageResult.final_damage == 20` (the computed value), but `actual_damage_dealt = 15` (current_hp - new_hp), AND the `died` signal emits exactly once with `was_headshot=false`.

- **GIVEN** a stickman in the same frame is hit by mocio (knockback `(600, 0)`) and bomb (knockback `(0, -1500)`), **WHEN** Movement calls `consume_knockback(target)`, **THEN** the returned vector is `(600, -1500)` and `target.pending_knockback == Vector2.ZERO` after consumption.

- **GIVEN** a stickman with `current_hp = 0`, **WHEN** `apply_damage(target, 50, HEAD, knockback)` is called, **THEN** `current_hp` stays `0`, `pending_knockback` is NOT updated, and `DamageResult.final_damage == 0, was_lethal=false`. NO `died` signal fires (already dead).

- **GIVEN** the `died` signal subscription, **WHEN** a stickman dies from a bomb at HP 5, **THEN** the signal payload contains `victim`, `killer` (the bomb-thrower), `was_headshot=false`, `killing_blow_damage=5`.

### State Derivation

- **GIVEN** `current_hp == 100`, **WHEN** the HUD queries the HP state, **THEN** the state is `Full` and the bar color is Leaf Green (`#5BAD6F`).
- **GIVEN** `current_hp == 60`, **WHEN** queried, **THEN** state is `Healthy`, color Leaf Green.
- **GIVEN** `current_hp == 30`, **WHEN** queried, **THEN** state is `Wounded`, color Sunshine Yellow (`#F2C94C`).
- **GIVEN** `current_hp == 10`, **WHEN** queried, **THEN** state is `Critical`, color Crayon Red (`#D94F3D`), pulse wobble active at 4Hz.

### Performance

- **GIVEN** the system is processing 4 simultaneous stickmen, **WHEN** profiled, **THEN** the entire H&D system contributes ≤0.05ms per frame (it's pure data ops, should be negligible).
- **GIVEN** the `apply_damage` call, **WHEN** measured in isolation, **THEN** O(1) execution time — no iteration over collections, no allocations.

### Integration

- **GIVEN** a complete combat round with weapon hits, knockbacks, and a final death, **WHEN** the round ends, **THEN** the HUD displayed health changes correctly throughout, the Movement system received correct knockback impulses, the Round State Machine received exactly one `died` signal at the correct time, and the Danger Zone DoT (if active) reduced HP at the correct rate.

### Cross-system contract

- **GIVEN** the Weapons GDD specifies a weapon with `base_damage = 25`, **WHEN** that weapon hits a stickman in HEAD, **THEN** the H&D system applies `25 × 2.5 = 63 (rounded)` damage. (This validates the multiplier is correctly applied regardless of source weapon — H&D doesn't know about specific weapons, only about damage values.)

### Defensive

- **GIVEN** a buggy caller passes `apply_damage(target, -10, BODY, ZERO)`, **WHEN** the call executes, **THEN** no HP change occurs, no signal fires, a debug-build warning is logged.
- **GIVEN** a buggy caller passes a knockback vector with `INF` or `NaN` components, **WHEN** the call executes, **THEN** the knockback is zeroed (defensive replacement) and a debug-build warning is logged.

## Open Questions

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-1 | Headshot multiplier 2.5×: is it the right balance? Too low and headshots feel inconsequential; too high and the meta becomes "headshot only or lose." | game-designer + playtest | A/B test 2.0× / 2.5× / 3.0× in MVP playtest week. Track headshot frequency, kill distribution, player-reported satisfaction. | MVP playtest |
| OQ-2 | Should the HeadHitbox be smaller than the visible head sprite (to avoid "lucky cheap headshots")? Or larger (to make precision feel rewarded)? | game-designer | Decide during Combat GDD authoring. Default: hitbox EQUAL to visible head circle for honesty. | Combat GDD |
| OQ-3 | Critical-state "heartbeat" audio loop: MVP polish or V1? It's small but adds dev work and could be annoying if poorly tuned. | game-designer + sound-designer | Defer to V1. MVP can ship with just the bar pulse + color. Decide after first MVP playtest. | V1 design |
| OQ-4 | If a future weapon has a "splash damage" cone (not standard AOE bomb), should it count as HEAD or BODY for stickmen with heads in the cone? | game-designer | Decide when designing each AOE weapon variant. Default: AOE = always BODY (consistent with bomb rule). | Weapons GDD |
| OQ-5 | Should overkill damage be tracked separately for stat purposes (e.g., "you dealt 250 damage but only 30 was needed")? | analytics-engineer | V1 stat tracking expansion. MVP doesn't need this — total_damage_dealt isn't a stat. | V1 |
| OQ-6 | If V1 adds character cosmetic skins, do skins affect hitbox shape? | art-director + game-designer | Probably no — hitbox is logical, skin is decorative. But verify when first cosmetic skin is designed. | V1 cosmetics design |
| OQ-7 | Pit fall instakill: V1 considers adding pit hazards. They would call `apply_damage(target, MAX_HP, BODY, ZERO)`. Should this be a special damage source (e.g., to skip kill-shot freeze for "fell into a hole" deaths)? | game-designer | V1 hazard design. Not MVP. | V1 |
