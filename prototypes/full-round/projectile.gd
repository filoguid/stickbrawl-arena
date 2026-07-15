# PROTOTYPE - NOT FOR PRODUCTION
# Question: Does a full round -- 4 stickmen, 4 weapons, danger zone, round/match
#   lifecycle -- hold 60fps and deliver the pillars? G7: does the kill read as
#   spectacle? G8: is knockback legible in a 4-stickman melee?
# Date: 2026-07-14
#
# Generic linear projectile for the Slingshot pellet (weapons.md Rule 5) AND the
# Banana throw (Rule 7 mode 1). Both are "spawn, fly straight, despawn on hit /
# wall / max distance" patterns -- one script, `kind` picks the numbers.
#
# Hit detection shortcut: instead of real Head/Body Area2D hitboxes (out of
# scope for this prototype's rectangle stickmen), this reuses the same
# geometric HEAD/BODY classification combat-vertical-slice used for the Mocio
# swing (distance to a HEAD_LOCAL_OFFSET point). Wall despawn uses a real
# Area2D vs the WORLD collision layer (no contact_monitor needed -- that is a
# RigidBody2D-only property; Area2D just needs monitoring=true + a mask).
#
# Emits ONE `landed` signal for every termination path (direct hit / wall /
# max-distance timeout) -- main.gd ("Combat") decides what happens: dispatch
# damage if `target != null`, and ALWAYS spawn a BananaFloor at the landing
# position if `kind == Weapons.BANANA` (weapons.md Rule 7: "after the throw
# lands -- direct hit, missed-throw timeout, or hot-potato drop").

extends Area2D

signal landed(projectile, position, target, hit_location)  # target may be null; hit_location "HEAD"/"BODY"/""

var kind: int = Weapons.SLINGSHOT
var velocity: Vector2 = Vector2.ZERO
var max_distance: float = 900.0
var owner_stickman: Node = null
var hit_radius: float = 35.0  # combined pellet + capsule half-width -- simple, generous

var stickmen_ref: Array = []  # injected by main.gd at spawn -- all 4 stickmen

var _traveled: float = 0.0
var _done: bool = false


func _ready() -> void:
	monitoring = true
	monitorable = false
	collision_layer = 0
	collision_mask = 1  # WORLD only -- wall despawn
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _done:
		return
	var step: Vector2 = velocity * delta
	global_position += step
	_traveled += step.length()

	for sm in stickmen_ref:
		if sm == owner_stickman or not is_instance_valid(sm):
			continue
		if not sm.is_alive():
			continue
		var d: float = global_position.distance_to(sm.global_position)
		if d <= hit_radius:
			var head_pos: Vector2 = sm.global_position + Weapons.HEAD_LOCAL_OFFSET.rotated(sm.rotation)
			var is_head: bool = global_position.distance_to(head_pos) <= Weapons.HEAD_AIM_RADIUS
			_finish(sm, "HEAD" if is_head else "BODY")
			return

	if _traveled >= max_distance:
		_finish(null, "")


func _on_body_entered(_body: Node) -> void:
	if _done:
		return
	_finish(null, "")


func _finish(target, hit_location: String) -> void:
	_done = true
	landed.emit(self, global_position, target, hit_location)
	queue_free()
