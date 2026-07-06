# Audio

> **Status**: In Design
> **Author**: Francesco Guidieri + game-designer (orchestrator)
> **Last Updated**: 2026-05-09
> **Implements Pillar**: Vittoria Che Si Sente (Pillar 4) + Caos Leggibile (Pillar 1)
> **System Layer**: Foundation
> **Priority Tier**: MVP

## Overview

The **Audio** system is the playback infrastructure for all sound in Stickbrawl Arena: looping background music (one royalty-free track per arena), per-event sound effects (weapon hits, swings, pickups, victory stings), and the bus architecture that organizes them. Audio is delivered via `AudioStreamPlayer2D` for spatial gameplay sounds (so a hit on the left side of the arena pans left in headphones) and standard `AudioStreamPlayer` for non-positional UI/music. Three audio buses — Master, Music, SFX — provide the foundation for V1 player-facing volume sliders. In MVP the volumes are fixed at 100% master; the bus architecture exists today so V1 settings work without re-architecting.

## Player Fantasy

### Player Engagement: Direct

Audio is one of the most directly-felt systems in the game. The thwack of a mop, the boing of a slingshot, the pitched-down groan of the kill-shot freeze — these are NOT background polish. They are the second sense (after vision) that sells the physical comedy of stickman combat.

### Anchor Fantasy

> **"Every hit makes a sound that is funnier than it is intimidating."**

A real punch sounds like a thud. A stickman's mop-to-face contact sounds like... a wet slap, a comedy honk, a cartoon "boing" — the sound is part of the joke. The audio system doesn't try to make combat "feel weighty" in a serious-game way; it makes combat sound like a Saturday morning cartoon.

### Pillar Anchor

- **Pillar 1 (Caos Leggibile) — primary**: SFX provide the auditory channel for combat readability. When the arena is chaos, the *sound* of a weapon connecting tells you who got hit, even when your eye lost track. Every weapon has its own audible signature.
- **Pillar 4 (Vittoria Che Si Sente) — primary**: the audio sting on victory (a triumphant chord, swelling under the kill-shot freeze, riding the pitch-down into a cinematic groan) IS half of "the win you feel." The other half is visual; together they make the moment.

### Design Test

> **"Could a player play this game with their eyes closed for 5 seconds and still know what just happened?"**

If yes, audio is doing its Pillar 1 job. If no, hit SFX are too quiet, too generic, or too overlapped. (5 seconds is a tight window — combat with closed eyes for longer is unrealistic, but for short bursts audio should carry the action.)

## Detailed Design

### Core Rules

**Rule 1 — Audio Bus Architecture**

The project's audio bus layout, configured in `default_bus_layout.tres`:

| Bus | Parent | Default Volume | Purpose |
|---|---|---|---|
| `Master` | (none) | 0 dB | Top-level mix; controls overall game volume |
| `Music` | Master | 0 dB | Looping background music tracks |
| `SFX` | Master | 0 dB | All gameplay sound effects (hits, pickups, victory stings, UI feedback) |

In MVP all volumes are fixed at 0 dB (= 100% volume). V1 Settings menu will expose runtime volume control via `AudioServer.set_bus_volume_db()`.

**Rule 2 — SFX Playback: AudioStreamPlayer2D + Pool**

Every spatial gameplay SFX (weapon hits, swings, pickups, deaths) plays through an `AudioStreamPlayer2D` node positioned at the source's world coordinates. Godot 2D auto-pans based on screen position relative to camera.

A **pool of 8 pre-allocated `AudioStreamPlayer2D` nodes** is created at game start (autoload or scene-level). When an SFX is requested, the system iterates the pool and uses the first non-playing node. If all 8 are busy, the new SFX is dropped (cheaper than allocating runtime — see Edge Cases).

**Rule 3 — Music Playback: Single AudioStreamPlayer**

A single non-positional `AudioStreamPlayer` (bus = `Music`) handles the background music for the active arena. Music auto-loops via the `AudioStream`'s loop property. Cross-fade between tracks (e.g., menu → match) uses a `Tween` on `volume_db` (-80 dB → 0 dB over ~1 second).

**Rule 4 — Audio Sting for Victory**

The kill-shot moment triggers a dedicated **victory audio sting** SFX, played through the SFX bus on a non-positional `AudioStreamPlayer` (so it doesn't get drowned by ongoing combat SFX). The sting plays AT the moment Round State Machine signals kill-shot, BEFORE the `Engine.time_scale = 0.05` freeze takes effect, so the sting begins at full pitch then naturally pitches down with the freeze (cinematic groan effect).

**Rule 5 — Pitch-Down During Kill-Shot Freeze (Camera-System Coordination)**

When `Engine.time_scale = 0.05`, AudioStreamPlayer playback rate scales proportionally — all currently playing audio pitches DOWN to ~5% speed. This is **intentional** (per Camera/View GDD) — the cinematic "groan" is the desired effect. The Audio system requires NO special handling for this; Godot does it automatically.

**Rule 6 — Web Browser Compatibility**

- HTML5 export uses Web Audio API. All listed features (AudioStreamPlayer, AudioStreamPlayer2D, bus volumes, time-scaled pitch) work natively in modern desktop browsers (Chrome, Firefox, Edge).
- **Browser autoplay policy**: most browsers BLOCK audio playback until the user has interacted with the page (clicked, pressed a key). The first audio call after page load may silently fail. Resolution: defer the first music play to occur after the player presses any button on the title screen.

**Rule 7 — SFX Catalogue (MVP scope)**

The MVP audio catalogue is intentionally minimal — ~15-20 SFX total:

| Category | SFX | Source |
|---|---|---|
| **Combat — hit** | Mop slap, hammer thud, slingshot release, slingshot impact, bomb fuse, bomb explode | freesound.org / OpenGameArt royalty-free |
| **Combat — generic** | Weapon swing whoosh (universal) | royalty-free |
| **Pickup** | Weapon grab "shing" | royalty-free |
| **Death** | Stickman dissolve sigh (per Art Bible 2.6 dissolve mood) | royalty-free or self-recorded |
| **Round** | Pre-round chalk-circle scratch, round-start whistle, danger-zone proximity hum | royalty-free |
| **Victory** | Triumph sting (chord, ~2 seconds, plays under kill-shot freeze) | royalty-free or composed |
| **Defeat** | Disappointment trombone (cartoon "wah-wah") | royalty-free |
| **Music** | 1 looping background track per arena (V1 expands) | royalty-free / Creative Commons |

### States and Transitions

The Audio system itself is mostly stateless (per-call playback). The only stateful component is the **Music player**, which has 3 states:

| State | Description | Entry trigger | Exit trigger |
|---|---|---|---|
| **Stopped** | No music playing, ready | Game start (first frame) | `play_music(track)` called |
| **Playing** | Music looping at current bus volume | `play_music()` called | `stop_music()` or scene change |
| **Crossfading** | Volume-tweening to 0, then swapping stream, then tweening back to current | `play_music(new_track)` while in Playing | Tween completes |

SFX has no state — every call is fire-and-forget.

### Interactions with Other Systems

| Dependent System | Interface | Direction |
|---|---|---|
| **Combat / Hit Detection** | Calls `AudioBus.play_sfx_2d(weapon_hit_sound, world_position)` on every hit | Push (Combat → Audio) |
| **Weapons** | Calls `AudioBus.play_sfx_2d(weapon.swing_sound, world_position)` on every swing/fire | Push |
| **Stickman Spawning** | Calls `AudioBus.play_sfx_2d(pickup_shing, weapon_position)` when a stickman picks up a weapon | Push |
| **Round State Machine** | Calls `AudioBus.play_music(track)` on round start; calls `AudioBus.play_sting(victory_sting)` on kill-shot | Push |
| **Pre/Post-Round Screens** | Listens for `sting_completed` signal to chain animation timing | Pull (signal) |
| **Camera/View** | INDIRECT — sets `Engine.time_scale = 0.05` which Audio responds to automatically (no direct call) | None |
| **Arena / Map Loader** | Each arena scene exposes `@export var music_track: AudioStream` on its root; after `arena_loaded`, RSM reads it and calls `AudioBus.play_music(arena.music_track)` — matching the `play_music(track: AudioStream)` API below (contract aligned 2026-07-05; the earlier "String resource path" wording contradicted the API signature) | Pull (config) |
| **Main Menu (V1)** | Will call `play_music(menu_theme)` on menu enter | Future |
| **Settings/Pause Menu (V1)** | Will call `AudioServer.set_bus_volume_db(bus_idx, db)` for volume sliders | Future |

The system exposes **3 public methods** + **1 signal**:

```
AudioBus.play_sfx_2d(stream: AudioStream, world_position: Vector2) -> void
AudioBus.play_music(track: AudioStream) -> void
AudioBus.play_sting(stream: AudioStream) -> void
signal sting_completed  # emitted when victory sting finishes
```

## Formulas

The Audio system has minimal mathematical content. Two formulas matter:

### Formula 1 — Bus Volume Linear-to-dB Conversion

When V1 settings exposes a slider 0.0–1.0, it must convert to dB for `AudioServer.set_bus_volume_db()`:

```
volume_db = linear_to_db(slider_value)
         = 20 * log10(slider_value)         if slider_value > 0
         = -80                              if slider_value == 0 (effectively muted)
```

**Variables**:

| Variable | Symbol | Type | Range | Description |
|---|---|---|---|---|
| Slider value | `slider_value` | float | 0.0 – 1.0 | UI slider position (linear) |
| Volume dB | `volume_db` | float | -80 to 0 dB | Godot's bus volume_db parameter |

**Output Range**: `volume_db` ∈ [-80 dB (silent), 0 dB (full)]. Godot provides `linear_to_db()` natively, no custom math needed.

**Worked example**: slider at 0.5 → `volume_db = 20 * log10(0.5) ≈ -6.02 dB` (perceptually about half-loudness).

This formula is documented for V1 but NOT used in MVP (volumes fixed at 0 dB).

### Formula 2 — 2D Pan Auto-Calculation (Godot built-in)

`AudioStreamPlayer2D` panning is auto-calculated by Godot based on the node's `global_position` relative to the active `Camera2D`. The Audio system does NOT compute this manually — it just sets the player's position and Godot handles the rest.

The implicit formula (Godot internal):
```
pan = clamp((source.global_position.x - camera.global_position.x) / camera.viewport_width, -1, 1)
```

Documentation only — no implementation work in this system.

### Formula 3 — Pool Lookup (state machine, not math)

```
function play_pooled(stream):
    for player in pool:
        if not player.playing:
            player.position = world_position
            player.stream = stream
            player.play()
            return
    # All 8 busy → SFX dropped silently (see Edge Cases)
```

Pool size = 8 — see Tuning Knobs for rationale.

## Edge Cases

### Pool exhaustion

- **If all 8 SFX pool nodes are busy when a new SFX is requested**: the new SFX is dropped silently (no error, no log spam). Resolution: pool size 8 is comfortable for ~3-4 simultaneous combat events. If pool exhaustion is observed in playtests, increase pool size at the Tuning Knob — but DO NOT allocate AudioStreamPlayer at runtime (causes audio glitches in Godot Web export).

### Browser autoplay block

- **If `play_music()` is called before the user has interacted with the page (browser autoplay policy)**: Godot's HTML5 export delivers the call to Web Audio, but the audio is silenced until first user interaction. Resolution: defer first music call until after the title-screen "click to start" interaction. In MVP without a title screen, music starts on first key press — Round State Machine handles this trigger.

### Music track missing or fails to load

- **If the arena's music track AudioStream resource fails to load**: `AudioStreamPlayer.stream = null` and music never plays. The game continues silently. Resolution: arena scenes MUST validate their music resource exists during scene load; missing resource = warning log, NOT a crash. Default fallback: silence.

### `Engine.time_scale` paused while audio playing

- **If `get_tree().paused = true` is set while audio is playing**: `AudioStreamPlayer` stops playing in MVP (Godot default behavior — pause halts audio). Resolution: this is intentional. The pause menu (V1) should feel "muted." For the kill-shot freeze (`time_scale = 0.05`, NOT pause), audio continues but pitched-down.

### Multiple simultaneous victory stings (race)

- **If two stickmen die in the same frame and both trigger a victory sting**: Round State Machine arbitrates the winner (Camera/View GDD). Audio receives at most one `play_sting()` call per round, by contract. Resolution: enforced upstream; Audio doesn't need defensive logic.

### SFX during freeze pitch-down

- **If a new SFX is triggered DURING `Engine.time_scale = 0.05` (e.g., a residual physics impact)**: the new SFX plays at 5% pitch (pitched-down from the start). Resolution: this is acceptable — it's part of the cinematic groan. Document but no fix needed.

### Bus does not exist

- **If `AudioServer.set_bus_volume_db(bus_idx, db)` is called with an invalid bus index**: Godot logs a warning and ignores the call. Resolution: V1 Settings menu MUST validate bus existence at startup; if `Music` or `SFX` bus is missing from `default_bus_layout.tres`, log a critical error and create them at runtime as fallback.

### Browser tab unfocused

- **If the player tabs to another browser tab during play**: most browsers throttle the page's audio context (or pause it). Godot detects this and pauses the audio engine. Resolution: standard browser behavior. On focus return, music resumes from where it stopped (Web Audio API handles this).

### Concurrent music tracks (e.g., menu music overlap with gameplay music)

- **If `play_music(new_track)` is called while music is already playing**: the system enters Crossfading state — Tween volume to -80 dB, swap stream, Tween back to 0 dB. The old track is NOT abruptly cut. Total transition time: ~2 seconds (1s fade out + 1s fade in).

### Audio file too large for Web build

- **If a music track exceeds ~3 MB compressed (significant chunk of the 30 MB total Web build budget per `technical-preferences.md`)**: this is a content-budget violation, not a system bug. Resolution: during asset import, set music tracks to OGG Vorbis at lower bitrate (96-128 kbps) — quality acceptable for Web, much smaller. Document budget in Asset Standards section of art bible (when written).

## Dependencies

### Upstream (this system depends on)

**None.** Foundation-layer system.

### Downstream (systems that depend on this one)

| Dependent | Hard / Soft | Interface |
|---|---|---|
| **Combat / Hit Detection** | Hard | Calls `AudioBus.play_sfx_2d(weapon_hit_sfx, world_position)` per hit |
| **Weapons** | Hard | Calls `AudioBus.play_sfx_2d(weapon.swing_sfx, world_position)` per swing/fire |
| **Stickman Spawning** | Hard | Calls `AudioBus.play_sfx_2d(pickup_shing, weapon_position)` on weapon pickup |
| **Round State Machine** | Hard | Calls `play_music(track)` on round start; `play_sting(victory_sting)` on kill-shot; listens to `sting_completed` |
| **Pre/Post-Round Screens** | Hard | Listens to `sting_completed` to chain animation timing |
| **Camera / View** | Indirect | `Engine.time_scale` change pitches audio automatically — no direct interface |
| **Arena / Map Loader** | Hard (config) | Each arena scene specifies its music track resource path |
| **Main Menu (V1)** | Soft | Calls `play_music(menu_theme)` on enter |
| **Settings/Pause Menu (V1)** | Soft | Uses `AudioServer.set_bus_volume_db()` for volume sliders |

### Shared Resources

- **`AudioBus`** — the public API helper / autoload (location TBD in architecture phase). Wraps the pool, music player, and sting player. ALL Audio playback goes through `AudioBus.*` calls, NEVER directly through `AudioStreamPlayer.play()`.
- **SFX library** — a folder of `.ogg` / `.wav` files in `assets/audio/sfx/`. Naming convention TBD; flagged for asset standards.
- **Music library** — a folder of looped tracks in `assets/audio/music/`. One track per arena.

### Cross-system constants registered

- `audio_sfx_pool_size` = 8 (concurrent SFX limit)
- `audio_music_crossfade_duration` = 1.0 (seconds, fade out + fade in each)
- `audio_default_bus_volume_db` = 0.0 (MVP fixed; V1 player-adjustable)

## Tuning Knobs

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| **SFX pool size** | int | 8 | 4 – 16 | <4: pool exhaustion in busy combat, hits feel "missing" | >16: wasted memory; not harmful, just unnecessary |
| **Music crossfade duration** | float (s) | 1.0 | 0.3 – 3.0 | <0.3: hard cut, jarring transition | >3.0: long awkward silence between scenes |
| **Music default volume_db** | float (dB) | 0.0 (no attenuation) | -12 to 0 | <-12: music inaudible | >0: clipping/distortion |
| **SFX default volume_db** | float (dB) | 0.0 | -6 to +3 | <-6: hits feel weak | >+3: clipping on high-frequency SFX |
| **AudioStreamPlayer2D max_distance** | float (px) | 1024 (full viewport) | 512 – 2048 | <512: SFX cutoff if source far from camera (irrelevant for static camera) | >2048: full volume regardless of distance — loses 2D pan effect |
| **Bomb fuse SFX duration** | float (s) | tbd in Weapons GDD | varies per weapon | varies | varies |

**Knob interactions**:
- SFX pool size × concurrent combat events: 8 supports up to ~3-4 stickmen + projectiles overlapping. If V1 adds more weapons or features, may need to increase pool.
- Music vs SFX bus volumes interact via Master — V1 sliders should be designed so the Master slider scales the OTHER two proportionally.

**Note on per-weapon SFX volumes**: each weapon's SFX volume is owned by the **Weapons GDD** (not Audio). Audio just plays whatever stream is passed to it.

## Visual/Audio Requirements

### Audio (this is the audio GDD — this is the requirements)

The full audio catalogue and audio identity are documented above (Section "Detailed Design" Rule 7). Summary:

- **15-20 SFX** sourced royalty-free, all "cartoon physical comedy" tonality (slaps, boings, honks, comedic stings — NOT realistic combat audio)
- **1 looping music track per arena** (~30s loop, instrumental, energetic but not aggressive — matches Crayon Royale playful tone)
- **Victory sting** ~2 second triumphant chord, plays under kill-shot freeze (pitched-down by Engine.time_scale automatically)
- **Defeat reaction** comedic "wah-wah" trombone — frames defeat as silly, not punishing (per Pillar 1 / Art Bible 2.6 dissolve mood)

### Visual

This system has no visual requirements. Audio is heard, not seen.

> 📌 **Asset Spec Flag** — Audio asset list is defined here. After the Art Bible audio sections (5+) are written (or when SFX sourcing begins), run `/asset-spec system:audio` to produce the per-SFX descriptions, formats, durations, and licensing notes for the asset pipeline.

## UI Requirements

This system has **no MVP UI requirements** — Audio is invisible to the player at MVP scope (no settings sliders, no volume display).

**Future V1 UI requirements** (out of MVP scope, owned by Settings/Pause Menu GDD):
- **Master volume slider** (0.0–1.0, mapped to dB via Formula 1)
- **Music volume slider** (independent of SFX)
- **SFX volume slider** (independent of Music)
- **Mute toggle** (per bus or global)

These are documented here for traceability — when V1 design starts, the Settings/Pause Menu GDD should reference this Audio system's bus structure.

## Acceptance Criteria

### Functional

- **GIVEN** the project's `default_bus_layout.tres` is loaded, **WHEN** `AudioServer.get_bus_count()` is called, **THEN** it returns ≥3 (Master, Music, SFX). Each bus has its `bus_idx` retrievable via `AudioServer.get_bus_index(&"BusName")`.
- **GIVEN** a stickman at world position `(800, 300)` (right side of arena) and the camera at the arena center `(512, 288)`, **WHEN** `AudioBus.play_sfx_2d(hit_sfx, Vector2(800, 300))` is called, **THEN** the SFX plays panned to the right channel (verifiable in headphones).
- **GIVEN** the SFX pool has 8 nodes and 8 are currently playing, **WHEN** a 9th `play_sfx_2d()` call is made, **THEN** the call returns silently and no new SFX plays (no error, no log spam, no runtime allocation).
- **GIVEN** the player triggers a kill-shot, **WHEN** Round State Machine calls `AudioBus.play_sting(victory_sting)`, **THEN** the sting plays through a non-positional `AudioStreamPlayer` on the SFX bus, and the `sting_completed` signal is emitted exactly once when the sting's `finished` signal fires.
- **GIVEN** music is currently playing track A and `play_music(track_B)` is called, **WHEN** the crossfade Tween runs, **THEN** track A's volume Tweens to -80 dB over 1.0s, the AudioStream is swapped, and track B's volume Tweens from -80 dB back to 0 dB over 1.0s.
- **GIVEN** `Engine.time_scale = 0.05` is active (kill-shot freeze), **WHEN** existing SFX continue playing, **THEN** the audio playback pitch is automatically scaled by Godot — no Audio system intervention required.

### Performance

- **GIVEN** the game is running with the SFX pool active and up to 4 simultaneous SFX playing, **WHEN** profiled, **THEN** Audio system contributes ≤0.5ms to the frame budget on the WebGL 2 target.
- **GIVEN** the Web build is exported, **WHEN** total audio assets are measured, **THEN** music + SFX combined size is ≤5 MB compressed (within the 30 MB total Web build budget).

### Web-specific

- **GIVEN** the page has just loaded and no user interaction has occurred, **WHEN** the game tries to `play_music()`, **THEN** the call is silently deferred (or audio is muted) per browser autoplay policy. **WHEN** the player presses any key (first user interaction), **THEN** music resumes/begins normally.
- **GIVEN** the player tabs to another browser tab during play, **WHEN** they tab back, **THEN** music resumes from the position it was at on tab-out (no skipping forward, no restart from beginning).

### Visual quality / advisory

- **GIVEN** a complete kill-shot moment (freeze + sting + visual trophy), **WHEN** observed by a human reviewer with headphones, **THEN** the lead audio designer (or design lead in absence) confirms the sting "feels like a win" — passing the design test from Section "Player Fantasy". Sign-off captured in `production/qa/evidence/audio-killshot-signoff-[date].md`.

## Open Questions

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-1 | What pool size optimally serves the busiest combat moment (4 stickmen + projectiles + danger zone hum)? Is 8 enough, or do we need 12-16? | sound-designer + playtest | Soak-test during MVP playtest week 4; count concurrent SFX events at peak chaos | MVP playtest |
| OQ-2 | Where do we source the music track? Compose? Royalty-free library (e.g., Incompetech, OpenGameArt)? | game-designer | Browse libraries during pre-production week 2; pick a track that fits Crayon Royale tone | Pre-MVP |
| OQ-3 | Does the kill-shot sting work better as a single chord, or a 3-note triumphal phrase? | sound-designer | Prototype both, A/B in MVP playtest | MVP playtest |
| OQ-4 | Should the bomb fuse SFX include a rising-pitch tension effect, or stay flat? | sound-designer | Decide during Weapons GDD authoring | Weapons GDD |
| OQ-5 | What's the audio behavior on browser tab unfocus — silent silently, or a noticeable "pause" to indicate game state? | game-designer + ux-designer | Test in HTML5 prototype; document expected behavior | MVP playtest |
