extends Control

const Frames = preload("res://skin.gd")
const Title = preload("res://title_screen.gd")
const UI = preload("res://hud.gd")
const MAIN = "res://main.tscn"
var elapsed := 0.0
var cut := 0.0
var failed := false

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 100
	failed = ResourceLoader.load_threaded_request(MAIN) != OK

func _process(delta):
	elapsed += delta
	queue_redraw()
	if failed:
		set_process(false)
		return
	var status = ResourceLoader.load_threaded_get_status(MAIN)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		cut = minf(elapsed / 1.35, .9)
	elif status == ResourceLoader.THREAD_LOAD_LOADED:
		cut = move_toward(cut, 1.0, delta / 1.35)
		if cut == 1.0:
			set_process(false)
			reveal_menu()
	else:
		failed = true

func reveal_menu():
	var tree = get_tree()
	# Keep the overlay through scene replacement and the menu's initial pause.
	reparent(tree.root, false)
	if tree.change_scene_to_packed(ResourceLoader.load_threaded_get(MAIN)) != OK:
		failed = true
		queue_redraw()
		return
	await tree.scene_changed
	if DisplayServer.get_name()!="headless":
		var game = tree.current_scene
		await game.build.feedback.warm_up(game.world,game.player.cam)
	var fade = create_tween()
	fade.tween_property(self, "modulate:a", 0.0, .32)
	fade.tween_callback(queue_free)

func _draw():
	Frames.background(self)
	var center = (size*.5).floor()
	var logo_width = UI.FONT.get_string_size("OFFCUT",HORIZONTAL_ALIGNMENT_LEFT,-1,144).x
	Title.draw_logo(self,center-Vector2(round(logo_width*.5),30),1)
	draw_set_transform(center)
	Frames.panel(self,Rect2(-264,18,528,64),Frames.RAIL)
	for i in 20:
		var x = -240+i*24
		draw_rect(Rect2(x,40,2,20),Frames.BROWN)
		var fill = roundi(clampf(cut*20-i,0,1)*22)
		if fill>0:
			draw_rect(Rect2(x+2,40,fill,20),Color("275699"))
			draw_rect(Rect2(x+2,40,fill,15),Color("327bc7"))
			draw_rect(Rect2(x+2,40,fill,4),Color("74c5f5"))
	var caption = "WORKSHOP UNAVAILABLE" if failed else "LOADING WORKSHOP"
	draw_string(UI.FONT,Vector2(-300,126),caption,HORIZONTAL_ALIGNMENT_CENTER,600,28,Frames.CREAM)
	var edge = -240 + cut * 480
	if failed:
		return
	for i in range(14):
		var t = fmod(elapsed * 3 + i * .37, 1.0)
		var direction = Vector2(-1, 0).rotated(.2 + .85 * absf(sin(i * 23.0)))
		var spark = Vector2(edge, 48) + direction * (31 + t * 58)
		draw_line(spark, spark + direction * 8, Color(UI.GOLD, 1 - t), 2, true)

	draw_set_transform(center + Vector2(edge, 34), elapsed * 4, Vector2.ONE)
	var blade = PackedVector2Array()
	for i in range(20):
		var angle = TAU * i / 20
		blade.append(Vector2.from_angle(angle) * 27)
		blade.append(Vector2.from_angle(angle + .23) * 34)
	draw_colored_polygon(blade, UI.PAPER)
	draw_circle(Vector2.ZERO, 21, UI.INK, false, 1.5, true)
	draw_circle(Vector2.ZERO, 10, UI.INK, true, -1, true)
	draw_circle(Vector2.ZERO, 5, UI.GOLD, true, -1, true)
