extends Node
## Vehicle debug view. Press F3 to turn it on/off.
## Shows every car on the track (yours and the NPC) so you can compare them.
##
## In the 3D view:
##   BLUE line   = the way the car is pointing
##   RED line    = the way the car is actually moving
##   YELLOW line = the way each wheel is pointed
##   TALL BAR    = how hard each driven wheel is being pushed (left vs right)
##   WHEEL TICK  = green = gripping, red = sliding, grey = in the air
##   TRAIL       = where the car has been (cyan = player, orange = NPC)

const TOGGLE_KEY := KEY_F3
const TRAIL_POINTS := 800
const TRAIL_EVERY := 3        # physics frames between trail points
const RESCAN_SECONDS := 0.5

var _on := false
var _cars: Array = []
var _trails := {}             # VehicleController -> PackedVector3Array
var _mesh := ImmediateMesh.new()
var _verts := PackedVector3Array()
var _colors := PackedColorArray()
var _label := Label.new()
var _rescan := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	mi.material_override = mat
	add_child(mi)

	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_label.position = Vector2(12, 12)
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	_label.visible = false
	layer.add_child(_label)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == TOGGLE_KEY:
		_on = not _on
		_label.visible = _on
		_mesh.clear_surfaces()
		if not _on:
			_trails.clear()


func _physics_process(delta: float) -> void:
	if not _on:
		return

	_rescan -= delta
	if _rescan <= 0.0:
		_rescan = RESCAN_SECONDS
		_cars.clear()
		_find_cars(get_tree().root)

	_mesh.clear_surfaces()
	_verts.clear()
	_colors.clear()

	var text := ""
	for car in _cars:
		if not _usable(car):
			continue
		_draw_car(car)
		text += _car_text(car) + "\n"

	if not _verts.is_empty():
		_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		for i in _verts.size():
			_mesh.surface_set_color(_colors[i])
			_mesh.surface_add_vertex(_verts[i])
		_mesh.surface_end()
	_label.text = text if text != "" else "Vehicle debug: no cars in the race yet"


## A car can be removed between rescans, so check it every frame.
func _usable(car) -> bool:
	if not is_instance_valid(car) or not car.is_inside_tree() or not car.initialized:
		return false
	for w in car.all_wheels:
		if not is_instance_valid(w) or not w.is_inside_tree():
			return false
	return true


func _find_cars(node: Node) -> void:
	if node is VehicleController:
		_cars.append(node)
	for c in node.get_children():
		_find_cars(c)


func _draw_car(car: VehicleController) -> void:
	var origin := car.global_position + Vector3(0, 0.6, 0)
	var fwd := car.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()

	# Where it points (blue) vs where it moves (red).
	_line(origin, origin + fwd * 8.0, Color(0.2, 0.4, 1.0))
	var vel := car.linear_velocity
	vel.y = 0.0
	if vel.length() > 1.0:
		_line(origin, origin + vel.normalized() * 8.0, Color(1.0, 0.15, 0.15))

	# Each wheel.
	for w in car.all_wheels:
		var p := w.global_position
		var wf := w.global_basis.z
		wf.y = 0.0
		wf = wf.normalized()
		_line(p, p + wf * 1.2, Color(1.0, 0.9, 0.0))

		var tick := Color(0.6, 0.6, 0.6)
		if w.is_in_contact():
			tick = Color(1.0, 0.1, 0.1).lerp(Color(0.1, 1.0, 0.1), clampf(w.get_skidinfo(), 0.0, 1.0))
		_line(p, p + Vector3(0, 0.5, 0), tick)

		if w.use_as_traction:
			var h := clampf(absf(w.engine_force) / 10000.0, 0.0, 4.0)
			var side := p + car.global_basis.x * signf(car.to_local(p).x) * 0.4
			_line(side, side + Vector3(0, h, 0), Color(1.0, 0.2, 1.0))

	# Path.
	var trail: PackedVector3Array = _trails.get(car, PackedVector3Array())
	if Engine.get_physics_frames() % TRAIL_EVERY == 0:
		trail.append(car.global_position + Vector3(0, 0.2, 0))
		if trail.size() > TRAIL_POINTS:
			trail = trail.slice(trail.size() - TRAIL_POINTS)
		_trails[car] = trail
	var col := Color(0.0, 1.0, 1.0) if car.is_player else Color(1.0, 0.55, 0.0)
	for i in range(1, trail.size()):
		_line(trail[i - 1], trail[i], col)


func _car_text(car: VehicleController) -> String:
	var local := car.global_basis.inverse() * car.linear_velocity
	var slip_deg := 0.0
	if absf(local.z) > 2.0:
		slip_deg = rad_to_deg(atan2(local.x, local.z))
	var steer_deg := 0.0
	if not car.steering_wheels.is_empty():
		steer_deg = rad_to_deg(car.steering_wheels[0].steering)

	var off := 0.0
	var marker = car.get_meta("spawn_marker", null)
	if marker is Node3D:
		off = car.global_position.x - marker.global_position.x

	var s := "%s  (%s)\n" % [car.name, "PLAYER" if car.is_player else "NPC"]
	s += "  speed %.1f m/s   sideways %.2f m/s   sliding angle %.1f deg\n" % [absf(local.z), local.x, slip_deg]
	s += "  steering %.2f deg   turning rate %.3f rad/s   off lane centre %.2f m\n" % [steer_deg, car.angular_velocity.y, off]
	for w in car.all_wheels:
		s += "  %-10s %s grip %.2f  push %6.0f  rpm %6.1f\n" % [
			w.name,
			"ground" if w.is_in_contact() else "AIR   ",
			w.get_skidinfo(), w.engine_force, w.get_rpm()
		]
	return s


func _line(a: Vector3, b: Vector3, c: Color) -> void:
	_verts.append(a)
	_colors.append(c)
	_verts.append(b)
	_colors.append(c)
