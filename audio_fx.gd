extends RefCounted

const DEFAULT=[100,0,0,0,0,0]
const LABELS=["Volume","Reverb","Echo","Bass","Mids","Treble"]
const MINIMUM=[0,0,0,-12,-12,-12]
const MAXIMUM=[200,100,100,12,12,12]

static func signature(c):
	for k in c.keys:
		for i in 6:
			if not is_equal_approx(k.v[i],DEFAULT[i]): return JSON.stringify([c.id,c.trim,c.len,c.keys])
	return ""

# Render from the start of the trimmed clip so seeks replay the same delay history.
static func render(data:PackedByteArray,rate:int,channels:int,c:Dictionary,sample_pose:Callable)->PackedByteArray:
	var start:=roundi(c.trim*rate)
	var frames:=mini(roundi(c.len*rate),data.size()/(channels*2)-start)
	var output:=PackedByteArray()
	if frames<=0: return output
	output.resize(frames*channels*2)
	var low_coeff:=1.0-exp(-TAU*250.0/rate)
	var high_coeff:=1.0-exp(-TAU*4000.0/rate)
	# Sample the editor's easing curves roughly every millisecond.
	var block:=maxi(1,rate/1000)
	var controls:=PackedFloat32Array()
	for i in range(0,frames+block,block):
		var p:Array=sample_pose.call(c,i/float(rate))
		for j in 6: controls.append(p[j]/100.0 if j<3 else db_to_linear(p[j]))
	for side in channels:
		var low:=0.0
		var body:=0.0
		var echo:=PackedFloat32Array()
		echo.resize(roundi(rate*0.30))
		var room:=PackedFloat32Array()
		room.resize(roundi(rate*0.08))
		var d1:=roundi(rate*0.0297)+side*13
		var d2:=roundi(rate*0.0371)+side*17
		var d3:=roundi(rate*0.0411)+side*19
		var d4:=roundi(rate*0.0533)+side*23
		var n:=room.size()
		var damp:=0.0
		var g:=PackedFloat32Array()
		var delta:=PackedFloat32Array()
		g.resize(6)
		delta.resize(6)
		for i in frames:
			if i%block==0:
				var index:=i/block*6
				for j in 6:
					g[j]=controls[index+j]
					delta[j]=(controls[index+j+6]-g[j])/block
			var dry:=float(data.decode_s16(((start+i)*channels+side)*2))
			# Complementary bands sum to the input at unity gain.
			low+=low_coeff*(dry-low)
			body+=high_coeff*(dry-body)
			var eq:=low*g[3]+(body-low)*g[4]+(dry-body)*g[5]
			var e:=i%echo.size()
			var repeat:=echo[e]
			echo[e]=eq+repeat*0.43
			# Diffuse, damped multi-tap feedback with slightly offset stereo reflections.
			var reflections:=(room[(i+n-d1)%n]+room[(i+n-d2)%n]-room[(i+n-d3)%n]+room[(i+n-d4)%n])*0.45
			damp+=0.65*(reflections-damp)
			room[i%n]=eq+0.49*damp
			var mixed:=(eq+g[2]*repeat+g[1]*damp)*g[0]
			output.encode_s16((i*channels+side)*2,clampi(roundi(mixed),-32768,32767))
			for j in 6: g[j]+=delta[j]
	return output
