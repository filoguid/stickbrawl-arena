# Crayon Wobble Shader

> **Status**: In Design (Formula 1 corrected after prototype run 2026-05-09)
> **Author**: Francesco Guidieri + game-designer (orchestrator) + technical-artist + godot-shader-specialist
> **Last Updated**: 2026-05-09 (Formula 1 variable definition corrected — see prototype REPORT)
> **Implements Pillar**: Caos Leggibile (Pillar 1) — direct support of Art Bible Section 1 Principle 1 ("Wobble Is Non-Negotiable")
> **System Layer**: Foundation
> **Priority Tier**: MVP
> **Prototype**: PROCEED — see `prototypes/crayon-shader/REPORT.md`

## Overview

The **Crayon Wobble Shader** is the visual signature of Stickbrawl Arena — the technical mechanism that makes the entire game world look hand-drawn and alive. Every sprite in the game world (with the deliberate exception of UI overlays) is rendered through this shader, which applies a subtle, time-varying displacement to each pixel's sampled UV coordinate, causing edges to oscillate by 1-2 pixels several times per second. The effect is barely perceptible frame-by-frame but cumulatively creates the impression that an unseen hand is constantly redrawing the world. Without this shader, the game would look like a clean digital cartoon; with it, the chaos of physics combat reads as native to a sketchbook universe rather than an engine glitch. The shader is **global** (applied automatically to all in-world `Sprite2D`, `TileMapLayer`, and `Polygon2D` nodes) but is explicitly **NOT applied to UI elements** per Art Bible Section 3.4 (stable-overlay rule).

## Player Fantasy

### Player Engagement: Indirect

The player never invokes this system, never adjusts it, never consciously thinks about it. But they feel its effect every frame, and most acutely in the moments that matter most — the triumph at the end of a 2-minute brawl.

### Anchor Fantasy

> **"No two frames of your victory will ever match, and that's the point."**

When the player raises their last weapon in triumph after the final stickman falls, the line of their arm wobbles differently every frame. The pose never settles, never freezes into a static "winner" image. The win feels **improvised, unrepeatable, drawn fresh just for them**. The notebook page itself is celebrating with the player — it's giggling with the win.

This is what makes Stickbrawl Arena's victory feel *hand-witnessed* rather than procedurally awarded by an engine.

### Pillar Anchor

- **Pillar 4 (Vittoria Che Si Sente) — primary**: the shader is the visual layer that makes "the win must be a physical event, not a UI notification" possible. Every drawn line participating in the celebration is unique to that frame.
- **Pillar 1 (Caos Leggibile) — supporting**: the wobble also normalizes physics chaos as native to the world. When ragdolls fly across the arena, the player reads "ragdoll comedy" rather than "engine glitch."

### Design Test

Use this one question to evaluate any wobble-related decision (intensity, frequency, scope, edge cases):

> **"If we turned the wobble off for one frame, would the page feel dead?"**

If yes — the wobble is doing its job. If no — it's being used wrong; dial it back.

## Detailed Design

### Core Rules

**Rule 1 — Scope and Application**
- The Crayon Wobble Shader is a single Godot 4.6 `canvas_item` fragment shader, applied to in-world rendering only.
- It is assigned via `ShaderMaterial` to all in-world `Sprite2D`, `Polygon2D`, and `TileMapLayer` nodes.
- It is NEVER applied to `Control` nodes or any node on a `CanvasLayer` above the world. UI exclusion is **structural** (no material assignment), not coded into the shader. Convention enforced by the control manifest.
- Particle systems (`CPUParticles2D` — required for Compatibility renderer / WebGL 2) do NOT inherit this shader. Intentional aesthetic decision: particles are crisp, world geometry wobbles.

**Rule 2 — Mechanism: Fragment-Stage UV Displacement**
- Each fragment's sampled UV is offset by a time-varying sinusoidal vector BEFORE the texture sample.
- Effect: sprite edges appear to oscillate by 1-2 pixels several times per second.
- Vertex displacement was REJECTED because a `Sprite2D` quad has only 4 vertices — too coarse for organic edge wobble. Post-process compositor was REJECTED because it is unavailable in the Compatibility (WebGL 2) renderer required for HTML5 export.

**Rule 3 — Per-Instance Uniqueness**
- Each in-world sprite receives a UNIQUE wobble phase via ShaderMaterial duplication at spawn.
- The spawning code calls `material = shared_material.duplicate()` then `material.set_shader_parameter("wobble_phase", randf_range(0.0, TAU))` in the node's `_ready()`.
- Two adjacent stickmen, two stacked weapons, or any two sprites must NEVER wobble in visual lockstep — that would read as uncanny / glitchy rather than hand-drawn.

**Rule 4 — Compatibility Renderer Constraint**

The shader uses ONLY features supported by Godot's Compatibility renderer (OpenGL ES 3.0 / WebGL 2.0):
- `shader_type canvas_item`
- Standard GLSL ES 3.0 only — `sin`, `cos`, `mod`, `texture`, `mix`
- Uniform types limited to `float`, `vec2`, `int`
- Sampler type: `Texture` (NOT `Texture2D` — changed in Godot 4.4)
- NO compute shaders, NO compositor effects, NO stencil sampling, NO depth sampling

### States and Transitions

The shader itself is **stateless** — pure function of uniforms and engine `TIME`. All state management lives in GDScript on the calling side.

Single runtime modulation parameter: `wobble_intensity` (float, default 1.0, allowed range 0.0–4.0).

| State | `wobble_intensity` | How it is set | Transition |
|---|---|---|---|
| Default in-world | 1.0 (baseline) | Initial value at spawn | None |
| Combat impact spike | 2.5–3.0 → 1.0 | GDScript `Tween` on struck sprite's material | Tween over ~0.3s |
| Death dissolve | 1.0 → 3.0 as alpha 1.0 → 0.0 | Driven by same Tween as alpha fade | Tween over ~0.33s (20 frames @ 60fps) |
| Pre-round expanding ring | Fixed 2.0 | Ring scene `_ready()` | None (constant) |
| Arena floor (TileMapLayer) | Fixed 0.5–0.7 | Arena scene `_ready()` | None — subdued vs. characters |

### Interactions with Other Systems

| Dependent | Interface | Notes |
|---|---|---|
| **VFX / Particles** | NO shader inheritance. `CPUParticles2D` particles use their default unshaded material. | Intentional — particles stay crisp |
| **Arena / TileMapLayer** | `material` property assigned to duplicated `ShaderMaterial`. `wobble_phase` set once at scene load. `wobble_intensity` 0.5–0.7. | Single phase per `TileMapLayer` — entire floor wobbles in unison (verify acceptability in grey-box) |
| **Stickman Spawning** | Each stickman's `_ready()` duplicates the shared `ShaderMaterial` and stamps a unique `wobble_phase`. | Pattern must be consistent — control-manifest rule once architecture begins |
| **Combat / Hit Detection** | On hit, calls `sprite.material.set_shader_parameter("wobble_intensity", 2.7)` then `Tween` back to 1.0 over 0.3s | No signal bus — Combat already holds the struck-node reference |
| **Pre/Post-Round Screens** | Each visual element (expanding ring, dissolving stickman) holds its own `ShaderMaterial` with mood-specific `wobble_intensity` | Per Art Bible Section 2 mood targets |
| **HUD / UI** | EXCLUSION — no shader assigned. | Convention only, NO masking code in shader |

## Formulas

The Crayon Wobble Shader has a single mathematical formula: the **UV displacement** applied per fragment before texture sampling.

### Formula 1 — Wobble UV Displacement

The `crayon_wobble_uv_displacement` formula is defined as:

```
displaced_uv.x = UV.x + sin(MOD(TIME, 100.0) * f + UV.y * 8.0 + φ) * m * TEXTURE_PIXEL_SIZE.x * i
displaced_uv.y = UV.y + cos(MOD(TIME, 100.0) * f * 0.7 + UV.x * 8.0 + φ + 1.57) * m * TEXTURE_PIXEL_SIZE.y * i
final_color   = texture(TEXTURE, displaced_uv) * COLOR
```

> **Formula correction note (2026-05-09)**: The original draft used a derived `pixel_size = 1.0 / TEXTURE_PIXEL_SIZE` variable as a multiplier — mathematically incorrect (produces pixel² units, not a UV offset). The prototype run caught this. The correct multiplier is `TEXTURE_PIXEL_SIZE` directly (already uv-per-pixel), so `magnitude_in_pixels × TEXTURE_PIXEL_SIZE = offset_in_uv_units`. The worked example below was already correct under both formulations because it used the literal value `0.015625` (= 1/64 for a 64-pixel sprite).

**Variables**:

| Variable | Symbol | Type | Range | Description |
|----------|--------|------|-------|-------------|
| Engine time | TIME | float (builtin) | 0–∞ (mod 100s for WebGL 2 precision) | Seconds since shader bound |
| Sample coord | UV | vec2 (per fragment) | [0,1] × [0,1] | Sprite-local texture coordinate |
| Texture pixel size | TEXTURE_PIXEL_SIZE | vec2 (builtin) | = (1/width, 1/height) of source texture | Engine-provided uv-per-pixel scale; used directly to convert pixel-magnitude into UV offset |
| Wobble frequency | f / `wobble_frequency` | float (uniform) | 0.5–10.0 (default 4.0) | Oscillations per second |
| Wobble magnitude | m / `wobble_magnitude` | float (uniform) | 0.0–4.0 px (default 1.5) | Max displacement in pixels at intensity=1.0 |
| Wobble phase | φ / `wobble_phase` | float (uniform) | 0.0–TAU (random per instance) | Per-instance phase offset (set at spawn) |
| Wobble intensity | i / `wobble_intensity` | float (uniform) | 0.0–4.0 (default 1.0) | Runtime multiplier — spike/death modulation |

**Output Range**: Under default settings (m=1.5, i=1.0), displaced_uv components stay within `[UV - 1.5px, UV + 1.5px]` in UV space. During combat impact spike (i≈3.0), can reach `[UV - 4.5px, UV + 4.5px]`. Sampling beyond `[0,1]` is governed by texture filter/repeat settings — see Edge Cases.

**Why this structure**:
- `UV.y * 8.0` term in the X-axis offset (and `UV.x * 8.0` in the Y-axis) creates **per-edge variation** along a single sprite edge — different points on the same edge displace differently, producing the "lines breathe / circles bulge" effect (Art Bible Principle 1).
- The 0.7 frequency multiplier on Y plus 1.57 rad phase offset breaks X/Y synchrony — the wobble reads as organic, not as a uniform sinusoidal shear.
- Multiplying by `TEXTURE_PIXEL_SIZE` (which is uv-per-pixel) converts the magnitude from pixels to UV space, keeping the parameter renderer-agnostic and resolution-independent.
- `MOD(TIME, 100.0)` prevents float precision loss in long browser sessions (>30 min) on WebGL 2.

**Worked example**: 64×64 sprite (`TEXTURE_PIXEL_SIZE` = (1/64, 1/64) = (0.015625, 0.015625)), TIME=2.0s, UV=(0.3, 0.5), default uniforms (f=4.0, m=1.5, i=1.0), random φ=1.2:

| Step | Calculation | Result |
|---|---|---|
| offset_x raw | sin(2.0×4.0 + 0.5×8.0 + 1.2) = sin(13.2) | ≈ 0.626 |
| offset_x scaled | 0.626 × 1.5 × 0.015625 × 1.0 | ≈ 0.0147 |
| offset_y raw | cos(2.0×4.0×0.7 + 0.3×8.0 + 1.2 + 1.57) = cos(10.97) | ≈ -0.038 |
| offset_y scaled | -0.038 × 1.5 × 0.015625 × 1.0 | ≈ -0.0009 |
| displaced_uv | (0.3 + 0.0147, 0.5 − 0.0009) | ≈ (0.315, 0.499) |

→ Sub-pixel offset on a 64×64 sprite. Result must be sampled with texture clamp + transparent border padding to avoid edge artifacts.

### Formula 2 — Wobble Intensity Modulation (state-driven, GDScript-side)

This is not a shader formula but the GDScript control logic that drives the `wobble_intensity` uniform between states (per Section "States and Transitions"):

```
current_intensity(t) = base_intensity + (target_intensity - base_intensity) * tween_curve(t)
```

Where `tween_curve(t)` is Godot's `Tween.TRANS_CUBIC` / `Tween.EASE_OUT` interpolation.

**Combat impact spike profile**:
- t=0.00s: `wobble_intensity` = 1.0 (baseline) → set to 2.7 immediately on hit
- t=0.30s: `wobble_intensity` = 1.0 (returned) via Tween (cubic ease out)

**Death dissolve profile**:
- t=0.00s: `wobble_intensity` = 1.0, `modulate.a` = 1.0
- t=0.33s: `wobble_intensity` = 3.0, `modulate.a` = 0.0 (linked tween, both interpolate together)

## Edge Cases

### Texture sampling at sprite edges

- **If `displaced_uv` falls outside `[0, 1]` (most common at sprite boundaries during high-intensity spike)**: the sampling result depends on the imported texture's filter/repeat setting. **Required mitigation**: every wobbly sprite asset MUST be authored with a 4-pixel transparent border padding around the visible content, AND the texture must be imported with `Repeat: Disabled` and `Filter: Linear`. This prevents both opposite-edge color bleed (from wrap mode) and harsh edge pixel smearing (from clamp mode without padding).
- **If a sprite is imported without the 4px transparent border**: visible edge artifacts will appear during impact spikes. Detection: visual review during asset audit. Fix: re-export the asset with padding.

### TileMapLayer atlas bleed

- **If a `TileMapLayer` uses a packed texture atlas (multiple tiles in one image)**: UV displacement near tile boundaries inside the atlas could sample neighboring tiles, producing visible "bleed" between tiles. Resolution: configure the atlas with **at minimum 2-pixel padding between tiles** in the import settings, AND set `wobble_intensity` for the TileMapLayer to a clamped low value (≤0.7) to keep displacement well under the padding budget.

### Sprite without texture (`Polygon2D` solid color)

- **If a `Polygon2D` uses no texture (solid color fill)**: `texture(TEXTURE, displaced_uv)` returns a default fallback. Resolution: solid-color polygons must use a `ColorRect` or set a 1×1 white texture and rely on `COLOR` modulation. Alternative: a separate `crayon_wobble_polygon.gdshader` variant for textureless geometry that wobbles vertex-position only (NOT in MVP scope — defer to V1 if needed).

### Material assignment forgotten

- **If a sprite is spawned without duplicating the shared ShaderMaterial**: all such sprites share the same `wobble_phase` (0.0 by default) and wobble in lockstep — uncanny. Resolution: enforce material duplication via a control-manifest rule and a helper function `WobbleSprite.apply_to(node)` that handles `material.duplicate()` + `set_shader_parameter("wobble_phase", randf_range(0.0, TAU))` in one call. Stickman/weapon spawners MUST call this helper.

### `wobble_phase` forgotten (left at 0.0)

- **If a developer copies a node from the editor without re-running the spawn helper**: the cloned node inherits the original's phase. In editor preview this looks fine (single sprite), but at runtime, two such clones lockstep. Detection: the spawn helper logs a warning if `wobble_phase` is exactly 0.0 at runtime (the random-set range excludes exactly 0.0).

### `wobble_intensity` set above safe range

- **If a calling system sets `wobble_intensity > 4.0`**: displacement exceeds the design budget; sprites visibly tear or sample outside padded regions. Resolution: the shader does NOT clamp internally (avoid hidden behavior). The convention is "callers respect the documented [0.0, 4.0] range." During development, an assertion in the helper function (`set_intensity(value)`) clamps and logs a warning.

### Long browser session (`TIME` float precision drift)

- **If a session exceeds ~30 minutes of continuous play on WebGL 2**: raw `TIME` exceeds the float precision threshold, causing the wobble to stutter or freeze. Resolution: the shader uses `MOD(TIME, 100.0)` as documented in Formula 1 — this addresses the issue at the shader level. No further mitigation needed.

### Sprite scaled or rotated by parent transform

- **If a sprite has non-uniform scale (e.g., `scale.x = 2.0, scale.y = 1.0`)**: `TEXTURE_PIXEL_SIZE` reflects only the source texture, not the rendered scale. Wobble displacement remains 1-2 source-pixels, so on a 2×-scaled sprite the visual wobble appears as 0.5-1 *rendered* pixels (wobble looks subtler). Resolution: this is acceptable; no fix needed in MVP. Document so future asset designers know.
- **If a sprite is rotated by parent transform**: UV space is unaffected (UV is sprite-local). Wobble still works as designed.

### Two simultaneous impact spikes on the same sprite

- **If Combat triggers two `Tween`s on `wobble_intensity` of the same sprite within 0.3s of each other**: the second Tween starts from the still-elevated current value, NOT from baseline 1.0. The result is naturally extended high-intensity wobble (plausible behavior for sustained combat). Resolution: this is acceptable / desired. The Combat system should NOT cancel the prior tween — the two spikes naturally compound.

### `wobble_intensity = 0.0`

- **If a calling system sets `wobble_intensity = 0.0`**: the displacement multiplies to zero, the shader becomes a pass-through (texture sampled at original UV). This is a valid escape hatch (e.g., for a specific cinematic moment that needs perfectly still imagery). Document but do not actively use in MVP — wobble is non-negotiable per Pillar 1.

### Hot-reload during development

- **If the developer hot-reloads the `.gdshader` file in the editor at runtime**: all uniforms reset to their declared defaults. `wobble_phase` returns to 0.0, lockstep behavior visible until next scene reload. Resolution: development quirk — no shipped fix needed. Document so the developer doesn't panic.

## Dependencies

### Upstream (this system depends on)

**None.** This is a Foundation-layer system.

### Downstream (systems that depend on this one)

| Dependent System | Hard / Soft | Interface |
|---|---|---|
| **VFX / Particles** | Soft (re-evaluated) | Shader is NOT inherited by particles (intentional aesthetic — particles stay crisp). Originally listed in systems-index as a hard dependent; design analysis shows it isn't. **Action: update `systems-index.md` to remove this dependency.** |
| **Arena / Map Loader** | Hard | `TileMapLayer` scene assigns the duplicated `ShaderMaterial` in `_ready()`. If the shader resource is renamed/moved, the arena scene breaks. |
| **Stickman Spawning** | Hard | Each stickman scene assigns the duplicated `ShaderMaterial` in `_ready()` via the `WobbleSprite.apply_to(node)` helper. |
| **Weapons** | Hard | Each weapon scene assigns the duplicated `ShaderMaterial` in `_ready()` via the helper. |
| **Combat / Hit Detection** | Hard | Combat reads/writes `wobble_intensity` uniform on hit-receiver sprites via `set_shader_parameter` + `Tween`. |
| **Pre/Post-Round Screens** | Hard | Pre-round expanding ring + death dissolve scenes use dedicated `ShaderMaterial` instances with mood-specific intensities. |
| **HUD** | Negative (excluded) | HUD must NOT have this material. Convention enforced by control manifest. |

### Shared Resources

- **`WobbleSprite.apply_to(node: Node)`** — helper function (location TBD in architecture phase) that performs `material.duplicate()` + sets `wobble_phase` to `randf_range(0.0, TAU)`. Contract: any system spawning a wobbly sprite MUST call this helper. Also logs a warning if `wobble_phase` ends up at exactly 0.0.

### Bidirectional Consistency Note

This GDD's analysis revealed VFX/Particles is NOT a hard dependent (the wobble shader is not inherited by `CPUParticles2D`). Update `design/gdd/systems-index.md` to reflect this — VFX still depends on the Crayon Wobble Shader for the *concept of wobble* but not for shader inheritance.

## Tuning Knobs

All knobs are GLSL shader uniforms exposed in the Godot inspector.

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| `wobble_frequency` | float (uniform) | 4.0 (Hz) | 0.5 – 10.0 | <2 Hz: looks like a slow breath, may feel laggy or sleepy | >8 Hz: looks like a strobing seizure, breaks Pillar 1 (death readability) |
| `wobble_magnitude` | float (uniform, pixels) | 1.5 | 0.0 – 4.0 | <0.5: imperceptible, fails Principle 1 design test ("would the page feel dead?") | >3.0: edge tearing, sprites lose silhouette readability — fails Art Bible 3.1 thumbnail rule |
| `wobble_intensity` | float (uniform, multiplier) | 1.0 | 0.0 – 4.0 (allowed up to 4.0 for spikes) | 0.0: pass-through, no wobble (escape hatch only) | >4.0: undefined behavior, sprites tear visibly. Convention enforced by helper function. |
| `wobble_phase` | float (uniform, radians) | random per instance | 0.0 – TAU | If forgotten (left at 0.0): all sprites lockstep — uncanny | Phase wraps naturally — no upper bound issue |

**Knob interactions**:
- `wobble_frequency` × `wobble_magnitude` together set the perceived "energy" of the wobble. Halving frequency and doubling magnitude (or vice versa) produces visually similar but functionally distinct results — magnitude trades off against edge readability.
- `wobble_intensity` is the ONLY knob that should be modified at runtime by gameplay code. `wobble_frequency`, `wobble_magnitude`, and `wobble_phase` are set once at scene load and never touched again.

**Tuning workflow**:
- Frequency and magnitude are tuned once during the prototype phase via grey-box visual testing, then locked. They become part of the project's "art constitution" alongside the Art Bible.
- Intensity profiles (combat spike value, death dissolve target, pre-round ring value) are tuned during MVP playtests and adjusted based on visual feedback.

## Visual/Audio Requirements

### Visual

The Crayon Wobble Shader IS a visual system — its requirements are entirely captured by the Art Bible's Section 1 Principle 1 ("Wobble Is Non-Negotiable") and Section 3.4 (UI is stable, not wobbly). This GDD's Detailed Design and Tuning Knobs operationalise those principles.

**Key visual requirements from Art Bible** (cross-referenced):

| Art Bible Principle | This Shader Implements |
|---|---|
| Section 1 Principle 1 — Wobble Is Non-Negotiable | The entire system exists to make this principle real |
| Section 1 Principle 2 — Weapons Demand the Thickest Line | Shader does NOT alter outline weight; that is asset-side. But weapons receive the same wobble (intensity tunable per asset class) |
| Section 1 Principle 3 — The Paper Never Disappears | Shader leaves the paper substrate visible; no opacity manipulation |
| Section 3.4 — UI is stable | UI exclusion is structural — no shader assignment |
| Section 3.5 — Visual Hierarchy (4px / 2px / 1.5px / <1px) | Shader is hierarchy-agnostic; outline weight comes from assets |

**Asset implications**:
- All sprites that will wobble MUST have a 4-pixel transparent border (per Edge Cases).
- All `TileMapLayer` atlases MUST have ≥2-pixel inter-tile padding.

> 📌 **Asset Spec Flag** — Visual requirements for the wobble shader are defined here. After the Art Bible is fully approved (sections 5-9), run `/asset-spec system:crayon-wobble-shader` to produce per-asset visual descriptions and import-setting specifications (4px border, 2px atlas padding, filter/repeat settings).

### Audio

This system has **no audio requirements**. The shader is silent. Audio cues for state transitions (combat hit, death dissolve) are owned by the **Combat** and **Pre/Post-Round Screens** systems, respectively. The shader is the visual half of those moments only.

## UI Requirements

This system has **no UI requirements**. The Crayon Wobble Shader is invisible to the player as a system — they never see a UI element representing it, never adjust it via settings, never see its parameters.

**Negative UI requirement**: the shader is *explicitly excluded* from the UI layer (Art Bible Section 3.4). No `Control` node and no node on a `CanvasLayer` above the world ever has this shader assigned. This exclusion is enforced by convention (control manifest rule), not by code-level masking.

## Acceptance Criteria

### Functional Behavior

- **GIVEN** a running game scene containing a `Sprite2D`, a `Polygon2D` (textured), and a `TileMapLayer` — all in-world nodes — **WHEN** the scene is loaded and rendering, **THEN** all three node types display visible UV displacement that varies across their edges (adjacent edge points are not displaced by identical amounts) and that changes between consecutive frames at 60 fps; no `Control` node or `CanvasLayer` node exhibits any UV displacement.

- **GIVEN** two stickman `Sprite2D` nodes spawned within the same frame via the spawn helper `WobbleSprite.apply_to(node)`, **WHEN** both sprites are observed at any given frame, **THEN** their displacement patterns are visually distinct (not in lockstep); specifically, the `wobble_phase` uniform reported by each sprite's `ShaderMaterial` must differ by a non-zero value when queried via `material.get_shader_parameter("wobble_phase")`.

- **GIVEN** a sprite with default uniforms (`wobble_frequency=4.0`, `wobble_magnitude=1.5`, `wobble_intensity=1.0`) on a 64×64 texture, **WHEN** the shader is evaluated at TIME=2.0, UV=(0.3, 0.5), and `wobble_phase=1.2`, **THEN** the computed `displaced_uv` must be approximately (0.315, 0.499) — matching the GDD worked example within a tolerance of ±0.001 UV units. *[Tooling note: verify by reading `displaced_uv` via a debug shader mode that writes it to a COLOR output, then sampling that color with a pixel-picking tool.]*

- **GIVEN** a sprite at baseline `wobble_intensity=1.0`, **WHEN** the Combat system registers a hit and calls `set_shader_parameter("wobble_intensity", 2.7)` followed by a Tween back to 1.0 over 0.3s (cubic ease-out), **THEN** `wobble_intensity` peaks at 2.7 immediately after the hit call, reads between 2.7 and 1.0 during the 0.3s window, and returns to exactly 1.0 at the end of the tween; the visible displacement at spike peak must be approximately 1.8× the baseline displacement amplitude.

- **GIVEN** a dying stickman sprite with a death-dissolve tween (duration 0.33s), **WHEN** the tween is running, **THEN** `wobble_intensity` and `modulate.a` are driven by the same tween simultaneously: at t=0.0s, intensity=1.0 and alpha=1.0; at t=0.33s, intensity=3.0 and alpha=0.0 (tolerance ±0.05 on each value sampled at t=0.33s via `material.get_shader_parameter` and `modulate.a`).

- **GIVEN** a browser session that has been running for 35 continuous minutes (TIME > 2100.0 on WebGL 2), **WHEN** the shader is active, **THEN** the wobble displacement continues to animate smoothly with no visible stutter or freeze; verified by observing that `MOD(TIME, 100.0)` in the shader keeps the effective time value below 100.0 (inspect via a debug build that prints the modulated time value once per second).

### Performance

*[Tooling note: both criteria below require a frame-time profiler. Use Godot's built-in Debugger > Monitors panel or an external WebGL profiler such as SpectorJS in the browser.]*

- **GIVEN** the game running in a Chrome/Firefox browser (WebGL 2 target) on mid-range hardware (integrated GPU, e.g., Intel Iris Xe), with a full combat scene active (4 stickmen + arena `TileMapLayer` + 4 weapon sprites — all with the wobble shader), **WHEN** the game runs for 60 consecutive seconds, **THEN** the sustained frame time must not exceed 16.7ms (60fps floor); frame-time spikes above 16.7ms must not occur more than 3 times per second on average.

- **GIVEN** the same full combat scene on the WebGL 2 target, **WHEN** draw call count is measured with the Godot profiler during a frame with maximum simultaneous entities, **THEN** the wobble shader does not introduce additional draw calls beyond the baseline `Sprite2D`/`TileMapLayer` draw call budget — one shader pass per rendered node (no second fullscreen pass, no compositor effects, confirming the Compatibility renderer constraint is met).

### Edge Case Resilience

- **GIVEN** a `Sprite2D` whose texture was NOT authored with the required 4-pixel transparent border, **WHEN** `wobble_intensity` is set to 2.7 (combat spike), **THEN** visible edge artifacts (color bleed or hard-clamp lines) appear along the sprite boundary — this criterion is deliberately a failure detector: the asset must be flagged as non-compliant and re-exported before ship. *[Tooling note: visual review required; compare screenshot at intensity=1.0 vs. intensity=2.7 at sprite edges.]*

- **GIVEN** a `TileMapLayer` using a packed atlas with tiles that have less than 2-pixel inter-tile padding, **WHEN** `wobble_intensity` is at its TileMapLayer default (0.5–0.7), **THEN** no neighboring tile color is visible at any tile boundary; verify by inspecting a tile edge at 4× zoom in a debug scene. If bleed is visible, the atlas padding is non-compliant.

- **GIVEN** an in-world `Sprite2D` spawned by code that does NOT call `WobbleSprite.apply_to(node)` (missing material duplication), **WHEN** two or more such sprites are on screen simultaneously, **THEN** the Godot output log contains a runtime warning from the spawn helper indicating that `wobble_phase` is 0.0 at runtime; AND both sprites visibly wobble in lockstep — this is the observable symptom that confirms the defect is detectable without GDD knowledge.

- **GIVEN** a sprite mid-combat with an ongoing `wobble_intensity` tween (still above 1.0), **WHEN** a second hit is registered and a new tween is started before the first completes, **THEN** the second tween begins from the current elevated intensity (not reset to 1.0) and no Godot error or tween conflict is logged; the intensity must remain above 1.0 for longer than a single 0.3s window, confirming natural spike compounding.

### Visual Quality

*[All criteria in this section are ADVISORY — they require human sign-off from the lead artist or technical director. Screenshot evidence must be saved to `production/qa/evidence/` with a dated filename.]*

- **GIVEN** a static screenshot of the arena with all wobble active at default settings (`wobble_intensity=1.0`), **WHEN** a human reviewer compares it to a reference frame captured with the shader disabled (pass-through at `wobble_intensity=0.0`), **THEN** the lead artist confirms that sprite edges in the wobble-enabled frame read as "hand-drawn and alive" without appearing glitchy, over-displaced, or distracting; the wobble is perceptible at normal game view scale but not jarring. Sign-off captured in `production/qa/evidence/wobble-visual-signoff-[date].md`.

### QA Notes

- The worked-example criterion (Functional Behavior #3) requires a debug shader variant or a pixel-reading tool — do not attempt with visual inspection alone.
- Performance criteria require profiling tools active in the browser build; headless Godot is insufficient for WebGL 2 frame-time measurement.
- The "missing border" edge case is intentionally a failure case — it must produce an artifact to be valid. Test it with a purposely non-padded asset, then confirm the padded version clears it.
- The visual quality criterion has no pass/fail threshold beyond human judgment — it requires the lead artist's written sign-off, not the QA tester's alone.

## Open Questions

These questions cannot be answered at the design level — they require a prototype to validate.

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-1 | Does the Compatibility renderer (WebGL 2) handle the per-fragment sin/cos UV displacement at 60fps with 4 stickmen + arena + projectiles + impact spike active? | Francesco (developer) + technical-artist | `/prototype crayon-shader` — build a minimal scene with 6 wobbling sprites + 1 TileMapLayer, profile in Chrome and Firefox | Week 1 of MVP |
| OQ-2 | Does the TileMapLayer "single shared phase" produce an acceptable arena floor wobble, or does it look uncanny (whole floor breathes in lockstep)? | art-director | Grey-box test: arena with default + low intensity, visual review | Week 1-2 of MVP |
| OQ-3 | Does Godot 4.6's Shader Baker work in HTML5 export, and does it meaningfully reduce first-load shader compile time on browsers? | technical-artist | Test build with and without Shader Baker; measure first-paint time | Week 2 of MVP |
| OQ-4 | What is the actual perceptual threshold for "the page feels dead" vs. "the wobble is uncomfortable"? Default values are starting points — playtests required for final tuning. | game-designer + user playtests | First playtest session at MVP week 3 with magnitude/frequency knobs accessible | Week 3 of MVP |
| OQ-5 | Should `wobble_intensity = 0.0` be allowed at runtime as an accessibility option (motion sensitivity)? Out of MVP scope, but flagging for V1. | game-designer + accessibility-specialist | Investigate during V1 planning | V1 design phase |
