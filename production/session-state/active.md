# Active Session State

*Last updated: 2026-07-05 (post-FIX-NOW session)*

## Current Task
**/consistency-check DONE (2026-07-14): PASS after 1 fix.** Full registry sweep (113 entries x
11 GDDs): 110 clean; 1 real conflict fixed (combat Rule 9 melee row still said "off-center
impulse for spin" -> aligned to apply_torque_impulse per weapons Rule 4; movement Rule 4
hedging wording aligned too); 1 missing entry added (arena_id_mvp = "arena_01", shared by
RSM + Arena). All 2026-07-05 revision constants verified coherent (torque 6000, clamp 480,
arm delay 0.3, match_id chain, 67.5s, J/20 / 0.87xJ/6 / 4x envelopes, K_max 2400 in range).
NEXT: `/prototype full-round` (G7/G8 evidence — FRESH session recommended), then the 8
remaining GDDs, then `/create-architecture`.

### Previous: ALL 5 CORE GDDs APPROVED (2026-07-05). The 4 lean re-checks are done: Weapons and Arena
passed clean; Combat and RSM had AC/table-sync residuals (the interrupted agents' unfinished
mirrors) which were fixed in the same pass and verified. systems-index rows 8/9/10/12/13 =
Approved; all 5 GDD Status headers flipped. NEXT: `/consistency-check` (new values vs registry),
then `/prototype full-round` (G7/G8 evidence), then `/create-architecture`.

### Previous step (for context):
**All 4 GDD revisions APPLIED (2026-07-05, post-review).** The 18 blocking items across
arena/combat/weapons/RSM are resolved (revision subagents + central completion after a
session-limit interruption; every blocker verified closed by grep spot-checks). Also edited:
save-load.md (match_id schema + total_wins=MATCH-wins), audio.md (music AudioStream contract),
movement.md (dead-only AOE alignment, E12/OQ-7 resolved), entities.yaml (3 new weapon
constants + envelope notes). NEXT: lean re-checks ×4 (fresh sessions) → flip to Approved →
`/consistency-check` → `/prototype full-round`.

### Key decisions locked in this revision pass (lead rulings)
- **AOE impulse = dead-only** (live via apply_damage; corpses via apply_external_impulse;
  never both) — propagated to combat + weapons + movement.
- **Weapons legibility**: sub-60px live shoves on common weapons ACCEPTED by design (drama =
  corpse launches 4× + headshots + spin); final judgment at full-round playtest (G7/G8).
- **Mocio spin** = apply_torque_impulse, MOCIO_SPIN_TORQUE=6000 (prototype value).
- **Bomb landing** = linear flight to cursor clamped at bomb_max_throw_distance=480; visual arc.
- **Banana peel** arming delay 0.3s (peel_arm_delay).
- **RSM** = PROCESS_MODE_ALWAYS + manual delta timers + injectable time_provider;
  retry-once-then-ERROR on arena load failure; 67.5s canonical; stickmen parented under arena.
- **Save/Load**: match_id in schema; save_completed(success) only; total_wins = MATCH wins.
- **Music track** = @export AudioStream on arena root (matches play_music API; audio.md aligned).

### Review outcomes (2026-07-05, lean depth, one reviewer subagent per GDD)
| GDD | Verdict | Blocking | Headline |
|---|---|---|---|
| movement.md | **APPROVED** | 0 | 16/16 FIX-NOW closed |
| arena-map-loader.md | NEEDS REVISION | 3 | NO collision/physics spec (Movement Rule 9 + Weapons assume Arena owns it); Weapons backlink + seed API missing; 2 ACs assert unguaranteed properties |
| combat-hit-detection.md | NEEDS REVISION | 5 | AC-vs-Rule contradiction on AOE impulse path (double-knockback risk — also touches movement.md Rule 10/E5 wording); AOE audio self-contradiction; `_compute_damage` double-multiplier risk; overlap-on-enable API no-op; stale Weapons/RSM refs + K_max range violation |
| weapons.md | NEEDS REVISION | 6 | W-F3 travel table still on stale J/6 (live shoves of Mocio/Slingshot/bomb-edge fall below the 60px legibility floor — needs explicit design decision); Godot-3 `apply_impulse` arg order + E12 pipeline bypass; bomb landing undefined on open floor; banana peel self-trigger; W-F7 worked example wrong; AC-WB-03 unexecutable (199 vs 159 px) |
| round-state-machine.md | NEEDS REVISION | 4 | Arena reload lifecycle contradictory (no arena_loaded await between rounds); pause model on false Godot claim (PAUSABLE `_input` deadlock — needs PROCESS_MODE_ALWAYS); Save/Load contract diverges ×3 (match_id missing from schema, `save_failed` signal doesn't exist, total_wins per-round vs per-match); load-failure livelock (orphan transition E18) |

### Cross-cutting fix notes (for the revision sessions)
- The AOE impulse model decision (Combat Blocking 1) must be made ONCE and propagated:
  combat rules/ACs + movement.md Rule 10/E5 prose + weapons.md:128. Current docs disagree
  (dead-only vs alive-or-dead).
- combat OQ-COM-01 stale "first-processed wins" fallback vs RSM DRAW — confirmed by 2 reviewers.
- save-load.md needs a reviewed schema change (match_id) + API alignment (save_failed vs
  save_completed(success)) + total_wins cadence decision.
- Several docs need the Movement-style [pure logic]/[sim] AC tagging (combat H1/H2, arena
  H1.2/H1.4) and clock-injection for RSM's timer ACs (no wall-clock waits).
- Weapons legibility call: accept sub-60px live shoves (drama rides the corpse launch, per
  PROCEED prototype) OR retune K roster — game-designer decision, echoes GATE G6/G7.

### What was applied this session (source: handoff-2026-07-05.md FIX-NOW list)
1. `apply_external_impulse` contract reconciled — **canonical: 1-arg method ON the stickman body**
   (`stickman.apply_external_impulse(J)`, prototype precedent). Fixed combat-hit-detection.md:147
   (child-node form), weapons.md ~128/352/526 + AC-WN-04/AC-CE-09/E15 (2-arg forms), AC-FF-01.
   Movement Shared Resources now states the contract explicitly.
2. `contact_monitor = true` + `max_contacts_reported = 4` (1 wall + 3 stickmen) added to Rule 1 +
   Locked table + registry candidates; F5 dependency noted.
3. Single live/corpse multiplier: **4× measured (combat-vertical-slice)** everywhere; corpse =
   0.87 × J/6 measured; 2.7×/3.3× eliminated from movement.md + ADR-0001 + entities.yaml.
4. `mass = 1.0` **Locked** (removed from Tuning Knobs; Locked table cites the flat-combat-balance
   anti-pillar; Δv = J/mass noted in F2; registry updated).
5. weapons.md V_MAX → MOVE_SPEED (L91/129/139); L645-646 rewritten on the no-clamp model
   (escape ≈ 440 px effective, live J/20 / corpse 4×). Same-class stale cap reasoning ALSO fixed in
   combat-hit-detection.md (595/622/625) and entities.yaml bomb/banana notes (not in the original 16
   — flagged during verification, same defect class).
6. OQ-9 reformulated: "MECHANISM RESOLVED — Pillar-2 spectacle is an OPEN validation gate"
   (movement.md OQ table + Rule 7 + F3 + ADR Validation Criteria).
7. New **E16 chase-absorption** edge case (21–26 px vs ~35 standing, −30/40%; intentional physics;
   balance ruling deferred to Combat/Bot-AI; no mechanical mitigation — Rule 7).
8. **Rule 2b**: canonical `_physics_process` order (guard → lerp ACTIVE-only → knockback).
9. Solver-lag note (velocity write in `_physics_process` = 1 step behind solver) in Rule 2b + ADR;
   E1/E2/AC-M-F08/F09 reworded as regression-over-evidence, not guarantees.
10. AC-M-P02 → ADVISORY dedicated perf-runner with p50/p95; AC-M-P03 → static check BLOCKING +
    profile ADVISORY; AC-M-F12 isolation clause (bare scene, no walls in 2000 px, zero input).
11. Harness re-bucket: every H1/H3 AC tagged [pure logic] / [sim] / [static analysis]; [sim] =
    scene_runner + PhysicsServer2D + simulate_frames(n); blanket "never create_timer" note;
    Story Classification table updated.
12. AC-M-F05 bound derived from tuning (ln(80)/16.1 ≈ 0.27s, 0.5s = 2× margin) + stratification vs
    VQ01 (1.5s tuning-independent feel ceiling) explained; AC-M-VQ02 → ≥ 60 px from the legibility
    principle (1 body width), with "raise J, don't lower threshold" note.
13. F3: neutral-input worked example added; general form 0.79·J/(K+damp) with "valid only at
    defaults" caveat; math-order ≠ execution-order note.
14. F1 frame-2 damping parenthetical fixed (pure-lerp figures, pointer to F3).
15. damp_mode documented: COMBINE sums project default 0.1 + body 6.0 → effective 6.1; full config
    in Rule 5 + Locked table.
16. Rule 10 vestigial subscribe-prose removed (direct-call per OQ-6, now marked Resolved).

## GATE Register (from re-review 2026-07-05 — to be attached to sprint/milestone plans when they exist)
| # | Gate | Blocking what | When |
|---|---|---|---|
| G1 | Perf sweep V-Sync OFF (real headroom + explain the exact-60fps anomaly) | **Movement implementation epic close** | before epic Done |
| G2 | Smoke test on integrated GPU (all evidence so far is RTX 4050; min-spec is integrated) | Movement epic confidence | Week 2 |
| G3 | Frame-budget allocation across systems (0.05ms/stickman is invented) | perf ACs (AC-M-P02) become meaningful | producer/tech-director, before perf ACs count |
| G4 | F5 body-thud wiring + validation with placeholder SFX | F5 / AC coverage | Week 2 |
| G5 | Velocity-source API spec for F5 (`body_entered` has no contact data → `_integrate_forces` or `linear_velocity.length()` approximation) | F5 wiring | with G4 |
| G6 | Chase-absorption balance ruling (E16 — always-advance dominant-strategy risk) | Combat/Weapons tuning + Bot AI design | Bot-AI GDD / Week 2-3 tuning |
| G7 | ~~Pillar-2 spectacle sign-off~~ **CLOSED 2026-07-14** (full-round playtest: "si, ma solo con alcune armi" — per-weapon drama notes routed to Audio/VFX GDDs, no knockback retune; OQ-9 fully resolved) | — | Done |
| G8 | ~~3rd-party knockback legibility~~ **CLOSED 2026-07-14** (full-round playtest: "quasi sempre" — observation note carried to the full-fidelity playtest; impact stars + SFX expected to close the residual) | — | Done |

### DEFERRED (6, anti scope-creep — registered, no action)
AC-M-F15 counter-steer test (recommended), `docs/engine-reference/godot/modules/physics-2d.md`,
formal min-spec protocol, dedicated perf-runner build-out, "Jolt is 3D-only" source citation in ADR
(downgraded MEDIUM), browser-throttling/rAF/RSM focus_exited reconciliation.

## Files Modified This Session (2026-07-05, post-fix — uncommitted until fix-commit)
- `design/gdd/movement.md` — fixes 2,3,4,6,7,8,9,10,11,12,13,14,15,16 + status header
- `docs/architecture/adr-0001-stickman-locomotion-velocity-lerp.md` — fixes 3,6,9 + 1-arg note
- `design/gdd/weapons.md` — fixes 1,5 (+ E15 2-arg form found in verification)
- `design/gdd/combat-hit-detection.md` — fix 1 (:147, AC-FF-01) + stale V_MAX cap reasoning (595/622/625)
- `design/registry/entities.yaml` — fixes 3,4 + stale V_MAX / J-6-travel notes in bomb/banana entries
- `production/session-state/active.md` — this file

## Key Decisions Made (carried)
- **Engine**: Godot 4.6 + GDScript, Web (browser) target on itch.io
- **Visual direction**: Crayon Royale (felt-tip + notebook paper)
- **Review mode**: Lean (directors at phase gates only); the 2026-07-05 re-review ran full-depth
  deliberately (independent eyes on same-session revision) — re-check only needs `--depth lean`
- **ADR-0001** (Accepted): velocity-lerp locomotion, no hard clamp; **CD rulings**: mass=1.0 Locked;
  perf-analyst MAJOR → NEEDS REVISION (measurement gap ≠ design defect → GATEs); chase-absorption =
  documented edge case now, balance ruling later; committed swing confirmed by A/B
- **MVP scope**: 4 weeks, 19 systems minimal; prototype-driven path

## Immediate Next (in order)
1. **`/design-review design/gdd/movement.md --depth lean`** — re-check that the 16 FIX-NOW are
   closed → flip systems-index #9 to Approved.
2. **FRESH SESSIONS** ×4 (parallel OK) — `/design-review` for `arena-map-loader.md`,
   `combat-hit-detection.md`, `weapons.md`, `round-state-machine.md` (Combat & Weapons now have
   empirical numbers).
3. **FRESH SESSION** — `/prototype full-round`: 4 stickmen + 4 weapons + Danger Zone + RSM lifecycle
   (Pillar-2 spectacle gate G7/G8 evidence).
4. Future GDD authoring (stickman-spawning, weapon-spawning, danger-zone, bot-ai, hud,
   pre/post-round screens, stat-tracking, vfx) — for Vertical Slice.

## Open Questions (inherited, unchanged)
- Arena GDD: OQ-1, OQ-2, OQ-5 · Shader GDD: OQ-2
- Movement: OQ-2 (no-stun validation), OQ-4, OQ-5, OQ-7; **OQ-9 = mechanism resolved, spectacle gate
  OPEN (G7)**
- Combat: OQ-COM-02 (hitbox sizing), OQ-COM-09 (banana zero-damage), OQ-COM-01 stale-fallback note

## Gotchas (carried from handoff — still true)
- `linear_velocity` is stale in the frame `apply_central_impulse` is called (server updates at end
  of step) — guard ≥3 frames in any measurement
- freeze-teleport does NOT work from inside the physics step (idle/_input only) — Stickman Spawning
- `body_entered` needs `contact_monitor=true` + `max_contacts_reported>0` (now Locked in Rule 1)
- `_physics_process` order between nodes = scene order (Combat dispatch may land before or after
  the target's step in the same frame)
- Godot 4.6.2: re-extract from `%USERPROFILE%\Downloads\Godot_v4.6.2-stable_win64.exe.zip` (the
  scratchpad copy from the previous session is gone); use `_console.exe` to see prints

<!-- STATUS -->
Epic: Pre-production
Feature: GDD review & revision
Task: Wave-1 GDDs authored (spawning x2, danger-zone, bot-ai). Next: wave-1 reviews + wave-2 authoring
<!-- /STATUS -->
