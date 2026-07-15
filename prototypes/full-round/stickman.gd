# PROTOTYPE - NOT FOR PRODUCTION
# Question: Does a full round -- 4 stickmen, 4 weapons, danger zone, round/match
#   lifecycle -- hold 60fps and deliver the pillars? G7: does the kill read as
#   spectacle? G8: is knockback legible in a 4-stickman melee?
# Date: 2026-07-14
#
# Baseline copied from prototypes/combat-vertical-slice/stickman.gd (validated
# 2026-07-05: ADR-0001 velocity-lerp model, H&D-lite apply_damage/pending_knockback,
# DEAD state skips lerp). Extended for full-round with:
#   - weapon_type / weapon_ammo (held weapon identity -- logical state only, see
#     main.gd header for the "no persistent held-weapon node" deviation)
#   - per-weapon runtime fields (Mocio swing, Slingshot aim/reload) so 4 stickmen
#     can each swing/aim/reload independently (baseline only had 1 attacker)
#   - apply_external_impulse(impulse) -- the 1-arg dead-only / banana-slip-only
#     direct impulse path (Combat/Weapons contract: NEVER used for live damage
#     knockback, which stays exclusively in pending_knockback via apply_damage)
#   - round_reset() / request_unfreeze() -- RSM-driven per-round respawn using
#     the freeze-teleport pattern (E11), WITHOUT auto-unfreezing (round_reset
#     leaves the body frozen; the caller unfreezes later at FIGHTING entry)
#   - zone_dot_accum -- fractional accumulator for the 5 HP/s danger-zone DoT
#     (an int apply_damage call every physics frame would round to 0 forever)

extends RigidBody2D

signal died(victim, killer)

enum State { ACTIVE, DEAD }

# === Movement GDD Tuning Knobs (prototype-validated 2026-07-05) ===
@export_group("Movement (velocity-lerp)")
@export var MOVE_SPEED: float = 400.0
@export var STEERING_STRENGTH: float = 10.0  # lerp rate 1/s (ADR-0001, GDD range 8-15)

@export_group("Physics")
@export var INITIAL_LINEAR_DAMP: float = 6.0
@export var INITIAL_ANGULAR_DAMP: float = 4.0

# === H&D-lite (per design/gdd/health-damage.md) ===
@export_group("Health")
@export var MAX_HP: int = 100
const HEADSHOT_MULTIPLIER := 2.5

@export_group("Identity")
@export var is_bot: bool = false
@export var bot_color_modulate: Color = Color(0.42, 0.68, 0.84)
@export var visual_node_path: NodePath
@export var display_name: String = "Stickman"
@export var stickman_index: int = 0  # 0 = player, 1-3 = bots (RSM canonical index)

# === Runtime state ===
var state: int = State.ACTIVE
var current_hp: int = 100
var pending_knockback: Vector2 = Vector2.ZERO
var input_vector: Vector2 = Vector2.ZERO
var spawn_position: Vector2
var visual: Polygon2D = null
var base_modulate: Color = Color.WHITE

# === Weapon identity (logical state only -- see main.gd deviation note) ===
var weapon_type: int = Weapons.NONE
var weapon_ammo: int = 0                 # Slingshot only
var pickup_immune_until_ms: int = 0      # 0.5s post-pickup immunity (weapons.md Rule 2)

# Uniform input interface -- filled every physics frame by main.gd, either from
# real Input (player) or Bot AI (bots). Same code path for both (Movement Rule 8).
var attack_just_pressed: bool = false
var attack_held: bool = false
var attack_just_released: bool = false
var aim_direction: Vector2 = Vector2.RIGHT
var ai_target_distance: float = 480.0  # bots: distance-to-target used for Bomb's throw-distance clamp

# --- Mocio runtime (per-attacker; baseline had this as a single global in main.gd) ---
var mocio_cooldown: float = 0.0
var mocio_swing_active: bool = false
var mocio_swing_time_left: float = 0.0
var mocio_swing_dir: Vector2 = Vector2.RIGHT
var mocio_hit_this_swing: Dictionary = {}

# --- Slingshot runtime ---
var slingshot_aiming: bool = false
var slingshot_aim_time: float = 0.0
var slingshot_reload_timer: float = 0.0

# --- Danger zone DoT accumulator (fractional HP/s -> integer apply_damage) ---
var zone_dot_accum: float = 0.0


func _ready() -> void:
	if visual_node_path:
		visual = get_node_or_null(visual_node_path) as Polygon2D
	if visual == null:
		push_error("[Stickman] visual NOT found at path: %s" % visual_node_path)
		return

	mass = 1.0
	gravity_scale = 0.0  # top-down 2D (Movement Rule 1, Locked)
	linear_damp = INITIAL_LINEAR_DAMP
	angular_damp = INITIAL_ANGULAR_DAMP
	lock_rotation = false
	current_hp = MAX_HP

	WobbleSprite.apply_to(visual, 1.0)
	if is_bot:
		base_modulate = bot_color_modulate
	else:
		base_modulate = Color(0.91, 0.51, 0.60)  # Mr. Sketch Pink #E8829A per Art Bible 4.3
	visual.modulate = base_modulate
	spawn_position = global_position


func _physics_process(delta: float) -> void:
	# Sync visual to body (visual is sibling -- pattern inherited from movement-arena)
	if visual != null:
		visual.global_position = global_position
		visual.rotation = rotation

	# Defensive guard (Movement E6)
	if not linear_velocity.is_finite():
		linear_velocity = Vector2.ZERO
		push_error("Stickman: non-finite velocity -- reset")

	if state == State.ACTIVE:
		# Slingshot aim movement penalty (weapons.md Rule 5): 50% MOVE_SPEED while aiming.
		var speed_mult := Weapons.SLING_AIM_MOVE_MULT if (weapon_type == Weapons.SLINGSHOT and slingshot_aiming) else 1.0
		var desired_velocity := input_vector * MOVE_SPEED * speed_mult
		var alpha := minf(STEERING_STRENGTH * delta, 1.0)
		linear_velocity = linear_velocity.lerp(desired_velocity, alpha)

	# Knockback consume AFTER the lerp (Movement Rule 3 ordering), UNCONDITIONALLY
	# (runs in both ACTIVE and DEAD -- a corpse must still receive its launch impulse).
	if pending_knockback != Vector2.ZERO:
		apply_central_impulse(pending_knockback)
		pending_knockback = Vector2.ZERO

	_update_shove_measurement()


# === H&D-lite: the ONLY way to deal HP damage (health-damage.md) ===
# Dead target or non-positive damage -> silently ignored (H&D edge cases).
func apply_damage(base_damage: int, hit_location: StringName, knockback: Vector2, killer: Node = null) -> Dictionary:
	if state == State.DEAD or base_damage <= 0:
		return {"final_damage": 0, "was_headshot": false, "was_lethal": false, "hp_after": current_hp}

	var was_headshot := hit_location == &"HEAD"
	var final_damage := int(round(base_damage * (HEADSHOT_MULTIPLIER if was_headshot else 1.0)))
	current_hp = clampi(current_hp - final_damage, 0, MAX_HP)

	# Accumulate knockback BEFORE the death check: the killing blow's impulse
	# launches the corpse (DEAD skips the lerp -> J/6 envelope, the spectacle).
	pending_knockback += knockback

	# Combat contract: wobble impact spike on the struck stickman
	if visual and visual.material:
		WobbleSprite.spike_impact(self, visual.material as ShaderMaterial)
	_flash_hp_tint()

	var was_lethal := current_hp == 0
	if was_lethal:
		_die(killer)
	_start_shove_measurement(knockback.length())
	return {"final_damage": final_damage, "was_headshot": was_headshot, "was_lethal": was_lethal, "hp_after": current_hp}


# === Dead-only / banana-slip-only direct impulse path (Weapons Rule 6/7, Combat
# Rule 5, Movement Rule 10 Option C hybrid). NEVER used for live damage knockback
# -- that stays exclusively in apply_damage's pending_knockback. No HP change, no
# wobble spike (banana slip is "slapstick, not drama" per weapons.md Rule 7). ===
func apply_external_impulse(impulse: Vector2) -> void:
	pending_knockback += impulse
	_start_shove_measurement(impulse.length())


func _die(killer: Node) -> void:
	state = State.DEAD
	input_vector = Vector2.ZERO
	mocio_swing_active = false
	slingshot_aiming = false
	# Velocity/angular preserved (Movement AC-M-D05); physics keeps simulating.
	if visual:
		visual.modulate = base_modulate.darkened(0.45)
		visual.modulate.a = 0.8
	died.emit(self, killer)


func is_alive() -> bool:
	return state == State.ACTIVE


# === RSM-driven per-round respawn (freeze-teleport pattern, E11) ===
# Leaves the body FROZEN -- the caller (main.gd RSM) unfreezes later via
# request_unfreeze() at FIGHTING entry. Different from combat-vertical-slice's
# respawn()/reset_to_spawn(), which unfroze immediately (single-encounter reset).
func round_reset(spawn_pos: Vector2) -> void:
	freeze = true
	global_position = spawn_pos
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	rotation = 0.0
	current_hp = MAX_HP
	pending_knockback = Vector2.ZERO
	state = State.ACTIVE
	weapon_type = Weapons.NONE
	weapon_ammo = 0
	pickup_immune_until_ms = 0
	mocio_cooldown = 0.0
	mocio_swing_active = false
	mocio_swing_time_left = 0.0
	mocio_hit_this_swing.clear()
	slingshot_aiming = false
	slingshot_aim_time = 0.0
	slingshot_reload_timer = 0.0
	zone_dot_accum = 0.0
	input_vector = Vector2.ZERO
	attack_just_pressed = false
	attack_held = false
	attack_just_released = false
	if visual:
		visual.modulate = base_modulate
		visual.global_position = spawn_pos
		visual.rotation = 0.0


func request_unfreeze() -> void:
	call_deferred(&"_unfreeze")


func _unfreeze() -> void:
	freeze = false


# Hit feedback: brief darken proportional to missing HP (placeholder for the
# H&D HP-state color states)
func _flash_hp_tint() -> void:
	if visual == null or state == State.DEAD:
		return
	var t := 1.0 - float(current_hp) / float(MAX_HP)
	visual.modulate = base_modulate.lerp(Color(0.85, 0.25, 0.25), t * 0.5)


# === Shove displacement measurement (inherited from combat-vertical-slice) ===
var _shove_measuring := false
var _shove_start_pos := Vector2.ZERO
var _shove_j := 0.0
var _shove_frames := 0
var _shove_state_at_hit: int = State.ACTIVE


func _start_shove_measurement(j: float) -> void:
	_shove_measuring = true
	_shove_start_pos = global_position
	_shove_j = j
	_shove_frames = 0
	_shove_state_at_hit = state


func _update_shove_measurement() -> void:
	if not _shove_measuring:
		return
	_shove_frames += 1
	# Guard: linear_velocity read in the same frame as apply_central_impulse does
	# not reflect the impulse yet (physics server updates at step end) -- wait 3
	# frames before the settle check or the measurement closes at 0 px.
	if _shove_frames < 3:
		return
	if linear_velocity.length() < 5.0 or _shove_frames > 300:
		var measured := global_position.distance_to(_shove_start_pos)
		var who := "CORPSE" if _shove_state_at_hit == State.DEAD else "LIVE"
		var divisor := INITIAL_LINEAR_DAMP if _shove_state_at_hit == State.DEAD else 20.0
		print("[SHOVE] %s %s J=%.0f -> measured=%.0f px | expected~%.0f px | settle=%.2fs" % [
			name, who, _shove_j, measured, _shove_j / divisor, _shove_frames / 60.0
		])
		_shove_measuring = false
