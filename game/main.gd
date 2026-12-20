extends Node3D

const SPEED := 6.0
const JUMP_VELOCITY := 5.2
const MOUSE_SENSITIVITY := 0.0025

var player: CharacterBody3D
var head: Node3D
var camera: Camera3D
var info: Label
var fps_label: Label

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
	env.ambient_light_color = Color(0.20, 0.25, 0.43)
	env.ambient_light_energy = 0.20
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-12, -55, 0)
	sun.light_energy = 0.38
	sun.light_color = Color(1.0, 0.47, 0.27)
	sun.shadow_enabled = true
	sun.shadow_blur = 2.5
	sun.directional_shadow_max_distance = 55.0
	add_child(sun)
	var sky_shader := Shader.new()
	sky_shader.code = """shader_type sky;
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
void sky() {
    vec3 dir = normalize(EYEDIR);
    vec3 sd = normalize(sun_direction);
    float h = smoothstep(-0.18, 0.65, dir.y);
    vec3 horizon = vec3(0.91, 0.39, 0.29);
    vec3 zenith = vec3(0.025, 0.045, 0.16);
    vec3 col = mix(horizon, zenith, h);
    col = mix(vec3(0.08, 0.085, 0.15), col, smoothstep(-0.22, 0.03, dir.y));
    float angle = acos(clamp(dot(dir, sd), -1.0, 1.0));
    col += vec3(1.0, 0.33, 0.12) * exp(-angle * 4.5) * 0.43;
    col += vec3(1.0, 0.63, 0.32) * exp(-angle * 24.0) * 0.55;
    float disc = 1.0 - smoothstep(0.010, 0.015, angle);
    col = mix(col, vec3(1.0, 0.82, 0.58), disc);
    COLOR = col;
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
	_build_evening_ground()
	_build_lamp()

func _build_evening_ground() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.position = Vector3(0, -0.5, 0)
	var visual := MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(120, 1, 120)
	visual.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.19, 0.22, 0.29)
	mat.roughness = 0.78
	mat.metallic = 0.12
	visual.material_override = mat
	floor_body.add_child(visual)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(120, 1, 120)
	collision.shape = shape
	floor_body.add_child(collision)
	add_child(floor_body)

func _build_lamp() -> void:
	# Tall warm streetlight with visible emissive bulb and real point lighting.
	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.095
	pole_mesh.bottom_radius = 0.14
	pole_mesh.height = 4.5
	pole.mesh = pole_mesh
	pole.position = Vector3(0, 2.25, 0)
	var dark_metal := StandardMaterial3D.new()
	dark_metal.albedo_color = Color(0.095, 0.105, 0.14)
	dark_metal.metallic = 0.65
	dark_metal.roughness = 0.35
	pole.material_override = dark_metal
	add_child(pole)
	var arm := MeshInstance3D.new()
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(1.3, 0.12, 0.14)
	arm.mesh = arm_mesh
	arm.position = Vector3(0.58, 4.45, 0)
	arm.material_override = dark_metal
	add_child(arm)
	var housing := MeshInstance3D.new()
	var housing_mesh := CylinderMesh.new()
	housing_mesh.top_radius = 0.39
	housing_mesh.bottom_radius = 0.32
	housing_mesh.height = 0.22
	housing.mesh = housing_mesh
	housing.position = Vector3(1.12, 4.33, 0)
	housing.material_override = dark_metal
	add_child(housing)
	var bulb := MeshInstance3D.new()
	var bulb_mesh := SphereMesh.new()
	bulb_mesh.radius = 0.20
	bulb_mesh.height = 0.40
	bulb.mesh = bulb_mesh
	bulb.position = Vector3(1.12, 4.15, 0)
	var glow_material := StandardMaterial3D.new()
	glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_material.albedo_color = Color(1.0, 0.77, 0.39)
	glow_material.emission_enabled = true
	glow_material.emission = Color(1.0, 0.64, 0.24)
	glow_material.emission_energy_multiplier = 3.0
	bulb.material_override = glow_material
	add_child(bulb)
	var light := OmniLight3D.new()
	light.position = Vector3(1.12, 4.05, 0)
	light.light_color = Color(1.0, 0.67, 0.34)
	light.light_energy = 3.4
	light.omni_range = 16.0
	light.shadow_enabled = true
	light.shadow_bias = 0.12
	add_child(light)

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
	info.text = "WASD move | SPACE jump | ESC cursor | Evening lighting test"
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
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		head.rotate_x(-event.relative.y * MOUSE_SENSITIVITY)
		head.rotation.x = clamp(head.rotation.x, -1.5, 1.5)

func _physics_process(delta: float) -> void:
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
