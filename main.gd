extends Control

const AudioFX=preload("res://audio_fx.gd")
var audio_cache={}
var channel_mode=false
const Samples=preload("res://samples.gd")
const Stage=preload("res://stage.gd")
const PROXY_FPS=24
const SIZES=[Vector2i(960,540),Vector2i(1280,720),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]
const RATES=[24,25,30,50,60]
var layer=0
var video_row=0
var settings=ConfirmationDialog.new()
var resolution=OptionButton.new()
var rate=OptionButton.new()
var confirm_delete=ConfirmationDialog.new()
var sources={}
var fps:int:
	get: return int(doc.fps)
const FX=["None","Dissolve","Slide left","Zoom"]
const EASE=["Linear","Ease in","Ease out","Smooth","Hold","Custom"]
const NEUTRAL=[0,0,100,100]
const EFFECT_LABELS=["Blur","Brightness","Contrast","Saturation"]
const EFFECT_MIN=[0,-100,0,0]
const EFFECT_MAX=[40,100,250,250]
var show_effects=false
const LABELS=["Position X","Position Y","Scale","Rotation","Opacity"]
const MINT=Color("68ebcd")
const SUB=Color("929baa")
const WHITE=Color("edf0f6")
const LINE=Color("2c303b")
const PANEL=Color("191c24")
const DARK=Color("101218")
var doc={"titles":[],"layers":[true,true],"fps":24,"resolution":2,"clips":[],"media":[],"channels":[],"title":"Alpine dusk"}
var assets={}
var players=[]
var time=0.0
var playing=false
var selected=0
var channel=1
var zoom=78.0
var scroll=0.0
var row=0
var view=SubViewport.new()
var stage=Stage.new()
var ff="ffmpeg"
var history=[]
var future=[]
var hits=[]
var drag=[]
var status=""
var busy=false
var worker=Thread.new()
var font=SystemFont.new()
var bold=SystemFont.new()
var file_action=""
var dialog=FileDialog.new()
var prompt_box=ConfirmationDialog.new()
var entry=LineEdit.new()
var on_name:Callable
var testing=false

var text_lane=0
var text_row=0
var text_dialog=ConfirmationDialog.new()
var wording=TextEdit.new()
var family=OptionButton.new()
var point_size=SpinBox.new()
var ink=ColorPickerButton.new()
var destination=OptionButton.new()
var editing_text=false
var typefaces={}
var preview_rect=Rect2()
var pending_text_delete=-1

func typeface(name_string):
	if not typefaces.has(name_string):
		var face=SystemFont.new()
		face.font_names=[name_string,"Arial","DejaVu Sans"]
		typefaces[name_string]=face
	return typefaces[name_string]

func setup_text():
	add_child(text_dialog)
	text_dialog.title="Text clip"
	text_dialog.ok_button_text="Apply"
	text_dialog.confirmed.connect(apply_text)
	var stack=VBoxContainer.new()
	text_dialog.add_child(stack)
	stack.custom_minimum_size.x=460
	stack.add_theme_constant_override("separation",9)
	wording.custom_minimum_size.y=112
	wording.placeholder_text="Enter a title or caption"
	wording.text_changed.connect(func(): text_dialog.get_ok_button().disabled=wording.text.strip_edges().is_empty())
	stack.add_child(wording)
	var names=OS.get_system_fonts()
	names.sort()
	for face in names: family.add_item(face)
	if names.is_empty(): family.add_item("Arial")
	family.fit_to_longest_item=false
	family.item_selected.connect(func(_index): update_sample())
	point_size.min_value=4
	point_size.max_value=400
	point_size.step=0.1
	ink.edit_alpha=false
	ink.color_changed.connect(func(_colour): update_sample())
	for pair in [["Font",family],["Size at playhead",point_size],["Colour at playhead",ink],["Text track",destination]]:
		var line=HBoxContainer.new()
		stack.add_child(line)
		var caption=Label.new()
		caption.text=pair[0]
		caption.custom_minimum_size.x=170
		line.add_child(caption)
		pair[1].size_flags_horizontal=Control.SIZE_EXPAND_FILL
		line.add_child(pair[1])

func update_sample():
	wording.add_theme_font_override("font",typeface(family.text))
	wording.add_theme_font_size_override("font_size",24)
	wording.add_theme_color_override("font_color",ink.color)

func open_text(edit):
	editing_text=edit
	var c=current() if edit else null
	var values=pose(c,time-c.start) if edit else [0,0,100,0,100,54,1,1,1]
	wording.text=c.text if edit else "Your title"
	text_dialog.get_ok_button().disabled=false
	var face=c.family if edit else "Helvetica Neue"
	family.select(0)
	for i in family.item_count:
		if family.get_item_text(i)==face: family.select(i); break
	point_size.value=values[5]
	ink.color=Color(values[6],values[7],values[8])
	destination.clear()
	for i in doc.titles.size(): destination.add_item("T%d"%(i+1))
	destination.add_item("+ New text track")
	destination.select(int(c.layer) if edit else text_lane)
	update_sample()
	text_dialog.popup_centered()
	wording.grab_focus()
	wording.select_all()

func target_text(index):
	text_lane=clampi(index,0,maxi(0,doc.titles.size()-1))
	text_row=clampi(text_row,maxi(0,text_lane-1),mini(text_lane,maxi(0,doc.titles.size()-2)))

func apply_text():
	if wording.text.strip_edges().is_empty(): return
	checkpoint()
	if destination.selected==doc.titles.size(): doc.titles.append(true)
	target_text(destination.selected)
	var c=current()
	if not editing_text:
		c={"id":"","track":0,"start":time,"len":3.0,"trim":0.0,"fx":0,"fade":1.0,"keys":[{"at":0.0,"v":[0,0,100,0,100,54,1,1,1],"ease":3,"curve":[0.2,0.8]}]}
		selected=doc.clips.size()
		doc.clips.append(c)
	c.layer=text_lane
	c.text=wording.text
	c.family=family.text
	var v=pose(c,time-c.start)
	if not editing_text or absf(v[5]-point_size.value)>0.051 or not Color(v[6],v[7],v[8]).is_equal_approx(ink.color):
		var k=key_at(c,true)
		k.v[5]=point_size.value
		k.v[6]=ink.color.r
		k.v[7]=ink.color.g
		k.v[8]=ink.color.b
	rebuild()

func remove_text_lane(index):
	checkpoint()
	doc.titles.remove_at(index)
	for i in range(doc.clips.size()-1,-1,-1):
		var c=doc.clips[i]
		if not c.has("text"): continue
		if c.layer==index: doc.clips.remove_at(i)
		elif c.layer>index: c.layer-=1
	selected=-1
	rebuild()


func _ready():
	get_window().min_size=Vector2i(960,610)
	font.font_names=["Helvetica Neue","Arial","DejaVu Sans"]
	bold.font_names=font.font_names
	bold.font_weight=650
	for path in [ProjectSettings.globalize_path("res://.tools/imageio_ffmpeg/binaries/ffmpeg-macos-aarch64-v9.0"),"/opt/homebrew/bin/ffmpeg","/usr/local/bin/ffmpeg","/usr/bin/ffmpeg"]:
		if FileAccess.file_exists(path): ff=path; break
	add_child(view)
	view.size=Vector2i(960,540)
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	view.add_child(stage)
	stage.editor=self
	setup_text()
	setup_settings()
	add_child(dialog)
	dialog.access=FileDialog.ACCESS_FILESYSTEM
	dialog.current_dir=OS.get_system_dir(OS.SYSTEM_DIR_MOVIES)
	dialog.file_selected.connect(file_chosen)
	add_child(prompt_box)
	prompt_box.add_child(entry)
	entry.custom_minimum_size.x=300
	prompt_box.confirmed.connect(func(): if entry.text.strip_edges()!="": on_name.call(entry.text.strip_edges()); refresh())
	entry.text_submitted.connect(func(_s): prompt_box.hide(); prompt_box.confirmed.emit())
	doc.channels=[{"name":"Music","gain":75,"mute":false},{"name":"Voice","gain":100,"mute":false}]
	for night in [false,true]:
		var id="Blue hour" if night else "Golden hour"
		assets[id]={"tex":Samples.landscape(night),"len":6.5,"audio":false}
		doc.media.append(id)
	Samples.music()
	var song=ProjectSettings.globalize_path("user://Drift.wav")
	assets[song]=sound(song)
	doc.media.append(song)
	var first=clip("Golden hour",0,0)
	first.keys.append({"at":6.458333333333333,"v":[-20,0,126,0,100]+NEUTRAL,"ease":3,"curve":[0.2,0.8]})
	var second=clip("Blue hour",0,5.5)
	second.fx=1
	second.layer=1
	doc.clips=[first,second,clip(song,1,0)]
	rebuild()
	testing="--test" in OS.get_cmdline_user_args()
	if testing: test_editor.call_deferred()

func setup_settings():
	add_child(confirm_delete)
	confirm_delete.title="Remove video track"
	confirm_delete.ok_button_text="Remove"
	confirm_delete.confirmed.connect(remove_layer)
	add_child(settings)
	settings.title="Export MP4"
	settings.ok_button_text="Choose file…"
	var stack=VBoxContainer.new()
	settings.add_child(stack)
	stack.custom_minimum_size.x=340
	stack.add_theme_constant_override("separation",10)
	for pair in [["Resolution",resolution],["Frame rate",rate]]:
		var caption=Label.new()
		caption.text=pair[0]
		stack.add_child(caption)
		stack.add_child(pair[1])
	for dims in SIZES:
		resolution.add_item("%dp     ·     %d × %d"%[dims.y,dims.x,dims.y])
	for value in RATES: rate.add_item("%d fps"%value)
	settings.confirmed.connect(func():
		doc.resolution=resolution.selected
		doc.fps=RATES[rate.selected]
		refresh()
		browse("Export"))

func select_layer(index):
	layer=clampi(index,0,doc.layers.size()-1)
	video_row=clampi(video_row,maxi(0,layer-1),mini(layer,maxi(0,doc.layers.size()-2)))

func remove_layer():
	if pending_text_delete>=0:
		remove_text_lane(pending_text_delete)
		return
	if doc.layers.size()==1: return
	checkpoint()
	doc.layers.remove_at(layer)
	for i in range(doc.clips.size()-1,-1,-1):
		var c=doc.clips[i]
		if c.track or c.has("text"): continue
		if c.layer==layer: doc.clips.remove_at(i)
		elif c.layer>layer: c.layer-=1
	selected=-1
	rebuild()

func clip(id,tr,start):
	return {"layer":layer if not tr else 0,"id":id,"track":tr,"start":start,"len":assets[id].len,"trim":0.0,"fx":0,"fade":1.0,"keys":[{"at":0.0,"v":AudioFX.DEFAULT.duplicate() if tr else [0,0,100,0,100]+NEUTRAL,"ease":3,"curve":[0.2,0.8]}]}

static func curve(k,f):
	match int(k.ease):
		1: return f*f*f
		2: return 1-pow(1-f,3)
		3: return f*f*(3-2*f)
		4: return 0.0 if f<1 else 1.0
		5: return 3*(1-f)*(1-f)*f*k.curve[0]+3*(1-f)*f*f*k.curve[1]+f*f*f
	return f

static func pose(c,t):
	var a=c.keys[0]
	if t<=a.at: return a.v.duplicate()
	for b in c.keys.slice(1):
		if t<b.at:
			var v=[]
			var f=curve(a,(t-a.at)/(b.at-a.at))
			for j in a.v.size(): v.append(lerpf(a.v[j],b.v[j],f))
			return v
		a=b
	return a.v.duplicate()

func current():
	return doc.clips[selected] if selected>=0 and selected<doc.clips.size() else null

func key_at(c,create=false):
	var t=clampf(time-c.start,0,c.len)
	var prev=c.keys[0]
	for k in c.keys:
		if absf(t-k.at)<0.0001: return k
		if k.at<t: prev=k
	if not create: return null
	var k=prev.duplicate(true)
	k.v=pose(c,t)
	k.at=t
	c.keys.append(k)
	c.keys.sort_custom(func(a,b): return a.at<b.at)
	return k

func duration():
	var end=0.0
	for c in doc.clips: end=maxf(end,c.start+c.len)
	return end

func filtered_texture(a,blur):
	if blur and not a.get("mips",false):
		var img=a.tex.get_image()
		img.generate_mipmaps()
		a.tex=ImageTexture.create_from_image(img)
		a.mips=true
	return a.tex

func frame(c,t,blur=false):
	var a=assets[c.id]
	if not a.has("dir"): return filtered_texture(a,blur)
	var prefix=a.dir+"/"
	var sample_rate=PROXY_FPS
	var count=roundi(a.len*sample_rate)
	if sources.has(c.id):
		a=sources[c.id]
		prefix=a.prefix
		sample_rate=fps
		count=a.count
	var index=clampi(floori(t*sample_rate+0.00001)+1,1,count)
	if index!=a.index:
		var img=Image.load_from_file(prefix+"%06d.jpg"%index)
		if not img:
			render_error=true
			return null
		if blur: img.generate_mipmaps()
		a.mips=blur
		a.tex=ImageTexture.create_from_image(img)
		a.index=index
	return filtered_texture(a,blur)

func sound(path):
	var wav=AudioStreamWAV.load_from_file(path)
	if not wav: return {}
	var data=wav.data
	var peaks=[]
	var step=maxi(1,data.size()/1200)
	for i in 1200:
		var peak=0
		for j in range(i*step,mini(data.size()-1,(i+1)*step),18):
			peak=maxi(peak,absi(data.decode_s16(j-j%2)))
		peaks.append(peak/32768.0)
	return {"audio":true,"wav":wav,"len":wav.get_length(),"peaks":peaks,"path":path}

func refresh():
	stage.sync()
	queue_redraw()

func checkpoint():
	history.append(doc.duplicate(true))
	if history.size()>80: history.pop_front()
	future.clear()
	status=""

func restore(src,dst):
	if src.is_empty(): return
	dst.append(doc)
	doc=src.pop_back()
	selected=mini(selected,doc.clips.size()-1)
	channel=clampi(channel,0,doc.channels.size())
	rebuild()

func rebuild():
	target_text(text_lane)
	select_layer(layer)
	for p in players: p.stop(); p.queue_free()
	players.clear()
	for c in doc.clips:
		var p=AudioStreamPlayer.new()
		add_child(p)
		if c.track>0: p.stream=assets[c.id].wav
		players.append(p)
	row=clampi(row,0,maxi(0,doc.channels.size()-2))
	seek(minf(time,duration()))

# Render only modified clips. Channel gain and mute remain independent.
func prepare_audio():
	var used={}
	for i in doc.clips.size():
		var c=doc.clips[i]
		if not c.track: continue
		var wav=assets[c.id].wav
		var key=AudioFX.signature(c)
		if key=="":
			players[i].stream=wav
			continue
		if not audio_cache.has(key):
			busy=true
			status="Preparing audio effects…"
			queue_redraw()
			worker.start(AudioFX.render.bind(wav.data,wav.mix_rate,2 if wav.stereo else 1,c.duplicate(true),pose))
			while worker.is_alive(): await get_tree().process_frame
			var data=worker.wait_to_finish()
			busy=false
			status=""
			if not data is PackedByteArray or data.is_empty():
				status="Could not process audio"
				queue_redraw()
				return false
			var processed=AudioStreamWAV.new()
			processed.mix_rate=wav.mix_rate
			processed.stereo=wav.stereo
			processed.format=AudioStreamWAV.FORMAT_16_BITS
			processed.data=data
			audio_cache[key]=processed
		players[i].stream=audio_cache[key]
		used[key]=audio_cache[key]
	audio_cache=used
	return true

func sync_audio(force=false):
	for i in players.size():
		var p=players[i]
		if not p.stream: continue
		var c=doc.clips[i]
		var ch=doc.channels[int(c.track)-1]
		p.volume_db=linear_to_db(maxf(0.0001,ch.gain/100.0))
		if not playing or ch.mute or ch.gain==0 or time<c.start or time>=c.start+c.len: p.stop()
		elif force or not p.playing: p.play(time-c.start+(c.trim if p.stream==assets[c.id].wav else 0.0))

func seek(t,snap=true):
	time=maxf(0,round(t*fps)/float(fps) if snap else t)
	sync_audio(true)
	refresh()

func toggle():
	if not playing and not await prepare_audio(): return
	playing=!playing
	if playing and time>=duration(): time=0; scroll=0
	sync_audio(true)
	refresh()

func _process(dt):
	if playing:
		time+=dt
		if time>=duration(): playing=false; time=duration()
		if time<scroll or time>scroll+(size.x-190)/zoom: scroll=time
		sync_audio()
		refresh()

func run_ff(args):
	var errors=[]
	var code=OS.execute(ff,PackedStringArray(["-nostdin","-loglevel","error","-y"]+args),errors,true)
	if code!=0: print(errors)
	return code==0

func load_asset(path):
	if assets.has(path): return true
	if not FileAccess.file_exists(path): return false
	if path.get_extension().to_lower() in ["png","jpg","jpeg","webp"]:
		var img=Image.load_from_file(path)
		if not img: return false
		assets[path]={"audio":false,"len":5.0,"tex":ImageTexture.create_from_image(img)}
		return true
	var dir=ProjectSettings.globalize_path("user://"+(path+str(FileAccess.get_modified_time(path))).md5_text())
	DirAccess.make_dir_recursive_absolute(dir)
	var audio=path.get_extension().to_lower() in ["wav","mp3","aac","flac","ogg","m4a"]
	var out=dir+"/audio.wav"
	var args=["-i",path]
	if not audio: args+=["-an","-vf","fps=24,scale=960:540:force_original_aspect_ratio=decrease","-q:v","2",dir+"/%06d.jpg"]
	if audio: args+=["-vn","-ac","2","-ar","44100",out]
	if not FileAccess.file_exists(dir+"/ready") and not run_ff(args): return false
	if audio:
		var a=sound(out)
		if a.is_empty(): return false
		assets[path]=a
	else:
		var count=0
		while FileAccess.file_exists(dir+"/%06d.jpg"%(count+1)): count+=1
		if count==0: return false
		var tex=ImageTexture.create_from_image(Image.load_from_file(dir+"/000001.jpg"))
		assets[path]={"audio":false,"dir":dir,"index":1,"tex":tex,"thumb":tex,"len":count/24.0}
		if not FileAccess.file_exists(dir+"/ready"): run_ff(["-i",path,"-vn","-ac","2","-ar","44100",out])
		if FileAccess.file_exists(out) and FileAccess.get_size(out)>44:
			var a=sound(out)
			if not a.is_empty(): assets[out]=a; assets[path].soundtrack=out
	FileAccess.open(dir+"/ready",FileAccess.WRITE).close()
	return true

func browse(kind):
	file_action=kind
	dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE if kind in ["Save","Export"] else FileDialog.FILE_MODE_OPEN_FILE
	dialog.filters=PackedStringArray([{"Import":"*.mp4,*.mov,*.mkv,*.webm,*.avi,*.png,*.jpg,*.jpeg,*.webp,*.wav,*.mp3,*.aac,*.flac,*.ogg,*.m4a ; Media","Save":"*.framebay","Open":"*.framebay","Export":"*.mp4"}[kind]])
	dialog.title=kind
	dialog.current_file=doc.title+(".mp4" if kind=="Export" else ".framebay") if kind in ["Save","Export"] else ""
	dialog.popup_centered_ratio(0.72)

func file_chosen(path):
	match file_action:
		"Save":
			var f=FileAccess.open(path,FileAccess.WRITE)
			if f: f.store_string(JSON.stringify(doc)); status="Project saved"
			else: status="Save failed"
		"Export": export_movie(path)
		"Import","Open":
			var project=null
			if file_action=="Open":
				project=JSON.parse_string(FileAccess.get_file_as_string(path))
				if not valid_project(project):
					status="Invalid project"; refresh(); return
			busy=true
			status="Preparing media…"
			worker.start(func():
				var ok=true
				for id in (project.media if project else [path]):
					if not load_asset(id): ok=false; break
				finish_load.call_deferred(ok,project,path))
	refresh()

func valid_project(project):
	if not project is Dictionary or not project.has_all(["title","media","channels","clips"]): return false
	if not project.has("titles"): project.titles=[]
	if not project.titles is Array: return false
	if not project.has("layers"): project.layers=[true]
	if not project.has("fps"): project.fps=24
	if not project.has("resolution"): project.resolution=2
	if not project.layers is Array or project.layers.is_empty(): return false
	if typeof(project.fps) not in [TYPE_FLOAT,TYPE_INT] or project.fps!=int(project.fps) or int(project.fps) not in RATES: return false
	if typeof(project.resolution) not in [TYPE_FLOAT,TYPE_INT] or project.resolution<0 or project.resolution>=SIZES.size(): return false
	for enabled in project.layers+project.titles:
		if not enabled is bool: return false
	if not project.title is String or not project.clips is Array or not project.channels is Array or not project.media is Array: return false
	for id in project.media:
		if not id is String: return false
	for ch in project.channels:
		if not ch is Dictionary or not ch.has_all(["gain","name","mute"]): return false
	for c in project.clips:
		if not c is Dictionary or not c.has_all(["start","len","trim","track","keys","id","fx","fade"]): return false
		if not c.has("layer"): c.layer=0
		var is_text=c.has("text")
		if is_text and (not c.text is String or not c.get("family") is String or c.track!=0): return false
		var lanes=project.titles if is_text else project.layers
		if typeof(c.layer) not in [TYPE_FLOAT,TYPE_INT] or c.layer!=int(c.layer) or c.layer<0 or c.layer>=lanes.size(): return false
		if not c.track is float or c.track<0 or c.track>project.channels.size() or c.track!=int(c.track): return false
		if not c.fx is float or c.fx<0 or c.fx>=FX.size() or not c.id is String: return false
		if not c.keys is Array or c.keys.is_empty(): return false
		for k in c.keys:
			if not k is Dictionary or not k.has_all(["at","v","ease","curve"]): return false
			if not k.v is Array: return false
			if c.track and k.v.size()==5: k.v=AudioFX.DEFAULT.duplicate()
			if not is_text and not c.track and k.v.size()==5: k.v.append_array(NEUTRAL)
			if k.v.size()!=(6 if c.track else 9) or not k.curve is Array or k.curve.size()!=2: return false
			for value in k.v:
				if typeof(value) not in [TYPE_FLOAT,TYPE_INT]: return false
			if c.track:
				for i in 6:
					if k.v[i]<AudioFX.MINIMUM[i] or k.v[i]>AudioFX.MAXIMUM[i]: return false
			if not is_text and not c.track:
				for i in 4:
					if k.v[5+i]<EFFECT_MIN[i] or k.v[5+i]>EFFECT_MAX[i]: return false
			if is_text and (k.v[5]<4 or k.v[5]>400): return false
			if not k.ease is float or k.ease<0 or k.ease>=EASE.size(): return false
	return true

func finish_load(ok,project,path):
	worker.wait_to_finish()
	busy=false
	if project:
		for c in project.clips:
			if c.has("text"): continue
			if not assets.has(c.id) or assets[c.id].audio!=(c.track>0): ok=false
	if not ok: status="Missing media or decode failed. Check FFmpeg."; refresh(); return
	checkpoint()
	if project:
		doc=project
		selected=0 if doc.clips.size() else -1
		channel=mini(1,doc.channels.size())
		time=0; scroll=0; row=0; layer=0; video_row=0
	else:
		if path not in doc.media: doc.media.append(path)
		add_clip(path)
	rebuild()

func add_clip(id):
	var a=assets[id]
	var start=time if a.audio else 0.0
	if not a.audio:
		for c in doc.clips:
			if not c.has("text") and c.track==0 and c.layer==layer: start=maxf(start,c.start+c.len)
	if a.audio or a.has("soundtrack"):
		if not channel: new_channel("Audio")
		row=maxi(0,channel-2)
	selected=doc.clips.size()
	doc.clips.append(clip(id,channel if a.audio else 0,start))
	if a.has("soundtrack"): doc.clips.append(clip(a.soundtrack,channel,start))
	time=start
	scroll=maxf(0,start-2)
	rebuild()

var render_error=false

# Decode from the original media at output cadence. Keep the editing cache untouched.
func prepare_sources(jobs,dims,rate_value):
	for path in jobs:
		var job=jobs[path]
		var vf="fps=%d,scale=%d:%d:force_original_aspect_ratio=decrease"%[rate_value,dims.x,dims.y]
		if not run_ff(["-i",path,"-t",str(job.end_time),"-an","-vf",vf,"-q:v","1",job.prefix+"%06d.jpg"]): return false
		while FileAccess.file_exists(job.prefix+"%06d.jpg"%(job.count+1)): job.count+=1
		if not job.count: return false
	return true

func export_movie(path):
	if duration()==0:
		status="Add a clip before exporting"
		refresh()
		return
	playing=false
	sync_audio()
	if not await prepare_audio(): return
	busy=true
	var before=time
	var dir=ProjectSettings.globalize_path("user://render"+str(Time.get_ticks_usec()))
	DirAccess.make_dir_recursive_absolute(dir)
	var dims=SIZES[int(doc.resolution)]
	var jobs={}
	for c in doc.clips:
		if c.has("text") or c.track or not doc.layers[int(c.layer)] or not assets[c.id].has("dir"): continue
		if not jobs.has(c.id):
			jobs[c.id]={"prefix":dir+"/src%d_"%jobs.size(),"count":0,"index":0,"end_time":0.0}
		jobs[c.id].end_time=maxf(jobs[c.id].end_time,c.trim+c.len)
	var ok=true
	if not jobs.is_empty():
		status="Preparing original footage…"
		refresh()
		worker.start(prepare_sources.bind(jobs,dims,fps))
		while worker.is_alive(): await get_tree().process_frame
		ok=worker.wait_to_finish()
		if ok: sources=jobs
	var count=ceili(duration()*fps-0.000001)
	view.size=dims
	view.canvas_transform=Transform2D.IDENTITY.scaled(Vector2(dims)/Vector2(960,540))
	render_error=false
	for i in count:
		if not ok: break
		time=i/float(fps)
		status="Rendering %dp · %d fps     %d / %d"%[dims.y,fps,i+1,count]
		refresh()
		await RenderingServer.frame_post_draw
		if render_error or view.get_texture().get_image().save_jpg(dir+"/%06d.jpg"%i,0.98)!=OK:
			ok=false; break
	sources={}
	view.size=Vector2i(960,540)
	view.canvas_transform=Transform2D.IDENTITY
	status="Encoding MP4…"
	refresh()
	var args=["-framerate",str(fps),"-i",dir+"/%06d.jpg"]
	var filters=""
	var labels=""
	var n=0
	for c in doc.clips:
		if not c.track: continue
		var ch=doc.channels[int(c.track)-1]
		if ch.mute or ch.gain==0: continue
		n+=1
		var audio_path=assets[c.id].path
		var offset=c.trim
		var key=AudioFX.signature(c)
		if key!="":
			audio_path=dir+"/processed%d.wav"%n
			offset=0
			if audio_cache[key].save_to_wav(audio_path)!=OK: ok=false
		args+=["-ss",str(offset),"-t",str(c.len),"-i",audio_path]
		filters+="[%d:a]volume=%f,adelay=%d:all=1[a%d];"%[n,ch.gain/100.0,roundi(c.start*1000),n]
		labels+="[a%d]"%n
	if n: args+=["-filter_complex",filters+labels+"amix=inputs=%d:normalize=0,apad[m]"%n,"-map","0:v","-map","[m]","-c:a","aac"]
	args+=["-t",str(count/float(fps)),"-c:v","libx264","-pix_fmt","yuv420p","-crf","17","-movflags","+faststart",path]
	worker.start(func():
		var success=ok and run_ff(args)
		for file in DirAccess.get_files_at(dir): DirAccess.remove_absolute(dir+"/"+file)
		DirAccess.remove_absolute(dir)
		finish_export.call_deferred(success,before))
	
func finish_export(ok,before):
	worker.wait_to_finish()
	busy=false
	status="MP4 exported" if ok else "Export failed. Check FFmpeg and disk space."
	seek(before)

func ask(title,value,cb):
	prompt_box.title=title
	entry.text=value
	on_name=cb
	prompt_box.popup_centered()
	entry.grab_focus()
	entry.select_all()

func new_channel(s):
	doc.channels.append({"name":s,"gain":100,"mute":false})
	channel=doc.channels.size()
	row=maxi(0,channel-2)

func delete_channel():
	checkpoint()
	doc.channels.remove_at(channel-1)
	for c in doc.clips.duplicate():
		if c.track==channel: doc.clips.erase(c)
		elif c.track>channel: c.track-=1
	channel=mini(channel,doc.channels.size())
	selected=-1
	rebuild()

func cut():
	var c=current()
	if not c or time<=c.start or time>=c.start+c.len: return
	checkpoint()
	var offset=time-c.start
	key_at(c,true)
	var right=c.duplicate(true)
	right.start=time
	right.trim+=offset
	right.len-=offset
	right.fx=0
	c.len=offset
	c.keys=c.keys.filter(func(k): return k.at<=offset)
	right.keys=right.keys.filter(func(k): return k.at>=offset)
	for k in right.keys: k.at-=offset
	selected+=1
	doc.clips.insert(selected,right)
	rebuild()

func box(r,col,radius=6):
	var style=StyleBoxFlat.new()
	style.bg_color=col
	style.set_corner_radius_all(radius)
	draw_style_box(style,r)

func label(x,y,w,s,col=WHITE,sz=14,strong=false,align=0):
	draw_string(bold if strong else font,Vector2(x,y+sz*0.36),str(s),align,w,sz,col)

func hit(r,action):
	hits.append([r,action])

func button(x,y,w,s,action,primary=false,h=32):
	var r=Rect2(x,y,w,h)
	box(r,MINT if primary else (Color("363c48") if r.has_point(get_local_mouse_position()) else Color("272c36")))
	label(x,y+h/2,w,s,DARK if primary else WHITE,14,true,1)
	hit(r,action)

func diamond(pos,col,r=5):
	draw_colored_polygon(PackedVector2Array([pos+Vector2.UP*r,pos+Vector2.RIGHT*r,pos+Vector2.DOWN*r,pos+Vector2.LEFT*r]),col)

func stamp(t):
	var f=roundi(t*fps)
	return "%02d:%02d:%02d"%[f/(fps*60),f/fps%60,f%fps]

func _draw():
	var w=size.x
	var h=size.y
	var bottom=h-324
	var right=w-300
	draw_rect(Rect2(Vector2.ZERO,size),DARK)
	for i in 3:
		draw_line(Vector2(24+i*8,40),Vector2(34+i*8,18),MINT,5,true)
	label(62,29,122,"Framebay",WHITE,21,true)
	label(208,29,250,doc.title+"   ⌄",SUB,15,true)
	hit(Rect2(204,10,250,40),["title"])
	var x=w-584
	for a in ["New","Open","Save","Undo","Redo"]:
		button(x,13,78,a,[a]); x+=86
	button(w-148,13,130,"Export MP4",["Export"],true)
	box(Rect2(10,60,244,bottom-60),PANEL,10)
	label(27,86,150,"Media",WHITE,18,true)
	button(149,71,90,"+ Import",["Import"],false,30)
	var y=116
	var limit=int((bottom-158)/76)
	media_row=clampi(media_row,0,maxi(0,doc.media.size()-limit))
	for id in doc.media.slice(media_row,media_row+limit):
		var a=assets[id]
		var rect=Rect2(24,y,216,68)
		box(rect,Color("282d37") if rect.has_point(get_local_mouse_position()) else Color("20242e"))
		var thumb=Rect2(31,y+8,86,52)
		if a.audio:
			box(thumb,Color("193e3c"))
			wave(a,thumb,MINT,0,a.len)
		else: draw_texture_rect(a.get("thumb",a.tex),thumb,false)
		label(127,y+23,108,id.get_file().get_basename(),WHITE,13,true)
		label(127,y+45,110,"%.2fs   ·   %s"%[a.len,"Audio" if a.audio else "Visual"],SUB,12)
		hit(rect,["add",id])
		y+=76
	label(26,bottom-22,216,"Click media to add to timeline",SUB,13)
	box(Rect2(262,60,right-270,bottom-60),PANEL,10)
	label(280,85,180,"Preview",WHITE,16,true)
	label(right-200,85,172,"Output   %dp   /   %d fps"%[SIZES[int(doc.resolution)].y,fps],SUB,13,false,2)
	var pw=minf(right-302,(bottom-164)*16/9)
	var center=(right+254)/2
	preview_rect=Rect2(center-pw/2,106+(bottom-164-pw*9/16)/2,pw,pw*9/16)
	draw_texture_rect(view.get_texture(),preview_rect,false)
	if current() and current().has("text"): hit(preview_rect,["position"])
	label(280,bottom-28,125,stamp(time),MINT,15,true)
	button(center-102,bottom-44,49,"−1f",["step",-1])
	button(center-45,bottom-44,90,"Pause" if playing else "Play",["play"],true)
	button(center+53,bottom-44,49,"+1f",["step",1])
	label(right-145,bottom-28,117,stamp(duration()),SUB,14,true,2)
	inspector(right,bottom)
	timeline(bottom)
	if status!="":
		box(Rect2(w/2-196,62,392,38),Color("313945"))
		label(w/2-191,81,382,status,MINT,14,true,1)

var media_row=0
func wave(a,r,col,start,length):
	for i in range(2,int(r.size.x)-1,3):
		var peak=a.peaks[clampi(int((start+length*i/r.size.x)/a.len*1200),0,1199)]
		var height=maxf(1,peak*r.size.y*0.8)
		var p=r.position+Vector2(i,r.size.y/2)
		draw_line(p-Vector2(0,height),p+Vector2(0,height),col,1.6)

func inspector(x,bottom):
	box(Rect2(x,60,290,bottom-60),PANEL,10)
	x+=16
	var c=current()
	if not c or (c.track and channel_mode):
		label(x,86,240,"Audio channels",WHITE,18,true)
		button(x,114,258,"+ Add channel",["newchannel"])
		if channel>0:
			var ch=doc.channels[channel-1]
			label(x,178,250,ch.name,MINT,17,true)
			button(x,201,124,"Rename",["rename"])
			button(x+134,201,124,"Delete",["deletechannel"])
			label(x,265,127,"Volume",SUB)
			button(x+134,249,124,"%d %%"%ch.gain,["gain",channel])
			button(x,295,258,"Unmute" if ch.mute else "Mute",["mute",channel])
			if c:
				label(x,365,250,"Selected clip",SUB)
				label(x,391,258,c.id.get_file(),WHITE,15,true)
				button(x,423,258,"Move to this channel",["route"])
				button(x,469,258,"Clip effects",["audio_tab",false],true)
		return
	var effects=show_effects and not c.has("text") and not c.track
	if c.track:
		label(x,85,144,"Audio effects",WHITE,18,true)
	elif c.has("text"):
		label(x,85,158,"Text animation",WHITE,18,true)
	else:
		button(x,70,69,"Motion",["tab",false],not effects,30)
		button(x+74,70,70,"Effects",["tab",true],effects,30)
	var k=key_at(c)
	button(x+153,70,105,("− Key" if c.keys.size()>1 else "Reset key") if k else "+ Key",["key"],true,30)
	var p=pose(c,time-c.start)
	for i in (6 if c.track else (4 if effects else 5)):
		var y=109+i*29 if c.track else 116+i*33
		if c.track:
			label(x,y+13,118,AudioFX.LABELS[i],SUB if is_equal_approx(p[i],AudioFX.DEFAULT[i]) else MINT)
			button(x+124,y,106,"%.1f%s"%[p[i]," %" if i<3 else " dB"],["audio",i],false,25)
		elif effects:
			var changed=not is_equal_approx(p[5+i],NEUTRAL[i])
			label(x,y+13,118,EFFECT_LABELS[i],MINT if changed else SUB)
			button(x+124,y,106,"%.1f%s"%[p[5+i]," px" if i==0 else " %"],["effect",i],false,27)
		else:
			label(x,y+13,118,LABELS[i],SUB)
			button(x+124,y,106,"%.1f%s"%[p[i],[" px"," px"," %","°"," %"][i]],["field",i],false,27)
		diamond(Vector2(x+247,y+13),MINT if k else SUB,6)
		hit(Rect2(x+233,y,27,27),["key"])
	if effects:
		button(x,250,258,"Reset effects at playhead",["preset",NEUTRAL],false,29)
	draw_line(Vector2(x,290),Vector2(x+258,290),LINE)
	label(x,313,130,"Outgoing curve",WHITE,14,true)
	var active=c.keys[0]
	for a in c.keys:
		if a.at<=time-c.start+0.0001: active=a
	button(x+134,299,124,EASE[int(active.ease)]+"   ›",["ease",active],false,28)
	var graph=Rect2(x,336,258,78)
	box(graph,DARK)
	for i in range(1,4):
		draw_line(Vector2(x+i*64.5,336),Vector2(x+i*64.5,414),LINE)
	var last=Vector2(x+6,407)
	for i in range(1,101):
		var next=Vector2(x+6+246*i/100.0,407-64*curve(active,i/100.0))
		draw_line(last,next,MINT,2,true)
		last=next
	for i in 2:
		var pt=Vector2(x+6+82*(i+1),407-64*active.curve[i])
		draw_circle(pt,5,WHITE if active.ease==5 else SUB)
	hit(graph,["curve",active,x])
	if c.track:
		button(x,426,258,"Reset audio at playhead",["audio_reset"])
		button(x,465,258,"Channel settings",["audio_tab",true])
		label(x,517,260,"Drag values to keyframe this clip",SUB,12)
		return
	if c.has("text"):
		button(x,428,258,"Edit text & font",["edittext"],true,30)
		label(x,482,126,c.family,SUB,13)
		button(x+128,467,76,"%.1f px"%p[5],["field",5],false,30)
		box(Rect2(x+212,467,46,30),Color(p[6],p[7],p[8]))
		hit(Rect2(x+212,467,46,30),["edittext"])
		label(x,517,260,"Drag in preview to position text",SUB,12)
		return
	if effects:
		label(x,439,240,"Presets",WHITE,14,true)
		button(x,459,78,"Mono",["preset",[0,0,110,0]])
		button(x+84,459,82,"Vivid",["preset",[0,3,115,145]])
		button(x+172,459,86,"Dream",["preset",[4,8,88,85]])
		label(x,517,260,"Drag values to keyframe this clip",SUB,12)
		return
	label(x,443,110,"Transition in",WHITE,14,true)
	button(x+116,428,142,FX[int(c.fx)]+"   ›",["fx"],false,30)
	label(x,482,118,"Duration",SUB)
	button(x+116,467,142,"%.2f s"%c.fade,["fade"],false,30)
	label(x,517,260,"Drag values or curve handles to edit",SUB,12)

func title_rows():
	return mini(doc.titles.size(),2)

func lane_height():
	return 216.0/(4+title_rows())

func timeline(top):
	var w=size.x
	var y=top+8
	box(Rect2(10,y,w-20,305),PANEL,10)
	label(26,y+25,112,"Timeline",WHITE,17,true)
	button(164,y+10,76,"Split",["split"],false,29)
	button(248,y+10,80,"Delete",["delete"],false,29)
	button(336,y+10,112,"+ Video",["newvideo"],false,29)
	button(456,y+10,112,"+ Audio",["newchannel"],false,29)
	button(576,y+10,106,"+ Text",["newtext"],false,29)
	label(700,y+25,470,"Drag clips to move  ·  Drag edges to trim  ·  Space to play",SUB,13)
	button(w-197,y+10,40,"−",["zoom",0.8],false,29)
	label(w-153,y+25,77,"%d%%"%roundi(zoom/78*100),SUB,13,true,1)
	button(w-73,y+10,40,"+",["zoom",1.25],false,29)
	var left=174
	var end=w-22
	hit(Rect2(left,y+46,end-left,247),["seek"])
	var step=1 if zoom>=54 else (2 if zoom>=27 else 5)
	for i in range(ceili(scroll*4/step),ceili((scroll+(end-left)/zoom)*4/step)):
		var px=left+(i*step/4.0-scroll)*zoom
		draw_line(Vector2(px,y+74),Vector2(px,y+(65 if i%4==0 else 70)),SUB)
		if i%4==0: label(px+4,y+58,mini(55,end-px),"%02d:%02d"%[i*step/240,(i*step/4)%60],SUB,12)
	label(26,y+59,140,"Tracks",SUB,12,true)
	var spacing=lane_height()
	for j in range(-title_rows(),4):
		var is_text=j<0
		var track=0 if j<2 else j-1+row
		var lane=text_row-1-j if is_text else video_row+1-j
		var ty=y+80+(j+title_rows())*spacing
		var height=spacing-4
		box(Rect2(left,ty,end-left,height),DARK)
		if track>doc.channels.size(): continue
		if is_text:
			if lane==text_lane: box(Rect2(17,ty,146,height),Color("4b352b"))
			label(25,ty+height/2,69,"T%d  Text"%(lane+1),Color("ffbe8f"),13,true)
			hit(Rect2(17,ty,77,height),["textlane",lane])
			button(94,ty+height/2-13,42,"Hide" if doc.titles[lane] else "Show",["textvisible",lane],not doc.titles[lane],26)
			button(139,ty+height/2-13,24,"×",["removetext",lane],false,26)
		elif not track:
			if lane>=doc.layers.size(): continue
			var active=lane==layer
			if active: box(Rect2(17,ty,146,height),Color("31304b"))
			label(25,ty+height/2,69,"V%d  Video"%(lane+1),Color("c6bbff") if active else WHITE,13,true)
			hit(Rect2(17,ty,77,height),["layer",lane])
			button(94,ty+height/2-13,42,"Hide" if doc.layers[lane] else "Show",["visible",lane],not doc.layers[lane],27)
			if doc.layers.size()>1: button(139,ty+height/2-13,24,"×",["removevideo",lane],false,27)
		else:
			var ch=doc.channels[track-1]
			label(26,ty+height/2,102,"A%d   %s"%[track,ch.name],MINT if track==channel else WHITE,14,true)
			hit(Rect2(16,ty,111,height),["channel",track])
			button(130,ty+height/2-14,34,"M",["mute",track],ch.mute,28)
		for i in doc.clips.size():
			var c=doc.clips[i]
			if c.has("text")!=is_text or c.track!=track or (not track and c.layer!=lane): continue
			var start=left+(c.start-scroll)*zoom
			var a=maxf(left,start)
			var b=minf(end,start+c.len*zoom)
			if b<=a: continue
			var rect=Rect2(a,ty,b-a,height)
			var accent=Color("ffc08e") if is_text else (MINT if track else Color("b9afff"))
			box(rect,Color("804829") if is_text else (Color("164841") if track else Color("50458c")),5)
			hit(rect,["clip",i,start,start+c.len*zoom])
			var asset=assets.get(c.id)
			if is_text:
				if b-a>25: label(a+8,ty+11,b-a-14,c.text.get_slice("\n",0),WHITE,13,true)
			elif track:
				wave(asset,Rect2(a,ty+17,b-a,height-18),Color("56c6b4"),c.trim+(a-start)/zoom,(b-a)/zoom)
			else:
				var tiles=maxi(1,roundi((b-a-6)/78))
				var tw=maxf(0,(b-a-6)/tiles)
				for tile in tiles:
					draw_texture_rect(asset.get("thumb",asset.tex),Rect2(a+3+tile*tw,ty+17,tw,height-20),false)
				if c.fx:
					var width=minf(b,start+c.fade*zoom)-a
					if width>0:
						draw_colored_polygon(PackedVector2Array([Vector2(a,ty+19),Vector2(a+width,ty+19),Vector2(a,ty+height-3)]),Color(0.75,0.71,1,0.7))
			if not is_text and b-a>25: label(a+8,ty+10,b-a-14,c.id.get_file().get_basename(),WHITE,12,true)
			if selected==i: draw_rect(rect.grow(-1),accent,false,2)
		for i in doc.clips.size():
			var c=doc.clips[i]
			if c.has("text")!=is_text or c.track!=track or (not track and c.layer!=lane): continue
			for k in c.keys:
				if k.at<0 or k.at>c.len: continue
				var kx=left+(c.start+k.at-scroll)*zoom
				if kx<left or kx>end: continue
				var pos=Vector2(maxf(left+5,kx),ty+height-7)
				diamond(pos,MINT if selected==i else WHITE)
				hit(Rect2(pos-Vector2(7,8),Vector2(14,16)),["diamond",i,k])
	var play=left+(time-scroll)*zoom
	if play>=left and play<=end:
		draw_line(Vector2(play,y+62),Vector2(play,y+293),MINT,2)
		draw_colored_polygon(PackedVector2Array([Vector2(play-6,y+48),Vector2(play+6,y+48),Vector2(play+6,y+60),Vector2(play,y+66),Vector2(play-6,y+60)]),MINT)

func _input(e):
	if busy or text_dialog.visible or settings.visible or confirm_delete.visible or dialog.visible or prompt_box.visible: return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_SPACE: action(["play"],Vector2.ZERO)
			KEY_LEFT: action(["step",-1],Vector2.ZERO)
			KEY_RIGHT: action(["step",1],Vector2.ZERO)
			KEY_DELETE,KEY_BACKSPACE: action(["delete"],Vector2.ZERO)
			KEY_K: action(["key"],Vector2.ZERO)
			KEY_S: action(["Save" if e.is_command_or_control_pressed() else "split"],Vector2.ZERO)
			KEY_Z: if e.is_command_or_control_pressed(): action(["Redo" if e.shift_pressed else "Undo"],Vector2.ZERO)
	if e is InputEventMouseMotion:
		if drag.size(): motion(e.position)
		queue_redraw()
	if e is InputEventMouseButton:
		if not e.pressed: drag=[]; return
		if e.button_index in [4,5,6,7]:
			var delta=1 if e.button_index in [5,7] else -1
			if e.position.y<size.y-324: media_row+=delta
			elif e.position.x<174 and e.position.y<size.y-236+title_rows()*lane_height(): text_row=clampi(text_row-delta,0,maxi(0,doc.titles.size()-2))
			elif e.position.x<174 and e.position.y<size.y-236+(title_rows()+2)*lane_height(): video_row=clampi(video_row-delta,0,maxi(0,doc.layers.size()-2))
			elif e.position.x<174: row=clampi(row+delta,0,maxi(0,doc.channels.size()-2))
			else: scroll=clampf(scroll+delta*80/zoom,0,duration())
			queue_redraw()
		elif e.button_index==1:
			for i in range(hits.size()-1,-1,-1):
				if hits[i][0].has_point(e.position):
					action(hits[i][1],e.position)
					break

func action(a,p):
	var c=current()
	if c and a[0] in ["audio","audio_reset","field","key","curve","ease","edittext","position","effect","preset"]:
		if time<c.start or time>=c.start+c.len:
			seek(clampf(time,c.start,c.start+c.len-1.0/float(fps)))
	if playing and a[0]!="play": toggle(); seek(time)
	if a[0]=="play" and playing: time=round(time*fps)/float(fps)
	status=""
	match a[0]:
		"play": toggle()
		"step": seek(clampf(time+a[1]/float(fps),0,duration()))
		"seek": drag=["seek"]; motion(p)
		"zoom":
			zoom=clampf(zoom*a[1],12,450)
			scroll=maxf(0,time-(size.x-200)/zoom*0.4)
		"Undo": restore(history,future)
		"Redo": restore(future,history)
		"New":
			checkpoint()
			doc={"titles":[],"layers":[true,true],"fps":24,"resolution":2,"title":"Untitled","clips":[],"channels":[],"media":[]}
			new_channel("Audio 1")
			time=0; scroll=0; layer=0; video_row=0; selected=-1
			rebuild()
		"title": ask("Project title",doc.title,func(s): checkpoint(); doc.title=s)
		"Import","Open","Save": browse(a[0])
		"Export":
			resolution.select(int(doc.resolution))
			rate.select(RATES.find(fps))
			settings.popup_centered()
		"newtext": open_text(false)
		"edittext": open_text(true)
		"textlane": target_text(a[1])
		"textvisible":
			checkpoint()
			doc.titles[a[1]]=not doc.titles[a[1]]
		"removetext":
			pending_text_delete=a[1]
			confirm_delete.title="Remove text track"
			confirm_delete.dialog_text="Remove T%d and all captions on it?"%(a[1]+1)
			confirm_delete.popup_centered()
		"position":
			checkpoint()
			var k=key_at(c,true)
			drag=["position",p,k,Vector2(k.v[0],k.v[1])]
		"layer": select_layer(a[1])
		"visible":
			checkpoint()
			doc.layers[a[1]]=not doc.layers[a[1]]
		"newvideo":
			checkpoint()
			doc.layers.append(true)
			select_layer(doc.layers.size()-1)
		"removevideo":
			pending_text_delete=-1
			confirm_delete.title="Remove video track"
			select_layer(a[1])
			confirm_delete.dialog_text="Remove V%d and all clips on it?"%(layer+1)
			confirm_delete.popup_centered()
		"add": checkpoint(); add_clip(a[1])
		"newchannel": ask("Add audio channel","Audio "+str(doc.channels.size()+1),func(s): checkpoint(); new_channel(s); selected=-1)
		"rename": ask("Channel name",doc.channels[channel-1].name,func(s): checkpoint(); doc.channels[channel-1].name=s)
		"deletechannel": delete_channel()
		"channel":
			channel_mode=true
			channel=a[1]
			if c and not c.track: selected=-1
		"mute":
			checkpoint()
			var ch=doc.channels[a[1]-1]
			ch.mute=!ch.mute
		"route":
			if c and c.track:
				checkpoint(); c.track=channel; rebuild()
		"gain": checkpoint(); drag=["gain",p.x,doc.channels[channel-1].gain]
		"split": cut()
		"delete":
			if c: checkpoint(); doc.clips.remove_at(selected); selected=-1; rebuild()
		"clip":
			selected=a[1]; c=current()
			if c.track: channel=int(c.track); channel_mode=false
			elif c.has("text"): target_text(c.layer)
			else: select_layer(c.layer)
			var mode="move"
			if absf(p.x-a[2])<7: mode="left"
			elif absf(p.x-a[3])<7: mode="right"
			checkpoint()
			drag=[mode,p.x,c.duplicate(true)]
			seek(clampf(scroll+(p.x-174)/zoom,c.start,c.start+c.len-1.0/float(fps)))
		"diamond":
			selected=a[1]
			if current().track: channel=int(current().track); channel_mode=false
			elif current().has("text"): target_text(current().layer)
			else: select_layer(current().layer)
			checkpoint()
			seek(current().start+a[2].at,false)
			drag=["diamond",a[2],p.x,a[2].at]
		"audio_tab": channel_mode=a[1]
		"audio_reset":
			checkpoint()
			key_at(c,true).v=AudioFX.DEFAULT.duplicate()
		"audio":
			checkpoint()
			var k=key_at(c,true)
			drag=["audio",p.x,k,a[1],k.v[a[1]]]
		"key":
			if c:
				checkpoint()
				var k=key_at(c)
				if k and c.keys.size()>1: c.keys.erase(k)
				elif not k: key_at(c,true)
				elif c.track: k.v=AudioFX.DEFAULT.duplicate()
				else: k.v=[0,0,100,0,100]+(k.v.slice(5) if c.has("text") else NEUTRAL)
		"tab": show_effects=a[1]
		"preset":
			checkpoint()
			var k=key_at(c,true)
			k.v=k.v.slice(0,5)+a[1]
		"effect":
			checkpoint()
			var k=key_at(c,true)
			drag=["effect",p.x,k,a[1],k.v[5+a[1]]]
		"field":
			checkpoint()
			var k=key_at(c,true)
			drag=["field",p.x,k,a[1],k.v[a[1]]]
		"ease": checkpoint(); a[1].ease=(int(a[1].ease)+1)%EASE.size()
		"curve":
			checkpoint(); a[1].ease=5; drag=["curve",a[1],0 if p.x<a[2]+129 else 1]; motion(p)
		"fx": checkpoint(); c.fx=(int(c.fx)+1)%FX.size()
		"fade": checkpoint(); drag=["fade",p.x,c.fade]
	refresh()

func motion(p):
	var c=current()
	match drag[0]:
		"audio":
			var i=drag[3]
			drag[2].v[i]=clampf(drag[4]+(p.x-drag[1])*(1.0 if i<3 else 0.1),AudioFX.MINIMUM[i],AudioFX.MAXIMUM[i])
		"position":
			var pos=drag[3]+(p-drag[1])*960.0/preview_rect.size.x
			drag[2].v[0]=pos.x
			drag[2].v[1]=pos.y
		"seek": seek(clampf(scroll+(p.x-174)/zoom,0,duration()))
		"curve": drag[1].curve[drag[2]]=clampf((407-p.y)/64,0,1)
		"gain": doc.channels[channel-1].gain=clampf(drag[2]+p.x-drag[1],0,200)
		"fade": c.fade=clampf(drag[2]+(p.x-drag[1])/60,0.05,c.len)
		"effect":
			var i=drag[3]
			var sensitivity=0.2 if i==0 else 1.0
			drag[2].v[5+i]=clampf(drag[4]+(p.x-drag[1])*sensitivity,EFFECT_MIN[i],EFFECT_MAX[i])
		"field":
			var i=drag[3]
			drag[2].v[i]=clampf(drag[4]+p.x-drag[1],[-1920,-1080,1,-720,0,4][i],[1920,1080,500,720,100,400][i])
		"diamond":
			var t=clampf(drag[3]+round((p.x-drag[2])/zoom*fps)/float(fps),0,c.len)
			for k in c.keys:
				if not is_same(k,drag[1]) and absf(k.at-t)<0.0001: return
			drag[1].at=t
			c.keys.sort_custom(func(a,b): return a.at<b.at)
			seek(c.start+t,false)
		"move","left","right":
			var base=drag[2]
			var dt=round((p.x-drag[1])/zoom*fps)/float(fps)
			if drag[0]=="move":
				c.start=maxf(0,base.start+dt)
				var slot=floori((p.y-size.y+236)/lane_height())-title_rows()
				if c.has("text"):
					if slot>=-title_rows() and slot<0:
						c.layer=text_row-1-slot
						text_lane=c.layer
				elif not c.track and slot in [0,1]:
					var target=video_row+1-slot
					if target<doc.layers.size(): c.layer=target; layer=target
				if c.track and slot in [2,3]:
					var target=row+slot-1
					if target<=doc.channels.size(): c.track=target; channel=target
			elif drag[0]=="left":
				dt=clampf(dt,-minf(base.start,base.trim),base.len-1.0/float(fps))
				c.start=base.start+dt
				c.trim=base.trim+dt
				c.len=base.len-dt
				c.keys=base.keys.duplicate(true)
				for k in c.keys: k.at-=dt
			else:
				var limit=assets[c.id].len-c.trim if not c.has("text") and (assets[c.id].has("dir") or c.track) else 3600
				c.len=clampf(base.len+dt,1.0/float(fps),limit)
	refresh()

func test_audio():
	var impulse=PackedByteArray()
	impulse.resize(24000*4)
	impulse.encode_s16(0,12000)
	var c=doc.clips[2].duplicate(true)
	c.len=1.0
	for i in 6:
		c.keys[0].v=AudioFX.DEFAULT.duplicate()
		c.keys[0].v[i]=[50,100,100,6,6,6][i]
		var data=AudioFX.render(impulse,24000,2,c,pose)
		assert(data.size()==impulse.size())
		assert(data!=impulse)
		for j in 24000: assert(data.decode_s16(j*4+2)==0)
		if i==0: assert(data.decode_s16(0)==6000)
		if i==1:
			assert(data.decode_s16(713*4)>100)
			assert(absi(data.decode_s16(2*713*4))<data.decode_s16(713*4))
		if i==2:
			assert(data.decode_s16(7200*4)==12000)
			assert(data.decode_s16(14400*4)==5160)
		if i>=3: assert(data.decode_s16(0)>12000)
	print("Stereo isolation, volume, reverb, echo and EQ OK")

func test_editor():
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/framebay.png")
	test_audio()
	assert(duration()==12)
	var old=JSON.parse_string(JSON.stringify(doc))
	for field in ["fps","resolution","layers","titles"]: old.erase(field)
	for c in old.clips:
		c.erase("layer")
		for k in c.keys: k.v=[0,0,100,0,100] if c.track else k.v.slice(0,5)
	assert(valid_project(old) and old.layers==[true] and old.clips[1].layer==0)
	action(["clip",0,174,681],Vector2(252,size.y-160))
	motion(Vector2(252,size.y-215))
	assert(current().layer==1)
	motion(Vector2(252,size.y-160))
	assert(current().layer==0)
	drag=[]
	seek(6)
	await RenderingServer.frame_post_draw
	var mixed=view.get_texture().get_image().get_pixel(480,80)
	action(["visible",1],Vector2.ZERO)
	await RenderingServer.frame_post_draw
	assert(mixed!=view.get_texture().get_image().get_pixel(480,80))
	action(["visible",1],Vector2.ZERO)
	print("Legacy project, track movement and compositing OK")
	seek(2)
	action(["field",0],Vector2.ZERO)
	motion(Vector2(70,0))
	assert(pose(current(),2)[0]>60)
	cut()
	assert(doc.clips.size()==4)
	restore(history,future)
	restore(history,future)
	assert(doc.clips.size()==3)
	new_channel("Test")
	delete_channel()
	assert(doc.channels.size()==2)
	action(["newvideo"],Vector2.ZERO)
	assert(layer==2 and doc.layers.size()==3)
	remove_layer()
	assert(doc.layers.size()==2)
	action(["Export"],Vector2.ZERO)
	resolution.select(2)
	rate.select(4)
	settings.hide()
	settings.confirmed.emit()
	dialog.hide()
	assert(fps==60)
	doc.clips[0].len=1
	doc.clips[1].start=0.5
	doc.clips[1].len=1
	doc.clips[2].len=1.5
	seek(0)
	selected=0
	action(["tab",true],Vector2.ZERO)
	await RenderingServer.frame_post_draw
	var base=view.get_texture().get_image()
	for i in 4:
		action(["effect",i],Vector2.ZERO)
		motion(Vector2([50,30,60,-100][i],0))
		drag=[]
		await RenderingServer.frame_post_draw
		var changed=view.get_texture().get_image()
		assert(changed.get_data()!=base.get_data())
		if i==3:
			var grey=changed.get_pixel(400,110)
			assert(absf(grey.r-grey.b)<0.01)
		action(["preset",NEUTRAL],Vector2.ZERO)
	seek(0.5)
	action(["preset",[6,12,140,0]],Vector2.ZERO)
	assert(pose(current(),0.25).slice(5)==[3.0,6.0,120.0,50.0])
	seek(0.25)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/framebay-effects.png")
	print("Effects and interpolation OK")
	seek(0)
	action(["newtext"],Vector2.ZERO)
	wording.text="ALPINE DUSK"
	ink.color=Color("fff3cd")
	point_size.value=56
	text_dialog.hide()
	text_dialog.confirmed.emit()
	var title=current()
	assert(title.has("text") and title.family!="")
	title.len=1.5
	seek(1)
	action(["position"],preview_rect.get_center())
	motion(preview_rect.get_center()+Vector2(0,-70))
	drag=[]
	action(["edittext"],Vector2.ZERO)
	point_size.value=72
	ink.color=Color("ffcc77")
	text_dialog.hide()
	text_dialog.confirmed.emit()
	assert(title.keys.size()==2 and pose(title,0.5)[5]==64 and pose(title,0.5)[1]<0)
	assert(pose(title,0.5)[8]<0.8)
	seek(0.5)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/framebay-text.png")
	var shown=view.get_texture().get_image().get_data()
	action(["textvisible",0],Vector2.ZERO)
	await RenderingServer.frame_post_draw
	assert(shown!=view.get_texture().get_image().get_data())
	action(["textvisible",0],Vector2.ZERO)
	action(["newtext"],Vector2.ZERO)
	destination.select(1)
	text_dialog.hide()
	text_dialog.confirmed.emit()
	assert(doc.titles.size()==2)
	remove_text_lane(1)
	assert(doc.titles.size()==1)
	print("Text layers, visibility, size, colour and motion OK")
	selected=2
	seek(0.75)
	for i in 6:
		action(["audio",i],Vector2.ZERO)
		motion(Vector2([-25,35,30,30,-20,40][i],0))
		drag=[]
	assert(current().keys.size()==2)
	assert(pose(current(),0.375)[0]==87.5)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/framebay-audio.png")
	seek(1.0)
	action(["audio",0],Vector2.ZERO)
	motion(Vector2(-100,0))
	drag=[]
	var prepared=await prepare_audio()
	assert(prepared)
	var processed=players[2].stream
	assert(processed!=assets[current().id].wav)
	assert(processed.data.decode_s16(27000*2)==0)
	prepared=await prepare_audio()
	assert(prepared and processed==players[2].stream)
	seek(0.5)
	await toggle()
	assert(players[2].playing and players[2].stream==processed)
	toggle()
	print("Audio animation and cache OK")
	var path=ProjectSettings.globalize_path("user://framebay-test.mp4")
	await export_movie(path)
	while busy: await get_tree().process_frame
	print(status)
	browse("Import")
	dialog.hide()
	file_chosen(path)
	while busy: await get_tree().process_frame
	assert(assets.has(path))
	assert(assets[path].has("soundtrack"))
	assert(assets[path].len==1.5)
	var project_path=ProjectSettings.globalize_path("user://test.framebay")
	browse("Save")
	dialog.hide()
	file_chosen(project_path)
	action(["New"],Vector2.ZERO)
	assets.erase(path)
	browse("Open")
	dialog.hide()
	file_chosen(project_path)
	while busy: await get_tree().process_frame
	assert(doc.clips.size()==6)
	assert(pose(doc.clips[2],0.75)==[75.0,35.0,30.0,3.0,-2.0,4.0])
	assert(AudioFX.signature(doc.clips[5])=="")
	assert(pose(doc.clips[0],0.25).slice(5)==[3.0,6.0,120.0,50.0])
	assert(doc.clips[3].text==title.text and doc.clips[3].family==title.family and pose(doc.clips[3],0.5)[5]==64)
	seek(2)
	await RenderingServer.frame_post_draw
	assert(fps==60 and doc.layers.size()==2 and doc.clips[1].layer==1)
	print("Round trip OK")
	var second_path=ProjectSettings.globalize_path("user://framebay-reexport.mp4")
	await export_movie(second_path)
	while busy: await get_tree().process_frame
	assert(status=="MP4 exported")
	print("Original source export OK")
	get_tree().quit()

func _exit_tree():
	if worker.is_started(): worker.wait_to_finish()
