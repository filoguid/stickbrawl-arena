# Game Concept: Stickbrawl Arena

*Created: 2026-05-09*
*Status: Draft*

---

## Elevator Pitch

> It's a 2D top-down arcade brawler where 4 ragdoll stickmen scramble for chaotic weapons in a shrinking hand-drawn arena to be the last one standing. Like *Stick Fight: The Game* meets *Fortnite*'s loot-and-victory drama, distilled into 2-minute crayon-drawn rounds.

---

## Core Identity

| Aspect | Detail |
| ---- | ---- |
| **Genre** | Arcade physics brawler / mini battle royale |
| **Platform** | Web (itch.io / browser) — PC desktop secondary |
| **Target Audience** | See Player Profile section below |
| **Player Count** | Single-player vs AI (3 bots). Online multiplayer is a post-launch goal, NOT in scope for MVP/V1. |
| **Session Length** | 10-30 minutes (5-10 matches of 2-3 min each) |
| **Monetization** | None (free on itch.io). Portfolio / first-game launch. |
| **Estimated Scope** | Small (4-8 weeks, solo dev) for MVP→V1; Medium (10-14 weeks, solo dev) for full vision |
| **Comparable Titles** | *Stick Fight: The Game*, *Gang Beasts*, *Duck Game* |

---

## Core Fantasy

You are a tiny scribbled stickman, drawn as if by an excited 8-year-old, dropped into a chaotic crayon arena alongside three rivals. The world is unstable, the weapons are absurd, and every match is a crescendo of physics-driven slapstick that ends with one stickman pulling off a victory pose while the others lie crumpled. The fantasy isn't being a soldier or a hero — it's the **glorious unlikely triumph of the underdog**: "I can't believe I just won that with a mop."

The emotional promise is **the Fortnite victory royale moment** — that mix of mounting tension, near-death close calls, and final triumph — but stripped of all the complexity, in 2 minutes, in something that looks like it was drawn at recess.

---

## Unique Hook

It's like *Stick Fight: The Game*, **AND ALSO** every match plays out like a hand-drawn battle royale: you parachute (figuratively) into a shrinking arena, scramble for weapons of varying rarity scattered on the map, and the chaos builds until one stickman remains.

The hook is the marriage of **physics chaos** (which Stick Fight nails) with **battle royale loot drama** (the "what weapon will I find?" thrill of Fortnite) — at a single-player jam-friendly scale, with a visual identity (Crayon Royale) nobody else owns.

---

## Player Experience Analysis (MDA Framework)

### Target Aesthetics (What the player FEELS)

| Aesthetic | Priority | How We Deliver It |
| ---- | ---- | ---- |
| **Sensation** (sensory pleasure) | **1** (primary) | Physics ragdoll satisfying-ness, screen shake on hits, exaggerated wobble Crayon shader, comedic SFX |
| **Challenge** (mastery) | **2** | Each weapon has skill ceiling; bot AI scales; win streaks reward improvement |
| **Submission** (relaxation/flow) | **3** | Short rounds, low cognitive load between matches, quick-restart |
| **Expression** | **4** | Cosmetic stickman skins, custom stickman name |
| **Discovery** | **5** | Unlocking new weapons + skins via play; finding emergent weapon-map synergies |
| **Fantasy** | N/A | No role-play; this is arcade abstraction, not character immersion |
| **Narrative** | N/A | No story arc; pure mechanical loop |
| **Fellowship** | N/A | Single-player at launch (post-launch online is separate scope) |

### Key Dynamics (Emergent player behaviors)

- Players will **rush** for visible high-rarity weapons even when risky — "loot greed" emerges naturally from rarity tiers.
- Players will **map-bait** — luring bots into hazardous terrain (pits, walls) once they learn the maps.
- Players will **weapon-swap mid-fight** when a better drop appears nearby — opportunism becomes muscle memory.
- Players will **chase the win streak** psychology — once at 3 wins, they fear the loss more than they want the 4th win.

### Core Mechanics (Systems we build)

1. **Top-down ragdoll movement** — `RigidBody2D`-driven stickmen that move with momentum, can be knocked back, can fall into pits.
2. **Weapon pickup & use** — Weapons spawn on the map at fixed and randomized points. Each weapon has a unique attack pattern and physics impact.
3. **Shrinking arena** — A "danger zone" closes in on a timer, pushing players together. Stickmen outside the safe zone take damage over time.
4. **Bot AI** — Behavior tree: patrol → seek nearest weapon → engage when in range → retreat at low HP. Multiple difficulty tiers.
5. **Round structure & meta progression** — Best-of-3 rounds per "match"; coins earned per match unlock cosmetics and gradually reveal the weapon pool.

---

## Player Motivation Profile

### Primary Psychological Needs Served

| Need | How This Game Satisfies It | Strength |
| ---- | ---- | ---- |
| **Autonomy** | Choose which weapon to grab, route through the map, when to engage vs retreat | Core |
| **Competence** | Master each weapon's quirks, learn map shortcuts, build a win streak | Core |
| **Relatedness** | Weak (single-player vs bots). Mitigated via stickman cosmetic identity expression and a custom name. | Minimal |

### Player Type Appeal (Bartle Taxonomy)

- [x] **Killers/Competitors** — Primary. Last-stand brawl, leaderboard of total wins, win streaks tracked.
- [x] **Achievers** — Secondary. Unlocks (skins, weapon pool reveal) provide a completionist axis.
- [ ] **Explorers** — Not served. No exploration content.
- [ ] **Socializers** — Not served at launch (no multiplayer in MVP/V1).

### Flow State Design

- **Onboarding curve**: First match auto-loaded with the easiest bot tier and a tooltip overlay introducing the 4 base weapons. By match 3, tooltips are off.
- **Difficulty scaling**: 3 bot tiers (Casual / Standard / Hardcore). Win 3 in a row at a tier → unlock the next.
- **Feedback clarity**: After each match, a results screen shows: KOs dealt, weapon used most, time alive, coins earned. Player knows objectively what they did.
- **Recovery from failure**: Restart in <3 seconds. No load screens. Failure should feel funny (you got slapped by a mop), not punishing.

---

## Core Loop

### Moment-to-Moment (30 seconds)

The player runs around a small top-down arena, sees weapons of various rarities scattered on the ground (visual rarity = halo color), decides which to grab, picks it up, and uses it on a nearby bot stickman. A hit sends the bot ragdolling across the arena with screen shake and a comedic SFX. The player either continues attacking, picks up a better weapon nearby, or retreats to heal.

The 30-second loop must be **intrinsically funny and tactile**: every grab, every hit, every ragdoll should feel like a cartoon physical comedy beat.

### Short-Term (5-15 minutes)

A "match" is **best-of-3 rounds in the same arena**. Each round is 2-3 minutes. After each round the players respawn with no weapons. Between rounds, the arena variation loads (e.g., the same map but with the danger zone arriving from the opposite side, or a different weapon spawn pattern). The "one more round" psychology lives at the round level — losing 1-0 means there's still a chance to comeback.

### Session-Level (30-120 minutes)

A typical session is **5-10 matches** — about 30-60 minutes of play. The player accomplishes: 2-5 match wins, possibly 1-2 cosmetic unlocks, and an updated personal stat record. Natural stopping point: after a win + a cosmetic unlock, or after the player feels they've climbed enough.

### Long-Term Progression

Across days and weeks, the player progresses by:
- **Cosmetic skins**: 6-8 stickman skins (caps, accessories, color schemes) unlocked via coin economy.
- **Weapon pool reveal**: 4-5 weapons available from match 1; the remaining 4-7 unlock progressively as the player wins matches (gives a sense of "the world is bigger than I thought").
- **Difficulty tiers**: Win 3 consecutive matches at a tier → unlock next tier of bot AI.
- **Stat tracking**: Total wins, KOs, favorite weapon, longest win streak — visible on the main menu.

No XP grind. No power upgrades. Cosmetics only — meta-progression must never alter combat balance (anti-pillar enforcement).

### Retention Hooks

- **Curiosity**: Locked weapons and skins visible in a "?" silhouette on the unlocks screen.
- **Investment**: Win streak count and personal stats — players don't want to lose their streak.
- **Mastery**: The next bot tier — gated, visible, taunting the player.
- **Social**: None at launch. Could come post-launch with leaderboards or 2v2.

---

## Game Pillars

### Pillar 1: Caos Leggibile (Legible Chaos)

The physics chaos must be hilarious to watch but the player must always understand **why** they died. No mystery deaths.

*Design test*: If we add a feature (new VFX, new weapon, new mechanic) and it makes the cause of death unclear, the feature does NOT ship. Visual clarity beats spectacle.

### Pillar 2: Le Armi Sono il Dramma (Weapons Are the Drama)

Every weapon is a character with a clear identity, a counter-play, and a moment of glory. Variety beats balance — we'd rather have 8 distinct weapons than 16 similar ones.

*Design test*: If two weapons functionally do "almost the same thing", one of them gets cut or radically redesigned. No filler weapons.

### Pillar 3: Round Veloci, Decisioni Grosse (Fast Rounds, Big Decisions)

A round is 2-3 minutes. Every ~10 seconds the player makes a decision that matters: grab/ignore, engage/retreat, this weapon or that one, this route or that one.

*Design test*: If a player can spend 5 consecutive seconds doing nothing meaningful (walking through empty corridor, waiting for animation), the design is broken. Cut the dead air.

### Pillar 4: Vittoria Che Si Sente (Victory You Feel)

When you win, you **know** it. Slow-mo, screen shake, audio crescendo, victory pose — never a flat "you win" textbox. The end of the match must make the player want another one.

*Design test*: If the post-match moment doesn't trigger an emotional spike (joy, pride, frustration that motivates a rematch), redesign it.

### Anti-Pillars (What This Game Is NOT)

- **NOT a building game** — No Fortnite-style construction. It would kill the physics chaos and balloon scope.
- **NOT a power-progression game** — Meta unlocks are cosmetic only. No XP, no stat upgrades, no skill trees. Combat balance must stay flat across all players.
- **NOT a multiplayer-online game at launch** — Single-player vs bots is the V1 product. Online netcode is a separate, post-launch project.
- **NOT a story-driven game** — No lore, no world-building, no narrative arc. Pure arcade abstraction.

---

## Visual Identity Anchor

> **This section is the seed of the future Art Bible. It captures the visual identity decision while it's fresh, before it can drift.**

### Selected Direction: Crayon Royale

The entire game looks like it was drawn by an excited 8-year-old with crayons and felt-tip pens on lined notebook paper. Imperfect lines, slight wobble, unselfconscious enthusiasm. The roughness is the brand.

### One-Line Visual Rule

> **"Every line wobbles. Nothing is perfectly straight. Imperfection is the brand."**

### Supporting Visual Principles

1. **Crayon Wobble Shader** — A subtle vertex/UV displacement applied to all game elements creates a gentle wobble, as if the entire scene is hand-drawn and slightly animating between frames.
   *Design test*: If any element looks "computer-perfect" (perfect circle, clean line), apply or strengthen the wobble.

2. **Felt-Tip Color Philosophy** — Pastel-saturated palette as if from a felt-tip set: soft pink, sky blue, sunshine yellow, leaf green, deep purple. Outlines are thick and slightly imperfect, in dark navy or crayon-black.
   *Design test*: If a color feels "digital saturated" (e.g., pure HEX-FF0000 red), shift it toward a felt-tip equivalent (deeper, slightly off-pure).

3. **Notebook-Paper Substrate** — The game's "background" feel is lined notebook paper, with subtle horizontal blue lines visible behind the action. UI elements look like they're drawn over the same paper.
   *Design test*: If the background or UI feels "screen-native" (sleek, modern), pull it back toward the paper feel.

### Color Philosophy Summary

Pastel felt-tip palette over a notebook-paper substrate. Bright but never digitally-saturated. Outlines thick, imperfect, dark. Rarity tiers communicated via halo color (white = common, blue = rare, purple = epic, gold = legendary) but always rendered in felt-tip texture, not glow effects.

---

## Inspiration and References

| Reference | What We Take From It | What We Do Differently | Why It Matters |
| ---- | ---- | ---- | ---- |
| *Stick Fight: The Game* | Physics ragdoll combat, slapstick-by-design, simple silhouettes | Top-down arena (not side-view), single-player focus, BR loot drama, hand-drawn aesthetic | Validates that ragdoll physics + sticks can be a complete game |
| *Fortnite* | Loot rarity tiers, shrinking arena pressure, victory-royale catharsis | 2-minute rounds (not 25), 4 players (not 100), no building, no online at launch | Validates the BR formula and the emotional payoff |
| *Duck Game* | Couch-style chaotic weapon comedy, every weapon is a character | Top-down (not side), single-player (not couch), Crayon aesthetic | Validates "weapons as characters" pillar |
| *Gang Beasts* | Physics-driven comedy, ragdoll humor, party-game vibe | More structured rounds, weapons as the focus, single-player focus | Validates the comedy of physics chaos |

**Non-game inspirations**:
- **Children's drawings** (Crayon visual identity) — the unselfconscious, joyful imperfection.
- **Saturday morning cartoons** (Tom & Jerry physical comedy) — the slapstick beat structure of every encounter.
- **Pen-and-paper notebook doodles** (the entire art direction's substrate).

---

## Target Player Profile

| Attribute | Detail |
| ---- | ---- |
| **Age range** | 14-30 |
| **Gaming experience** | Casual to Mid-core — comfortable with physics-quirky controls, plays browser games |
| **Time availability** | 15-30 minute sessions on a laptop, often between other tasks |
| **Platform preference** | Browser (Web) primary; itch.io users; possibly Steam later |
| **Current games they play** | *Stick Fight: The Game*, *Duck Game*, *Fall Guys*, casual itch.io browser games |
| **What they're looking for** | A game that's funny, easy to start, hard to stop, with quick rewarding loops |
| **What would turn them away** | Long onboarding, complex controls, grindy progression, requirement to make a friend group play |

---

## Technical Considerations

| Consideration | Assessment |
| ---- | ---- |
| **Recommended Engine** | **Godot 4.6** — chosen by user. Strong 2D, lightweight HTML5 export, GDScript fast iteration, free/open source. Pinned in `docs/engine-reference/godot/VERSION.md`. |
| **Key Technical Challenges** | (1) Stable physics with 4 simultaneous `RigidBody2D` ragdolls; (2) Bot AI that feels human (not braindead, not aimbot); (3) Crayon Wobble shader (custom fragment shader, no precedent for this dev); (4) Web export performance and asset budget |
| **Art Style** | 2D, hand-drawn raster + custom shader. NO pixel art. No 3D. |
| **Art Pipeline Complexity** | Medium — custom 2D + custom shader. Risk: Crayon shader needs early prototype to de-risk. |
| **Audio Needs** | Minimal — 1 looping background track per map, ~15-20 SFX. Royalty-free assets at launch (freesound.org, OpenGameArt). |
| **Networking** | None at launch. Post-launch goal only. |
| **Content Volume** | V1 target: 3 maps, 8 weapons, 6 skins, 3 bot difficulties. Full vision: 5 maps, 12 weapons, 8 skins, achievements. |
| **Procedural Systems** | None. Maps are hand-crafted in TileMap. Weapon spawn locations may be partially randomized within fixed pools, but no procedural generation. |

---

## Risks and Open Questions

### Design Risks

- **Loot luck overpowering skill** — If high-rarity weapon spawns are too random/punishing, the game will feel unfair. Mitigation: spawn pools weighted to ensure each player gets *something* viable per round; high-rarity weapons require map traversal/risk.
- **Repetition fatigue after ~30 matches** — With single-player vs bots, the bot AI becomes predictable. Mitigation: 3 bot tiers with distinct behaviors; weapon pool reveals over time keep things "new"; map rotation.
- **Win/loss feedback flatness** — If matches don't feel emotionally satisfying, retention dies. Mitigation: invest heavily in the "Vittoria Che Si Sente" pillar — slow-mo, audio sting, victory pose.

### Technical Risks

- **Physics chaos performance** — 4 ragdolls + projectiles + arena shrink may stress browser performance. Mitigation: target 60fps with conservative physics (RigidBody2D, no soft body, capped projectile count); profile on average laptop browsers in week 2.
- **Crayon Wobble shader unproven** — Dev has no precedent. Mitigation: prototype the shader in week 1 as a feasibility spike before committing visual direction in production.
- **Bot AI tuning** — "Feels human, not robotic" is hard. Mitigation: simple behavior tree + intentional reaction-time delays + occasional "bad" decisions to humanize.

### Market Risks

- **Niche overlap** — *Stick Fight* and *Gang Beasts* both exist and have audiences, but they're couch/multiplayer. Single-player physics brawler is less common. Risk: market may not exist for SP-only physics brawler. Mitigation: launch is free on itch.io for portfolio/learning; commercial expectations should be modest.
- **Visual style polarizes** — Crayon Royale is distinctive but may also turn off players who want "polished". Counter: distinctive style is also a marketing asset for clip-shareability.

### Scope Risks

- **First-game scope optimism** — User stated "weeks" timeline initially; realistic MVP is 4 weeks, V1 is 6-8 weeks. Mitigation: scope tiers below; commit to the MVP first as a standalone deliverable before building V1.
- **Meta-progression scope** — Cosmetic unlocks add ~1-2 weeks; if MVP is at risk, cosmetic system is the first cut.

### Open Questions

- **How many weapons are needed for "weapons are the drama" to feel real?** Hypothesis: 4 in MVP is the floor; 8 in V1 is the comfortable target. Validate via week-3 playtest.
- **Does the Crayon Wobble shader work in HTML5 export?** Validate week 1 with a feasibility spike.
- **What's the right danger-zone timing curve?** Probably 60s safe → 30s warning → 30s arena fully closed. Validate with playtests in week 4.

---

## MVP Definition

**Core hypothesis**: Players find the chaos-physics + loot-rarity loop intrinsically fun in 2-3 minute rounds, even against bots and even with limited content.

**Required for MVP**:
1. **1 hand-crafted map** with the Crayon visual style applied (validates Crayon Wobble + 2D pipeline).
2. **4 distinct weapons** representing the spectrum: melee (mocio), ranged (slingshot/elastic gun), AOE (bomb), and stat-disruptor (something funny like a shoe-throwing weapon). Validates "weapons are the drama" pillar.
3. **4 stickmen in the arena** — player + 3 AI bots at single difficulty, with basic behavior tree.
4. **Best-of-3 round structure** with a shrinking danger zone.
5. **Win/lose screen with the "Vittoria Che Si Sente" treatment** — slow-mo + screen shake + victory pose.
6. **Local stat tracking** — total wins persisted between sessions (LocalStorage in browser).

**Explicitly NOT in MVP** (defer to V1):
- Cosmetic skins / unlocks system
- Multiple bot difficulty tiers (MVP has 1)
- Multiple maps (MVP has 1)
- Audio polish beyond basic SFX
- Main menu (MVP can launch direct to gameplay)

### Scope Tiers (if budget/time shrinks)

| Tier | Content | Features | Timeline |
| ---- | ---- | ---- | ---- |
| **MVP** | 1 map, 4 weapons, 1 bot tier, 4-stickman matches | Core loop, best-of-3, basic win screen, local stat tracking, Crayon shader | **4 weeks** |
| **Vertical Slice** | 1 map, 6 weapons, 2 bot tiers | + 2 skins, + audio polish, + main menu | **6 weeks** |
| **V1 Shippable** | 3 maps, 8 weapons, 3 bot tiers, 6 skins | + cosmetic unlock economy, + tutorial overlay, + map rotation | **8 weeks** |
| **Full Vision** | 5 maps, 12 weapons, 3 bot tiers, 8 skins | + achievements, + leaderboard (online), + possible 2v2 couch coop | **12-14 weeks** |

---

## Next Steps

- [ ] Run `/setup-engine` to configure Godot 4.6 in `.claude/docs/technical-preferences.md` and pin engine reference docs.
- [ ] Run `/art-bible` to expand the Visual Identity Anchor into a full Art Bible (Crayon Wobble shader spec, color palette, animation principles, asset naming).
- [ ] Run `/design-review design/gdd/game-concept.md` to validate concept completeness.
- [ ] Run `/map-systems` to decompose the concept into individual systems (movement, combat, weapons, AI, arena/zone, UI, meta-progression).
- [ ] Author per-system GDDs with `/design-system [system-name]` in dependency order.
- [ ] Run `/review-all-gdds` once all MVP system GDDs are written.
- [ ] Run `/gate-check` to validate readiness for the architecture phase.
- [ ] Plan technical architecture with `/create-architecture`.
- [ ] Record key architectural decisions with `/architecture-decision (×N)` following the Required ADR list.
- [ ] Prototype the riskiest mechanic first: **Crayon Wobble shader + ragdoll physics tuning** (`/prototype crayon-physics`).
- [ ] Validate the prototype with `/playtest-report`.
- [ ] If validated, plan the first sprint with `/sprint-plan new`.
