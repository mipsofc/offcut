extends Node3D

func _ready():
	var env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky = ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("598bb2")
	sky.sky_horizon_color = Color("e3e5d9")
	sky.ground_horizon_color = sky.sky_horizon_color
	sky.ground_bottom_color = Color("92a29a")
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ccd5df")
	env.ambient_light_energy = .43
	env.fog_sky_affect = 0
	env.fog_enabled = true
	env.fog_density = .005
	env.fog_light_color = sky.sky_horizon_color
	get_world_3d().environment = env
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-32,0)
	sun.light_color = Color("fff1d8")
	sun.light_energy = .84
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 65
	add_child(sun)
	var body = StaticBody3D.new()
	var shape = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(500,1,500)
	var lawn = MeshInstance3D.new()
	lawn.mesh = BoxMesh.new()
	lawn.mesh.size = shape.shape.size
	# A seamless mipmapped noise field keeps distant grass from sparkling.
	var noise = FastNoiseLite.new()
	noise.frequency = .012
	noise.fractal_octaves = 2
	var turf = NoiseTexture2D.new()
	turf.width = 512
	turf.height = 512
	turf.noise = noise
	turf.seamless = true
	var mat = ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
uniform sampler2D turf : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 ground;
void vertex(){ ground = VERTEX.xz; }
void fragment(){
	float patch_value = texture(turf,ground/31.0).r;
	float w = max(fwidth(patch_value),0.012);
	vec3 grass = vec3(0.175,0.32,0.089);
	grass += vec3(0.032,0.036,0.009)*smoothstep(0.39-w,0.39+w,patch_value);
	grass += vec3(0.035,0.031,0.008)*smoothstep(0.64-w,0.64+w,patch_value);
	ALBEDO = grass;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""
	mat.set_shader_parameter("turf",turf)
	lawn.material_override = mat
	body.add_child(lawn)
	body.add_child(shape)
	body.position.y = -.5
	add_child(body)
	if DisplayServer.get_name()!="headless":
		add_grass(turf)

func add_grass(turf):
	var rng = RandomNumberGenerator.new()
	rng.seed = 5834
	var tuft = SurfaceTool.new()
	tuft.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var direction = Vector3.FORWARD.rotated(Vector3.UP,i*2.4)
		var root = direction*rng.randf_range(.003,.034)
		var edge = direction.cross(Vector3.UP)*rng.randf_range(.012,.019)
		var tip = root+direction*rng.randf_range(.025,.055)+Vector3.UP*rng.randf_range(.045,.084)
		tuft.set_normal(Vector3.UP)
		tuft.add_vertex(root-edge)
		tuft.add_vertex(root+edge)
		tuft.add_vertex(tip)
	var grass = MultiMeshInstance3D.new()
	var batch = MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = tuft.commit()
	batch.instance_count = 900
	for i in batch.instance_count:
		var pos = Vector3(rng.randf_range(-8,8),0,rng.randf_range(-8,8))
		var basis = Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3.ONE*rng.randf_range(.55,1.15))
		batch.set_instance_transform(i,Transform3D(basis,pos))
	grass.multimesh = batch
	grass.custom_aabb = AABB(Vector3(-250,-.1,-250),Vector3(500,.3,500))
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var blades = ShaderMaterial.new()
	blades.shader = Shader.new()
	blades.shader.code = """
shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
uniform sampler2D turf : repeat_enable, filter_linear_mipmap;
varying vec3 shade;
void vertex(){
	// Wrap whole tufts beyond the fade radius so they stay rooted as the camera moves.
	vec2 root = MODEL_MATRIX[3].xz;
	vec2 shift = 16.0*round((CAMERA_POSITION_WORLD.xz-root)/16.0);
	root += shift;
	VERTEX.xz += shift;
	float dist = distance(CAMERA_POSITION_WORLD,vec3(root.x,0.0,root.y));
	float height = 1.0-smoothstep(4.0,7.9,dist);
	if(max(abs(root.x),abs(root.y))>249.94){ height = 0.0; }
	float light = step(0.53,textureLod(turf,root/9.0,0.0).r);
	VERTEX.y = VERTEX.y*height-0.002;
	shade = mix(vec3(0.128,0.247,0.06),vec3(0.32,0.45,0.115),light);
}
void fragment(){
	NORMAL = (VIEW_MATRIX * vec4(0.0,1.0,0.0,0.0)).xyz;
	ALBEDO = shade;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""
	blades.set_shader_parameter("turf",turf)
	grass.material_override = blades
	add_child(grass)
