extends Control

const Frames = preload("res://skin.gd")
const GOLD = Frames.GOLD
const PAPER = Color("fff1ce")
const INK = Frames.INK
const GUIDE = Color("f3cca4")
const WOOD = Color("ce8844")
const STEEL = Color("799494")
const U = Vector2(1, .38)
const V = Vector2(-.62, .50)
var clock := 0.0

func _process(delta):
	if is_visible_in_tree():
		clock += delta
		queue_redraw()

func _draw():
	Frames.background(self)
	var zoom = minf(size.y / 720, size.x / 1280)
	draw_set_transform(Vector2(size.x*.70,size.y*.5),0,Vector2.ONE*zoom)
	var phase = .5 + .5 * sin(clock * .84)
	var lift = 74 * smoothstep(.18,1.0,phase)
	var base = Vector2(-138, 33)
	# The bench is drawn back to front, with the front edge facing the viewer.
	var length = 400
	var width = 200
	var top = base - Vector2(0,220)
	var inset = U*24 + V*18
	var near = V*135
	var right = U*305
	var foot = base + inset
	face([base,base+U*length,base+U*length+V*width,base+V*width],Color("351e1c"),false)
	for p in [foot,foot+right]:
		leg(p)
	block(foot-Vector2(0,42),352,28,28,WOOD)
	for i in 4:
		block(foot+U*47+V*(i*39)-Vector2(0,56),258,36,14,Color("b7783b"))
	for p in [foot+near,foot+near+right]:
		leg(p)
	for p in [foot,foot+right]:
		block(p-Vector2(0,195),47,182,40,WOOD)
	block(foot+V*165-Vector2(0,195),352,24,45,WOOD)
	block(foot+V*165-Vector2(0,57),352,24,29,WOOD)
	for x in [24,329]:
		for y in [174,42]:
			bolt(foot+V*189+U*x-Vector2(0,y),5)
	for x in [45,350]:
		for z in [40,160]:
			var p = top + U*x + V*z
			draw_dashed_line(p+Vector2(0,25),p+Vector2(0,25-lift),GUIDE,1.5,6)
	var surface = top - Vector2(0,lift)
	for i in 4:
		var p = surface + V*i*51
		block(p,400,47,25,Color("e5a853") if i%2==0 else Color("f1bb68"))
		for k in 3:
			var start = p + V*(10+k*12) + U*(20+fmod(i*91+k*123,280))
			draw_line(start,start+U*(35+k*22),Color("ae693a"),1.4,true)
		for x in [45,350]:
			var hole = p + U*x + V*24
			draw_circle(hole,3,INK,true,-1,true)
			if i==0 or i==3:
				screw(hole,80*smoothstep(0,.8,phase))
	dimension(base+V*width+Vector2(-13,45),U*length,"1 800 mm")
	dimension(base+U*length+Vector2(31,25),V*width,"900 mm")
	var marker = Vector2(-308,-258)
	draw_string(Frames.FONT,marker,"FIG. 01    /    WORKBENCH",HORIZONTAL_ALIGNMENT_LEFT,-1,24,GOLD)
	draw_polyline(PackedVector2Array([marker+Vector2(0,10),marker+Vector2(100,10),surface+V*115]),Color(GOLD,.65),1.5,true)

func face(points, tint, outline=true):
	var path = PackedVector2Array(points)
	draw_colored_polygon(path,tint)
	if outline:
		path.append(path[0])
		draw_polyline(path,INK,2,true)

func block(p, length, width, height, tint):
	var a = U*length
	var b = V*width
	var h = Vector2(0,height)
	face([p+b,p+a+b,p+a+b+h,p+b+h],tint.darkened(.22))
	face([p+a,p+a+b,p+a+b+h,p+a+h],tint.darkened(.48))
	face([p,p+a,p+a+b,p+b],tint)
	draw_line(p+b,p+b+a,Color(PAPER,.6),1.5,true)

func leg(p):
	block(p-Vector2(0,195),47,47,185,WOOD)
	block(p-Vector2(0,12),47,47,12,STEEL)

func bolt(p,r):
	draw_circle(p,r+2,INK,true,-1,true)
	draw_circle(p,r,STEEL,true,-1,true)
	draw_line(p-Vector2(2,2),p+Vector2(2,2),INK,2,true)

func screw(p, gap):
	var tip = p-Vector2(0,maxf(0,gap-32))
	var head = p-Vector2(0,gap)
	draw_dashed_line(p,tip,INK,1.5,4)
	draw_line(tip,head,INK,8,true)
	draw_line(tip,head,PAPER,4,true)
	for i in 5:
		if i*4+6 > gap:
			break
		var t = tip-Vector2(4,i*4+3)
		draw_line(t,t+Vector2(8,-3),INK,2,true)
	bolt(head,7)

func dimension(p,delta,value):
	draw_line(p,p+delta,GUIDE,1,true)
	for end in [p,p+delta]:
		draw_line(end-Vector2(0,8),end+Vector2(0,8),GUIDE,1.5,true)
	var center = p+delta*.5
	Frames.panel(self,Rect2(center-Vector2(44,16),Vector2(88,32)),Frames.PLANK,1)
	draw_string(Frames.FONT,center+Vector2(-37,6),value,HORIZONTAL_ALIGNMENT_CENTER,74,20,INK)
