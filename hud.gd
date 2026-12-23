extends Control
const Frames = preload("res://skin.gd")
const FONT = Frames.FONT
const INK = Frames.INK
const PANEL = Color("445773")
const PAPER = Frames.CREAM
const GOLD = Frames.GOLD
const RUST = Color("aa4e2f")
var slots = ["plank","brick","block","sheet","beam","pipe","concrete","saw","hammer","hand"]
var index = 0
var opened = false
var drag = ""
var catalog
var order = []
var page = 0
var build
var player
var origin = Vector2.ZERO

func selected():
	return slots[index]

func choose(i):
	index = posmod(i,slots.size())
	build.start = null
	build.cancel()

func bar():
	return Vector2(floor(size.x/2)-320,size.y-83)

func tray():
	return (size*.5-Vector2(300,218)).floor()

func mouse(p,down):
	if down:
		for i in min(15,order.size()-page*15):
			if Rect2(tray()+Vector2(14+i%5*115,59+floori(i/5.0)*87),Vector2(111,83)).has_point(p):
				drag = order[i+page*15]
	else:
		var slot = floori((p.x-bar().x)/64)
		if slot>=0 and slot<slots.size() and abs(p.y-bar().y-31)<33:
			if drag!="" and slot!=9:
				slots[slot] = drag
			choose(slot)
		drag = ""

func panel(p,s,kind=Frames.PLANK,unit=1):
	Frames.panel(self,Rect2(p,s),kind,unit)

func label(p,t,sz=21,c=INK,width=-1):
	draw_string(FONT,p,t,HORIZONTAL_ALIGNMENT_CENTER if width>0 else HORIZONTAL_ALIGNMENT_LEFT,width,sz,c)

func stroke(a,b,c,w=2):
	draw_line(origin+a*2,origin+b*2,c,w)

func poly(coords,c):
	var points = PackedVector2Array()
	for i in range(0,coords.size(),2):
		points.append(origin+Vector2(coords[i],coords[i+1])*2)
	draw_colored_polygon(points,c)
	points.append(points[0])
	draw_polyline(points,INK,1.5)

func icon(id,p):
	origin = p-Vector2(24,18)
	var c = catalog[id].tint
	var steel = Color("e5eee9")
	match id:
		"hand":
			poly([8,15,2,9,2,7,4,7,7,10,7,3,10,3,10,1,13,1,13,2,16,2,16,4,19,4,19,12,17,15],c)
			for x in [10,13,16]:
				stroke(Vector2(x,4),Vector2(x,8),INK,1.5)
			poly([8,14,17,14,17,18,8,18],GOLD)
		"panel":
			for i in 6:
				var y = 1+i*3
				poly([1,y,23,y,23,y+2.8,1,y+2.8],c.darkened(.08*(i%3)))
				for x in [3,12,21]:
					draw_circle(origin+Vector2(x,y+1.4)*2,1,INK)
		"tape":
			poly([1,5,5,1,14,1,17,5,17,16,1,16],c)
			draw_circle(origin+Vector2(18,17),9,INK)
			draw_circle(origin+Vector2(18,17),5,steel)
			poly([15,12,24,12,24,16,15,16],steel)
			for x in [17,20,23]:
				stroke(Vector2(x,12),Vector2(x,14),INK)
		"switch":
			poly([3,1,21,1,21,17,3,17],c)
			poly([7,4,17,4,16,14,8,14],INK)
			poly([7,3,17,3,16,10,8,10],steel)
		"lamp":
			draw_circle(origin+Vector2(24,14),14,INK)
			draw_circle(origin+Vector2(24,14),12,c)
			poly([8,12,16,12,15,17,9,17],steel)
			stroke(Vector2(9,14),Vector2(15,14),INK)
		"wire":
			for x in [7,11,15]:
				draw_arc(origin+Vector2(x*2,18),13,0,TAU,24,INK,6)
				draw_arc(origin+Vector2(x*2,18),13,0,TAU,24,c,3)
			stroke(Vector2(17,15),Vector2(24,15),GOLD,4)
		"and_gate","or_gate","not_gate":
			for y in [5,13]:
				stroke(Vector2(0,y),Vector2(6,y),INK,3)
			stroke(Vector2(18,9),Vector2(24,9),INK,3)
			poly([4,1,20,1,20,17,4,17],c)
			label(origin+Vector2(8,25),id.split("_")[0].to_upper(),18,PAPER,32)
		"hammer":
			poly([2,15,15,3,18,6,5,18],c)
			poly([8,4,14,0,18,2,24,9,20,12,14,5],steel)
		"saw":
			poly([6,3,24,8,23,13,20,11,18,13,15,11,13,13,10,11,6,12],steel)
			poly([0,1,8,2,7,14,1,12],c)
			poly([2,4,5,5,4,10,2,9],INK)
		"drill","welder":
			poly([2,2,15,2,16,9,10,9,8,16,2,16,5,9,2,9],c)
			poly([15,3,19,4,19,8,15,8],steel)
			stroke(Vector2(19,6),Vector2(24,9 if id=="welder" else 6),INK,3)
			stroke(Vector2(4,5),Vector2(9,5),INK)
			if id=="drill": poly([1,14,11,14,11,18,1,18],INK)
		"nail","screw":
			poly([2,17,15,3,13,1,16,0,23,7,21,9,19,7],c)
			if id=="screw":
				for i in 4:
					stroke(Vector2(6+i*2,11-i*2),Vector2(11+i*2,12-i*2),c,3)
		"cement":
			poly([5,1,19,1,18,4,22,15,20,17,3,17,2,14,6,4],c)
			poly([5,7,19,7,20,12,4,12],RUST)
		"pipe":
			poly([4,7,17,1,21,2,24,6,22,10,9,17],c)
			draw_circle(origin+Vector2(13,24),11,INK)
			draw_circle(origin+Vector2(13,24),9,c)
			draw_circle(origin+Vector2(13,24),6,PANEL)
		"mesh":
			for i in 6:
				stroke(Vector2(2+i*4,3),Vector2(2+i*4,16),PANEL)
			for i in 4:
				stroke(Vector2(2,3+i*4),Vector2(22,3+i*4),PANEL)
		"beam":
			poly([1,6,15,0,23,2,9,8],c.lightened(.3))
			poly([9,8,23,2,23,4,20,5,20,10,23,9,23,11,9,17],c.darkened(.35))
			poly([1,6,9,8,9,10,6,9,6,14,9,15,9,17,1,15,1,13,4,14,4,9,1,8],c)
		_:
			var h = 2 if id=="sheet" else (4 if id=="plank" else 7)
			poly([0,6,15,0,24,4,9,10],c.lightened(.2))
			poly([0,6,9,10,9,10+h,0,6+h],c)
			poly([9,10,24,4,24,4+h,9,10+h],c.darkened(.28))
			if id=="block":
				for x in [0,7]:
					poly([4+x,6-x*.4,9+x,4-x*.4,13+x,6-x*.4,8+x,8-x*.4],PANEL)
			if id=="plank":
				stroke(Vector2(5,6),Vector2(15,2),c.darkened(.3))

# Project the tape into HUD space so it stays legible at any distance.
func draw_tape():
	var cam = player.cam
	var a = build.tape_from
	var b = build.tape_to if build.tape_to!=null else build.point
	var length_text = "%.3f m" % a.distance_to(b)
	var near_plane = Plane(-cam.global_basis.z,cam.global_position-cam.global_basis.z*cam.near)
	var da = near_plane.distance_to(a)
	var db = near_plane.distance_to(b)
	if maxf(da,db)<=0:
		return
	if da<0:
		a = a.lerp(b,da/(da-db))
	elif db<0:
		b = b.lerp(a,db/(db-da))
	var start = cam.unproject_position(a)
	var end = cam.unproject_position(b)
	var tick = start.direction_to(end).orthogonal()*10
	if tick.is_zero_approx():
		return
	for width in [9.0,5.0]:
		var color = Color("302116") if width==9.0 else Color("ffda32")
		draw_line(start,end,color,width,true)
		for p in [start,end]:
			draw_line(p-tick,p+tick,color,width,true)
	# Keep the caption beside steep lines and above horizontal ones.
	var width = FONT.get_string_size(length_text,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x+16
	var center = (start+end)*.5
	if absf(tick.x)>absf(tick.y):
		center.x += (width*.5+18)*(-1 if center.x+width+18>size.x else 1)
	else:
		center.y -= 30
	var corner = (center-Vector2(width*.5,15)).round()
	draw_rect(Rect2(corner,Vector2(width,30)),Color("302116"))
	label(corner+Vector2(0,22),length_text,24,Color("ffda32"),width)

func _draw():
	if not opened and (build.tape_to!=null or (selected()=="tape" and build.tape_from!=null and build.measure!="")):
		draw_tape()
	var mid = (size*.5).floor()
	var b = bar()
	var grid = str(build.GRIDS[build.grid])+" m" if build.grid!=4 else "OFF"
	panel(Vector2(18,18),Vector2(104,38),Frames.RIBBON)
	label(Vector2(18,45),"OFFCUT",28,Frames.BROWN,104)
	panel(Vector2(124,18),Vector2(300,38))
	label(Vector2(124,44),"G   GRID  "+grid+"      T   "+("15 DEG" if build.snapping else "FREE")+"      F   "+("FLY" if player.flying else "WALK"),21,INK,300)
	panel(Vector2(size.x-192,18),Vector2(174,38),Frames.RIBBON)
	label(Vector2(size.x-192,44),"E    INVENTORY" if not opened else "E    BACK TO BUILD",21,Frames.BROWN,174)
	if opened:
		var t = tray()
		panel(t-Vector2(4,4),Vector2(608,377),Frames.PLANK,2)
		panel(t+Vector2(14,12),Vector2(181,41),Frames.RIBBON)
		label(t+Vector2(14,41),"STOCKROOM",28,Frames.BROWN,181)
		label(t+Vector2(195,39),"UNLIMITED   /   DRAG TO A SLOT" if order.size()<=15 else "WHEEL    /    PAGE "+str(page+1)+" OF "+str(ceili(order.size()/15.0))+"    /    DRAG TO SLOT",20,INK,390)
		for i in min(15,order.size()-page*15):
			var p = t+Vector2(14+i%5*115,59+floori(i/5.0)*87)
			var hover = Rect2(p,Vector2(111,83)).has_point(get_local_mouse_position())
			panel(p,Vector2(111,83),Frames.HOVER if hover else Frames.BUTTON,2)
			if hover:
				Frames.panel(self,Rect2(p,Vector2(111,83)),Frames.BRACKETS,2)
			icon(order[i+page*15],p+Vector2(55,26))
			label(p+Vector2(0,58),catalog[order[i+page*15]].title,19,Frames.BROWN if hover else INK,111)
		label(t+Vector2(0,348),"CTRL Z / Y   Undo / Redo         F5   Save         F9   Load         RMB   Cancel",20,INK,600)
	else:
		for d in [] if build.line.visible and selected()=="saw" else [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
			draw_line(mid+d*3,mid+d*10,INK,4)
			draw_line(mid+d*3,mid+d*9,PAPER,2)
		var status = build.measure
		if status=="" and build.target and build.world.data.has(build.target):
			status = build.world.catalog[build.world.data[build.target][0]].title+"   /   "+str(build.world.bodies[build.target].get_meta("members").size())+" pcs"
			if build.world.data[build.target][0]=="switch":
				status += "   /   V   Toggle"
			if selected()=="hand":
				status += "   /   "+("Anchored" if build.world.bodies[build.target].freeze else "Loose")
		if build.mark:
			status += "    MARKED   /   "+("Select input" if build.method=="wire" else "Select second")
		if selected()=="saw":
			status = "CUT   %.2f DEG    /    Shift + R   Fine    /    Shift + wheel   15 DEG" % rad_to_deg(build.blade)
		elif Input.is_key_pressed(KEY_R):
			status = "XYZ  (DEG)    %.0f   %.0f   %.0f" % [build.degrees().x,build.degrees().y,build.degrees().z]
		if Time.get_ticks_msec()<build.expires:
			status = build.note
		if build.welding:
			status = ""
		elif not build.held.is_empty() and not Input.is_key_pressed(KEY_R):
			status = "Click to place   /   RMB cancel" if build.allowed else "No clearance   /   RMB cancel"
		if status!="":
			var width = maxf(330,FONT.get_string_size(status,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x+32)
			var start = b+Vector2(320-floor(width*.5),-81)
			panel(start,Vector2(width,35),Frames.PLANK)
			label(start+Vector2(0,24),status,20,INK,width)
		var item = catalog[selected()]
		panel(b-Vector2(0,43),Vector2(638,40),Frames.PLANK)
		label(b+Vector2(14,-16),item.title.to_upper(),22,Frames.BROWN)
		label(b+Vector2(138,-16),"LMB   "+item.hint,20,INK)
		if item.size!=Vector3.ZERO:
			label(b+Vector2(365,-16),"R   Rotate    + Shift   Roll    X   Reset",19,INK)
	for i in slots.size():
		var p = b+Vector2(i*64,0)
		panel(p,Vector2(62,62),Frames.RIBBON if index==i else Frames.BUTTON)
		label(p+Vector2(11,18),str((i+1)%10),18,Frames.BROWN if i==index else INK)
		# Fit the 48x36 artwork into a 40x30 area below the shortcut.
		draw_set_transform(p+Vector2(31,35),0,Vector2.ONE*(40.0/48.0))
		icon(slots[i],Vector2.ZERO)
		draw_set_transform(Vector2.ZERO)
		if i==index:
			Frames.panel(self,Rect2(p,Vector2(62,62)).grow(3),Frames.BRACKETS,2)
	if drag!="":
		icon(drag,get_local_mouse_position())
