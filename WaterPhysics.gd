class_name WaterPhysics
extends Node

@export_group("Simulation Physics")
@export var water_density := 1000.0           # kg/m^3 (freshwater lake)
@export var tire_buoyancy_multiplier := 1.15  # Air volume inside tires
@export var min_floating_tire_radius := 0.35
@export var chassis_buoyancy := 3200.0        # Sealed body/tub displacement (N per meter submerged)
@export var max_submerge_depth := 1.0

@export_group("Water Damping (Stops Bouncing & Flipping)")
@export var vertical_damping := 1800.0        # Absorbs splashdown impact so water doesn't act like a trampoline
@export var linear_water_drag := 1.6          # Horizontal water resistance
@export var angular_water_drag := 8.5         # Strong roll/pitch stabilization in water
@export var upright_righting_torque := 4500.0 # Keeps floating hull/tires from staying upside down

@export_group("Hydroplaning & Propulsion")
@export var hydroplane_min_speed := 18.0      # ~40 MPH threshold where wide tires skim
@export var hydroplane_lift_factor := 6.5     # Smooth planing lift on wide tires
@export var paddle_thrust_factor := 0.25      # Rear tire paddle propulsion when throttling



var _body: RigidBody3D
var _water: WaterSurface
var _probes: Array[Dictionary] = []

func _ready() -> void:
	_body = get_parent() as RigidBody3D
	if not _body:
		return
	_auto_discover_wheels()

func _auto_discover_wheels() -> void:
	_probes.clear()
	var min_z := 0.0
	var max_z := 0.0

	for child in _body.find_children("*", "VehicleWheel3D", true, false):
		var wheel := child as VehicleWheel3D
		var radius := wheel.wheel_radius
		var width := _estimate_tire_width(wheel, radius)

		var volume := PI * radius * radius * width
		var max_buoyant_newtons := water_density * volume * 9.81 * tire_buoyancy_multiplier
		var strength_per_meter := max_buoyant_newtons / maxf(radius * 2.0, 0.2)

		if radius < min_floating_tire_radius and width < 0.25:
			strength_per_meter *= 0.25

		var is_rear := wheel.position.z < 0.0 or "rear" in wheel.name.to_lower() or "rl" in wheel.name.to_lower() or "rr" in wheel.name.to_lower()
		min_z = minf(min_z, wheel.position.z)
		max_z = maxf(max_z, wheel.position.z)

		_probes.append({
			"node": wheel,
			"strength": strength_per_meter,
			"width": width,
			"radius": radius,
			"is_rear": is_rear
		})

	# Chassis belly points auto-fitted to wheelbase
	var front_belly := Marker3D.new()
	front_belly.position = Vector3(0.0, 0.1, max_z if max_z > 0.2 else 1.5)
	_body.add_child(front_belly)
	_probes.append({"node": front_belly, "strength": chassis_buoyancy, "width": 0.6, "radius": 0.0, "is_rear": false})

	var rear_belly := Marker3D.new()
	rear_belly.position = Vector3(0.0, 0.1, min_z if min_z < -0.2 else -1.5)
	_body.add_child(rear_belly)
	_probes.append({"node": rear_belly, "strength": chassis_buoyancy, "width": 0.6, "radius": 0.0, "is_rear": true})

func _estimate_tire_width(wheel: VehicleWheel3D, fallback_radius: float) -> float:
	for child in wheel.get_children():
		if child is MeshInstance3D and child.mesh:
			var aabb: AABB = child.mesh.get_aabb()
			if aabb.size.x > 0.05:
				return aabb.size.x * child.scale.x
	return fallback_radius * 0.65

func _physics_process(_delta: float) -> void:
	if not _body:
		return
	if not _water:
		_water = get_tree().get_first_node_in_group("water_surface") as WaterSurface
		if not _water:
			return

	if not _water.has_body(_body):
		return


	var forward_dir := _body.global_transform.basis.z if _body is VehicleBody3D else -_body.global_transform.basis.z
	var abs_speed := _body.linear_velocity.length()
	var submerged_count := 0

	for p in _probes:
		var node: Node3D = p["node"]
		if not is_instance_valid(node):
			continue

		var radius: float = p["radius"]
		var width: float = p["width"]
		var strength: float = p["strength"]
		var is_rear: bool = p["is_rear"]

		var contact_pos := node.global_position - Vector3(0.0, radius, 0.0)
		var surface_y := _water.get_wave_height(Vector2(contact_pos.x, contact_pos.z))

		if contact_pos.y < surface_y:
			submerged_count += 1
			var depth := clampf(surface_y - contact_pos.y, 0.0, max_submerge_depth)
			var r_offset := contact_pos - _body.global_position

			# Point velocity at this specific wheel/probe so we can damp vertical bounce!
			var point_vel := _body.linear_velocity + _body.angular_velocity.cross(r_offset)
			var damping_force := -point_vel.y * vertical_damping

			var up_force: float = maxf(0.0, (depth * strength) + damping_force)

			# High-speed hydroplaning lift
			if abs_speed > hydroplane_min_speed and radius > 0.0:
				var planing_speed := abs_speed - hydroplane_min_speed
				up_force += planing_speed * planing_speed * width * hydroplane_lift_factor

			_body.apply_force(Vector3.UP * up_force, r_offset)

			# Paddle-wheel propulsion when throttling in water
			if is_rear and Input.is_action_pressed("ui_up"):
				_body.apply_force(forward_dir * strength * width * paddle_thrust_factor, r_offset)

	if submerged_count > 0:
		var ratio := float(submerged_count) / float(_probes.size())
		var mass_scale := _body.mass * 0.05
		_body.apply_central_force(-_body.linear_velocity * linear_water_drag * ratio * mass_scale)
		_body.apply_torque(-_body.angular_velocity * angular_water_drag * ratio * mass_scale)

		# Gentle hydrodynamic righting torque so floating tires keep the vehicle upright
		var righting_axis := _body.global_transform.basis.y.cross(Vector3.UP)
		_body.apply_torque(righting_axis * upright_righting_torque * ratio)
