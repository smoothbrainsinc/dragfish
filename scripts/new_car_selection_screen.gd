extends Control

# Nodes
@onready var tree: Tree = $MarginContainer/VBoxContainer/HBoxContainer2/LeftPanelContainer/VBoxContainer/ScrollContainer/Tree
@onready var search: LineEdit = $MarginContainer/VBoxContainer/HBoxContainer2/LeftPanelContainer/VBoxContainer/LineEdit
@onready var viewport: SubViewport = $MarginContainer/VBoxContainer/HBoxContainer2/RightPanelContainer/VBoxContainer/SubViewportContainer/SubViewport
@onready var car_label: Label = $MarginContainer/VBoxContainer/HBoxContainer2/RightPanelContainer/VBoxContainer/Label
@onready var race_selected_btn: Button = $MarginContainer/VBoxContainer/HBoxContainer/RaceSelected_Button
@onready var race_last_btn: Button = $MarginContainer/VBoxContainer/HBoxContainer/RaceLast_Button

const RACE_SCENE = "res://scenes/pluto_raceway.tscn"

# Colors
const COLOR_DEFAULT = Color(1, 1, 1, 1)
const COLOR_PLAYER = Color(0.3, 1.0, 0.3, 1)   # Green
const COLOR_NPC = Color(0.3, 0.3, 1.0, 1)       # Blue
const COLOR_BOTH = Color(1.0, 0.3, 1.0, 1)      # Purple

var all_cars: Array[CarSetup] = []
var player_car: CarSetup = null
var npc_car: CarSetup = null
var current_preview_car: Node = null

func _ready():
	all_cars = GameManager.get_available_vehicles()
	_populate_tree(all_cars)
	_load_last_car()
	search.text_changed.connect(_on_search_changed)
	# Connect to gui_input to handle left/right click separately
	tree.gui_input.connect(_on_tree_gui_input)

func _populate_tree(cars: Array[CarSetup]) -> void:
	tree.clear()
	var root = tree.create_item()

	var classes: Dictionary = {}
	for car in cars:
		var class_name_str = car.car_class.display_name
		if not classes.has(class_name_str):
			classes[class_name_str] = []
		classes[class_name_str].append(car)
	
	for class_name_str in classes:
		var class_item = tree.create_item(root)
		class_item.set_text(0, class_name_str)
		class_item.set_selectable(0, false)
		class_item.set_collapsed(false)
		
		for car in classes[class_name_str]:
			var car_item = tree.create_item(class_item)
			car_item.set_text(0, car.display_name)
			car_item.set_metadata(0, car)
	
	_update_all_colors()

func _update_all_colors() -> void:
	var root = tree.get_root()
	if not root:
		return
	
	for class_item in root.get_children():
		for car_item in class_item.get_children():
			var car = car_item.get_metadata(0)
			if not car:
				continue
			
			if car == player_car and car == npc_car:
				car_item.set_custom_color(0, COLOR_BOTH)
			elif car == player_car:
				car_item.set_custom_color(0, COLOR_PLAYER)
			elif car == npc_car:
				car_item.set_custom_color(0, COLOR_NPC)
			else:
				car_item.set_custom_color(0, COLOR_DEFAULT)

func _on_search_changed(text: String) -> void:
	if text.strip_edges() == "":
		_populate_tree(all_cars)
		return
	var filtered: Array[CarSetup] = []
	for car in all_cars:
		if car.display_name.to_lower().contains(text.to_lower()):
			filtered.append(car)
	_populate_tree(filtered)

func _on_tree_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		tree.deselect_all()
		var mouse_pos = tree.get_local_mouse_position()
		var item = tree.get_item_at_position(mouse_pos)
		if not item:
			return
		var car = item.get_metadata(0)
		if not car:
			return
		
		if event.button_index == MOUSE_BUTTON_LEFT:
			# Left click = Player
			player_car = car
			_update_all_colors()
			_update_display()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			# Right click = NPC
			npc_car = car
			_update_all_colors()
			_update_display()
		# Prevent the event from propagating further
		tree.accept_event()

func _update_display() -> void:
	if player_car:
		if npc_car and npc_car != player_car:
			car_label.text = "Player: %s | NPC: %s" % [
				player_car.display_name,
				npc_car.display_name
			]
		elif npc_car == player_car:
			car_label.text = "Player & NPC: %s" % player_car.display_name
		else:
			car_label.text = "Player: %s" % player_car.display_name
		race_selected_btn.disabled = false
		_load_preview(player_car.scene_path)
	else:
		car_label.text = "Left-click for Player, Right-click for NPC"
		race_selected_btn.disabled = true

func _load_preview(scene_path: String) -> void:
	if current_preview_car and is_instance_valid(current_preview_car):
		current_preview_car.queue_free()
		current_preview_car = null
	
	var scene = load(scene_path)
	if not scene:
		push_error("Failed to load preview: " + scene_path)
		return
	
	var vehicle = scene.instantiate()
	_disable_physics(vehicle)
	viewport.add_child(vehicle)
	vehicle.position = Vector3.ZERO
	vehicle.rotation_degrees = Vector3(0, 30, 0)
	current_preview_car = vehicle

func _disable_physics(node: Node) -> void:
	node.set_process(false)
	node.set_physics_process(false)
	if node is VehicleBody3D:
		node.freeze = true
	for child in node.get_children():
		_disable_physics(child)

func _load_last_car() -> void:
	if not GameManager.last_raced_car:
		race_last_btn.disabled = true
		return
	player_car = GameManager.last_raced_car
	_update_all_colors()
	_update_display()

func _on_race_selected_pressed() -> void:
	if not player_car:
		return
	GameManager.player_car = player_car
	GameManager.npc_car = npc_car
	GameManager.last_raced_car = player_car
	GameManager.player_lane = 1
	GameManager.npc_lane = 2
	get_tree().change_scene_to_file(RACE_SCENE)

func _on_race_last_pressed() -> void:
	if not GameManager.last_raced_car:
		return
	GameManager.player_car = GameManager.last_raced_car
	GameManager.npc_car = null
	get_tree().change_scene_to_file(RACE_SCENE)

func _on_pit_pressed() -> void:
	if player_car:
		GameManager.player_car = player_car
		GameManager.npc_car = npc_car if npc_car != player_car else null
	get_tree().change_scene_to_file(GameManager.pit_scene_path())

func _on_details_pressed() -> void:
	# this will be the stats. all the stats
	pass

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/start_scene.tscn")

func _on_quit_pressed() -> void:
	get_tree().quit()

func _exit_tree() -> void:
	if current_preview_car and is_instance_valid(current_preview_car):
		current_preview_car.queue_free()
