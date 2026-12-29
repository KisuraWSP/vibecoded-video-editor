extends RefCounted

static func landscape(night:bool):
	var img=Image.create(960,540,false,Image.FORMAT_RGB8)
	var rng=RandomNumberGenerator.new()
	rng.seed=331 if night else 129
	var sky=Color("172353") if night else Color("59518e")
	var haze=Color("79dcdc") if night else Color("ffb06c")
	var light=Color("ddffff") if night else Color("fff2ad")
	var sx=350 if night else 602
	var hills=[]
	for i in 5:
		var noise=FastNoiseLite.new()
		noise.seed=rng.randi_range(1,2000)
		noise.frequency=0.003+i*0.001
		noise.fractal_octaves=6
		var edge=[]
		for x in 960:
			var h=245+i*45+noise.get_noise_1d(x)*108-absf(x-500)*0.24
			if i>=3: h-=pow(rng.randf(),5)*27
			edge.append(h)
		hills.append(edge)
	for y in 540:
		var ripple=rng.randf()
		for x in 960:
			var water=y>350
			var u=x
			var v=y
			if water:
				v=350-int((y-350)*0.68+ripple*11)
				u=clampi(x+int(13*sin(y*52+x*0.03)+rng.randf()*5),0,959)
			var d=Vector2(u-sx,v-178).length()
			var col=sky.lerp(haze,minf(1,v/280.0)).lerp(light,0.45*exp(-d/105))
			if d<62 or (night and rng.randf()<0.0015): col=light
			for i in 5:
				if v>hills[i][u]:
					col=haze.lerp(Color("0d1229"),0.33+i*0.16)
					if not night: col=col.lerp(Color("aa345a"),0.32-i*0.08)
			if water:
				col=col.lerp(sky,0.24+ripple*0.24)
				if absf(u-sx)<rng.randf()*84 and ripple>0.55: col=col.lerp(light,0.65)
				if y>hills[4][x]+60 or y>520+sin(x*0.013)*22-rng.randf()*5: col=Color("101329")
			var grain=rng.randf_range(-0.018,0.018)
			img.set_pixel(x,y,col+Color(grain,grain,grain,0))
	return ImageTexture.create_from_image(img)

static func music():
	var data=PackedByteArray()
	data.resize(12*24000*2)
	for i in 12*24000:
		var t=i/24000.0
		var a=fmod(t,0.5)
		var freq=[220,330,440,494,392,330,294,330][int(t*2)%8]
		var tone=sin(TAU*freq*t)*sin(a*TAU)*exp(-4*a)+0.24*sin(TAU*110*t)*sin(PI*t)
		data.encode_s16(i*2,int(tone*12000))
	var wav=AudioStreamWAV.new()
	wav.mix_rate=24000
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.data=data
	wav.save_to_wav("user://Drift.wav")
