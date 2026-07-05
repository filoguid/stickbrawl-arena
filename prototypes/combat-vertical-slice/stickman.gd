# PROTOTYPE - NOT FOR PRODUCTION
# Question: Does the first combat loop (Mocio vs 1 bot) deliver Pillar 2 —
#   weapons as drama? (5-hit pacing, J/20 live shove readability, corpse launch)
# Date: 2026-07-05
#
# Baseline copied from prototypes/movement-arena/stickman.gd (validated 2026-07-05:
# ADR-0001 velocity-lerp model, no hard cap) + H&D-lite per health-damage.md:
# current_hp / apply_damage() / pending_knockback accumulate->consume / died signal /
# DEAD state (lerp skipped entirely — Movement Rule 2/E4).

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

# === Runtime state ===
var state: int = State.ACTIVE
var current_hp: int = 100
var pending_knockback: Vector2 = Vector2.ZERO
var input_vector: Vector2 = Vector2.ZERO
var spawn_position: Vector2
var visual: Polygon2D = null
var base_modulate: Color = Color.WHITE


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
		base_modulate = Color(0.91, 0.51, 0.60)  # Mr. Sketch Pink per Art Bible 4.3
	visual.modulate = base_modulate
	spawn_position = global_position


func _physics_process(delta: float) -> void:
	# Sync visual to body (visual is sibling — pattern inherited from movement-arena)
	if visual != null:
		visual.global_position = global_position
		visual.rotation = rotation

	# Defensive guard (Movement E6)
	if not linear_velocity.is_finite():
		linear_velocity = Vector2.ZERO
		push_error("Stickman: non-finite velocity — reset")

	if state == State.ACTIVE:
		if not is_bot:
			input_vector = Input.get_vector(
				&"move_left", &"move_right", &"move_up", &"move_down"
			)
		# Velocity-lerp steering (Movement F1 rev. ADR-0001). Skipped ENTIRELY in
		# DEAD — a corpse must not brake itself (Movement Rule 2/E4).
		var desired_velocity := input_vector * MOVE_SPEED
		var alpha := minf(STEERING_STRENGTH * delta, 1.0)
		linear_velocity = linear_velocity.lerp(desired_velocity, alpha)

	# Knockback consume AFTER the lerp (Movement Rule 3 ordering — the impulse
	# must land un-attenuated on its first frame)
	if pending_knockback != Vector2.ZERO:
		apply_central_impulse(pending_knockback)
		pending_knockback = Vector2.ZERO

	_update_shove_measurement()


# === H&D-lite: the ONLY way to deal damage (health-damage.md) ===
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
	# Start measuring AFTER the death check so the killing blow is recorded as
	# CORPSE (the launch happens with the lerp already off).
	_start_shove_measurement(knockback.length())
	return {"final_damage": final_damage, "was_headshot": was_headshot, "was_lethal": was_lethal, "hp_after": current_hp}


func _die(killer: Node) -> void:
	state = State.DEAD
	input_vector = Vector2.ZERO
	# Velocity/angular preserved (Movement AC-M-D05); physics keeps simulating.
	if visual:
		visual.modulate = base_modulate.darkened(0.45)
		visual.modulate.a = 0.8
	died.emit(self, killer)


func respawn() -> void:
	current_hp = MAX_HP
	pending_knockback = Vector2.ZERO
	state = State.ACTIVE
	if visual:
		visual.modulate = base_modulate
	reset_to_spawn()


# Hit feedback: brief darken proportional to missing HP (placeholder for the
# H&D HP-state color states — enough to read damage without a per-bot HP bar)
func _flash_hp_tint() -> void:
	if visual == null or state == State.DEAD:
		return
	var t := 1.0 - float(current_hp) / float(MAX_HP)
	visual.modulate = base_modulate.lerp(Color(0.85, 0.25, 0.25), t * 0.5)


func reset_to_spawn() -> void:
	# Freeze-teleport pattern (Movement E11)
	freeze = true
	global_position = spawn_position
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	rotation = 0.0
	call_deferred(&"_unfreeze")
	if visual != null:
		visual.global_position = spawn_position
		visual.rotation = 0.0


func _unfreeze() -> void:
	freeze = false


# Debug self-knockback (SPACE feel test, inherited from movement-arena)
func apply_test_knockback(impulse: Vector2) -> void:
	pending_knockback += impulse
	_start_shove_measurement(impulse.length())
	if visual and visual.material:
		WobbleSprite.spike_impact(self, visual.material as ShaderMaterial)


# === Shove displacement measurement (OQ-9 evidence) ===
# Live target expected ~J/20 (measured 2026-07-05); corpse expected ~J/6 (never
# measured before this prototype — DEAD state did not exist in movement-arena).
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
	# not reflect the impulse yet (physics server updates at step end) — wait 3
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
