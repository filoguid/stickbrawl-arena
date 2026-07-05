# Prototype Report: Combat Vertical Slice

> **Status**: Authored 2026-07-05. Headless chain test PASS same day. Manual feel run: **PENDING**.

## Hypothesis

The first combat loop — Mocio vs 1 bot through the full designed dispatch chain
(Combat → H&D `apply_damage` → `pending_knockback` → Movement consume, on the
ADR-0001 velocity-lerp model with no hard cap) — delivers Pillar 2 ("Le Armi
Sono il Dramma"): 5-hit pacing reads as a fight, live knockback (~J/20) reads as
impact, the corpse launch (~J/6) reads as spectacle, the headshot (2.5×) rewards
aim. This is the designated validation gate for **Movement OQ-9**.

## Approach

### What we built (~1 session, autonomous)

- Baseline copied from `prototypes/movement-arena/` (arena, wobble shader,
  velocity-lerp stickman — both prior validation runs green)
- **H&D-lite** on the stickman per `health-damage.md`: `current_hp` (MAX 100),
  `apply_damage()` (headshot ×2.5, dead → silent no-op), `pending_knockback`
  accumulate → consume after the lerp (Movement Rule 3 ordering), `died` signal,
  DEAD state that skips the lerp entirely (Movement Rule 2/E4)
- **Mocio** per `weapons.md` Rule 4: 20 dmg body / 50 head, kb 700 / 1050,
  0.28s active window on 0.45s cycle, 80° fan, 90 px reach (150 center-to-center),
  torque impulse for spin, translucent arc visual on swing
- **1 chaser bot** (same Movement code, `input_vector` = toward player, stops in
  melee range, harmless) — B toggles chase, K respawns
- **Instrumentation**: `[HIT]` (n, loc, dmg, hp), `[KILL]` (hits, ttk),
  `[SHOVE]` (per-hit displacement measured vs expected — LIVE J/20, CORPSE J/6)
- **Headless auto-test** (`headless_combat_test.gd`): forces the full loop
  deterministically (spin off → 5 BODY hits exactly)

### Shortcuts taken

- Geometric arc test instead of Area2D swing hitbox (production concern)
- Bot never attacks; no pickup/drop, no other weapons, no Danger Zone, no audio
- Spin = random-sign torque impulse (production: off-center impulses ±30 px)

## Result

### Headless chain test — 2026-07-05 — PASS ✅

```
[HIT] n=1..5 loc=BODY dmg=20 kb=700 -> bot_hp 80/60/40/20/0
[KILL] hits=5  (5 × 20 = 100 = MAX_HP exactly)
[SHOVE] CORPSE J=700 -> measured=102 px | expected~117 px | settle=0.80s
[TEST] PASS — 5 body hits killed the bot; corpse launched and settled; kill counted
```

- **Damage chain end-to-end correct**: dispatch → apply_damage → knockback
  consume → died → corpse physics. Zero errors, no NaN.
- **Headshot path verified** (exploratory run, spin on): `loc=HEAD dmg=50
  kb=1050` → 4-hit kill (2 body + 2 head math checks out; head hits happened
  because the struck bot *tumbles* — the head genuinely moves through the aim ray).
- **First corpse-launch measurement ever**: **102 px for J=700** vs 117
  predicted (J/6) — ~0.87× continuous, consistent with damping discretization.
  Corpse/live differential ≈ **4×** — the death launch IS structurally the
  spectacle the design wants.
- **Emergent finding — chasing targets absorb knockback faster**: a chasing
  bot's steering fights the shove (measured 21–26 px vs ~35 standing). Design
  implication: knockback is *stronger* against idle/aiming targets and *weaker*
  against committed chasers. Reads as intention-vs-physics — worth keeping, but
  Combat/Weapons tuning should know it exists.
- Instrumentation bug found+fixed during the run: `linear_velocity` read in the
  same frame as `apply_central_impulse` doesn't reflect the impulse yet
  (physics server updates at step end) — settle checks need a ≥3-frame guard.
  **Production note**: any code reading velocity right after applying an
  impulse will see the stale value.

### Manual feel run — PENDING

| Check | Expected | Observed |
|---|---|---|
| 5-hit kill pacing at 0.45s cycle | "a fight, not a chore" | [FILL AFTER RUNNING] |
| Live knockback readability (standing bot, `[SHOVE] LIVE` ≈ 35 px @ J=700) | visible, satisfying shove | [FILL AFTER RUNNING] |
| Corpse launch spectacle (`[SHOVE] CORPSE` ≈ 100–117 px + tumble) | "tell a friend" kill | [FILL AFTER RUNNING] |
| Headshot (aim at head end, 50 dmg, 2-hit kill) | feels earned | [FILL AFTER RUNNING] |
| Chaos check (both moving, swing spam) | readable, no breakage | [FILL AFTER RUNNING] |
| A/B: committed vs mouse-tracking swing (T) | player verdict — feeds weapons.md Rule 4 | [FILL AFTER RUNNING] |
| FPS during combat | ≥ 60 | [FILL AFTER RUNNING] |

## Metrics

- Headless: 5 hits = kill (exact); corpse launch 102 px (J=700); live shove
  21–26 px chasing / ~35 px expected standing; settle 0.10–0.80s
- Editor FPS / feel metrics: [FILL AFTER RUNNING]

## Recommendation: **PENDING MANUAL RUN**

The mechanism is proven (headless PASS). The verdict — PROCEED / PIVOT on OQ-9
(is the envelope *dramatic enough*?) — requires the human feel run. Fallback if
knockback feels weak: ADR-0001 Alternative 3 (excess-preserving steering) or
Combat raises J values.

## If Proceeding

- Movement OQ-9 → RESOLVED; update Movement GDD + ADR-0001 validation criteria
- Combat + Weapons GDD reviews can proceed with empirically grounded numbers
  (J/20 live vs J/6 corpse, chase-absorption effect)
- Production implementation order: Movement + Arena core (1 sprint per
  movement-arena REPORT), then Combat dispatch + Mocio
- Add the chase-absorption effect to Combat GDD as a documented property

## If Pivoting

- Knockback too weak → excess-preserving steering variant (ADR-0001 Alt 3,
  ~0.5 session to prototype) or raise weapon J values roster-wide
- Pacing wrong → tune MOCIO_SWING_CYCLE / damage in this prototype first
  (@export'd), then propagate to weapons.md

## If Killing

N/A expected — the loop already works mechanically; kill-level failure would
mean the core fantasy (physics comedy combat) doesn't survive contact with a
real weapon, which would trigger a concept-level rethink, not a code fix.

## Lessons Learned

1. **Impulse/velocity read-back latency** (Godot): `linear_velocity` is stale in
   the frame you call `apply_central_impulse` — guard any same-frame checks.
   Affects production Combat code and future gdUnit4 tests.
2. **Chasing targets structurally absorb knockback** (steering fights the shove)
   — emergent from the lerp model; document in Combat GDD tuning notes.
3. **Corpse envelope confirmed empirically**: ~0.87× of J/6 continuous — same
   discretization family as the live 0.79× factor. Both formulas now measured.
4. **Freeze-teleport from within the physics step does not land** (the server
   overwrites it) — E11's pattern works from idle/_input only. The headless
   test had to switch from teleport-based to chase-based flow because of this.
   Production note for Stickman Spawning: spawn placement must happen outside
   the physics callback (deferred), exactly as E11 prescribes.
