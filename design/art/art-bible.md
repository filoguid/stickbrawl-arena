# Art Bible — Stickbrawl Arena

*Created: 2026-05-09*
*Status: Draft — Visual Core complete (sections 1-4). Sections 5-9 deferred until needed.*
*Visual Direction: Crayon Royale*

> **Art Director Sign-Off (AD-ART-BIBLE)**: Skipped — Lean review mode

---

## 1. Visual Identity Statement

**One-Line Visual Rule**: "Draw it like you mean it, not like you practiced it."

Every visual decision is validated against this rule. If a polished, clean, or symmetrical version exists alongside a wobbling, hand-drawn version, choose the wobbling one. The brand is confident imperfection, not careful approximation of imperfection.

---

### Supporting Principles

**Principle 1: Wobble Is Non-Negotiable**
Every drawn edge displaces slightly from frame to frame — lines breathe, circles bulge, rectangles lean. Nothing is ever at rest.

- **Design test**: A UI button is being designed. Two versions exist: one with a clean rounded rect outline, one with a slightly irregular hand-traced outline that shifts 1-2px per second. Choose the irregular version. Always.
- **Pillar**: *Caos Leggibile* — the world itself looks alive and unstable, so physics chaos reads as native to this universe rather than a glitch.

**Principle 2: Weapons Demand the Thickest Line**
Weapons are drawn with a bolder, darker outline than stickmen, terrain, or UI. They are the visual subject of every scene.

- **Design test**: A mop and a stickman character are on screen together. The mop's outline should be visibly heavier than the character's. If the mop does not immediately read as an object of importance, increase its stroke weight until it does.
- **Pillar**: *Le Armi Sono il Dramma* — the weapon is the story beat. It must win the eye before the player consciously looks for it.

**Principle 3: The Paper Never Disappears**
Notebook-paper substrate lines are always faintly visible, including under UI overlays, in full-screen effects, and at peak chaos. The world takes place ON paper, not in a void.

- **Design test**: A full-screen victory flash is being designed. If the lined-paper texture is not visible through the flash at any opacity level, add it back. The paper is the world's floor.
- **Pillar**: *Vittoria Che Si Sente* — the victory moment must feel like the biggest drawing on the page, not an escape from the page.

---

### Why This Identity Serves Only This Game

The crayon-notebook aesthetic is not a decorative layer — it is the mechanical metaphor. Stickbrawl Arena is about making something glorious out of things that look ridiculous, and children's drawings are the only visual language where a mop is already as important as a sword because the hand drawing it decided so. This identity would collapse on a game requiring precision, threat, or gravity: a horror game drawn in crayon would read as parody; a racing game on notebook paper would feel unserious. Here, unserious is the entire point, and the visual identity earns every laugh before the physics engine fires a single raycast.

---

## 2. Mood & Atmosphere

Each game state in Stickbrawl Arena must read instantly at a glance — before the player processes text or UI, the visual atmosphere has already told them where they are and how to feel. These mood targets are non-negotiable constraints, not suggestions.

---

### 2.1 Main Menu / Title Screen

**Primary emotion target:** Conspiratorial excitement — like you just found a note being passed in class.

**Lighting character:** Warm, low contrast. Ambient notebook-white with a soft yellow-ochre wash, as if the page is lit from the side by afternoon classroom light. No strong shadows. Light source feel: "sunlight coming through a window onto a desk."

**Atmospheric descriptors:** Inviting, sketchy, restless, alive.

**Energy level:** Measured — but with a twitch. Elements sit still, then wobble one frame too long.

**Signature visual element:** The title lettering breathes — each letter independently oscillates by 1-2px on a staggered timer, so "STICKBRAWL ARENA" never holds a straight line. The whole title looks like a kid pressing too hard with a marker, fighting to keep their writing level.

Pillar served: **Caos Leggibile** — chaos is present but contained. The player can read the menu. The restlessness signals what is coming.

---

### 2.2 Pre-Round Arena Drop-In

**Primary emotion target:** Anticipatory dread — the held breath before a starter pistol.

**Lighting character:** Cool-neutral, medium contrast. The arena paper lightens slightly at the center, darker at the page edges, as if a lamp is trained on the ring. Light source feel: "overhead classroom fluorescent, flickering once."

**Atmospheric descriptors:** Taut, sparse, deliberate, staged.

**Energy level:** Suspended.

**Signature visual element:** A single drawn circle expands outward from the arena center — rough, imperfect, hand-scrawled — landing on the arena boundary just as the round timer starts. It is the referee drawing the ring in real time.

Pillar served: **Round Veloci, Decisioni Grosse** — the compressed pre-round moment primes the player to act immediately. No wasted time, but the weight of the incoming decision lands.

---

### 2.3 Mid-Round Combat

**Primary emotion target:** Gleeful overwhelm — too much happening, all of it funny.

**Lighting character:** Warm, high contrast. Weapon contacts produce brief hot-white flashes against the warm-yellow field. Light source feel: "someone scribbling yellow highlighter directly onto the action."

**Atmospheric descriptors:** Frantic, dense, kinetic, absurd.

**Energy level:** Frenetic.

**Signature visual element:** Impact stars — not digital particle bursts, but hand-drawn five-point stars that appear on weapon hits, wobbling and rotating slightly before fading over 8 frames. Each star has visible crayon texture and uneven points. No two are identical.

Pillar served: **Le Armi Sono il Dramma** — weapons produce the visual loudest moments. The stars are only triggered by weapon contact, making armed violence instantly readable even in peak chaos.

---

### 2.4 Danger Zone Closing (last 30 seconds)

**Primary emotion target:** Mounting dread with no exit.

**Lighting character:** Cool shift, high contrast. The page edges darken toward a bruised blue-gray, contracting inward. The remaining arena center stays warm, making it look like the only safe lamp in a darkening room. Light source feel: "the classroom lights going off one bank at a time."

**Atmospheric descriptors:** Constricted, urgent, claustrophobic, inevitable.

**Energy level:** Explosive — pressure-released.

**Signature visual element:** The shrinking boundary is rendered as a thick, scrawled red crayon line — drawn unevenly, with visible wax strokes and minor overruns at corners. It moves in discrete hops, not smooth animation, as if a hand is redrawing it every few seconds.

Pillar served: **Round Veloci, Decisioni Grosse** — the visual constriction forces a decision. Players cannot ignore the closing line.

---

### 2.5 Round Won (Player Victory)

**Primary emotion target:** Triumphant silliness — you won, and you look ridiculous doing it.

**Lighting character:** Warm, very high contrast, briefly blown out. A burst of gold-yellow washes the screen for 3-4 frames on the kill shot, then settles to warm ambient. Light source feel: "someone pressed too hard on the yellow crayon and it went over the whole page."

**Atmospheric descriptors:** Euphoric, loud, momentary, cartoonish.

**Energy level:** Explosive, then immediately suspended (the freeze-frame hold).

**Signature visual element:** A hand-drawn trophy scrawl slams into frame from the top of the screen — asymmetric, slightly melted-looking, with the player's stickman name misspelled in crayon underneath it. Stays on screen for exactly 2 seconds before the next round loads.

Pillar served: **Vittoria Che Si Sente** — the win must be a physical event, not a UI notification. The trophy is tactile, imperfect, and personal.

---

### 2.6 Round Lost (Player Defeated)

**Primary emotion target:** Self-aware embarrassment — you know exactly what happened and so does everyone.

**Lighting character:** Cool, low contrast, slightly desaturated at the player's corpse. The rest of the arena remains warm, making the death feel isolated. Light source feel: "the spotlight moved on."

**Atmospheric descriptors:** Deflated, wry, quiet, brief.

**Energy level:** Contemplative — but not for long.

**Signature visual element:** The defeated stickman's outline slowly drifts apart into disconnected crayon strokes over 20 frames — limbs floating away from the body like the drawing came unglued — before fading. No explosion. Just a quiet, undignified dissolve.

Pillar served: **Caos Leggibile** — even defeat is readable and consequence-clear. The animation communicates "you are out" without punishing language or harsh UI. The silliness keeps the loop feel light enough to immediately retry.

---

## 3. Shape Language

The shape vocabulary of Stickbrawl Arena obeys one discipline: every silhouette must survive chaos. When four ragdolls and six weapons fill a quarter of the screen, shape alone carries the message.

---

### 3.1 Character Silhouette Philosophy

**Construction rules:**
- Head: imperfect circle, hand-traced, never geometrically clean. Allowed variance: ±15% radius wobble. No ovals, no polygons — the circle reads fastest at 32×32px.
- Body: single vertical stroke, no torso fill, no ribcage implied. Length = 1.8× head diameter.
- Limbs: four strokes, each half the body stroke weight. Arms and legs are undifferentiated sticks — posture and ragdoll physics create the read, not anatomy.
- Line weight: character outline = **2px** (at 1080p reference resolution). Every stroke is the same weight; characters have no thick/thin calligraphy.

**Thumbnail survival rule:** At 32×32px, only the head circle and the general limb cloud matter. If the limb cloud disappears into noise, the lines are too thin. The minimum rendering context for any character asset is 64×64px; below that, reduce to a circle-plus-stub silhouette (used for minimap only).

**Distinguishing archetypes — primary axis: HEAD FILL PATTERN**

| Archetype | Head Treatment |
|---|---|
| Player | Hollow circle, no fill, outline only |
| Bot Easy | Sparse cross-hatch fill (two diagonal strokes) |
| Bot Medium | Solid crayon fill, flat color, roughed edges |
| Bot Hard | Solid fill + a single thick eyebrow stroke above the circle |

Color, accessories, and posture are cosmetic layers stacked on top. The head fill pattern is the one axis artists must never compromise, because it reads even when the character is mid-spin at the far edge of the arena. Connects directly to *Caos Leggibile*: in a crowded frame, the player must locate themselves within one glance.

---

### 3.2 Environment Geometry

**Dominant form: hand-traced rectangles.** Walls and platform edges are rectilinear but imprecise — drawn as if someone laid a ruler down and then moved it slightly mid-stroke. No organic blobs (too soft, loses arena authority), no perfect CAD rectangles (too clean, breaks the hand-drawn contract from Section 1 Principle 3).

**Hazards use a visually distinct family: closed irregular polygons with a second inner stroke.** A pit reads as a rough pentagon with a dashed inner border. Spikes are a cluster of acute triangles — the only acute triangles in the entire game. This is a reserved shape: acute triangles = danger, always.

**Weapon spawn locations** are marked by a faint chalk-circle scrawled on the arena floor — a ring, never filled, slightly broken so it reads as drawn rather than printed. No floating UI arrow, no glow pulse. If the chalk ring is too subtle, the line weight is wrong, not the concept.

---

### 3.3 Weapon Shape Vocabulary

Weapon outline = **4px** (2× character outline, per Section 1 Principle 2). This single rule makes every weapon visually dominant over every character in the same frame.

**Shape families by weapon type:**

| Type | Shape Grammar | Distinguishing Trait |
|---|---|---|
| Melee (mocio, hammer) | Elongated mass on a stick — wide end, narrow handle, asymmetric | One large blob shape attached to a thin shaft |
| Ranged (slingshot, elastic gun) | Y-fork or crescent with visible tension geometry | Open negative space at the business end |
| AOE / Explosives (bomb) | Perfect circle body (the only perfect circle in the world, used as a danger signal) + short fuse | Round = imminent, do not touch |
| Stat-disruptors (shoe, banana) | Irregular organic outlines, recognizable object silhouettes, no idealization | Household-object read: absurdity at a glance |

The bomb's perfect circle is a deliberate exception — it signals "unnatural, explosive, urgent." Every other game element is imperfect by design, so the perfect circle screams.

---

### 3.4 UI Shape Grammar

UI is a **stable overlay language**, not an echo of the world's wobble. Rationale: the world already wobbles; adding wobble to health bars introduces visual ambiguity during split-second reads.

- Buttons: rounded rectangles, corner radius = 6px, hand-inked border (1.5px, slightly uneven).
- Panels and score frames: scrawled rectangular borders — one thick stroke with visible start/end points, as if drawn with a felt-tip. Fill is semi-transparent neutral.
- Health indicators: horizontal bars inside a scrawled box. The bar fill uses flat color; the bar border is the only UI element allowed a single-axis wobble animation (±1px vertical drift at 2 Hz) to signal it's alive without distracting.
- No circles in UI except the round-timer display (circle = clock = cultural shorthand, justified exception).

---

### 3.5 Visual Hierarchy — Line Weight and Contrast Tiers

**Tier 1 — Foreground (player's eye goes here first):**
Weapons. 4px outline, highest local contrast, saturated fill. Always above characters on the z-order.

**Tier 2 — Action (eye dwells here):**
Characters. 2px outline, mid-saturation. Head fill patterns differentiate archetypes without adding weight.

**Tier 3 — Context (eye reads peripherally):**
Arena walls and hazards. 1.5px outline, desaturated fills, no animated details. Hazard polygons break the rule only when the player enters proximity — they gain a red inner-stroke at that moment (state-driven, not ambient).

**Tier 4 — Ground plane (recedes):**
Floor texture, chalk spawn rings, scuff marks. 1px or below, low opacity. Must not compete with Tier 1–2 at any screen size.

Artists must not promote Tier 3–4 elements to higher contrast "for detail." If a terrain detail needs to be noticed, it belongs in the hazard family (Tier 3), not an ambient-decoration upgrade.

---

## 4. Color System

This section is the authoritative color reference for all Stickbrawl Arena assets. Every hex code here is a production decision, not a suggestion. If a color in an asset diverges from this table, the asset is wrong, not the table.

---

### 4.1 Primary Palette

The palette reads like a felt-tip pen set left out in the sun — colors are present and confident but never digitally pure. No channel hits `FF`. Every hue carries a slight grey undertone that places it in physical-media space.

| Name | Hex | Role | Allowed On | Forbidden On |
|---|---|---|---|---|
| Crayon Black | `#1A1A2E` | Universal outline; the ink that draws everything | All outlines (Tiers 1–3), UI borders, text | Fills, backgrounds, halos |
| Notebook White | `#F5F0E8` | Page substrate; the world's floor | Arena background, UI panel fills, flash base | Outlines, weapon fills |
| Sunshine Yellow | `#F2C94C` | Energy, reward, victory; the loudest warm tone | Victory flash, menu wash, impact star base | Danger signals, health-critical state, Legendary halo |
| Burnt Gold | `#E89234` | Reserved Legendary rarity signal; warm but distinct from Sunshine Yellow | Legendary rarity halo only | All other elements (reserved) |
| Mr. Sketch Pink | `#E8829A` | Player identity; the human player's default stickman fill | Player stickman fill only (reserved color) | Bot fills, weapon fills, UI buttons |
| Sky Blue | `#6BAED6` | Coolness, pause, information; rare weapon signal | Rare halo, bot-easy fill, notebook substrate rule lines, UI idle state | Any warm-state overlays, Danger Zone tint |
| Leaf Green | `#5BAD6F` | Positivity, health, arrival; full-health marker | Health bar fill (full), weapon spawn chalk ring hover, "ready" UI indicators | Any death/defeat state, Danger Zone |
| Crayon Red | `#D94F3D` | Danger; the only color that means "bad outcome immediately" | Danger Zone boundary line, health-critical bar fill, hazard inner stroke (proximity-triggered per Section 3.5) | Player identity, reward states, bot fills |
| Deep Purple | `#7B5EA7` | Rarity peak; epic signal | Epic rarity halo, Bot Hard fill | Environment, UI base states, player fill |

Nine colors. No more are permitted without an Art Director change order.

---

### 4.2 Outline Colors

| Name | Hex | Usage Rule |
|---|---|---|
| Crayon Black | `#1A1A2E` | Default outline for all characters, weapons, UI borders, and arena walls |
| Worn Navy | `#2D3561` | Alternate outline for objects on dark backgrounds; used on Danger Zone boundary when full red fill would create outline-on-outline clash |
| Chalk Faint | `#B8B0A0` | Tier 4 ground-plane elements only (spawn rings, scuff marks, floor notes). Never used above Tier 4. |

Secondary outlines are not stylistic options — they are functional alternates for specific readability conditions. Choosing `Worn Navy` for aesthetic preference on a character outline is a violation.

---

### 4.3 Semantic Color Vocabulary

#### Player Identity
Mr. Sketch Pink (`#E8829A`) is a reserved color. No bot, weapon, halo, or UI element may use it. The player's stickman carries this fill at all health states (the fill desaturates as health drops — see Health States below). The reasoning: pink is the one hue in the palette with no competing semantic meaning (it is not danger, not rarity, not a bot tier). It reads as "you" on first glance without tutorialization.

#### Bot Tier Colors

Bot colors use fills from the palette but never Mr. Sketch Pink. Distinction is confirmed by head fill pattern (Section 3.1) first; color is a secondary reinforcing signal.

| Bot Tier | Fill Color | Hex | Rationale |
|---|---|---|---|
| Easy | Sky Blue | `#6BAED6` | Cool, legible, non-threatening; lowest contrast against arena floor |
| Medium | Leaf Green | `#5BAD6F` | Mid-warmth; reads as "present and capable" |
| Hard | Deep Purple | `#7B5EA7` | Most saturated bot color; visually "heavy." Warns the player. |

#### Weapon Rarity Halos

Halos are drawn as imperfect hand-traced circles, same wobble shader as the world. They use flat fill at low opacity (30–50%), not glow or bloom. This is the felt-tip rule applied to rarity: these look painted, not lit.

| Rarity | Halo Color | Hex | Opacity | Felt-Tip Quality |
|---|---|---|---|---|
| Common | Chalk White | `#E8E3D8` | 35% | Barely-there pencil ring |
| Rare | Sky Blue | `#6BAED6` | 40% | Clean blue felt-tip circle |
| Epic | Deep Purple | `#7B5EA7` | 40% | Heavy marker ring, slightly bleeds |
| Legendary | Burnt Gold | `#E89234` | 50% | Warm copper-gold ring with visible wax stroke; distinct from Sunshine Yellow used in the victory flash |

Burnt Gold is reserved for the Legendary halo only. The decision separates "this weapon is the best" from "you won the round" — both warm, both important, but never visually identical.

#### Hazard / Danger
Crayon Red (`#D94F3D`) is the sole danger color. It is not orange-red, not bright red, not pure `#FF0000`. The slight warmth-desaturation (`#D94F3D`) is what distinguishes it from digital red and places it in the felt-tip set. If anything on screen is this color, the player is already at risk.

#### Reward / Victory
Sunshine Yellow (`#F2C94C`). The Round Won flash and the trophy scrawl use this color. Yellow earns its place by being the warmest, most visible color in the palette at full saturation.

#### Health States

| State | Fill Color | Hex | Modifier |
|---|---|---|---|
| Full | Leaf Green | `#5BAD6F` | No modifier |
| Wounded (50–25%) | Sunshine Yellow | `#F2C94C` | Health bar only; player stickman fill begins desaturating (–15% saturation) |
| Critical (<25%) | Crayon Red | `#D94F3D` | Health bar fill; player stickman fill desaturates further (–30% saturation). Bar gains ±1px pulse wobble at 4 Hz. |

Player stickman fill never changes hue — it remains in the pink family throughout. Only saturation drops. Hue change would break the player-identity reservation.

---

### 4.4 Per-State Color Modulation

These are screen-level compositor adjustments layered over the base palette. They do not alter asset source colors — they are post-process tints applied to the scene.

| Game State | Color Modulation | Notebook White shifts to | Duration / Trigger |
|---|---|---|---|
| Main Menu | +8% warm tint (yellow-ochre overlay at 12% opacity) | `#F7F0D8` | Persistent while menu is active |
| Pre-Round | No overlay; vignette only (page edges darken to `#C8C0A8`, 20% opacity radial gradient inward) | Unchanged | From arena-load to round-start |
| Mid-Combat | No overlay; individual impact flashes are hot-white (`#FFFEF5`) at hit points, 6-frame fade | Unchanged | Flash on weapon contact only |
| Danger Zone | Cool desaturate: all scene colors shift –20% saturation. Red boundary line (`#D94F3D`) is exempted and retains full saturation. | `#EAE8E4` (cooler) | Ramps in over 3 seconds when zone begins closing |
| Round Won | Sunshine Yellow overlay (`#F2C94C`) at 60% opacity, full screen, 4 frames; then fades to 0% over 12 frames | Blown to near-white | On kill-shot frame |
| Round Lost | Scene desaturates –30% at player corpse position, radially. Radius = 120px, soft edge. Warm ambient unaffected outside radius. | Unchanged globally | On player death frame, holds for 2 seconds |

---

### 4.5 UI Palette

UI lives on the same paper but speaks a slightly more stable dialect. No wobble on fills. Borders retain the hand-inked quality (per Section 3.4) but fills are flat.

| Element | State | Color | Hex |
|---|---|---|---|
| Panel background | — | Notebook White, semi-transparent | `#F5F0E8` at 85% |
| Button fill | Idle | Notebook White | `#F5F0E8` |
| Button fill | Hover | Sunshine Yellow tint | `#F5E89A` |
| Button fill | Pressed | Sunshine Yellow, full | `#F2C94C` |
| Button fill | Disabled | Chalk Faint | `#B8B0A0` at 60% |
| Button border | All states | Crayon Black | `#1A1A2E` |
| Primary text | — | Crayon Black | `#1A1A2E` |
| Secondary text / label | — | Worn Navy | `#2D3561` |
| Disabled text | — | Chalk Faint | `#B8B0A0` |
| Accent / nav highlight | — | Mr. Sketch Pink | `#E8829A` |
| Health bar fill | Full | Leaf Green | `#5BAD6F` |
| Health bar fill | Wounded | Sunshine Yellow | `#F2C94C` |
| Health bar fill | Critical | Crayon Red | `#D94F3D` |
| Round timer ring | — | Crayon Black outline, Notebook White fill | `#1A1A2E` / `#F5F0E8` |

Nav highlight uses Mr. Sketch Pink because it is the player-identity color — the menu is also "about the player." If post-launch multiplayer adds a second human player, a new accent color must be chosen for nav, and the reservation rule for player 1's stickman must be re-evaluated at that time.

---

### 4.6 Colorblind Safety

The palette has four at-risk pairs. For each, a non-color backup cue is required. This is not optional — the web audience includes colorblind players, and a felt-tip palette cannot lean on hue alone.

| At-Risk Pair | Colorblind Type | Risk | Backup Cue |
|---|---|---|---|
| Leaf Green (`#5BAD6F`) vs. Crayon Red (`#D94F3D`) — health bar states | Deuteranopia / Protanopia | Both shift toward brownish-grey; full vs. critical health bar becomes ambiguous | Health bar label shows numeric % in Crayon Black text. Critical state adds ±1px pulse wobble at 4 Hz (shape/motion cue). |
| Sky Blue (`#6BAED6`) vs. Deep Purple (`#7B5EA7`) vs. Burnt Gold (`#E89234`) — rarity halos | Tritanopia / Deuteranopia | Blue/purple may collapse; gold/orange may shift toward neutral | Halo thickness varies by rarity: Common = 1.5px ring, Rare = 2px, Epic = 3px, Legendary = 4px + dashed stroke pattern. Shape cue is primary; color is secondary. |
| Mr. Sketch Pink (`#E8829A`) vs. Leaf Green (`#5BAD6F`) — player vs. bot-medium | Deuteranopia | Both shift toward the same mid-value grey-brown | Head fill pattern (Section 3.1) is the primary differentiator. Player = hollow circle. Bot Medium = solid fill. Color confirms; shape decides. |
| Crayon Red (`#D94F3D`) vs. Deep Purple (`#7B5EA7`) — danger signal vs. bot-hard fill | Protanopia | Both darken toward indistinguishable grey-brown | Danger elements (boundary line, hazard inner stroke) always animate (discrete hops for boundary, pulse for hazard). Bot Hard is static. Motion = danger; stillness = entity. |

**General rule:** Color in Stickbrawl Arena always has a companion cue — shape, weight, motion, or text. No semantic meaning is carried by color alone. This is both an accessibility requirement and a direct consequence of the Caos Leggibile pillar: if color is the only signal, it will fail in the chaos.
