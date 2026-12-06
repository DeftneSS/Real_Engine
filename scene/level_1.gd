class_name Level
extends Node3D

@export var player_scene: PackedScene
@export var enemy_scene: PackedScene
## Optional boss, spawned at the "BossSpawnPoint" node if both exist.
@export var boss_scene: PackedScene
@onready var spawn_points: Node3D = $SpawnPoints
@onready var enemy_spawn_points: Node3D = $EnemySpawnPoints
@onready var players: Node3D = $Players
@onready var enemies: Node3D = $Enemies
@onready var player_spawner: MultiplayerSpawner = $PlayerSpawner
@onready var end_screen: CanvasLayer = get_node_or_null("EndScreen")

var _ended: bool = false

signal objectives_cleared
var _cleared: bool = false


func _ready() -> void:
	player_spawner.spawn_function = _spawn_player
	if end_screen:
		end_screen.hide()
	enemies.child_exiting_tree.connect(_on_enemy_removed)

	if not multiplayer.is_server():
		return

	await get_tree().create_timer(0.5).timeout
	for player_data: Statics.PlayerData in Game.instance.players:
		# Fixed weapon per player by join order: P1 -> 0 (sword), P2 -> 1
		# (spellgun), P3 -> 2 (stave), then wraps. Travels in the spawn data so
		# every peer equips the same one (keeps node paths identical across
		# peers).
		player_data.weapon_index = player_data.index % Player.WEAPON_SCENES.size()
		player_spawner.spawn(player_data.to_dict())

	for i: int in enemy_spawn_points.get_child_count():
		var enemy_inst: Enemy = enemy_scene.instantiate()
		enemy_inst.name = "Enemy%d" % i
		enemies.add_child(enemy_inst)
		enemy_inst.global_position = enemy_spawn_points.get_child(i).global_position

	var boss_spawn_point: Node3D = get_node_or_null("BossSpawnPoint")
	if boss_scene and boss_spawn_point:
		var boss_inst: Enemy = boss_scene.instantiate()
		boss_inst.name = "Boss"
		enemies.add_child(boss_inst)
		boss_inst.global_position = boss_spawn_point.global_position


func _spawn_player(data: Dictionary) -> Node:
	var player_data: Statics.PlayerData = Statics.PlayerData.from_dict(data)

	var player_inst: Player = player_scene.instantiate()
	player_inst.name = str(player_data.id)
	player_inst.set_multiplayer_authority(player_data.id)
	# Runs before the spawner adds it to the tree (i.e. before _ready), so the
	# weapon is chosen in time. Spawn data is identical on every peer.
	player_inst.weapon_index = player_data.weapon_index
	player_inst.loot_kind = player_data.loot_kind
	player_inst.loot_rarity = player_data.loot_rarity
	var spawn_point: Node3D = spawn_points.get_child(player_data.index)
	player_inst.position = spawn_point.global_position

	var health: HealthComponent = player_inst.get_node("HealthComponent")
	health.died.connect(_check_end_conditions, CONNECT_DEFERRED)

	return player_inst


func _on_enemy_removed(_node: Node) -> void:
	_check_end_conditions.call_deferred()


func _check_end_conditions() -> void:
	if not is_inside_tree() or _ended:
		return
	if not multiplayer.is_server():
		return

	if not _cleared and enemies_remaining() == 0:
		_cleared = true
		_announce_cleared.rpc()

	if end_screen == null:
		return

	if get_tree().get_nodes_in_group("players").is_empty():
		_ended = true
		_show_end.rpc(false)
		return

	if not has_victory_condition():
		return

	if enemies_remaining() == 0:
		_ended = true
		_show_end.rpc(true)


@rpc("reliable", "call_local")
func _announce_cleared() -> void:
	objectives_cleared.emit()


@rpc("reliable", "call_local")
func _show_end(victory: bool) -> void:
	if end_screen == null:
		return
	var label: Label = end_screen.get_node("Label")
	label.text = "¡VICTORIA!" if victory else "DERROTA"
	end_screen.show()

func has_victory_condition() -> bool:
	return false

func enemies_remaining() -> int:
	var count: int = 0
	for child: Node in enemies.get_children():
		if child is Enemy:
			count += 1
	return count
