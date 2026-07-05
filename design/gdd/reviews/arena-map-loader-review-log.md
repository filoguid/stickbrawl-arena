# Review Log — Arena / Map Loader

Revision history for `design/gdd/arena-map-loader.md`. Newest entry first.

---

## Review — 2026-07-05 — Verdict: NEEDS REVISION
Scope signal: M
Depth: Lean (single-session reviewer subagent, no specialist panel)
Blocking items: 3 | Recommended: 9 | Nice-to-have: 6
Prior verdict resolved: First review
Completeness: 8/8 sections

Summary: A genuinely well-crafted GDD — formulas correct with verified worked examples,
perfect registry alignment (all arena_ values checked), exemplary boundary-value AC discipline.
But it cannot go to programmers: it omits the entire collision/physics specification that
Movement Rule 9 (Locked) and Weapons assume Arena owns; it fails bidirectional dependency
against the existing Weapons GDD (including a missing seed-exposure API for W-F7); two ACs
assert outcomes the design doesn't guarantee.

### Blocking
1. **No collision/physics spec for any arena geometry.** movement.md:158-179 (Rule 9, Locked)
   requires wall `StaticBody2D` on WORLD(1), pit/spike `Area2D` on HAZARD_TRIGGER(3) mask
   STICKMAN(2), weapon-ring `Area2D` on WEAPON_PICKUP(4); weapons.md:63 cites chalk-ring
   Area2D "per Arena GDD". But Arena Rule 2 (:49-59) defines walls purely visually, Rule 3
   (:61-72) chalk rings as Marker2D+Polygon2D with NO Area2D, Rule 5 (:82-90) hazards with no
   layer/mask; `Arena.tscn` spec (:354) assigns zero layers. movement.md:527 points at "Arena
   Rule 9" for the coupling but Arena's Rule 9 is Asset Pipeline Constraints. Blocks walls,
   hazards, weapon pickup implementation.
2. **Weapons (existing GDD) omitted as downstream dependent + no seed API.** weapons.md:201/514
   lists Arena hard upstream; weapons.md:379 consumes `arena_rng_seed(round_n, match_id)` (F4)
   for rarity rolls; weapons.md:590 asserts the backlink exists — false. Downstream table
   (:341-349) lists only the unauthored "Weapon Spawning"; query API exposes markers only, no
   `get_round_seed()` equivalent. Violates bidirectional rule vs an existing doc.
3. **Two ACs assert unguaranteed properties.** (a) AC-H7.1 (:521) requires round-0/round-1
   weapon subsets to differ, but authoring guarantee (:216) only requires ≥1 valid subset — a
   spec-compliant implementation can deterministically fail. (b) AC-H3.14 (:491) requires all
   pairwise distances > 200 px unconditionally, but the F2 fallback (:214) can return a
   D_min-violating subset. Constrain authoring, scope the ACs, or make the fallback preserving.

### Recommended (condensed)
1. Rule 4 step 2 (:78) + Rule 3 table (:67) say RNG "seeded by round index" — contradicts F4
   (`match_id*31 + round_n + SEED_BIAS`, :253); breaks Weapons replay determinism if followed.
2. OQ-5 (:565) premised on "Godot 4.6 Jolt-default physics" — Jolt default is 3D-only; 2D is
   GodotPhysics2D. Rewrite/delete.
3. `Performance.STATIC_MEMORY_USAGE_MAX` (:510) doesn't exist → `MEMORY_STATIC_MAX`.
4. Chalk rings as unfilled `Polygon2D` with "1.5px stroke" (:415-416, :433) — Polygon2D has no
   stroke; use `Line2D` (width, closed=true) or textured outline.
5. Music-track contract conflict: Arena `@export AudioStream` read by RSM (:444) vs RSM "track
   resource path" (round-state-machine.md:76) vs audio.md:113 "String path loaded by Audio".
6. Bidirectional note (:356-368) stale: RSM marked "not yet authored" but exists and conforms.
7. Line 59 hazard-visual tier contradicts Rule 2 table (Tier 4/z5/low-opacity vs Tier 3/z20)
   and Pillar-1 hazard legibility.
8. F2 greedy fallback (:214) underspecified (pair selection → 4 markers undefined).
9. `SafeCorridorHint` ambiguous: directions or positions? (:70 vs :149); AC only checks non-zero.

### Nice-to-have (condensed)
"Five formulas" (:155) — four exist; header pillar (Caos Leggibile primary) vs Pillar Anchor
(2+3 primary); Rule 6 arithmetic sloppy; sync `load()` vs `load_threaded_request` unstated with
<100ms AC; `get_arena_bounds()` origin unpinned (Danger Zone needs it); Player-Fantasy "hidden
pit" flavor vs Rule 5 "never blind".

### AC quality notes
Strongest AC section in the project so far (boundary semantics, 3-4-5-triangle distances, no
untestable phrasing). Caveats: AC-H1.2/H1.4 are integration-shaped (scene_runner needed) despite
Logic label; AC-H5.1 (draw calls) unmeasurable headless — needs windowed run or advisory
downgrade; AC-H7.1/H3.14 see Blocking 3. Once collision is added (Blocking 1), hazard/wall ACs
will need a real physics server.

Registry: all arena_ values verified matching (D_min=200 strict, R_excl=180 incl, SEED_BIAS,
retry cap 100, 1280×720, pools 6/6/4, wobble 0.6).
