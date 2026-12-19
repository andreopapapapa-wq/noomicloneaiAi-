extends Node3D

const GymnastScript = preload("res://gymnast.gd")
const WorldScript = preload("res://world.gd")
const ControlsScript = preload("res://controls.gd")

var player
var world
var controls

var camera: Camera3D

var map_id := 0
var camera_mode := 0

var slow_motion := false
var assist := true

var map_names := [
    "BARS",
    "PARKOUR",
    "WATER"
]


func _ready():

    Engine.max_fps = 60

    DisplayServer.screen_set_keep_on(true)

    create_lighting()

    camera = Camera3D.new()
    camera.current = true
    camera.fov = 58
    camera.near = 0.035
    camera.far = 120.0

    add_child(camera)

    controls = ControlsScript.new()
    add_child(controls)

    controls.action_pressed.connect(
        handle_action
    )

    load_map()


func create_lighting():

    var sun = DirectionalLight3D.new()

    sun.rotation_degrees = Vector3(
        -48,
        -35,
        0
    )

    sun.light_energy = 1.2

    # Тени только на ПК. На телефонах вместо них блоб-тень
    # под гимнастом (см. gymnast.gd) - гораздо дешевле.

    sun.shadow_enabled = !OS.has_feature("mobile")

    sun.directional_shadow_mode = (
        DirectionalLight3D.SHADOW_ORTHOGONAL
    )

    sun.directional_shadow_max_distance = 18

    add_child(sun)

    var environment = WorldEnvironment.new()

    var env = Environment.new()

    env.background_mode = Environment.BG_COLOR

    env.background_color = Color(
        0.32,
        0.69,
        0.95
    )

    env.ambient_light_source = (
        Environment.AMBIENT_SOURCE_COLOR
    )

    env.ambient_light_color = Color(
        0.85,
        0.9,
        1.0
    )

    env.ambient_light_energy = 0.65

    environment.environment = env

    add_child(environment)


func load_map():

    if is_instance_valid(player):
        player.free()
        player = null

    if is_instance_valid(world):
        world.free()

    world = WorldScript.new()

    add_child(world)

    world.generate(map_id)

    spawn_player()


func spawn_player():

    if is_instance_valid(player):
        player.free()

    player = GymnastScript.new()

    add_child(player)

    player.world = world
    player.controls = controls
    player.assist = assist

    player.build(world.spawn_point)

    if world.start_bar != null:

        player.start_hanging(
            world.start_bar
        )

    camera.global_position = (
        player.pelvis.global_position
        + Vector3(0, 1, 7.5)
    )


func handle_action(action):

    match action:

        "RESET":
            spawn_player()

        "MAP":
            map_id = (map_id + 1) % 3
            load_map()

        "CAM":
            camera_mode = (camera_mode + 1) % 3

        "SLOW":
            slow_motion = !slow_motion

        "ASSIST":

            assist = !assist

            if is_instance_valid(player):
                player.assist = assist


func _process(delta):

    var target_scale = (
        0.25 if slow_motion else 1.0
    )

    Engine.time_scale = move_toward(
        Engine.time_scale,
        target_scale,
        delta * 4.0
    )

    if !is_instance_valid(player):
        return

    if player.pelvis.global_position.y < -12:
        spawn_player()
        return

    update_camera(delta)

    controls.map_name = map_names[map_id]

    controls.regrabs = player.regrabs

    controls.fallen = player.ragdoll

    controls.slow_motion = slow_motion

    controls.assist = assist

    controls.stuck = player.landing_timer > 0


func update_camera(delta):

    var center = player.pelvis.global_position

    var target: Vector3

    var look_target: Vector3

    match camera_mode:

        0:

            target = center + Vector3(
                0.8,
                1.0,
                7.5
            )

            look_target = center + Vector3(
                0.5,
                0.35,
                0
            )

        1:

            var head = player.head

            camera.global_position = (
                head.global_position
                + head.global_basis.x * 0.17
            )

            camera.look_at(
                camera.global_position
                + head.global_basis.x,
                head.global_basis.y
            )

            return

        2:

            target = center + Vector3(
                -5.0,
                2.2,
                1.7
            )

            look_target = center + Vector3(
                0.5,
                0.4,
                0
            )

    camera.global_position = (
        camera.global_position.lerp(
            target,
            1.0 - exp(-9.0 * delta)
        )
    )

    camera.look_at(
        look_target,
        Vector3.UP
    )