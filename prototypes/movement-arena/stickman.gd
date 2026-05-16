# PROTOTYPE - NOT FOR PRODUCTION
# Question: Does the steering-force pattern produce "Stick Fight feel" + 60fps?
# Date: 2026-05-10 (revised after PhysicsBody2D rendering issue discovered)
#
# Movement GDD Section C Rule 2 steering-force pattern:
#   desired_velocity = input_vector * MOVE_SPEED
#   steering = (desired_velocity - linear_velocity) * STEERING_STRENGTH
#   apply_central_force(steering)
#
# NOTE: visual is a sibling Polygon2D (NOT a child of this RigidBody2D), because
# children of PhysicsBody2D don't render in Godot 4.6.2 Compatibility on NVIDIA OpenGL
# (discovered empirically — needs proper investigation post-prototype).
# This stickman.gd syncs the visual's position to its own each _physics_process.

extends RigidBody2D

# === Movement GDD Tuning Knobs (PROVISIONAL — playtest validation) ===
@export_group("Movement (steering-force)")
@export var MOVE_SPEED: float = 400.0
# Steering strength as a LERP factor (1/sec). The GDD's 700 was for apply_central_force
# semantics that produced uncontrolled overshoot — using direct velocity lerp instead.
# Range 5-25: 5=sluggish, 10=responsive, 15=snappy, 25=instant.
@export var STEERING_STRENGTH: float = 10.0
@export var V_MAX: float = 400.0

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

	# Velocity-lerp pattern (revised from Movement F1 apply_central_force which overshot).
	# Per-frame: move linear_velocity toward desired_velocity by `STEERING_STRENGTH * delta`.
	var desired_velocity := input_vector * MOVE_SPEED
	var alpha := minf(STEERING_STRENGTH * delta, 1.0)
	linear_velocity = linear_velocity.lerp(desired_velocity, alpha)

	# Speed cap in ACTIVE (Movement F4) — safety, normally not triggered with lerp
	if linear_velocity.length() > V_MAX:
		linear_velocity = linear_velocity.normalized() * V_MAX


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
	if visual and visual.material:
		WobbleSprite.spike_impact(self, visual.material as ShaderMaterial)
