# PROTOTYPE - NOT FOR PRODUCTION
# Question: Movement steering-force feel + Web 60fps + TileMapLayer single-phase wobble.
# Date: 2026-05-10
#
# Helper: applies the Crayon Wobble shader. Mirror of prototypes/crayon-shader/wobble_sprite.gd
# extended with apply_to_layer() for TileMapLayer (Movement-Arena adds this contract).

class_name WobbleSprite extends RefCounted

const SHADER_PATH := "res://crayon_wobble.gdshader"


# Apply the wobble shader to a Sprite2D / Polygon2D / Sprite3D-like CanvasItem.
# Each call gets a unique random wobble_phase so adjacent sprites do not lockstep.
static func apply_to(node: CanvasItem, intensity: float = 1.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_PATH)

	var phase := randf_range(0.01, TAU)
	mat.set_shader_parameter("wobble_phase", phase)
	mat.set_shader_parameter("wobble_intensity", intensity)

	node.material = mat
	return mat


# TileMapLayer-specific helper. Per arena GDD Rule 8 + Crayon Wobble Shader GDD,
# a TileMapLayer uses a single shared phase (whole layer wobbles together).
# Floor wobble_intensity is conventionally 0.6 (subdued vs. characters).
static func apply_to_layer(layer: TileMapLayer, intensity: float = 0.6) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_PATH)

	var phase := randf_range(0.01, TAU)
	mat.set_shader_parameter("wobble_phase", phase)
	mat.set_shader_parameter("wobble_intensity", intensity)

	layer.material = mat
	return mat


# Combat-impact wobble spike: 1.0 -> 2.7 -> 1.0 over 0.3s scaled time.
static func spike_impact(host: Node, mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("wobble_intensity", 2.7)
	var tween := host.create_tween()
	tween.tween_property(mat, "shader_parameter/wobble_intensity", 1.0, 0.3) \
		.set_trans(Tween.TRANS_CUBIC) \
		.set_ease(Tween.EASE_OUT)
