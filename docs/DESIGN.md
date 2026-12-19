# Train Company: Dokumen Desain

## Visi
Pemain adalah insinyur perkeretaapian: merancang jalur rel, wesel, kontur tanah, lalu mengoperasikan lokomotif dan gerbong (langsir, kopel, rem, sinyal, jadwal) dan mengembangkan teknologinya.

## Pilar
1. **Rekayasa nyata**: kelandaian, radius tikungan, cant, gauge, beban gandar, adhesi, interaksi roda-rel, dan sinyal memengaruhi hasil.
2. **Grafis realistis**: material PBR, pencahayaan fisik, aset glTF; bukan low-poly.
3. **Kompleksitas bertahap**: dari satu jalur sampai jaringan dengan wesel, langsir, sinyal, dan jadwal.
4. **Nyaman di mobile**: kontrol sentuh, mode landscape, performa terjaga.
5. **Lihat mesinnya**: kamera bebas dan kamera bogie untuk mengamati roda, bogie, kopel, lidah wesel, dan jantung wesel bekerja.
6. **Jelaskan penyebabnya**: setiap kegagalan (tergelincir, kopel putus, tabrakan) disertai alasan fisika yang terukur.
7. **Suara hidup**: setiap aksi dan gerakan kereta punya suara.

## Model fisika (consist.gd, wheel_rail.gd)
Setiap kendaraan adalah benda satu dimensi di sepanjang jalur dengan massa, kecepatan, dan rem sendiri. Integrasi semi-implisit dengan 4 sub-langkah per frame.
- **Gaya tarik**: F = min(F_awal, P / v) x posisi gas, F_awal = 320 kN, P = 1,9 MW. Batas adhesi mu(v) = mu0 / (1 + 0,02 v) dikali berat lokomotif (mu0 = 0,30 kering, 0,18 hujan); bila diminta lebih, roda selip dan gaya turun ke 75% batas.
- **Hambatan**: gelinding + bantalan m g (0,0015 + 0,00004 v) (Davis), aerodinamika 1/2 rho CdA v^2, tikungan m g 0,5 kappa, tanjakan m g sin(theta). Rem tangan menahan sampai 2% di rangkaian tanpa lokomotif.
- **Rem udara**: tuas dinas (0/25/50/100%) atau darurat; tekanan tiap kendaraan mengejar target dengan jeda yang bertambah menurut posisi dalam rangkaian (perambatan pipa rem), pelepasan lebih lambat dari pemasangan. Perlambatan penuh 0,75 m/s^2 (dinas), 1,1 m/s^2 (darurat).
- **Kopel**: kelonggaran bebas +-60 mm, pegas 3 MN/m dengan peredam (rasio 0,35, tiga kali lebih besar saat melepas beban untuk meniru gigi tarik gesek), penyangga keras setelah 200 mm tekan. Gaya tarik di atas 1,1 MN memutus kopel.
- **Kopel dengan benturan**: kecepatan tutup <= 2 m/s dan minimal satu rahang terbuka agar mengunci; lebih cepat menghasilkan impuls tumbukan dengan restitusi 0,25. Deteksi tabrakan menyapu: jarak tempuh per frame dibatasi jarak ke rangkaian di depan.
- **Interaksi roda-rel (kuasi-statis)**: percepatan samping tak seimbang a_u = v^2 kappa - g h_cant / 1,5. Gaya samping per gandar F = m a_u / 4. Perpindahan beban roda dQ = 2 F h_cg / 1,505 (h_cg bermuatan: lokomotif 1,6 m, gerbong barang 2,1 m, tangki 2,3 m, dikali 1,2 untuk ayunan pegas). Gaya rayap lateral jenuh pada gandar depan bogie kaku: F_cr = mu Q tanh(C alpha / (mu Q)), alpha = 1,2 kappa, C = 1e7 N. Gaya flens Y = F_cr + F. Rasio L/V = Y / Q roda terbebani; batas Nadal (tan 70 derajat - mu) / (1 + mu tan 70 derajat) (1,22 untuk mu = 0,35). Tergelincir bila L/V melewati batas Nadal lebih dari 0,12 detik (flens memanjat) atau beban roda dalam hilang lebih dari 0,2 detik (guling).
- **Cant**: h = 11,8 V^2 / R (V = 40 km/j, maksimum 150 mm); badan kendaraan dan rel dimiringkan sesuai cant.
- **Geometri**: kurva Bezier per ruas; kelengkungan dari tiga titik (jari-jari lingkaran luar); tiap gandar diposisikan sendiri di jalur, gandar kaku di rangka bogie (sejajar, terlihat sudut serang), badan mengikuti rantai gandar.
- **Wesel**: node dengan 3 ruas, radius cabang >= 90 m (setara wesel #9). Lidah (7 m) di rel dalam kedua cabang; yang tidak dipilih terbuka sampai 110 mm di ujung. Jantung ditentukan di jarak ketika sumbu kedua cabang terpisah sebesar jarak antar sumbu kepala rel (sekitar 29-34 m untuk cabang demo). Rel penuntun di sisi berlawanan jantung. Bantalan panjang dan balast lebar di zona wesel. Wesel terkunci bila ada kendaraan di atasnya; terlindas dari ujung cabang yang salah posisi.

## Teknis
- Godot 4.3+, renderer Mobile, GDScript
- Medan: heightmap 101x101 (200 m), mesh dibangun ulang saat diubah
- Kereta: Vehicle (model + 4 gandar), Consist (fisika + posisi di graf), Fleet (kopel, tabrakan, pemilihan), WheelRail (roda-rel)
- Suara: sampel WAV dibuat prosedural saat runtime (sfx.gd, sfx_coupling.gd)
- CI: GitHub Actions membangun APK debug (godot-ci)
- Uji: `tests/` (simulasi headless: kopel, tabrakan, tergelincir)

## Roadmap
1. [x] Prototype dunia 3D dan rel
2. [x] Kereta bergerak, kamera bebas dan bogie
3. [x] Build APK otomatis di GitHub
4. [x] Jaringan rel bebas, wesel, kontur tanah, validasi geometri
5. [x] Suara prosedural
6. [x] Lokomotif, gerbong, kopel, langsir
7. [x] Fisika kereta (traksi, adhesi, hambatan, rem udara, kopel pegas, tabrakan menyapu)
8. [x] Roda dan wesel detail (lidah, jantung, rel penuntun, bantalan panjang), cant, sambungan rel
9. [x] Interaksi roda-rel dan penjelasan tergelincir (L/V, Nadal, guling)
10. [ ] Simpan dan muat peta
11. [ ] Sinyal, blok jalur, interlocking wesel
12. [ ] Dinamika lateral roda (hunting, keausan profil), jenis wesel lain
13. [ ] Jadwal, ekonomi, penelitian teknologi
14. [ ] Aset realistis (glTF, tekstur PBR, rekaman suara asli), optimasi Android, rilis
