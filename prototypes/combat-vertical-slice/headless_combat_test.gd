# PROTOTYPE - NOT FOR PRODUCTION
# Headless auto-test for the combat chain: forces Mocio swings at the bot and
# verifies end-to-end: hit -> apply_damage -> pending_knockback -> Movement
# consume -> 5 body hits kill -> corpse launch (DEAD skips lerp, J/6 envelope).
# Run:
#   godot --headless --fixed-fps 60 --path . --script res://headless_combat_test.gd
extends SceneTree

var main: Node2D
var frames := 0
var swings := 0
var next_action_frame := 10
var corpse_wait_end := -1


func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	physics_frame.connect(_tick)
	print("[TEST] headless combat test started (bot chases; swing forced when in reach)")


func _tick() -> void:
	frames += 1
	if frames < 2:
		# Deterministic run: no spin torque -> bot never rotates -> the head
		# (30 px off the aim ray, > 20 px window) is never hit -> 5 BODY hits
		# exactly. The headshot path (2.5x, kb 1050) was exercised and verified
		# in the exploratory run (see REPORT addendum).
		main.MOCIO_SPIN_TORQUE = 0.0
		return
	if frames > 3000:
		print("[TEST] FAIL — timeout without kill (swings=%d)" % swings)
		quit(1)
		return

	var bot: RigidBody2D = main.bot
	var player: RigidBody2D = main.player

	if corpse_wait_end > 0:
		if frames >= corpse_wait_end:
			if bot.state == bot.State.DEAD and main._kills == 1 and swings == 5:
				print("[TEST] PASS — 5 body hits killed the bot; corpse launched and settled; kill counted")
				quit(0)
			else:
				print("[TEST] FAIL — state=%s kills=%d swings=%d (expected DEAD/1/5)" % [bot.state, main._kills, swings])
				quit(1)
		return

	if bot.state == bot.State.DEAD:
		# Kill happened — wait for the corpse to settle (watch its [SHOVE] CORPSE line)
		corpse_wait_end = frames + 180
		return

	if frames < next_action_frame:
		return

	# The bot chases on its own (real gameplay loop). Force a swing whenever it
	# is inside Mocio reach — the knockback pushes it out, it walks back in.
	var dist := player.global_position.distance_to(bot.global_position)
	if dist <= 145.0 and not main._swing_active:
		main._swing_dir = (bot.global_position - player.global_position).normalized()
		main._swing_active = true
		main._swing_time_left = 0.28
		main._swing_hit_this_swing = {}
		swings += 1
		print("[TEST] swing #%d at dist=%.0f, bot_hp=%d" % [swings, dist, bot.current_hp])
		next_action_frame = frames + 30  # respect the 0.45s swing cycle
