extends Node3D
const Geo = preload("res://geometry.gd")
const Store = preload("res://pieces.gd")
const GRIDS = [1.0,.5,.25,.1,0.0]
var grid = 1
var angles = Vector3.ZERO
var snapping = true
var ghost = MeshInstance3D.new()
var line = MeshInstance3D.new()
var start = null
var height = .25
var blade = 0.0
var parts = []
var halves = []
var allowed = false
var mark = 0
var method = ""
var target = 0
var point = Vector3.ZERO
var world
var player
var note = ""
var expires = 0
var measure = ""
var tape_from = null
var tape_to = null
var last_preview = []
var highlighted = 0
var held = []
var grab = Vector3.ZERO
var distance = 0.0
var motion = Transform3D.IDENTITY
var welding = false
var seam = {}
var stroke_started := false
var last_weld_point := Vector3.ZERO
var torch_moved := false
var arc = OmniLight3D.new()
var spray
var active_joint = []
var feedback = preload("res://feedback.gd").new()
var model_key = []
var rotated_model = []
var hit_normal = Vector3.UP

func _ready():
	add_child(arc)
	add_child(feedback)
	arc.light_color = Color("90dfff")
	arc.omni_range = 1.4
	arc.hide()
	for mesh in [ghost,line]:
		add_child(mesh)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat = Store.paint(Color.WHITE)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh.material_override = mat
	line.material_override.no_depth_test = true

func say(s):
	note = s
	expires = Time.get_ticks_msec()+1800

func highlight(id):
	if highlighted==id:
		return
	if world.bodies.has(highlighted):
		var tint = world.catalog[world.data[highlighted][0]].tint
		world.visuals[highlighted].material_override.albedo_color = tint
	highlighted = id
	if id:
		world.visuals[id].material_override.albedo_color = Color("ff2222")

func cool_down():
	torch_moved = false
	active_joint = []
	stop_arc()

func stop_arc():
	feedback.silence()
	arc.hide()
	if spray:
		spray.emitting = false
		get_tree().create_timer(spray.lifetime).timeout.connect(spray.queue_free)
		spray = null

func show_source(visible):
	var body = world.bodies[held[0]]
	body.freeze = not visible or held.any(func(id): return world.anchors.has(id))
	if not body.freeze:
		body.sleeping = false
	# Leave a faint outline where the original collision remains until placement.
	for id in held:
		var visual = world.visuals[id]
		visual.material_override.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if visible else BaseMaterial3D.TRANSPARENCY_ALPHA
		var tint = world.catalog[world.data[id][0]].tint
		visual.material_override.albedo_color = tint if visible else Color(tint,.12)
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if visible else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for dot in world.hardware.get_children():
		if dot.get_meta("piece") in held:
			dot.visible = visible

func clear_tape():
	tape_from = null
	tape_to = null
	last_preview = []

func stop_action():
	if tape_to==null:
		clear_tape()
	line.hide()
	highlight(0)
	welding = false
	stroke_started = false
	cool_down()
	if held:
		show_source(true)
	held = []
	ghost.hide()
	last_preview = []

func update_weld():
	if not welding:
		return
	if not seam:
		cool_down()
		return
	var pair = [min(seam.a,seam.b),max(seam.a,seam.b)]
	if pair!=active_joint:
		cool_down()
		active_joint = pair
		last_weld_point = seam.p
	var previous = last_weld_point
	var travel = absf((seam.p - previous).dot(seam.dir)) if torch_moved else 0.0
	last_weld_point = seam.p
	torch_moved = false
	if travel < .0001:
		stop_arc()
		return
	if world.weld_pass(seam,previous,not stroke_started):
		stroke_started = true
	if not spray:
		spray = world.sparks(seam.p,true)
		arc.show()
	spray.position = seam.p
	feedback.weld(seam.p)
	arc.position = seam.p + seam.p.direction_to(player.cam.global_position)*.09
	arc.light_energy = randf_range(2.0,4.0)

func carry():
	var rotation_basis = Basis.from_euler(degrees()*PI/180)
	var dest = player.cam.global_position-player.cam.global_basis.z*distance
	motion = Transform3D(rotation_basis,grab+snap(dest-grab)-rotation_basis*grab)
	for id in held:
		parts.append_array(Geo.transformed(world.data[id][1],motion))
	var bottom = Geo.bounds(parts).position.y
	if bottom<0:
		motion.origin.y -= bottom
		parts = Geo.transformed(parts,Transform3D(Basis.IDENTITY,Vector3.DOWN*bottom))

func cancel():
	stop_action()
	mark = 0
	start = null
	method = ""

func turn(delta,roll):
	if roll:
		angles.z += delta.x*.5
	else:
		angles += Vector3(delta.y,delta.x,0)*.5

func degrees():
	return angles.snapped(Vector3.ONE*15) if snapping else angles

func snap(p):
	return p.snapped(Vector3.ONE*GRIDS[grid]) if GRIDS[grid]>0 else p

func place_at(kind,p,n):
	var key = [kind,degrees(),world.catalog[kind].size]
	if key != model_key:
		model_key = key
		var basis3 = Basis.from_euler(degrees()*PI/180)
		rotated_model = Geo.transformed(Geo.model(kind,key[2]),Transform3D(basis3,Vector3.ZERO))
	var rotated = rotated_model
	var b = Geo.bounds(rotated)
	var center = p if world.catalog[kind].family=="device" else snap(p+b.position)-b.position
	var bottom = INF
	for shell in rotated:
		for f in shell:
			for v in f:
				bottom = min(bottom,v.dot(n))
	var surface = p.dot(n)
	var masonry = kind=="brick" and target and world.data[target][0] in ["brick","block"]
	if masonry:
		# Physics ray hits can lie slightly inside a convex face. Use the
		# actual supporting plane so a flush brick doesn't count as overlap.
		for shell in world.data[target][1]:
			for face in shell:
				if Geo.normal(face).dot(n)>.9999 and absf((face[0]-p).dot(n))<.003:
					surface = Geo.interval(Geo.prepare(shell)[2],n).y
	center += n*(surface-center.dot(n)-bottom)
	if masonry:
		# Straddling a joint, rest on the higher of two nearly level bricks.
		var footprint = AABB(center+b.position,b.size)
		var lift = 0.0
		for id in world.bodies[target].get_meta("members"):
			if id==target or world.data[id][0]!="brick":
				continue
			for other in world.shapes_for(id):
				if footprint.intersects(other[3]):
					var rise = Geo.interval(other[2],n).y-surface
					if rise>lift and rise<.003:
						lift = rise
		center += n*lift
	return Geo.transformed(rotated,Transform3D(Basis.IDENTITY,center))

func pour(end):
	var delta = snap(end)-start
	var size = Vector3(abs(delta.x),height,abs(delta.z))
	measure = "%.2f x %.2f x %.2f m" % [size.x,size.z,height]
	if min(size.x,size.z)<.02:
		return []
	return [Geo.box(size,start+Vector3(delta.x,height,delta.z)*.5)]

func saw(shells,p,n,right):
	var axis = right.slide(n)
	if axis.length()<.01:
		axis = Vector3.UP.slide(n)
	if axis.length()<.01:
		axis = Vector3.FORWARD.slide(n)
	axis = axis.normalized().rotated(n,blade)
	var plane = Plane(axis,p)
	halves = [Geo.clip(shells,plane),Geo.clip(shells,-plane)]
	allowed = not halves[0].is_empty() and not halves[1].is_empty()
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	var count = 0
	for shell in shells:
		for f in shell:
			if Geo.normal(f).dot(n)<.999:
				continue
			var hits = []
			for i in f.size():
				var hit = plane.intersects_segment(f[i-1],f[i])
				if hit!=null:
					Geo.unique_add(hits,hit)
			if hits.size()>=2:
				for k in range(-5,6):
					for j in 2:
						st.add_vertex(hits[j]+axis*k*max(.002,player.cam.global_position.distance_to(p)*.00085))
				count += 1
	if count:
		line.mesh = st.commit()
		line.material_override.albedo_color = Color("05eaff") if allowed else Color.RED
		line.show()

func preview(kind):
	var key = [kind,player.cam.global_transform,player.position,grid,degrees(),start,height,blade,distance,world.revision]
	if key==last_preview:
		return
	last_preview = key
	ghost.hide()
	line.hide()
	measure = ""
	allowed = false
	target = 0
	parts = []
	seam = {}
	var hit = player.aim()
	if kind=="welder" and (not hit or not world.hit_id(hit)):
		var cam = player.cam
		var end = hit.position if hit else cam.global_position-cam.global_basis.z*12
		seam = world.mesh_weld_near_ray(cam.global_position,end)
	highlight(world.hit_id(hit) if kind=="hammer" and hit else 0)
	if held:
		carry()
	elif start!=null:
		var cam = player.cam
		var end = Plane(Vector3.UP,start.y).intersects_ray(cam.global_position,-cam.global_basis.z)
		if end==null or end.distance_to(start)>20:
			return
		parts = pour(end)
	elif not hit.is_empty():
		point = hit.position
		hit_normal = hit.normal
		target = world.hit_id(hit)
		match world.catalog[kind].family:
			"wood","stone","metal","device":
				parts = place_at(kind,point,hit.normal)
			"pour":
				var step = GRIDS[grid] if GRIDS[grid]>0 else .1
				var corner = snap(point)
				corner.y = point.y
				parts = [Geo.box(Vector3(step,height,step),corner+Vector3(step,height,step)*.5)]
			"tool":
				if kind=="welder" and target:
					seam = world.nearest_weld(target,point)
				elif kind=="saw" and target and world.catalog[world.data[target][0]].family!="device":
					saw(world.data[target][1],point,hit.normal,player.cam.global_basis.x)
	if kind=="tape" and tape_from!=null and (hit or tape_to!=null):
		var end = tape_to if tape_to!=null else point
		measure = "%.3f m   /   Rise %+.3f m" % [tape_from.distance_to(end),end.y-tape_from.y]
	if parts.is_empty():
		return
	allowed = world.valid(parts,player.volume(),held)
	ghost.mesh = Store.surface(parts)
	ghost.material_override.albedo_color = Color(.22,1,.45,.5) if allowed else Color(1,.17,.1,.55)
	ghost.show()

func act(kind,pressed):
	if kind=="toggle":
		if pressed and not held and start==null:
			preview("hand")
			say(world.circuit.toggle(world,target))
		return
	preview(kind)
	if kind=="tape":
		if pressed and player.aim():
			if tape_from==null or tape_to!=null:
				tape_from = point
				tape_to = null
			else:
				tape_to = point
			last_preview = []
			expires = 0
		return
	if kind=="wire":
		if not pressed: return
		if mark:
			say(world.circuit.connect_devices(world,mark,target))
			cancel()
		elif target and world.catalog[world.data[target][0]].family=="device" and world.data[target][0]!="lamp":
			mark = target
			method = "wire"
			say("Select a gate or lamp")
		else:
			say("Start at a switch or gate")
		return
	if kind=="hand":
		if not pressed:
			return
		if held:
			if allowed:
				world.move_group(held,motion)
				cancel()
			else:
				say("No clearance")
		elif target:
			held = world.structure(target)
			show_source(false)
			grab = point
			distance = player.cam.global_position.distance_to(point)
			angles = Vector3.ZERO
			last_preview = []
		return
	if kind=="welder":
		if not pressed and welding and torch_moved:
			update_weld()
		welding = pressed
		if not pressed:
			stroke_started = false
			cool_down()
		elif not seam:
			say("Aim at a touching metal seam")
		else:
			update_weld()
		return
	if kind=="concrete":
		if pressed:
			if not parts.is_empty():
				start = snap(point)
				start.y = point.y
			return
		if start==null:
			return
		start = null
	elif not pressed:
		return
	if not parts.is_empty():
		if allowed:
			world.checkpoint()
			world.insert(kind,parts,target,point)
			feedback.place(world.catalog[kind].family,point)
		else:
			say("No clearance")
		return
	if not target:
		return
	if kind=="hammer" or (kind=="saw" and allowed):
		world.checkpoint()
		if kind=="hammer":
			feedback.smash(world.catalog[world.data[target][0]],point,hit_normal,player.cam)
			world.remove(target)
		else:
			world.cut(target,halves)
			feedback.sound("saw",point)
		cancel()
		return
	if kind in ["drill","screw","nail"]:
		var count = world.drive("nail" if kind=="nail" else "screw",target,point,hit_normal)
		if count:
			feedback.sound("knock" if kind=="nail" else "drill",point)
			say("Fastened   /   %d pcs" % count)
		else:
			say("Incompatible material")
		return
	if kind!="cement": return
	if not world.accepts(kind,target):
		say("Incompatible material")
	elif not mark:
		mark = target
		method = kind
		say("Marked  /  Aim at second piece")
	elif world.join(kind,mark,target,point):
		feedback.sound("stone",point)
		say("Joined")
		cancel()
	else:
		say("Choose a different touching piece")
