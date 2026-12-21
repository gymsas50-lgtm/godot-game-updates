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
	env.ambient_light_color = Color(0.29, 0.39, 0.58)
	env.ambient_light_energy = 0.31
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	# Forward+ bloom and a restrained moonlit atmospheric haze.
	env.glow_enabled = true
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_intensity = 0.55
	env.glow_strength = 0.82
	env.glow_bloom = 0.07
	env.fog_enabled = true
	env.fog_light_color = Color(0.14, 0.20, 0.33)
	env.fog_density = 0.0025
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.006
	env.volumetric_fog_length = 24.0
	env.volumetric_fog_sky_affect = 0.0
	env.fog_sky_affect = 0.0
	var sky_shader := Shader.new()
	sky_shader.code = """shader_type sky;
render_mode disable_fog;
float rnd(vec2 p) {
    vec3 q = fract(p.xyx * vec3(0.1031,0.1030,0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float mist(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f*f*(3.0-2.0*f);
    return mix(mix(rnd(i),rnd(i+vec2(1,0)),f.x),
               mix(rnd(i+vec2(0,1)),rnd(i+vec2(1)),f.x),f.y);
}
void sky() {
    vec3 d = normalize(EYEDIR);
    float h = max(0.0,d.y);
    vec3 col = mix(vec3(0.002,0.004,0.015), vec3(0.041,0.078,0.153), exp(-5.5*h));
    vec2 uv = d.xz / (1.0+h);
    vec2 grid = uv*195.0;
    float s = rnd(floor(grid));
    float star = smoothstep(0.982,1.0,s)*exp(-65.0*dot(fract(grid)-0.5,fract(grid)-0.5));
    col += vec3(0.59,0.78,1.0)*star*smoothstep(0.09,0.36,h);
    float r = length(d-normalize(vec3(-0.57,0.41,-1.0)));
    float disk = 1.0-smoothstep(0.034,0.037,r);
    vec3 blue = vec3(0.49,0.72,1.0);
    col += blue*(0.16*exp(-7.0*r)+0.48*exp(-36.0*r)+disk*(2.1+mist(uv*115.0)));
    vec2 p = d.xz / (h+0.07)*1.8;
    float cloud = mist(p)*0.54+mist(p*2.15)*0.26+mist(p*4.4)*0.14+mist(p*9.1)*0.06;
    col = mix(col,blue*(0.014+0.09*exp(-5.0*r)),smoothstep(0.39,0.73,cloud)*0.86);
    COLOR = col*smoothstep(-0.08,0.015,d.y);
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
	_build_street()
	_build_lamp()
	_build_skyline()
	_build_rain()

func _build_skyline() -> void:
	# Two rings share one draw call. UVs follow each tower's floor count.
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_back;
varying vec3 tower;
void vertex() {
    tower = INSTANCE_CUSTOM.xyz;
}
void fragment() {
    vec2 p = UV * vec2(tower.x,tower.y);
    vec2 cell = floor(p);
    vec2 f = abs(fract(p)-0.5);
    float n = fract(sin(dot(cell,vec2(31.73,77.13))+tower.z*119.0)*4631.0);
    float lit = step(0.76,n)*(1.0-smoothstep(0.19,0.33,f.x))*(1.0-smoothstep(0.10,0.24,f.y));
    vec3 glow = mix(vec3(0.26,0.57,1.0),vec3(1.0,0.51,0.18),step(0.88,n));
    ALBEDO = vec3(0.002,0.005,0.013)*(0.5+tower.z);
    if (abs(NORMAL.y)<0.99) {
        ALBEDO += glow*lit*(0.22+0.83*tower.z)*smoothstep(0.0,0.5,1.0-UV.y);
    }
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var blocks := MultiMesh.new()
	blocks.transform_format = MultiMesh.TRANSFORM_3D
	blocks.use_custom_data = true
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	blocks.mesh = cube
	blocks.instance_count = 164
	var rng := RandomNumberGenerator.new()
	rng.seed = 246
	for i in blocks.instance_count:
		var outer := i >= 82
		var angle := TAU * (float(i) + (0.5 if outer else 0.0)) / 82.0
		var radius := 164.0 if outer else 132.0
		var width := rng.randf_range(8.5, 13.0)
		var height := rng.randf_range(10.0, 27.0) if outer else rng.randf_range(3.0, 11.0)
		var basis := Basis(Vector3.UP, angle)
		var pos := basis.z * radius + Vector3.UP * (height * 0.5 - 1.0)
		blocks.set_instance_transform(i, Transform3D(basis * Basis.from_scale(Vector3(width, height, 9.0)), pos))
		blocks.set_instance_custom_data(i, Color(round(width), round(height / 1.55), rng.randf(), 1))
	var city := MultiMeshInstance3D.new()
	city.multimesh = blocks
	city.material_override = mat
	city.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(city)

func _build_rain() -> void:
	var rain := GPUParticles3D.new()
	rain.position = Vector3(1, 5.8, 1)
	rain.amount = 1900
	rain.lifetime = 0.85
	rain.preprocess = 0.85
	rain.fixed_fps = 0
	rain.visibility_aabb = AABB(Vector3(-10,-8,-10),Vector3(20,10,20))
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var drops := ParticleProcessMaterial.new()
	drops.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drops.emission_box_extents = Vector3(8,0.05,8)
	drops.direction = Vector3(0.09,-1,0)
	drops.spread = 1.5
	drops.initial_velocity_min = 7.5
	drops.initial_velocity_max = 9.0
	drops.gravity = Vector3(0,-1,0)
	rain.process_material = drops
	var streak := QuadMesh.new()
	streak.size = Vector2(0.009,0.125)
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
varying float strength;
void vertex() {
    vec3 p = MODEL_MATRIX[3].xyz;
    float cone = length(p.xz-vec2(1.72,0.0))/max(0.1,4.42-p.y);
    strength = (1.0-smoothstep(0.28,1.43,cone))*smoothstep(0.0,0.5,p.y);
    strength *= smoothstep(0.7,2.0,distance(p,CAMERA_POSITION_WORLD));
    vec3 offset = INV_VIEW_MATRIX[0].xyz*VERTEX.x+vec3(-0.09,1.0,0.0)*VERTEX.y;
    POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(p+offset,1.0);
}
void fragment() {
    ALBEDO = vec3(1.0,0.76,0.46);
    ALPHA = strength*0.32*sin(UV.y*3.14159);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	streak.material = mat
	rain.draw_pass_1 = streak
	add_child(rain)

func _street_box(pos: Vector3, size: Vector3, mat: Material, solid: bool = false) -> void:
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	visual.material_override = mat
	if solid:
		var body := StaticBody3D.new()
		body.position = pos
		body.add_child(visual)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		body.add_child(collision)
		add_child(body)
	else:
		visual.position = pos
		add_child(visual)

func _build_street() -> void:
	# A wide road crosses the view behind the original foreground streetlight.
	var road_mat := StandardMaterial3D.new()
	road_mat.albedo_color = Color(0.055, 0.065, 0.078)
	road_mat.roughness = 0.23
	road_mat.metallic = 0.10
	_street_box(Vector3(0, 0.018, -19), Vector3(150, 0.035, 13.5), road_mat)
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.17, 0.19, 0.22)
	concrete.roughness = 0.83
	var curb := StandardMaterial3D.new()
	curb.albedo_color = Color(0.30, 0.32, 0.34)
	curb.roughness = 0.75
	for z in [-9.9, -28.1]:
		_street_box(Vector3(0, 0.085, z), Vector3(150, 0.17, 4.1), concrete, true)
	var road_edges := [-12.12, -25.88]
	for z in road_edges:
		_street_box(Vector3(0, 0.09, z), Vector3(150, 0.18, 0.18), curb, true)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.75, 0.68, 0.49)
	paint.roughness = 0.64
	for i in range(-14, 15):
		_street_box(Vector3(i * 5.0, 0.047, -19), Vector3(2.4, 0.012, 0.12), paint)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.64, 0.69, 0.72)
	white.roughness = 0.7
	for z in [-12.9, -25.1]:
		_street_box(Vector3(0, 0.046, z), Vector3(145, 0.012, 0.10), white)
	# Repeated compact streetlights, each casting warm light onto the road.
	var dark_metal := StandardMaterial3D.new()
	dark_metal.albedo_color = Color(0.09, 0.12, 0.15)
	dark_metal.metallic = 0.68
	var led := StandardMaterial3D.new()
	led.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	led.albedo_color = Color(1.0, 0.84, 0.60)
	led.emission_enabled = true
	led.emission = Color(1.0, 0.77, 0.49)
	led.emission_energy_multiplier = 3.5
	for x in [-48.0, -24.0, 24.0, 48.0]:
		for z in [-10.8, -27.2]:
			_street_box(Vector3(x, 2.45, z), Vector3(0.14, 4.9, 0.14), dark_metal)
			var toward := 1.0 if z < -19.0 else -1.0
			_street_box(Vector3(x, 4.78, z + toward * 0.7), Vector3(0.12, 0.12, 1.5), dark_metal)
			_street_box(Vector3(x, 4.69, z + toward * 1.28), Vector3(0.44, 0.05, 0.66), led)
			var light := SpotLight3D.new()
			light.position = Vector3(x, 4.61, z + toward * 1.28)
			light.rotation_degrees.x = -90
			light.light_color = Color(1.0, 0.83, 0.65)
			light.light_energy = 8.0
			light.spot_range = 15.0
			light.spot_angle = 72.0
			light.spot_angle_attenuation = 1.7
			light.shadow_enabled = false
			light.light_volumetric_fog_energy = 0.55
			add_child(light)
	# Street furniture: small bollards, tree silhouettes and reflective road signs.
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.07, 0.095, 0.10)
	bark.roughness = 0.95
	var foliage := StandardMaterial3D.new()
	foliage.albedo_color = Color(0.018, 0.045, 0.044)
	foliage.roughness = 0.93
	var reflective := StandardMaterial3D.new()
	reflective.albedo_color = Color(0.16, 0.33, 0.58)
	reflective.metallic = 0.35
	reflective.roughness = 0.24
	reflective.emission_enabled = true
	reflective.emission = Color(0.035, 0.09, 0.17)
	reflective.emission_energy_multiplier = 0.4
	for i in range(-10, 11):
		var x := i * 7.0
		for z in [-9.0, -29.0]:
			if i % 3 == 0:
				_street_box(Vector3(x, 1.15, z), Vector3(0.20, 2.3, 0.20), bark)
				var crown := MeshInstance3D.new()
				var sphere := SphereMesh.new()
				sphere.radius = 1.25
				sphere.height = 2.5
				crown.mesh = sphere
				crown.position = Vector3(x, 3.2, z)
				crown.material_override = foliage
				add_child(crown)
			else:
				_street_box(Vector3(x, 0.35, z), Vector3(0.13, 0.7, 0.13), bark)
				_street_box(Vector3(x, 0.56, z), Vector3(0.15, 0.09, 0.15), reflective)
	for x in [-34.0, 34.0]:
		_street_box(Vector3(x, 1.25, -11.1), Vector3(0.07, 2.5, 0.07), bark)
		_street_box(Vector3(x, 2.5, -11.1), Vector3(0.7, 0.7, 0.055), reflective)
	# Crosswalk stripes, slightly raised from the road to avoid z-fighting.
	for x in [-38.0, 38.0]:
		for j in range(8):
			_street_box(Vector3(x, 0.048, -25.0 + j * 1.65), Vector3(0.65, 0.012, 0.82), white)
	# Varied nearby buildings: mixed heights, widths, rooflines and window patterns.
	var facades := Shader.new()
	facades.code = """shader_type spatial;
render_mode unshaded;
uniform vec3 wall_color : source_color = vec3(0.018,0.027,0.046);
uniform float floors = 8.0;
uniform float columns = 5.0;
uniform float seed = 1.0;
void fragment() {
    vec2 grid = UV * vec2(columns, floors);
    vec2 cell = floor(grid);
    vec2 f = abs(fract(grid)-0.5);
    float rnd = fract(sin(dot(cell+seed,vec2(12.9898,78.233)))*43758.5453);
    float lit = step(0.68,rnd)*(1.0-smoothstep(0.11,0.18,f.x))*(1.0-smoothstep(0.10,0.17,f.y));
    vec3 warm = mix(vec3(0.30,0.60,1.0),vec3(1.0,0.58,0.27),step(0.45,rnd));
    float mortar = step(0.475, f.x)*0.07 + step(0.475, f.y)*0.07;
    float facade = 0.85 + 0.12*sin(UV.y*80.0) + 0.07*sin(UV.x*41.0);
    ALBEDO = wall_color*facade + vec3(mortar*0.08) + warm*lit*0.62;
}
"""
	var rng := RandomNumberGenerator.new()
	rng.seed = 19027
	for i in range(24):
		var x := -69.0 + i * 6.0
		var width := rng.randf_range(4.5, 6.5)
		var height := rng.randf_range(9.0, 26.0)
		var depth := rng.randf_range(6.0, 11.0)
		var building_mat := ShaderMaterial.new()
		building_mat.shader = facades
		building_mat.set_shader_parameter("wall_color", Color(0.008 + rng.randf()*0.02, 0.014 + rng.randf()*0.018, 0.024 + rng.randf()*0.025))
		building_mat.set_shader_parameter("floors", round(height/1.6))
		building_mat.set_shader_parameter("columns", round(width/0.85))
		building_mat.set_shader_parameter("seed", float(i)*5.3)
		_street_box(Vector3(x, height/2.0, -37.5-rng.randf_range(0.0,4.0)), Vector3(width, height, depth), building_mat, true)
		if i % 4 == 0:
			_street_box(Vector3(x, height+0.25, -37.5), Vector3(width+0.2,0.5,depth+0.5), dark_metal)

func _build_evening_ground() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.position = Vector3(0, -0.5, 0)
	var visual := MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(176, 1, 176)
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
    wet *= mix(0.52,1.0,near_lamp);
    vec2 tile = p*1.65;
    vec2 cell = floor(tile);
    float seed = hash21(cell);
    vec2 v = fract(tile)-0.35-0.3*vec2(seed,hash21(cell+13.2));
    float age = fract(TIME*1.25+seed*19.0);
    float radius = length(v);
    float wave = radius-age*0.32;
    float ring = sin(wave*134.0)*exp(-wave*wave*700.0)*(1.0-age);
    vec2 slope = v/max(radius,0.001)*ring*wet*0.055;
    slope += (vec2(fine,grain)-0.5)*mix(0.14,0.012,wet);
    NORMAL = normalize(mat3(VIEW_MATRIX)*vec3(slope.x,1.0,slope.y));
    float stone = 0.095 + (grain - 0.5) * 0.07 + (coarse - 0.5) * 0.05 + (fine - 0.5) * 0.035;
    vec3 dry_color = vec3(stone * 0.89, stone * 0.94, stone);
    vec3 wet_color = vec3(0.055, 0.065, 0.078);
    ALBEDO = mix(dry_color, wet_color, wet * 0.85);
    ROUGHNESS = mix(0.77 - damp * 0.12, 0.13 + grain * 0.075, wet);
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
	shape.size = Vector3(176, 1, 176)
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

func _lamp_cylinder(pos: Vector3, height: float, top: float, bottom: float, material: Material) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	visual.mesh = mesh
	visual.position = pos
	visual.material_override = material
	add_child(visual)
	return visual

func _build_lamp() -> void:
	# Clean contemporary streetlight with a continuous upright and a compact LED head.
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.12, 0.14, 0.17)
	metal.metallic = 0.72
	metal.roughness = 0.37
	metal.emission_enabled = true
	metal.emission = Color(0.09,0.13,0.20)
	metal.emission_energy_multiplier = 0.34
	var diffuser := StandardMaterial3D.new()
	diffuser.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	diffuser.albedo_color = Color(1.0, 0.92, 0.77)
	diffuser.emission_enabled = true
	diffuser.emission = Color(1.0, 0.78, 0.51)
	diffuser.emission_energy_multiplier = 5.5
	# The shaft starts flush with the ground; no oversized foot or floating pieces.
	_lamp_cylinder(Vector3(0, 2.05, 0), 4.10, 0.085, 0.14, metal)
	# Sweep a circular elbow into the straight arm.
	var curve := TorusMesh.new()
	curve.inner_radius = 0.415
	curve.outer_radius = 0.585
	curve.rings = 64
	var arrays := curve.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var quarter := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var mid := points[indices[i]] + points[indices[i+1]] + points[indices[i+2]]
		if mid.x < 0 and mid.z > 0:
			quarter.append_array(indices.slice(i, i+3))
	arrays[Mesh.ARRAY_INDEX] = quarter
	var elbow := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	elbow.mesh = mesh
	elbow.material_override = metal
	elbow.rotation.x = -PI/2
	elbow.position = Vector3(0.5,4.1,0)
	add_child(elbow)
	var arm := _lamp_cylinder(Vector3(0.90,4.6,0),0.8,0.068,0.085,metal)
	arm.rotation.z = -PI/2
	# Slim flat rectangular luminaire, mounted on the arm's far end.
	_lamp_box(Vector3(1.72, 4.57, 0), Vector3(1.00, 0.15, 0.40), metal)
	_lamp_box(Vector3(1.72, 4.482, 0), Vector3(0.84, 0.025, 0.31), diffuser)
	# Downward-facing cone rather than an omnidirectional light.
	var light := SpotLight3D.new()
	light.position = Vector3(1.72, 4.36, 0)
	light.rotation_degrees = Vector3(-90, 0, 0)
	light.light_color = Color(1.0, 0.81, 0.59)
	light.light_energy = 9.0
	light.spot_range = 17.0
	light.spot_angle = 56.0
	light.spot_angle_attenuation = 2.0
	light.light_volumetric_fog_energy = 1.85
	light.shadow_enabled = true
	light.light_size = 0.12
	light.shadow_blur = 1.5
	add_child(light)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.rotation.y = 0.12
	player.position = Vector3(3.2, 0.92, 8)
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
	info.text = "2.6.0   /   ПОЛНОЧЬ     •     F1 скрыть интерфейс"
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
	fps_label.text = "%d FPS" % Engine.get_frames_per_second()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		var ui := info.get_parent() as CanvasLayer
		ui.visible = not ui.visible
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		head.rotate_x(-event.relative.y * MOUSE_SENSITIVITY)
		head.rotation.x = clamp(head.rotation.x, -1.5, 1.5)

func _physics_process(delta: float) -> void:
	if player.position.y < -8.0:
		player.position = Vector3(3.2,0.92,8)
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

