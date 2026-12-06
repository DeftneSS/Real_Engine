class_name ReviveMarker
extends Area3D
## Glowing circle left where a player died. A living player standing on it for
## CHANNEL_TIME seconds revives them with one heart. The server owns the timer
## and broadcasts it so every peer shows the same countdown.

const CHANNEL_TIME: float = 5.0
const RADIUS: float = 1.8

var _progress: float = 0.0
var _channeling: bool = false
var _last_sent_second: int = -1
var _pulse: float = 0.0

var _ring_material: StandardMaterial3D
var _disc_material: StandardMaterial3D
var _fill: MeshInstance3D
var _light: OmniLight3D
var _label: Label3D
var _hud_label: Label


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitorable = false
	monitoring = true

	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = RADIUS
	shape.height = 2.0
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = 1.0
	add_child(collision)

	# The body origin sits below the capsule, so a mesh at y=0 is inside the floor.
	var ground_y: float = _ground_y()

	_disc_material = _glow_material(Color(1.0, 0.22, 0.32), 0.9)
	var disc: MeshInstance3D = MeshInstance3D.new()
	var disc_mesh: CylinderMesh = CylinderMesh.new()
	disc_mesh.top_radius = RADIUS
	disc_mesh.bottom_radius = RADIUS
	disc_mesh.height = 0.08
	disc.mesh = disc_mesh
	disc.material_override = _disc_material
	disc.position.y = ground_y + 0.06
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)

	_ring_material = _glow_material(Color(1.0, 0.75, 0.8), 1.0)
	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = RADIUS - 0.18
	torus.outer_radius = RADIUS + 0.05
	torus.rings = 16
	torus.ring_segments = 32
	ring.mesh = torus
	ring.material_override = _ring_material
	ring.position.y = ground_y + 0.1
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)

	var fill_material: StandardMaterial3D = _glow_material(Color(1.0, 0.9, 0.92), 0.95)
	_fill = MeshInstance3D.new()
	var fill_mesh: CylinderMesh = CylinderMesh.new()
	fill_mesh.top_radius = RADIUS - 0.22
	fill_mesh.bottom_radius = RADIUS - 0.22
	fill_mesh.height = 0.05
	_fill.mesh = fill_mesh
	_fill.material_override = fill_material
	_fill.position.y = ground_y + 0.12
	_fill.scale = Vector3(0.001, 1, 0.001)
	_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fill)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.35, 0.45)
	_light.light_energy = 2.5
	_light.omni_range = 5.0
	_light.shadow_enabled = false
	_light.position.y = ground_y + 0.6
	add_child(_light)

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3(0, ground_y + 1.8, 0)
	_label.font_size = 96
	_label.outline_size = 20
	_label.modulate = Color(1, 0.95, 0.95)
	_label.visible = false
	add_child(_label)

	set_physics_process(multiplayer.is_server())


func _physics_process(delta: float) -> void:
	var occupied: bool = _occupied()
	if not occupied:
		if _channeling or _progress > 0.0:
			_channeling = false
			_progress = 0.0
			_last_sent_second = -1
			_set_channel.rpc(false, 0.0)
		return

	_channeling = true
	_progress += delta
	var second: int = ceili(CHANNEL_TIME - _progress)
	if second != _last_sent_second:
		_last_sent_second = second
		_set_channel.rpc(true, _progress)

	if _progress >= CHANNEL_TIME:
		_channeling = false
		_progress = 0.0
		set_physics_process(false)
		_set_channel.rpc(false, 0.0)
		var player: Player = get_parent() as Player
		if player:
			player.revive_one_heart()


func _process(delta: float) -> void:
	_pulse += delta
	var glow: float = 1.8 + sin(_pulse * 5.0) * 0.9
	_ring_material.emission_energy_multiplier = glow
	_disc_material.emission_energy_multiplier = glow
	_light.light_energy = 1.6 + sin(_pulse * 5.0) * 1.0
	if not multiplayer.is_server() and _channeling:
		_progress = minf(_progress + delta, CHANNEL_TIME)
	_apply_visuals()


func _occupied() -> bool:
	for body: Node3D in get_overlapping_bodies():
		if body != get_parent() and body.is_in_group("players"):
			return true
	return false


@rpc("any_peer", "call_local", "reliable")
func _set_channel(active: bool, progress: float) -> void:
	if not _from_server():
		return
	_channeling = active
	_progress = progress
	_apply_visuals()


func _apply_visuals() -> void:
	var show_count: bool = _channeling and _progress > 0.0
	var remaining: int = maxi(ceili(CHANNEL_TIME - _progress), 1)
	_label.visible = show_count
	if show_count:
		_label.text = str(remaining)
	var filled: float = 0.0
	if show_count:
		filled = clampf(_progress / CHANNEL_TIME, 0.0, 1.0)
	_fill.scale = Vector3(maxf(filled, 0.001), 1.0, maxf(filled, 0.001))
	_show_hud(show_count and _local_player_in_range(), remaining)


func _show_hud(show: bool, remaining: int) -> void:
	if not show:
		if _hud_label:
			_hud_label.visible = false
		return
	if _hud_label == null:
		var layer: CanvasLayer = CanvasLayer.new()
		layer.layer = 20
		_hud_label = Label.new()
		_hud_label.set_anchors_preset(Control.PRESET_CENTER)
		_hud_label.offset_left = -100
		_hud_label.offset_right = 100
		_hud_label.offset_top = 36
		_hud_label.offset_bottom = 140
		_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_hud_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_hud_label.add_theme_font_size_override("font_size", 88)
		_hud_label.add_theme_constant_override("outline_size", 16)
		_hud_label.add_theme_color_override("font_color", Color(1, 0.92, 0.94))
		_hud_label.add_theme_color_override("font_outline_color", Color(0.15, 0, 0.02))
		_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_hud_label)
		add_child(layer)
	_hud_label.text = str(remaining)
	_hud_label.visible = true


func _local_player_in_range() -> bool:
	var local_id: int = multiplayer.get_unique_id()
	for node: Node in get_tree().get_nodes_in_group("players"):
		var player: Player = node as Player
		if player == null or player.get_multiplayer_authority() != local_id:
			continue
		var offset: Vector3 = player.global_position - global_position
		offset.y = 0.0
		return offset.length() <= RADIUS + 0.15
	return false


func _ground_y() -> float:
	var body: Node = get_parent()
	var collision: CollisionShape3D = body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collision == null:
		return 0.5
	var capsule: CapsuleShape3D = collision.shape as CapsuleShape3D
	if capsule == null:
		return collision.position.y
	return collision.position.y - capsule.height * 0.5


func _glow_material(color: Color, alpha: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(color.r, color.g, color.b, alpha)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 2.0
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _from_server() -> bool:
	var sender: int = multiplayer.get_remote_sender_id()
	return sender == 1 or (sender == 0 and multiplayer.is_server())
