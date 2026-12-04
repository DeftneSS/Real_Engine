class_name PauseMenu
extends Control
## ESC menu for the local player, instantiated by Player._create_hud().
##
## It only pauses the tree in single player (the tutorial). In an online match
## `get_tree().paused` would freeze this peer while the server keeps simulating
## enemies and the other players, so there the menu is an overlay and the game
## keeps running -- the mouse is released but the character stays exposed.

@onready var body: Control = %Body
@onready var resume_button: Button = %Resume
@onready var menu_button: Button = %ToMenu
@onready var quit_button: Button = %Quit
@onready var warning: Label = %Warning

var is_open: bool = false


func _ready() -> void:
	# ALWAYS so the menu still runs (and can close itself) while paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	body.hide()
	resume_button.pressed.connect(close)
	menu_button.pressed.connect(_leave)
	quit_button.pressed.connect(func() -> void: get_tree().quit())


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if is_open:
		close()
	else:
		open()


func open() -> void:
	is_open = true
	body.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Pausing is safe only when nobody else is simulating the world.
	var online: bool = Game.instance.is_online()
	warning.visible = online
	if not online:
		get_tree().paused = true
	resume_button.grab_focus()


func close() -> void:
	is_open = false
	body.hide()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _leave() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Game.instance.tutorial = false
	Lobby.instance.go_to_menu()
