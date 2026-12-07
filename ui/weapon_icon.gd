class_name WeaponIcon
extends Control

var kind: WeaponStats.Kind = WeaponStats.Kind.SWORD
var tint: Color = Color.WHITE


func _draw() -> void:
	var center: Vector2 = size * 0.5
	match kind:
		WeaponStats.Kind.SWORD:
			draw_rect(Rect2(center.x - 5, 10, 10, size.y - 46), tint)
			draw_rect(Rect2(center.x - 26, size.y - 42, 52, 8), tint)
			draw_rect(Rect2(center.x - 4, size.y - 34, 8, 24), tint.darkened(0.35))
		WeaponStats.Kind.WAND:
			draw_line(Vector2(center.x, size.y - 20), Vector2(center.x, 30), tint, 3.0, true)
			draw_colored_polygon(PackedVector2Array([
				Vector2(center.x, 14),
				Vector2(center.x + 8, 22),
				Vector2(center.x, 30),
				Vector2(center.x - 8, 22),
			]), tint)
		_:
			draw_line(Vector2(center.x, size.y - 20), Vector2(center.x, 30), tint, 6.0, true)
			draw_circle(Vector2(center.x, 22), 12, tint)
