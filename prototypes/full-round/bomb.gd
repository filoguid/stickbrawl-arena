# PROTOTYPE - NOT FOR PRODUCTION
# Question: Does a full round -- 4 stickmen, 4 weapons, danger zone, round/match
#   lifecycle -- hold 60fps and deliver the pillars? G7: does the kill read as
#   spectacle? G8: is knockback legible in a 4-stickman melee?
# Date: 2026-07-14
#
# Bomb per weapons.md Rule 6 / W-F5: RigidBody2D, gravity_scale=0, flies LINEARLY
# at a constant speed toward a target point CLAMPED to bomb_max_throw_distance
# (main.gd does the clamping and passes the already-clamped flight_distance in).
# The visual arc is PURELY COSMETIC -- a child node's local Y offset fakes a
# rise/fall over the flight; the physics body itself never leaves the straight
# line. Lands on target-distance-reached OR wall contact (whichever first),
# then the fuse (scaled time -- deliberately NOT exempted from Engine.time_scale,
# per weapons.md W-F5 kill-shot-freeze interaction note) ticks to detonation.
#
# main.gd ("Combat") owns the actual AOE resolution (intersect_shape query +
# dead-only apply_external_impulse / alive-only apply_damage dispatch) -- this
# script only decides WHEN to detonate and reports back via a signal.

extends RigidBody2D

signal detonated(bomb, position)

enum BState { FLIGHT, FUSE, DONE }

var velocity: Vector2 = Vector2.ZERO
var flight_distance: float = 0.0  # already clamped to <= BOMB_MAX_THROW_DISTANCE
var visual: Node2D = null
var thrower: Node = null  # for kill attribution; null for hot-potato drops (no posthumous credit)

var state: int = BState.FLIGHT
var _traveled: float = 0.0
var _fuse_timer: float = 0.0
var _flight_elapsed: float = 0.0
var _flight_duration: float = 1.0

const ARC_HEIGHT := 50.0
const SPEED := Weapons.BOMB_THROW_SPEED
const FUSE_DELAY := Weapons.BOMB_FUSE_DELAY


func _ready() -> void:
	gravity_scale = 0.0
	mass = 1.0
	linear_damp = 0.0
	angular_damp = 0.0
	lock_rotation = true  # keep the arc-fake visual upright and legible
	contact_monitor = true
	max_contacts_reported = 4
	collision_layer = 0
	collision_mask = 1  # WORLD only -- lands on wall contact
	body_entered.connect(_on_body_entered)
	_flight_duration = maxf(flight_distance / SPEED, 0.001)


func _physics_process(delta: float) -> void:
	match state:
		BState.FLIGHT:
			linear_velocity = velocity  # re-assert every frame -- constant speed, no drift
			var step: Vector2 = velocity * delta
			_traveled += step.length()
			_flight_elapsed += delta
			if visual:
				var progress: float = clampf(_flight_elapsed / _flight_duration, 0.0, 1.0)
				visual.position.y = -ARC_HEIGHT * sin(PI * progress)
			if _traveled >= flight_distance:
				_land()
		BState.FUSE:
			linear_velocity = Vector2.ZERO
			_fuse_timer += delta
			if _fuse_timer >= FUSE_DELAY:
				_detonate()
		BState.DONE:
			pass


func _on_body_entered(_body: Node) -> void:
	if state == BState.FLIGHT:
		_land()


func _land() -> void:
	state = BState.FUSE
	linear_velocity = Vector2.ZERO
	if visual:
		visual.position.y = 0.0
	print("[BOMB] landed at %s -- fuse %.1fs starts" % [str(global_position.round()), FUSE_DELAY])


func _detonate() -> void:
	state = BState.DONE
	print("[BOMB] bomb_explode (SFX) at %s" % str(global_position.round()))
	detonated.emit(self, global_position)
	queue_free()


# Hot-potato instant landing (weapons.md Rule 2/6): holder died with an unthrown
# bomb -- skip the flight phase entirely, fuse starts ticking immediately.
func land_instantly() -> void:
	state = BState.FUSE
	linear_velocity = Vector2.ZERO
	_fuse_timer = 0.0
	print("[BOMB] hot-potato instant landing at %s -- fuse %.1fs starts" % [str(global_position.round()), FUSE_DELAY])
