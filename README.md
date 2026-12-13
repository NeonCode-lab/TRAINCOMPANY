# Train Company

Game simulasi 3D untuk Android: pemain menjadi insinyur perkeretaapian yang merancang rel, kereta, sistem sinyal, dan teknologinya. Grafis realistis (PBR), bukan low-poly.

- Engine: Godot 4.3 (renderer Mobile), GDScript
- Platform: Android (landscape)
- Dokumen desain: [docs/DESIGN.md](docs/DESIGN.md)

## Fitur saat ini
- Editor rel: ketuk tanah untuk menaruh titik, kurva halus otomatis (gauge 1,435 m, bantalan, balast)
- Kereta dengan dua bogie dan roda yang berputar mengikuti rel
- **Kamera bebas**: geser = lihat sekeliling, 2 jari = geser kamera, cubit = maju/mundur
- **Kamera bogie**: orbit mengelilingi bogie, bisa turun ke bawah kereta untuk melihat roda berjalan di atas rel

## Build APK lewat GitHub
Workflow **Build Android APK** (`.github/workflows/android.yml`) membangun APK debug setiap push ke `main`.
Unduh hasilnya di tab **Actions**: pilih run terbaru, lalu artifact `traincompany-apk`.

## Menjalankan di komputer
Buka folder ini dengan Godot 4.3+, lalu tekan F5. Mouse otomatis dipakai sebagai sentuhan satu jari.
