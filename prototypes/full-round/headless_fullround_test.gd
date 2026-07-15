# PROTOTYPE - NOT FOR PRODUCTION
# Question: Does a full round -- 4 stickmen, 4 weapons, danger zone, round/match
#   lifecycle -- hold 60fps and deliver the pillars? G7: does the kill read as
#   spectacle? G8: is knockback legible in a 4-stickman melee?
# Date: 2026-07-14
#
# Headless auto-test. Waits through ROUND_INTRO, verifies the W-F7 rarity roll
# is deterministic for a fixed seed, force-kills all 3 bots the instant FIGHTING
# begins (so the "player" -- who has no real input in headless mode -- can't be
# hunted down first by an armed bot; that raced in an earlier iteration of this
# test and is documented below), asserts the round win + KILL_SHOT are observed,
# and separately verifies the CRITICAL bomb dead-only-AOE contract (alive target
# -> apply_damage path / dead target -> apply_external_impulse-only path, never
# both) against two dedicated dummy stickmen fully decoupled from the live round.
#
# Run:
#   godot --headless --fixed-fps 60 --path . --script res://headless_fullround_test.gd
#
# Two timing/physics subtleties this test had to work around (both discovered
# by iterating against the actual engine, not assumed up front):
#
# 1. `--fixed-fps 60` disables real-time sync -- the engine blasts through
#    physics frames as fast as the CPU allows, so physics-frame COUNT no longer
#    corresponds to real elapsed time. KILL_SHOT's 1.6s display duration is
#    deliberately measured against REAL wall-clock time in main.gd
#    (Time.get_ticks_msec() -- the slow-mo is a real ~2s beat, not a scaled-time
#    one). This test's overall safety timeout is therefore ALSO wall-clock-based,
#    not frame-count-based, or a fast headless run could spuriously "time out"
#    after only a fraction of a real second has actually elapsed.
# 2. Repositioning an EXISTING RigidBody2D (one of main.stickmen, already live
#    in the round) from a physics_frame-triggered test callback does NOT land --
#    the physics server fights it. This is the exact gotcha
#    combat-vertical-slice's own REPORT.md documented ("Freeze-teleport from
#    within the physics step does not land... the headless test had to switch
#    from teleport-based to chase-based flow because of this"). The bomb
#    dead-only-AOE check below therefore uses two BRAND-NEW dummy stickmen
#    (never touched by bot AI) instead of repositioning live round stickmen --
#    a fresh node's position/velocity assignment lands reliably (same pattern
#    main.gd already uses to place freshly-spawned bombs/projectiles).

extends SceneTree

var main: Node2D
var frames := 0
var _test_start_ms := 0
const TEST_TIMEOUT_MS := 30000  # 30s real time -- generous; the scripted round needs ~2-3s

var rarity_test_done := false
var _kill_test_setup_done := false
var bomb_test_setup_done := false
var bomb_test_done := false
var _kill_shot_seen := false
var _post_round_seen := false
var _fail_reason := ""

var _bomb_pre_dead_hp := 0
var _bomb_alive_pre_hp := 0
var _bomb_spawned_frame := -1
var _bomb_dead_dummy: RigidBody2D
var _bomb_alive_dummy: RigidBody2D


func _initialize() -> void:
	_test_start_ms = Time.get_ticks_msec()
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	physics_frame.connect(_tick)
	print("[TEST] headless full-round test started")
	_test_rarity_determinism()


func _test_rarity_determinism() -> void:
	var a: Array = Weapons.roll_ring_types(42, 0, 4)
	var b: Array = Weapons.roll_ring_types(42, 0, 4)
	if str(a) != str(b):
		_fail("rarity roll not deterministic for the same seed: %s vs %s" % [str(a), str(b)])
		return
	# Godot's RandomNumberGenerator stream for a given seed is an engine internal
	# (not spec'd by the GDD beyond the formula itself), so we don't assert the
	# GDD's illustrative example array verbatim -- we assert (a) determinism and
	# (b) the W-F7 override guarantee (>=1 Mocio per round).
	var has_mocio := false
	for t in a:
		if t == Weapons.MOCIO:
			has_mocio = true
	if not has_mocio:
		_fail("rarity roll produced 0 Mocio rings -- W-F7 override should guarantee >=1")
		return
	rarity_test_done = true
	print("[TEST] rarity determinism OK -- seed(match_id=42, round_n=0) -> %s" % [_names(a)])


func _names(arr: Array) -> Array:
	var out: Array = []
	for t in arr:
		out.append(Weapons.name_of(t))
	return out


func _fail(reason: String) -> void:
	_fail_reason = reason
	print("[TEST] FAIL -- %s" % reason)
	quit(1)


func _tick() -> void:
	frames += 1
	if _fail_reason != "":
		return
	if Time.get_ticks_msec() - _test_start_ms > TEST_TIMEOUT_MS:
		_fail("real-time timeout after %dms (frames=%d)" % [TEST_TIMEOUT_MS, frames])
		return

	# The instant FIGHTING begins, neutralize all 3 bots -- Player becomes the
	# sole survivor deterministically. This must happen on the FIRST FIGHTING
	# tick we observe, before any bot has had a chance to arm itself and hunt
	# the (input-less, headless) player down first.
	if main.rstate == main.RState.FIGHTING and not _kill_test_setup_done:
		_kill_test_setup_done = true
		print("[TEST] FIGHTING entered at frame %d" % frames)
		_setup_kill_test()

	# Deferred until AFTER POST_ROUND (not right after the kill): KILL_SHOT drops
	# Engine.time_scale to 0.05, and main.gd's bomb fuse deliberately uses scaled
	# delta (weapons.md W-F5 kill-shot-freeze interaction note) -- if we started
	# the bomb dummy sub-test during that slow-mo window, 90 physics ticks of
	# mostly-0.05x time wouldn't be enough simulated time to reach the 1.2s fuse.
	# Running it once time_scale is back to 1.0 (post-POST_ROUND) sidesteps that
	# entirely; the dummies are decoupled from RSM/round state so this is safe.
	if _post_round_seen and not bomb_test_setup_done:
		bomb_test_setup_done = true
		_setup_bomb_test()

	if bomb_test_setup_done and not bomb_test_done:
		_tick_bomb_wait()

	if not _kill_shot_seen and main.rstate == main.RState.KILL_SHOT:
		_kill_shot_seen = true
		print("[TEST] KILL_SHOT observed (Engine.time_scale=%.3f)" % Engine.time_scale)

	if not _post_round_seen and main.rstate == main.RState.POST_ROUND:
		_post_round_seen = true
		print("[TEST] POST_ROUND observed -- wins=%s" % str(main.wins_per_stickman))

	_finish_check()


func _setup_kill_test() -> void:
	for i in [1, 2, 3]:
		main.stickmen[i].apply_damage(9999, &"BODY", Vector2.ZERO, null)
	print("[TEST] force-killed Bot_A/B/C in the same frame -- expecting round win for Player")


func _setup_bomb_test() -> void:
	_bomb_dead_dummy = main._make_stickman(false, Color.WHITE, "TestDummyDead", 90)
	main.add_child(_bomb_dead_dummy)
	_bomb_dead_dummy.global_position = Vector2(300, 300)

	_bomb_alive_dummy = main._make_stickman(false, Color.WHITE, "TestDummyAlive", 91)
	main.add_child(_bomb_alive_dummy)
	_bomb_alive_dummy.global_position = Vector2(330, 300)  # 30px from blast center

	_bomb_dead_dummy.apply_damage(999, &"BODY", Vector2.ZERO, null)
	if _bomb_dead_dummy.state != _bomb_dead_dummy.State.DEAD:
		_fail("setup: could not pre-kill the dead-dummy for the bomb contract test")
		return

	_bomb_pre_dead_hp = _bomb_dead_dummy.current_hp
	_bomb_alive_pre_hp = _bomb_alive_dummy.current_hp
	main._spawn_hot_potato_bomb(Vector2(300, 300))
	_bomb_spawned_frame = frames
	print("[TEST] bomb spawned near dead+alive dummies at frame %d" % frames)


func _tick_bomb_wait() -> void:
	# Fuse is 1.2s; give a comfortable settle margin (90 physics ticks @ 1/60s
	# fixed delta = 1.5s of simulated time -- unaffected by time_scale since the
	# bomb hasn't detonated yet, no KILL_SHOT active during this phase).
	if frames - _bomb_spawned_frame < 90:
		return
	var dead_ok: bool = _bomb_dead_dummy.current_hp == _bomb_pre_dead_hp
	var alive_ok: bool = _bomb_alive_dummy.current_hp < _bomb_alive_pre_hp
	if not dead_ok:
		_fail("bomb contract violated: dead dummy's HP changed (%d -> %d) -- apply_damage must NEVER be called on a dead body" % [_bomb_pre_dead_hp, _bomb_dead_dummy.current_hp])
		return
	if not alive_ok:
		_fail("bomb contract violated: alive dummy's HP did not decrease (%d -> %d) -- apply_damage path did not fire" % [_bomb_alive_pre_hp, _bomb_alive_dummy.current_hp])
		return
	print("[TEST] bomb dead-only-AOE contract OK -- dead HP unchanged (%d), alive HP %d -> %d" % [
		_bomb_pre_dead_hp, _bomb_alive_pre_hp, _bomb_alive_dummy.current_hp
	])
	bomb_test_done = true
	_bomb_dead_dummy.queue_free()
	_bomb_alive_dummy.queue_free()


func _finish_check() -> void:
	if not (_post_round_seen and bomb_test_done and rarity_test_done):
		return  # not all pieces ready yet
	if not _kill_shot_seen:
		_fail("round ended without ever observing KILL_SHOT state")
		return
	if main.wins_per_stickman[0] != 1:
		_fail("Player win not credited -- wins=%s (expected [1,0,0,0])" % str(main.wins_per_stickman))
		return
	print("[TEST] PASS -- round win credited, KILL_SHOT observed en route to POST_ROUND, rarity roll deterministic, bomb dead-only-AOE contract verified")
	quit(0)
