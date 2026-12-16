# CarDataBuilder.gd
# One-time generator: builds the 3 class files and 7 car setup files
# from the old stock files. Safe to re-run (overwrites the new files only).
# Never touches or deletes anything old.

class_name CarDataBuilder
extends RefCounted

const CLASS_DIR := "res://vehicles/car_classes/"
const CAR_DIR := "res://vehicles/cars/"

## class id -> old stock VehicleConfig (source of the stock values)
const CLASS_SOURCES := {
	"meth_head": "res://vehicles/classes/meth_head_stock.tres",
	"tweeker": "res://vehicles/classes/tweeker_stock.tres",
	"broke_fuck": "res://vehicles/classes/broke_fuck_stock.tres",
}

## old car config file name -> class id
const CARS := {
	"atatRolling": "tweeker",
	"buckit": "tweeker",
	"real_drag": "meth_head",
	"dragonDDD": "meth_head",
	"real_drag_2": "meth_head",
	"krissie": "meth_head",
	"mustang": "broke_fuck",
}


static func run() -> void:
	DirAccess.make_dir_recursive_absolute(CLASS_DIR)
	DirAccess.make_dir_recursive_absolute(CAR_DIR)

	var classes := {}
	# meth_head first: it is the fallback for any class missing powertrain parts
	for id in ["meth_head", "tweeker", "broke_fuck"]:
		var k := _build_class(id, CLASS_SOURCES[id], classes.get("meth_head"))
		if k:
			classes[id] = k

	for cfg_name in CARS:
		var k: CarClass = classes.get(CARS[cfg_name])
		if k == null:
			push_error("[CarData] no class for %s" % cfg_name)
			continue
		_build_car(cfg_name, k)

	print("[CarData] done. Check res://vehicles/car_classes/ and res://vehicles/cars/")


static func default_limits() -> Dictionary:
	var d := {"downforce_coefficient": Vector2(0.0, 10.0)}
	for side in ["front", "rear"]:
		d[side + ".roll_influence"] = Vector2(0.0, 1.0)
		d[side + ".rest_length"] = Vector2(0.0, 0.5)
		d[side + ".friction_slip"] = Vector2(0.5, 300.0)
		d[side + ".suspension_travel"] = Vector2(0.01, 0.5)
		d[side + ".suspension_stiffness"] = Vector2(1.0, 100.0)
		d[side + ".suspension_max_force"] = Vector2(1000.0, 50000.0)
		d[side + ".damping_compression"] = Vector2(0.0, 2.0)
		d[side + ".damping_relaxation"] = Vector2(0.0, 2.0)
	return d


static func _build_class(id: String, src_path: String, fallback: CarClass) -> CarClass:
	var stock := ResourceLoader.load(src_path, "", ResourceLoader.CACHE_MODE_REPLACE) as VehicleConfig
	if stock == null:
		push_error("[CarData] cannot load %s" % src_path)
		return null
	var old: VehicleClassConfig = stock.vehicle_class
	var k := CarClass.new()
	k.class_id = id
	k.display_name = old.display_name if old else id
	k.description = old.description if old else ""
	k.tach_face = old.tach_face if old else null

	k.mass = stock.mass
	k.center_of_mass_offset = stock.center_of_mass_offset
	k.drag_coefficient = stock.drag_coefficient
	k.frontal_area = stock.frontal_area
	k.downforce_coefficient = stock.downforce_coefficient
	k.max_steer_angle = stock.max_steer_angle
	k.brake_force = stock.brake_force

	var fw: WheelConfig = stock.front_wheel_config
	var rw: WheelConfig = stock.rear_wheel_config
	if fw == null and old:
		fw = old.stock_front_wheel_config
	if rw == null and old:
		rw = old.stock_rear_wheel_config
	k.front_wheel = fw.duplicate(true)
	k.rear_wheel = rw.duplicate(true)
	k.engine = _part(id, "engine", stock.engine, fallback.engine if fallback else null)
	k.transmission = _part(id, "transmission", stock.transmission, fallback.transmission if fallback else null)
	k.front_tires = _part(id, "front_tires", stock.front_tires, fallback.front_tires if fallback else null)
	k.rear_tires = _part(id, "rear_tires", stock.rear_tires, fallback.rear_tires if fallback else null)
	k.tune_limits = default_limits()

	var path := CLASS_DIR + id + ".tres"
	var err := ResourceSaver.save(k, path)
	if err != OK:
		push_error("[CarData] failed to save %s (%d)" % [path, err])
		return null
	print("[CarData] class %s: mass=%.0f downforce=%.2f front travel=%.2f rear travel=%.2f" % [
		id, k.mass, k.downforce_coefficient, k.front_wheel.suspension_travel, k.rear_wheel.suspension_travel])
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as CarClass


## Private copy of a stock part. If the old stock never had one, copy it from
## the fallback class and say so loudly.
static func _part(id: String, part: String, src: Resource, fallback: Resource) -> Resource:
	if src != null:
		return src.duplicate(true)
	if fallback != null:
		push_warning("[CarData] class %s had no %s - copied from meth_head. Replace it in %s.tres" % [id, part, id])
		return fallback.duplicate(true)
	push_error("[CarData] class %s has no %s and there is no fallback" % [id, part])
	return null


static func _build_car(cfg_name: String, k: CarClass) -> void:
	var old := ResourceLoader.load("res://vehicles/configs/%s.tres" % cfg_name, "", ResourceLoader.CACHE_MODE_REPLACE) as VehicleConfig
	if old == null:
		push_error("[CarData] cannot load old config %s" % cfg_name)
		return
	var s := CarSetup.new()
	s.vehicle_name = old.vehicle_name if not old.vehicle_name.is_empty() else cfg_name
	s.display_name = old.display_name
	s.description = old.description
	s.scene_path = old.scene_path
	s.is_tunable = old.is_tunable
	s.car_class = k
	var path := CAR_DIR + s.vehicle_name + ".tres"
	var err := ResourceSaver.save(s, path)
	if err != OK:
		push_error("[CarData] failed to save %s (%d)" % [path, err])
		return
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as CarSetup
	var c := loaded.build()
	print("[CarData] car %s -> class %s | built mass=%.0f downforce=%.2f engine=%s scene=%s" % [
		loaded.vehicle_name, k.class_id, c.mass, c.downforce_coefficient, c.engine != null, c.scene_path])
