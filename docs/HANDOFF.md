# Catatan Hand Off

Dipakai untuk melanjutkan pekerjaan kalau sesi terputus atau berganti. Baca file ini dulu, lalu cek commit terakhir.

## Konteks proyek
- Repo: NeonCode-lab/TRAINCOMPANY. Game 3D Android, Godot 4.3 (renderer Mobile), GDScript, grafis realistis (bukan low-poly).
- Pengguna berbahasa Indonesia; UI game dan dokumen ditulis dalam bahasa Indonesia, nama kode dalam bahasa Inggris/Indonesia campur seperti yang sudah ada.
- Pengguna menyerahkan keputusan teknis ke developer (Claude).
- Token GitHub yang dipakai Claude TIDAK bisa menulis `.github/workflows`. Workflow `android.yml` ditambahkan manual oleh pengguna lewat web GitHub (kode workflow ditampilkan di chat, path diketik langsung di kolom nama file).
- Claude mendorong kode lewat tool GitHub `push_files` (menimpa seluruh isi file, jadi kirim file utuh). Hapus file lewat `delete_file`.
- SEMUA KODE BELUM PERNAH DIJALANKAN. Kalau pengguna melaporkan error (parse error GDScript, build APK gagal), perbaiki itu dulu sebelum menambah fitur.

## Arsitektur (scripts/)
- `main.gd`: scene utama, UI sentuh, mode alat (Lihat, Bangun rel, Ubah tanah, Wesel, Taruh kendaraan, Kopel), HUD rangkaian terpilih, contoh awal (2 bukit, jalur utama, 1 wesel, 1 lokomotif, 2 gerbong parkir di jalur cabang).
- `terrain.gd` (Terrain): heightmap, `brush()`, `raycast()`, `flatten_edges()` (galian/timbunan di bawah rel), mesh dengan warna vertex.
- `track_node.gd` (TrackNode), `track_edge.gd` (TrackEdge): graf rel. TrackEdge = kurva Bezier + MultiMesh rel/bantalan/balast. `out_a`/`out_b` = arah keluar di tiap ujung.
- `track_network.gd` (TrackNetwork): `tap_build()`, snap ke node (6 m) atau badan rel (3 m, ruas dipecah dan sinyal `edge_split` dikirim), `_pick_tangent()`, validasi radius >= 20 m, kelandaian <= 6%, panjang >= 6 m, `route()` untuk kereta, `tap_switch()`, penanda kuning jalur wesel aktif.
- `vehicle.gd` (Vehicle): satu lokomotif/gerbong (enum Kind: LOCO, BOXCAR, TANKER), 2 bogie, roda berputar, kopel di kedua ujung (ujung kopel di +-8 m dari titik tengah), ketukan sambungan rel per gandar. `apply()` menaruh bogie lalu badan di antaranya; `flipped` memutar badan 180 derajat setelah balik arah.
- `consist.gd` (Consist): satu rangkaian. `trail` = daftar {edge, dir}, `front_u` = jarak bogie depan di ruas terakhir. Kendaraan ke-i: bogie depan di `i * PITCH` (16 m) di belakang titik depan, bogie belakang 10 m di belakangnya. Percepatan turun seiring jumlah kendaraan. `reverse()`, `remap_split()`, suara gemuruh/mesin/decit/klakson.
- `fleet.gd` (Fleet): daftar rangkaian, `spawn()`, `place_vehicle()`, `add_rear()`, `remove_last()`, `uncouple_near()`/`_split()`, deteksi kontak ujung kopel tiap frame (`_check_contacts()`), `_couple()` (menyambung trail dengan mencocokkan ruas, kalau tidak cocok memakai `_extend_back()`), `validate()` (hapus rangkaian yang relnya dibongkar), pemilihan rangkaian yang dikendalikan.
- `sfx.gd` (Sfx) dan `sfx_coupling.gd` (SfxCoupling, suara kopel dan tabrakan; sebaiknya digabung ke Sfx): semua suara prosedural (AudioStreamWAV) dan di-cache.
- `camera_rig.gd` (CameraRig): kamera bebas (gestur sentuh, sinyal `tapped`) dan kamera bogie (orbit, target = bogie mana pun).

## Aturan gameplay yang berlaku
- Kopel otomatis: rangkaian yang bergerak maju dan ujung depannya menyentuh ujung rangkaian lain (jarak <= 1,2 m, arah sejajar) akan mengopel kalau kecepatan <= 4 m/s dan rangkaian lain diam. Kalau lebih cepat atau kopel otomatis dimatikan: berhenti dengan suara tabrakan.
- Bertemu ujung depan rangkaian lain (berhadapan): rangkaian lain dibalik dulu lalu disambung.
- Setelah kopel dilepas, dua rangkaian saling mengabaikan kontak 3 detik supaya tidak langsung mengopel lagi.
- Hanya rangkaian yang memiliki lokomotif yang bisa berakselerasi. Rangkaian yang dikendalikan dipilih lewat tombol Ganti rangkaian (penanda cyan di atas lokomotif).
- Memecah ruas rel (membuat wesel dari tengah rel) memetakan ulang trail rangkaian; membongkar rel (Undo, Hapus semua) menghapus rangkaian yang berdiri di atasnya.

## Batasan yang diketahui
- Wesel bisa dialihkan saat kereta lewat (belum ada pengunci); lintasan bogie belakang memakai trail jadi aman, tapi bogie depan bisa pindah jalur.
- Belum ada rem/massa yang nyata: kecepatan setelah kopel = rata-rata berbobot jumlah kendaraan.
- Kontak hanya diperiksa untuk ujung depan rangkaian yang bergerak maju. Dua rel paralel sangat dekat di dekat wesel bisa memicu kontak palsu.
- Terrain: warna per vertex saja, belum ada tekstur PBR. Suara masih sintetis.
- Undo hanya membatalkan ruas terakhir; pemecahan ruas tidak ikut dibatalkan.
- Belum ada simpan/muat peta, sinyal, ekonomi, jadwal.
- Kemungkinan perlu penyesuaian di CI (path Android SDK/JDK di editor settings workflow).

## TODO berikutnya (urutan saran)
1. Perbaiki error yang dilaporkan dari uji coba pertama (GDScript dan CI).
2. Simpan/muat peta (JSON: node, ruas, heightmap, rangkaian).
3. Sinyal dan blok jalur, pengunci wesel saat kereta lewat.
4. Rem dan fisika massa, jadwal, ekonomi, penelitian teknologi.
5. Aset realistis: model glTF kereta dan gerbong, tekstur PBR tanah dan rel, rekaman suara asli.
6. Optimasi Android (LOD, batas draw call, ukuran heightmap, jumlah AudioStreamPlayer3D).
