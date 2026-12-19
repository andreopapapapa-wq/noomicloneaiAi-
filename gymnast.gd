extends Node3D

const SkinRig = preload("res://skin_rig.gd")

var world
var controls

var assist := true

var pelvis: RigidBody3D
var chest: RigidBody3D
var head: RigidBody3D

var upper_arms := []
var forearms := []
var hands := []

var thighs := []
var shins := []
var feet := []

var parts := []
var muscles := {}

var grips := [null, null]

var initial_hang := false

var ragdoll := false

var regrabs := 0

var landing_timer := 0.0
var jump_cooldown := 0.0
var bounce_cooldown := 0.0

var squat_duration := 0.0
var previous_squat := false

var spawn_origin := Vector3.ZERO

var ground_time := [0.0, 0.0]

var step := 1.0 / 60.0

var rig = null

var visual_defs := []

var part_material: PhysicsMaterial

var blob: MeshInstance3D
var blob_material: StandardMaterial3D

var body_color := Color(
	0.14,
	0.17,
	0.22
)

var accent_color := Color(
	0.06,
	0.85,
	0.75
)


func build(origin: Vector3):

	spawn_origin = origin

	part_material = PhysicsMaterial.new()

	part_material.friction = 0.85
	part_material.bounce = 0.0

	pelvis = make_part(
		"Pelvis",
		Vector3(0, 1.04, 0),
		Vector3(0.25, 0.22, 0.31),
		8.0,
		accent_color
	)

	chest = make_part(
		"Torso",
		Vector3(0, 1.4, 0),
		Vector3(0.27, 0.5, 0.36),
		15.0,
		body_color
	)

	head = make_part(
		"Head",
		Vector3(0, 1.8, 0),
		Vector3(0.27, 0.27, 0.27),
		4.5,
		accent_color,
		true
	)

	make_joint(
		"spine",
		pelvis,
		chest,
		Vector3(0, 1.15, 0),
		-65,
		50
	)

	make_joint(
		"neck",
		chest,
		head,
		Vector3(0, 1.66, 0),
		-45,
		45
	)

	for i in range(2):

		var side = -1.0 if i == 0 else 1.0

		var arm_z = side * 0.235
		var leg_z = side * 0.1

		upper_arms.append(
			make_part(
				"UpperArm" + str(i),
				Vector3(0, 1.775, arm_z),
				Vector3(0.115, 0.31, 0.115),
				2.1,
				body_color
			)
		)

		forearms.append(
			make_part(
				"Forearm" + str(i),
				Vector3(0, 2.065, arm_z),
				Vector3(0.10, 0.27, 0.10),
				1.5,
				body_color
			)
		)

		hands.append(
			make_part(
				"Hand" + str(i),
				Vector3(0, 2.27, arm_z),
				Vector3(0.12, 0.14, 0.12),
				0.7,
				accent_color
			)
		)

		thighs.append(
			make_part(
				"Thigh" + str(i),
				Vector3(0, 0.735, leg_z),
				Vector3(0.15, 0.43, 0.15),
				6.5,
				body_color
			)
		)

		shins.append(
			make_part(
				"Shin" + str(i),
				Vector3(0, 0.305, leg_z),
				Vector3(0.12, 0.43, 0.12),
				3.2,
				body_color
			)
		)

		feet.append(
			make_part(
				"Foot" + str(i),
				Vector3(0.065, 0.065, leg_z),
				Vector3(0.27, 0.13, 0.145),
				1.0,
				accent_color
			)
		)

		make_joint(
			"shoulder" + str(i),
			chest,
			upper_arms[i],
			Vector3(0, 1.62, arm_z),
			-175,
			85
		)

		make_joint(
			"elbow" + str(i),
			upper_arms[i],
			forearms[i],
			Vector3(0, 1.93, arm_z),
			-5,
			150
		)

		make_joint(
			"wrist" + str(i),
			forearms[i],
			hands[i],
			Vector3(0, 2.2, arm_z),
			-50,
			50
		)

		make_joint(
			"hip" + str(i),
			pelvis,
			thighs[i],
			Vector3(0, 0.95, leg_z),
			-55,
			150
		)

		make_joint(
			"knee" + str(i),
			thighs[i],
			shins[i],
			Vector3(0, 0.52, leg_z),
			-155,
			5
		)

		make_joint(
			"ankle" + str(i),
			shins[i],
			feet[i],
			Vector3(0, 0.09, leg_z),
			-45,
			45
		)

	# Внутренние столкновения сегментов отключены
	# для стабильности.

	for a in parts:
		for b in parts:
			if a != b:
				a.add_collision_exception_with(b)

	# Скинованная 3D-модель следует за физическим скелетом.
	# Если модель не загрузилась, рисуем простые блоки.

	rig = SkinRig.new()

	add_child(rig)

	if not rig.setup(self):

		rig.queue_free()

		rig = null

		build_box_visuals()

	if OS.has_feature("mobile"):
		make_blob()


func make_part(
	part_name,
	pos,
	size,
	weight,
	color,
	sphere = false
):

	var body = RigidBody3D.new()

	body.name = part_name

	body.mass = weight

	body.position = spawn_origin + pos

	body.linear_damp_mode = (
		RigidBody3D.DAMP_MODE_REPLACE
	)

	body.angular_damp_mode = (
		RigidBody3D.DAMP_MODE_REPLACE
	)

	body.linear_damp = 0.01
	body.angular_damp = 0.035

	body.can_sleep = false

	# CCD только для крупных частей: на слабых устройствах дорого.

	body.continuous_cd = (
		part_name == "Pelvis"
		or part_name == "Torso"
		or part_name == "Head"
	)

	body.contact_monitor = true
	body.max_contacts_reported = 4

	body.collision_layer = 2
	body.collision_mask = 1

	add_child(body)

	var collider = CollisionShape3D.new()

	var inertia := Vector3.ZERO

	if sphere:

		var radius = size.x * 0.5

		var shape = SphereShape3D.new()

		shape.radius = radius

		collider.shape = shape

		var value = 0.4 * weight * radius * radius

		inertia = Vector3(value, value, value)

	else:

		var shape = BoxShape3D.new()

		shape.size = size

		collider.shape = shape

		inertia = Vector3(
			size.y * size.y + size.z * size.z,
			size.x * size.x + size.z * size.z,
			size.x * size.x + size.y * size.y
		) * (weight / 12.0)

	body.add_child(collider)

	body.set_meta("inertia", inertia)

	body.physics_material_override = part_material

	body.body_entered.connect(
		collision_entered.bind(body)
	)

	visual_defs.append({
		"body": body,
		"size": size,
		"color": color,
		"sphere": sphere
	})

	parts.append(body)

	return body


func build_box_visuals():

	for def in visual_defs:

		var visual = MeshInstance3D.new()

		if def["sphere"]:

			var mesh = SphereMesh.new()

			mesh.radius = def["size"].x * 0.5
			mesh.height = def["size"].y

			visual.mesh = mesh

		else:

			var mesh = BoxMesh.new()

			mesh.size = def["size"]

			visual.mesh = mesh

		var material = StandardMaterial3D.new()

		material.albedo_color = def["color"]
		material.roughness = 0.55

		visual.material_override = material

		def["body"].add_child(visual)


func make_joint(
	id,
	parent_body,
	child_body,
	pos,
	lower,
	upper
):

	var joint = HingeJoint3D.new()

	joint.name = id

	add_child(joint)

	joint.global_position = spawn_origin + pos

	joint.node_a = joint.get_path_to(parent_body)

	joint.node_b = joint.get_path_to(child_body)

	joint.set_flag(
		HingeJoint3D.FLAG_USE_LIMIT,
		true
	)

	joint.set_param(
		HingeJoint3D.PARAM_LIMIT_LOWER,
		deg_to_rad(lower)
	)

	joint.set_param(
		HingeJoint3D.PARAM_LIMIT_UPPER,
		deg_to_rad(upper)
	)

	joint.set_param(
		HingeJoint3D.PARAM_LIMIT_BIAS,
		0.25
	)

	muscles[id] = {
		"parent": parent_body,
		"child": child_body,
		"joint": joint
	}


func inverse_inertia(body, axis):

	var local_axis = body.global_basis.transposed() * axis

	var p = body.get_meta("inertia")

	var value = (
		local_axis.x * local_axis.x * p.x
		+ local_axis.y * local_axis.y * p.y
		+ local_axis.z * local_axis.z * p.z
	)

	return 1.0 / maxf(value, 0.0001)


func muscle(id, target_degrees, strength = 1.0):

	if ragdoll:
		return

	var data = muscles[id]

	var a = data["parent"]
	var b = data["child"]

	var axis = a.global_basis.z.normalized()

	var relative_angle = (
		a.global_basis.x.signed_angle_to(
			b.global_basis.x,
			axis
		)
	)

	var target_angle = deg_to_rad(
		target_degrees
	)

	var error = wrapf(
		target_angle - relative_angle,
		-PI,
		PI
	)

	var relative_speed = (
		b.angular_velocity
		- a.angular_velocity
	).dot(axis)

	var power = strength

	if landing_timer > 0:
		power *= 1.5

	# Пружина и демпфер ограничены инерцией сустава и шагом физики.
	# Иначе лёгкие сегменты (кисти, стопы, предплечья) дрожат и
	# "взрываются" из-за явного интегрирования.

	var relative_inertia = 1.0 / (
		inverse_inertia(a, axis) + inverse_inertia(b, axis)
	)

	var spring = minf(
		90.0 * power,
		relative_inertia / (step * step)
	)

	var damping = minf(
		5.5 * power,
		0.9 * relative_inertia / step
	)

	var torque = (
		error * spring
		- relative_speed * damping
	)

	torque = clampf(
		torque,
		-135.0 * power,
		135.0 * power
	)

	b.apply_torque(axis * torque)

	a.apply_torque(-axis * torque)


func _physics_process(delta):

	if pelvis == null:
		return

	step = delta

	landing_timer = maxf(
		landing_timer - delta,
		0
	)

	jump_cooldown = maxf(
		jump_cooldown - delta,
		0
	)

	bounce_cooldown = maxf(
		bounce_cooldown - delta,
		0
	)

	check_ground()

	apply_water()

	update_blob()

	if ragdoll:
		return

	handle_grab()

	update_pose()

	handle_jump(delta)

	handle_movement()

	if assist:

		handle_tricks()

		balance()


func make_blob():

	var mesh := PlaneMesh.new()

	mesh.size = Vector2(1.3, 1.3)

	var gradient := Gradient.new()

	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))

	var texture := GradientTexture2D.new()

	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64

	blob_material = StandardMaterial3D.new()

	blob_material.shading_mode = (
		BaseMaterial3D.SHADING_MODE_UNSHADED
	)

	blob_material.transparency = (
		BaseMaterial3D.TRANSPARENCY_ALPHA
	)

	blob_material.albedo_texture = texture

	blob_material.albedo_color = Color(0, 0, 0, 0.55)

	blob = MeshInstance3D.new()

	blob.mesh = mesh

	blob.material_override = blob_material

	blob.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)

	blob.top_level = true

	add_child(blob)


func update_blob():

	if blob == null:
		return

	var from = pelvis.global_position

	var query = PhysicsRayQueryParameters3D.create(
		from,
		from + Vector3.DOWN * 14.0,
		1
	)

	var hit = (
		get_world_3d().direct_space_state.intersect_ray(query)
	)

	if hit.is_empty():

		blob.visible = false

		return

	blob.visible = true

	var height = from.y - hit["position"].y

	blob.global_position = hit["position"] + Vector3(0, 0.02, 0)

	var blob_scale = clampf(1.0 + height * 0.06, 1.0, 2.0)

	blob.scale = Vector3(blob_scale, 1.0, blob_scale)

	blob_material.albedo_color = Color(
		0,
		0,
		0,
		clampf(0.6 - height * 0.05, 0.1, 0.6)
	)


func update_pose():

	var spine = 0.0
	var hip = 0.0
	var knee = 0.0

	var shoulder = (
		0.0 if hanging() else -165.0
	)

	var elbow = 5.0
	var ankle = 0.0
	var neck = 0.0

	if controls.held("ARCH"):

		spine = 35
		hip = -35
		knee = -12
		shoulder = 20
		neck = 15

	if controls.held("PIKE"):

		spine = -32
		hip = 105
		knee = -3

		if !hanging():
			shoulder = -100

	if controls.held("TUCK"):

		spine = -45
		hip = 125
		knee = -140
		neck = -25

		if !hanging():

			shoulder = -130
			elbow = 95

	if controls.held("SQUAT"):

		spine = -22
		hip = 65
		knee = -105
		ankle = 35

		if !hanging():

			shoulder = -90
			elbow = 10

	if controls.held("LAYOUT"):

		spine = 0
		hip = 0
		knee = 0
		shoulder = 0
		elbow = 0
		ankle = 0

	if controls.held("GRAB") and !hanging():

		shoulder = 0
		elbow = 0

	muscle("spine", spine, 2.2)

	muscle("neck", neck, 0.25)

	var kick = controls.held("KICK")

	for i in range(2):

		var suffix = str(i)

		var leg_angle = hip

		if kick:

			leg_angle = 120 if i == 0 else -40

		muscle(
			"hip" + suffix,
			leg_angle,
			1.8
		)

		muscle(
			"knee" + suffix,
			0 if kick else knee,
			1.2
		)

		muscle(
			"ankle" + suffix,
			ankle,
			0.35
		)

		muscle(
			"shoulder" + suffix,
			shoulder,
			1.2
		)

		muscle(
			"elbow" + suffix,
			elbow,
			0.5
		)

		muscle(
			"wrist" + suffix,
			0,
			0.10
		)


func start_hanging(bar):

	initial_hang = true

	attach_hand(0, bar)
	attach_hand(1, bar)

	regrabs = 0


func hanging():

	return grips[0] != null or grips[1] != null


func handle_grab():

	if initial_hang:

		if controls.held("GRAB"):
			initial_hang = false
		else:
			return

	if !controls.held("GRAB"):

		release_hands()

		return

	for i in range(2):

		if grips[i] != null:
			continue

		var bar = world.find_bar(
			hands[i].global_position,
			0.22
		)

		if bar != null:

			if !hanging():
				regrabs += 1

			attach_hand(i, bar)


func attach_hand(index, bar):

	var joint = HingeJoint3D.new()

	add_child(joint)

	var point = bar.global_position

	point.z = clampf(
		hands[index].global_position.z,
		point.z - 1.35,
		point.z + 1.35
	)

	joint.global_position = point

	joint.node_a = joint.get_path_to(
		hands[index]
	)

	joint.node_b = joint.get_path_to(bar)

	joint.set_flag(
		HingeJoint3D.FLAG_USE_LIMIT,
		false
	)

	joint.set_flag(
		HingeJoint3D.FLAG_ENABLE_MOTOR,
		false
	)

	grips[index] = joint


func release_hands():

	for i in range(2):

		if grips[i] != null:

			grips[i].free()

			grips[i] = null


func check_ground():

	for i in range(2):

		ground_time[i] = 0.0

		for body in feet[i].get_colliding_bodies():

			if body.is_in_group("ground"):

				ground_time[i] = 1.0

				break


func grounded():

	return (
		ground_time[0] > 0
		or ground_time[1] > 0
	)


func handle_jump(delta):

	var squat = controls.held("SQUAT")

	if squat and grounded() and !hanging():

		squat_duration = minf(
			squat_duration + delta,
			0.8
		)

		if (
			ground_time[0] > 0
			and ground_time[1] > 0
			and chest.global_basis.y.dot(Vector3.UP) > 0.72
			and abs(pelvis.linear_velocity.y) < 2.0
		):

			landing_timer = 0.3

	if (
		previous_squat
		and !squat
		and grounded()
		and !hanging()
		and squat_duration > 0.12
		and jump_cooldown <= 0
	):

		var speed = lerpf(
			3.5,
			6.8,
			squat_duration / 0.8
		)

		for body in parts:

			body.apply_central_impulse(
				Vector3.UP * speed * body.mass
			)

		jump_cooldown = 0.4

		landing_timer = 0

	if !squat:
		squat_duration = 0

	previous_squat = squat


func handle_movement():

	if !grounded() or hanging():
		return

	var direction = 0.0

	if controls.held("LEFT"):
		direction -= 1

	if controls.held("RIGHT"):
		direction += 1

	if abs(pelvis.linear_velocity.x) < 5:

		pelvis.apply_central_force(
			Vector3.RIGHT * direction * 170
		)


func balance():

	if !grounded() or hanging():
		return

	if chest.global_basis.y.dot(Vector3.UP) < 0.45:
		return

	var axis = chest.global_basis.y.cross(
		Vector3.UP
	)

	var torque = (
		axis * 170.0
		- chest.angular_velocity * 15.0
	)

	if controls.held("SQUAT"):

		torque *= 0.45

	chest.apply_torque(
		torque.limit_length(140.0)
	)


func handle_tricks():

	if hanging():
		return

	var flip = 0.0
	var twist = 0.0

	if controls.held("FLIP-"):
		flip += 1

	if controls.held("FLIP+"):
		flip -= 1

	if controls.held("TWIST-"):
		twist -= 1

	if controls.held("TWIST+"):
		twist += 1

	if abs(pelvis.angular_velocity.z) < 15:

		pelvis.apply_torque(
			Vector3.BACK * flip * 85
		)

		chest.apply_torque(
			Vector3.BACK * flip * 85
		)

	if abs(
		chest.angular_velocity.dot(
			chest.global_basis.y
		)
	) < 12:

		chest.apply_torque(
			chest.global_basis.y * twist * 35
		)

		pelvis.apply_torque(
			pelvis.global_basis.y * twist * 25
		)


func collision_entered(other, part):

	if other.is_in_group("trampoline"):

		if (
			bounce_cooldown <= 0
			and pelvis.linear_velocity.y < 1.5
		):

			bounce_cooldown = 0.4

			var speed = clampf(
				-pelvis.linear_velocity.y * 0.8 + 4.5,
				5.5,
				11.5
			)

			for body in parts:

				var change = maxf(
					speed - body.linear_velocity.y,
					0
				)

				body.apply_central_impulse(
					Vector3.UP * change * body.mass
				)

		return

	if part == head:

		if part.linear_velocity.length() > 3.5:

			fall.call_deferred()

	if part == chest:

		if (
			part.linear_velocity.length() > 4.5
			and chest.global_basis.y.dot(Vector3.UP) < 0.55
		):

			fall.call_deferred()


func fall():

	if ragdoll:
		return

	ragdoll = true

	release_hands()


func apply_water():

	if !world.has_water:
		return

	for body in parts:

		var pos = body.global_position

		if (
			pos.x < 2
			or pos.x > 32
			or abs(pos.z) > 6
		):
			continue

		var depth = world.water_height - pos.y

		if depth <= 0:
			continue

		var immersion = clampf(
			depth / 0.35,
			0,
			1
		)

		body.apply_central_force(
			Vector3.UP
			* 10.7
			* body.mass
			* immersion
		)

		body.apply_central_force(
			-body.linear_velocity
			* 3.5
			* body.mass
			* immersion
		)

		body.apply_torque(
			-body.angular_velocity
			* 0.15
			* immersion
		)
