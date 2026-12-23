extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var net = game.coop
	game.multiplayer.peer_authenticating.connect(func(_id): print("Authenticating ",Time.get_ticks_msec()))
	game.multiplayer.peer_authentication_failed.connect(func(_id): print("Auth failed ",Time.get_ticks_msec()))
	var world = game.world
	var args = OS.get_cmdline_user_args()
	var host = args[0]=="host"
	var path = "user://test-"+args[1]+".tmp"
	var deadline = Time.get_ticks_msec()+60000
	var sent = false
	if host:
		world.insert("plank",[preload("res://geometry.gd").box(Vector3(1,.2,1),Vector3(5,3,0))])
		game.menu.online_host()
		while net.hosting and net.join_code.is_empty():
			await process_frame
		if not net.hosting:
			print("Tunnel unavailable")
			quit(1)
			return
		game.menu.resume()
		print("Tunnel ready")
		await create_timer(2).timeout
		var file = FileAccess.open(path,FileAccess.WRITE)
		file.store_string(net.join_code)
		file.close()
	else:
		while not FileAccess.file_exists(path) and Time.get_ticks_msec()<deadline:
			await create_timer(.25).timeout
		if not FileAccess.file_exists(path):
			quit(1)
			return
		game.menu.connect_friend(FileAccess.get_file_as_string(path))
		DirAccess.remove_absolute(path)
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		if host:
			if net.roles and not sent:
				print("Authenticated over tunnel")
				net.set_builder(net.roles.keys()[0],true)
				sent = true
			if world.data.size()==2:
				print("Remote edit accepted")
				await create_timer(1.2).timeout
				net.stop()
				quit(0)
				return
		elif not net.guest:
			print("Join failed ",Time.get_ticks_msec())
			quit(1)
			return
		elif world.data.size()==1 and net.can_build and not sent:
			game.player.cam.rotation.x = -.65
			net.request("plank",true)
			sent = true
		elif world.data.size()==2:
			print("Received updated workshop through tunnel")
			quit(0)
			return
	print("Test timed out")
	net.stop()
	quit(1)
