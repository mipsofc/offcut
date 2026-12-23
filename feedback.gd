extends Node3D

const Store = preload("res://pieces.gd")
const CLIPS = {
	"wood": preload("res://audio/wood.wav"),
	"wood2": preload("res://audio/wood2.wav"),
	"wood3": preload("res://audio/wood3.wav"),
	"stone": preload("res://audio/stone.wav"),
	"metal": preload("res://audio/metal.wav"),
	"knock": preload("res://audio/knock.wav"),
	"drill": preload("res://audio/drill.ogg"),
	"saw": preload("res://audio/saw.ogg"),
	"weld": preload("res://audio/weld.ogg"),
}
var torch := AudioStreamPlayer3D.new()
var fade: Tween
var swing: Node3D
var stride := 0.0
var foot := 0
var wood_take := 0
const WOOD_HITS = ["wood","wood2","wood3"]
const STEPS = [
	preload("res://audio/grass0.wav"), preload("res://audio/grass1.wav"),
	preload("res://audio/grass2.wav"), preload("res://audio/grass3.wav"),
	preload("res://audio/grass4.wav"), preload("res://audio/grass5.wav")
]

func _ready():
	add_child(torch)
	torch.stream = CLIPS.weld.duplicate()
	torch.stream.loop = true
	torch.unit_size = 4
	torch.volume_db = -7
	torch.max_db = -5

func sound(key, pos, level = -5.0, pitch = 1.0):
	var voice := AudioStreamPlayer3D.new()
	voice.stream = STEPS[foot] if key=="step" else CLIPS[key]
	voice.unit_size = 4
	voice.volume_db = level
	voice.max_db = level
	voice.pitch_scale = pitch * randf_range(.91,1.09)
	voice.position = pos
	add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()

func weld(pos):
	torch.position = pos
	if fade:
		fade.kill()
		fade = null
		torch.volume_db = -7
	if not torch.playing:
		torch.play()

func silence():
	if torch.playing and not fade:
		fade = create_tween()
		fade.tween_property(torch,"volume_db",-45.0,.075)
		fade.tween_callback(torch.stop)

func walk(player,dt):
	if player.flying or not player.is_on_floor():
		stride = 0
		return
	var v = player.get_real_velocity()
	var speed = Vector2(v.x,v.z).length()
	if speed < .45:
		stride = 0
		return
	var running = speed > 6
	stride += speed*dt
	var spacing = 2.65 if running else 1.95
	if stride >= spacing:
		stride -= spacing
		# Alternate left and right boots, varying the take on each side.
		foot = (foot + [1,3,5].pick_random()) % STEPS.size()
		sound("step",player.position,-17 if running else -21,1.05 if running else .96)

func place(family,pos):
	match family:
		"metal": sound("metal",pos,-12,.7)
		"wood": sound("knock",pos,-9,.81)
		_: sound("stone",pos,-16,1.55)

func smash(item,pos,normal,cam):
	var family = "stone" if item.family in ["pour","device"] else item.family
	if family=="wood":
		wood_take = (wood_take + randi_range(1,2)) % WOOD_HITS.size()
		sound(WOOD_HITS[wood_take],pos,-11)
	elif family=="stone":
		sound("stone",pos,-12,1.16 if item.family=="stone" else 1.0)
	else:
		sound("knock",pos,-10,.91)
		sound(family,pos,-7)
	if family=="metal":
		get_parent().world.sparks(pos)
	follow_through(cam)
	fragments(family,item.tint,pos,normal)
	if family!="metal":
		dust(pos,item.tint)

# Render the same geometry and particle materials behind the loading overlay.
# The compatibility renderer compiles these variants on their first draw.
func warm_up(world,cam):
	var pos = cam.global_position - cam.global_basis.z*1.5
	var samples = [fragments("stone",Color.WHITE,pos,Vector3.UP),dust(pos,Color.WHITE),world.sparks(pos)]
	follow_through(cam)
	samples.append(swing)
	for sample in samples:
		sample.process_mode = Node.PROCESS_MODE_ALWAYS
		if sample is CPUParticles3D:
			sample.preprocess = .08
	for i in 3:
		await RenderingServer.frame_post_draw
	for sample in samples:
		if is_instance_valid(sample):
			sample.free()

func fragments(family,tint,pos,normal):
	var size = {"metal":Vector3(.023,.012,.12),"wood":Vector3(.026,.035,.21),"stone":Vector3(.09,.07,.08)}[family]
	# One draw call for all fragments, including their individual tints.
	var burst := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.instance_count = 22
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = Store.paint(Color.WHITE)
	mesh.material.vertex_color_use_as_albedo = true
	batch.mesh = mesh
	burst.multimesh = batch
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(burst)
	burst.position = pos
	var chips = []
	for i in batch.instance_count:
		var scatter = Vector3(randf_range(-1,1),randf_range(.1,1.3),randf_range(-1,1))
		var spin = Basis.from_euler(Vector3(randf(),randf(),randf())*TAU)
		batch.set_instance_color(i,tint.darkened(randf_range(-.18,.28)))
		batch.set_instance_transform(i,Transform3D(spin,Vector3.ZERO))
		chips.append([Vector3.ZERO,(scatter+normal*.52)*randf_range(1.2,3.6),spin*randf_range(.35,1.25),randf_range(-16,16)])
	var animation = burst.create_tween()
	animation.tween_method(animate_chips.bind(batch,chips,{"elapsed":0.0},.035-pos.y),0.0,1.0,1.0)
	animation.tween_callback(burst.queue_free)
	return burst

func animate_chips(t,batch,chips,clock,ground):
	var dt = t - clock.elapsed
	clock.elapsed = t
	var scale_factor = 1.0-.999*smoothstep(.45,1.0,t)
	for i in chips.size():
		var chip = chips[i]
		chip[1].y -= 12*dt
		chip[0] += chip[1]*dt
		if chip[0].y < ground:
			chip[0].y = ground
			chip[1] = chip[1].bounce(Vector3.UP)*.42
			chip[3] *= .52
		chip[2] = chip[2].rotated(Vector3.UP,chip[3]*dt)
		batch.set_instance_transform(i,Transform3D(chip[2]*scale_factor,chip[0]))

func dust(pos,tint):
	var puff := CPUParticles3D.new()
	puff.one_shot = true
	puff.explosiveness = .98
	puff.amount = 26
	puff.lifetime = .52
	puff.position = pos
	puff.spread = 105
	puff.direction = Vector3.UP
	puff.gravity = Vector3.UP*.6
	puff.initial_velocity_min = .35
	puff.initial_velocity_max = 1.6
	puff.mesh = SphereMesh.new()
	puff.mesh.radial_segments = 6
	puff.mesh.rings = 3
	puff.mesh.radius = .12
	puff.mesh.height = .24
	var mat = Store.paint(tint.lightened(.32))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	puff.mesh.material = mat
	puff.color_ramp = Gradient.new()
	puff.color_ramp.colors = PackedColorArray([Color(1,1,1,.31),Color(1,1,1,0)])
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(puff)
	puff.finished.connect(puff.queue_free)
	puff.emitting = true
	return puff

func follow_through(cam):
	if is_instance_valid(swing):
		swing.queue_free()
	swing = Node3D.new()
	cam.add_child(swing)
	swing.position = Vector3(.22,-.29,-.32)
	for part in [[Vector3(.032,.38,.032),.16,"9f5932"],[Vector3(.085,.085,.19),.35,"434950"],[Vector3(.09,.09,.035),.35,"afbac3"]]:
		var piece := MeshInstance3D.new()
		piece.mesh = BoxMesh.new()
		piece.mesh.size = part[0]
		piece.position.y = part[1]
		if part[2]=="afbac3":
			piece.position.z = -.1
		piece.material_override = Store.paint(Color(part[2]))
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		swing.add_child(piece)
	swing.rotation_degrees = Vector3(-24,0,28)
	var tween = swing.create_tween().set_trans(Tween.TRANS_QUAD)
	tween.tween_property(swing,"rotation_degrees",Vector3(-61,0,32),.065)
	tween.tween_property(swing,"rotation_degrees",Vector3(-13,0,-12),.14)
	tween.parallel().tween_property(swing,"position",Vector3(.32,-.43,-.26),.14)
	tween.tween_property(swing,"position:y",-.85,.12)
	tween.tween_callback(swing.queue_free)
