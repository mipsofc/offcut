extends RefCounted

# Each part is a convex shell with outward, counterclockwise faces.
static func prism(points: Array) -> Array:
	var shell = []
	for indices in [[0,4,6,2],[1,3,7,5],[0,1,5,4],[2,6,7,3],[0,2,3,1],[4,5,7,6]]:
		var face = []
		for i in indices:
			face.append(points[i])
		shell.append(face)
	return shell

static func box(s: Vector3, center = Vector3.ZERO) -> Array:
	var points = []
	for i in 8:
		points.append(center + s * Vector3(1 if i&1 else -1,1 if i&2 else -1,1 if i&4 else -1)*0.5)
	return prism(points)

static func model(id, s):
	var parts = []
	match id:
		"switch","lamp","and_gate","or_gate","not_gate":
			parts.append(box(Vector3(s.x,s.y,.06),Vector3(0,0,-.05)))
			if id=="lamp":
				parts.append(box(Vector3(.28,.20,.07),Vector3(0,0,.015)))
				parts.append(box(Vector3(.23,.15,.03),Vector3(0,0,.065)))
			elif id=="switch":
				parts.append(box(Vector3(.15,.20,.04)))
				parts.append(box(Vector3(.11,.10,.06),Vector3(0,.04,.05)))
			else:
				parts.append(box(Vector3(.19,.17,.10),Vector3(0,0,.03)))
				for y in [0] if id=="not_gate" else [-.055,.055]:
					parts.append(box(Vector3(.06,.035,.04),Vector3(-.125,y,0)))
				parts.append(box(Vector3(.06,.035,.04),Vector3(.125,0,0)))
		"panel":
			var pitch = s.y/14
			for row in 14:
				parts.append(box(Vector3(s.x,pitch-.008,.05),Vector3(0,(row-6.5)*pitch,.02)))
			for x in [-1,0,1]:
				parts.append(box(Vector3(.09,s.y-.008,.04),Vector3(x*(s.x*.5-.07),0,-.025)))
		"beam":
			for sign_y in [-1,1]:
				parts.append(box(Vector3(2,.04,.3),Vector3(0,.18*sign_y,0)))
			parts.append(box(Vector3(2,.32,.04)))
		"pipe":
			for j in 16:
				var points = []
				for i in 8:
					var angle = TAU*(j+(1 if i&4 else 0))/16
					var radius = .2 if i&2 else .16
					points.append(Vector3(1 if i&1 else -1,cos(angle)*radius,sin(angle)*radius))
				parts.append(prism(points))
		"mesh":
			for i in 11:
				parts.append(box(Vector3(.02,1,.02),Vector3((i-5)*.198,0,.01)))
			for i in 6:
				parts.append(box(Vector3(2,.02,.02),Vector3(0,(i-2.5)*.196,-.01)))
		"block":
			for k in [-1,1]:
				parts.append(box(Vector3(1,.5,.08),Vector3(0,0,k*.21)))
			for k in [-1,0,1]:
				parts.append(box(Vector3(.08,.5,.34),Vector3(k*.46,0,0)))
		_:
			parts.append(box(s))
	return parts

static func transformed(parts, t: Transform3D):
	var result = parts.duplicate(true)
	for shell in result:
		for face in shell:
			for i in face.size():
				face[i] = t * face[i]
	return result

static func bounds(parts):
	var b = AABB(parts[0][0][0],Vector3.ZERO)
	for shell in parts:
		for face in shell:
			for p in face:
				b = b.expand(p)
	return b

static func normal(f):
	var n = Vector3.ZERO
	for i in range(2,f.size()):
		n += (f[i-1]-f[0]).cross(f[i]-f[0])
	return n.normalized()

static func unique_add(a,p):
	for v in a:
		if v.distance_squared_to(p)<1e-10:
			return
	a.append(p)

static func clip(parts, plane: Plane):
	var out = []
	for shell in parts:
		var next = []
		var cap = []
		var low = INF
		var high = -INF
		for face in shell:
			var polygon = []
			for i in face.size():
				var a = face[i-1]
				var b = face[i]
				var da = plane.distance_to(a)
				var db = plane.distance_to(b)
				low = min(low,db)
				high = max(high,db)
				if da*db < 0:
					var hit = a.lerp(b,da/(da-db))
					unique_add(polygon,hit)
					unique_add(cap,hit)
				if abs(db)<.000005:
					unique_add(cap,b)
				if db<=0:
					unique_add(polygon,b)
			if polygon.size()>=3 and normal(polygon)!=Vector3.ZERO:
				next.append(polygon)
		if low>=-.0001:
			continue
		if high<=.0001:
			out.append(shell)
		elif cap.size()>=3 and next.size()>=3:
			var c = Vector3.ZERO
			for v in cap:
				c += v
			c /= cap.size()
			var u = (cap[0]-c).normalized()
			var w = plane.normal.cross(u)
			cap.sort_custom(func(a,b): return atan2(w.dot(a-c),u.dot(a-c)) < atan2(w.dot(b-c),u.dot(b-c)))
			next.append(cap)
			out.append(next)
	return out

static func contains(shell,p,eps=.001):
	for f in shell:
		if normal(f).dot(p-f[0])>eps:
			return false
	return true

# Separating axes are face normals and pairs of nonparallel edges.
static func axis_add(axes,v):
	if v.length_squared()<1e-10:
		return
	v = v.normalized()
	for a in axes:
		if abs(a.dot(v))>.9999999:
			return
	axes.append(v)

static func prepare(shell):
	var axes = []
	var edges = []
	var verts = []
	for f in shell:
		axis_add(axes,normal(f))
		for i in f.size():
			axis_add(edges,f[i]-f[i-1])
			unique_add(verts,f[i])
	return [axes,edges,verts,bounds([shell])]

static func interval(points,axis):
	var r = Vector2(INF,-INF)
	for v in points:
		var d = axis.dot(v)
		r.x = min(r.x,d)
		r.y = max(r.y,d)
	return r

static func overlaps(a,b):
	if not a[3].intersects(b[3]):
		return false
	var axes = a[0]+b[0]
	for e in a[1]:
		for other in b[1]:
			axis_add(axes,e.cross(other))
	for axis in axes:
		var x = interval(a[2],axis)
		var y = interval(b[2],axis)
		if min(x.y,y.y)-max(x.x,y.x)<.0002:
			return false
	return true

# Clip each boundary edge to the other solid to locate the actual seam.
static func seam(a,b):
	var hits = []
	for pair in [[a,b],[b,a]]:
		for f in pair[0]:
			for i in f.size():
				var p = f[i-1]
				var q = f[i]
				var lo = 0.0
				var hi = 1.0
				for side in pair[1]:
					var n = normal(side)
					var d = n.dot(p-side[0])
					var end = n.dot(q-side[0])
					if min(d,end)>.0003:
						lo = 2
						break
					if d>.0003:
						lo = max(lo,d/(d-end))
					elif end>.0003:
						hi = min(hi,d/(d-end))
				if lo<=hi+.0001:
					unique_add(hits,p.lerp(q,lo))
					unique_add(hits,p.lerp(q,hi))
	return hits
