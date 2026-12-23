extends SceneTree
const Geo = preload("res://geometry.gd")
var game
var checks = 0
var failures = 0

func _initialize():
	run.call_deferred()

func check(ok,msg):
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ",msg)

func key(code,down=true):
	var e = InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	game._input(e)

func frame(name):
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("TEMP")+"/"+name+".png")

func check_avatar():
	var worker = preload("res://avatar.gd").new()
	var dt = 1.0/60
	var left = false
	var right = false
	var planted = true
	for frame in 120:
		worker.animate(Vector3.FORWARD*4.5*dt,dt)
		left = left or worker.legs[0].rotation.x > .45 and worker.arms[0].rotation.x < 0
		right = right or worker.legs[1].rotation.x > .45 and worker.arms[1].rotation.x < 0
		var lowest = 2.0
		for boot in worker.boots:
			var knee = boot.get_parent()
			var ankle = worker.hips.transform*knee.get_parent().transform*knee.transform*boot.position
			lowest = minf(lowest,ankle.y)
		planted = planted and is_equal_approx(lowest,.15)
	check(left and right and planted,"alternating stride, opposite arms and planted boots")
	for frame in 60:
		worker.animate(Vector3.ZERO,dt)
	check(is_zero_approx(worker.legs[0].rotation.x) and is_zero_approx(worker.knees[1].rotation.x),"idle after walking")
	worker.grounded = false
	for frame in 30:
		worker.animate(Vector3.UP*dt,dt)
	check(worker.knees[0].rotation.x < -.3 and worker.arms[1].rotation.z > .6,"airborne pose")
	worker.free()

func run():
	check_avatar()
	game = load("res://main.tscn").instantiate()
	game.menu.history_path = "user://test-play-history.cfg"
	root.add_child(game)
	check(paused and game.menu.visible,"starts in main menu")
	var title = "Test-"+str(Time.get_ticks_usec())
	var path = "user://offcut-"+title+".save"
	game.menu.new_game()
	game.menu.create_save(title)
	check(not paused and game.save_path==path and FileAccess.file_exists(path),"named save")
	game.world.insert("brick",Geo.model("brick",game.world.catalog.brick.size))
	check(game.autosave.wait_time==12.0 and not game.autosave.one_shot,"12 second recurring autosave")
	var initial = FileAccess.get_file_as_bytes(path)
	game.autosave.start(.05)
	await game.autosave.timeout
	game.autosave.start(12.0)
	check(FileAccess.get_file_as_bytes(path)!=initial,"autosave writes current workshop")
	game.menu.pause_game()
	var stamp = game.menu.play_time(path)
	check(stamp.begins_with("Last played: "),"played timestamp")
	check(paused and not game.hud.visible,"pause")
	check(game.menu.save_current(),"update active save")
	game.world.restore([{},[],1])
	game.save_path = ""
	game.menu.home()
	game.menu.new_game()
	game.menu.create_save(title)
	check(paused and game.save_path=="","reject duplicate")
	game.menu.load_list(path)
	var list = game.menu.column.find_children("*","ItemList",false,false)[0]
	var renamed = title+"-new"
	var destination = "user://offcut-"+renamed+".save"
	if list.get_item_metadata(list.get_selected_items()[0]) == path and not FileAccess.file_exists(destination):
		game.menu.rename_selected(list)
		var field = game.menu.column.find_children("*","LineEdit",false,false)[0]
		check(field.text == title,"rename prefills current name")
		field.text_submitted.emit(" ")
		check(game.menu.message.visible and FileAccess.file_exists(path),"reject blank rename")
		field.text_submitted.emit(renamed)
		check(not FileAccess.file_exists(path) and FileAccess.file_exists(destination),"rename save")
		path = destination
		check(game.menu.play_time(path)==stamp,"rename preserves play time")
		list = game.menu.column.find_children("*","ItemList",false,false)[0]
		check(list.get_item_metadata(list.get_selected_items()[0]) == path,"renamed save selected")
		game.menu.duplicate_selected(list)
		var copy_field = game.menu.column.find_children("*","LineEdit",false,false)[0]
		var copy_path = "user://offcut-"+copy_field.text+".save"
		check(not FileAccess.file_exists(copy_path),"suggest unused copy name")
		copy_field.text_submitted.emit(renamed)
		check(game.menu.message.visible,"reject copying over original")
		copy_field.text_submitted.emit(copy_field.text)
		list = game.menu.column.find_children("*","ItemList",false,false)[0]
		check(list.get_item_metadata(list.get_selected_items()[0])==copy_path,"select duplicate")
		check(FileAccess.get_file_as_bytes(copy_path)==FileAccess.get_file_as_bytes(path),"copy all workshop data")
		check(game.menu.play_time(copy_path)=="Not played yet","copy has no play time")
		check(game.world.save_game(copy_path),"save empty workshop over copy")
		game.menu.delete_save(copy_path)
		game.menu.load_list(path)
		list = game.menu.column.find_children("*","ItemList",false,false)[0]
	for row in list.item_count:
		if list.get_item_metadata(row)==path:
			game.menu.open_save(row,list)
	check(not paused and game.world.data.size()==1 and game.world.past.is_empty(),"load named save")
	game.world.restore([{},[],1])
	game.save_path = ""
	game.menu.home()
	game.menu.load_list()
	for attempt in 2:
		list = game.menu.column.find_children("*","ItemList",false,false)[0]
		for row in list.item_count:
			if list.get_item_metadata(row)==path:
				list.select(row)
				game.menu.confirm_delete(list)
				if attempt == 0:
					game.menu.back.call()
					check(FileAccess.file_exists(path),"cancel keeps save")
				else:
					game.menu.column.get_child(-1).pressed.emit()
					check(not FileAccess.file_exists(path),"confirm deletes save")
				break
	check(not game.menu.last_played.has(path),"delete clears play history")
	DirAccess.remove_absolute(game.menu.history_path)
	game.menu.resume()
	# Keep real mouse movement from changing the camera during rendered runs.
	game.set_process_input(false)
	var w = game.world
	var b = game.build
	var p = game.player
	var h = game.hud
	for i in 12: await physics_frame
	check(w.catalog.size()==24,"catalog")
	check(p.is_on_floor(),"spawn")
	check(b.allowed and b.ghost.visible,"ghost")
	await frame("ocplay")
	p.cam.rotation.x = -1.54
	b.preview("plank")
	check(not b.allowed and b.ghost.visible and b.ghost.material_override.albedo_color.r==1,"red ghost at feet")
	p.cam.rotation.x = -.34
	key(KEY_E)
	await frame("ocstock")
	h.page = 1
	h.queue_redraw()
	await frame("ocstock2")
	h.page = 0
	check(h.opened,"inventory")
	h.mouse(h.tray()+Vector2(20,160),true)
	h.mouse(h.bar()+Vector2(70,20),false)
	check(h.selected()=="pipe","drag")
	key(KEY_E)
	var wheel = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	game._input(wheel)
	check(h.index==2,"wheel")
	key(KEY_9)
	check(h.selected()=="hammer","numeric selection")
	key(KEY_0)
	check(h.selected()=="hand","zero selects hand")
	h.drag = "brick"
	h.mouse(h.bar()+Vector2(600,20),false)
	check(h.selected()=="hand","locked slot")
	key(KEY_1)
	for i in 5:
		key(KEY_G)
		check(b.grid==(i+2)%5,"grid")
	b.turn(Vector2(34,66),false)
	b.turn(Vector2(96,0),true)
	check(b.degrees()==Vector3(30,15,45),"angle snap")
	key(KEY_T)
	check(b.degrees()==Vector3(33,17,48),"free")
	key(KEY_X)
	b.act("plank",true)
	for i in 3: await physics_frame
	check(w.data.size()==1,"place")
	check(not w.valid(w.data[1][1],p.volume()),"overlap")
	var volume = Geo.bounds(w.data[1][1])
	check(w.valid(Geo.transformed(w.data[1][1],Transform3D(Basis.IDENTITY,Vector3.UP*volume.size.y)),p.volume()),"touch without overlap")
	p.cam.look_at(Geo.bounds(w.data[1][1]).get_center())
	await physics_frame
	h.choose(7)
	b.preview("saw")
	check(b.allowed and b.line.visible,"saw preview")
	var initial_line = b.line.mesh
	var pivot = b.point
	var view = p.cam.global_transform
	var saw_motion = InputEventMouseMotion.new()
	saw_motion.relative = Vector2(47,0)
	key(KEY_R)
	game._input(saw_motion)
	b.preview("saw")
	check(is_equal_approx(rad_to_deg(b.blade),-23.5) and b.line.mesh!=initial_line,"free saw angle updates guide")
	check(b.point.is_equal_approx(pivot) and p.cam.global_transform==view,"saw rotation keeps pivot and view")
	saw_motion.shift_pressed = true
	game._input(saw_motion)
	key(KEY_R,false)
	check(is_equal_approx(rad_to_deg(b.blade),-25.85),"fine saw rotation")
	key(KEY_X)
	check(is_zero_approx(b.blade),"reset saw")
	wheel.shift_pressed = true
	game._input(wheel)
	check(is_equal_approx(rad_to_deg(b.blade),-15.0) and h.selected()=="saw","step saw angle")
	b.preview("saw")
	await frame("ocsaw")
	b.preview("saw")
	var predicted = b.halves.duplicate(true)
	b.act("saw",true)
	check(w.data.size()==2,"saw")
	check(w.data.values().all(func(piece): return piece[1] in predicted),"angled cut matches preview")
	key(KEY_X)
	for i in 3: await physics_frame
	for id in w.data:
		var c = Geo.bounds(w.data[id][1]).get_center()
		var ray = p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(c+Vector3.UP,c-Vector3.UP))
		check(ray.collider==w.bodies[id],"cut collision")
	b.preview("hammer")
	check(w.bodies[b.target].get_child(0).material_override.albedo_color==Color("ff2222"),"hammer red")
	b.act("hammer",true)
	check(w.data.size()==1,"hammer")
	check(is_instance_valid(b.feedback.swing),"hammer follow-through")
	for material in ["brick","beam","concrete","plank"]:
		b.feedback.smash(w.catalog[material],b.point,Vector3.UP,p.cam)
	await create_timer(1.6).timeout
	check(not is_instance_valid(b.feedback.swing),"rapid swings clear")
	check(b.feedback.get_child_count()==1,"debris and impact sounds clear")
	check(w.history(true) and w.data.size()==2,"undo")
	check(w.history(false) and w.data.size()==1,"redo")
	w.restore([{},[],1])
	for i in 2: await physics_frame
	b.act("concrete",true)
	p.cam.look_at(Vector3(2,0,2))
	b.act("concrete",false)
	check(w.data.size()==1,"pour")
	w.restore([{},[],1])
	for id in w.catalog:
		var item = w.catalog[id]
		if item.size==Vector3.ZERO: continue
		var shells = Geo.model(id,item.size)
		for shell in shells:
			check(Geo.contains(shell,Geo.bounds([shell]).get_center()),id+" winding")
		var plane = Plane(Vector3(1,.3,.4).normalized(),.031)
		var halves = [Geo.clip(shells,plane),Geo.clip(shells,-plane)]
		check(not halves[0].is_empty() and not halves[1].is_empty(),id+" split")
		var ids = w.cut(w.insert(id,shells),halves)
		for k in 2:
			check(w.bodies[ids[k]].get_child_count()==1+halves[k].size(),id+" shapes")
		w.restore([{},[],1])
	for t in [["nail","plank","plank"],["screw","plank","sheet"],["welder","sheet","beam"],["cement","brick","block"]]:
		var sa = w.catalog[t[1]].size
		var sb = w.catalog[t[2]].size
		var a = w.insert(t[1],Geo.model(t[1],sa))
		var offset = Vector3(0,(sa.y+sb.y)*.5,0)
		var other = Geo.transformed(Geo.model(t[2],sb),Transform3D(Basis.IDENTITY,offset))
		var d = w.insert(t[2],other)
		check(w.join(t[0],a,d,Vector3(.15,0,1)),t[0])
		check(w.structure(a).size()==2,"group")
		check(w.save_game("user://test.save"),"save")
		w.remove(a)
		check(w.links.is_empty(),"unlink")
		check(w.load_game("user://test.save") and w.structure(a).size()==2,"load")
		var shapes = w.data[a][1]
		var cut = w.cut(a,[Geo.clip(shapes,Plane(Vector3.RIGHT,0)),Geo.clip(shapes,Plane(Vector3.LEFT,0))])
		check(w.structure(d).size()==2 and w.structure(cut[0]).size()==1,"transfer")
		w.restore([{},[],1])
	var brick_size = w.catalog.brick.size
	var left = w.insert("brick",[Geo.box(brick_size,Vector3(3.75,.125,3.125))])
	var right = w.insert("brick",[Geo.box(brick_size,Vector3(4.25,.1256,3.125))])
	check(w.join("cement",left,right,Vector3(4,.25,3.125)),"cement slightly uneven bricks")
	check(w.bodies[left].get_shape_owners().size()==2,"cement adds no collision shapes")
	var old_grid = b.grid
	b.grid = 4
	b.target = left
	var stacked = b.place_at("brick",Vector3(3.99,.2495,3.125),Vector3.UP)
	check(w.valid(stacked,p.volume()),"stack across cement without clipping either brick")
	check(not w.valid(w.data[left][1],p.volume()),"cemented brick stays solid")
	b.grid = old_grid
	b.target = 0
	w.restore([{},[],1])
	var mesh_parts = Geo.model("mesh",w.catalog.mesh.size)
	var mesh_a = w.insert("mesh",mesh_parts)
	var mesh_b = w.insert("mesh",Geo.transformed(mesh_parts,Transform3D(Basis.IDENTITY,Vector3(0,1.005,0))))
	var contact = w.mesh_weld_near_ray(Vector3(.13,.502,2),Vector3(.13,.502,-2))
	check(not contact.is_empty(),"find mesh seam through narrow gap")
	var angled = w.mesh_weld_near_ray(Vector3(1.63,.502,1),Vector3(-1.37,.502,-1))
	check(angled and abs(angled.p.x-.13)<.06,"track mesh at an oblique angle")
	if contact:
		check(w.weld_pass(contact,contact.p-Vector3(.05,0,0),true) and w.structure(mesh_a).has(mesh_b),"weld adjacent wire panels")
	w.restore([{},[],1])
	for pair in [["plank","plank","nail"],["plank","sheet","screw"],["sheet","sheet","welder"],["brick","brick","cement"]]:
		var size_a = w.catalog[pair[0]].size
		var size_b = w.catalog[pair[1]].size
		var ca = Vector3(-size_a.x/2,size_a.y/2,1.5)
		var cb = Vector3(size_b.x/2,size_b.y/2,1.5)
		w.insert(pair[0],[Geo.box(size_a,ca)])
		w.insert(pair[1],[Geo.box(size_b,cb)])
		for i in 2: await physics_frame
		if pair[2]=="welder":
			h.slots[0] = "welder"
			h.choose(0)
			p.cam.look_at(Vector3(-.02,size_a.y,1.5))
			b.act("welder",true)
			b.update_weld()
			check(w.links.is_empty() and not b.arc.visible,"hold alone leaves torch off")
			var stroke = InputEventMouseMotion.new()
			stroke.relative = Vector2(0,3)
			game._input(stroke)
			b.preview("welder")
			b.update_weld()
			check(b.feedback.torch.playing,"moving weld starts recording")
			await physics_frame
			await physics_frame
			var initial_beads = w.links.size()
			check(initial_beads>0,"short drag lays a weld")
			for i in 15: await physics_frame
			await frame("ocweld")
			for i in 30: await physics_frame
			check(not b.feedback.torch.playing,"stationary torch goes silent")
			check(w.links.size()==initial_beads and not b.arc.visible and not b.spray,"stationary torch stops")
			for i in 20:
				var motion = InputEventMouseMotion.new()
				motion.relative = Vector2(0,3)
				game._input(motion)
				await physics_frame
				if not b.welding:
					break
			check(w.links.size()>initial_beads and b.welding,"continuous drag extends weld")
			b.act("welder",false)
			check(not b.arc.visible and not b.spray and not b.welding,"release stops sparks")
			check(w.history(true) and w.links.is_empty(),"undo whole stroke")
			check(w.history(false) and w.links.size()>initial_beads,"redo whole stroke")
			p.cam.look_at(Vector3(-.2,size_a.y,1.5))
			for i in 2: await physics_frame
			key(KEY_0)
			b.act("hand",true)
			b.cancel()
			check(b.held.is_empty() and w.hardware.get_child(0).visible,"cancel pickup")
			b.act("hand",true)
			check(b.held.size()==2,"grab assembly")
			b.distance += 1
			b.turn(Vector2(180,0),false)
			await frame("ochand")
			b.act("hand",true)
			check(b.held.is_empty() and w.data[1][1]!=[Geo.box(size_a,ca)],"move and rotate")
			check(w.history(true) and w.structure(1).size()==2,"undo move")
			w.restore([{},[],1])
			b.cancel()
			continue
		p.cam.look_at(ca)
		b.act(pair[2],true)
		if pair[2]=="cement":
			check(b.mark==1,"first cement target")
			p.cam.look_at(cb)
			b.act("cement",true)
		else:
			check(w.links.size()==1 and w.links[0].p.is_equal_approx(b.point),"clicked head "+pair[2])
		check(w.links.size()==1 and w.hardware.get_child_count()>0,"fasten "+pair[2])
		w.restore([{},[],1])
		b.cancel()
	var old_slot = h.slots[h.index]
	h.slots[h.index] = "tape"
	b.act("tape",true)
	p.cam.rotation.x -= .08
	b.preview("tape")
	check(b.tape_from!=null and b.measure.contains("Rise"),"live tape")
	b.act("tape",true)
	var locked = b.tape_to
	p.cam.rotation.x += .08
	b.preview("tape")
	check(locked!=null and b.tape_to==locked and b.measure.contains("Rise"),"locked tape")
	var tape_slot = h.index
	h.choose(tape_slot+1)
	b.preview(h.selected())
	check(b.tape_to==locked and b.tape_from!=null,"keep tape after switching tools")
	game.toggle(true)
	game.toggle(false)
	check(b.tape_to==locked,"keep tape after inventory")
	h.queue_redraw()
	await frame("octape")
	h.choose(tape_slot)
	var clear = InputEventMouseButton.new()
	clear.button_index = MOUSE_BUTTON_RIGHT
	clear.pressed = true
	game._input(clear)
	h.slots[h.index] = old_slot
	check(b.tape_to==null and b.tape_from==null,"clear tape")
	var board = w.insert("panel",Geo.model("panel",w.catalog.panel.size))
	var mounted = w.insert("switch",Geo.transformed(Geo.model("switch",w.catalog.switch.size),Transform3D(Basis.IDENTITY,Vector3(0,.07,.125))),board,Vector3(0,.07,.045))
	check(w.structure(board).has(mounted),"mounted switch")
	w.remove(board)
	check(w.structure(mounted).size()==1,"detach switch")
	w.restore([{},[],1])
	for tool in ["nail","screw"]:
		for y in [.06,.18,.30,.6]:
			w.insert("plank",[Geo.box(Vector3(2,.12,.4),Vector3(0,y,0))])
		check(w.drive(tool,3,Vector3(.4,.36,0),Vector3.UP)==3,"drive through stack "+tool)
		check(w.structure(1).size()==3 and w.structure(4).size()==1,"stop at gap")
		check(w.history(true) and w.links.is_empty(),"undo fastener")
		w.restore([{},[],1])
	for kind in ["switch","switch","and_gate","lamp","not_gate","or_gate"]:
		w.insert(kind,Geo.transformed(Geo.model(kind,w.catalog[kind].size),Transform3D(Basis.IDENTITY,Vector3(w.next_id,1,0))))
	var circuit = w.circuit
	for pair in [[1,3],[2,3],[3,4],[3,5],[5,6]]:
		check(circuit.connect_devices(w,pair[0],pair[1])=="Connected","wire devices")
	circuit.toggle(w,1)
	check(not circuit.powered[4] and circuit.powered[6],"logic low")
	circuit.toggle(w,2)
	check(circuit.powered[4] and not circuit.powered[6],"logic high")
	check(w.history(true) and not circuit.powered[4],"undo switch")
	check(w.history(false) and circuit.powered[4],"redo switch")
	check(w.save_game("user://test.save"),"save circuit")
	w.remove(3)
	check(not circuit.powered[4],"remove gate")
	check(w.load_game("user://test.save") and circuit.powered[4],"load circuit")
	w.restore([{},[],1])
	# Walk into a standing board and a board lying across the player's path.
	key(KEY_0)
	for size in [Vector3(.4,2,.12),Vector3(2,.12,.4)]:
		p.position = Vector3(0,.02,4)
		var center = Vector3(0,size.y*.5,3)
		p.cam.look_at(center)
		w.insert("plank",[Geo.box(size,center)])
		for i in 5: await physics_frame
		key(KEY_Q)
		check(w.bodies[1].freeze,"hand anchors")
		key(KEY_W)
		for i in 18: await physics_frame
		check(w.bodies[1].position.distance_to(center)<.02,"anchor holds against player")
		p.position = Vector3(0,.02,4)
		p.cam.look_at(center)
		key(KEY_Q)
		check(not w.bodies[1].freeze,"hand releases")
		for i in 19: await physics_frame
		key(KEY_W,false)
		for i in 110: await physics_frame
		check(abs(w.cache[1][0].position.y)<.005,"board rests on ground")
		check(w.bodies[1].position.z<2.9,"player moves loose board")
		if size.y>1:
			check(w.cache[1][0].size.y<.6,"standing board topples")
		w.restore([{},[],1])
	p.position = Vector3(0,.02,4)
	for x in [-.5,.5]:
		w.insert("plank",[Geo.box(Vector3(1,.2,.4),Vector3(x,2,0))])
	check(w.join("nail",1,2,Vector3(0,2.1,0)),"join in air")
	check(w.bodies[1]==w.bodies[2],"one rigid assembly")
	for i in 85: await physics_frame
	check(abs(w.cache[1][0].position.y)<.02 and abs(w.cache[2][0].position.y)<.02,"fall and settle")
	check(w.links[0].p.y<.3 and w.hardware.get_child(0).position.y<.3,"fasteners follow")
	w.toggle_anchor(1)
	w.restore(w.state())
	check(w.bodies[2].freeze,"anchor survives restore")
	w.remove(1)
	check(not w.bodies[2].freeze,"remove anchored support")
	w.restore([{},[],1])
	for i in 5: await physics_frame
	var beam = Geo.model("beam",w.catalog["beam"].size)
	w.insert("beam",Geo.transformed(beam,Transform3D(Basis.IDENTITY,p.position+Vector3.UP*2.2)))
	for i in 120: await physics_frame
	check(abs(w.cache[1][0].position.y-1.8)<.02,"beam rests on head")
	check(w.bodies[1].sleeping,"beam has gone to sleep before moving")
	key(KEY_W)
	for i in 35: await physics_frame
	key(KEY_W,false)
	for i in 85: await physics_frame
	check(abs(w.cache[1][0].position.y)<.005,"beam falls after walking away")
	w.restore([{},[],1])
	key(KEY_W)
	await physics_frame
	check(p.velocity.z<0,"walk")
	key(KEY_SHIFT)
	await physics_frame
	check(p.velocity.length()>8,"sprint")
	key(KEY_W,false)
	key(KEY_SHIFT,false)
	key(KEY_SPACE)
	await physics_frame
	check(p.velocity.y>0,"jump")
	key(KEY_F)
	await physics_frame
	check(p.flying and p.velocity.y>0,"fly")
	key(KEY_SPACE,false)
	key(KEY_CTRL)
	await physics_frame
	check(p.velocity.y<0,"descend")
	print("Checks ",checks," failures ",failures)
	quit(failures)
