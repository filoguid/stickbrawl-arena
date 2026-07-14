# Combat / Hit Detection

> **Status**: Approved (2026-07-05 — lean re-check passed; see review log)
> **Author**: Francesco Guidieri + game-designer (orchestrator) + systems-designer + gameplay-programmer + creative-director + qa-lead
> **Last Updated**: 2026-07-05
> **Implements Pillar**: Le Armi Sono il Dramma (Pillar 2) — primary; Caos Leggibile (Pillar 1) — supporting; Vittoria Che Si Sente (Pillar 4) — supporting
> **System Layer**: Core Gameplay
> **Priority Tier**: MVP

## Overview

The **Combat / Hit Detection** system is the dispatcher hub of Stickbrawl Arena: it detects when a weapon's collider overlaps a stickman's hitbox, classifies the hit as HEAD or BODY, and fires the full reaction chain that turns one input into arena-wide spectacle. Per live target hit, Combat triggers exactly five reactions: (1) `H&D.apply_damage(target, base_damage, hit_location, knockback)`, (2) the Crayon Wobble Shader intensity spike (1.0→2.7 normal / →3.0 headshot, then return to 1.0 over 0.3s) on the struck stickman, (3) `CameraShake.shake(camera, 3.0, 0.15)`, (4) the weapon-specific hit SFX (plus a headshot accent SFX on HEAD) — with one exception: for AOE hits the per-target SFX is suppressed and replaced by a single `bomb_explode` at the detonation center (Rule 7), and (5) the impact-star VFX (per Art Bible 2.3). AOE detonations additionally fire one per-detonation `VFX.spawn_explosion` call — a detonation-level event, not a sixth per-target reaction (see V/A). Combat does NOT own weapons — Weapons GDD owns each weapon's `base_damage`, `base_knockback`, hitbox geometry, and swing animation. Combat owns the *dispatch logic per pattern*: the four MVP patterns are melee swing arc (Area2D activated for ~0.3s), projectile (Area2D on a moving body), AOE explosion (synchronous `intersect_shape` query at detonate), and stat-disruptor (minimal damage 3 HP + heavy knockback, dual-mode with a floor peel — per weapons.md Rule 7). Combat is also responsible for the dead-body knockback path (Movement Rule 10 / Option C hybrid): live stickmen receive damage via H&D *and* impulse via the H&D pending_knockback chain; dead stickmen receive only the impulse, applied directly via `stickman.apply_external_impulse()` (1-arg method on the body). Combat is stateless as a system — all transient state lives on individual active weapon nodes (the per-swing `already_hit` Dictionary).

## Player Fantasy

### Player Engagement: Direct

Combat is the most directly-felt system in the game. Every weapon swing, every connect, every miss, every headshot — the player is in continuous dialogue with Combat for the entire match. Input goes in (aim + button); spectacle comes out (knockback + ragdoll + sound + flash + screen shake).

### Anchor Fantasy

> **"You hit one stickman and the whole arena moves."**

Combat sits at the apex of player feedback — the moment where intent (input + aim + weapon choice) translates into spectacle. You aim the slingshot at the bot near the corner. The pellet connects. Bot ragdolls sideways into a second bot, who knocks over a corpse mid-fall, which slides into a third bot's path. **You did one thing. The arena did six.** You don't author the chaos — you *trigger* it, and then you watch your single clean input ripple through the physics simulation as if you'd choreographed the whole sequence.

This is what makes Stickbrawl different from *Stick Fight* (mostly direct duels) and closer to *Duck Game*'s "beautiful accident" energy: Combat as **the ignition point of emergent comedy**.

### Pillar Anchor

- **Pillar 2 (Le Armi Sono il Dramma) — primary**: Combat is the system that delivers Pillar 2. Each of the 4 MVP weapons has a different feel (melee thwack, ranged ping, AOE chaos, banana indignity) — but it is Combat that translates each weapon's identity into the visible+audible+physical reaction chain that *makes* the weapon a character.
- **Pillar 1 (Caos Leggibile) — supporting**: every hit produces a reaction chain that reads cleanly even under chaos. Wobble spike + camera shake + SFX + impact star together carry the "what just happened" message even when the player's eye lost track of the hit moment.
- **Pillar 4 (Vittoria Che Si Sente) — supporting**: the killing blow is a Combat hit like any other — but it is *the* Combat hit that triggers the kill-shot freeze (via Round State Machine, observing H&D's `died` signal, calling Camera/View). The win is built on top of Combat's reaction layer.

### Design Test

> **"After the hit lands, can the player tell — without context — what weapon was used, who got hit, and where the hit will send them?"**

If yes, Combat's reaction chain is doing its three jobs (weapon identity, target legibility, knockback prediction) all at once. If no, one of the five reactions is too quiet, too generic, or too disconnected from the others.

### Tone Voice — secondary anchors used in rules

- *"Combat is the dispatch chain. Five reactions, every hit, no exceptions."* — defends the rule that all five reactions fire on every live hit (no silent-skip code paths, AC-RD-01).
- *"The arena is the audience. The weapon is the punchline."* — defends friend-or-foe (everyone can be hit including yourself; the player IS the chaos as much as they cause it).

## Detailed Design

### Core Rules

**Rule 1 — Hit Detection Model: Weapon-Side**

Each weapon owns its own `Area2D` hitbox. The weapon activates the Area2D on swing/launch and connects to its own `area_entered` signal. When a stickman's `HeadHitbox` or `BodyHitbox` enters the weapon's Area2D, the weapon classifies the hit and dispatches to Combat.

**Rejected**: world-side detection (each stickman broadcasts "I was hit by X") — would couple every stickman to every weapon type. **Rejected**: `body_entered` on the RigidBody2D — would lose head/body distinction (would have to query overlapping areas after the fact). **Rejected**: `ShapeCast2D` — designed for tunnel checks, not swing arcs.

**Rule 2 — HeadHitbox + BodyHitbox per Stickman**

Each stickman has two child `Area2D` nodes (passive monitors — `monitorable=true`, `monitoring=false`):

| Node | Shape | Dimensions | Anchor | Layer |
|---|---|---|---|---|
| `HeadHitbox` | `CircleShape2D` | radius = **15 px** | top of capsule, ~20px above center | `WEAPON_HITBOX` (5) |
| `BodyHitbox` | `CapsuleShape2D` | width = **50 px**, height = **70 px** | center of capsule body, ~5 px below center | `WEAPON_HITBOX` (5) |

Rationale:
- Head radius 15 px is intentionally smaller than the 30-px head sprite — equal-to-sprite would yield "lucky cheap headshots" at oblique angles. 15 px makes the skill axis honest (resolves H&D OQ-2).
- Body capsule 50×70 is slightly inside the 60×90 stickman capsule so hits don't extend into "feet" / outside-silhouette regions.
- Both are `monitorable=true` so weapon Area2Ds (which set `monitoring=true`) detect them.

**Rule 3 — Hit-Location Classification (HEAD wins on tie, AOE always BODY)**

Per H&D Rule 4 + Edge Case "Body hitbox + Head hitbox overlap simultaneously": if a weapon's Area2D overlaps BOTH HeadHitbox and BodyHitbox on the same stickman in the same physics frame, classify HEAD. Per H&D Rule 6: AOE/bomb hits classify BODY regardless of geometric overlap.

**Implementation pattern (deferred resolution to handle signal-ordering risk)**:

The weapon collects all hit signals during a physics frame into a per-frame buffer keyed by target stickman. At end of frame (`call_deferred` or end-of-`_physics_process`), the buffer is resolved per target:

```gdscript
# Pseudocode — collected during area_entered, resolved at frame end:
buffer: Dictionary = {}  # stickman → HitLocation seen this frame

func _on_area_entered(area: Area2D) -> void:
    var stickman = _resolve_stickman(area)
    if stickman == null: return
    var loc = HEAD if area.name == &"HeadHitbox" else BODY
    if buffer.has(stickman):
        # Tie-break: HEAD wins
        if loc == HEAD: buffer[stickman] = HEAD
    else:
        buffer[stickman] = loc
    call_deferred(&"_resolve_buffer")  # idempotent

func _resolve_buffer() -> void:
    for stickman in buffer:
        var loc = buffer[stickman]
        if not already_hit_this_swing.has(stickman):
            already_hit_this_swing[stickman] = loc
            Combat.dispatch_hit(self, stickman, loc, _compute_knockback(self, stickman, loc))  # 4-arg — knockback per F4
    buffer.clear()
```

Deferred resolution makes the system independent of signal-emission order between two `Area2D` nodes — both signals enter the buffer; HEAD wins regardless of which arrived first.

**Rule 4 — Per-Swing Single-Hit Guarantee (Hybrid: engine + explicit Dictionary)**

A melee or stat-disruptor weapon's Area2D is active for ~0.3s. During that window, each victim is hit AT MOST ONCE.

Mechanism (hybrid):
1. **Engine-driven dedup** (free): Godot's `area_entered` fires once per unique entry. With `monitoring` toggled false→true at swing-start, the engine's overlap state resets — the first overlap with each target triggers `area_entered` exactly once.
2. **Explicit `already_hit_this_swing: Dictionary`** safety net (per Rule 3 pattern): caught by the buffer-resolution check `if not already_hit_this_swing.has(stickman)`. Defends against re-entry edge cases (target enters → exits → re-enters within the 0.3s window).
3. **"Already inside on enable"** edge case: when `monitoring` is set true while a stickman is already overlapping, `area_entered` may not fire for that pre-existing overlap. A synchronous `get_overlapping_areas()` call immediately after enabling is a **no-op** — overlap lists update only during the physics step. Mitigation: **deferred one-physics-frame poll** — enable monitoring, await one physics frame, then poll `get_overlapping_areas()` and seed the buffer with whatever is inside. The `already_hit_this_swing` set dedups against targets whose `area_entered` also fired normally in the meantime.

```gdscript
func swing_start() -> void:
    already_hit_this_swing.clear()
    hitbox.monitoring = true
    _poll_pre_existing_overlaps()  # deferred — see note below

func _poll_pre_existing_overlaps() -> void:
    await get_tree().physics_frame  # overlap lists update during the physics step
    if not hitbox.monitoring:
        return  # swing already ended — 0.3s window; one frame is safely inside it
    for area in hitbox.get_overlapping_areas():
        _on_area_entered(area)  # safe: already_hit / buffer dedup absorbs duplicates

func swing_end() -> void:
    hitbox.monitoring = false
    already_hit_this_swing.clear()
```

> **Implementation-verify note (Godot 4.6)**: the engine may re-emit `area_entered` for pre-existing overlaps on the next physics update after `monitoring = true`, which would make the poll redundant. Verify against the pinned 4.6 docs (`docs/engine-reference/godot/`) during implementation and keep whichever mechanism works; either way the `already_hit_this_swing` set dedups, so the poll is safe to keep alongside engine re-emission.

**Rule 5 — AOE / Bomb Detection (Synchronous Shape Query)**

On bomb detonate at world position `C` with radius `R`:

```gdscript
func detonate(C: Vector2, R: float, D_max: int, D_min: int, K_max: float, K_min: float) -> void:
    var space := get_world_2d().direct_space_state
    var shape := CircleShape2D.new()
    shape.radius = R
    var query := PhysicsShapeQueryParameters2D.new()
    query.shape = shape
    query.transform = Transform2D(0.0, C)
    query.collision_mask = COLLISION_LAYER_STICKMAN  # bit 2 — NOT layer HITBOX (5)
    var hits = space.intersect_shape(query, 8)  # second arg = max results (positional — GDScript has no keyword args)
    for hit in hits:
        var stickman = hit.collider
        var d = stickman.global_position.distance_to(C)
        var damage = _aoe_damage_falloff(d, R, D_max, D_min)  # F2
        var knockback = _aoe_knockback(C, stickman.global_position, d, R, K_max, K_min)  # F3
        if stickman.is_alive():
            Combat.dispatch_hit_aoe(self, stickman, damage, knockback)  # → apply_damage(BODY) + reactions
        else:
            stickman.apply_external_impulse(knockback)  # corpse-only path — 1-arg method on the stickman body (Movement Rule 10 / Option C)
```

Notes:
- The query masks `STICKMAN (2)`, NOT `WEAPON_HITBOX (5)`. Bombs don't care about head/body distinction — they hit the RigidBody2D directly.
- `intersect_shape` is synchronous (no frame delay vs the brief-Area2D pattern, per gameplay-programmer Risk 4).
- The max-results argument (`8`) is a soft safety cap — only 4 stickmen exist in MVP, but the cap prevents pathological queries.
- For dead stickmen, Combat bypasses H&D entirely and calls `apply_external_impulse` directly (Option C hybrid).
- **No line-of-sight check** in MVP: bombs damage stickmen through walls (Pillar 2 — weapons create drama; consistent attribution with the Locked table and AC-EC-02). Documented in E2.

**Rule 6 — Friend-or-Foe: Yes, Full Friendly Fire**

Player can damage themselves with their own bomb. Bots' bombs damage other bots. No team check, no source-identity filter. Aligns with Stick Fight, Pillar 1 (chaos legibility — every hit visible regardless of source), and Pillar 2 (weapons create drama including self-inflicted drama).

**Rule 7 — Reaction Dispatch (5 reactions, every live hit; AOE suppresses per-target SFX)**

**Combat never computes damage.** `weapon.base_damage` (or the F2 falloff value for AOE) passes through to H&D **untouched** — H&D applies the 2.5× headshot multiplier internally (health-damage.md Formula 1). A Combat-side multiplier would double it (2.5 × 2.5 = 6.25× headshots). F4 defines *knockback*, not damage — the knockback vector is computed by the caller (F3/F4) and arrives as the 4th argument.

When a hit is dispatched:

```gdscript
func dispatch_hit(weapon: Weapon, target: Stickman, hit_location: HitLocation, knockback: Vector2) -> void:
    # Non-AOE entry point: base_damage passes through UNTOUCHED (H&D owns the 2.5× headshot multiplier)
    _dispatch(weapon, target, weapon.base_damage, hit_location, knockback)

func dispatch_hit_aoe(weapon: Weapon, target: Stickman, damage: int, knockback: Vector2) -> void:
    # AOE entry point: damage precomputed via F2 falloff; always BODY (H&D Rule 6)
    _dispatch(weapon, target, damage, BODY, knockback)

func _dispatch(weapon: Weapon, target: Stickman, damage: int, hit_location: HitLocation, knockback: Vector2) -> void:
    var result: DamageResult = HealthDamage.apply_damage(target, damage, hit_location, knockback)
    if result.final_damage <= 0:
        return  # corpse hit / overkill on dead — suppress all reactions (Pillar 1, no phantom hits)
    # Five reactions, in order:
    _trigger_wobble_spike(target, hit_location == HEAD)         # 1: shader uniform Tween
    CameraShake.shake(camera, 3.0, 0.15)                        # 2: registry combat_hit_shake_*
    if not weapon.is_aoe:                                       # 3: per-target SFX — SUPPRESSED for AOE hits
        AudioBus.play_sfx_2d(weapon.hit_sfx, target.global_position)  # weapon-specific
        if result.was_headshot:
            AudioBus.play_sfx_2d(headshot_accent_sfx, target.global_position)  # 3b: HEAD only
    # AOE audio: `bomb_explode` (the bomb's hit_sfx) plays exactly ONCE per detonation, at the
    # detonation center, fired by detonate() — NOT here, NOT per target. AOE hits are always
    # BODY (H&D Rule 6), so a headshot accent can never occur on an AOE hit. See V/A Audio table.
    VFX.spawn_impact_star(target.global_position, result.was_headshot)     # 4: Art Bible 2.3
    # 5: knockback already applied via apply_damage → consume_knockback chain (no Combat call needed)
```

The `if result.final_damage <= 0` early-return is the **corpse-hit suppression rule**: if H&D returned a no-op (target was already dead or already at 0 HP), Combat does not fire wobble/shake/audio/VFX. This enforces Pillar 1 — no phantom hits on corpses.

The `if not weapon.is_aoe` branch is the **AOE audio exception**: per-target hit SFX are suppressed for AOE hits to avoid N-fold explosion-SFX overlap on a multi-target bomb; the audio reaction for an AOE hit is delivered once per detonation (`bomb_explode` at the detonation center). All other reactions (damage, wobble, shake, impact star) remain strictly per-target. AC-RD-03 tests this shape.

**Rule 8 — Wobble Spike Tween Behavior**

```gdscript
func _trigger_wobble_spike(target: Stickman, is_head: bool) -> void:
    var peak: float = minf(3.0 if is_head else 2.7, 4.0)  # defensive clamp at call site — shader safe range [0.0, 4.0]
    # Route through the shader GDD's set_intensity() helper (dev-build clamp + warning on >4.0),
    # NOT raw set_shader_parameter — per Crayon Wobble Shader GDD Edge Case "intensity > 4.0".
    # The helper writes to the per-instance duplicated material (shader GDD Rule 3; see E16).
    target.wobble.set_intensity(peak)  # immediate spike
    var tween = create_tween()
    tween.tween_method(target.wobble.set_intensity, peak, 1.0, 0.3) \
        .set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)  # cubic ease-out per shader GDD spike contract
```

**Time-scale note**: no pause-mode configuration is needed. `Tween.set_pause_mode` governs behavior under `get_tree().paused` only (Godot 4 default is `TWEEN_PAUSE_BOUND` — bound to the creating node), and has nothing to do with `Engine.time_scale`. Tweens advance on time-scale-scaled delta by default, so the spike slows naturally to 5% during kill-shot freeze with zero special setup (see E5).

Concurrent spikes overlap without cancelling — the implementation MUST NOT call `kill()` on the prior tween. Each tween writes the parameter independently; the LATEST write wins (NOT a sum — see E11), per H&D Edge Case "Two simultaneous impact spikes" + Crayon Wobble Shader GDD Rule 8.

**Rule 9 — Weapon Detection Patterns (per pattern dispatch)**

| Pattern | Detection mechanism | Dedup | Hitbox lifetime | Notes |
|---|---|---|---|---|
| **Melee swing (mocio)** | Area2D activated on swing-start, deactivated on swing-end | Per-swing `already_hit_this_swing` Dictionary (Rule 4) | ~0.3s scaled time | Spin via `apply_torque_impulse(± MOCIO_SPIN_TORQUE)` on hit (weapons.md Rule 4; torque-only — linear knockback exclusively via the H&D channel). Tween scaled to `time_scale`. |
| **Projectile (slingshot)** | Area2D on a moving RigidBody2D (or CharacterBody2D) | Implicit via `queue_free` on first hit | Until first hit OR despawn | No `already_hit` needed: the body destroys itself on hit. |
| **AOE explosion (bomb)** | Synchronous `intersect_shape` query at detonate | N/A — one-shot query | Single frame | Always BODY classification. Mask = `STICKMAN (2)`. |
| **Stat-disruptor (banana)** | Thrown Area2D projectile (direct hit), then a persistent `BananaFloor` Area2D floor-peel hazard at the landing point (weapons.md Rule 7) | Projectile: transitions to floor-peel on first hit; peel: single-trigger `peel_triggered` flag | Projectile: until first hit / 640 px / wall contact. Peel: 3.5s | Direct hit: `base_damage = 3`, heavy knockback — standard Combat dispatch. Peel slip: pure impulse via `stickman.apply_external_impulse`, bypasses Combat entirely (Weapons owns). |

Combat owns dispatch logic per pattern; Weapons GDD owns per-weapon data (damage, radius, knockback magnitude, swing duration, projectile speed).

**Rule 10 — Collision Layer Assignment (extends Movement Rule 9 with new layer 5)**

| Layer | Bit | Purpose | Owner GDD |
|---|---|---|---|
| `WORLD` | 1 | Walls + StaticBody2D | Movement |
| `STICKMAN` | 2 | All stickman RigidBody2D bodies | Movement |
| `HAZARD_TRIGGER` | 3 | Pit + spike Area2D (monitors) | Movement |
| `WEAPON_PICKUP` | 4 | Weapon ring Area2D (monitors) | Movement |
| **`WEAPON_HITBOX`** | **5** | **Stickman HeadHitbox + BodyHitbox Area2D (passive)** | **Combat (this GDD)** |

Layer-mask matrix additions (extends Movement Rule 9):

| Object | `collision_layer` | `collision_mask` | Notes |
|---|---|---|---|
| Stickman `HeadHitbox` Area2D | WEAPON_HITBOX (5) | — | Passive monitor; `monitorable=true, monitoring=false` |
| Stickman `BodyHitbox` Area2D | WEAPON_HITBOX (5) | — | Passive monitor |
| Melee weapon Area2D | — | WEAPON_HITBOX (5) | Active monitor; `monitoring=true` during swing |
| Projectile Area2D | — | WEAPON_HITBOX (5) | Active monitor; `monitoring=true` until hit |
| Bomb `intersect_shape` query | — | STICKMAN (2) | NOT WEAPON_HITBOX — bomb queries the body, not the hitbox |

The bomb-vs-melee mask asymmetry is documented to prevent the gameplay-programmer's flagged Risk 4 (cargo-culted bomb mask).

**Rule 11 — Weapon Hitbox Follows the Swinging Stickman**

The weapon's Area2D is a child of the weapon scene, which is held by the stickman. If the stickman is knocked back mid-swing, the weapon's hitbox travels with them. This is correct behavior — the hitbox is body-space, not world-space. Emergent chaos: a stickman who is launched into another stickman's path while still mid-swing can land hits during their involuntary motion. Documented in E6.

### States and Transitions

Combat is **stateless as a system** — it is a pure dispatcher. Per-active-weapon transient state:

| State (per weapon node) | Description | Entry trigger | Exit trigger |
|---|---|---|---|
| `IDLE` | Hitbox `monitoring = false`, no `already_hit_this_swing` | Default; after `swing_end()` | `swing_start()` |
| `ACTIVE` | Hitbox `monitoring = true`; `already_hit_this_swing` accumulating | `swing_start()` (Input or Bot AI fires `attack`) | `swing_end()` (Tween completes after weapon-specific duration) |

Projectile pattern doesn't use these states — it's IDLE while parented to a stickman, then a brief in-flight phase, then `queue_free`. AOE pattern is fully stateless — just a synchronous query at detonate.

There is NO Combat-level state machine. All per-hit logic is in `dispatch_hit()` (Rule 7) and is fully reentrant.

### Interactions with Other Systems

| Other System | Direction | Interface | Notes |
|---|---|---|---|
| **Health & Damage** (downstream, hard) | Push | `apply_damage(target, damage, hit_location, knockback) -> DamageResult` per live hit. Combat reads `result.final_damage`, `result.was_headshot`, `result.was_lethal`. | The dead-stickman guard is in H&D, not Combat — Combat just checks `final_damage <= 0` to gate reactions. |
| **Movement** (downstream, hard) | Push (corpse path only) | `stickman.apply_external_impulse(impulse)` — 1-arg method on the body — for AOE knockback on DEAD stickmen only (Option C). For live stickmen, knockback flows EXCLUSIVELY via H&D's `pending_knockback` (no direct impulse). | Combat enumerates RigidBody2D in bomb radius; for dead targets only, bypasses H&D and applies the impulse directly. |
| **Crayon Wobble Shader** (downstream, hard) | Push | Via the shader GDD's `set_intensity()` helper (clamps to safe range + warns) + Tween to 1.0 over 0.3s. Peak is 2.7 (body) or 3.0 (head). Concurrent spikes: LATEST write wins (NOT a sum — Rule 8 / E11). | Combat owns the spike trigger; shader GDD owns the parameter contract. |
| **Camera / View** (downstream, hard) | Push | `CameraShake.shake(camera, 3.0, 0.15)` per hit. Multi-source shakes stack additively (Camera GDD Rule 2). | Camera shake on EVERY live hit, including AOE per-target. |
| **Audio** (downstream, hard) | Push | `AudioBus.play_sfx_2d(weapon.hit_sfx, position)` per hit; `AudioBus.play_sfx_2d(headshot_accent_sfx, position)` additionally on HEAD hits | Per-weapon hit SFX is owned by Weapons GDD; the headshot accent SFX is owned by Audio GDD's catalogue. |
| **VFX / Particles** (downstream, hard — provisional) | Push | `VFX.spawn_impact_star(position, was_headshot)` — 1.4× larger star on headshots per Art Bible 2.3 + H&D V/A | VFX GDD not yet authored. Provisional contract — Combat will implement against this signature when VFX is designed. |
| **Input** (upstream, soft — via Weapons) | Pull | Combat does not read Input directly. Weapons (or Stickman controller) detect `Input.is_action_just_pressed(&"attack")` and call `weapon.swing_start()`. | The weapon is the layer that bridges Input and Combat. |
| **Weapons** (upstream, hard — owns data) | Configuration | Weapons provides per-weapon data: `base_damage: int`, `base_knockback: float`, `hit_sfx: AudioStream`, hitbox geometry, swing duration, projectile speed, AOE radius, AOE D_max/D_min, AOE K_max/K_min | Weapons GDD ✅ authored (weapons.md) — satisfies this contract. Authored bomb: R=160, D_max=100, D_min=20, K_max=2400, K_min=600. |
| **Bot AI** (upstream, hard — same path as player) | Pull | Bot AI calls `weapon.swing_start()` when its decision tree fires "attack". Same code path as Input; Bot AI just supplies the trigger. | Bots use Combat exactly like the player. |
| **Round State Machine** (downstream, none direct) | None | RSM observes H&D's `died` signal directly (NOT a Combat signal). Combat fires no signals. | If H&D's `died` fires from a Combat-driven kill, RSM picks it up via H&D, not Combat. |
| **Stickman Spawning** (peer, hard composition) | Compose | Spawns each stickman with the HeadHitbox + BodyHitbox children configured per Rule 2 | Hitbox geometry is Combat's contract; Spawning instantiates it. |
| **Arena / Map Loader** | None | Arena layout is opaque to Combat. AOE bomb queries through walls (Rule 5 / E2 — chaos pillar). | One-way — Combat reads physics world, doesn't call arena. |
| **HUD** | None | HUD reads HP from H&D, weapon from Weapons. Doesn't read Combat state. | — |

## Formulas

### Formula F1 — Hit-Location Classification

The `combat_hit_location` formula resolves a weapon's hit on a target into HEAD or BODY. Buffer-based deferred resolution (Rule 3) handles the same-frame head+body tie.

```
hit_location(weapon, entered_areas_this_frame, target) =
    BODY                              if weapon.is_aoe
    HEAD                              if any(area.name == "HeadHitbox" for area in entered_areas_this_frame[target])
    BODY                              otherwise
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| `weapon.is_aoe` | bool | bool | {true, false} | True for bomb-type weapons; forces BODY |
| `entered_areas_this_frame[target]` | Array[Area2D] | collected during a frame | 0–2 elements | All hitbox Area2Ds the weapon overlapped this frame for this target |
| `hit_location` | HitLocation enum | enum | {HEAD, BODY} | Output passed to `H&D.apply_damage` |

**Output Range**: `{HEAD, BODY}`. HEAD yields 2.5× damage via H&D Formula 1. BODY yields 1.0×. AOE always BODY.

**Worked example — same-frame tie**:

Frame N: bomb explodes around stickman A. Wait — bomb is AOE. Skip to non-AOE example.

Frame N: mocio swing arc overlaps both `HeadHitbox` and `BodyHitbox` for stickman A in the same physics frame.
- `_on_area_entered(HeadHitbox)` fires: buffer = `{A: HEAD}`.
- `_on_area_entered(BodyHitbox)` fires: buffer already has `A: HEAD`. Tie-break: HEAD wins. buffer stays `{A: HEAD}`.
- End of frame: `_resolve_buffer()` runs once. `already_hit_this_swing[A] = HEAD`. `Combat.dispatch_hit(weapon, A, HEAD, knockback)`.

Result: one apply_damage call, classified HEAD, regardless of which signal fired first.

### Formula F2 — AOE Damage Falloff (Linear)

Linear falloff is the design choice (rejected quadratic — too soft center, too hard edge cliff for the game's pacing).

```
aoe_damage(d, R, D_max, D_min) = D_min + (D_max - D_min) × (1 - d / R)
```

Clamped: `aoe_damage = clamp(round(value), D_min, D_max)`. If `d >= R`: target is outside radius (not in `intersect_shape` result; `aoe_damage` not called).

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Distance | `d` | float | [0, R) px | Distance from bomb center C to target center |
| Radius | `R` | float | [50, 300] px | Bomb explosion radius — owned by Weapons GDD (authored: **160**, weapons.md) |
| Max damage | `D_max` | int | [1, 100] | Damage at center (d=0) — Weapons GDD owns (authored: **100** = MAX_HP, weapons.md) |
| Min damage | `D_min` | int | [1, D_max] | Damage at edge — Weapons GDD owns (authored: **20**, weapons.md) |
| Output damage | `aoe_damage` | int | [D_min, D_max] | `base_damage` passed to `apply_damage(target, ..., BODY, ...)` |

**Output Range**: `[D_min, D_max]` inclusive. H&D further clamps to remaining HP for overkill.

**Worked example** (authored bomb values, weapons.md: R=160, D_max=100, D_min=20):
| Target distance | Computed | Final (rounded) |
|---|---|---|
| 0 px (center) | 20 + 80 × 1.0 = 100 | **100** |
| 80 px (half R) | 20 + 80 × 0.5 = 60 | **60** |
| 152 px (edge, 0.95R) | 20 + 80 × 0.05 = 24 | **24** |
| 160 px (boundary) | not called — outside query radius | n/a |

**Boundary behavior**:
- `d=0, D_max=100`: full damage. `D_max = 100 = MAX_HP` — a direct-center bomb hit one-shots a full-HP stickman. Intentional design ceiling (weapons.md Rule 6), counter-balanced by the 1.2s telegraphed fuse.
- `R=0`: degenerate; query returns nothing (geometric impossibility). Validated in Weapons GDD asset import.
- `D_min=D_max`: flat damage across radius. Valid but loses the "closer is better" drama.

### Formula F3 — AOE Knockback Falloff + Direction

```
knockback_direction(C, T) = (T - C).normalized()
                            (or random unit vector if d < 1.0; see E7)

knockback_magnitude(d, R, K_max, K_min) = K_min + (K_max - K_min) × (1 - d / R)

aoe_knockback_vector = knockback_direction × knockback_magnitude
```

Same linear-falloff shape as F2; independently tunable knockback values.

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Bomb center | `C` | Vector2 | within arena bounds | Detonation point |
| Target center | `T` | Vector2 | within arena bounds | Target stickman position |
| Distance | `d` | float | [0, R) px | `(T-C).length()` |
| Radius | `R` | float | [50, 300] px | Same as F2 (authored: 160) |
| Max knockback | `K_max` | float | [600, 2400] px/s | At center — Weapons GDD owns (authored: **2400**, bomb — the roster max) |
| Min knockback | `K_min` | float | [100, K_max] px/s | At edge — Weapons GDD owns (authored: **600**, bomb) |
| Knockback dir | `knockback_direction` | Vector2 | unit vector | Outward radial; fallback at d→0 |
| Knockback magnitude | `knockback_magnitude` | float | [K_min, K_max] px/s | Scalar |
| Output | `aoe_knockback_vector` | Vector2 | magnitude [K_min, K_max] | Vector passed to `apply_damage` (alive) or `apply_external_impulse` (dead) |

**Output Range**: magnitude `[K_min, K_max]` px/s. No hard clamp exists downstream (ADR-0001): a live target hit at K_max = 2400 is shoved ≈ J/20 ≈ **120 px** (measured, Movement F3); a corpse flies ≈ 0.87 × J/6 ≈ **350 px**. Both stay within arena bounds (weapons.md roster sanity check).

**Worked example** (authored bomb values, weapons.md: R=160, K_max=2400, K_min=600):
| d | Magnitude | Direction (T relative to C) | Vector |
|---|---|---|---|
| 0 px | 2400 (max) | degenerate; fallback random unit vector | random × 2400 |
| 80 px | 600 + 1800 × 0.5 = 1500 | (T-C).normalized() | direction × 1500 |
| 152 px | 600 + 1800 × 0.05 = 690 | (T-C).normalized() | direction × 690 |

### Formula F4 — Per-Weapon Knockback (Non-AOE, with HEAD Scalar)

For non-AOE weapons (melee, projectile, stat-disruptor), Combat applies a HEAD scalar to the weapon's `base_knockback`:

```
HEAD_KNOCKBACK_SCALAR = 1.5

knockback_magnitude = base_knockback × (HEAD_KNOCKBACK_SCALAR if hit_location == HEAD else 1.0)

hit_direction = (target.global_position - weapon.swinger_position).normalized()
              (or Vector2.RIGHT fallback if positions coincide; rare)

knockback_vector = hit_direction × knockback_magnitude
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Base knockback | `base_knockback` | float | [0, 2000] px/s | Per-weapon constant — Weapons GDD owns |
| Hit location | `hit_location` | enum | {HEAD, BODY} | From F1 |
| HEAD scalar | `HEAD_KNOCKBACK_SCALAR` | float | 1.5 (constant) | Range 1.0-2.0; locked at 1.5 in MVP. Body hit = 1.0× (no scalar). |
| Hit direction | `hit_direction` | Vector2 | unit vector | From swinger to target; `Vector2.RIGHT` fallback if degenerate |
| Output magnitude | `knockback_magnitude` | float | [0, base_knockback × 1.5] | Scalar |
| Output vector | `knockback_vector` | Vector2 | varies | Passed to `apply_damage(target, damage, hit_location, knockback_vector)` |

**Output Range**: magnitude `[0, base_knockback × 1.5]`. With `HEAD_KNOCKBACK_SCALAR = 1.5`, head hits produce 50% more knockback than body hits with the same weapon — visible differentiator beyond the 2.5× damage.

**Worked example** (mocio, `base_knockback = 600`, head hit, swinger at (100, 100), target at (400, 200)):
- `hit_location = HEAD` → magnitude = 600 × 1.5 = 900 px/s
- `hit_direction = ((400-100), (200-100)).normalized() = (300, 100).normalized() ≈ (0.949, 0.316)`
- `knockback_vector ≈ (854, 284) px/s`
- Passed to `H&D.apply_damage(target, 20, HEAD, Vector2(854, 284))`. H&D's `pending_knockback` accumulates this; Movement consumes it next physics frame and applies via `apply_central_impulse`.

**Boundary behavior**:
- `base_knockback = 0` (hypothetical knockback-free weapon — NOT the banana, which is 1600 px/s per weapons.md): magnitude = 0, vector = ZERO. Valid; H&D handles `Vector2.ZERO` knockback as "no impulse" (no special case needed).
- `hit_direction` degenerate (target exactly at swinger position): fallback `Vector2.RIGHT × magnitude`. Rare edge case; logged in debug builds.

### Formula F5 — Per-Swing Hit Deduplication (Algorithmic)

Hybrid mechanism — engine `area_entered` + explicit Dictionary safety net (Rule 4):

```
on swing_start():
    already_hit_this_swing.clear()
    hitbox.monitoring = true
    # Catch "already inside on enable" edge case — DEFERRED one-physics-frame poll (Rule 4.3):
    # await one physics frame, then poll get_overlapping_areas() and seed the buffer.
    # (Synchronous polling right after enable is a no-op — overlap lists update in the physics step.)
    _poll_pre_existing_overlaps()   # async; dedup via already_hit_this_swing either way

on area_entered(area):
    var stickman = _resolve_stickman_owner(area)
    if stickman == null: return
    var loc = HEAD if area.name == &"HeadHitbox" else BODY
    if buffer.has(stickman):
        if loc == HEAD: buffer[stickman] = HEAD  # tie-break upgrade
    else:
        buffer[stickman] = loc
    call_deferred(&"_resolve_buffer")

on _resolve_buffer():  # end of physics frame
    for stickman, loc in buffer:
        if not already_hit_this_swing.has(stickman):
            already_hit_this_swing[stickman] = loc
            Combat.dispatch_hit(self, stickman, loc, _compute_knockback(weapon, stickman, loc))
    buffer.clear()

on swing_end():
    hitbox.monitoring = false
    already_hit_this_swing.clear()
```

**Output**: each stickman is hit AT MOST ONCE per swing window, classified correctly per F1.

**Output Range**: `len(already_hit_this_swing) ∈ [0, num_stickmen_in_arena]`. For MVP, `[0, 4]`.

**Boundary behavior**:
- All 4 stickmen in swing arc: 4 dispatches in 1 frame (per Rule 4). Performance budget per AC-PF-02 covers this.
- Stickman enters → exits → re-enters within 0.3s window: engine fires `area_entered` twice, but `already_hit_this_swing.has(stickman)` returns true on second entry → no dispatch. Single hit guaranteed.
- Stickman already inside on `monitoring=true` enable: caught by the deferred one-physics-frame poll (Rule 4.3) — or by engine re-emission of `area_entered` on the next physics update, whichever mechanism implementation verification keeps. Dedup via `already_hit_this_swing` makes both safe together.

## Edge Cases

### E1 — Two weapons hit the same stickman in one frame

- **If stickman A is hit by mocio swing AND a slingshot projectile in the same physics frame**: each weapon has its own `already_hit_this_swing` Dictionary (Rule 4 — per-weapon, not per-target), so neither dedupes the other. Both `dispatch_hit` calls fire → two `apply_damage` calls → H&D accumulates knockbacks via vector add (H&D Rule 3) → Movement sees a single net impulse next frame. HP decreases twice. If the first call kills A (HP→0), the second call hits a corpse — H&D no-ops (`final_damage=0`); per Rule 7 + AC-EC-01, Combat suppresses all five reactions for the corpse hit. No double `died` signal. The kill is attributed to the first weapon's swinger (via H&D's `died(victim, killer, …)` payload).

### E2 — Bomb explodes inside or behind a wall (line-of-sight occlusion)

- **If a bomb detonates with a wall between it and a stickman**: `intersect_shape` queries shape overlap, NOT line-of-sight. If the stickman's `RigidBody2D` is geometrically within radius `R` of `C`, they are hit regardless of wall geometry. **MVP behavior: no LOS check** (Pillar 2 — weapons create drama; attribution consistent with Rule 5, the Locked table, and AC-EC-02). A bomb on the other side of a thin wall still affects nearby stickmen. Documented as deliberate design; flagged for V1 if playtests surface unfairness ("I died from a bomb I couldn't see"). The Movement Rule 9 collision setup handles this naturally — bombs don't query walls, they query the STICKMAN layer.

### E3 — Player throws bomb at own feet (self-damage / friendly fire)

- **If the throwing stickman's body is within radius R of the detonation**: friend-or-foe is fully enabled (Rule 6). The thrower receives `apply_damage(thrower, aoe_damage, BODY, knockback)` like any other AOE target. Knockback direction is `(thrower_pos - bomb_pos).normalized()`, which at d≈0 falls into E7's degenerate-distance handling. The thrower launches themselves. Legible chaos.

### E4 — Projectile hits a corpse

- **If a slingshot projectile's Area2D overlaps a dead stickman's HeadHitbox or BodyHitbox**: the projectile fires `area_entered` and dispatches to Combat. Combat calls `apply_damage(corpse, damage, hit_location, knockback)` → H&D no-ops (corpse has HP=0) → returns `final_damage=0`. Per Rule 7 + AC-EC-01, Combat suppresses all five reactions (no wobble spike, no shake, no SFX, no impact star). BUT the projectile still `queue_free`s itself on first hit (the projectile's destruction logic doesn't depend on damage success). **Net result**: the projectile despawns harmlessly on the corpse. No phantom hit feedback. Tactically meaningful: a corpse can absorb a wasted slingshot pellet.

- *Note on dead-body knockback for projectiles*: per Movement Rule 10 / Option C hybrid, dead bodies CAN react to physics impulses. For projectiles in MVP, we choose NOT to apply impulse on corpse-hit — the projectile despawns silently. (Bombs DO apply impulse to corpses per Rule 5 — different policy because bombs are AOE chaos amplifiers, projectiles are precision tools.) Documented divergence. If V1 wants corpses to twitch from stray pellets, Rule 7 can be amended.

### E5 — Melee swing during kill-shot freeze (`Engine.time_scale = 0.05`)

- **If a melee swing is in progress when RSM triggers kill-shot freeze**: tweens advance on `Engine.time_scale`-scaled delta by default, so the swing's tween (Rule 8) slows to 5% along with everything else — no pause-mode configuration involved (pause mode governs `get_tree().paused` only; see Rule 8 time-scale note). The 0.3s scaled swing window becomes 6s real time. The hitbox `monitoring=true` continues (it's a static property, not time-dependent). If a stickman drifts into the active hitbox during the slow-mo window, `area_entered` fires and the buffer-resolve mechanism dispatches normally. This is **cinematic and intentional** — the killing blow's arc still counts during the freeze.

- During the freeze, the wobble spike Tween on the struck stickman ALSO slows (same time-scale-scaled delta) — the spike-and-decay reads as elongated alongside the time-scaled physics, reinforcing the cinematic moment.

### E6 — Weapon hitbox follows swinging stickman who gets knocked back mid-swing

- **If the swinger is hit by another weapon while their own swing is active**: the swinger's `RigidBody2D` is launched, but the weapon (as a child of the swinger) travels with them. The swing's hitbox keeps moving in body-space. The hitbox can land hits on stickmen that the swinger was NOT in range of at swing_start but is sliding into during their involuntary motion. Intentional Pillar 1+2 emergent comedy ("I was knocked across the arena and accidentally hit two more stickmen on the way"). No special handling needed.

### E7 — Bomb / hit at degenerate distance (d → 0)

- **If a target is geometrically at the bomb center (d < 1.0 px)**: `(T-C).normalized()` returns `Vector2.ZERO` in Godot (no crash). `aoe_knockback_vector = ZERO × magnitude = ZERO` — target takes max damage but no knockback. **Resolution** (per F3): Combat detects `d < 1.0` and substitutes a deterministic random unit vector as fallback direction (seeded from the bomb's RNG, NOT a fresh `RandomNumberGenerator()` per call — that would be non-deterministic across replays). The target gets max damage AND a fallback random launch. Legible behavior (centered hit = max launch in some direction).

### E8 — All 4 stickmen in bomb radius simultaneously (4-stickman pile-up)

- **If a bomb's `intersect_shape` returns all 4 stickmen**: the loop in Rule 5 iterates all 4. Live stickmen get `apply_damage` (knockback via `pending_knockback`) + the reaction chain; dead stickmen get ONLY the direct `stickman.apply_external_impulse` (dead-only direct-impulse model, Rule 5 — never both paths on the same target). H&D's per-stickman `pending_knockback` accumulates each live target's knockback independently. Camera shake stacks (up to 4 calls within one frame; Camera GDD supports stacking). Audio: per-target hit SFX are suppressed for AOE (Rule 7) and AOE is always BODY so no headshot accents can fire — the detonation produces exactly **1 SFX** (`bomb_explode`), trivially under the 8-slot pool (Audio GDD). **If the bomb kills the last 2 alive stickmen simultaneously** (e.g., player + last bot both at low HP): both `died` signals fire in the same frame. RSM batches same-frame deaths via its deferred check (RSM Rule 9): if all remaining stickmen died together, the round is a **DRAW** — no win credited. Resolution owned by RSM, not Combat (OQ-COM-01 RESOLVED).

### E9 — Multiple AOE detonations same frame (rapid bombs)

- **If two bombs detonate in the same `_physics_process` frame**: each runs its own `intersect_shape` independently. LIVE stickmen in both blast zones receive two `apply_damage` calls (one per bomb) — H&D accumulates both knockbacks via vector add; DEAD stickmen receive two direct `apply_external_impulse` calls (one per bomb). No target ever receives both paths from the same bomb. Camera shake stacks (8 shake calls if 4 live stickmen × 2 bombs all overlap). Audio: 2 `bomb_explode` one-shots total (per-target SFX suppressed for AOE, Rule 7) — well under pool size 8; no saturation.

### E10 — Hit on stickman whose `died` fires same frame from prior hit (timing race)

- **If hit A reduces stickman X to HP=0 at end of frame N (`died` signal fires), and hit B targets stickman X also in frame N (processed after hit A)**: hit B's `apply_damage` checks `current_hp == 0` (already 0 from A) → silent no-op → `final_damage = 0`. Per Rule 7 + AC-EC-01, Combat suppresses all reactions for hit B. The kill remains attributed to hit A's killer (only one `died` signal fires, with hit A's payload). RSM consumes one death event correctly. No race condition exposed.

### E11 — Wobble spike Tween conflict (rapid sequential hits)

- **If a stickman is hit twice within 0.3s**: the second hit creates a new wobble Tween (per Rule 8). The implementation MUST NOT call `kill()` on the prior tween — concurrent tweens overlap, both keep running (per H&D Edge Case "Two simultaneous impact spikes"). The shader's `wobble_intensity` may briefly exceed the documented `[0.0, 4.0]` safe range during compounding (e.g., two spikes at 2.7 each could sum to >4.0 if naively added — but in practice each tween writes the parameter independently; the LATEST write wins, NOT a sum). Crayon Wobble Shader GDD Edge Case "Two simultaneous impact spikes on the same sprite" already documents this as desired/acceptable. No special handling needed.

### E12 — Swing during `get_tree().paused = true` (real pause, not freeze)

- **If the player presses Esc to pause during a swing**: `get_tree().paused = true` halts all `_physics_process` (default `PROCESS_MODE_INHERIT`). The swing's hitbox stops monitoring (no signals fire). The Tween halts. On unpause, everything resumes from where it stopped. Acceptable behavior — no special handling. The swing window timer (scaled-time Tween) resumes correctly.

### E13 — Weapon hitbox active when swinger dies mid-swing

- **If the swinger is killed by another stickman's hit during their own swing**: the swinger transitions to DEAD (Movement state). Their weapon node remains parented to them; the hitbox stays `monitoring=true` until the swing's Tween completes. New `area_entered` signals continue to fire and dispatch hits during the remaining swing window. **The dead swinger's weapon can still kill another stickman.** This is intentional Pillar 1 chaos — "I died but my mop landed the killing blow on you on its way down." Documented behavior; will read as comedy in playtests.

### E14 — `apply_damage` returns `final_damage > 0` but `was_lethal == false` and the target is at low HP

- **If the hit reduces HP from 5 to 0 (lethal)**: H&D returns `was_lethal=true`. Combat does NOT need special handling — the kill-shot freeze trigger is owned by RSM (which observes H&D's `died` signal, not Combat). Combat continues to fire the standard 5-reaction chain on this hit; the kill-shot freeze layers on top via Camera GDD's separate path. Multiple reactions and the freeze can coexist in the same frame.

### E15 — `intersect_shape` returns more than `max_results=8` (impossible in MVP, defensive)

- **If for some reason the bomb radius enumeration encounters more than 8 stickmen** (V1+ scope, not MVP): the cap silently drops the excess. Documented as a defensive cap, not an MVP concern. If V1 adds a 5+ player mode, raise the cap.

### E16 — Combat reaction dispatch on a stickman whose `Sprite2D` material is missing or shared (shader-related)

- **If `target.sprite.material` is null or is the shared base material (not the per-instance duplicate per Crayon Wobble Shader GDD Rule 3)**: `set_shader_parameter` fails silently or applies to the shared material — affecting ALL stickmen. This is a wiring bug (Stickman Spawning failed to call `WobbleSprite.apply_to(node)`). Combat detects this defensively in debug builds:

```gdscript
if target.sprite.material == null or target.sprite.material == _shared_base_material:
    push_error("Combat: stickman has no per-instance ShaderMaterial — wobble spike skipped. Spawning bug.")
    return  # skip wobble spike, continue with other reactions
```

Other reactions still fire. The flagged risk (gameplay-programmer Risk 2) is mitigated by: (a) defensive check, (b) Crayon Wobble Shader GDD's Edge Case "Material assignment forgotten" already specifying the helper-function contract.

## Dependencies

### Upstream (this system depends on)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Weapons** | Hard (data contract) | Per-weapon: `base_damage: int`, `base_knockback: float`, `hit_sfx: AudioStream`, `is_aoe: bool`, AOE `R/D_max/D_min/K_max/K_min`, hitbox geometry, swing duration, projectile speed | Weapons GDD ✅ authored (weapons.md) — contract satisfied. Authored values: mocio 20 HP / slingshot 25 HP / banana 3 HP; bomb R=160, D_max=100, D_min=20, K_max=2400, K_min=600. |
| **Input** | Soft (indirect via Weapons) | Combat does not read Input directly. Input → Weapons (`is_action_just_pressed(&"attack")` triggers `weapon.swing_start()`) → Combat dispatched on hit | One-hop indirection; Combat is downstream of Input via Weapons. |
| **Bot AI** | Soft (indirect via Weapons) | Bot AI's behavior tree fires `weapon.swing_start()` when its decision evaluates "attack" | Same indirection as Input. |

### Downstream (systems that depend on this one)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Health & Damage** | Hard | `apply_damage(target, base_damage, hit_location, knockback) -> DamageResult` per live hit. Combat reads `result.final_damage`, `result.was_headshot`, `result.was_lethal`. | Corpse hits: H&D returns `final_damage=0` → Combat suppresses reactions per AC-EC-01. |
| **Movement** | Hard (corpse-knockback path) | `stickman.apply_external_impulse(impulse)` — 1-arg method on the body — for AOE knockback on DEAD stickmen only (Option C hybrid per Movement Rule 10) | Live targets get knockback EXCLUSIVELY via the H&D `pending_knockback` chain (no direct impulse). Combat calls the direct-impulse API only for corpses. |
| **Crayon Wobble Shader** | Hard | Via the shader GDD's `set_intensity()` helper (clamps + warns; never raw `set_shader_parameter` — Rule 8) + Tween to 1.0 over 0.3s. Peak 2.7 (BODY) or 3.0 (HEAD); concurrent spikes: latest write wins (E11). | Per-instance material per shader GDD Rule 3. Defensive check in E16. |
| **Camera / View** | Hard | `CameraShake.shake(camera, 3.0, 0.15)` per live hit. Multi-source stacks. | Registry: `combat_hit_shake_magnitude=3.0`, `combat_hit_shake_duration=0.15` (camera-view.md owns these values). |
| **Audio** | Hard | `AudioBus.play_sfx_2d(weapon.hit_sfx, target.global_position)` per hit. Additionally `AudioBus.play_sfx_2d(headshot_accent_sfx, position)` on HEAD. | Per-weapon SFX is Weapons GDD data; the headshot accent is Audio catalog. |
| **VFX / Particles** | Hard (provisional contract) | `VFX.spawn_impact_star(position, was_headshot)` — 1.4× larger star on headshots per Art Bible 2.3 | VFX GDD not yet authored. Combat defines the call signature; VFX implements. |
| **Stickman Spawning** | Hard (composition) | Spawning instantiates each stickman with HeadHitbox + BodyHitbox children configured per Rule 2 (radius 15, capsule 50×70, layer WEAPON_HITBOX) | Hitbox geometry is Combat's contract; Spawning composes it onto the stickman scene. |
| **Round State Machine** | None directly | RSM observes H&D's `died` signal (NOT a Combat signal). Combat fires no signals. | If a Combat hit causes a kill, the kill-shot freeze is triggered by RSM via H&D's `died`, not by Combat. |

### Shared Resources

- **`Combat.dispatch_hit(weapon, target, hit_location, knockback) -> void`** — public method on the Combat node (or autoload). Fires the 5-reaction chain. Used by all weapon types.
- **`Combat.dispatch_hit_aoe(weapon, target, damage, knockback) -> void`** — variant for AOE; pre-classifies BODY, supplies the per-target damage from F2.
- **`HEAD_KNOCKBACK_SCALAR`** — constant, 1.5. Locked. Increases head-hit knockback by 50% over body-hit knockback for the same weapon. Documented in F4 + registry.
- **`COLLISION_LAYER_WEAPON_HITBOX`** — bit 5. Used by stickman HeadHitbox/BodyHitbox `Area2D` (layer) and weapon hitbox `Area2D` (mask). NOT used by bomb queries (which mask STICKMAN bit 2).

### Cross-system constants (registry candidates)

- `head_hitbox_radius` = 15 px
- `body_hitbox_width` = 50 px
- `body_hitbox_height` = 70 px
- `head_knockback_scalar` = 1.5
- `weapon_hitbox_collision_layer` = 5 (bit; layer name `WEAPON_HITBOX`)

### Bidirectional Consistency Note

When the following GDDs are authored, they must mention Combat in their dependencies:

- **Weapons** (✅ authored 2026-07-05, verified 2026-07-05): lists Combat as Hard — weapons call `Combat.dispatch_hit` / `Combat.dispatch_hit_aoe` and satisfy the data contract (per-weapon damage, knockback, SFX, hitbox geometry, AOE parameters — weapons.md registry). Bidirectional link confirmed.
- **VFX / Particles** (not yet authored): must list Combat as Hard upstream — Combat calls `VFX.spawn_impact_star(position, was_headshot)` per hit.
- **Round State Machine** (✅ authored 2026-07-05, verified 2026-07-05): observes H&D's `died` signal, NOT a Combat signal — clean separation confirmed. RSM Rule 9 (deferred same-frame death batching → DRAW) resolves Combat OQ-COM-01. Bidirectional link confirmed.
- **Stickman Spawning** (not yet authored): must list Combat as Hard composition — instantiate HeadHitbox + BodyHitbox per Rule 2 geometry on every stickman scene.
- **Bot AI** (not yet authored): must list Combat as indirect downstream — Bot AI triggers `weapon.swing_start()` (same code path as Input); it never calls a Combat API directly. Mirrors this GDD's Interactions table.

The Movement GDD's Rule 9 layer table needed an extension to add layer 5 (WEAPON_HITBOX) — **done**: movement.md's Bidirectional Consistency Note now confirms the layer-5 extension via Combat Rule 10 (verified 2026-07-05; see also OQ-COM-10, resolved).

The H&D GDD already lists Combat as Hard downstream. ✓
The Camera/View GDD already lists Combat as Hard downstream (hit shake). ✓
The Audio GDD already lists Combat as Hard downstream (hit SFX). ✓
The Crayon Wobble Shader GDD already lists Combat as Hard downstream (intensity spike). ✓
The Movement GDD already lists Combat as Hard upstream for the dead-body knockback path (Rule 10). ✓

## Tuning Knobs

Combat is mostly a wiring system — most "feel" knobs live in the systems Combat dispatches to (H&D for damage, Movement for knockback, Camera for shake, Audio for volume, Wobble Shader for intensity). Combat's own knobs are minimal.

### Combat-owned knobs

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| `HEAD_KNOCKBACK_SCALAR` | float | **1.5** | 1.0–2.0 | 1.0: head and body knockback identical — head distinguished only by damage (could feel indistinct in playtest) | >2.0: head-hit shove grows past the readable envelope (no hard clamp exists per ADR-0001 — live shove ≈ J/20, walls bound the arena) |
| `HEAD_HITBOX_RADIUS` | int (px) | **15** | 10–20 | <10: headshots nearly impossible at oblique angles | >20: headshots too easy (= sprite size); skill axis collapses |
| `BODY_HITBOX_WIDTH` | int (px) | **50** | 40–60 | <40: body hits feel "thin," players miss obvious connections | >60: hitbox extends past silhouette, "lucky" hits |
| `BODY_HITBOX_HEIGHT` | int (px) | **70** | 60–80 | <60: feet/lower-body hits not detected | >80: hits register too far from sprite edge |
| `BUFFER_RESOLVE_MODE` | enum | `END_OF_PHYSICS_FRAME` | locked | (locked) | (locked) |
| `WOBBLE_SPIKE_BODY_PEAK` | float (intensity) | **2.7** | 2.0–3.5 | <2.0: hit feels weightless | >3.5: visual mush, breaks Pillar 1 (per shader GDD safe range 0.0–4.0) |
| `WOBBLE_SPIKE_HEAD_PEAK` | float (intensity) | **3.0** | 2.5–4.0 | <2.5: head hits visually indistinct from body | >4.0: exceeds shader's safe range (per shader GDD edge case) |
| `WOBBLE_SPIKE_DURATION` | float (s, scaled) | **0.3** | 0.15–0.5 | <0.15: spike too brief to register | >0.5: residual wobble overlaps next hit |

### Locked (not knobs — change requires GDD revision)

| Locked value | Value | Reason it is locked |
|---|---|---|
| Hit detection model | weapon-side Area2D | Coupled to Stickman hitbox layer 5; world-side would invert the architecture. |
| AOE detection | synchronous `intersect_shape` (NOT brief Area2D) | Coupled to detonate-frame timing requirement (no 1-frame delay). |
| AOE collision mask | `STICKMAN` (2), NOT `WEAPON_HITBOX` (5) | Coupled to F1 + Rule 5; bombs target the body, not the hitbox. |
| Friend-or-foe | full friendly fire (yes) | Coupled to Pillars 1+2. Disabling would change the game's identity. |
| HEAD vs BODY tie-break | HEAD wins | Coupled to H&D Rule 4. Cross-GDD locked. |
| AOE classification | always BODY | Coupled to H&D Rule 6. Cross-GDD locked. |
| Falloff curve (F2/F3) | linear | Coupled to design legibility ("closer = more, proportionally"). Quadratic was rejected. |
| Reaction count per hit | 5 (damage + wobble + shake + audio + VFX) | Coupled to Pillar 1+2 design contract; reducing breaks the "every hit feels alive" rule. |
| Corpse-hit reaction suppression | yes (suppress all on `final_damage <= 0`) | Locks AC-EC-01 design decision. Pillar 1 — no phantom hits. |
| Bomb wall-occlusion | none (no LOS) | Locks AC-EC-02. Pillar 2 — chaos. V1 may revisit. |
| Number of collision layers | 5 (extends Movement's 4) | Adding more requires Movement GDD revision. |

### Knob Interactions

- **`HEAD_KNOCKBACK_SCALAR` × per-weapon `base_knockback`** (Weapons GDD data): the actual head-hit knockback is the product. There is no hard clamp (ADR-0001): a 1.5× head scalar on `base_knockback = 1500` gives J = 2250 px/s → live shove ≈ J/20 ≈ 112 px (lerp + damping bleed the excess). Edge case: a head-hit kills the target → the lerp is skipped on the dead body → the corpse launches ≈ 4× farther (measured, Movement F3). This is desired (Pillar 4 — kill is a physical event).
- **`HEAD_HITBOX_RADIUS` × `BODY_HITBOX_HEIGHT`**: the head hitbox sits ~20 px above body center; if body hitbox extends too high (>80 px), the body shape covers the head region, and tie-breaks become more frequent. Keep height ≤ 80 to maintain head-vs-body distinction.
- **`WOBBLE_SPIKE_BODY_PEAK` × shader's safe range** (per Crayon Wobble Shader GDD): peak above 4.0 → undefined behavior. Combat clamps via `minf(peak, 4.0)` defensively at the call site (Rule 8 code); the shader-side `set_intensity()` helper additionally clamps + warns in dev builds — double guard.
- **Knockback × target intent — chase-absorption (movement.md E16, measured)**: a target actively steering toward the hitter absorbs part of the shove — its steering lerp fights the impulse from frame 1. Measured in combat-vertical-slice (2026-07-05, J=700): **21–26 px displacement chasing vs ~35 px standing — a 30–40% reduction**. Knockback reads strongest against idle/aiming targets, weakest against committed chasers. Intentional (intention-vs-physics); when tuning `HEAD_KNOCKBACK_SCALAR` or per-weapon `base_knockback`, evaluate feel against BOTH standing and chasing targets.
- **AOE knockback magnitudes (Weapons-owned) × Movement's knockback envelope**: there is no hard clamp (ADR-0001) — AOE knockback above MOVE_SPEED decays geometrically on live targets (shove ≈ J/20, Movement F3); bomb-launched dead bodies keep the full impulse under damping only (≈ 4× farther, measured). Documented in E5.

### Tuning Workflow

1. **Sprint 1 implementation** lands defaults from this GDD.
2. **Sprint 1 Week 2** (after Movement playtest tuning is locked): playtest combat with the 4 MVP weapons. Observe whether head-vs-body distinction reads (proxy: ratio of body hits to head hits across 10 matches; target ≈ 80/20 to validate skill axis exists but isn't dominant).
3. **Week 3 hitbox calibration**: adjust `HEAD_HITBOX_RADIUS` and body dimensions based on player frustration ("I aimed at the head but missed" or "headshots feel cheap"). 15 px → 12 px = harder; 15 px → 18 px = easier.
4. **Week 4 polish**: adjust wobble peaks and timing if hit feedback feels under-/over-juiced.
5. **`HEAD_KNOCKBACK_SCALAR` is the most likely tuning lever** — easy to evaluate ("does a head hit feel different from a body hit?"). 1.5 is a starting point; 1.3–1.8 are all defensible.
6. **Knockback-feel evaluations must cover both target intents**: chase-absorption (movement.md E16, Knob Interactions above) means a chasing bot displaces 30–40% less than a standing one at the same J. Any playtest that only tests standing targets will over-estimate knockback strength against real match behavior.

The reaction chain (Rule 7) is NOT a tuning concern — its values come from the registry constants owned by H&D, Camera, Audio, Wobble Shader. Combat reads and dispatches; tuning happens in those GDDs.

## Visual/Audio Requirements

### Visual

Combat is the trigger for the most visible feedback in the game. The complete visual contract per hit:

| Visual element | Owner | Combat's role | Trigger condition |
|---|---|---|---|
| **Wobble shader spike** on struck stickman | Crayon Wobble Shader (per shader GDD) | TRIGGER via the shader's `set_intensity()` helper + Tween (Rule 8) | Every live hit; peak 2.7 (BODY) / 3.0 (HEAD); duration 0.3s scaled |
| **Camera shake** | Camera/View (per camera GDD) | TRIGGER via `CameraShake.shake(camera, 3.0, 0.15)` | Every live hit; multi-source stacks |
| **Impact star VFX** | VFX/Particles (not yet authored — provisional) | TRIGGER via `VFX.spawn_impact_star(position, was_headshot)` | Every live hit |
| **Headshot accent VFX** | VFX/Particles (provisional) | The `was_headshot` flag in the impact star call drives a 1.4× sized variant | HEAD hits only |
| **Head outline flash (Sunshine Yellow)** | Combat directly (provisional V1+ — not MVP) | A 4-frame `modulate` tween on the stickman's head sprite (per H&D V/A spec) | HEAD hits — DEFERRED to V1 if VFX impact star alone doesn't carry the headshot signal |
| **Bomb explosion visual** | VFX/Particles (provisional) | TRIGGER via `VFX.spawn_explosion(position, radius)` once per detonation | Bomb detonation, BEFORE the per-target reaction chain |
| **Weapon trail / swing arc** | Weapons (per weapons.md, authored) | NONE — Combat does not own weapon visuals | Weapons GDD owns. |

Combat does NOT own:
- Weapon models / sprites / swing animations (Weapons GDD)
- Death dissolve animation (Pre/Post-Round Screens, per H&D V/A)
- Kill-shot freeze visual (Camera + Round State Machine)
- HUD damage flash (HUD GDD when authored)

**Visual contract enforcement** (per Rule 7):

The 5-reaction chain must fire ATOMICALLY for every live hit. "Atomic" meaning: all reactions execute synchronously within the single `_dispatch` call — if `apply_damage` returns `final_damage > 0`, the other reactions (wobble, shake, audio, VFX) fire in Rule 7's order before `_dispatch` returns; no reaction is deferred to a later frame. Precision on timing: melee/projectile dispatch runs inside `_resolve_buffer`, which executes via the deferred queue at the end of the same engine iteration as the physics step that detected the hit (one deferred hop after the signal — not literally inside `_physics_process`); AOE dispatch is fully synchronous inside `detonate()`. No reaction may be conditionally skipped on a code path that reaches a live target — the single codified exception is the AOE per-target SFX suppression (Rule 7). AC-RD-01 enforces this.

**Per-hit reaction timing** (within one frame):

```
t=0.000  apply_damage → returns DamageResult
t=0.001  if final_damage <= 0 → return (suppress reactions)
t=0.002  wobble_intensity Tween starts (peak immediate, decay over 0.3s scaled)
t=0.003  CameraShake.shake() called (decay over 0.15s)
t=0.004  AudioBus.play_sfx_2d(weapon.hit_sfx, position)
t=0.005  if was_headshot: AudioBus.play_sfx_2d(headshot_accent_sfx, position)
t=0.006  VFX.spawn_impact_star(position, was_headshot)
```

All under 0.1 ms total dispatch time per AC-PF-01.

> **📌 Asset Spec Flag** — Visual reaction requirements (impact star variants, optional head flash) are referenced here. After the VFX/Particles GDD is authored (Weapons is already authored), run `/asset-spec system:combat-hit-detection` to produce per-asset specs (impact star sizes, headshot accent VFX, optional head flash modulate timing).

### Audio

The audio reaction layer is fully specified by the Audio GDD's catalog (Audio GDD Rule 7). Combat is the trigger.

| Event | SFX (catalog) | Trigger | Owner |
|---|---|---|---|
| **Weapon hit** | Per-weapon `hit_sfx` (mop slap, hammer thud, slingshot impact, bomb explode) | Combat fires `AudioBus.play_sfx_2d(weapon.hit_sfx, target.global_position)` | Weapons GDD owns the per-weapon AudioStream resource; Combat triggers playback |
| **Headshot accent** | Single shared "headshot accent" SFX (short percussive ping) | Combat fires after the weapon hit SFX, only on HEAD hits | Audio GDD catalog (per H&D V/A audio table) |
| **Bomb explosion (one-shot)** | The bomb's `hit_sfx` is the explosion sound; played ONCE per detonation, NOT per target | Combat fires `AudioBus.play_sfx_2d(bomb.hit_sfx, detonation_center)` once at detonate; per-target hit SFX are NOT additionally played for AOE | Avoids 4× explosion-SFX overlap on a 4-target bomb |
| **Bomb fuse** | Bomb's separate `fuse_sfx` (looped) | NOT Combat's responsibility — Weapons or the bomb projectile owns the fuse audio while in flight | Weapons GDD owns |

**Audio pool considerations** (per Audio GDD `audio_sfx_pool_size = 8`):

In peak chaos (4-stickman bomb pile-up + 1 melee swing landing in the same frame): 1 `bomb_explode` (per-target AOE SFX suppressed per Rule 7; AOE is always BODY → 0 headshot accents possible) + 1 melee hit SFX + 1 melee headshot accent (if HEAD) = **2–3 SFX in the worst frame**, well under pool size 8. Same math holds in E8 (single bomb: 1 SFX) and E9 (two bombs: 2 SFX).

**Hit SFX volume modulation** (per H&D V/A audio table, health-damage.md): the weapon-hit SFX volume scales with `final_damage / MAX_HP` (small hit quieter, big hit louder). **Owner: Combat** — Combat holds the `DamageResult` at dispatch time and passes the ratio (or resulting volume) to `AudioBus.play_sfx_2d`; the ratio→dB mapping curve is owned by the Audio GDD.

Audio dropout protection: Combat does NOT pre-check pool capacity — it just fires `play_sfx_2d`. Audio GDD handles dropouts silently. Acceptable degradation.

Combat does NOT own:
- Weapon swing whoosh (Weapons — owned per-weapon)
- Pickup "shing" (Stickman Spawning per Audio GDD)
- Music (Round State Machine)
- Victory sting (Round State Machine)
- Death sigh (Pre/Post-Round Screens)
- Body-thud-on-wall (Movement, per Movement V/A)

## UI Requirements

This system has **no UI requirements**.

Combat is in-world physics + dispatch infrastructure — it never touches a `Control` node, never owns a HUD element, never renders player-facing UI text or markers. The HUD reads HP from H&D, weapon from Weapons. Damage feedback (HP bar flash, color transitions) is owned by HUD GDD (when authored) reading from H&D, NOT from Combat.

**Negative UI requirement**: there is NO on-screen damage number floating up from a hit ("+20", "-50"). Per Pillar 1 + Art Bible 3.4 (UI is stable, not wobbly): in-world damage numbers would compete visually with the wobble shader, the impact star, and the camera shake. The hit feels through the reaction chain, not through floating text. Out of MVP and out of V1 by design — this is a Stickbrawl identity choice, not a deferred feature.

## Acceptance Criteria

> **Locked design decisions** (resolved during this GDD's authoring):
> - **AC-EC-01**: corpse-hit reactions are SUPPRESSED (when `DamageResult.final_damage <= 0`, no wobble/shake/audio/VFX). Pillar 1 — no phantom hits.
> - **AC-EC-02**: bomb wall-occlusion is NOT applied (no LOS checks). Pillar 2 — chaos.
> - **Swing window timing**: scaled-time Tween (slows during kill-shot freeze for cinematic effect).

> **Test harness tagging** (adopted from movement.md): physics-shaped criteria are tagged
> **[pure logic]** — direct method call on the script under test (e.g., invoking `_on_area_entered`
> with a mock Area2D, then `_resolve_buffer`), assert immediately, no physics stepping —
> **[sim]** — requires `scene_runner` with a real `PhysicsServer2D` and `simulate_frames(n)`
> (Area2D overlap signals, monitoring toggles, `intersect_shape`, tween decay); [sim]-tagged
> criteria belong to the integration bucket even when listed under a Logic group — or
> **[static analysis]** — verified by code review / grep, no runtime execution.
> **NEVER use `create_timer` for frame-counted assertions** — await physics frames via
> `simulate_frames(n)`.
> **≥3-frame settle guard** (combat-vertical-slice REPORT, 2026-07-05): `linear_velocity` reads
> STALE in the frame `apply_central_impulse` is called (the physics server updates at step end).
> Any velocity/displacement assertion after an impulse must `simulate_frames(3)` or more before
> reading. Applies in particular to AC-HD-03 and AC-CS-05.

### H1 — Hit Detection Correctness (Logic, BLOCKING)

Test location: `tests/unit/combat/` for [pure logic]; `tests/integration/combat/` for [sim]

- **AC-HD-01 — Melee swing fires apply_damage exactly once per victim per swing** [sim]: GIVEN a melee swing window opens, WHEN the hitbox overlaps a live stickman's HeadHitbox or BodyHitbox, THEN `apply_damage` is called exactly once for that victim during the swing window with correct `base_damage`, non-zero `knockback`, and `hit_location` per F1.
- **AC-HD-02 — Projectile impact fires apply_damage and frees node** [sim]: GIVEN a projectile in flight, WHEN its Area2D overlaps any stickman hitbox, THEN `apply_damage` is called exactly once AND the projectile node is `queue_free`d (`is_instance_valid(projectile) == false` next frame); no second `apply_damage` from the freed node.
- **AC-HD-03 — AOE bomb: damage+knockback on live, direct impulse on dead ONLY** [sim]: GIVEN a bomb detonates with N live and M dead stickmen in radius, WHEN AOE enumeration completes, THEN `apply_damage(target, damage, BODY, knockback)` is called exactly **N** times (live targets only, each with a non-zero knockback argument) AND `stickman.apply_external_impulse` is called exactly **M** times (dead targets only). No live target receives a direct impulse call; no dead target receives `apply_damage`. *(Test guidance: any displacement/velocity assertion after the impulse needs the ≥3-frame settle guard.)*
- **AC-HD-04 — Head-only overlap → HEAD** [pure logic]: GIVEN a weapon overlaps only HeadHitbox (mock Area2D named `HeadHitbox` fed to `_on_area_entered`), WHEN F1 resolves, THEN `hit_location == HEAD`.
- **AC-HD-05 — Body-only overlap → BODY** [pure logic]: GIVEN a weapon overlaps only BodyHitbox, WHEN F1 resolves, THEN `hit_location == BODY`.
- **AC-HD-06 — Simultaneous overlap → HEAD wins** [pure logic]: GIVEN a weapon overlaps BOTH HeadHitbox and BodyHitbox in the same frame for the same target (both signal handlers invoked directly, in both orders — parametric), WHEN F1's deferred buffer resolves, THEN `hit_location == HEAD` regardless of signal-emission order.
- **AC-HD-07 — AOE always BODY regardless of head overlap** [pure logic]: GIVEN an AOE hit dispatched via `dispatch_hit_aoe` for a stickman whose HeadHitbox is geometrically covered, WHEN F1 resolves the AOE hit, THEN `hit_location == BODY` AND `DamageResult.was_headshot == false`.

### H2 — Single-Hit-Per-Swing (Logic, BLOCKING)

- **AC-SH-01 — Sustained overlap = 1 damage call** [sim]: GIVEN a melee hitbox continuously overlaps a stickman for the full 0.3s window, WHEN the swing closes, THEN `apply_damage` was called exactly once for that stickman.
- **AC-SH-02 — Two victims, two calls** [pure logic]: GIVEN a swing arc overlaps stickmen A and B simultaneously (handlers invoked for both, one buffer resolve), WHEN the swing closes, THEN `apply_damage` was called exactly once for A and once for B.
- **AC-SH-03 — Same victim across two swings = 2 calls** [pure logic]: GIVEN stickman X is hit by swing 1 (closes), then swing 2 begins and overlaps X (full swing lifecycle driven by direct calls), WHEN swing 2 closes, THEN `apply_damage` was called exactly twice on X across both swings.
- **AC-SH-04 — "Already inside on enable" caught (deferred poll)** [sim]: GIVEN a stickman is already overlapping the weapon hitbox at the moment `monitoring=true` is set (e.g., hit during knockback into the swinger), WHEN one physics frame is simulated after swing_start (letting the deferred `get_overlapping_areas()` poll — or the engine's own `area_entered` re-emission, whichever mechanism implementation verification kept — run), THEN the stickman is registered in the buffer exactly once (dedup holds even if BOTH mechanisms fire) and `apply_damage` fires for them within the swing window.

### H3 — Reaction Dispatch (Integration, BLOCKING)

Test location: `tests/integration/combat/`

- **AC-RD-01 — All 5 reactions fire on every live hit**: GIVEN any live hit returns `final_damage > 0`, WHEN `dispatch_hit` completes, THEN ALL of: (1) `apply_damage` called, (2) wobble Tween started on target.material, (3) `CameraShake.shake(camera, 3.0, 0.15)` called, (4) weapon-specific hit SFX played, (5) impact-star VFX spawned. Verifiable via spy mocks on each downstream system.
- **AC-RD-02 — HEAD adds headshot accent**: GIVEN a hit with `hit_location == HEAD` and `was_headshot == true`, WHEN dispatch_hit completes, THEN the headshot accent SFX is also played. BODY hits do NOT trigger the accent.
- **AC-RD-03 — Bomb: per-target reactions minus SFX**: GIVEN a bomb detonates with live stickmen A and B in radius, WHEN AOE enumeration completes, THEN A and B each receive their own `apply_damage` + wobble spike + camera shake + impact star, AND per-target hit SFX are NOT played (Rule 7 AOE suppression), AND `bomb_explode` plays exactly ONCE at the detonation position (spy on `AudioBus.play_sfx_2d`: 1 call total). Camera shake stacking: 2 shake calls within one frame.
- **AC-RD-04 — Wobble spike: peak immediate, decay 0.3s**: GIVEN a hit dispatches, WHEN the wobble tween starts, THEN `material.get_shader_parameter(&"wobble_intensity")` reads ≈ peak (2.7 BODY / 3.0 HEAD) within 1 frame, AND reads ≈ 1.0 at t = 0.3s (scaled).
- **AC-RD-05 — Concurrent spikes do not cancel**: GIVEN a stickman is hit while a previous wobble Tween is decaying, WHEN the second hit dispatches, THEN `wobble_intensity` does NOT drop below its decayed value at the moment of second hit (no `kill()` on prior tween).

### H4 — Friend-or-Foe (Integration, BLOCKING)

- **AC-FF-01 — Self-damage from own bomb** [sim]: GIVEN player throws bomb that detonates within radius of player's (live) RigidBody2D, WHEN AOE enumerates, THEN player is in result set; `apply_damage(player, damage, BODY, knockback)` fires with non-zero knockback AND NO direct `apply_external_impulse` call targets the live player (dead-only direct-impulse model, Rule 5 / AC-HD-03). If the blast kills the player, the `died` signal fires from the `apply_damage` path.
- **AC-FF-02 — Bot-bot damage**: GIVEN a bot's bomb detonates near other bots, WHEN AOE enumerates, THEN every live bot in radius receives apply_damage. No team check.

### H5 — Edge Cases (Logic, BLOCKING)

- **AC-EC-01 — Corpse hit suppresses ALL reactions**: GIVEN a hit on a stickman with `current_hp == 0`, WHEN `apply_damage` returns `final_damage == 0`, THEN Combat does NOT trigger wobble spike, camera shake, hit SFX, or impact star. Zero phantom feedback. *(Locked design decision.)*
- **AC-EC-02 — Bomb through wall (no LOS)**: GIVEN a bomb detonates with a wall between it and a stickman whose body is geometrically within radius, WHEN `intersect_shape` runs with mask STICKMAN, THEN the stickman is in the result set; apply_damage fires regardless of wall geometry. *(Locked design decision.)*
- **AC-EC-03 — Swing during kill-shot freeze**: GIVEN `Engine.time_scale == 0.05`, WHEN a melee swing is in progress, THEN the 0.3s scaled swing window extends to 6s real time; hits during this window dispatch normally; the wobble Tween also slows proportionally.
- **AC-EC-04 — Multiple bombs same frame**: GIVEN 2 bombs detonate in the same frame, WHEN both AOE enumerations complete, THEN each bomb runs independently; targets in both radii receive 2 apply_damage calls + 2 impulses; camera shake stacks.
- **AC-EC-05 — Hit on stickman dying same frame**: GIVEN hit A reduces X to HP=0 (fires `died`) at frame N, WHEN hit B targets X also at frame N (after A), THEN B's apply_damage returns final_damage=0; B's reactions are suppressed; only one `died` fires (from A).
- **AC-EC-06 — Degenerate AOE distance (d=0)**: GIVEN a bomb detonates with target exactly at C (d < 1.0 px), WHEN F3 normalizes direction, THEN the fallback random unit vector is used; target gets max damage AND a non-zero knockback in some direction.
- **AC-EC-07 — Dead swinger's weapon still hits**: GIVEN the swinger is killed mid-swing (their own state → DEAD), WHEN the weapon's swing window has not yet closed, THEN the weapon's hitbox continues to fire `area_entered` and dispatch hits until swing_end (per Rule 11 + E13). The dead swinger CAN secure a posthumous kill.
- **AC-EC-08 — Missing per-instance ShaderMaterial**: GIVEN a hit on a stickman whose `sprite.material` is null or is the shared base (Spawning bug), WHEN dispatch_hit attempts wobble spike, THEN a debug-build error is logged AND the wobble spike is skipped; the OTHER 4 reactions still fire (graceful degradation).

### H6 — Performance (Logic + Integration)

- **AC-PF-01 — Single hit dispatch ≤ 0.1ms**: GIVEN a single live hit, WHEN profiled around `dispatch_hit` start to end (excluding async Tween/audio decode), THEN total elapsed ≤ 100 µs.
- **AC-PF-02 — AOE 4-target enumeration ≤ 0.3ms**: GIVEN 4 stickmen all in bomb radius, WHEN `intersect_shape` + 4 dispatches run, THEN total elapsed ≤ 300 µs.
- **AC-PF-03 — No allocations in hot path**: GIVEN sustained combat for 600 frames, WHEN profiled for heap allocations, THEN zero `Array.new()` / `Dictionary.new()` calls in dispatch_hit; the per-swing `already_hit_this_swing` and frame buffer are pre-allocated and `clear()`'d, not freed+reallocated.
- **AC-PF-04 — 60 fps with combat active in browser** (Integration, manual smoke): GIVEN a full 4-stickman match with all 4 weapon types active, WHEN observed for 60s in Chrome/Firefox on integrated GPU, THEN sustained ≥ 60 fps. Evidence: `production/qa/smoke-[date].md`.

### H7 — Cross-System Integration (Integration, BLOCKING)

- **AC-CS-01 — DamageResult fields read correctly**: GIVEN `apply_damage` returns DamageResult, WHEN Combat inspects, THEN `was_headshot` drives the headshot accent SFX gate; `was_lethal` is read but NOT consumed in MVP (RSM observes `died` directly); `final_damage > 0` is the gate for all reactions.
- **AC-CS-02 — Camera shake stacks**: GIVEN 2 hits within one frame, WHEN both call `CameraShake.shake`, THEN Camera GDD's stacking behavior applies (Camera Rule 2); Combat does NOT dedupe.
- **AC-CS-03 — Wobble Tween does not kill prior**: GIVEN concurrent wobble Tweens on same material, WHEN code review inspects, THEN no `kill()` call on prior tween in `_trigger_wobble_spike`.
- **AC-CS-04 — Bomb mask is STICKMAN, not WEAPON_HITBOX**: GIVEN a bomb's `intersect_shape` query, WHEN code review inspects the `collision_mask`, THEN it equals bit 2 (`STICKMAN`), NOT bit 5 (`WEAPON_HITBOX`). Defends gameplay-programmer Risk 4.
- **AC-CS-05 — H&D pending_knockback consumed by Movement, not Combat**: GIVEN a live hit that calls apply_damage with non-zero knockback, WHEN the next physics frame processes, THEN Movement (not Combat) reads `pending_knockback` via `consume_knockback`. Combat NEVER calls `consume_knockback` directly.

### H8 — Visual Quality (Advisory, ADVISORY GATE)

Evidence: screenshot/video + lead sign-off in `production/qa/evidence/`.

- **AC-VQ-01 — Wobble spike perceptually immediate**: GIVEN any live hit, WHEN observed in slow-motion playback, THEN wobble spike is visible within 1-2 frames of the hit; decay reads as "thud settling," not "slow fade." Sign-off in `production/qa/evidence/wobble-spike-[date].png`.
- **AC-VQ-02 — Bomb chaos reads as readable**: GIVEN a bomb detonates in 4-stickman cluster, WHEN observed live, THEN multiple wobble spikes + stacked shake + 4 impact stars + audio remain DISTINCT per-stickman (per-instance wobble phases keep them visually separate). Lead sign-off.
- **AC-VQ-03 — Headshot reads as distinct from body**: GIVEN identical weapons hitting head vs body, WHEN observed side-by-side in playtest, THEN the head hit is perceptibly bigger (3.0 vs 2.7 wobble peak + 1.4× impact star + headshot accent SFX + 1.5× knockback). Lead sign-off.
- **AC-VQ-04 — "Cause-and-effect cascade" composite (per playtest)**: across a 5-match playtest, target 3 proxies — at least 1 "domino" sequence per match (one hit causes ≥2 stickmen to ragdoll into each other), zero "phantom hit" reports (player feels they were hit but HP didn't change), zero "I don't know what hit me" reports. Document in `production/qa/playtest-[date].md`.

### Story Classification

| AC Group | Story Type | Gate Level | Test location |
|---|---|---|---|
| H1 (Hit Detection) | Logic | BLOCKING | `tests/unit/combat/hit_detection_test.gd` |
| H2 (Single-Hit-Per-Swing) | Logic | BLOCKING | `tests/unit/combat/single_hit_test.gd` |
| H3 (Reaction Dispatch) | Integration | BLOCKING | `tests/integration/combat/reactions_test.gd` |
| H4 (Friend-or-Foe) | Integration | BLOCKING | `tests/integration/combat/friendly_fire_test.gd` |
| H5 (Edge Cases) | Logic | BLOCKING | `tests/unit/combat/edge_cases_test.gd` |
| H6 (Performance) | Mixed (P01-P03 BLOCKING, P04 manual) | per-criterion | `tests/integration/combat/performance_test.gd` + smoke |
| H7 (Cross-System Integration) | Integration | BLOCKING | `tests/integration/combat/` |
| H8 (Visual Quality) | Visual/Feel | ADVISORY | `production/qa/evidence/` |

### QA Notes

- **VFX provisional contract**: H3 / H8 ACs reference `VFX.spawn_impact_star`. The VFX GDD is not yet authored. When VFX is designed, this signature must be honored (or revised; if revised, update Combat ACs and Rule 7 dispatch order).
- **Weapons contract (authored)**: per-weapon `base_damage`, `base_knockback`, `hit_sfx` are read from a Weapon node — authored values in `weapons.md` + registry. Combat unit tests still use mock Weapon objects with fixed values; integration tests use the authored implementations.
- **Headshot accent SFX path**: Audio GDD catalog mentions a "headshot accent" SFX but does not assign a specific file. When Audio assets land, update the path constant in Combat (or expose as a registry constant).
- **Performance criterion AC-PF-04** requires browser run. Headless tests cover correctness; the 60 fps target needs the actual Web export on integrated GPU hardware. Evidence in smoke report.
- **Locked design decisions** (AC-EC-01 corpse suppression, AC-EC-02 no LOS): if these are revisited in playtest, update the criteria accordingly. The current locks come from this GDD's authoring autonomy and will be revisited only on user direction.

## Open Questions

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-COM-01 | ~~Simultaneous last-2 deaths from one bomb: who wins?~~ **RESOLVED 2026-05-10 by RSM GDD (confirmed 2026-07-05)**: RSM batches same-frame deaths via its deferred win check — if all remaining stickmen die together, the round is a **DRAW**, no win credited (RSM Rule 9; see E8). The earlier "first-processed `died` wins" fallback was rejected and must NOT be implemented. | game-designer + RSM | Done — see `round-state-machine.md` Rule 9. | Resolved |
| OQ-COM-02 | Are `HEAD_HITBOX_RADIUS = 15 px` and `BODY_HITBOX_WIDTH/HEIGHT = 50/70 px` actually right? They're systems-designer-derived on paper. Only playtest confirms — too small = "I aimed at the head and missed"; too big = "headshots feel cheap." | game-designer + playtest | Sprint 1 Week 3 hitbox calibration. Adjust after observing 100+ player hits in a playtest session. Track ratio of HEAD vs BODY hits per match (target ≈ 20% head). | Sprint 1 Week 3 |
| OQ-COM-03 | Is `HEAD_KNOCKBACK_SCALAR = 1.5` perceptible enough to differentiate head hits from body hits AS A KNOCKBACK feel, beyond just the damage difference? | game-designer + playtest | A/B test 1.0 (no scalar) vs 1.5 vs 2.0 in MVP playtests. If 1.0 feels indistinct, raise. If 2.0 feels punishing, lower. | Sprint 1 Week 3 |
| OQ-COM-04 | Does the "no LOS for bomb" rule (E2 / AC-EC-02) feel unfair in practice? Players may complain about "dying from a bomb behind a wall." | game-designer + playtest | First playtest with bombs (Sprint 1 Week 4). If 3+ players in a single session report unfairness, escalate to LOS-check via `intersect_ray` from bomb center to each enumerated stickman, dropping non-line-of-sight targets. V1 escalation if MVP cannot afford the extra raycasts. | Sprint 1 Week 4 |
| OQ-COM-05 | Should the bomb's per-target knockback direction be randomized slightly (jitter) for visual chaos, or stay strictly radial? | game-designer + playtest | Default: strict radial per F3. Add jitter only if playtests show pile-ups feel "too clean." | Sprint 1 Week 4 |
| OQ-COM-06 | How does the buffer-resolution mechanism (Rule 3, F1) behave under Godot's `call_deferred` ordering at high physics tick rate? Could two `_resolve_buffer` calls interleave? | gameplay-programmer | Implementation review during Sprint 1. The current spec uses `call_deferred(&"_resolve_buffer")` per signal — if signals fire 4× in one frame, `_resolve_buffer` is called 4× via deferred queue. Each call iterates and clears the buffer, so subsequent calls see an empty buffer. Idempotent. Verify in unit tests. | Sprint 1 Week 1 |
| OQ-COM-07 | Should the optional "head outline flash" (mentioned in H&D V/A spec, deferred to V1 in Combat V/A section) be MVP polish? Costs ~2 hours of code. | game-designer + art-director | Defer to V1 if MVP playtest shows the wobble + impact star + audio accent already carry the headshot signal. If headshots feel weak, escalate to MVP polish. | Sprint 1 Week 4 |
| OQ-COM-08 | The provisional `VFX.spawn_impact_star(position, was_headshot)` signature: is this the right level of abstraction, or should it be more granular (e.g., `spawn_vfx(impact_star_variant)` with variant data)? | technical-artist + VFX GDD author | Resolve during VFX GDD authoring. Combat will adapt to whatever signature VFX exposes. | VFX GDD authoring |
| OQ-COM-09 | ~~Banana with base_damage=0: does the reaction chain fire?~~ **RESOLVED 2026-05-10 by Weapons GDD (confirmed 2026-07-05)**: option (a) — banana direct hit has `base_damage = 3` (minimal but non-zero → `final_damage > 0` → reactions fire normally). No Rule 7 amendment needed. The banana *slip* event is a separate non-damage path that bypasses Combat entirely (Weapons Rule 7 mode 2). | game-designer + Weapons | Done — see `weapons.md` Rule 7 + registry `weapon_banana_base_damage = 3`. | Resolved |
| OQ-COM-10 | The `WEAPON_HITBOX` collision layer (5) was introduced by this GDD as an extension to Movement's locked layer table (Movement Rule 9). Should Movement GDD be revised to add layer 5 to its "Locked" Tuning Knobs entry, or is the cross-reference in this GDD's Rule 10 sufficient? | systems-designer | Cross-GDD coordination concern. Recommend adding a one-line note to Movement Rule 9 referring readers to Combat Rule 10. Address during arena-architecture phase. | Architecture phase |
