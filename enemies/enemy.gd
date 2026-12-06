class_name Enemy
extends CharacterBody3D

@export var move_speed: float = 3
@export var acceleration: float = 20
@export var display_name: String = "Enemy"

@onready var label_3d: Label3D = $Label3D
@onready var model: Node3D = $Model
@onready var health_component: HealthComponent = $HealthComponent
@onready var animator: AnimationPlayer = $Model/Zombie/AnimationPlayer

## Locomotion animation state. Set by the server (the enemy's multiplayer
## authority) and replicated through the MultiplayerSynchronizer.
@export var anim_state: StringName = &"idle" :
	set(value):
		if anim_state == value:
			return
		anim_state = value
		_apply_anim_state(value)
		

const AVOID_HOLD: float = 0.5
const STUCK_SPEED_RATIO: float = 0.25
const STUCK_TIME: float = 0.35

var _avoid_dir: Vector3 = Vector3.ZERO
var _avoid_time: float = 0.0
var _stuck_time: float = 0.0


func _ready() -> void:
	label_3d.modulate = Color.RED
	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)
	_on_health_changed(health_component.current_health, health_component.max_health)


func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		return

	if not is_on_floor():
		velocity += get_gravity() * delta

	var target: Node3D = _get_nearest_player()
	var target_speed: Vector2 = Vector2.ZERO
	if target:
		var direction: Vector3 = target.global_position - global_position
		direction.y = 0
		direction = direction.normalized()
		direction = _avoid_walls(direction, delta)
		target_speed = Vector2(direction.x, direction.z) * move_speed
		model.rotation.y = lerp_angle(model.rotation.y, atan2(direction.x, direction.z), 0.1)
	anim_state = &"run" if target else &"idle"

	var current_speed: Vector2 = Vector2(velocity.x, velocity.z)
	var result: Vector2 = current_speed.move_toward(target_speed, acceleration * delta)

	velocity.x = result.x
	velocity.z = result.y

	move_and_slide()

	# Atascado = quiere moverse pero el deslizamiento no lo deja avanzar.
	var real: Vector3 = get_real_velocity()
	if target_speed.length() > 0.1 and Vector2(real.x, real.z).length() < move_speed * STUCK_SPEED_RATIO:
		_stuck_time += delta
	else:
		_stuck_time = 0.0


func _get_nearest_player() -> Node3D:
	var nearest: Node3D = null
	var nearest_distance: float = INF
	for player: Node in get_tree().get_nodes_in_group("players"):
		var distance: float = global_position.distance_to((player as Node3D).global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = player
	return nearest


func _on_health_changed(current_health: int, max_health: int) -> void:
	label_3d.text = "%s %d/%d" % [display_name, current_health, max_health]


func _on_died() -> void:
	# The Enemies MultiplayerSpawner despawns it on clients.
	if multiplayer.is_server():
		queue_free()


## Play the looping clip for the current locomotion state. Runs on every peer
## (invoked locally when the replicated anim_state property changes).
func _apply_anim_state(state: StringName) -> void:
	var clip: StringName = &"Run" if state == &"run" else &"Idle"
	if animator.is_playing() and animator.current_animation == clip:
		return
	animator.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	animator.play(clip)
	


## Rodea muros y pilares en vez de empujar contra ellos. El rodeo se mantiene
## AVOID_HOLD segundos después de perder el contacto: los pilares son prismas
## de 11 caras y al cruzar una arista is_on_wall() se apaga un frame. Sin esa
## inercia la dirección vuelve a apuntar al jugador, choca otra vez, y el
## enemigo se queda rebotando en el borde indefinidamente.
func _avoid_walls(direction: Vector3, delta: float) -> Vector3:
	_avoid_time = maxf(_avoid_time - delta, 0.0)

	var normal: Vector3 = Vector3.ZERO
	if is_on_wall():
		normal = get_wall_normal()
		normal.y = 0.0
		if normal.length_squared() > 0.001:
			normal = normal.normalized()
		else:
			normal = Vector3.ZERO

	# Atascado sin normal utilizable: cuñas entre pilar y muro, o esquinas
	# donde get_wall_normal() promedia dos caras opuestas y sale casi cero.
	# Se rodea en perpendicular a la dirección deseada.
	if normal == Vector3.ZERO and _stuck_time > STUCK_TIME:
		normal = direction

	if normal != Vector3.ZERO:
		var into: float = direction.dot(normal)
		if into < 0.0 or _stuck_time > STUCK_TIME:
			var tangent: Vector3 = Vector3.UP.cross(normal)
			# Conserva el lado ya elegido; si no, oscila izquierda-derecha
			# delante del obstáculo sin llegar a pasar.
			var reference: Vector3 = _avoid_dir if _avoid_time > 0.0 else Vector3(velocity.x, 0.0, velocity.z)
			if reference.length_squared() < 0.01:
				reference = direction
			if tangent.dot(reference) < 0.0:
				tangent = -tangent
			_avoid_dir = (direction - normal * minf(into, 0.0) + tangent * 1.2).normalized()
			_avoid_time = AVOID_HOLD

	if _avoid_time > 0.0:
		return _avoid_dir
	return direction
