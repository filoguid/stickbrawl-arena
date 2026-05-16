// PROTOTYPE - NOT FOR PRODUCTION
// Question: Movement steering-force feel + 60fps with 4 RigidBody2D + wobble shader.
// Date: 2026-05-10
//
// Copied from prototypes/crayon-shader/crayon_wobble.gdshader (validated 2026-05-09).
// Same shader, same correct TEXTURE_PIXEL_SIZE multiplier.

shader_type canvas_item;

uniform float wobble_frequency : hint_range(0.5, 10.0) = 4.0;
uniform float wobble_magnitude : hint_range(0.0, 4.0) = 1.5;
uniform float wobble_phase     : hint_range(0.0, 6.28318) = 0.0;
uniform float wobble_intensity : hint_range(0.0, 4.0) = 1.0;

void fragment() {
	float t = mod(TIME, 100.0);

	float offset_x = sin(t * wobble_frequency + UV.y * 8.0 + wobble_phase)
	                 * wobble_magnitude * TEXTURE_PIXEL_SIZE.x;
	float offset_y = cos(t * wobble_frequency * 0.7 + UV.x * 8.0 + wobble_phase + 1.57)
	                 * wobble_magnitude * TEXTURE_PIXEL_SIZE.y;

	vec2 displaced_uv = UV + vec2(offset_x, offset_y) * wobble_intensity;

	COLOR = texture(TEXTURE, displaced_uv) * COLOR;
}
