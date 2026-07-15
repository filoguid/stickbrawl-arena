# PROTOTYPE - NOT FOR PRODUCTION
# Question: Does a full round -- 4 stickmen, 4 weapons, danger zone, round/match
#   lifecycle -- hold 60fps and deliver the pillars? G7: does the kill read as
#   spectacle? G8: is knockback legible in a 4-stickman melee?
# Date: 2026-07-14
#
# BananaFloor per weapons.md Rule 7 mode 2 / W-F6: an independent Area2D floor
# hazard, spawned DISARMED for peel_arm_delay=0.3s, single-trigger slip (random
# direction knockback, ZERO damage, bypasses H&D entirely via
# apply_external_impulse), auto-despawns after peel_lifetime=3.5s if untriggered.
#
# Boundary behavior comes for free from Area2D semantics: slip requires an
# ENTRY event (body_entered), not continuous overlap, so (a) a body already
# standing on the peel when it arms does NOT retroactively slip, and (b) a body
# still standing on the peel at expiry does NOT slip on despawn (W-F6 Boundary).

extends Area2D

signal triggered(banana_floor, victim)

var life: float = 0.0
var armed: bool = false
var _done: bool = false

const ARM_DELAY := Weapons.BANANA_PEEL_ARM_DELAY
const LIFETIME := Weapons.BANANA_PEEL_LIFETIME


func _ready() -> void:
	monitoring = true
	monitorable = false
	collision_layer = 0
	collision_mask = 2  # STICKMAN layer
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _done:
		return
	life += delta
	if not armed and life >= ARM_DELAY:
		armed = true
	if life >= LIFETIME:
		_expire()


func _on_body_entered(body: Node) -> void:
	if _done or not armed:
		return
	if not (body.has_method("apply_external_impulse") and body.has_method("is_alive")):
		return
	if not body.is_alive():
		return  # corpses don't slip (not specified by GDD -- defensive assumption)
	_done = true
	triggered.emit(self, body)
	queue_free()


func _expire() -> void:
	if _done:
		return
	_done = true
	queue_free()
