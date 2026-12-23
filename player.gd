extends CharacterBody3D
var cam = Camera3D.new()
var flying = false
var sensitivity = 1.0
var shape = CollisionShape3D.new()
var support_query = PhysicsShapeQueryParameters3D.new()

func _ready():
	collision_layer = 2
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = .31
	shape.shape.height = 1.8
	shape.position.y = .9
	add_child(shape)
	support_query.shape = shape.shape
	support_query.collision_mask = 1
	support_query.margin = .015
	add_child(cam)
	cam.position.y = 1.62
	cam.rotation.x = -.34
	cam.far = 600
	cam.near = .025
	position = Vector3(0,.03,4)

func look(delta):
	delta *= sensitivity
	rotate_y(-delta.x*.0025)
	cam.rotation.x = clamp(cam.rotation.x-delta.y*.0025,-1.55,1.55)

func move(dt,active):
	var direction = Vector3.ZERO
	if active:
		direction = basis * Vector3(int(Input.is_physical_key_pressed(KEY_D))-int(Input.is_physical_key_pressed(KEY_A)),0,int(Input.is_physical_key_pressed(KEY_S))-int(Input.is_physical_key_pressed(KEY_W)))
		if flying:
			direction.y = int(Input.is_key_pressed(KEY_SPACE))-int(Input.is_key_pressed(KEY_CTRL))
	var speed = 9 if Input.is_key_pressed(KEY_SHIFT) else 4.5
	var y = velocity.y
	velocity = direction.normalized()*speed
	if not flying:
		velocity.y = 7.0 if active and is_on_floor() and Input.is_key_pressed(KEY_SPACE) else y-20*dt
	var approach = velocity
	var previous = shape.global_transform
	move_and_slide()
	# Jolt can leave a sleeping loose piece suspended when its character
	# support moves away. Check the capsule at the position we just vacated.
	if not previous.origin.is_equal_approx(shape.global_position):
		support_query.transform = previous
		for contact in get_world_3d().direct_space_state.intersect_shape(support_query):
			var supported = contact.collider
			if supported is RigidBody3D and not supported.freeze and supported.sleeping:
				supported.sleeping = false
	for i in get_slide_collision_count():
		var hit = get_slide_collision(i)
		var body = hit.get_collider()
		if not body is RigidBody3D or body.freeze or hit.get_normal().y>.7:
			continue
		var push = -hit.get_normal()
		if not flying and push.y<0:
			push = push.slide(Vector3.UP).normalized()
		var offset = hit.get_position()-body.global_position
		var closing = (approach-body.linear_velocity-body.angular_velocity.cross(offset)).dot(push)
		if closing>0:
			var reduced_mass = 75.0*body.mass/(75.0+body.mass)
			body.apply_impulse(push*minf(closing*reduced_mass,1800.0*dt),offset)
	if position.y < -15:
		position = Vector3(0,8,4)
		velocity = Vector3.ZERO

func aim():
	var start = cam.global_position
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start,start-cam.global_basis.z*12,1))

func volume():
	return AABB(position-Vector3(.32,0,.32),Vector3(.64,1.81,.64))
