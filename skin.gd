extends RefCounted

const FONT = preload("res://Jersey10.ttf")
const INK = Color("492618")
const BROWN = Color("733522")
const CREAM = Color("fff1d5")
const GOLD = Color("ffbc69")
const PLANK = 0
const BUTTON = 1
const RIBBON = 2
const RAIL = 3
const BRACKETS = 4
const HOVER = 5
const DOWN = 6
const PRESS_OFFSET = 4
const SHADE = Color("a9563a")
const EDGE = Color("d58b60")
const LIGHT = Color("ffc28c")
const FACE = Color("ffdcbd")
const GRAIN = Color("f6cca6")
static var frames = {}
static var backdrop: ImageTexture

# Paint at sprite resolution, then enlarge by whole pixels before nine-slicing.
static func frame(kind,unit=2):
	var key = kind*10+unit
	if frames.has(key):
		return frames[key]
	var img = Image.create(64,32,false,Image.FORMAT_RGBA8)
	var paint = func(x,y,w,h,c): img.fill_rect(Rect2i(x,y,w,h),c)
	match kind:
		PLANK:
			paint.call(0,1,64,30,BROWN)
			paint.call(1,0,62,32,BROWN)
			paint.call(1,1,62,30,FACE)
			paint.call(1,1,62,1,CREAM)
			paint.call(1,30,62,1,LIGHT)
			for y in [1,11,21]:
				for mark in [[2,5],[9,1],[12,23],[38,3],[43,12],[58,4]]:
					paint.call(mark[0],y,mark[1],1,GRAIN)
				if y>1:
					paint.call(1,y,2,1,EDGE)
					paint.call(61,y,2,1,EDGE)
		BUTTON, HOVER, DOWN:
			paint.call(0,4,64,27,BROWN)
			paint.call(1,3,62,29,BROWN)
			paint.call(1,4,62,27,SHADE)
			paint.call(1,4,62,24,EDGE)
			paint.call(2,4,60,23,LIGHT)
			for x in [3,6,10,18,21,32,45,51,57,60]:
				paint.call(x,26,1,1,SHADE)
			var drop = PRESS_OFFSET/2 if kind==DOWN else 0
			paint.call(4,1+drop,56,24,BROWN)
			paint.call(5,0+drop,54,25,BROWN)
			paint.call(5,1+drop,54,23,EDGE)
			paint.call(5,1+drop,54,20,CREAM)
			paint.call(6,2+drop,52,18,FACE if kind==BUTTON else GOLD)
			paint.call(5,21+drop,54,1,BROWN)
			paint.call(5,22+drop,54,1,Color("eeb28e"))
		RIBBON:
			paint.call(0,1,64,26,INK)
			paint.call(1,0,62,28,INK)
			paint.call(1,1,62,25,EDGE)
			paint.call(2,1,60,24,GOLD)
			paint.call(5,3,54,28,INK)
			paint.call(6,3,52,29,INK)
			paint.call(6,4,52,26,EDGE)
			paint.call(6,4,52,24,GOLD)
			paint.call(7,4,50,1,LIGHT)
			for x in [2,60,8,54]:
				paint.call(x,8,2,1,EDGE)
				paint.call(x+1,19,1,1,EDGE)
		RAIL:
			for row in [[3,26,BROWN],[4,24,SHADE],[5,21,EDGE],[6,18,LIGHT],[8,14,BROWN],[10,10,CREAM]]:
				paint.call(4,row[0],56,row[1],row[2])
			for x in [0,56]:
				paint.call(x,1,8,30,BROWN)
				paint.call(x+1,0,6,32,BROWN)
				paint.call(x+1,1,6,30,SHADE)
				paint.call(x+1,1,6,27,EDGE)
				paint.call(x+2,2,4,25,LIGHT)
				paint.call(x+3,3,1,22,CREAM)
		BRACKETS:
			for y in 32:
				for x in 64:
					var u = mini(x,63-x)
					var v = mini(y,31-y)
					if max(u,v)<11 and min(u,v)<5 and u+v<14:
						var tone = BROWN
						if min(u,v)>0 and max(u,v)<10 and min(u,v)<4 and u+v<13:
							tone = CREAM if min(u,v)==1 else (LIGHT if min(u,v)==2 else SHADE)
						img.set_pixel(x,y,tone)
	img.resize(64*unit,32*unit,Image.INTERPOLATE_NEAREST)
	var style = StyleBoxTexture.new()
	style.texture = ImageTexture.create_from_image(img)
	style.set_texture_margin_all(11*unit)
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE if kind==PLANK else StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	style.set_content_margin_all(6*unit)
	frames[key] = style
	return style

static func panel(canvas,rect,kind=PLANK,unit=2):
	canvas.draw_style_box(frame(kind,unit),rect)

static func check(enabled):
	var img = Image.create(18,18,false,Image.FORMAT_RGBA8)
	img.fill(INK)
	img.fill_rect(Rect2i(1,1,16,16),EDGE)
	img.fill_rect(Rect2i(2,2,14,14),GOLD)
	img.fill_rect(Rect2i(2,2,14,1),LIGHT)
	if enabled:
		for width in [5,3,1]:
			for x in range(4,14):
				var y = 12-abs(x-7)
				var d = width>>1
				img.fill_rect(Rect2i(x-d,y-d,width,width),INK if width==5 else Color("368451") if width==3 else Color("67af69"))
	img.resize(36,36,Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)

static func background(canvas):
	if not backdrop:
		var img = Image.create(128,48,false,Image.FORMAT_RGB8)
		img.fill(Color("51302b"))
		for y in [0,24]:
			img.fill_rect(Rect2i(0,y,128,1),Color("351e1c"))
			img.fill_rect(Rect2i(0,y+1,128,1),Color("653a2e"))
			for i in 9:
				img.fill_rect(Rect2i((i*37+y*2)%98,y+3+i*2,5+i*3,1),Color("59332b"))
		img.resize(512,192,Image.INTERPOLATE_NEAREST)
		backdrop = ImageTexture.create_from_image(img)
	canvas.draw_texture_rect(backdrop,Rect2(Vector2.ZERO,canvas.size),true)
