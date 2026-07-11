# Weapons

> **Status**: Approved (2026-07-05 — lean re-check passed; see review log)
> **Author**: Francesco Guidieri + game-designer (orchestrator) + systems-designer + creative-director + art-director + qa-lead
> **Last Updated**: 2026-07-05
> **Implements Pillar**: Le Armi Sono il Dramma (Pillar 2) — primary; Caos Leggibile (Pillar 1) — supporting
> **System Layer**: Feature
> **Priority Tier**: MVP

## Overview

The **Weapons** system owns the 4 MVP weapons of Stickbrawl Arena as **mechanical + experiential characters** — the system that delivers Pillar 2 (Le Armi Sono il Dramma). Weapons are the data + behavior layer that Combat consumes: each weapon exposes `base_damage: int`, `base_knockback: float`, `hit_sfx: AudioStream`, `is_aoe: bool`, plus pattern-specific properties (swing geometry, projectile speed, AOE radius and falloff, fuse delay, etc.). The 4 weapons cover four distinct MECHANICAL PATTERNS — melee swing arc (Mocio), single-shot precision projectile (Slingshot), AOE timed-fuse explosive (Bomb), thrown stat-disruptor with floor-trap second-act (Banana) — and four distinct EXPERIENTIAL PERSONALITIES: the everyman (Mocio), the precision artist (Slingshot), the instigator (Bomb), the indignity (Banana). Weapons spawn at chalk-ring locations (per Arena GDD) at round start with rarity-weighted distribution (Common Mocio / Rare Slingshot+Banana / Epic Bomb), are picked up automatically on contact, dropped on owner death (becoming new chalk rings), and consumed on use according to per-weapon rules (Mocio unlimited; Slingshot 3 shots then consumed; Bomb 1 detonation; Banana 1 throw, peel persists 3.5s as single-trigger floor hazard). Combat dispatches reactions; Weapons supply the data and trigger the dispatch.

## Player Fantasy

### Player Engagement: Direct

Weapons are the most directly-felt system in moment-to-moment play, second only to Movement and Combat. The player chooses which chalk ring to commit to, learns the feel of each weapon, and dies more from weapon mismatch than from skill gap. Weapons ARE the round.

### Anchor Fantasy

> **"The mop thwacks. The slingshot judges. The bomb shrugs. The banana laughs at you."**

Each of the 4 weapons is a **personality transplant**, not a stat sheet. The mop is eager: you swing the moment you can. The slingshot is patient: it asks you to stop and aim. The bomb is reckless: throw it and step back, hope. The banana is petty: it doesn't kill you, it humiliates you and lets physics finish the story. Picking up a new weapon doesn't just change your inputs — it changes **who you are in this fight** for the next 15 seconds.

A player who picks up the slingshot stops chasing and starts waiting. A player who finds the bomb is suddenly a problem for everyone in a 4-meter radius (including themselves). A player who grabs the banana isn't trying to win — they're trying to make sure the bot loses funny. The weapons retrain the player's hands every pickup; the round is a series of mid-stride personality transplants.

### Pillar Anchor

- **Pillar 2 (Le Armi Sono il Dramma) — primary**: this is THE pillar this system delivers. The 4 weapons must be visibly, audibly, and mechanically distinct enough that a player who has played one match can name each one by feel. The "variety beats balance" principle: the weapons are NOT balanced for symmetry; they are tuned to feel different, and the trade-offs (range vs DPS, ammo vs damage, kill power vs counter-play) are part of the drama.
- **Pillar 1 (Caos Leggibile) — supporting**: every weapon's hit reads cleanly. Each weapon has a dedicated SFX (mop slap, slingshot impact, bomb explode, banana doink), a visible hitbox / projectile / blast radius, and the wobble + impact star reaction tuned to its scale. Even in chaos, the player knows what just hit them.
- **Pillar 3 (Round Veloci, Decisioni Grosse) — supporting**: weapon rarity (Common Mocio always available; Epic Bomb worth fighting for) and chalk-ring placement create meaningful per-round decisions. The "every 10 seconds a decision" cadence is reinforced by weapon-swap moments.

### Tone Voice — secondary anchors used in design

- *"You don't pick a weapon. You meet one."* (Candidate 1) — defends the rule that each weapon's first-pickup reveal must surprise. A weapon that telegraphs its identity before grab has failed Pillar 2.
- *"Some weapons kill you. The banana decides you didn't deserve to be standing in the first place."* (Candidate 3) — defends the banana as a non-lethal weapon AND the rarity/distribution decision (banana is Rare, not Common — picking it up is a commitment to a play style).

### Design Test

> **"After one match using a weapon, can the player describe it in a single sentence that does NOT mention damage numbers?"**

If the answer is "the mop is the chaotic one that spins people," "the slingshot is the one that makes you aim," "the bomb is the one that clears rooms," "the banana is the one that made the bot fall in a hole" — the weapons are doing their job. If the player describes a weapon by its damage value, the design has failed Pillar 2 and tuning needs to escalate the experiential identity.

## Detailed Design

### Core Rules

**Rule 1 — The Four Weapons (locked roster for MVP)**

| Weapon | Pattern (Combat Rule 9) | Identity | Rarity |
|---|---|---|---|
| Mocio (mop) | Melee swing arc | Everyman starter — quick close-range thwack with rotational character | Common |
| Slingshot | Single-shot projectile | Precision artist — hold-to-aim with movement penalty, depleting ammo | Rare |
| Bomb | AOE explosion | Instigator — telegraphed thrown grenade with one-shot center potential | Epic |
| Banana | Stat-disruptor | Indignity — heavy knockback + minimal damage + floor-trap second act | Rare |

V1+ weapon expansion may introduce Legendary tier (currently unreserved). MVP = these 4 only.

**Rule 2 — Pickup, Drop, Consume Lifecycle**

**Pickup (auto-on-contact)**:
- A stickman walks into a chalk-ring `Area2D` (per Arena GDD Rule 3 + Rule 5).
- If `stickman.held_weapon == null`: weapon is attached, `held_weapon` is set, the chalk ring's visual disappears.
- If `stickman.held_weapon != null` (already armed): **drop current + grab new (Option A)**. The currently-held weapon drops at the stickman's current world position (becomes a new active chalk ring). The new weapon is attached. A **0.5s pickup immunity** prevents the stickman from immediately and accidentally re-picking-up a third weapon if standing on overlapping rings.

**Drop on owner death**:
- When `held_weapon != null` and the owner's `died` signal fires, the weapon is dropped at the death position.
- The drop position becomes an immediately-active chalk ring (open for re-pickup by any other stickman) for the rest of the round.
- For the Bomb: hot-potato semantics — if the owner dies holding an UNTHROWN bomb, the bomb LANDS immediately at the drop position (instantaneous landing — no flight phase) and its fuse begins counting from that moment. The fuse rule is landing-only, everywhere (see Rule 6 + W-F5).
- For the Banana: hot-potato semantics — if the owner dies holding an UNTHROWN banana, the banana drops as a floor peel (skipping the throw arc).

**Consume rules per weapon**:
- **Mocio**: never consumed. Persists until owner dies, owner manually drops, or round ends.
- **Slingshot**: consumed after `AMMO_MAX = 3` shots fire. After the 3rd shot, `held_weapon` is cleared and no chalk ring spawns (the slingshot has been exhausted).
- **Bomb**: consumed on detonation. After AOE fires, the bomb node is `queue_free`d; `held_weapon` is null.
- **Banana**: consumed on throw. After the throw, the banana projectile (or its slip-on-floor remnant) operates independently; the holder's `held_weapon` is null.

**Rule 3 — Weapon as `held_weapon` reference (composition, not parenting tree)**

The `held_weapon` field on each stickman is a typed reference (`Weapon` or null). The actual weapon node is a **child of the weapon-spawn manager** (or the arena scene), NOT directly parented to the stickman's RigidBody2D. The weapon's visible sprite is positioned each `_process` to follow the stickman's "hand" anchor (the end of the stickman's swing arm). On drop, the visible sprite stays at the drop position; on pickup, the new owner's hand becomes the follow target.

Why composition vs direct parenting: parenting the weapon to the stickman would couple the weapon's lifecycle to the stickman's tree position, which complicates round-end cleanup and projectile spawning (the projectile cannot be a child of the stickman, since stickman destruction would orphan it). Composition keeps weapon ownership a logical relationship rather than a scene-tree relationship. The visible sprite-follow is cosmetic.

**Rule 4 — Mocio (Mop) — Melee Pattern**

- **Pickup**: standard
- **Trigger**: `Input.is_action_just_pressed(&"attack")` while `held_weapon is Mocio`. Single press = single swing.
- **Swing geometry**: Area2D fan-shape, **radius 90 px, arc 80°**, asymmetric (wider on the swing-forward side). **Fan anchor**: the fan's origin is the holder's capsule edge / hand point (NOT the capsule center) — so the effective center-to-center reach is ≈ **150 px** (90 px reach + 30 px swinger capsule radius + 30 px target capsule radius, as measured in the `combat-vertical-slice` prototype, `MOCIO_REACH_CENTER = 150.0`). Both numbers are normative: 90 px is the fan radius from the hand anchor; 150 px is the capsule-center-to-capsule-center engagement distance tests and Bot AI should use. Active for **0.28s scaled time** during frames 6-16 of the swing animation (anticipation + active + recovery). Total swing cycle: **0.45s** (no further cooldown beyond cycle completion).
- **Committed aim (normative)**: the swing direction is **locked at trigger** — the fan is oriented toward the cursor at the frame `attack` is pressed and does NOT track the mouse during the 0.28s active window. (A/B-validated; see the validation blockquote below.)
- **Hit behavior**: standard Combat dispatch — the linear knockback stays **exclusively in the H&D channel** (`apply_damage` → `consume_knockback`, per Movement E12; no direct impulse on a live target). The Mocio's rotational character (the target is bowled and spun, not launched in a straight line) is delivered as a **separate torque impulse** applied by Combat on hit: `target.apply_torque_impulse(sign × MOCIO_SPIN_TORQUE)` (Godot 4.6 API), where `MOCIO_SPIN_TORQUE = 6000` (prototype-validated value — `combat-vertical-slice/main.gd`, capsule 60×90, mass 1, inertia ≈ 975) and `sign` follows the swing's tangential direction (the prototype used a random sign; production derives it from the swing sweep direction). Torque-driven spin is sanctioned by Movement Rule 4 ("off-center impulses or a separate `apply_torque_impulse`"); using the torque form keeps the linear channel clean — no off-center `apply_impulse` is used, so the E12 convention (damaging knockback ALWAYS via `apply_damage`) is never violated.
- **Counter-play**: 90 px range is short. Sidestep perpendicular during the 0.28s active window. A retreating opponent (sprint at MOVE_SPEED = 400 px/s) clears 112 px in the swing window — almost exactly the swing's reach.
- **Moment of glory**: blind-swing into a 2-bot cluster catches both at the arc edges. Both spin out in opposite directions — one cartwheels into the pit, the other bounces off a wall. The mop user planned neither outcome; the physics authored the comedy.
- **Rarity**: Common (Chalk White halo `#E8E3D8`, 35% opacity, 1.5px ring per Art Bible 4.3).

> **✅ Validated 2026-07-05** (`prototypes/combat-vertical-slice`, PROCEED): the committed
> swing (direction locked at trigger) was A/B-tested against a mouse-tracking variant (arc
> follows the mouse during the 0.28s window). **Committed wins with evidence**: it enables
> deliberate 2-hit headshot kills (the aim reward), while tracking dilutes precision into
> body hits and is perceptually invisible at this window duration. Mouse-tracking: tested
> and rejected. Pacing playtest-approved ("il ritmo è buono"; ttk ≈ 2.1s via 1 body + 2 head).
> Tuning note from the same run: **chasing targets absorb knockback faster** than standing
> ones (their steering fights the shove — measured 21–26 px vs ~35 px at J=700); knockback
> reads strongest against idle/aiming targets. Corpse launch measured at ~0.87× of J/6.

**Rule 5 — Slingshot — Projectile Pattern**

- **Pickup**: standard
- **Trigger**: hold `attack` to enter aim state. **During aim, holder's MOVE_SPEED is reduced to 50% (200 px/s)** as a movement penalty — the stickman is bracing. The band visibly draws back (Art Bible 4 — band Tween from sag to deep V over the aim window). Release `attack` = fire.
- **Aim-to-fire window**: minimum 0.0s (instant fire on tap-and-release) up to 1.5s held (after which the shot auto-fires to prevent indefinite holding). Recommended quick-release between 0.15-0.4s.
- **Projectile**: spawned at the slingshot's tip (Y-fork apex) with velocity `aim_direction × projectile_speed` where `projectile_speed = 550 px/s`. Travels in a straight line (no gravity). Despawns on first stickman hit (via `area_entered`) OR after `projectile_max_distance = 900 px` traveled OR on WORLD-layer wall contact. The projectile's `Area2D` masks `WEAPON_HITBOX (5)` for hit detection (per Combat Rule 10).
- **Reload / refire**: after each shot, **0.8s reload delay** before the next shot can fire. Movement penalty is lifted during reload (the player isn't bracing anymore). DPS is intentionally below Mocio (31.25 vs 44.4 HP/s) — slingshot pays for range with cadence.
- **Ammo**: `AMMO_MAX = 3`. After the 3rd shot, the weapon is consumed (per Rule 2 consume rules).
- **Hit behavior**: standard Combat dispatch. The pellet uses HEAD/BODY classification per its overlap with the stickman's hitboxes. **Head + 2.5× damage + 1.5× knockback = 63 HP damage and 1350 px/s knockback** — a clean headshot is dramatic but not one-shot lethal (target left at 37 HP, Wounded).
- **Counter-play**: the aim state (0.0-1.5s hold, recommended quick-release 0.15-0.4s) with its 50% movement penalty is the slingshot user's vulnerability. Mocio users inside 90 px during the aim window will land a swing before the slingshot can fire.
- **Moment of glory**: the across-the-arena headshot. Player at low HP, last bot moving unpredictably across the page. Brace, the band stretches, fire, the pellet tracks across, finds the head. Pillar 2 in one shot.
- **Rarity**: Rare (Sky Blue halo `#6BAED6`, 40% opacity, 2px ring).

**Rule 6 — Bomb — AOE Pattern**

- **Pickup**: standard. Once held, the bomb is INERT — the fuse does NOT count down while held. The fuse begins ticking only when the bomb **LANDS** (throw → landing per the throw mechanics below; hot-potato drop → instantaneous landing at the drop position, per Rule 2).
- **Trigger**: single press of `attack` = throw. No hold-to-aim. Throw target = mouse cursor position, **clamped to `bomb_max_throw_distance = 480 px`** from the thrower (a cursor beyond 480 px clamps the target point to 480 px along the same direction). The trajectory is briefly previewed (1-2 frames of ghost-dot before throw — minimal aim assist).
- **Throw mechanics**: bomb projectile is a `RigidBody2D` with `gravity_scale = 0` and a `PhysicsMaterial` with `bounce = 0` (no bounce). The bomb body flies **LINEARLY** at constant `throw_speed = 480 px/s` toward the clamped target point. The visible **arc is PURELY VISUAL**: a sprite vertical offset + scale fake on the bomb's `Sprite2D` (offset rises and falls over the flight; the physics body itself moves in a straight line — no physics gravity involved). **Landing condition**: the body reaches the target point OR contacts a WORLD-layer wall — whichever first. On landing: velocity is zeroed, the bomb settles at that position, and the fuse starts. **Max flight time = 480 px / 480 px/s = 1.0 s by construction.** **The bomb does NOT detonate on stickman contact** — only on fuse expiry.
- **Fuse delay**: `fuse_delay = 1.2 s` scaled time, beginning when the bomb LANDS (landing-only rule — never at throw or hand-release). Fuse uses scaled time, so during kill-shot freeze (`Engine.time_scale = 0.05`) the fuse slows proportionally — acceptable cinematic behavior.
- **Detonation behavior**: synchronous `intersect_shape` query at bomb position with `aoe_radius = 160 px`, mask `STICKMAN (2)` (per Combat Rule 5 + Rule 10). For each enumerated stickman:
  - Compute `aoe_damage` via Combat F2 (linear falloff): `D_max = 100 / D_min = 20`
  - Compute `aoe_knockback_vector` via Combat F3 (linear falloff + radial direction): `K_max = 2400 px/s / K_min = 600 px/s`
  - If alive: `Combat.dispatch_hit_aoe(self, stickman, damage, knockback)` ONLY — fires the reaction chain; the knockback rides `apply_damage` → `consume_knockback` (Movement E12 convention: damaging knockback ALWAYS via the H&D channel; NO direct impulse on a live target)
  - If dead: `stickman.apply_external_impulse(knockback)` ONLY — single-argument method on the stickman body, corpse-only direct-impulse path (Option C hybrid per Movement Rule 10; matches Combat Rule 5's dispatch exactly)
- **One-shot at center is intentional**: `D_max = 100 == MAX_HP`. A direct-center bomb hit kills a full-HP stickman in one detonation. Counter-balanced by the 1.2s telegraphed fuse: opponents have ~1.2s at MOVE_SPEED = 400 px/s ≈ **440 px of effective clearance** (lerp convergence from rest costs ~0.1s-equivalent — Movement F1) to escape the 160 px radius.
- **Friend-or-foe**: full friendly fire (per Combat Rule 6). Throwing a bomb at your own feet kills you as readily as it kills bots. This is the "moment of glory" inverted — and the moment-of-shame that makes the bomb dramatic.
- **Counter-play**: read the throw direction, exit the blast radius before fuse expires. A standing target dies; a moving target rarely does.
- **Moment of glory**: thrown into the space between two converging bots. They walk into the blast at fuse expiry. Both launched. Player picks up Mocio from a nearby ring and finishes both in 2 swings each. The bomb did not kill — the bomb won.
- **Rarity**: Epic (Deep Purple halo `#7B5EA7`, 40% opacity, 3px ring).

**Rule 7 — Banana — Stat-Disruptor Pattern (dual-mode)**

- **Pickup**: standard
- **Trigger**: single press of `attack` = throw. No hold-to-aim. Throw direction = mouse cursor.
- **Throw mechanics**: banana projectile is an `Area2D` (no physics body — banana is a gag, not a heavy object). Velocity `throw_direction × throw_speed` where `throw_speed = 400 px/s` (= MOVE_SPEED, slow enough to feel funny). Travels linearly; a mild arc is faked visually on the sprite (slighter than the bomb's — see Visual/Audio Requirements). Despawns on first stickman hit OR after `projectile_max_distance = 640 px` (half arena width) OR on WORLD wall contact.
- **Direct hit (mode 1)**: standard Combat dispatch. Pattern = stat-disruptor (Combat Rule 9). `base_damage = 3 HP` (minimal), `base_knockback = 1600 px/s` (heavy — second-highest in the roster after Bomb K_max). On contact, the banana's Area2D fires `area_entered`, dispatches the hit, then **the banana projectile node is freed and an independent `BananaFloor` node is spawned at the contact position** (canonical lifecycle — the projectile does not "transition"; two distinct nodes, see mode 2 + Shared Resources).
- **Floor peel (mode 2)**: after the throw lands (either via direct hit, missed-throw timeout, or hot-potato drop), an independent **`BananaFloor` Area2D** is spawned at the landing position — a **persistent floor hazard** with `peel_radius = 30 px`, lifetime `peel_lifetime = 3.5 s` scaled time. **Arming delay**: the BananaFloor spawns **DISARMED** and arms after `peel_arm_delay = 0.3 s` (scaled time); overlaps during the disarmed window are ignored. This guarantees the direct-hit victim — shoved ~80 px by the 1600 px/s knockback (live envelope ≈ J/20) against the peel's 30 px radius — is clear of the fresh peel before it can trigger (see E22). Once armed, any stickman who enters the peel's Area2D triggers the **slip event**:
  - Slip damage: `0` HP (slip is not a hit — H&D is not called)
  - Slip knockback: `1200 px/s` magnitude in **random direction** (uniformly random over 360°)
  - Single-trigger: after the first stickman slips, the BananaFloor immediately despawns. One peel = one slip.
  - Slip does NOT trigger Combat's full reaction chain (no wobble spike, no camera shake, no damage). It IS a knockback event applied directly via `Movement.apply_external_impulse`. Slapstick, not drama.
- **Hot-potato drop on death**: if the holder dies before throwing, the banana drops as a peel at the death position (skipping the projectile phase). `peel_lifetime` begins immediately.
- **Counter-play (direct hit)**: dodge the throw — slow-moving projectile at `throw_speed = 400 px/s` is readable.
- **Counter-play (floor peel)**: see the peel on the floor (Tier 1 weapon outline 4px, Sunshine Yellow fill — visible against arena floor) and route around. Skilled players use peels for area denial.
- **Moment of glory**: throw the banana ahead of a fleeing bot's path. The bot, following its pathfinding, runs into the peel. Slip triggers a random knockback that sends the bot into a pit hazard. The banana didn't hit the bot. The bot tripped on it.
- **Rarity**: Rare (Sky Blue halo `#6BAED6`, 40% opacity, 2px ring — same tier as Slingshot but distinct mechanic).

**Rule 8 — Rarity Distribution at Chalk Rings (per Arena GDD F1/F2)**

The Arena spawns 4 active chalk rings per round (per Arena GDD Rule 4 — `arena_active_per_round = 4` from a pool of 6). Each active ring rolls a weapon type via the per-round seeded RNG with weighted distribution:

| Rarity | Weapon(s) | Weight | Halo |
|---|---|---|---|
| Common | Mocio | 50% | Chalk White, 1.5px |
| Rare | Slingshot OR Banana (50/50 split within Rare) | 35% (= ~17.5% each) | Sky Blue, 2px |
| Epic | Bomb | 15% | Deep Purple, 3px |
| Legendary | (V1+ — unused MVP) | 0% | Burnt Gold, 4px dashed |

**Expected per-round distribution** (4 active rings): ~2 Mocio, 1 Rare (Slingshot or Banana), expected bomb count 0.6 (= 0.15 × 4); **P(≥1 bomb per round) = 1 − 0.85⁴ ≈ 48%** — some rounds have 0 bombs, some have 2. The variance is intentional — "is there a bomb on the page this round?" is itself a Pillar 3 decision moment.

Constraint: at least **1 Mocio is guaranteed per round** to ensure the Common-baseline weapon is always available. If the seeded roll yields 0 Mocios across the 4 rings, the lowest-weighted result is replaced with a Mocio (override). This avoids the degenerate "no basic weapon available" round.

**Rule 9 — Drop-on-Death Chalk Ring Spawn**

When a stickman dies holding a weapon (per Rule 2 drop-on-death), the weapon is placed on the floor as a chalk ring. This is in ADDITION to the round-start chalk rings — the arena can have more than 4 active rings mid-round if 2+ stickmen have died. Mid-round dropped weapons:
- Use the same halo as their original ring (Mocio Common, Slingshot/Banana Rare, Bomb Epic)
- Persist until picked up OR until round ends
- Are pickupable by any stickman (no faction / killer-restriction logic)

This is a deliberate emergent-loot mechanic — and for the Bomb it compounds with hot-potato semantics (Rule 2 + Rule 6): when the carrier dies, the bomb lands instantly at the death position and **its fuse IS ticking** the moment it hits the floor. Example: a bot carrying the only Bomb dies on the far side of the arena. Two stickmen converge on the now-live dropped bomb. One picks it up before the fuse expires; the other gets caught in the blast. The scenario is unauthored — it emerges from drop-on-death + hot-potato.

### States and Transitions

Each weapon node has 2 states: **HELD** and **DROPPED**. (No `IDLE` state — when on a chalk ring, the weapon is conceptually DROPPED + has a halo.)

| State | Description | Entry trigger | Exit trigger |
|---|---|---|---|
| `HELD` | `holder != null`; weapon follows the holder's hand anchor; weapon is active for use (swing/fire/throw) | Pickup overlap on chalk ring | Owner death, manual drop (V1+), pickup of another weapon (Option A swap), round end |
| `DROPPED` | `holder == null`; weapon lies on arena floor as chalk ring; halo visible | Round start spawn, drop event from HELD | Pickup by any stickman, round end |

Weapon-specific sub-states (transient, not part of the state machine):

- **Mocio swing**: `IDLE` (Area2D `monitoring=false`) ↔ `ACTIVE_SWING` (Area2D `monitoring=true` for 0.28s) — see Rule 4
- **Slingshot aim**: `IDLE` ↔ `AIMING` (50% movement penalty active) ↔ `RELOADING` (0.8s post-fire delay) — see Rule 5
- **Bomb fuse**: `INERT` (held, fuse not counting) ↔ `THROWN` (in flight) ↔ `LANDED` (fuse counting, scaled time) ↔ `DETONATED` (single-frame AOE, then `queue_free`)
- **Banana phase**: `IDLE` (held) ↔ `THROWN` (in flight, projectile mode; the projectile node is freed at landing and an independent `BananaFloor` node is spawned) ↔ `FLOOR_PEEL` (BananaFloor on arena floor; DISARMED for the first 0.3s, then armed, 3.5s total lifetime) ↔ `TRIGGERED` (single-frame slip then `queue_free`)

Round-end transition: all weapons (HELD or DROPPED, regardless of sub-state) receive a `_on_round_ended()` callback from RSM and `queue_free` immediately. No weapon state persists between rounds.

### Interactions with Other Systems

| Other System | Direction | Interface | Notes |
|---|---|---|---|
| **Combat / Hit Detection** (downstream, hard) | Push | Each weapon calls `Combat.dispatch_hit(weapon, target, hit_location, knockback)` (non-AOE) or `Combat.dispatch_hit_aoe(weapon, target, damage, knockback)` (AOE) on hit | Weapons supply per-weapon data; Combat dispatches the 5-reaction chain. |
| **Health & Damage** (downstream, indirect via Combat) | None directly | Damage flows through `Combat → H&D.apply_damage`. Weapons NEVER call `apply_damage` directly. | Strict separation. |
| **Movement** (downstream, hard for AOE corpses + banana slip) | Push | `stickman.apply_external_impulse(impulse)` — 1-arg method on the stickman body — for: (a) bomb knockback on dead stickmen (Option C hybrid), (b) banana slip (no damage path, pure impulse) | Banana slip bypasses Combat entirely — pure physics event. |
| **Arena / Map Loader** (upstream, hard) | Pull | Reads `get_weapon_spawn_points()` to determine the 4 active chalk-ring positions per round. Reads round seed (per Arena F4) to drive rarity distribution roll. | Arena owns the spawn locations + adjacency constraint; Weapons own the rarity-weighted assignment. |
| **Round State Machine** (upstream + downstream, hard) | Both | RSM signals `round_started` (Weapons spawn the 4 weapons via Rule 8) and `round_ended` (all weapons cleanup via `_on_round_ended()`). RSM also reads `match_id` from Save/Load to seed the rarity roll. | Lifecycle owner. |
| **Input** (upstream, soft via Weapons polling) | Pull | Each held weapon polls `Input.is_action_just_pressed(&"attack")` (player) OR receives a trigger call from Bot AI (bots) | Player and bot use the same code path (per Movement Rule 8 uniformity contract). |
| **Bot AI** (upstream, soft) | Push | Bot AI calls `weapon.swing_start()` / `weapon.fire()` / `weapon.throw()` based on its decision tree | Same interface as player Input; Bot AI just supplies the trigger. |
| **Stickman Spawning** (peer, hard composition) | Compose | At round start, stickmen spawn with `held_weapon = null`. Weapons are NOT pre-attached. | Spawning + Weapons cooperate via Arena's chalk rings. **Stickman Spawning GDD not yet authored — provisional contract.** |
| **Crayon Wobble Shader** (downstream, hard) | Compose | Each weapon sprite gets `WobbleSprite.apply_to(node)` per shader GDD on instantiation. The chalk-ring halos (Polygon2D) also use the shader. | Standard wobble integration. Weapons don't manipulate shader uniforms (Combat does on hit). |
| **Audio** (downstream, hard) | Push | Each weapon's `hit_sfx` is played by Combat via `AudioBus.play_sfx_2d`. Per-weapon: `mop_slap` (Mocio), `slingshot_impact` (Slingshot), `bomb_explode` (Bomb), `weap_banana_hit` (Banana — NEW catalog entry needed). Bombs play `bomb_fuse` (looped, with rising-pitch in final fuse stage per Audio OQ-4 resolution). Slingshots play `slingshot_release` on fire. Mocio plays `weapon_swing_whoosh` on swing-start. | Audio GDD catalog needs `weap_banana_hit` added. |
| **VFX / Particles** (downstream, hard provisional) | Push | Combat triggers `VFX.spawn_impact_star(position, was_headshot)` per hit. Banana uses a comedic-variant impact (per art-director). Bomb detonation triggers `VFX.spawn_explosion(position, radius)` — ring-of-stars + central flash per Art Bible 2.3. | VFX GDD not yet authored — provisional contract. |
| **HUD** (downstream, soft) | Pull | HUD reads `held_weapon.weapon_type` (or similar accessor) to display the weapon-held icon (per Art Bible 3.4 stable-overlay UI). HUD also reads `Slingshot.ammo_remaining` if the held weapon is a Slingshot. | HUD GDD not yet authored — provisional contract. |

## Formulas

### Formula W-F1 — Per-Weapon Numerical Lock Table

This is not a derived formula but the **authoritative locked numbers per weapon**, which feed Combat F1-F4 and H&D F1.

| Weapon | base_damage | base_knockback | Pattern-specific |
|---|---|---|---|
| **Mocio** | **20 HP** | **700 px/s** | swing_duration=0.28s, swing_cycle=0.45s, arc=80° fan, reach=90 px (hand-anchored; ≈150 px center-to-center), MOCIO_SPIN_TORQUE=6000 (torque impulse on hit) |
| **Slingshot** | **25 HP** | **900 px/s** | projectile_speed=550 px/s, projectile_max_distance=900 px, AMMO_MAX=3, reload=0.8s, aim_movement_penalty=50% |
| **Bomb** | (AOE — see Combat F2/F3) | (AOE) | D_max=100, D_min=20, K_max=2400, K_min=600, R=160, fuse_delay=1.2s, throw_speed=480, bomb_max_throw_distance=480 |
| **Banana** | **3 HP** (direct) / 0 (slip) | **1600 px/s** (direct) / **1200** (slip random dir) | throw_speed=400, max_distance=640, peel_radius=30, peel_lifetime=3.5s, peel_arm_delay=0.3s |

All values are **PROVISIONAL** until Sprint 1 Week 3-4 playtest validation. Defaults are derived to satisfy:
- 5-body-hits-to-kill target for direct-damage weapons (20 × 5 = 100 = MAX_HP) ✓ Mocio; 25 × 4 = 100 ✓ Slingshot
- One-shot-at-center for Bomb (D_max = 100 = MAX_HP) ✓
- Non-lethal-for-≥10-hits for Banana (3 HP × 10 = 30 < 100; even with 2.5× headshot, 8 HP × 12 = 96 < 100, so 13 headshots needed) ✓
- Knockback ceiling check (measured envelopes, Movement F3 — valid at current Movement defaults): **live** shove ≈ J/20; **corpse** travel ≈ 0.87 × J/6. Roster maximum J = 2400 (Bomb K_max; also Banana thrown HEAD = 1600 × 1.5): live ≈ 120 px, corpse ≈ 350 px (~27% arena width) — never crosses the 1280 px arena. All within bounds. Floor check: the common weapons' live shoves fall BELOW the 60 px legibility floor — accepted by design; see W-F3.

### Formula W-F2 — Effective Per-Hit Damage (composes with Combat F4 + H&D F1)

The flow:

```
weapon.base_damage → Combat.dispatch_hit(...) → H&D.apply_damage(target, base_damage, hit_location, ...)
H&D applies: final_damage = round(base_damage × (HEADSHOT_MULTIPLIER if HEAD else 1.0))
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Base damage | `base_damage` | int | 1-100 | Per-weapon constant from W-F1 |
| Hit location | `hit_location` | enum | {HEAD, BODY} | Combat F1 result (AOE always BODY per Combat Rule 5) |
| Headshot multiplier | `HEADSHOT_MULTIPLIER` | float | 2.5 (locked, H&D) | Global |
| Final damage | `final_damage` | int | 1-250 | Applied to HP |

**Output ranges per weapon** (computed via H&D F1):

| Weapon | BODY damage | HEAD damage (rounded) |
|---|---|---|
| Mocio | 20 | 50 |
| Slingshot | 25 | 63 (round(62.5)) |
| Bomb (center) | 100 | N/A (always BODY) |
| Bomb (edge) | 20 | N/A |
| Banana | 3 | 8 (round(7.5)) |

**Note on rounding**: GDScript's `round()` rounds half away from zero (62.5 → 63). Tests must assert against 63, not 62.

**Hits to kill from full HP** (where applicable):
- Mocio: 5 body / 2 head
- Slingshot: 4 body / 2 head (63 + 63 = 126 ≥ 100)
- Bomb center: 1 hit (one-shot kill, intentional)
- Bomb edge: 5 hits (matches Mocio body parity)
- Banana: 34 body / 13 head — non-lethal weapon by design

### Formula W-F3 — Per-Weapon Knockback Composition (with Combat F4 HEAD scalar)

```
knockback_magnitude = base_knockback × (HEAD_KNOCKBACK_SCALAR if hit_location == HEAD else 1.0)
hit_direction = (target.global_position - swinger.global_position).normalized()
knockback_vector = hit_direction × knockback_magnitude
```

**Per-weapon HEAD knockback and travel** (with `HEAD_KNOCKBACK_SCALAR = 1.5` from Combat). Travel columns use the **measured envelopes** (Movement F3, `combat-vertical-slice` 2026-07-05, valid at current Movement defaults): **live** shove ≈ J/20; **corpse** ≈ 0.87 × J/6. Format: BODY / HEAD.

| Weapon | BODY knockback (px/s) | HEAD knockback (px/s) | Live shove ≈ J/20 (px) | Corpse ≈ 0.87×J/6 (px) |
|---|---|---|---|---|
| Mocio | 700 | 1050 | **~35** / ~53 | ~102 / ~152 |
| Slingshot | 900 | 1350 | **~45** / ~68 | ~131 / ~196 |
| Bomb K_max | 2400 (no HEAD scalar — always BODY) | — | 120 | ~350 |
| Bomb K_min (edge) | 600 | — | **~30** | ~87 |
| Banana direct | 1600 | 2400 | 80 / 120 | ~232 / ~350 |
| Banana slip | 1200 (random direction) | — | 60 | ~174 |

All within arena bounds (max travel ~350 px on a 1280-px-wide arena).

**Legibility decision (explicit, per 2026-07-05 review)**: Mocio body (~35 px), Slingshot body (~45 px), and Bomb-edge (~30 px) live shoves sit **below the 60 px one-body-width legibility floor** (Movement AC-M-VQ02/VQ04) — **BY DESIGN, accepted**. Knockback drama in this roster is NOT carried by the live body-shove; it is carried by (a) **corpse launches** at ~4× the live distance (Movement Rule 6 — death reads as spectacle), (b) the **1.5× headshot knockback scalar**, (c) the **angular spin** channel (Mocio torque impulse, Movement Rule 4), and (d) the **wobble spike** visual reaction. The `combat-vertical-slice` prototype playtest (PROCEED, 2026-07-05) validated the feel at exactly these values with no weak-knockback complaint. Final judgment is deferred to the **full-round playtest (Movement GATEs G7/G8)** — if live shoves read weak there, the signal is "raise K values", not "lower the floor" (per AC-M-VQ02). Tuning note: **chasing targets absorb 30-40% of the shove** (measured 21-26 px vs ~35 px at J=700 — Movement E16), so knockback reads strongest against idle/aiming targets; factor this into any K retune.

### Formula W-F4 — Slingshot Projectile Travel

```
pos(t) = spawn_pos + direction.normalized() × projectile_speed × t
dist(t) = projectile_speed × t
despawn_distance = dist(t) >= projectile_max_distance     # 900 px
despawn_hit = projectile.area_entered fired               # first stickman hit
despawn_wall = projectile.body_entered fired with WORLD layer
```

**Variables**:

| Symbol | Type | Range | Description |
|---|---|---|---|
| `spawn_pos` | Vector2 | arena bounds | World position at fire (slingshot Y-fork tip) |
| `direction` | Vector2 (unit) | unit vector | Aim direction at moment of fire |
| `projectile_speed` | float | 550 px/s (locked) | — |
| `t` | float | 0+ s scaled | Elapsed time since spawn |
| `pos(t)` | Vector2 | arena bounds | Projectile position at t |
| `dist(t)` | float | 0-900 px | Cumulative distance |
| `projectile_max_distance` | float | 900 px (locked) | Despawn-by-range threshold |

**Output**: `pos(t)` constrained by despawn conditions. Max flight time = 900/550 ≈ 1.636 s.

**Worked example**: spawn_pos=(100, 360), direction=(1, 0), at t=0.5s: pos=(375, 360), dist=275 px. At t=1.636s: dist=900 px → despawn.

**Boundary**: `direction = Vector2.ZERO` → projectile sits at spawn_pos forever (no motion). Defensive: validate direction.length() > 0 at fire; if zero, fallback to last-known stickman facing direction.

### Formula W-F5 — Bomb Fuse Timing (composes with Combat AOE pattern)

```
fuse_landed_at = scaled_time when the bomb LANDS:
                 - thrown bomb: reaches the clamped target point (Rule 6 — cursor clamped
                   to bomb_max_throw_distance = 480 px) OR contacts a WORLD-layer wall,
                   whichever first (velocity zeroed at that moment)
                 - hot-potato drop: instantaneously at the drop position (Rule 2)
fuse_elapsed_since_landing(t) = max(0, t - fuse_landed_at)
is_detonating(t) = fuse_elapsed_since_landing(t) >= fuse_delay     # 1.2 s scaled
```

The fuse rule is **landing-only** — there is no hand-release timestamp (a previously drafted `fuse_started_at` variable was unused and has been removed). Max flight time before landing = 480 px / 480 px/s = **1.0 s by construction**, so the worst-case time from throw to detonation is 1.0 + 1.2 = 2.2 s scaled.

**Variables**:

| Symbol | Type | Range | Description |
|---|---|---|---|
| `fuse_landed_at` | float | 0+ s | Scaled-time stamp at landing (target point reached OR wall contact OR instant hot-potato drop) |
| `fuse_elapsed_since_landing` | float | 0+ s | Time since landing |
| `fuse_delay` | float | 1.2 s (locked) | — |
| `bomb_max_throw_distance` | float | 480 px (locked) | Cursor-clamp radius; bounds flight time to 1.0 s |
| `is_detonating` | bool | {false, true} | Triggers AOE one-shot |

**Output**: `is_detonating` transitions false → true exactly once. After detonation, the bomb node `queue_free`s.

**Kill-shot freeze interaction**: `fuse_elapsed_since_landing` uses scaled time. During kill-shot freeze (`Engine.time_scale = 0.05`), fuse slows proportionally. A 1.2s scaled fuse becomes 24s real time during the 0.4s real-time freeze — extreme stretch, but the freeze ends after 0.4s real (~ 0.02s scaled), so the actual fuse-stretch is negligible (1.2s scaled completes 1.18s after freeze ends in real time). Acceptable behavior; documented.

**Boundary**: wall contact ALWAYS registers as landing — `fuse_landed_at` is set on the first WORLD-layer contact, even at a very oblique angle (`PhysicsMaterial.bounce = 0`, so there is no rebound). If the clamped target point lies inside/behind a wall, the wall contact fires first and the bomb lands there.

### Formula W-F6 — Banana Slip-on-Floor Persistence

```
peel_armed(t)  = t >= peel_spawned_at + peel_arm_delay                    # 0.3 s scaled — DISARMED before this
peel_active(t) = (banana_state == FLOOR_PEEL) AND peel_armed(t) AND (t < peel_spawned_at + peel_lifetime) AND (NOT peel_triggered)
slip_knockback_dir = random unit vector seeded by frame_index XOR hash(peel_position)   # global hash() — Vector2 has no .hash() method
slip_knockback_vector = slip_knockback_dir × slip_knockback_magnitude     # 1200 px/s
```

On `peel_active` AND any stickman's `RigidBody2D` enters the peel's `Area2D` (entries during the 0.3s disarmed window are ignored — see E22):
1. `peel_triggered = true` (prevents double-fire)
2. Roll `slip_knockback_dir` (deterministic via frame seed for replay-fairness)
3. Call `stickman.apply_external_impulse(slip_knockback_vector)` — single-argument method on the stickman body; bypasses H&D entirely
4. Call `AudioBus.play_sfx_2d(slip_sfx, peel_position)` — comedic SFX, not the standard hit reaction
5. `queue_free` the BananaFloor node

**Variables**:

| Symbol | Type | Range | Description |
|---|---|---|---|
| `peel_spawned_at` | float | 0+ s scaled | When the BananaFloor was spawned |
| `peel_arm_delay` | float | 0.3 s (scaled) | Disarmed window after spawn — overlaps ignored until armed |
| `peel_lifetime` | float | 3.5 s (locked) | Duration before auto-despawn (includes the 0.3s disarmed window) |
| `peel_triggered` | bool | {false, true} | Single-trigger flag |
| `peel_position` | Vector2 | arena bounds | Banana's resting world position |
| `slip_knockback_magnitude` | float | 1200 px/s (locked) | Random-direction slip impulse |
| `slip_knockback_dir` | Vector2 (unit) | unit vector | Random outward direction (seeded for determinism) |

**Output**: 0 or 1 slip events per peel. Auto-despawns after 3.5s if untriggered.

**Boundary**:
- 2 stickmen step on the peel in the same frame: `peel_triggered` flag check ensures only the first signal handler fires; the second sees `peel_triggered=true` and is discarded. The "winner" is determined by Godot's signal-emission order (engine internal, not deterministic across frames in pathological cases). Acceptable.
- Peel lifetime expires while a stickman is currently inside the Area2D: the peel despawns silently. The stickman does NOT slip on expiration — slip requires an `area_entered` event (entry), not continuous overlap. This is intentional: a stickman who has been STANDING on the peel for 3 seconds (e.g., the thrower) doesn't slip when the peel expires.

### Formula W-F7 — Rarity-Weighted Assignment per Round

For each of 4 active chalk rings (per Arena Rule 4), Weapons rolls a weapon type:

```
rng = RandomNumberGenerator()
rng.seed = arena_rng_seed(round_n, match_id)   # per Arena F4
roll = rng.randf()                              # [0, 1)
weapon_type =
    MOCIO       if roll < 0.50
    SLINGSHOT   if roll < 0.50 + 0.175
    BANANA      if roll < 0.50 + 0.35
    BOMB        otherwise
```

**Variables**:

| Symbol | Type | Range | Description |
|---|---|---|---|
| `roll` | float | [0, 1) | RNG sample per ring |
| Weights | constants | locked | 50% Mocio / 17.5% Slingshot / 17.5% Banana / 15% Bomb |

**Override**: if the 4-roll outcome contains 0 Mocios, replace the lowest-weighted result (Bomb if any, else Slingshot, else Banana) with a Mocio. Guarantees ≥1 Mocio per round.

**Output**: 4-element array of weapon types, applied to the 4 active rings in order. Determinism: same `arena_rng_seed` produces same distribution — replays are stable.

**Worked example** (round_n=0, match_id=42):
- arena_rng_seed = 42×31 + 0 + 12345 = 13647
- rng.seed=13647 → 4 rolls (illustrative): 0.31, 0.78, 0.55, 0.91
- Mapped: MOCIO (0.31 < 0.50), BANANA (0.675 ≤ 0.78 < 0.85), SLINGSHOT (0.50 ≤ 0.55 < 0.675), BOMB (0.91 ≥ 0.85) → 1 Mocio, 1 Banana, 1 Slingshot, 1 Bomb
- Override check: 1 Mocio ≥ 1 → no override needed
- Final: [MOCIO, BANANA, SLINGSHOT, BOMB] for rings 0-3

## Edge Cases

### E1 — Mocio swing arc clips into wall

The swing Area2D is anchored to the swinger and rotates with the swing animation. If the swinger is near a wall, the arc geometrically extends through the wall. Walls are on `WORLD (1)` layer; the swing Area2D masks `WEAPON_HITBOX (5)`. The mask mismatch means the arc IGNORES wall geometry — it doesn't fire spurious wall-collision signals. Stickmen on the other side of the wall are not in the swing's range (they're behind solid geometry, so their hitboxes don't actually overlap the swing — the wall keeps them out spatially even if the mask would allow it logically). No special handling needed.

### E2 — Slingshot projectile / banana projectile fires into a wall

Both projectiles' `Area2D` masks include `WORLD (1)` for despawn detection (separate from the `WEAPON_HITBOX (5)` mask used for hits). On wall contact:
- Slingshot pellet: `queue_free` immediately. No hit registered.
- Banana projectile: enters FLOOR_PEEL mode at the contact point — the projectile node is freed and an independent `BananaFloor` is spawned there (per Rule 7 mode 2 / AC-WN-02 lifecycle). The peel then sits at the wall-adjacent position. Since stickmen cannot stand inside walls, the peel may be unreachable — it sits inert until `peel_lifetime = 3.5s` expires. Acceptable: thrown bananas wasted on walls deny themselves.

### E3 — Bomb thrown into a wall (no bounce)

Per Rule 6: the bomb's `PhysicsMaterial.bounce = 0`. On wall contact, velocity is zeroed (wall contact IS a landing condition — Rule 6 / W-F5). The bomb body settles at the contact point. Fuse begins counting from `fuse_landed_at`. Detonation fires at `fuse_landed_at + 1.2s`. AOE applies normally — stickmen within 160 px of the wall-adjacent explosion are affected. **Corner-bombing is a valid tactic**: throw at the corner near a cluster, the bomb settles, the cluster is in radius. Documented behavior.

### E4 — Bomb thrown at own feet (full friendly fire)

Already covered in Combat E3. Confirmation: Weapons does NOT add team logic. The thrower's stickman is enumerated by `intersect_shape` like any other RigidBody2D in radius. Self-damage applies via `dispatch_hit_aoe` → `apply_damage` (the knockback rides the H&D channel per Rule 6 / Movement E12 — NO direct impulse on the live thrower). At K_max = 2400 px/s a **surviving** thrower is shoved ≈ **120 px** (live envelope J/20); if the blast kills (D_max = 100 = one-shot at exact center), the corpse is launched ≈ **350 px** (0.87 × J/6) — the death, not the survival, is the spectacle. No meaningful "rocket jump" exists: the live shove is modest by design (W-F3 legibility decision). Players who self-bomb at high HP survive at low HP and become a moving target in the next moment.

### E5 — Banana lying on floor when bomb explodes nearby

The BananaFloor `Area2D` is on a dedicated layer (separate from STICKMAN). The bomb's `intersect_shape` masks ONLY `STICKMAN (2)`. The banana peel is NOT enumerated. The banana persists through the explosion. **Bombs do not destroy floor bananas**. Stickmen launched by the bomb may be slung into the banana peel, triggering the slip-event-while-already-flying — comedic compounding allowed.

### E6 — Two weapons of the same type spawn in same round

Possible with the rarity-weighted RNG (per W-F7). Two Bombs, two Slingshots, etc. Each weapon is an independent instance with its own `holder`, ammo, fuse timer, etc. No shared state. Pickup, swing, fire, and consume happen per-instance.

### E7 — Player picks up weapon while ragdolled (mid-knockback)

A stickman in ACTIVE state (alive) with high `linear_velocity` (mid-knockback) can still pick up weapons — `area_entered` fires regardless of velocity, and pickup logic doesn't check movement state. **Allowed in MVP** (matches Stick Fight feel; Pillar 2 — chaos-friendly). Only DEAD stickmen cannot pick up weapons (they have no input, no decision tree, and Movement Rule 7 ignores Input for DEAD).

### E8 — Multiple stickmen contact same chalk ring simultaneously

Possible scenario: 2+ stickmen converge on the same ring in the same physics frame. The chalk ring's `Area2D.body_entered` fires once per stickman. The pickup handler uses a `picked_up: bool` flag — first signal handler sets `picked_up=true` and assigns the weapon; subsequent same-frame signals see `picked_up=true` and are discarded. The "who got it first" is determined by Godot's signal-emission order (engine-internal, not strictly deterministic). Acceptable race; the unlucky stickman gets nothing this frame.

### E9 — Bomb mid-fuse when round ends

Per Rule 9 + Rule 2 (round-end cleanup): RSM signals `round_ended`; all weapons `_on_round_ended()` callback fires; bomb node `queue_free`s without detonating. No AOE applied post-round. No memory leak.

Edge sub-case: the bomb's fuse timer reaches `is_detonating == true` in the SAME frame `round_ended` fires. Resolution: `queue_free` is deferred (end of frame); the detonation logic runs synchronously when `is_detonating` triggers. Order matters:
- If `is_detonating` fires before `_on_round_ended()` in the same frame: AOE applies, then weapon is freed. The killing AOE may trigger another `died` signal, but RSM has already started round-end transition — the new death is queued for the next round's stat tracking (or ignored if RSM has fully transitioned).
- If `_on_round_ended()` fires before `is_detonating`: bomb is `queue_free`d before AOE; AOE never runs.

The race is usually irrelevant (RSM round-end is tied to last-stickman-died, which is typically caused by a hit — not by a fuse expiry). Acceptable behavior either way.

### E10 — Slingshot projectile mid-flight when round ends

Same pattern as E9: projectile's `_on_round_ended()` callback `queue_free`s the projectile node. No hit registered post-round.

### E11 — Banana floor peel persists across the round-end window

Per Rule 9: round-end cleanup despawns ALL weapon nodes including BananaFloor. The peel does not persist into the next round. No state leaks.

### E12 — Banana thrown into the danger zone

The danger zone (per future Danger Zone GDD) applies DoT to stickmen via `H&D.apply_damage`. The BananaFloor is NOT a stickman — it has no HP and no `apply_damage` path. The peel persists in the danger zone unaffected. A stickman who steps into the zone to step on the peel receives BOTH the zone DoT (over time) AND the slip impulse (single event). Compounding chaos; documented.

### E13 — Slingshot empty-ammo trigger attempt

If `ammo_remaining == 0` and the player presses `attack`: per Rule 5 + Rule 2, the slingshot has already been consumed and `held_weapon = null`. The press is silent (no-op). Recommendation: at the moment the slingshot is consumed (immediately after the 3rd shot), play a brief "click" or "empty" SFX and clear the visual sprite from the holder's hand. This signals "out of ammo" to the player without requiring a separate state.

### E14 — Bomb held when owner is stunned (gone DEAD by prior hit)

Per Rule 2 + Rule 6 hot-potato: if the holder dies, the bomb LANDS instantaneously at the drop position and the fuse begins counting from that landing (landing-only fuse rule). The bomb's INERT-while-held → LANDED (skipping THROWN) transition is triggered by the death event. Documented behavior. Hot-potato is the primary mechanism for "bomb chaos when the holder is killed mid-throw".

### E15 — Banana direct hit on a corpse

The banana projectile's `Area2D` overlaps a dead stickman's hitbox. Per Rule 7 mode 1, the banana dispatches a hit via Combat. Combat calls `apply_damage(corpse, 3, BODY, knockback)`. H&D no-ops on corpses (final_damage=0). Per Combat AC-EC-01: reactions suppressed (no wobble spike, no shake, no damage SFX). BUT per Combat Rule 7 + Movement Rule 10: the banana's heavy knockback is a non-damage impulse; should it apply via `Movement.apply_external_impulse` directly?

Resolution: **for direct banana hits on corpses, the impulse IS applied via `corpse.apply_external_impulse(knockback_vector)` (1-arg method on the body) even though damage is no-oped**. The banana is fundamentally a knockback weapon — its identity is the launch, not the damage. Applying the impulse to corpses preserves the comedic "I bonked the corpse and it skidded across the arena" moment. This is a deliberate divergence from the Combat AC-EC-01 corpse-suppression rule, justified by the banana's knockback-first identity. Documented as a banana-specific exception.

After the direct hit (whether on alive or dead target), the banana projectile node is freed and a BananaFloor is spawned at the contact position regardless (Rule 7 canonical lifecycle). The peel persists 3.5s (disarmed for the first 0.3s per W-F6).

### E16 — Slingshot pellet hits the corpse / projectile spent on a dead body

Like banana, the projectile's `Area2D` fires on overlap with corpse hitbox. Combat dispatches; H&D no-ops; reactions suppressed (per AC-EC-01). The pellet also `queue_free`s (per Rule 5 — projectile despawns on first hit). **The pellet is consumed even on a corpse hit** — burn an ammo on a dead target. Tactically meaningful: a corpse can absorb a wasted pellet.

Unlike the banana, the slingshot does NOT call `Movement.apply_external_impulse` on corpse hits. Slingshot is a damage weapon, not a knockback weapon. Its corpse-hit is a fully wasted shot.

### E17 — Mocio swung when holder is DEAD

A stickman dies mid-swing (the swing Area2D is `monitoring=true` when `died` fires). Per Movement Rule 11 + Combat E13, the dead swinger's weapon hitbox continues firing until swing_end. Mocio hits during this window dispatch normally. A dying mop user can secure a posthumous kill.

After swing_end, the Mocio is dropped at the dead swinger's position (per Rule 9) and becomes a chalk ring.

### E18 — `held_weapon` reference becomes invalid (defensive)

If a weapon's node is freed mid-frame (e.g., bomb auto-detonates while still held — should not happen by design, but defensive): the holder's `held_weapon` reference becomes a freed-instance pointer. On next access, GDScript may produce a runtime error. Defensive guard: at every access, the holder validates `is_instance_valid(held_weapon)`. If false, set `held_weapon = null` and continue. Logged as a warning in debug builds. This shouldn't occur in MVP scope but the defensive check is cheap.

### E19 — Weapon's `hit_sfx` AudioStream missing or fails to load

Per Audio GDD's defensive loading pattern: Combat checks `weapon.hit_sfx != null` before calling `AudioBus.play_sfx_2d`. If null, the hit dispatches all OTHER reactions (damage, wobble, shake, VFX) but skips audio. A debug warning is logged. No gameplay disruption. Same defense for `bomb.fuse_sfx`, `slingshot.release_sfx`, `weapon.swing_whoosh_sfx` — each is independently null-checked at call site.

### E20 — Banana peel triggered by the original thrower

The thrower throws the banana, it lands, transitions to FLOOR_PEEL. The thrower walks back over their own peel within 3.5s. Per Rule 7 mode 2 + W-F6: the peel is single-trigger and any stickman entering its Area2D triggers the slip — INCLUDING the thrower. **Self-slip is allowed and intentional** (peer comedy: "I forgot about my own banana"). Per Pillar 1 + 2 — chaos and indignity.

### E21 — Stickman currently slipping triggers another slip (rapid banana peels)

A stickman slips on banana A (knockback applied, mid-air), and during their slip trajectory passes through banana B's peel Area2D. Each peel fires `area_entered` once on entry (and only if that peel is already armed, per W-F6). The second slip fires another `apply_external_impulse`. Knockbacks compound (per Movement Rule 4 — no `apply_external_impulse` accumulation guard). The stickman is launched with the COMBINED impulse magnitude in some compounded direction. Triple-banana pile-ups produce comically extreme launches. Documented as desired emergent behavior.

### E22 — Direct-hit victim overlaps the freshly spawned peel

A banana direct hit spawns the BananaFloor at the contact position — which is, by definition, where the victim is standing. Without mitigation, Godot would fire the peel's `area_entered` for the victim on the next physics frame and the victim would self-consume the single-trigger peel (nearly every direct hit would waste its own second act).

Resolution: the **`peel_arm_delay = 0.3 s` disarmed window** (Rule 7 / W-F6). The BananaFloor spawns DISARMED; entries and existing overlaps during the window are ignored. The direct-hit victim is shoved by the 1600 px/s knockback — ≈ 80 px live displacement (J/20 envelope), well past the peel's 30 px radius — within the first ~0.15s, so they are clear before arming. Additional guarantees:

- **Overlap-at-arm-time does NOT slip**: the slip requires an `area_entered` event received while armed. A body still overlapping when the peel arms (e.g., a corpse that died on the peel, or a chase-absorbing victim who fought the shove) does not trigger it — they must exit and re-enter. Consistent with the W-F6 expiry boundary (no slip without an entry event).
- The victim CAN slip on the same peel later by walking back into it after arming — intentional (matches E20 self-slip comedy).
- Hot-potato peels (Rule 7) also spawn disarmed: the dying holder's corpse at the drop position does not consume the peel.

### Upstream (this system depends on)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Arena / Map Loader** | Hard | `get_weapon_spawn_points() -> Array[Marker2D]` for the 4 active rings; `get_arena_bounds()` for projectile despawn at edges | Arena owns spawn locations; Weapons own rarity-weighted assignment per W-F7 (uses `arena_rng_seed` from Arena F4). |
| **Round State Machine** | Hard | `round_started` signal triggers spawn (Rule 8 distribution roll); `round_ended` signal triggers all-weapons cleanup (`_on_round_ended()`); RSM provides `match_id` for seed | Lifecycle owner. |
| **Input** | Hard (player) | `Input.is_action_just_pressed(&"attack")` polled by held weapon | Per-weapon polling in `_process` or via signal callback. |
| **Bot AI** | Hard (bots) | `weapon.swing_start()` / `weapon.fire()` / `weapon.throw()` called by Bot AI's behavior tree | Same code path as player Input; Bot AI just supplies the trigger via direct method call rather than Input action. **Bot AI GDD not yet authored — provisional contract.** |
| **Crayon Wobble Shader** | Hard (composition) | Each weapon's `Sprite2D` is wired via `WobbleSprite.apply_to(node)` at instantiation. Chalk-ring halos (Polygon2D) also use the shader. | Standard wobble integration. |

### Downstream (systems that depend on this one)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Combat / Hit Detection** | Hard | Weapons call `Combat.dispatch_hit(weapon, target, hit_location, knockback)` (non-AOE) and `Combat.dispatch_hit_aoe(weapon, target, damage, knockback)` (Bomb). Bombs additionally call `Movement.apply_external_impulse` for dead-body impulses (Combat Rule 5 / Option C). | Combat's data contract is satisfied by Weapons' exported fields. |
| **Health & Damage** | None directly (indirect via Combat) | Damage flows through Combat. Weapons NEVER call `apply_damage`. | Strict separation. |
| **Movement** | Hard (banana slip + bomb dead-body) | Banana slip event calls `target.apply_external_impulse(slip_knockback)` directly — the single-argument method on the stickman body (bypasses Combat — slip is a non-damage event, doesn't fire Combat reaction chain). Bomb (via Combat) also calls `apply_external_impulse` for dead-body knockback. Banana direct hit on corpses ALSO calls `apply_external_impulse` (per E15 banana-specific exception). | Three impulse paths from Weapons / Combat to Movement, all through the same 1-arg body method. |
| **Audio** | Hard | Per-weapon: `mop_slap`, `slingshot_release`, `slingshot_impact`, `bomb_fuse` (looped, rising-pitch in final stage per Audio OQ-4 resolution), `bomb_explode`, `weap_banana_hit` (NEW — catalog addition needed), `weap_banana_slip` (NEW — for the slip event SFX), `weapon_swing_whoosh` (universal, for melee swing-start). Triggered via `AudioBus.play_sfx_2d`. | Two NEW catalog entries needed for banana SFX. |
| **VFX / Particles** | Hard (provisional) | Combat triggers `VFX.spawn_impact_star(position, was_headshot)` per non-AOE hit. Banana uses comedic-variant impact (per art-director). Bomb detonation triggers `VFX.spawn_explosion(position, radius)` — ring of stars + central flash per Art Bible 2.3. | VFX GDD not yet authored — provisional contract. |
| **HUD** | Soft | HUD reads `held_weapon` reference + `Slingshot.ammo_remaining` to display the weapon-held icon and ammo count (per Art Bible 3.4 stable-overlay UI). | HUD GDD not yet authored — provisional contract. |
| **Stickman Spawning** | Composition (hard peer) | Stickmen spawn with `held_weapon = null`; weapons are NOT pre-attached. Stickmen and Weapons cooperate via Arena's chalk rings at round start. | **Stickman Spawning GDD not yet authored — provisional contract.** |
| **Bot AI** | Bidirectional, soft | Bot AI consumes `held_weapon` to decide attack tactics; calls weapon trigger methods on its decision tree firing. | Bot AI GDD not yet authored — provisional contract. |

### Shared Resources

- **`Weapon` base class** (or interface): each weapon (Mocio, Slingshot, Bomb, Banana) inherits/implements a common contract with the exported fields per W-F1. Combat consumes the contract polymorphically.
- **`WeaponManager`** (or autoload, location TBD in architecture phase): owns the spawn flow at `round_started` (rolls W-F7, instantiates weapons at chalk rings, attaches halos) and the cleanup flow at `round_ended` (`queue_free`s all weapon nodes regardless of state).
- **`BananaFloor`** scene: the persistent floor-peel object spawned by Banana's mode-2 transition. Independent of the original Banana projectile node. Has its own `peel_lifetime` timer + `peel_triggered` flag.

### Cross-system constants (registry candidates)

Per-weapon locked numerics (W-F1):

- `weapon_mocio_base_damage` = 20 HP
- `weapon_mocio_base_knockback` = 700 px/s
- `weapon_mocio_swing_duration` = 0.28 s
- `weapon_mocio_swing_cycle` = 0.45 s
- `weapon_mocio_arc_degrees` = 80
- `weapon_mocio_reach_px` = 90
- `weapon_slingshot_base_damage` = 25 HP
- `weapon_slingshot_base_knockback` = 900 px/s
- `weapon_slingshot_projectile_speed` = 550 px/s
- `weapon_slingshot_projectile_max_distance` = 900 px
- `weapon_slingshot_ammo_max` = 3
- `weapon_slingshot_reload_duration` = 0.8 s
- `weapon_slingshot_aim_movement_penalty` = 0.5 (multiplier)
- `weapon_bomb_aoe_radius` = 160 px
- `weapon_bomb_d_max` = 100 HP
- `weapon_bomb_d_min` = 20 HP
- `weapon_bomb_k_max` = 2400 px/s
- `weapon_bomb_k_min` = 600 px/s
- `weapon_bomb_fuse_delay` = 1.2 s
- `weapon_bomb_throw_speed` = 480 px/s
- `weapon_bomb_max_throw_distance` = 480 px (NEW — cursor-clamp radius, bounds flight time to 1.0 s)
- `weapon_banana_base_damage` = 3 HP
- `weapon_banana_knockback_thrown` = 1600 px/s
- `weapon_banana_knockback_slip` = 1200 px/s
- `weapon_banana_throw_speed` = 400 px/s
- `weapon_banana_projectile_max_distance` = 640 px
- `weapon_banana_peel_radius` = 30 px
- `weapon_banana_peel_lifetime` = 3.5 s
- `weapon_banana_peel_arm_delay` = 0.3 s (NEW — disarmed window after peel spawn)
- `weapon_mocio_spin_torque` = 6000 (NEW — torque impulse per Mocio hit, prototype-validated)

Rarity weights (W-F7):

- `weapon_rarity_common_weight` = 0.50
- `weapon_rarity_rare_weight` = 0.35 (split 50/50 between Slingshot and Banana = 0.175 each)
- `weapon_rarity_epic_weight` = 0.15
- `weapon_pickup_immunity_duration` = 0.5 s

### Bidirectional Consistency Note

When the following GDDs are authored, they must mention Weapons in their dependencies:

- **Round State Machine**: must list Weapons as Hard downstream — RSM signals `round_started` and `round_ended`.
- **Bot AI**: must list Weapons as Hard upstream — Bot AI's decision tree depends on `held_weapon`.
- **HUD**: must list Weapons as Hard upstream — HUD reads `held_weapon` and `ammo_remaining`.
- **VFX / Particles**: must list Weapons as Hard upstream (impact stars, bomb explosion).
- **Audio**: needs to add 2 SFX entries to its catalog: `weap_banana_hit` (cartoon doink) and `weap_banana_slip` (comedic slip). Audio GDD's catalog (Section 7) currently has 15-20 SFX; this is +2 → ~17-22, still within the "minimal MVP audio" budget.

The Combat GDD already lists Weapons as Hard upstream (data contract). ✓
The Arena GDD already lists Weapons as Hard downstream (chalk-ring weapon spawn). ✓

**Combat GDD updates required** (handled by the concurrent Combat revision — flagged here for traceability):

- **Combat Rule 9, melee row**: "Off-center impulse for spin (Movement angular response)" is stale — the spin mechanism is now a **torque impulse** (`apply_torque_impulse(± MOCIO_SPIN_TORQUE)`, prototype-validated), NOT an off-center linear impulse. The linear knockback stays exclusively in the H&D channel (this GDD, Rule 4).
- **Combat Rule 9, stat-disruptor row**: "Area2D brief activation (~0.25s)" is stale — the banana is a **thrown projectile** (Area2D in flight, implicit dedup via single-hit) plus an independent **BananaFloor floor-peel** with a 0.3s arming delay (this GDD, Rule 7 / W-F6). No brief-activation melee-style window exists.

**Movement GDD updates required** (handled centrally by the concurrent Movement revision — flagged here for traceability):

- **Movement E12**: currently states `apply_external_impulse` is "used only for dead-body-knockback" in MVP. Weapons adds a second sanctioned MVP caller: the **banana slip** — a live, no-damage impulse (0 damage, pure physics, no Combat reaction chain). E12's convention (damaging knockback ALWAYS via `apply_damage`) is untouched — the slip is non-damaging.
- **Movement OQ-7**: Weapons resolves it early — the "live no-damage impulse" question is answered in MVP (not deferred to V1) by the banana slip, using `apply_external_impulse` (option A). OQ-7 should be marked resolved with a pointer to this GDD's Rule 7 / W-F6.
The H&D GDD does NOT mention Weapons directly (Combat is the intermediary). No update needed.
The Crayon Wobble Shader GDD already lists Weapons as Hard dependent (each weapon scene assigns the duplicated material). ✓

**Audio GDD update required**: append `weap_banana_hit` and `weap_banana_slip` to the SFX catalog (Section 7 Rule 7), and update OQ-4 status to "RESOLVED — bomb fuse uses rising-pitch in final stage" (per art-director input).

## Tuning Knobs

All Weapons numerical values are **PROVISIONAL** until Sprint 1 Week 3-4 playtest validation. The "weapon as character" identity tests cannot be validated on paper — they require playable iteration.

### Per-weapon primary tuning levers (tune in playtest)

| Knob | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|
| **Mocio `base_damage`** | 20 HP | 15-25 | <15: 7+ hits to kill, mop feels weak | >25: 3-4 hits to kill, mop dominates |
| **Mocio `swing_cycle`** | 0.45 s | 0.30-0.60 | <0.30: spammy, no meaningful spacing | >0.60: each miss is punishing, mop loses "everyman" identity |
| **Mocio `reach_px`** | 90 | 60-130 | <60: too close, no reach safety | >130: pseudo-ranged, breaks melee identity |
| **Mocio `MOCIO_SPIN_TORQUE`** | 6000 | 3000-10000 | <3000: spin barely reads, the "bowled and spun" character is lost | >10000: targets pinwheel so hard the hit direction becomes illegible (fights Pillar 1) |
| **Slingshot `base_damage`** | 25 HP | 20-35 | <20: 5+ shots to kill, ammo runs out before kill | >35: 2-shot kill, slingshot dominates |
| **Slingshot `projectile_speed`** | 550 px/s | 400-800 | <400: easily dodged, never hits | >800: hitscan-feel, no aim skill | 
| **Slingshot `AMMO_MAX`** | 3 | 1-5 | 1: punishing, one miss = disarmed | 5+: ammo drama collapses |
| **Slingshot `aim_movement_penalty`** | 0.5 | 0.3-0.7 | <0.3: too mobile while aiming, no commitment | >0.7: paralytic, can't escape during aim |
| **Bomb `D_max`** | 100 HP | 60-100 | <60: never one-shots, breaks "moment of glory" | =100: locked one-shot — design ceiling, do not exceed |
| **Bomb `aoe_radius`** | 160 px | 100-220 | <100: blast feels tiny, hard to land hits | >220: covers half arena, no escape, breaks counter-play |
| **Bomb `K_max`** | 2400 px/s | 1500-3000 | <1500: launches are weak, anti-climax | >3000: corpses fly off-screen, breaks legibility |
| **Bomb `fuse_delay`** | 1.2 s | 0.8-2.0 | <0.8: targets cannot escape, anti-counter-play | >2.0: too slow, players ignore the bomb |
| **Bomb `bomb_max_throw_distance`** | 480 px | 320-640 | <320: throw range too short, self-blast risk dominates every throw | >640: cross-arena delivery of a one-shot AOE, counter-play window effectively shrinks (longer flight also delays the fuse telegraph) |
| **Banana `base_damage`** | 3 HP | 1-5 (with constraints) | 1: damage invisible, hits don't register on HP bar | >5: violates "<10 hits to kill" rule via headshots |
| **Banana `knockback_thrown`** | 1600 px/s | 1200-2000 | <1200: banana feels weak, loses signature | >2000: knockback exceeds arena bounds at HEAD scalar |
| **Banana `peel_lifetime`** | 3.5 s | 2.0-5.0 | <2.0: peel gone before opponents arrive | >5.0: arena littered with peels |
| **Banana `peel_radius`** | 30 px | 20-50 | <20: too small, easy to step over | >50: covers whole zones, area-denial too strong |
| **Banana `peel_arm_delay`** | 0.3 s | 0.15-0.6 | <0.15: the direct-hit victim may still overlap the fresh peel and self-consume it (E22 — especially chasers, who absorb 30-40% of the shove) | >0.6: peel feels inert; targets walk over a fresh peel unpunished |

### Rarity weights (W-F7)

| Knob | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|
| `weapon_rarity_common_weight` | 0.50 | 0.30-0.60 | <0.30: Mocio rare, no baseline weapon | >0.60: too many Mocios, loot drama collapses |
| `weapon_rarity_epic_weight` (Bomb) | 0.15 | 0.05-0.30 | <0.05: bombs almost never appear, miss the chaos moment | >0.30: bombs every round, drama dilutes |
| `weapon_pickup_immunity_duration` | 0.5 s | 0.3-1.0 | <0.3: accidental drops on overlapping rings | >1.0: intentional swap feels delayed |

### Locked (not knobs — change requires GDD revision)

| Locked value | Value | Reason |
|---|---|---|
| Number of MVP weapons | **4** | Coupled to Pillar 2 (variety beats balance — 4 is the floor for "spectrum" feel; less = stratification) and to Arena's `arena_active_per_round = 4` rings |
| Weapon types | Mocio / Slingshot / Bomb / Banana | Each occupies a distinct quadrant of the design space (close-melee / range-precision / AOE / CC). Adding/removing requires reworking the spectrum. |
| 4 weapon patterns | Melee swing arc / Projectile / AOE explosion / Stat-disruptor | Coupled to Combat Rule 9 dispatch table. |
| Headshot multiplier | 2.5× (locked in H&D) | Cross-system constant; Weapons can't override |
| Friend-or-foe | Full friendly fire (per Combat Rule 6) | Locked in Combat |
| Bomb `is_aoe = true`; others `is_aoe = false` | Hardcoded per weapon | Pattern-defining |
| Banana single-trigger peel (one slip per peel) | Locked | Multi-trigger peels create degenerate spam scenarios |
| Drop-on-death = chalk ring | Locked | Per Rule 9 — emergent loot is a Pillar 2 driver |

### Knob Interactions

- **Damage × HP**: changing `MAX_HP` (currently 100, owned by H&D) shifts the "5-hits-to-kill" target for all damage weapons. If H&D ever changes MAX_HP, all weapon `base_damage` values must rescale proportionally.
- **`HEAD_KNOCKBACK_SCALAR` × Weapons knockback**: the 1.5× HEAD scalar (Combat F4) compounds with banana's already-high `knockback_thrown` of 1600 → 2400 px/s on HEAD. If Combat raises the scalar, banana HEAD knockback could exceed arena width at higher mass values. Tune together.
- **Bomb `K_max` × Movement knockback envelope (no hard clamp — ADR-0001)**: there is no speed cap. A live target hit at `K_max = 2400` is shoved ≈ J/20 ≈ **120 px** (measured, Movement F3); a corpse flies ≈ 0.87 × J/6 ≈ **350 px** — the ~4× live/corpse differential is measured and intentional (Movement Rule 6). If Movement's `STEERING_STRENGTH` or `linear_damp` change, both envelopes rescale and every K value in this roster must be re-tuned.
- **K values × the 60 px legibility floor (accepted trade-off — see W-F3)**: Mocio (~35 px), Slingshot (~45 px), and Bomb-edge (~30 px) live shoves are below the 60 px one-body-width floor **by design** — the drama budget is spent on corpse launches (4×), the 1.5× headshot scalar, the Mocio spin, and the wobble spike. The prototype playtest (PROCEED, 2026-07-05) validated the feel; final judgment at the full-round playtest (Movement GATEs G7/G8). When tuning K, remember **chase-absorption** (Movement E16): chasers absorb 30-40% of any live shove (measured 21-26 px vs ~35 px at J=700), so K values tuned against idle targets will read even weaker in chases — and an "always-advance" dominant strategy is the risk to watch.
- **Bomb `fuse_delay` × MOVE_SPEED**: at fuse = 1.2s and MOVE_SPEED = 400, escape distance from rest ≈ **440 px effective** (convergence to full speed costs ~0.1s-equivalent under the lerp — Movement F1), comfortably > the 160 px AOE radius from any interior position. If MOVE_SPEED drops, fuse must increase, or AOE must decrease.
- **Slingshot `AMMO_MAX` × Slingshot `base_damage`**: with 3 shots × 25 = 75 dmg total per pickup. To kill a full-HP target with one slingshot pickup, the 4th hit must come from another weapon (or another pickup). If AMMO is dropped to 1, base_damage must rise (or the slingshot becomes a setup tool, not a kill weapon).
- **Banana `peel_lifetime` × `peel_radius`**: the area-denial value of a peel is `lifetime × radius²`. Increasing either increases the peel's threat. Tune together.

### Tuning Workflow

1. **Sprint 1 Week 3 — Mocio + Slingshot tuning**: with the 2 simplest weapons + Movement playtested, validate the 5-hits-to-kill target empirically. Adjust `base_damage` first, then `swing_cycle` / `reload_duration` for cadence.
2. **Sprint 1 Week 4 — Bomb tuning**: introduce bomb after the direct-damage baseline is locked. Validate the one-shot-at-center moment, the 1.2s fuse counter-play window, and self-damage feel.
3. **Sprint 1 Week 4 — Banana tuning**: introduce banana last. Validate the "lost to a banana" moment via 5-match playtest. Tune `peel_lifetime` if peels feel too short/long.
4. **Rarity weight tuning** comes AFTER per-weapon tuning. Adjust weights based on observed match-feel: too many bombs = drop to 0.10; too few = raise to 0.25.

The "weapon as character" test (Section B Design Test) is the final acceptance: after one match using each weapon, the player should describe each in a single sentence that doesn't mention damage. If they say "the mop does 20 damage and swings for 0.45s," the tuning has failed Pillar 2 even if the numbers are technically optimal.

## Visual/Audio Requirements

### Visual identity per weapon (per Art Bible 3.3 + 4)

#### Mocio (Mop)

- **Silhouette**: elongated mass on stick. Mop-head = flattened oval-ish blob (NOT a clean circle), rendered as tangled crayon strokes suggesting wet cloth. Asymmetric (heavier on left). Handle = single thin shaft, ~2.5× head diameter. Head attaches at the handle's TOP END (off-center hammer geometry).
- **Color**: handle = Notebook White `#F5F0E8` fill + single Worn Navy `#2D3561` grain stroke. Mop-head = Notebook White `#F5F0E8` fill + faint Chalk Faint `#B8B0A0` irregular strokes (dirty cloth). Outline = Crayon Black `#1A1A2E` 4px (Tier 1 weapon).
- **Held position**: parented (logically; per Rule 3 visual-follow) to the stickman's swing-arm tip. Hangs slightly downward at rest.
- **Swing animation**: programmatic `Tween` on the weapon node's `rotation` property — NOT physics-driven. 40° wind-up backward over ~80ms, then 160° forward through the arc over ~180ms, snap-back to rest over 100ms. Total: ~360ms cycle (matches `swing_cycle = 0.45s` with slight overlap into next cycle).
- **Hit SFX**: `mop_slap` (Audio catalog).
- **Swing whoosh SFX**: universal `weapon_swing_whoosh` on swing-start.
- **VFX**: standard impact star (Sunshine Yellow base, per Art Bible 2.3). Star size scales with damage (head = larger).

#### Slingshot

- **Silhouette**: Y-fork. Fork arms slightly uneven (right arm ~10% longer — hand-drawn asymmetry). Short handle below the fork, length ≈ fork arm. Tension band = single thick crayon stroke connecting fork tips, drawn as a slightly curved line. At rest: band sags slightly toward center. When aimed: band Tweens to deep V (charge visual cue).
- **Color**: fork fill = Notebook White `#F5F0E8` + Worn Navy `#2D3561` grain stroke (carved wood). Band = Crayon Black `#1A1A2E` 2px stroke (rubber). Outline = Crayon Black 4px on fork silhouette.
- **Held position**: held in front of the body, rotates as a unit with the arm to track mouse direction.
- **Aim indicator**: NO drawn aim line in MVP. Slingshot's orientation + band tension visual is sufficient feedback (per Art Bible 3.2 — no UI arrows on arena floor).
- **Projectile (pellet)**: small irregular blob ~8×8px. NOT a perfect circle (reserved for Bomb). Fill = Worn Navy `#2D3561`. Outline = Crayon Black 2px. Optional: 2-frame Chalk Faint motion trail at high speeds.
- **Release SFX**: `slingshot_release` on fire (Audio catalog).
- **Hit SFX**: `slingshot_impact`.
- **VFX**: small impact star (60% size of Mocio's — smaller weapon, smaller star burst).

#### Bomb

- **Silhouette**: **PERFECT CIRCLE BODY** (the reserved shape per Art Bible 3.3 — only-perfect-circle-in-the-game) + short fuse extending from top. Fuse curves slightly to one side (hand-drawn character) but the body stays geometrically round. Total fuse length ≈ 30% of body diameter.
- **Color**: body = Crayon Black `#1A1A2E` SOLID FILL (the only weapon with full black fill — classic cartoon bomb silhouette). Outline 4px Crayon Black is nearly invisible against the black fill — silhouette reads by contrast against arena floor. Fuse cord = warm-orange `#C4562A` (off-palette but non-semantic — distinct from Crayon Red danger and Sunshine Yellow victory). Spark at fuse tip = Sunshine Yellow `#F2C94C` flicker.
- **Held position**: held BY THE FUSE (stickman's hand grips fuse base, just above bomb body). Body hangs below the grip — perfect circle maximally visible.
- **Throw**: reads as a lob — but the arc is **purely visual** (per Rule 6): the physics body flies linearly at 480 px/s toward the clamped target point (`gravity_scale = 0`); the `Sprite2D` gets a vertical offset + slight scale-up that rises and falls over the flight, faking apex height ≈ half the distance to target. Brief 1-2 frame ghost-dot trajectory preview during aim.
- **Fuse animation**: 2-frame sprite swap at 8 Hz — frame 1 (spark large, Sunshine Yellow), frame 2 (spark small, Notebook White flicker). 4 fuse-length stages: 100% / 66% / 33% / 0%. As fuse counts down, the fuse-length sprite shortens. **In the final stage (0% imminent), the spark flicker rate doubles to 16 Hz** — faster = imminent, motion cue for colorblind safety.
- **Detonation visual**: NOT a single impact star. **Ring of 6-8 impact stars** expanding outward from bomb center over 12 frames (the ring marks the AOE radius — visual legibility of the damage zone). Stars in this ring are 1.5× larger than standard. Followed by a Sunshine Yellow `#F2C94C` circular flash at 60% opacity fading over 8 frames. Hot-white center flash `#FFFEF5` for 3 frames per Art Bible 2.3.
- **Fuse SFX**: `bomb_fuse` (Audio catalog) — looped spatially. **Pitch rises +4 semitones in the final fuse stage** (resolves Audio OQ-4: rising-pitch on stage transition, NOT continuous).
- **Explode SFX**: `bomb_explode` non-looped, plays once at detonation position.

#### Banana

- **Silhouette**: curved crescent — banana shape per Art Bible 3.3 stat-disruptor (irregular organic, recognizable household). NOT symmetric: stem end stubbier than tip end. Curvature exaggerated to ~120° arc (two ends nearly face each other). Reads as "crescent / banana" instantly at small sizes.
- **Color**: fill = **Sunshine Yellow `#F2C94C`** (per Art Bible 4 — distinct from Burnt Gold rarity halo). Outline = Crayon Black `#1A1A2E` 4px. Stem nub = short Worn Navy `#2D3561` stroke (dark tip).
- **Held position**: held overhand at the stem nub end (banana arcs forward, body visible).
- **Throw / direct hit visual**: same visual-fake arc technique as the bomb (sprite offset over a linear flight path), slightly less curved. On contact, the peel sprite appears (BananaFloor spawn).
- **Floor peel sprite**: same banana sprite but lying flat on the arena (rotated to floor orientation). Optional: faint Chalk Faint `#B8B0A0` shadow ellipse beneath (Tier 4 ground plane). Wobble shader applies — peel breathes on the floor.
- **Hit SFX (direct)**: `weap_banana_hit` — **NEW catalog entry needed**: cartoon "doink" or "boing", short, rubbery, high-pitched, comedic. Distinct from mop slap, hammer thud, slingshot impact. Sourcing descriptor: "cartoon rubber mallet contact, single hit, no reverb."
- **Slip SFX**: `weap_banana_slip` — **NEW catalog entry needed**: short comedic "weeeee" or "whoops" slide sound. Distinct from hit SFX (slip is slapstick, not impact).
- **VFX (direct hit)**: comedic-variant impact star — same star burst count (5-7 stars) but each star has an **inner squiggle** (X or +) drawn in 1.5px Crayon Black, reading as "ouch" or "dazed" rather than "impact power."
- **VFX (slip)**: NO impact star. The slip is slapstick — silent visual (the stickman's ragdoll IS the visual). Optional: brief 2-3 line speed-line burst to suggest sudden launch.

### Rarity halo behavior

Halos are **PROGRAMMATIC** — drawn as `Polygon2D` nodes with the wobble shader applied via `WobbleSprite.apply_to`. NOT image assets. The halo's polygon is generated at runtime from the weapon's bounding rect + a slight randomized vertex wobble for the imperfect-ring look.

| Rarity | Color | Hex | Opacity | Stroke | Weapon |
|---|---|---|---|---|---|
| Common | Chalk White | `#E8E3D8` | 35% | 1.5px | Mocio |
| Rare | Sky Blue | `#6BAED6` | 40% | 2px | Slingshot, Banana |
| Epic | Deep Purple | `#7B5EA7` | 40% | 3px | Bomb |
| Legendary (V1+) | Burnt Gold | `#E89234` | 50% | 4px + dashed | (unused MVP) |

Halos render around weapons sitting on chalk rings (DROPPED state, unowned). On pickup → halo hides. On drop-on-death → halo does NOT immediately reappear (mid-round dropped weapons rely on the 4px Tier 1 outline for legibility; halo restores at next round-start).

### Asset count for MVP

| Asset | Count | Notes |
|---|---|---|
| `weap_mocio_idle_01.png` | 1 | Static |
| `weap_slingshot_rest_01.png` | 1 | Band sagging |
| `weap_slingshot_aimed_01.png` | 1 | Band taut V |
| `weap_slingshot_pellet_01.png` | 1 | Small blob 8×8 |
| `weap_bomb_idle_01.png` | 1 | Full fuse |
| `weap_bomb_fuse_f1.png` / `weap_bomb_fuse_f2.png` | 2 | Spark animation frames |
| `weap_bomb_stage2/3/4_01.png` | 3 | 66% / 33% / 0% fuse-length sprites |
| `weap_banana_idle_01.png` | 1 | Static crescent |
| `weap_banana_floor_01.png` | 1 | Lying-flat variant for FLOOR_PEEL state |
| **Total weapon sprites** | **12** | |
| Halos | 0 (programmatic) | |
| Bomb explosion VFX | (shared with VFX system, see Combat V/A) | |
| Banana comedy-star variant | 1 (shared with VFX system) | New variant of `vfx_impact_star` |

> 📌 **Asset Spec Flag** — Per-weapon visual assets are defined here. After Art Bible audio sections (5+) are written and weapon SFX are sourced, run `/asset-spec system:weapons` to produce per-asset visual descriptions, dimensions, format constraints (4px transparent border per shader GDD), and per-weapon SFX sourcing briefs. Two NEW SFX entries needed in the Audio catalog: `weap_banana_hit` and `weap_banana_slip`.

### Audio summary

| Event | Trigger | SFX | Notes |
|---|---|---|---|
| Mocio swing-start | `swing_start()` fires | `weapon_swing_whoosh` (universal) | Plays before contact |
| Mocio hit | `Combat.dispatch_hit` | `mop_slap` (catalog) | Per-weapon hit_sfx |
| Slingshot fire | `fire()` fires | `slingshot_release` (catalog) | At slingshot world position |
| Slingshot hit | `Combat.dispatch_hit` | `slingshot_impact` (catalog) | At hit world position |
| Bomb fuse | After `fuse_landed_at` | `bomb_fuse` (catalog) — looped, rising-pitch in final stage | At bomb world position; pitch +4 semitones in stage 4 |
| Bomb explosion | At `is_detonating == true` | `bomb_explode` (catalog) — non-looped | Once per detonation, NOT per target (per Combat V/A) |
| Banana direct hit | `Combat.dispatch_hit` | `weap_banana_hit` (NEW catalog) | Cartoon doink/boing |
| Banana slip | Slip event triggered | `weap_banana_slip` (NEW catalog) | Comedic slip — distinct from hit |
| Pickup | Stickman enters chalk ring + grabs weapon | `pickup_shing` (catalog) | Universal across all weapons |

## UI Requirements

Weapons contributes to the HUD (in-match UI) but does NOT own UI directly. The HUD GDD (when authored) will:

- Display the held weapon icon (per Art Bible 3.4 stable-overlay UI). HUD reads `held_weapon` and renders the appropriate sprite/icon.
- For Slingshot only: display `ammo_remaining / AMMO_MAX` (e.g., "3 / 3", decremented per shot). When `ammo_remaining == 0`, the slingshot has been consumed and `held_weapon == null` — HUD displays no weapon icon.
- For Bomb only: optional fuse indicator if the bomb is held but unthrown. Per Rule 6, the bomb is INERT while held — no fuse counting. So no UI countdown is needed for held bombs. After throw, the bomb is on the arena (not in UI scope).

> **📌 UX Flag — Weapons**: this system contributes to the HUD. In Phase 4 (Pre-Production), run `/ux-design` to create a UX spec for the in-match HUD that consolidates: the weapon icon (Weapons), ammo counter (Slingshot-specific), health bar (H&D), round timer (RSM). Stories that implement the HUD should cite `design/ux/hud.md` (when written), not this Weapons GDD directly.

**Negative UI requirement** (Pillar 2 + Art Bible 3.4): no on-screen damage numbers floating from hits, no on-screen weapon-rarity tier label (the halo IS the rarity signal — no text label needed), no on-screen "out of ammo" warning (the empty-handed visual + the click SFX is sufficient).

## Acceptance Criteria

> **All 7 design questions flagged by qa-lead are RESOLVED autonomously**: D_max=100 (one-shot intentional), Banana = both modes (throw + slip), Bomb = fuse only (1.2s after landing), Slingshot AMMO=3, pickup = Option A drop+grab + 0.5s immunity, Banana base_dmg = 3 (rispetta <10 hits), ragdoll pickup ALLOWED.

### W1 — Pickup / Drop / Consume Lifecycle (Logic, BLOCKING)

Test location: `tests/unit/weapons/lifecycle_test.gd`

- **AC-WL-01 — Empty-hands pickup**: GIVEN a stickman with `held_weapon == null` walks into a chalk ring Area2D, WHEN pickup overlap fires, THEN `stickman.held_weapon` is set, the chalk ring's visual disappears, no weapon left on floor.
- **AC-WL-02 — Armed pickup: drop+grab (Option A)**: GIVEN stickman holds W1 walks into a ring containing W2, WHEN pickup overlap fires, THEN W1 is dropped at the stickman's current position (becomes a new active chalk ring), `stickman.held_weapon` is set to W2, AND a 0.5s pickup immunity timer starts on the stickman.
- **AC-WL-03 — Pickup immunity prevents instant re-drop**: GIVEN a stickman just picked up W2 and is standing on the chalk ring of dropped W1 (overlapping), WHEN 0.3s pass, THEN no pickup of W1 fires (immunity active). After 0.6s elapsed (immunity expired), if still overlapping, pickup of W1 fires normally.
- **AC-WL-04 — Drop on owner death (general)**: GIVEN a stickman with `held_weapon != null` dies, WHEN H&D `died` signal fires, THEN `stickman.held_weapon` is null AND the weapon is dropped at death position as a new chalk ring.
- **AC-WL-05 — Hot-potato bomb drop**: GIVEN a stickman holds an unthrown Bomb (INERT state), WHEN the holder dies, THEN the bomb drops at death position AND its fuse begins counting from `fuse_landed_at = current_time` immediately (not delayed). Detonation fires 1.2s later.
- **AC-WL-06 — Hot-potato banana drop**: GIVEN a stickman holds an unthrown Banana, WHEN the holder dies, THEN the banana drops at death position AS A FLOOR PEEL (BananaFloor state), peel_lifetime = 3.5s begins. Skips the projectile arc.
- **AC-WL-07 — Mocio NOT consumed on swing**: GIVEN a stickman holds a Mocio and completes 5 consecutive swings, THEN `held_weapon` remains the Mocio across all 5 swings.
- **AC-WL-08 — Slingshot consumed after 3 shots**: GIVEN a stickman holds a Slingshot with `ammo_remaining = 3`, WHEN the 3rd shot fires, THEN `ammo_remaining == 0` AND `held_weapon == null` AND no chalk ring spawns.
- **AC-WL-09 — Bomb consumed on detonation**: GIVEN a thrown bomb detonates, WHEN AOE completes, THEN the bomb node is `queue_free`d AND no stickman's `held_weapon` references it (the fuse only counts after landing, so the thrower's `held_weapon` was already cleared at throw — assert it is null for the thrower).
- **AC-WL-10 — Banana consumed after 1 throw**: GIVEN a stickman holds a Banana, WHEN throw fires, THEN `held_weapon == null` AND a Banana projectile or BananaFloor is spawned.

### W2 — Per-Weapon Data Contract (Logic, BLOCKING)

Test location: `tests/unit/weapons/data_contract_test.gd`

- **AC-WD-01 — Mocio fields**: GIVEN a Mocio scene instantiated, THEN `base_damage == 20`, `base_knockback == 700.0`, `swing_duration == 0.28`, `swing_cycle == 0.45`, `spin_torque == 6000.0`, `is_aoe == false`, `hit_sfx != null`, Area2D child exists with `monitoring == false` in IDLE state.
- **AC-WD-02 — Slingshot fields**: THEN `base_damage == 25`, `base_knockback == 900.0`, `projectile_speed == 550.0`, `projectile_max_distance == 900.0`, `AMMO_MAX == 3`, `ammo_remaining == 3` at spawn, `reload_duration == 0.8`, `aim_movement_penalty == 0.5`, `is_aoe == false`, `hit_sfx != null`.
- **AC-WD-03 — Bomb fields**: THEN `D_max == 100`, `D_min == 20` AND `D_min < D_max`, `K_max == 2400.0`, `K_min == 600.0` AND `K_min < K_max`, `aoe_radius == 160.0`, `fuse_delay == 1.2`, `throw_speed == 480.0`, `max_throw_distance == 480.0`, `is_aoe == true`, `hit_sfx != null` (bomb_explode), `fuse_sfx != null` (bomb_fuse).
- **AC-WD-04 — Banana fields**: THEN `base_damage == 3`, `base_knockback == 1600.0` (thrown), `slip_knockback == 1200.0`, `throw_speed == 400.0`, `projectile_max_distance == 640.0`, `peel_radius == 30.0`, `peel_lifetime == 3.5`, `peel_arm_delay == 0.3`, `is_aoe == false`, `hit_sfx != null`, `slip_sfx != null`.

### W3 — Per-Weapon Mechanical Correctness (Logic + Integration, BLOCKING)

Test location: `tests/unit/weapons/[weapon]_mechanics_test.gd`, `tests/integration/weapons/dispatch_args_test.gd`

> **Test guidance — stale-velocity guard** (prototype lesson, `combat-vertical-slice` REPORT 2026-07-05): any assertion that reads a `RigidBody2D`'s `linear_velocity` / displacement after an impulse must wait **≥ 3 physics frames** before asserting — the first frames after an impulse can report stale values. Applies to all knockback/shove/slip assertions in W3.

#### Mocio

- **AC-WM-01 — Swing activates+deactivates Area2D**: GIVEN Mocio attack triggered, WHEN `swing_start()` fires, THEN Area2D `monitoring == true`. After 0.28s scaled, `swing_end()` fires and `monitoring == false`. Tolerance ±10%.
- **AC-WM-02 — Swing dispatches correct args**: GIVEN swing arc overlaps a stickman BodyHitbox, WHEN `Combat.dispatch_hit` is called (spied), THEN args are `(mocio_instance, target, BODY, knockback)` with `base_damage = 20` accessed via `weapon.base_damage` in Combat F4.
- **AC-WM-03 — 5-body-hits-to-kill target**: GIVEN MAX_HP=100, body damage 20, WHEN 5 consecutive body hits land on a full-HP stickman, THEN target HP == 0, AND `died` signal fired exactly once (after the 5th hit).
- **AC-WM-04 — Headshot kills in 2**: GIVEN MAX_HP=100, headshot damage 50 (=20×2.5), WHEN 2 consecutive headshots land, THEN target HP == 0.
- **AC-WM-05 — Spin is torque-only, linear channel clean (E12 compliance)**: GIVEN a Mocio hit on a live stickman, WHEN the dispatch completes, THEN `apply_torque_impulse` was called on the target with `abs(torque) == MOCIO_SPIN_TORQUE (6000)`, AND `apply_external_impulse` / direct `apply_impulse` / `apply_central_impulse` were NOT called on the live target by Weapons or Combat (spied) — the linear knockback arrives exclusively via `apply_damage` → `consume_knockback`.

#### Slingshot

- **AC-WS-01 — Fire spawns projectile**: GIVEN Slingshot attack release fires, WHEN projectile is spawned, THEN it has `velocity = aim_direction × 550 px/s`, `ammo_remaining` decrements by 1.
- **AC-WS-02 — Aim movement penalty**: GIVEN Slingshot is in AIMING state, WHEN holder's `MOVE_SPEED` is read, THEN the effective speed is `400 × 0.5 = 200 px/s` (50% reduction). When AIMING ends (fire or release), full 400 px/s restored.
- **AC-WS-03 — Projectile despawn on hit**: GIVEN projectile in flight overlaps stickman hitbox, WHEN `area_entered` fires + Combat dispatch, THEN `queue_free` is called on projectile (next frame `is_instance_valid == false`).
- **AC-WS-04 — Projectile despawn at max distance**: GIVEN projectile travels 900 px without hitting, WHEN `dist >= 900`, THEN `queue_free` called.
- **AC-WS-05 — Projectile despawn on wall**: GIVEN projectile contacts a WORLD-layer wall, WHEN `body_entered` fires, THEN `queue_free` called, no `dispatch_hit`.
- **AC-WS-06 — Empty-ammo trigger silent**: GIVEN `held_weapon == null` (slingshot consumed), WHEN player presses attack, THEN no projectile spawned, no error.
- **AC-WS-07 — Reload delay enforced**: GIVEN slingshot just fired (last_fire_time = T), WHEN attack pressed at T + 0.3s, THEN no projectile spawned (still reloading). At T + 0.85s (after 0.8s reload), attack fires the next shot.

#### Bomb

- **AC-WB-01 — Fuse begins on landing**: GIVEN bomb thrown at T_throw, lands at T_land (reaches the clamped target point OR contacts a WORLD-layer wall — W-F5), WHEN T_land + 1.2s scaled, THEN `is_detonating == true` AND AOE fires. T_land − T_throw ≤ 1.0s always (`bomb_max_throw_distance / throw_speed`).
- **AC-WB-02 — One-shot at center**: GIVEN bomb detonates with stickman at d=0 (exactly at center), WHEN F2 computes damage, THEN `aoe_damage == 100` AND target HP becomes 0 from full HP. The `died` signal fires for that target.
- **AC-WB-03 — Edge hit non-lethal from full HP**: GIVEN target at d = R−1 = **159 px** (inside R = 160), WHEN F2 computes, THEN damage ≤ 21 (close to D_min=20). Target with full HP survives (HP ≥ 79).
- **AC-WB-04 — Knockback radial**: GIVEN bomb at C, target at T (d > 1px), WHEN F3 computes, THEN `knockback_vector.normalized()` matches `(T-C).normalized()` within ±0.99 dot product.
- **AC-WB-05 — Bomb does not bounce**: GIVEN bomb projectile contacts a wall, WHEN collision response runs, THEN bomb velocity is zeroed (not reflected). Position remains at contact point. Fuse counter begins.
- **AC-WB-06 — INERT while held**: GIVEN bomb held by stickman (HELD state, INERT sub-state), WHEN 5 seconds elapse without throw, THEN `is_detonating == false` (fuse not counting). Bomb does NOT detonate in holder's hand.
- **AC-WB-07 — Friendly-fire on self**: GIVEN player throws bomb at own feet, detonation overlaps player's RigidBody2D, WHEN AOE enumerates, THEN player is in result set AND (player alive) `apply_damage` fires on the player WITH the knockback argument (the shove rides the H&D channel). `apply_external_impulse` is NOT called on the live player (spied — dead-only path per Rule 6 / Movement E12).

#### Banana

- **AC-WN-01 — Direct hit dispatches with low damage + heavy knockback**: GIVEN banana projectile contacts a live stickman, WHEN `dispatch_hit` is called, THEN args include `base_damage = 3`, `base_knockback = 1600.0`, hit_location per geometric overlap.
- **AC-WN-02 — Direct hit spawns BananaFloor, projectile freed**: GIVEN banana direct hit fires, WHEN the dispatch completes, THEN the banana projectile node IS freed (`is_instance_valid == false` next frame) AND an independent BananaFloor node is spawned at the contact position (canonical lifecycle per Rule 7 / Shared Resources — two distinct nodes).
- **AC-WN-03 — Floor peel persists for `peel_lifetime`**: GIVEN BananaFloor at position P, WHEN `peel_lifetime = 3.5s` scaled time elapses without trigger, THEN the BananaFloor `queue_free`s automatically.
- **AC-WN-04 — Slip on contact**: GIVEN BananaFloor active AND armed (≥ 0.3s after spawn), WHEN any stickman's RigidBody2D enters its Area2D, THEN `stickman.apply_external_impulse(slip_knockback_vector)` is called with magnitude 1200 px/s in the deterministic seeded random direction per W-F6 (`frame_index XOR hash(peel_position)` — the test asserts the direction reproduces from the seed). NO `H&D.apply_damage` call. NO Combat reaction chain (no wobble spike, no camera shake).
- **AC-WN-05 — Single-trigger peel**: GIVEN BananaFloor triggered by stickman A, WHEN stickman B enters the same peel's Area2D in a subsequent frame, THEN no second slip event fires (the BananaFloor has already `queue_free`d).
- **AC-WN-06 — Self-slip allowed**: GIVEN player throws banana, peel lands, player walks back over it within 3.5s, WHEN player enters peel's Area2D, THEN slip event fires (player slips on own peel).
- **AC-WN-07 — Banana does NOT kill in <10 hits**: GIVEN MAX_HP=100, banana base_damage=3, WHEN 9 consecutive headshots (max possible per-hit damage = round(3 × 2.5) = 8) land on a full-HP stickman, THEN target HP > 0 (8 × 9 = 72 < 100). Confirms non-lethal identity.

### W4 — Mechanical Distinctness (Pillar 2, Logic, BLOCKING)

Test location: `tests/unit/weapons/distinctness_test.gd`

- **AC-MD-01 — Damage profile distinct**: across all 4 weapons, `base_damage` (or D_max for AOE) values are distinct: Bomb(100) > Slingshot(25) > Mocio(20) > Banana(3). All pairwise differences ≥ 5 HP.
- **AC-MD-02 — Knockback profile distinct**: `Bomb.K_max(2400) > Banana.thrown(1600) > Slingshot(900) > Mocio(700)`. All pairwise differences ≥ 200 px/s.
- **AC-MD-03 — Pattern flags distinct**: exactly 1 weapon has `is_aoe == true` (Bomb). All others false. Each weapon's Combat dispatch pattern (per Combat Rule 9) is unique.
- **AC-MD-04 — Identity test (advisory)**: across a 5-match playtest, observers describe each weapon by its experiential identity (NOT by damage numbers): "the chaotic one that spins" (Mocio), "the one that makes you aim" (Slingshot), "the one that clears rooms" (Bomb), "the one that made the bot fall in a hole" (Banana). Sign-off in `production/qa/playtest-[date].md`.

### W5 — Cross-Weapon Edge Cases (Integration, BLOCKING)

Test location: `tests/integration/weapons/edge_cases_test.gd`

- **AC-CE-01 — Bomb mid-fuse at round end**: GIVEN bomb fuse-counting, WHEN RSM emits `round_ended`, THEN bomb `_on_round_ended()` fires AND bomb `queue_free`s without detonating.
- **AC-CE-02 — Slingshot projectile mid-flight at round end**: GIVEN projectile in flight, WHEN `round_ended` fires, THEN projectile `queue_free`d without dispatching hit.
- **AC-CE-03 — Banana floor peel cleared at round end**: GIVEN BananaFloor active, WHEN `round_ended` fires, THEN BananaFloor `queue_free`d.
- **AC-CE-04 — Two same-type weapons coexist**: GIVEN 2 Mocio instances spawned (or 2 Slingshots, etc.), WHEN each is held by a different stickman, THEN each operates independently (separate `already_hit_this_swing`, separate `ammo_remaining`).
- **AC-CE-05 — Pickup during knockback (ragdoll)**: GIVEN stickman in ACTIVE state with `linear_velocity.length() > 200 px/s`, WHEN they pass through a chalk ring's Area2D, THEN pickup fires normally.
- **AC-CE-06 — Multiple stickmen race for ring**: GIVEN 2 stickmen enter same chalk ring's Area2D in same frame, WHEN both `area_entered` signals fire, THEN exactly 1 stickman gets the weapon (race winner determined by signal-emission order; acceptable). The other stickman's signal is discarded by the `picked_up` flag.
- **AC-CE-07 — Banana on floor when bomb explodes nearby**: GIVEN BananaFloor at P, bomb detonates with R covering P, WHEN bomb's `intersect_shape` runs with mask STICKMAN, THEN BananaFloor is NOT in result (different layer). BananaFloor persists through the explosion.
- **AC-CE-08 — Two bombs detonate same frame**: GIVEN 2 bomb instances detonate in the same frame, WHEN both AOE enumerations run, THEN each independently dispatches; stickmen in both radii receive 2 apply_damage calls + 2 impulses.
- **AC-CE-09 — Banana direct hit on corpse applies impulse but no damage** (E15 banana-specific exception): GIVEN banana hits a stickman with HP=0, WHEN dispatch fires, THEN H&D's `apply_damage` returns final_damage=0 (no-op) AND Combat suppresses reaction chain (per AC-EC-01) BUT `corpse.apply_external_impulse(knockback_vector)` is still called (banana's knockback identity is preserved on corpses).
- **AC-CE-10 — Slingshot pellet hits corpse + despawns**: GIVEN pellet overlaps corpse, WHEN dispatch fires, THEN H&D no-ops, reactions suppressed, Movement is NOT called (slingshot does NOT have banana's corpse-impulse exception), pellet `queue_free`s. Wasted shot.

### W6 — Visual / Audio Dispatch (Visual, ADVISORY)

Evidence: `production/qa/evidence/`

- **AC-VA-01 — Per-weapon SFX distinct on connect**: GIVEN each of 4 weapons hits a live stickman, THEN each SFX is audibly distinct: mop_slap (Mocio), slingshot_impact (Slingshot), bomb_explode (Bomb), weap_banana_hit (Banana). Lead sign-off.
- **AC-VA-02 — Bomb SFX once per detonation**: GIVEN bomb detonates hitting 3 stickmen, THEN `bomb_explode` plays exactly ONCE (not 3×). Verifiable by spy on `AudioBus.play_sfx_2d` calls.
- **AC-VA-03 — Slip SFX distinct from hit SFX**: GIVEN banana direct hit AND banana slip event in close succession, WHEN both audio fire, THEN `weap_banana_hit` and `weap_banana_slip` are audibly distinct (different sound files). Lead sign-off.
- **AC-VA-04 — Bomb fuse pitch rises in final stage**: GIVEN bomb fuse counting through stages 1-4, WHEN stage transitions to 4 (imminent), THEN `bomb_fuse` SFX pitch rises by ~+4 semitones. Lead sign-off.
- **AC-VA-05 — Halo renders for unowned weapons**: GIVEN weapon DROPPED on chalk ring, THEN halo Polygon2D is visible with correct rarity color (Common/Rare/Epic). On HELD: halo hidden.
- **AC-VA-06 — Weapon visually attaches to holder**: GIVEN stickman picks up weapon, THEN weapon sprite follows holder's hand anchor each frame; chalk ring visual disappears.

### W7 — Performance (Logic + Manual)

- **AC-WP-01 — Projectile update cost ≤ 0.05ms per projectile per frame** (Logic, BLOCKING): GIVEN up to 3 Slingshot projectiles in flight + 2 banana projectiles + 1 bomb projectile = 6 simultaneous, WHEN profiled over 60 frames, THEN average per-projectile per-frame cost ≤ 50 µs. Zero allocations per frame.
- **AC-WP-02 — Weapon Area2D toggles allocation-free** (Logic, BLOCKING): GIVEN 4 simultaneous melee swings (worst case), WHEN profiled across `swing_start()` + `swing_end()` cycles, THEN zero `Dictionary.new()` / `Array.new()` calls in hot path.
- **AC-WP-03 — Round-start spawn ≤ 50ms wall-clock** (Integration, BLOCKING): GIVEN `round_started` signal, WHEN WeaponManager spawns 4 weapons at chalk rings (rolls W-F7, instantiates, attaches halos), THEN total elapsed ≤ 50ms.
- **AC-WP-04 — 60 fps in browser with all weapons active** (Manual smoke, ADVISORY): GIVEN 4-stickman match with all 4 weapon types in active play (Mocio swinging, Slingshot projectile in flight, Bomb fused, Banana on floor), WHEN observed 60s in Chrome on integrated GPU, THEN sustained ≥ 60 fps. Subsumes Combat AC-PF-04.

### W8 — Cross-System Integration (Integration, BLOCKING)

Test location: `tests/integration/weapons/integration_test.gd`

- **AC-WI-01 — Combat dispatch_hit receives correct weapon ref**: spy on Combat.dispatch_hit; assert `weapon` arg type matches the firing weapon (Mocio / Slingshot / Banana etc.).
- **AC-WI-02 — Bomb always BODY**: GIVEN bomb detonation, WHEN dispatch_hit_aoe is called, THEN `hit_location == BODY` regardless of any geometric overlap with HeadHitbox.
- **AC-WI-03 — Per-swing dedup via already_hit_this_swing**: GIVEN Mocio swing with sustained overlap, WHEN window closes, THEN exactly 1 dispatch per stickman.
- **AC-WI-04 — Worked example: Mocio HEAD damage flows to H&D correctly**: GIVEN target HP=100, Mocio HEAD hit, WHEN dispatch chain completes, THEN target HP == 50 (= 100 - round(20 × 2.5)).
- **AC-WI-05 — Worked example: Slingshot HEAD damage**: GIVEN target HP=100, Slingshot HEAD hit, WHEN dispatch completes, THEN target HP == 37 (= 100 - 63, where 63 = round(25 × 2.5)).
- **AC-WI-06 — Worked example: Bomb center one-shot**: GIVEN target HP=100 at d=0 from bomb, WHEN detonation, THEN target HP == 0, `died` signal fired.
- **AC-WI-07 — Banana slip bypasses Combat reaction chain**: GIVEN banana slip triggers, spy on Combat.dispatch_hit AND Combat.dispatch_hit_aoe, THEN neither is called. spy on `Movement.apply_external_impulse`, THEN it IS called with the slip knockback.

### Story Classification

| Group | Story Type | Gate Level | Test location |
|---|---|---|---|
| W1 (Lifecycle) | Logic | BLOCKING | `tests/unit/weapons/lifecycle_test.gd` |
| W2 (Data contract) | Logic | BLOCKING | `tests/unit/weapons/data_contract_test.gd` |
| W3 (Per-weapon mechanics) | Logic + Integration | BLOCKING | per-weapon files |
| W4 (Distinctness) | Logic + advisory | Mixed | `tests/unit/weapons/distinctness_test.gd` + playtest |
| W5 (Edge cases) | Integration | BLOCKING | `tests/integration/weapons/edge_cases_test.gd` |
| W6 (Visual/Audio) | Visual/Feel | ADVISORY | `production/qa/evidence/` |
| W7 (Performance) | Mixed (P01-P03 BLOCKING, P04 manual) | per-criterion | `tests/integration/weapons/performance_test.gd` + smoke |
| W8 (Cross-system integration) | Integration | BLOCKING | `tests/integration/weapons/integration_test.gd` |

### QA Notes

- **Tuning values are PROVISIONAL** until Sprint 1 Week 3-4 playtest. AC values that depend on tuning (5-hits-to-kill, headshot 2-shot-kill, banana 9-headshots-survive) are tested against the *current* tuning at execution time. If tuning changes, ACs revalidate.
- **Banana corpse-impulse exception (AC-CE-09)**: this is a deliberate divergence from Combat's AC-EC-01 corpse-suppression rule, justified by banana's knockback-first identity. Documented in E15.
- **Two new audio assets needed**: `weap_banana_hit` and `weap_banana_slip`. Until they are sourced, ACs that depend on them (AC-VA-01, AC-VA-03) cannot be validated end-to-end. Tests can use placeholder audio for development.
- **Provisional VFX contracts**: AC-VA references `VFX.spawn_impact_star` and `VFX.spawn_explosion`. VFX GDD is not authored — these signatures are Combat-defined provisional. When VFX GDD lands, revisit ACs and adjust if signatures changed.

## Open Questions

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-WPN-01 | Are the locked numerical values (Mocio 20/700, Slingshot 25/900, Bomb 100/2400, Banana 3/1600) actually right? Derived on paper. Only playtest confirms. | game-designer + playtest | Sprint 1 Week 3-4 prototype playtest. Tune by ear and feel. Mark final values "POST-PLAYTEST FINAL" in Tuning Knobs section. | Sprint 1 Week 3-4 |
| OQ-WPN-02 | Is the bomb one-shot at center (D_max=100) too punishing in playtest? Players may complain about "no counter-play" if the 1.2s fuse window is too tight. | game-designer + playtest | If 3+ players in a single session report "I couldn't escape" → reduce D_max to 80 OR raise fuse_delay to 1.5s. Decide one or the other, not both (would over-correct). | Sprint 1 Week 4 |
| OQ-WPN-03 | Is the Slingshot AMMO_MAX=3 right? Could be 1 (extreme tension) or 5 (more forgiving) or unlimited (the V1 path). | game-designer + playtest | Default 3; A/B test 1 vs 3 vs 5 in MVP playtest if pacing feels off. | Sprint 1 Week 3 |
| OQ-WPN-04 | Banana slip event: should it use deterministic random direction (seeded for replay-fairness, per W-F6) or true random per-trigger? | gameplay-programmer + game-designer | Default deterministic per W-F6 (seeded by `frame_index XOR hash(peel_position)` — global `hash()`, Vector2 has no `.hash()` method) — replay-stable. If playtest shows the predictable direction is exploitable, switch to true random. | Sprint 1 Week 4 |
| OQ-WPN-05 | The 0.5s pickup immunity (AC-WL-03): is it noticeable / annoying? Players who genuinely want to swap might experience the 0.5s as "the game ignored my pickup." | game-designer + playtest | Default 0.5s. Reduce to 0.3s if players report the immunity is felt; raise to 0.7s only if accidental drops are observed. | Sprint 1 Week 3 |
| OQ-WPN-06 | Rarity weights (50/35/15) — too many bombs? too few? | game-designer + playtest | Default 50/35/15. Track per-match: bombs per round average; ideal is 0.5-1.0 bombs per round. Adjust weights if the average drifts outside [0.4, 1.2]. | Sprint 1 Week 4 |
| OQ-WPN-07 | Should there be a 5th MVP weapon to expand the 4-quadrant spectrum? E.g., a slow-fire melee (hammer with longer cooldown but more knockback) for Pillar 2 variety. | creative-director + producer | Out of MVP scope. Flag for V1. The 4 weapons cover the 4 mechanical quadrants; a 5th would compete with one of the existing 4 unless it's qualitatively different. | V1 design |
| OQ-WPN-08 | Slingshot aim animation: hold-to-aim with 50% movement penalty (per Rule 5). Is the penalty too punishing? Stick Fight has fast aim with no penalty. | game-designer + playtest | Default 50%. If aim feels "stuck," raise to 70% (less penalty). If slingshot users dominate, drop to 30% (more penalty). The penalty IS the slingshot's character — don't remove entirely. | Sprint 1 Week 3 |
| OQ-WPN-09 | Banana base_damage = 3 HP: low enough that the HP bar tick is barely visible. Does the player register that the hit "happened" via damage feedback, or is the knockback alone sufficient? | game-designer + sound-designer | Default 3. If playtest shows hits "feel weightless" via HP bar alone, raise to 5 (still rispetta <10 hits via headshot at 5×2.5=13, 8 hits to kill — borderline acceptable). | Sprint 1 Week 4 |
| OQ-WPN-10 | The 4-pixel transparent border + wobble shader interaction: weapons sprites at high `wobble_intensity` (e.g., during a hit's spike at 2.7+) — do their outlines hold? | technical-artist + art-director | Inspect during prototype build. Verify per Crayon Wobble Shader GDD Edge Cases. If outlines bleed or tear, raise the border to 6px for weapon sprites specifically. | Sprint 1 Week 1 |
| OQ-WPN-11 | What are the 2 NEW banana SFX (`weap_banana_hit`, `weap_banana_slip`) — sourced or composed? | sound-designer | Default: source from royalty-free libraries (Freesound, OpenGameArt). Search terms: "cartoon doink," "comedy boing single hit," "slip whoosh comedic," "rubber bonk." If nothing fits, escalate to brief commission. | Sprint 1 Week 1 (asset sourcing) |
| OQ-WPN-12 | Drop-on-death halo: per Rule 9, mid-round dropped weapons do NOT get a halo (only round-start spawns get halos). Is this readable? Players may not see a dropped weapon mid-chaos. | art-director + playtest | Default no-halo. If 3+ players miss dropped weapons in playtest, escalate: dropped weapons DO get a temporary halo (e.g., 5s duration after drop) to signal "newly available." | Sprint 1 Week 4 |
