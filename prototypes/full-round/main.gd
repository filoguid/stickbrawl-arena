# PROTOTYPE - NOT FOR PRODUCTION
# Question: Does a full round -- 4 stickmen, 4 weapons, danger zone, round/match
#   lifecycle -- hold 60fps and deliver the pillars? G7: does the kill read as
#   spectacle? G8: is knockback legible in a 4-stickman melee?
# Date: 2026-07-14
#
# Arena/scaffold copied from prototypes/combat-vertical-slice/main.gd. This file
# is the "everything else" node: it plays the role of Combat (dispatch), the
# Round State Machine, Weapons (spawn/pickup/drop), Bot AI, and HUD -- all in
# one file, per prototype standards (hardcode freely, no need for separate
# systems when one Node2D script can own the whole loop for a single playtest
# build).
#
# === Deliberate architecture deviations from the approved GDDs (documented) ===
# 1. No persistent "held weapon" node (weapons.md Rule 3 composition). A
#    stickman's `weapon_type`/`weapon_ammo` are pure logical state; there is no
#    hand-anchored sprite that follows the stickman between pickup and use.
#    Reason: our stickmen are rectangles with no hand anchor rig -- building a
#    hand-follow visual is pure production polish, not needed to answer the
#    core question (pacing/legibility/spectacle). Bomb/Banana DO get real
#    dynamic nodes once thrown (bomb.gd / projectile.gd / banana_floor.gd).
# 2. No Arena/Map Loader, no MATCH_SETUP/ERROR states, no Save/Load. Single
#    scene, single arena, loaded once. Between rounds we reset stickmen in
#    place (round_reset()) instead of unloading/reloading the arena scene.
#    match_id is a plain int incremented each auto-restarted match (no persistence).
# 3. Round hard timeout is 120s, not the GDD's 180s -- per this prototype's
#    explicit instructions (danger zone fully closes by 120s in our simplified
#    2-phase model; 180s would leave 60s of "everyone already should be dead"
#    dead air). Documented, not silently changed.
# 4. Danger Zone has NO authored GDD yet. This is a prototype-level model:
#    SAFE (0-60s eff) -> SHRINKING (linear 60-120s eff, radius 613->150px) ->
#    LETHAL (radius pinned at 150px). Round-3 tempo factor 0.75x per RSM Rule 12
#    (60s->45s, 120s->90s). DoT = 5 HP/s via apply_damage, no knockback.
# 5. Weapon-consumed-on-throw timing: Bomb/Banana clear `weapon_type` at THROW
#    time (hands are empty, can pick up something new), not at detonation/floor-
#    trigger time as GDD Rule 2 technically states (that rule is about the
#    logical `held_weapon` NODE reference, which we don't have -- see #1).
# 6. Slingshot ammo does not persist across drop/pickup -- picking up a dropped
#    Slingshot always grants a fresh 3 ammo. Tracking partial ammo on a dropped
#    ring was deemed out of scope for the core question.
# 7. Bomb AOE killer attribution: if the stickman who threw the bomb has since
#    died before detonation, or the bomb was a hot-potato drop, the AOE kill is
#    attributed to `null` ("the arena") -- no posthumous kill credit.
#
# CRITICAL CONTRACT (combat-hit-detection.md Rule 5 / weapons.md Rule 6, verified
# against the GDD verbatim): for Bomb AOE, a LIVE target receives damage+knockback
# ONLY via apply_damage (which internally queues pending_knockback); a DEAD
# target receives ONLY a direct stickman.apply_external_impulse(kb) call. NEVER
# both for the same body. See _on_bomb_detonated().

extends Node2D

# === Arena dimensions (per Arena GDD Rule 6 / combat-vertical-slice) ===
const ARENA_WIDTH := 1280
const ARENA_HEIGHT := 720
const WALL_INSET := 90
const STICKMAN_CAPSULE_WIDTH := 60
const STICKMAN_CAPSULE_HEIGHT := 90
const FLOOR_WOBBLE_INTENSITY := 0.6
const RING_WOBBLE_INTENSITY := 1.0
const ARENA_CENTER := Vector2(640.0, 360.0)

# === RSM (Round State Machine) -- simplified 5-state FSM, see header note #2 ===
enum RState { ROUND_INTRO, FIGHTING, KILL_SHOT, POST_ROUND, MATCH_END }
const STATE_NAMES := ["ROUND_INTRO", "FIGHTING", "KILL_SHOT", "POST_ROUND", "MATCH_END"]

const ROUND_INTRO_DURATION := 2.0          # s, scaled time (RSM Rule 3)
const KILL_SHOT_DISPLAY_MS := 1600         # REAL ms -- deliberately NOT scaled by
                                            # Engine.time_scale (Time.get_ticks_msec
                                            # is wall-clock), so the dramatic slow-mo
                                            # actually lasts 1.6s of real perceived time
const KILL_SHOT_TIME_SCALE := 0.05         # RSM Rule 5
const POST_ROUND_DISPLAY_DURATION := 3.0   # s (RSM Rule 6)
const MATCH_END_DISPLAY_DURATION := 4.0    # s (RSM Rule 7)
const ROUND_HARD_TIMEOUT := 120.0          # s -- see header deviation #3 (GDD: 180s)
const WINS_TO_WIN_MATCH := 2               # RSM Rule 11
const NO_WINNER := -1

# === Danger Zone (prototype-level, see header deviation #4) ===
enum ZonePhase { SAFE, SHRINKING, LETHAL }
const ZONE_PHASE_NAMES := ["SAFE", "SHRINKING", "LETHAL"]
const ZONE_MAX_RADIUS := 613.0
const ZONE_MIN_RADIUS := 150.0
const ZONE_WARN_T := 60.0
const ZONE_LETHAL_T := 120.0
const ZONE_ROUND3_TEMPO := 0.75
const ZONE_DOT_PER_SEC := 5.0

# === Preloaded scripts for dynamically-spawned nodes ===
var stickman_script := preload("res://stickman.gd")
var projectile_script := preload("res://projectile.gd")
var bomb_script := preload("res://bomb.gd")
var banana_floor_script := preload("res://banana_floor.gd")

# === RSM runtime state ===
var rstate: int = RState.ROUND_INTRO
var round_index: int = 0
var match_id: int = 1
var wins_per_stickman: Array = [0, 0, 0, 0]
var _round_timer: float = 0.0
var _state_timer: float = 0.0
var _kill_shot_start_ms: int = 0
var _round_winner: int = NO_WINNER
var _alive_flags: Array = [true, true, true, true]
var _alive_count: int = 4
var _pending_ring_types: Array = []

# === Danger zone runtime ===
var zone_phase: int = ZonePhase.SAFE
var zone_radius: float = ZONE_MAX_RADIUS
var zone_line: Line2D

# === Stickmen ===
var stickmen: Array = []   # 4 RigidBody2D, index 0 = player (RSM canonical index)
var player: RigidBody2D
var swing_arcs: Array = [] # 1 Polygon2D per stickman index (Mocio swing visual)

# === Weapon rings: Array of Dictionary {node, type, pos, used} ===
var rings: Array = []

# UX: show a hint when the player clicks while unarmed (0 = hidden)
var unarmed_hint_until_ms: int = 0

@onready var fps_label: Label
@onready var status_label: Label
@onready var controls_label: Label


func _ready() -> void:
	print("[Main] full-round _ready START")
	_build_arena()
	_build_stickmen()
	_build_swing_arcs()
	_build_zone_visual()
	_build_camera()
	_build_hud()
	_enter_round_intro()
	print("[Main] ready. WASD=move  LMB=attack(context-sensitive)  R=force-reset match")


func _process(_delta: float) -> void:
	if fps_label:
		fps_label.text = "FPS: %d" % Engine.get_frames_per_second()
	if status_label:
		_update_hud_text()


func _physics_process(delta: float) -> void:
	match rstate:
		RState.ROUND_INTRO:
			_tick_round_intro(delta)
		RState.FIGHTING:
			_tick_fighting(delta)
		RState.KILL_SHOT:
			_tick_kill_shot(delta)
		RState.POST_ROUND:
			_tick_post_round(delta)
		RState.MATCH_END:
			_tick_match_end(delta)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"reset_position"):
		print("[Main] manual force-restart requested")
		match_id += 1
		round_index = 0
		wins_per_stickman = [0, 0, 0, 0]
		Engine.time_scale = 1.0
		_enter_round_intro()


# ============================================================
# RSM -- state entry / per-frame tick functions
# ============================================================

func _enter_round_intro() -> void:
	rstate = RState.ROUND_INTRO
	_state_timer = 0.0
	_round_winner = NO_WINNER
	_clear_round_dynamic_nodes()
	_pending_ring_types = Weapons.roll_ring_types(match_id, round_index, 4)
	print("[ROUND] INTRO round=%d/3 match=%d rings=%s" % [
		round_index + 1, match_id, _ring_types_to_names(_pending_ring_types)
	])
	var spawn_points := _get_spawn_points()
	for i in range(4):
		stickmen[i].round_reset(spawn_points[i])
		stickmen[i].mocio_swing_active = false
		swing_arcs[i].visible = false
	zone_phase = ZonePhase.SAFE
	zone_radius = ZONE_MAX_RADIUS
	_alive_flags = [true, true, true, true]
	_alive_count = 4


func _tick_round_intro(delta: float) -> void:
	_state_timer += delta
	if _state_timer >= ROUND_INTRO_DURATION:
		_enter_fighting()


func _enter_fighting() -> void:
	rstate = RState.FIGHTING
	_round_timer = 0.0
	for sm in stickmen:
		sm.request_unfreeze()
	_spawn_rings(_pending_ring_types)
	print("[ROUND] FIGHTING round=%d/3 begins" % (round_index + 1))


func _tick_fighting(delta: float) -> void:
	_round_timer += delta
	_update_zone(delta)
	_update_ring_pickups()
	_update_player_input()
	_update_bot_ai(delta)
	_update_weapons_all(delta)
	if _round_timer >= ROUND_HARD_TIMEOUT and _alive_count > 1:
		_resolve_timeout()


func _on_stickman_died(victim, killer) -> void:
	print("[DIED] %s killed by %s -- corpse keeps simulating" % [
		victim.display_name,
		(killer.display_name if killer != null and is_instance_valid(killer) else "the arena")
	])
	if rstate != RState.FIGHTING:
		return
	_drop_weapon_on_death(victim)
	var idx: int = victim.stickman_index
	if _alive_flags[idx]:
		_alive_flags[idx] = false
		_alive_count -= 1
	call_deferred("_check_win_condition")


func _check_win_condition() -> void:
	if rstate != RState.FIGHTING:
		return
	if _alive_count == 1:
		_round_winner = _first_alive_index()
		_enter_kill_shot()
	elif _alive_count == 0:
		_round_winner = NO_WINNER
		_enter_kill_shot()


func _first_alive_index() -> int:
	for i in range(4):
		if _alive_flags[i]:
			return i
	return NO_WINNER


func _enter_kill_shot() -> void:
	rstate = RState.KILL_SHOT
	Engine.time_scale = KILL_SHOT_TIME_SCALE
	_kill_shot_start_ms = Time.get_ticks_msec()
	var winner_name: String = stickmen[_round_winner].display_name if _round_winner != NO_WINNER else "DRAW (simultaneous deaths)"
	print("[ROUND] KILL_SHOT winner=%s -- time_scale=%.2f for %dms real" % [winner_name, KILL_SHOT_TIME_SCALE, KILL_SHOT_DISPLAY_MS])


func _tick_kill_shot(_delta: float) -> void:
	if Time.get_ticks_msec() - _kill_shot_start_ms >= KILL_SHOT_DISPLAY_MS:
		Engine.time_scale = 1.0
		if _round_winner != NO_WINNER:
			wins_per_stickman[_round_winner] += 1
		_enter_post_round()


func _resolve_timeout() -> void:
	var best_idx := NO_WINNER
	var best_hp := -1
	var tie := false
	for i in range(4):
		if not _alive_flags[i]:
			continue
		var hp: int = stickmen[i].current_hp
		if hp > best_hp:
			best_hp = hp
			best_idx = i
			tie = false
		elif hp == best_hp:
			tie = true
	_round_winner = NO_WINNER if tie else best_idx
	var winner_name: String = stickmen[_round_winner].display_name if _round_winner != NO_WINNER else "DRAW (HP tie)"
	print("[ROUND] TIMEOUT at %.0fs -- winner=%s (highest HP; skip KILL_SHOT, administrative not cinematic)" % [ROUND_HARD_TIMEOUT, winner_name])
	if _round_winner != NO_WINNER:
		wins_per_stickman[_round_winner] += 1
	_enter_post_round()


func _enter_post_round() -> void:
	rstate = RState.POST_ROUND
	_state_timer = 0.0
	for sm in stickmen:
		sm.freeze = true
	print("[ROUND] POST_ROUND wins=%s" % str(wins_per_stickman))


func _tick_post_round(delta: float) -> void:
	_state_timer += delta
	if _state_timer < POST_ROUND_DISPLAY_DURATION:
		return
	var match_over := false
	for w in wins_per_stickman:
		if w >= WINS_TO_WIN_MATCH:
			match_over = true
			break
	if round_index == 2:
		match_over = true  # deciding round always ends the match (RSM F3)
	if match_over:
		_enter_match_end()
	else:
		round_index += 1
		_enter_round_intro()


func _enter_match_end() -> void:
	rstate = RState.MATCH_END
	_state_timer = 0.0
	var winner_idx := NO_WINNER
	for i in range(4):
		if wins_per_stickman[i] >= WINS_TO_WIN_MATCH:
			winner_idx = i
			break
	var winner_name: String = stickmen[winner_idx].display_name if winner_idx != NO_WINNER else "DRAW (no one reached 2 wins)"
	print("[MATCH] END winner=%s wins=%s -- auto-restart in %.0fs" % [winner_name, str(wins_per_stickman), MATCH_END_DISPLAY_DURATION])


func _tick_match_end(delta: float) -> void:
	_state_timer += delta
	if _state_timer >= MATCH_END_DISPLAY_DURATION:
		match_id += 1
		round_index = 0
		wins_per_stickman = [0, 0, 0, 0]
		print("[MATCH] new match begins -- match_id=%d" % match_id)
		_enter_round_intro()


# ============================================================
# Danger Zone (prototype-level model, header deviation #4)
# ============================================================

func _update_zone(delta: float) -> void:
	var is_round3 := round_index == 2
	var factor := ZONE_ROUND3_TEMPO if is_round3 else 1.0
	var t_warn := ZONE_WARN_T * factor
	var t_lethal := ZONE_LETHAL_T * factor

	var new_phase: int
	var new_radius: float
	if _round_timer < t_warn:
		new_phase = ZonePhase.SAFE
		new_radius = ZONE_MAX_RADIUS
	elif _round_timer < t_lethal:
		new_phase = ZonePhase.SHRINKING
		var p: float = (_round_timer - t_warn) / (t_lethal - t_warn)
		new_radius = lerpf(ZONE_MAX_RADIUS, ZONE_MIN_RADIUS, p)
	else:
		new_phase = ZonePhase.LETHAL
		new_radius = ZONE_MIN_RADIUS

	if new_phase != zone_phase:
		print("[ZONE] phase=%s at t=%.1fs (round3_tempo=%s, r=%.0f)" % [
			ZONE_PHASE_NAMES[new_phase], _round_timer, str(is_round3), new_radius
		])
	zone_phase = new_phase
	zone_radius = new_radius
	_draw_zone()

	for sm in stickmen:
		if not sm.is_alive():
			continue
		var d: float = sm.global_position.distance_to(ARENA_CENTER)
		if d > zone_radius:
			sm.zone_dot_accum += ZONE_DOT_PER_SEC * delta
			if sm.zone_dot_accum >= 1.0:
				var whole := int(floor(sm.zone_dot_accum))
				sm.zone_dot_accum -= whole
				var result: Dictionary = sm.apply_damage(whole, &"BODY", Vector2.ZERO, null)
				_report_hit("DangerZone", sm, "Zone", "BODY", 0.0, result)
		else:
			sm.zone_dot_accum = 0.0


func _draw_zone() -> void:
	var pts := PackedVector2Array()
	var n := 48
	for i in range(n):
		var ang := i * TAU / n
		pts.append(ARENA_CENTER + Vector2(cos(ang), sin(ang)) * zone_radius)
	zone_line.points = pts
	zone_line.visible = rstate == RState.FIGHTING


# ============================================================
# Weapon rings -- spawn, pickup, drop-on-death (weapons.md Rule 2/8/9)
# ============================================================

func _get_ring_positions() -> Array:
	return [
		Vector2(ARENA_WIDTH * 0.25, ARENA_HEIGHT * 0.25),
		Vector2(ARENA_WIDTH * 0.75, ARENA_HEIGHT * 0.25),
		Vector2(ARENA_WIDTH * 0.25, ARENA_HEIGHT * 0.75),
		Vector2(ARENA_WIDTH * 0.75, ARENA_HEIGHT * 0.75),
	]


func _get_spawn_points() -> Array:
	return [
		Vector2(ARENA_WIDTH * 0.15, ARENA_HEIGHT * 0.15),
		Vector2(ARENA_WIDTH * 0.85, ARENA_HEIGHT * 0.15),
		Vector2(ARENA_WIDTH * 0.15, ARENA_HEIGHT * 0.85),
		Vector2(ARENA_WIDTH * 0.85, ARENA_HEIGHT * 0.85),
	]


func _ring_types_to_names(types: Array) -> String:
	var names := []
	for t in types:
		names.append(Weapons.name_of(t))
	return str(names)


func _spawn_rings(types: Array) -> void:
	var positions := _get_ring_positions()
	for i in range(types.size()):
		var t: int = types[i]
		var node := _make_ring_visual(positions[i], t)
		rings.append({"node": node, "type": t, "pos": positions[i], "used": false})
		print("[RING] ring=%d pos=%s type=%s (W-F7 rarity roll)" % [i, str(positions[i]), Weapons.name_of(t)])


func _update_ring_pickups() -> void:
	for entry in rings.duplicate():
		if entry.used:
			continue
		for sm in stickmen:
			if not sm.is_alive():
				continue
			if Time.get_ticks_msec() < sm.pickup_immune_until_ms:
				continue
			if sm.global_position.distance_to(entry.pos) <= 40.0:
				_pickup_weapon(sm, entry)
				break


func _pickup_weapon(sm, entry) -> void:
	entry.used = true
	_free_ring_entry(entry)
	if sm.weapon_type != Weapons.NONE:
		# Option A (weapons.md Rule 2): drop current + grab new
		_drop_weapon_ring(sm, sm.global_position)
	sm.weapon_type = entry.type
	sm.weapon_ammo = Weapons.SLING_AMMO_MAX if entry.type == Weapons.SLINGSHOT else 0
	sm.pickup_immune_until_ms = Time.get_ticks_msec() + 500
	print("[RING] %s picked up %s" % [sm.display_name, Weapons.name_of(entry.type)])


func _drop_weapon_ring(sm, pos: Vector2) -> void:
	var t: int = sm.weapon_type
	var node := _make_ring_visual(pos, t)
	rings.append({"node": node, "type": t, "pos": pos, "used": false})


func _drop_weapon_on_death(victim) -> void:
	var t: int = victim.weapon_type
	if t == Weapons.NONE:
		return
	var pos: Vector2 = victim.global_position
	match t:
		Weapons.BOMB:
			_spawn_hot_potato_bomb(pos)
		Weapons.BANANA:
			_spawn_banana_floor(pos)
		_:
			_drop_weapon_ring(victim, pos)
	victim.weapon_type = Weapons.NONE


func _free_ring_entry(entry) -> void:
	if is_instance_valid(entry.node):
		var label = entry.node.get_meta("label_ref", null)
		if label != null and is_instance_valid(label):
			label.queue_free()
		entry.node.queue_free()


func _clear_round_dynamic_nodes() -> void:
	for entry in rings:
		_free_ring_entry(entry)
	rings.clear()
	for child in get_children():
		var scr = child.get_script()
		if scr == bomb_script or scr == projectile_script or scr == banana_floor_script:
			child.queue_free()


# ============================================================
# Weapon use dispatch ("Combat") -- Mocio / Slingshot / Bomb / Banana
# ============================================================

func _update_weapons_all(delta: float) -> void:
	for sm in stickmen:
		if not sm.is_alive():
			# BUG FIX 2026-07-14: a stickman that dies mid-swing left its arc
			# Polygon2D visible forever (playtest: "strisciate dei colpi").
			sm.mocio_swing_active = false
			swing_arcs[sm.stickman_index].visible = false
			continue
		_update_mocio(sm, delta)
		_update_slingshot(sm, delta)
		_try_throw_bomb_or_banana(sm)


func _report_hit(attacker_name: String, target, weapon_name: String, loc: String, kb_mag: float, result: Dictionary) -> void:
	if result.get("final_damage", 0) <= 0:
		return
	print("[HIT] %s -> %s weapon=%s loc=%s dmg=%d kb=%.0f hp_after=%d" % [
		attacker_name, target.display_name, weapon_name, loc, result.final_damage, kb_mag, result.hp_after
	])
	if result.was_lethal:
		print("[KILL] %s finished %s with %s (%s)" % [attacker_name, target.display_name, weapon_name, loc])


# --- Mocio (weapons.md Rule 4) ---

func _update_mocio(sm, delta: float) -> void:
	sm.mocio_cooldown = maxf(sm.mocio_cooldown - delta, 0.0)
	if sm.weapon_type != Weapons.MOCIO:
		sm.mocio_swing_active = false
		_update_swing_visual(sm)
		return

	if sm.attack_just_pressed and sm.mocio_cooldown <= 0.0:
		sm.mocio_cooldown = Weapons.MOCIO_SWING_CYCLE
		sm.mocio_swing_active = true
		sm.mocio_swing_time_left = Weapons.MOCIO_SWING_DURATION
		sm.mocio_hit_this_swing.clear()
		sm.mocio_swing_dir = sm.aim_direction if sm.aim_direction != Vector2.ZERO else Vector2.RIGHT

	if sm.mocio_swing_active:
		sm.mocio_swing_time_left -= delta
		if sm.mocio_swing_time_left <= 0.0:
			sm.mocio_swing_active = false
		else:
			_resolve_mocio_hits(sm)

	_update_swing_visual(sm)


func _resolve_mocio_hits(attacker) -> void:
	for target in stickmen:
		if target == attacker or not target.is_alive():
			continue
		if attacker.mocio_hit_this_swing.has(target):
			continue
		var to_target: Vector2 = target.global_position - attacker.global_position
		if to_target.length() > Weapons.MOCIO_REACH_CENTER:
			continue
		if absf(rad_to_deg(attacker.mocio_swing_dir.angle_to(to_target.normalized()))) > Weapons.MOCIO_ARC_HALF_DEG:
			continue
		attacker.mocio_hit_this_swing[target] = true
		_dispatch_mocio_hit(attacker, target)


func _dispatch_mocio_hit(attacker, target) -> void:
	var head_pos: Vector2 = target.global_position + Weapons.HEAD_LOCAL_OFFSET.rotated(target.rotation)
	var to_head: Vector2 = head_pos - attacker.global_position
	var along: float = to_head.dot(attacker.mocio_swing_dir)
	var is_head: bool = along > 0.0 and (to_head - attacker.mocio_swing_dir * along).length() <= Weapons.HEAD_AIM_RADIUS

	var loc: StringName = &"HEAD" if is_head else &"BODY"
	var kb_mag: float = Weapons.MOCIO_KNOCKBACK_HEAD if is_head else Weapons.MOCIO_KNOCKBACK
	var dir: Vector2 = (target.global_position - attacker.global_position)
	dir = dir.normalized() if dir != Vector2.ZERO else Vector2.RIGHT
	var kb: Vector2 = dir * kb_mag

	var result: Dictionary = target.apply_damage(Weapons.MOCIO_DAMAGE, loc, kb, attacker)
	if result.final_damage == 0:
		return
	target.apply_torque_impulse(signf(randf_range(-1.0, 1.0)) * Weapons.MOCIO_SPIN_TORQUE)
	_report_hit(attacker.display_name, target, "Mocio", String(loc), kb_mag, result)


func _update_swing_visual(sm) -> void:
	var arc: Polygon2D = swing_arcs[sm.stickman_index]
	if sm.mocio_swing_active:
		arc.visible = true
		arc.global_position = sm.global_position
		var sweep: float = 1.0 - (sm.mocio_swing_time_left / Weapons.MOCIO_SWING_DURATION)
		arc.rotation = sm.mocio_swing_dir.angle() + deg_to_rad(lerpf(-15.0, 15.0, sweep))
	else:
		arc.visible = false


# --- Slingshot (weapons.md Rule 5) ---

func _update_slingshot(sm, delta: float) -> void:
	sm.slingshot_reload_timer = maxf(sm.slingshot_reload_timer - delta, 0.0)
	if sm.weapon_type != Weapons.SLINGSHOT:
		sm.slingshot_aiming = false
		return
	if sm.slingshot_reload_timer > 0.0:
		sm.slingshot_aiming = false
		return

	if sm.attack_just_pressed and not sm.slingshot_aiming:
		sm.slingshot_aiming = true
		sm.slingshot_aim_time = 0.0

	if sm.slingshot_aiming:
		sm.slingshot_aim_time += delta
		var should_fire: bool = sm.attack_just_released or sm.slingshot_aim_time >= Weapons.SLING_AIM_MAX_HOLD
		if should_fire:
			_fire_slingshot(sm)
			sm.slingshot_aiming = false


func _fire_slingshot(sm) -> void:
	var dir: Vector2 = sm.aim_direction if sm.aim_direction != Vector2.ZERO else Vector2.RIGHT
	_spawn_projectile(sm, Weapons.SLINGSHOT, dir, Weapons.SLING_PROJECTILE_SPEED, Weapons.SLING_MAX_DISTANCE)
	sm.weapon_ammo -= 1
	sm.slingshot_reload_timer = Weapons.SLING_RELOAD_TIME
	print("[FIRE] %s fired Slingshot (ammo left=%d)" % [sm.display_name, sm.weapon_ammo])
	if sm.weapon_ammo <= 0:
		sm.weapon_type = Weapons.NONE  # consumed after 3rd shot -- no ring spawned (Rule 2)


# --- Bomb / Banana (weapons.md Rule 6/7) -- single-press throw ---

func _try_throw_bomb_or_banana(sm) -> void:
	if not sm.attack_just_pressed:
		return
	if sm.weapon_type == Weapons.BOMB:
		_throw_bomb(sm)
	elif sm.weapon_type == Weapons.BANANA:
		_throw_banana(sm)


func _aim_distance(sm) -> float:
	if sm == player:
		return sm.global_position.distance_to(get_global_mouse_position())
	return sm.ai_target_distance


func _throw_bomb(sm) -> void:
	var dir: Vector2 = sm.aim_direction if sm.aim_direction != Vector2.ZERO else Vector2.RIGHT
	var dist: float = clampf(_aim_distance(sm), 8.0, Weapons.BOMB_MAX_THROW_DISTANCE)

	var bomb := RigidBody2D.new()
	bomb.set_script(bomb_script)
	var visual := Polygon2D.new()
	visual.polygon = PackedVector2Array([Vector2(-14, -14), Vector2(14, -14), Vector2(14, 14), Vector2(-14, 14)])
	visual.color = Color(0.15, 0.13, 0.16)
	WobbleSprite.apply_to(visual, 1.0)
	bomb.add_child(visual)
	var shape := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = 16.0
	shape.shape = circ
	bomb.add_child(shape)
	bomb.visual = visual
	bomb.velocity = dir * Weapons.BOMB_THROW_SPEED
	bomb.flight_distance = dist
	bomb.thrower = sm
	bomb.detonated.connect(_on_bomb_detonated)
	add_child(bomb)
	bomb.global_position = sm.global_position + dir * 45.0

	sm.weapon_type = Weapons.NONE  # hands empty the instant it's thrown -- see header deviation #5
	print("[THROW] %s threw Bomb toward %s (clamped dist=%.0f)" % [sm.display_name, str(dir.round()), dist])


func _spawn_hot_potato_bomb(pos: Vector2) -> void:
	var bomb := RigidBody2D.new()
	bomb.set_script(bomb_script)
	var visual := Polygon2D.new()
	visual.polygon = PackedVector2Array([Vector2(-14, -14), Vector2(14, -14), Vector2(14, 14), Vector2(-14, 14)])
	visual.color = Color(0.15, 0.13, 0.16)
	WobbleSprite.apply_to(visual, 1.0)
	bomb.add_child(visual)
	var shape := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = 16.0
	shape.shape = circ
	bomb.add_child(shape)
	bomb.visual = visual
	bomb.velocity = Vector2.ZERO
	bomb.flight_distance = 0.0
	bomb.thrower = null  # no posthumous kill credit -- see header deviation #7
	bomb.detonated.connect(_on_bomb_detonated)
	add_child(bomb)
	bomb.global_position = pos
	bomb.land_instantly()


func _on_bomb_detonated(bomb, pos: Vector2) -> void:
	var space := get_world_2d().direct_space_state
	var query := PhysicsShapeQueryParameters2D.new()
	var circ := CircleShape2D.new()
	circ.radius = Weapons.BOMB_RADIUS
	query.shape = circ
	query.transform = Transform2D(0.0, pos)
	query.collision_mask = 2  # STICKMAN layer (combat-hit-detection.md Rule 5)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var results: Array = space.intersect_shape(query, 8)

	var attacker_name: String = bomb.thrower.display_name if (bomb.thrower != null and is_instance_valid(bomb.thrower)) else "Bomb"
	var already: Dictionary = {}
	for r in results:
		var body = r.collider
		if body == null or already.has(body):
			continue
		already[body] = true
		if not (body is RigidBody2D) or not body.has_method("is_alive"):
			continue
		var d: float = pos.distance_to(body.global_position)
		var dmg: int = Weapons.aoe_damage(d, Weapons.BOMB_RADIUS)
		var kb_mag: float = Weapons.aoe_knockback(d, Weapons.BOMB_RADIUS)
		var dir: Vector2 = body.global_position - pos
		dir = dir.normalized() if dir != Vector2.ZERO else Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
		var kb: Vector2 = dir * kb_mag

		# === CRITICAL CONTRACT: dead-only AOE model (combat-hit-detection.md Rule 5) ===
		if body.is_alive():
			var result: Dictionary = body.apply_damage(dmg, &"BODY", kb, bomb.thrower)
			_report_hit(attacker_name, body, "Bomb", "BODY", kb_mag, result)
		else:
			body.apply_external_impulse(kb)  # corpse-only direct path -- NEVER apply_damage here


# --- Banana (weapons.md Rule 7) ---

func _throw_banana(sm) -> void:
	var dir: Vector2 = sm.aim_direction if sm.aim_direction != Vector2.ZERO else Vector2.RIGHT
	_spawn_projectile(sm, Weapons.BANANA, dir, Weapons.BANANA_THROW_SPEED, Weapons.BANANA_MAX_DISTANCE)
	sm.weapon_type = Weapons.NONE  # consumed on throw -- see header deviation #5
	print("[THROW] %s threw Banana toward %s" % [sm.display_name, str(dir.round())])


func _spawn_projectile(owner_sm, kind: int, dir: Vector2, speed: float, max_dist: float) -> void:
	var proj := Area2D.new()
	proj.set_script(projectile_script)
	var visual := Polygon2D.new()
	visual.polygon = PackedVector2Array([Vector2(-6, -6), Vector2(6, -6), Vector2(6, 6), Vector2(-6, 6)])
	visual.color = Color(1.0, 0.85, 0.2) if kind == Weapons.SLINGSHOT else Color(0.95, 0.85, 0.15)
	proj.add_child(visual)
	var shape := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = 8.0
	shape.shape = circ
	proj.add_child(shape)
	proj.kind = kind
	proj.velocity = dir * speed
	proj.max_distance = max_dist
	proj.owner_stickman = owner_sm
	proj.stickmen_ref = stickmen
	proj.landed.connect(_on_projectile_landed)
	add_child(proj)
	proj.global_position = owner_sm.global_position + dir * 45.0


func _on_projectile_landed(proj, pos: Vector2, target, hit_location: String) -> void:
	if target != null and is_instance_valid(target) and target.is_alive():
		var kind: int = proj.kind
		var owner = proj.owner_stickman
		var dmg: int = Weapons.SLING_DAMAGE if kind == Weapons.SLINGSHOT else Weapons.BANANA_DIRECT_DAMAGE
		var base_kb: float = Weapons.SLING_KNOCKBACK if kind == Weapons.SLINGSHOT else Weapons.BANANA_DIRECT_KNOCKBACK
		var is_head: bool = hit_location == "HEAD"
		var kb_mag: float = base_kb * (Weapons.HEAD_KNOCKBACK_SCALAR if is_head else 1.0)
		var dir: Vector2 = target.global_position - pos
		dir = dir.normalized() if dir != Vector2.ZERO else Vector2.RIGHT
		var kb: Vector2 = dir * kb_mag
		var result: Dictionary = target.apply_damage(dmg, (&"HEAD" if is_head else &"BODY"), kb, owner)
		var attacker_name: String = owner.display_name if (owner != null and is_instance_valid(owner)) else "?"
		_report_hit(attacker_name, target, Weapons.name_of(kind), hit_location, kb_mag, result)

	if proj.kind == Weapons.BANANA:
		_spawn_banana_floor(pos)


func _spawn_banana_floor(pos: Vector2) -> void:
	var bf := Area2D.new()
	bf.set_script(banana_floor_script)
	var visual := Polygon2D.new()
	var pts := PackedVector2Array()
	var n := 12
	for i in range(n):
		var ang := i * TAU / n
		pts.append(Vector2(cos(ang), sin(ang)) * Weapons.BANANA_PEEL_RADIUS)
	visual.polygon = pts
	visual.color = Color(0.95, 0.85, 0.15, 0.85)
	bf.add_child(visual)
	var shape := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = Weapons.BANANA_PEEL_RADIUS
	shape.shape = circ
	bf.add_child(shape)
	bf.triggered.connect(_on_banana_triggered)
	add_child(bf)
	bf.global_position = pos
	print("[BANANA] floor peel spawned at %s (arms in %.1fs, lifetime %.1fs)" % [
		str(pos.round()), Weapons.BANANA_PEEL_ARM_DELAY, Weapons.BANANA_PEEL_LIFETIME
	])


func _on_banana_triggered(_bf, victim) -> void:
	var dir := Vector2.RIGHT.rotated(randf_range(0.0, TAU))
	victim.apply_external_impulse(dir * Weapons.BANANA_SLIP_KNOCKBACK)
	print("[SLIP] %s slipped on a banana peel -- kb=%.0f dir=%s (no damage, no reactions, bypasses H&D)" % [
		victim.display_name, Weapons.BANANA_SLIP_KNOCKBACK, str(dir.round())
	])


# ============================================================
# Player input + Bot AI (uniform input_vector/attack_* interface, Movement Rule 8)
# ============================================================

func _update_player_input() -> void:
	player.input_vector = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	var to_mouse: Vector2 = get_global_mouse_position() - player.global_position
	if to_mouse.length() > 1.0:
		player.aim_direction = to_mouse.normalized()
	player.attack_just_pressed = Input.is_action_just_pressed(&"attack")
	player.attack_held = Input.is_action_pressed(&"attack")
	player.attack_just_released = Input.is_action_just_released(&"attack")
	# UX FIX 2026-07-16 (playtest: "non riesco a colpire, non mi e' chiaro il comando"):
	# clicking while UNARMED silently did nothing. Give explicit feedback.
	if player.attack_just_pressed and player.weapon_type == Weapons.NONE:
		unarmed_hint_until_ms = Time.get_ticks_msec() + 2000
		print("[HINT] player clicked while UNARMED -- walk into a chalk ring to grab a weapon")


func _update_bot_ai(_delta: float) -> void:
	for sm in stickmen:
		if sm == player or not sm.is_alive():
			continue
		_drive_bot(sm)


func _drive_bot(bot) -> void:
	bot.attack_just_pressed = false
	bot.attack_just_released = false

	var nearest = null
	var nearest_d := INF
	for other in stickmen:
		if other == bot or not other.is_alive():
			continue
		var d: float = bot.global_position.distance_to(other.global_position)
		if d < nearest_d:
			nearest_d = d
			nearest = other

	if nearest == null:
		bot.input_vector = Vector2.ZERO
		return

	if bot.weapon_type == Weapons.NONE:
		var ring = _nearest_ring(bot)
		if ring == null:
			bot.input_vector = Vector2.ZERO
		else:
			var to_ring: Vector2 = ring.pos - bot.global_position
			if to_ring.length() > 1.0:
				bot.input_vector = to_ring.normalized()
				bot.aim_direction = to_ring.normalized()
			else:
				bot.input_vector = Vector2.ZERO
		return

	var to_enemy: Vector2 = nearest.global_position - bot.global_position
	if to_enemy.length() > 1.0:
		bot.aim_direction = to_enemy.normalized()
	bot.ai_target_distance = nearest_d

	match bot.weapon_type:
		Weapons.MOCIO:
			if nearest_d <= 100.0:
				bot.input_vector = Vector2.ZERO
				bot.attack_just_pressed = true
			else:
				bot.input_vector = bot.aim_direction
		Weapons.SLINGSHOT:
			if nearest_d >= 200.0 and nearest_d <= 500.0:
				bot.input_vector = Vector2.ZERO
				if not bot.slingshot_aiming:
					bot.attack_just_pressed = true
				elif bot.slingshot_aim_time >= 0.3:
					bot.attack_just_released = true
			else:
				bot.input_vector = bot.aim_direction
		Weapons.BOMB:
			if nearest_d <= Weapons.BOMB_MAX_THROW_DISTANCE:
				bot.input_vector = Vector2.ZERO
				bot.attack_just_pressed = true
			else:
				bot.input_vector = bot.aim_direction
		Weapons.BANANA:
			if nearest_d <= 400.0:
				bot.input_vector = Vector2.ZERO
				bot.attack_just_pressed = true
			else:
				bot.input_vector = bot.aim_direction


func _nearest_ring(bot):
	var best = null
	var best_d := INF
	for entry in rings:
		if entry.used:
			continue
		var d: float = bot.global_position.distance_to(entry.pos)
		if d < best_d:
			best_d = d
			best = entry
	return best


# ============================================================
# Build helpers -- arena, stickmen, swing arcs, zone visual, camera, HUD
# (copied/adapted from combat-vertical-slice/main.gd)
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


func _make_ring_visual(pos: Vector2, t: int) -> Polygon2D:
	var radius := 40.0
	var ring := Polygon2D.new()
	ring.position = pos
	ring.color = Weapons.halo_color(t)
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
	add_child(ring)

	var label := Label.new()
	label.text = Weapons.name_of(t)
	label.position = pos + Vector2(-40, -radius - 26)
	label.size = Vector2(80, 20)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(0.1, 0.1, 0.18))
	label.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.8))
	label.add_theme_constant_override("outline_size", 3)
	add_child(label)
	ring.set_meta("label_ref", label)
	return ring


func _build_stickmen() -> void:
	var container := Node2D.new()
	container.name = "Stickmen"
	add_child(container)

	var colors := [
		Color(0.91, 0.51, 0.60),  # Player -- Mr. Sketch Pink #E8829A
		Color(0.42, 0.68, 0.84),  # Bot A -- sky blue
		Color(0.45, 0.72, 0.45),  # Bot B -- green
		Color(0.85, 0.55, 0.25),  # Bot C -- amber
	]
	var names := ["Player", "Bot_A", "Bot_B", "Bot_C"]

	for i in range(4):
		var is_bot_flag: bool = i != 0
		var sm := _make_stickman(is_bot_flag, colors[i], names[i], i)
		container.add_child(sm)
		sm.died.connect(_on_stickman_died)
		stickmen.append(sm)
	player = stickmen[0]


func _make_stickman(is_bot_flag: bool, color: Color, name_str: String, index: int) -> RigidBody2D:
	var visual := Polygon2D.new()
	visual.name = name_str + "_Visual"
	visual.color = Color(1, 1, 1, 1)
	visual.polygon = PackedVector2Array([
		Vector2(-30, -60), Vector2(30, -60), Vector2(30, 60), Vector2(-30, 60),
	])
	add_child(visual)

	var sm := RigidBody2D.new()
	sm.name = name_str
	sm.collision_layer = 2  # STICKMAN
	sm.collision_mask = 3   # WORLD + STICKMAN
	sm.set_script(stickman_script)
	sm.is_bot = is_bot_flag
	sm.bot_color_modulate = color
	sm.display_name = name_str
	sm.stickman_index = index
	sm.visual_node_path = visual.get_path()

	var shape := CollisionShape2D.new()
	var capsule := CapsuleShape2D.new()
	capsule.radius = STICKMAN_CAPSULE_WIDTH / 2.0
	capsule.height = STICKMAN_CAPSULE_HEIGHT
	shape.shape = capsule
	sm.add_child(shape)
	return sm


func _build_swing_arcs() -> void:
	for _i in range(4):
		var arc := Polygon2D.new()
		arc.color = Color(0.10, 0.10, 0.18, 0.22)
		var pts := PackedVector2Array()
		pts.append(Vector2.ZERO)
		var n := 12
		for j in range(n + 1):
			var ang := deg_to_rad(lerpf(-Weapons.MOCIO_ARC_HALF_DEG, Weapons.MOCIO_ARC_HALF_DEG, float(j) / n))
			pts.append(Vector2(cos(ang), sin(ang)) * Weapons.MOCIO_REACH_CENTER)
		arc.polygon = pts
		arc.visible = false
		arc.z_index = 5
		add_child(arc)
		swing_arcs.append(arc)


func _build_zone_visual() -> void:
	zone_line = Line2D.new()
	zone_line.name = "DangerZoneLine"
	zone_line.width = 4.0
	zone_line.default_color = Color(0.82, 0.18, 0.18, 0.85)  # Crayon Red
	zone_line.closed = true
	zone_line.z_index = 8
	add_child(zone_line)


func _build_camera() -> void:
	var cam := Camera2D.new()
	cam.name = "Camera2D"
	cam.position = ARENA_CENTER
	cam.zoom = Vector2.ONE
	cam.enabled = true
	add_child(cam)


func _build_hud() -> void:
	var hud := CanvasLayer.new()
	hud.name = "HUD"
	add_child(hud)

	fps_label = Label.new()
	fps_label.name = "FPSLabel"
	fps_label.position = Vector2(20, 12)
	fps_label.size = Vector2(300, 30)
	fps_label.add_theme_color_override("font_color", Color(1, 1, 1))
	fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	fps_label.add_theme_constant_override("outline_size", 4)
	fps_label.add_theme_font_size_override("font_size", 20)
	fps_label.text = "FPS: --"
	hud.add_child(fps_label)

	status_label = Label.new()
	status_label.name = "StatusLabel"
	status_label.position = Vector2(20, 40)
	status_label.size = Vector2(1240, 180)
	status_label.add_theme_color_override("font_color", Color(0.14, 0.16, 0.30))
	status_label.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.75))
	status_label.add_theme_constant_override("outline_size", 3)
	status_label.add_theme_font_size_override("font_size", 18)
	hud.add_child(status_label)

	controls_label = Label.new()
	controls_label.name = "ControlsLabel"
	controls_label.position = Vector2(20, ARENA_HEIGHT - 34)
	controls_label.size = Vector2(1240, 30)
	controls_label.add_theme_color_override("font_color", Color(0.14, 0.16, 0.30))
	controls_label.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.75))
	controls_label.add_theme_constant_override("outline_size", 3)
	controls_label.text = "WASD move | LMB attack (Mocio swing / Slingshot hold-aim-release / Bomb+Banana throw) | R force-restart match"
	hud.add_child(controls_label)


func _update_hud_text() -> void:
	var lines: Array = []
	lines.append("State: %s | Round %d/3 | Match %d | Wins: %s" % [
		STATE_NAMES[rstate], round_index + 1, match_id, str(wins_per_stickman)
	])
	lines.append("Round Timer: %.1fs / %.0fs | Zone: %s (r=%.0f px)" % [
		_round_timer, ROUND_HARD_TIMEOUT, ZONE_PHASE_NAMES[zone_phase], zone_radius
	])
	for sm in stickmen:
		var w := Weapons.name_of(sm.weapon_type)
		var ammo_str := (" ammo=%d" % sm.weapon_ammo) if sm.weapon_type == Weapons.SLINGSHOT else ""
		var st := "DEAD" if not sm.is_alive() else "alive"
		lines.append("%s: HP %d [%s] weapon=%s%s" % [sm.display_name, sm.current_hp, st, w, ammo_str])
	if player.weapon_type == Weapons.NONE and player.is_alive() and rstate == RState.FIGHTING:
		lines.append(">>> SEI DISARMATO — cammina dentro un cerchio di gesso per raccogliere un'arma <<<")
	status_label.text = "\n".join(lines)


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
