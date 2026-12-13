# Train Company: Dokumen Desain

## Visi
Pemain adalah insinyur perkeretaapian: merancang jalur rel, kereta, sistem sinyal, dan teknologi pendukung, lalu menjalankan dan mengoptimalkannya.

## Pilar
1. **Rekayasa nyata**: kelandaian, radius tikungan, gauge, beban gandar, dan sinyal memengaruhi hasil.
2. **Grafis realistis**: material PBR, pencahayaan fisik, aset glTF; bukan low-poly.
3. **Kompleksitas bertahap**: mulai dari satu jalur sederhana sampai jaringan dengan sinyal dan jadwal.
4. **Nyaman di mobile**: kontrol sentuh, mode landscape, performa terjaga.
5. **Lihat mesinnya**: kamera bebas dan kamera bogie untuk mengamati roda, bogie, dan rel bekerja.

## Teknis
- Godot 4.3+, renderer Mobile, GDScript
- Rel berbasis Curve3D (Catmull-Rom), dirender dengan MultiMesh
- Kereta: badan + dua bogie yang mengikuti rel sendiri-sendiri, roda berputar sesuai jarak tempuh
- CI: GitHub Actions membangun APK debug (godot-ci)

## Roadmap
1. [x] Prototype dunia 3D dan rel
2. [x] Editor rel sentuh (titik + kurva halus)
3. [x] Kereta bergerak mengikuti rel, roda berputar
4. [x] Kamera bebas dan kamera bogie
5. [x] Build APK otomatis di GitHub
6. [ ] Validasi geometri rel (radius tikungan minimum, kelandaian)
7. [ ] Wesel dan persimpangan
8. [ ] Sistem sinyal
9. [ ] Ekonomi, penjadwalan, penelitian teknologi
10. [ ] Aset realistis (glTF, tekstur PBR), optimasi Android, rilis
