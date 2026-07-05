# Review Log — Movement (Ragdoll Physics)

Revision history for `design/gdd/movement.md`. Newest entry first.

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
