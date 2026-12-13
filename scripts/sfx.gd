class_name Sfx
extends RefCounted
## Efek suara prosedural: dibuat saat runtime sehingga tidak butuh file audio.
## Ganti dengan rekaman asli (OGG/WAV) nanti untuk realisme maksimal.

const RATE := 22050

static var _cache := {}


static func get_sound(sound_name: String) -> AudioStreamWAV:
	if not _cache.has(sound_name):
		_cache[sound_name] = _make(sound_name)
	return _cache[sound_name]


static func _make(sound_name: String) -> AudioStreamWAV:
	match sound_name:
		"rumble":
			return _wav(_loopify(_noise(RATE * 2 + 2205, 0.12, 11), 2205), true)
		"wind":
			var w := _loopify(_noise(RATE * 3 + 4410, 0.03, 5), 4410)
			for i in w.size():
				w[i] *= 0.6 + 0.4 * sin(TAU * float(i) / w.size())
			return _wav(w, true)
		"engine":
			return _wav(_engine(), true)
		"squeal":
			return _wav(_squeal(), true)
		"clack_a":
			return _wav(_clack(1650.0, 2800.0, 900.0, 3), false)
		"clack_b":
			return _wav(_clack(1900.0, 3300.0, 1100.0, 4), false)
		"switch":
			return _wav(_switch(), false)
		"clank":
			return _wav(_clank(), false)
		"thud":
			return _wav(_thud(), false)
		"horn":
			return _wav(_horn(), false)
	return _wav(PackedFloat32Array([0.0]), false)


static func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


# Derau yang disaring (low-pass dua tahap); a kecil = lebih dalam.
static func _noise(count: int, a: float, seed_value: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := PackedFloat32Array()
	out.resize(count)
	var y1 := 0.0
	var y2 := 0.0
	var peak := 0.0001
	for i in count:
		y1 += a * (rng.randf_range(-1.0, 1.0) - y1)
		y2 += a * (y1 - y2)
		out[i] = y2
		peak = maxf(peak, absf(y2))
	for i in count:
		out[i] = out[i] / peak * 0.9
	return out


# Buat sampel bisa di-loop mulus dengan crossfade ekor ke kepala.
static func _loopify(src: PackedFloat32Array, fade: int) -> PackedFloat32Array:
	var n := src.size() - fade
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = src[i]
	for i in fade:
		var t := float(i) / fade
		out[i] = src[i] * t + src[n + i] * (1.0 - t)
	return out


# Mesin diesel/listrik: harmonik 60 Hz dengan denyut 12 Hz (periode tepat 1 detik).
static func _engine() -> PackedFloat32Array:
	var n := RATE * 2
	var raw := PackedFloat32Array()
	raw.resize(n)
	var y1 := 0.0
	var y2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for k in range(1, 9):
			v += sin(TAU * 60.0 * k * t + k * 1.3) / k
		v *= 0.65 + 0.35 * sin(TAU * 12.0 * t)
		y1 += 0.3 * (v - y1)
		y2 += 0.3 * (y1 - y2)
		raw[i] = y2
	var out := PackedFloat32Array()
	out.resize(RATE)
	var peak := 0.0001
	for i in RATE:
		out[i] = raw[RATE + i]
		peak = maxf(peak, absf(out[i]))
	for i in RATE:
		out[i] = out[i] / peak * 0.8
	return out


# Decit roda di tikungan.
static func _squeal() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(RATE)
	for i in RATE:
		var t := float(i) / RATE
		var v := sin(TAU * 2400.0 * t) * 0.5 + sin(TAU * 3100.0 * t + 1.0) * 0.35 + sin(TAU * 1800.0 * t) * 0.2
		out[i] = v * (0.7 + 0.3 * sin(TAU * 9.0 * t)) * 0.6
	return out


# Roda melintasi sambungan rel: ketukan logam + hentakan rendah.
static func _clack(f1: float, f2: float, f3: float, seed_value: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var n := int(RATE * 0.2)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := sin(TAU * f1 * t) * 0.5 + sin(TAU * f2 * t) * 0.35 + sin(TAU * f3 * t) * 0.25
		v *= exp(-t * 38.0)
		v += sin(TAU * 110.0 * t) * exp(-t * 50.0) * 0.6
		if t < 0.006:
			v += rng.randf_range(-1.0, 1.0) * 0.8 * (1.0 - t / 0.006)
		out[i] = v * 0.8
	return out


# Wesel berpindah: hentakan, gesekan, lalu klik kedua.
static func _switch() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var n := int(RATE * 0.35)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += 0.2 * (rng.randf_range(-1.0, 1.0) - lp)
		var v := sin(TAU * 85.0 * t) * exp(-t * 20.0) * 0.9
		v += lp * exp(-t * 40.0) * 1.2
		v += sin(TAU * 1250.0 * t) * exp(-t * 25.0) * 0.3
		if t >= 0.09:
			var t2 := t - 0.09
			v += sin(TAU * 1500.0 * t2) * exp(-t2 * 45.0) * 0.5
		out[i] = v * 0.8
	return out


# Rel dipasang: dentang logam.
static func _clank() -> PackedFloat32Array:
	var n := int(RATE * 0.5)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := sin(TAU * 1500.0 * t) * exp(-t * 10.0) * 0.5
		v += sin(TAU * 2370.0 * t) * exp(-t * 14.0) * 0.35
		v += sin(TAU * 3600.0 * t) * exp(-t * 20.0) * 0.25
		out[i] = v * 0.8
	return out


# Tanah dibentuk: gedebuk tanah.
static func _thud() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var n := int(RATE * 0.4)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += 0.08 * (rng.randf_range(-1.0, 1.0) - lp)
		var v := lp * exp(-t * 12.0) * 4.0 + sin(TAU * 65.0 * t) * exp(-t * 18.0) * 0.8
		out[i] = v * 0.7
	return out


# Klakson tiga nada dengan harmonik.
static func _horn() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	var dur := 1.8
	var n := int(RATE * dur)
	var freqs := [311.13, 369.99, 466.16]
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for f in freqs:
			for k in range(1, 4):
				v += sin(TAU * f * k * t) / k
		var env := minf(t / 0.08, 1.0) * minf((dur - t) / 0.35, 1.0)
		out[i] = v * env * 0.18 + rng.randf_range(-1.0, 1.0) * 0.02 * env
	return out
