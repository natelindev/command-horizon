extends Control

var _menu_launched: bool = false


func _ready():
	var args = OS.get_cmdline_user_args()
	if "--room-server" in args:
		_start_server.call_deferred("res://source/match/network/RoomServer.gd")
		return
	if "--dedicated-server" in args or "--server" in args:
		_start_server.call_deferred("res://source/match/network/DedicatedServer.gd")
		return
	var logos = load("res://source/Logos.tscn").instantiate()
	logos.tree_exited.connect(_enter_main_menu, CONNECT_ONE_SHOT)
	add_child(logos)


func _enter_main_menu() -> void:
	if _menu_launched or not is_inside_tree():
		return
	_menu_launched = true
	get_tree().change_scene_to_file("res://source/main-menu/Main.tscn")


func _start_server(script_path: String):
	get_tree().root.add_child(load(script_path).new())
