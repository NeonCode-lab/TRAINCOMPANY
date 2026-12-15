# Train Company

Game simulasi 3D untuk Android: pemain menjadi insinyur perkeretaapian yang merancang rel, wesel, kontur tanah, lalu menjalankan lokomotif dan gerbong dengan fisika kereta api yang nyata (langsir, kopel, rem udara). Grafis realistis (PBR), bukan low-poly.

- Engine: Godot 4.3 (renderer Mobile), GDScript
- Platform: Android (landscape)
- Dokumen desain: [docs/DESIGN.md](docs/DESIGN.md)
- Catatan hand off (status, arsitektur, cara menguji, TODO): [docs/HANDOFF.md](docs/HANDOFF.md)

## Fitur saat ini (v0.5)
- **Jaringan rel bebas** dengan geometri nyata: gauge 1.435 mm, profil rel (kepala, badan, kaki), bantalan, balast, cant (kemiringan) di tikungan. Radius minimum 20 m dan kelandaian maksimum 6% divalidasi.
- **Wesel nyata**: lidah wesel yang bergerak (terbuka sampai 110 mm), jantung (frog) dengan celah rel, dan rel penuntun. Mode Wesel mengalihkan lidah dan kereta mengikuti rute.
- **Roda detail**: tapak, flens, pelat, naf, as, kotak gandar, sepatu rem, dan tanda putih/oranye di pelat roda supaya putarannya terlihat. Bogie punya rangka samping dan pegas. Tiap gandar menapak di rel sendiri, jadi bogie menyerong di tikungan dan wesel.
- **Kopel knuckle**: rahang yang membuka dan menutup, tangkai kopel yang menyesuaikan sudut antar gerbong, selang udara rem yang melengkung. Kopel mengunci karena benturan (maks 7 km/j), bisa putus kalau ditarik lebih dari 1,1 MN, dan hanya bisa dilepas saat berhenti dan kopel kendor.
- **Fisika kereta**: gaya tarik berbatas daya dan adhesi (roda selip), hambatan Davis, hambatan tikungan dan tanjakan, rem udara dengan jeda perambatan, kelonggaran dan pegas kopel (run-in/run-out), tabrakan dengan restitusi, batas kecepatan di tikungan (percepatan samping tak seimbang terhadap cant).
- **Kontrol masinis**: gas 0-8, rem bertahap dan darurat, pembatas kecepatan, balik arah, klakson. Panel menampilkan gaya tarik, gaya kopel, tanjakan, radius tikungan, dan percepatan samping.
- **Kontur tanah**, **taruh kendaraan**, **kamera bebas** dan **kamera bogie** (orbit di bogie mana pun, bisa di bawah kereta).
- **Suara prosedural**: gemuruh roda, ketukan sambungan rel per gandar, mesin (mengikuti gas), decit, klakson, kopel, tabrakan, desis udara rem, wesel, angin.

## Build APK lewat GitHub
Workflow `.github/workflows/android.yml` membangun APK debug setiap push ke `main` (dan saat release dipublikasikan).
Unduh hasilnya di tab **Actions**: pilih run terbaru, lalu artifact `traincompany-apk`.

## Menjalankan di komputer
Buka folder ini dengan Godot 4.3+, lalu tekan F5. Mouse otomatis dipakai sebagai sentuhan satu jari.
