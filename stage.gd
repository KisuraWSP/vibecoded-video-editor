extends Node2D

var editor
func _draw():
	draw_rect(Rect2(0,0,960,540),Color.BLACK)
	var t=editor.time
	for layer in editor.doc.layers.size():
		if editor.doc.layers[layer]: draw_layer(layer,t)
	for lane in editor.doc.titles.size():
		if editor.doc.titles[lane]: draw_titles(lane,t)

func draw_layer(layer,t):
	for c in editor.doc.clips:
		if c.has("text") or c.track!=0 or c.layer!=layer or t<c.start or t>=c.start+c.len: continue
		var tex=editor.frame(c,t-c.start+c.trim)
		if not tex: continue
		var p=editor.pose(c,t-c.start)
		var alpha=p[4]/100.0
		var f=clampf((t-c.start)/c.fade,0,1)
		var sz=tex.get_size()
		var scale_factor=minf(960/sz.x,540/sz.y)*p[2]/100
		var pos=Vector2(480+p[0],270+p[1])
		match int(c.fx):
			1: alpha*=f
			2: pos.x+=960*(1-f)
			3: scale_factor*=1.5-0.5*f; alpha*=f
		draw_set_transform(pos,deg_to_rad(p[3]),Vector2.ONE*scale_factor)
		draw_texture(tex,-sz/2,Color(1,1,1,alpha))
		draw_set_transform(Vector2.ZERO)

func draw_titles(lane,t):
	for c in editor.doc.clips:
		if not c.has("text") or c.layer!=lane or t<c.start or t>=c.start+c.len: continue
		var p=editor.pose(c,t-c.start)
		var face=editor.typeface(c.family)
		var colour=Color(p[6],p[7],p[8],p[4]/100.0)
		# Rasterize glyphs at output density while keeping coordinates in preview units.
		var scale_factor=p[2]/100.0
		var pixels=clampi(roundi(p[5]*scale_factor*editor.view.size.x/960.0),1,1024)
		var lines=c.text.split("\n")
		var height=face.get_height(pixels)
		var baseline=face.get_ascent(pixels)-lines.size()*height/2
		draw_set_transform(Vector2(480+p[0],270+p[1]),deg_to_rad(p[3]),Vector2.ONE*p[5]*scale_factor/pixels)
		for line in lines:
			var width=face.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
			draw_string(face,Vector2(-width/2,baseline),line,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,colour)
			baseline+=height
		draw_set_transform(Vector2.ZERO)
