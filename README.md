# Train Company

Game simulasi 3D untuk Android: pemain menjadi insinyur perkeretaapian yang merancang rel, wesel, kontur tanah, lalu menjalankan lokomotif dan gerbong (termasuk langsir dan kopel). Grafis realistis (PBR), bukan low-poly.

- Engine: Godot 4.3 (renderer Mobile), GDScript
- Platform: Android (landscape)
- Dokumen desain: [docs/DESIGN.md](docs/DESIGN.md)
- Catatan hand off (status, arsitektur, TODO): [docs/HANDOFF.md](docs/HANDOFF.md)

## Fitur saat ini (v0.4)
- **Jaringan rel bebas**: ketuk tanah untuk menaruh titik; rel bisa disambung ke ujung atau badan rel lain. Radius tikungan minimum 20 m dan kelandaian maksimum 6% divalidasi.
- **Wesel**: sambung dari tengah rel untuk membuat percabangan; mode Wesel mengalihkan jalur (garis kuning = jalur aktif).
- **Kontur tanah**: naikkan, turunkan, ratakan, haluskan. Tanah di bawah rel otomatis diratakan.
- **Lokomotif dan gerbong**: lokomotif, gerbong barang, gerbong tangki. Tiap kendaraan punya 2 bogie dan kopel di kedua ujung. Taruh kendaraan di rel (mode Taruh kendaraan) atau tambah gerbong di belakang rangkaian dengan tombol + Gerbong.
- **Kopel**: dorong rangkaian pelan (maks 4 m/s) ke rangkaian lain untuk mengopel otomatis (bisa dimatikan). Lebih cepat dari itu = tabrakan. Mode Kopel: ketuk sambungan antar kendaraan untuk melepas kopel. Lokomotif bisa mendorong atau menarik gerbong; Balik arah membalik seluruh rangkaian.
- **Langsir**: ganti rangkaian yang dikendalikan, atur wesel, ambil gerbong dari jalur cabang. Contoh awal: lokomotif di jalur utama dan dua gerbong parkir di jalur cabang.
- **Kamera bebas** dan **kamera bogie** (orbit mengelilingi bogie mana pun dalam rangkaian, bisa turun ke bawah kereta).
- **Suara prosedural**: gemuruh roda, ketukan sambungan rel per gandar, mesin, decit tikungan, klakson, wesel, kopel, tabrakan, pemasangan rel, tanah, angin.

## Build APK lewat GitHub
Workflow `.github/workflows/android.yml` membangun APK debug setiap push ke `main`.
Unduh hasilnya di tab **Actions**: pilih run terbaru, lalu artifact `traincompany-apk`.

## Menjalankan di komputer
Buka folder ini dengan Godot 4.3+, lalu tekan F5. Mouse otomatis dipakai sebagai sentuhan satu jari.
