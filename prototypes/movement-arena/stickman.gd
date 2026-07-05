# PROTOTYPE - NOT FOR PRODUCTION
# Question: Does the steering-force pattern produce "Stick Fight feel" + 60fps?
# Date: 2026-05-10 (revised after PhysicsBody2D rendering issue discovered)
# Addendum 2026-07-05 (ADR-0001 validation): hard speed cap REMOVED + knockback
#   displacement measurement added. Run keys 1/2/3 in main.gd to validate the
#   no-clamp decay envelope (predicted live shove ≈ J / (K + damp)).
#
# Movement GDD F1 (revised per ADR-0001) — velocity-lerp steering:
#   desired_velocity = input_vector * MOVE_SPEED
#   alpha = min(STEERING_STRENGTH * delta, 1.0)
#   linear_velocity = linear_velocity.lerp(desired_velocity, alpha)
#
# NOTE: visual is a sibling Polygon2D (NOT a child of this RigidBody2D), because
# children of PhysicsBody2D don't render in Godot 4.6.2 Compatibility on NVIDIA OpenGL
# (discovered empirically — needs proper investigation post-prototype).
# This stickman.gd syncs the visual's position to its own each _physics_process.

extends RigidBody2D

# === Movement GDD Tuning Knobs (PROVISIONAL — playtest validation) ===
@export_group("Movement (velocity-lerp)")
@export var MOVE_SPEED: float = 400.0
# Steering strength as a LERP factor (1/sec) per ADR-0001 / revised Movement F1.
# Range 5-25: 5=sluggish, 10=responsive, 15=snappy, 25=instant. GDD range 8-15.
@export var STEERING_STRENGTH: float = 10.0
# V_MAX removed 2026-07-05 (ADR-0001): no hard clamp — MOVE_SPEED is the lerp
# target = soft speed bound; knockback overspeed decays geometrically.

@export_group("Physics")
@export var INITIAL_LINEAR_DAMP: float = 6.0
@export var INITIAL_ANGULAR_DAMP: float = 4.0

@export_group("Identity")
@export var is_bot: bool = false
@export var bot_color_modulate: Color = Color(0.42, 0.68, 0.84)

# Set by main.gd at spawn — path to the visual Polygon2D (sibling of this node)
@export var visual_node_path: NodePath

# === Runtime state ===
var input_vector: Vector2 = Vector2.ZERO
var spawn_position: Vector2
var visual: Polygon2D = null


func _ready() -> void:
	print("[Stickman] _ready START name=", name, " is_bot=", is_bot)
	# Resolve the visual sibling
	if visual_node_path:
		visual = get_node_or_null(visual_node_path) as Polygon2D
	if visual == null:
		push_error("[Stickman] visual NOT found at path: %s" % visual_node_path)
		return

	# Apply RigidBody2D config
	mass = 1.0
	gravity_scale = 0.0  # CRITICAL: top-down 2D — no gravity. Default 1.0 makes body fall off-screen.
	linear_damp = INITIAL_LINEAR_DAMP
	angular_damp = INITIAL_ANGULAR_DAMP
	lock_rotation = false

	# Apply wobble shader to visual
	WobbleSprite.apply_to(visual, 1.0)

	# Player vs bot tint via modulate
	if is_bot:
		visual.modulate = bot_color_modulate
	else:
		visual.modulate = Color(0.91, 0.51, 0.60)  # Mr. Sketch Pink per Art Bible 4.3

	spawn_position = global_position
	print("[Stickman]   visual=", visual, " visible=", visual.visible, " pos=", visual.position)


func _physics_process(delta: float) -> void:
	# Sync visual to body (visual is sibling, not child, of RigidBody2D)
	if visual != null:
		visual.global_position = global_position
		visual.rotation = rotation

	# Defensive guard
	if not linear_velocity.is_finite():
		linear_velocity = Vector2.ZERO
		push_error("Stickman: non-finite velocity — reset")

	# Read input (player only)
	if not is_bot:
		input_vector = Input.get_vector(
			&"move_left", &"move_right", &"move_up", &"move_down"
		)

	# Velocity-lerp pattern (Movement F1 revised per ADR-0001).
	# Per-frame: move linear_velocity toward desired_velocity by `STEERING_STRENGTH * delta`.
	var desired_velocity := input_vector * MOVE_SPEED
	var alpha := minf(STEERING_STRENGTH * delta, 1.0)
	linear_velocity = linear_velocity.lerp(desired_velocity, alpha)

	# NO hard speed cap (ADR-0001, 2026-07-05): knockback overspeed decays
	# geometrically via lerp + damping instead of being erased in one frame.
	# Predicted live shove ≈ J / (STEERING_STRENGTH + linear_damp).

	_update_knockback_measurement()


func reset_to_spawn() -> void:
	# Freeze for one frame so physics doesn't fight the teleport
	freeze = true
	global_position = spawn_position
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	rotation = 0.0
	# Resume physics next frame
	call_deferred(&"_unfreeze")
	# Force sync visual immediately so we see the reset
	if visual != null:
		visual.global_position = spawn_position
		visual.rotation = 0.0


func _unfreeze() -> void:
	freeze = false


# Test trigger: simulate a knockback impulse (proxy for Combat-side hit)
func apply_test_knockback(impulse: Vector2) -> void:
	apply_central_impulse(impulse)
	# Start displacement measurement (ADR-0001 validation).
	# NOTE: only meaningful with WASD released — input pollutes the measurement.
	_kb_measuring = true
	_kb_start_pos = global_position
	_kb_impulse_mag = impulse.length()
	_kb_frames = 0
	if visual and visual.material:
		WobbleSprite.spike_impact(self, visual.material as ShaderMaterial)


# === Knockback displacement measurement (ADR-0001 validation, 2026-07-05) ===
# Measures shove distance after a test impulse and compares it to the F3
# prediction: displacement ≈ J / (STEERING_STRENGTH + linear_damp).
var _kb_measuring := false
var _kb_start_pos := Vector2.ZERO
var _kb_impulse_mag := 0.0
var _kb_frames := 0


func _update_knockback_measurement() -> void:
	if not _kb_measuring:
		return
	_kb_frames += 1
	# Settled, or safety timeout at 3s
	if linear_velocity.length() < 5.0 or _kb_frames > 180:
		var measured := global_position.distance_to(_kb_start_pos)
		var predicted := _kb_impulse_mag / (STEERING_STRENGTH + INITIAL_LINEAR_DAMP)
		print("[KB-TEST] J=%.0f px/s -> measured=%.0f px | predicted J/(K+damp)=%.0f px | settle=%d frames (%.2fs)" % [
			_kb_impulse_mag, measured, predicted, _kb_frames, _kb_frames / 60.0
		])
		_kb_measuring = false
