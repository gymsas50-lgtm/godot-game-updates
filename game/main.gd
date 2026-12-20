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
	env.ambient_light_color = Color(0.10, 0.14, 0.25)
	env.ambient_light_energy = 0.13
	env.ssr_enabled = true
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-12, -55, 0)
	sun.light_energy = 0.025
	sun.light_color = Color(0.35, 0.47, 0.80)
	sun.shadow_enabled = false
	sun.shadow_blur = 2.5
	sun.directional_shadow_max_distance = 55.0
	add_child(sun)
	var sky_shader := Shader.new()
	sky_shader.code = """shader_type sky;
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
void sky() {
    vec3 dir = normalize(EYEDIR);
    float h = smoothstep(-0.15, 0.7, dir.y);
    vec3 col = mix(vec3(0.035, 0.055, 0.11), vec3(0.004, 0.009, 0.032), h);
    col = mix(vec3(0.015, 0.019, 0.036), col, smoothstep(-0.20, 0.02, dir.y));
    vec3 star_grid = floor(dir * 360.0);
    float seed = fract(sin(dot(star_grid, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
    float star = step(0.9988, seed) * smoothstep(0.0, 0.15, dir.y);
    col += vec3(0.62, 0.76, 1.0) * star * 0.7;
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
	mat.albedo_color = Color(0.10, 0.12, 0.16)
	mat.roughness = 0.14
	mat.metallic = 0.62
	visual.material_override = mat
	floor_body.add_child(visual)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(120, 1, 120)
	collision.shape = shape
	floor_body.add_child(collision)
	add_child(floor_body)

func _lamp_box(pos: Vector3, size: Vector3, material: Material) -> void:
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	visual.position = pos
	visual.material_override = material
	add_child(visual)

func _lamp_cylinder(pos: Vector3, height: float, top: float, bottom: float, material: Material) -> void:
	var visual := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	visual.mesh = mesh
	visual.position = pos
	visual.material_override = material
	add_child(visual)

func _build_lamp() -> void:
	# Modern LED streetlight: tapered graphite pole and slim cantilever luminaire.
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.095, 0.115, 0.145)
	metal.metallic = 0.78
	metal.roughness = 0.32
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.20, 0.23, 0.28)
	trim.metallic = 0.7
	trim.roughness = 0.4
	var led := StandardMaterial3D.new()
	led.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	led.albedo_color = Color(0.92, 0.96, 1.0)
	led.emission_enabled = true
	led.emission = Color(0.78, 0.87, 1.0)
	led.emission_energy_multiplier = 3.5
	_lamp_cylinder(Vector3(0, 0.08, 0), 0.16, 0.20, 0.23, metal)
	_lamp_cylinder(Vector3(0, 2.3, 0), 4.5, 0.085, 0.16, metal)
	_lamp_cylinder(Vector3(0, 4.55, 0), 0.12, 0.10, 0.10, trim)
	# Slender angled arm reaching out from the pole.
	var arm := MeshInstance3D.new()
	var arm_mesh := CylinderMesh.new()
	arm_mesh.top_radius = 0.065
	arm_mesh.bottom_radius = 0.085
	arm_mesh.height = 1.8
	arm.mesh = arm_mesh
	arm.position = Vector3(0.78, 4.83, 0)
	arm.rotation.z = -1.27
	arm.material_override = metal
	add_child(arm)
	_lamp_box(Vector3(1.69, 5.08, 0), Vector3(1.12, 0.15, 0.40), metal)
	_lamp_box(Vector3(1.69, 4.995, 0), Vector3(0.94, 0.035, 0.29), led)
	_lamp_box(Vector3(1.69, 5.17, 0), Vector3(0.86, 0.045, 0.28), trim)
	# Light is placed below the fixture to avoid self-shadowing and light the wet ground.
	var light := OmniLight3D.new()
	light.position = Vector3(1.69, 4.84, 0)
	light.light_color = Color(0.80, 0.88, 1.0)
	light.light_energy = 5.0
	light.omni_range = 19.0
	light.shadow_enabled = false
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
	info.text = "WASD move | SPACE jump | ESC cursor | Night | wet reflections | LED streetlight"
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
