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
    float warm_haze = exp(-angle * 4.0) * 0.32;
    float broad_glow = exp(-angle * 15.0) * 0.72;
    float inner_glow = exp(-angle * 60.0) * 0.85;
    float sun_disc = 1.0 - smoothstep(0.008, 0.012, angle);
    color += vec3(1.0, 0.62, 0.27) * warm_haze;
    color += vec3(1.0, 0.83, 0.52) * broad_glow;
    color += vec3(1.0, 0.95, 0.79) * inner_glow;
    float corona = pow(max(sin(angle * 180.0 + sin(angle * 390.0) * 0.6), 0.0), 4.0) * exp(-angle * 80.0) * 0.13;
    color += vec3(1.0, 0.84, 0.52) * corona;
    color = mix(color, vec3(1.0, 0.98, 0.87), sun_disc);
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
	_generate_stone_layer()

func _generate_stone_layer() -> void:
	# One voxel layer, 32 x 32 blocks, with a single efficient collision floor.
	var stone_mesh := BoxMesh.new()
	stone_mesh.size = Vector3(0.995, 1.0, 0.995)
	var stone_material := StandardMaterial3D.new()
	stone_material.albedo_texture = _make_stone_texture()
	stone_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	stone_material.roughness = 0.95
	stone_mesh.material = stone_material
	var blocks := MultiMesh.new()
	blocks.transform_format = MultiMesh.TRANSFORM_3D
	blocks.mesh = stone_mesh
	blocks.instance_count = 32 * 32
	var index := 0
	for x in range(-16, 16):
		for z in range(-16, 16):
			blocks.set_instance_transform(index, Transform3D(Basis.IDENTITY, Vector3(float(x) + 0.5, -0.5, float(z) + 0.5)))
			index += 1
	var surface := MultiMeshInstance3D.new()
	surface.multimesh = blocks
	add_child(surface)
	var floor_body := StaticBody3D.new()
	floor_body.position = Vector3(0, -0.5, 0)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(32, 1, 32)
	collision.shape = shape
	floor_body.add_child(collision)
	add_child(floor_body)

func _make_stone_texture() -> ImageTexture:
	# Hand-tuned pixel-stone: layered rock plates, fine chips and thin seams.
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var plates := FastNoiseLite.new()
	plates.seed = 4721
	plates.noise_type = FastNoiseLite.TYPE_CELLULAR
	plates.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	plates.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	plates.frequency = 0.105
	var rough := FastNoiseLite.new()
	rough.seed = 8391
	rough.frequency = 0.19
	rough.fractal_type = FastNoiseLite.FRACTAL_FBM
	rough.fractal_octaves = 3
	var chips := FastNoiseLite.new()
	chips.seed = 2218
	chips.frequency = 0.42
	var palette := PackedFloat32Array([0.27, 0.33, 0.39, 0.45, 0.51, 0.57, 0.63, 0.70])
	for y in range(32):
		for x in range(32):
			var px := float(x)
			var py := float(y)
			var plate := plates.get_noise_2d(px, py)
			var detail := rough.get_noise_2d(px, py)
			var fleck := chips.get_noise_2d(px, py)
			var shade := 0.46 + plate * 0.16 + detail * 0.14 + fleck * 0.065
			# Dark irregular hairline cracks between mineral plates.
			var edge_x := abs(plates.get_noise_2d(px + 1.0, py) - plates.get_noise_2d(px - 1.0, py))
			var edge_y := abs(plates.get_noise_2d(px, py + 1.0) - plates.get_noise_2d(px, py - 1.0))
			if maxf(edge_x, edge_y) > 0.24:
				shade -= 0.13
			# Small sharp highlights on individual stone chips.
			if fleck > 0.48:
				shade += 0.085
			elif fleck < -0.52:
				shade -= 0.075
			var idx := clampi(int(round((shade - 0.27) / 0.43 * 7.0)), 0, 7)
			var v := palette[idx]
			image.set_pixel(x, y, Color(v * 0.95, v * 0.975, v * 1.025))
	return ImageTexture.create_from_image(image)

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
	info.text = "WASD move | SPACE jump | ESC cursor | Stone layer: 32 x 32"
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
