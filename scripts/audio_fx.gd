extends Node
## Звуки синтезируются при старте — внешних аудиофайлов нет, работает офлайн.

const RATE := 22050
var _hits: Array[AudioStreamWAV] = []
var _tick: AudioStreamWAV
var _buy: AudioStreamWAV
var _done: AudioStreamWAV
var _deny: AudioStreamWAV
var _hiss: AudioStreamWAV
var _bark: AudioStreamWAV
var _pool: Array[AudioStreamPlayer] = []
var _i := 0
var muted := false:
	set(v):
		muted = v
		if v:
			stop_all()
var _music_p: AudioStreamPlayer
var _melody: AudioStreamWAV


func _ready() -> void:
	for f in [1.0, 1.09, 0.93, 1.17]:
		_hits.append(_clang(220.0 * f * 3.0, 0.34))
	_tick = _tone([[880.0, 1.0]], 0.08, 40.0)
	_buy = _tone([[660.0, 1.0], [990.0, 0.7], [1320.0, 0.5]], 0.28, 9.0)
	_done = _tone([[523.0, 1.0], [659.0, 0.8], [784.0, 0.8], [1046.0, 0.7]], 0.5, 5.0)
	_deny = _tone([[180.0, 1.0], [140.0, 0.8]], 0.16, 18.0)
	_hiss = _noise(0.35, 7.0)
	_bark = _bark_wav()
	_melody = _melody_wav()
	_music_p = AudioStreamPlayer.new()
	_music_p.volume_db = -8.0
	add_child(_music_p)
	for n in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)


func _play(s: AudioStreamWAV, vol_db := 0.0, pitch := 1.0) -> void:
	if muted or s == null or _pool.is_empty():
		return
	var p := _pool[_i % _pool.size()]
	_i += 1
	p.stream = s
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()


func play_hit(info: Dictionary) -> void:
	var s := _hits[randi() % _hits.size()]
	var pitch := randf_range(0.96, 1.05)
	if info.get("overheated", false):
		_play(s, -9.0, 0.8)
	else:
		_play(s, -2.0, pitch * (1.12 if info.get("rhythm", false) else 1.0))
	if info.get("overheat_started", false):
		_play(_hiss, -4.0)
	if info.get("part_done", false):
		_play(_tick, -4.0, 1.3)
	if info.get("order_done", "") != "":
		_play(_done, -3.0)


func play_buy() -> void:
	_play(_buy, -4.0)


func play_deny() -> void:
	_play(_deny, -4.0)


func play_tick() -> void:
	_play(_tick, -10.0)


# ------------------------------------------------------------------ синтез
func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


func _clang(f0: float, dur: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f0)
	for i in n:
		var t := float(i) / RATE
		var v := 0.50 * sin(TAU * f0 * t) * exp(-t * 16.0)
		v += 0.32 * sin(TAU * f0 * 2.76 * t) * exp(-t * 24.0)
		v += 0.22 * sin(TAU * f0 * 5.40 * t) * exp(-t * 40.0)
		v += 0.45 * sin(TAU * 150.0 * t) * exp(-t * 38.0)          # глухой «тум»
		v += rng.randf_range(-1.0, 1.0) * exp(-t * 260.0) * 0.7    # щелчок контакта
		s[i] = v * 0.8
	return _wav(s)


func _tone(parts: Array, dur: float, decay: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for p in parts:
			v += float(p[1]) * sin(TAU * float(p[0]) * t)
		s[i] = v / float(parts.size()) * exp(-t * decay) * 0.8
	return _wav(s)


func _noise(dur: float, decay: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)
		s[i] = lp * exp(-t * decay) * 0.6
	return _wav(s)


## Мягкий приветливый «гав»: короткий тон с падающей высотой и шумовым дыханием.
func play_bark(age := 2) -> void:
	## Голос меняется с возрастом: щенок звонче, взрослый ниже.
	var base: float = [1.45, 1.15, 0.85][clampi(age, 0, 2)]
	_play(_bark, -6.0, base * randf_range(0.96, 1.05))


## Выключение звука гасит и уже звучащие эффекты, и музыку проигрывателя.
func stop_all() -> void:
	for p in _pool:
		p.stop()
	if _music_p:
		_music_p.stop()


func play_melody() -> bool:
	if muted or _music_p == null:
		return false
	_music_p.stream = _melody
	_music_p.play()
	return true


func stop_melody() -> void:
	if _music_p:
		_music_p.stop()


func is_melody() -> bool:
	return _music_p != null and _music_p.playing


## Короткая мелодия «музыкальной шкатулки» (~9 с, зациклена).
func _melody_wav() -> AudioStreamWAV:
	var notes := [392.0, 523.3, 659.3, 587.3, 523.3, 440.0, 392.0, 0.0, 440.0, 587.3, 698.5, 659.3, 587.3, 493.9, 523.3, 0.0]
	var step := 0.55
	var total := int(RATE * step * notes.size())
	var s := PackedFloat32Array()
	s.resize(total)
	for k in notes.size():
		var f: float = notes[k]
		if f <= 0.0:
			continue
		var start := int(RATE * step * k)
		var n := int(RATE * 0.9)
		for i in n:
			if start + i >= total:
				break
			var t := float(i) / RATE
			var v := sin(TAU * f * t) * 0.55 + sin(TAU * f * 2.0 * t) * 0.22 + sin(TAU * f * 3.0 * t) * 0.08
			s[start + i] += v * exp(-t * 4.5) * 0.5
	var w := _wav(s)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = total
	return w


func _bark_wav() -> AudioStreamWAV:
	var n := int(RATE * 0.22)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in n:
		var t := float(i) / RATE
		var f := 420.0 - 260.0 * (t / 0.22)
		ph += TAU * f / RATE
		var env := minf(t / 0.015, 1.0) * exp(-t * 14.0)
		var v := sin(ph) * 0.6 + sin(ph * 2.0) * 0.25 + rng.randf_range(-1.0, 1.0) * 0.12
		s[i] = v * env * 0.7
	return _wav(s)
