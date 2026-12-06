class_name WeaponChoice
extends CanvasLayer

signal picked(index: int)

var _open: bool = false


func open(offers: PackedInt32Array) -> void:
	if _open:
		return
	_open = true
	layer = 20

	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var title: Label = Label.new()
	title.text = "Elige un arma"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.offset_left = -200
	title.offset_right = 200
	title.offset_top = 48
	title.offset_bottom = 96
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)

	var centering: CenterContainer = CenterContainer.new()
	centering.set_anchors_preset(Control.PRESET_FULL_RECT)
	centering.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(centering)

	var cards: HBoxContainer = HBoxContainer.new()
	cards.add_theme_constant_override("separation", 28)
	centering.add_child(cards)

	for index: int in 3:
		var kind: WeaponStats.Kind = offers[index * 2]
		var rarity: WeaponStats.Rarity = offers[index * 2 + 1]
		cards.add_child(_card(index, kind, rarity))


func _card(index: int, kind: WeaponStats.Kind, rarity: WeaponStats.Rarity) -> Panel:
	var color: Color = WeaponStats.RARITY_COLORS[rarity]
	var damage: int = WeaponStats.damage(kind, rarity)
	var health: int = WeaponStats.health(kind, rarity)
	var panel: Panel = Panel.new()
	panel.custom_minimum_size = Vector2(220, 300)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.clip_contents = false
	var normal: StyleBoxFlat = _style(color, Color(0.1, 0.09, 0.08, 0.96))
	var hover: StyleBoxFlat = _style(color, Color(0.18, 0.14, 0.1, 0.98))
	panel.add_theme_stylebox_override("panel", normal)
	panel.mouse_entered.connect(func() -> void: panel.add_theme_stylebox_override("panel", hover))
	panel.mouse_exited.connect(func() -> void: panel.add_theme_stylebox_override("panel", normal))
	panel.gui_input.connect(func(event: InputEvent) -> void:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			panel.accept_event()
			_pick(index)
	)

	var icon: WeaponIcon = WeaponIcon.new()
	icon.kind = kind
	icon.tint = color
	icon.position = Vector2(20, 78)
	icon.size = Vector2(180, 90)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(icon)

	panel.add_child(_placed_label(WeaponStats.RARITY_NAMES[rarity], 16, 22, color))
	panel.add_child(_placed_label(WeaponStats.KIND_NAMES[kind], 44, 28, Color.WHITE))
	panel.add_child(_placed_label("Daño  %d" % damage, 186, 26, Color(1, 0.85, 0.45)))
	panel.add_child(_placed_label("Vida  %d" % health, 230, 26, Color(0.55, 1, 0.6)))
	return panel


func _placed_label(text: String, y: float, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.position = Vector2(10, y)
	label.size = Vector2(200, 40)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _style(border: Color, background: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	return style


func _pick(index: int) -> void:
	if not _open:
		return
	_open = false
	picked.emit(index)
	queue_free()
