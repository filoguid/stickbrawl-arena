# PROTOTYPE - NOT FOR PRODUCTION
# Question: Does the Crayon Wobble Shader run at 60fps in WebGL 2 with 4-6 sprites + TileMapLayer + impact spike?
# Date: 2026-05-09
#
# Main scene script. Spawns 6 sprites in a row, applies wobble shader to each,
# and on SPACE triggers an impact spike on a random sprite. Shows FPS overlay.
# Generates placeholder textures in code to avoid binary asset dependencies.

extends Node2D

const SPRITE_COUNT := 6
const SPRITE_SPACING := 120.0
const SPRITE_SIZE := 64  # 64x64 placeholder

# Art Bible Section 4.1 felt-tip palette colors (subset)
const PALETTE_COLORS := [
	Color("E8829A"),  # Mr. Sketch Pink (player)
	Color("6BAED6"),  # Sky Blue (bot easy)
	Color("5BAD6F"),  # Leaf Green (bot medium)
	Color("7B5EA7"),  # Deep Purple (bot hard)
	Color("E89234"),  # Burnt Gold (legendary halo / weapon)
	Color("D94F3D"),  # Crayon Red (danger)
]
const OUTLINE_COLOR := Color("1A1A2E")  # Crayon Black

var _placeholder_texture: ImageTexture
var _materials: Array[ShaderMaterial] = []
var _sprites: Array[Sprite2D] = []
var _fps_label: Label
var _instructions_label: Label


func _ready() -> void:
	_placeholder_texture = _build_placeholder_texture()
	_setup_arena()
	_spawn_sprites()
	_setup_overlay()


# Generates a 64x64 RGBA texture with a 4-pixel transparent border and
# a circle outline + WHITE fill in the center. Sprites are then tinted via modulate
# to test the felt-tip palette — must be WHITE here so the modulate color shows through
# unaltered (otherwise pink-fill × modulate-color produces double-tinted dark results).
# 4px transparent border per Edge Case "Texture sampling at sprite edges".
func _build_placeholder_texture() -> ImageTexture:
	var img := Image.create(SPRITE_SIZE, SPRITE_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))  # transparent

	var center := Vector2(SPRITE_SIZE / 2, SPRITE_SIZE / 2)
	var radius_outer := 22.0
	var radius_inner := 19.0
	var fill := Color.WHITE  # white so modulate tint applies cleanly

	for y in SPRITE_SIZE:
		for x in SPRITE_SIZE:
			var d := Vector2(x, y).distance_to(center)
			if d <= radius_inner:
				img.set_pixel(x, y, fill)
			elif d <= radius_outer:
				img.set_pixel(x, y, OUTLINE_COLOR)
			# else: stays transparent (4+ px border)

	return ImageTexture.create_from_image(img)


func _setup_arena() -> void:
	# Background ColorRect to simulate notebook-page substrate.
	# In the production version this becomes a TileMapLayer with proper tiles.
	var bg := ColorRect.new()
	bg.color = Color("F5F0E8")  # Notebook White (Art Bible 4.1)
	bg.size = Vector2(1024, 576)
	bg.position = Vector2.ZERO
	add_child(bg)
	move_child(bg, 0)
	# Note: ColorRect with no texture cannot show the wobble effect (no UV sampling).
	# In production this is a TileMapLayer with tile textures. The OQ-2 question
	# (TileMapLayer single-phase wobble) requires the production setup to test fully.


func _spawn_sprites() -> void:
	for i in SPRITE_COUNT:
		var sprite := Sprite2D.new()
		sprite.texture = _placeholder_texture
		sprite.position = Vector2(150.0 + i * SPRITE_SPACING, 280.0)
		sprite.scale = Vector2(2.0, 2.0)  # Render at 128x128 for visibility

		# Color tint each sprite differently to simulate stickman variety
		sprite.modulate = PALETTE_COLORS[i % PALETTE_COLORS.size()]

		add_child(sprite)
		_sprites.append(sprite)

		var mat := WobbleSprite.apply_to(sprite, 1.0)
		_materials.append(mat)


func _setup_overlay() -> void:
	# CRITICAL: overlay on CanvasLayer ABOVE world layer, NO wobble shader assigned.
	# Art Bible Section 3.4 stable-UI rule.
	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 10
	add_child(ui_layer)

	_fps_label = Label.new()
	_fps_label.position = Vector2(12, 8)
	_fps_label.add_theme_color_override("font_color", OUTLINE_COLOR)
	_fps_label.add_theme_font_size_override("font_size", 18)
	ui_layer.add_child(_fps_label)

	_instructions_label = Label.new()
	_instructions_label.position = Vector2(12, 540)
	_instructions_label.text = "[SPACE] = impact spike on random sprite   |   [1-9] = adjust wobble intensity for ALL sprites"
	_instructions_label.add_theme_color_override("font_color", OUTLINE_COLOR)
	_instructions_label.add_theme_font_size_override("font_size", 14)
	ui_layer.add_child(_instructions_label)


func _process(_delta: float) -> void:
	var fps := Engine.get_frames_per_second()
	_fps_label.text = "FPS: %d  |  Frame time: %.2f ms  |  Sprites: %d" % [
		fps, 1000.0 / max(fps, 1), _sprites.size()
	]


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			_trigger_random_spike()
		elif event.keycode >= KEY_1 and event.keycode <= KEY_9:
			var intensity := float(event.keycode - KEY_0) / 2.0
			# 1 -> 0.5, 2 -> 1.0 baseline, 4 -> 2.0, 6 -> 3.0, 8 -> 4.0
			_set_all_intensity(intensity)


func _trigger_random_spike() -> void:
	if _materials.is_empty():
		return
	var index := randi_range(0, _materials.size() - 1)
	WobbleSprite.spike_impact(self, _materials[index])
	print("[SPIKE] sprite #%d at %.2fs" % [index, Time.get_ticks_msec() / 1000.0])


func _set_all_intensity(intensity: float) -> void:
	for mat in _materials:
		mat.set_shader_parameter("wobble_intensity", intensity)
	print("[INTENSITY] all sprites set to %.2f" % intensity)
