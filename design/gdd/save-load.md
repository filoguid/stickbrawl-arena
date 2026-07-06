# Save/Load (Browser Persistence)

> **Status**: In Design
> **Author**: Francesco Guidieri + game-designer (orchestrator)
> **Last Updated**: 2026-07-05 (schema: +match_id; total_wins semantics = MATCH wins at MATCH_END — RSM review alignment)
> **Implements Pillar**: (Indirect) supports Pillar 4 (Vittoria Che Si Sente) via persistent win counter — meta-progression for Achiever Bartle type
> **System Layer**: Foundation
> **Priority Tier**: MVP
> **Note on naming**: titled "Save/Load (LocalStorage)" in systems-index, but actual backend on HTML5 is IndexedDB via Godot's `user://` filesystem — colloquial name retained for clarity

## Overview

The **Save/Load** system is the browser-persistence layer for Stickbrawl Arena. It serializes a small JSON file (`user://save.json`) containing the player's persistent state — in MVP, just `total_wins` — and auto-saves on every meaningful event (round end, scene change, settings change). Storage backend on Web (HTML5 export) is **IndexedDB** via Godot's `user://` mapping, NOT raw browser LocalStorage; on desktop builds it writes to the OS user data directory. The system exposes a single `SaveLoad` autoload with `get(key)` / `set(key, value)` / `save()` / `load()` methods, plus a versioned schema with explicit migration logic so future V1 additions (cosmetics, coins, settings) don't invalidate existing players' data.

## Player Fantasy

### Player Engagement: Indirect

The player never sees the Save/Load system. They never click "Save," never see a "Saving..." indicator, never worry about losing progress. The system's success is invisibility — the player notices only when something breaks (win counter resets to zero between sessions, a freshly-unlocked cosmetic disappears).

### Anchor Fantasy

> **"My victories are mine. They don't go away."**

The persistent win counter is small infrastructure with outsized emotional payoff. After 20 hard-fought matches, a player who has won 7 of them sees "7 wins" on the menu and feels ownership. That number is theirs. If it ever resets (corruption, browser cleared), the trust contract is broken — and may not recover.

### Pillar Anchor

This system has no direct pillar mapping — it is pure infrastructure. But it INDIRECTLY supports:

- **Pillar 4 (Vittoria Che Si Sente)**: every win contributes to the persistent count. Knowing your victory is recorded forever (or at least until you clear browser data) deepens the emotional weight of winning a round.
- **Achiever Bartle motivation** (per game-concept Player Type Validation): the Achiever sub-type plays for the count itself. Save/Load makes the count meaningful across sessions.

### Design Test

> **"If a player closes the browser tab and comes back tomorrow, do they still have what they earned?"**

If yes — at MVP scope, the win counter is preserved — the system passes. If V1 adds cosmetics and they don't persist after a tab close, the system fails its design test. Persistence is a binary contract: it either works for everything visible to the player, or trust is broken.

## Detailed Design

### Core Rules

**Rule 1 — Storage Path & Format**

- Save file path: `user://save.json` (Godot virtual filesystem)
- On Web (HTML5): `user://` maps to **IndexedDB** (per Godot's HTML5 export)
- On Desktop: maps to OS user data dir (e.g., `%APPDATA%/Godot/app_userdata/Stickbrawl Arena/save.json` on Windows)
- Format: JSON object, UTF-8 encoded
- Pretty-printed for human readability during development; compact in release builds

**Rule 2 — MVP Save Schema**

```json
{
  "version": 1,
  "total_wins": 0,
  "match_id": 0
}
```

Two integers + one version number. ~45 bytes.

> **Schema change 2026-07-05 (reviewed)**: `match_id` added. RSM persists it at MATCH_SETUP
> (incremented per match); Weapons reads it for the rarity-seed replay determinism chain
> (Arena F4 `arena_rng_seed(round_n, match_id)` → Weapons W-F7). Bounded: one int counter,
> per the bounded-schema rule (E-case "schema retains historical data").
> **Semantics clarification (same review)**: `total_wins` counts **MATCH wins**, written by RSM
> at MATCH_END on a player match WIN — NOT per-round wins (RSM Rule 7 owns the increment).

**Rule 3 — V1 Save Schema (forward-looking, not yet active)**

```json
{
  "version": 2,
  "total_wins": 0,
  "match_id": 0,
  "total_kos": 0,
  "longest_win_streak": 0,
  "coins": 0,
  "cosmetics_unlocked": [],
  "settings": {
    "master_volume_db": 0.0,
    "music_volume_db": 0.0,
    "sfx_volume_db": 0.0
  }
}
```

V1 schema is documented now so MVP code respects future field shapes. Migration v1→v2: read v1 file → add new fields with defaults → bump version to 2 → write back.

**Rule 4 — Auto-Save Triggers**

The system auto-saves on these events:

| Trigger | Source system | Frequency |
|---|---|---|
| Match started (`match_id` bump) | Round State Machine | At MATCH_SETUP, once per match |
| Match won (`total_wins` bump) | Round State Machine | At MATCH_END, only on player match WIN |
| Round lost | Round State Machine | After each round |
| Settings changed (V1) | Settings/Pause Menu | On any slider release |
| Cosmetic unlocked (V1) | Cosmetic Unlock UI | On unlock event |
| Application quitting | NOTIFICATION_WM_CLOSE_REQUEST handler | Final save before quit |

There is NO manual save in MVP. Player never invokes saving directly.

**Rule 5 — API: Single Autoload**

The system exposes one autoload (location TBD in architecture phase) with these methods:

```
SaveLoad.get(key: String, default_value = null) -> Variant
SaveLoad.set(key: String, value) -> void  # marks dirty, schedules save
SaveLoad.save() -> bool                    # forces immediate write, returns success
SaveLoad.load() -> bool                    # forces re-read from disk, returns success
SaveLoad.reset() -> void                   # debug/dev only — wipes save
signal save_completed(success: bool)
signal load_completed(success: bool)
```

`set()` does NOT immediately write to disk. It marks the in-memory state dirty and schedules a write at the next safe point (e.g., at the next `_process` frame, or via a 0.5s debounce timer to coalesce rapid changes).

**Rule 6 — Atomicity & Crash Safety**

To prevent corruption mid-write:
1. Write to `user://save.json.tmp`
2. On successful write completion, rename `save.json.tmp` → `save.json`
3. If step 1 fails (disk full, IDB quota), keep the existing `save.json` intact

On Web, `FileAccess` operations are synchronous from the GDScript perspective (Godot's HTML5 layer abstracts the async IDB transaction). The atomicity pattern still applies — write-then-rename is supported.

**Rule 7 — Migration Logic**

On `load()`, after parsing:
1. Read `version` field
2. If `version` < CURRENT_VERSION: run migration functions in sequence (e.g., `migrate_v1_to_v2(data)`)
3. If `version` > CURRENT_VERSION: log warning, attempt to load fields anyway, mark save as "future-version" and refuse to overwrite without user confirmation
4. After all migrations, write the updated save back to disk

**Rule 8 — Default Values for Missing Keys**

Every `get(key)` call accepts a `default_value`. If the key is missing (corrupt save, fresh install, schema gap), return the default rather than crashing:

```
total_wins = SaveLoad.get("total_wins", 0)  # Returns 0 if missing
```

### States and Transitions

The Save/Load system has 4 internal states:

| State | Description | Entry trigger | Exit trigger |
|---|---|---|---|
| **Loaded** | In-memory state matches disk | App start (after successful load) | `set(key, value)` called |
| **Dirty** | In-memory state newer than disk; awaiting flush | `set()` called | Save scheduled / completed |
| **Saving** | Writing to disk (tmp → rename in progress) | Auto-save timer fires OR `save()` called | Write completes |
| **Error** | Last save attempt failed | Save throws exception | Next successful save returns to Loaded |

### Interactions with Other Systems

| Dependent System | Interface | Direction |
|---|---|---|
| **Round State Machine** | At MATCH_SETUP calls `SaveLoad.set("match_id", n)`; at MATCH_END (player match WIN only) calls `SaveLoad.set("total_wins", new_count)` — both followed by `save()` | Push (writes) |
| **Stat Tracking** | Reads `SaveLoad.get("total_wins", 0)` to display in HUD/menu | Pull (reads) |
| **Cosmetic Skins (V1)** | `SaveLoad.set("cosmetics_unlocked", array)` and `get(...)` for restore | Push + Pull |
| **Coin Economy (V1)** | `SaveLoad.set("coins", n)` after each match | Push |
| **Main Menu (V1)** | Reads stats for display: total_wins, longest streak, etc. | Pull |
| **Settings/Pause Menu (V1)** | `SaveLoad.set("settings", {...})` on slider changes; reads for restore | Push + Pull |
| **Cosmetic Unlock UI (V1)** | Reads cosmetics_unlocked to show "?" silhouettes vs. revealed | Pull |

The system does NOT call other systems — it's pure data infrastructure. Consumers pull/push from it.

## Formulas

The Save/Load system has no mathematical formulas. It is a pure data persistence layer.

### Pseudocode 1 — Auto-save Debounce

To coalesce rapid `set()` calls (e.g., 5 keys updated in one frame at round end):

```
on set(key, value):
    in_memory_data[key] = value
    if state == Loaded:
        state = Dirty
        debounce_timer.start(0.5)  # restart on each set call

on debounce_timer.timeout:
    if state == Dirty:
        save()
```

This means: 5 rapid `set()` calls produce ONE disk write 0.5s after the last call, not 5 writes. Reduces I/O on Web (IDB transactions cost).

### Pseudocode 2 — Migration Chain

```
function migrate(data):
    while data.version < CURRENT_VERSION:
        match data.version:
            1: data = migrate_v1_to_v2(data)
            2: data = migrate_v2_to_v3(data)
            ...
    return data

function migrate_v1_to_v2(data):
    data.total_kos = 0
    data.longest_win_streak = 0
    data.coins = 0
    data.cosmetics_unlocked = []
    data.settings = { master_volume_db: 0.0, music_volume_db: 0.0, sfx_volume_db: 0.0 }
    data.version = 2
    return data
```

Each migration function is purely additive (adds fields with sensible defaults). Removing or renaming fields requires careful design — see Edge Cases.

### Pseudocode 3 — Atomic Write

```
function save():
    if state == Saving:
        return  # already in progress, debounce will retry
    state = Saving
    try:
        var temp_file = FileAccess.open("user://save.json.tmp", FileAccess.WRITE)
        temp_file.store_string(JSON.stringify(in_memory_data, "  "))
        temp_file.close()

        # Atomic rename (overwrites existing save.json on most filesystems)
        DirAccess.rename_absolute("user://save.json.tmp", "user://save.json")

        state = Loaded
        emit save_completed(true)
    except:
        state = Error
        emit save_completed(false)
```

**Constants used**:
- `CURRENT_VERSION` = 1 (MVP); will increment to 2 when V1 schema lands
- Debounce duration = 0.5s

These are the only "numbers" in the system.

## Edge Cases

### Fresh install (no save file exists)

- **If `load()` is called and `user://save.json` doesn't exist**: return success with empty in-memory state. All `get(key, default)` calls return their default. First `set()` will create the file on save.

### Corrupt JSON in save file

- **If `JSON.parse_string()` returns null/error**: log a warning, keep in-memory state empty (defaults), and DO NOT auto-save (would overwrite the corrupt file). User starts fresh, but their corrupt file is preserved for forensics. Consider exposing a "reset save" action in V1 settings menu.

### Save file from a NEWER version (e.g., player downgraded the game)

- **If `data.version > CURRENT_VERSION`**: log warning, load the fields the current code knows about (new fields ignored), DO NOT save back to disk (would lose newer fields). Operate in "read-only" mode for this session.

### IDB quota exceeded (Web only)

- **If `FileAccess.open(WRITE)` fails with quota-exceeded**: emit `save_completed(false)` signal, log the error. Player continues playing in-memory; next save attempt may succeed if quota changes. Do NOT crash. V1 should expose a "clear data" UI for the player to manually free space.

### Write interrupted (browser tab closed mid-save)

- **If browser closes between writing `save.json.tmp` and the rename**: on next load, `save.json` is the previous valid version (NOT corrupt). The orphaned `save.json.tmp` is detected and cleaned up at next save. The atomic rename pattern guarantees the player's previous save survives.

### Multiple tabs running the game simultaneously

- **If the player opens the game in two browser tabs**: both tabs share the same IDB. Concurrent writes can race. **MVP behavior**: undefined (last write wins). Mitigation note in Open Questions for V1: add a "tab lock" mechanism (a timestamp written every few seconds; second tab refuses to save if a recent timestamp exists).

### Browser cleared user data ("Clear cookies and data")

- **If the player clears browser data**: IDB is wiped. Save file gone forever. Player starts at total_wins=0. No recovery possible without cloud sync (out of scope for entire project — Stickbrawl is intentionally local-only).

### Migration function throws an error

- **If `migrate_v1_to_v2(data)` throws (e.g., reading a malformed v1 field)**: log critical error, fall back to defaults (treat as fresh install), emit `load_completed(false)`. The player's old save is renamed to `user://save.json.broken` for forensics.

### `set()` called before `load()` completes

- **At app start, if a system calls `SaveLoad.set("total_wins", 1)` before `load()` has finished**: the value is queued. `load()` MUST complete before any `set()` takes effect — enforce this with a `is_ready` flag and a queue. In practice, `load()` is called in the autoload's `_ready()` synchronously, and dependent systems' `_ready()` runs after autoloads, so this race is unlikely. Document the contract.

### Application crash before debounce timer fires

- **If the app crashes 0.3s after a `set()` call (debounce timer = 0.5s, so save hasn't fired)**: the in-memory change is lost. Mitigation: critical events (round won) bypass the debounce by calling `save()` directly. Less-critical events (settings slider) tolerate the 0.5s debounce risk.

### Schema migration data loss

- **If a future V2→V3 migration needs to RENAME a field (e.g., `coins` → `currency`)**: old code referencing `coins` would break after migration. Resolution: migrations are additive only in MVP/V1; renames require a deprecation cycle (V2 reads BOTH names, V3 reads only the new name). Document as a constraint.

### Save file size grows unbounded

- **If the schema accidentally retains historical data (e.g., a list of every match's results)**: file grows over time, eventually hitting IDB quota. Resolution: schema must be **bounded** — total_wins is a counter (1 int), not a log of every win. NEVER store a per-event history without a cap. Flag for review on every schema change.

## Dependencies

### Upstream (this system depends on)

**None.** Foundation-layer system. No upstream dependencies.

### Downstream (systems that depend on this one)

| Dependent | Hard / Soft | Interface | Tier |
|---|---|---|---|
| **Round State Machine** | Hard | `set("match_id", n)` at MATCH_SETUP; `set("total_wins", n)` at MATCH_END on player match WIN | MVP |
| **Stat Tracking (minimal)** | Hard | `get("total_wins", 0)` to display | MVP |
| **Cosmetic Skins** | Hard | `set/get("cosmetics_unlocked", array)` | V1 |
| **Coin Economy** | Hard | `set/get("coins", n)` | V1 |
| **Main Menu** | Soft | Reads stats for display | V1 |
| **Settings/Pause Menu** | Hard | `set/get("settings", {...})` | V1 |
| **Cosmetic Unlock UI** | Hard | Reads cosmetics_unlocked to render gallery | V1 (Full Vision) |

**8 dependents in total** (across MVP + V1). This is a **bottleneck system** — bugs here propagate everywhere persistence touches.

### Shared Resources

- **`SaveLoad`** autoload — single global instance, accessible from any script as `SaveLoad.get(...)` etc.
- **`user://save.json`** — the file (and on Web, the IDB record)

### Cross-system constants registered

- `save_file_version_mvp` = 1 (current MVP schema version)
- `save_file_version_v1` = 2 (planned V1 schema version, not yet active)
- `save_debounce_duration` = 0.5 (seconds)
- `save_file_path` = `user://save.json`

### Bidirectional consistency note

This GDD lists itself as a dependency for 8 systems. When those systems' GDDs are written, each must list `Save/Load` in their "Depends on" section. /consistency-check should verify this bidirectionality.

## Tuning Knobs

| Knob | Type | Default | Safe Range | What changes if too low | What changes if too high |
|---|---|---|---|---|---|
| **Debounce duration** | float (s) | 0.5 | 0.1 – 2.0 | <0.1: many small writes per second on rapid `set()`, IDB transaction overhead | >2.0: too long a window for crash to lose data |
| **Auto-save on quit** | bool | true | true / false | If false: closing the tab loses unsaved changes (silent data loss for the player) | If true (recommended): final save attempt fires on `NOTIFICATION_WM_CLOSE_REQUEST` |
| **Pretty-print JSON** | bool | true (debug), false (release) | true / false | If true in release: file ~30% larger, marginally slower writes (irrelevant at MVP scale) | Debug-mode pretty-print is essential for hand-inspecting saves |
| **Backup count** | int | 0 (MVP) | 0 – 5 (V1+) | If 0: no backups, single corrupt save = permanent loss | If 5: keeps 5 rotating backups (`save.bak.0` through `save.bak.4`); V1 polish |

**Knob interactions**:
- Debounce duration directly affects crash-safety. Critical events should bypass the debounce by calling `save()` directly (round wins ARE critical; settings slider movement is NOT).
- Backup count is V1+ — defer until cosmetics make data loss truly painful.

## Visual/Audio Requirements

This system has **no visual or audio requirements**. Save/Load is invisible to the player — there is no "Saving..." indicator, no auto-save icon, no sound effect on save.

**Negative requirements**:
- NO "Saving..." spinner. The system is fast enough (<50ms) that any indicator would create noise rather than reassurance.
- NO save/load sound effect. Save is a background operation; sound would draw attention to a process the player should never notice.

**Future V1 considerations**:
- A "Settings → Reset Save" button (Settings menu) may need a confirmation dialog ("Are you sure? This deletes all your stats."). UI requirement owned by Settings/Pause Menu GDD.

## UI Requirements

This system has **no MVP UI requirements**.

**Future V1 UI requirements** (out of scope here, owned by Settings/Pause Menu GDD):
- **"Reset save" button** with confirmation dialog
- **(Maybe) "Save error" toast notification** if a write fails (V1 polish — only if observed in playtests)
- **(V2+) Cloud sync UI** if the project ever pivots to multi-device persistence — currently out of scope per game-concept anti-pillars.

## Acceptance Criteria

### Functional

- **GIVEN** a fresh install with no `user://save.json` file, **WHEN** the game starts and `SaveLoad.load()` is called, **THEN** `load_completed(true)` is emitted, in-memory state is empty, and `SaveLoad.get("total_wins", 0)` returns `0`.
- **GIVEN** a fresh install, **WHEN** the player wins their first MATCH and Round State Machine calls `SaveLoad.set("total_wins", 1)` at MATCH_END, **THEN** within 0.5s a write to `user://save.json` occurs, and reloading the page produces `SaveLoad.get("total_wins", 0) == 1`.
- **GIVEN** an existing save file with `{"version": 1, "total_wins": 5}`, **WHEN** the game loads, **THEN** in-memory state has total_wins=5 and the save file is NOT modified (idempotent load).
- **GIVEN** an existing save file with `{"version": 1, "total_wins": 5}` and the code has been upgraded to CURRENT_VERSION=2, **WHEN** the game loads, **THEN** the v1→v2 migration runs, in-memory state has all V2 fields with sensible defaults, AND the save file is rewritten with `version: 2` and the original `total_wins: 5` preserved.
- **GIVEN** the player rapidly calls `SaveLoad.set("k1", 1); SaveLoad.set("k2", 2); SaveLoad.set("k3", 3)` in one frame, **WHEN** 0.5s passes, **THEN** EXACTLY ONE write to `user://save.json` occurs containing all three updated values (debounce coalesced).
- **GIVEN** the in-memory state is dirty and a save is in progress, **WHEN** the player closes the browser tab during the write, **THEN** on next load: either (a) `save.json` is the previous valid version (rename did not complete) or (b) `save.json` is the new version (rename completed). Never partial / corrupt.
- **GIVEN** the save file contains `{"version": 99, "total_wins": 100}` (future schema), **WHEN** the game loads, **THEN** load completes with a warning logged, `total_wins=100` is read, and NO save is written back (read-only mode).

### Performance

- **GIVEN** the save file is 10 KB or less, **WHEN** `save()` is called on the WebGL 2 target, **THEN** the operation completes in <50ms (acceptable for an event-driven save). No `_process` frame contributions.
- **GIVEN** the in-memory cache, **WHEN** `get()` is called any number of times, **THEN** the operation is O(1) and contributes <0.01ms per call (no disk read; disk is only touched in load/save).

### Data integrity

- **GIVEN** a save file is written and re-read 100 times in succession, **WHEN** the values are compared after each cycle, **THEN** all values match exactly (no precision drift, no encoding corruption).
- **GIVEN** a corrupt save file (truncated JSON, e.g. `{"versi`), **WHEN** the game loads, **THEN** the system logs an error, falls back to defaults, does NOT overwrite the corrupt file (preserves it for forensics), and the player can play (with empty stats).

### Web-specific

- **GIVEN** the HTML5 build is loaded in Chrome, **WHEN** `SaveLoad.save()` is called, **THEN** the IndexedDB transaction completes successfully without browser console errors.
- **GIVEN** the player closes the browser tab between rounds, **WHEN** they return to the game URL hours later, **THEN** their `total_wins` count is preserved (verified via menu display, see Stat Tracking GDD).

## Open Questions

| # | Question | Owner | How to resolve | Target |
|---|---|---|---|---|
| OQ-1 | Multi-tab race condition: if player opens game in 2 tabs, both write to same IDB. Last-write-wins is acceptable for MVP, but cosmetic unlocks could be lost. | game-designer + technical-artist | Test in MVP playtest week. If observed, add tab-lock with timestamp heartbeat in V1. | V1 design |
| OQ-2 | IDB quota recovery: what happens if the player's browser is at quota and our save fails? Currently we silently fail the save. Do we need a player-facing error? | ux-designer | A/B test: silent fail vs. error toast. Likely V1 only since quota issues are rare for ~100 byte saves. | V1 design |
| OQ-3 | Migration testing: how do we verify each migration function (v1→v2, etc.) on representative real saves? | qa-lead | Create a test fixture set: known saves at each schema version + automated migration tests in unit suite. | V1 (when v2 schema lands) |
| OQ-4 | Should we expose a "Export save" / "Import save" feature for power users / debugging? | game-designer | V1+ polish only. Useful for testing but adds attack surface. | V1+ |
| OQ-5 | If `total_wins` overflows (player hits 2^31)... do we care? At 1 match/min, that's ~4000 years of play. Fine. | n/a | Resolved: not a real concern. | n/a |
