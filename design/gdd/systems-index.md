# Systems Index: Stickbrawl Arena

> **Status**: Draft
> **Created**: 2026-05-09
> **Last Updated**: 2026-07-16 (15 GDDs: 5 core Approved + wave-1 authored — Stickman/Weapon Spawning, Danger Zone, Bot AI pending review)
> **Source Concept**: design/gdd/game-concept.md
> **Visual Authority**: design/art/art-bible.md

---

## Overview

Stickbrawl Arena is a 2D top-down arcade physics brawler with battle royale loot drama, scoped for a solo first-game on Web (browser, itch.io). The mechanical scope is intentionally narrow: 4 stickmen ragdoll-fighting in a shrinking hand-drawn arena, weapons of varying rarity scattered on the floor, last one standing wins. The **24 systems below decompose this concept across 6 dependency layers** — from foundation (input, audio, persistence, the Crayon Wobble shader) through core gameplay (movement, combat, round state) to polish (cosmetic skins, coin economy).

The systems are ordered by the four pillars: every Foundation system enables *Caos Leggibile*, every Core system supports *Le Armi Sono il Dramma*, the Round State Machine enforces *Round Veloci, Decisioni Grosse*, and the Pre/Post-Round Screens carry *Vittoria Che Si Sente*. **MVP scope is 19 systems with minimum-viable implementation each** — not 19 weeks of work, but 19 system boundaries that each need a small, focused GDD.

---

## Systems Enumeration

| # | System Name | Category | Priority | Status | Design Doc | Depends On |
|---|-------------|----------|----------|--------|------------|------------|
| 1 | Crayon Wobble Shader (inferred) | Core | MVP | Designed (pending review) | design/gdd/crayon-wobble-shader.md | — |
| 2 | Input | Core | MVP | Designed (pending review) | design/gdd/input.md | — |
| 3 | Camera / View | Core | MVP | Designed (pending review) | design/gdd/camera-view.md | — |
| 4 | Audio | Audio | MVP | Designed (pending review) | design/gdd/audio.md | — |
| 5 | Save/Load (LocalStorage) (inferred) | Persistence | MVP | Designed (pending review) | design/gdd/save-load.md | — |
| 6 | VFX / Particles (inferred) | Core | MVP | Not Started | — | (no shader inheritance — particles use CPUParticles2D unshaded; concept-level dep only) |
| 7 | Health & Damage (inferred) | Gameplay | MVP | Designed (pending review) | design/gdd/health-damage.md | — |
| 8 | Arena / Map Loader | Core | MVP | **Approved** (lean re-check 2026-07-05: 3/3 closed, layer table = Movement Rule 9 exact — see review log) | design/gdd/arena-map-loader.md | Crayon Wobble Shader |
| 9 | Movement (Ragdoll Physics) | Gameplay | MVP | **Approved** (lean re-check 2026-07-05: 16/16 FIX-NOW closed — see review log; 8 GATEs registered in active.md) | design/gdd/movement.md | Input, Camera/View, Health & Damage |
| 10 | Combat / Hit Detection | Gameplay | MVP | **Approved** (lean re-check 2026-07-05: 5/5 closed after same-pass residual fixes — see review log) | design/gdd/combat-hit-detection.md | Movement, Health & Damage, VFX, Camera/View, Audio, Crayon Wobble Shader, Weapons |
| 11 | Stickman Spawning | Gameplay | MVP | Designed (pending review) | design/gdd/stickman-spawning.md | Arena, Movement, RSM, H&D, Weapons, Combat, Wobble Shader |
| 12 | Round State Machine | Core | MVP | **Approved** (lean re-check 2026-07-05: 4/4 closed after same-pass AC/table sync fixes; save-load.md mirrored — see review log) | design/gdd/round-state-machine.md | Health & Damage, Save/Load, Camera, Audio, Arena, Weapons, Bot AI, Stickman Spawning |
| 13 | Weapons | Gameplay | MVP | **Approved** (lean re-check 2026-07-05: 6/6 closed, travel table arithmetic verified — see review log) | design/gdd/weapons.md | Movement, Combat, VFX, Audio, Arena, RSM, Wobble Shader |
| 14 | Weapon Spawning | Gameplay | MVP | Designed (pending review) | design/gdd/weapon-spawning.md | Arena, Weapons |
| 15 | Danger Zone (Shrinking Arena) | Gameplay | MVP | Designed (pending review) | design/gdd/danger-zone.md | Arena, Health & Damage, Round State Machine |
| 16 | Bot AI | Gameplay | MVP | Designed (pending review) | design/gdd/bot-ai.md | Movement, Weapons, Combat, Arena, Danger Zone (soft) |
| 17 | HUD (in-match UI) (inferred) | UI | MVP | Not Started | — | Health & Damage, Round State Machine, Weapons |
| 18 | Pre/Post-Round Screens (inferred) | UI | MVP | Not Started | — | Round State Machine, Audio, VFX |
| 19 | Stat Tracking (minimal) | Meta | MVP | Not Started | — | Save/Load, Round State Machine |
| 20 | Main Menu (inferred) | UI | Vertical Slice | Not Started | — | Audio, Save/Load, Input |
| 21 | Settings / Pause Menu (inferred) | UI | Vertical Slice | Not Started | — | Input, Audio, Save/Load |
| 22 | Cosmetic Skins | Progression | Vertical Slice | Not Started | — | Stickman Spawning, Save/Load |
| 23 | Coin Economy | Economy | Vertical Slice | Not Started | — | Save/Load, Round State Machine |
| 24 | Cosmetic Unlock UI (inferred) | UI | Full Vision | Not Started | — | Coin Economy, Cosmetic Skins, Main Menu |

---

## Categories

| Category | Description | Used For |
|----------|-------------|----------|
| **Core** | Foundation systems everything depends on | Shader, Input, Camera, Arena, Round State Machine, VFX |
| **Gameplay** | The systems that make the game fun | Movement, Combat, Weapons, Bot AI, Spawning, Danger Zone, Health & Damage |
| **Progression** | How the player grows over time | Cosmetic Skins |
| **Economy** | Resource creation and consumption | Coin Economy |
| **Persistence** | Save state and continuity | Save/Load (LocalStorage) |
| **UI** | Player-facing information displays | HUD, Main Menu, Settings, Pre/Post-Round Screens, Cosmetic Unlock UI |
| **Audio** | Sound and music systems | Audio (SFX + 1 music track per map) |
| **Meta** | Systems outside the core game loop | Stat Tracking |

Categories not used: **Narrative** (no story per anti-pillar).

---

## Priority Tiers

| Tier | Definition | Target | System Count |
|------|------------|--------|--------------|
| **MVP** | Required for the core loop test "is the chaos-physics + loot loop fun?" | 4 weeks | 19 |
| **Vertical Slice** | Required for shippable V1 launch on itch.io | 6-8 weeks | +4 (23 total) |
| **Full Vision** | Polish, edge cases, nice-to-haves | 10-14 weeks | +1 (24 total) |

Note: tier assignment reflects what's *included*, not effort. MVP-tier systems may have small effort (e.g., Stat Tracking minimal is one integer in LocalStorage); V1-tier systems may have larger effort (e.g., Cosmetic Skins requires asset pipeline + override sprite logic).

---

## Dependency Map

Systems sorted by dependency layer. Within each layer, systems are independent of each other and can be designed in parallel.

### Foundation Layer (no dependencies — design first)

1. **Crayon Wobble Shader** — visual identity foundation. Used by VFX, Arena, and any wobbling element. **High-risk**: custom shader, HTML5 export performance unknown.
2. **Input** — keyboard/mouse → game actions. Pure utility.
3. **Camera / View** — top-down 2D camera, screen-shake controller, kill-shot freeze.
4. **Audio** — SFX bus + 1 music track per map. Volume control hooks.
5. **Save / Load (LocalStorage)** — minimal persistence wrapper around browser LocalStorage.

### Core Domain Layer

1. **VFX / Particles** — depends on: Crayon Wobble Shader. Impact stars, victory flash, dissolve trails.
2. **Health & Damage** — depends on: nothing structural (pure data model). HP, damage application, knockback magnitude, death event.
3. **Arena / Map Loader** — depends on: Crayon Wobble Shader. TileMap loading, defines spawn points and weapon-spawn locations.
4. **Movement (Ragdoll Physics)** — depends on: Input, Camera. The 4-stickman `RigidBody2D` physics. **High-risk**: simultaneous ragdoll performance in browser.

### Core Gameplay Layer

1. **Combat / Hit Detection** — depends on: Movement, Health & Damage, VFX. Weapon ↔ stickman collision, damage trigger, impact star spawn.
2. **Stickman Spawning** — depends on: Arena, Movement. Initial 4-stickman positioning per round.
3. **Round State Machine** — depends on: Health & Damage, Save/Load. Intro → Fighting → Danger Zone → Victory/Defeat → Next Round transitions.

### Feature Layer

1. **Weapons** — depends on: Movement, Combat, VFX, Audio. **High-risk**: 4 weapons must feel distinctly different (Pillar 2 — Le Armi Sono il Dramma).
2. **Weapon Spawning** — depends on: Arena, Weapons. Fixed + randomized spawn with rarity halos.
3. **Danger Zone** — depends on: Arena, Health & Damage, Round State Machine. Crayon-red boundary contracting in hops, DoT outside.
4. **Bot AI** — depends on: Movement, Weapons, Combat, Arena. **High-risk**: must feel "human" not braindead/aimbot.

### Presentation Layer

1. **HUD** — depends on: Health & Damage, Round State Machine, Weapons. Health bar, round timer, weapon-held icon.
2. **Pre/Post-Round Screens** — depends on: Round State Machine, Audio, VFX. The "Vittoria Che Si Sente" treatment lives here.
3. **Main Menu** *(V1)* — depends on: Audio, Save/Load, Input. Title + Play + Quit.
4. **Settings / Pause Menu** *(V1)* — depends on: Input, Audio, Save/Load. Volume, restart, quit-to-menu.

### Polish / Meta Layer

1. **Stat Tracking (minimal)** — depends on: Save/Load, Round State Machine. MVP version is total wins persisted; V1 version adds KOs, weapon usage, win streaks.
2. **Cosmetic Skins** *(V1)* — depends on: Stickman Spawning, Save/Load. Skin override on stickman sprite.
3. **Coin Economy** *(V1)* — depends on: Save/Load, Round State Machine. Coins-per-match, persisted.
4. **Cosmetic Unlock UI** *(Full Vision)* — depends on: Coin Economy, Cosmetic Skins, Main Menu. "?" silhouette gallery + unlock animation.

---

## Recommended Design Order

Combining dependency sort + priority tier. **Foundation systems first, MVP before V1.** Independent systems within the same layer can be designed in parallel sessions.

| Order | System | Priority | Layer | Agent(s) | Est. Effort | Why |
|-------|--------|----------|-------|----------|-------------|-----|
| 1 | **Crayon Wobble Shader** | MVP | Foundation | technical-artist + godot-shader-specialist | M | **Highest risk first**: visual identity collapse if shader doesn't work in HTML5; everything wobbly downstream depends on this |
| 2 | Input | MVP | Foundation | game-designer + ux-designer | S | Foundational; trivial spec but required by Movement |
| 3 | Camera / View | MVP | Foundation | game-designer | S | Top-down camera + screen shake controller — small spec, big feel impact |
| 4 | Audio | MVP | Foundation | sound-designer | S | SFX bus + volume hooks; minimal V1 polish later |
| 5 | Save / Load | MVP | Foundation | game-designer | S | LocalStorage wrapper — small spec, but bottleneck (8 systems depend on it) |
| 6 | Health & Damage | MVP | Core Domain | systems-designer | S | Pure data model; defines damage formulas (pillar 1: Caos Leggibile — death must be readable) |
| 7 | Arena / Map Loader | MVP | Core Domain | level-designer + game-designer | M | TileMap structure + spawn point conventions; influences map design downstream |
| 8 | VFX / Particles | MVP | Core Domain | technical-artist | S | Wraps shader work; impact stars + flash + dissolve are reusable primitives |
| 9 | **Movement (Ragdoll Physics)** | MVP | Core Domain | systems-designer + gameplay-programmer | M | **Tuning-heavy**; the "feel" of the game lives here. Pillar: Caos Leggibile |
| 10 | Combat / Hit Detection | MVP | Core Gameplay | systems-designer | M | Interaction matrix — weapon × hit position × damage. Pillar: Le Armi Sono il Dramma |
| 11 | Stickman Spawning | MVP | Core Gameplay | game-designer | S | Initial placement rules; small spec |
| 12 | Round State Machine | MVP | Core Gameplay | game-designer | M | The conductor — pillar: Round Veloci, Decisioni Grosse — defines round timing curve |
| 13 | **Weapons** | MVP | Feature | game-designer + systems-designer | L | **Identity-defining**: 4 weapons designed *together* to ensure they feel distinct (Pillar 2). Includes shape-grammar mapping per art bible 3.3 |
| 14 | Weapon Spawning | MVP | Feature | systems-designer + economy-designer | M | Rarity weighting + spawn distribution — "loot drama" balance |
| 15 | Danger Zone | MVP | Feature | game-designer | M | Timing curve (60s safe → 30s warn → 30s closed) — needs playtest validation |
| 16 | **Bot AI** | MVP | Feature | ai-programmer + game-designer | M | **Must feel human**: behavior tree + intentional reaction delays |
| 17 | HUD | MVP | Presentation | ux-designer | S | Health bar + timer + score + weapon icon — per art bible 3.4 stable UI grammar |
| 18 | Pre/Post-Round Screens | MVP | Presentation | ux-designer + art-director | S | The "Vittoria Che Si Sente" moment lives here — pillar 4 |
| 19 | Stat Tracking (minimal) | MVP | Polish/Meta | game-designer | S | One integer for total wins — V1 version expands |
| 20 | Main Menu | V1 | Presentation | ux-designer | S | Title + Play + Quit — per art bible 2.1 mood |
| 21 | Settings / Pause Menu | V1 | Presentation | ux-designer | S | Volume + restart + quit |
| 22 | Cosmetic Skins | V1 | Progression | game-designer + art-director | M | 6-8 skin specs + override-sprite asset pipeline |
| 23 | Coin Economy | V1 | Economy | economy-designer | S | Coins-per-match curve, unlock costs |
| 24 | Cosmetic Unlock UI | Full Vision | UI | ux-designer | S | "?" gallery + unlock animation |

**Effort key**: S = 1 design session, M = 2-3 sessions, L = 4+ sessions. A "session" = one focused conversation producing a complete GDD.

---

## Circular Dependencies

None found. ✅

The Round State Machine listens to Health & Damage death events but does not drive HP changes — clean unidirectional dependency.

---

## High-Risk Systems

| System | Risk Type | Risk Description | Mitigation |
|--------|-----------|-----------------|------------|
| **Crayon Wobble Shader** | Technical | Custom fragment shader; first-time author with shaders; HTML5 export performance unknown | Prototype week 1 (`/prototype crayon-shader`) BEFORE writing dependent system GDDs |
| **Movement (Ragdoll Physics)** | Technical + Design | 4 simultaneous `RigidBody2D` ragdolls + projectiles in browser at 60fps; tuning physics to feel "controlled-chaotic" not "totally random" | Profile early on average laptop browser; budget RigidBody count |
| **Bot AI** | Design | Bots must feel human — not braindead, not aimbot. Hard to balance | Iterate; behavior tree + intentional reaction-time noise |
| **Weapons** | Design | 4 weapons must be visibly and mechanically distinct (Pillar 2) — variety beats balance, but variety is hard | Design all 4 in a single GDD session; shape-family commit per art bible 3.3 |

---

## Progress Tracker

| Metric | Count |
|--------|-------|
| Total systems identified | 24 |
| Design docs started | 11 |
| Design docs reviewed | 0 |
| Design docs approved | 0 |
| MVP systems designed | 15/19 (5 Foundation + H&D + Arena + Movement + Combat + Weapons + RSM + Spawning x2 + Danger Zone + Bot AI) |
| Vertical Slice systems designed | 0/4 |
| Full Vision systems designed | 0/1 |

---

## Next Steps

- [ ] Approve and lock this systems enumeration (✅ user approved 2026-05-09)
- [ ] Design first MVP system: `/design-system crayon-wobble-shader` (highest risk first)
- [ ] Prototype the shader spec early: `/prototype crayon-shader`
- [ ] Continue MVP system GDDs in design order with `/map-systems next`
- [ ] Run `/design-review design/gdd/[system].md` after each GDD
- [ ] Run `/review-all-gdds` when all 19 MVP system GDDs are complete
- [ ] Run `/gate-check pre-production` before architecture phase

> **CD-SYSTEMS skipped — Lean mode** (creative-director not consulted; review at next phase gate)
