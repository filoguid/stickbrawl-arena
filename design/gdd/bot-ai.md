# Bot AI

> **Status**: In Design (first draft)
> **Author**: Francesco Guidieri + game-designer (orchestrator)
> **Last Updated**: 2026-07-16
> **Implements Pillar**: Caos Leggibile (Pillar 1) — primary (a bot's decisions must read as intentional, not glitchy); Round Veloci, Decisioni Grosse (Pillar 3) — supporting (bots contribute to the felt rhythm of match decisions); Le Armi Sono il Dramma (Pillar 2) — supporting (bots must express each weapon's personality through how they use it)
> **System Layer**: Feature
> **Priority Tier**: MVP
> **Risk Flag**: **HIGH-RISK** (systems-index #16) — "must feel human, not braindead / aimbot"

## Overview

**Bot AI** is the decision layer driving the 3 non-player stickmen in every match. It reads the same world state a human would (positions, HP, held weapons, the danger zone) and produces exactly two kinds of output, both funneled through the SAME interfaces the player uses — never a shortcut, never a Combat API call: (1) a per-physics-frame `input_vector: Vector2` consumed by Movement via `bot_ai.compute_intent_vector(stickman)` (Movement Rule 8), and (2) occasional weapon-trigger calls (`swing_start()` / `fire()` / `throw()`) consumed by the currently-held Weapon exactly as Input would trigger them (Weapons GDD Interactions table; Combat's Bidirectional note confirms Bot AI never touches Combat directly). Internally, Bot AI runs a **4-state priority/utility state machine** — `SEEK_WEAPON`, `ENGAGE`, `REPOSITION`, `FLEE_ZONE` — re-evaluated on a coarse **decision cadence** (not every physics frame), with a **reaction delay** gating how fast a bot responds to new stimuli and a small **aim-error cone** applied to fired/thrown directions. These three imperfections (cadence, delay, error) are the entire "not an aimbot" specification — there is no hidden difficulty tuning knob beyond them in MVP (single difficulty tier). The system's most important ruling is the **anti-always-advance behavior mix** (Rule 6): bots must not be pure chasers. Movement's measured chase-absorption effect (E16) means a stickman that is always steering toward its target absorbs 30–40% less knockback than an idle one — if Bot AI's default behavior were "always close distance," bots would be both more aggressive AND harder to knock back, an unfun dominant strategy. Bot AI resolves this by design: each weapon gets an explicit approach/hold/strafe/back-off/reposition mix instead of a single "walk at the enemy" rule, and ranged weapons (Slingshot, Bomb, Banana) naturally punish chargers through range and movement penalties already locked in weapons.md.

## Player Fantasy

### Player Engagement: Indirect (opposition, not control)

The player never touches Bot AI directly — they feel it entirely through the 3 bots' behavior: whether a mop-bot commits too hard, whether a slingshot-bot snipes and retreats, whether a bomb-bot lobs one and scrambles clear of its own blast. The bots ARE the opposition; their legibility and imperfection are the whole experience.

### Anchor Fantasy

> **"You're not fighting a script. You're fighting three people having a slightly worse day than you."**

A good bot in Stickbrawl Arena is not a perfect tactician and not a random punching bag — it's a competent-but-fallible opponent. It hesitates for a beat before reacting to a surprise. It sometimes backs off when it should press. It occasionally eats a hit it could have dodged because it committed to aiming a beat too long. None of this reads as broken; all of it reads as "almost got it right," which is exactly the target feeling. The moment a bot reads as a wall-hugging turret with perfect tracking (aimbot) or as a stickman that just walks in a straight line into every hazard (braindead), the system has failed its one job.

### Pillar Anchor

- **Pillar 1 (Caos Leggibile) — primary**: a bot's action must always be explainable after the fact — "it backed off because it was reloading," "it charged because I was in mop range," never "it did something inexplicable." The state machine (Rule 2) exists specifically so that bot behavior maps to a small, nameable set of readable intents.
- **Pillar 3 (Round Veloci, Decisioni Grosse) — supporting**: the coarse decision cadence (Rule 3) gives bots a felt rhythm of commitment rather than frame-perfect twitchiness — every ~0.6s a bot "decides something," echoing (at combat speed) the same "decisions that matter, not dead air" philosophy the pillar asks of the player.
- **Pillar 2 (Le Armi Sono il Dramma) — supporting**: each weapon's bot usage envelope (Rule 7) is written to make the bot embody that weapon's personality — the mop-bot is eager and close, the slingshot-bot is patient and self-preserving, the bomb-bot is reckless-but-not-suicidal, the banana-bot harasses and denies space.

### Design Test

> **"After watching a bot lose a fight, can the player say why in one sentence that isn't 'the AI is dumb' or 'the AI is unbeatable'?"**

Acceptable answers: "it reloaded at the wrong moment," "it backed into a wall while repositioning," "it went for the weapon instead of finishing me off." Unacceptable answers: "it just walked into my sword over and over" (braindead) or "it dodged every single shot and never missed" (aimbot). If playtest observers can't produce an acceptable answer, the behavior mix or the imperfection knobs (Rule 4/10) need retuning, not a rewrite of the state machine.

## Detailed Design

### Core Rules

**Rule 1 — Architecture: Priority/Utility State Machine, NOT a Behavior Tree (MVP recommendation)**

Bot AI uses a **4-state priority/utility state machine** rather than a behavior tree for MVP scope. Reasoning:

- The decision space is genuinely small: 4 top-level states, each with at most 2-4 sub-modes (Rule 2), and per-weapon engagement envelopes that are lookup tables (Rule 7), not branching trees. A behavior tree's composability (selectors, sequences, decorators) buys nothing here that a priority-ordered `if/elif` resolver evaluated once per decision tick doesn't already give.
- A flat priority/utility resolver is a **pure function of world-state snapshot → decision**, which makes it trivially unit-testable without a running scene (feed a canned snapshot, assert the returned state — see Acceptance Criteria H1). A behavior tree's node-traversal semantics are harder to snapshot-test deterministically and add indirection for no MVP benefit.
- The single-difficulty-tier MVP (Rule 12) doesn't need a behavior tree's main selling point — swappable sub-trees per archetype/difficulty. That need is explicitly deferred to V1 (Open Questions).

**This is a recommendation, not an implementation.** It is written here so the architecture phase can promote it directly into an ADR (`docs/architecture/adr-000X-bot-ai-state-machine.md`) rather than re-litigating the behavior-tree-vs-FSM question from scratch. If V1's difficulty tiers or richer tactics later demand composability a behavior tree provides, that is an explicit, documented architecture change — not a silent scope creep in MVP.

**Rule 2 — The Four States (priority order)**

Bot AI's top-level state is exactly one of:

| State | Meaning | Priority |
|---|---|---|
| `FLEE_ZONE` | Current position is unsafe relative to the danger zone; survival overrides everything else | 1 (highest) |
| `SEEK_WEAPON` | `held_weapon == null` (unarmed); travel to the nearest reachable, unclaimed weapon ring | 2 |
| `ENGAGE` | Armed, has a valid target, and the per-weapon envelope (Rule 7) says "close distance and/or attack now" | 3 |
| `REPOSITION` | Armed, has a valid target, but the per-weapon envelope says "create separation / hold off / retreat to reset the engagement" | 3 (tied with ENGAGE — see below) |

`ENGAGE` and `REPOSITION` are **not** resolved by simple priority — they are two faces of the same "armed with a target" situation, and which one is active is decided by the per-weapon engagement function (Rule 7), not by a fixed ordering. `FLEE_ZONE` and `SEEK_WEAPON` outrank both whenever their entry condition is true.

**Transition table**:

| From | To | Condition |
|---|---|---|
| any | `FLEE_ZONE` | `DangerZone.is_position_safe(bot.global_position) == false` (Rule 9), gated by Rule 4's reaction delay |
| `FLEE_ZONE` | re-evaluate | position becomes safe again — re-enter the normal priority resolution next decision tick |
| any (armed=false) | `SEEK_WEAPON` | `held_weapon == null` — fires immediately on the state read (no reaction delay; "I have no weapon" isn't a surprise stimulus, it's a persistent fact) |
| `SEEK_WEAPON` | `ENGAGE` or `REPOSITION` | pickup succeeds (`held_weapon != null`) — resolved by Rule 7 on the very next decision tick |
| any (armed=true, target exists) | `ENGAGE` or `REPOSITION` | resolved every decision tick by the per-weapon envelope function (Rule 7 / BAI-F2) |
| `ENGAGE` / `REPOSITION` | `SEEK_WEAPON` | `held_weapon` becomes null (consumed, dropped, or invalidated — Weapons E18) |
| armed=true, no valid target | `REPOSITION` (kind = `WANDER`) | degenerate case — see Edge Case E1 |

**Rule 3 — Decision Cadence: a Two-Speed Loop**

Bot AI runs at **two different rates**, deliberately decoupled:

1. **Per-physics-frame (60 Hz)**: `compute_intent_vector(stickman)` is called by Movement every `_physics_process`. This function does **no decision-making** — it is a cheap read of whatever the last decision tick already decided (current state, current movement target/direction, current speed scalar) and returns a clamped `Vector2` in `[-1, 1]²`. This keeps Movement's per-frame budget (AC-M-P02, ≤0.05ms) safe from Bot AI cost.
2. **Decision tick, every `BOT_DECISION_INTERVAL` (default 0.6s, range 0.4–1.0s)**: the actual state-machine resolution (Rule 2), target re-selection (Rule 5), engagement-envelope evaluation (Rule 7), and aim-direction resampling (Rule 10) happen here. This is the "big decision" cadence — intentionally coarse so bots commit to a choice and follow through on it for a readable span of time rather than twitching every frame. It is the combat-speed echo of Pillar 3's "a decision every ~10 seconds" philosophy, scaled down to the tempo combat actually requires.

All Bot AI timers (`BOT_DECISION_INTERVAL`, `BOT_REACTION_DELAY`, per-state dwell timers) use **scaled time** (`Engine.time_scale`-aware), matching the convention already used by Weapons' bomb fuse and Combat's wobble spikes. Consequence: during the kill-shot freeze (`time_scale = 0.05`), bot decision-making slows proportionally — no bot gets a "free" full-speed decision during the cinematic freeze window.

**Rule 4 — Reaction Delay (the "not an aimbot" mechanism, part 1)**

A **new stimulus** does not commit a state transition instantly. A stimulus is one of: a new nearest-target emerges, the bot itself takes damage, its current target dies, the danger zone phase changes, or a weapon ring newly becomes the nearest available pickup. When a stimulus is detected:

1. The stimulus and its timestamp are recorded (`pending_stimulus`, `stimulus_t`).
2. The transition it implies is only **committed** once `elapsed_scaled_time >= BOT_REACTION_DELAY` (default 0.2s, range 0.15–0.35s) — see Formula BAI-F3.
3. Until committed, the bot continues executing its PREVIOUS decision. This is the mechanism that makes a bot look like it "noticed a beat late" rather than instant-flinching — the human-legible signature of a reaction, not a glitch.

**Exception (Edge Case E5)**: if the bot's CURRENT target becomes invalid (dies, or the reference is freed), the bot re-targets immediately, bypassing the delay — continuing to aim at a dead stickman is a worse, more obviously-broken read than a slightly-early re-target. The delay still applies to what the bot does WITH the new target (approach vs. hold vs. retreat).

**Rule 5 — Target Selection**

Every decision tick, Bot AI scores all other ALIVE stickmen (per `Movement.get_state() == ACTIVE`) and selects the lowest-scoring candidate (Formula BAI-F1):

- Primary key: distance (nearest wins).
- Tie-break: lowest current HP (an opportunistic "go for the wounded one" heuristic — reads as smart without needing real tactical modeling).
- Further tie-break: stable node order (deterministic, testable).

Target selection is **omniscient** — no vision cones, no fog of war, no line-of-sight check. This is an explicit, Locked MVP simplification (Tuning Knobs table): the player has no stealth mechanic to counter-play against anyway, so hidden-target modeling would add cost without adding a meaningful player-facing choice. Flagged for V1 reconsideration only if a stealth/positioning mechanic is ever added.

**Rule 6 — The Anti-Always-Advance Behavior Mix (GATE G6 ruling)**

> **This rule resolves systems-index GATE G6** (Movement E16 / weapons.md W-F3 knob-interactions note: chasing targets absorb 30–40% less knockback than idle ones — measured 21–26 px vs. ~35 px at J=700 — creating an "always-advance" risk if bots, or players copying bot behavior, learn that constant aggression is strictly dominant).

**Physics-side mitigation is forbidden** (Movement Rule 7 is locked — input is never suppressed, no stun state exists). The mitigation is therefore entirely a **behavior design ruling**, applied here:

1. **No weapon's bot logic is "always move toward the target."** Every per-weapon envelope (Rule 7) defines at least one condition under which the bot actively creates separation (`REPOSITION`) instead of closing distance, and the transition between `ENGAGE` and `REPOSITION` is gated by `BOT_MIN_STATE_DWELL` (default 0.4s, range 0.3–0.8s) so bots don't flicker between the two — they commit to a mode for a readable span, then reassess.
2. **Melee (Mocio) bots back off or strafe after every swing**, rather than immediately re-closing (Rule 7). This means a Mocio bot is not perpetually mid-chase — sometimes it is stationary or retreating, which is exactly when Movement's knockback envelope (E16) reads at FULL strength against it, restoring the counter-play value of landing a hit on an aggressive-looking opponent.
3. **Ranged weapons (Slingshot, Bomb, Banana) are the natural counter-pressure already locked in weapons.md** — Slingshot's aim/fire cadence and 900px range, Bomb's 480px throw range and self-blast risk, Banana's area-denial identity all reward bots (and players) who hold ground or retreat rather than close distance blindly. Bot AI's job is to make sure bots actually USE that range instead of walking into melee distance out of habit — Rule 7's engagement bands enforce this per weapon.
4. **Bots do not sprint into knockback range while already mid-flight from a hit.** A bot mid-knockback (`Movement.get_state()` still `ACTIVE` but `linear_velocity` far above `MOVE_SPEED`) has its decision tick's steering output naturally overridden by momentum anyway (Movement F3) — Bot AI does not fight this by trying to "correct" the ragdoll; `input_vector` continues to express the bot's chosen direction and lets Movement's physics do what it does for the player.

**Status**: resolved-by-design, **pending playtest tuning**. The specific engagement-band numbers in Rule 7 and the dwell timers above are PROVISIONAL (Tuning Knobs) — the ruling that bots must NOT be pure chasers is locked; the exact px/second thresholds that make the mix feel right are a playtest question, same as every other numeric knob in this project.

**Rule 7 — Per-Weapon Engagement Envelopes**

Each envelope defines, for the currently-held weapon, the distance-based decision function (BAI-F2) that resolves `ENGAGE` vs. `REPOSITION`, using the target's position **as sampled at the last decision tick** (not the current frame — see Rule 10) and a hysteresis band to prevent oscillation:

| Weapon | Approach when `d >` | Hold & attack when `d ≤` | Reposition trigger | Reposition behavior |
|---|---|---|---|---|
| **Mocio** | 150 + 20 px hysteresis (`weapon_mocio_reach_px` center-to-center per weapons.md Rule 4) | ≤ 150 px → call `swing_start(aim_dir)` (respects the weapon's own 0.45s cycle — Bot AI may call redundantly; Weapons ignores triggers during its own busy sub-state) | immediately after any swing completes | `BACK_OFF` (50%) or `STRAFE` perpendicular (50%) for `BOT_MOCIO_REPOSITION_DWELL` (default 0.3s, range 0.2–0.5s), THEN re-evaluate |
| **Slingshot** | > 500 px (outside sweet spot) | 250–500 px → call `fire(aim_dir)` (instant tap-fire — see Rule 11 note on the 0.0s-hold interpretation) | `d < 150 px` (Mocio-danger range while holding a ranged weapon) | `BACK_OFF` directly away from the target; `fire()` is still called if a shot was already committed this tick (an accepted "panic shot," E8) |
| **Bomb** | > 480 px (`weapon_bomb_max_throw_distance`) or `d <` self-safety margin | 200–480 px band → call `throw(aim_dir)` with lead prediction (BAI-F7) | immediately after throwing, OR `d <` `BOT_BOMB_SELF_SAFETY_MARGIN` (default 200 px = `aoe_radius` 160 + 40 px buffer) | `POST_THROW_RETREAT` directly away from the thrown target point for `BOT_BOMB_POST_THROW_RETREAT` (default 2.0s, range 1.5–2.5s — covers worst-case 1.0s flight + 1.2s fuse) |
| **Banana** | > 400 px | 100–400 px → call `throw(aim_dir)`, direct-aim OR lead-aim (BAI-F7 variant) depending on target's outward radial speed | none required (low self-risk, non-damaging) — bot may re-engage or reposition per the normal cadence immediately after throwing | `STRAFE` or continue `ENGAGE` at the discretion of the next decision tick |

All boundary numbers are **PROVISIONAL** (Tuning Knobs table) — the band SHAPE (approach / hold-and-attack / reposition-trigger, per weapon) is the locked design intent; the exact pixel thresholds are playtest-tunable.

**Rule 8 — Weapon Seeking (`SEEK_WEAPON`)**

An unarmed bot queries the Arena's active weapon rings (`Arena.get_weapon_spawn_points()`, per arena-map-loader.md) and:

1. Filters out rings already claimed (`used == true`, mirroring the prototype's `_nearest_ring` pattern) and, if the Danger Zone soft interface reports the ring's position as unsafe (Rule 9), deprioritizes (does not hard-exclude) it — see Edge Case E11.
2. Selects the nearest remaining ring by straight-line distance.
3. Steers toward it via `compute_intent_vector`, blending the direct vector with the nearest `SafeCorridorHint_*` (per arena-map-loader.md, exposed via `get_safe_corridor_hints()`) when the bot is within `BOT_CORRIDOR_WALL_PROXIMITY` (default 100 px, range 60–150) of a wall — Formula BAI-F5. This is a **soft** hint exactly as arena-map-loader.md documents it: Bot AI works without it (a bot ignoring corridor hints just hugs walls slightly more and paths slightly less efficiently — a cosmetic flaw, not a functional break).

Rarity is **not** a factor in ring selection for MVP — bots go to the nearest ring, full stop, matching the prototype baseline. (Flagged as a V1 candidate in Open Questions — rarity-aware pathing is a reasonable smartness upgrade but is not required to satisfy "not braindead" and adds tuning surface the MVP doesn't need.)

**Rule 9 — Danger Zone Awareness (`FLEE_ZONE`), minimal soft interface**

The Danger Zone GDD (system #15) is being authored concurrently and does not exist yet. Bot AI defines the **minimal interface it needs**, to be cross-checked when that GDD lands:

```
DangerZone.is_position_safe(pos: Vector2) -> bool   # true if pos is inside the current safe boundary
DangerZone.get_phase() -> StringName                 # {"SAFE","WARNING","CLOSING","LETHAL"}, mirrors RSM's rsm_danger_zone_phase_schedule states
```

Bot AI's poll is **soft and infrequent** — checked once per decision tick (Rule 3), not per physics frame:

- `SAFE` phase: `FLEE_ZONE` never triggers.
- Any phase, `is_position_safe(bot.global_position) == false`: `FLEE_ZONE` triggers (gated by Rule 4's reaction delay), overriding every other state. Movement direction: toward `Arena.get_arena_center()` (already available now, per arena-map-loader.md Rule 5/Interactions — used as a safe fallback direction since Danger Zone's own "safe direction" accessor doesn't exist yet).
- `WARNING` phase, position currently safe: no override; `REPOSITION`'s `WANDER` fallback (used when no target is available) gets a mild bias toward the arena center as a soft "pre-read the shrink" nudge. No effect on `ENGAGE` — a bot mid-fight in a still-safe zone does not abandon combat early.
- `CLOSING` / `LETHAL` phase, position unsafe: `FLEE_ZONE` is a hard override, same as above.

**This is explicitly a provisional, minimal contract** — flagged in Open Questions and Dependencies for confirmation once `danger-zone.md` is authored. The two-method shape above is deliberately small so Danger Zone's author has maximum freedom in how phases/geometry are modeled internally.

**Rule 10 — Aim Imperfection (the "not an aimbot" mechanism, part 2)**

Two independent sources of imperfection apply to any fired/thrown direction (Slingshot, Bomb, Banana — Mocio's committed-swing arc already tolerates positional error per weapons.md Rule 4's 80° fan and doesn't need an extra error term):

1. **Stale target sampling**: the aim direction used at trigger time is computed from the target's position **as read at the start of the current decision tick**, not the current physics frame. A target that changes direction between decision ticks causes the bot's shot to trail — an emergent, cheap way to make bots imperfect trackers of moving targets without any extra "prediction skill" modeling (except where Rule 7 explicitly calls for lead prediction, BAI-F7, which is itself a simple linear extrapolation, not omniscient).
2. **Random aim-error cone**: `BOT_AIM_ERROR_DEG` (default ±8°, range ±5–15°) rotates the sampled aim direction by a uniformly random angle, resampled once per decision tick (Formula BAI-F4). This is the direct, tunable "how good is this bot's aim" knob.

**Rule 11 — Weapon Trigger Contract (never touches Combat)**

Bot AI calls **exactly the three method names weapons.md's Interactions table already commits to** — `swing_start()`, `fire()`, `throw()` — passing an aim direction: `weapon.swing_start(aim_dir)` (Mocio), `weapon.fire(aim_dir)` (Slingshot), `weapon.throw(aim_dir)` (Bomb, Banana — both share the generic throw verb per weapons.md's own naming). **Interpretation note (flagged for Weapons cross-check, Open Questions)**: Slingshot's `fire()` is read here as the **instant, 0.0s-hold tap-fire variant** weapons.md Rule 5 already allows ("minimum 0.0s — instant fire on tap-and-release"). Bot AI does not hold a charged aim — it always tap-fires, accepting whatever the resulting 1-frame (or near-zero) movement-penalty window costs. This keeps Bot AI's Weapons-facing contract to the exact 3 names already locked, with no new API invented.

Bot AI never calls `Combat.dispatch_hit(...)`, `Combat.dispatch_hit_aoe(...)`, or any Health & Damage method directly — the ONLY way a bot's action becomes a hit is by triggering a Weapon exactly as Input does, and Weapons/Combat take it from there. This mirrors combat-hit-detection.md's Bidirectional note precisely.

**Rule 12 — Single Difficulty Tier (MVP)**

All constants in this GDD (`BOT_REACTION_DELAY`, `BOT_DECISION_INTERVAL`, `BOT_AIM_ERROR_DEG`, every engagement-band number) are **fixed, global constants** shared by all 3 bots in MVP — there is no per-bot or per-tier variance. Per game-concept.md's MVP Definition: "4 stickmen in the arena — player + 3 AI bots at single difficulty, with basic behavior tree." V1's "3 bot tiers" (game-concept.md Scope Tiers) is explicitly deferred — when authored, it will most likely vary exactly these constants (tighter reaction delay, smaller aim-error cone, more aggressive engagement bands for a harder tier) rather than requiring a different architecture.

### States and Transitions

| State | Description | Entry trigger | Exit trigger |
|---|---|---|---|
| `SEEK_WEAPON` | Unarmed; steering toward nearest unclaimed ring, corridor-hint-biased near walls | `held_weapon == null` | Pickup succeeds → resolves to `ENGAGE`/`REPOSITION` next tick |
| `ENGAGE` | Armed, has target, per-weapon envelope says close/attack | Envelope function (BAI-F2), gated by `BOT_MIN_STATE_DWELL` | Envelope flips to `REPOSITION`, target lost, or weapon lost |
| `REPOSITION` | Armed, has target (or none — `WANDER` fallback), envelope says create separation / hold | Envelope function, post-attack triggers (Rule 7), or no valid target | Dwell timer expires and envelope re-evaluates to `ENGAGE`, or weapon/target lost |
| `FLEE_ZONE` | Position unsafe per Danger Zone; overrides all other states | `is_position_safe() == false`, gated by reaction delay | Position becomes safe again |

Sub-modes (not separate top-level states, tracked as an internal field):

- `ENGAGE.mode ∈ {APPROACH, HOLD_AND_ATTACK}`
- `REPOSITION.kind ∈ {BACK_OFF, STRAFE, POST_THROW_RETREAT, WANDER}`

### Interactions with Other Systems

| Other System | Direction | Interface | Notes |
|---|---|---|---|
| **Movement** (downstream — pulled FROM Bot AI) | Pull | `input_vector = bot_ai.compute_intent_vector(self)` per `_physics_process` (Movement Rule 8) | Movement's Bidirectional note requires Bot AI to appear as Hard upstream in Movement's deps — satisfied; this is the primary output contract. |
| **Movement** (upstream — Bot AI reads FROM it) | Pull | `Movement.get_state() -> {ACTIVE, DEAD}` for aliveness checks on self and all targets; direct reads of `global_position` / `linear_velocity` on every stickman's `RigidBody2D` for steering, distance, and lead-prediction (BAI-F7) | Genuinely bidirectional: Movement pulls `input_vector` FROM Bot AI every frame; Bot AI pulls position/velocity/state FROM Movement's node every decision tick. Both directions are Hard. |
| **Weapons** (downstream, hard — trigger calls) | Push | `weapon.swing_start(aim_dir)` / `weapon.fire(aim_dir)` / `weapon.throw(aim_dir)` on the currently-`held_weapon`, exactly as Input triggers them (weapons.md Interactions table) | Bot AI assumes the Weapon silently ignores redundant/mistimed calls while busy (mid-swing, reloading, etc.) — same assumption Input relies on. **Signature (`aim_dir: Vector2` parameter) is a provisional contract** — flagged in Open Questions. |
| **Weapons** (upstream, soft — reads) | Pull | `held_weapon` reference (null check drives `SEEK_WEAPON` vs `ENGAGE`/`REPOSITION`); weapon TYPE drives which engagement envelope (Rule 7) applies | Read-only. Bot AI never mutates weapon state directly. |
| **Combat / Hit Detection** | **None, by design** | Bot AI never calls `Combat.dispatch_hit*` or any H&D method | Mirrors combat-hit-detection.md's Bidirectional note exactly — the only path from a bot's decision to a hit is via the Weapon trigger. |
| **Arena / Map Loader** (upstream, hard for weapon-seeking; soft for corridor hints) | Pull | `get_weapon_spawn_points() -> Array[Marker2D]` (Rule 8); `get_safe_corridor_hints() -> Array[Vector2]` (soft, Rule 8); `get_arena_center() -> Vector2` (fallback flee direction, Rule 9) | Arena's own Interactions table already lists Bot AI as a soft/hard dependent on exactly these three accessors — bidirectional link pre-confirmed. |
| **Danger Zone** (upstream, soft — provisional) | Pull | `is_position_safe(pos) -> bool`; `get_phase() -> StringName` (Rule 9) | **Danger Zone GDD not yet authored.** This is the minimal contract Bot AI needs; must be cross-checked (and this note updated) once `danger-zone.md` lands. Kept intentionally small. |
| **Round State Machine** (upstream, soft) | Pull | Bot AI is active only while the round is in a "fighting" state (implied — RSM's `ROUND_INTRO` freeze already suppresses all `input_vector` reads via Movement per RSM's own contract) | No direct RSM dependency; Bot AI doesn't need to know the round state itself as long as Movement gates when `input_vector` is consumed. |
| **Stickman Spawning** (peer, hard composition — provisional) | Compose | Stickman Spawning (not yet authored) instantiates one `BotAiController` node/script per BOT stickman only (never on the player's stickman) at round start, wiring it as the `bot_ai` referenced by Movement Rule 8 | **Stickman Spawning GDD not yet authored — provisional contract**, same caveat every other system's deps table carries for this system. |

## Formulas

### Formula BAI-F1 — Target Selection

```
candidates = [s for s in all_stickmen if s != self and s.get_state() == ACTIVE]
score(s)   = (distance_to(s), s.current_hp, s.stable_index)   # lexicographic tuple compare
target     = argmin(candidates, key=score)
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Distance | `distance_to(s)` | float (px) | 0 – ~1470 (arena diagonal) | Euclidean distance, own position to candidate |
| Current HP | `s.current_hp` | int | 0–100 | Tie-break: lower HP preferred (opportunistic finish) |
| Stable index | `s.stable_index` | int | 0–3 | Final deterministic tie-break (scene-tree order) |

**Output**: exactly one target reference, or `null` if `candidates` is empty (Edge Case E1).

**Worked example**: bot at (400, 300); Player at (500, 300) HP 40; Bot B at (420, 300) HP 90. Distances: Player = 100, Bot B = 20. Bot B is nearer → target = Bot B, regardless of HP (distance is the primary key). If Bot B and the Player were equidistant (both at distance 100), HP tie-break selects Player (40 < 90).

### Formula BAI-F2 — Per-Weapon Engagement Band Decision (with hysteresis)

```
d = distance_to(target)                       # sampled at decision-tick start
if d > D_approach_far:
    mode = ENGAGE.APPROACH
elif d < D_reposition_near:
    mode = REPOSITION.BACK_OFF   # (or weapon-specific reposition kind, Rule 7)
else:
    mode = ENGAGE.HOLD_AND_ATTACK   # trigger the weapon
```

Where `D_approach_far` and `D_reposition_near` bracket a **hold-and-attack band**, and a **hysteresis margin** `H` (default 20 px, folded into `D_approach_far` in the Mocio row of Rule 7) is added to whichever bound the bot most recently crossed, so a target oscillating exactly at the boundary does not cause the bot to flicker mode every tick — the bot only re-crosses if the target moves `H` px past the bound it last exited.

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Current distance | `d` | float (px) | 0+ | To current target, sampled at decision tick |
| Approach threshold | `D_approach_far` | float (px) | weapon-specific (Rule 7 table) | Beyond this, close distance |
| Reposition threshold | `D_reposition_near` | float (px) | weapon-specific (Rule 7 table) | Below this, create separation |
| Hysteresis margin | `H` | float (px) | 10–40, default 20 | Prevents boundary flicker |

**Worked example (Mocio)**: `D_approach_far = 150 + 20 = 170`, `D_reposition_near` doesn't apply while unarmed-adjacent (Mocio has no "too close" retreat trigger — melee wants closeness); at `d = 180` → `APPROACH`; next tick `d = 145` → `165` is not exceeded going the other way relative to the 150 attack threshold, so at `d ≤ 150` → `HOLD_AND_ATTACK`, `swing_start()` fires.

**Boundary**: `d = 0` (perfectly overlapping capsules) → still `HOLD_AND_ATTACK`/attack band for all weapons except Bomb, where `d = 0` is BELOW `D_reposition_near` (self-safety margin) and forces `REPOSITION` instead — never throw a bomb at your own feet by accident (E4 in weapons.md documents the human player CAN do this; Bot AI is specifically designed not to).

### Formula BAI-F3 — Reaction-Delayed Transition Gate

```
commit(t) = (t - stimulus_t) >= BOT_REACTION_DELAY
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Current scaled time | `t` | float (s) | 0+ | `Engine.time_scale`-aware |
| Stimulus timestamp | `stimulus_t` | float (s) | 0+ | When the new-target/new-threat/zone-change was first detected |
| Reaction delay | `BOT_REACTION_DELAY` | float (s) | 0.15–0.35, default 0.2 | Human-like perception lag |

**Output**: boolean gate. Until true, the bot continues its previous decision.

**Worked example**: a new nearest-target emerges at `t = 10.0s` (stimulus_t = 10.0). At `t = 10.15s`, `commit = false` (0.15 < 0.2) — bot still pursuing its old plan. At `t = 10.2s`, `commit = true` — the new target's engagement decision is now evaluated.

**Boundary**: multiple stimuli arriving within the same delay window collapse to the LATEST `stimulus_t` (a second surprise resets the clock) — prevents a bot from committing to a stale reaction to the first of two rapid-fire stimuli.

### Formula BAI-F4 — Aim Error Application

```
raw_dir   = (target_pos_at_tick_start - self_pos_at_tick_start).normalized()
error_rad = randf_range(-BOT_AIM_ERROR_DEG, BOT_AIM_ERROR_DEG) * (PI / 180.0)
aim_dir   = raw_dir.rotated(error_rad)
```

Resampled once per decision tick (not per physics frame), using a per-bot seeded RNG for determinism across replays (mirrors the Weapons/Combat convention of frame- or hash-seeded RNG for reproducibility).

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Raw direction | `raw_dir` | Vector2 (unit) | unit vector | Toward target, sampled at tick start |
| Aim error | `BOT_AIM_ERROR_DEG` | float (degrees) | 5–15, default 8 | Half-width of the random rotation cone |
| Final aim | `aim_dir` | Vector2 (unit) | unit vector | Passed to `swing_start`/`fire`/`throw` |

**Output range**: `aim_dir` deviates from `raw_dir` by at most `BOT_AIM_ERROR_DEG` in either rotational direction, uniformly distributed.

**Worked example**: target directly East (`raw_dir = (1, 0)`), `BOT_AIM_ERROR_DEG = 8`, roll = `+5.3°` → `aim_dir ≈ (0.995, 0.092)`, a slight downward miss on a distant target (translates to several pixels of lateral offset at range — enough to occasionally whiff a Slingshot shot at 900px, matching Rule 10's intent).

### Formula BAI-F5 — `compute_intent_vector` Composition (Movement output)

```
direct_dir    = (movement_target_pos - self_pos).normalized()   # cached from last decision tick
wall_dist     = distance_to_nearest_wall(self_pos)               # cheap, arena bounds are axis-aligned
corridor_w    = clamp(1.0 - wall_dist / BOT_CORRIDOR_WALL_PROXIMITY, 0.0, 1.0) * BOT_CORRIDOR_BLEND_WEIGHT_MAX
blended_dir   = (direct_dir * (1 - corridor_w) + nearest_corridor_hint * corridor_w).normalized()
input_vector  = blended_dir * speed_scalar     # speed_scalar = 0.0 while HOLD_AND_ATTACK (stand and swing/aim), else 1.0
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Movement target | `movement_target_pos` | Vector2 | arena bounds | Cached at last decision tick — the ring, the target, the retreat point, or the arena center |
| Wall proximity threshold | `BOT_CORRIDOR_WALL_PROXIMITY` | float (px) | 60–150, default 100 | Distance from a wall at which corridor-hint blending starts |
| Max blend weight | `BOT_CORRIDOR_BLEND_WEIGHT_MAX` | float [0,1] | 0.3–0.6, default 0.5 | How much the corridor hint can override the direct vector at `wall_dist = 0` |
| Speed scalar | `speed_scalar` | float [0,1] | {0.0, 1.0} | 0 while standing to attack/aim (Mocio hold, Slingshot fire), else full input magnitude |

**Output range**: `input_vector` magnitude ∈ [0, 1] (Movement Rule 8's contract). Called every physics frame; performs no allocation, no per-frame decision logic (only vector arithmetic on cached values) — satisfies the same "no per-frame allocations in hot path" discipline Movement's AC-M-P03 requires of its own callers.

**Worked example**: bot at (50, 300) (10 px from the west wall at x=0, given the ~60px capsule radius contributes to effective clearance), heading toward a target at (700, 300) — `direct_dir = (1, 0)`. `wall_dist ≈ 10`, `corridor_w = clamp(1 - 10/100, 0, 1) * 0.5 = 0.45`. If `SafeCorridorHint_W = (1, 0)` (already pointing inward/east), `blended_dir ≈ (1, 0)` — no visible change (hint agrees with direct path). If the hint instead pointed diagonally inward (e.g., `(0.7, 0.7)`, biasing away from a hazard near the wall), `blended_dir` skews accordingly, nudging the bot off the wall.

### Formula BAI-F6 — Danger Zone Flee Check

```
flee_now = NOT DangerZone.is_position_safe(bot.global_position)
```

Polled once per decision tick (Rule 9). Deliberately the simplest possible formula — a hard binary check, no lookahead/prediction, because the Danger Zone GDD does not exist yet and Bot AI should not assume geometry or timing details that system hasn't locked. **Flagged for revision** once `danger-zone.md` lands with a richer interface (e.g., a lookahead check using `get_phase()` and shrink-rate to flee BEFORE the boundary reaches the bot, not just after).

### Formula BAI-F7 — Bomb / Banana Throw Lead Prediction

```
flight_time    = distance_to(target) / throw_speed        # weapon_bomb_throw_speed=480 or weapon_banana_throw_speed=400
target_vel_est = (target_pos_at_tick - target_pos_at_prev_tick) / BOT_DECISION_INTERVAL
predicted_pos  = target_pos_at_tick + target_vel_est * flight_time
aim_dir        = (predicted_pos - self_pos).normalized().rotated(aim_error)   # BAI-F4 still applies
```

**Bomb self-safety gate (Rule 7)**: throw is only attempted if `distance_to(predicted_landing_point relative to self_pos) >= BOT_BOMB_SELF_SAFETY_MARGIN` (200 px default) — otherwise the decision resolves to `REPOSITION` instead of `ENGAGE.HOLD_AND_ATTACK` for that tick.

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Flight time estimate | `flight_time` | float (s) | 0 – ~1.0 (Bomb) / ~1.6 (Banana, though engage band caps it lower) | Straight-line time to reach the target's current position at the weapon's fixed throw speed |
| Target velocity estimate | `target_vel_est` | Vector2 (px/s) | unbounded, typically ≤ ~600 (target mid-knockback) | Two-sample finite difference across one decision interval — coarse, not a Kalman filter |
| Predicted position | `predicted_pos` | Vector2 | arena bounds (unclamped — may predict outside walls) | Simple linear extrapolation; NOT clamped to arena bounds (a target that would run through a wall is mispredicted — acceptable, produces an occasional harmless miss) |

**Output**: an aim direction, still subject to BAI-F4's random error cone on top of the prediction.

**Worked example (Bomb)**: target at (600, 300) at the previous tick, (640, 300) at the current tick (0.6s later) → `target_vel_est = (40/0.6, 0) ≈ (66.7, 0)` px/s. Bot at (300, 300), `distance_to(target) = 340` px → `flight_time = 340/480 ≈ 0.708s`. `predicted_pos ≈ (640 + 66.7*0.708, 300) ≈ (687, 300)`. Self-safety check: predicted landing is 387 px from the bot (≥ 200 px margin) → throw proceeds.

**Boundary**: `target_vel_est` sampled once from a single previous tick is noisy for a target that just changed direction — this is intentional imperfection (Rule 10), not a bug; a "perfect" Kalman-filtered prediction would read as aimbot-adjacent and is explicitly out of scope.

## Edge Cases

### E1 — No other alive stickmen (bot is the last one standing, or momentarily has no target)

If `candidates` (BAI-F1) is empty, `target = null`. Bot AI sets `input_vector = Vector2.ZERO` (matches the prototype's dumb-chaser stand-in behavior for this specific case, which was already correct) and top-level state resolves to `REPOSITION.WANDER` with no movement — the round is ending regardless (Round State Machine detects the win condition via H&D's `died` signal chain, not via Bot AI). No special handling needed.

### E2 — No weapon rings available (all claimed) while unarmed

`Arena.get_weapon_spawn_points()` returns markers, but Bot AI's ring-availability filter (Rule 8) may find all of them claimed in the same decision tick (e.g., 3 bots + player all converge and pick up simultaneously). Fallback: `REPOSITION.WANDER` toward `Arena.get_arena_center()` until the next decision tick re-checks ring availability (a newly-dropped weapon from a death, or a ring becoming re-available, will be picked up on the following tick).

### E3 — Two bots target the same weapon ring simultaneously

No special handling required — this is Weapons' own race condition (weapons.md E8: first `Area2D.body_entered` signal wins via a `picked_up` flag). The losing bot simply remains unarmed; its next decision tick re-runs Rule 8 and picks whatever is nearest at that point (likely a different ring, since the one it lost is now claimed).

### E4 — Bot unknowingly picks up an already-ticking dropped bomb (hot-potato)

Per weapons.md Rule 9, a bomb dropped by a dying holder lands instantly with its fuse already counting. Bot AI's `SEEK_WEAPON` (Rule 8) has no way to detect a ring's "this is a live bomb, not a fresh spawn" state at range — Weapons does not expose a fuse-remaining query, and adding one only for Bot AI's benefit would grant bots information a player doesn't have (violating the flat-information design the omniscient-targeting Locked note already accepts a DIFFERENT trade-off for — targeting is omniscient because there's no stealth mechanic to protect; fuse-state omniscience would be a genuinely unfair asymmetry against the player). **Accepted as intentional chaos**: a bot can and will occasionally grab a hot potato and detonate itself shortly after, exactly like a player could. This is desired emergent drama (weapons.md Rule 9's own "unauthored scenario" framing), not a defect.

### E5 — Cached target becomes invalid mid-decision-interval (dies or is freed)

Bot AI validates `is_instance_valid(target) and target.get_state() == ACTIVE` every PHYSICS FRAME (cheap check), not just at decision ticks. If invalid, the bot re-targets **immediately** (bypassing Rule 4's reaction delay — per Rule 4's exception) rather than continuing to aim/steer at a stickman that no longer exists in a valid state, which would read as an obvious bug rather than a human reaction beat.

### E6 — `held_weapon` reference becomes invalid (weapon node freed)

Weapons E18 already guards this on the Weapons side (`is_instance_valid` check clears the reference to null). Bot AI reads `held_weapon` fresh every decision tick with no defensive logic of its own needed — a cleared reference naturally routes the bot to `SEEK_WEAPON` next tick (Rule 2's transition table).

### E7 — All 3 bots simultaneously enter `FLEE_ZONE` and converge on the arena center

Acceptable, even desirable, chaos. Movement's physics resolves the resulting pile-up via normal stickman-to-stickman collision (bounce, `physics_material.bounce = 0.2`) — matches Pillar 1's "physics chaos as native, not engine glitch" framing. Bot AI does not add separation/flocking behavior to prevent this in MVP (flagged as a V1 nice-to-have in Open Questions, not required).

### E8 — Slingshot bot forced to fire while a melee threat closes in mid-tap (panic shot)

Because Bot AI's `fire()` call is interpreted as an instant, same-tick tap-fire (Rule 11), there is no multi-second held-aim window for a threat to interrupt in the way a player's held aim could be interrupted. The residual case — a new melee threat detected in the SAME decision tick a fire was already committed — still fires (the call already happened this tick) and then immediately transitions to `REPOSITION.BACK_OFF` on the following tick per Rule 7's Slingshot abort trigger. Ammo is spent regardless of whether the shot connects — an accepted, human-like "took the shot anyway while backing up" read.

### E9 — Decision cadence and reaction delay under browser tab throttling / kill-shot freeze

All Bot AI timers use scaled time (Rule 3), so they slow proportionally during the kill-shot freeze exactly like Weapons' bomb fuse — no bot makes a decision "for free" during the cinematic freeze. Under browser background-tab throttling (per Movement E10 / RSM's auto-pause), the whole physics step (and therefore Bot AI's decision ticks, which are driven by the same scaled-time clock) pauses along with everything else — no special handling needed.

### E10 — Bot AI never targets corpses

`Movement.get_state() == ACTIVE` is the filter in BAI-F1 — a dead stickman (`DEAD` state) is never a candidate. Combat's corpse-hit-suppression rules (AC-EC-01) are therefore never exercised by Bot AI's own targeting; a bot could still accidentally HIT a corpse with an AOE/thrown weapon aimed at a live target standing near one (Weapons E15/E16 already document that interaction), but it never deliberately aims AT a corpse.

### E11 — `SEEK_WEAPON`'s target ring sits inside an unsafe danger-zone position

Rule 8/9's soft filter deprioritizes (does not hard-exclude) unsafe rings when selecting a weapon-seeking target. In the common case, if the bot's OWN position is also unsafe, `FLEE_ZONE`'s higher priority (Rule 2) already overrides `SEEK_WEAPON` before ring selection even runs. The residual case — the ring is unsafe but the bot's current position is still safe (the shrinking boundary hasn't reached the bot yet, only the ring) — the bot may briefly enter an unsafe area to grab the weapon. Accepted risk/reward, matching how a human player would weigh "worth it" loot decisions near the closing zone (Pillar 3).

### E12 — Bomb-holding bot forced into `FLEE_ZONE` while carrying an unthrown bomb

No special handling needed. Per weapons.md Rule 6, the bomb is INERT while held — the fuse does not count down. A bot fleeing the zone with an unthrown bomb is completely safe; if it dies while fleeing (e.g., caught by the zone's DoT), the hot-potato drop (Weapons Rule 2) triggers normally at the death position. This is a non-issue by construction of Weapons' own design, documented here only for completeness.

## Dependencies

### Upstream (this system depends on)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Movement** | Hard | `Movement.get_state() -> {ACTIVE, DEAD}`; direct reads of `global_position` / `linear_velocity` on every stickman's `RigidBody2D` | Required for target selection (E1/E10), distance calculations (all engagement formulas), and lead prediction (BAI-F7). |
| **Weapons** | Hard | Reads `held_weapon` reference and its type; calls `swing_start(aim_dir)` / `fire(aim_dir)` / `throw(aim_dir)` | Same 3-method contract weapons.md already commits to for Bot AI. `aim_dir` parameter is a provisional signature (Open Questions). |
| **Arena / Map Loader** | Hard (weapon seeking) / Soft (corridor hints) | `get_weapon_spawn_points()`, `get_safe_corridor_hints()`, `get_arena_center()` | Arena's own Interactions table already lists Bot AI as a dependent on exactly these three — bidirectional link pre-confirmed, no update needed there. |
| **Danger Zone** | Soft, **provisional** | `is_position_safe(pos) -> bool`; `get_phase() -> StringName` | Danger Zone GDD not yet authored — this is the minimal contract Bot AI needs; MUST be cross-checked when that GDD lands. |
| **Round State Machine** | Soft, indirect | None directly — relies on Movement/Input's own gating of `input_vector` consumption during non-fighting round phases | No direct call in either direction. |

### Downstream (systems that depend on this one)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Movement** | Hard | `input_vector = bot_ai.compute_intent_vector(self)` per `_physics_process` | Movement's Bidirectional note requires this — satisfied (movement.md already lists Bot AI as Hard upstream, pending only this GDD's existence). |
| **Combat / Hit Detection** | None, indirect only | Bot AI's weapon triggers eventually reach Combat via Weapons — no direct call | combat-hit-detection.md's Bidirectional note already documents this indirection from Combat's side; confirmed here from Bot AI's side. |
| **Stickman Spawning** | Hard composition, **provisional** | Instantiates one `BotAiController` per BOT stickman (never the player's) at round start | Stickman Spawning GDD not yet authored — provisional contract, same caveat as every other system referencing it. |

### Shared Resources

- **`bot_ai: BotAiController`** — the per-stickman node/script Movement's `input_vector = bot_ai.compute_intent_vector(self)` line refers to. Composed onto each BOT stickman only (by Stickman Spawning, once authored); the player's stickman has no `bot_ai` reference — Input populates its `input_vector` instead (Movement Rule 8).
- **`BotAiController.compute_intent_vector(stickman: RigidBody2D) -> Vector2`** — the single public per-frame method Movement calls. Cheap, allocation-free (Formula BAI-F5), reads cached decision-tick state only.

### Cross-system constants (registry candidates)

*(Proposed — NOT written to `design/registry/entities.yaml` by this GDD; see the accompanying summary for the exact YAML snippets to review before merging.)*

- `bot_reaction_delay_s` = 0.2 (range 0.15–0.35)
- `bot_decision_interval_s` = 0.6 (range 0.4–1.0)
- `bot_min_state_dwell_s` = 0.4 (range 0.3–0.8)
- `bot_aim_error_deg` = 8 (range 5–15)
- `bot_approach_hysteresis_px` = 20 (range 10–40)
- `bot_mocio_reposition_dwell_s` = 0.3 (range 0.2–0.5)
- `bot_slingshot_engage_band_min_px` = 250
- `bot_slingshot_engage_band_max_px` = 500
- `bot_slingshot_abort_range_px` = 150
- `bot_bomb_engage_band_min_px` = 200
- `bot_bomb_self_safety_margin_px` = 200
- `bot_bomb_post_throw_retreat_s` = 2.0 (range 1.5–2.5)
- `bot_banana_engage_band_min_px` = 100
- `bot_banana_engage_band_max_px` = 400
- `bot_corridor_wall_proximity_px` = 100 (range 60–150)
- `bot_corridor_blend_weight_max` = 0.5 (range 0.3–0.6)

### Bidirectional Consistency Note

When the following GDDs are authored or revised, they must mention Bot AI in their dependencies:

- **Movement** ✅ already lists Bot AI as Hard upstream (Rule 8 / Dependencies) — satisfied by this GDD's existence, no further action needed.
- **Weapons** ✅ already lists Bot AI as Hard upstream (calls `swing_start`/`fire`/`throw`) and as bidirectional soft (Bot AI reads `held_weapon`) — satisfied, no further action needed.
- **Combat / Hit Detection** ✅ already lists Bot AI as indirect downstream via Weapons — satisfied, no further action needed.
- **Arena / Map Loader** ✅ already lists Bot AI as a soft dependent on `get_safe_corridor_hints()` and hard on `get_weapon_spawn_points()` — satisfied, no further action needed.
- **Danger Zone** (not yet authored): MUST list Bot AI as a soft dependent once written, and its author should cross-check the minimal `is_position_safe()` / `get_phase()` contract proposed in Rule 9 / BAI-F6 against whatever interface it actually ends up exposing.
- **Stickman Spawning** (not yet authored): MUST list Bot AI as a hard composition dependent — it is the system that will instantiate `BotAiController` on bot stickmen.
- **Round State Machine** (✅ authored): no update required — RSM has no direct interface with Bot AI (soft/indirect only, via Movement's input gating).

The systems-index already lists Bot AI's dependencies as Movement, Weapons, Combat, Arena — all four confirmed bidirectional above. ✓

## Tuning Knobs

All Bot AI values are **PROVISIONAL** until a playtest session with a working build — same disclaimer every other GDD in this project carries. The "feels human" target cannot be fully validated on paper.

### Cadence / imperfection knobs (feel, tune in playtest)

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| `BOT_REACTION_DELAY` | float (s) | **0.2** | 0.15–0.35 | <0.15: bots react so fast they read as aimbot-adjacent | >0.35: bots feel sluggish/braindead, miss obvious openings |
| `BOT_DECISION_INTERVAL` | float (s) | **0.6** | 0.4–1.0 | <0.4: bots twitch, feel erratic/jittery, harder to read (Pillar 1 risk) | >1.0: bots feel unresponsive, commit too long to bad decisions |
| `BOT_MIN_STATE_DWELL` | float (s) | **0.4** | 0.3–0.8 | <0.3: `ENGAGE`/`REPOSITION` flicker, unreadable | >0.8: bots feel stuck/indecisive |
| `BOT_AIM_ERROR_DEG` | float (deg) | **8** | 5–15 | <5: bots feel too precise (aimbot risk) at range | >15: bots miss even easy shots, feels braindead |

### Per-weapon engagement band knobs (curve, tune with Weapons)

| Knob | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|
| `BOT_MOCIO_REPOSITION_DWELL` | 0.3s | 0.2–0.5 | <0.2: barely reads as backing off, still feels chase-y (GATE G6 risk) | >0.5: mop-bots feel passive, rarely land hits |
| `BOT_SLINGSHOT_ENGAGE_BAND` [min,max] | [250, 500] | min 150–300 / max 400–700 | narrower band: slingshot-bots rarely find a valid shot window | wider band: slingshot-bots fire from awkward ranges, wastes ammo |
| `BOT_SLINGSHOT_ABORT_RANGE` | 150px | 100–200 | too low: bots let melee threats get uncomfortably close before backing off | too high: slingshot-bots retreat from non-threats, feel skittish |
| `BOT_BOMB_SELF_SAFETY_MARGIN` | 200px | 160–260 (must be ≥ `aoe_radius`=160) | below 160: bots can self-blast, feels careless/broken | too high: bomb-bots almost never throw, feels overly timid |
| `BOT_BOMB_POST_THROW_RETREAT` | 2.0s | 1.5–2.5 | too short: bots may still be in the blast radius when their own bomb detonates | too long: bomb-bots vanish from the fight for too long after every throw |
| `BOT_BANANA_ENGAGE_BAND` [min,max] | [100, 400] | min 50–150 / max 300–500 | narrower: banana-bots rarely throw | wider: banana-bots throw from silly ranges, wastes the item |

### Corridor / navigation knobs (feel, tune with Arena)

| Knob | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|
| `BOT_CORRIDOR_WALL_PROXIMITY` | 100px | 60–150 | bots hug walls more before correcting | bots correct away from walls too early, may look like they're avoiding open space unnecessarily |
| `BOT_CORRIDOR_BLEND_WEIGHT_MAX` | 0.5 | 0.3–0.6 | corridor hints barely influence movement, bots may get stuck in corners | direct-to-target vector gets overridden too much, bots path inefficiently even in open areas |

### Locked (not knobs — change requires GDD revision)

| Locked value | Value | Reason it is locked |
|---|---|---|
| Number of top-level states | 4 (`SEEK_WEAPON`/`ENGAGE`/`REPOSITION`/`FLEE_ZONE`) | Architecture decision (Rule 1); a 5th state or a behavior-tree rework is a GDD revision, not a tuning change. |
| Target selection model | Omniscient (no vision cones) | No stealth mechanic exists for the player to leverage against hidden bots — this is Locked as a deliberate MVP simplification, not a placeholder. |
| Difficulty tiers | 1 (MVP) | Per game-concept.md MVP Definition. V1 adds tiers by varying the constants above, not the architecture. |
| Weapon trigger method names | `swing_start()` / `fire()` / `throw()` | Locked by weapons.md's own Interactions table — Bot AI must not invent new API surface. |
| Combat API access | None — zero direct calls | Locked by combat-hit-detection.md's Bidirectional note. |

### Knob Interactions

- **`BOT_DECISION_INTERVAL` × `BOT_REACTION_DELAY`**: if `BOT_REACTION_DELAY` is ever raised close to or above `BOT_DECISION_INTERVAL`, a stimulus could be superseded by a NEWER stimulus before the first ever commits, making bots look unresponsive to everything. Keep `BOT_REACTION_DELAY < BOT_DECISION_INTERVAL` at all times (currently 0.2 < 0.6, comfortable margin).
- **`BOT_MOCIO_REPOSITION_DWELL` × Movement's chase-absorption envelope (E16)**: the whole point of this knob is to ensure Mocio bots are NOT mid-chase often enough that Movement's knockback envelope reads at full strength against them regularly (GATE G6). If raised too low, the dwell becomes cosmetic and the always-advance risk returns in practice even though the state machine technically supports `REPOSITION`.
- **`BOT_BOMB_SELF_SAFETY_MARGIN` × `weapon_bomb_aoe_radius` (160, Locked in weapons.md)**: the margin must always exceed the AOE radius by a comfortable buffer (currently 200 vs. 160 = 40px buffer). If Weapons ever changes `aoe_radius`, this margin must be re-derived.
- **`BOT_AIM_ERROR_DEG` × per-weapon range**: the same angular error produces more lateral miss distance at longer range (Slingshot's 900px max distance vs. Banana's 640px) — if Slingshot ever becomes the primary long-range poke weapon in V1 balance passes, `BOT_AIM_ERROR_DEG` may need a per-weapon override rather than a single global constant.

### Tuning Workflow

1. **Sprint N implementation** lands defaults from this GDD (after Danger Zone and Stickman Spawning are authored, since Bot AI composes onto stickmen and needs the zone interface to be real, not provisional).
2. **First playtest with bots active**: 5+ matches, record subjective notes per the Design Test ("could you explain why a bot did what it did?"). Adjust `BOT_REACTION_DELAY` and `BOT_DECISION_INTERVAL` first — these have the single biggest impact on the "human vs. robotic" read.
3. **Second pass**: tune per-weapon engagement bands against actual weapon feel (already playtested independently in weapons.md's own workflow) — confirm bots aren't leaving free damage on the table (too passive) or eating unnecessary hits (too aggressive, GATE G6 regression).
4. **Final pass**: lock `BOT_AIM_ERROR_DEG` and corridor-blend knobs last — these are the finest-grained "does this feel fair" dials and are best tuned once everything else is stable.

## Visual/Audio Requirements

### Visual

**Bot AI owns no visual elements of its own.** Every visible consequence of a bot's decision (movement, swing animation, projectile, wobble, wobble spike, camera shake) is already owned by Movement, Weapons, Combat, and the Crayon Wobble Shader — Bot AI only ever produces an `input_vector` or a weapon-trigger call, both of which are indistinguishable, downstream, from the player doing the same thing. This is intentional: a bot's "tell" should live entirely in ITS DECISIONS (readable per Pillar 1), never in a special bot-only visual effect that would break the shared-code-path principle (Movement Rule 8, Weapons/Combat's bidirectional notes).

**Optional debug-only overlay (not shipping, dev/tuning aid)**: during development, a debug build MAY render each bot's current top-level state (`SEEK_WEAPON`/`ENGAGE`/`REPOSITION`/`FLEE_ZONE`) as a small text label above its head, gated behind a debug flag and NEVER present in a release/Web export build. This is a tuning convenience, not a design requirement — flagged here so it doesn't get silently promoted into shipping UI later (see UI Requirements below).

### Audio

**Bot AI owns no audio events.** Every SFX a bot's action produces (swing whoosh, hit, fuse, explosion, slip) fires through the exact same Weapons/Combat/Movement audio contracts the player's actions use — there is no bot-specific sound.

## UI Requirements

This system has **no player-facing UI requirements**. Bot AI is invisible decision logic — it never touches a `Control` node, never owns a HUD element. The optional debug-state overlay described above (Visual/Audio Requirements) is explicitly NOT a UI requirement of this system; it must never ship and must never be confused with player-facing information.

**Negative UI requirement**: per Art Bible 3.4 (UI is stable, not wobbly) and Movement's own precedent, any future debug overlay for Bot AI state must live on a dedicated debug `CanvasLayer`, excluded from any release export, and must NOT receive the wobble shader.

## Acceptance Criteria

### H1 — State Machine & Decision Logic (Logic, BLOCKING)

Test location: `tests/unit/bot_ai/`

> **Harness note**: every criterion below is **[pure logic]** — a direct call against a snapshot of world state (mock stickman positions/HP/held-weapon/zone-safety), asserting the returned state/decision with no physics stepping required. This is exactly the payoff of Rule 1's architecture choice (a pure-function priority resolver over a behavior tree).

- **AC-BAI-F01 — Target selection: nearest wins** [pure logic]: GIVEN a bot at (0,0) with two ALIVE candidates at distance 100 and 50, WHEN BAI-F1 resolves, THEN the target is the distance-50 candidate.
- **AC-BAI-F02 — Target selection: HP tie-break** [pure logic]: GIVEN two candidates at IDENTICAL distance with HP 80 and HP 30, WHEN BAI-F1 resolves, THEN the target is the HP-30 candidate.
- **AC-BAI-F03 — Target selection: DEAD stickmen excluded** [pure logic]: GIVEN a candidate set containing one `DEAD`-state stickman closer than any `ACTIVE` one, WHEN BAI-F1 resolves, THEN the DEAD stickman is never returned as target.
- **AC-BAI-F04 — Priority: `FLEE_ZONE` overrides everything** [pure logic]: GIVEN a bot that is armed, has a valid target within attack range, AND `is_position_safe() == false` (post-reaction-delay), WHEN the state resolver runs, THEN the resolved state is `FLEE_ZONE`, not `ENGAGE`.
- **AC-BAI-F05 — Priority: unarmed always resolves to `SEEK_WEAPON`** [pure logic]: GIVEN `held_weapon == null` and a safe position, WHEN the state resolver runs, THEN the resolved state is `SEEK_WEAPON` regardless of nearby targets.
- **AC-BAI-F06 — Engagement band: Mocio approach vs. attack** [pure logic]: GIVEN a Mocio-armed bot with target distance 200, WHEN BAI-F2 resolves, THEN mode = `APPROACH`; GIVEN distance 140, THEN mode = `HOLD_AND_ATTACK`.
- **AC-BAI-F07 — Engagement band hysteresis: no flicker at the boundary** [pure logic]: GIVEN a Mocio-armed bot at exactly distance 150 across 5 consecutive decision ticks with no `BOT_MIN_STATE_DWELL` elapsed between them, WHEN BAI-F2 resolves each tick, THEN the mode does NOT change more than once across the 5 ticks (dwell timer suppresses re-evaluation).
- **AC-BAI-F08 — Bomb self-safety gate** [pure logic]: GIVEN a Bomb-armed bot with a predicted landing point 150px from itself (below `BOT_BOMB_SELF_SAFETY_MARGIN` = 200), WHEN Rule 7's Bomb envelope resolves, THEN the resolved mode is `REPOSITION`, NOT a throw.
- **AC-BAI-F09 — Reaction delay gate** [pure logic]: GIVEN a stimulus recorded at `stimulus_t = 0.0`, WHEN the gate (BAI-F3) is evaluated at `t = 0.15` with `BOT_REACTION_DELAY = 0.2`, THEN `commit = false`; WHEN evaluated at `t = 0.2`, THEN `commit = true`.
- **AC-BAI-F10 — Immediate re-target on target death (delay bypass)** [pure logic]: GIVEN a bot's cached target transitions to `DEAD` state, WHEN the next PHYSICS FRAME (not decision tick) is evaluated, THEN a new target is selected without waiting for `BOT_REACTION_DELAY` (Rule 4 exception / E5).
- **AC-BAI-F11 — Aim error bounds** [pure logic, seeded RNG]: GIVEN a fixed RNG seed, WHEN BAI-F4 is evaluated 1000 times, THEN every resulting `aim_dir` deviates from `raw_dir` by no more than `BOT_AIM_ERROR_DEG` in absolute angle, AND the distribution is not visibly biased toward one side (mean deviation within ±1° of 0 across the sample).
- **AC-BAI-F12 — `compute_intent_vector` output contract** [pure logic]: GIVEN any valid internal decision state, WHEN `compute_intent_vector(stickman)` is called, THEN the returned `Vector2`'s magnitude is `<= 1.0 + 0.001` (matches Movement Rule 8's `input_vector ∈ [-1,1]²` contract).

### H2 — Weapon Trigger Integration (Integration, BLOCKING)

Test location: `tests/integration/bot_ai/weapon_triggers/`

- **AC-BAI-I01 — Mocio swing triggers correctly in range** [sim]: GIVEN a Mocio-armed bot and a mock Weapon spy object, WHEN the target closes to within 150px and a decision tick elapses, THEN `swing_start(aim_dir)` is called exactly once (not once per physics frame).
- **AC-BAI-I02 — Slingshot fire triggers within band, not outside** [sim]: GIVEN a Slingshot-armed bot, WHEN target distance is 300 (inside [250,500]), THEN `fire(aim_dir)` is called; WHEN target distance is 700 (outside band), THEN `fire` is NOT called that tick.
- **AC-BAI-I03 — Bomb throw includes lead-predicted direction** [sim]: GIVEN a Bomb-armed bot and a target moving at a known constant velocity for 2+ decision ticks, WHEN a throw is triggered, THEN the passed `aim_dir` points closer to the target's PREDICTED position than to its CURRENT position (within a tolerance band), confirming BAI-F7 is applied.
- **AC-BAI-I04 — Never calls Combat directly (static analysis)** [static analysis]: GIVEN the Bot AI script/module, WHEN grep/AST inspection runs, THEN NO call to `Combat.dispatch_hit`, `Combat.dispatch_hit_aoe`, or any `HealthDamage.*` method appears anywhere in the Bot AI codebase.
- **AC-BAI-I05 — Bot and player use the same weapon trigger surface (static analysis)** [static analysis]: GIVEN the Weapon class's public trigger methods, WHEN inspected, THEN the exact same 3 methods (`swing_start`, `fire`, `throw`) are the ONLY entry points called by both the Input-driven path and the Bot-AI-driven path — no bot-only weapon API exists.

### H3 — Edge Cases (Logic + Integration, BLOCKING)

- **AC-BAI-E01 — No target: zero input, no crash** [pure logic]: GIVEN `candidates` is empty, WHEN `compute_intent_vector` is called, THEN it returns `Vector2.ZERO` with no error (E1).
- **AC-BAI-E02 — No weapon rings available: fallback wander, no crash** [sim]: GIVEN all weapon rings report `used == true`, WHEN an unarmed bot's decision tick runs, THEN the resolved state is `REPOSITION.WANDER` toward `get_arena_center()`, no error (E2).
- **AC-BAI-E03 — Invalid `held_weapon` reference recovers cleanly** [sim]: GIVEN a bot's `held_weapon` becomes an invalid instance mid-round (simulating Weapons E18), WHEN the next decision tick runs, THEN the bot transitions to `SEEK_WEAPON` with no error or crash (E6).
- **AC-BAI-E04 — Corpse never selected as target** [pure logic]: covered by AC-BAI-F03 above; cross-referenced here as the E10 regression test.
- **AC-BAI-E05 — Zone-unsafe ring deprioritized, not hard-excluded** [pure logic]: GIVEN two available rings, one inside an unsafe zone position and one outside, both at similar distance, WHEN Rule 8's ring selection runs, THEN the safe-zone ring is preferred; GIVEN the unsafe ring is the ONLY one available, THEN it is still selected (soft filter, not exclusion — E11).

### H4 — Performance (Mixed)

- **AC-BAI-P01 — `compute_intent_vector` per-frame cost** (ADVISORY, dedicated perf-runner): GIVEN 3 bots each running `compute_intent_vector` every physics frame, WHEN profiled over 600 frames, THEN p50 ≤ 0.02ms and p95 ≤ 0.08ms per bot (well under Movement's own AC-M-P02 budget, since this function must do no heavy work per Rule 3).
- **AC-BAI-P02 — Decision tick cost** (ADVISORY, dedicated perf-runner): GIVEN 3 bots each running a full decision tick (target selection + engagement resolution + aim sampling) once every `BOT_DECISION_INTERVAL`, WHEN profiled, THEN a single tick for all 3 bots combined completes in ≤ 1ms (this is the "expensive" path, but it runs at most twice per second per bot, not per frame).
- **AC-BAI-P03 — No per-frame allocations in `compute_intent_vector`** (static analysis, BLOCKING): GIVEN the Bot AI script, WHEN inspected, THEN `compute_intent_vector` contains no `.new()`, no Array/Dictionary/string literals, and no string concatenation — matching Movement's own AC-M-P03 discipline for anything called every physics frame.

### H5 — Visual/Feel Quality (Advisory, ADVISORY GATE)

Evidence: playtest session notes + lead sign-off in `production/qa/evidence/`.

- **AC-BAI-VQ01 — "Not an aimbot" composite** (5-match playtest, human observer): across a 5-match session, record every instance where a human player perceives a bot as tracking/predicting with unnatural precision. Target: zero such reports. If any occur, the FIRST tuning response is to raise `BOT_AIM_ERROR_DEG` or `BOT_REACTION_DELAY`, not to redesign the state machine.
- **AC-BAI-VQ02 — "Not braindead" composite** (5-match playtest, human observer): across the same session, record every instance where a bot appears to walk into an obvious hazard, ignore an obvious opening, or repeat an clearly-losing action with no variation. Target: near-zero (some acceptable "the AI misjudged a close call" moments are fine and expected — total absence of ANY misjudgment would itself suggest the aim-error/reaction-delay knobs are too generous, i.e., aimbot risk).
- **AC-BAI-VQ03 — GATE G6 regression check** (5-match playtest, human observer + Movement's own AC-M-VQ02 knockback-legibility criterion): confirm that Mocio-bots are observed backing off / strafing after swings at least once per engagement on average (not "always advancing"), AND that at least some observed knockback events land against a bot that was NOT mid-chase at the moment of the hit (i.e., the chase-absorption mitigation from Rule 6 is visibly working, not just present in code).
- **AC-BAI-VQ04 — Weapon personality read-through** (5-match playtest, human observer, ties to weapons.md's own Design Test): after playing against bots using each of the 4 weapons, can the observer describe each bot's PLAYSTYLE in a sentence that matches that weapon's identity (per weapons.md's Player Fantasy) — "the mop-bot rushes and backs off," "the slingshot-bot snipes and runs," "the bomb-bot lobs and scrambles," "the banana-bot harasses and denies space"? If observers instead describe all bots identically regardless of weapon, Rule 7's per-weapon envelopes need more differentiation.

### Story Classification

| AC Group | Story Type | Gate Level | Test location |
|---|---|---|---|
| H1 (State Machine & Decision Logic) | Logic ([pure logic]) | BLOCKING | `tests/unit/bot_ai/` |
| H2 (Weapon Trigger Integration) | Integration ([sim] + [static analysis]) | BLOCKING | `tests/integration/bot_ai/weapon_triggers/` |
| H3 (Edge Cases) | Logic ([pure logic]) + Integration ([sim]) | BLOCKING | `tests/unit/bot_ai/edge_cases_test.gd` + `tests/integration/bot_ai/` |
| H4 (Performance) | Mixed (P03 static check BLOCKING; P01/P02 perf-runner ADVISORY) | per-criterion | CI static check + dedicated perf-runner |
| H5 (Visual/Feel Quality) | Visual/Feel | ADVISORY | `production/qa/evidence/` |

H1–H3 BLOCKING criteria must pass before this story is marked Done. H5 ADVISORY criteria block shipping the "feels human" quality bar but do not block technical completion — consistent with how Movement and Weapons treat their own feel-quality gates.

### QA Notes

- **Every state-machine and engagement-band decision is a [pure logic] test** — per the project testing standards ("bot AI behavior tree decisions" are explicitly listed as a required test category), this is the highest-priority test surface in this GDD and should reach the 70% Logic-tier coverage target primarily through H1's snapshot-based tests, which need no running scene at all.
- **Tuning values are PROVISIONAL** until a playtest with Danger Zone and Stickman Spawning both implemented (Bot AI cannot be fully integration-tested until those two land). Unit tests (H1) do not depend on either and can be written and passing well before that point.
- **"Feels human" has no automated proxy** — H5 requires human judgment, same disclaimer every other GDD's visual-quality section carries.

## Open Questions

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-BAI-1 | Danger Zone's actual interface (`is_position_safe`, `get_phase`, or something richer with lookahead) is unknown until `danger-zone.md` is authored. Does the minimal 2-method contract in Rule 9 / BAI-F6 hold up, or does Bot AI need a lookahead/shrink-rate query to flee proactively rather than reactively? | game-designer + Danger Zone author | Cross-check this GDD's Rule 9 against `danger-zone.md` once written; revise BAI-F6 if a richer interface is available. | When `danger-zone.md` is authored |
| OQ-BAI-2 | Is `weapon.fire(aim_dir)` actually implemented as an instant (0.0s-hold) tap-fire callable in one call, or does Slingshot's architecture require a separate `begin_aim()`/`release_aim()` pair even for the instant case? Rule 11's interpretation assumes the former; if the latter, Bot AI needs a second method name not currently in weapons.md's Interactions table. | game-designer + Weapons owner (architecture phase) | Confirm exact method signature during architecture/ADR authoring for the Weapons system; update Rule 11 and the Weapon Trigger Contract row in Dependencies if a second method is required. | Architecture phase |
| OQ-BAI-3 | What is the exact signature Bot AI should call — `throw(aim_dir: Vector2)` (direction only) or `throw(target_position: Vector2)` (world point, matching how the player's mouse-cursor-based throw works in weapons.md Rule 6)? This GDD assumes a direction; Weapons' player-facing throw uses a clamped cursor WORLD POSITION, not a direction. | game-designer + Weapons owner | Resolve during architecture phase — likely `throw(target_position: Vector2)` for consistency with the player path, with Bot AI computing `self_pos + aim_dir * distance` as the position argument. Revise Rule 11 formulas accordingly (cosmetic change, does not affect the design intent). | Architecture phase |
| OQ-BAI-4 | Should bots have any separation/flocking behavior to reduce pile-ups when multiple bots converge on the same target or the same `FLEE_ZONE` retreat point (Edge Case E7)? MVP explicitly omits this. | game-designer | Defer to V1; revisit only if playtest (H5) surfaces pile-ups as a readability problem rather than acceptable chaos. | V1 candidate |
| OQ-BAI-5 | Should `SEEK_WEAPON`'s ring selection weight rarity (prefer a farther Rare/Epic ring over a closer Common one within some tolerance)? MVP uses pure-nearest, matching the prototype baseline. | game-designer | Defer to V1; MVP's "not braindead" bar does not require loot-smart bots, only combat-smart ones. | V1 candidate |
| OQ-BAI-6 | How should Bot AI's constants vary across the 3 difficulty tiers promised for V1 (game-concept.md Scope Tiers)? This GDD locks a single tier and only notes that difficulty is "probably the same constants, different values." | game-designer | Author as a V1 revision to this GDD once V1 scope is greenlit; likely candidates: tighter `BOT_REACTION_DELAY`, smaller `BOT_AIM_ERROR_DEG`, more aggressive engagement bands per tier. | V1 |
| OQ-BAI-7 | Priority/Utility FSM vs. Behavior Tree (Rule 1) is a RECOMMENDATION pending architecture-phase confirmation — should this be promoted directly to an ADR, or does the architecture review surface a reason to reconsider (e.g., if V1's difficulty tiers demand more composability than constant-swapping provides)? | technical-director (architecture phase) | Raise during `/create-architecture` / the Required ADR list; author `docs/architecture/adr-000X-bot-ai-state-machine.md` referencing this GDD's Rule 1 reasoning. | Architecture phase |
