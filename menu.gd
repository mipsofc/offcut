extends ColorRect

const Frames = preload("res://skin.gd")
const UI = preload("res://hud.gd")
const SETTINGS = "user://settings.cfg"
var history_path = "user://play_history.cfg"
var last_played = {}
const PREFIX = "offcut-"
const NAME_LIMIT = 28
var options = ConfigFile.new()
var column = VBoxContainer.new()
var center = CenterContainer.new()
var blueprint = preload("res://blueprint.gd").new()
const Title = preload("res://title_screen.gd")
var title_screen = Title.new()
var message: Label
var back = Callable()
@onready var game = get_parent()

func _ready():
	game.coop.tunnel_ready.connect(server_menu)
	game.coop.tunnel_failed.connect(tunnel_error)
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color(UI.INK, .62)
	theme = Theme.new()
	theme.default_font = UI.FONT
	theme.default_font_size = 24
	add_child(blueprint)
	blueprint.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(title_screen)
	title_screen.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	title_screen.setup([new_game, load_list, join_friend, settings.bind(home), quit_game])
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.anchor_right = .47
	center.draw.connect(draw_shade)
	center.resized.connect(center.queue_redraw)
	center.add_child(column)
	column.custom_minimum_size.x = 446
	column.resized.connect(center.queue_redraw)
	column.item_rect_changed.connect(center.queue_redraw)
	column.add_theme_constant_override("separation", 8)
	style_controls()
	options.load(SETTINGS)
	var history = ConfigFile.new()
	if history.load(history_path) == OK:
		last_played = history.get_value("workshops","times",{})
	apply_settings()

func save_history():
	var history = ConfigFile.new()
	history.set_value("workshops","times",last_played)
	if history.save(history_path) != OK:
		push_warning("Could not save workshop play times.")

func record_play():
	if game.save_path != "":
		var stamp = Time.get_datetime_string_from_system(false,true).left(16)
		if last_played.get(game.save_path) == stamp:
			return
		last_played[game.save_path] = stamp
		save_history()

func play_time(path):
	if last_played.has(path):
		var stamp = last_played[path]
		return "Last played: "+stamp if stamp != "" else "Not played yet"
	# Older workshops only have a file modification time.
	var modified = FileAccess.get_modified_time(path)
	if modified == 0:
		return "Last played: Unknown"
	var local_time = modified + Time.get_time_zone_from_system().bias * 60
	return "Last saved: "+Time.get_datetime_string_from_unix_time(local_time,true).left(16)

func draw_shade():
	Frames.panel(center,Rect2(column.position.round(),column.size).grow(24),Frames.PLANK)

func style_controls():
	var field = Frames.frame(Frames.PLANK).duplicate()
	field.set_content_margin_all(14)
	theme.set_stylebox("normal","LineEdit",field)
	theme.set_stylebox("panel","ItemList",field)
	for type in ["LineEdit","ItemList"]:
		theme.set_stylebox("focus",type,StyleBoxEmpty.new())
		theme.set_color("font_color",type,Frames.INK)
		theme.set_color("font_selected_color",type,Frames.BROWN)
	for state in ["selected","selected_focus","hovered_selected","hovered_selected_focus"]:
		theme.set_stylebox(state,"ItemList",box(Frames.GOLD))
	theme.set_color("font_placeholder_color","LineEdit",Color("925138"))
	theme.set_color("caret_color","LineEdit",Frames.INK)
	theme.set_color("selection_color","LineEdit",Frames.GOLD)
	for state in ["normal","hover","pressed","hover_pressed","focus"]:
		theme.set_stylebox(state,"CheckButton",StyleBoxEmpty.new())
		var key = "font_color" if state=="normal" else "font_"+state+"_color"
		theme.set_color(key,"CheckButton",Frames.INK if state=="normal" else Frames.SHADE)
	theme.set_stylebox("hovered","ItemList",box(Frames.LIGHT))
	for state in ["scroll","scroll_focus","grabber","grabber_highlight","grabber_pressed"]:
		var track = box(Frames.BROWN if state.begins_with("scroll") else Frames.EDGE)
		track.set_content_margin_all(6)
		theme.set_stylebox(state,"VScrollBar",track)
	theme.set_stylebox("panel","TooltipPanel",Frames.frame(Frames.PLANK,1))
	theme.set_color("font_color","TooltipLabel",Frames.INK)
	for state in ["slider","grabber_area","grabber_area_highlight","focus"]:
		theme.set_stylebox(state,"HSlider",StyleBoxEmpty.new())
	var spacer = ImageTexture.create_from_image(Image.create(32,32,false,Image.FORMAT_RGBA8))
	for state in ["grabber","grabber_highlight"]:
		theme.set_icon(state,"HSlider",spacer)
	for state in ["checked","unchecked","checked_disabled","unchecked_disabled"]:
		theme.set_icon(state,"CheckButton",Frames.check(state.begins_with("checked")))

func box(tint):
	var style = StyleBoxFlat.new()
	style.bg_color = tint
	return style

func caption(value, size = 23, tint = Frames.INK):
	var label = Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	column.add_child(label)
	return label

func page(title, previous = Callable()):
	title_screen.hide()
	center.show()
	back = previous
	for child in column.get_children():
		column.remove_child(child)
		child.queue_free()
	var logo = Control.new()
	logo.custom_minimum_size.y = 52
	logo.draw.connect(func(): Title.draw_logo(logo,Vector2(0,43),.42))
	column.add_child(logo)
	caption(title.to_upper(),39)
	message = caption("",20,Frames.BROWN)
	message.hide()

func report(value):
	message.text = value
	message.show()

func action(title, callback, primary = false):
	var button = Button.new()
	button.text = title.to_upper()
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size.y = 50
	button.add_theme_font_size_override("font_size",25)
	for state in ["normal","hover","pressed","hover_pressed","focus"]:
		var lit = primary or state!="normal"
		var down = state in ["pressed","hover_pressed"]
		var drop = Frames.PRESS_OFFSET if down else 0
		var style = Frames.frame(Frames.DOWN if down else Frames.HOVER if lit else Frames.BUTTON,2).duplicate()
		style.content_margin_left = 24
		style.content_margin_top = 3+drop
		style.content_margin_bottom = 14-drop
		if state=="focus":
			style = Frames.frame(Frames.BRACKETS,1)
		button.add_theme_stylebox_override(state,style)
		var key = "font_color" if state=="normal" else "font_"+state+"_color"
		button.add_theme_color_override(key,Frames.BROWN if lit else Frames.INK)
	button.draw.connect(func():
		if button.has_focus() or button.is_hovered():
			var drop = Frames.PRESS_OFFSET if button.is_pressed() else 0
			for j in 5:
				button.draw_rect(Rect2(button.size.x-34+j*3,10+drop+j*2,3,18-j*4),Frames.BROWN)
	)
	button.pressed.connect(callback)
	column.add_child(button)

func _input(event):
	if event.is_action_pressed("ui_cancel") and back.is_valid():
		get_viewport().set_input_as_handled()
		back.call()

func home():
	get_tree().paused = true
	game.hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	back = Callable()
	center.hide()
	title_screen.show()
	title_screen.select(0)

func resume():
	hide()
	game.hud.show()
	game.toggle(false)
	get_tree().paused = false

func pause_game():
	if not get_tree().paused:
		record_play()
	game.toggle(true)
	game.hud.hide()
	get_tree().paused = true
	show()
	page("Paused",resume)
	caption(game.save_path.get_file().get_basename().trim_prefix(PREFIX),18,Frames.BROWN)
	action("Resume",resume,true)
	if game.coop.guest:
		caption(("Builder" if game.coop.can_build else "Guest")+"  /  "+game.coop.player_name(multiplayer.get_unique_id()),20)
		action("Settings",settings.bind(pause_game))
		action("Leave workshop",leave_friend)
		action("Quit",quit_game)
		return
	action("Manage server" if game.coop.hosting else "Host for friends",server_menu if game.coop.hosting else toggle_host)
	action("Save game",save_current)
	action("Settings",settings.bind(pause_game))
	action("Save and return to main menu",leave)
	action("Save and quit",quit_game)

func save_current():
	var ok = game.world.save_game(game.save_path)
	report("Workshop saved." if ok else "Save failed. Check disk space and access.")
	return ok

func leave():
	if save_current():
		get_tree().reload_current_scene()

func quit_game():
	if game.save_path != "":
		if not visible:
			pause_game()
		if not save_current():
			return
	get_tree().quit()

func new_game():
	page("New game",home)
	name_form("Create and play",create_save)
	action("Back",home)

func name_form(button,submit,initial = ""):
	var field = LineEdit.new()
	field.placeholder_text = "Workshop name"
	field.max_length = NAME_LIMIT
	field.text = initial
	field.custom_minimum_size.y = 48
	column.add_child(field)
	field.grab_focus()
	field.select_all()
	field.text_submitted.connect(submit)
	action(button,func(): submit.call(field.text),true)

func available_path(value,source = ""):
	var title = value.strip_edges()
	if title.is_empty() or not title.is_valid_filename():
		report("Enter a valid workshop name.")
		return ""
	var path = "user://"+PREFIX+title+".save"
	if path != source and FileAccess.file_exists(path):
		report("That name is already in use.")
		return ""
	return path

func create_save(value):
	var path = available_path(value)
	if path.is_empty():
		return
	if game.world.save_game(path):
		game.save_path = path
		record_play()
		resume()
	else:
		report("Could not create the save.")

func load_list(preferred = ""):
	page("Load game",home)
	var list = ItemList.new()
	list.custom_minimum_size = Vector2(410,148)
	column.add_child(list)
	var files = DirAccess.get_files_at("user://")
	for file in files:
		if file == "workshop.save" or (file.begins_with(PREFIX) and file.ends_with(".save")):
			var title = file.get_basename().trim_prefix(PREFIX)
			var row = list.add_item("Workshop (original)" if file == "workshop.save" else title)
			list.set_item_metadata(row,"user://"+file)
			list.set_item_tooltip(row,title+"\n"+play_time("user://"+file))
			if preferred == "user://"+file:
				list.select(row)
	if list.item_count:
		if not list.is_anything_selected():
			list.select(0)
		list.ensure_current_is_visible.call_deferred()
		var details = caption(play_time(list.get_item_metadata(list.get_selected_items()[0])),18,Frames.BROWN)
		list.item_selected.connect(func(row): details.text = play_time(list.get_item_metadata(row)))
		list.item_activated.connect(open_save.bind(list))
		action("Load selected",func(): open_save(list.get_selected_items()[0],list),true)
		action("Rename selected",rename_selected.bind(list))
		action("Duplicate selected",duplicate_selected.bind(list))
		action("Delete selected",confirm_delete.bind(list))
	else:
		report("No local saves yet.")
		action("New game",new_game,true)
	action("Back",home)

func rename_selected(list):
	var selected = list.get_selected_items()
	if selected.is_empty():
		report("Select a workshop first.")
		return
	var source = list.get_item_metadata(selected[0])
	var cancel = load_list.bind(source)
	page("Rename workshop",cancel)
	name_form("Rename",rename_save.bind(source),list.get_item_text(selected[0]))
	action("Cancel",cancel)

func rename_save(value,source):
	var path = available_path(value,source)
	if path.is_empty():
		return
	if source != path and DirAccess.rename_absolute(source,path) != OK:
		report("Could not rename this save.")
		return
	if source != path:
		last_played.erase(path)
		if last_played.has(source):
			last_played[path] = last_played[source]
			last_played.erase(source)
		save_history()
	load_list(path)

func duplicate_selected(list):
	var selected = list.get_selected_items()
	if selected.is_empty():
		report("Select a workshop first.")
		return
	var source = list.get_item_metadata(selected[0])
	var title = list.get_item_text(selected[0])
	var suffix = " - Copy"
	var suggestion = title.left(NAME_LIMIT-suffix.length())+suffix
	var number = 2
	while FileAccess.file_exists("user://"+PREFIX+suggestion+".save"):
		suffix = " - Copy "+str(number)
		suggestion = title.left(NAME_LIMIT-suffix.length())+suffix
		number += 1
	var cancel = load_list.bind(source)
	page("Duplicate workshop",cancel)
	name_form("Duplicate",duplicate_save.bind(source),suggestion)
	action("Cancel",cancel)

func duplicate_save(value,source):
	var path = available_path(value)
	if path.is_empty():
		return
	if DirAccess.copy_absolute(source,path) != OK:
		report("Could not copy this save.")
		return
	last_played[path] = ""
	save_history()
	load_list(path)

func confirm_delete(list):
	var selected = list.get_selected_items()
	if selected.is_empty():
		report("Select a workshop first.")
		return
	var path = list.get_item_metadata(selected[0])
	var title = list.get_item_text(selected[0])
	page("Delete workshop?",load_list)
	caption(title,23,Frames.BROWN)
	caption("This permanently deletes the local save.")
	action("Cancel",load_list,true)
	action("Delete permanently",delete_save.bind(path))

func delete_save(path):
	if DirAccess.remove_absolute(path) != OK:
		report("Could not delete this save.")
		return
	last_played.erase(path)
	save_history()
	load_list()

func open_save(row,list):
	var path = list.get_item_metadata(row)
	if not game.world.load_game(path):
		report("Cannot read this workshop.")
		return
	game.world.past.clear()
	game.save_path = path
	record_play()
	resume()

func apply_settings():
	game.player.sensitivity = options.get_value("game","sensitivity",100)/100.0
	game.player.cam.fov = options.get_value("game","fov",75)
	var fullscreen = options.get_value("game","fullscreen",false)
	if fullscreen != (get_window().mode == Window.MODE_FULLSCREEN):
		get_window().mode = Window.MODE_FULLSCREEN if fullscreen else Window.MODE_WINDOWED

func change(value,key):
	options.set_value("game",key,value)
	apply_settings()
	if options.save(SETTINGS) != OK:
		report("Could not save settings.")

func slider(title,key,low,high,initial):
	var label = caption(title)
	var control = HSlider.new()
	control.min_value = low
	control.max_value = high
	control.value = options.get_value("game",key,initial)
	control.custom_minimum_size.y = 38
	control.draw.connect(func():
		var width = control.size.x
		Frames.panel(control,Rect2(0,3,width,32),Frames.RAIL,1)
		var x = roundf((width-32)*control.ratio)
		control.draw_rect(Rect2(8,14,x+8,10),Frames.SHADE)
		control.draw_rect(Rect2(8,14,x+8,3),Frames.EDGE)
		Frames.panel(control,Rect2(x,1,32,36),Frames.BUTTON,1)
		if control.has_focus() or control.get_global_rect().has_point(control.get_global_mouse_position()):
			Frames.panel(control,Rect2(x-2,0,36,38),Frames.BRACKETS,1)
	)
	column.add_child(control)
	label.text = title + str(int(control.value))
	control.value_changed.connect(func(value):
		label.text = title + str(int(value))
		change(value,key))

func settings(previous):
	page("Settings",previous)
	slider("Mouse sensitivity (%)    ","sensitivity",10,300,100)
	slider("Field of view (degrees)    ","fov",55,110,75)
	var full = CheckButton.new()
	full.text = "Fullscreen     ON" if options.get_value("game","fullscreen",false) else "Fullscreen     OFF"
	full.toggled.connect(func(enabled): full.text = "Fullscreen     ON" if enabled else "Fullscreen     OFF")
	full.button_pressed = options.get_value("game","fullscreen",false)
	full.toggled.connect(change.bind("fullscreen"))
	column.add_child(full)
	action("Back",previous,true)

func toggle_host():
	if game.coop.hosting:
		game.coop.stop()
		pause_game()
		return
	page("Host for friends",pause_game)
	caption("Online uses a temporary localhost.run tunnel.",20)
	caption("No port forwarding. Share your code privately.",20)
	action("Host online (beta)",online_host,true)
	action("Cloudflare backup",online_host.bind(false))
	action("Direct IP / LAN",manual_ip)
	action("Back",pause_game)

func online_host(use_ssh=true):
	page("Connecting...",toggle_host)
	caption("Opening tunnel. Allow 30 seconds." if use_ssh else "Waiting for Cloudflare. Allow up to 150 s.",20)
	action("Cancel",toggle_host)
	if not game.coop.start_tunnel(use_ssh):
		tunnel_error()

func tunnel_error():
	if not visible:
		pause_game()
	page("Tunnel unavailable",pause_game)
	caption("Check your internet and the bundled helper.",20)
	action("Try again",online_host,true)
	action("Back",pause_game)

func manual_ip():
	page("Host address",toggle_host)
	caption("Enter your public or LAN IPv4 for the code.",20)
	var field = LineEdit.new()
	field.placeholder_text = "IPv4 address"
	column.add_child(field)
	field.grab_focus()
	field.text_submitted.connect(start_host)
	action("Start hosting",func(): start_host(field.text),true)
	action("Back",toggle_host)

func start_host(ip):
	if not ip.is_valid_ip_address() or ip.contains(":") or ip.split(".").size()!=4:
		manual_ip()
		report("Enter a valid IPv4 address.")
	elif game.coop.host():
		game.coop.make_code(ip)
		server_menu()
	else:
		toggle_host()
		report("Could not open UDP port 28461.")

func server_menu():
	page("Manage server",pause_game)
	caption("Online  /  Share your code privately" if game.coop.online else game.coop.join_code,21)
	action("Copy join code",copy_code,true)
	action("Players and permissions",players)
	action("Ban list",ban_list)
	action("Stop hosting",toggle_host)
	action("Resume",resume)

func players():
	var net = game.coop
	page("Players",server_menu)
	caption("New players join as Guests.",21)
	for id in net.roles:
		action(net.player_name(id)+("  /  Builder" if net.roles[id] else "  /  Guest"),manage.bind(id))
	action("Refresh",players)
	action("Back",server_menu)

func manage(id):
	var net = game.coop
	if not net.roles.has(id):
		players()
		return
	page(net.player_name(id),players)
	var builder = net.roles[id]
	caption("Builder  /  Can edit" if builder else "Guest  /  Explore only",22)
	action("Make guest" if builder else "Grant builder",func():
		net.set_builder(id,not builder)
		players()
	,true)
	action("Kick",remove_player.bind(id,false))
	action("Ban from workshop",remove_player.bind(id,true))
	action("Back",players)

func remove_player(id,ban):
	var ok = game.coop.remove_player(id,ban)
	players()
	if not ok:
		report("Player left or ban could not be saved.")

func ban_list():
	page("Ban list",server_menu)
	var net = game.coop
	var list = ItemList.new()
	list.custom_minimum_size = Vector2(410,148)
	column.add_child(list)
	if net.bans.has_section(game.save_path):
		for ip in net.bans.get_section_keys(game.save_path):
			list.add_item(ip)
	action("Unban selected",func():
		if list.get_selected_items().is_empty():
			return
		if net.unban(list.get_item_text(list.get_selected_items()[0])):
			ban_list()
		else:
			report("Could not update bans.")
	)
	action("Back",server_menu)

func copy_code():
	DisplayServer.clipboard_set(game.coop.join_code)
	report("Code copied. Share privately, then resume.")

func join_friend():
	page("Join friend",home)
	caption("Paste the host's join code.",21)
	var invite = LineEdit.new()
	invite.placeholder_text = "Join code"
	invite.max_length = 96
	column.add_child(invite)
	invite.grab_focus()
	invite.text_submitted.connect(connect_friend)
	action("Join",func(): connect_friend(invite.text),true)
	action("Back",home)

func connect_friend(value):
	if not game.coop.join(value.strip_edges()):
		report("Check the join code and try again.")
		return
	page("Connecting...",cancel_join)
	action("Cancel",cancel_join)

func cancel_join():
	game.coop.stop()
	join_friend()

func leave_friend():
	game.coop.stop()
	get_tree().reload_current_scene()

func disconnected():
	game.build.clear_tape()
	game.build.cancel()
	game.world.restore([{},[],1,{}])
	show()
	home()
	join_friend()
	report("Disconnected. Check the code and host.")
