# How to Run the Crayon Wobble Shader Prototype

> **PROTOTYPE — NOT FOR PRODUCTION**
>
> This prototype answers three questions from the GDD's Open Questions:
> - **OQ-1**: Does the shader run at 60fps in WebGL 2 with 4-6 sprites + impact spikes?
> - **OQ-2**: Does TileMapLayer single-phase wobble look acceptable? *(partial — see Limitations)*
> - **OQ-3**: Does Shader Baker reduce HTML5 first-load time? *(only testable on web export)*

## Prerequisites

- **Godot 4.6** installed (from https://godotengine.org/download)
- For HTML5 export test: Godot Web Export Templates installed (Editor → Manage Export Templates)

## Run in editor (desktop)

1. Launch Godot 4.6
2. **Import Project** → select `prototypes/crayon-shader/project.godot`
3. Press **F5** (or click ▶) to run the main scene
4. You should see 6 colored circles on a notebook-cream background, all wobbling slightly

## Controls

| Input | Effect |
|-------|--------|
| **SPACE** | Impact spike (`wobble_intensity` 1.0 → 2.7 → 1.0 over 0.3s) on a random sprite |
| **1–9** | Set ALL sprites' `wobble_intensity` to: 1=0.5, 2=1.0 (baseline), 4=2.0, 6=3.0, 8=4.0 |

## What to observe

### OQ-1 — Performance (desktop test)

- Check the **FPS overlay** in the top-left
- With 6 sprites at intensity 1.0: should hold at your monitor's refresh rate (typically 60+)
- Press **SPACE** repeatedly to trigger spikes — frame time should not visibly stutter

### OQ-1b — Performance (web export, the REAL question)

The desktop test is a baseline. **The real question is web/WebGL 2 performance:**

1. Project → Export → Add → HTML5
2. Configure export path inside `prototypes/crayon-shader/build_html5/`
3. Click **Export Project**
4. Serve the `build_html5/` folder via a local HTTP server (Godot can do this: Project → Tools → "Run HTML5 Server", or use `python -m http.server 8000` in the build folder)
5. Open the URL in Chrome AND Firefox
6. Repeat the FPS observation in browser

### OQ-2 — Aesthetic visual quality

Subjective check — does the wobble feel:
- ✅ "Hand-drawn and alive" (per Visual Identity Anchor)
- ❌ "Glitchy and uncanny"
- ❌ "Too subtle to notice"
- ❌ "Strobing / nauseating at default frequency"

Try the intensity keys to see how the visual changes from 0.5 (subtle) to 4.0 (extreme).

### OQ-3 — Shader Baker (web only)

After HTML5 export:
- Open browser DevTools → Network tab → measure first-load time
- Re-export with Project → Project Settings → Rendering → Shader → "Compile" → enable Shader Baker
- Re-measure first-load time
- Compare

## Limitations of this prototype

- **No TileMapLayer test for OQ-2**: the prototype uses a `ColorRect` as the floor (no UV, so wobble is invisible on it). Setting up a real TileMapLayer with tiles requires a small atlas — recommend running this test on the production-Phase 1 build instead, when proper arena tiles exist.
- **No real stickman ragdoll physics**: the prototype uses static colored circles. Once Movement system is implemented and ragdolls are simulated, re-test performance to confirm shader cost is independent of physics.
- **No sound, no gameplay**: shader-only test.

## Reporting back

After running, report observations in `REPORT.md` (placeholder sections marked
`[FILL AFTER RUNNING]` need your observations). Or just talk through what you saw
in the next chat session and I'll update the report.

## Cleanup

This prototype is **disposable**. When the production Crayon Wobble Shader is implemented (with proper architecture), this directory can be deleted. The lessons learned go into the GDD and ADRs, NOT into refactored code.
