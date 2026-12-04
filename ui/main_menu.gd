class_name MainMenu
extends Control


@onready var host: Button = %Host
@onready var join: Button = %Join
@onready var tutorial: Button = %Tutorial
@onready var credits: Button = %Credits
@onready var quit: Button = %Quit


func _ready() -> void:
	if Game.instance.multiplayer_test:
		get_tree().change_scene_to_file.call_deferred("res://lobby/lobby_test.tscn")
		return

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	quit.pressed.connect(func() -> void: get_tree().quit())
	host.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://lobby/host_screen.tscn"))
	join.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://lobby/join_screen.tscn"))
	credits.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://ui/credits.tscn"))
	tutorial.pressed.connect(_start_tutorial)

	host.grab_focus()


func _start_tutorial() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	Game.instance.players.clear()
	Game.instance.add_player(Statics.PlayerData.new(1, "Tutorial", 0))
	Game.instance.tutorial = true
	get_tree().change_scene_to_file("res://scene/level_1.tscn")
