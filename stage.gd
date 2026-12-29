extends Node2D

var editor
const FILTER=preload("res://effects.gdshader")
var sprites=[]
var used=0

func _ready():
	var background=ColorRect.new()
	background.color=Color.BLACK
	background.size=Vector2(960,540)
	background.z_index=-2
	add_child(background)

func sync():
	used=0
	for layer in editor.doc.layers.size():
		if editor.doc.layers[layer]: draw_layer(layer,editor.time)
	for i in range(used,sprites.size()):
		sprites[i].hide()
		sprites[i].texture=null
	queue_redraw()

func next_sprite():
	if used==sprites.size():
		var sprite=Sprite2D.new()
		sprite.z_index=-1
		sprite.texture_repeat=CanvasItem.TEXTURE_REPEAT_DISABLED
		sprite.material=ShaderMaterial.new()
		sprite.material.shader=FILTER
		add_child(sprite)
		sprites.append(sprite)
	used+=1
	return sprites[used-1]

func _draw():
	var t=editor.time
	for lane in editor.doc.titles.size():
		if editor.doc.titles[lane]: draw_titles(lane,t)

func draw_layer(layer,t):
	for c in editor.doc.clips:
		if c.has("text") or c.track!=0 or c.layer!=layer or t<c.start or t>=c.start+c.len: continue
		var p=editor.pose(c,t-c.start)
		var tex=editor.frame(c,t-c.start+c.trim,p[5]>0)
		if not tex: continue
		var alpha=p[4]/100.0
		var f=clampf((t-c.start)/c.fade,0,1)
		var sz=tex.get_size()
		var scale_factor=minf(960/sz.x,540/sz.y)*p[2]/100
		var pos=Vector2(480+p[0],270+p[1])
		match int(c.fx):
			1: alpha*=f
			2: pos.x+=960*(1-f)
			3: scale_factor*=1.5-0.5*f; alpha*=f
		var sprite=next_sprite()
		sprite.show()
		sprite.texture=tex
		sprite.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if p[5]>0 else CanvasItem.TEXTURE_FILTER_LINEAR
		sprite.position=pos
		sprite.rotation=deg_to_rad(p[3])
		sprite.scale=Vector2.ONE*scale_factor
		sprite.modulate.a=alpha
		var mat=sprite.material
		mat.set_shader_parameter("radius",p[5]/scale_factor)
		mat.set_shader_parameter("brightness",p[6]/100.0)
		mat.set_shader_parameter("contrast",p[7]/100.0)
		mat.set_shader_parameter("saturation",p[8]/100.0)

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
