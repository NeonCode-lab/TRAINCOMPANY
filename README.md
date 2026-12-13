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
File workflow ada di `ci/android.yml`. Agar aktif, pindahkan ke `.github/workflows/android.yml`
(di GitHub: buka file, tekan ikon pensil, ubah nama/path file, lalu commit).
Setelah itu setiap push ke `main` membangun APK debug. Unduh hasilnya di tab **Actions**:
pilih run terbaru, lalu artifact `traincompany-apk`.

## Menjalankan di komputer
Buka folder ini dengan Godot 4.3+, lalu tekan F5. Mouse otomatis dipakai sebagai sentuhan satu jari.
