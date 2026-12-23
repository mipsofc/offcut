extends Node3D

const TEAL = Color("298694")
const TRIM = Color("185665")
const NAVY = Color("243646")
const RUBBER = Color("18232e")
const GOLD = Color("ffb32d")
const TAPE = Color("ffe5a0")

var hips = Node3D.new()
var torso = Node3D.new()
var arms: Array[Node3D] = []
var elbows: Array[Node3D] = []
var legs: Array[Node3D] = []
var knees: Array[Node3D] = []
var boots: Array[Node3D] = []
var grounded = true
var phase = 0.0
var velocity = Vector3.ZERO
var airborne = 0.0
var materials = {}
var destination = Vector3.ZERO
var travel = Vector3.ZERO
var pose_age = 0.0

func joint(parent,offset):
	var pivot = Node3D.new()
	parent.add_child(pivot)
	pivot.position = offset
	return pivot

func block(parent,size,offset,color):
	var part = MeshInstance3D.new()
	part.mesh = BoxMesh.new()
	part.mesh.size = size
	if not materials.has(color):
		var mat = StandardMaterial3D.new()
		mat.albedo_color = color
		materials[color] = mat
	part.material_override = materials[color]
	parent.add_child(part)
	part.position = offset

func _init():
	hide()
	add_child(hips)
	hips.position.y = .77
	hips.add_child(torso)
	block(torso,Vector3(.44,.52,.29),Vector3(0,.30,0),TEAL)
	block(torso,Vector3(.38,.09,.26),Vector3(0,.565,0),TRIM)
	block(torso,Vector3(.46,.10,.32),Vector3(0,.065,0),RUBBER)
	block(torso,Vector3(.12,.073,.035),Vector3(0,.065,-.17),GOLD)
	block(torso,Vector3(.45,.055,.30),Vector3(0,.21,0),TAPE)
	block(torso,Vector3(.17,.12,.035),Vector3(.086,.36,-.152),TRIM)
	# Visor, hard hat, brim and raised center rib.
	block(torso,Vector3(.39,.31,.37),Vector3(0,.75,0),GOLD)
	block(torso,Vector3(.415,.165,.40),Vector3(0,.745,-.014),RUBBER)
	block(torso,Vector3(.36,.117,.032),Vector3(0,.745,-.221),Color("214562"))
	block(torso,Vector3(.115,.026,.01),Vector3(.085,.78,-.24),Color("83d5d7"))
	block(torso,Vector3(.45,.13,.435),Vector3(0,.927,0),GOLD)
	block(torso,Vector3(.50,.047,.535),Vector3(0,.86,-.035),Color("ffcb45"))
	block(torso,Vector3(.11,.036,.41),Vector3(0,1.003,0),Color("ffcb45"))
	for side in [-1,1]:
		block(torso,Vector3(.05,.345,.298),Vector3(side*.163,.39,0),GOLD)
		block(torso,Vector3(.09,.13,.13),Vector3(side*.218,.09,.04),Color("945433"))
		var arm = joint(torso, Vector3(side*.319,.485,0))
		arms.append(arm)
		block(arm,Vector3(.175,.32,.23),Vector3(0,-.088,0),TEAL)
		block(arm,Vector3(.18,.052,.235),Vector3(0,-.17,0),TAPE)
		var elbow = joint(arm,Vector3(0,-.24,0))
		elbows.append(elbow)
		block(elbow,Vector3(.16,.215,.19),Vector3(0,-.09,0),TRIM)
		block(elbow,Vector3(.18,.17,.205),Vector3(0,-.257,0),NAVY)
		block(elbow,Vector3(.185,.046,.21),Vector3(0,-.185,0),GOLD)
		block(elbow,Vector3(.07,.085,.11),Vector3(-side*.074,-.247,-.066),RUBBER)
		var leg = joint(hips,Vector3(side*.122,0,0))
		legs.append(leg)
		block(leg,Vector3(.209,.365,.245),Vector3(0,-.137,0),NAVY)
		var knee = joint(leg,Vector3(0,-.31,0))
		knees.append(knee)
		block(knee,Vector3(.19,.33,.216),Vector3(0,-.14,0),NAVY)
		block(knee,Vector3(.166,.137,.06),Vector3(0,-.022,-.112),TRIM)
		var boot = joint(knee,Vector3(0,-.31,0))
		boots.append(boot)
		block(boot,Vector3(.216,.145,.32),Vector3(0,-.046,-.044),Color("824728"))
		block(boot,Vector3(.22,.045,.33),Vector3(0,-.1275,-.044),RUBBER)

func receive_pose(pos:Vector3,yaw:float,on_ground:bool):
	var offset = pos-destination
	if not visible or offset.length_squared()>9.0:
		position = pos
		travel = Vector3.ZERO
	elif offset.is_zero_approx() or pose_age>.2:
		travel = Vector3.ZERO
	else:
		# A burst can deliver multiple samples in one frame. Bound the estimate
		# by sprint speed and leave jumps and landings to the sender.
		travel = (Vector3(offset.x,0,offset.z)/maxf(pose_age,1.0/30)).limit_length(9)
	destination = pos
	pose_age = 0.0
	grounded = on_ground
	rotation.y = yaw
	show()

func advance(dt:float):
	if not visible:
		return
	pose_age += dt
	# Lead by one smoothing interval. Fade back to the confirmed pose on loss.
	var lead = minf(pose_age+.025,.075)*(1.0-smoothstep(.075,.16,pose_age))
	var displacement = (destination+travel*lead-position)*(1-exp(-38*dt))
	position += displacement
	animate(displacement,dt)

func animate(displacement:Vector3,dt:float):
	if dt<=0:
		return
	# Filter packet jitter before deriving stride direction in the player's frame.
	displacement.y = 0
	velocity = velocity.lerp((displacement/dt).limit_length(9),1-exp(-12*dt))
	var local = basis.inverse()*velocity
	var speed = local.length()
	airborne = lerpf(airborne,0.0 if grounded else 1.0,1-exp(-14*dt))
	var stride = smoothstep(.08,3.7,speed)*(1-airborne)
	var sprint = smoothstep(4.5,9.0,speed)
	var direction = local.normalized()
	phase = fposmod(phase+minf(speed*2.95,13+5*sprint)*dt*(1-airborne),TAU)
	var swing = sin(phase)*stride
	var reach = 0.0
	torso.rotation = Vector3(-.14*stride-.12*sprint*stride,.14*swing,.035*swing)
	for i in 2:
		var side = i*2-1
		var step = side*swing
		var lift = maxf(0,side*cos(phase))*stride
		var bend = lift*(.68+.32*sprint)+airborne*(.7+side*.24)
		legs[i].rotation.x = -direction.z*step*(.57+.21*sprint)+bend*.55
		legs[i].rotation.z = direction.x*step*.37+side*airborne*.12
		knees[i].rotation.x = -bend
		boots[i].rotation.x = -(legs[i].rotation.x-bend)
		boots[i].rotation.z = -legs[i].rotation.z
		# Keep the lowest sole on the ground through the weight transfer.
		var ankle = legs[i].transform*knees[i].transform*boots[i].position
		reach = maxf(reach,.15-ankle.y)
		arms[i].rotation.x = direction.z*step*.67-.13*stride
		arms[i].rotation.z = side*(.055+.13*stride+.65*airborne)
		elbows[i].rotation.x = .12+.38*stride+.48*sprint*stride+.36*airborne
	hips.position.y = lerpf(reach,.77,airborne)
