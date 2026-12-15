class_name SfxCoupling
extends RefCounted
## Suara kopel menyambung, tabrakan, dan desis udara rem (prosedural). Nama lain diteruskan ke Sfx.
## Catatan: sebaiknya digabung ke sfx.gd suatu saat nanti.

const RATE := 22050

static var _cache := {}


static func get_sound(sound_name: String) -> AudioStreamWAV:
	if sound_name != "couple" and sound_name != "bump" and sound_name != "hiss":
		return Sfx.get_sound(sound_name)
	if not _cache.has(sound_name):
		var samples := _couple() if sound_name == "couple" else (_bump() if sound_name == "bump" else _hiss())
		_cache[sound_name] = Sfx._wav(samples, false)
	return _cache[sound_name]


# Kopel menyambung: hentakan berat, benturan logam, lalu bunyi kunci menutup.
static func _couple() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var n := int(RATE * 0.6)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += 0.25 * (rng.randf_range(-1.0, 1.0) - lp)
		var v := sin(TAU * 70.0 * t) * exp(-t * 12.0)
		v += lp * exp(-t * 35.0) * 1.5
		v += sin(TAU * 1800.0 * t) * exp(-t * 28.0) * 0.5
		v += sin(TAU * 2700.0 * t) * exp(-t * 34.0) * 0.3
		if t >= 0.08:
			var t2 := t - 0.08
			v += sin(TAU * 2200.0 * t2) * exp(-t2 * 40.0) * 0.5
			v += sin(TAU * 60.0 * t2) * exp(-t2 * 18.0) * 0.6
		out[i] = v * 0.7
	return out


# Tabrakan/benturan: gedebuk berat dengan denting logam.
static func _bump() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 57
	var n := int(RATE * 0.5)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += 0.15 * (rng.randf_range(-1.0, 1.0) - lp)
		var v := lp * exp(-t * 18.0) * 3.0
		v += sin(TAU * 50.0 * t) * exp(-t * 12.0)
		v += sin(TAU * 900.0 * t) * exp(-t * 25.0) * 0.3
		out[i] = v * 0.8
	return out


# Desis udara rem: derau disaring dengan selubung naik cepat lalu turun.
static func _hiss() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var n := int(RATE * 1.0)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += 0.5 * (rng.randf_range(-1.0, 1.0) - lp)
		out[i] = lp * minf(t / 0.03, 1.0) * exp(-t * 3.5) * 0.7
	return out
