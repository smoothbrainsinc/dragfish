extends Node

func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)

func _on_node_added(node: Node) -> void:
	if node is VehicleBody3D:
		# Wait one frame so all VehicleWheel3D children are ready inside the vehicle
		call_deferred("_attach_water_physics", node)

func _attach_water_physics(vehicle: VehicleBody3D) -> void:
	if not is_instance_valid(vehicle) or vehicle.has_node("WaterPhysics"):
		return
	var wp := WaterPhysics.new()
	wp.name = "WaterPhysics"
	vehicle.add_child(wp)
