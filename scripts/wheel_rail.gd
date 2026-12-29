class_name WheelRail
extends RefCounted
## Interaksi roda-rel kuasi-statis untuk satu kendaraan di tikungan: percepatan samping tak seimbang
## terhadap cant, perpindahan beban roda luar-dalam (guling), gaya rayap lateral jenuh pada gandar
## depan bogie kaku (sudut serang), gaya flens, rasio L/V dan batas Nadal pemanjatan flens.

const G := 9.81
const GAUGE_C := 1.505           # jarak sumbu kepala rel kiri-kanan (m)
const FLANGE_ANGLE := 1.2217     # sudut flens 70 derajat
const CG_HEIGHT := [1.6, 2.1, 2.3]   # tinggi pusat massa bermuatan (m): lokomotif, gerbong barang, gerbong tangki
const SUSPENSION_FACTOR := 1.2   # ayunan pegas memperbesar tinggi efektif pusat massa
const CREEP_COEFF := 1.0e7       # koefisien rayap lateral Kalker (N)
const HALF_WHEELBASE := 1.2      # setengah jarak gandar dalam satu bogie (m)
const CANT_DESIGN_SPEED := 13.9 # kecepatan desain cant (m/s)
const FLANGE_PLAY := 0.0075      # celah flens ke kepala rel per sisi (m)

static var wet := false


static func flange_friction() -> float:
	return 0.20 if wet else 0.35


static func adhesion(multiplier := 1.0) -> float:
	return (0.18 if wet else 0.30) * multiplier


## Batas Nadal: gaya samping / beban vertikal maksimum sebelum flens memanjat rel.
static func nadal_limit(mu: float) -> float:
	var t := tan(FLANGE_ANGLE)
	return (t - mu) / (1.0 + mu * t)


## Hasil: a_u (percepatan samping tak seimbang, + ke luar), lv, limit (Nadal), unload (0 = beban penuh,
## 1 = roda terangkat), q_out/q_in (beban roda luar/dalam, N), y (gaya flens, N).
static func evaluate(kind: int, mass: float, v: float, kappa: float, suspension_factor := SUSPENSION_FACTOR, wheel_adhesion_factor := 1.0) -> Dictionary:
	# Pertahankan tanda kelengkungan: gaya lateral harus berpindah sisi saat tikungan
	# berubah dari kiri ke kanan. Cant mengikuti arah tikungan, bukan sekadar besar radius.
	var turn_sign := signf(kappa)
	var k := absf(kappa)
	var cant := minf(GAUGE_C * CANT_DESIGN_SPEED * CANT_DESIGN_SPEED / G * k, 0.15)
	var a_u := turn_sign * (v * v * k - G * cant / 1.5)
	var q_axle := mass * G / 4.0
	var f_axle := mass * a_u / 4.0
	var h: float = CG_HEIGHT[clampi(kind, 0, CG_HEIGHT.size() - 1)] * suspension_factor
	# Transfer beban akibat momen guling: delta beban pada tiap sisi = F*h/gauge.
	var load_transfer := absf(f_axle) * h / GAUGE_C
	var load_side := signf(a_u)
	var q_out := clampf(q_axle * 0.5 + load_side * load_transfer, 0.0, q_axle)
	var q_in := q_axle - q_out
	var mu := flange_friction()
	# Gaya lateral inersia adalah kebutuhan gaya kontak total, bukan gaya tambahan
	# di atas gaya rayap. Hanya sisa setelah kapasitas adhesi terlampaui yang
	# dibebankan ke flens dan dibandingkan dengan batas Nadal.
	var contact_capacity := adhesion(wheel_adhesion_factor) * q_axle
	var flange_force := maxf(absf(f_axle) - contact_capacity, 0.0)
	var y := signf(a_u) * flange_force
	# q_out adalah beban pada sisi yang menerima gaya lateral (sisi tertekan).
	# Jangan membagi gaya flens dengan roda sisi seberang yang sedang unloading:
	# hal itu membuat L/V melonjak tidak masuk akal ketika cant overbalanced.
	var lv := flange_force / maxf(q_out, q_axle * 0.05)
	return {
		"a_u": a_u,
		"lv": lv,
		"limit": nadal_limit(mu),
		"unload": 1.0 - minf(q_out, q_in) / (q_axle * 0.5),
		"q_out": q_out,
		"q_in": q_in,
		"y": y,
		"flange_force": flange_force,
		"cant": cant,
	}
