extends Node3D

const SPEED := 6.0
const JUMP_VELOCITY := 5.2
const MOUSE_SENSITIVITY := 0.0025

var player: CharacterBody3D
var head: Node3D
var fps_label: Label
var version_label: Label

func _ready() -> void:
	Engine.max_fps = 0
	Engine.physics_ticks_per_second = 120
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_build_world()
	_build_player()
	_build_ui()

func _build_world() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky_shader := Shader.new()
	sky_shader.code = """shader_type sky;
void sky() {
    vec3 d = normalize(EYEDIR);
    float h = clamp(d.y * 0.5 + 0.5, 0.0, 1.0);
    vec3 horizon = vec3(0.69, 0.79, 0.92);
    vec3 zenith = vec3(0.15, 0.35, 0.68);
    vec3 below = vec3(0.79, 0.83, 0.89);
    float gradient = pow(smoothstep(0.0, 1.0, max(d.y, 0.0)), 0.75);
    vec3 col = mix(horizon, zenith, gradient);
    col = mix(below, col, smoothstep(-0.15, 0.03, d.y));
    vec3 sun_dir = normalize(vec3(0.42, 0.35, -0.75));
    float glow = pow(max(dot(d, sun_dir), 0.0), 28.0);
    col += vec3(1.0, 0.69, 0.39) * glow * 0.20;
    COLOR = col;
}
"""
	var sky_material := ShaderMaterial.new()
	sky_material.shader = sky_shader
	var sky := Sky.new()
	sky.sky_material = sky_material
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.8
	world.environment = env
	add_child(world)

	var floor_body := StaticBody3D.new()
	floor_body.position = Vector3(0, -0.5, 0)
	var floor_visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(120, 1, 120)
	floor_visual.mesh = mesh
	var floor_shader := Shader.new()
	floor_shader.code = """shader_type spatial;
render_mode cull_back;
varying vec3 world_pos;
void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
    vec2 grid = floor(world_pos.xz);
    float parity = mod(grid.x + grid.y, 2.0);
    float shade = mix(0.62, 0.79, parity);
    ALBEDO = vec3(shade);
    ROUGHNESS = 0.92;
    METALLIC = 0.0;
}
"""
	var material := ShaderMaterial.new()
	material.shader = floor_shader
	floor_visual.material_override = material
	floor_body.add_child(floor_visual)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(120, 1, 120)
	collision.shape = shape
	floor_body.add_child(collision)
	add_child(floor_body)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.position = Vector3(0, 0.92, 6)
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	collider.shape = capsule
	player.add_child(collider)
	head = Node3D.new()
	head.position.y = 0.65
	player.add_child(head)
	var camera := Camera3D.new()
	camera.current = true
	head.add_child(camera)
	add_child(player)

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	fps_label = Label.new()
	fps_label.position = Vector2(16, 16)
	ui.add_child(fps_label)
	version_label = Label.new()
	version_label.position = Vector2(16, 40)
	version_label.text = "Версия 2.8.1"
	ui.add_child(version_label)
	var crosshair := ColorRect.new()
	crosshair.color = Color.WHITE
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -2
	crosshair.offset_top = -2
	crosshair.offset_right = 2
	crosshair.offset_bottom = 2
	ui.add_child(crosshair)

func _process(_delta: float) -> void:
	fps_label.text = "%d FPS" % Engine.get_frames_per_second()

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
	if player.position.y < -8:
		player.position = Vector3(0, 0.92, 6)
		player.velocity = Vector3.ZERO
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
