extends Node3D

var bars := []

var spawn_point := Vector3.ZERO

var start_bar = null

var has_water := false

var water_height := 0.0

var floor_color := Color(
    0.20,
    0.24,
    0.31
)

var block_color := Color(
    0.89,
    0.86,
    0.76
)

var mat_color := Color(
    0.04,
    0.73,
    0.69
)


func generate(map_id):

    match map_id:

        0:
            bars_map()

        1:
            parkour_map()

        2:
            water_map()

    create_background()


var materials := {}


# Один материал на цвет: меньше смен состояния на слабых GPU.

func get_material(color):

    if materials.has(color):
        return materials[color]

    var mat = StandardMaterial3D.new()

    mat.albedo_color = color

    mat.roughness = 0.8

    if color.a < 1.0:

        mat.transparency = (
            BaseMaterial3D.TRANSPARENCY_ALPHA
        )

        mat.cull_mode = (
            BaseMaterial3D.CULL_DISABLED
        )

    materials[color] = mat

    return mat


func box(
    object_name,
    pos,
    size,
    color,
    solid = true,
    angle = 0.0
):

    var body = StaticBody3D.new()

    body.name = object_name

    body.position = pos

    body.rotation_degrees.z = angle

    add_child(body)

    var visual = MeshInstance3D.new()

    var mesh = BoxMesh.new()

    mesh.size = size

    visual.mesh = mesh

    visual.material_override = get_material(color)

    body.add_child(visual)

    if solid:

        var shape = BoxShape3D.new()

        shape.size = size

        var collision = CollisionShape3D.new()

        collision.shape = shape

        body.add_child(collision)

        body.add_to_group("ground")

    else:

        body.collision_layer = 0
        body.collision_mask = 0

    return body


func bar(x, height):

    var body = box(
        "Bar",
        Vector3(x, height, 0),
        Vector3(0.065, 0.065, 3),
        Color(0.79, 0.84, 0.91)
    )

    body.remove_from_group("ground")

    body.collision_layer = 4
    body.collision_mask = 0

    bars.append(body)

    for side in [-1, 1]:

        box(
            "Support",
            Vector3(
                x,
                height * 0.5,
                side * 1.5
            ),
            Vector3(
                0.14,
                height,
                0.14
            ),
            block_color
        )

    return body


func bars_map():

    box(
        "Floor",
        Vector3(9, -0.3, 0),
        Vector3(50, 0.6, 14),
        floor_color
    )

    start_bar = bar(0, 3.8)

    bar(4.0, 4.1)
    bar(8.0, 3.5)
    bar(12.0, 4.6)
    bar(16.5, 3.9)
    bar(21.0, 5.0)
    bar(25.0, 4.0)

    spawn_point = Vector3(
        0,
        3.8 - 2.27,
        0
    )

    mat(2, 2.5)

    trampoline(6)

    mat(10, 3)

    trampoline(14)

    mat(18.5, 3)

    trampoline(23)


func parkour_map():

    spawn_point = Vector3(
        0,
        0.035,
        0
    )

    box(
        "Floor",
        Vector3(10, -0.3, 0),
        Vector3(55, 0.6, 14),
        floor_color
    )

    box(
        "Ramp",
        Vector3(3, 0.43, 0),
        Vector3(3.5, 0.2, 4),
        block_color,
        true,
        15
    )

    box(
        "Block",
        Vector3(6, 0.75, 0),
        Vector3(2, 1.5, 4),
        block_color
    )

    box(
        "Block",
        Vector3(10, 1.25, 0),
        Vector3(2.5, 2.5, 4),
        block_color
    )

    trampoline(13)

    bar(16, 4.5)

    box(
        "Platform",
        Vector3(19, 1.5, 0),
        Vector3(3, 3, 5),
        block_color
    )

    mat(23, 4)

    trampoline(27)

    box(
        "Wall",
        Vector3(31, 2.5, 0),
        Vector3(0.6, 5, 5),
        block_color
    )


func water_map():

    has_water = true

    water_height = 0

    spawn_point = Vector3(
        0,
        7.035,
        0
    )

    box(
        "DivingTower",
        Vector3(-1, 3.5, 0),
        Vector3(6, 7, 5),
        block_color
    )

    box(
        "PoolBottom",
        Vector3(17, -5.3, 0),
        Vector3(32, 0.6, 14),
        floor_color
    )

    box(
        "Water",
        Vector3(17, -2.5, 0),
        Vector3(30, 5, 12),
        Color(0.04, 0.6, 0.9, 0.42),
        false
    )

    bar(5, 6.5)

    bar(10, 5.0)

    bar(15, 4.0)

    box(
        "PoolEdge",
        Vector3(32.5, -0.5, 0),
        Vector3(1, 1, 14),
        block_color
    )


func mat(x, width):

    var body = box(
        "Mat",
        Vector3(x, 0.1, 0),
        Vector3(width, 0.2, 3.5),
        mat_color
    )

    var material = PhysicsMaterial.new()

    material.friction = 1.0
    material.bounce = 0.03

    body.physics_material_override = material


func trampoline(x):

    var body = box(
        "Trampoline",
        Vector3(x, 0.25, 0),
        Vector3(2.5, 0.5, 3.5),
        Color(1.0, 0.46, 0.1)
    )

    body.add_to_group("trampoline")


func find_bar(hand_position, radius):

    var best = null

    var best_distance = radius

    for current_bar in bars:

        var pos = current_bar.global_position

        if abs(hand_position.z - pos.z) > 1.35:
            continue

        var distance = Vector2(
            hand_position.x,
            hand_position.y
        ).distance_to(
            Vector2(pos.x, pos.y)
        )

        if distance < best_distance:

            best_distance = distance

            best = current_bar

    return best


func create_background():

    # Весь фон - один MultiMesh (1 draw call вместо 16 тел).

    var multimesh = MultiMesh.new()

    multimesh.transform_format = MultiMesh.TRANSFORM_3D

    var unit = BoxMesh.new()

    unit.size = Vector3.ONE

    multimesh.mesh = unit

    multimesh.instance_count = 16

    for n in range(16):

        var i = n - 4

        var height = (
            4.0 + abs(sin(i * 2.5)) * 10.0
        )

        multimesh.set_instance_transform(
            n,
            Transform3D(
                Basis.from_scale(
                    Vector3(4.5, height, 5)
                ),
                Vector3(i * 5, height * 0.5 - 3, -22)
            )
        )

    var material = StandardMaterial3D.new()

    material.albedo_color = Color(0.53, 0.65, 0.76)

    material.shading_mode = (
        BaseMaterial3D.SHADING_MODE_UNSHADED
    )

    var buildings = MultiMeshInstance3D.new()

    buildings.name = "Buildings"

    buildings.multimesh = multimesh

    buildings.material_override = material

    buildings.cast_shadow = (
        GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    )

    add_child(buildings)