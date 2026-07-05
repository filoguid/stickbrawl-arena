# PROTOTYPE - NOT FOR PRODUCTION
# Question: Does the first combat loop (Mocio vs 1 bot) deliver Pillar 2 —
#   weapons as drama? (5-hit pacing, J/20 live shove readability, corpse launch)
# Date: 2026-07-05
#
# Arena/scaffold copied from prototypes/movement-arena/main.gd (validated).
# Adds: Mocio melee swing (weapons.md Rule 4 numbers), H&D-lite dispatch chain
# (Combat -> apply_damage -> pending_knockback -> Movement consume), 1 chaser bot,
# combat HUD, per-hit shove + kill instrumentation (OQ-9 evidence).
#
# Scene tree (programmatic):
#   Main (Node2D) [this script]
#     Arena (walls, floor, chalk rings — wobble shader)
#     Stickmen: Player (pink, Mocio) + Bot_1 (sky blue, chases, harmless)
#     SwingArc (Polygon2D fan, visible during the 0.28s active window)
#     Camera2D, HUD (FPS + combat state + controls)

extends Node2D

# === Arena dimensions (per Arena GDD Rule 6) ===
const ARENA_WIDTH := 1280
const ARENA_HEIGHT := 720
const WALL_INSET := 90
const WALL_THICKNESS := 32

const STICKMAN_CAPSULE_WIDTH := 60
const STICKMAN_CAPSULE_HEIGHT := 90

const FLOOR_WOBBLE_INTENSITY := 0.6
const RING_WOBBLE_INTENSITY := 1.0

# === Mocio (per design/gdd/weapons.md Rule 4 + registry) ===
const MOCIO_DAMAGE := 20            # HP (body); head = x2.5 via H&D -> 50
const MOCIO_KNOCKBACK := 700.0      # px/s (body)
const MOCIO_KNOCKBACK_HEAD := 1050.0
const MOCIO_SWING_DURATION := 0.28  # s — Area2D-equivalent active window
const MOCIO_SWING_CYCLE := 0.45     # s — min time between swing starts
const MOCIO_ARC_HALF_DEG := 40.0    # 80° fan
const MOCIO_REACH_CENTER := 150.0   # 90 reach + 30 + 30 capsule radii (center-to-center)
const HEAD_LOCAL_OFFSET := Vector2(0, -30)  # head = top end of the capsule
const HEAD_AIM_RADIUS := 20.0       # aim ray must pass this close to the head
# Spin: Combat applies off-center response (weapons.md ±30 px offset) — prototype
# uses a torque impulse for the same read. Capsule 60x90 mass 1 inertia ~975.
@export var MOCIO_SPIN_TORQUE: float = 6000.0

var player: RigidBody2D
var bot: RigidBody2D
var stickman_script := preload("res://stickman.gd")

# Swing state
var _swing_active := false
var _swing_time_left := 0.0
var _swing_cooldown := 0.0
var _swing_dir := Vector2.RIGHT
var _swing_hit_this_swing := {}  # per-swing already_hit (weapons.md Rule 4)
var swing_arc: Polygon2D

# Bot AI toggle + kill stats
var bot_chases := true
var _hits_on_bot := 0
var _first_hit_time_ms := 0
var _kills := 0

# A/B feel toggle (playtest question 2026-07-05): committed swing (default,
# per weapons.md Rule 4 — direction locks at click) vs mouse-tracking swing
# (arc follows the mouse during the 0.28s window). T toggles.
var swing_tracks_mouse := false

@onready var fps_label: Label
@onready var combat_label: Label
@onready var controls_label: Label


func _ready() -> void:
	print("[Main] combat-vertical-slice _ready START")
	_build_arena()
	_build_stickmen()
	_build_swing_arc()
	_build_camera()
	_build_hud()
	print("[Main] ready. LMB=swing Mocio | B=toggle bot chase | K=respawn bot | R=reset | SPACE=self-knockback")


func _process(_delta: float) -> void:
	if fps_label:
		fps_label.text = "FPS: %d" % Engine.get_frames_per_second()
	if combat_label and player and bot:
		var bot_state: String = "DEAD" if bot.state == bot.State.DEAD else ("chasing" if bot_chases else "standing")
		combat_label.text = "Player HP: %d   |   Bot HP: %d (%s)   |   hits: %d   |   kills: %d" % [
			player.current_hp, bot.current_hp, bot_state, _hits_on_bot, _kills
		]


func _physics_process(delta: float) -> void:
	_drive_bot()
	_update_swing(delta)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"attack"):
		_try_swing()
	elif event.is_action_pressed(&"reset_position"):
		player.respawn()
		bot.respawn()
		_hits_on_bot = 0
		_first_hit_time_ms = 0
	elif event.is_action_pressed(&"launch_test"):
		var random_dir := Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized()
		player.apply_test_knockback(random_dir * 1500.0)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_B:
				bot_chases = not bot_chases
			KEY_K:
				bot.respawn()
				_hits_on_bot = 0
				_first_hit_time_ms = 0
				print("[Main] bot respawned (fresh 100 HP)")
			KEY_T:
				swing_tracks_mouse = not swing_tracks_mouse
				print("[A/B] swing mode: %s" % ("MOUSE-TRACKING (arc follows mouse during the window)" if swing_tracks_mouse else "COMMITTED (GDD default — direction locks at click)"))


# ============================================================
# Bot "AI" — walks toward the player, stops at melee-ish range.
# Harmless on purpose: the slice question is weapon feel, not threat.
# ============================================================

func _drive_bot() -> void:
	if bot == null or bot.state == bot.State.DEAD:
		return
	if not bot_chases or player.state == player.State.DEAD:
		bot.input_vector = Vector2.ZERO
		return
	var to_player: Vector2 = player.global_position - bot.global_position
	if to_player.length() > 130.0:
		bot.input_vector = to_player.normalized() * 0.8  # 80% speed — catchable
	else:
		bot.input_vector = Vector2.ZERO


# ============================================================
# Mocio swing (weapons.md Rule 4) — geometric arc test instead of Area2D
# (shortcut: same gameplay result for the feel question; Area2D timing is a
# Combat GDD production concern, not a slice concern)
# ============================================================

func _try_swing() -> void:
	if _swing_cooldown > 0.0 or player.state == player.State.DEAD:
		return
	_swing_cooldown = MOCIO_SWING_CYCLE
	_swing_active = true
	_swing_time_left = MOCIO_SWING_DURATION
	_swing_hit_this_swing.clear()
	_swing_dir = (get_global_mouse_position() - player.global_position).normalized()
	if _swing_dir == Vector2.ZERO:
		_swing_dir = Vector2.RIGHT


func _update_swing(delta: float) -> void:
	_swing_cooldown = maxf(_swing_cooldown - delta, 0.0)
	if not _swing_active:
		swing_arc.visible = false
		return

	_swing_time_left -= delta
	if _swing_time_left <= 0.0:
		_swing_active = false
		swing_arc.visible = false
		return

	# A/B variant: the arc (and the hit test) follows the mouse mid-swing
	if swing_tracks_mouse and player.state == player.State.ACTIVE:
		var to_mouse := get_global_mouse_position() - player.global_position
		if to_mouse != Vector2.ZERO:
			_swing_dir = to_mouse.normalized()

	# Visual: fan follows the player, sweeps across the arc during the window
	swing_arc.visible = true
	swing_arc.global_position = player.global_position
	var sweep := 1.0 - (_swing_time_left / MOCIO_SWING_DURATION)  # 0 -> 1
	swing_arc.rotation = _swing_dir.angle() + deg_to_rad(lerpf(-15.0, 15.0, sweep))

	_resolve_swing_hits()


func _resolve_swing_hits() -> void:
	for target: RigidBody2D in [bot]:
		if target == null or _swing_hit_this_swing.has(target):
			continue
		var to_target: Vector2 = target.global_position - player.global_position
		if to_target.length() > MOCIO_REACH_CENTER:
			continue
		if absf(rad_to_deg(_swing_dir.angle_to(to_target.normalized()))) > MOCIO_ARC_HALF_DEG:
			continue
		_swing_hit_this_swing[target] = true
		_dispatch_hit(target)


func _dispatch_hit(target: RigidBody2D) -> void:
	# HEAD if the aim ray passes within HEAD_AIM_RADIUS of the head's world
	# position (head tumbles with the body — aim rewards stable targets).
	var head_pos: Vector2 = target.global_position + HEAD_LOCAL_OFFSET.rotated(target.rotation)
	var to_head: Vector2 = head_pos - player.global_position
	var along: float = to_head.dot(_swing_dir)
	var is_head: bool = along > 0.0 and (to_head - _swing_dir * along).length() <= HEAD_AIM_RADIUS

	var loc: StringName = &"HEAD" if is_head else &"BODY"
	var kb_mag: float = MOCIO_KNOCKBACK_HEAD if is_head else MOCIO_KNOCKBACK
	var kb: Vector2 = (target.global_position - player.global_position).normalized() * kb_mag

	var was_alive: bool = target.state == target.State.ACTIVE
	var result: Dictionary = target.apply_damage(MOCIO_DAMAGE, loc, kb, player)
	if result.final_damage == 0:
		return  # corpse hit — H&D no-op

	# Spin: off-center response (Combat contract) — random sign torque impulse
	target.apply_torque_impulse(signf(randf_range(-1, 1)) * MOCIO_SPIN_TORQUE)

	if was_alive:
		_hits_on_bot += 1
		if _hits_on_bot == 1:
			_first_hit_time_ms = Time.get_ticks_msec()
		print("[HIT] n=%d loc=%s dmg=%d kb=%.0f -> bot_hp=%d" % [
			_hits_on_bot, loc, result.final_damage, kb_mag, result.hp_after
		])
	if result.was_lethal:
		_kills += 1
		var ttk := (Time.get_ticks_msec() - _first_hit_time_ms) / 1000.0
		print("[KILL] hits=%d ttk=%.2fs (target: 5 body / 2 head; min cycle-time 5x0.45=2.25s) — watch the corpse launch [SHOVE] line" % [
			_hits_on_bot, ttk
		])


func _on_stickman_died(victim: Node, _killer: Node) -> void:
	print("[DIED] %s — corpse keeps simulating (Movement AC-M-D05); K to respawn" % victim.name)


# ============================================================
# Build helpers (copied from movement-arena, trimmed)
# ============================================================

func _build_arena() -> void:
	var arena := Node2D.new()
	arena.name = "Arena"
	add_child(arena)

	var bg := Polygon2D.new()
	bg.color = Color(0.96, 0.94, 0.91)  # Notebook White per Art Bible 4
	bg.polygon = PackedVector2Array([
		Vector2(0, 0), Vector2(ARENA_WIDTH, 0),
		Vector2(ARENA_WIDTH, ARENA_HEIGHT), Vector2(0, ARENA_HEIGHT),
	])
	bg.z_index = -10
	arena.add_child(bg)

	var walls := Node2D.new()
	walls.name = "Walls"
	arena.add_child(walls)
	_make_wall(walls, "Wall_Top", Vector2(ARENA_WIDTH / 2.0, WALL_INSET / 2.0), Vector2(ARENA_WIDTH, WALL_INSET))
	_make_wall(walls, "Wall_Bottom", Vector2(ARENA_WIDTH / 2.0, ARENA_HEIGHT - WALL_INSET / 2.0), Vector2(ARENA_WIDTH, WALL_INSET))
	_make_wall(walls, "Wall_Left", Vector2(WALL_INSET / 2.0, ARENA_HEIGHT / 2.0), Vector2(WALL_INSET, ARENA_HEIGHT))
	_make_wall(walls, "Wall_Right", Vector2(ARENA_WIDTH - WALL_INSET / 2.0, ARENA_HEIGHT / 2.0), Vector2(WALL_INSET, ARENA_HEIGHT))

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
	floor.texture = _make_checker_texture(64, Color(0.96, 0.94, 0.91), Color(0.93, 0.91, 0.87))
	floor.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	floor.uv = PackedVector2Array([
		Vector2(0, 0),
		Vector2((ARENA_WIDTH - 2 * WALL_INSET) / 64.0, 0),
		Vector2((ARENA_WIDTH - 2 * WALL_INSET) / 64.0, (ARENA_HEIGHT - 2 * WALL_INSET) / 64.0),
		Vector2(0, (ARENA_HEIGHT - 2 * WALL_INSET) / 64.0),
	])
	WobbleSprite.apply_to(floor, FLOOR_WOBBLE_INTENSITY)
	arena.add_child(floor)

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
	var arena_node := parent.get_parent()
	var visual := Polygon2D.new()
	visual.name = name_ + "_Visual"
	visual.position = center - size / 2.0
	visual.color = Color(0.10, 0.10, 0.18, 1.0)  # Crayon Black
	visual.polygon = PackedVector2Array([
		Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(0, size.y),
	])
	arena_node.add_child(visual)

	var wall := StaticBody2D.new()
	wall.name = name_
	wall.position = center
	wall.collision_layer = 1  # WORLD
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	wall.add_child(shape)
	parent.add_child(wall)
	return wall


func _make_chalk_ring(center: Vector2) -> Polygon2D:
	var radius := 50.0
	var ring := Polygon2D.new()
	ring.position = center
	ring.color = Color(0.11, 0.11, 0.18, 0.4)
	var outer_pts := PackedVector2Array()
	var inner_pts := PackedVector2Array()
	var n_segments := 16
	for i in range(n_segments):
		var angle := i * TAU / n_segments
		var jitter := randf_range(-3.0, 3.0)
		outer_pts.append(Vector2(cos(angle), sin(angle)) * (radius + jitter + 2.0))
		inner_pts.append(Vector2(cos(angle), sin(angle)) * (radius + jitter - 2.0))
	var combined := PackedVector2Array()
	combined.append_array(outer_pts)
	for i in range(inner_pts.size() - 1, -1, -1):
		combined.append(inner_pts[i])
	ring.polygon = combined
	ring.texture = _make_solid_texture(Color.WHITE)
	WobbleSprite.apply_to(ring, RING_WOBBLE_INTENSITY)
	return ring


func _build_stickmen() -> void:
	var stickmen := Node2D.new()
	stickmen.name = "Stickmen"
	add_child(stickmen)

	player = _make_stickman(Vector2(ARENA_WIDTH * 0.35, ARENA_HEIGHT / 2.0), false)
	player.name = "Player"
	stickmen.add_child(player)
	player.died.connect(_on_stickman_died)

	bot = _make_stickman(Vector2(ARENA_WIDTH * 0.65, ARENA_HEIGHT / 2.0), true)
	bot.name = "Bot_1"
	stickmen.add_child(bot)
	bot.died.connect(_on_stickman_died)


func _make_stickman(pos: Vector2, is_bot_flag: bool) -> RigidBody2D:
	# Visual as sibling of the RigidBody2D, synced by stickman.gd (pattern
	# inherited from movement-arena; OQ-10 resolved but the copy keeps what works)
	var visual := Polygon2D.new()
	visual.name = ("Bot" if is_bot_flag else "Player") + "_Visual"
	visual.position = pos
	visual.color = Color(1, 1, 1, 1)
	visual.polygon = PackedVector2Array([
		Vector2(-30, -60), Vector2(30, -60), Vector2(30, 60), Vector2(-30, 60),
	])
	add_child(visual)

	var sm := RigidBody2D.new()
	sm.position = pos
	sm.collision_layer = 2  # STICKMAN
	sm.collision_mask = 3   # WORLD + STICKMAN
	sm.set_script(stickman_script)
	sm.is_bot = is_bot_flag
	sm.visual_node_path = visual.get_path()

	var shape := CollisionShape2D.new()
	var capsule := CapsuleShape2D.new()
	capsule.radius = STICKMAN_CAPSULE_WIDTH / 2.0
	capsule.height = STICKMAN_CAPSULE_HEIGHT
	shape.shape = capsule
	sm.add_child(shape)
	return sm


func _build_swing_arc() -> void:
	# 80° fan, radius = center-to-center reach, drawn in local space pointing +X
	swing_arc = Polygon2D.new()
	swing_arc.name = "SwingArc"
	swing_arc.color = Color(0.10, 0.10, 0.18, 0.25)  # translucent crayon ink
	var pts := PackedVector2Array()
	pts.append(Vector2.ZERO)
	var n := 12
	for i in range(n + 1):
		var ang := deg_to_rad(lerpf(-MOCIO_ARC_HALF_DEG, MOCIO_ARC_HALF_DEG, float(i) / n))
		pts.append(Vector2(cos(ang), sin(ang)) * MOCIO_REACH_CENTER)
	swing_arc.polygon = pts
	swing_arc.visible = false
	swing_arc.z_index = 5
	add_child(swing_arc)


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
	fps_label.size = Vector2(300, 40)
	fps_label.add_theme_color_override("font_color", Color(1, 1, 1))
	fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	fps_label.add_theme_constant_override("outline_size", 4)
	fps_label.add_theme_font_size_override("font_size", 22)
	fps_label.text = "FPS: --"
	hud.add_child(fps_label)

	combat_label = Label.new()
	combat_label.name = "CombatLabel"
	combat_label.position = Vector2(20, 52)
	combat_label.size = Vector2(1200, 40)
	combat_label.add_theme_color_override("font_color", Color(0.18, 0.21, 0.38))
	combat_label.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.7))
	combat_label.add_theme_constant_override("outline_size", 3)
	combat_label.add_theme_font_size_override("font_size", 20)
	combat_label.text = "Player HP: 100   |   Bot HP: 100"
	hud.add_child(combat_label)

	controls_label = Label.new()
	controls_label.name = "ControlsLabel"
	controls_label.position = Vector2(20, ARENA_HEIGHT - 50)
	controls_label.size = Vector2(1240, 30)
	controls_label.add_theme_color_override("font_color", Color(0.18, 0.21, 0.38))
	controls_label.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.7))
	controls_label.add_theme_constant_override("outline_size", 3)
	controls_label.text = "WASD: move  |  LMB: Mocio swing (aim w/ mouse)  |  T: A/B committed vs mouse-tracking  |  B: bot chase  |  K: respawn bot  |  R: reset  |  SPACE: self-kb"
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
