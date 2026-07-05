# Prototype Report: Combat Vertical Slice

> **Status**: Authored 2026-07-05. Headless chain test PASS + manual feel run completed same day. Verdict: **PROCEED**.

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

### Manual feel run — 2026-07-05 (Godot 4.6.2 editor, RTX 4050)

| Check | Expected | Observed |
|---|---|---|
| 5-hit kill pacing at 0.45s cycle | "a fight, not a chore" | ✅ **"il ritmo è buono"** (user, explicit) |
| Live knockback readability (standing bot, `[SHOVE] LIVE` ≈ 35 px @ J=700) | visible, satisfying shove | ➖ no explicit assessment; no negative signal across multiple kills; measured 26 px on chasing bot (chase-absorption effect) |
| Corpse launch spectacle (`[SHOVE] CORPSE` ≈ 100–117 px + tumble) | "tell a friend" kill | ⚠️ **"non saprei"** (user) — INCONCLUSIVE at this fidelity. Numbers correct (102 px @ J=700, 153 px @ J=1050, both ~0.87× of J/6); but the drama depends on presentation layers deliberately absent here (SFX, VFX impact star, camera shake, death dissolve, real art). Drama sign-off deferred — see verdict. |
| Headshot (aim at head end, 50 dmg, 2-hit kill) | feels earned | ✅ user **learned to land deliberate 2-hit headshot kills** in COMMITTED mode — the aim reward works as H&D GDD intends |
| Chaos check (both moving, swing spam) | readable, no breakage | ✅ no bugs, no NaN, nothing reported broken or frustrating across all sessions |
| A/B: committed vs mouse-tracking swing (T) | player verdict — feeds weapons.md Rule 4 | ✅ **COMMITTED wins**. User data: committed → deliberate 2-hit headshot kills; tracking → body hits ("ce ne vuole di più") because the hit resolves on the first frame in-arc with the instantaneous mouse direction, diluting precision. Tracking is also perceptually invisible at 0.28s window. Variant tested and rejected with evidence. |
| FPS during combat | ≥ 60 | ✅ 120 stable throughout combat (V-Sync capped) |

## Metrics

- Headless: 5 hits = kill (exact); corpse launch 102 px (J=700); live shove
  21–26 px chasing / ~35 px expected standing; settle 0.10–0.80s
- Manual run: corpse launch 153 px @ J=1050 (third consecutive ~0.87× of J/6 —
  the corpse envelope formula is now empirically reliable); committed-mode ttk
  2.08s via 1 body + 2 head; 120 fps stable during combat
- Iteration count: 2 (instrumentation settle-guard fix; A/B toggle added
  mid-playtest on user question)

## Recommendation: **PROCEED**

The combat loop works and the pacing is validated by the player ("il ritmo è
buono"): 5-hit/2-headshot kills read as a fight, the aim reward functions as
designed (the player spontaneously learned deliberate headshot kills), the A/B
question on swing aiming is settled in favor of the GDD's committed model with
evidence, and the knockback envelopes are now measured on both sides (live
~J/20, corpse ~0.87×J/6, differential ≈4×). No bugs, no NaN, 120 fps under
combat load. The single open item — whether the corpse launch reads as
*spectacle* ("non saprei") — is a **presentation-fidelity question, not a
physics question**: at placeholder fidelity (no SFX, no impact star, no camera
shake, no death dissolve, rectangle art) the drama cannot land by construction.
The measured 4× live/corpse differential is the correct *substrate* for the
drama; the wow is Audio/VFX/Camera's job. No reason to touch the physics model
(ADR-0001 Alt 3 fallback NOT triggered).

## If Proceeding

- **Movement OQ-9 → RESOLVED (mechanism + envelope)** with an explicit residual:
  Pillar-2 drama sign-off moves to the full-round playtest once SFX (mop slap,
  body thud), impact-star VFX and camera shake exist. Track in AC-M-VQ04 /
  weapons feel ACs, not as an open physics question.
- **weapons.md Rule 4 validated**: committed swing confirmed by A/B (add
  validation note). Mouse-tracking documented as tested-and-rejected.
- Combat + Weapons GDD reviews proceed with empirically grounded numbers
  (J/20 live, ~0.87×J/6 corpse, chase-absorption effect → tuning note)
- Production implementation order: Movement + Arena core (1 sprint per
  movement-arena REPORT), then Combat dispatch + Mocio
- **Presentation note for Audio/VFX/Camera systems**: the kill moment is
  load-bearing for Pillar 2/4 — mop-slap SFX, impact star and shake should be
  prototyped early in the full-round slice to close the drama question.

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
