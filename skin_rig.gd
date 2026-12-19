extends Node3D
# Skinned Mixamo model that follows the physics ragdoll.
# No AnimationPlayer: every frame the bones are rotated to match the rigid
# bodies, and the fingers get a procedural "grip" animation.

const MODEL_PATH := "res://gymnast.glb"
const MODEL_SCALE := 1.125

var ok := false
var gym
var skeleton: Skeleton3D
var model: Node3D

var entries := []
var targets := []

var hips_index := -1
var hips_local := Vector3.ZERO

var fingers := [[], []]
var grip := [0.25, 0.25]
var grip_applied := [-1.0, -1.0]

var suit_color := Color(0.14, 0.17, 0.22)
var pack_color := Color(0.06, 0.85, 0.75)


func setup(g) -> bool:

	gym = g

	if not ResourceLoader.exists(MODEL_PATH):
		return false

	var packed = load(MODEL_PATH)

	if not (packed is PackedScene):
		return false

	model = packed.instantiate() as Node3D

	if model == null:
		return false

	add_child(model)

	for player in model.find_children("*", "AnimationPlayer", true, false):
		player.queue_free()

	var found = model.find_children("*", "Skeleton3D", true, false)

	if found.is_empty():
		return false

	skeleton = found[0]

	var map := {}

	for i in range(skeleton.get_bone_count()):
		map[short_name(skeleton.get_bone_name(i))] = i

	var needed := [
		"Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"
	]

	for side in ["Left", "Right"]:
		for part in [
			"Shoulder", "Arm", "ForeArm", "Hand",
			"UpLeg", "Leg", "Foot", "ToeBase"
		]:
			needed.append(side + part)

	for n in needed:
		if not map.has(n):
			push_warning("SkinRig: bone not found: " + n)
			return false

	# Orientation: facing +X, the character's left side is index 0 (-Z).

	model.transform = Transform3D.IDENTITY

	var sk_xf: Transform3D = skeleton.global_transform

	var left_pos: Vector3 = sk_xf * skeleton.get_bone_global_rest(
		map["LeftUpLeg"]
	).origin

	var right_pos: Vector3 = sk_xf * skeleton.get_bone_global_rest(
		map["RightUpLeg"]
	).origin

	var side_vec := left_pos - right_pos
	side_vec.y = 0.0

	if side_vec.length() < 0.001:
		return false

	var forward := side_vec.cross(Vector3.UP).normalized()

	var yaw := atan2(forward.z, forward.x)

	var yaw_basis := Basis(Vector3.UP, yaw)

	var left_z: float = (yaw_basis * left_pos).z
	var right_z: float = (yaw_basis * right_pos).z

	var left_is_first := left_z < right_z

	model.transform = Transform3D(
		yaw_basis.scaled(Vector3.ONE * MODEL_SCALE),
		gym.spawn_origin
	)

	var sides := []

	if left_is_first:
		sides = ["Left", "Right"]
	else:
		sides = ["Right", "Left"]

	var sk_q: Quaternion = (
		skeleton.global_basis.get_rotation_quaternion()
	)

	# Driven bones, ordered root -> leaf.

	add_entry(map, "Hips", -1, gym.pelvis, null, 0.0)
	add_entry(map, "Spine", 0, gym.pelvis, gym.chest, 0.34)
	add_entry(map, "Spine1", 1, gym.pelvis, gym.chest, 0.67)
	add_entry(map, "Spine2", 2, gym.chest, null, 0.0)
	add_entry(map, "Neck", 3, gym.chest, gym.head, 0.5)
	add_entry(map, "Head", 4, gym.head, null, 0.0)

	for i in range(2):

		var s: String = sides[i]

		var shoulder_entry := entries.size()
		add_entry(map, s + "Shoulder", 3, gym.chest, null, 0.0)

		var arm_entry := entries.size()
		add_entry(
			map, s + "Arm", shoulder_entry,
			gym.upper_arms[i], null, 0.0
		)

		var fore_entry := entries.size()
		add_entry(
			map, s + "ForeArm", arm_entry,
			gym.forearms[i], null, 0.0
		)

		add_entry(
			map, s + "Hand", fore_entry,
			gym.hands[i], null, 0.0
		)

		var up_entry := entries.size()
		add_entry(map, s + "UpLeg", 0, gym.thighs[i], null, 0.0)

		var leg_entry := entries.size()
		add_entry(
			map, s + "Leg", up_entry, gym.shins[i], null, 0.0
		)

		var foot_entry := entries.size()
		add_entry(
			map, s + "Foot", leg_entry, gym.feet[i], null, 0.0
		)

		add_entry(
			map, s + "ToeBase", foot_entry, gym.feet[i], null, 0.0
		)

	# Calibration against the rest (T-pose) skeleton.

	for e in entries:

		var rest_rot: Quaternion = sk_q * (
			skeleton.get_bone_global_rest(e["bone"])
			.basis.get_rotation_quaternion()
		)

		e["rest_rot"] = rest_rot

		e["k"] = source_rotation(e).inverse() * rest_rot

	# Arms: swing the T-pose arm up (like the physics arm) and turn the
	# palm forward so the hand can wrap around a bar.

	for i in range(2):

		var s: String = sides[i]

		var arm_e = find_entry(map[s + "Arm"])
		var fore_e = find_entry(map[s + "ForeArm"])
		var hand_e = find_entry(map[s + "Hand"])

		var arm_dir: Vector3 = arm_e["rest_rot"] * Vector3.UP

		var canon: Vector3 = (
			source_rotation(arm_e) * Vector3.UP
		)

		var swing := Quaternion(
			arm_dir.normalized(), canon.normalized()
		)

		var palm: Vector3 = swing * Vector3.DOWN

		var wanted: Vector3 = (
			source_rotation(hand_e) * Vector3.RIGHT
		)

		var angle: float = palm.signed_angle_to(wanted, canon)

		var arm_chain := [
			[arm_e, 0.0],
			[fore_e, 0.5],
			[hand_e, 1.0]
		]

		for item in arm_chain:

			var ae = item[0]

			var twist := Quaternion(canon.normalized(), angle * item[1])

			ae["k"] = (
				source_rotation(ae).inverse()
				* twist * swing * ae["rest_rot"]
			)

	hips_index = map["Hips"]

	var hips_world: Vector3 = (
		skeleton.global_transform
		* skeleton.get_bone_global_rest(hips_index).origin
	)

	hips_local = (
		gym.pelvis.global_transform.affine_inverse() * hips_world
	)

	# Fingers.

	for i in range(2):

		var s: String = sides[i]

		for item in [
			["HandIndex1", 0.9], ["HandIndex2", 1.2],
			["HandIndex3", 0.8], ["HandThumb1", 0.35],
			["HandThumb2", 0.5], ["HandThumb3", 0.4]
		]:

			var key: String = s + item[0]

			if not map.has(key):
				continue

			var bone: int = map[key]

			var rw: Quaternion = sk_q * (
				skeleton.get_bone_global_rest(bone)
				.basis.get_rotation_quaternion()
			)

			var best_axis := Vector3.BACK
			var best_sign := 1.0
			var best_y := 10.0

			# Curl = fingertips move towards the palm (down in T-pose).

			for axis in [Vector3.RIGHT, Vector3.BACK]:
				for sg in [1.0, -1.0]:

					var d: Vector3 = (
						rw * Quaternion(axis, sg * 0.5)
					) * Vector3.UP

					if d.y < best_y:
						best_y = d.y
						best_axis = axis
						best_sign = sg

			fingers[i].append({
				"bone": bone,
				"rest": (
					skeleton.get_bone_rest(bone)
					.basis.get_rotation_quaternion()
				),
				"axis": best_axis,
				"sign": best_sign,
				"max": item[1]
			})

	apply_materials()

	targets.resize(entries.size())

	ok = true

	return true


func short_name(n: String) -> String:

	var re := RegEx.new()

	re.compile("_\\d+$")

	var s := re.sub(n, "")

	return s.replace("mixamorig", "").replace(":", "").replace("_", "")


func add_entry(map, bone_name, parent_entry, a, b, t):

	entries.append({
		"bone": map[bone_name],
		"parent": parent_entry,
		"a": a,
		"b": b,
		"t": t,
		"k": Quaternion.IDENTITY,
		"rest_rot": Quaternion.IDENTITY
	})


func find_entry(bone):

	for e in entries:
		if e["bone"] == bone:
			return e

	return null


func body_rotation(body) -> Quaternion:

	return body.global_basis.get_rotation_quaternion()


func source_rotation(e) -> Quaternion:

	var q: Quaternion = body_rotation(e["a"])

	if e["b"] != null:
		q = q.slerp(body_rotation(e["b"]), e["t"])

	return q


func apply_materials():

	var suit := StandardMaterial3D.new()
	suit.albedo_color = suit_color
	suit.roughness = 0.6

	var pack := StandardMaterial3D.new()
	pack.albedo_color = pack_color
	pack.roughness = 0.6

	for mi in model.find_children("*", "MeshInstance3D", true, false):

		if "Backpack" in String(mi.name):
			mi.material_override = pack
		else:
			mi.material_override = suit

		# The skeleton moves far away from the node origin.

		mi.extra_cull_margin = 50.0


func _process(delta):

	if not ok:
		return

	var inv_sk: Quaternion = (
		skeleton.global_basis.get_rotation_quaternion().inverse()
	)

	for n in range(entries.size()):

		var e = entries[n]

		var target: Quaternion = (
			inv_sk * source_rotation(e) * e["k"]
		)

		var local: Quaternion = target

		if e["parent"] >= 0:
			local = targets[e["parent"]].inverse() * target

		targets[n] = target

		skeleton.set_bone_pose_rotation(e["bone"], local.normalized())

	var hips_pos: Vector3 = (
		skeleton.global_transform.affine_inverse()
		* (gym.pelvis.global_transform * hips_local)
	)

	skeleton.set_bone_pose_position(hips_index, hips_pos)

	update_fingers(delta)


func update_fingers(delta):

	for i in range(2):

		var goal := 0.25

		if gym.ragdoll:
			goal = 0.1
		elif gym.grips[i] != null:
			goal = 1.0
		elif gym.controls.held("GRAB"):
			goal = 0.6

		grip[i] = lerpf(grip[i], goal, minf(delta * 14.0, 1.0))

		if absf(grip[i] - grip_applied[i]) < 0.004:
			continue

		grip_applied[i] = grip[i]

		for f in fingers[i]:

			var curl := Quaternion(
				f["axis"], f["sign"] * f["max"] * grip[i]
			)

			skeleton.set_bone_pose_rotation(
				f["bone"], f["rest"] * curl
			)
