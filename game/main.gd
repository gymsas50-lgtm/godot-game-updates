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
	# Forward+ bloom and a restrained moonlit atmospheric haze.
	env.glow_enabled = true
	env.glow_intensity = 0.34
	env.glow_strength = 0.82
	env.glow_bloom = 0.07
	env.fog_enabled = true
	env.fog_light_color = Color(0.055, 0.075, 0.13)
	env.fog_density = 0.0025
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0045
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
	# One continuous shader surface: organic wet patches, soft edges and granular asphalt.
	# No rectangular overlay meshes or artificial blue puddle color.
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_back, depth_draw_opaque;
varying vec3 world_pos;
float hash21(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
               mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
    vec2 p = world_pos.xz;
    float grain = noise2(p * 18.0);
    float coarse = noise2(p * 2.5);
    float fine = noise2(p * 65.0);
    float damp = noise2(p * 0.85 + vec2(14.0, 31.0));
    float pool = noise2(p * 0.34 + vec2(4.0, 9.0));
    float breakup = noise2(p * 1.9 + vec2(41.0, 17.0));
    float wet = smoothstep(0.49, 0.66, pool * 0.72 + breakup * 0.28);
    float near_lamp = 1.0 - smoothstep(4.0, 15.0, length(p - vec2(1.7, 0.0)));
    wet *= near_lamp;
    float stone = 0.13 + (grain - 0.5) * 0.07 + (coarse - 0.5) * 0.05 + (fine - 0.5) * 0.035;
    vec3 dry_color = vec3(stone * 0.89, stone * 0.94, stone);
    vec3 wet_color = vec3(0.055, 0.065, 0.078);
    ALBEDO = mix(dry_color, wet_color, wet * 0.85);
    ROUGHNESS = mix(0.77 - damp * 0.12, 0.095 + grain * 0.10, wet);
    METALLIC = mix(0.0, 0.14, wet);
    SPECULAR = 0.55;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	visual.material_override = material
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
	diffuser.emission_energy_multiplier = 2.7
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
	light.light_energy = 7.3
	light.spot_range = 17.0
	light.spot_angle = 56.0
	light.spot_angle_attenuation = 2.0
	light.light_volumetric_fog_energy = 1.15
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
