# PROTOTYPE - NOT FOR PRODUCTION
# Question: Steering-force feel + Web 60fps + TileMapLayer single-phase wobble
# Date: 2026-05-10
#
# Programmatic scene assembly (no hand-authored .tscn — keeps things simple
# and readable for a throwaway prototype). The scene tree built here:
#
# Main (Node2D) [this script]
#   Arena (Node2D)
#     Walls (Node2D)
#       Wall_Top, Wall_Bottom, Wall_Left, Wall_Right (StaticBody2D each)
#     FloorTileMap (TileMapLayer) — wobble shader at intensity 0.6
#     ChalkRings (Node2D)
#       Ring_0..3 (Polygon2D, hand-drawn-ish broken circles, wobble at 0.6)
#   Stickmen (Node2D)
#     Player (RigidBody2D + stickman.gd, controlled by WASD)
#     [optional] Bot_1, Bot_2, Bot_3 — spawned on N key for perf testing
#   Camera2D (static, centered on arena)
#   HUD (CanvasLayer)
#     FPSLabel
#     ControlsLabel

extends Node2D

# === Arena dimensions (per Arena GDD Rule 6) ===
const ARENA_WIDTH := 1280
const ARENA_HEIGHT := 720
const WALL_INSET := 90  # play-area inset per Arena GDD
const WALL_THICKNESS := 32

# === Stickman tuning (per Movement GDD — also @export'd on Stickman) ===
const STICKMAN_CAPSULE_WIDTH := 60
const STICKMAN_CAPSULE_HEIGHT := 90

# === Wobble intensities (per Arena GDD + Crayon Wobble Shader registry) ===
const FLOOR_WOBBLE_INTENSITY := 0.6
const RING_WOBBLE_INTENSITY := 1.0

var player: RigidBody2D
var bots: Array = []
var stickman_script := preload("res://stickman.gd")

@onready var fps_label: Label
@onready var controls_label: Label


func _ready() -> void:
	print("[Main] _ready START")
	_build_arena()
	print("[Main] _build_arena DONE — children of Arena: ", get_node("Arena").get_children().map(func(n): return n.name))
	var walls_node := get_node_or_null("Arena/Walls")
	if walls_node:
		print("[Main] Walls node children: ", walls_node.get_children().map(func(n): return n.name))
		for w in walls_node.get_children():
			print("  ", w.name, " pos=", w.position, " children=", w.get_children().map(func(c): return c.name + ":" + c.get_class()))
	else:
		print("[Main] WARNING: Arena/Walls not found!")
	_build_player()
	print("[Main] _build_player DONE — player=", player, " pos=", player.position if player else "NULL")
	if player:
		for c in player.get_children():
			print("  Player child: ", c.name, " (", c.get_class(), ") visible=", c.visible if c is CanvasItem else "n/a")
	_build_camera()
	_build_hud()
	_build_oq10_repro()
	print("[Main] _ready END")


# OQ-10 (Movement GDD, 2026-07-05): do children of PhysicsBody2D render under the
# Compatibility renderer on NVIDIA OpenGL? The stickman workaround uses a SIBLING
# visual (see stickman.gd header). This is the minimal repro: RigidBody2D with a
# CHILD Polygon2D, parked top-left inside the play area.
func _build_oq10_repro() -> void:
	var body := RigidBody2D.new()
	body.name = "OQ10_ChildRenderRepro"
	body.freeze = true          # static — out of gameplay
	body.gravity_scale = 0.0
	body.position = Vector2(150, 150)
	# No CollisionShape2D on purpose (frozen body, repro only — Godot may warn).
	var square := Polygon2D.new()
	square.name = "ChildVisual"
	square.color = Color(0.55, 0.30, 0.75)  # purple — unmistakable
	square.polygon = PackedVector2Array([
		Vector2(-25, -25), Vector2(25, -25), Vector2(25, 25), Vector2(-25, 25),
	])
	body.add_child(square)
	add_child(body)
	print("[OQ-10] Repro at (150,150). Purple square VISIBLE = child-of-RigidBody2D renders (issue NOT reproduced). MISSING = reproduced -> production stickman scene needs sibling-sync pattern.")


func _process(_delta: float) -> void:
	if fps_label:
		fps_label.text = "FPS: %d  Stickmen: %d" % [
			Engine.get_frames_per_second(),
			1 + bots.size()
		]


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"reset_position"):
		player.reset_to_spawn()
		for b in bots:
			b.reset_to_spawn()
	elif event.is_action_pressed(&"launch_test"):
		# Simulate a strong knockback to feel-test ragdoll behavior
		var random_dir := Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized()
		player.apply_test_knockback(random_dir * 1500.0)
	elif event.is_action_pressed(&"spawn_extra"):
		_spawn_extra_bot()
	elif event is InputEventKey and event.pressed and not event.echo:
		# ADR-0001 validation (2026-07-05): fixed-magnitude knockbacks.
		# Release WASD first — input pollutes the displacement measurement.
		# Hammer key 3 repeatedly to stress-test chained impulses (no-runaway check).
		match event.keycode:
			KEY_1: _test_knockback(800.0)    # weak weapon (mocio-class)
			KEY_2: _test_knockback(1200.0)   # mid roster
			KEY_3: _test_knockback(2400.0)   # roster max (bomb K_max / banana head)


# ADR-0001 validation: fire a fixed-magnitude impulse toward the arena center,
# so walls don't cut the displacement measurement short.
func _test_knockback(magnitude: float) -> void:
	var center := Vector2(ARENA_WIDTH / 2.0, ARENA_HEIGHT / 2.0)
	var dir := (center - player.global_position).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	player.apply_test_knockback(dir * magnitude)


# ============================================================
# Build helpers
# ============================================================

func _build_arena() -> void:
	var arena := Node2D.new()
	arena.name = "Arena"
	add_child(arena)

	# Background Polygon2D (Notebook White per Art Bible 4)
	var bg := Polygon2D.new()
	bg.color = Color(0.96, 0.94, 0.91)  # #F5F0E8
	bg.polygon = PackedVector2Array([
		Vector2(0, 0),
		Vector2(ARENA_WIDTH, 0),
		Vector2(ARENA_WIDTH, ARENA_HEIGHT),
		Vector2(0, ARENA_HEIGHT),
	])
	bg.z_index = -10
	arena.add_child(bg)

	# 4 walls as StaticBody2D
	var walls := Node2D.new()
	walls.name = "Walls"
	arena.add_child(walls)

	# top
	_make_wall(walls, "Wall_Top",
		Vector2(ARENA_WIDTH / 2.0, WALL_INSET / 2.0),
		Vector2(ARENA_WIDTH, WALL_INSET))
	# bottom
	_make_wall(walls, "Wall_Bottom",
		Vector2(ARENA_WIDTH / 2.0, ARENA_HEIGHT - WALL_INSET / 2.0),
		Vector2(ARENA_WIDTH, WALL_INSET))
	# left
	_make_wall(walls, "Wall_Left",
		Vector2(WALL_INSET / 2.0, ARENA_HEIGHT / 2.0),
		Vector2(WALL_INSET, ARENA_HEIGHT))
	# right
	_make_wall(walls, "Wall_Right",
		Vector2(ARENA_WIDTH - WALL_INSET / 2.0, ARENA_HEIGHT / 2.0),
		Vector2(WALL_INSET, ARENA_HEIGHT))

	# Floor "TileMapLayer" — for the prototype, we use a Polygon2D with a
	# checker-pattern texture as a stand-in. The wobble shader applies
	# identically. A proper TileMapLayer would test the same thing.
	var floor := Polygon2D.new()
	floor.name = "Floor"
	floor.polygon = PackedVector2Array([
		Vector2(WALL_INSET, WALL_INSET),
		Vector2(ARENA_WIDTH - WALL_INSET, WALL_INSET),
		Vector2(ARENA_WIDTH - WALL_INSET, ARENA_HEIGHT - WALL_INSET),
		Vector2(WALL_INSET, ARENA_HEIGHT - WALL_INSET),
	])
	floor.color = Color(0.96, 0.94, 0.91, 1.0)
	floor.z_index = -5
	# Texture so the wobble shader has UVs to displace
	floor.texture = _make_checker_texture(64, Color(0.96, 0.94, 0.91), Color(0.93, 0.91, 0.87))
	floor.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	# Set polygon's UV explicitly so the texture tiles across it
	floor.uv = PackedVector2Array([
		Vector2(0, 0),
		Vector2((ARENA_WIDTH - 2 * WALL_INSET) / 64.0, 0),
		Vector2((ARENA_WIDTH - 2 * WALL_INSET) / 64.0, (ARENA_HEIGHT - 2 * WALL_INSET) / 64.0),
		Vector2(0, (ARENA_HEIGHT - 2 * WALL_INSET) / 64.0),
	])
	WobbleSprite.apply_to(floor, FLOOR_WOBBLE_INTENSITY)
	arena.add_child(floor)

	# 4 chalk rings at corners (visual placeholders for weapon spawn locations)
	var rings := Node2D.new()
	rings.name = "ChalkRings"
	arena.add_child(rings)

	var ring_positions := [
		Vector2(ARENA_WIDTH * 0.25, ARENA_HEIGHT * 0.25),
		Vector2(ARENA_WIDTH * 0.75, ARENA_HEIGHT * 0.25),
		Vector2(ARENA_WIDTH * 0.25, ARENA_HEIGHT * 0.75),
		Vector2(ARENA_WIDTH * 0.75, ARENA_HEIGHT * 0.75),
	]
	for i in range(ring_positions.size()):
		var ring := _make_chalk_ring(ring_positions[i])
		ring.name = "Ring_%d" % i
		rings.add_child(ring)


func _make_wall(parent: Node2D, name_: String, center: Vector2, size: Vector2) -> StaticBody2D:
	# DEBUG: Add visual as DIRECT CHILD OF parent's parent (Arena) — same level as bg, floor.
	# Previous attempts with visual as child of Walls Node2D failed silently.
	# Use all-positive vertices (no centering on origin) — bg uses this pattern.
	var arena_node := parent.get_parent()  # Walls' parent = Arena
	var visual := Polygon2D.new()
	visual.name = name_ + "_Visual"
	# Position at top-left corner of wall in world coords
	visual.position = center - size / 2.0
	visual.color = Color(0.10, 0.10, 0.18, 1.0)  # Crayon Black per Art Bible 4
	visual.polygon = PackedVector2Array([
		Vector2(0, 0),
		Vector2(size.x, 0),
		Vector2(size.x, size.y),
		Vector2(0, size.y),
	])
	arena_node.add_child(visual)

	# Physics body — collision only, no visual children
	var wall := StaticBody2D.new()
	wall.name = name_
	wall.position = center
	wall.collision_layer = 1  # WORLD per Movement GDD Rule 9

	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	wall.add_child(shape)

	parent.add_child(wall)
	return wall


func _make_chalk_ring(center: Vector2) -> Polygon2D:
	# Approximate broken chalk-circle as a 12-vertex polygon outline
	var radius := 50.0
	var ring := Polygon2D.new()
	ring.position = center
	ring.color = Color(0.11, 0.11, 0.18, 0.4)  # Crayon Black at 40%

	# Outline as a polygon (filled — we'd use Line2D in production, but
	# Polygon2D wobbles via shader and is simpler for proto)
	var outer_pts := PackedVector2Array()
	var inner_pts := PackedVector2Array()
	var n_segments := 16
	for i in range(n_segments):
		var angle := i * TAU / n_segments
		# Imperfect: random radius variance
		var jitter := randf_range(-3.0, 3.0)
		outer_pts.append(Vector2(cos(angle), sin(angle)) * (radius + jitter + 2.0))
		inner_pts.append(Vector2(cos(angle), sin(angle)) * (radius + jitter - 2.0))

	# Build a ring polygon by combining outer (CCW) + inner (CW reversed)
	var combined := PackedVector2Array()
	combined.append_array(outer_pts)
	for i in range(inner_pts.size() - 1, -1, -1):
		combined.append(inner_pts[i])
	ring.polygon = combined

	# Texture (1x1 white) so the wobble shader has UVs
	ring.texture = _make_solid_texture(Color.WHITE)
	WobbleSprite.apply_to(ring, RING_WOBBLE_INTENSITY)
	return ring


func _build_player() -> void:
	var stickmen := Node2D.new()
	stickmen.name = "Stickmen"
	add_child(stickmen)

	player = _make_stickman(Vector2(ARENA_WIDTH / 2.0, ARENA_HEIGHT / 2.0), false)
	player.name = "Player"
	stickmen.add_child(player)


func _spawn_extra_bot() -> void:
	if bots.size() >= 3:
		return
	var stickmen := get_node("Stickmen")
	var positions := [
		Vector2(ARENA_WIDTH * 0.3, ARENA_HEIGHT * 0.3),
		Vector2(ARENA_WIDTH * 0.7, ARENA_HEIGHT * 0.3),
		Vector2(ARENA_WIDTH * 0.7, ARENA_HEIGHT * 0.7),
	]
	var pos: Vector2 = positions[bots.size()]
	var bot := _make_stickman(pos, true)
	bot.name = "Bot_%d" % (bots.size() + 1)
	# Tint by index
	var bot_colors := [
		Color(0.42, 0.68, 0.84),   # Sky Blue (Easy)
		Color(0.36, 0.68, 0.44),   # Leaf Green (Medium)
		Color(0.48, 0.37, 0.65),   # Deep Purple (Hard)
	]
	bot.bot_color_modulate = bot_colors[bots.size()]
	stickmen.add_child(bot)
	bots.append(bot)


func _make_stickman(pos: Vector2, is_bot_flag: bool) -> RigidBody2D:
	# Create the visual SEPARATELY from the physics body (children of PhysicsBody2D
	# seem to not render in this Godot 4.6.2 Compatibility setup).
	# Visual is a Polygon2D added as sibling to the RigidBody2D; stickman.gd syncs
	# the visual's position to the body's position each _process frame.
	# Visual as direct child of Main. Polygon vertices in local space, all-positive,
	# top-left of capsule at (-30, -60) relative to body center.
	# Capsule silhouette built by _build_stickman_polygon (was using vertices centered on origin)
	# — using simple rectangle for now; replace with capsule shape if desired.
	var visual := Polygon2D.new()
	visual.name = ("Bot" if is_bot_flag else "Player") + "_Visual"
	visual.position = pos  # will be synced by stickman.gd._physics_process
	visual.color = Color(1, 1, 1, 1)  # WHITE — stickman.gd's modulate applies the team color directly
	visual.polygon = PackedVector2Array([
		Vector2(-30, -60),
		Vector2( 30, -60),
		Vector2( 30,  60),
		Vector2(-30,  60),
	])
	add_child(visual)

	# Physics body — collision only, no visual children
	var sm := RigidBody2D.new()
	sm.position = pos
	sm.collision_layer = 2  # STICKMAN per Movement GDD Rule 9
	sm.collision_mask = 3   # WORLD + STICKMAN
	sm.set_script(stickman_script)
	sm.is_bot = is_bot_flag
	sm.visual_node_path = visual.get_path()  # tell stickman.gd which visual to sync

	var shape := CollisionShape2D.new()
	var capsule := CapsuleShape2D.new()
	capsule.radius = STICKMAN_CAPSULE_WIDTH / 2.0
	capsule.height = STICKMAN_CAPSULE_HEIGHT
	shape.shape = capsule
	sm.add_child(shape)

	return sm


# Build a simple capsule silhouette as a single Polygon2D.
# 60x90 capsule centered at origin — matches the CapsuleShape2D collision shape.
# Visibility-first: prototype doesn't need anatomical detail. The collision shape
# is the gameplay surface; this is just to SEE the body.
func _build_stickman_polygon() -> PackedVector2Array:
	var pts := PackedVector2Array()
	var w := 30.0  # half-width
	var half_h := 30.0  # half of cylindrical part (capsule cylinder half-height)
	var r := 30.0  # cap radius

	# Top hemisphere (left to right via top)
	var n := 12
	for i in range(n + 1):
		var ang := PI + i * PI / n  # PI to TAU (top arc, going right)
		pts.append(Vector2(cos(ang) * r, -half_h + sin(ang) * r))
	# Right side already covered by top arc end at (w, -half_h)
	# Bottom hemisphere (right to left via bottom)
	for i in range(n + 1):
		var ang := i * PI / n  # 0 to PI (bottom arc, going left)
		pts.append(Vector2(cos(ang) * r, half_h + sin(ang) * r))

	return pts


func _build_camera() -> void:
	var cam := Camera2D.new()
	cam.name = "Camera2D"
	cam.position = Vector2(ARENA_WIDTH / 2.0, ARENA_HEIGHT / 2.0)
	cam.zoom = Vector2.ONE
	cam.enabled = true
	add_child(cam)


func _build_hud() -> void:
	var hud := CanvasLayer.new()
	hud.name = "HUD"
	add_child(hud)

	fps_label = Label.new()
	fps_label.name = "FPSLabel"
	fps_label.position = Vector2(20, 20)
	fps_label.size = Vector2(400, 50)
	fps_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))  # white for visibility on any bg
	fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	fps_label.add_theme_constant_override("outline_size", 4)
	fps_label.add_theme_font_size_override("font_size", 22)
	fps_label.text = "FPS: --  Stickmen: 1"  # initial text so label is visible before _process runs
	hud.add_child(fps_label)

	controls_label = Label.new()
	controls_label.name = "ControlsLabel"
	controls_label.position = Vector2(20, ARENA_HEIGHT - 50)
	controls_label.size = Vector2(1200, 30)
	controls_label.add_theme_color_override("font_color", Color(0.18, 0.21, 0.38))
	controls_label.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.7))
	controls_label.add_theme_constant_override("outline_size", 3)
	controls_label.text = "WASD: move  |  R: reset  |  SPACE: rnd kb 1500  |  1/2/3: kb 800/1200/2400 (release WASD!)  |  N: spawn bot"
	hud.add_child(controls_label)


# ============================================================
# Texture helpers (procedural placeholders)
# ============================================================

func _make_solid_texture(c: Color) -> ImageTexture:
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)


func _make_checker_texture(size: int, a: Color, b: Color) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in range(size):
		for x in range(size):
			var is_a := ((x / 8) + (y / 8)) % 2 == 0
			img.set_pixel(x, y, a if is_a else b)
	return ImageTexture.create_from_image(img)


func _make_stickman_texture() -> ImageTexture:
	# Stickman silhouette per Art Bible 3.1, with thicker strokes for prototype visibility:
	# - Filled circle head (radius 14, 4px outline)
	# - Single thick vertical body (5px wide)
	# - Four thick limb strokes (3px wide)
	# - Pink fill on the body+head (player color); dark outlines
	var w := 64
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))

	var ink := Color(0.10, 0.10, 0.18, 1.0)  # Crayon Black for outlines/ink

	# Head: filled circle, radius 14, center (32, 16)
	var head_radius := 14
	var head_cx := 32
	var head_cy := 16
	for y in range(max(0, head_cy - head_radius - 2), min(h, head_cy + head_radius + 2)):
		for x in range(max(0, head_cx - head_radius - 2), min(w, head_cx + head_radius + 2)):
			var dx := x - head_cx
			var dy := y - head_cy
			var d := sqrt(float(dx * dx + dy * dy))
			if d <= head_radius:
				img.set_pixel(x, y, ink)

	# Body: vertical thick line from (32, 30) to (32, 72), 5px wide
	for y in range(30, 72):
		for dx in range(-2, 3):
			img.set_pixel(32 + dx, y, ink)

	# Arms: from (32, 38) outward to (10, 60) left and (54, 60) right, 3px wide
	for t in range(31):
		var f := float(t) / 30.0
		# Left arm
		var x_l := int(round(lerp(32.0, 10.0, f)))
		var y_l := int(round(lerp(38.0, 60.0, f)))
		for ox in range(-1, 2):
			for oy in range(-1, 2):
				if x_l + ox >= 0 and x_l + ox < w and y_l + oy >= 0 and y_l + oy < h:
					img.set_pixel(x_l + ox, y_l + oy, ink)
		# Right arm
		var x_r := int(round(lerp(32.0, 54.0, f)))
		var y_r := int(round(lerp(38.0, 60.0, f)))
		for ox in range(-1, 2):
			for oy in range(-1, 2):
				if x_r + ox >= 0 and x_r + ox < w and y_r + oy >= 0 and y_r + oy < h:
					img.set_pixel(x_r + ox, y_r + oy, ink)

	# Legs: from (32, 72) to (14, 92) left and (50, 92) right, 3px wide
	for t in range(31):
		var f := float(t) / 30.0
		var x_ll := int(round(lerp(32.0, 14.0, f)))
		var y_ll := int(round(lerp(72.0, 92.0, f)))
		for ox in range(-1, 2):
			for oy in range(-1, 2):
				if x_ll + ox >= 0 and x_ll + ox < w and y_ll + oy >= 0 and y_ll + oy < h:
					img.set_pixel(x_ll + ox, y_ll + oy, ink)
		var x_rr := int(round(lerp(32.0, 50.0, f)))
		var y_rr := int(round(lerp(72.0, 92.0, f)))
		for ox in range(-1, 2):
			for oy in range(-1, 2):
				if x_rr + ox >= 0 and x_rr + ox < w and y_rr + oy >= 0 and y_rr + oy < h:
					img.set_pixel(x_rr + ox, y_rr + oy, ink)

	return ImageTexture.create_from_image(img)
