# Review Log — Weapons

Revision history for `design/gdd/weapons.md`. Newest entry first.

---

## Review — 2026-07-05 (lean re-check) — Verdict: APPROVED
Scope signal: M
Depth: Lean closure verification (fresh reviewer subagent, read-only)
Blocking items: 0 | Recommended: 0 | Cosmetic residuals: 2 (fixed same pass)
Prior verdict resolved: Yes — all 6 blocking items verified closed with line evidence; every
W-F3 travel-table row recomputed and confirmed (J/20 live, 0.87×J/6 corpse); P(≥1 bomb) 48%
verified; sweep clean (no Godot-3 apply_impulse, no stale J/6-as-live, no hand-release fuse,
no V_MAX, all apply_external_impulse 1-arg). Cosmetic fixes applied same pass: OQ-WPN-04
`.hash()` token → global `hash()`; E2 wall-contact wording aligned to the two-node BananaFloor
lifecycle. Recommended spot-checks (fuse landing-only, Rule 9 artifact, aim-window figures,
Mocio anchor, dep flags) all confirmed closed.

---

## Revision — 2026-07-05 — All findings resolved (pending re-check)

Resolves the 2026-07-05 review (6 blocking + 10 recommended + nice-to-haves). Applied by a
revision subagent + central completion (agent interrupted by session limit before reporting).

1. **W-F3 travel table re-derived on measured envelopes** (live ≈ J/20, corpse ≈ 0.87×J/6) with
   the explicit legibility decision: common weapons' live shoves are below the 60px floor BY
   DESIGN — drama rides corpse launches (4×), headshots, spin; final judgment at full-round
   playtest (G7/G8). W-F1 ceiling check updated. Registry notes fixed centrally.
2. **Mocio spin → `apply_torque_impulse(sign × MOCIO_SPIN_TORQUE)`**, MOCIO_SPIN_TORQUE = 6000
   (prototype-validated, combat-vertical-slice); linear knockback stays in the H&D channel;
   Godot-3 arg-order defect gone. Committed aim stated normatively in Rule 4.
3. **Bomb landing defined**: linear flight at 480 px/s to cursor target clamped to new
   `bomb_max_throw_distance = 480 px`; arc purely visual (gravity_scale=0); lands at target or
   wall → fuse starts; max flight 1.0s by construction. W-F5 rewritten.
4. **Banana peel arming delay** `peel_arm_delay = 0.3s` (new E22: hit-victim-overlaps-fresh-peel);
   BananaFloor lifecycle canonical (projectile freed, independent BananaFloor spawned).
5. W-F7 worked example corrected (roll 0.78 → BANANA; [MOCIO, BANANA, SLINGSHOT, BOMB]).
6. AC-WB-03 → d = 159 px (inside R=160).
7. Fuse = landing-only everywhere; hot-potato drop = instantaneous landing; AOE dead-only model
   (AC-WB-07: live thrower via apply_damage only); P(≥1 bomb) ≈ 48%; aim-window figures aligned;
   Mocio anchor pinned (hand-anchored 90 px ≈ 150 px center-to-center); missing-dep flags added;
   recommended and nice-to-have items applied.

New registry entries (central): `weapon_bomb_max_throw_distance`, `weapon_banana_peel_arm_delay`,
`weapon_mocio_spin_torque`; travel notes fixed on mocio/slingshot knockback entries.

---

## Review — 2026-07-05 — Verdict: NEEDS REVISION
Scope signal: M
Depth: Lean (single-session reviewer subagent, no specialist panel)
Blocking items: 6 | Recommended: 10 | Nice-to-have: 5
Prior verdict resolved: First review
Completeness: 8/8 sections

Summary: A strong first draft — complete, registry-consistent to the digit (all 27 weapon_
entries verified), empirically grounded (committed swing, ttk 2.1s, chase-absorption correctly
absorbed from the 2026-07-05 prototype). It fails on six blockers: the Formulas section still
carries the pre-fix J/6 knockback-travel model (hiding that Mocio/Slingshot/bomb-edge live
shoves fall below the 60px legibility floor), a stale Godot-3 impulse API that also bypasses
the locked knockback pipeline, an undefined bomb landing on open floor (the fuse counter-play
window hangs on it), a hit-victim-triggers-own-peel hole in the banana dual mode, and two
wrong numbers in a worked example and a BLOCKING AC. Fixable in-document plus small flagged
updates to Combat Rule 9 and Movement E12/OQ-7.

### Blocking
1. **W-F3 travel table + W-F1 ceiling check use the stale J/6 envelope** (:228, :277-286 vs
   :645), contradicting the measured physics in the same doc. J/6 is the CORPSE envelope
   (0.87× measured); live is ≈ J/20. Corrected live shoves: Mocio ~35 px (21-26 vs chasers),
   Slingshot ~45 px, Bomb edge ~30 px — all below the 60 px legibility floor (movement.md
   AC-M-VQ04/VQ02); only Banana direct (80), slip (60), Bomb near-center (120) clear it.
   Re-derive the table + make the legibility decision explicit (accept sub-60 live shoves
   because drama rides the corpse launch, per PROCEED prototype — or retune K values).
   Registry notes for weapon_mocio/slingshot_base_knockback carry the same stale figures.
2. **Rule 4 off-center spin: wrong/stale Godot API + pipeline bypass** (:90). (a)
   `apply_central_impulse` has no offset param; (b) `apply_impulse(offset, impulse)` is
   Godot-3 arg order (4.6 = `apply_impulse(impulse, position)`); (c) direct impulse on a LIVE
   target violates Movement E12 (damaging knockback ALWAYS via apply_damage →
   consume_knockback). Spec the spin inside that contract (prototype used a torque impulse —
   REPORT notes the production translation is open).
3. **Bomb landing undefined for open-floor throws** (:121-123, W-F5 :339). "Parabolic under
   simulated gravity" has no fake-height spec (top-down 2D: real gravity pulls screen-south);
   landing = "velocity below threshold OR wall contact" with no threshold and no damp for the
   bomb body → open-floor throws have NO defined landing time, and the fuse (counter-play
   window) starts at landing. Banana has max_distance + timeout; Bomb needs an equivalent.
4. **Banana dual-mode: direct-hit victim overlaps the fresh peel** (Rule 7 :140-141; not in
   E1-E21). Peel spawns at contact position with the victim inside the 30 px radius (knockback
   moves them ~27 px/frame) → Godot fires overlap next physics frame → nearly every direct hit
   self-consumes the single-trigger peel on the same target. Needs arming delay or victim
   exclusion for N frames.
5. **W-F7 worked example arithmetically wrong** (:399-404): roll 0.78 → BANANA (0.675 ≤ 0.78 <
   0.85), not BOMB. Correct array: [MOCIO, BANANA, SLINGSHOT, BOMB]. Wrong worked examples
   become wrong test vectors.
6. **AC-WB-03 uses d = "R−1 = 199 px" with R = 160** (:819) — outside the radius, target not
   even enumerated; BLOCKING AC unexecutable. Should be 159 px (leftover from Combat F2's
   R=200 example; damage/HP assertions are correct for 159).

### Recommended (condensed)
1. Fuse-start wording conflict: Rule 2 (:70) + Rule 6 pickup (:120) "begins when it leaves the
   hand" vs locked "begins when the bomb LANDS" (:123, W-F5). `fuse_started_at` defined, never
   used. Tighten to landing-only; hot-potato drop = instantaneous landing (AC-WL-05 assumes it).
2. Drafting artifact in Rule 9 (:174): "…wait, per hot-potato rule 6…" — rewrite cleanly.
3. Rule 4 never states committed-aim in normative text (only the validation blockquote).
   State: swing direction locked at trigger for the 0.28s window.
4. Combat Rule 9 stat-disruptor row stale (combat-hit-detection.md:207 brief-activation model
   vs thrown-projectile + floor-peel) — add to Bidirectional Consistency Note.
5. Weapons unilaterally resolves Movement OQ-7 (live no-damage impulse in MVP via banana slip)
   — legal per E12 rationale, but movement.md E12/OQ-7 must be updated; list it.
6. Rule 8 probability error (:163): P(≥1 bomb) = 1−0.85⁴ ≈ 48%, not "≈60%" (0.6 is expected
   count; registry note is right).
7. ":114 'the 0.5s aim window'" — no such value; Rule 5 defines 0.0-1.5s (0.15-0.4 recommended).
8. Mocio arc origin unspecified (center vs hand anchor; prototype measured ~150 px effective
   center-to-center vs 90 px nominal). Pin the anchor.
9. AC-WN-02 vs Shared Resources (:828 vs :537): banana node transitions vs independent
   BananaFloor spawn. Pick one lifecycle.
10. Unflagged missing deps: Stickman Spawning (hard peer, no GDD, no flag); upstream Bot AI row
    (:517) missing the "not yet authored" marker.

### Nice-to-have (condensed)
Overview "3-4s" vs locked 3.5s peel; AC-WP-01 worst case understated (2 slingshots alone = 6
pellets); AC-WL-09 vacuous conditional; Godot naming (restitution → PhysicsMaterial.bounce;
Vector2 has no .hash() → global hash()); echo REPORT stale-velocity lesson (≥3-frame guard) in
W3 test guidance.

### AC quality notes
Strong: spies for cross-system calls, explicit tolerances, correct BLOCKING/ADVISORY split,
honest QA notes. Defects: AC-WB-03 (Blocking 6), AC-WN-02 self-contradiction, AC-WL-09 vacuous.
AC-WN-04 "random direction" should reference W-F6's deterministic seed. Arithmetic in
AC-WM-03/04, AC-WN-07, AC-WI-04/05/06 verified correct vs H&D rounding.
