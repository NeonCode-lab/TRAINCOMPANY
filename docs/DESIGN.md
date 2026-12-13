# Train Company: Dokumen Desain

## Visi
Pemain adalah insinyur perkeretaapian: merancang jalur rel, wesel, kontur tanah, kereta, sinyal, dan teknologi pendukung, lalu menjalankan dan mengoptimalkannya.

## Pilar
1. **Rekayasa nyata**: kelandaian, radius tikungan, gauge, beban gandar, dan sinyal memengaruhi hasil.
2. **Grafis realistis**: material PBR, pencahayaan fisik, aset glTF; bukan low-poly.
3. **Kompleksitas bertahap**: dari satu jalur sampai jaringan dengan wesel, sinyal, dan jadwal.
4. **Nyaman di mobile**: kontrol sentuh, mode landscape, performa terjaga.
5. **Lihat mesinnya**: kamera bebas dan kamera bogie untuk mengamati roda, bogie, dan rel bekerja.
6. **Suara hidup**: setiap aksi dan gerakan kereta punya suara.

## Teknis
- Godot 4.3+, renderer Mobile, GDScript
- Medan: heightmap 101x101 (200 m), mesh dibangun ulang saat diubah
- Jaringan rel: graf TrackNode + TrackEdge (Bezier, tangen berkelanjutan di node)
- Wesel: node dengan 3 ruas; dua cabang diurutkan lurus/belok dari simpangan samping
- Kereta: bogie depan menyusuri graf, bogie belakang mengikuti jejak (trail)
- Suara: sampel WAV dibuat prosedural saat runtime (sfx.gd)
- CI: GitHub Actions membangun APK debug (godot-ci)

## Roadmap
1. [x] Prototype dunia 3D dan rel
2. [x] Kereta bergerak, roda berputar, kamera bebas dan bogie
3. [x] Build APK otomatis di GitHub (workflow ditambahkan manual)
4. [x] Jaringan rel bebas, sambungan antar rel
5. [x] Wesel yang bisa dialihkan
6. [x] Alat kontur tanah
7. [x] Validasi radius tikungan dan kelandaian
8. [x] Suara prosedural
9. [ ] Simpan dan muat peta
10. [ ] Sinyal dan blok jalur
11. [ ] Beberapa kereta, jadwal, ekonomi, penelitian teknologi
12. [ ] Aset realistis (glTF, tekstur PBR, rekaman suara asli), optimasi Android, rilis
