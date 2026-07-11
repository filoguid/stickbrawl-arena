# Review Log — Round State Machine

Revision history for `design/gdd/round-state-machine.md`. Newest entry first.

---

## Review — 2026-07-05 (lean re-check) — Verdict: APPROVED
Scope signal: M
Depth: Lean closure verification (fresh reviewer subagent, read-only) + same-session residual fixes
Blocking items: 0 remaining | First pass verdict: STILL NEEDS REVISION (design sound + mirrored;
AC/table sync residuals)
Prior verdict resolved: Yes.
Re-check confirmed all 5 lead rulings honored in the normative sections (reload lifecycle,
PROCESS_MODE_ALWAYS + manual timers + time_provider, Save/Load mirror incl. match_id and no
save_failed, retry-once-then-ERROR, 67.5 canonical). Residuals found and fixed in the same pass:
AC-RSM-1.8 rewritten as "only Transition-Table transitions are legal" (was still the old >1-jump
text); AC-RSM-3.2 → unload at POST_ROUND *exit*, next-round path only; AC-VA-03 → 45/67.5/90s;
save-load.md "Round lost / after each round" trigger row deleted + Overview cadence fixed;
State enum + Locked table 6→7 states (ERROR); deps-table Input row → idiomatic
`event.is_action_pressed` under ALWAYS; E20 rewritten for the no-unload match-over path.
Minor deferred (non-blocking): null vs NO_WINNER(-1) mixed usage in F3/F4/F5 prose + some H2 ACs
— cleanup opportunity at architecture time, semantics unambiguous.

---

## Revision — 2026-07-05 — All findings resolved (pending re-check)

Resolves the 2026-07-05 review (4 blocking + 6 recommended + nice-to-haves). Applied by a
revision subagent + central completion (agent interrupted by session limit before reporting).

1. **Arena reload lifecycle unified** (Transition-Table ordering wins): POST_ROUND exit =
   unload → await arena_unloaded → increment → request_load; ROUND_INTRO entry awaits
   `arena_loaded` BEFORE spawning; match-over path skips reload; MATCH_SETUP unloads-if-loaded.
   Parenting contract pinned: stickmen are children of the arena scene (unload frees bodies —
   the movement.md:412 dependency); added to the Stickman Spawning forward contract.
2. **Pause model corrected**: RSM `process_mode = PROCESS_MODE_ALWAYS` (load-bearing — PAUSABLE
   would deadlock on first ESC since `_input` stops under tree pause); state timers = manual
   delta accumulation guarded by `_is_paused` (no SceneTreeTimers); F7 coherent.
3. **Save/Load contract aligned** (save-load.md edited too, central): `match_id` added to the
   MVP+V1 schemas (reviewed, bounded); signals = `save_completed(success)` only (no `save_failed`
   — E8, deps table, AC-RSM-7.3, OQ-RSM-11 all updated); `total_wins` = MATCH wins at MATCH_END
   (save-load.md triggers/deps/AC rewritten).
4. **Load-failure policy**: retry once (`ARENA_LOAD_MAX_RETRIES = 1`) → terminal `ERROR` state
   (no auto-restart, no match_id increment/save); Transition Table updated; E18 fixed;
   AC-RSM-1.8 rewritten as "only Transition-Table transitions are legal".
5. **67.5s canonical** (display MAY round to 68, display-only); injectable `time_provider` in
   Shared Resources; AC-RSM-4.7 frame-counted (no wall-clock, completed centrally); recommended
   1-6 and nice-to-haves applied (Rule 8 xref, DZ round-signal contract, F3 pre-increment note,
   E4 cleanup, winner = stickman index int, E12 winner-lock AC added).

---

## Review — 2026-07-05 — Verdict: NEEDS REVISION
Scope signal: M
Depth: Lean (single-session reviewer subagent, no specialist panel)
Blocking items: 4 | Recommended: 6 | Nice-to-have: 6
Prior verdict resolved: First review
Completeness: 8/8 sections

Summary: A genuinely strong first draft — the FSM core (simultaneous-death DRAW, timeout
skip-kill-shot, deferred win check), the time_scale composition with Camera, and the
forward-contract discipline for six unauthored systems are sound. It fails on the seams: the
round-to-round arena unload/reload lifecycle is self-contradictory with no arena_loaded await,
the pause model rests on an incorrect Godot pause/_input assertion that deadlocks a naïve
implementation, the Save/Load contract diverges on three points, and the load-failure path is
an unlisted transition that livelocks. All four blockers are contract/spec fixes, not
redesigns — one revision pass plus small updates to save-load.md and combat-hit-detection.md.

### Blocking
1. **Per-round arena reload lifecycle contradictory + hole.** Rule 6 (:151) unloads at
   POST_ROUND *entry*; Transition Table (:279) at POST_ROUND *exit* — two orderings for the
   same op. No state awaits `arena_loaded` between rounds (only MATCH_SETUP does, once);
   ROUND_INTRO (:89) spawns stickmen against a possibly-unloaded arena (Arena re-instantiates
   per round). Sub-issues: (a) match-over path never unloads before MATCH_SETUP re-loads (E20
   :653 hand-waves); (b) movement.md:412 relies on "scene unload frees the RigidBody2D nodes"
   but nothing pins stickmen as children of the arena scene — if the unauthored Spawner parents
   them elsewhere, round 2 duplicates stickmen. The core loop is unimplementable from this spec.
2. **Pause model rests on a false Godot claim → deadlock.** :177 claims `_input` "runs
   regardless of get_tree().paused" — false under default PROCESS_MODE_PAUSABLE: first ESC
   pause is permanent. Doc never specifies RSM `process_mode = PROCESS_MODE_ALWAYS`; F7 is
   incoherent (:535 "physics halted by paused" vs :540 `_is_paused` guard — dead code under
   PAUSABLE, essential under ALWAYS); ":183 timers freeze automatically" true only for PAUSABLE
   timers, contradicting RSM-as-ALWAYS. Fix: RSM ALWAYS + keep guards + state child-timer
   modes. (time_scale composition with Camera is otherwise sound — Camera restores 1.0 before
   freeze_completed ✓.)
3. **Save/Load contract mismatches (three).** (a) RSM persists `match_id` (:72, :685); Weapons
   reads it for the rarity seed — but match_id appears NOWHERE in save-load.md's schema
   (:57, :68), and schema changes require review (save-load.md:284). (b) RSM listens for
   `save_failed` (E8 :597, :685, AC-RSM-7.3 :943) — API exposes only
   `save_completed(success)`/`load_completed(success)` (save-load.md:107-108); E8's "returns
   error code" vs bool. (c) total_wins cadence: save-load.md says per-ROUND (:89-90, :153,
   :296, AC :360); RSM increments only at MATCH_END on match WIN (:167). Divergent persistence
   contract on a hard dependency.
4. **Orphan transition + livelock.** E18 (:645) defines MATCH_SETUP → MATCH_END on
   `arena_load_failed`, absent from the "exhaustive" Transition Table (:267-281) and
   contradicting AC-RSM-1.8 (:886). Defined behavior loops forever: fail → MATCH_END (4s) →
   auto-restart → match_id+=1 + save() → fail again — infinite ~4.5s retry incrementing and
   persisting match_id, no cap, no terminal error state.

### Recommended (condensed)
1. 68s vs 67.5s CONFIRMED still inconsistent (Rule 12 :241 + AC-VA-03 :951 vs F2 :377 +
   registry 67.5) — and it now matters: AC-VA-03 asserts a value the formula doesn't produce.
   Standardize 67.5 or state a display-rounding rule.
2. Combat OQ-COM-01 stale fallback CONFIRMED (combat-hit-detection.md:813 "first-processed
   wins" vs RSM DRAW resolution, :740 claims resolved). Update Combat's OQ table.
3. Broken cross-ref: :64 "See Rule 7 for pause semantics" — pause is Rule 8.
4. Danger Zone round-end reset unspecified (phase changes monotonic in-round; SAFE set silently
   at FIGHTING entry :106 with no emission). Subscribe DZ to round signals or emit SAFE.
5. F3 variable table (:410) says round_index "after increment" — Rule 6 evaluates F3 BEFORE
   incrementing (and only works pre-increment). Fix description.
6. AC-RSM-1.8 "cannot jump >1 state forward" incoherent with legal FIGHTING→POST_ROUND skip
   (AC-RSM-1.9) and E18. Rewrite as "only Transition Table transitions are legal" (after
   fixing Blocking 4).

### Nice-to-have (condensed)
E4 (:577) stream-of-consciousness text — clean up; `_round_winner` type (object vs id)
inconsistent across Rule 9/F4/Rule 5; "coordinates 6 downstream systems" count wrong; E20
"2-3s" vs 3.0s; E12 winner-lock has no AC — add to H5; :177 idiomatic `_input` usage.

### AC quality notes
Strong structure (stable IDs, per-group paths, correct gates, honest QA notes, mocks mandated
for unauthored systems). Violations: AC-RSM-4.7 (:924) "pauses for 30 REAL seconds" —
wall-clock wait, forbidden; rewrite frame-counted. H1/H2/H5 depend on 2.0/1.6/3.0/4.0s timers
+ AC-RSM-5.3's 2.0s real-time safety, but no injectable clock exists anywhere (Shared
Resources :703 lists only read accessors) — coding standards require DI; specify a clock
abstraction or BLOCKING tests go sleep-based/flaky. AC-RSM-3.7 (:911) "signal connection order
test" vague — specify probe-node assertion. Payloads verified ✓: died(victim, killer,
was_headshot, killing_blow_damage) matches H&D exactly (incl. nullable killer); round
signals + bomb mid-fuse queue_free match weapons.md; all 12 rsm_* registry constants match.
