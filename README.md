# Train Company

Game simulasi 3D untuk Android: pemain menjadi insinyur perkeretaapian yang merancang rel, wesel, kontur tanah, dan menjalankan kereta. Grafis realistis (PBR), bukan low-poly.

- Engine: Godot 4.3 (renderer Mobile), GDScript
- Platform: Android (landscape)
- Dokumen desain: [docs/DESIGN.md](docs/DESIGN.md)
- Catatan hand off (status, arsitektur, TODO): [docs/HANDOFF.md](docs/HANDOFF.md)

## Fitur saat ini (v0.3)
- **Jaringan rel bebas**: ketuk tanah untuk menaruh titik; rel bisa disambung ke ujung atau badan rel lain. Radius tikungan minimum 20 m dan kelandaian maksimum 6% divalidasi.
- **Wesel**: sambung dari tengah rel untuk membuat percabangan; mode Wesel mengalihkan jalur (garis kuning = jalur aktif).
- **Kontur tanah**: naikkan, turunkan, ratakan, haluskan dengan ukuran kuas dan tinggi yang bisa diatur. Tanah di bawah rel otomatis diratakan (galian/timbunan).
- **Kereta** dengan 2 bogie yang mengikuti rel dan memilih jalur di wesel; tombol balik arah dan klakson.
- **Kamera bebas** (geser = lihat, 2 jari = geser, cubit = maju/mundur) dan **kamera bogie** (orbit mengelilingi bogie, bisa turun ke bawah kereta).
- **Suara prosedural**: gemuruh roda, ketukan sambungan rel per gandar, mesin, decit tikungan, klakson, wesel, pemasangan rel, tanah, angin.

## Build APK lewat GitHub
Workflow `.github/workflows/android.yml` membangun APK debug setiap push ke `main`.
Unduh hasilnya di tab **Actions**: pilih run terbaru, lalu artifact `traincompany-apk`.

## Menjalankan di komputer
Buka folder ini dengan Godot 4.3+, lalu tekan F5. Mouse otomatis dipakai sebagai sentuhan satu jari.
