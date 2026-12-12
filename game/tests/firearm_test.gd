extends Node
## Firearm acceptance probe for E3-2.
##
## Exercises weapon switching, the first-person pistol view, aim, hitscan
## damage, headshots, fire-rate gating, reload bookkeeping, muzzle/tracer
## feedback, pedestrian and dummy hit reactions, wall blocking, vehicle
## lockout, and the arm animation. Run:
##   Godot --headless --path game res://tests/firearm_test.tscn
## Exits non-zero on failure so CI can gate on it.

const MAX_SHOT_USEC := 3000

var failures := 0
var scene: Node = null
var player: PlayerController = null
var firearm: FirearmController = null
var dummy: TrainingDummy = null
var hud: HUD = null
var animator: PunchAnimator = null
var civilian: Pedestrian = null
var police: PoliceDirector = null
var max_shot_usec := 0
var _last_shot_hit := true
var _last_shot_headshot := false
var _wall: StaticBody3D = null
var _parked_civilians: Array[Pedestrian] = []


func _ready() -> void:
	SaveManager.use_test_storage()
	var packed := load("res://scenes/main.tscn") as PackedScene
	scene = packed.instantiate()
	add_child(scene)
	await _wait_physics(20)

	player = get_tree().get_first_node_in_group("player") as PlayerController
	for node in get_tree().get_nodes_in_group("melee_targets"):
		if node is TrainingDummy:
			dummy = node
			break
	hud = scene.get_node_or_null("HUD") as HUD
	animator = player.get_node_or_null("PunchAnimator") as PunchAnimator
	firearm = player.get_node_or_null("Firearm") as FirearmController
	police = scene.get_node_or_null("Police") as PoliceDirector
	if player == null or dummy == null or hud == null or animator == null or firearm == null:
		_fail("main scene did not expose player, firearm, dummy, HUD, and animator")
		_finish()
		return
	# The firearm probe is not a police test. Freeze the response so scripted
	# shots at the dummy cannot turn into a live chase that damages the player.
	if police != null:
		police.set_process(false)
		for officer in police.officers:
			officer.set_physics_process(false)
	firearm.shot_fired.connect(_on_shot_fired)
	_park_civilians()
	_warm_up_trace()

	_check_bindings()
	_check_initial_state()
	await _check_equip_and_aim()
	await _check_fire_and_damage()
	await _check_headshots()
	await _check_reload()
	await _check_loot_pickups()
	await _check_aim_panic()
	await _check_pedestrian_reactions()
	await _check_wall_and_vehicle()
	await _check_animation()
	await _check_weapon_switch()
	await _check_police_targets()
	_check_audio()
	await _cleanup()
	_finish()


func _check_bindings() -> void:
	var setup := get_node_or_null("/root/InputSetup")
	_check(setup != null, "input setup autoload exists")
	if setup == null:
		return
	_check(setup.has_keyboard_binding("weapon_fists"), "fists slot has a keyboard binding")
	_check(setup.has_keyboard_binding("weapon_pistol"), "pistol slot has a keyboard binding")
	_check(setup.has_keyboard_binding("reload"), "reload has a keyboard binding")
	_check(setup.has_gamepad_binding("weapon_fists"), "fists slot has a gamepad binding")
	_check(setup.has_gamepad_binding("weapon_pistol"), "pistol slot has a gamepad binding")
	_check(setup.has_gamepad_binding("reload"), "reload has a gamepad binding")
	_check(_has_joy_button("weapon_fists", JOY_BUTTON_DPAD_LEFT), "fists is D-pad Left")
	_check(_has_joy_button("weapon_pistol", JOY_BUTTON_DPAD_RIGHT), "pistol is D-pad Right")
	_check(_has_joy_button("reload", JOY_BUTTON_DPAD_UP), "reload is D-pad Up")
	_check(_has_joy_button("attack", JOY_BUTTON_RIGHT_SHOULDER), "fire stays on RB / R1")
	_check(_has_joy_button("block", JOY_BUTTON_LEFT_SHOULDER), "aim stays on LB / L1")
	_check(not _has_joy_button("weapon_pistol", JOY_BUTTON_X), "weapon switch does not steal interact")
	_check(not _has_joy_button("weapon_pistol", JOY_BUTTON_Y), "weapon switch does not steal vehicles")


func _check_initial_state() -> void:
	_check(not firearm.is_armed(), "player starts with fists equipped")
	_check(firearm.magazine == FirearmController.MAGAZINE_SIZE, "pistol starts with a full magazine")
	_check(firearm.reserve == FirearmController.STARTING_RESERVE, "pistol starts with reserve ammo")
	_check(firearm.shots_fired == 0, "no shots have been fired")
	var gun := _gun_node()
	_check(gun != null and not gun.visible, "holstered pistol is hidden")
	_check(not hud.weapon_panel.visible, "ammo panel is hidden while unarmed")
	_check(hud.ammo_label.text == "12 / 48", "ammo panel tracks the starting load")
	_check(firearm.movement_scale() == 1.0, "unarmed movement is not slowed")
	_check(not player.camera_rig.is_first_person(), "the unarmed camera starts in third person")
	_check(player.visual.visible, "the third-person body is visible with fists")
	_check(not firearm.is_viewmodel_active(), "no pistol viewmodel is active with fists")


func _check_equip_and_aim() -> void:
	firearm.set_armed(true)
	await _wait_physics(2)
	_check(firearm.is_armed(), "pistol can be drawn")
	_check(_gun_node().visible, "drawn pistol is visible in the right hand")
	_check(hud.weapon_panel.visible, "ammo panel appears with the pistol")
	_check(hud.weapon_label.text == "PISTOL", "HUD names the pistol")
	_check(hud.ammo_label.text == "12 / 48", "HUD shows magazine and reserve")
	_check(not player.melee.try_attack(), "melee punch is disabled while armed")
	_check(not player.melee.try_grab(), "melee grab is disabled while armed")
	_check(player.camera_rig.is_first_person(), "drawing the pistol requests first person")

	await _wait_physics(12)
	_check(player.camera_rig.view_blend() > 0.9, "the camera settles at the eye")
	_check(
		player.camera_rig.spring_arm.spring_length < 0.2,
		"the first-person camera closes the spring arm"
	)
	_check(firearm.is_viewmodel_active(), "the drawn pistol becomes a first-person viewmodel")
	_check(not player.visual.visible, "the third-person body hides in first person")
	var view_gun := _gun_node()
	_check(view_gun != null and view_gun.get_parent().name == "AimPivot",
		"the viewmodel pistol sits under the camera")
	var muzzle := firearm.get_muzzle_position()
	_check(
		muzzle.distance_to(player.camera_rig.camera.global_position) < 1.0,
		"the viewmodel muzzle sits in front of the camera"
	)
	_check(
		(muzzle - player.camera_rig.camera.global_position).normalized().dot(
			-player.camera_rig.camera.global_basis.z
		) > 0.8,
		"the viewmodel points down the sight line"
	)

	var hip_scale := firearm.movement_scale()
	var hip_rotation := animator.right_rotation().x
	Input.action_press("block")
	# The FOV lerp is asymptotic; 20 frames keeps this assertion clear of the
	# 57-degree threshold when the process loop starts a frame late.
	await _wait_physics(20)
	_check(firearm.is_aiming(), "holding block aims the pistol")
	_check(firearm.locks_facing(), "aiming locks the body to the camera")
	_check(firearm.movement_scale() < hip_scale, "aiming slows movement")
	_check(hud.crosshair.offset_right <= 2.6, "aiming tightens the crosshair")
	_check(
		player.camera_rig.camera.fov <= CameraRig.AIM_FOV + 2.0,
		"aiming zooms the first-person view"
	)
	_check(
		is_equal_approx(
			player.camera_rig.aim_sensitivity_scale(),
			CameraRig.AIM_SENSITIVITY_SCALE
		),
		"aiming scales look input for precision"
	)
	var center := get_viewport().get_visible_rect().size * 0.5
	var front_dot := view_gun.find_child("FrontDot", true, false) as Node3D
	var rear_dots := view_gun.find_children("RearDot*", "", true, false)
	_check(front_dot != null, "the pistol has a front sight lamp")
	_check(rear_dots.size() == 2, "the pistol has a two-lamp rear notch")
	if front_dot != null:
		var front_px := player.camera_rig.camera.unproject_position(front_dot.global_position)
		_check(
			front_px.distance_to(center) < 4.0,
			"the front sight settles on the reticle when aiming"
		)
	var rear_offsets: Array[float] = []
	for node in rear_dots:
		var dot := node as Node3D
		if dot == null:
			continue
		var dot_px := player.camera_rig.camera.unproject_position(dot.global_position)
		# The notch necessarily straddles the reticle. What matters is that both
		# lamps sit on the same horizontal line through the centre and mirror
		# each other, not that each lamp covers the centre pixel.
		_check(
			absf(dot_px.y - center.y) < 5.0,
			"a rear sight lamp sits on the reticle line"
		)
		rear_offsets.append(dot_px.x - center.x)
	if rear_offsets.size() == 2:
		_check(
			absf(rear_offsets[0] + rear_offsets[1]) < 3.0
			and absf(rear_offsets[0]) > 8.0
			and absf(rear_offsets[0]) < 26.0,
			"the rear sight lamps mirror around the reticle"
		)
	_check(
		animator.right_rotation().x > hip_rotation + 0.3,
		"aiming raises the pistol arm"
	)
	Input.action_release("block")
	await _wait_physics(8)
	_check(not firearm.is_aiming(), "releasing block lowers the aim")
	_check(firearm.movement_scale() == hip_scale, "hip-ready movement returns")
	_check(
		is_equal_approx(player.camera_rig.aim_sensitivity_scale(), 1.0),
		"releasing aim restores full look speed"
	)


func _check_fire_and_damage() -> void:
	await _reset_range()
	_check(firearm.is_viewmodel_active(), "range shots run in first person")
	var health_before := dummy.health
	var hits_before := firearm.hits_landed
	var shots_before := firearm.shots_fired
	var spread_before := firearm.current_spread()
	var reticle_before := hud.crosshair.offset_right
	_check(_fire_at(_body_point(dummy)), "trigger fires while armed")
	_track_shot_time()
	_check(
		firearm.current_spread() > spread_before + 0.005,
		"firing blooms the accuracy cone"
	)
	_check(
		hud.crosshair.offset_right > reticle_before,
		"the reticle blooms with the shot"
	)
	_check(firearm.magazine == 11, "firing consumes one round")
	_check(firearm.shots_fired == shots_before + 1, "shot counter increments once")
	_check(dummy.health == health_before - FirearmController.BODY_DAMAGE, "body shot deals 26 damage")
	_check(dummy.hit_count == 1, "body shot registers one hit")
	_check(firearm.hits_landed == hits_before + 1, "firearm hit counter increments")
	_check(not _last_shot_headshot, "body shot is not a headshot")
	_check(_last_shot_hit, "body shot reports a hit")
	_check(hud.target_panel.visible, "HUD shows the struck target")
	_check(hud.target_name_label.text == "Training Dummy", "HUD names the struck target")
	_check(hud.hitmarker.visible, "a confirmed body shot flashes the hitmarker")
	_check(_gun_fx_count() > 0, "firing spawns tracer and impact feedback")
	_check(_has_gun_fx("Shell"), "firing ejects a brass casing")
	_check(
		player.camera_rig.camera.rotation.x > 0.0,
		"firing kicks the camera off the sight line"
	)

	var magazine_now := firearm.magazine
	_check(not firearm.try_fire(), "trigger is gated by the fire interval")
	_check(firearm.magazine == magazine_now, "refused shot does not consume ammo")
	_check(not _last_shot_hit or firearm.shots_fired == shots_before + 1, "refused shot does not trace")
	await _wait_physics(11)
	_check(firearm.try_fire(), "pistol fires again after the faster interval")
	await _wait_physics(11)
	_check(firearm.try_fire(), "third body shot fires")
	_check(dummy.is_defeated(), "three body shots defeat the training dummy")
	_check(dummy.health == 0.0, "defeated dummy has zero health")
	await _wait_physics(45)
	_check(
		firearm.current_spread() <= spread_before + 0.001,
		"accuracy recovers after the burst"
	)


func _check_headshots() -> void:
	await _reset_range()
	var headshots_before := firearm.headshots
	_check(_fire_at(_head_point(dummy)), "headshot shot fires")
	_check(_last_shot_headshot, "high hit is classified as a headshot")
	_check(firearm.headshots == headshots_before + 1, "headshot counter increments")
	var expected := 60.0 - FirearmController.BODY_DAMAGE * FirearmController.HEADSHOT_MULTIPLIER
	_check(is_equal_approx(dummy.health, expected), "headshot deals double damage")
	await _wait_physics(16)
	_check(_fire_at(_head_point(dummy)), "second headshot fires")
	_check(dummy.is_defeated(), "two headshots defeat the training dummy")
	_check(firearm.headshots == headshots_before + 2, "both headshots are counted")


func _check_reload() -> void:
	await _reset_range()
	firearm.debug_set_ammo(0, 48)
	var reloads_before := firearm.reloads
	_check(firearm.try_reload(), "empty magazine starts a reload")
	_check(firearm.is_reloading(), "controller reports reloading")
	_check(firearm.is_viewmodel_active(), "reloading keeps the first-person view")
	_check(hud.ammo_label.text == "RELOADING", "HUD shows the reload state")
	_check(not firearm.try_fire(), "pistol cannot fire during a reload")
	await _wait_physics(90)
	_check(not firearm.is_reloading(), "reload finishes after its duration")
	_check(firearm.magazine == 12, "reload fills the magazine")
	_check(firearm.reserve == 36, "reload spends twelve reserve rounds")
	_check(firearm.reloads == reloads_before + 1, "reload counter increments")
	_check(hud.ammo_label.text == "12 / 36", "HUD updates after the reload")

	firearm.debug_set_ammo(0, 10)
	_check(not firearm.try_fire(), "empty pistol refuses to fire")
	_check(firearm.is_reloading(), "empty trigger starts an automatic reload")
	await _wait_physics(90)
	_check(firearm.magazine == 10 and firearm.reserve == 0, "auto reload moves the remaining rounds")

	firearm.debug_set_ammo(12, 5)
	_check(not firearm.try_reload(), "full magazine does not start a reload")

	firearm.debug_set_ammo(3, 4)
	_check(firearm.try_reload(), "partial magazine starts a reload")
	await _wait_physics(90)
	_check(firearm.magazine == 7 and firearm.reserve == 0, "partial reload transfers only what remains")

	firearm.debug_set_ammo(0, 20)
	_check(firearm.try_reload(), "reload starts before a weapon switch")
	firearm.set_armed(false)
	_check(not firearm.is_reloading(), "switching to fists cancels the reload")
	_check(firearm.magazine == 0 and firearm.reserve == 20, "cancelled reload loses no ammo")
	firearm.set_armed(true)
	_check(not firearm.is_reloading(), "re-equipping does not revive the cancelled reload")

	firearm.set_armed(false)
	_check(not firearm.try_reload(), "unarmed player cannot reload")
	firearm.set_armed(true)

	firearm.debug_set_ammo(2, 20)
	firearm.try_reload()
	_check(not firearm.try_fire(), "reload blocks firing until complete")
	firearm.debug_set_ammo(12, 48)
	_check(not firearm.is_reloading(), "debug ammo reset clears the reload for later checks")


## Downed police feed the same reserve the reload path uses. The drop itself
## is covered in police_test; here the player walks over both pickup types.
func _check_loot_pickups() -> void:
	firearm.set_armed(false)
	firearm.debug_set_ammo(12, 48)
	var reserve_before := firearm.reserve
	var ammo_pickup := LootPickup.new()
	ammo_pickup.setup(LootPickup.Kind.AMMO, 7)
	add_child(ammo_pickup)
	ammo_pickup.global_position = player.global_position
	await _wait_physics(3)
	_check(
		firearm.reserve == reserve_before + LootPickup.AMMO_AMOUNT,
		"ammo pickup adds reserve rounds"
	)
	_check(
		not is_instance_valid(ammo_pickup) or ammo_pickup.is_queued_for_deletion(),
		"collected ammo pickup disappears"
	)
	_check(hud.ammo_label.text == "12 / 60", "ammo pickup updates the HUD")

	var pistol_pickup := LootPickup.new()
	pistol_pickup.setup(LootPickup.Kind.PISTOL, 11)
	add_child(pistol_pickup)
	pistol_pickup.global_position = player.global_position
	await _wait_physics(3)
	_check(
		firearm.reserve == reserve_before + LootPickup.AMMO_AMOUNT + LootPickup.PISTOL_AMOUNT,
		"police pistol pickup adds its reserve rounds"
	)
	_check(firearm.is_armed(), "police pistol pickup draws the pistol")
	_check(hud.ammo_label.text == "12 / 84", "police pistol pickup updates the HUD")
	firearm.set_armed(false)
	await _wait_physics(2)


## A drawn pistol pointed at a walker is a threat even before the trigger is
## pulled. The reaction probe also proves the panic timer is not tied to damage.
func _check_aim_panic() -> void:
	if civilian == null:
		_fail("no pedestrian was available for the aim panic probe")
		return
	var spot := Vector3(22.0, 0.2, 36.0)
	civilian.debug_reset_at(spot)
	civilian.set_physics_process(true)
	player.teleport_to(spot)
	await _wait_physics(3)
	_check(
		civilian.state == Pedestrian.State.WALK or civilian.state == Pedestrian.State.IDLE,
		"pedestrian is calm before the pistol is aimed"
	)
	firearm.set_armed(true)
	firearm.debug_set_ammo(12, 48)
	Input.action_press("block")
	await _wait_physics(40)
	_check(
		civilian.state == Pedestrian.State.FLEE,
		"an aimed pistol scares a nearby pedestrian"
	)
	Input.action_release("block")
	firearm.set_armed(false)
	civilian.debug_reset_at(spot)
	civilian.set_physics_process(false)
	player.teleport_to(PlayerController.SPAWN_POSITION)
	await _wait_physics(2)


func _check_pedestrian_reactions() -> void:
	if civilian == null:
		_fail("no pedestrian was available for firearm reactions")
		return
	var spot := Vector3(22.0, 0.2, 36.0)
	civilian.debug_reset_at(spot)
	civilian.set_physics_process(false)
	player.teleport_to(spot + Vector3(0.0, 0.25, 1.7))
	player.camera_rig.rotation.y = 0.0
	player.visual.rotation.y = 0.0
	firearm.set_armed(true)
	firearm.debug_set_ammo(12, 48)
	await _wait_physics(3)

	var health_before := civilian.health
	_check(_fire_at(spot + Vector3(0.0, 0.75, 0.0)), "body shot at a pedestrian fires")
	_check(civilian.health == health_before - FirearmController.BODY_DAMAGE, "pedestrian takes body damage")
	_check(civilian.state == Pedestrian.State.DOWN, "surviving pedestrian is knocked down")
	_check(civilian.hit_count == 1, "pedestrian records one bullet hit")
	_check(hud.target_name_label.text == "Civilian", "HUD names the pedestrian")
	civilian.set_physics_process(true)
	await _wait_physics(55)
	_check(civilian.state == Pedestrian.State.FLEE, "pedestrian gets up and flees")
	_check(civilian.state != Pedestrian.State.DOWN, "knockdown is temporary")
	civilian.set_physics_process(false)

	civilian.debug_reset_at(spot)
	player.teleport_to(spot + Vector3(0.0, 0.25, 1.7))
	await _wait_physics(3)
	firearm.debug_set_ammo(12, 48)
	var defeats_before := civilian.defeats
	_check(_fire_at(spot + Vector3(0.0, 1.55, 0.0)), "headshot at a pedestrian fires")
	_check(_last_shot_headshot, "pedestrian headshot is classified")
	_check(civilian.health == 0.0, "pedestrian headshot is lethal")
	_check(civilian.state == Pedestrian.State.DEFEATED, "lethal shot defeats the pedestrian")
	_check(civilian.collision_layer == 0, "defeated pedestrian stops blocking")
	_check(civilian.defeats == defeats_before + 1, "pedestrian defeat counter increments once")
	civilian.set("_respawn_time", 0.05)
	civilian.set_physics_process(true)
	await _wait_physics(12)
	_check(civilian.health == Pedestrian.MAX_HEALTH, "shot pedestrian recovers after respawn")
	_check(civilian.state != Pedestrian.State.DEFEATED, "shot pedestrian returns to the street")
	civilian.set_physics_process(false)


func _check_wall_and_vehicle() -> void:
	await _reset_range()
	_build_wall()
	await _wait_physics(2)
	var health_before := dummy.health
	var hits_before := firearm.hits_landed
	_check(_fire_at(_body_point(dummy)), "shot at a wall fires")
	_check(not _last_shot_hit, "wall blocks the shot before the dummy")
	_check(dummy.health == health_before, "blocked shot deals no damage")
	_check(firearm.hits_landed == hits_before, "blocked shot is not a hit")
	_wall.queue_free()
	_wall = null
	await _wait_physics(3)

	var cars := get_tree().get_nodes_in_group("cars")
	_check(not cars.is_empty(), "drivable car exists for the firearm guard")
	if cars.is_empty():
		return
	var car := cars[0] as Vehicle
	player.enter_vehicle(car)
	await _wait_physics(2)
	_check(not firearm.try_fire(), "pistol cannot fire while driving")
	_check(not firearm.try_reload(), "pistol cannot reload while driving")
	_check(not firearm.is_aiming(), "driving cancels the aim pose")
	_check(not firearm.is_viewmodel_active(), "driving swaps the pistol out of first person")
	await _wait_physics(12)
	_check(not player.camera_rig.is_first_person(), "driving keeps the chase camera")
	_check(
		player.camera_rig.spring_arm.spring_length > 5.0,
		"driving restores the third-person camera distance"
	)
	player.exit_vehicle()
	# The exit glide keeps the chase camera for 0.34 s, then the 0.20 s view
	# blend runs. Give both time to settle before expecting the pistol back.
	await _wait_physics(36)
	_check(player.camera_rig.is_first_person(), "leaving the car returns to first person")
	_check(firearm.is_viewmodel_active(), "the pistol viewmodel returns after driving")
	_check(firearm.try_fire(), "pistol fires again after leaving the car")


func _check_animation() -> void:
	await _reset_range()
	Input.action_press("block")
	await _wait_physics(16)
	var aim_rotation := animator.right_rotation().x
	_check(aim_rotation > 1.2, "aim pose raises the pistol arm")
	_check(firearm.is_viewmodel_active(), "the aim animation keeps the viewmodel active")
	_check(
		player.camera_rig.camera.fov <= CameraRig.AIM_FOV + 2.0,
		"aim zoom reaches the sight line"
	)
	_check(_fire_at(_body_point(dummy)), "recoil shot fires")
	_check(firearm.recoil_amount() > 0.5, "firing starts a recoil envelope")
	await _wait_physics(2)
	_check(
		animator.right_rotation().x > aim_rotation,
		"recoil kicks the pistol arm upward"
	)
	Input.action_release("block")
	await _wait_physics(20)
	_check(firearm.recoil_amount() < 0.1, "recoil settles after the shot")

	firearm.debug_set_ammo(2, 20)
	firearm.try_reload()
	await _wait_physics(8)
	_check(animator.right_rotation().x < 1.0, "reload lowers the pistol to the workspace")
	firearm.debug_set_ammo(12, 48)


func _check_weapon_switch() -> void:
	await _reset_range()
	firearm.set_armed(false)
	await _wait_physics(2)
	_check(not firearm.is_armed(), "fists can be equipped again")
	_check(not _gun_node().visible, "pistol is hidden with fists out")
	_check(not hud.weapon_panel.visible, "ammo panel hides with fists out")
	_check(hud.crosshair.offset_right == 2.0, "crosshair returns to the unarmed dot")
	_check(not player.camera_rig.is_first_person(), "holstering requests third person")
	await _wait_physics(12)
	_check(not firearm.is_viewmodel_active(), "holstering restores the world pistol")
	_check(
		player.camera_rig.view_blend() < 0.05,
		"the camera pulls back out of the head"
	)
	_check(
		player.camera_rig.spring_arm.spring_length > 5.0,
		"the spring arm restores the third-person distance"
	)
	_check(player.visual.visible, "the third-person body returns with fists")
	_check(_gun_node().get_parent().name == "FistR", "the pistol returns to the hand")

	var health_before := dummy.health
	_check(player.melee.try_attack(), "melee punch works after holstering")
	await _wait_physics(26)
	_check(dummy.health == health_before - 12.0, "holstering restores melee damage")
	firearm.set_armed(true)
	await _wait_physics(2)
	_check(_gun_node().visible, "pistol can be drawn again")
	_check(not player.melee.try_attack(), "melee is disabled again after drawing")
	await _wait_physics(12)
	_check(firearm.is_viewmodel_active(), "redrawing returns to the viewmodel")
	_check(player.camera_rig.is_first_person(), "redrawing returns to first person")


func _check_police_targets() -> void:
	if police == null or police.officers.is_empty():
		_fail("main scene exposes police officers as firearm targets")
		return
	var officer := police.officers[0]
	officer.revive()
	officer.set_physics_process(false)
	player.teleport_to(PlayerController.SPAWN_POSITION)
	player.camera_rig.rotation.y = 0.0
	player.visual.rotation.y = 0.0
	player.restore_health()
	firearm.set_armed(true)
	firearm.debug_set_ammo(12, 48)
	firearm.debug_clear_aim()
	officer.global_position = PlayerController.SPAWN_POSITION + Vector3(0.0, 0.0, -6.0)
	await _wait_physics(4)

	_check(
		FirearmController.HIT_MASK & PoliceOfficer.BODY_LAYER != 0,
		"pistol hitscan includes the police layer"
	)
	_check(officer.is_in_group("melee_targets"), "police officers are melee targets")
	var health_before := officer.health
	_check(
		_fire_at(officer.global_position + Vector3(0.0, 1.0, 0.0)),
		"pistol fires at an officer"
	)
	_check(_last_shot_hit, "a shot at an officer lands")
	_check(
		is_equal_approx(officer.health, health_before - FirearmController.BODY_DAMAGE),
		"an officer takes pistol body damage"
	)
	_check(hud.target_name_label.text == "Police Officer", "the HUD names a struck officer")
	await _wait_physics(16)
	_check(
		_fire_at(officer.global_position + Vector3(0.0, 1.0, 0.0)),
		"the second shot at an officer fires"
	)
	_check(officer.is_down(), "two body shots put an officer down")
	_check(officer.collision_layer == 0, "a downed officer stops blocking shots")
	officer.revive()
	firearm.debug_clear_aim()
	if police != null:
		police.clear_heat()


func _check_audio() -> void:
	_check(Sfx.has_sound("pistol_shot"), "pistol shot sound is registered")
	_check(Sfx.has_sound("pistol_reload"), "pistol reload sound is registered")
	_check(Sfx.has_sound("pistol_empty"), "pistol empty sound is registered")
	_check(Sfx.is_sound_audible("pistol_shot"), "pistol shot sound has samples")
	_check(Sfx.play("pistol_shot", -40.0), "pistol shot sound can play")
	for sound_name in ["bullet_impact", "flesh_hit", "hitmarker"]:
		_check(Sfx.has_sound(sound_name), "%s sound is registered" % sound_name)
		_check(Sfx.is_sound_audible(sound_name), "%s sound has samples" % sound_name)
	_check(
		Sfx.play_at("flesh_hit", dummy.global_position, -40.0),
		"a positional impact sound can play"
	)
	_check(Sfx.active_positional_count() > 0, "a positional impact voice is active")


func _reset_range() -> void:
	dummy.reset_dummy()
	player.restore_health()
	player.teleport_to(dummy.global_position + Vector3(0, 0.25, 1.7))
	player.camera_rig.rotation.y = 0.0
	player.visual.rotation.y = 0.0
	player.melee.reset_state()
	firearm.set_armed(true)
	firearm.debug_set_ammo(12, 48)
	firearm.debug_clear_aim()
	# Long enough to clear the previous shot's fire interval as well as settle
	# the teleport and dummy reset.
	await _wait_physics(16)


func _fire_at(point: Vector3) -> bool:
	firearm.debug_aim_at(point)
	var fired := firearm.try_fire()
	_track_shot_time()
	return fired


func _body_point(target: Node3D) -> Vector3:
	return target.global_position + Vector3(0.0, 1.0, 0.0)


func _head_point(target: Node3D) -> Vector3:
	return target.global_position + Vector3(0.0, 1.62, 0.0)


func _gun_node() -> Node3D:
	return player.find_child("Gun", true, false) as Node3D


func _gun_fx_count() -> int:
	return get_tree().get_nodes_in_group("gun_fx").size()


func _has_gun_fx(fx_name: String) -> bool:
	for node in get_tree().get_nodes_in_group("gun_fx"):
		if node.name == fx_name:
			return true
	return false


func _build_wall() -> void:
	_wall = StaticBody3D.new()
	_wall.name = "TestWall"
	_wall.collision_layer = 1
	_wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.6, 2.2, 0.25)
	shape.shape = box
	_wall.add_child(shape)
	scene.add_child(_wall)
	_wall.global_position = Vector3(7.0, 1.2, 36.9)


func _on_shot_fired(hit: bool, headshot: bool) -> void:
	_last_shot_hit = hit
	_last_shot_headshot = headshot


## The first physics ray query in a fresh process pays one-off server setup
## cost. Warm the query path so the budget measures steady-state gameplay.
func _warm_up_trace() -> void:
	var query := PhysicsRayQueryParameters3D.create(
		Vector3(0.0, 1.0, 0.0),
		Vector3(0.0, 1.0, -100.0),
		1
	)
	player.get_world_3d().direct_space_state.intersect_ray(query)
	max_shot_usec = 0


func _track_shot_time() -> void:
	max_shot_usec = maxi(max_shot_usec, firearm.last_shot_usec)


func _has_joy_button(action: String, button: int) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and event.button_index == button:
			return true
	return false


func _park_civilians() -> void:
	var index := 0
	for node in get_tree().get_nodes_in_group("pedestrians"):
		var person := node as Pedestrian
		if person == null:
			continue
		person.debug_reset_at(Vector3(120.0 + index * 1.5, 0.2, 118.0))
		person.set_physics_process(false)
		if civilian == null:
			civilian = person
		else:
			_parked_civilians.append(person)
		index += 1


func _cleanup() -> void:
	Input.action_release("block")
	if _wall != null and is_instance_valid(_wall):
		_wall.queue_free()
		_wall = null
	firearm.debug_clear_aim()
	firearm.set_armed(false)
	for person in _parked_civilians:
		if is_instance_valid(person):
			person.set_physics_process(true)
	if civilian != null and is_instance_valid(civilian):
		civilian.set_physics_process(true)
	dummy.reset_dummy()
	player.restore_health()
	player.teleport_to(PlayerController.SPAWN_POSITION)
	await _wait_physics(3)


func _finish() -> void:
	print("[FIREARM] max shot %0.3f ms." % (max_shot_usec / 1000.0))
	_check(max_shot_usec < MAX_SHOT_USEC, "shot query stays under 3 ms")
	if failures == 0:
		print(
			"[FIREARM] All checks passed; max shot %0.3f ms." % (max_shot_usec / 1000.0)
		)
		get_tree().quit(0)
	else:
		push_error("[FIREARM] %d check(s) failed." % failures)
		get_tree().quit(1)


func _wait_physics(count: int) -> void:
	for index in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("[PASS] %s" % label)
	else:
		failures += 1
		push_error("[FAIL] %s" % label)


func _fail(message: String) -> void:
	failures += 1
	push_error("[FAIL] %s" % message)
