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
	env.ambient_light_color = Color(0.055, 0.075, 0.14)
	env.ambient_light_energy = 0.08
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	var sky_shader := Shader.new()
	sky_shader.code = """shader_type sky;
void sky() {
    vec3 dir = normalize(EYEDIR);
    float h = smoothstep(-0.15, 0.7, dir.y);
    vec3 col = mix(vec3(0.012, 0.021, 0.047), vec3(0.002, 0.004, 0.015), h);
    col = mix(vec3(0.006, 0.010, 0.022), col, smoothstep(-0.20, 0.02, dir.y));
    vec3 star_grid = floor(dir * 360.0);
    float seed = fract(sin(dot(star_grid, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
    float star = step(0.9988, seed) * smoothstep(0.0, 0.15, dir.y);
    col += vec3(0.62, 0.76, 1.0) * star * 0.7;
    COLOR = col;
}
"""
	var sky_material := ShaderMaterial.new()
	sky_material.shader = sky_shader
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
	mat.albedo_color = Color(0.20, 0.22, 0.25)
	mat.albedo_texture = _make_asphalt_texture()
	mat.uv1_scale = Vector3(32, 32, 1)
	mat.roughness = 0.68
	mat.metallic = 0.02
	visual.material_override = mat
	floor_body.add_child(visual)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(120, 1, 120)
	collision.shape = shape
	floor_body.add_child(collision)
	add_child(floor_body)
	# Thin glossy puddles lie flush with the road; they reflect the LED without turning
	# the entire surface into a mirror. Fixed positions keep the test repeatable.
	var puddle_mat := StandardMaterial3D.new()
	puddle_mat.albedo_color = Color(0.18, 0.23, 0.30)
	puddle_mat.roughness = 0.12
	puddle_mat.metallic = 0.32
	puddle_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var puddles := [
		Vector3(1.7, 0.006, 0.2),
		Vector3(3.1, 0.006, 1.8),
		Vector3(-1.3, 0.006, -0.8),
		Vector3(0.6, 0.006, 3.4),
		Vector3(4.0, 0.006, -2.0),
		Vector3(-2.7, 0.006, 2.4)
	]
	var sizes := [
		Vector2(1.5, 0.85),
		Vector2(1.0, 0.6),
		Vector2(1.2, 0.75),
		Vector2(1.7, 0.9),
		Vector2(1.1, 0.7),
		Vector2(0.9, 0.55)
	]
	for i in range(puddles.size()):
		var patch := MeshInstance3D.new()
		var mesh := PlaneMesh.new()
		mesh.size = sizes[i]
		patch.mesh = mesh
		patch.position = puddles[i]
		patch.rotation.y = float(i) * 0.63
		patch.material_override = puddle_mat
		add_child(patch)

func _make_asphalt_texture() -> ImageTexture:
	var image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 19873
	noise.frequency = 0.19
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	for y in range(128):
		for x in range(128):
			var fine := noise.get_noise_2d(float(x), float(y))
			var coarse := noise.get_noise_2d(float(x) * 0.18 + 40.0, float(y) * 0.18)
			var shade := clampf(0.58 + fine * 0.21 + coarse * 0.16, 0.22, 0.85)
			image.set_pixel(x, y, Color(shade * 0.92, shade * 0.95, shade))
	return ImageTexture.create_from_image(image)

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
	# Clean contemporary streetlight with a continuous upright and a compact LED head.
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.12, 0.14, 0.17)
	metal.metallic = 0.72
	metal.roughness = 0.37
	var diffuser := StandardMaterial3D.new()
	diffuser.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	diffuser.albedo_color = Color(0.83, 0.91, 1.0)
	diffuser.emission_enabled = true
	diffuser.emission = Color(0.73, 0.83, 1.0)
	diffuser.emission_energy_multiplier = 1.3
	# The shaft starts flush with the ground; no oversized foot or floating pieces.
	_lamp_cylinder(Vector3(0, 2.35, 0), 4.7, 0.085, 0.14, metal)
	# A single horizontal arm, physically joined to the pole.
	_lamp_box(Vector3(0.72, 4.60, 0), Vector3(1.48, 0.12, 0.13), metal)
	# Slim flat rectangular luminaire, mounted on the arm's far end.
	_lamp_box(Vector3(1.72, 4.57, 0), Vector3(1.00, 0.15, 0.40), metal)
	_lamp_box(Vector3(1.72, 4.482, 0), Vector3(0.84, 0.025, 0.31), diffuser)
	# Downward-facing cone rather than an omnidirectional light.
	var light := SpotLight3D.new()
	light.position = Vector3(1.72, 4.36, 0)
	light.rotation_degrees = Vector3(-90, 0, 0)
	light.light_color = Color(0.83, 0.90, 1.0)
	light.light_energy = 8.0
	light.spot_range = 14.0
	light.spot_angle = 52.0
	light.spot_angle_attenuation = 0.65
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
