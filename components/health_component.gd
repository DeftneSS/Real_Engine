class_name HealthComponent
extends Node
## Server-authoritative health. Only the server applies damage; the new value
## is broadcast to every peer so signals fire everywhere.

signal health_changed(current_health: int, max_health: int)
signal died
signal revived

@export var max_health: int = 6

var current_health: int

var _base_max_health: int


func _ready() -> void:
	_base_max_health = max_health
	current_health = max_health


func is_dead() -> bool:
	return current_health <= 0


func take_damage(amount: int) -> void:
	if not multiplayer.is_server() or is_dead():
		return
	_set_health.rpc(maxi(current_health - amount, 0))


## Brings a dead player back. One heart is 2 health points.
func revive(amount: int) -> void:
	if not multiplayer.is_server() or not is_dead():
		return
	_set_health.rpc(clampi(amount, 1, max_health))


## Replaces the bonus granted by the equipped weapon. Extra points are added
## to the current health; losing bonus health cannot drop a living player to 0.
func set_bonus(bonus: int) -> void:
	if not multiplayer.is_server() or is_dead():
		return
	var new_max: int = _base_max_health + bonus
	var new_current: int = clampi(current_health + new_max - max_health, 1, new_max)
	_apply_totals.rpc(new_max, new_current)


## Applies a carried-over weapon bonus at spawn time with full health. Runs
## locally on every peer (deterministic), so no RPC to a node that may not
## exist yet on clients.
func restore_bonus(bonus: int) -> void:
	max_health = _base_max_health + bonus
	current_health = max_health
	health_changed.emit(current_health, max_health)


# any_peer because the owning node's authority may be a client (players),
# but only the server is allowed to change health. sender 0 is the server's
# own call_local; sender 1 is the server as seen by the other peers.
@rpc("any_peer", "call_local", "reliable")
func _set_health(value: int) -> void:
	if not _from_server():
		return
	var was_dead: bool = is_dead()
	current_health = value
	health_changed.emit(current_health, max_health)
	if is_dead():
		died.emit()
	elif was_dead:
		revived.emit()


@rpc("any_peer", "call_local", "reliable")
func _apply_totals(new_max: int, new_current: int) -> void:
	if not _from_server():
		return
	max_health = new_max
	current_health = new_current
	health_changed.emit(current_health, max_health)


func _from_server() -> bool:
	var sender: int = multiplayer.get_remote_sender_id()
	return sender == 1 or (sender == 0 and multiplayer.is_server())
