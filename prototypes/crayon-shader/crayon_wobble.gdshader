// PROTOTYPE - NOT FOR PRODUCTION
// Question: Does the Crayon Wobble Shader (sin/cos UV displacement) run at 60fps
//           in WebGL 2 with 4-6 sprites + TileMapLayer + impact spike?
// Date: 2026-05-09
//
// IMPLEMENTATION NOTE (PROTOTYPE FINDING):
// The GDD's Formula 1 declares a "pixel_size" variable as 1.0 / TEXTURE_PIXEL_SIZE,
// then uses it as a multiplier. This produces magnitude squared in pixel-units, NOT
// a UV-space offset. The worked example in the GDD silently uses TEXTURE_PIXEL_SIZE
// directly (0.015625 = 1/64) as the multiplier, which is the correct conversion
// from pixels to UV units.
//
// This prototype uses TEXTURE_PIXEL_SIZE directly. The GDD's Formula 1 expression
// must be corrected before final implementation — flagged in REPORT.md.

shader_type canvas_item;

uniform float wobble_frequency : hint_range(0.5, 10.0) = 4.0;
uniform float wobble_magnitude : hint_range(0.0, 4.0) = 1.5;
uniform float wobble_phase     : hint_range(0.0, 6.28318) = 0.0;
uniform float wobble_intensity : hint_range(0.0, 4.0) = 1.0;

void fragment() {
	// MOD(TIME, 100.0) prevents float precision drift in long browser sessions
	float t = mod(TIME, 100.0);

	// TEXTURE_PIXEL_SIZE is uv-per-pixel (e.g., 1/64 for a 64x64 sprite),
	// so multiplying by wobble_magnitude (in pixels) gives a UV-space offset.
	float offset_x = sin(t * wobble_frequency + UV.y * 8.0 + wobble_phase)
	                 * wobble_magnitude * TEXTURE_PIXEL_SIZE.x;
	float offset_y = cos(t * wobble_frequency * 0.7 + UV.x * 8.0 + wobble_phase + 1.57)
	                 * wobble_magnitude * TEXTURE_PIXEL_SIZE.y;

	vec2 displaced_uv = UV + vec2(offset_x, offset_y) * wobble_intensity;

	COLOR = texture(TEXTURE, displaced_uv) * COLOR;
}
