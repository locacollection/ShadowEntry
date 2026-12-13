extends RefCounted
## Union of convex plan polygons into non-overlapping trapezoids.
## X events include every crossing; within each slab interval order is invariant.
## A ring remains a ring: holes are never filled by treating a contour as a solid.
const EPS := 0.00001

static func slabs(polygons: Array[PackedVector2Array]) -> Array[Dictionary]:
	var edges: Array[Dictionary] = []
	var xs: Array[float] = []
	for polygon in polygons:
		for i in range(polygon.size()):
			var a := polygon[i]
			var b := polygon[(i+1)%polygon.size()]
			xs.append(a.x)
			edges.append({"a":a,"b":b})
	for i in range(edges.size()):
		var a: Vector2 = edges[i]["a"]
		var b: Vector2 = edges[i]["b"]
		for j in range(i+1,edges.size()):
			var c: Vector2 = edges[j]["a"]
			var d: Vector2 = edges[j]["b"]
			if maxf(a.x,b.x)<minf(c.x,d.x)-EPS or maxf(c.x,d.x)<minf(a.x,b.x)-EPS:
				continue
			var hit: Variant = Geometry2D.segment_intersects_segment(a,b,c,d)
			if hit is Vector2:
				xs.append(hit.x)
	xs.sort()
	var unique: Array[float] = []
	for x in xs:
		if unique.is_empty() or x-unique[-1]>EPS:
			unique.append(x)
	var result: Array[Dictionary] = []
	for i in range(unique.size()-1):
		var left := unique[i]
		var right := unique[i+1]
		var mid := (left+right)*0.5
		var ranges: Array[Dictionary] = []
		for poly in polygons:
			var crossings: Array[Dictionary] = []
			for j in range(poly.size()):
				var a := poly[j]
				var b := poly[(j+1)%poly.size()]
				if mid<=minf(a.x,b.x) or mid>=maxf(a.x,b.x):
					continue
				var slope := (b.y-a.y)/(b.x-a.x)
				crossings.append({"m":a.y+(mid-a.x)*slope,"l":a.y+(left-a.x)*slope,"r":a.y+(right-a.x)*slope})
			if crossings.size()<2:
				continue
			crossings.sort_custom(func(a: Dictionary,b: Dictionary): return a["m"]<b["m"])
			ranges.append({"low":crossings[0],"high":crossings[-1]})
		ranges.sort_custom(func(a: Dictionary,b: Dictionary): return a["low"]["m"]<b["low"]["m"])
		var merged: Array[Dictionary] = []
		for interval in ranges:
			if merged.is_empty() or float(interval["low"]["m"])>float(merged[-1]["high"]["m"])+EPS:
				merged.append(interval)
			elif float(interval["high"]["m"])>float(merged[-1]["high"]["m"]):
				merged[-1]["high"]=interval["high"]
		result.append({"left":left,"right":right,"ranges":merged})
	return result

static func endpoint(slab: Dictionary, side: String) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if slab.is_empty():
		return result
	for interval in slab["ranges"]:
		var lo := float(interval["low"][side])
		var hi := float(interval["high"][side])
		if hi-lo>EPS:
			result.append(Vector2(lo,hi))
	return result

## Subtract sorted disjoint interval sets to expose only exterior slab faces.
static func difference(source: Array[Vector2], other: Array[Vector2]) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for span in source:
		var cursor := span.x
		for block in other:
			if block.y<=cursor+EPS:
				continue
			if block.x>=span.y-EPS:
				break
			if block.x>cursor+EPS:
				result.append(Vector2(cursor,minf(block.x,span.y)))
			cursor=maxf(cursor,block.y)
			if cursor>=span.y-EPS:
				break
		if cursor<span.y-EPS:
			result.append(Vector2(cursor,span.y))
	return result
