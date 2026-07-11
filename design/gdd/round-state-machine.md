# Round State Machine

> **Status**: Approved (2026-07-05 — lean re-check passed; see review log)
> **Author**: Francesco Guidieri + game-designer (orchestrator) + systems-designer + creative-director + qa-lead
> **Last Updated**: 2026-07-05
> **Implements Pillar**: Round Veloci, Decisioni Grosse (Pillar 3) — primary; Vittoria Che Si Sente (Pillar 4) — primary
> **System Layer**: Core Gameplay
> **Priority Tier**: MVP

## Overview

The **Round State Machine (RSM)** is the lifecycle conductor of Stickbrawl Arena: it owns the round arc (2-3 minutes from drop-in to kill-shot), the match arc (best-of-3, first to 2 wins), and the breaks between (kill-shot freeze, post-round display, next-round transition). RSM is a deterministic 7-state FSM (`MatchSetup → RoundIntro → Fighting → KillShot → PostRound → MatchEnd`, plus a terminal `Error` state for unrecoverable load failures) plus a `PAUSED` overlay flag. It coordinates 7 surrounding systems via signals: it calls `Arena.request_load`/`request_unload`, calls `Camera.kill_shot_freeze`, calls `Audio.play_music` (once per match) and `play_sting` (once per round), emits `round_started`/`round_ended` for Weapons spawn/cleanup, emits `danger_zone_phase_changed` for the Danger Zone system, observes `H&D.died` to detect last-man-standing, and persists `match_id` + `total_wins` to Save/Load. RSM owns the round timer (180s hard timeout), the Danger Zone schedule (60/90/120s phase boundaries with a 0.75× tempo factor on round 3), the simultaneous-deaths arbitration (DRAW = no win credited), and the timeout resolution (highest-HP wins; ties = DRAW). RSM does NOT own the visual treatment of the kill-shot, post-round screens, or trophy slam — those belong to Pre/Post-Round Screens (system #18) which subscribes to RSM's signals. The per-state separation keeps RSM compact: per-state behavior tables, transition rules, and signal contracts fit on one page each, keeping the round lifecycle legible across the entire codebase.

## Player Fantasy

### Player Engagement: Indirect (with two direct moments)

The player never thinks about RSM. They don't see "you're in state PostRound." They feel its effects entirely through other systems' visual + audio reactions. But twice per match, the RSM's structure becomes intensely felt:

1. **The kill-shot beat** — when the last opponent falls and the world freezes for 0.4s + the trophy slams in for 1.6s. RSM is the system that decides this is happening NOW.
2. **The "round 3" moment** — when the score is 1-1 and the next round is the deciding game. RSM owns the entire psychological weight of "this round is different."

### Anchor Fantasy

> **"Round 1 is a question. Round 2 is an answer. Round 3 is a reckoning."**

A best-of-3 isn't three rounds — it's a **3-act narrative compressed into 5 minutes**. The RSM is the system that turns "4 stickmen + 4 weapons + 1 arena" into a story.

You won round 1 by accident — the bomb timer caught two bots in a corner. Round 2 starts and you can feel the difference: the bots play tighter, you play tighter, and now you actually *want* the win. You lose round 2 to a slingshot headshot you didn't see coming. Round 3 begins and your hands are warm. You know which corner the chalk-ring loves bombs. You know the danger zone closes 25% faster in round 3 (RSM's F6 tempo factor — the system itself is escalating with the stakes). You're not the same player who started this match three minutes ago. You're a player who has *learned this match*.

### Pillar Anchor

- **Pillar 4 (Vittoria Che Si Sente) — primary**: the kill-shot moment IS the RSM transitioning from `Fighting` to `KillShot` and triggering Camera + Audio. The win is a physical event because RSM is the system that says "now."
- **Pillar 3 (Round Veloci, Decisioni Grosse) — primary**: 180s round timeout, 60/90/120s danger zone schedule. RSM is the keeper of compression — every round is short, every match is short, no fat. The "every 10 seconds a decision" cadence is bounded at the round level by RSM's timer ceiling.
- **Pillar 1 (Caos Leggibile) — supporting**: RSM produces clean state transitions. A round either ends because someone died (KillShot path) OR because time expired (PostRound direct path). The player can always tell which happened from the visual treatment — RSM doesn't conflate the two.
- **Pillar 2 (Le Armi Sono il Dramma) — supporting**: RSM's `round_started` signal is the cue Weapons listens to to spawn the 4 chalk-ring weapons. Every round is a fresh weapon distribution roll (per Weapons W-F7). RSM is the timing layer that makes loot drama possible.

### Tone Voice — secondary anchors

- *"The round ends. Everything stops. You breathe. Then the page turns."* — defends the 1.6s `KILL_SHOT_DISPLAY_DURATION` and 3.0s `POST_ROUND_DISPLAY_DURATION`. The pause between rounds is the rhythm-keeper of the dopamine loop. Cut it shorter and the win deflates; longer and momentum dies.
- *"Three minutes. No second chances. The arena starts closing the moment you arrive."* — defends the 180s ceiling + 60s safe phase. The round-level pressure curve is part of the fantasy.

### Design Test

> **"Does round 3 of a 1-1 match feel measurably different from round 1, on the same arena, with the same weapons available?"**

If yes, RSM is doing its job: the F6 tempo acceleration, the player's accumulated arena knowledge, the score pressure all combine to make the deciding round feel like its own thing. If no, the RSM is just a stopwatch — round 3 is just round 1 numbered differently — and Pillar 4's promise of narrative through structure has failed.

## Detailed Design

### Core Rules

**Rule 1 — The 7-State FSM (no Danger Zone state)**

RSM is a deterministic, non-reentrant FSM with exactly 7 named states:

1. `MATCH_SETUP` — pre-match init
2. `ROUND_INTRO` — per-round drop-in (stickmen frozen, intro circle expanding)
3. `FIGHTING` — primary gameplay (Danger Zone phases are flags WITHIN this state)
4. `KILL_SHOT` — climactic freeze-frame (camera freeze + sting)
5. `POST_ROUND` — results display + match-end check
6. `MATCH_END` — match victory/defeat screen
7. `ERROR` — terminal error state (unrecoverable arena load failure — see Rule 13)

`PAUSED` is NOT an 8th state — it is a boolean overlay flag (`_is_paused: bool`) assertable in any state EXCEPT `KILL_SHOT` and `ERROR`. See Rule 8 for full pause semantics.

The Danger Zone is implemented as a **flag/phase WITHIN `FIGHTING`** (`danger_zone_active: bool`, `danger_zone_phase: SAFE/WARNING/CLOSING/LETHAL`), NOT a separate state. Rationale: a 7th state would double the FSM transition table without functional gain — the Danger Zone system independently owns its own behavior; RSM only owns the phase-boundary signaling.

**Rule 2 — `MATCH_SETUP` Behavior**

Entered exactly once per match.

- **Defensive unload-if-loaded (idempotent guard)**: calls `arena_loader.request_unload()` FIRST. If the loader is `Idle`, this is a no-op (per Arena edge-case handling — no error). If an arena is still loaded (the match-over path leaves the previous arena loaded through MATCH_END — see Rule 6 / E20), RSM awaits `arena_unloaded` before proceeding.
- Increments `match_id` via `SaveLoad.set("match_id", match_id + 1); SaveLoad.save()` (`save()` returns `bool` — failure handling per E8).
- Resets `round_index = 0`, `wins_per_stickman = {player: 0, bot_a: 0, bot_b: 0, bot_c: 0}` (names are readability aliases for canonical stickman indices 0–3; 0 = player).
- Calls `arena_loader.request_load("arena_01")` (MVP single-arena constant).
- Awaits `arena_loaded` signal. On `arena_load_failed`: retry-once-then-ERROR policy per Rule 13.
- After `arena_loaded`: calls `AudioBus.play_music(arena_scene.music_track)` (track resource path read from arena scene's exported field).
- Calls `Bot_AI.match_started()` — bots initialize for round 0.

**Allowed**: ESC pause. **Blocked**: everything else (no stickmen exist, no physics, no input to game actions).

**Exit**: `arena_loaded` signal received → transition to `ROUND_INTRO`.

**Duration**: variable (~0.0–0.5s arena load time; no artificial delay).

**Rule 3 — `ROUND_INTRO` Behavior**

Per-round "curtain-up" state.

- **Await arena FIRST**: if the arena for this round is not yet loaded (i.e., `arena_loaded` has not yet been received for the most recent `request_load` — the POST_ROUND exit issues `request_load` and transitions here while the load may still be in flight), RSM awaits `arena_loaded` BEFORE doing anything else. Stickmen are never spawned against an unloaded arena. On `arena_load_failed` during this await: retry-once-then-ERROR policy per Rule 13.
- Calls `Stickman_Spawner.spawn_all(arena_loader.get_stickman_spawn_points())`. All 4 stickmen instantiate at their per-round-rotated spawn markers (per Arena F1). HP=100, `held_weapon=null`.
- **Parenting contract (pinned)**: `spawn_all` MUST add each stickman as a child of the **arena scene root**. This is the contract movement.md relies on ("scene unload frees the RigidBody2D nodes"): when RSM unloads the arena at POST_ROUND exit, all stickman `RigidBody2D` nodes are freed with it — no orphaned stickmen, no round-2 duplicates. See the Stickman Spawning forward contract in the Bidirectional Consistency Note.
- All stickman `RigidBody2D.freeze = true` — visible but immovable.
- RSM instantiates the **expanding circle** node at `arena_loader.get_arena_center()`. Circle Tweens from 0 radius to `arena_loader.get_arena_bounds()` over `ROUND_INTRO_DURATION = 2.0s` scaled time. (Per Arena V/A negative-requirements: circle owned by RSM, NOT Arena.)
- Plays `AudioBus.play_sting("round_intro_scratch")` once at the start.
- Does NOT spawn weapons yet — Weapons listens to `round_started` (emitted at `FIGHTING` entry).

**Allowed**: ESC pause. **Blocked**: player input to game actions (`input_vector` clamped to ZERO), bot AI evaluation, weapon pickup, damage.

**Exit**: `ROUND_INTRO_DURATION` timer expires → emit `round_started(round_index)` → transition to `FIGHTING`.

**Rule 4 — `FIGHTING` Behavior**

Primary gameplay state. The 2-2.5 minute combat phase.

**On entry**:
- All `RigidBody2D.freeze = false`.
- Reset `_round_timer = 0.0` (scaled time).
- Reset internal `danger_zone_phase = SAFE` — **bookkeeping only, no emission**. RSM does NOT emit `danger_zone_phase_changed(SAFE)` at round start; the Danger Zone system performs its own reset to SAFE on receiving `round_started` (see Interactions + Bidirectional Consistency Note).
- Emit `round_started(round_index)` — Weapons spawns 4 weapons via W-F7 distribution; Bot AI begins evaluation.
- Connect to `H&D.died` for all 4 stickmen.

**Per-frame** (during `_physics_process`):
- Increment `_round_timer += delta` (scaled time).
- Check Danger Zone phase boundaries (Formula F2 below) and emit `danger_zone_phase_changed(new_phase)` on transitions.
- If `_round_timer >= ROUND_HARD_TIMEOUT (180s)` AND `alive_count > 1`: trigger timeout resolution (Formula F5).

**On `died` signal**: process simultaneous-deaths via deferred check (Formula F4). If `alive_count <= 1` post-resolution: transition to `KILL_SHOT` (or `POST_ROUND` directly if DRAW).

**Allowed**: full player input, Bot AI, physics, weapon pickup/use, damage, knockback, ESC pause.

**Exit**:
- `alive_count == 1` (one survivor) → `KILL_SHOT` with `_round_winner = survivor's stickman index (int 0–3)`.
- `alive_count == 0` (all-die simultaneously) → `KILL_SHOT` with `_round_winner = NO_WINNER (-1)` (DRAW path; freeze still plays cinematically).
- Timeout (`_round_timer >= 180s` with `alive_count > 1`) → `POST_ROUND` DIRECTLY (skip `KILL_SHOT` — timeout is administrative, not cinematic). Winner determined by Formula F5.

**Rule 5 — `KILL_SHOT` Behavior**

Climactic freeze-frame state.

**On entry**:
- Emit `round_ended(round_index)` — Weapons cleanup, Bot AI stops.
- Call `CameraView.kill_shot_freeze(camera)` — 0.4s real-time freeze begins.
- Call `AudioBus.play_sting("kill_shot_sting")` (victory sting).
- If player is NOT the survivor (or if DRAW): also queue `play_sting("defeat_sting")` after `sting_completed` signal.
- Set surviving stickman's `RigidBody2D.freeze = true` (preserves victory pose during slow-motion).

**On `freeze_completed` signal from Camera**: start `KILL_SHOT_DISPLAY_DURATION = 1.6s` timer.

**Pause is BLOCKED in KILL_SHOT**. ESC press is silently consumed. The 0.4s + 1.6s = 2.0s sequence must complete uninterrupted.

**Defensive timeout**: if `freeze_completed` doesn't fire within `KILL_SHOT_FREEZE_SAFETY = 2.0s` real time, RSM logs error and transitions to `POST_ROUND` anyway (prevents stuck state).

**Exit**: `KILL_SHOT_DISPLAY_DURATION` timer expires → credit win (`wins_per_stickman[_round_winner] += 1` if `_round_winner != NO_WINNER`) → transition to `POST_ROUND`.

**Rule 6 — `POST_ROUND` Behavior**

Results + match-end check. This rule is the **canonical arena reload ordering** — the Transition Table mirrors it exactly.

**On entry** (round_index is still PRE-increment — F3 is evaluated against the round that just ended):
- Evaluate match-end (Formula F3): if any stickman has `wins >= WINS_TO_WIN_MATCH (2)` → transition to `MATCH_END` synchronously. **No unload, no reload on this path** — the arena stays loaded through MATCH_END (backdrop for the result screen); the next MATCH_SETUP's defensive unload-if-loaded guard (Rule 2) frees it.
- If round_index == 2 AND no stickman has 2 wins → 1-1-1 type DRAW → transition to `MATCH_END` with `match_winner = NO_WINNER` (same no-unload path).
- Otherwise: emit `post_round_started(winner, wins_table, was_timeout, round_index)` — Pre/Post-Round Screens renders results overlay.
- Start `POST_ROUND_DISPLAY_DURATION = 3.0s` timer.

**Allowed**: ESC pause. **Blocked**: all gameplay.

**Music continues** — same track plays through the gap, no restart per round.

**On exit (next-round path — display timer expired, match NOT over)**, in this exact order:
1. Call `arena_loader.request_unload()` — frees the arena scene AND all stickmen parented to it (Rule 3 parenting contract).
2. Await `arena_unloaded` signal (typically 1 frame).
3. Increment `round_index += 1`.
4. Call `arena_loader.request_load("arena_01")` — same arena, re-instantiated (per Arena Rule 4); the loader reads the freshly incremented `round_index` for F1 spawn rotation.
5. Transition to `ROUND_INTRO`, which awaits `arena_loaded` before spawning (Rule 3).

**Exit**: as above → `ROUND_INTRO` (next round). Auto-advance — no player key required in MVP.

**Rule 7 — `MATCH_END` Behavior**

Match result screen.

**On entry**:
- Determine `player_outcome`: WIN if `wins_per_stickman[player] >= 2`; LOSS if any bot has `>= 2`; DRAW if no one (1-1-1 path).
- If WIN: `SaveLoad.set("total_wins", SaveLoad.get("total_wins") + 1); SaveLoad.save()`.
- Emit `match_ended(winner, wins_table, player_outcome)` — Pre/Post-Round Screens renders match result with the "Vittoria Che Si Sente" treatment for WIN, consolation for LOSS, neutral for DRAW.
- Call `Bot_AI.match_ended()`.

**Allowed**: ESC pause. **Blocked**: gameplay.

**Arena lifecycle note**: the arena from the final round remains loaded through MATCH_END (no unload on the POST_ROUND → MATCH_END path — Rule 6). The next MATCH_SETUP begins with the idempotent unload-if-loaded guard (Rule 2) before issuing its own `request_load`.

**Exit**: `MATCH_END_DISPLAY_DURATION = 4.0s` timer expires → transition to `MATCH_SETUP` (auto-restart in MVP; V1 adds Play Again / Main Menu UI).

**Rule 8 — Pause Semantics (`_is_paused` flag overlay)**

**The RSM node runs `process_mode = PROCESS_MODE_ALWAYS`. This is load-bearing, not optional.** Under Godot's default `PROCESS_MODE_PAUSABLE`, a paused tree stops delivering `_input`, `_process`, AND `_physics_process` to the node — so a PAUSABLE RSM that sets `get_tree().paused = true` would never receive the second ESC press and the first pause would be permanent (deadlock). `PROCESS_MODE_ALWAYS` keeps RSM's `_input` and `_physics_process` running while the rest of the tree is paused; that is what makes unpausing possible.

ESC press is handled in RSM's `_input(event)` callback via `event.is_action_pressed(&"pause")` (idiomatic — match the action on the delivered event, not `Input.is_action_just_pressed` polling).

**In states `MATCH_SETUP, ROUND_INTRO, FIGHTING, POST_ROUND, MATCH_END`**: pause allowed. `get_tree().paused = true`. `_is_paused = true`. Game tree pauses (all PAUSABLE nodes' `_process` and `_physics_process` halt). Music continues (Audio is unaffected by `get_tree().paused` per Audio GDD).

**In state `KILL_SHOT`**: pause BLOCKED. ESC silently consumed. The 0.4s + 1.6s cinematic must complete.

**In state `ERROR`**: pause is meaningless — ESC silently consumed (terminal state, Rule 13).

**RSM's own timers do NOT freeze automatically.** Because RSM is `PROCESS_MODE_ALWAYS`, its `_physics_process` keeps running during pause. All RSM state timers (`ROUND_INTRO_DURATION`, `KILL_SHOT_DISPLAY_DURATION`, `POST_ROUND_DISPLAY_DURATION`, `MATCH_END_DISPLAY_DURATION`, `KILL_SHOT_FREEZE_SAFETY`, `_round_timer`) are therefore implemented as **manual delta accumulation inside RSM's `_physics_process`, guarded by `if _is_paused: return`** — NOT as `SceneTreeTimer`s or `Timer` nodes. The `_is_paused` guard (F7) is ESSENTIAL — it is the only thing that freezes RSM timers during pause. Manual accumulation also makes every timer deterministic and clock-injectable (see `time_provider` in Shared Resources), per coding standards (DI over singletons, no wall-clock tests).

**Resume**: ESC press again OR Pause Menu emits `resume_requested` → `get_tree().paused = false`, `_is_paused = false`. RSM resumes from same state with same timer values: game-tree PAUSABLE nodes freeze/resume automatically via `get_tree().paused`; RSM's own timers freeze/resume via the `_is_paused` guard.

**Browser focus loss**: RSM connects to `get_viewport().focus_exited`. On focus lost in any pause-allowed state → apply same pause logic. On focus regained → resume. Resolves Movement OQ-08.

**Rule 9 — Simultaneous-Deaths Resolution (Combat OQ-COM-01 resolved)**

When 2+ `died` signals fire in the same physics frame, RSM uses deferred check to batch them:

```gdscript
func _on_died(victim: Stickman, killer: Stickman, was_headshot: bool, killing_blow_damage: int) -> void:
    if _state != State.FIGHTING: return  # ignore deaths outside FIGHTING
    if not _alive_flags[victim.index]: return  # duplicate signal guard
    _alive_flags[victim.index] = false
    _alive_count -= 1
    call_deferred("_check_win_condition")  # idempotent — only 1 deferred call per frame

func _check_win_condition() -> void:
    if _state != State.FIGHTING: return
    if _alive_count == 1:
        _round_winner = _first_alive_index()  # int stickman index 0-3
        _transition_to(State.KILL_SHOT)
    elif _alive_count == 0:
        _round_winner = NO_WINNER  # -1 = DRAW
        _transition_to(State.KILL_SHOT)
```

**`_round_winner` canonical type**: `int` — the winning stickman's index (0 = player, 1–3 = bot_a/b/c), with sentinel `NO_WINNER = -1` for DRAW/none. Rule 5's win credit, F4, F5, and every signal payload carrying a `winner` field use this same convention. (Design-doc prose may say "player"/"bot_a" for readability — those are aliases for indices 0–3.)

**Result**: simultaneous deaths produce a DRAW round (no win credited) when all remaining stickmen die in the same frame. This is more legible than first-processed-signal arbitrary attribution (Combat OQ-COM-01 fallback). Pillar 1: the player can SEE that two stickmen died together; "nobody won that one" is the honest result.

**Rule 10 — Timeout Resolution (highest HP wins)**

If `_round_timer >= 180s` AND `alive_count > 1`:

1. Sort `_alive_stickmen` by `current_hp` descending.
2. Stickman with highest HP wins the round.
3. If 2+ tied for highest HP: DRAW round (no win credited).
4. RSM **skips KILL_SHOT** entirely → directly to `POST_ROUND`. Timeout is administrative, not cinematic — triggering kill-shot freeze on a timeout would be dishonest (Pillar 1). Pre/Post-Round Screens renders results with `was_timeout = true` flag for distinct visual treatment.

**Rule 11 — Best-of-3 Match Logic**

`WINS_TO_WIN_MATCH = 2` (locked, game-concept). Match ends as soon as any stickman reaches 2 round wins. Possible match outcomes:

| Score pattern | Description | Rounds played |
|---|---|---|
| 2-0 | Sweep — match ends after round 2 | 2 |
| 2-1 | Standard 3-round match | 3 |
| 1-1-DRAW | All 3 rounds played, no winner reaches 2 | 3 → MATCH_DRAW |
| 0-0-0 | All 3 rounds DRAWN (extreme rare) | 3 → MATCH_DRAW |

For `MATCH_DRAW`: `total_wins` is NOT incremented. `match_id` IS incremented (an attempted match counts).

**Rule 12 — Round 3 Tempo Factor (F6)**

In round 3 (when `round_index == 2`, i.e., the deciding round of a 1-1 match), Danger Zone phase boundaries are accelerated by `ROUND3_TEMPO_FACTOR = 0.75` (25% faster). Effective phases:

| Phase | Standard (round 0, 1) | Round 3 |
|---|---|---|
| WARNING | 60s | 45s |
| CLOSING | 90s | 67.5s |
| LETHAL | 120s | 90s |
| HARD_TIMEOUT | 180s | 180s (NOT scaled) |

**Canonical value note**: the Round-3 CLOSING boundary is **67.5 s** (90 × 0.75) everywhere in logic, formulas, tests, and the entity registry. If a UI element displays this value, it MAY round to "68" — that rounding is **display-only** (round-half-up to integer seconds) and never feeds back into logic or assertions.

Rationale: round 3 of a 1-1 match is the deciding game. Heightened pressure is thematically appropriate (Pillar 4 + creative-director's "Round 3 is a reckoning" framing). Round 1 and round 2 (in a 1-0 series) are normal-paced. The hard-timeout stays at 180s regardless — the 180s ceiling is a safety, not a compression target.

If the match ends 2-0 (no round 3): factor never applies.

**Rule 13 — `ERROR` State & Arena Load-Failure Policy**

Applies wherever RSM issues `request_load` and the loader answers with `arena_load_failed(reason)` — i.e., in `MATCH_SETUP` (initial load) and during `ROUND_INTRO`'s arena await (load issued at POST_ROUND exit).

**Retry policy**:
1. **First consecutive failure**: log a warning, immediately re-issue `request_load("arena_01")` — exactly ONE retry (`ARENA_LOAD_MAX_RETRIES = 1`). The loader has returned to `Idle` after a failure (per Arena edge-case handling), so the re-request is legal.
2. **Second consecutive failure**: transition to the terminal `ERROR` state.
3. The consecutive-failure counter resets to 0 on any successful `arena_loaded`.

**`ERROR` state behavior**:
- **On entry**: emit `fatal_error_occurred(reason: String)` — Pre/Post-Round Screens renders the error screen ("Arena failed to load"). Log the reason.
- **NO auto-restart** (unlike MATCH_END — there is no display-duration timer and no transition back to MATCH_SETUP).
- **NO `match_id` increment and NO `SaveLoad.save()` call** — ERROR performs zero persistence. (This kills the old livelock: fail → restart → match_id+1 → save → fail again, forever.)
- ESC is silently consumed (nothing to pause).
- **Terminal**: `ERROR` has no outgoing transitions. Recovery is a page reload (Web) / app restart. Rationale: per the Arena GDD, `arena_load_failed` for the MVP's single built-in arena means the build itself is broken — auto-retrying beyond once cannot help.

### States and Transitions

**State Permission Matrix**

| Action / System | MATCH_SETUP | ROUND_INTRO | FIGHTING | KILL_SHOT | POST_ROUND | MATCH_END | ERROR |
|---|---|---|---|---|---|---|---|
| Player input → motion | Blocked | Blocked | Active | Blocked | Blocked | Blocked | Blocked |
| Bot AI eval | Blocked | Blocked | Active | Blocked | Blocked | Blocked | Blocked |
| Physics (RigidBody2D) | Blocked | Frozen | Active | Active (slowed) | Frozen | — | — |
| Weapon spawn | — | — | On entry (signal) | — | — | — | — |
| Weapon pickup/use | — | — | Active | Blocked | — | — | — |
| Damage events | Blocked | Blocked | Active | Ignored | Blocked | Blocked | Blocked |
| `died` signal processing | — | — | Active | Ignored (deferred) | — | — | — |
| Danger Zone | — | — | Active (per F2 phases) | — | — | — | — |
| ESC pause | Active | Active | Active | **BLOCKED** | Active | Active | **BLOCKED** (consumed) |
| Browser focus auto-pause | Active | Active | Active | **BLOCKED** | Active | Active | **BLOCKED** |
| Audio music | Starts | Continues | Continues | Continues (slowed via time_scale) | Continues | Continues | — |
| Pre/Post-Round UI | — | Intro circle | — | — | Active | Active | Error screen |

**Transition Table**

This table is **exhaustive**: only the transitions listed here are legal (AC-RSM-1.8). The POST_ROUND → ROUND_INTRO row is the canonical arena reload ordering (identical to Rule 6).

| From | To | Trigger | RSM action |
|---|---|---|---|
| (entry) | MATCH_SETUP | Match starts (game launch OR from MATCH_END auto-restart) | defensive `request_unload()` (no-op if Idle; await `arena_unloaded` if an arena is loaded), reset wins, increment match_id, persist, `request_load` |
| MATCH_SETUP | (self — load retry) | FIRST consecutive `arena_load_failed` | log warning, re-issue `request_load` exactly once (Rule 13) |
| MATCH_SETUP | ERROR | SECOND consecutive `arena_load_failed` | emit `fatal_error_occurred(reason)`; no persistence; terminal (Rule 13) |
| MATCH_SETUP | ROUND_INTRO | `arena_loaded` signal | spawn_all stickmen (frozen, children of arena root), start intro circle, play scratch SFX |
| ROUND_INTRO | (self — load retry) | FIRST consecutive `arena_load_failed` during arena await | log warning, re-issue `request_load` exactly once (Rule 13) |
| ROUND_INTRO | ERROR | SECOND consecutive `arena_load_failed` during arena await | emit `fatal_error_occurred(reason)`; no persistence; terminal (Rule 13) |
| ROUND_INTRO | FIGHTING | `ROUND_INTRO_DURATION = 2.0s` timer (timer starts only after `arena_loaded` + spawn) | unfreeze stickmen, reset _round_timer, emit `round_started` |
| FIGHTING | KILL_SHOT | `alive_count == 1` (last-man-standing) | call kill_shot_freeze, play victory sting |
| FIGHTING | KILL_SHOT | `alive_count == 0` (all-die simultaneously) | call kill_shot_freeze, play sting (DRAW visual treatment) |
| FIGHTING | POST_ROUND (skip KILL_SHOT) | `_round_timer >= 180s` AND `alive_count > 1` | timeout resolution per F5; emit `post_round_started(winner, was_timeout=true)` |
| KILL_SHOT | POST_ROUND | `freeze_completed` + `KILL_SHOT_DISPLAY_DURATION = 1.6s` | credit `wins_per_stickman[winner] += 1` (if winner != NO_WINNER) |
| KILL_SHOT | POST_ROUND | Defensive: `KILL_SHOT_FREEZE_SAFETY = 2.0s` real-time elapsed without freeze_completed | log error, force transition |
| POST_ROUND | ROUND_INTRO | `POST_ROUND_DISPLAY_DURATION = 3.0s` timer AND match NOT over | **On exit, in order**: `request_unload()` → await `arena_unloaded` → increment `round_index` → `request_load("arena_01")` → enter ROUND_INTRO (which awaits `arena_loaded` before spawning) |
| POST_ROUND | MATCH_END | Match-end condition (evaluated at POST_ROUND entry, round_index pre-increment): any stickman has wins >= 2 OR round_index == 2 with no winner | emit `match_ended` with appropriate `player_outcome`; **NO unload/reload** — arena stays loaded; next MATCH_SETUP's guard frees it |
| MATCH_END | MATCH_SETUP | `MATCH_END_DISPLAY_DURATION = 4.0s` timer | reset state, begin new match (MATCH_SETUP entry performs unload-if-loaded) |

`ERROR` is terminal — it has no outgoing transitions (Rule 13).

### Interactions with Other Systems

| Other System | Direction | Interface | Notes |
|---|---|---|---|
| **Arena / Map Loader** | Bidirectional, hard | RSM calls `request_load(arena_id)` (MATCH_SETUP + POST_ROUND exit) and `request_unload()` (POST_ROUND exit + defensively at MATCH_SETUP entry). Listens for `arena_loaded`, `arena_unloaded`, `arena_load_failed` (retry-once-then-ERROR per Rule 13). Provides `round_index` for Arena F1 spawn rotation + `match_id` for F4 seed. | Same arena loaded all 3 rounds; re-instantiated each round (per Arena Rule 4). Canonical per-round ordering in Rule 6. |
| **Health & Damage** | Pull (signal) | Listens to `H&D.died(victim, killer, was_headshot, killing_blow_damage)` for all 4 stickmen | Only processed in `FIGHTING` state. Deferred check for simultaneous-deaths (Rule 9). |
| **Camera / View** | Push | Calls `CameraView.kill_shot_freeze(camera)` once at KILL_SHOT entry. Listens for `freeze_completed`. | Camera owns the visual freeze; RSM owns when it happens. |
| **Audio** | Push | Calls `AudioBus.play_music(track)` at MATCH_SETUP (after arena_loaded). Calls `play_sting("kill_shot_sting")` and `play_sting("defeat_sting")` at KILL_SHOT. Calls `play_sting("round_intro_scratch")` at ROUND_INTRO. Listens for `sting_completed` to chain defeat sting after victory sting if applicable. | Music plays continuously across rounds within a match — does NOT restart per round. |
| **Weapons** | Push (signal) | Emits `round_started(round_index)` at FIGHTING entry — Weapons spawn 4 weapons via W-F7. Emits `round_ended(round_index)` at KILL_SHOT entry — Weapons cleanup. | Weapons receives round-end before KILL_SHOT freeze, not after. |
| **Danger Zone** (not yet authored) | Push (signal) | Emits `danger_zone_phase_changed(new_phase)` at each phase transition (F2 boundaries). Phases: SAFE → WARNING (60s) → CLOSING (90s) → LETHAL (120s). Round 3 uses 0.75× factor. DZ also subscribes to `round_started`/`round_ended`: on `round_started` DZ resets ITSELF to SAFE (RSM never emits `phase_changed(SAFE)`); on `round_ended` DZ halts shrink/DoT and clears visuals. | Danger Zone owns its shrink curve, DoT rate, visual, AND its own round-boundary reset; RSM owns the trigger timing. |
| **Bot AI** (not yet authored) | Push | Calls `Bot_AI.match_started()` at MATCH_SETUP, `Bot_AI.match_ended()` at MATCH_END. Bots receive `round_started`/`round_ended` signals like Weapons. | Bots' decision tree should disable evaluation outside FIGHTING. |
| **Movement** | None directly | Movement listens to H&D's `died` for state transitions (per Movement Rule 7). Does NOT depend on RSM signals. | RSM and Movement are decoupled via H&D as the intermediary. |
| **Combat** | None directly | Combat continues to dispatch hits during all of FIGHTING. RSM doesn't gate Combat directly — Combat checks if it can fire reactions via H&D's apply_damage return value. | Combat is unaware of RSM state. |
| **Stickman Spawning** (not yet authored) | Push | RSM calls `Stickman_Spawner.spawn_all(spawn_points)` at ROUND_INTRO entry (after `arena_loaded`). Spawner MUST parent stickmen to the arena scene root (Rule 3 parenting contract). | Stickmen are spawned frozen; RSM unfreezes at FIGHTING entry. Arena unload frees them. |
| **Save/Load** | Push | RSM persists `match_id` (incremented at MATCH_SETUP) and `total_wins` (incremented at MATCH_END if player match WIN). Listens for `save_completed(success: bool)` / `load_completed(success: bool)`. | IndexedDB-backed `user://` on Web; both writes go through `SaveLoad.set` + `save()` (returns `bool`). |
| **Input** | Pull (via `_input` callback) | RSM handles `pause` action via `_input(event)` + `event.is_action_pressed(&"pause")` — RSM runs `PROCESS_MODE_ALWAYS`, so `_input` continues to be delivered while `get_tree().paused == true` (Rule 8). | RSM is the pause owner. |
| **Pre/Post-Round Screens** (not yet authored, system #18) | Push (signal) | Emits `post_round_started(winner, wins_table, was_timeout, round_index)` at POST_ROUND entry. Emits `match_ended(winner, wins_table, player_outcome)` at MATCH_END entry. Emits `fatal_error_occurred(reason)` at ERROR entry (error screen). | RSM does NOT render — Pre/Post-Round Screens does. |
| **HUD** (not yet authored) | Pull (state read) | HUD reads `round_index`, `_round_timer`, `wins_per_stickman` to render in-match UI (round counter, time left). | HUD is read-only on RSM state. |
| **Crayon Wobble Shader** | None | RSM doesn't touch shader. | — |

## Formulas

### Formula F1 — Round Duration Model

Total round time is fixed across rounds, with a hard timeout that's a safety valve, not an expectation:

```
ROUND_HARD_TIMEOUT = 180  [seconds, scaled time]
ROUND_DURATION(n) = ROUND_HARD_TIMEOUT for all n ∈ {0, 1, 2}
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Round index | n | int | 0–2 | Current round (best-of-3) |
| Hard timeout | `ROUND_HARD_TIMEOUT` | int (seconds) | 180 (locked) | Maximum round duration; forces resolution |
| Elapsed | `_round_timer` | float | 0–180 | Seconds since FIGHTING entry (scaled time) |

**Output Range**: actual round duration ∈ (0, 180] seconds. Expected natural completion via last-man-standing: 30–120s typically. Timeout at 180s is a defensive ceiling — Danger Zone LETHAL phase from 120s should force attrition before the ceiling.

**Worked example**:
- Round 1: stickmen kill each other naturally at t=87s. Actual = 87s. Timeout never triggers.
- Round 2 (cautious bots): natural end at t=145s. Within bounds.
- Pathological: 4 stickmen all hide outside zone for 180s. Timeout triggers F5 forced resolution.

**Boundary**:
- `_round_timer = 179.99s`: no action.
- `_round_timer >= 180.0s`: trigger timeout resolution (F5).

### Formula F2 — Danger Zone Phase Schedule

```
phase(elapsed_s, round_index) =
    SAFE     if elapsed_s < T_WARN_eff
    WARNING  if T_WARN_eff <= elapsed_s < T_CLOSE_eff
    CLOSING  if T_CLOSE_eff <= elapsed_s < T_LETHAL_eff
    LETHAL   if elapsed_s >= T_LETHAL_eff

# Effective thresholds (with F6 round-3 tempo):
T_WARN_eff(n)   = T_WARN   × (ROUND3_TEMPO_FACTOR if n == 2 else 1.0)
T_CLOSE_eff(n)  = T_CLOSE  × (ROUND3_TEMPO_FACTOR if n == 2 else 1.0)
T_LETHAL_eff(n) = T_LETHAL × (ROUND3_TEMPO_FACTOR if n == 2 else 1.0)

T_WARN   = 60   [seconds]
T_CLOSE  = 90   [seconds]
T_LETHAL = 120  [seconds]
ROUND3_TEMPO_FACTOR = 0.75
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Elapsed | `elapsed_s` | float | 0–180 | Scaled-time round timer |
| Round index | `round_index` | int | 0–2 | Current round |
| `T_WARN` | constant | int (s) | 60 (locked) | Standard warning phase start |
| `T_CLOSE` | constant | int (s) | 90 (locked) | Standard closing phase start |
| `T_LETHAL` | constant | int (s) | 120 (locked) | Standard lethal phase start |
| `ROUND3_TEMPO_FACTOR` | constant | float | 0.75 (locked) | 25% acceleration in round 3 |
| Effective thresholds | `T_*_eff` | int (s) | computed | Actual values used per round |
| Phase | enum | SAFE/WARNING/CLOSING/LETHAL | — | Current Danger Zone phase |

**Output Range**: phase ∈ {SAFE, WARNING, CLOSING, LETHAL}. Monotonically non-decreasing during a round.

**Worked example — round 0 (standard)**:
- t=45s: SAFE
- t=60s: SAFE → WARNING (transition fires once; emit `danger_zone_phase_changed(WARNING)`)
- t=90s: WARNING → CLOSING
- t=120s: CLOSING → LETHAL
- t=180s: LETHAL + timeout F5 fires

**Worked example — round 2 (deciding round, F6 active)**:
- T_WARN_eff = 60 × 0.75 = 45s
- T_CLOSE_eff = 90 × 0.75 = 67.5s
- T_LETHAL_eff = 120 × 0.75 = 90s
- t=45s: SAFE → WARNING (15s earlier than rounds 0/1)
- t=90s: CLOSING → LETHAL (30s earlier — round 3 is *measurably* tighter)
- Round 3 ends faster on average; matches creative-director's "Round 3 is a reckoning" framing.

**Boundary**:
- `elapsed_s = T_WARN_eff - 0.001`: SAFE (no transition).
- `elapsed_s = T_WARN_eff`: WARNING (transition fires this frame).
- Pause during phase: `elapsed_s` freezes; phase stays current; transition fires on resume when boundary is reached.

### Formula F3 — Best-of-3 Match-End Check

```
match_over(wins_per_stickman) =
    ∃ stickman_id such that wins_per_stickman[stickman_id] >= WINS_TO_WIN_MATCH
    OR (round_index == 2 AND no stickman has wins >= WINS_TO_WIN_MATCH)

match_winner =
    argmax(wins_per_stickman) if any stickman reached WINS_TO_WIN_MATCH
    null                       otherwise (DRAW match)

WINS_TO_WIN_MATCH = 2
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Wins per stickman | `wins_per_stickman` | Dict[stickman_id, int] | 0–2 per entry | Round wins so far |
| `WINS_TO_WIN_MATCH` | constant | int | 2 (locked, game-concept) | First-to-2 wins ends match |
| `match_over` | bool | — | true/false | Whether match should transition to MATCH_END |
| `match_winner` | int (stickman index 0–3) or NO_WINNER (-1) | — | — | Winning stickman index or NO_WINNER on DRAW |
| Round index | `round_index` | int | 0–2 | Round that just ended — F3 is evaluated at POST_ROUND entry, **PRE-increment** (the increment happens at POST_ROUND exit, Rule 6; F3 only works pre-increment) |

**Output Range**: `match_over` is boolean; once true, irreversible. `match_winner` is unique (cannot be 2 stickmen — only one wins each round, so only one counter increments per POST_ROUND evaluation).

**Worked example**:
- Round 0 ends: wins = {player: 1, bot_a: 0, bot_b: 0, bot_c: 0}. match_over = false (no one at 2).
- Round 1 ends: wins = {player: 2, ...}. match_over = true. winner = player. **2-0 sweep — round 2 never plays.**
- Alt: Round 0 wins = {player: 0, bot_a: 1, ...}. Round 1 wins = {player: 1, bot_a: 1, ...}. Round 2 wins = {player: 2, bot_a: 1, ...}. match_over after round 2 = true. winner = player.
- Alt DRAW match: Round 0 DRAW, Round 1 DRAW, Round 2 DRAW. wins all 0. match_over after round 2 = true (round_index reached final). winner = null.

**Boundary**:
- `wins == {2, 2, 0, 0}` — impossible by design (only 1 winner per round; only 1 counter increments at a time, so the moment one reaches 2, match_over fires).
- Defensive: if both somehow reach 2 in the same evaluation, fixed-iteration order (player first) wins. Logs error.

### Formula F4 — Surviving Stickmen Counter (with simultaneous-death deferred check)

```
# RSM state:
_alive_flags: Dict[stickman_id, bool] = {all true at FIGHTING entry}
_alive_count: int = 4

# On _on_died(victim, killer, was_headshot, killing_blow_damage):
if _state != FIGHTING: return                  # gate
if not _alive_flags[victim.id]: return         # duplicate signal guard
_alive_flags[victim.id] = false
_alive_count -= 1
call_deferred("_check_win_condition")          # idempotent — batches same-frame deaths

# On _check_win_condition (deferred — runs after all signals this frame):
if _state != FIGHTING: return                  # may have already transitioned
if _alive_count == 1:
    _round_winner = index of first true in _alive_flags   # int 0-3
    transition to KILL_SHOT
elif _alive_count == 0:
    _round_winner = NO_WINNER                  # -1 = DRAW
    transition to KILL_SHOT
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| `_alive_flags` | Dict[id, bool] | per-stickman | true/false | Tracks alive state |
| `_alive_count` | int | 0–4 | Current alive count |
| `STICKMAN_COUNT` | constant | int | 4 (locked MVP) | Total per round |
| `_round_winner` | int (stickman index 0–3) or NO_WINNER (-1) | — | — | Set during win check (canonical type per Rule 9) |

**Output Range**: `_alive_count ∈ [0, 4]`, monotonically non-increasing during FIGHTING.

**Worked example — sequential deaths**:
- Round start: flags all true, count=4.
- Bot_a dies: flags={player:T, a:F, b:T, c:T}, count=3. Deferred check: count>1 → no transition.
- Bot_b dies: count=2. Deferred check: still count>1.
- Bot_c dies: count=1. Deferred check: count==1 → winner=player → transition KILL_SHOT.

**Worked example — simultaneous deaths (4-stickman bomb pile-up)**:
- Round mid: count=4. Bomb explodes; all 4 `died` signals fire same frame.
- Each handler decrements count: 4→3→2→1→0 within the frame.
- `call_deferred` is called 4× but is idempotent — `_check_win_condition` runs once at frame end.
- Frame-end check: count==0 → DRAW → winner=null → transition KILL_SHOT (DRAW path; freeze still plays cinematically per Rule 5).

### Formula F5 — Timeout Resolution

```
if _round_timer >= ROUND_HARD_TIMEOUT and _alive_count > 1:
    surviving = [s for s in stickmen if _alive_flags[s.id]]
    sorted_by_hp = sorted(surviving, key=lambda s: s.current_hp, descending)
    
    if len(sorted_by_hp) >= 2 and sorted_by_hp[0].current_hp == sorted_by_hp[1].current_hp:
        _round_winner = NO_WINNER              # tie at highest HP → DRAW (-1)
    else:
        _round_winner = sorted_by_hp[0].index  # highest HP wins (int stickman index 0-3)
    
    # SKIP KILL_SHOT — go directly to POST_ROUND with was_timeout=true
    transition to POST_ROUND
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| `surviving` | array | length 2-4 | — | Alive stickmen at timeout |
| `sorted_by_hp` | array | sorted desc | — | By current HP |
| `_round_winner` | int (stickman index 0–3) or NO_WINNER (-1) | — | — | Highest-HP survivor's index or NO_WINNER on tie |

**Output Range**: `_round_winner` is the index of one of the surviving stickmen OR NO_WINNER (-1, DRAW). Round outcome is administrative — no kill-shot freeze.

**Worked example**:
- Timeout fires at t=180s. Surviving: {player(HP=45), bot_a(HP=70), bot_b(HP=10)}.
- sorted_by_hp = [bot_a(70), player(45), bot_b(10)].
- bot_a wins. Skip KILL_SHOT. POST_ROUND with `was_timeout=true`.

**Worked example — DRAW timeout**:
- Surviving: {player(HP=50), bot_a(HP=50), bot_c(HP=20)}.
- sorted_by_hp = [player(50), bot_a(50), bot_c(20)]. Top two tied at 50.
- DRAW round. POST_ROUND with `was_timeout=true`, `winner=null`.

### Formula F6 — Round 3 Tempo Factor

(Already integrated into F2 above.) Standalone summary:

```
ROUND3_TEMPO_FACTOR = 0.75

T_WARN_eff(n)   = T_WARN   × ROUND3_TEMPO_FACTOR if n == 2 else T_WARN
T_CLOSE_eff(n)  = T_CLOSE  × ROUND3_TEMPO_FACTOR if n == 2 else T_CLOSE
T_LETHAL_eff(n) = T_LETHAL × ROUND3_TEMPO_FACTOR if n == 2 else T_LETHAL

# ROUND_HARD_TIMEOUT is NOT scaled — stays at 180s for all rounds.
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| `ROUND3_TEMPO_FACTOR` | constant | float | 0.75 (locked) | Range 0.5-1.0 in tuning. 1.0 = no acceleration. |

**Rationale**: round 3 of a 1-1 match is a deciding round. Heightened pressure is thematically appropriate. ROUND_HARD_TIMEOUT NOT scaled — the 180s ceiling is a safety, not a compression target.

**Boundary**:
- `factor = 1.0`: round 3 plays identically to rounds 1-2 (factor disabled).
- `factor < 0.5`: zone is SO fast in round 3 that LETHAL fires almost immediately — degenerate.

### Formula F7 — Pause Time Accounting

RSM uses **scaled time** for `_round_timer`, accumulated manually in `_physics_process`. **RSM runs `process_mode = PROCESS_MODE_ALWAYS` (Rule 8), so its `_physics_process` keeps running while `get_tree().paused == true`** — RSM's timers do NOT freeze automatically. The `if _is_paused: return` guard below is therefore ESSENTIAL (not defensive dead code): it is the only mechanism that freezes RSM's timers during pause.

```
# RSM node: process_mode = PROCESS_MODE_ALWAYS — runs even while the tree is paused
func _physics_process(delta: float) -> void:
    if _is_paused: return              # ESSENTIAL — under ALWAYS, this guard IS the timer freeze
    var dt := time_provider.scaled_delta(delta)   # injectable clock (Shared Resources); default = engine delta
    if _state == State.FIGHTING:
        _round_timer += dt             # scaled time — near-zero during kill-shot freeze (time_scale 0.05)
        _check_phase_transitions()     # F2
        if _round_timer >= ROUND_HARD_TIMEOUT and _alive_count > 1:
            _trigger_timeout_resolution()  # F5
    _tick_state_timers(dt)             # ALL state timers are manual accumulators — no SceneTreeTimers (Rule 8)
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| `delta` | float | scaled time | 0+ | Engine-provided physics delta (scaled by Engine.time_scale) |
| `time_provider` | injected object | — | — | Time abstraction (Shared Resources): `scaled_delta(delta)` / `real_delta(delta)`; tests inject a fake |
| `_round_timer` | float | 0–180 | accumulator | Scaled-time round elapsed |
| `_is_paused` | bool | — | true/false | Pause overlay flag |

**Output**: `_round_timer` advances only during FIGHTING + not paused + Engine.time_scale > 0. During kill-shot freeze (`time_scale = 0.05`), `_round_timer` would advance at 5% rate — but this is irrelevant because RSM has already transitioned to KILL_SHOT state when freeze begins, and KILL_SHOT doesn't read `_round_timer`. `KILL_SHOT_FREEZE_SAFETY` is a real-time accumulator: it uses `time_provider.real_delta(delta)` (unscaled — divides out `Engine.time_scale`) so the safety window is 2.0 real seconds even during slow-motion.

**Pause + freeze interaction**: pausing during kill-shot freeze is BLOCKED (Rule 8). So no timing weirdness. During FIGHTING pause: `get_tree().paused = true` halts the game tree (PAUSABLE nodes), while RSM's own `_physics_process` keeps running but returns early on the `_is_paused` guard → `_round_timer` stays. On unpause: resume cleanly.

**Browser focus auto-pause** (resolves Movement OQ-08): same mechanism. Focus loss → `get_tree().paused = true` automatically (RSM connects to `focus_exited`). On focus regained: unpause. No special timing handling needed — Godot's pause tree is the mechanism.

## Edge Cases

### E1 — All 4 stickmen die same frame (4-way wipe)

Bomb pile-up at arena center catches all 4 stickmen simultaneously. All 4 `died` signals fire same frame. F4's deferred check sees `_alive_count == 0` → DRAW round. `_round_winner = NO_WINNER`. Transition to KILL_SHOT (DRAW path — freeze still plays cinematically per Rule 5; the visual is "everyone dies dramatically together"). POST_ROUND credits no win. round_index advances normally. If round_index was 2 (final round) and current match score was 0-0 or DRAW-DRAW: results in 0-0-0 / DRAW match. `total_wins` NOT incremented. `match_id` IS incremented (a started match is counted).

### E2 — Two stickmen die same frame, 2 still alive

`_alive_count` drops 4→2 in one frame. Deferred check sees count==2 → no transition. Round continues. Subsequent deaths processed normally.

### E3 — Two stickmen die same frame, exactly 1 still alive (e.g., bomb kills 2 of 3 remaining)

`_alive_count` drops 3→1. Deferred check finds 1 surviving stickman. Round-winner credited. Transition to KILL_SHOT (normal path — single survivor, freeze celebrates them).

### E4 — Player wins round but match was already lost

Impossible by design: F3's `match_over` check fires at every POST_ROUND entry, and once any stickman reaches 2 wins RSM transitions to MATCH_END synchronously — no subsequent round can begin. A player can therefore win a round in a match they go on to lose (1-2 outcome), but never win a round in a match that is *already* decided.

Defensive guard: if two stickmen somehow reached 2 wins in the same F3 evaluation (cannot occur — exactly one round win is credited per round), F3's fixed iteration order credits the player first and logs an error.

### E5 — Round timeout (`_round_timer >= 180s` with 2+ alive)

F5 fires. Highest-HP stickman wins; ties = DRAW. Skip KILL_SHOT (timeout is administrative, not cinematic). Direct to POST_ROUND with `was_timeout=true` flag. Pre/Post-Round Screens renders with distinct visual treatment ("Survived!" or "Last Standing!" rather than a kill-shot trophy). This should be RARE in practice because Danger Zone LETHAL phase from t=120s should force attrition before t=180s. If timeouts are common in playtest, the Danger Zone DoT rate (owned by Danger Zone GDD) is too low.

### E6 — Browser tab loses focus mid-round

RSM connects to `get_viewport().focus_exited`. On focus lost in any pause-allowed state (all except KILL_SHOT): trigger pause logic — `get_tree().paused = true`. On focus regained (`focus_entered`): unpause. Resolves Movement OQ-08. The auto-pause is opt-out (player can't disable it in MVP); V1 Settings menu may add a toggle.

If focus is lost during KILL_SHOT: pause is BLOCKED. Browser may still throttle JavaScript/WASM execution (Godot pauses _process callbacks when tab is inactive). The freeze appears to halt naturally. On focus regained, the freeze resumes from where browser-level execution stopped. Acceptable behavior.

### E7 — `match_id` overflow

GDScript int is 64-bit signed. Max = 9.2 × 10^18. At 100 matches/day for 1000 years = 36.5M matches. Overflow practically impossible. Defensive: if `match_id == int.MAX`, wrap to 0 with `(match_id + 1) % int.MAX`. Logs error. This produces a non-unique seed but doesn't crash.

### E8 — Browser persistence unavailable / write fails

`SaveLoad.save()` returns `bool` — `false` on failure — and Save/Load emits `save_completed(false)` (there is NO `save_failed` signal in the Save/Load API). RSM logs a warning and continues gameplay. In-memory `match_id` and `total_wins` remain correct for the session — they just don't persist. Any UI that wants a warning icon (HUD, per OQ-RSM-11) subscribes to `SaveLoad.save_completed` directly — RSM does not re-emit a failure signal of its own. On next session start, persistence reverts to defaults (match_id=0, total_wins=0). Acceptable degradation.

### E9 — Player presses ESC during KILL_SHOT freeze

ESC is BLOCKED in KILL_SHOT (Rule 8). The press is silently consumed. The 0.4s + 1.6s sequence completes uninterrupted. Player must wait for POST_ROUND to pause.

### E10 — Player presses ESC during round transition (POST_ROUND or ROUND_INTRO)

ESC ALLOWED. `get_tree().paused = true`. Transition timer halts. On resume: timer continues from where it stopped.

### E11 — All 3 bots die from a single bomb in 5 seconds

Player wins round 1 in record time. RSM processes 3 `died` signals same frame. F4 deferred check finds count==1 (player survives). Winner = player. Normal transition. Round actual duration ≈ 5s (well under 60s SAFE phase — Danger Zone phase=SAFE throughout). Pillar 4 moment ("dominant round") is preserved.

If the bomb ALSO kills the player (4-way wipe): falls into E1 → DRAW round.

### E12 — Chained death during KILL_SHOT freeze

Bot_a's killing shot kills Bot_b. RSM enters KILL_SHOT (count was 2; now 1 — player survives or someone else does). Camera freeze begins. During the 0.4s real-time freeze, physics still runs (slowed at 0.05× scale) — Bot_a's projectile (still in flight) reaches Bot_c at slow-mo t+0.1s. Bot_c dies during the freeze.

**Resolution (per Option B)**: KILL_SHOT freeze does NOT re-trigger. The first death triggered it; the second death's `died` signal is collected via `call_deferred` but the deferred handler sees `_state != FIGHTING` and returns early (RSM ignores deaths outside FIGHTING per Rule 4). Effectively: the second death "absorbs" into the existing freeze visually. The win evaluation done at KILL_SHOT entry stands. If the second death would have changed the winner (e.g., changed from player-wins to DRAW), this isn't reflected — the winner is locked at KILL_SHOT entry.

This is the simpler implementation. Re-triggering freeze (Option A) was rejected as too complex for marginal cinematic benefit.

### E13 — 1-1-1 DRAW match (rare edge case)

All 3 rounds end in DRAW. `wins_per_stickman` all stay at 0. After round 2 ends, F3's match-end check finds round_index==2 with no winner at 2 wins → match_over=true with `match_winner=null`. Transition to MATCH_END. `player_outcome = DRAW`. `total_wins` NOT incremented. `match_id` IS incremented (started match counts).

Statistically rare — requires 3 simultaneous-death rounds in a row OR 3 timeout DRAWS. Documented but not optimized for.

### E14 — Player wins round 1, then closes browser tab

RSM is not informed of tab close. The session ends. `match_id` was already incremented at MATCH_SETUP and persisted. `total_wins` was NOT incremented (only happens at MATCH_END for player WIN). Next session: fresh match starts at `match_id + 1`. Player loses no win count history (no win was credited). Match abandoned cleanly.

### E15 — Save corrupted between matches (`match_id` reset to 0)

LocalStorage cleared (browser cache flush, private mode, manual clear). Next session loads `match_id=0`, `total_wins=0`. RSM accepts the values at face value. Arena's F4 seed (which uses `match_id`) produces same seeds as a brand-new game session — weapon distributions repeat first-game patterns. Acceptable for MVP — player loses win history but gameplay capability intact.

### E16 — Danger Zone DoT delivers killing blow to second-to-last stickman

Player and bot_a are alive. Bot_a is outside the LETHAL zone, taking DoT. Bot_a's HP reaches 0 from a DoT tick → H&D fires `died(bot_a, killer=null, …)` (killer is null because environmental DoT, not stickman-attributable). RSM processes normally — `_alive_count = 1` (player). Winner=player. Transition to KILL_SHOT. The kill-shot freeze fires for an environmental kill, which IS dramatic enough (the danger zone closing in is itself a story beat). Per Pillar 1: the player can SEE that bot_a was outside the zone and took DoT damage on their HP bar, so the cause-of-death is legible.

### E17 — Multiple `died` signals from same stickman (bug guard)

H&D bug: `died` fires twice for same stickman in same round. RSM's `_alive_flags[id]` guard catches the second signal and discards it. `_alive_count` not double-decremented. Same for triple+ duplicate signals. Defensive in depth.

### E18 — `arena_loaded` signal never fires (load failure)

`arena_load_failed(reason)` fires instead (in MATCH_SETUP, or during ROUND_INTRO's arena await). Per Rule 13: on the FIRST consecutive failure, RSM logs a warning and immediately re-issues `request_load` exactly once (`ARENA_LOAD_MAX_RETRIES = 1`). On the SECOND consecutive failure, RSM transitions to the terminal `ERROR` state: emits `fatal_error_occurred(reason)`, Pre/Post-Round Screens renders the error screen ("Arena failed to load"), NO auto-restart, NO `match_id` increment, NO `SaveLoad.save()`. Recovery is a page reload. (The old behavior — transition to MATCH_END + auto-restart — created an infinite ~4.5s retry loop that incremented and persisted `match_id` forever; removed.)

### E19 — `freeze_completed` never fires (Camera bug)

`KILL_SHOT_FREEZE_SAFETY = 2.0s` real-time defensive timer. If `freeze_completed` doesn't arrive within 2s, RSM force-transitions to POST_ROUND. Logs error. Player is briefly delayed but match continues.

### E20 — Match-end detection during POST_ROUND.arena_unloaded race

Order-of-operations at POST_ROUND: the F3 match-over check runs FIRST (synchronous, on POST_ROUND entry, pre-increment). If match_over: transition to MATCH_END with NO unload/reload at all — the arena stays loaded and the next MATCH_SETUP's unload-if-loaded guard frees it (Rule 6 match-over path). If the match continues: unload/await/increment/reload happen at POST_ROUND *exit* (Rule 6), so no unload can race the F3 check. The 3.0s POST_ROUND_DISPLAY_DURATION covers any transient cleanup latency.

### E21 — Pause during ROUND_INTRO timer

ESC pressed during the 2.0s intro circle expansion. `get_tree().paused = true`. The expanding circle Tween halts mid-expansion (Tween respects pause_mode by default). Stickmen stay frozen. On resume: timer resumes, circle resumes Tween from current position. Acceptable visual: brief frozen-mid-expansion read.

### E22 — Round-end fires during weapon mid-fuse

Weapon's bomb has fuse counting (1.2s scaled). Round ends early (player kills last bot via different weapon). RSM transitions to KILL_SHOT, emits `round_ended`. Weapons' `_on_round_ended` callback fires → all weapon nodes `queue_free` (per Weapons Rule 9 / E9). The bomb's fuse never reaches expiry — it's freed mid-count. No detonation. No memory leak.

### E23 — Match auto-restart timer in MATCH_END

`MATCH_END_DISPLAY_DURATION = 4.0s` countdown. If player presses ESC during this: pause allowed. Resume: timer continues. If player presses ESC and stays paused indefinitely: match doesn't auto-restart (Pause Menu V1 will offer Quit to Main Menu; in MVP, player must unpause to let auto-restart fire).

### E24 — `_round_timer` drift across rounds

RSM resets `_round_timer = 0.0` at every FIGHTING entry. No accumulated drift across rounds. Each round's timer is independent.

### E25 — `died` signal fires outside FIGHTING (e.g., late DoT tick during POST_ROUND)

Guard: `if _state != State.FIGHTING: return`. Late `died` signals are silently ignored. `_alive_count` not affected. The dead stickman's body may still be physically present (corpse) but RSM treats them as already-not-alive. Defensive — should be rare given RSM disconnects H&D's `died` listeners on KILL_SHOT entry, but the guard catches any race.

## Dependencies

### Upstream (this system depends on)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Arena / Map Loader** | Hard | RSM calls `request_load(arena_id)` and `request_unload()`. Listens for `arena_loaded`, `arena_unloaded`, `arena_load_failed(reason)`. Provides `round_index` and `match_id` for Arena's F1+F4 formulas. | Lifecycle conductor — RSM owns when arena loads/unloads. |
| **Health & Damage** | Hard | RSM listens to `H&D.died(victim, killer, was_headshot, killing_blow_damage)` for all 4 stickmen. Only processes in FIGHTING state. | Win condition source. |
| **Camera / View** | Hard | RSM calls `CameraView.kill_shot_freeze(camera)` at KILL_SHOT entry. Listens for `freeze_completed`. | Visual freeze owned by Camera; trigger owned by RSM. |
| **Audio** | Hard | RSM calls `AudioBus.play_music(track)` at MATCH_SETUP, `play_sting("kill_shot_sting")` and `play_sting("defeat_sting")` at KILL_SHOT, `play_sting("round_intro_scratch")` at ROUND_INTRO. Listens for `sting_completed` to chain stings. | Music plays continuously across rounds within match. |
| **Save/Load** | Hard | RSM calls `SaveLoad.set("match_id", N); SaveLoad.save()` at MATCH_SETUP. Calls `SaveLoad.set("total_wins", N+1); SaveLoad.save()` at MATCH_END (only if player match WIN). `save()` returns `bool`; failures surface via `save_completed(false)` (no `save_failed` signal exists). | IndexedDB-backed `user://` on Web. Defensive on failure (E8). |
| **Input** | Hard (via `_input` callback) | RSM handles the `pause` action via `_input(event)` + `event.is_action_pressed(&"pause")` — delivered while paused because RSM runs `PROCESS_MODE_ALWAYS` (Rule 8). | RSM is the pause owner. |
| **Stickman Spawning** (not yet authored) | Hard | RSM calls `Stickman_Spawner.spawn_all(spawn_points)` at ROUND_INTRO entry. | Spawner uses Arena's `get_stickman_spawn_points()`. |
| **Bot AI** (not yet authored) | Hard | RSM calls `Bot_AI.match_started()` at MATCH_SETUP, `Bot_AI.match_ended()` at MATCH_END. Bots receive `round_started`/`round_ended` signals like Weapons. | Bot AI must disable evaluation outside FIGHTING. |

### Downstream (systems that depend on this one)

| System | Hard / Soft | Interface | Notes |
|---|---|---|---|
| **Weapons** | Hard | Listens to `round_started(round_index)` (spawn 4 weapons via W-F7) and `round_ended(round_index)` (cleanup all weapon nodes). | Per Weapons Rule 9 — all weapons cleanup on round_ended regardless of state. |
| **Danger Zone** (not yet authored) | Hard | Listens to `danger_zone_phase_changed(new_phase)` for SAFE → WARNING → CLOSING → LETHAL transitions. Phase boundaries computed by RSM via F2 (with F6 round-3 tempo factor). | Danger Zone owns its shrink curve, DoT rate, visual treatment; RSM owns timing. |
| **Pre/Post-Round Screens** (not yet authored, system #18) | Hard | Listens to `post_round_started(winner, wins_table, was_timeout, round_index)` and `match_ended(winner, wins_table, player_outcome)`. Renders kill-shot trophy slam, post-round results, match victory/defeat screens. | RSM does NOT render — Pre/Post-Round does. |
| **HUD** (not yet authored) | Soft (state read) | HUD reads `round_index`, `_round_timer`, `wins_per_stickman` to render in-match UI (round counter "Round X of 3", time remaining, score). | Read-only; HUD does not mutate RSM state. |
| **Stat Tracking** (not yet authored, system #19) | Soft | Listens to `match_ended` to log match outcomes. | MVP version is just `total_wins`. V1 adds KOs, win streaks. |
| **Bot AI** | Hard (downstream too) | Bots stop evaluating outside FIGHTING per `round_started`/`round_ended` signals. | Bot AI is upstream (init) AND downstream (signal listener). |

### Shared Resources

- **`RoundStateMachine`** (autoload or scene-tree singleton — location TBD in architecture phase): owns the FSM, the timers, the win-condition logic. Public accessors: `get_state() -> State`, `get_round_index() -> int`, `get_match_id() -> int`, `get_wins() -> Dictionary`, `get_round_timer() -> float`. All read-only from outside.
- **`State` enum**: 7-value enum (MATCH_SETUP, ROUND_INTRO, FIGHTING, KILL_SHOT, POST_ROUND, MATCH_END, ERROR). Public type for downstream systems that need to gate behavior on RSM state.
- **`PlayerOutcome` enum**: WIN / LOSS / DRAW. Used in `match_ended` payload.
- **`DangerZonePhase` enum**: SAFE / WARNING / CLOSING / LETHAL. Used in `danger_zone_phase_changed` payload.

### Cross-system constants (registry candidates)

- `rsm_round_hard_timeout` = 180 s
- `rsm_round_intro_duration` = 2.0 s
- `rsm_kill_shot_display_duration` = 1.6 s
- `rsm_post_round_display_duration` = 3.0 s
- `rsm_match_end_display_duration` = 4.0 s
- `rsm_kill_shot_freeze_safety` = 2.0 s (real time)
- `rsm_danger_zone_t_warn` = 60 s
- `rsm_danger_zone_t_close` = 90 s
- `rsm_danger_zone_t_lethal` = 120 s
- `rsm_round3_tempo_factor` = 0.75
- `rsm_wins_to_win_match` = 2 (locked, game-concept)
- `rsm_stickman_count` = 4 (locked MVP)

### Bidirectional Consistency Note

When the following GDDs are authored, they must mention RSM in their dependencies:

- **Pre/Post-Round Screens** (#18, not yet authored): Hard upstream — listens to RSM signals.
- **Danger Zone** (#15, not yet authored): Hard upstream — listens to `danger_zone_phase_changed` for phase transitions; RSM does NOT own DoT rate / shrink curve.
- **Stat Tracking** (#19, not yet authored): Soft upstream — listens to `match_ended`.
- **HUD** (#17, not yet authored): Soft upstream — reads RSM state.
- **Bot AI** (#16, not yet authored): Bidirectional — RSM calls `Bot_AI.match_started/ended`; Bot AI listens to round signals.
- **Stickman Spawning** (#11, not yet authored): Hard upstream — RSM calls `Stickman_Spawner.spawn_all`.

The Arena/Map Loader GDD already lists Round State Machine as Hard upstream (RSM is the caller of request_load/request_unload). ✓
The H&D GDD already lists Round State Machine as Hard downstream (`died` signal listener). ✓
The Camera/View GDD already lists Round State Machine as Hard downstream (`kill_shot_freeze` caller). ✓
The Audio GDD already lists Round State Machine as Hard downstream (music + sting calls). ✓
The Combat GDD already lists Round State Machine as "None directly" — Combat doesn't depend on RSM (Combat dispatches to H&D, which fires `died` to RSM). ✓
The Movement GDD references browser focus auto-pause as Movement OQ-08 deferred to RSM — **NOW RESOLVED via Rule 8 + browser focus auto-pause**.
The Combat GDD references simultaneous-deaths arbitration as Combat OQ-COM-01 — **NOW RESOLVED via Rule 9 + Formula F4** (DRAW round, no win credited).
The Weapons GDD references round-end weapon cleanup as Weapons Rule 9 — RSM emits `round_ended` at KILL_SHOT entry; Weapons listens.

## Tuning Knobs

### Primary timing knobs (tune in playtest)

| Knob | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|
| `ROUND_HARD_TIMEOUT` | **180 s** | 120-240 s | Rounds end by timeout often; feels like a time-limited game, not a brawler | Timeout becomes irrelevant; Danger Zone LETHAL must compensate (faster shrink) |
| `ROUND_INTRO_DURATION` | **2.0 s** | 1.0-3.5 s | Stickmen spawn but player barely registers position; disorienting | Intro overstays; round feels slow to start; violates Pillar 3 |
| `KILL_SHOT_DISPLAY_DURATION` | **1.6 s** | 0.8-2.5 s | Trophy moment too short; "Vittoria Che Si Sente" doesn't land | Kill-shot lingers; moment deflates |
| `POST_ROUND_DISPLAY_DURATION` | **3.0 s** | 2.0-5.0 s | Players don't have time to register score before next round | Pacing between rounds drags |
| `MATCH_END_DISPLAY_DURATION` | **4.0 s** | 3.0-6.0 s | Player doesn't absorb match result | Overstays; session loop loses momentum |
| `KILL_SHOT_FREEZE_SAFETY` | **2.0 s** (real time) | 1.5-3.0 s | Safety fires too early; valid kill-shots interrupted | Stuck state lingers if Camera bug |

### Danger Zone phase knobs

| Knob | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|
| `T_WARN` | **60 s** | 40-90 s | Zone visible too early; rushed feel | Zone takes too long to appear; players ignore |
| `T_CLOSE` | **90 s** | 60-120 s | Shrinking starts before exploration breathes | Shrinking starts too late; wasted phase |
| `T_LETHAL` | **120 s** | 90-150 s | Lethal too early; rounds end on DoT before kill-shot moment | Lethal too late; timeouts likely |
| `ROUND3_TEMPO_FACTOR` | **0.75** | 0.6-1.0 | Round 3 zone too aggressive; rushes the deciding round | Round 3 plays identically to rounds 1-2 (factor ineffective at 1.0) |

Constraint: `T_WARN < T_CLOSE < T_LETHAL < ROUND_HARD_TIMEOUT`. RSM asserts this at startup. If violated → fatal error, won't enter MATCH_SETUP.

### Locked (not knobs — change requires GDD revision)

| Locked value | Value | Reason |
|---|---|---|
| Number of states | 7 (MATCH_SETUP, ROUND_INTRO, FIGHTING, KILL_SHOT, POST_ROUND, MATCH_END, ERROR) | Coupled to round/match lifecycle. ERROR is terminal (Rule 13). Changing FSM shape requires re-coordinating all downstream signal contracts. |
| `WINS_TO_WIN_MATCH` | 2 | Game-concept locked (best-of-3). Change to 3 = best-of-5, doubles session length, requires UI revision. |
| `STICKMAN_COUNT` | 4 (1 player + 3 bots) | Game-concept locked MVP. |
| Danger Zone implementation as flag-in-FIGHTING | Locked | Adding 7th state would double FSM transition table without functional gain. |
| Pause BLOCKED in KILL_SHOT | Locked | Cinematic 0.4s + 1.6s sequence must complete uninterrupted. |
| Browser focus auto-pause = ENABLED | Locked MVP | Resolves Movement OQ-08. V1 may add toggle in Settings. |
| Simultaneous-deaths = DRAW round | Locked | Pillar 1 — cleanest, most legible result. First-processed-signal arbitration was rejected. |
| Timeout = highest-HP wins | Locked | Skip KILL_SHOT (administrative, not cinematic). |
| Match-restart = auto after MATCH_END_DISPLAY_DURATION | Locked MVP | V1 adds Play Again / Main Menu UI. |

### Knob Interactions

- **`T_WARN/T_CLOSE/T_LETHAL × ROUND_HARD_TIMEOUT`**: must satisfy strict ordering. The 180s ceiling minus 120s lethal start = 60s of LETHAL pressure to force resolution. If LETHAL is shortened, timeouts become more common.
- **`ROUND3_TEMPO_FACTOR × T_LETHAL`**: at factor 0.75, round 3 LETHAL fires at 90s. With ROUND_HARD_TIMEOUT still at 180s, round 3 has 90s of LETHAL pressure (vs 60s in rounds 0/1) — round 3 is structurally more compressed. If factor drops to 0.5, lethal fires at 60s — almost half the round is lethal.
- **`KILL_SHOT_DISPLAY_DURATION × MATCH_END_DISPLAY_DURATION`**: pacing balance. If kill-shot is 1.6s + post-round 3.0s + match-end 4.0s = 8.6s of "waiting" between an end and the next start. Tune together.

### Tuning Workflow

1. **Sprint 1 Week 4 (after Movement + Combat + Weapons playtest)**: validate `ROUND_HARD_TIMEOUT` and Danger Zone phase boundaries. Track average round duration across 10+ matches. Target: 60-90s natural rounds (well under 180s ceiling); <5% timeout rate.
2. **Sprint 1 Week 4**: tune `KILL_SHOT_DISPLAY_DURATION` for "Vittoria Che Si Sente" feel. Lead designer judgment.
3. **Sprint 2**: tune `ROUND3_TEMPO_FACTOR` based on observed round-3 feel. If round 3 doesn't feel different from round 1 in 1-1 matches, lower factor (more aggressive). If round 3 feels rushed/unfair, raise to 0.85.
4. **Tier-2 knobs** (`POST_ROUND_DISPLAY_DURATION`, `MATCH_END_DISPLAY_DURATION`, `ROUND_INTRO_DURATION`) tune last — they're flow knobs, not feel knobs. Adjust for "do I want to play again?" measurement.

## Visual/Audio Requirements

### Visual

RSM does NOT directly own visual rendering. It triggers visuals via signals consumed by other systems:

| Visual element | Owner | RSM's role |
|---|---|---|
| Pre-round expanding circle (Art Bible 2.2) | RSM (instantiates the node), animates over `ROUND_INTRO_DURATION = 2.0s` | DIRECT OWNER — instantiate, Tween, free at FIGHTING entry. (Per Arena V/A negative-requirements: circle owned by RSM, not Arena.) |
| Kill-shot freeze (Art Bible 2.3 / Camera GDD) | Camera/View | TRIGGER via `CameraView.kill_shot_freeze(camera)` |
| Trophy slam visual (Art Bible 2.5) | Pre/Post-Round Screens | TRIGGER via `post_round_started` signal |
| Death dissolve animation (Art Bible 2.6) | Pre/Post-Round Screens | (Not directly RSM-triggered — H&D fires `died`, Pre/Post-Round Screens consumes that for the dissolve) |
| Danger Zone shrink + boundary (Art Bible 2.4) | Danger Zone system | TRIGGER via `danger_zone_phase_changed` signal |
| Match victory/defeat screen | Pre/Post-Round Screens | TRIGGER via `match_ended(winner, wins_table, player_outcome)` signal |
| HUD round counter / score / timer | HUD | (Pull — HUD reads RSM state) |

### Pre-round circle visual spec (RSM-owned)

Per Art Bible 2.2 + Arena V/A:
- Hand-drawn imperfect circle (single Crayon Black `#1A1A2E` stroke, 4px, slightly broken)
- Wobble shader applied via `WobbleSprite.apply_to(node)` per Crayon Wobble Shader GDD
- Tweens from radius 0 at `arena_loader.get_arena_center()` to radius matching the playable area boundary over 2.0s
- Easing: `Tween.TRANS_QUART, EASE_OUT` (fast start, slow finish — feels "drawn quickly")
- After `ROUND_INTRO_DURATION` expires, circle is `queue_free`d before FIGHTING begins

### Audio

RSM owns 4 audio events directly:

| Event | SFX | Trigger | Notes |
|---|---|---|---|
| **Music** | Arena's `music_track` (per Arena scene's exported field) | `MATCH_SETUP` after `arena_loaded` | Once per match. Continues through all rounds; does NOT restart per round. |
| **Round-intro chalk-circle scratch** | `round_intro_scratch` (Audio catalog) | `ROUND_INTRO` entry | Spatial 2D (at arena center). Once per round. |
| **Victory sting** | `kill_shot_sting` (Audio catalog) | `KILL_SHOT` entry | Non-positional. Plays through SFX bus per Audio GDD Rule 4. |
| **Defeat sting** | `defeat_sting` (Audio catalog) | `KILL_SHOT` entry, IF player is NOT the survivor | Queued after `sting_completed` of victory sting. Layered or sequenced per Audio GDD. |

RSM does NOT own:
- Hit SFX (Combat owns)
- Weapon swing whoosh, weapon hit SFX (Combat / Weapons)
- Death dissolve SFX (Pre/Post-Round Screens)
- Pickup "shing" SFX (Stickman Spawning per Audio GDD)
- Body-thud-on-wall SFX (Movement)

> **📌 Asset Spec Flag** — Round-intro scratch SFX needs an Audio catalog entry. Currently listed in Audio GDD Section 7 as `Pre-round chalk-circle scratch` (per Audio Rule 7). Confirmed naming alignment. No new SFX additions.

## UI Requirements

RSM does NOT own UI directly. The HUD (system #17) and Pre/Post-Round Screens (system #18) own the UI; RSM's state is the data source.

### HUD reads (per HUD GDD when authored)

| HUD element | Driven by RSM | Behavior |
|---|---|---|
| Round counter | `round_index` (0-based) | "Round 1 of 3", "Round 2 of 3", "Round 3 of 3" — display 1-indexed |
| Score / wins per stickman | `wins_per_stickman` dictionary | Player's wins highlighted; bots' wins shown for opposition awareness |
| Round timer (optional V1) | `_round_timer` | Display countdown (`ROUND_HARD_TIMEOUT - _round_timer`) — MVP can omit; V1 polish |
| Danger Zone phase indicator (V1) | `danger_zone_phase` | Color-coded edge effect: SAFE no indicator, WARNING yellow pulse on screen edges, CLOSING red pulse, LETHAL solid red |

### Pre/Post-Round Screens reads (per their GDD when authored)

| Screen | Triggered by | Payload |
|---|---|---|
| Round-intro overlay | RSM enters ROUND_INTRO; the expanding circle is owned by RSM | (visible from in-world, not a UI overlay) |
| Post-round results | `post_round_started` signal | `winner, wins_table, was_timeout, round_index` |
| Match-end screen | `match_ended` signal | `winner, wins_table, player_outcome` (WIN / LOSS / DRAW) |

> **📌 UX Flag — Round State Machine**: this system contributes to the HUD AND Pre/Post-Round Screens. In Phase 4 (Pre-Production), run `/ux-design` to spec:
> 1. The in-match HUD layout (round counter + score + optional timer per Art Bible 3.4 stable-overlay)
> 2. The post-round results overlay (winner highlight, score update, "next round" countdown visual)
> 3. The match-end screen (Vittoria Che Si Sente treatment for WIN; consolation for LOSS; neutral for DRAW)

**Negative UI requirement** (Pillar 1 + Art Bible 3.4): no on-screen "FIGHT!" prompt or "PAUSED" text overlay during gameplay. The expanding pre-round circle IS the visual cue that fighting is about to begin. Pause is communicated via the Settings/Pause Menu (V1) — in MVP, pause is silent (game freezes, no UI).

## Acceptance Criteria

> **All 4 OQs flagged by qa-lead RESOLVED autonomously**:
> - Tiebreaker after max rounds: 1-1-1 produces MATCH_DRAW (no total_wins increment).
> - Round timer: YES, ROUND_HARD_TIMEOUT = 180s; F5 timeout resolution.
> - Pause-allowed states: ALL except KILL_SHOT.
> - Browser focus auto-pause: YES (resolves Movement OQ-08).

### H1 — State Transitions (Logic, BLOCKING)

Test location: `tests/unit/rsm/state_transitions_test.gd`

- **AC-RSM-1.1 — Entry/exit hooks fire same frame**: GIVEN any valid transition trigger, WHEN frame N processes, THEN current state's `_exit()` fires before next state's `_enter()`; both within same frame.
- **AC-RSM-1.2 — `round_started` emitted at FIGHTING entry**: GIVEN ROUND_INTRO timer expires, WHEN transition to FIGHTING, THEN `round_started(round_index)` emitted exactly once with correct index.
- **AC-RSM-1.3 — `round_ended` emitted at KILL_SHOT entry**: GIVEN alive_count == 1, WHEN transition to KILL_SHOT, THEN `round_ended(round_index)` emitted exactly once.
- **AC-RSM-1.4 — `post_round_started` emitted at POST_ROUND entry**: GIVEN KILL_SHOT timer expires (or timeout fires), WHEN transition to POST_ROUND, THEN `post_round_started(winner, wins_table, was_timeout, round_index)` emitted with correct payload.
- **AC-RSM-1.5 — `match_ended` emitted at MATCH_END entry**: GIVEN match-end condition, WHEN transition to MATCH_END, THEN `match_ended(winner, wins_table, player_outcome)` emitted with `player_outcome` ∈ {WIN, LOSS, DRAW}.
- **AC-RSM-1.6 — `round_index` increments per round**: GIVEN match begins at round_index=0, WHEN each round completes (POST_ROUND → ROUND_INTRO transition), THEN round_index increments by 1. Reaches max 2 in best-of-3.
- **AC-RSM-1.7 — `match_id` increments per match**: GIVEN match N ends, WHEN new MATCH_SETUP, THEN match_id == N + 1; persisted via SaveLoad.save before MATCH_SETUP exit.
- **AC-RSM-1.8 — Only Transition-Table transitions are legal**: GIVEN any condition, WHEN a state transition occurs, THEN the (from_state, to_state, trigger) tuple appears in the Transition Table (Rule 12) — no other transition is ever taken. Verifiable by instrumenting `_transition_to()` and asserting every recorded tuple against the table (covers the FIGHTING→POST_ROUND timeout skip AND the MATCH_SETUP/ROUND_INTRO→ERROR paths as legal; FIGHTING→MATCH_END remains illegal because it is not listed).
- **AC-RSM-1.9 — Timeout SKIPS KILL_SHOT**: GIVEN `_round_timer >= 180s` AND alive_count > 1, WHEN F5 timeout resolution fires, THEN transition is FIGHTING → POST_ROUND (NOT through KILL_SHOT). Camera.kill_shot_freeze is NOT called.

### H2 — Win Condition Logic (Logic, BLOCKING)

Test location: `tests/unit/rsm/win_condition_test.gd`

- **AC-RSM-2.1 — Single survivor → KILL_SHOT**: GIVEN exactly 1 stickman alive after `died` processing, WHEN deferred check runs, THEN transition to KILL_SHOT with `_round_winner` = survivor.
- **AC-RSM-2.2 — Simultaneous all-die → DRAW**: GIVEN all remaining alive stickmen die same frame (alive_count → 0), WHEN deferred check runs, THEN transition to KILL_SHOT with `_round_winner = null`. POST_ROUND credits no win.
- **AC-RSM-2.3 — Tie round increments no counter**: GIVEN `_round_winner == null`, WHEN POST_ROUND processes, THEN no `wins_per_stickman` entry changes.
- **AC-RSM-2.4 — Best-of-3: first to 2 wins → MATCH_END**: GIVEN any stickman's `wins_per_stickman[id] >= 2`, WHEN POST_ROUND evaluates F3, THEN transition to MATCH_END (skipping next ROUND_INTRO).
- **AC-RSM-2.5 — 1-1-1 DRAW match**: GIVEN round_index reaches 2 AND no stickman has wins >= 2, WHEN POST_ROUND F3 evaluates, THEN transition to MATCH_END with `match_winner = null`, `player_outcome = DRAW`. `total_wins` NOT incremented.
- **AC-RSM-2.6 — Timeout: highest HP wins**: GIVEN F5 fires with surviving=[player(HP=70), bot_a(HP=45), bot_b(HP=20)], WHEN sorted, THEN winner = player. POST_ROUND credits wins_per_stickman[player] += 1, was_timeout=true.
- **AC-RSM-2.7 — Timeout: tied highest HP → DRAW**: GIVEN F5 fires with surviving={player(50), bot_a(50)}, WHEN sorted, THEN winner = null (tied). DRAW round.

### H3 — Coordination Contracts (Integration, BLOCKING)

Test location: `tests/integration/rsm/`

- **AC-RSM-3.1 — Arena.request_load called at MATCH_SETUP**: GIVEN MATCH_SETUP entry, WHEN _enter completes, THEN `arena_loader.request_load("arena_01")` called exactly once.
- **AC-RSM-3.2 — Arena.request_unload called at POST_ROUND exit (next-round path)**: GIVEN POST_ROUND completes with the match continuing, WHEN the exit sequence runs (Rule 6: unload → await `arena_unloaded` → increment `round_index` → `request_load`), THEN `arena_loader.request_unload()` is called exactly once, BEFORE `request_load`, and NOT during POST_ROUND entry. On the match-over path, `request_unload` is NOT called (MATCH_SETUP's unload-if-loaded guard owns cleanup).
- **AC-RSM-3.3 — Camera.kill_shot_freeze called once per KILL_SHOT entry**: GIVEN KILL_SHOT entry, WHEN _enter completes, THEN `CameraView.kill_shot_freeze(camera)` called exactly once. NEVER called outside KILL_SHOT entry.
- **AC-RSM-3.4 — Audio sting on player outcome**: GIVEN KILL_SHOT entry, WHEN _enter, THEN if player is survivor: `play_sting("kill_shot_sting")`; else: `play_sting("kill_shot_sting")` THEN `play_sting("defeat_sting")` (chained via sting_completed). Exactly 1-2 sting calls per round.
- **AC-RSM-3.5 — Music continues across rounds within match**: GIVEN music playing in round 0 FIGHTING, WHEN transition through KILL_SHOT → POST_ROUND → ROUND_INTRO → FIGHTING for round 1, THEN `play_music()` is NOT called again. Music continues from current position. (Verifiable via spy on AudioBus.play_music.)
- **AC-RSM-3.6 — Music starts fresh per match**: GIVEN MATCH_SETUP entry, WHEN _enter completes (after arena_loaded), THEN `play_music(track)` called exactly once.
- **AC-RSM-3.7 — Weapons receive `round_started` before FIGHTING**: GIVEN transition ROUND_INTRO → FIGHTING, WHEN _enter, THEN `round_started(round_index)` emitted BEFORE any stickman's `_process` runs. (Verifiable via signal connection order test.)
- **AC-RSM-3.8 — Weapons receive `round_ended` before next ROUND_INTRO**: GIVEN KILL_SHOT entry (transitioning from FIGHTING), WHEN _enter, THEN `round_ended(round_index)` emitted. By next ROUND_INTRO entry, no weapon node remains in scene tree.
- **AC-RSM-3.9 — Stickman_Spawner.spawn_all called at ROUND_INTRO**: GIVEN ROUND_INTRO entry, WHEN _enter, THEN `Stickman_Spawner.spawn_all(arena_loader.get_stickman_spawn_points())` called exactly once.
- **AC-RSM-3.10 — Stickmen frozen during ROUND_INTRO**: GIVEN ROUND_INTRO active, WHEN any stickman's RigidBody2D state checked, THEN `freeze == true` for all 4 stickmen. At FIGHTING entry, all 4 unfrozen.

### H4 — Pause + Focus Handling (Logic + Integration, BLOCKING)

- **AC-RSM-4.1 — ESC triggers pause in FIGHTING**: GIVEN FIGHTING active, WHEN player presses ESC, THEN `get_tree().paused == true` AND `_is_paused == true`.
- **AC-RSM-4.2 — ESC unpauses**: GIVEN `_is_paused == true`, WHEN player presses ESC again, THEN `get_tree().paused == false` AND `_is_paused == false`.
- **AC-RSM-4.3 — ESC BLOCKED in KILL_SHOT**: GIVEN KILL_SHOT active, WHEN player presses ESC, THEN no pause occurs; `get_tree().paused` remains false; `_is_paused` remains false.
- **AC-RSM-4.4 — Pause allowed in MATCH_SETUP / ROUND_INTRO / POST_ROUND / MATCH_END**: GIVEN any of these states active, WHEN ESC pressed, THEN pause fires normally.
- **AC-RSM-4.5 — Browser focus loss → auto-pause**: GIVEN any pause-allowed state, WHEN `get_viewport().focus_exited` fires, THEN `_is_paused = true` and `get_tree().paused = true` (auto-pause).
- **AC-RSM-4.6 — Browser focus regain → auto-resume**: GIVEN `_is_paused == true` from focus loss, WHEN `focus_entered` fires, THEN auto-resume (`_is_paused = false`, `get_tree().paused = false`).
- **AC-RSM-4.7 — `_round_timer` halts during pause** [sim, frame-counted]: GIVEN FIGHTING active with `_round_timer = 75s`, WHEN the game is paused and N physics frames are advanced via `simulate_frames(N)` (e.g., N = 1800), THEN on resume `_round_timer == 75s` exactly (advanced 0 — the `_is_paused` guard blocks accumulation). NO wall-clock wait: frame-counted per testing standards, using the injected `time_provider`.

### H5 — Cross-System Race Conditions (Integration, BLOCKING)

- **AC-RSM-5.1 — Same-frame deaths → 1 KILL_SHOT trigger**: GIVEN 2 stickmen die same frame, WHEN `_check_win_condition` runs (deferred), THEN exactly 1 KILL_SHOT entry. No double-fire of `kill_shot_freeze` or `round_ended`.
- **AC-RSM-5.2 — Round-end during weapon mid-fuse**: GIVEN bomb mid-fuse in FIGHTING, WHEN round ends (`round_ended` emitted), THEN bomb's `_on_round_ended` callback fires AND bomb `queue_free`d before next ROUND_INTRO entry. AOE never fires.
- **AC-RSM-5.3 — `freeze_completed` race with KILL_SHOT_FREEZE_SAFETY**: GIVEN KILL_SHOT active, WHEN `freeze_completed` arrives within 2.0s real-time, THEN safety timer cancelled; KILL_SHOT_DISPLAY_DURATION begins from freeze_completed timestamp. If `freeze_completed` doesn't arrive within 2.0s real, force-transition to POST_ROUND with error log.
- **AC-RSM-5.4 — `died` outside FIGHTING ignored**: GIVEN RSM state != FIGHTING, WHEN `died` signal fires (e.g., delayed DoT), THEN `_alive_count` not modified, no transition triggered.
- **AC-RSM-5.5 — Duplicate `died` for same stickman ignored**: GIVEN `_alive_flags[X.id] == false` (X already counted as dead), WHEN second `died(X, …)` fires, THEN `_alive_count` not decremented. Logged as defensive.

### H6 — Performance (Logic, BLOCKING for steady-state)

- **AC-RSM-6.1 — Single-frame transitions**: GIVEN any valid transition trigger on frame N, WHEN frame N completes, THEN RSM is fully in new state by frame N+1. No multi-frame transitions.
- **AC-RSM-6.2 — RSM `_process` cost ≤ 0.05ms steady-state**: GIVEN FIGHTING active (no transition), WHEN profiled over 300 frames, THEN average `RSM._process()` cost ≤ 0.05ms; worst-case spike ≤ 0.2ms.

### H7 — Persistence (Logic + Integration, BLOCKING)

- **AC-RSM-7.1 — `match_id` persists across matches**: GIVEN match N ends, WHEN new MATCH_SETUP, THEN `SaveLoad.get("match_id")` == N + 1 (loaded from previous save).
- **AC-RSM-7.2 — `total_wins` increments on player WIN only**: GIVEN MATCH_END entry with `player_outcome == WIN`, WHEN _enter completes, THEN `SaveLoad.set("total_wins", prev + 1)` called. For LOSS or DRAW: total_wins unchanged.
- **AC-RSM-7.3 — Save failure handled**: GIVEN `SaveLoad.save()` returns `false` and `save_completed(false)` is emitted, WHEN RSM persists at MATCH_SETUP or MATCH_END, THEN a warning is logged, RSM emits no failure signal of its own, gameplay continues, AND in-memory `match_id`/`total_wins` remain correct for the session (E8).

### H8 — Visual / Audio Dispatch (Visual, ADVISORY)

Evidence: `production/qa/evidence/`

- **AC-VA-01 — Pre-round circle visible during ROUND_INTRO**: GIVEN ROUND_INTRO active, WHEN observed, THEN expanding circle is visible at arena center, Tweens to bounds over 2.0s. Lead sign-off.
- **AC-VA-02 — Kill-shot freeze + sting sync**: GIVEN KILL_SHOT entry, WHEN observed, THEN camera freeze AND victory sting trigger same frame; sting plays through freeze (slow-mo audio per Camera GDD). Lead sign-off.
- **AC-VA-03 — Round 3 zone is visibly faster**: GIVEN match in round 3 (round_index=2), WHEN observed, THEN Danger Zone WARNING/CLOSING/LETHAL phases fire at 45/**67.5**/90s instead of 60/90/120s (canonical F2 values — a UI display MAY show "68" but timestamps assert 67.5, per the Rule 12 canonical-value note). Verifiable via spy on `danger_zone_phase_changed` timestamps.
- **AC-VA-04 — Music continuity across rounds**: GIVEN match in progress, WHEN transitioning round 0 → round 1, THEN music does not pause/restart audibly. Manual playtest sign-off.

### Story Classification

| Group | Story Type | Gate Level | Test location |
|---|---|---|---|
| H1 (State transitions) | Logic | BLOCKING | `tests/unit/rsm/state_transitions_test.gd` |
| H2 (Win condition) | Logic | BLOCKING | `tests/unit/rsm/win_condition_test.gd` |
| H3 (Coordination contracts) | Integration | BLOCKING | `tests/integration/rsm/coordination_test.gd` |
| H4 (Pause + focus) | Logic + Integration | BLOCKING | `tests/integration/rsm/pause_test.gd` |
| H5 (Race conditions) | Integration | BLOCKING | `tests/integration/rsm/races_test.gd` |
| H6 (Performance) | Logic | BLOCKING | `tests/integration/rsm/perf_test.gd` |
| H7 (Persistence) | Logic + Integration | BLOCKING | `tests/integration/rsm/persistence_test.gd` |
| H8 (Visual/Audio) | Visual | ADVISORY | `production/qa/evidence/` |

### QA Notes

- **Browser focus auto-pause** (AC-RSM-4.5/4.6) requires manual playtest in actual browser — `focus_exited` cannot be reliably triggered in a headless test runner. Document via screenshot/video evidence.
- **AC-RSM-6.2 performance criterion** requires Godot profiler in browser build — not automatable in gdUnit4 headless. Document evidence in smoke report.
- **Round 3 tempo factor** (AC-VA-03): test by simulating 1-1 match score going into round 2, OR by injecting `round_index = 2` directly via test fixture.
- **Provisional contracts**: Pre/Post-Round Screens, HUD, Bot AI, Stickman Spawning, Stat Tracking, Danger Zone GDDs not yet authored. RSM tests use mock implementations of these. When real GDDs land, integration tests must be revisited.

## Open Questions

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-RSM-01 | Is `ROUND_HARD_TIMEOUT = 180s` the right ceiling? Does it ever actually fire in practice? | game-designer + playtest | Sprint 1 Week 4 playtest. Track timeout-trigger frequency. Target: <5% of rounds end via timeout. If higher, lower ceiling OR raise Danger Zone DoT rate (Danger Zone GDD owns DoT). | Sprint 1 Week 4 |
| OQ-RSM-02 | Is `ROUND3_TEMPO_FACTOR = 0.75` perceptible enough? Does round 3 of a 1-1 match feel measurably different? | game-designer + playtest | A/B test 0.75 vs 1.0 (no factor) vs 0.65 (more aggressive). Players should report "round 3 felt different." If indistinct, lower to 0.65. | Sprint 1 Week 4 |
| OQ-RSM-03 | Is `KILL_SHOT_DISPLAY_DURATION = 1.6s` the right post-freeze hold? | game-designer + playtest | Subjective sign-off after watching 5+ kill-shots in a session. If "the moment hangs too long" → 1.2s. If "I didn't have time to feel it" → 2.0s. | Sprint 1 Week 4 |
| OQ-RSM-04 | The 1-1-1 DRAW match outcome — should it offer the player a "rematch immediately" option, or auto-advance to a new match? | game-designer + ux-designer | MVP: auto-advance. V1: add "Rematch (same arena)" button on the MATCH_END screen for DRAW outcomes. | V1 polish |
| OQ-RSM-05 | Browser focus auto-pause: should it be opt-out via Settings menu? Some players prefer "let it keep going" for soak testing or speedruns. | game-designer + accessibility-specialist | Default ENABLED in MVP. V1 Settings menu adds toggle "Pause on tab unfocus" (default true). | V1 design |
| OQ-RSM-06 | Should RSM emit a `pause_changed(is_paused: bool)` signal so other systems can hook custom pause behavior? | gameplay-programmer + game-designer | Default NO — Godot's `get_tree().paused` is observable directly via `is_paused()` accessor. Adding signal adds complexity. Reconsider if a system needs to react specifically to RSM-driven pause vs other pause sources. | V1 if needed |
| OQ-RSM-07 | Does the player need a "Pause Menu" UI in MVP, or is silent freeze acceptable? | ux-designer + game-designer | MVP: silent freeze (no overlay UI). Per game-concept, MVP can ship without a main menu — pause is dev-time use. V1 adds Pause Menu. | V1 |
| OQ-RSM-08 | If the simultaneous-deaths DRAW logic (Rule 9) feels unsatisfying in playtest ("we both died but it was actually a tie!"), should we revisit the resolution? | game-designer + playtest | Default DRAW = no win credited. If 3+ players in playtest say "felt unfair," revisit Combat OQ-COM-01 with a different rule (e.g., "last killer credited"). | Sprint 1 Week 4 |
| OQ-RSM-09 | The `_round_timer` uses scaled time per F7. During kill-shot freeze (`time_scale = 0.05`), the timer slows — but RSM is in KILL_SHOT, not FIGHTING, so the timer doesn't tick. However, if `_round_timer` is read by HUD during KILL_SHOT, the frozen value is shown. Is this correct, or should HUD show "—" during KILL_SHOT? | ux-designer + HUD GDD author | Default: HUD reads frozen value (cleanest implementation). HUD GDD authoring will resolve. | HUD GDD |
| OQ-RSM-10 | The defeat sting (cartoon "wah-wah") fires after victory sting on player loss. Does the layered audio feel right, or should one fully complete before the other? | sound-designer + audio-director + playtest | Default: sequenced (defeat after `sting_completed` of victory). If layered feels punchier in playtest, revisit Audio GDD. | Sprint 1 Week 4 |
| OQ-RSM-11 | Save/Load failure (E8): should RSM surface an in-game warning, or stay silent until main menu? | ux-designer + game-designer | Default: silent during gameplay; warn icon on HUD if `save_completed(false)` is received (HUD subscribes to SaveLoad directly, per E8). V1 main menu surfaces a "Save data error — your progress may not persist" message. | V1 |
| OQ-RSM-12 | When player closes browser mid-match (E14): the abandoned match is lost (`match_id` was incremented at MATCH_SETUP, but no win credited). Should we add a "match-in-progress" save slot for resume capability? | game-designer + ux-designer | Out of MVP scope. V1 may add resume — would require persisting full game state (HP, weapons, positions, scores). Significant complexity. | V1 polish |
