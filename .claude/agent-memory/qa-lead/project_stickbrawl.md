---
name: Stickbrawl Arena project context
description: Game concept, design pillars, MVP weapon scope, and GDD authoring state for Stickbrawl Arena
type: project
---

Stickbrawl Arena is a 4-player local brawler (1 player + 3 bots) targeting Web (itch.io primary). Godot 4.6, GDScript, gdUnit4 testing. Four MVP weapons: Mocio (melee), Slingshot (projectile), Bomb (AOE), Banana (stat-disruptor).

**Why:** Pre-production phase; GDDs are being authored incrementally. QA-lead is involved from GDD stage (shift-left). The Weapons GDD is a stub (all sections "[To be designed]") as of 2026-05-10 — acceptance criteria are being authored before the rest of the GDD is filled in, to lock down testable contracts early.

**Key design pillars:**
- Pillar 1 (Caos Leggibile): every hit and death must be visually readable
- Pillar 2 (Le Armi Sono il Dramma): weapons are mechanically distinct characters
- Pillar 4 (Vittoria Che Si Sente): the killing blow is a physical event

**Combat GDD (combat-hit-detection.md) AC status:** Complete, detailed ACs H1-H8 already exist. Weapons ACs must complement, not duplicate, Combat ACs.

**How to apply:** When reviewing or authoring Weapons GDD sections, the Combat ACs already cover dispatch correctness, reaction chain, and hit detection. Weapons ACs must focus on weapon-level behavior (pickup, consume, per-weapon data, lifecycle) rather than re-testing the dispatch chain.
