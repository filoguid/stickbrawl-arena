# Review Log — Combat / Hit Detection

Revision history for `design/gdd/combat-hit-detection.md`. Newest entry first.

---

## Review — 2026-07-05 — Verdict: NEEDS REVISION
Scope signal: M
Depth: Lean (single-session reviewer subagent, no specialist panel)
Blocking items: 5 | Recommended: 8 | Nice-to-have: 5
Prior verdict resolved: First review
Completeness: 8/8 sections

Summary: Architecture sound, empirically validated (combat-vertical-slice PROCEED), unusually
well cross-referenced (registry/camera/shader/H&D all check out). But the doc predates the
Weapons and RSM GDDs and the 2026-07-05 prototype findings: two direct AC-vs-Rule
contradictions (AOE impulse path, AOE audio), a damage-computation ambiguity risking a doubled
headshot multiplier, a Godot API pattern that won't work as written, and a formula range the
authored bomb already violates. One focused revision pass; no core-design rework.

### Blocking
1. **ACs contradict Rules on who receives `apply_external_impulse` (double-knockback risk).**
   Rule 5 (:144-147), Rule 7 (:178), E1/E3/E8 say: live targets ONLY via apply_damage →
   pending_knockback; corpses get the direct impulse. But AC-HD-03 (:725) requires N+M impulse
   calls (live included) and AC-FF-01 (:750) requires the impulse on a LIVE player. Satisfying
   ACs = double knockback on live targets. NOTE: movement.md Rule 10 prose (:190) + E5 use
   "impulse on all, alive or dead" wording while movement.md's own interaction tables say
   dead-only — pick one model, fix AC-HD-03/AC-FF-01, propagate to Movement Rule 10/E5.
   weapons.md:124-128 sides with dead-only… but its own line 128 (post-fix) says "for all".
   The roster decision is Combat's to make; document it once, everywhere.
2. **AOE audio self-contradiction.** V/A (:687, :692) locks "bomb explode ONCE, per-target hit
   SFX NOT played for AOE"; AC-RD-03 (:744) requires per-target hit SFX; E8 (:490) counts 4 hit
   + 4 headshot-accent SFX (impossible: AOE is always BODY). Rule 7 dispatch (:174) plays SFX
   unconditionally — the AOE exception lives only in V/A, never in a Rule.
3. **`_compute_damage(weapon, hit_location) # F4` (:167)** — F4 defines knockback, not damage;
   no Combat formula defines damage. H&D applies the 2.5× multiplier internally
   (health-damage.md:52-62) — a Combat-side computation invites 6.25× headshots. Rule 7 must
   pass `weapon.base_damage` untouched.
4. **"Already inside on enable" mitigation is a no-op as specified (Godot API).** Rule 4.3/F5
   (:110, :116-118, :419-421) call `get_overlapping_areas()` synchronously after
   `monitoring = true` — overlap lists update only during the physics step. AC-SH-04 (:736)
   tests a mechanism that catches nothing. Fix: deferred one-physics-frame poll or verified
   engine re-entry emission (check pinned 4.6 docs per VERSION.md).
5. **Stale Weapons/RSM references + live range violation.** Weapons exists but ":261, :538,
   :574, :804" claim "not yet authored" (RSM too, :576). Authored bomb K_max=2400
   (weapons.md:126) exceeds Combat F3's declared range K_max ∈ [600, 2000] (:358); F2/F3 worked
   examples use superseded placeholders (R=200, D_max=50). Update ranges, examples, prose.

### Recommended (condensed)
1. `dispatch_hit` arity: 3 args at :97 vs 4 args at :166/:437.
2. Tween pause-mode misattribution (:190, :476): pause mode governs tree pause, not time_scale;
   Godot 4 default is TWEEN_PAUSE_BOUND not STOP.
3. Wobble spike drift vs shader GDD: missing cubic ease-out, claimed min(peak,4.0) clamp absent
   from Rule 8 code, bypasses shader's `set_intensity()` helper.
4. "Compound" (:198) vs "latest write wins" (E11 :502) — align; AC-RD-05 depends on tween
   processing order (fragile — implementation note).
5. Fold in prototype findings (REPORT.md asks): chase-absorption (21-26 px vs ~35) in Tuning
   Workflow; `linear_velocity` stale-frame → ≥3-frame settle guard in AC-CS-05/AC-HD-03 tests.
6. OQ-COM-09 resolvable now (weapons.md:563 banana base_damage=3 — option a). Mark resolved.
7. Harmonize impulse notation to `stickman.apply_external_impulse(impulse)` (CD-canonical) in
   tables/ACs (no 2-arg or `.movement.` forms remain — good).
8. H&D V/A volume modulation (final_damage/MAX_HP, health-damage.md:353) — state the owner.
ALSO (from RSM review, cross-filed): OQ-COM-01 (:813) still carries the rejected
"first-processed wins" fallback — RSM Rule 9 resolved simultaneous deaths as DRAW; update.

### Nice-to-have (condensed)
`intersect_shape(query, 8)` not keyword-arg; no-LOS pillar attribution inconsistent (1 vs 2);
add Bot AI to bidirectional list; "same _physics_process frame" atomicity claim vs deferred
queue; Overview "exactly five things" vs sixth V/A call (VFX.spawn_explosion).

### AC quality notes
Strong overall (spy-mock strategy, evidence paths, gates). AC-HD-03/AC-FF-01 untestable as
written (Blocking 1). H1/H2 are sim-shaped (Area2D signals, monitoring toggles) despite
Logic/unit labels — adopt Movement's [pure logic]/[sim] tagging. AC-PF-03 not measurable
(no GDScript allocation profiler) — rephrase as static check. Registry cross-check: all
constants match; wobble peaks within shader safe range.
