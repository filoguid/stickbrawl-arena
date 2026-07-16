# Danger Zone (Shrinking Arena)

> **Status**: In Design
> **Author**: Francesco Guidieri + game-designer (orchestrator)
> **Last Updated**: 2026-07-16
> **Implements Pillar**: Round Veloci, Decisioni Grosse (Pillar 3) — primary; Caos Leggibile (Pillar 1) — supporting
> **System Layer**: Gameplay
> **Priority Tier**: MVP

## Overview

The **Danger Zone** is the battle-royale pressure system that guarantees every round of Stickbrawl Arena resolves inside its time budget. It owns a single shrinking circle centered on the arena — a `Line2D` chalk boundary that starts covering the entire playable floor and contracts, in visible discrete hops, to a small final circle by the time the Round State Machine's `LETHAL` phase begins. Anyone caught outside the current boundary takes escalating damage-over-time (DoT) via Health & Damage's `apply_damage()`. The Danger Zone does not own *when* pressure escalates — that timing (the `SAFE` / `WARNING` / `CLOSING` / `LETHAL` phase schedule, including the round-3 tempo acceleration) is owned entirely by the Round State Machine (RSM) and delivered to this system as the `danger_zone_phase_changed` signal plus the pulled `get_round_timer()` value. Danger Zone's job is narrower and mechanical: translate "which phase are we in, and how far into it" into a radius, a visual, and a damage tick. It never applies knockback — the zone punishes HP only, never position, so a player caught outside never loses control of their stickman on top of losing health.

## Player Fantasy

### Player Engagement: Indirect (ambient pressure) becoming direct (the moment you're caught)

For most of a round the Danger Zone is peripheral — a red line sitting quietly at the edge of vision, something the player's brain tracks the way a driver tracks a fuel gauge. It becomes direct and personal in exactly one circumstance: the moment a player realizes they are standing on the wrong side of that line. The cool desaturation sweeping in, the hum starting, the HP tick — all of it converges into "I need to move, right now."

### Anchor Fantasy

> **"The page is closing in, and it does not negotiate."**

The Danger Zone is the physical manifestation of the match's deadline. It is not a health-drain gimmick bolted onto the round — it is the thing that makes "Round Veloci, Decisioni Grosse" *true* rather than merely aspirational. Without it, two cautious bots (or a cautious player) could stall a round indefinitely, camping the same safe corner for three minutes. With it, staying still is itself a decision with a cost, and the closing red line is what turns "should I commit to that fight?" from a lazy option into a forced one. The line is drawn like a hand redrew it every few seconds — imperfect, urgent, closing whether you're ready or not.

### Pillar Anchor

- **Pillar 3 (Round Veloci, Decisioni Grosse) — primary**: the Danger Zone is the mechanism that converts RSM's timer into felt pressure. RSM's F2 phase schedule (60/90/120s, or 45/67.5/90s in round 3) only *matters* to the player because Danger Zone turns those numbers into a shrinking circle and a burning HP bar. Without Danger Zone, RSM's phases would be invisible bookkeeping.
- **Pillar 1 (Caos Leggibile) — supporting**: every point of damage from the zone is legible. The boundary is always visible (from `WARNING` onward) and the DoT tick is always attributable to "I was outside the line" — never a mystery death. The zone's damage output and its visual position are always the *same value* (see Formula F1) — there is no moment where the player takes damage from a boundary they can't currently see drawn on the correct side of them.

### Design Test

> **"If a player pauses mid-round and looks at the screen, can they immediately answer 'am I currently safe?' without checking the HUD?"**

If yes — the red line, its visibility rules, and its discrete-hop redraw are doing their job. If a player has to guess, or the boundary lags behind the actual damage-triggering radius, Danger Zone has failed Pillar 1 and the closing-in fantasy reads as unfair rather than inevitable.

## Detailed Design

### Core Rules

**Rule 1 — Phase Source of Truth (RSM owns timing; Danger Zone owns response)**

Danger Zone does NOT compute its own phase independently and does NOT re-derive the SAFE/WARNING/CLOSING/LETHAL boundaries from a private timer. It is a pure *responder* to two RSM-owned facts, per round-state-machine.md F2 + Rule 12 + Interactions:

1. The `danger_zone_phase_changed(new_phase)` signal, **emitted by RSM** (not by Danger Zone) at each of the three phase transitions RSM ever announces: `WARNING`, `CLOSING`, `LETHAL`. RSM never emits `phase_changed(SAFE)` — the SAFE state is Danger Zone's own default, restored via `round_started` (Rule 2).
2. The pulled accessors `RoundStateMachine.get_round_timer() -> float` and `RoundStateMachine.get_round_index() -> int`, read once per `_physics_process` frame while the zone is active (`CLOSING` phase only — see Rule 4). Danger Zone never keeps its own independent round-elapsed clock; it always reads RSM's authoritative value. This means Danger Zone's shrink automatically pauses when RSM pauses (RSM Rule 8: `_round_timer` freezes under `_is_paused`) and automatically halts advancing once RSM leaves `FIGHTING` (RSM Rule 4/7: `_round_timer` is only incremented while `_state == FIGHTING`) — Danger Zone needs zero pause-handling code of its own.

The four phase thresholds themselves (`T_WARN=60s`, `T_CLOSE=90s`, `T_LETHAL=120s`, `ROUND3_TEMPO_FACTOR=0.75`) are **owned by RSM and registered as** `rsm_danger_zone_t_warn`, `rsm_danger_zone_t_close`, `rsm_danger_zone_t_lethal`, `rsm_round3_tempo_factor`. Danger Zone references these constants for its own formulas (F1) — it does not duplicate them under new names.

**Rule 2 — Round Boundary Integration (reset and halt)**

Per the binding RSM Interactions contract, Danger Zone owns both ends of its own round lifecycle:

- **On `round_started(round_index)`** (emitted by RSM at `FIGHTING` entry): Danger Zone resets itself to `SAFE` — `phase = SAFE`, `radius = ZONE_MAX_RADIUS`, boundary `Line2D` hidden, every stickman's `_zone_exposure_accum = 0.0`, hop timer reset to 0. RSM never emits `phase_changed(SAFE)`; this reset is Danger Zone's sole responsibility, run every round (best-of-3 means this fires up to 3 times per match).
- **On `round_ended(round_index)`** (emitted by RSM at `KILL_SHOT` entry — see RSM Rule 5): Danger Zone halts immediately — stops advancing the hop timer, stops the DoT loop, and clears its visuals (boundary `Line2D.visible = false`, desaturation overlay reset to 0). This means Danger Zone does no work at all during `KILL_SHOT`, `POST_ROUND`, or `MATCH_END` — it is fully dormant between `round_ended` and the next round's `round_started`.
- Danger Zone asserts, on every `round_started`, that `arena_loader.get_arena_center() == Vector2(640, 360)` and `arena_loader.get_arena_bounds() == Rect2(Vector2.ZERO, Vector2(1280, 720))` (per arena-map-loader.md Rule 6's pinned invariant). This assertion exists because `ZONE_MAX_RADIUS` and `ZONE_MIN_RADIUS` (Rule 3) are derived numbers that assume this exact geometry — a violated assertion means the derivation must be redone, not silently tolerated. `round_started` fires at `FIGHTING` entry, which RSM guarantees only happens after `arena_loaded` (RSM Rule 3/4), so the Arena Loader is always in `Loaded` state and the query is safe by construction; the assertion is a defensive backstop, not a normal-path check.

**Rule 3 — Radius Geometry (derivation, not guesswork)**

Two radii bound the shrink:

- **`ZONE_MAX_RADIUS = 625 px`** — the radius at `SAFE` and `WARNING`. Derived (Formula F3) from the Arena's usable play area (arena-map-loader.md Rule 6: 1100×580 px, centered at `(640,360)`): the farthest a stickman can legally stand from `ArenaCenter` is the usable-area's corner distance, `sqrt(550² + 290²) ≈ 621.8 px`. `ZONE_MAX_RADIUS` rounds this up to `625 px` so that **every walkable position on the map is inside the zone during `SAFE`** — nobody takes zone damage before `WARNING` even exists. This value is separately clamped to never exceed the Arena's outer-bounds diagonal-half (`sqrt(640² + 360²) ≈ 734 px`, from `get_arena_bounds()`), satisfying the "clamp start boundary to bounds" contract — in the canonical arena the usable-area derivation (625) is the binding constraint, and the bounds clamp (734) never actually reduces it (see F3 and Edge Case E8 for the geometric consequence of this on rendering).
- **`ZONE_MIN_RADIUS = 150 px`** — the radius at `LETHAL`, held from prototype validation (`prototypes/full-round/main.gd`, `ZONE_MIN_RADIUS = 150.0`, first human playtest PROCEED verdict, 2026-07-14). A 300 px-diameter final circle is ~5 stickman body-widths (60 px capsule) across — tight enough to force a decisive final confrontation without collapsing into a pixel-hunt.

Both values shrink toward `ArenaCenter = (640, 360)` — the zone is always a circle centered on that fixed point; it never re-centers or moves off-axis in MVP.

**Rule 4 — Stepped Shrink During `CLOSING` (discrete hops, not smooth animation)**

Per Art Bible 2.4: *"The shrinking boundary... moves in discrete hops, not smooth animation, as if a hand is redrawing it every few seconds."* This is not merely a rendering flourish — the **radius value itself** updates only at discrete "hop" instants, every `ZONE_HOP_INTERVAL = 2.0s`, while `CLOSING` is active. Critically, the same stepped radius value drives BOTH the rendered boundary line AND the DoT distance check (Formula F2) — there is exactly one radius number at any instant, so the visible line and the damage-triggering boundary can never desync. This is a deliberate resolution of a legibility risk: a continuous (smooth) radius with a separately-throttled visual redraw would let a player stand on the "safe" side of a stale-looking line while the true, continuously-shrunk radius had already passed them — an unreadable, unfair-feeling death. Stepping the *actual* radius removes that failure mode entirely.

Mechanics:
- On `danger_zone_phase_changed(WARNING)`: radius snaps to `ZONE_MAX_RADIUS` (already there — this is a defensive re-affirmation), boundary `Line2D` becomes visible for the first time this round.
- On `danger_zone_phase_changed(CLOSING)`: an internal hop timer (`_hop_elapsed = 0.0`) begins accumulating. The radius does NOT move until the first hop fires at `_hop_elapsed >= ZONE_HOP_INTERVAL` — i.e., the boundary holds at `ZONE_MAX_RADIUS` for the first 2 seconds of `CLOSING` before its first visible contraction. This is an intentional "beat" (per Art Bible's "as if a hand is redrawing it every few seconds" — the first redraw is still a few seconds out).
- Each hop (every 2.0s while `CLOSING` is active): compute `elapsed_in_closing = RoundStateMachine.get_round_timer() - T_CLOSE_eff` (pulled fresh at the hop instant), compute the target fraction via linear interpolation (Formula F1), set `radius = lerp(ZONE_MAX_RADIUS, ZONE_MIN_RADIUS, frac)`, and redraw the `Line2D` points to the new radius.
- On `danger_zone_phase_changed(LETHAL)`: radius snaps **immediately** to `ZONE_MIN_RADIUS` — this is a hard, signal-driven snap, not the next scheduled hop. `LETHAL` must never show a lingering partially-open gap; the moment RSM declares `LETHAL`, the final circle is fully closed. This matches RSM's own expectation (RSM Edge Case E5: "Danger Zone LETHAL phase from t=120s should force attrition before t=180s").

The underlying interpolation (Formula F1) is linear — a straightforward, easily-tunable curve. The discreteness is entirely a stepping of *when the radius is allowed to update*, not a change to the interpolation's shape. This resolves the "linear vs per-phase" shrink-curve question explicitly: the curve is linear-in-time within `CLOSING`, sampled at discrete hop instants — a hybrid that keeps the math simple while delivering the art-directed "hand redrawing it" feel as an actual gameplay property, not a cosmetic overlay.

**Rule 5 — Damage-Over-Time Application**

Every physics frame, for every ALIVE stickman, Danger Zone checks `distance_to(ArenaCenter) > current_radius` (strict inequality — Edge Case E9 defines the boundary convention). If outside:

```gdscript
sm.zone_dot_accum += ZONE_DOT_RATE[current_phase] * delta
if sm.zone_dot_accum >= 1.0:
    var whole := int(floor(sm.zone_dot_accum))
    sm.zone_dot_accum -= whole
    HealthDamage.apply_damage(sm, whole, HitLocation.BODY, Vector2.ZERO)
```

If inside, `zone_dot_accum` resets to `0.0` immediately (no partial credit carried across a re-entry — stepping back inside the line, even briefly, fully resets the exposure clock). This accumulator pattern is carried over verbatim from the prototype (`prototypes/full-round/main.gd::_update_zone`), which was human-playtest-validated (2026-07-14, PROCEED verdict) — it produces smooth, frequent, small (1 HP) damage ticks rather than lumpy once-per-second chunks, which reads better under Pillar 1 (the HUD health bar drains visibly and continuously rather than jumping in large steps).

`ZONE_DOT_RATE` is phase-indexed:

| Phase | `ZONE_DOT_RATE` (HP/s) | Rationale |
|---|---|---|
| `SAFE` | 0 | Radius covers the entire usable area (Rule 3) — nobody can be outside. |
| `WARNING` | 0 | Deliberate telegraph-only phase — matches the existing registry note on `rsm_danger_zone_t_warn` ("boundary visible, no DoT"). Radius has not started shrinking yet (Rule 4), so this is also functionally moot on the canonical arena — see Open Questions OQ-DZ-1. |
| `CLOSING` | 10 | Forces action within the 30s (or 22.5s in round 3) `CLOSING` window: a stickman standing still outside the boundary for the full window takes 300 HP — far more than `MAX_HP=100` — meaning anyone caught fully outside dies well before `CLOSING` ends. |
| `LETHAL` | 20 | Doubles the pressure again: a full-HP stickman caught entirely outside dies in 5 seconds. This is calibrated against RSM's `ROUND_HARD_TIMEOUT=180s` — `LETHAL` begins at 120s and must force resolution well before the 180s ceiling (RSM Open Question OQ-RSM-01 targets <5% of rounds ending via timeout). |

**Zero knockback, always.** Every `apply_damage` call from Danger Zone passes `Vector2.ZERO` for knockback. Per health-damage.md's Rule 3 (knockback accumulates via vector-add before Movement consumes it) and Movement's contract (Movement only ever *reads* knockback, never questions its source) — the zone is HP-pressure only. A stickman being punished by the zone never simultaneously loses steering control to a phantom shove; the two pressures (positioning risk and combat knockback) stay legible and separate (Pillar 1: the player can always distinguish "I got hit" from "I stood in the zone").

**Rule 6 — Corpse Immunity**

Danger Zone's per-frame DoT loop **skips dead stickmen** (`if not sm.is_alive(): continue`) before the distance check ever runs. This is a performance/clarity choice, not a correctness requirement — even if a dead stickman were left in the loop, Health & Damage's `apply_damage()` already no-ops on `current_hp == 0` (health-damage.md Edge Case "Damage to a dead stickman": the call is silently ignored, no re-fired `died` signal, `pending_knockback` untouched). Danger Zone's skip is belt-and-suspenders: it avoids needlessly accumulating a `zone_dot_accum` for a corpse that will never receive damage, and avoids the (harmless but wasteful) `apply_damage` call entirely.

**Rule 7 — Killer Attribution (environmental death)**

Danger Zone's DoT calls do not attribute a killer. This matches the already-established convention documented in both health-damage.md ("`apply_damage` from a null/invalid killer... Danger Zone DoT — no specific stickman is the killer... `DamageResult.killer = null`") and round-state-machine.md Edge Case E16 ("Bot_a's HP reaches 0 from a DoT tick → H&D fires `died(bot_a, killer=null, …)` — killer is null because environmental DoT, not stickman-attributable"). When a Danger Zone tick delivers the killing blow, the resulting `died` signal carries `killer = null` ("environment"), and RSM's win-condition logic (F4) treats this identically to any other death — the survivor count decrements normally; the zone-inflicted death still triggers a normal `KILL_SHOT` freeze if it produces a single survivor (RSM E16: "the kill-shot freeze fires for an environmental kill, which IS dramatic enough"). Stat Tracking (V1, system #19) must exclude `killer == null` deaths from any future "kills by player" tally.

> **Cross-doc note**: health-damage.md's own documented `apply_damage` signature (Rule 2: `apply_damage(target, base_damage, hit_location, knockback) -> DamageResult`) does not show an explicit `killer` parameter, even though its Rule 6 / Edge Cases discuss killer attribution. Danger Zone calls `apply_damage` exactly as specified by this task's binding contract — `apply_damage(target, dot_tick, BODY, Vector2.ZERO)` — and relies on H&D defaulting `killer = null` for any call that does not separately supply one. Since health-damage.md is still **Status: In Design** (not Approved), this is flagged as Open Question OQ-DZ-6 for H&D's authors to resolve formally (e.g., an explicit `killer: Stickman = null` optional parameter) rather than silently assumed here.

**Rule 8 — Visual Ownership: `Line2D`, Not a Shader Overlay**

The boundary is a single `Line2D` node (`closed = true`), matching the MVP convention already used elsewhere for hand-drawn arena geometry (chalk-ring spawn markers, per arena-map-loader.md Rule 2). It is NOT a full-screen shader overlay — Danger Zone's contribution to the screen is exactly one `Line2D` plus the desaturation overlay (Rule 9). The `Line2D` receives the Crayon Wobble Shader via `WobbleSprite.apply_to(zone_line)` (per crayon-wobble-shader.md's universal application contract — any system spawning a wobbly visual node must call this helper), giving it continuous micro-jitter ("visible wax strokes") even while its control points are frozen between hops (Rule 4). This is the intended synthesis: **hops** produce the macro "redrawn every few seconds" motion; the **wobble shader** produces the continuous hand-tremor texture on top. Neither alone delivers the full Art Bible 2.4 read.

Visual spec (Art Bible 2.4 + `#D94F3D` per Art Bible color table):
- Color: Crayon Red `#D94F3D` — the sole danger color in the palette (Art Bible: "the only color that means 'bad outcome immediately'"). Full color-blindness-safe: danger elements always animate (Art Bible accessibility table: "Danger elements (boundary line...) always animate — discrete hops... Motion = danger").
- Stroke width: 4 px (thicker than the 1.5 px chalk-ring spawn markers — the zone boundary must read as Tier 1-2 urgency, never Tier 4 background per Arena's tier hierarchy).
- Points: 48-segment circle approximation (matches prototype convention), regenerated at each hop.
- Hidden entirely during `SAFE` (`Line2D.visible = false`). Becomes visible at `WARNING` entry and stays visible through `LETHAL`. Hidden again the instant `round_ended` fires (Rule 2).

**Rule 9 — Cool Desaturation Overlay**

Per Art Bible 2.4/Section "Danger Zone" color-ramp table: *"Cool desaturate: all scene colors shift –20% saturation... Red boundary line is exempted and retains full saturation. Ramps in over 3 seconds when zone begins closing."* Danger Zone owns this overlay (per arena-map-loader.md's explicit negative requirement: "Page-edge darkening during Danger Zone closing... owned by the Danger Zone system. Loader provides bounds; Danger Zone owns the overlay/shader").

- Trigger: `danger_zone_phase_changed(CLOSING)`.
- Ramp: `ZONE_DESATURATION_RAMP = 3.0s`, linear, –20% saturation across the full scene EXCEPT the boundary `Line2D` itself (which is drawn in an unaffected layer/exempted from the modulation).
- Holds at –20% through `LETHAL`.
- Clears instantly on `round_ended` (Rule 2 — "clears visuals").
- Implementation mechanism (CanvasModulate vs. a screen-space post-process shader) is intentionally left to the architecture phase — flagged as Open Question OQ-DZ-4 for `technical-artist`/`vfx` consultation. This GDD locks the trigger timing, ramp duration, and the red-line exemption; it does not prescribe the Godot node/shader used to achieve it.

**Rule 10 — Scope Boundary: Hazards Are NOT Owned Here**

Arena / Map Loader's Rule 10 refers to "the Hazard / Danger Zone system" as the consumer of pit and spike-cluster `Area2D` `body_entered`/`body_exited` signals. **This GDD does not claim that scope.** Danger Zone (system #15, per systems-index.md) is defined narrowly as the shrinking-boundary pressure system; pit/spike hazard collision damage is a distinct concern with its own placement rules (Arena Rule 5), its own visual language (acute-triangle shape reservation, Art Bible), and no dependency on the round timer at all. Until a dedicated Hazard system GDD exists, pit/spike damage remains unowned — flagged as Open Question OQ-DZ-2. Danger Zone's only Arena dependency is the two geometry queries (`get_arena_center()`, `get_arena_bounds()`) — it never subscribes to hazard `Area2D` signals.

### States and Transitions

| State | Description | Entry trigger | Exit trigger |
|---|---|---|---|
| `HALTED` | Dormant — no radius tracking, no DoT, no visuals. Default state before the first round and between rounds. | `round_ended` signal, OR system start | `round_started` signal |
| `SAFE` | Zone at `ZONE_MAX_RADIUS`; boundary hidden; no DoT. | `round_started` signal (Danger Zone's own reset, Rule 2) | `danger_zone_phase_changed(WARNING)` |
| `WARNING` | Zone still at `ZONE_MAX_RADIUS`; boundary now visible (telegraph); no DoT (Rule 5 table). | `danger_zone_phase_changed(WARNING)` | `danger_zone_phase_changed(CLOSING)` |
| `CLOSING` | Zone shrinking in discrete hops (Rule 4) from `ZONE_MAX_RADIUS` toward `ZONE_MIN_RADIUS`; DoT active at 10 HP/s outside; desaturation overlay ramping/held. | `danger_zone_phase_changed(CLOSING)` | `danger_zone_phase_changed(LETHAL)` |
| `LETHAL` | Zone pinned at `ZONE_MIN_RADIUS`; DoT active at 20 HP/s outside; desaturation held at full. | `danger_zone_phase_changed(LETHAL)` | `round_ended` signal |

This mirrors RSM's own `DangerZonePhase` enum (`SAFE`/`WARNING`/`CLOSING`/`LETHAL`, per RSM Shared Resources) exactly — Danger Zone reuses this enum rather than defining a parallel one, plus its own `HALTED` bookkeeping state for the between-rounds dormant period (which RSM does not model at all, since Danger Zone is "a flag/phase WITHIN `FIGHTING`" per RSM Rule 1 — `HALTED` is purely Danger Zone's own internal bookkeeping, invisible to RSM).

### Interactions with Other Systems

| Other System | Direction | Interface | Notes |
|---|---|---|---|
| **Round State Machine** (hard, upstream) | Pull + signal | Listens to `round_started(round_index)` (self-reset to SAFE, Rule 2) and `round_ended(round_index)` (halt + clear, Rule 2). Listens to `danger_zone_phase_changed(new_phase)` for `WARNING`/`CLOSING`/`LETHAL` transitions (RSM emits; Danger Zone never emits this signal — RSM Rule 4/Interactions is the source of truth). Pulls `get_round_timer() -> float` and `get_round_index() -> int` every frame while `CLOSING` is active (Rule 4). | RSM owns ALL timing; Danger Zone owns the shrink curve, DoT rate, and visual treatment (per RSM's own Interactions table entry for Danger Zone). |
| **Arena / Map Loader** (hard, upstream) | Pull | Calls `get_arena_center() -> Vector2` (shrink-toward point, asserted `== (640,360)`) and `get_arena_bounds() -> Rect2` (defensive bounds clamp for `ZONE_MAX_RADIUS`, Formula F3) once per `round_started`. Does NOT subscribe to hazard `Area2D` signals (Rule 10 — out of scope). | Per Arena's Downstream table: "Danger Zone GDD... will define the shrink curve from these inputs. Bounds contract pinned in Rule 6." |
| **Health & Damage** (hard, downstream-of-DZ-as-caller) | Push | Calls `HealthDamage.apply_damage(target, dot_tick, HitLocation.BODY, Vector2.ZERO)` per stickman per flushed tick (Rule 5). Relies on H&D's dead-stickman no-op (Rule 6) and null-killer convention (Rule 7). | Per H&D's own Rule 6 table: "Danger Zone (DoT)... Applies fixed `DANGER_ZONE_TICK_DAMAGE` every `DANGER_ZONE_TICK_INTERVAL`... Always BODY." |
| **Movement (Ragdoll Physics)** | None directly | Danger Zone never calls into Movement — knockback is always `Vector2.ZERO` (Rule 5), so there is nothing for Movement to consume from a zone tick. | Confirms Movement's own documented behavior: it only ever reads whatever H&D accumulates; a zero-vector contribution is a no-op from Movement's perspective. |
| **HUD** (soft, downstream, not yet authored) | Pull (future) | Danger Zone exposes `get_zone_phase() -> DangerZonePhase` and `get_zone_radius() -> float` as public read-only accessors (Shared Resources) for a future V1 phase indicator (per RSM's own UI Requirements table: "Danger Zone phase indicator (V1)... color-coded edge effect"). Not required for MVP HUD. | HUD may alternatively listen to RSM's `danger_zone_phase_changed` directly rather than querying Danger Zone — either is valid; Danger Zone exposes the accessor for completeness. |
| **Bot AI** (soft, downstream, not yet authored) | Pull (future) | Danger Zone's `get_zone_radius()` accessor may inform Bot AI traversal-cost weighting in V1+ (avoid pathing toward the shrinking edge). Not required for MVP Bot AI — out of scope until Bot AI GDD is authored. | Flagged as a future soft dependency, not a current one. |
| **Audio** | Push | Calls `AudioBus.play_sfx_2d("danger_zone_proximity_hum", stickman.global_position)` (looping) for any stickman currently outside the boundary, stopping the loop on re-entry. SFX name already anticipated in audio.md's catalog ("danger-zone proximity hum"). | See Visual/Audio Requirements for full trigger table. |
| **Crayon Wobble Shader** | Pull | The boundary `Line2D` receives the shared `ShaderMaterial` via `WobbleSprite.apply_to(zone_line)` (Rule 8). | Standard application contract — no special-casing for `Line2D` vs `Sprite2D`. |

## Formulas

### Formula F1 — Zone Radius Schedule (stepped within `CLOSING`)

The `zone_radius_schedule` formula computes the current radius as a function of the active phase and, within `CLOSING`, the most recent hop's sampled elapsed time.

```
# Phase-level radius (instantaneous snap on phase_changed signal):
radius(SAFE)    = ZONE_MAX_RADIUS
radius(WARNING) = ZONE_MAX_RADIUS
radius(LETHAL)  = ZONE_MIN_RADIUS

# CLOSING radius (re-sampled only at hop instants, held constant between hops):
hop_sample_time  = last instant _hop_elapsed crossed ZONE_HOP_INTERVAL
elapsed_closing  = RoundStateMachine.get_round_timer() [sampled at hop_sample_time] − T_CLOSE_eff(round_index)
frac             = clamp(elapsed_closing / (T_LETHAL_eff(round_index) − T_CLOSE_eff(round_index)), 0.0, 1.0)
radius(CLOSING)  = lerp(ZONE_MAX_RADIUS, ZONE_MIN_RADIUS, frac)

# Effective thresholds (referenced from RSM F2/F6 — not redefined here):
T_CLOSE_eff(n)  = rsm_danger_zone_t_close  × (rsm_round3_tempo_factor if n==2 else 1.0)   # 90 or 67.5
T_LETHAL_eff(n) = rsm_danger_zone_t_lethal × (rsm_round3_tempo_factor if n==2 else 1.0)   # 120 or 90
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Max radius | `ZONE_MAX_RADIUS` | float (px) | 625 (locked, F3-derived) | Radius during `SAFE`/`WARNING`; covers the full usable play area |
| Min radius | `ZONE_MIN_RADIUS` | float (px) | 150 (locked, prototype-validated) | Radius during `LETHAL` |
| Round timer | `RoundStateMachine.get_round_timer()` | float (s) | 0–180 | Pulled from RSM, sampled only at hop instants during `CLOSING` |
| Round index | `round_index` | int | 0–2 | Pulled from RSM for the F6 tempo factor |
| Effective CLOSING start | `T_CLOSE_eff` | float (s) | 67.5 or 90 | Referenced from `rsm_danger_zone_t_close` × `rsm_round3_tempo_factor` |
| Effective LETHAL start | `T_LETHAL_eff` | float (s) | 90 or 120 | Referenced from `rsm_danger_zone_t_lethal` × `rsm_round3_tempo_factor` |
| Interpolation fraction | `frac` | float | [0.0, 1.0] | How far through the CLOSING window the last hop landed |
| Hop cadence | `ZONE_HOP_INTERVAL` | float (s) | 2.0 (default, tunable) | How often the radius (and boundary) is allowed to update during `CLOSING` |

**Output Range**: `radius ∈ [150, 625]` at all times. Monotonically non-increasing across a round (never re-expands) because `frac` is clamped to `[0,1]` and each successive hop's `elapsed_closing` only grows.

**Worked example — round 0/1 (standard tempo)**:
- `T_CLOSE_eff = 90s`, `T_LETHAL_eff = 120s` → 30s CLOSING window.
- `WARNING` entry at t=60s: radius snaps to 625 (already there); boundary becomes visible.
- `CLOSING` entry at t=90s: `_hop_elapsed` starts at 0.
- First hop at t=92s (2s into CLOSING): `elapsed_closing = 2`, `frac = 2/30 ≈ 0.067`, `radius = lerp(625,150,0.067) ≈ 593`.
- Hop at t=104s (14s in): `frac ≈ 0.467`, `radius ≈ 403`.
- Hop at t=118s (28s in): `frac ≈ 0.933`, `radius ≈ 181`.
- `LETHAL` entry at t=120s: radius snaps immediately to 150 (does not wait for the t=120 hop, which would have landed almost exactly there anyway — `frac` at t=120 would compute to exactly 1.0, `radius = 150`; the signal-driven snap and the natural hop converge).

**Worked example — round 2 (round 3 of the match, F6 tempo active)**:
- `T_CLOSE_eff = 67.5s`, `T_LETHAL_eff = 90s` → 22.5s CLOSING window (25% shorter — "round 3 is measurably tighter," matching RSM's own framing).
- `WARNING` entry at t=45s. `CLOSING` entry at t=67.5s. First hop at t=69.5s: `elapsed_closing=2`, `frac = 2/22.5 ≈ 0.089`, `radius ≈ 583`.
- `LETHAL` entry at t=90s: snaps to 150.
- The shrink covers the same 625→150 px distance in 22.5s instead of 30s — the boundary visibly moves faster per hop in round 3, without any change to `ZONE_HOP_INTERVAL` itself (hops still fire every 2s; each hop simply covers more `frac` distance).

**Boundary**:
- `frac = 0.0` exactly at `elapsed_closing = 0`: `radius = ZONE_MAX_RADIUS` (625).
- `frac = 1.0` exactly at `elapsed_closing >= (T_LETHAL_eff − T_CLOSE_eff)`: `radius = ZONE_MIN_RADIUS` (150) — the `clamp()` guarantees this even if a hop is somehow sampled after `T_LETHAL_eff` (defensive; should not occur since `LETHAL`'s signal-driven snap fires first, per Rule 4).

### Formula F2 — Per-Stickman DoT Accumulation

The `zone_dot_accumulation` formula converts a per-phase HP/s rate into discrete, floor-flushed integer damage ticks, using a continuous accumulator (identical model to Health & Damage's own knockback-accumulation pattern in spirit — accumulate, then flush on threshold crossing):

```
if distance(stickman.global_position, ArenaCenter) > current_radius:
    zone_dot_accum += ZONE_DOT_RATE[current_phase] * delta
    if zone_dot_accum >= 1.0:
        whole = floor(zone_dot_accum)
        zone_dot_accum -= whole
        HealthDamage.apply_damage(stickman, whole, HitLocation.BODY, Vector2.ZERO)
else:
    zone_dot_accum = 0.0
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Distance to center | `distance(...)` | float (px) | 0–unbounded | Euclidean distance from stickman position to `ArenaCenter` |
| Current radius | `current_radius` | float (px) | [150, 625] | The stepped value from Formula F1 |
| DoT rate | `ZONE_DOT_RATE[phase]` | float (HP/s) | {0, 0, 10, 20} for SAFE/WARNING/CLOSING/LETHAL | Phase-indexed pressure escalation (Rule 5) |
| Time step | `delta` | float (s) | ~0.0167 (60Hz) | Physics tick |
| Per-stickman accumulator | `zone_dot_accum` | float (HP) | [0.0, 1.0) after flush | Danger-Zone-owned field per stickman, distinct from any H&D-owned state |
| Flushed damage | `whole` | int (HP) | 0+ | Integer HP applied per flush |

**Output Range**: at `CLOSING` (rate=10), a stationary stickman fully outside the boundary receives a flush roughly every 0.1s (1 HP per ~6 frames at 60Hz). At `LETHAL` (rate=20), roughly every 0.05s (1 HP per ~3 frames). `SAFE`/`WARNING` never flush (rate=0, accumulator never grows).

**Worked example**: a stickman sits exactly 700 px from `ArenaCenter` while `radius = 600` (mid-`CLOSING`, rate=10 HP/s), for 0.35s of continuous exposure at 60 fps (`delta ≈ 0.0167`):
- Per-frame accrual: `10 × 0.0167 ≈ 0.167` HP/frame.
- After 6 frames (~0.1s): accumulator ≈ 1.0 → flush 1 HP, remainder ≈ 0.0.
- Across the full 0.35s (21 frames): ≈ 3 flushes of 1 HP each (≈ 3.5 HP total, matching `10 HP/s × 0.35s = 3.5`).
- If the stickman steps back inside the boundary mid-exposure (e.g., after 0.08s, accumulator ≈ 0.8, no flush yet), the accumulator resets to `0.0` — that 0.8 HP of "almost-damage" is fully forgiven, not banked.

**Boundary**:
- `distance == current_radius` exactly: NOT outside (Edge Case E9 — the check is strict `>`). No accrual this frame.
- `zone_dot_accum` sits in `[0.0, 1.0)` at all times immediately after any flush — it never grows unbounded across frames because the flush fires the instant the threshold is crossed, every frame this system runs (no "batching multiple frames before checking," unlike H&D's own knockback which only flushes once per Movement's `_physics_process` read — Danger Zone's own loop checks every frame it runs, which is every physics frame in `CLOSING`/`LETHAL`).

### Formula F3 — `ZONE_MAX_RADIUS` Derivation from Arena Bounds

The `zone_max_radius_derivation` formula is an authoring-time (not runtime-recomputed) derivation — it justifies the locked constant `625` against the Arena's own geometry, and defines the defensive bounds clamp.

```
usable_half_width  = (ARENA_OUTER_WIDTH  − 2 × WALL_INSET_X) / 2   = (1280 − 180) / 2 = 550
usable_half_height = (ARENA_OUTER_HEIGHT − 2 × WALL_INSET_Y) / 2   = (720  − 140) / 2 = 290
usable_corner_distance = sqrt(usable_half_width² + usable_half_height²) ≈ 621.8

bounds_diagonal_half = sqrt((ARENA_OUTER_WIDTH/2)² + (ARENA_OUTER_HEIGHT/2)²) = sqrt(640² + 360²) ≈ 734.3

ZONE_MAX_RADIUS = min(ceil(usable_corner_distance / 5) × 5, bounds_diagonal_half)
                = min(625, 734.3)
                = 625
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Arena outer width/height | `ARENA_OUTER_WIDTH/HEIGHT` | int (px) | 1280 / 720 (locked, arena-map-loader.md Rule 6) | From `get_arena_bounds().size` |
| Wall inset | `WALL_INSET_X/Y` | int (px) | 90 / 70 (locked, arena-map-loader.md Rule 6) | Distance from outer bounds to the usable play area edge |
| Usable corner distance | `usable_corner_distance` | float (px) | ≈621.8 | Farthest any legally-reachable point can be from `ArenaCenter` |
| Bounds diagonal half | `bounds_diagonal_half` | float (px) | ≈734.3 | Farthest point from `ArenaCenter` within the FULL outer footprint (defensive ceiling) |

**Output Range**: a single locked value, 625 px. This formula is not re-evaluated at runtime for the canonical `Arena.tscn` — it exists to make the `625` constant traceable to its source geometry (per the coding-standards rule "Balance values must link to their source formula or rationale") and to define what the defensive `min()` clamp is protecting against (a hypothetical future arena with a more extreme aspect ratio, where the usable-corner derivation could exceed the outer-bounds diagonal — the `min()` prevents the zone from ever rendering the `SAFE` boundary past the physical arena footprint).

**Worked example (why the "circumscribed circle" approach was rejected)**: a circle radius large enough to reach every corner of a 1100×580 rectangle centered inside a 1280×720 outer rectangle necessarily has radius ≥ 621.8 — and such a circle, drawn literally, has its topmost/bottommost points at `y = 360 ∓ 621.8`, i.e. roughly `-262` and `982` — well outside the visible `0–720` vertical extent. This is geometrically correct and harmless (the top/bottom arcs simply render off-screen, above/below the camera's visible area, where no stickman can ever stand) but is documented here (see also Edge Case E8) so it is not mistaken for a rendering bug during implementation.

**Boundary**: if a future arena's usable-area corner distance ever exceeds its own outer-bounds diagonal half (a degenerate, near-impossible aspect ratio), the `min()` clamp would cap `ZONE_MAX_RADIUS` below full usable-area coverage — meaning some corners would take `SAFE`-phase DoT. This is intentionally treated as an authoring-time warning case for a hypothetical future arena, not a runtime concern for the MVP's single `Arena.tscn`.

## Edge Cases

### E1 — `danger_zone_phase_changed` received while Danger Zone is `HALTED`

If a stray `danger_zone_phase_changed` signal arrives before `round_started` has ever fired (or after `round_ended` has already fired this round — e.g., a defensive double-emission from RSM), Danger Zone ignores it: the phase-transition handler asserts `state != HALTED` before acting, logs a warning, and takes no action otherwise. This should not occur given RSM's own signal ordering guarantees (RSM Rule 4 only checks phase boundaries while `_state == FIGHTING`, and `round_ended` fires at the `FIGHTING → KILL_SHOT` transition), but the guard exists defensively, mirroring RSM's own `_alive_flags` duplicate-signal guard pattern (RSM Edge Case E17).

### E2 — A stickman dies while mid-accumulation outside the zone

The dying stickman's `zone_dot_accum` (whatever partial value it held) is simply abandoned — Danger Zone's per-frame loop skips dead stickmen entirely (Rule 6) starting the very next frame. No special cleanup is needed; the field is scoped per-stickman and is irrelevant once the stickman is dead for the rest of the round (a stickman cannot resurrect mid-round per health-damage.md's "no respawn" MVP rule).

### E3 — All 4 stickmen inside the zone during `LETHAL`

If every stickman happens to be within `ZONE_MIN_RADIUS` when `LETHAL` begins (e.g., they naturally converged toward center chasing weapons), the DoT loop runs every frame but flushes zero damage for anyone (Formula F2's `else` branch resets every accumulator to 0 each frame). This is the expected, non-degenerate "the zone did its job by forcing proximity, and now combat resolves the round" outcome — Danger Zone does not force anyone to be **outside** the zone; it only punishes those who are.

### E4 — Arena not yet `Loaded` when `round_started` fires (defensive-only; should not occur)

RSM's own contract guarantees `round_started` only fires at `FIGHTING` entry, which itself only happens after `arena_loaded` (RSM Rule 3: "Await arena FIRST... Stickmen are never spawned against an unloaded arena"). Danger Zone's Rule 2 assertion (`get_arena_center() == (640,360)`) is therefore a defensive backstop, not a normal-path branch. If it somehow fails (arena API misuse, a future refactor breaking the ordering guarantee), Danger Zone logs a fatal error and does NOT enter `SAFE` — it remains `HALTED` for the round, meaning no shrink and no DoT occur that round. This is a fail-safe posture (a round with no danger zone pressure is a worse-than-ideal but survivable degradation; a round with a nonsensically-positioned zone is not).

### E5 — Pause during `CLOSING`

No special Danger Zone code is required. RSM's `_round_timer` (Rule 1, pulled by Danger Zone at each hop) freezes automatically under RSM's `_is_paused` guard (RSM Rule 8/F7). Since Danger Zone only samples `get_round_timer()` at hop instants and the hop timer itself is a Danger-Zone-local accumulator that should also respect the SAME pause state (Danger Zone's own `_physics_process` must check `RoundStateMachine.is_paused()` — or equivalently, simply stop running its own hop/DoT accumulation logic whenever the game tree is paused, since Danger Zone is expected to run under standard `PROCESS_MODE_PAUSABLE`, unlike RSM's `PROCESS_MODE_ALWAYS`). Because Danger Zone is a normal PAUSABLE node (it has no reason to run while paused, unlike RSM which must keep pumping its own unpause-listening `_input`), `get_tree().paused = true` already halts Danger Zone's `_physics_process` entirely — hops don't advance, DoT doesn't accrue. This is the simplest possible pause story: Danger Zone needs zero pause-awareness code because it is a plain PAUSABLE node.

### E6 — `KILL_SHOT` freeze mid-`CLOSING` or mid-`LETHAL`

`round_ended` is emitted at `KILL_SHOT` entry (RSM Rule 5), which — per Rule 2 — immediately halts Danger Zone (stops the DoT loop, hides the boundary, resets the desaturation overlay). This means Danger Zone does no work at all during the `KILL_SHOT` freeze, regardless of which phase was active the instant the last kill landed. A death-by-DoT that happens to be the round's final kill (RSM E16) still triggers this halt correctly — the `died` signal (which triggers RSM's win-check) and the `round_ended` signal (which halts Danger Zone) are sequenced by RSM itself; Danger Zone does not need to reason about which came first.

### E7 — Stickman exactly at `ZONE_MAX_RADIUS` when `WARNING` begins

Per Formula F2's strict `>` convention (Edge Case E9), a stickman standing exactly at distance 625 from center is INSIDE the zone (not outside) — `625 > 625` is false. This matches the derivation's intent (Formula F3): 625 was deliberately rounded UP from the exact usable-corner distance (621.8) specifically so that even the farthest legally-reachable position is safely inside, with margin.

### E8 — Boundary circle's top/bottom arcs render outside the arena's visible bounds during `SAFE`/`WARNING`

As derived in Formula F3's worked example, `ZONE_MAX_RADIUS = 625` centered at `(640,360)` produces a circle whose topmost/bottommost points sit at roughly `y = -262` and `y = 982` — off-screen, above and below the visible `0–720` arena. This is expected and harmless: Godot does not error on off-screen `Line2D` points, the camera simply never shows that portion of the circle, and no stickman can ever be positioned there (walls physically block movement past the usable area). The player-visible read is that the boundary line curves off-screen near the top-middle and bottom-middle of the arena and only becomes fully visible near the corners and side edges — this is a cosmetic characteristic of circular zones on non-square (landscape) maps, not a bug. (Note this arc is hidden anyway during `SAFE`, per Rule 8 — it only becomes visible starting `WARNING`, at which point the radius has not yet changed from 625.)

### E9 — Boundary convention: inclusive or exclusive?

`distance > current_radius` is the exclusive convention (matches arena-map-loader.md's own F2 style: "the strict `>` means a pair at exactly 200 px is not eligible"). A stickman standing exactly ON the line is treated as SAFE (inside), not as taking damage. This is the more forgiving reading and is the one both Formula F1's boundary case and Edge Case E7 assume.

### E10 — Round 3 tempo factor compresses the `CLOSING` window but not the DoT rate

Per RSM Rule 12, only the phase BOUNDARIES scale by `ROUND3_TEMPO_FACTOR = 0.75` — `ZONE_DOT_RATE` values (0/0/10/20) are unchanged in round 3. The practical effect: the same 625→150 px shrink happens in 22.5s instead of 30s (faster per-hop movement, Formula F1's round-2 worked example), while the DAMAGE cost of being caught outside stays numerically identical per second. This is intentional — RSM's "Round 3 is a reckoning" framing (RSM Player Fantasy) is expressed entirely through tempo (less time to react, less time to loot, less time to reposition), not through raw lethality escalation. Combining BOTH a faster shrink AND a higher DoT rate in round 3 was considered and rejected as double-punishing (would make round 3 feel unfair rather than tense) — see Open Question OQ-DZ-1 for the related WARNING-rate question.

### E11 — DoT rate lookup during a phase transition mid-accumulation

If a stickman is accumulating `zone_dot_accum` under `CLOSING`'s rate (10 HP/s) and `danger_zone_phase_changed(LETHAL)` fires before the accumulator reaches 1.0, the very next frame's accrual uses `LETHAL`'s rate (20 HP/s) — the rate lookup (`ZONE_DOT_RATE[current_phase]`) happens fresh every frame at accrual time, not once when exposure began. The partial accumulator value carries over unaffected (it is HP-denominated, not rate-denominated, so it does not need rescaling). This is a deliberate simplicity choice: no special "in-flight tick" logic is needed at phase boundaries.

### E12 — Multiple stickmen outside the zone simultaneously

Danger Zone's per-frame loop iterates independently over all (up to 4) alive stickmen; each carries its own `zone_dot_accum` and its own distance check. There is no shared state and no ordering dependency between stickmen — O(4) per frame, negligible cost (matches RSM's own E7-style reasoning for simultaneous multi-body events).

### E13 — `get_arena_center()`/`get_arena_bounds()` invariant violated (defensive)

If a future refactor changes the Arena's pinned center or bounds without updating this GDD, Danger Zone's Rule 2 assertion fires (logs a fatal error, refuses to leave `HALTED` for the round — see E4). `ZONE_MAX_RADIUS = 625` and `ZONE_MIN_RADIUS = 150` are both derived assuming `(640,360)` center and `1100×580` usable area (Formula F3); any change to Arena's geometry requires re-deriving both constants via `/propagate-design-change design/gdd/arena-map-loader.md`.

### E14 — Corpses take no DoT (explicit confirmation)

Per Rule 6: dead stickmen are skipped in Danger Zone's own loop, AND (belt-and-suspenders) Health & Damage's `apply_damage()` independently no-ops on any dead target regardless of caller. A corpse standing outside `ZONE_MIN_RADIUS` during `LETHAL` — e.g., a body that hasn't yet been cleaned up, or one that died from a weapon hit rather than the zone — never takes zone damage and is never included in any Danger Zone HP/audio/visual feedback.

### E15 — `ZONE_HOP_INTERVAL` misalignment with phase boundaries in round 3

In round 0/1, `T_LETHAL − T_CLOSE = 30s` divides evenly by `ZONE_HOP_INTERVAL = 2.0s` (15 hops). In round 2 (F6 tempo), `T_LETHAL_eff − T_CLOSE_eff = 22.5s` does NOT divide evenly by 2.0s (11.25 hops) — the last scheduled hop before `LETHAL` lands at `t=88s` (44th hop from `t=67.5s`, `elapsed_closing=20.5s`, `frac ≈ 0.911`, `radius ≈ 191`), 2 seconds before `LETHAL`'s hard snap to 150 at `t=90s`. This is harmless: `LETHAL`'s signal-driven immediate snap (Rule 4) does not depend on hop alignment — it always fires exactly at `T_LETHAL_eff` regardless of where the hop cadence landed.

## Dependencies

### Upstream (this system depends on)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Round State Machine** | Hard | Listens to `round_started(round_index)`, `round_ended(round_index)`, `danger_zone_phase_changed(new_phase)`. Pulls `get_round_timer() -> float`, `get_round_index() -> int`. | RSM owns all timing; Danger Zone is a pure responder (Rule 1). Confirmed bidirectional: round-state-machine.md's Interactions table already lists Danger Zone as the consumer of `danger_zone_phase_changed`. |
| **Arena / Map Loader** | Hard | Calls `get_arena_center() -> Vector2`, `get_arena_bounds() -> Rect2` once per `round_started`. | Confirmed bidirectional: arena-map-loader.md's Downstream table already lists Danger Zone as a hard dependent of these two accessors. |
| **Health & Damage** | Hard | Calls `apply_damage(target, dot_tick, HitLocation.BODY, Vector2.ZERO) -> DamageResult` per flushed tick (Formula F2). | Confirmed bidirectional: health-damage.md's Rule 6/Downstream table already lists Danger Zone as a hard caller of `apply_damage`. |

### Downstream (systems that depend on this one)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **HUD** (not yet authored, system #17) | Soft | May read `get_zone_phase() -> DangerZonePhase` / `get_zone_radius() -> float`, OR listen to RSM's `danger_zone_phase_changed` directly. | Per RSM's own UI Requirements table (V1 phase indicator). Not required for MVP HUD. **When HUD is authored, its GDD must list Danger Zone (or RSM) as a dependency for this reason.** |
| **Bot AI** (not yet authored, system #16) | Soft (future) | May read `get_zone_radius()` for traversal-cost weighting. | Not required for MVP Bot AI. **When Bot AI is authored, if it consumes zone radius, its GDD must list Danger Zone as a dependency.** |
| **Audio** | Push | Danger Zone calls `AudioBus.play_sfx_2d("danger_zone_proximity_hum", position)` / stop, per stickman crossing the boundary. | See Visual/Audio Requirements. audio.md already anticipates this catalog entry ("danger-zone proximity hum"). |
| **Stat Tracking** (V1, not yet authored, system #19) | Soft (future) | Must exclude `killer == null` (environmental) deaths from any "kills credited to player" tally. | Per Rule 7. Not required for MVP (MVP Stat Tracking is a single `total_wins` integer). |

### Shared Resources

- **`DangerZone`** (autoload or scene-tree node, location TBD in architecture phase): owns the phase-response state machine (Rule/States table), the per-stickman `zone_dot_accum` map, the hop timer, and the boundary `Line2D` + desaturation overlay node references. Public accessors: `get_zone_phase() -> DangerZonePhase` (reuses RSM's enum), `get_zone_radius() -> float` (both read-only from outside).
- **`DangerZonePhase` enum** — reused verbatim from RSM's Shared Resources (`SAFE`/`WARNING`/`CLOSING`/`LETHAL`); Danger Zone does not define a competing enum. Its own internal `HALTED` bookkeeping value is a Danger-Zone-private addition, never exposed to RSM or other systems (RSM never needs to know Danger Zone is dormant — it simply doesn't emit signals between `round_ended` and the next `round_started`).

### Bidirectional Consistency Note

Status of the bidirectional rule against currently-authored GDDs (verified 2026-07-16):
- **Round State Machine** ✓ already lists Danger Zone as a hard downstream dependent (Interactions table + Downstream Dependencies table + Bidirectional Consistency Note: "Danger Zone (#15, not yet authored): Hard upstream — listens to `danger_zone_phase_changed`... RSM does NOT own DoT rate / shrink curve"). No RSM edits required.
- **Arena / Map Loader** ✓ already lists Danger Zone as a hard downstream dependent of `get_arena_center()`/`get_arena_bounds()`, and already lists the bidirectional obligation in its own Bidirectional Consistency Note ("Danger Zone (not yet authored): must list Arena / Map Loader as a hard dependent"). Satisfied above.
- **Health & Damage** ✓ already lists Danger Zone as a hard dependent in its Downstream table and its own Rule 6 damage-sources table. No H&D edits required.
- **HUD** (not yet authored): when authored, must list Danger Zone (or RSM) as a soft dependency if it implements the V1 phase indicator.
- **Bot AI** (not yet authored): when authored, must list Danger Zone as a soft dependency IF it consumes zone-radius traversal hints; otherwise no listing is required.
- **Audio** already anticipates the "danger-zone proximity hum" catalog entry (audio.md line 86) — no Audio GDD edit required; the association is now formalized by this doc's Visual/Audio Requirements section.

**Action**: no updates required to Round State Machine, Arena / Map Loader, or Health & Damage GDDs (all three already conform, verified above). Future HUD and Bot AI GDDs must respect the bidirectional rule when authored, per the notes above.

## Tuning Knobs

### Curve knobs (shape of the shrink and pressure escalation — tuned via mathematical modeling)

| Knob | Default | Safe Range | Category | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| `ZONE_MAX_RADIUS` | **625 px** | 550–650 px | Curve | Below the derived usable-corner distance (~622): far corners take `SAFE`-phase DoT — feels unfair, punishes exploring the map before any warning exists | Approaching the bounds-diagonal clamp (734): the `SAFE` circle's off-screen arcs (E8) become more pronounced; beyond 734 the formula's `min()` clamp overrides the value entirely |
| `ZONE_MIN_RADIUS` | **150 px** | 100–220 px | Curve | <100 px: final space is smaller than 2 stickman body-widths — endgame becomes a degenerate pixel-hunt, not a "decisive confrontation" | >220 px: `LETHAL` no longer feels final — multiple stickmen can avoid each other indefinitely inside the last circle, undermining Pillar 3 |
| `ZONE_DOT_RATE[CLOSING]` | **10 HP/s** | 5–20 HP/s | Curve | <5: a full-HP straggler can survive the entire 30s `CLOSING` window outside the zone — undermines the "commit or die" pressure | >20: `CLOSING` becomes as lethal as `LETHAL` — collapses the escalation curve into a single step, losing the "mounting dread" arc (Art Bible 2.4) |
| `ZONE_DOT_RATE[LETHAL]` | **20 HP/s** | 10–40 HP/s | Curve | <10: RSM's `ROUND_HARD_TIMEOUT=180s` becomes more likely to fire before resolution (RSM OQ-RSM-01 target: <5% timeout rate) | >40: a single accidental step outside the final circle is an instant, unavoidable death — feels punishing rather than tense |

### Gate knobs (pacing — tuned via session-length targets)

| Knob | Default | Safe Range | Category | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| `ZONE_HOP_INTERVAL` | **2.0 s** | 1.0–4.0 s | Gate/Feel | <1.0s: hops become frequent enough to look almost continuous — undermines the "hand redrawing it" Art Bible read | >4.0s: the boundary appears to freeze for uncomfortably long stretches; players may not register that `CLOSING` has started at all until several seconds in |
| `ZONE_DESATURATION_RAMP` | **3.0 s** | 2.0–5.0 s | Feel | <2.0s: the cool-shift reads as an abrupt flash rather than a "mood change," undercutting the "mounting dread" target (Art Bible 2.4) | >5.0s: the ramp lags noticeably behind the `CLOSING` phase's other cues (boundary starts shrinking well before the screen finishes desaturating) |

### Referenced (owned elsewhere — do not re-tune here)

| Knob | Owner | Notes |
|---|---|---|
| `rsm_danger_zone_t_warn` (60s) | Round State Machine | Phase boundary timing — tune in round-state-machine.md, not here. |
| `rsm_danger_zone_t_close` (90s) | Round State Machine | Same. |
| `rsm_danger_zone_t_lethal` (120s) | Round State Machine | Same. |
| `rsm_round3_tempo_factor` (0.75) | Round State Machine | Same. |
| `rsm_round_hard_timeout` (180s) | Round State Machine | The safety-valve ceiling `LETHAL`'s DoT rate is calibrated against (Rule 5 rationale) — not owned here. |

### Locked (not knobs — change requires GDD revision)

| Locked value | Value | Reason |
|---|---|---|
| `ZONE_DOT_RATE[SAFE]` | 0 | Structural — `SAFE`'s radius already covers 100% of the usable area (Formula F3); a nonzero rate here would be unreachable and meaningless. |
| `ZONE_DOT_RATE[WARNING]` | 0 | Deliberate design choice (Rule 5) — matches the pre-existing registry note on `rsm_danger_zone_t_warn`. Changing this to nonzero requires resolving Open Question OQ-DZ-1 first. |
| Zone always centers on `ArenaCenter` | Locked MVP | No off-center or multi-zone geometry in MVP. A future mode (e.g., a moving zone) would require a new GDD revision. |
| Zone shape = circle | Locked MVP | No alternative shapes (square, polygon) considered — matches the "chalk-drawn circle" Art Bible signature visual exactly. |
| Knockback on DoT = always `Vector2.ZERO` | Locked | Pillar 1 — the zone must never compound HP pressure with a positional/control penalty (Rule 5). |

### Knob Interactions

- `ZONE_MAX_RADIUS × ZONE_MIN_RADIUS`: jointly define the total shrink distance the `CLOSING` phase must cover (475 px at defaults). This distance, divided by the `CLOSING` window duration (30s or 22.5s), determines the average px/s shrink speed — a purely derived quantity, not directly tunable, but worth recomputing whenever either radius changes.
- `ZONE_DOT_RATE[LETHAL] × rsm_round_hard_timeout`: `LETHAL` runs from `T_LETHAL_eff` (120s or 90s) to the hard timeout (180s, unscaled) — a 60s or 90s window. At the default 20 HP/s, a full-HP straggler outside the zone dies in 5s regardless of which round; this ratio should stay favorable to "force resolution well before 180s" per RSM's own OQ-RSM-01 target.
- `ZONE_HOP_INTERVAL × (T_LETHAL_eff − T_CLOSE_eff)`: in round 3, these do not divide evenly (Edge Case E15) — harmless by construction (LETHAL's snap is signal-driven, not hop-driven), but worth re-verifying if `ZONE_HOP_INTERVAL` is retuned.

### Tuning Workflow

1. **Sprint (post-Movement/Combat/Weapons playtest)**: validate `ZONE_DOT_RATE[CLOSING]` and `ZONE_DOT_RATE[LETHAL]` against RSM's own round-duration/timeout tracking (RSM OQ-RSM-01). If timeout rate exceeds RSM's 5% target, raise `LETHAL`'s rate first (it is the more targeted lever) before touching `CLOSING`.
2. Tune `ZONE_HOP_INTERVAL` and `ZONE_DESATURATION_RAMP` purely by feel — lead designer / art-director sign-off after watching several `CLOSING` sequences in a running build (per Visual Quality acceptance criteria below).
3. `ZONE_MAX_RADIUS`/`ZONE_MIN_RADIUS` should not be re-tuned casually — both are geometry-derived (Formula F3) or prototype-validated (F3/Rule 3). Any change should be justified against the same derivation, not adjusted by feel alone.

## Visual/Audio Requirements

### Visual

| Visual element | Owner | Trigger / Timing |
|---|---|---|
| Boundary `Line2D` (Crayon Red `#D94F3D`, 4px stroke, 48-segment circle, `WobbleSprite.apply_to()` applied) | Danger Zone (this system) | Hidden during `SAFE`/`HALTED`. Visible from `WARNING` entry through `LETHAL`. Redraws only at hop instants during `CLOSING` (Rule 4); static-but-wobbling during `SAFE`→`WARNING` hold and during `LETHAL`. |
| Cool desaturation overlay (–20% scene saturation, red line exempted) | Danger Zone (this system) | Ramps in over `ZONE_DESATURATION_RAMP = 3.0s` on `CLOSING` entry; holds through `LETHAL`; clears instantly on `round_ended`. Implementation mechanism (CanvasModulate vs. shader) TBD — Open Question OQ-DZ-4. |
| Hazard proximity inner-stroke (pit/spike `Polygon2D` red highlight) | **NOT owned by this system** (Rule 10) | Out of scope — flagged as Open Question OQ-DZ-2 pending a dedicated Hazard system GDD. |
| HP bar reaction to zone DoT ticks | HUD (per health-damage.md's existing per-hit visual contract) | Each flushed tick (Formula F2) is a normal `apply_damage` call — HUD's existing "health bar animates old→new over 0.15s" behavior applies unchanged. Danger Zone does NOT trigger Combat's impact-star/wobble-spike visual (that trigger is Combat-specific per health-damage.md's Visual Requirements table — Danger Zone bypasses Combat entirely, so no impact star appears for a zone tick). |

**Why no impact star on zone ticks**: health-damage.md's per-hit visual feedback (hand-drawn impact star, wobble-intensity spike) is explicitly triggered BY Combat, not by Health & Damage itself ("Combat triggers; VFX & Camera execute"). Danger Zone calls `apply_damage` directly, bypassing Combat — so a zone tick produces only the HUD bar's own damage-tick animation, never a combat-style impact star. This is intentional: at up to 20 flushes/second during `LETHAL`, a Combat-style impact star per tick would be visual spam; the HUD bar alone communicates "you are taking zone damage" clearly without competing with Tier 1-2 combat feedback (Pillar 1 hierarchy).

### Audio

| Event | SFX | Trigger | Notes |
|---|---|---|---|
| **Danger-zone proximity hum** | `danger_zone_proximity_hum` (Audio catalog, already anticipated in audio.md Round-category row) | Starts looping on any stickman's transition from inside→outside the boundary; stops on outside→inside. | Positional (`play_sfx_2d` at the stickman's position) so it reads as "this specific body is exposed," not a global alarm. |
| **Boundary hop redraw** | *(no dedicated SFX in MVP)* | — | Flagged as Asset Spec candidate (Open Question OQ-DZ-3) for a future subtle "scratch" accent per hop, if playtest feedback suggests the visual hop alone is insufficient. Not required for MVP ship. |
| **Phase-transition stings** | *(none — deliberately no dedicated audio cue for `WARNING`/`CLOSING`/`LETHAL` transitions)* | — | The boundary becoming visible (`WARNING`) and the desaturation ramp starting (`CLOSING`) are considered sufficient telegraphing on their own. Revisit only if playtest reports players missing the phase change. |

Danger Zone does NOT own: hit SFX (Combat), death dissolve SFX (Pre/Post-Round Screens), the round-intro chalk-circle scratch (RSM), or any weapon SFX.

> **📌 Asset Spec Flag** — After the Art Bible's audio sections are finalized, run `/asset-spec system:danger-zone` to produce the `danger_zone_proximity_hum` loop's exact audio specification (loop point, volume curve vs. distance-outside-boundary, layering behavior for multiple simultaneously-exposed stickmen).

## UI Requirements

Danger Zone has **no UI surfaces of its own** in MVP — it never touches a `Control` node. Its only UI-adjacent contribution is the pair of read-only accessors (`get_zone_phase()`, `get_zone_radius()`) exposed for a possible future HUD phase indicator (per round-state-machine.md's own UI Requirements table: "Danger Zone phase indicator (V1)... color-coded edge effect: SAFE no indicator, WARNING yellow pulse, CLOSING red pulse, LETHAL solid red"). This indicator is explicitly V1 scope, not MVP — the boundary `Line2D` itself is considered sufficient MVP communication of zone state (Pillar 1: the in-world boundary IS the indicator; no redundant UI chrome needed, consistent with the negative UI requirement documented in round-state-machine.md: "no on-screen prompt... the [in-world visual] IS the visual cue").

> **📌 UX Flag — Danger Zone**: when the HUD GDD (#17) is authored, it should decide whether the V1 phase indicator reads directly from Danger Zone's accessors or from RSM's `danger_zone_phase_changed` signal — either satisfies the same requirement; this is a HUD-authoring decision, not a Danger Zone one.

## Acceptance Criteria

### H1 — Radius Schedule Formula Correctness (Logic, BLOCKING) [pure logic]

Test location: `tests/unit/danger_zone/radius_schedule_test.gd`

- **AC-DZ-1.1** [pure logic]: GIVEN `phase = SAFE` or `phase = WARNING`, WHEN Formula F1 is evaluated, THEN `radius == 625.0` exactly.
- **AC-DZ-1.2** [pure logic]: GIVEN `phase = LETHAL`, WHEN Formula F1 is evaluated, THEN `radius == 150.0` exactly, regardless of any prior `CLOSING` hop value.
- **AC-DZ-1.3** [pure logic]: GIVEN `round_index = 0`, `elapsed_closing = 0` (the instant `CLOSING` begins), WHEN F1 is evaluated at the first hop, THEN `frac == 0.0` and `radius == 625.0`.
- **AC-DZ-1.4** [pure logic]: GIVEN `round_index = 0`, `elapsed_closing = 30` (the full standard `CLOSING` window), WHEN F1 is evaluated, THEN `frac == 1.0` and `radius == 150.0`.
- **AC-DZ-1.5** [pure logic]: GIVEN `round_index = 0`, `elapsed_closing = 15` (midpoint), WHEN F1 is evaluated, THEN `radius == lerp(625, 150, 0.5) == 387.5`.
- **AC-DZ-1.6** [pure logic]: GIVEN `round_index = 2` (F6 tempo active), `elapsed_closing = 22.5` (the full round-3 `CLOSING` window), WHEN F1 is evaluated, THEN `frac == 1.0` and `radius == 150.0`.
- **AC-DZ-1.7** [pure logic]: GIVEN `round_index = 2`, `elapsed_closing = 11.25` (round-3 midpoint), WHEN F1 is evaluated, THEN `radius == 387.5` (same midpoint value as round 0/1's midpoint — confirms the interpolation shape is identical, only the time axis is compressed).
- **AC-DZ-1.8** [pure logic]: GIVEN `elapsed_closing > (T_LETHAL_eff − T_CLOSE_eff)` (an out-of-range input, defensive), WHEN F1 is evaluated, THEN `frac` is clamped to `1.0` and `radius == 150.0` (no overshoot below the min radius).
- **AC-DZ-1.9** [pure logic]: GIVEN Formula F3's derivation inputs (`ARENA_OUTER_WIDTH=1280`, `ARENA_OUTER_HEIGHT=720`, `WALL_INSET_X=90`, `WALL_INSET_Y=70`), WHEN the usable-corner-distance calculation is run, THEN the result is `621.8 ± 0.1` px, AND `ZONE_MAX_RADIUS = 625` is confirmed `>=` that value.

### H2 — DoT Accumulation (Logic + Sim, BLOCKING) [sim, frame-counted]

Test location: `tests/unit/danger_zone/dot_accumulation_test.gd`

- **AC-DZ-2.1** [sim, frame-counted]: GIVEN a stickman positioned at `distance = radius + 50` (50px outside, `phase = CLOSING`, rate=10 HP/s), WHEN `simulate_frames(6, delta=1/60)` runs (≈0.1s), THEN exactly 1 `apply_damage` call has fired with `base_damage == 1`.
- **AC-DZ-2.2** [sim, frame-counted]: GIVEN the same setup, WHEN `simulate_frames(60, delta=1/60)` runs (1.0s of continuous exposure), THEN the cumulative `base_damage` applied across all flushes sums to `10` (± 1, accounting for accumulator remainder at the sample boundary).
- **AC-DZ-2.3** [sim, frame-counted]: GIVEN a stickman outside the zone accumulating (`zone_dot_accum = 0.8`, `phase = CLOSING`), WHEN the stickman's position crosses back inside the boundary on the next frame, THEN `zone_dot_accum` resets to `0.0` immediately, with NO `apply_damage` call for the abandoned `0.8`.
- **AC-DZ-2.4** [pure logic]: GIVEN `distance == current_radius` exactly, WHEN the boundary check runs, THEN the stickman is treated as INSIDE (no accrual) — confirms the strict `>` convention (E9).
- **AC-DZ-2.5** [sim, frame-counted]: GIVEN a dead stickman (`is_alive() == false`) positioned outside the boundary during `LETHAL`, WHEN `simulate_frames(120, delta=1/60)` runs (2.0s), THEN zero `apply_damage` calls are made for that stickman.
- **AC-DZ-2.6** [pure logic]: GIVEN every `apply_damage` call Danger Zone makes, WHEN the call's arguments are inspected, THEN `knockback == Vector2.ZERO` and `hit_location == HitLocation.BODY` in every case, with no exceptions.

### H3 — Round Boundary Integration (Integration, BLOCKING)

Test location: `tests/integration/danger_zone/round_boundary_test.gd`

- **AC-DZ-3.1**: GIVEN Danger Zone is `HALTED`, WHEN `round_started(round_index)` fires, THEN `phase == SAFE`, `radius == 625.0`, boundary `Line2D.visible == false`, and every stickman's `zone_dot_accum == 0.0`.
- **AC-DZ-3.2**: GIVEN Danger Zone is active in any phase (`WARNING`/`CLOSING`/`LETHAL`), WHEN `round_ended(round_index)` fires, THEN Danger Zone transitions to `HALTED`, the DoT loop stops running, `Line2D.visible == false`, and the desaturation overlay resets to 0% within the same frame.
- **AC-DZ-3.3**: GIVEN a fresh round, WHEN `danger_zone_phase_changed(WARNING)` fires, THEN `Line2D.visible` becomes `true` within the same frame, and `radius` remains `625.0`.
- **AC-DZ-3.4**: GIVEN `phase == WARNING`, WHEN `danger_zone_phase_changed(CLOSING)` fires, THEN the internal hop timer resets to `0.0` and the radius does NOT change until the first hop fires 2.0s later.
- **AC-DZ-3.5**: GIVEN `phase == CLOSING` at any radius, WHEN `danger_zone_phase_changed(LETHAL)` fires, THEN `radius` snaps to `150.0` within the same frame — NOT on the next scheduled hop.
- **AC-DZ-3.6**: GIVEN a best-of-3 match reaching round 3 (`round_index == 2`), WHEN `round_started(2)` fires, THEN Danger Zone correctly reads `round_index == 2` for all subsequent F1 evaluations (via `RoundStateMachine.get_round_index()`), applying the F6 tempo factor.
- **AC-DZ-3.7**: GIVEN Danger Zone is running under a paused game tree (`get_tree().paused == true`), WHEN N physics frames are advanced via `simulate_frames(N)`, THEN neither the hop timer nor any `zone_dot_accum` advances (Danger Zone is a standard PAUSABLE node — E5).

### H4 — Corpse Immunity & Killer Attribution (Logic, BLOCKING)

Test location: `tests/unit/danger_zone/killer_attribution_test.gd`

- **AC-DZ-4.1**: GIVEN a stickman at `current_hp = 1` outside the boundary during `LETHAL`, WHEN the next DoT flush fires, THEN `HealthDamage.apply_damage` is called (H&D's own clamp reduces the applied amount to 1, per health-damage.md Rule 7 — Danger Zone does not need to pre-clamp), the stickman's `current_hp` reaches `0`, and the `died` signal fires with `killer == null`.
- **AC-DZ-4.2**: GIVEN RSM observes a `died` signal with `killer == null` originating from a Danger Zone tick, WHEN RSM's win-condition logic (F4) processes it, THEN the death is counted toward `alive_count` exactly like any other death — no special-casing required on RSM's side (confirms RSM E16's existing handling is sufficient and this GDD introduces no new RSM obligation).
- **AC-DZ-4.3**: GIVEN a stickman with `current_hp == 0` (already dead) is somehow still present in Danger Zone's iteration list (defensive), WHEN the per-frame loop runs, THEN Rule 6's `is_alive()` check skips it before any distance calculation — zero `apply_damage` calls, zero `zone_dot_accum` mutation.

### H5 — Visual Hop Cadence & Boundary Sync (Sim + Visual, BLOCKING for sync / ADVISORY for polish)

Test location: `tests/integration/danger_zone/hop_cadence_test.gd` + `production/qa/evidence/`

- **AC-DZ-5.1** [sim, frame-counted, BLOCKING]: GIVEN `phase == CLOSING`, WHEN `simulate_frames` advances exactly `ZONE_HOP_INTERVAL` worth of ticks (120 frames at 60Hz = 2.0s) without crossing a phase boundary, THEN the `Line2D.points` array is regenerated exactly once, matching the radius computed by Formula F1 at that instant.
- **AC-DZ-5.2** [sim, frame-counted, BLOCKING]: GIVEN `phase == CLOSING` mid-hop-interval (e.g., 1.0s since the last hop), WHEN a stickman's distance-to-center is checked against `current_radius`, THEN the value used is the LAST HOPPED radius (not a continuously-interpolated one) — confirms the boundary-check and the rendered line always agree (Rule 4's core legibility guarantee).
- **AC-DZ-5.3** [visual, ADVISORY]: GIVEN the game running in a browser build during `CLOSING`, WHEN observed for the full 30s window, THEN the boundary is visibly perceived as moving in discrete jumps rather than a smooth animation. Sign-off: lead designer + art-director, screenshot/video evidence in `production/qa/evidence/danger-zone-hops-[date].png`.
- **AC-DZ-5.4** [visual, ADVISORY]: GIVEN `CLOSING` entry, WHEN observed, THEN the cool desaturation ramps in over approximately 3 seconds and the boundary `Line2D` visibly retains full saturation throughout (the exemption is perceptible, not just numerically correct). Sign-off: art-director.

### H6 — Performance (Logic, BLOCKING)

Test location: `tests/integration/danger_zone/perf_test.gd`

- **AC-DZ-6.1**: GIVEN 4 alive stickmen, all outside the boundary during `LETHAL` (worst-case: highest DoT rate, maximum flush frequency), WHEN profiled over 300 frames, THEN Danger Zone's `_physics_process` cost averages `≤ 0.05ms`, worst-case spike `≤ 0.2ms` (matching the performance bar set by RSM's own AC-RSM-6.2 and H&D's AC).
- **AC-DZ-6.2**: GIVEN the boundary `Line2D` redraw (48 points) firing once every 2.0s, WHEN profiled, THEN the redraw itself contributes negligible one-frame cost (`< 0.05ms`) — it is not a per-frame operation.

### H7 — Cross-Round Reset Correctness (Integration, BLOCKING)

Test location: `tests/integration/danger_zone/reset_test.gd`

- **AC-DZ-7.1**: GIVEN a completed round 0 ending in `LETHAL` with several stickmen mid-`zone_dot_accum`, WHEN round 1's `round_started` fires, THEN every stickman's `zone_dot_accum` reads `0.0`, `phase == SAFE`, and `radius == 625.0` — no state leaks across the round boundary.
- **AC-DZ-7.2**: GIVEN a full best-of-3 match (3 rounds), WHEN each round's phase-transition sequence is inspected, THEN round 0 and round 1 both show `CLOSING` lasting 30s and round 2 shows `CLOSING` lasting 22.5s (F6 tempo confirmed applied only in round 2).

### Story Classification

| Group | Story Type | Gate Level | Test location |
|---|---|---|---|
| H1 (Radius Schedule) | Logic | BLOCKING | `tests/unit/danger_zone/radius_schedule_test.gd` |
| H2 (DoT Accumulation) | Logic | BLOCKING | `tests/unit/danger_zone/dot_accumulation_test.gd` |
| H3 (Round Boundary Integration) | Integration | BLOCKING | `tests/integration/danger_zone/round_boundary_test.gd` |
| H4 (Corpse Immunity / Killer Attribution) | Logic | BLOCKING | `tests/unit/danger_zone/killer_attribution_test.gd` |
| H5 (Hop Cadence / Boundary Sync) | Logic (sync) + Visual (polish) | BLOCKING (sync) / ADVISORY (polish) | `tests/integration/danger_zone/hop_cadence_test.gd` + `production/qa/evidence/` |
| H6 (Performance) | Logic | BLOCKING | `tests/integration/danger_zone/perf_test.gd` |
| H7 (Cross-Round Reset) | Integration | BLOCKING | `tests/integration/danger_zone/reset_test.gd` |

### QA Notes

- All frame-counted ACs (H2, H3.7, H5.1/5.2) use the same injectable clock pattern established by round-state-machine.md's `time_provider` (Shared Resources) — no wall-clock waits anywhere in this test suite, per project testing standards.
- H1's formula tests require zero scene setup — they are pure function evaluations and should be the fastest, most stable tests in this suite.
- H5.3/5.4 (visual ADVISORY) cannot be reduced to automated assertions; they require human sign-off exactly like RSM's AC-VA-03 (round-3 zone speed) and Arena's AC-VQ series.

## Open Questions

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-DZ-1 | Is `ZONE_DOT_RATE[WARNING] = 0` (telegraph-only, no damage) the right call, or should WARNING carry a low escalating rate (e.g., 5 HP/s) as originally suggested? Since `WARNING`'s radius never shrinks from `ZONE_MAX_RADIUS`, this is functionally unreachable on the canonical arena either way — the question is purely whether to keep the registry's existing "no DoT" framing or add a defensive nonzero value for future/non-canonical arenas. | game-designer + playtest | Default: keep 0, matching the pre-existing `rsm_danger_zone_t_warn` registry note. Revisit only if a future non-canonical arena makes `WARNING` radius genuinely reachable. | Low priority — MVP default stands |
| OQ-DZ-2 | Arena / Map Loader's Rule 10 refers to "the Hazard / Danger Zone system" as the consumer of pit/spike `Area2D` signals — but this GDD explicitly does NOT claim that scope (Rule 10). Should a dedicated Hazard system GDD be authored, or should Danger Zone's scope be formally expanded to include hazard damage? | game-designer + level-designer | Recommend authoring a separate Hazard system GDD (pit/spike damage has its own placement rules, visual language, and no round-timer dependency — a poor fit for this system's narrow "shrinking-boundary pressure" identity). Flag to `/map-systems` for systems-index reconciliation. | Before Bot AI GDD (Bot AI's traversal-cost model needs to know which system owns hazard avoidance) |
| OQ-DZ-3 | Should the boundary's hop redraw have a dedicated subtle "scratch" SFX accent, or is the visual hop + wobble shader + proximity hum sufficient MVP feedback? | sound-designer + playtest | Default: no dedicated SFX for MVP. Revisit in the first playtest report if testers report the hop feels visually-only / audio-disconnected. | MVP playtest week |
| OQ-DZ-4 | What Godot mechanism implements the cool desaturation overlay (Rule 9) — a `CanvasModulate` node, a full-screen `ColorRect` with a shader, or a Camera post-process? | technical-artist + gameplay-programmer | Decide during architecture phase; this GDD locks only the trigger timing (`CLOSING` entry), ramp duration (3.0s), and the red-line exemption. | Architecture phase |
| OQ-DZ-5 | Should `get_zone_radius()`/`get_zone_phase()` accessors be implemented now (MVP) even though no MVP consumer needs them yet, or deferred until HUD/Bot AI actually require them? | gameplay-programmer + game-designer | Default: implement now as trivial read-only accessors (near-zero cost) — avoids a later API-surface negotiation when HUD/Bot AI are authored. | Implementation, low priority |
| OQ-DZ-6 | health-damage.md's documented `apply_damage` signature does not show an explicit `killer` parameter, despite its own Rule 6/Edge Cases discussing killer attribution (including the `killer=null` DoT case this GDD relies on). Should H&D's GDD be revised to show the parameter explicitly? | systems-designer (H&D author) | Flag to H&D's next revision pass — H&D is still Status: In Design, not Approved, so this is an open item on that doc, not a blocker here. Danger Zone's own calls are written exactly per this task's binding contract (`apply_damage(target, dot_tick, BODY, Vector2.ZERO)`) and rely on H&D defaulting `killer=null`. | Before Health & Damage moves to Approved |
| OQ-DZ-7 | Is `ZONE_DOT_RATE[LETHAL] = 20 HP/s` sufficient to keep round-timeout rate under RSM's 5% target (RSM OQ-RSM-01), or does it need to be raised once real playtest data exists? | game-designer + playtest | Track timeout-trigger frequency in the same MVP playtest pass RSM already scheduled (Sprint 1 Week 4). If timeouts exceed 5%, raise `LETHAL`'s rate before touching `CLOSING`'s (see Tuning Workflow). | Sprint 1 Week 4 (shared with RSM's own OQ-RSM-01 pass) |
