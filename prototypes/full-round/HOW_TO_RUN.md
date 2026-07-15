# How to Run the Full-Round Prototype

> **PROTOTYPE — NOT FOR PRODUCTION**
>
> Questions this prototype answers:
>
> - **GATE G7 (Pillar 2)**: does the kill — corpse launch + kill-shot freeze — read as
>   spectacle ("a physical event you'd tell a friend about")?
> - **GATE G8 (Pillar 1)**: is knockback legible in a 4-stickman melee, watched as a
>   third party?
> - **Round pacing (Pillar 3)**: does a best-of-3 match with danger-zone pressure land
>   in the "rounds ~2 min, decisions every ~10s" cadence?
> - **Rarity feel**: does the W-F7 roll (~2 Mocio / 1 Rare / sometimes a Bomb) create
>   the "is there a bomb on the page this round?" moment?
> - First live run of the 2026-07-05 revisions: bomb clamped linear flight + dead-only
>   AOE, banana peel arm delay 0.3s, Mocio torque spin ±6000.

## Prerequisites

- **Godot 4.6** — editor only, no export needed
- First run on a fresh checkout: let the editor import (or run
  `godot --headless --import --path .`) so the class cache is generated

## Run

1. Godot 4.6 → Import Project → `prototypes/full-round/project.godot`
2. **F5**
3. You: pink stickman. Bots: 3 colored chasers that grab weapons and use them.
   HUD: FPS, per-stickman HP + held weapon, round timer, wins, zone phase.

## Controls

| Input | Effect |
|-------|--------|
| **WASD** | Move |
| **LMB** | Context attack: Mocio = swing (committed aim) · Slingshot = hold to aim (50% slow), release to fire · Bomb/Banana = throw toward cursor |
| **R** | Force-restart the match (new match_id → new rarity seed) |

Weapon pickup: walk into a chalk ring. Drop happens on death (hot-potato: a held bomb's
fuse starts at the drop).

## Playtest protocol (~20 min) — fills REPORT.md

Watch the console for `[HIT] [KILL] [SHOVE] [RING] [ZONE] [ROUND] [MATCH]` lines.

1. **G7 — kill spectacle** (the headline question): win rounds with different weapons.
   On each killing blow: corpse launch + tumble + kill-shot freeze (time_scale 0.05,
   1.6s). Verdict per weapon: "would you tell a friend about that kill?" Note whether
   wall-bounded corpse launches (common in this arena) still read as drama (the THUD)
   or feel cut short.
2. **G8 — third-party legibility**: stay OUT of a bot to-bot scuffle and just watch.
   When bot A hits bot B, can you tell who hit whom, and how hard, from the shove +
   spin + wobble alone? Then wade into a 3-4 stickman melee: still readable?
3. **Pacing (Pillar 3)**: play a full best-of-3. Round length feel? Does the danger
   zone force decisions by ~60-90s? Dead time anywhere (intro/post-round timers)?
4. **Weapons in anger**: Slingshot aim-penalty trade-off; bomb counter-play (can you
   escape a 1.2s fuse? does the thrower ever suicide?); banana slip comedy (does the
   0.3s arm delay read, or do slips feel random?).
5. **Rarity**: over ~6 rounds, note the ring rolls (console `[RING]` lines). Does the
   distribution feel like "usually mops, sometimes drama"?
6. **Perf**: HUD FPS during the worst moment (4 stickmen + bomb + zone). Note any dip
   below 60.

## Headless auto-test (regression)

```
godot --headless --fixed-fps 60 --path . --script res://headless_fullround_test.gd
```

Expected: `[TEST] PASS — round win credited, KILL_SHOT observed en route to POST_ROUND,
rarity roll deterministic, bomb dead-only-AOE contract verified`

## Limitations (deliberate shortcuts)

- Bots are dumb chasers (straight-line steering, no pathfinding, no dodging) — threat
  level is not the question; feel is
- Danger zone is prototype-level (no GDD yet): linear shrink, 5 HP/s DoT, red circle
- Round timeout (120s) = draw — simplification vs RSM's sudden-death rules
- Placeholder rectangles, no audio (SFX are console prints), no menus/save
- Geometric arc test for the Mocio (same as combat-vertical-slice), not Area2D
