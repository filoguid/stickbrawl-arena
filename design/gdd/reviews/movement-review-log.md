# Review Log — Movement (Ragdoll Physics)

Revision history for `design/gdd/movement.md`. Newest entry first.

---

## Review — 2026-07-05 (lean re-check) — Verdict: APPROVED
Scope signal: L
Depth: Lean (closure verification of the same-day full-depth re-review; no specialists —
independent scrutiny already provided by the 6-specialist + CD pass below)
Specialists: none (lean re-check per handoff mandate)
Blocking items: 0 | Recommended: 1 (add `movement_max_contacts_reported` entry to entities.yaml
at next /consistency-check — GDD lists it as registry candidate, entry not yet created)
Prior verdict resolved: **Yes — all 16 FIX-NOW items closed** (commit 62ef7b6). Verified item by
item: (1) apply_external_impulse canonical 1-arg body method across movement/combat/weapons
(incl. an extra 2-arg form in weapons E15 found during verification); (2) contact_monitor=true +
max_contacts_reported=4 Locked; (3) single 4×-measured live/corpse multiplier everywhere;
(4) mass=1.0 Locked with anti-pillar rationale; (5) weapons.md V_MAX→MOVE_SPEED + no-clamp
bomb-escape rewrite (same-class stale cap prose also fixed in combat GDD 595/622/625 + registry
bomb/banana notes); (6) OQ-9 → "mechanism resolved, Pillar-2 spectacle OPEN gate"; (7) E16
chase-absorption; (8) Rule 2b canonical order; (9) solver-lag note + evidence-not-guarantee
rewording; (10) P02 advisory perf-runner p50/p95, P03 static-check-blocking, F12 isolation
clause; (11) H1/H3 harness tags [pure logic]/[sim]; (12) F05 bound derived + VQ01 stratification,
VQ02 = 60px legibility floor; (13) F3 neutral-input example + general form + order note;
(14) F1 frame-2 fix; (15) damp_mode COMBINE → effective 6.1 documented; (16) Rule 10 vestigial
prose removed, OQ-6 Resolved.
Summary: Movement GDD is implementation-ready. 8 GATEs (G1–G8) and 6 DEFERs registered in
production/session-state/active.md, to be attached to sprint/milestone plans when they exist.
systems-index #9 → Approved.

---

## Review — 2026-07-05 (re-review) — Verdict: NEEDS REVISION
Scope signal: L
Depth: Full (6 adversarial specialists in parallel + creative-director synthesis)
Specialists: game-designer, systems-designer, gameplay-programmer, godot-specialist, qa-lead, performance-analyst; senior: creative-director
Blocking items: 16 FIX-NOW | Gates: 8 | Deferred: 6 | Recommended: —
Prior verdict resolved: Yes — the 2026-05-17 blockers (F1, F4, gravity_scale) are confirmed genuinely fixed; core physics architecture (velocity-lerp / no-clamp / gravity) endorsed UNANIMOUSLY by all 6 specialists + CD.

Summary [creative-director]: No design rework needed — the failure surface is the *surroundings*.
Top issues: (1) `apply_external_impulse` contract broken 3 ways across movement/combat/weapons
(one-arg method vs `stickman.movement.…` child-node path vs two-arg form — guaranteed runtime
break on the corpse-launch path Pillar 4 rides on); (2) `contact_monitor`/`max_contacts_reported`
never specified → F5 body-thud silently cannot fire, zero empirical validation; (3) three
mutually inconsistent live/corpse multipliers (2.7×/3.3×/4×) across movement.md+ADR-0001 →
reconcile to measured 4×; (4) mass omitted from F2/F3 → CD ruling: Lock mass=1.0 (also serves
the "flat combat balance" anti-pillar); (5) weapons.md V_MAX references stale post-cap-removal
(L91/129/139/645/646 — flagged for Weapons review); (6) OQ-9 reframed: "MECHANISM RESOLVED —
Pillar-2 spectacle is an OPEN validation gate"; (7) chase-absorption needs a formal edge case
(intended physics, balance ruling deferred to Combat/Bot-AI tuning); (8) AC repairs: P02
wall-clock→advisory/perf-runner, P03 concrete recipe, F12 isolation clause, Logic-vs-Integration
re-bucketing, F05/VQ01 reconciliation, VQ02 derived from legibility (≥60px), solver-lag honesty
note on E1/E2/F08/F09.
Adjudications: performance-analyst's MAJOR downgraded (measurement gaps ≠ design defect) but
perf sweeps promoted to hard GATEs (uncapped V-Sync-off sweep + integrated-GPU smoke = blocking
preconditions to close the Movement implementation epic). Review's own scope creep contained:
6 specialist proposals DEFERRED (perf-runner harness, physics-2d reference doc, formal min-spec
protocol, AC-M-F15, Jolt citation, throttling/RSM reconciliation).
Full fix list (30 items classified FIX-NOW/GATE/DEFER): see handoff 2026-07-05 + CD synthesis.

---

## Revision — 2026-07-05 — All findings resolved (pending re-review)

Resolves the 2026-05-17 review (3 blocking + 4 recommended). ADR-0001 created
(`docs/architecture/adr-0001-stickman-locomotion-velocity-lerp.md`) — Accepted.

### Blocking items resolved
1. **F1 rewritten to velocity-lerp model** (prototype-validated K=10, range 8–15).
   Rule 2 rationale rewritten; worked examples corrected; Rule 3 ordering constraint added
   (impulse AFTER lerp); Rule 5 reconciled (lerp/damp interaction, cruise-speed note);
   Rule 7 feel window updated (~0.1–0.25s); DEAD state skips lerp entirely (Rule 2/E4).
2. **F4 hard cap REMOVED** (ADR-0001, Alternative 2 rejected): redundant as safety under the
   lerp (excess decays geometrically, no runaway) and destroyed weapon-knockback
   differentiation (Pillar 2). Rule 6 rewritten as "soft convergence, no hard clamp".
   `V_MAX` folded into `MOVE_SPEED`. AC-M-F11/F12 rewritten; AC-M-E01 updated.
   Excess-preserving steering retained as designated fallback (new OQ-9, validated in
   combat-vertical-slice).
3. **`gravity_scale = 0.0` added** to Rule 1 + Locked table + registry
   (`movement_gravity_scale`) + new AC-M-F13.

### Recommended items resolved
1. Bidirectional notes updated: Combat + RSM marked authored & verified (links confirmed).
2. F3 rewritten for the lerp model; adds designer rule of thumb — live shove ≈ J/(K+damp)
   = J/16 px, corpse ≈ J/6 (2.7× farther).
3. F2/F3 knockback range aligned to ~2400 (bomb K_max, banana headshot).
4. Rule 9: layer-5 (WEAPON_HITBOX) forward-ref to Combat Rule 10 added (resolves OQ-COM-10).

### Also in this revision
- E11: freeze→set→deferred-unfreeze teleport pattern documented (prototype lesson #3).
- OQ-1 partially resolved, OQ-3 + OQ-8 resolved; new OQ-9 (knockback envelope vs Pillar 2)
  and OQ-10 (PhysicsBody2D-child rendering issue found by prototype, undocumented in REPORT —
  visual was a sibling synced manually; blocks stickman scene-structure ADR).
- AC-M-F05 tightened (rest in 0.5s under lerp); AC-M-VQ02 recalibrated (1200 px/s → ≥70 px
  live / ≥150 px corpse, per F3 envelope).
- Registry: `movement_steering_force` + `movement_combined_velocity` expressions,
  `movement_steering_strength` (700→10), `movement_max_speed` semantics, new
  `movement_gravity_scale`.

**Validation run (same day, post-revision)**: ADR-0001 no-clamp mechanism CONFIRMED in
`movement-arena` (editor, RTX 4050): linear differentiation 39/59/119 px for J=800/1200/2400,
no runaway on chained impulses, feel baseline unchanged. Measured live shove ≈ J/20
(0.79× of continuous prediction — 60Hz discretization); F3/ADR/registry updated with the
measured factor. OQ-10 NOT reproduced (child of RigidBody2D renders on driver 596.08) →
RESOLVED, Rule 1 child-visual structure viable. Evidence: `prototypes/movement-arena/REPORT.md`
addendum.

Verdict after revision: awaiting `/design-review` re-check → systems-index #9 set to
"Revised (pending re-review)".

---

## Review — 2026-05-17 — Verdict: NEEDS REVISION
Scope signal: L
Depth: Lean (single-session, no specialist agents)
Blocking items: 3 | Recommended: 4
Prior verdict resolved: First review

Summary: The GDD is comprehensive (8/8 sections, strong ACs) but has two defects at
the physics core. F1 (steering-force) is mathematically broken — `(desired−current)×700`
via `apply_central_force` gives Δv≈3300 px/s per 60Hz frame (K·dt=11.7≫1, non-convergent);
prototype (2026-05-17) confirmed and validated a `linear_velocity.lerp(desired, min(K·dt,1))`
model with K≈10. F4 (speed cap) hard-clamps ACTIVE velocity to 400 every frame, contradicting
Rule 7 + F3 (which describe a live stickman feeling a 1200 px/s hit for 0.3–0.5s) and erasing
weapon-knockback differentiation (Pillar 2) for the 3 living stickmen. Plus `gravity_scale=0.0`
missing from Rule 1 (prototype-confirmed: body falls off-screen otherwise).

### Blocking items (must resolve before implementation)
1. **F1 broken** — rewrite to lerp velocity model (prototype-validated, K≈10). Must reconcile
   with knockback coexistence (Rule 3/F2/F3/Rule 7 chose force-model deliberately for this).
   Fix worked example (movement.md:209) and Rule 2 claim (:71). Likely needs an ADR on the
   physics model (force vs lerp) + validation in the combat-vertical-slice prototype.
2. **F4 cap vs knockback contradiction** — ACTIVE hard-clamp to 400 (movement.md:262, codified
   by AC-M-F11:574) cancels knockback on live stickmen the same frame; contradicts Rule 7 (:113)
   and F3 worked example (:255). "Soft" cap in Rule 6 title is implemented as a hard clamp.
   Design decision needed: cap only input-driven component / post-knockback grace window /
   remove cap (walls already bound the arena).
3. **`gravity_scale=0.0` missing** — add to Rule 1 (Body Model) and the Locked tuning table.

### Recommended revisions
1. Stale bidirectional notes (movement.md:418, :420) call Combat and RSM "not yet authored" —
   both now exist. Verify + update bidirectional links.
2. Rewrite F3 to match the revised F1 (currently assumes force-model integration).
3. F2 knockback range "[0, ~2000]" (:226) understated — roster reaches 2400 (bomb K_max,
   banana head). Align to ~2400.
4. Rule 9 layer table says "four layers" — add forward-ref that Combat extends with layer 5
   (WEAPON_HITBOX). Resolves Combat OQ-COM-10.

### Notes (nice-to-have)
- Open Questions to update: OQ-3 (4-stickman 60fps) RESOLVED by prototype (120fps Chrome);
  OQ-1 (tuning) partially resolved but changes defaults; OQ-8 (auto-pause on focus loss)
  resolved by RSM GDD.

### Context
- Registry verified clean against this GDD in `/consistency-check` 2026-05-17 (0 stale, the
  registry's `movement_steering_strength=700` matches the GDD but both are superseded by the
  prototype's validated value — a GDD-vs-prototype gap, not a registry-vs-GDD conflict).
- Review performed in worktree `keen-spence-18dc11` alongside prototype validation.
