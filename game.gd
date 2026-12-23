extends Node3D
var world = preload("res://pieces.gd").new()
var player = preload("res://player.gd").new()
var build = preload("res://builder.gd").new()
var hud = preload("res://hud.gd").new()
var menu = preload("res://menu.gd").new()
var save_path = ""
var coop = preload("res://coop.gd").new()
var autosave = Timer.new()

func _ready():
	add_child(preload("res://terrain.gd").new())
	add_child(world)
	add_child(player)
	build.world = world
	build.player = player
	add_child(build)
	hud.catalog = world.catalog
	hud.order = ["plank","brick","block","sheet","beam","pipe","mesh","concrete","cement","nail","screw","hammer","drill","saw","welder","tape","panel","switch","lamp","wire","and_gate","or_gate","not_gate"]
	for id in world.catalog:
		if id!="hand" and id not in hud.order:
			hud.order.append(id)
	hud.build = build
	hud.player = player
	add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_tree().auto_accept_quit = false
	coop.name = "Coop"
	add_child(coop)
	add_child(menu)
	menu.home()
	add_child(autosave)
	autosave.timeout.connect(autosave_workshop)
	autosave.start(12.0)

func autosave_workshop():
	if save_path.is_empty():
		return
	if not world.save_game(save_path):
		build.say("Autosave failed")
	menu.record_play()

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		menu.quit_game()

func toggle(open):
	hud.opened = open
	hud.drag = ""
	build.stop_action()
	build.start = null
	build.last_preview = []
	build.ghost.hide()
	build.line.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED

func _physics_process(dt):
	world.sync_motion()
	player.move(dt,not hud.opened)
	if not hud.opened:
		build.preview(hud.selected())
		build.update_weld()
		build.feedback.walk(player,dt)
	hud.queue_redraw()

func _input(e):
	if get_tree().paused:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE and not hud.opened:
			get_viewport().set_input_as_handled()
			menu.pause_game()
			return
		if e.keycode in [KEY_ESCAPE,KEY_E]:
			toggle(not hud.opened)
			return
		if hud.opened:
			return
		if e.keycode>=KEY_1 and e.keycode<=KEY_9:
			hud.choose(e.keycode-KEY_1)
		if coop.guest:
			if e.keycode in [KEY_F5,KEY_F9] or (e.ctrl_pressed and e.keycode in [KEY_Z,KEY_Y]):
				build.say("Host only")
				return
			if e.keycode==KEY_Q and hud.selected()=="hand":
				coop.request("anchor",true)
				return
		match e.keycode:
			KEY_0: hud.choose(9)
			KEY_Q:
				if hud.selected()=="hand" and not build.held:
					build.preview("hand")
					if build.target:
						build.say("Anchored" if world.toggle_anchor(build.target) else "Released")
			KEY_V:
				if coop.guest:
					coop.request("toggle",true)
				else:
					build.act("toggle",true)
			KEY_F:
				player.flying = not player.flying
				player.velocity = Vector3.ZERO
			KEY_G: build.grid = (build.grid+1)%5
			KEY_T: build.snapping = not build.snapping
			KEY_X:
				if hud.selected()=="saw":
					build.blade = 0.0
				else:
					build.angles = Vector3.ZERO
			KEY_Z,KEY_Y:
				if e.ctrl_pressed:
					build.cancel()
					var back = e.keycode==KEY_Z and not e.shift_pressed
					build.say(("Undo" if back else "Redo") if world.history(back) else "Nothing to change")
			KEY_F5: build.say("Workshop saved" if world.save_game(save_path) else "Save failed")
			KEY_F9:
				build.cancel()
				build.say("Workshop loaded" if world.load_game(save_path) else "No compatible save")
	if hud.opened:
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
			hud.mouse(e.position,e.pressed)
		elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
			hud.page = posmod(hud.page+(1 if e.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1),ceili(hud.order.size()/15.0))
		return
	if e is InputEventMouseMotion:
		if Input.is_key_pressed(KEY_R):
			if hud.selected()=="saw":
				var speed = 0.05 if e.shift_pressed else 0.5
				build.blade = wrapf(build.blade-deg_to_rad(e.relative.x*speed),-PI,PI)
			else:
				build.turn(e.relative,e.shift_pressed)
		else:
			player.look(e.relative)
			if build.welding and not e.relative.is_zero_approx():
				build.torch_moved = true
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT:
			if coop.guest:
				coop.request(hud.selected(),e.pressed)
			else:
				build.act(hud.selected(),e.pressed)
		elif e.pressed and e.button_index==MOUSE_BUTTON_RIGHT:
			if hud.selected()=="tape":
				build.clear_tape()
			build.cancel()
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
			var step = 1 if e.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1
			if not build.held.is_empty():
				build.distance = clampf(build.distance-step*.2,.5,12)
			elif build.start!=null:
				build.height = clamp(build.height-step*.05,.05,10)
			elif hud.selected()=="saw" and e.shift_pressed:
				build.blade = wrapf(build.blade-step*PI/12,-PI,PI)
			else:
				hud.choose(hud.index+step)
