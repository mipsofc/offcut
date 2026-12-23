extends Node3D

const PORT = 28461
signal tunnel_ready
signal tunnel_failed
var tunnel_pid = -1
var ssh = {}
var output = ""
var tunnel_log = ""
var tunnel_deadline = 0
var tunnel_poll = 0.0
var lookup = IP.RESOLVER_INVALID_ID
var online = false
var player_keys = {}
var hosting = false
var guest = false
var roles = {}
var can_build = false
var challenges = {}
var bans = ConfigFile.new()
var ban_path = "user://workshop-bans.cfg"
var join_code = ""
var avatars = {}
const PLAYER_INTERVAL = 1.0/30.0
const MOTION_INTERVAL = 1.0/20.0
var motion_elapsed = 0.0
var last_motion = {}
var motion_age = 0.0
var last_location = []
var location_age = 0.0
var repeat_location = false
var code = ""
var crypto = Crypto.new()
var nonce = PackedByteArray()
var epoch = -1
var baseline = {}
var elapsed = 0.0
const Avatar = preload("res://avatar.gd")

var proxy
var tool
@onready var game = get_parent()
@onready var world = game.world

func _ready():
	process_mode = PROCESS_MODE_ALWAYS
	multiplayer.auth_callback = authenticate
	multiplayer.auth_timeout = 25.0
	multiplayer.peer_authenticating.connect(begin_auth)
	multiplayer.peer_authentication_failed.connect(auth_failed)
	multiplayer.peer_connected.connect(connected)
	multiplayer.peer_disconnected.connect(departed)
	multiplayer.connection_failed.connect(failed)
	multiplayer.server_disconnected.connect(failed)

# Both peers prove knowledge of the invite before any workshop RPCs.
func begin_auth(id):
	if online:
		multiplayer.multiplayer_peer.get_peer(id).set_no_delay(true)
	nonce = crypto.generate_random_bytes(32)
	if hosting:
		if not online and bans.has_section_key(game.save_path,peer_ip(id)):
			multiplayer.disconnect_peer(id)
			return
		challenges[id] = nonce
		multiplayer.send_auth(id,nonce)

func proof(role,challenge):
	return crypto.hmac_digest(HashingContext.HASH_SHA256,code.to_utf8_buffer(),role.to_utf8_buffer()+challenge)

func authenticate(id:int,data:PackedByteArray):
	if hosting and data.size()==64 and challenges.has(id) and roles.size()<3:
		var challenge = challenges[id]+data.slice(0,32)
		if crypto.constant_time_compare(data.slice(32),proof("guest",challenge)):
			if online:
				var key = "Player-"+data.slice(0,16).hex_encode()
				if bans.has_section_key(game.save_path,key):
					multiplayer.disconnect_peer(id)
					return
				player_keys[id] = key
			multiplayer.send_auth(id,proof("host",challenge))
			multiplayer.complete_auth(id)
			return
	elif guest and data.size()==32:
		if nonce.size()==32:
			var client_nonce = install_id()+nonce.slice(16) if online else nonce
			nonce = data+client_nonce
			multiplayer.send_auth(id,client_nonce+proof("guest",nonce))
			return
		if crypto.constant_time_compare(data,proof("host",nonce)):
			multiplayer.complete_auth(id)
			return
	multiplayer.disconnect_peer(id)

func auth_failed(_id):
	player_keys.erase(_id)
	challenges.erase(_id)
	if guest:
		failed()

func install_id():
	var path = "user://online-player.id"
	var value = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	if value.size()!=16:
		value = crypto.generate_random_bytes(16)
		var file = FileAccess.open(path,FileAccess.WRITE)
		if file:
			file.store_buffer(value)
	return value

func socket_peer():
	var peer = WebSocketMultiplayerPeer.new()
	peer.inbound_buffer_size = 8388608
	peer.outbound_buffer_size = 8388608
	peer.handshake_timeout = 45.0
	peer.handshake_headers = PackedStringArray(["User-Agent: Offcut/1.0"])
	return peer

func start_tunnel(use_ssh=true):
	if guest or hosting:
		return false
	var exe = ProjectSettings.globalize_path("res://.runtime/cloudflared.exe")
	if not use_ssh and not FileAccess.file_exists(exe):
		return false
	var peer = socket_peer()
	var port = randi_range(49152,65535)
	if peer.create_server(port,"127.0.0.1")!=OK:
		return false
	if use_ssh:
		var client = OS.get_environment("SystemRoot").path_join("System32/OpenSSH/ssh.exe")
		var known = ProjectSettings.globalize_path("user://offcut_known_hosts")
		ssh = OS.execute_with_pipe(client,["-F","NUL","-T","-o","BatchMode=yes","-o","IdentityAgent=none","-o","IdentityFile=none","-o","StrictHostKeyChecking=accept-new","-o",'UserKnownHostsFile="'+known+'"',"-o","ConnectTimeout=10","-o","ServerAliveInterval=20","-o","ExitOnForwardFailure=yes","-R","80:127.0.0.1:"+str(port),"nokey@localhost.run"],false)
		if ssh.is_empty():
			peer.close()
			return false
		tunnel_pid = ssh.pid
		tunnel_poll = .3
		tunnel_deadline = Time.get_ticks_msec()+30000
		online = true
		return activate_host(peer)
	tunnel_log = ProjectSettings.globalize_path("user://tunnel-"+crypto.generate_random_bytes(8).hex_encode()+".log")
	tunnel_pid = OS.create_process(exe,["tunnel","--no-autoupdate","--logfile",tunnel_log,"--url","http://127.0.0.1:"+str(port)],false)
	if tunnel_pid<=0:
		peer.close()
		return false
	tunnel_poll = 6.0
	tunnel_deadline = Time.get_ticks_msec()+150000
	online = true
	return activate_host(peer)

func poll_tunnel():
	if not OS.is_process_running(tunnel_pid) or (join_code.is_empty() and Time.get_ticks_msec()>tunnel_deadline):
		stop()
		tunnel_failed.emit()
		return
	if not ssh.is_empty():
		ssh.stderr.get_buffer(8192)
		var chunk = ssh.stdio.get_buffer(8192)
		if not chunk.is_empty():
			output = (output+chunk.get_string_from_ascii()).right(16384)
			var url = RegEx.create_from_string("https://([a-z0-9-]+)[.]app[.]lhr[.]life").search(output)
			if url:
				output = ""
				var first = join_code.is_empty()
				join_code = "L"+url.get_string(1)+"."+Marshalls.raw_to_base64(code.hex_decode()).replace("+","-").replace("/","_")
				if first:
					tunnel_ready.emit()
		return
	if not join_code.is_empty() or not FileAccess.file_exists(tunnel_log):
		return
	var log_text = FileAccess.get_file_as_string(tunnel_log)
	if not log_text.contains("Registered tunnel connection"):
		return
	var match_url = RegEx.create_from_string("https://([a-z0-9-]+)[.]trycloudflare[.]com").search(log_text)
	if match_url:
		if lookup==IP.RESOLVER_INVALID_ID:
			lookup = IP.resolve_hostname_queue_item(match_url.get_string(1)+".trycloudflare.com")
			tunnel_poll = 2.0
			return
		var status = IP.get_resolve_item_status(lookup)
		if status==IP.RESOLVER_STATUS_WAITING:
			return
		IP.erase_resolve_item(lookup)
		lookup = IP.RESOLVER_INVALID_ID
		if status!=IP.RESOLVER_STATUS_DONE:
			return
		join_code = match_url.get_string(1)+"."+Marshalls.raw_to_base64(code.hex_decode()).replace("+","-").replace("/","_")
		tunnel_ready.emit()

func host(ip="*"):
	if guest or hosting:
		return false
	var peer = ENetMultiplayerPeer.new()
	peer.set_bind_ip(ip)
	if peer.create_server(PORT,3)!=OK:
		return false
	return activate_host(peer)

func activate_host(peer):
	code = crypto.generate_random_bytes(12).hex_encode()
	bans.load(ban_path)
	hosting = true
	multiplayer.multiplayer_peer = peer
	proxy = preload("res://player.gd").new()
	proxy.collision_layer = 0
	proxy.collision_mask = 0
	add_child(proxy)
	tool = preload("res://builder.gd").new()
	tool.world = world
	tool.player = proxy
	add_child(tool)
	tool.hide()
	return true

func make_code(ip):
	var bytes = PackedByteArray()
	for part in ip.split("."):
		bytes.append(int(part))
	bytes.append_array(code.hex_decode())
	join_code = Marshalls.raw_to_base64(bytes).trim_suffix("==").replace("+","-").replace("/","_")
	return join_code

func join(value):
	if guest or hosting:
		return false
	var parts = RegEx.create_from_string("^(L?[a-z0-9-]{1,63})[.]([a-zA-Z0-9_-]{16})$").search(value)
	if parts:
		var socket = socket_peer()
		var prefix = parts.get_string(1)
		var address = prefix.substr(1)+".app.lhr.life" if prefix.begins_with("L") else prefix+".trycloudflare.com"
		if socket.create_client("wss://"+address)!=OK:
			return false
		code = Marshalls.base64_to_raw(parts.get_string(2).replace("-","+").replace("_","/")).hex_encode()
		online = true
		guest = true
		multiplayer.multiplayer_peer = socket
		return true
	if value.length()!=22 or not value.right(1) in ["A","Q","g","w"]:
		return false
	var bytes = Marshalls.base64_to_raw(value.replace("-","+").replace("_","/")+"==")
	if bytes.size()!=16:
		return false
	var ip = "%d.%d.%d.%d" % [bytes[0],bytes[1],bytes[2],bytes[3]]
	var invite = bytes.slice(4).hex_encode()
	if not ip.is_valid_ip_address() or ip.contains(":") or guest or hosting:
		return false
	if invite.length()!=24 or not invite.is_valid_hex_number(false):
		return false
	var peer = ENetMultiplayerPeer.new()
	if peer.create_client(ip,PORT)!=OK:
		return false
	code = invite.to_lower()
	guest = true
	multiplayer.multiplayer_peer = peer
	return true

func stop():
	if lookup!=IP.RESOLVER_INVALID_ID:
		IP.erase_resolve_item(lookup)
		lookup = IP.RESOLVER_INVALID_ID
	if tunnel_pid>0:
		if OS.is_process_running(tunnel_pid):
			OS.kill(tunnel_pid)
		tunnel_pid = -1
		ssh.clear()
		output = ""
		if FileAccess.file_exists(tunnel_log):
			var previous_log = tunnel_log
			if DirAccess.remove_absolute(previous_log)!=OK and is_inside_tree():
				get_tree().create_timer(1.0).timeout.connect(func(): DirAccess.remove_absolute(previous_log))
	online = false
	player_keys.clear()
	code = ""
	hosting = false
	guest = false
	roles.clear()
	challenges.clear()
	can_build = false
	join_code = ""
	for id in avatars.keys():
		departed(id)
	epoch = -1
	last_motion.clear()
	baseline.clear()
	multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if is_instance_valid(tool):
		tool.queue_free()
		proxy.queue_free()

func _exit_tree():
	multiplayer.auth_callback = Callable()
	if guest or hosting:
		stop()

func failed():
	if guest:
		guest = false
		stop.call_deferred()
		game.menu.disconnected.call_deferred()

func peer_ip(id):
	if online:
		return player_keys.get(id,"")
	return multiplayer.multiplayer_peer.get_peer(id).get_remote_address().trim_prefix("::ffff:")

func set_builder(id,enabled):
	if hosting and roles.has(id):
		roles[id] = enabled
		permission.rpc_id(id,enabled)

@rpc("authority","reliable")
func permission(enabled:bool):
	can_build = enabled
	game.build.cancel()
	game.build.say("Builder access granted" if enabled else "Guest / exploring only")

func remove_player(id,ban):
	if not hosting or not roles.has(id):
		return false
	if ban:
		var ip = peer_ip(id)
		bans.set_value(game.save_path,ip,true)
		if bans.save(ban_path)!=OK:
			bans.erase_section_key(game.save_path,ip)
			return false
	multiplayer.disconnect_peer(id)
	# A host-initiated disconnect can skip the peer_disconnected signal.
	if roles.has(id):
		departed(id)
	return true

func unban(ip):
	if not hosting or not bans.has_section_key(game.save_path,ip):
		return false
	bans.erase_section_key(game.save_path,ip)
	if bans.save(ban_path)!=OK:
		bans.set_value(game.save_path,ip,true)
		return false
	return true

func player_name(id):
	return "Host" if id==1 else "Player "+str(id)

func departed(id):
	player_keys.erase(id)
	roles.erase(id)
	challenges.erase(id)
	if avatars.has(id):
		avatars[id].queue_free()
		avatars.erase(id)
	if hosting:
		game.build.say(player_name(id)+" left")

func connected(id):
	last_location.clear()
	var model = Avatar.new()
	add_child(model)
	avatars[id] = model
	var label = Label3D.new()
	label.text = player_name(id)
	label.position.y = 2.12
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 32
	model.add_child(label)
	if hosting:
		challenges.erase(id)
		roles[id] = false
		game.build.say(player_name(id)+" joined")
		send_world()

func send_world():
	world.sync_motion()
	epoch = world.edits
	last_motion.clear()
	motion_age = 0.0
	baseline.clear()
	for id in world.bodies:
		var body = world.bodies[id]
		if body.get_meta("members")[0]==id:
			baseline[id] = body.transform.affine_inverse()
	snapshot.rpc(epoch,world.state(),game.player.position)

@rpc("authority","reliable")
func snapshot(version:int,state:Array,spawn:Vector3):
	if not guest:
		return
	var first = epoch<0
	epoch = version
	game.build.highlight(0)
	world.restore(state)
	baseline.clear()
	for id in world.bodies:
		world.bodies[id].freeze = true
		baseline[id] = world.bodies[id].transform
	if not world.data.has(game.build.mark):
		game.build.mark = 0
	if first:
		game.player.position = spawn+Vector3(1.5,.2,0)
		game.menu.resume()
		game.build.say("Joined as Guest")

func _process(dt):
	if tunnel_pid>0:
		tunnel_poll -= dt
		if tunnel_poll<=0:
			tunnel_poll = .4
			poll_tunnel()
	if avatars.is_empty():
		return
	for id in avatars:
		avatars[id].advance(dt)
	elapsed += dt
	location_age += dt
	if elapsed>=PLAYER_INTERVAL:
		elapsed = fmod(elapsed,PLAYER_INTERVAL)
		var player = game.player
		var grounded = player.is_on_floor() and not player.flying
		var state = [player.position,player.rotation.y,grounded]
		var changed = state!=last_location
		# Repeat the final position so receivers can detect a stop, then idle.
		if changed or repeat_location or location_age>=.25:
			location.rpc(player.position,player.rotation.y,grounded)
			repeat_location = changed
			last_location = state
			location_age = 0.0
	if not hosting:
		return
	motion_elapsed += dt
	motion_age += dt
	if motion_elapsed<MOTION_INTERVAL:
		return
	motion_elapsed = fmod(motion_elapsed,MOTION_INTERVAL)
	if epoch!=world.edits:
		send_world()
		return
	# The guest rebuilds each body in world axes. Send motion relative to
	# that snapshot so already rotated structures don't rotate twice.
	var changes = {}
	for id in baseline:
		var delta_pose = world.bodies[id].transform*baseline[id]
		if not delta_pose.is_equal_approx(Transform3D.IDENTITY):
			changes[id] = delta_pose
	# WebSockets deliver in order. Periodically repair lost final poses on ENet.
	if changes!=last_motion or (not online and motion_age>=.5):
		motion.rpc(epoch,changes)
		last_motion = changes
		motion_age = 0.0

@rpc("any_peer","call_remote","unreliable_ordered",1)
func location(pos:Vector3,yaw:float,grounded:bool):
	var id = multiplayer.get_remote_sender_id()
	if not avatars.has(id) or not pos.is_finite() or not is_finite(yaw):
		return
	avatars[id].receive_pose(pos,yaw,grounded)

@rpc("authority","call_remote","unreliable_ordered",2)
func motion(version:int,changes:Dictionary):
	if guest and version==epoch:
		for id in baseline:
			var body = world.bodies[id]
			if body.get_meta("members")[0]==id:
				body.transform = changes.get(id,Transform3D.IDENTITY)*baseline[id]
		world.sync_motion()

func request(kind,pressed):
	var b = game.build
	if kind=="tape":
		b.act(kind,pressed)
		return
	if not can_build:
		if pressed:
			b.say("Guest / ask host for Builder access")
		return
	if kind in ["hand","welder"]:
		if pressed:
			b.say("Host only")
		return
	if kind=="concrete" and pressed:
		b.act(kind,true)
		return
	if not pressed and (kind!="concrete" or b.start==null):
		return
	b.preview("hand" if kind in ["anchor","toggle"] else kind)
	if kind in ["cement","wire"]:
		if not b.mark or b.method!=kind:
			b.act(kind,true)
			return
	edit.rpc_id(1,epoch,kind,game.player.position,game.player.rotation.y,game.player.cam.rotation.x,b.grid,b.degrees(),b.blade,b.start,b.height,b.target,b.mark)
	b.cancel()

@rpc("authority","reliable")
func notice(message:String):
	game.build.say(message)

@rpc("any_peer","reliable")
func edit(version:int,kind:String,pos:Vector3,yaw:float,pitch:float,grid:int,angles:Vector3,blade:float,start,height:float,target:int,mark:int):
	var friend_id = multiplayer.get_remote_sender_id()
	if not hosting or not roles.get(friend_id,false):
		return
	if get_tree().paused or game.build.held or game.build.welding:
		notice.rpc_id(friend_id,"Host busy / try again")
		return
	if version!=world.edits:
		notice.rpc_id(friend_id,"Workshop changed / try again")
		return
	if kind not in ["anchor","toggle"] and (not world.catalog.has(kind) or kind in ["hand","welder"]):
		return
	if not pos.is_finite() or pos.length()>10000 or not angles.is_finite() or not Vector3(yaw,pitch,blade).is_finite():
		return
	if grid<0 or grid>=tool.GRIDS.size() or not (height>=.05 and height<=10):
		return
	if kind=="concrete":
		if not start is Vector3 or not start.is_finite() or start.distance_to(pos)>40:
			return
	elif start!=null:
		return
	# Recompute geometry and collisions on the host from the guest's aim.
	proxy.position = pos
	proxy.rotation.y = yaw
	proxy.cam.rotation.x = pitch
	tool.cancel()
	tool.grid = grid
	tool.angles = angles
	tool.snapping = false
	tool.blade = blade
	tool.start = start
	tool.height = height
	tool.note = ""
	tool.preview("hand" if kind in ["anchor","toggle"] else kind)
	if target!=tool.target:
		notice.rpc_id(friend_id,"Target moved / try again")
	elif kind=="anchor":
		if target:
			notice.rpc_id(friend_id,"Anchored" if world.toggle_anchor(target) else "Released")
	elif kind=="wire":
		notice.rpc_id(friend_id,world.circuit.connect_devices(world,mark,target))
	elif kind=="cement":
		var method = kind
		if world.data.has(mark) and target and world.join(method,mark,target,tool.point):
			notice.rpc_id(friend_id,"Joined")
		else:
			notice.rpc_id(friend_id,"Choose touching pieces")
	elif tool.parts and not world.valid(tool.parts,game.player.volume()):
		notice.rpc_id(friend_id,"No clearance")
	else:
		tool.act(kind,kind!="concrete")
		if tool.note:
			notice.rpc_id(friend_id,tool.note)
	tool.cancel()
