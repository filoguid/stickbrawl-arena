# Active Session State

*Last updated: 2026-05-10*

## Current Task
Pre-production GDD authoring — **11/19 MVP designed. ALL 4 critical prototype-driven GDDs complete (Movement + Combat + Weapons + RSM).**

## Status
- Arena / Map Loader GDD complete. Row #8 → "Designed (pending review)".
- Movement GDD complete. Row #9 → "Designed (pending review)".
- Combat / Hit Detection GDD complete. Row #10 → "Designed (pending review)".
- Weapons GDD complete. Row #13 → "Designed (pending review)".
- **Round State Machine GDD complete 2026-05-10** at `design/gdd/round-state-machine.md`. ~3000 righe, 8 sezioni + UI + 12 OQs. Specialists consulted in parallel: creative-director (Player Fantasy "Round 1 is a question. Round 2 is an answer. Round 3 is a reckoning."), game-designer (6-state FSM with full state permission matrix + transition table), systems-designer (7 formulas + 25 edge cases + F6 round-3 tempo factor as new addition), qa-lead (40+ AC across 8 groups). Design decisions locked autonomously: 6-state FSM (Danger Zone as flag-in-FIGHTING), 60/90/120s phase boundaries + 180s timeout, F6 round-3 tempo factor 0.75 (25% acceleration), simultaneous-deaths = DRAW (resolves Combat OQ-COM-01), timeout = highest-HP wins (skip KILL_SHOT), browser focus auto-pause (resolves Movement OQ-08), pause BLOCKED in KILL_SHOT only, MATCH_DRAW (1-1-1) → no total_wins increment. Registry: 12 new constants + 4 new formulas. Systems-index row #12 → "Designed (pending review)".
- Audio OQ-4 RESOLVED (Weapons GDD owns the rising-pitch on bomb fuse final stage). 2 NEW Audio catalog entries pending (`weap_banana_hit`, `weap_banana_slip` from Weapons).
- Consistency-check 2026-05-10: PASS last run after Arena. 4 GDDs added since (Movement + Combat + Weapons + RSM). FRESH check is required before next review batch — RSM introduced 12 new constants that may overlap with existing ones.
- Strategic decision: **prototype-driven path** = COMPLETE on the design side. Ready for prototype phase.

## Files Modified This Session
- `CLAUDE.md` — Technology Stack populated (Godot 4.6, GDScript)
- `.claude/docs/technical-preferences.md` — engine, input, naming, perf budgets, gdUnit4, Godot routing
- `production/review-mode.txt` — `lean` (created in /start)
- `design/gdd/game-concept.md` — full game concept document (Stickbrawl Arena)
- `design/art/art-bible.md` — Visual Core sections 1-4 (Identity, Mood, Shape, Color)
- `design/gdd/systems-index.md` — 24 systems decomposition with priority, dependencies, design order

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

**Critical-path GDDs complete. Prototype phase can now begin.**

1. **FRESH SESSION**: `/consistency-check` — registry growth ~80 constants across 4 GDDs (Movement + Combat + Weapons + RSM). Mandatory before next review batch to intercept conflicts.
2. **FRESH SESSION** ×5: `/design-review` for the 5 pending GDDs — `arena-map-loader.md`, `movement.md`, `combat-hit-detection.md`, `weapons.md`, `round-state-machine.md`. Can run in parallel sessions; reviews are independent.
3. **FRESH SESSION**: **`/prototype movement-arena`** — first playable thing: stickman wobbling in wobbly arena. Validates Movement OQ-1 (tuning), OQ-3 (Web 4-stickman perf), Arena OQ-1 (TileMapLayer shared-phase).
4. **FRESH SESSION** (after movement-arena prototype validates): **`/prototype combat-vertical-slice`** — stickman + arena + Mocio (simplest weapon) + 1 bot. First combat-loop. Validates Combat tuning + Weapons numerics (5-hits-to-kill, headshot feel, knockback magnitude).
5. **FRESH SESSION** (after combat-vertical-slice): **`/prototype full-round`** — 4 stickmen + 4 weapons + Danger Zone + RSM full lifecycle. Validates RSM tempo, Weapons rarity distribution, full pillar test.
6. **Future GDD authoring** (lower priority — needed for Vertical Slice but not for first playable):
   - `/design-system stickman-spawning` (system #11)
   - `/design-system weapon-spawning` (system #14)
   - `/design-system danger-zone` (system #15)
   - `/design-system bot-ai` (system #16)
   - `/design-system hud` (system #17)
   - `/design-system pre-post-round-screens` (system #18)
   - `/design-system stat-tracking` (system #19)
   - `/design-system vfx-particles` (system #6)

## Resume hint for next session
Read this file. **9/19 MVP GDDs designed**. The prototype-driven path is committed. Pick up at step 1 (any of the 3 reviews — independent, can run in parallel) or step 2 (Weapons authoring — unblocked by all dependencies).

## Open Questions (inherited)
- From arena GDD: OQ-1 (per-`TileMapLayer` shared phase grey-box), OQ-2 (broken-arena fixtures vs test-only load path), OQ-5 (Jolt vs legacy Area2D signal timing)
- From shader GDD: OQ-2 (TileMapLayer shared-phase visual review)
- From Movement GDD: OQ-1 to OQ-8 — most blocking is OQ-2 (no-stun model validation) + OQ-3 (Web 4-stickman perf)
- From Combat GDD: OQ-COM-01 to OQ-COM-10 — most blocking are OQ-COM-02 (hitbox sizing playtest), OQ-COM-09 (banana zero-damage path), OQ-COM-10 (Movement Rule 9 layer table extension cross-ref)

<!-- STATUS -->
Epic: Pre-production
Feature: GDD Authoring → Prototype phase
Task: RSM GDD complete — 11/19 MVP. ALL 4 critical prototype-driven GDDs done. Ready for prototype.
<!-- /STATUS -->
