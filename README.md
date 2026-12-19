# Train Company

Game simulasi 3D untuk Android: pemain menjadi insinyur perkeretaapian yang merancang rel, wesel, kontur tanah, lalu menjalankan lokomotif dan gerbong dengan fisika kereta api yang nyata (langsir, kopel, rem udara, interaksi roda-rel). Grafis realistis (PBR), bukan low-poly.

- Engine: Godot 4.3 (renderer Mobile), GDScript
- Platform: Android (landscape)
- Dokumen desain: [docs/DESIGN.md](docs/DESIGN.md)
- Catatan hand off (status, arsitektur, cara menguji, TODO): [docs/HANDOFF.md](docs/HANDOFF.md)

## Fitur saat ini (v0.6)
- **Rel nyata**: jarak sisi dalam 1.435 mm, profil rel (kepala, badan, kaki), sambungan rel tiap 12 m dengan pelat penyambung dan celah, bantalan, balast, cant (kemiringan) di tikungan. Radius minimum 20 m dan kelandaian maksimum 6%.
- **Wesel standar**: cabang wesel wajib radius minimal 90 m. Lidah wesel bergerak (terbuka sampai 110 mm), jantung (frog) dengan celah rel, rel penuntun, bantalan panjang dan balast lebar di zona wesel. Wesel **terkunci** kalau ada kendaraan di atasnya; wesel yang dilewati dari ujung cabang yang salah posisi terlindas (tergelincir bila lebih dari 14 km/j).
- **Roda dan interaksi roda-rel**: roda detail dengan tanda putaran, gandar kaku di rangka bogie (terlihat sudut serang di tikungan), flens yang memerah saat beban samping mendekati batas. Perhitungan percepatan samping tak seimbang terhadap cant, perpindahan beban roda, gaya rayap, L/V dan batas Nadal. Tergelincir **dijelaskan penyebabnya**: flens memanjat rel atau terguling karena beban roda dalam hilang. Rel hujan menurunkan adhesi.
- **Kopel knuckle**: rahang membuka dan menutup, tuas pelepas kuning, selang udara rem. Kopel mengunci karena benturan pelan (maks 7 km/j), bisa putus bila ditarik lebih dari 1,1 MN, dan hanya bisa dilepas saat berhenti dan kopel kendor. Gerbong tanpa lokomotif ditahan rem tangan.
- **Tabrakan menyapu**: kendaraan tidak bisa menembus rangkaian lain di frame rate berapa pun; benturan cepat memantul dengan impuls dan penyangga kopel yang keras.
- **Fisika kereta**: gaya tarik berbatas daya dan adhesi (roda selip), hambatan Davis, hambatan tikungan dan tanjakan, rem udara dengan jeda perambatan, kelonggaran dan pegas kopel (run-in/run-out).
- **Kontrol masinis**: gas 0-8, rem bertahap dan darurat, pembatas kecepatan, cuaca, balik arah, klakson. Panel menampilkan gaya tarik, gaya kopel, tanjakan, radius tikungan, percepatan samping, L/V dan beban roda.
- Kontur tanah, taruh kendaraan, kamera bebas dan kamera bogie, suara prosedural.

## Build APK lewat GitHub
Workflow `.github/workflows/android.yml` membangun APK debug setiap push ke `main` (dan saat release dipublikasikan).
Unduh hasilnya di tab **Actions**: pilih run terbaru, lalu artifact `traincompany-apk`.

## Menjalankan di komputer
Buka folder ini dengan Godot 4.3+, lalu tekan F5. Mouse otomatis dipakai sebagai sentuhan satu jari.
