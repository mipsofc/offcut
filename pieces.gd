extends Node3D
const Geo = preload("res://geometry.gd")
var circuit = preload("res://circuit.gd").new()
var data = {}
var links = []
var bodies = {}
var cache = {}
var visuals = {}
var anchors = {}
var local_parts = {}
var poses = {}
var local_links = []
var catalog = {}
var next_id = 1
var past = []
var future = []
var hardware = Node3D.new()
var revision = 0
var edits = 0
var fastener_meshes = {}
var dot_count := 0

func _ready():
	add_child(hardware)
	add_child(circuit.cables)
	for file in ResourceLoader.list_directory("res://items"):
		if file.ends_with(".tres"):
			catalog[file.get_basename()] = load("res://items/"+file)

func state():
	return [data.duplicate(),links.duplicate(),next_id,anchors.duplicate(),circuit.inputs.duplicate(true),circuit.switches.duplicate()]

func checkpoint():
	past.append(state())
	if past.size()>100:
		past.pop_front()
	future.clear()

func restore(s):
	for id in bodies.keys():
		remove_body(id)
	circuit.inputs = s[4].duplicate(true) if s.size()==6 else {}
	circuit.switches = s[5].duplicate() if s.size()==6 else {}
	data = s[0].duplicate()
	links = s[1].duplicate()
	next_id = s[2]
	anchors = s[3].duplicate() if s.size()>3 else {}
	refresh()

func history(back):
	var src = past if back else future
	if src.is_empty():
		return false
	(future if back else past).append(state())
	restore(src.pop_back())
	return true

func save_game(path="user://workshop.save"):
	var temporary = path+".tmp"
	var file = FileAccess.open(temporary,FileAccess.WRITE)
	if not file:
		return false
	if not file.store_var(["OFFCUT1",state()]):
		return false
	file.flush()
	if file.get_error()!=OK:
		return false
	file.close()
	return DirAccess.rename_absolute(temporary,path)==OK

func load_game(path="user://workshop.save"):
	var file = FileAccess.open(path,FileAccess.READ)
	if not file:
		return false
	var s = file.get_var()
	if not s is Array or s.size()!=2 or s[0]!="OFFCUT1":
		return false
	var snapshot = s[1]
	if not snapshot is Array or snapshot.size() not in [3,4,6]:
		return false
	if not snapshot[0] is Dictionary or not snapshot[1] is Array or not snapshot[2] is int:
		return false
	if snapshot.size()>=4 and not snapshot[3] is Dictionary:
		return false
	for item in snapshot[0].values():
		if not item is Array or item.size()<2 or not catalog.has(item[0]) or not item[1] is Array:
			return false
	if snapshot.size()==6:
		if not snapshot[4] is Dictionary or not snapshot[5] is Dictionary:
			return false
		for id in snapshot[4]:
			if not snapshot[0].has(id) or not snapshot[4][id] is Array:
				return false
			for source in snapshot[4][id]:
				if not snapshot[0].has(source) or catalog[snapshot[0][source][0]].family!="device":
					return false
	checkpoint()
	restore(s[1])
	return true

static func surface(parts,kind=""):
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var row = 0
	for shell in parts:
		if kind=="panel":
			st.set_color(Color.WHITE.darkened([.04,.0,.16,.08,.12][row%5]))
		elif kind in ["switch","lamp","and_gate","or_gate","not_gate"]:
			st.set_color(Color("393949") if row==0 or (kind=="switch" and row==1) else Color.WHITE)
		row += 1
		for f in shell:
			var n = Geo.normal(f)
			for i in range(2,f.size()):
				for p in [f[0],f[i],f[i-1]]:
					st.set_normal(n)
					st.add_vertex(p)
	return st.commit()

static func paint(color):
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	return mat

func spawn(id):
	var ids = structure(id)
	var body = RigidBody3D.new()
	body.set_meta("members",ids)
	body.freeze = ids.any(func(k): return anchors.has(k))
	body.continuous_cd = true
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = .65
	var total = 0.0
	var center = Vector3.ZERO
	for k in ids:
		var density = {"wood":500.0,"metal":2700.0,"stone":1800.0}.get(catalog[data[k][0]].family,2200.0)
		for shell in data[k][1]:
			var c = Geo.bounds([shell]).get_center()
			for face in shell:
				for i in range(2,face.size()):
					var mass = abs((face[0]-c).dot((face[i-1]-c).cross(face[i]-c)))*density/6
					center += (c+face[0]+face[i-1]+face[i])*.25*mass
					total += mass
	body.mass = maxf(.1,total)
	body.position = center/maxf(total,.000001)
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3.ZERO
	for k in ids:
		add_piece(body,k)
	add_child(body)

func add_piece(body,id):
	var parts = data[id][1]
	var item = catalog[data[id][0]]
	var visual = MeshInstance3D.new()
	local_parts[id] = Geo.transformed(parts,body.transform.inverse())
	poses[id] = body.transform
	visuals[id] = visual
	visual.mesh = surface(local_parts[id],data[id][0])
	var mat = paint(item.tint)
	mat.metallic = .48 if item.family=="metal" else 0.0
	mat.vertex_color_use_as_albedo = data[id][0]=="panel" or item.family=="device"
	mat.roughness = .64
	visual.material_override = mat
	body.add_child(visual)
	# Keep adjoining boards and freshly cut faces legible without a physical gap.
	var edges = SurfaceTool.new()
	edges.begin(Mesh.PRIMITIVE_LINES)
	for shell in local_parts[id]:
		for face in shell:
			var lift = Geo.normal(face)*.0006
			for i in face.size():
				edges.add_vertex(face[i-1]+lift)
				edges.add_vertex(face[i]+lift)
	var outline = MeshInstance3D.new()
	outline.mesh = edges.commit()
	outline.material_override = paint(item.tint.darkened(.42))
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.add_child(outline)
	var shapes = []
	for shell in parts:
		var prepared = Geo.prepare(shell)
		shapes.append(prepared)
		var node = CollisionShape3D.new()
		var convex = ConvexPolygonShape3D.new()
		
		var c = prepared[3].get_center()
		node.position = c-body.position
		node.set_meta("piece",id)
		convex.margin = .001
		convex.points = PackedVector3Array(prepared[2].map(func(p): return p-c))
		node.shape = convex
		body.add_child(node)
	cache[id] = [Geo.bounds(parts),shapes]
	bodies[id] = body
	if item.family=="device":
		circuit.decorate(self,id)

func hit_id(hit):
	if not hit or not hit.collider is RigidBody3D:
		return 0
	var owner_id = hit.collider.shape_find_owner(hit.shape)
	return hit.collider.shape_owner_get_owner(owner_id).get_meta("piece",0)

func remove_body(id):
	if not bodies.has(id):
		return
	var body = bodies[id]
	for k in body.get_meta("members"):
		for table in [bodies,cache,visuals,poses,local_parts]:
			table.erase(k)
	body.free()

# Project immutable local geometry into the current simulation pose. Replace
# records so undo snapshots never share mutable geometry with the simulation.
func sync_motion():
	var changed = {}
	for id in bodies:
		var pose = bodies[id].transform
		if poses[id]==pose:
			continue
		poses[id] = pose
		var parts = Geo.transformed(local_parts[id],pose)
		data[id] = [data[id][0],parts]
		# Only rebuild separating axes when a nearby placement needs them.
		cache[id] = [Geo.bounds(parts),null]
		changed[id] = true
	if changed.is_empty():
		return
	circuit.update_positions(self)
	revision += 1
	for i in links.size():
		var j = links[i]
		if changed.has(j.a):
			var moved = j.duplicate()
			moved.p = poses[j.a]*local_links[i][0]
			moved.dir = poses[j.a].basis*local_links[i][1]
			links[i] = moved
	for dot in hardware.get_children():
		var id = dot.get_meta("piece")
		if changed.has(id):
			dot.position = poses[id]*dot.get_meta("offset")

func toggle_anchor(id):
	checkpoint()
	var body = bodies[id]
	var fixed = not body.freeze
	for k in structure(id):
		anchors.erase(k)
	if fixed:
		anchors[id] = true
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.freeze = fixed
	body.sleeping = false
	revision += 1
	edits += 1
	return fixed

func insert(kind,parts,support=0,point=Vector3.ZERO):
	var id = next_id
	next_id += 1
	data[id] = [kind,parts]
	if catalog[kind].family=="device":
		if support:
			remove_body(support)
			links.append({"a":id,"b":support,"p":point,"dir":Vector3.ZERO,"tool":"mount","hidden":true})
		refresh()
		return id
	spawn(id)
	revision += 1
	edits += 1
	return id

func shapes_for(id):
	if cache[id][1] == null:
		cache[id][1] = data[id][1].map(Geo.prepare)
	return cache[id][1]

func valid(parts,player_box,ignore=[]):
	var b = Geo.bounds(parts)
	if b.position.y<-.0002 or b.intersects(player_box) or max(abs(b.position.x),abs(b.position.z),abs(b.end.x),abs(b.end.z))>250:
		return false
	var prepared = []
	for id in cache:
		if id in ignore: continue
		var record = cache[id]
		if not b.intersects(record[0]):
			continue
		if prepared.is_empty():
			prepared = parts.map(Geo.prepare)
		for a in prepared:
			for other in shapes_for(id):
				if Geo.overlaps(a,other):
					return false
	return true

func remove(id):
	remove_body(id)
	circuit.remove(id)
	data.erase(id)
	anchors.erase(id)
	links = links.filter(func(j): return id!=j.a and id!=j.b)
	refresh()

func cut(id,halves):
	var kind = data[id][0]
	var ids = [insert(kind,halves[0]),insert(kind,halves[1])]
	if anchors.has(id):
		for half in ids:
			anchors[half] = true
	for i in links.size():
		var j = links[i]
		if id!=j.a and id!=j.b:
			continue
		for k in 2:
			if halves[k].any(func(shell): return Geo.contains(shell,j.p,.0001)):
				var replacement = j.duplicate()
				if j.a==id: replacement.a = ids[k]
				if j.b==id: replacement.b = ids[k]
				links[i] = replacement
				break
	for half in ids:
		remove_body(half)
	remove(id)
	return ids

func structure(id):
	var group = {id:true}
	var stack = [id]
	while stack:
		var current = stack.pop_back()
		for j in links:
			if j.a==current or j.b==current:
				var other = j.b if current==j.a else j.a
				if not group.has(other):
					group[other] = true
					stack.append(other)
	return group.keys()

func accepts(tool,id):
	var family = catalog[data[id][0]].family
	match tool:
		"cement": return family=="stone"
		"welder": return family=="metal"
		"nail": return family=="wood"
		"screw": return family in ["wood","metal"]
	return false

func move_group(ids,t):
	checkpoint()
	for id in ids:
		remove_body(id)
		data[id] = [data[id][0],Geo.transformed(data[id][1],t)]
	for i in links.size():
		if links[i].a in ids:
			var j = links[i].duplicate()
			j.p = t*j.p
			j.dir = t.basis*j.dir
			links[i] = j
	refresh()

func mesh_weld_near_ray(start,end):
	var result = {}
	var best = .06
	for id in data:
		if data[id][0]!="mesh" or cache[id][0].grow(best).intersects_segment(start,end)==null:
			continue
		for wire in shapes_for(id):
			var hit = wire[3].grow(best).intersects_segment(start,end)
			if hit == null:
				continue
			# Follow the ray along the wire even when looking down at a shallow angle.
			var center = wire[3].get_center()
			var axis = Vector3.ZERO
			for direction in wire[1]:
				var span = Geo.interval(wire[2],direction)
				var half = direction*(span.y-span.x)*.5
				if half.length_squared()>axis.length_squared():
					axis = half
			var aim = Geometry3D.get_closest_points_between_segments(start,end,center-axis,center+axis)[0]
			var joint = nearest_weld(id,aim)
			if joint:
				var distance = joint.p.distance_to(Geometry3D.get_closest_point_to_segment(joint.p,start,end))
				if distance<best:
					result = joint
					best = distance
	return result

func nearest_weld(a,aim):
	var result = {}
	var best = .35
	if not accepts("welder",a):
		return result
	for b in data:
		if b==a or not cache[b][0].grow(best).has_point(aim) or not accepts("welder",b):
			continue
		var joint = find_joint("welder",a,b,aim)
		if joint and joint.p.distance_to(aim)<best:
			best = joint.p.distance_to(aim)
			result = joint
	return result

func weld_pass(seam,previous,first):
	# Fill gaps between mouse samples, but never bridge separate contact edges.
	var count = ceili(previous.distance_to(seam.p)/.018)
	var added = []
	for i in range(1,count+1):
		var pos = previous.lerp(seam.p,float(i)/count)
		if i!=count:
			var contact = find_joint("welder",seam.a,seam.b,pos)
			if not contact or contact.p.distance_to(pos)>.001:
				continue
		var covered = false
		for j in links:
			if j.tool=="welder" and j.a in [seam.a,seam.b] and j.b in [seam.a,seam.b] and j.p.distance_to(pos)<.016:
				covered = true
				break
		if covered:
			continue
		if first and added.is_empty():
			checkpoint()
		var bead = seam.duplicate()
		bead.p = pos
		bead.spot = true
		links.append(bead)
		added.append(bead)
	if added.is_empty():
		return false
	if bodies[seam.a]!=bodies[seam.b]:
		remove_body(seam.a)
		remove_body(seam.b)
		refresh()
	else:
		revision += 1
		edits += 1
		for bead in added:
			add_hardware(bead)
	return true

# Clip the drive ray against each outward face of a convex shell.
static func penetration(shell,p,axis):
	var enter = 0.0
	var leave = INF
	for face in shell:
		var n = Geo.normal(face)
		var offset = n.dot(face[0]-p)
		var slope = n.dot(axis)
		if absf(slope)<.00001:
			if offset<-.0001: return null
		elif slope>0:
			leave = minf(leave,offset/slope)
		else:
			enter = maxf(enter,offset/slope)
		if enter>=leave: return null
	return Vector2(enter,leave)

func drive(tool,target,p,normal):
	if not accepts(tool,target):
		return 0
	var axis = -normal.normalized()
	var spans = []
	for id in data:
		if not accepts(tool,id): continue
		for shell in data[id][1]:
			var span = penetration(shell,p,axis)
			if span!=null:
				spans.append([span.x,span.y,id])
	spans.sort_custom(func(a,b): return a[0]<b[0])
	var depth = 0.0
	var previous = target
	var seen = {target:true}
	var joints = []
	for span in spans:
		if span[0]>depth+.004: break
		var id = span[2]
		if not seen.has(id):
			joints.append({"tool":tool,"a":previous,"b":id,"p":p+axis*span[0],"dir":axis,"hidden":true})
			seen[id] = true
		if span[1]>depth:
			depth = span[1]
			previous = id
	checkpoint()
	for id in seen:
		remove_body(id)
	links.append({"tool":tool,"a":target,"b":target,"p":p,"dir":axis})
	links.append_array(joints)
	refresh()
	return seen.size()

func join(tool,a,b,aim):
	var joint = find_joint(tool,a,b,aim)
	if not joint:
		return false
	checkpoint()
	remove_body(a)
	remove_body(b)
	links.append(joint)
	refresh()
	if tool=="welder":
		sparks(joint.p)
	return true

func find_joint(tool,a,b,aim):
	if a==b or not accepts(tool,a) or not accepts(tool,b):
		return {}
	var best = INF
	var anchor
	var tangent
	var mesh_weld = tool=="welder" and (data[a][0]=="mesh" or data[b][0]=="mesh")
	for x in data[a][1]:
		var bounds = Geo.bounds([x]).grow(.012 if mesh_weld else .001)
		for y in data[b][1]:
			if not bounds.intersects(Geo.bounds([y])):
				continue
			if mesh_weld:
				# Thin wire edges can settle a few millimetres apart under physics.
				for pair in [[x,y],[y,x]]:
					for face in pair[0]:
						for i in face.size():
							var pos = Geometry3D.get_closest_point_to_segment(aim,face[i-1],face[i])
							var score = pos.distance_to(aim)
							if score<best and Geo.contains(pair[1],pos,.012):
								best = score
								anchor = pos
								tangent = face[i-1].direction_to(face[i])
				continue
			var hits = Geo.seam(x,y)
			if hits.is_empty():
				continue
			for p in hits:
				for q in hits:
					var dir = q-p
					if dir.length()<.001:
						continue
					# A diagonal through the contact patch would bury the bead.
					var edge = false
					for shell in [x,y]:
						var faces = 0
						for face in shell:
							var n = Geo.normal(face)
							if abs(n.dot(p-face[0]))<.0004 and abs(n.dot(q-face[0]))<.0004:
								faces += 1
						if faces>=2:
							edge = true
							break
					if not edge:
						continue
					var pos = Geometry3D.get_closest_point_to_segment(aim,p,q)
					var score = pos.distance_to(aim)
					if score<best:
						best = score
						anchor = pos
						tangent = dir.normalized()
	if best==INF:
		return {}
	return {"a":a,"b":b,"p":anchor,"dir":tangent,"tool":tool}

func refresh():
	revision += 1
	edits += 1
	for id in data:
		if not bodies.has(id):
			spawn(id)
	circuit.refresh(self)
	local_links.clear()
	dot_count = 0
	for j in links:
		add_hardware(j)
	while hardware.get_child_count() > dot_count:
		hardware.get_child(-1).free()

func add_hardware(j):
	var inv = poses[j.a].inverse()
	local_links.append([inv*j.p,inv.basis*j.dir])
	if j.get("hidden",false):
		return
	var bead = j.tool in ["welder","cement"]
	if not fastener_meshes.has(j.tool):
		var mesh = SphereMesh.new()
		mesh.radial_segments = 8
		mesh.rings = 4
		mesh.radius = .022 if bead else .016
		mesh.height = mesh.radius*2
		mesh.material = paint({"welder":Color("48535c"),"cement":Color("d5cdb7"),"nail":Color("535050"),"screw":Color("ddab58")}[j.tool])
		fastener_meshes[j.tool] = mesh
	for k in range(-5,6) if bead and not j.get("spot",false) else [0]:
		var pos = j.p+j.dir*k*.016
		if k!=0 and (not data[j.a][1].any(func(s): return Geo.contains(s,pos)) or not data[j.b][1].any(func(s): return Geo.contains(s,pos))):
			continue
		var dot
		if dot_count < hardware.get_child_count():
			dot = hardware.get_child(dot_count)
		else:
			dot = MeshInstance3D.new()
			dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hardware.add_child(dot)
		dot_count += 1
		dot.mesh = fastener_meshes[j.tool]
		dot.visible = true
		dot.position = pos
		dot.set_meta("piece",j.a)
		dot.set_meta("offset",inv*pos)

func sparks(pos,continuous=false):
	var fx = CPUParticles3D.new()
	fx.amount = 145 if continuous else 65
	fx.lifetime = .45
	fx.preprocess = .04 if continuous else 0.0
	fx.one_shot = not continuous
	fx.explosiveness = 0 if continuous else 1
	fx.particle_flag_align_y = true
	fx.direction = Vector3.UP
	fx.spread = 110
	fx.initial_velocity_min = 1
	fx.initial_velocity_max = 4.6
	fx.scale_amount_min = .55
	fx.scale_amount_max = 1.35
	fx.mesh = BoxMesh.new()
	fx.mesh.size = Vector3(.012,.055,.012)
	fx.mesh.material = paint(Color.WHITE)
	fx.mesh.material.vertex_color_use_as_albedo = true
	fx.color_ramp = Gradient.new()
	fx.color_ramp.colors = PackedColorArray([Color("fffdda"),Color("ffb12e"),Color("df4515")])
	fx.color_ramp.offsets = PackedFloat32Array([0,.42,1])
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.mesh.material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fx.position = pos
	add_child(fx)
	if not continuous:
		fx.finished.connect(fx.queue_free)
	fx.emitting = true
	return fx
