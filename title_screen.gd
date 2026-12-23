extends Control

const UI = preload("res://hud.gd")
const LABELS = ["NEW GAME", "LOAD GAME", "JOIN FRIEND", "SETTINGS", "QUIT"]
const Frames = preload("res://skin.gd")
const DARK = Frames.INK
const CREAM = Color("fff1ce")
var buttons: Array[Button] = []
var active := 0
var origin := Vector2.ZERO

func setup(actions):
	for i in LABELS.size():
		var button = Button.new()
		button.name = LABELS[i]
		button.accessibility_name = LABELS[i]
		button.size = Vector2(360, 64)
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		for state in ["normal","pressed","focus","hover","hover_pressed"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		add_child(button)
		buttons.append(button)
		button.pressed.connect(actions[i])
		button.draw.connect(draw_action.bind(i))
		button.mouse_entered.connect(select.bind(i))
		button.focus_entered.connect(highlight.bind(i))
	resized.connect(layout)
	layout()

func layout():
	origin = Vector2(maxf(64, size.x * .07), size.y * .5 - 263)
	for i in buttons.size():
		buttons[i].position = origin + Vector2(0, 166 + i * 74)

func select(index):
	buttons[index].grab_focus()
	highlight(index)

func highlight(index):
	buttons[active].queue_redraw()
	active = index
	buttons[active].queue_redraw()

func _draw():
	draw_logo(self, origin + Vector2(-5, 119), 1.0)

static func draw_logo(canvas, anchor, scale_factor):
	canvas.draw_set_transform(anchor,0,Vector2.ONE*scale_factor)
	var offset = UI.FONT.get_string_size("OFF",HORIZONTAL_ALIGNMENT_LEFT,-1,144).x
	for depth in [10,5,0]:
		var pos = Vector2(0,depth)
		for part in ["OFF","CUT"]:
			var face = CREAM if part=="OFF" else Frames.GOLD
			canvas.draw_string_outline(UI.FONT,pos,part,HORIZONTAL_ALIGNMENT_LEFT,-1,144,6,DARK)
			canvas.draw_string(UI.FONT,pos,part,HORIZONTAL_ALIGNMENT_LEFT,-1,144,face if depth==0 else Color("aa5c39"))
			pos.x += offset
	canvas.draw_set_transform(Vector2.ZERO)

func draw_action(i):
	var button = buttons[i]
	var selected = active==i
	var down = button.get_draw_mode() in [BaseButton.DRAW_PRESSED,BaseButton.DRAW_HOVER_PRESSED]
	var drop = Frames.PRESS_OFFSET if down else 0
	var ink = Frames.BROWN if selected else DARK
	var rect = Rect2(Vector2.ZERO,button.size)
	Frames.panel(button,rect,Frames.DOWN if down else Frames.HOVER if selected else Frames.BUTTON)
	if selected:
		Frames.panel(button,rect.grow(5),Frames.BRACKETS)
		for j in 5:
			button.draw_rect(Rect2(319+j*3,17+drop+j*2,3,18-j*4),ink)
	button.draw_string(UI.FONT,Vector2(64,36+drop),LABELS[i],HORIZONTAL_ALIGNMENT_LEFT,-1,34,ink)
	draw_icon_shape(i,ink,drop)

const SYMBOLS = [
	["   ##   ","   ##   ","   ##   ","########","########","   ##   ","   ##   ","   ##   "],
	["        ","###     ","########","#      #","########","#      #","#      #","########"],
	[" ##  ## "," ##  ## ","        ","###  ###","###  ###","###  ###"," #    # "," #    # "],
	["  ##    ","########","  ##    ","     ## ","########","     ## "," ##     ","########"],
	["   ##   "," # ## # ","#  ##  #","#  ##  #","#      #","#      #"," #    # ","  ####  "]
]

func draw_icon_shape(index,ink,drop):
	for y in 8:
		for x in 8:
			if SYMBOLS[index][y][x]=="#":
				buttons[index].draw_rect(Rect2(24+x*3,14+drop+y*3,3,3),ink)
