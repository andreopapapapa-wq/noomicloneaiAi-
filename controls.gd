extends Control

signal action_pressed(action)

# Дизайн рассчитан на 1280x720. При других пропорциях кнопки
# привязываются к краям экрана (масштаб остаётся 1:1, без растяжения).

const DESIGN_SIZE := Vector2(1280, 720)

var touches := {}

var mouse_down := false

var map_name := "BARS"

var regrabs := 0

var fallen := false

var slow_motion := false

var assist := true

var stuck := false

# Базовые прямоугольники (в дизайн-координатах).

var buttons := {

	"RESET": Rect2(20, 20, 105, 65),

	"MAP": Rect2(135, 20, 105, 65),

	"CAM": Rect2(250, 20, 105, 65),

	"ASSIST": Rect2(365, 20, 125, 65),

	"SLOW": Rect2(1110, 20, 150, 65),

	"GRAB": Rect2(25, 180, 235, 250),

	"ARCH": Rect2(975, 135, 140, 108),

	"PIKE": Rect2(1125, 135, 140, 108),

	"TUCK": Rect2(975, 255, 140, 108),

	"LAYOUT": Rect2(1125, 255, 140, 108),

	"SQUAT": Rect2(975, 375, 140, 108),

	"KICK": Rect2(1125, 375, 140, 108),

	"LEFT": Rect2(25, 545, 130, 145),

	"RIGHT": Rect2(165, 545, 130, 145),

	"FLIP-": Rect2(660, 560, 140, 125),

	"FLIP+": Rect2(810, 560, 140, 125),

	"TWIST-": Rect2(960, 560, 140, 125),

	"TWIST+": Rect2(1110, 560, 140, 125)

}

# Привязка: x = к правому краю, y = к нижнему краю.

var anchors := {

	"SLOW": Vector2(1, 0),

	"ARCH": Vector2(1, 0),
	"PIKE": Vector2(1, 0),
	"TUCK": Vector2(1, 0),
	"LAYOUT": Vector2(1, 0),
	"SQUAT": Vector2(1, 0),
	"KICK": Vector2(1, 0),

	"LEFT": Vector2(0, 1),
	"RIGHT": Vector2(0, 1),

	"FLIP-": Vector2(1, 1),
	"FLIP+": Vector2(1, 1),
	"TWIST-": Vector2(1, 1),
	"TWIST+": Vector2(1, 1)

}

var keys := {

	"GRAB": KEY_SPACE,

	"ARCH": KEY_A,

	"TUCK": KEY_T,

	"PIKE": KEY_P,

	"LAYOUT": KEY_L,

	"SQUAT": KEY_S,

	"KICK": KEY_K,

	"LEFT": KEY_LEFT,

	"RIGHT": KEY_RIGHT,

	"FLIP-": KEY_Q,

	"FLIP+": KEY_E,

	"TWIST-": KEY_Z,

	"TWIST+": KEY_X
}

# Кэш: итоговые прямоугольники, подписи, состояния нажатия.

var rects := {}

var label_pos := {}

var label_text := {}

var label_size := {}

var state := {}

var action_list := []

var normal_style: StyleBoxFlat

var pressed_style: StyleBoxFlat

var font: Font

var viewport_size := DESIGN_SIZE

var last_sig := -1
var last_regrabs := -1
var last_fallen := false
var last_stuck := false
var last_map := ""
var last_size := Vector2.ZERO


func _ready():

	mouse_filter = Control.MOUSE_FILTER_IGNORE

	z_index = 100

	font = ThemeDB.fallback_font

	normal_style = make_style(Color(0.05, 0.09, 0.15, 0.43))

	pressed_style = make_style(Color(0.02, 0.76, 0.63, 0.78))

	for action in buttons:

		action_list.append(action)

		state[action] = false

		var text = action

		if action == "LEFT":
			text = "<"

		if action == "RIGHT":
			text = ">"

		label_text[action] = text

		var font_size = 22

		if action == "GRAB":
			font_size = 32

		if action == "LEFT" or action == "RIGHT":
			font_size = 42

		label_size[action] = font_size

	get_viewport().size_changed.connect(update_layout)

	update_layout()


func make_style(color):

	var style = StyleBoxFlat.new()

	style.bg_color = color

	style.set_corner_radius_all(16)

	style.set_border_width_all(2)

	style.border_color = Color(1, 1, 1, 0.22)

	return style


func update_layout():

	viewport_size = get_viewport_rect().size

	var extra = Vector2(
		maxf(viewport_size.x - DESIGN_SIZE.x, 0.0),
		maxf(viewport_size.y - DESIGN_SIZE.y, 0.0)
	)

	for action in buttons:

		var rect: Rect2 = buttons[action]

		if anchors.has(action):

			var anchor: Vector2 = anchors[action]

			rect.position += Vector2(
				extra.x * anchor.x,
				extra.y * anchor.y
			)

		rects[action] = rect

		var font_size: int = label_size[action]

		var text_size = font.get_string_size(
			label_text[action],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size
		)

		label_pos[action] = (
			rect.get_center()
			- Vector2(text_size.x * 0.5, 0)
			+ Vector2(0, font_size * 0.35)
		)

	last_sig = -1

	queue_redraw()


func refresh():

	for action in action_list:

		var value = false

		if keys.has(action):

			if Input.is_key_pressed(keys[action]):
				value = true

		if not value:

			var rect: Rect2 = rects[action]

			for id in touches:

				if rect.has_point(touches[id]):

					value = true

					break

		state[action] = value


func held(action):

	return state.get(action, false)


func _physics_process(_delta):

	refresh()


func _process(_delta):

	refresh()

	var sig := 0

	var bit := 1

	for action in action_list:

		if drawn_pressed(action):
			sig |= bit

		bit <<= 1

	if (
		sig != last_sig
		or regrabs != last_regrabs
		or fallen != last_fallen
		or stuck != last_stuck
		or map_name != last_map
	):

		last_sig = sig
		last_regrabs = regrabs
		last_fallen = fallen
		last_stuck = stuck
		last_map = map_name

		queue_redraw()


func drawn_pressed(action):

	if action == "SLOW":
		return slow_motion

	if action == "ASSIST":
		return assist

	return state[action]


func _notification(what):

	if (
		what == NOTIFICATION_APPLICATION_FOCUS_OUT
		or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT
	):

		touches.clear()

		mouse_down = false


func _input(event):

	if event is InputEventScreenTouch:

		if event.pressed:

			touches[event.index] = event.position

			check_action(event.position)

		else:

			touches.erase(event.index)

	elif event is InputEventScreenDrag:

		touches[event.index] = event.position

	elif event is InputEventMouseButton:

		if event.button_index == MOUSE_BUTTON_LEFT:

			mouse_down = event.pressed

			if mouse_down:

				touches[-1] = event.position

				check_action(event.position)

			else:

				touches.erase(-1)

	elif event is InputEventMouseMotion:

		if mouse_down:

			touches[-1] = event.position

	elif event is InputEventKey:

		if event.pressed and !event.echo:

			match event.keycode:

				KEY_R:
					action_pressed.emit("RESET")

				KEY_M:
					action_pressed.emit("MAP")

				KEY_C:
					action_pressed.emit("CAM")

				KEY_TAB:
					action_pressed.emit("SLOW")


func check_action(point):

	for action in [
		"RESET",
		"MAP",
		"CAM",
		"ASSIST",
		"SLOW"
	]:

		if rects[action].has_point(point):

			action_pressed.emit(action)

			return


func _draw():

	for action in action_list:

		var style = normal_style

		if drawn_pressed(action):
			style = pressed_style

		draw_style_box(style, rects[action])

		draw_string(
			font,
			label_pos[action],
			label_text[action],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			label_size[action],
			Color.WHITE
		)

	var center_x = viewport_size.x * 0.5

	draw_string(
		font,
		Vector2(center_x - 150, 43),
		"MOMENTUM / " + map_name,
		HORIZONTAL_ALIGNMENT_CENTER,
		300,
		24,
		Color.WHITE
	)

	draw_string(
		font,
		Vector2(center_x - 150, 78),
		"Regrabs: " + str(regrabs),
		HORIZONTAL_ALIGNMENT_CENTER,
		300,
		21,
		Color.WHITE
	)

	if fallen:

		draw_string(
			font,
			Vector2(center_x - 250, 155),
			"FALL - PRESS RESET",
			HORIZONTAL_ALIGNMENT_CENTER,
			500,
			30,
			Color(1, 0.35, 0.25)
		)

	elif stuck:

		draw_string(
			font,
			Vector2(center_x - 250, 155),
			"STUCK LANDING!",
			HORIZONTAL_ALIGNMENT_CENTER,
			500,
			30,
			Color(0.2, 1, 0.7)
		)
