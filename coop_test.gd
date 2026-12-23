extends SceneTree

func _initialize():
	run.call_deferred()

# Pass "ws" after the role to test the online transport on loopback.
func start_host(net):
	if not OS.get_cmdline_user_args().has("ws"):
		return net.host("127.0.0.1")
	var socket = net.socket_peer()
	if socket.create_server(net.PORT,"127.0.0.1")!=OK:
		return false
	net.online = true
	return net.activate_host(socket)

func connect_guest(game,invite):
	if not OS.get_cmdline_user_args().has("ws"):
		game.menu.connect_friend(invite)
		return
	var net = game.coop
	var socket = net.socket_peer()
	if socket.create_client("ws://127.0.0.1:"+str(net.PORT))!=OK:
		quit(1)
		return
	net.code = "bad invite" if OS.get_cmdline_user_args()[0]=="wrong" else "0123456789abcdef01234567"
	net.online = true
	net.guest = true
	game.multiplayer.multiplayer_peer = socket

func run():
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var mode = OS.get_cmdline_user_args()[0]
	var net = game.coop
	var world = game.world
	net.ban_path = "user://coop-test-"+str(OS.get_process_id())+".cfg"
	net.code = "0123456789abcdef01234567"
	var invite = net.make_code("127.0.0.1")
	if mode=="host":
		game.save_path = "user://offcut-test permissions.save"
		game.autosave.stop()
		game.menu.resume()
		world.insert("plank",[preload("res://geometry.gd").box(Vector3(1,.2,1),Vector3(5,3,0))])
		if not start_host(net):
			quit(1)
			return
		net.code = "0123456789abcdef01234567"
	else:
		connect_guest(game,invite if mode!="wrong" else invite.left(8)+"A".repeat(14))
	var saw_walk = false
	var saw_stop = false
	var sent = false
	var checked = false
	var ticks = 0
	var banned_key = ""
	for i in 900:
		await physics_frame
		if mode=="wrong" and not net.guest and net.avatars.is_empty() and world.data.is_empty() and game.menu.message.visible:
			print("Invalid invite rejected before snapshot")
			quit(0)
			return
		if mode=="host":
			if net.roles.size()==2 and not sent:
				ticks += 1
				if ticks<=24:
					game.player.position.z -= .075
				if ticks==45:
					if world.data.size()!=1:
						break
					print("Guest edits blocked on host")
					net.set_builder(net.roles.keys()[0],true)
					sent = true
			if sent and world.data.size()==2 and not checked:
				world.toggle_anchor(2)
				checked = true
				ticks = 0
			if checked:
				ticks += 1
				if ticks==35 and net.roles.size()==2:
					var id = net.roles.keys()[0]
					var ip = net.peer_ip(id)
					banned_key = ip
					net.set_builder(id,false)
					if not net.remove_player(id,true):
						break
					var saved = ConfigFile.new()
					if saved.load(net.ban_path)!=OK or not saved.has_section_key(game.save_path,ip):
						break
					if not net.remove_player(net.roles.keys()[0],false):
						break
				if ticks==145:
					if not net.unban(banned_key):
						break
					DirAccess.remove_absolute(net.ban_path)
					print("Revoked, banned, persisted, unbanned and kicked")
				if ticks>150 and net.avatars.is_empty():
					quit(0)
					return
		elif mode=="client":
			if net.avatars.has(1):
				var host = net.avatars[1]
				if host.visible and absf(host.legs[0].rotation.x)>.2 and host.grounded:
					saw_walk = true
				if saw_walk and host.velocity.length()<.15:
					saw_stop = true
			if net.guest and net.avatars.size()==2 and world.data.size()==1 and world.bodies[1].position.y<.3:
				game.player.cam.rotation.x = -.65
				if not checked:
					checked = true
					net.can_build = true
					net.request("plank",true)
					net.can_build = false
				elif net.can_build and not sent:
					net.request("plank",true)
					sent = true
			if world.anchors.has(2) and game.save_path=="":
				if not ticks:
					print("Shared anchor received as ","Builder" if sent else "Guest")
				ticks += 1
			if ticks>0 and not net.guest:
				connect_guest(game,invite)
				ticks = -1
			elif ticks<0 and not net.guest and world.data.is_empty():
				if not saw_stop:
					print("Missing remote walk or stop")
					quit(1)
					return
				print("Observed host walking and stopping. Ban rejected rejoin")
				quit(0)
				return
	print("Timeout ",mode," ",world.data.size()," ",net.roles," ",net.avatars.size()," ",game.build.note)
	quit(1)
