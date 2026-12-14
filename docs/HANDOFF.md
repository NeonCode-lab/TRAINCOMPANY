# Catatan Hand Off

Dipakai untuk melanjutkan pekerjaan kalau sesi terputus atau berganti. Baca file ini dulu, lalu cek commit terakhir.

## Konteks proyek
- Repo: NeonCode-lab/TRAINCOMPANY. Game 3D Android, Godot 4.3 (renderer Mobile), GDScript, grafis realistis (bukan low-poly).
- Pengguna berbahasa Indonesia; UI game dan dokumen ditulis dalam bahasa Indonesia, nama kode dalam bahasa Inggris/Indonesia campur seperti yang sudah ada.
- Pengguna menyerahkan keputusan teknis ke developer (Claude).
- Token GitHub yang dipakai Claude TIDAK bisa menulis `.github/workflows`. Workflow `android.yml` ditambahkan manual oleh pengguna lewat web GitHub (kode workflow ditampilkan di chat, path diketik langsung di kolom nama file).
- Claude mendorong kode lewat tool GitHub `push_files` (menimpa seluruh isi file, jadi kirim file utuh). Hapus file lewat `delete_file`. Repo bersifat privat, jadi tidak bisa di-clone dari sandbox.

## Cara menguji (penting)
Sandbox Claude bisa menjalankan Godot tanpa layar. Unduh `https://github.com/godotengine/godot-builds/releases/download/4.3-stable/Godot_v4.3-stable_linux.x86_64.zip`, salin file proyek ke sandbox, lalu:
- Cek error parse: `godot --headless --import --path .` (harus tidak mencetak SCRIPT ERROR).
- Jalankan game: `godot --headless --path . --quit-after 300`.
- Uji simulasi: `godot --headless --fixed-fps 60 --path . --script res://tests/test_sim.gd` (harus mencetak PASS).
- Abaikan error `mesh_get_surface_count` / `Parameter "m" is null` (berasal dari renderer dummy). Viewport headless berukuran persegi, jadi uji ketukan layar tidak akurat.
- WAJIB jalankan cek parse sebelum mendorong perubahan kode.

## Riwayat bug
- v0.4: layar abu-abu (stuck loading) karena error parse di `fleet.gd` (`var x := ...` dari loop atas `consists.duplicate()` tidak bisa diinferensi tipenya, jadi `main.gd` gagal dimuat). Diperbaiki dengan tipe eksplisit. Pelajaran: di GDScript, variabel dari loop atas array hasil `.duplicate()` bertipe Variant; jangan pakai `:=` pada hasil pemanggilan metodenya.
- v0.4.1: deteksi kontak memakai arah kendaraan pertama padahal yang bersentuhan kendaraan di ujung rangkaian, sehingga gagal di rel melengkung. Diperbaiki.

## Arsitektur (scripts/)
- `main.gd`: scene utama, UI sentuh, mode alat (Lihat, Bangun rel, Ubah tanah, Wesel, Taruh kendaraan, Kopel), HUD rangkaian terpilih, tombol Kecepatan (Langsir 3,5 m/s, Sedang 10, Cepat 22), contoh awal (2 bukit, jalur utama, 1 wesel, 1 lokomotif, 2 gerbong parkir di jalur cabang).
- `terrain.gd` (Terrain): heightmap, `brush()`, `raycast()`, `flatten_edges()` (galian/timbunan di bawah rel), mesh dengan warna vertex.
- `track_node.gd` (TrackNode), `track_edge.gd` (TrackEdge): graf rel. TrackEdge = kurva Bezier + MultiMesh rel/bantalan/balast. `out_a`/`out_b` = arah keluar di tiap ujung.
- `track_network.gd` (TrackNetwork): `tap_build()`, snap ke node (6 m) atau badan rel (3 m, ruas dipecah dan sinyal `edge_split` dikirim), `_pick_tangent()`, validasi radius >= 20 m, kelandaian <= 6%, panjang >= 6 m, `route()` untuk kereta, `tap_switch()`, penanda kuning jalur wesel aktif.
- `vehicle.gd` (Vehicle): satu lokomotif/gerbong (enum Kind: LOCO, BOXCAR, TANKER), 2 bogie, roda berputar, kopel di kedua ujung (ujung kopel di +-8 m dari titik tengah), ketukan sambungan rel per gandar. `apply()` menaruh bogie lalu badan di antaranya; `flipped` memutar badan 180 derajat setelah balik arah.
- `consist.gd` (Consist): satu rangkaian. `trail` = daftar {edge, dir}, `front_u` = jarak bogie depan di ruas terakhir. Kendaraan ke-i: bogie depan di `i * PITCH` (16 m) di belakang titik depan, bogie belakang 10 m di belakangnya. Percepatan turun seiring jumlah kendaraan, dibatasi `max_speed`. `reverse()`, `remap_split()`, suara gemuruh/mesin/decit/klakson.
- `fleet.gd` (Fleet): daftar rangkaian, `spawn()`, `place_vehicle()`, `add_rear()`, `remove_last()`, `uncouple_near()`/`_split()`, deteksi kontak ujung kopel tiap frame (`_check_contacts()`), `_couple()` (menyambung trail dengan mencocokkan ruas, kalau tidak cocok memakai `_extend_back()`), `validate()` (hapus rangkaian yang relnya dibongkar), pemilihan rangkaian yang dikendalikan.
- `sfx.gd` (Sfx) dan `sfx_coupling.gd` (SfxCoupling, suara kopel dan tabrakan; sebaiknya digabung ke Sfx): semua suara prosedural (AudioStreamWAV) dan di-cache. Pembuatan semua suara sekitar 0,1 detik di PC.
- `camera_rig.gd` (CameraRig): kamera bebas (gestur sentuh, sinyal `tapped`) dan kamera bogie (orbit, target = bogie mana pun).
- `tests/test_sim.gd`: uji simulasi headless (dikecualikan dari ekspor APK lewat `exclude_filter`).

## Aturan gameplay yang berlaku
- Kopel otomatis: rangkaian yang bergerak maju dan ujung depannya menyentuh ujung rangkaian lain (jarak <= 1,2 m, arah sejajar di ujung yang bersentuhan) akan mengopel kalau kecepatan <= 4 m/s dan rangkaian lain diam. Kalau lebih cepat atau kopel otomatis dimatikan: berhenti dengan suara tabrakan. Pemain memakai tombol Kecepatan = Langsir untuk mengopel.
- Bertemu ujung depan rangkaian lain (berhadapan): rangkaian lain dibalik dulu lalu disambung.
- Setelah kopel dilepas, dua rangkaian saling mengabaikan kontak 3 detik supaya tidak langsung mengopel lagi.
- Hanya rangkaian yang memiliki lokomotif yang bisa berakselerasi. Rangkaian yang dikendalikan dipilih lewat tombol Ganti rangkaian (penanda cyan di atas lokomotif).
- Memecah ruas rel (membuat wesel dari tengah rel) memetakan ulang trail rangkaian; membongkar rel (Undo, Hapus semua) menghapus rangkaian yang berdiri di atasnya.

## Batasan yang diketahui
- Wesel bisa dialihkan saat kereta lewat (belum ada pengunci).
- Belum ada rem/massa yang nyata: kecepatan setelah kopel = rata-rata berbobot jumlah kendaraan.
- Kontak hanya diperiksa untuk ujung depan rangkaian yang bergerak maju. Dua rel paralel sangat dekat di dekat wesel bisa memicu kontak palsu.
- Terrain: warna per vertex saja, belum ada tekstur PBR. Suara masih sintetis.
- Undo hanya membatalkan ruas terakhir; pemecahan ruas tidak ikut dibatalkan.
- Belum ada simpan/muat peta, sinyal, ekonomi, jadwal.
- Build APK di CI belum pernah dikonfirmasi berhasil; kemungkinan perlu penyesuaian path Android SDK/JDK di editor settings workflow.

## TODO berikutnya (urutan saran)
1. Konfirmasi build APK di GitHub Actions berhasil dan game tampil di HP (bug layar abu-abu sudah diperbaiki, belum dikonfirmasi pengguna).
2. Simpan/muat peta (JSON: node, ruas, heightmap, rangkaian).
3. Sinyal dan blok jalur, pengunci wesel saat kereta lewat.
4. Rem dan fisika massa, jadwal, ekonomi, penelitian teknologi.
5. Aset realistis: model glTF kereta dan gerbong, tekstur PBR tanah dan rel, rekaman suara asli.
6. Optimasi Android (LOD, batas draw call, ukuran heightmap, jumlah AudioStreamPlayer3D).
