extends Node3D

const SPEED := 6.0
const JUMP_VELOCITY := 5.2
const MOUSE_SENSITIVITY := 0.0025

var player: CharacterBody3D
var head: Node3D
var camera: Camera3D
var info: Label
var fps_label: Label
var held_money: RigidBody3D

func _ready() -> void:
	Engine.max_fps = 0
	Engine.physics_ticks_per_second = 120
	get_viewport().msaa_3d = Viewport.MSAA_4X
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_build_world()
	_build_player()
	_build_ui()

func _build_world() -> void:
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.65, 0.76, 0.95)
	env.ambient_light_energy = 0.35
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 1.5
	sun.light_color = Color(1.0, 0.94, 0.78)
	sun.shadow_enabled = true
	sun.shadow_blur = 2.5
	sun.directional_shadow_max_distance = 55.0
	add_child(sun)
	var sky_shader := Shader.new()
	sky_shader.code = """shader_type sky;
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
void sky() {
    vec3 dir = normalize(EYEDIR);
    vec3 sun_dir = normalize(sun_direction);
    float h = smoothstep(-0.15, 0.75, dir.y);
    vec3 sky_blue = mix(vec3(0.73, 0.86, 0.99), vec3(0.09, 0.35, 0.76), h);
    float above = smoothstep(-0.25, 0.02, dir.y);
    vec3 color = mix(vec3(0.63, 0.73, 0.83), sky_blue, above);
    float sun_dot = clamp(dot(dir, sun_dir), 0.0, 1.0);
    float angle = acos(clamp(sun_dot, -1.0, 1.0));
    float warm_haze = exp(-angle * 5.0) * 0.24;
    float broad_glow = exp(-angle * 18.0) * 0.55;
    float inner_glow = exp(-angle * 75.0) * 0.65;
    float sun_disc = 1.0 - smoothstep(0.008, 0.012, angle);
    color += vec3(1.0, 0.62, 0.27) * warm_haze;
    color += vec3(1.0, 0.83, 0.52) * broad_glow;
    color += vec3(1.0, 0.95, 0.79) * inner_glow;
    color = mix(color, vec3(1.0, 0.98, 0.88), sun_disc);
    COLOR = color;

}
"""
	var sky_material := ShaderMaterial.new()
	sky_material.shader = sky_shader
	# DirectionalLight3D shines along its local -Z; +Z points toward the sun.
	sky_material.set_shader_parameter("sun_direction", sun.global_transform.basis.z.normalized())
	var sky := Sky.new()
	sky.sky_material = sky_material
	env.sky = sky
	environment.environment = env
	add_child(environment)
	_make_box(Vector3(0, -0.5, 0), Vector3(34, 1, 34), Color(0.18, 0.24, 0.25))
	_make_sphere(Vector3(0, 1.0, 0), 1.0, Color(0.95, 0.18, 0.12))
	_make_sphere(Vector3(0, 3.2, 0), 0.8, Color(0.15, 0.55, 1.0))
	_make_box(Vector3(4.0, 0.5, 0.0), Vector3(3.0, 1.0, 3.0), Color(0.9, 0.65, 0.2))
	for i in range(5):
		_make_money(Vector3(-3.0 + float(i) * 0.8, 0.25, 4.0))

func _make_money(pos: Vector3) -> void:
	var bill := RigidBody3D.new()
	bill.position = pos
	bill.mass = 0.15
	bill.add_to_group("money")
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.65, 0.06, 0.34)
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.15, 0.62, 0.29)
	mesh_instance.material_override = material
	bill.add_child(mesh_instance)
	var mark := MeshInstance3D.new()
	var mark_mesh := BoxMesh.new()
	mark_mesh.size = Vector3(0.19, 0.008, 0.24)
	mark.mesh = mark_mesh
	mark.position.y = 0.035
	var mark_material := StandardMaterial3D.new()
	mark_material.albedo_color = Color(0.9, 0.82, 0.35)
	mark.material_override = mark_material
	bill.add_child(mark)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.65, 0.06, 0.34)
	collision.shape = shape
	bill.add_child(collision)
	add_child(bill)

func _try_pick_money() -> void:
	var from := camera.global_position
	var to := from + -camera.global_transform.basis.z * 5.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var object: Object = hit["collider"]
		if object is RigidBody3D and object.is_in_group("money"):
			held_money = object as RigidBody3D
			held_money.freeze = true
			held_money.linear_velocity = Vector3.ZERO
			held_money.angular_velocity = Vector3.ZERO

func _drop_money() -> void:
	if is_instance_valid(held_money):
		held_money.freeze = false
		held_money.linear_velocity = Vector3.ZERO
	held_money = null

func _make_sphere(pos: Vector3, radius: float, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var visual := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	visual.mesh = sphere
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	visual.material_override = material
	body.add_child(visual)
	var collision := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	collision.shape = shape
	body.add_child(collision)
	add_child(body)

func _make_box(pos: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh_instance.material_override = material
	body.add_child(mesh_instance)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.position = Vector3(0, 2, 8)
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	collider.shape = capsule
	player.add_child(collider)
	head = Node3D.new()
	head.position.y = 0.65
	player.add_child(head)
	camera = Camera3D.new()
	camera.current = true
	head.add_child(camera)
	add_child(player)

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	info = Label.new()
	info.text = "WASD move | SPACE jump | hold LMB on money to grab | release to drop | ESC cursor"
	info.position = Vector2(16, 16)
	ui.add_child(info)
	fps_label = Label.new()
	fps_label.position = Vector2(16, 44)
	fps_label.text = "FPS: ... | uncapped"
	ui.add_child(fps_label)
	var crosshair := ColorRect.new()
	crosshair.color = Color(1.0, 1.0, 1.0, 1.0)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -2.0
	crosshair.offset_top = -2.0
	crosshair.offset_right = 2.0
	crosshair.offset_bottom = 2.0
	ui.add_child(crosshair)

func _process(_delta: float) -> void:
	fps_label.text = "FPS: %d | uncapped" % Engine.get_frames_per_second()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			else:
				_try_pick_money()
		else:
			_drop_money()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		head.rotate_x(-event.relative.y * MOUSE_SENSITIVITY)
		head.rotation.x = clamp(head.rotation.x, -1.5, 1.5)

func _physics_process(delta: float) -> void:
	if is_instance_valid(held_money):
		var target := camera.global_position - camera.global_transform.basis.z * 2.2
		held_money.global_position = held_money.global_position.lerp(target, min(1.0, delta * 16.0))
	if not player.is_on_floor():
		player.velocity.y -= 9.8 * delta
	if Input.is_key_pressed(KEY_SPACE) and player.is_on_floor():
		player.velocity.y = JUMP_VELOCITY
	var direction := Vector2.ZERO
	if Input.is_key_pressed(KEY_W): direction.y -= 1
	if Input.is_key_pressed(KEY_S): direction.y += 1
	if Input.is_key_pressed(KEY_A): direction.x -= 1
	if Input.is_key_pressed(KEY_D): direction.x += 1
	var movement := player.global_transform.basis * Vector3(direction.x, 0, direction.y).normalized()
	player.velocity.x = movement.x * SPEED
	player.velocity.z = movement.z * SPEED
	player.move_and_slide()
