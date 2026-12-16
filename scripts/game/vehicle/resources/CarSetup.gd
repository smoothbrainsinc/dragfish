# CarSetup.gd
# One small .tres per car. Holds identity + ONLY what differs from the class stock.
# This is the only file the pit saves.

class_name CarSetup
extends Resource

@export var vehicle_name: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export var car_class: CarClass
@export_file("*.tscn") var scene_path: String = ""
@export var is_tunable: bool = true

## Key -> value. Only keys listed in car_class.tune_limits are allowed.
## A key that equals the class stock is removed, so this stays minimal.
@export var tune: Dictionary = {}


## Current value for a key: the tune if set, otherwise the class stock.
func get_value(key: String) -> Variant:
	if tune.has(key):
		return tune[key]
	return car_class.get_stock(key) if car_class else null


func set_value(key: String, value: Variant) -> void:
	if car_class == null or not car_class.is_tunable(key):
		push_warning("[CarSetup] %s: '%s' is not tunable in class %s" % [vehicle_name, key, car_class.class_id if car_class else "?"])
		return
	value = car_class.clamp_value(key, value)
	var stock = car_class.get_stock(key)
	var same := false
	if typeof(value) == TYPE_FLOAT and typeof(stock) == TYPE_FLOAT:
		same = is_equal_approx(value, stock)
	else:
		same = (value == stock)
	if same:
		tune.erase(key)
	else:
		tune[key] = value


func clear_tune() -> void:
	tune.clear()


func save() -> void:
	if resource_path.is_empty():
		push_error("[CarSetup] resource_path is empty - cannot save %s" % vehicle_name)
		return
	var err := ResourceSaver.save(self, resource_path)
	if err != OK:
		push_error("[CarSetup] Failed to save %s: error %d" % [vehicle_name, err])
	else:
		Log.d(Log.Category.SETUP, "[CarSetup] Saved: %s" % resource_path)


## Build the runtime VehicleConfig: class stock + this car's tune.
## The result is never saved. Every sub-resource is a private copy.
func build() -> VehicleConfig:
	var k := car_class
	var c := VehicleConfig.new()
	c.vehicle_name = vehicle_name
	c.display_name = display_name
	c.description = description
	c.scene_path = scene_path
	c.is_tunable = is_tunable
	c.car_class = k

	c.mass = k.mass
	c.center_of_mass_offset = k.center_of_mass_offset
	c.drag_coefficient = k.drag_coefficient
	c.frontal_area = k.frontal_area
	c.downforce_coefficient = k.downforce_coefficient
	c.max_steer_angle = k.max_steer_angle
	c.brake_force = k.brake_force

	c.front_wheel_config = k.front_wheel.duplicate(true)
	c.rear_wheel_config = k.rear_wheel.duplicate(true)
	c.engine = k.engine.duplicate(true)
	c.transmission = k.transmission.duplicate(true)
	c.front_tires = k.front_tires.duplicate(true)
	c.rear_tires = k.rear_tires.duplicate(true)

	for key in tune:
		if not k.is_tunable(key):
			push_warning("[CarSetup] %s: ignoring '%s' (not tunable in class %s)" % [vehicle_name, key, k.class_id])
			continue
		_apply(c, key, k.clamp_value(key, tune[key]))
	return c


func _apply(c: VehicleConfig, key: String, value: Variant) -> void:
	var parts := key.split(".")
	if parts.size() == 1:
		c.set(key, value)
		return
	var target: Object = null
	match parts[0]:
		"front": target = c.front_wheel_config
		"rear": target = c.rear_wheel_config
		"engine": target = c.engine
		"transmission": target = c.transmission
		"front_tires": target = c.front_tires
		"rear_tires": target = c.rear_tires
	if target == null:
		push_warning("[CarSetup] %s: unknown part in key '%s'" % [vehicle_name, key])
		return
	target.set(parts[1], value)


## One line per tuned value, for the race-start log.
func describe(c: VehicleConfig) -> String:
	var lines := PackedStringArray()
	lines.push_back("[Setup] %s class=%s mass=%.0f downforce=%.2f" % [vehicle_name, car_class.class_id, c.mass, c.downforce_coefficient])
	lines.push_back("[Setup] front travel=%.2f rest=%.2f stiff=%.2f | rear travel=%.2f rest=%.2f stiff=%.2f" % [
		c.front_wheel_config.suspension_travel, c.front_wheel_config.rest_length, c.front_wheel_config.suspension_stiffness,
		c.rear_wheel_config.suspension_travel, c.rear_wheel_config.rest_length, c.rear_wheel_config.suspension_stiffness])
	lines.push_back("[Setup] tune=%s" % str(tune))
	return "\n".join(lines)
