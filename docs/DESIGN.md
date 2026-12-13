# Train Company: Dokumen Desain

## Visi
Pemain adalah insinyur perkeretaapian: merancang jalur rel, kereta, sistem sinyal, dan teknologi pendukung, lalu menjalankan dan mengoptimalkannya.

## Pilar
1. **Rekayasa nyata**: kelandaian, radius tikungan, gauge, beban gandar, dan sinyal memengaruhi hasil.
2. **Grafis realistis**: material PBR, pencahayaan fisik, aset glTF; bukan low-poly.
3. **Kompleksitas bertahap**: mulai dari satu jalur sederhana sampai jaringan dengan sinyal dan jadwal.
4. **Nyaman di mobile**: kontrol sentuh, mode landscape, performa terjaga.

## Teknis
- Godot 4.3+, renderer Mobile, GDScript
- Rel berbasis spline (Path3D) dengan validasi geometri

## Roadmap
1. Prototype dunia 3D dan rel lurus (sudah ada)
2. Editor rel: letakkan, sambung, dan lengkungkan jalur dengan sentuhan
3. Kereta bergerak mengikuti rel dengan fisika sederhana
4. Sistem sinyal dan wesel
5. Ekonomi, penjadwalan, penelitian teknologi
6. Aset realistis, optimasi Android, rilis
