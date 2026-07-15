# PROTOTYPE - NOT FOR PRODUCTION
# Question: Does a full round -- 4 stickmen, 4 weapons, danger zone, round/match
#   lifecycle -- hold 60fps and deliver the pillars? G7: does the kill read as
#   spectacle? G8: is knockback legible in a 4-stickman melee?
# Date: 2026-07-14
#
# Weapon constants + PURE math helpers per design/gdd/weapons.md. No gameplay
# logic lives here -- main.gd ("Combat"), stickman.gd, projectile.gd, bomb.gd
# and banana_floor.gd consume these. Numbers are copied verbatim from the GDD
# (W-F1, F2, F3, F7) -- see main.gd header for any deliberate deviations.

class_name Weapons extends RefCounted

# === Weapon type IDs (plain ints -- simplest cross-script reference) ===
const NONE := -1
const MOCIO := 0
const SLINGSHOT := 1
const BOMB := 2
const BANANA := 3

static func name_of(t: int) -> String:
	match t:
		MOCIO: return "Mocio"
		SLINGSHOT: return "Slingshot"
		BOMB: return "Bomb"
		BANANA: return "Banana"
		_: return "-"


# === Mocio -- weapons.md Rule 4 / W-F1 ===
const MOCIO_DAMAGE := 20
const MOCIO_KNOCKBACK := 700.0
const MOCIO_KNOCKBACK_HEAD := 1050.0
const MOCIO_SWING_DURATION := 0.28
const MOCIO_SWING_CYCLE := 0.45
const MOCIO_ARC_HALF_DEG := 40.0
const MOCIO_REACH_CENTER := 150.0
const MOCIO_SPIN_TORQUE := 6000.0
const HEAD_LOCAL_OFFSET := Vector2(0, -30)
const HEAD_AIM_RADIUS := 20.0

# === Slingshot -- Rule 5 / W-F1 ===
const SLING_DAMAGE := 25
const SLING_KNOCKBACK := 900.0
const SLING_PROJECTILE_SPEED := 550.0
const SLING_MAX_DISTANCE := 900.0
const SLING_AMMO_MAX := 3
const SLING_RELOAD_TIME := 0.8
const SLING_AIM_MOVE_MULT := 0.5
const SLING_AIM_MAX_HOLD := 1.5

# === Bomb -- Rule 6 / W-F1 ===
const BOMB_D_MAX := 100
const BOMB_D_MIN := 20
const BOMB_K_MAX := 2400.0
const BOMB_K_MIN := 600.0
const BOMB_RADIUS := 160.0
const BOMB_FUSE_DELAY := 1.2
const BOMB_THROW_SPEED := 480.0
const BOMB_MAX_THROW_DISTANCE := 480.0

# === Banana -- Rule 7 / W-F1 ===
const BANANA_DIRECT_DAMAGE := 3
const BANANA_DIRECT_KNOCKBACK := 1600.0
const BANANA_THROW_SPEED := 400.0
const BANANA_MAX_DISTANCE := 640.0
const BANANA_PEEL_RADIUS := 30.0
const BANANA_PEEL_LIFETIME := 3.5
const BANANA_PEEL_ARM_DELAY := 0.3
const BANANA_SLIP_KNOCKBACK := 1200.0

const HEAD_KNOCKBACK_SCALAR := 1.5  # Combat F4 -- global scalar, all weapons


# === Formula F2/F3 -- AOE linear falloff (Bomb), combat-hit-detection.md Rule 5 ===
static func aoe_damage(dist: float, radius: float) -> int:
	var t: float = clampf(dist / radius, 0.0, 1.0)
	return int(round(lerpf(BOMB_D_MAX, BOMB_D_MIN, t)))


static func aoe_knockback(dist: float, radius: float) -> float:
	var t: float = clampf(dist / radius, 0.0, 1.0)
	return lerpf(BOMB_K_MAX, BOMB_K_MIN, t)


# === Formula W-F7 -- Rarity-weighted ring assignment ===
# seed = match_id*31 + round_n + 12345 (verbatim, worked-example-verified against
# the GDD: match_id=42, round_n=0 -> seed=13647).
static func roll_ring_types(match_id: int, round_n: int, ring_count: int = 4) -> Array:
	var seed_val: int = match_id * 31 + round_n + 12345
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var result: Array = []
	var mocio_count := 0
	for i in range(ring_count):
		var roll: float = rng.randf()
		var t: int
		if roll < 0.50:
			t = MOCIO
		elif roll < 0.675:
			t = SLINGSHOT
		elif roll < 0.85:
			t = BANANA
		else:
			t = BOMB
		if t == MOCIO:
			mocio_count += 1
		result.append(t)

	if mocio_count == 0:
		# Override lowest-weighted present: Bomb > Slingshot > Banana (W-F7).
		var replace_idx := -1
		for i in range(result.size()):
			if result[i] == BOMB:
				replace_idx = i
				break
		if replace_idx == -1:
			for i in range(result.size()):
				if result[i] == SLINGSHOT:
					replace_idx = i
					break
		if replace_idx == -1:
			for i in range(result.size()):
				if result[i] == BANANA:
					replace_idx = i
					break
		if replace_idx == -1:
			replace_idx = 0  # defensive -- unreachable with 4 rolls from {MOCIO,SLING,BAN,BOMB}
		result[replace_idx] = MOCIO
	return result


static func halo_color(t: int) -> Color:
	match t:
		MOCIO: return Color(0.91, 0.89, 0.85, 0.55)              # Chalk White
		SLINGSHOT: return Color(0.42, 0.68, 0.84, 0.6)           # Sky Blue
		BANANA: return Color(0.42, 0.68, 0.84, 0.6)              # Sky Blue (same tier)
		BOMB: return Color(0.48, 0.37, 0.65, 0.65)               # Deep Purple
		_: return Color(1, 1, 1, 0.5)
