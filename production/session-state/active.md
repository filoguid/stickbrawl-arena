# Active Session State

*Last updated: 2026-05-17*

## Current Task
Prototype validation phase — **`movement-arena` prototype validated. Verdict: PROCEED.** Ready for Priority 2-5 of the 2026-05-16 handoff: FPS investigation (now low priority — see below), `/consistency-check`, 5× `/design-review`, next prototype.

## Status
- **2026-05-17**: `prototypes/movement-arena/` run + observed in Godot 4.6.2.stable editor AND Chrome HTML5 export. Both 120 fps V-Sync-capped, 0 NaN, 0 clipping, all 6 interaction tests (WASD/SPACE/R/N/walls/inter-stickman) PASS. `REPORT.md` filled with full observations + lessons learned. Recommendation: **PROCEED**.
- **Movement GDD F1 bug CONFIRMED by prototype** — `STEERING_STRENGTH=700` + `apply_central_force` overshoots; production must use `linear_velocity.lerp(desired, alpha)` pattern with `STEERING_STRENGTH=10` (validated). Movement GDD Section D Formula 1 + Tuning Knobs section need rewrite during `/design-review`.
- **Movement GDD Rule 1** missing `gravity_scale=0.0`; **reset/teleport pattern** (`freeze=true → set pos → call_deferred unfreeze`) needs documentation in Movement or Stickman Spawning GDD.
- **Web Export Templates**: in-engine mirror fetch failed ("Non ci sono mirror disponibili" on Francesco's network). Workaround: manual download `Godot_v4.6.2-stable_export_templates.tpz` from GitHub release + "Installa da file". Document in `/prototype` skill for future agents.
- **Web export path default** dumped artifacts into prototype root (not `build_html5/`). Future `/prototype` scaffolding should default the export path to a subdirectory.
- **Handoff 2026-05-16 Finding "FPS 30-60 on RTX 4050"** NOT reproduced this session. Demoted from Priority 2 blocker to background curiosity. Recommend uncapped-FPS sweep before adding Combat load.
- **Firefox not tested** — accepted risk; Chrome pass deemed representative. Schedule Firefox regression before Polish phase.
- Previous status retained for reference:
  - Arena / Map Loader, Movement, Combat / Hit Detection, Weapons GDDs: row #8/#9/#10/#13 = "Designed (pending review)".
  - **Round State Machine GDD complete 2026-05-10** at `design/gdd/round-state-machine.md`. Registry: 12 new constants + 4 new formulas. Systems-index row #12 → "Designed (pending review)".
  - Audio OQ-4 RESOLVED. 2 NEW Audio catalog entries pending (`weap_banana_hit`, `weap_banana_slip`).
  - Consistency-check 2026-05-10: PASS after Arena. 4 GDDs added since (Movement + Combat + Weapons + RSM) — FRESH check still required.
  - Strategic decision: **prototype-driven path** = first prototype VALIDATED.

## Files Modified This Session (2026-05-17)
- `prototypes/movement-arena/REPORT.md` — every `[FILL AFTER RUNNING]` section filled. Verdict PROCEED documented.
- `production/session-state/active.md` — this file, updated to post-validation state.

## Files Modified Previous Sessions (kept for context)
- `CLAUDE.md` — Technology Stack populated (Godot 4.6, GDScript)
- `.claude/docs/technical-preferences.md` — engine, input, naming, perf budgets, gdUnit4, Godot routing
- `production/review-mode.txt` — `lean` (created in /start)
- `design/gdd/game-concept.md` — full game concept document (Stickbrawl Arena)
- `design/art/art-bible.md` — Visual Core sections 1-4 (Identity, Mood, Shape, Color)
- `design/gdd/systems-index.md` — 24 systems decomposition with priority, dependencies, design order
- 5 GDDs authored 2026-05-10..16 (arena-map-loader, movement, combat-hit-detection, weapons, round-state-machine)
- `prototypes/movement-arena/` — created 2026-05-16, validated 2026-05-17

## Key Decisions Made
- **Engine**: Godot 4.6 + GDScript, Web (browser) target on itch.io
- **Visual direction**: Crayon Royale (felt-tip + notebook paper, "Draw it like you mean it, not like you practiced it")
- **Player color reservation**: Mr. Sketch Pink `#E8829A`
- **Legendary halo color**: Burnt Gold `#E89234` (distinct from Sunshine Yellow victory)
- **Review mode**: Lean (directors at phase gates only)
- **MVP scope**: 4 weeks, 19 systems with minimal implementation
- **Highest risk**: Crayon Wobble Shader (custom shader, HTML5 export untested) — must prototype first

## Strategic Direction (decided 2026-05-10)
**Prototype-driven path** — invece di scrivere tutti i 12 GDD MVP rimanenti prima di toccare codice, autoriamo i ~4-5 GDD critici (Movement, Combat, Weapons) e prototipiamo in parallelo. Obiettivo: stickman che si muove in arena Crayon entro 1-2 settimane di code, scelte tecniche validate prima di committare alla full implementation.

## Immediate Next (in order — fresh session recommended for each)

**`movement-arena` prototype validated (PROCEED). Next: consume the lessons.**

1. **FRESH SESSION** — `/consistency-check`: registry growth ~80 constants across 4 GDDs (Movement + Combat + Weapons + RSM) since last PASS on 2026-05-10. Mandatory before review batch.
2. **FRESH SESSION** — `/design-review design/gdd/movement.md` (HIGHEST PRIORITY): the prototype confirmed Movement GDD F1 is broken. Review MUST require: (a) F1 rewrite to lerp pattern, (b) Rule 1 add `gravity_scale=0.0`, (c) reset/teleport pattern doc, (d) tuning knobs revision with prototype-validated values.
3. **FRESH SESSIONS** ×4 (parallel OK — independent) — `/design-review` for `arena-map-loader.md`, `combat-hit-detection.md`, `weapons.md`, `round-state-machine.md`.
4. **FRESH SESSION** — **`/prototype combat-vertical-slice`**: stickman + arena + Mocio (simplest weapon) + 1 bot. First combat-loop. Validates Combat tuning + Weapons numerics (5-hits-to-kill, headshot feel, knockback magnitude). Reuses movement-arena baseline.
5. **FRESH SESSION** (after combat-vertical-slice) — **`/prototype full-round`**: 4 stickmen + 4 weapons + Danger Zone + RSM full lifecycle. Validates RSM tempo, Weapons rarity distribution, full pillar test.
6. **Optional follow-ups** from REPORT.md lessons:
   - Firefox regression test (30 min) — before Polish phase, not blocking
   - Uncapped-FPS perf sweep (V-Sync = Disabled) — before adding Combat load
   - `/prototype` skill improvement: default export path to `build_html5/`, document Web Export Templates manual install fallback
7. **Future GDD authoring** (lower priority — for Vertical Slice, not first playable):
   - `/design-system stickman-spawning` (system #11)
   - `/design-system weapon-spawning` (system #14)
   - `/design-system danger-zone` (system #15)
   - `/design-system bot-ai` (system #16)
   - `/design-system hud` (system #17)
   - `/design-system pre-post-round-screens` (system #18)
   - `/design-system stat-tracking` (system #19)
   - `/design-system vfx-particles` (system #6)

## Resume hint for next session
Read this file + `prototypes/movement-arena/REPORT.md` (verdict PROCEED, full lessons learned). **11/19 MVP GDDs designed; first prototype validated.** Pick up at Immediate Next #1 (`/consistency-check`) or #2 (`/design-review` Movement — highest priority due to confirmed F1 bug).

## Open Questions (inherited)
- From arena GDD: OQ-1 (per-`TileMapLayer` shared phase grey-box), OQ-2 (broken-arena fixtures vs test-only load path), OQ-5 (Jolt vs legacy Area2D signal timing)
- From shader GDD: OQ-2 (TileMapLayer shared-phase visual review)
- From Movement GDD: OQ-1 to OQ-8 — most blocking is OQ-2 (no-stun model validation) + OQ-3 (Web 4-stickman perf)
- From Combat GDD: OQ-COM-01 to OQ-COM-10 — most blocking are OQ-COM-02 (hitbox sizing playtest), OQ-COM-09 (banana zero-damage path), OQ-COM-10 (Movement Rule 9 layer table extension cross-ref)

<!-- STATUS -->
Epic: Pre-production
Feature: Prototype validation
Task: movement-arena PROCEED. Next: /consistency-check, then /design-review movement (F1 bug).
<!-- /STATUS -->
