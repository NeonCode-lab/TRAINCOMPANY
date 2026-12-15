# Train Company: Dokumen Desain

## Visi
Pemain adalah insinyur perkeretaapian: merancang jalur rel, wesel, kontur tanah, lalu mengoperasikan lokomotif dan gerbong (langsir, kopel, rem, sinyal, jadwal) dan mengembangkan teknologinya.

## Pilar
1. **Rekayasa nyata**: kelandaian, radius tikungan, cant, gauge, beban gandar, adhesi, dan sinyal memengaruhi hasil.
2. **Grafis realistis**: material PBR, pencahayaan fisik, aset glTF; bukan low-poly.
3. **Kompleksitas bertahap**: dari satu jalur sampai jaringan dengan wesel, langsir, sinyal, dan jadwal.
4. **Nyaman di mobile**: kontrol sentuh, mode landscape, performa terjaga.
5. **Lihat mesinnya**: kamera bebas dan kamera bogie untuk mengamati roda, bogie, kopel, lidah wesel, dan jantung wesel bekerja.
6. **Suara hidup**: setiap aksi dan gerakan kereta punya suara.

## Model fisika (consist.gd)
Setiap kendaraan adalah benda satu dimensi di sepanjang jalur dengan massa, kecepatan, dan rem sendiri. Integrasi semi-implisit dengan 4 sub-langkah per frame.
- **Gaya tarik**: F = min(F_awal, P / v) x posisi gas, F_awal = 320 kN, P = 1,9 MW. Batas adhesi mu(v) = 0,30 / (1 + 0,02 v) dikali berat lokomotif; bila diminta lebih, roda selip dan gaya turun ke 75% batas.
- **Hambatan**: gelinding + bantalan m g (0,0015 + 0,00004 v) (Davis), aerodinamika 1/2 rho CdA v^2 (CdA 9 m^2 untuk kendaraan terdepan, 1,5 untuk lainnya), tikungan m g 0,5 kappa, tanjakan m g sin(theta).
- **Rem udara**: tuas dinas (0/25/50/100%) atau darurat; tekanan tiap kendaraan mengejar target dengan jeda yang bertambah menurut posisi dalam rangkaian (perambatan pipa rem), pelepasan lebih lambat dari pemasangan. Perlambatan penuh 0,75 m/s^2 (dinas), 1,1 m/s^2 (darurat).
- **Kopel**: kelonggaran bebas +-60 mm, lalu pegas 3 MN/m dengan peredam (rasio 0,35, tiga kali lebih besar saat melepas beban untuk meniru gigi tarik gesek). Gaya tarik di atas 1,1 MN memutus kopel. Gaya antar kendaraan menghasilkan run-in dan run-out.
- **Kopel dengan benturan**: kecepatan tutup <= 2 m/s dan minimal satu rahang terbuka agar mengunci; lebih cepat menghasilkan impuls tumbukan dengan restitusi 0,25.
- **Tikungan**: cant h = 11,8 V^2 / R (V = 40 km/j, maksimum 150 mm); percepatan samping tak seimbang |v^2 kappa - g h / 1,5| di atas 2 m/s^2 membuat kereta tergelincir.
- **Geometri**: kurva Bezier per ruas; kelengkungan dari tiga titik (jari-jari lingkaran luar); orientasi permukaan dengan roll cant; tiap gandar diposisikan sendiri di jalur sehingga bogie dan badan mengikuti rantai gandar.
- **Wesel**: node dengan 3 ruas. Lidah (7 m) di rel dalam kedua cabang; yang tidak dipilih terbuka sampai 110 mm di ujung. Jantung ditentukan di jarak ketika sumbu kedua cabang terpisah sebesar jarak antar sumbu kepala rel. Rel penuntun di sisi berlawanan jantung.

## Teknis
- Godot 4.3+, renderer Mobile, GDScript
- Medan: heightmap 101x101 (200 m), mesh dibangun ulang saat diubah
- Kereta: Vehicle (model + 4 gandar), Consist (fisika + posisi di graf), Fleet (kopel, tabrakan, pemilihan)
- Suara: sampel WAV dibuat prosedural saat runtime (sfx.gd, sfx_coupling.gd)
- CI: GitHub Actions membangun APK debug (godot-ci)
- Uji: `tests/test_sim.gd` (simulasi headless)

## Roadmap
1. [x] Prototype dunia 3D dan rel
2. [x] Kereta bergerak, kamera bebas dan bogie
3. [x] Build APK otomatis di GitHub
4. [x] Jaringan rel bebas, wesel, kontur tanah, validasi geometri
5. [x] Suara prosedural
6. [x] Lokomotif, gerbong, kopel, langsir
7. [x] Fisika kereta (traksi, adhesi, hambatan, rem udara, kopel pegas, tabrakan, derailment)
8. [x] Roda dan wesel detail (lidah, jantung, rel penuntun), cant
9. [ ] Simpan dan muat peta
10. [ ] Sinyal, blok jalur, pengunci wesel
11. [ ] Jadwal, ekonomi, penelitian teknologi
12. [ ] Aset realistis (glTF, tekstur PBR, rekaman suara asli), optimasi Android, rilis
