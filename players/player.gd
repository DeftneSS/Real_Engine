class_name Player

extends CharacterBody3D

@onready var label_3d: Label3D = $Label3D
@onready var input_synchronizer: InputSynchronizer = $InputSynchronizer
@onready var sync_timer: Timer = $SyncTimer
@onready var model: Node3D = $Model
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm_3d: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera_3d: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var dash_timer: Timer = $DashTimer
@onready var dash_cooldown_timer: Timer = $DashCooldownTimer

@onready var weapon_socket: Node3D = $Model/SkeletonMage/Rig_Medium/Skeleton3D/RightHand/Socket
@onready var animator: AnimationPlayer = $Model/SkeletonMage/AnimationPlayer
@onready var collision_shape_3d: CollisionShape3D = $CollisionShape3D
@onready var health_component: HealthComponent = $HealthComponent
@onready var hitbox_component: HitboxComponent = $HitboxComponent

## Every weapon a player can be assigned. The server assigns one per player
## (fixed by join order, see Level) and it replicates through spawn data, so
## all peers build the same scene at the same node path (required for the
## animation RPC to route correctly).
const WEAPON_SCENES: Array[PackedScene] = [
	preload("res://weapon/staff/staff.tscn"),
	preload("res://weapon/wand/wand.tscn"),
	preload("res://weapon/sword/sword.tscn"),
]
const PAUSE_MENU_SCENE: PackedScene = preload("res://ui/pause_menu.tscn")
const TUTORIAL_HUD_SCENE: PackedScene = preload("res://ui/tutorial_hud.tscn")

@export var move_speed: float = 5
@export var jump_speed: float = 7

@export var dash_speed: float = 50
@export var can_dash: bool = true
@export var acceleration: float = 20
@export var is_dashing: bool = false
@export var dash_direction: Vector3 = Vector3.ZERO
@export var dash_friction: float = 120

@export var mouse_sensitivity: float = 0.025 
@export var camera_min_pitch: float = -20
@export var camera_max_pitch: float = 30

const REVIVE_HEALTH: int = 2

var _weapon: Weapon
var _revive_marker: ReviveMarker
## Index into WEAPON_SCENES; set by Level._spawn_player before _ready().
var weapon_index: int = 0
## Chest weapon kept between levels; set by Level._spawn_player. -1 = none.
var loot_kind: int = -1
var loot_rarity: int = 0
## Set while the loot cards are open so the mouse click does not recapture
## the cursor and movement/attack stay frozen.
var weapon_choice_open: bool = false
## Previous frame's held state of the attack input, for press-edge detection.
var _attack_held: bool = false

## Locomotion animation state. Set by the owning peer in _physics_process and
## replicated to every other peer through the MultiplayerSynchronizer. The
## setter fires on every peer as the synced value arrives, so the playback
## is applied locally only - no RPC (an authority-only RPC would wrongly
## trigger on remote peers and be rejected).
@export var anim_state: StringName = &"idle" :
	set(value):
		if anim_state == value:
			return
		anim_state = value
		_apply_anim_state(value)

func _ready() -> void:
	sync_timer.timeout.connect(_on_sync_timeout)
	
	var player_data: Statics.PlayerData = Game.instance.get_player(get_multiplayer_authority())
	label_3d.text = player_data.name
	set_multiplayer_authority(player_data.id)
	camera_3d.current = is_multiplayer_authority()
	if is_multiplayer_authority():
		sync_timer.start()
	add_to_group("players")
	
	if loot_kind >= 0:
		# Carry over the chest weapon from the previous level.
		_equip(loot_kind, loot_rarity)
		health_component.restore_bonus(WeaponStats.health(loot_kind, loot_rarity))
	else:
		_weapon = WEAPON_SCENES[weapon_index].instantiate()
		_weapon.wielder_id = player_data.id
		weapon_socket.add_child(_weapon)

	health_component.died.connect(_on_died)
	health_component.revived.connect(_on_revived)
	if is_multiplayer_authority():
		spring_arm_3d.add_excluded_object(get_rid())
		if get_window().has_focus():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_create_hud()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_multiplayer_authority():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _create_hud() -> void:
	var hud_layer: CanvasLayer = CanvasLayer.new()
	var hearts: HeartsDisplay = HeartsDisplay.new()
	hearts.position = Vector2(16, 16)
	hearts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hearts)
	add_child(hud_layer)
	health_component.health_changed.connect(hearts.set_health)
	hearts.set_health(health_component.current_health, health_component.max_health)
	var crosshair: Label = Label.new()
	crosshair.text = "+"
	crosshair.add_theme_font_size_override("font_size", 28)
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.grow_horizontal = Control.GROW_DIRECTION_BOTH
	crosshair.grow_vertical = Control.GROW_DIRECTION_BOTH
	crosshair.custom_minimum_size = Vector2(32, 32)
	crosshair.offset_left = -16
	crosshair.offset_top = -16
	crosshair.offset_right = 16
	crosshair.offset_bottom = 16
	hud_layer.add_child(crosshair)
	hud_layer.add_child(PAUSE_MENU_SCENE.instantiate())
	if Game.instance.tutorial:
		hud_layer.add_child(TUTORIAL_HUD_SCENE.instantiate())


# Emitted on every peer (health is broadcast by the server).
func _on_died() -> void:
	remove_from_group("players")
	model.hide()
	label_3d.hide()
	set_physics_process(false)
	collision_shape_3d.set_deferred("disabled", true)
	hitbox_component.set_deferred("monitorable", false)
	if _revive_marker == null:
		_revive_marker = ReviveMarker.new()
		_revive_marker.name = "ReviveMarker"
		add_child(_revive_marker)
	if multiplayer.is_server():
		Debug.log("%s died" % label_3d.text)


func _on_revived() -> void:
	add_to_group("players")
	model.show()
	label_3d.show()
	set_physics_process(true)
	collision_shape_3d.set_deferred("disabled", false)
	hitbox_component.set_deferred("monitorable", true)
	if _revive_marker:
		_revive_marker.queue_free()
		_revive_marker = null


func revive_one_heart() -> void:
	health_component.revive(REVIVE_HEALTH)


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or weapon_choice_open:
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var mouse_motion: InputEventMouseMotion = event as InputEventMouseMotion
	if mouse_motion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_pivot.rotation.y -= mouse_motion.relative.x * mouse_sensitivity
		camera_pivot.rotation.x = clamp(
			camera_pivot.rotation.x - mouse_motion.relative.y * mouse_sensitivity,
			deg_to_rad(camera_min_pitch), deg_to_rad(camera_max_pitch))
		model.rotation.y = lerp_angle(model.rotation.y, camera_pivot.rotation.y, 1)



func setup(player_data: Statics.PlayerData) -> void:
	label_3d.text = player_data.name
	set_multiplayer_authority(player_data.id)
	camera_3d.current = is_multiplayer_authority()
	sync_timer.start()
	

@rpc("call_local")
func test() -> void:
	var current_player: String = Game.get_current_player().name
	Debug.log(current_player, 10)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta
		
	if input_synchronizer.jump:
		if is_on_floor():
			velocity.y = jump_speed
		input_synchronizer.jump = false
	
	var move_input: Vector2 = input_synchronizer.move_input
	var direction: Vector3 = model.transform.basis * Vector3(move_input.x, 0, move_input.y)
	
	if input_synchronizer.dash:
		input_synchronizer.dash = false
		if can_dash:
			if direction.length() > 0.01:
				dash_direction = direction.normalized()
			else:
				dash_direction = -model.transform.basis.z.normalized()
			is_dashing = true
			can_dash = false
			dash_timer.start()
			dash_cooldown_timer.start()
	
	# Edge detection runs every frame (also while dashing) so a press held
	# through a dash doesn't produce a phantom shot when it ends.
	var attack_held: bool = input_synchronizer.attack
	var attack_pressed: bool = attack_held and not _attack_held
	_attack_held = attack_held

	if is_dashing:
		velocity.x = dash_direction.x * dash_speed
		velocity.z = dash_direction.z * dash_speed
		anim_state = &"jump"
	else:
		if attack_held:
			# Replay the cast clip whenever a swing actually starts, so holding
			# the button loops the animation at the weapon's attack rate.
			if attack(attack_pressed):
				_play_attack.rpc()
		# Locomotion state is evaluated every frame; while the one-shot cast
		# clip plays, _play_loop() defers to it instead of interrupting.
		if not is_on_floor():
			anim_state = &"jump"
		else:
			anim_state = &"idle" if Vector2(velocity.x, velocity.z).length() < 0.5 else &"run"
		var target: Vector2 = Vector2(direction.x, direction.z) * move_speed
		var current_speed: Vector2 = Vector2(velocity.x, velocity.z)
		var decel: float = acceleration
		if current_speed.length() > move_speed:
			decel = dash_friction
		var result: Vector2 = current_speed.move_toward(target, decel * delta)
		
		velocity.x = result.x
		velocity.z = result.y
	
	move_and_slide()
		
	if is_dashing and is_on_wall():
		is_dashing = false
	

## Returns true when the weapon actually started a swing (cooldown-gated).
func attack(just_pressed: bool = true) -> bool:
	# Only the owner knows the real camera aim; the weapon replicates the result.
	if not is_multiplayer_authority():
		return false
	var direction: Vector3 = -camera_3d.global_transform.basis.z
	return _weapon.attack(direction, just_pressed)


## Play a looping locomotion clip on every peer. Called locally on each peer
## by the anim_state setter as the MultiplayerSynchronizer replicates it.
func _apply_anim_state(state: StringName) -> void:
	match state:
		&"run":
			_play_loop(&"Player/Running_A")
		&"jump":
			_play_loop(&"Player/Jump_Idle")
		_:
			_play_loop(&"Player/Idle_A")


## One-shot cast clip, retriggered on every successful attack. While it plays
## it takes priority over locomotion loops; when it finishes the current
## locomotion state resumes.
@rpc("authority", "call_local", "reliable")
func _play_attack() -> void:
	match _weapon.weapon_type:
		Weapon.WeaponKind.MELEE:
			animator.play(&"Player/Melee_1H_Attack_Slice_Horizontal", 0.15)
		_:
			animator.play(&"Player/Ranged_Magic_Spellcasting", 0.15)


func _play_loop(clip: StringName) -> void:
	var current: StringName = animator.current_animation
	# Defer to the one-shot attack clip until it finishes.
	if animator.is_playing() and (
		current == &"Player/Melee_1H_Attack_Slice_Horizontal"
		or current == &"Player/Ranged_Magic_Spellcasting"):
		return
	if current == clip and animator.is_playing():
		return
	var animation: Animation = animator.get_animation(clip)
	animation.loop_mode = Animation.LOOP_LINEAR
	animator.play(clip)


func _on_sync_timeout() -> void:
	_sync.rpc(global_position, velocity)
	

@rpc()
func _sync(pos: Vector3, vel: Vector3) -> void:
	global_position = global_position.lerp(pos, 0.5)
	velocity = velocity.lerp(vel, 0.5)


func _on_dash_timer_timeout() -> void:
	is_dashing = false


func _on_dash_cooldown_timer_timeout() -> void:
	can_dash = true


@rpc("any_peer", "call_local", "reliable")
func equip_loot(kind: int, rarity: int) -> void:
	var sender: int = multiplayer.get_remote_sender_id()
	if sender != 1 and not (sender == 0 and multiplayer.is_server()):
		return
	if kind < 0 or kind >= WeaponStats.SCENES.size():
		return
	if not _equip(kind, rarity):
		return
	# Remembered on every peer so the next level spawns with it.
	var player_data: Statics.PlayerData = Game.instance.get_player(get_multiplayer_authority())
	if player_data:
		player_data.loot_kind = kind
		player_data.loot_rarity = rarity
	if multiplayer.is_server():
		health_component.set_bonus(WeaponStats.health(kind, rarity))


## Replaces the current weapon with a chest weapon. Returns false if invalid.
func _equip(kind: int, rarity: int) -> bool:
	var instanced: Node = WeaponStats.SCENES[kind].instantiate()
	var weapon: Weapon = instanced as Weapon
	if weapon == null:
		instanced.queue_free()
		return false
	var previous: Weapon = _weapon
	weapon.name = "EquippedWeapon"
	weapon_socket.add_child(weapon)
	weapon.wielder_id = get_multiplayer_authority()
	_weapon = weapon
	if is_instance_valid(previous) and previous != weapon:
		previous.queue_free()
	WeaponStats.apply(weapon, kind, rarity)
	return true
