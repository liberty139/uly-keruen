extends Node
## Звук (автозагрузка Sfx): шины Music / SFX / Ambience, музыка с плавной сменой, эмбиент, эффекты, настройки.
## Все звуки синтезированы скриптом tools/make_audio.py — чужих записей нет.

const DIR := "res://assets/audio/"
const SETTINGS := "user://uly_keruen_settings.cfg"
const EFFECTS := ["buy", "sell", "click", "open", "nope", "depart", "arrive", "event", "camel", "grow", "info", "tandyr", "step"]
const BUSES := ["Music", "SFX", "Ambience"]

var vol := {"Master": 0.8, "Music": 0.6, "SFX": 0.8, "Ambience": 0.6}
var fullscreen := false
var _fx := {}
var _music: Array = []   # два плеера для плавного перехода
var _music_on := 0
var _music_name := ""
var _amb: Array = []     # плееры эмбиента для каждой половины экрана
var _amb_name := ["", ""]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in BUSES:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	for e in EFFECTS:
		var s = _load(e.insert(0, "sfx_"), false)
		if s:
			var pl := AudioStreamPlayer.new()
			pl.stream = s
			pl.bus = "SFX"
			pl.max_polyphony = 4
			add_child(pl)
			_fx[e] = pl
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "Music"
		m.volume_db = -80.0
		add_child(m)
		_music.append(m)
		var a := AudioStreamPlayer.new()
		a.bus = "Ambience"
		a.volume_db = -6.0
		add_child(a)
		_amb.append(a)
	load_settings()


func _load(name: String, loop: bool) -> AudioStream:
	var path := DIR + name + ".wav"
	if not ResourceLoader.exists(path):
		push_warning("Нет звука " + path)
		return null
	var s = load(path)
	if loop and s is AudioStreamWAV:
		var w: AudioStreamWAV = s
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	return s


func play(name: String) -> void:
	if _fx.has(name):
		var pl: AudioStreamPlayer = _fx[name]
		pl.pitch_scale = randf_range(0.96, 1.04) if name in ["buy", "sell", "step", "click"] else 1.0
		pl.play()


## Музыка: "city", "travel", "final" или "" — тишина. Плавный переход за ~1.2 с.
func music(name: String) -> void:
	if name == _music_name:
		return
	_music_name = name
	var old: AudioStreamPlayer = _music[_music_on]
	_music_on = 1 - _music_on
	var nw: AudioStreamPlayer = _music[_music_on]
	var tw := create_tween().set_parallel(true)
	tw.tween_property(old, "volume_db", -80.0, 1.2)
	if name != "":
		nw.stream = _load("music_" + name, true)
		nw.volume_db = -40.0
		nw.play()
		tw.tween_property(nw, "volume_db", -4.0, 1.2)


## Эмбиент для половины экрана: "bazaar", "wind" или "".
func ambience(half: int, name: String) -> void:
	if _amb_name[half] == name:
		return
	_amb_name[half] = name
	var a: AudioStreamPlayer = _amb[half]
	if name == "":
		a.stop()
		return
	a.stream = _load("amb_" + name, true)
	a.play(randf() * 10.0)


func set_volume(bus: String, v: float) -> void:
	vol[bus] = clampf(v, 0.0, 1.0)
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(vol[bus], 0.0001)))
		AudioServer.set_bus_mute(i, vol[bus] <= 0.001)


func set_fullscreen(on: bool) -> void:
	fullscreen = on
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK:
		for b in vol:
			vol[b] = clampf(float(cf.get_value("audio", b, vol[b])), 0.0, 1.0)
		fullscreen = bool(cf.get_value("video", "fullscreen", false))
	for b in vol:
		set_volume(b, vol[b])
	if fullscreen:
		set_fullscreen(true)


func save_settings() -> void:
	var cf := ConfigFile.new()
	for b in vol:
		cf.set_value("audio", b, vol[b])
	cf.set_value("video", "fullscreen", fullscreen)
	cf.save(SETTINGS)
