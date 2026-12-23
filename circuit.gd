extends RefCounted

var inputs = {}
var switches = {}
var powered = {}
var cables = Node3D.new()

func remove(id):
	switches.erase(id)
	inputs.erase(id)
	for sources in inputs.values():
		sources.erase(id)

func depends_on(source,target):
	var pending = [source]
	var seen = {}
	while pending:
		var id = pending.pop_back()
		if id==target:
			return true
		if not seen.has(id):
			seen[id] = true
			pending.append_array(inputs.get(id,[]))
	return false

func connect_devices(world,a,b):
	if not world.data.has(a) or not world.data.has(b):
		return "Select two devices"
	var source = world.data[a][0]
	var dest = world.data[b][0]
	if world.catalog[source].family!="device" or source=="lamp":
		return "Start at a switch or gate"
	if world.catalog[dest].family!="device" or dest=="switch":
		return "Finish at a gate or lamp"
	var sources = inputs.get(b,[])
	if a in sources:
		world.checkpoint()
		sources.erase(a)
		world.refresh()
		return "Disconnected"
	if depends_on(a,b):
		return "Circuit loop"
	if sources.size()>=(1 if dest in ["lamp","not_gate"] else 2):
		return "Input full  /  Repeat wire to remove"
	world.checkpoint()
	sources.append(a)
	inputs[b] = sources
	world.refresh()
	return "Connected"

func toggle(world,id):
	if not world.data.has(id) or world.data[id][0]!="switch":
		return "Aim at a switch"
	world.checkpoint()
	switches[id] = not switches.get(id,false)
	world.refresh()
	return "Switch ON" if switches[id] else "Switch OFF"

func evaluate(world,id):
	if powered.has(id):
		return powered[id]
	powered[id] = false
	var sources = inputs.get(id,[])
	var first = sources.size()>0 and evaluate(world,sources[0])
	var second = sources.size()>1 and evaluate(world,sources[1])
	match world.data[id][0]:
		"switch": powered[id] = switches.get(id,false)
		"and_gate": powered[id] = first and second
		"or_gate": powered[id] = first or second
		"not_gate": powered[id] = sources.size()>0 and not first
		"lamp": powered[id] = first
	return powered[id]

func decorate(world,id):
	var visual = world.visuals[id]
	var kind = world.data[id][0]
	var center = world.cache[id][0].get_center()-world.bodies[id].position
	var label = Label3D.new()
	label.name = "Indicator"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = center+Vector3.UP*.2
	label.pixel_size = .0016
	label.font_size = 36
	label.text = world.catalog[kind].title
	visual.add_child(label)
	if kind=="lamp":
		var light = OmniLight3D.new()
		light.name = "Bulb"
		light.position = center
		light.light_color = Color("ffdf98")
		light.omni_range = 5
		light.light_energy = 4
		visual.add_child(light)

func refresh(world):
	powered.clear()
	for id in world.data:
		var kind = world.data[id][0]
		if world.catalog[kind].family!="device":
			continue
		var on = evaluate(world,id)
		var visual = world.visuals[id]
		var mat = visual.material_override
		mat.emission_enabled = on
		mat.emission = world.catalog[kind].tint
		mat.emission_energy_multiplier = 2.5 if kind=="lamp" else .55
		visual.get_node("Indicator").text = world.catalog[kind].title+(" ON" if on else " OFF")
		if kind=="lamp":
			visual.get_node("Bulb").visible = on
	for cable in cables.get_children():
		cable.free()
	for b in inputs:
		for a in inputs[b]:
			var cable = MeshInstance3D.new()
			var mesh = CylinderMesh.new()
			mesh.top_radius = .012
			mesh.bottom_radius = .012
			mesh.height = 1
			mesh.radial_segments = 8
			cable.mesh = mesh
			cable.material_override = world.paint(Color("ffaf32") if powered[a] else Color("392b36"))
			cable.set_meta("ends",[a,b])
			cables.add_child(cable)
	update_positions(world)

func update_positions(world):
	for cable in cables.get_children():
		var ends = cable.get_meta("ends")
		var a = world.cache[ends[0]][0].get_center()
		var b = world.cache[ends[1]][0].get_center()
		var axis = b-a
		if axis.length()<.001:
			continue
		var rotation = Basis(Quaternion(Vector3.UP,axis.normalized()))
		cable.transform = Transform3D(rotation.scaled_local(Vector3(1,axis.length(),1)),(a+b)*.5)
