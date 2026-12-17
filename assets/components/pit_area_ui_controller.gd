# pit_area_ui_controller.gd
# One script for every class pit. It finds the PitSpinBoxes in the scene and
# ties each one to its tune_key on the selected car (CarSetup).
#   Edit  -> changes the car's tune
#   Save  -> writes the car's .tres (the class file is never touched)
#   Reset -> clears the tune, back to class stock (press Save to keep it)

extends Node

const RACE_SCENE := "res://scenes/pluto_raceway.tscn"
const SELECT_SCENE := "res://scenes/new_car_selection_screen.tscn"

@onready var reset_button: Button = $"../PropertyLabels/HBoxContainer/Panel/ColorRect/GridContainer/Reset"
@onready var save_button: Button = $"../PropertyLabels/HBoxContainer/Panel/ColorRect/GridContainer/Save"

var car: CarSetup
var boxes: Array[PitSpinBox] = []


func _ready() -> void:
	car = GameManager.player_car
	if car == null:
		push_error("[PitUI] No car selected in GameManager.")
		save_button.disabled = true
		reset_button.disabled = true
		return
	_show_car()
	_setup_boxes()
	save_button.disabled = not car.is_tunable
	reset_button.disabled = not car.is_tunable


func _show_car() -> void:
	var viewport := get_parent().get_node_or_null("PropertyLabels/HBoxContainer/Panel/CarImage/SubViewport")
	var scene: PackedScene = load(car.scene_path)
	if viewport == null or scene == null:
		push_error("[PitUI] Cannot show car: %s" % car.scene_path)
		return
	var body: VehicleBody3D = scene.instantiate()
	body.freeze = true
	viewport.add_child(body)
	body.rotation_degrees.y = 30


func _setup_boxes() -> void:
	for node in get_parent().find_children("*", "SpinBox", true, false):
		var box := node as PitSpinBox
		if box == null or not car.is_tunable or not car.car_class.is_tunable(box.tune_key):
			(node as SpinBox).editable = false
			continue
		var limit: Vector2 = car.car_class.tune_limits[box.tune_key]
		box.allow_greater = false
		box.allow_lesser = false
		box.step = 0.01
		box.min_value = limit.x
		box.max_value = limit.y
		boxes.append(box)
	_load_values()
	for box in boxes:
		box.value_changed.connect(_on_value_changed.bind(box.tune_key))


func _load_values() -> void:
	for box in boxes:
		box.set_value_no_signal(car.get_value(box.tune_key))


func _on_value_changed(value: float, key: String) -> void:
	car.set_value(key, value)
	# Left and right boxes share a key, so keep them matching
	_load_values()


func _on_save_pressed() -> void:
	if car:
		car.save()


func _on_reset_pressed() -> void:
	if car:
		car.clear_tune()
		_load_values()


func _on_race_pressed() -> void:
	get_tree().change_scene_to_file(RACE_SCENE)


func _on_select_pressed() -> void:
	get_tree().change_scene_to_file(SELECT_SCENE)
