class_name LootChest
extends Node3D
## Each player opens it once. The server rolls three weapons (duplicates
## allowed) and only that peer sees the cards. The pick is equipped on every
## peer so the weapon node path stays the same for attack RPCs.

const OPEN_RANGE: float = 4.5

## Starts hidden and inert; the level reveals it with appear() when its
## objective is met (all enemies dead in level 1, plates solved in level 2).
@export var start_hidden: bool = false

var _pending: Dictionary = {}
var _claimed: Dictionary = {}
var _prompt: Label
var _choice: WeaponChoice
var _active: bool = true
var _chest_layer: int = 1

@onready var _chest: StaticBody3D = $Chest


func _ready() -> void:
	_build_prompt()
	_build_marker()
	_chest_layer = _chest.collision_layer
	if start_hidden:
		_active = false
		hide()
		_set_solid(false)


## Reveals the chest and lets players open it. Runs on every peer, because the
## level signals that drive it (objectives_cleared, solved) are broadcast.
func appear() -> void:
	_active = true
	show()
	_set_solid(true)


## Hiding a node never disables its physics in Godot, so the body has to be
## switched off explicitly or players bump into an invisible chest.
func _set_solid(solid: bool) -> void:
	if _chest == null:
		return
	_chest.set_deferred("collision_layer", _chest_layer if solid else 0)


func _physics_process(_delta: float) -> void:
	# The prompt lives in a CanvasLayer, which does not inherit this node's
	# visibility, so hiding the chest is not enough: the state has to gate both
	# the label and the open input.
	if not _active:
		_prompt.visible = false
		return
	var player: Player = _local_player()
	var close: bool = player != null and _in_range(player) and _choice == null and not _claimed.has(player.get_multiplayer_authority())
	_prompt.visible = close
	if close and Input.is_action_just_pressed("action"):
		request_open.rpc()


func _local_player() -> Player:
	return _find_player(multiplayer.get_unique_id())


func _in_range(player: Player) -> bool:
	var offset: Vector3 = player.global_position - global_position
	offset.y = 0.0
	return offset.length() <= OPEN_RANGE


func _find_player(peer_id: int) -> Player:
	for node: Node in get_tree().get_nodes_in_group("players"):
		var player: Player = node as Player
		if player and player.get_multiplayer_authority() == peer_id:
			return player
	return null


@rpc("any_peer", "call_local", "reliable")
func request_open() -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	if _claimed.has(sender):
		return
	var player: Player = _find_player(sender)
	if player == null or not _in_range(player):
		return
	if not _pending.has(sender):
		_pending[sender] = WeaponStats.roll_offers()
	_deliver.rpc_id(sender, _pending[sender])


@rpc("any_peer", "call_local", "reliable")
func _deliver(offers: PackedInt32Array) -> void:
	if multiplayer.get_remote_sender_id() > 1:
		return
	if _choice != null:
		return
	_set_choice_open(true)
	_choice = WeaponChoice.new()
	_choice.picked.connect(_on_picked)
	add_child(_choice)
	_choice.open(offers)


@rpc("any_peer", "call_local", "reliable")
func choose(index: int) -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	if not _pending.has(sender) or index < 0 or index > 2:
		return
	var offers: PackedInt32Array = _pending[sender]
	var kind: int = offers[index * 2]
	var rarity: int = offers[index * 2 + 1]
	_pending.erase(sender)
	_claimed[sender] = true
	var player: Player = _find_player(sender)
	if player:
		player.equip_loot.rpc(kind, rarity)
	_finish.rpc_id(sender)


@rpc("any_peer", "call_local", "reliable")
func _finish() -> void:
	if multiplayer.get_remote_sender_id() > 1:
		return
	_claimed[multiplayer.get_unique_id()] = true
	_set_choice_open(false)
	if _choice:
		_choice.queue_free()
		_choice = null


func _on_picked(index: int) -> void:
	_claimed[multiplayer.get_unique_id()] = true
	_choice = null
	_set_choice_open(false)
	choose.rpc(index)


func _set_choice_open(open: bool) -> void:
	var player: Player = _local_player()
	if player:
		player.weapon_choice_open = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func _build_prompt() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 5
	_prompt = Label.new()
	_prompt.text = "F  —  Abrir cofre"
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 22)
	_prompt.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_prompt.offset_top = -78
	_prompt.offset_bottom = -36
	_prompt.hide()
	layer.add_child(_prompt)
	add_child(layer)


func _build_marker() -> void:
	var marker: Label3D = Label3D.new()
	marker.text = "F"
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# Clears the lid of the dungeon chest mesh, which is 1.03 m tall.
	marker.position = Vector3(0, 1.4, 0)
	marker.font_size = 64
	marker.outline_size = 16
	marker.modulate = Color(1, 0.85, 0.4)
	var parent_scale: Vector3 = global_basis.get_scale()
	marker.scale = Vector3(1.0 / parent_scale.x, 1.0 / parent_scale.y, 1.0 / parent_scale.z)
	add_child(marker)
