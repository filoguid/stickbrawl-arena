# PROTOTYPE - NOT FOR PRODUCTION
# Question: Does the Crayon Wobble Shader run at 60fps in WebGL 2 with 4-6 sprites + TileMapLayer + impact spike?
# Date: 2026-05-09
#
# Helper: applies the Crayon Wobble shader to a node and stamps a unique wobble_phase.
# This is the prototype version of the WobbleSprite.apply_to() helper described in the GDD.

class_name WobbleSprite extends RefCounted

const SHADER_PATH := "res://crayon_wobble.gdshader"

# Apply the wobble shader to any CanvasItem (Sprite2D, TileMapLayer, Polygon2D).
# Each call gets a unique random wobble_phase so adjacent sprites do not lockstep.
static func apply_to(node: CanvasItem, intensity: float = 1.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_PATH)

	var phase := randf_range(0.01, TAU)  # exclude 0.0 to detect "forgotten" cases
	mat.set_shader_parameter("wobble_phase", phase)
	mat.set_shader_parameter("wobble_intensity", intensity)

	node.material = mat
	return mat


# Trigger a combat-impact-style wobble spike on the given material.
# wobble_intensity 1.0 -> 2.7 -> 1.0 over 0.3s (cubic ease-out).
static func spike_impact(host: Node, mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("wobble_intensity", 2.7)

	var tween := host.create_tween()
	tween.tween_property(mat, "shader_parameter/wobble_intensity", 1.0, 0.3) \
		.set_trans(Tween.TRANS_CUBIC) \
		.set_ease(Tween.EASE_OUT)
