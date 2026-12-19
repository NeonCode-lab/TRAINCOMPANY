# Catatan Hand Off

Dipakai untuk melanjutkan pekerjaan kalau sesi terputus atau berganti. Baca file ini dulu, lalu cek commit terakhir.

## Konteks proyek
- Repo: NeonCode-lab/TRAINCOMPANY. Game 3D Android, Godot 4.3 (renderer Mobile), GDScript, grafis realistis (bukan low-poly).
- Pengguna berbahasa Indonesia; UI game dan dokumen ditulis dalam bahasa Indonesia, nama kode dalam bahasa Inggris/Indonesia campur seperti yang sudah ada.
- Pengguna menyerahkan keputusan teknis ke developer (Claude) dan menuntut game realistis secara visual dan fisika (sampai detail kecil seperti interaksi roda-rel, penyebab tergelincir, geometri wesel).
- Token GitHub yang dipakai Claude TIDAK bisa menulis `.github/workflows`. Workflow `android.yml` ditambahkan manual oleh pengguna lewat web GitHub. Release dibuat manual oleh pengguna di web GitHub.
- Claude mendorong kode lewat tool GitHub `push_files` (menimpa seluruh isi file, jadi kirim file utuh). Hapus file lewat `delete_file`. Repo bersifat privat, jadi tidak bisa di-clone dari sandbox; salin file ke sandbox lewat heredoc untuk menguji.

## Cara menguji (penting)
Sandbox Claude bisa menjalankan Godot tanpa layar. Unduh `https://github.com/godotengine/godot-builds/releases/download/4.3-stable/Godot_v4.3-stable_linux.x86_64.zip`, salin file proyek ke sandbox, lalu:
- Cek error parse: `godot --headless --import --path .` (harus tidak mencetak SCRIPT ERROR).
- Jalankan game: `godot --headless --path . --quit-after 300`.
- Uji (semua harus mencetak PASS): `godot --headless --fixed-fps 60 --path . --script res://tests/test_sim.gd` (kopel, balik arah, lepas kopel), `tests/test_collision.gd` (jalankan dengan --fixed-fps 60, 20, 10: tidak ada tembus), `tests/test_derail.gd` (tergelincir dengan penjelasan fisika).
- Abaikan error `mesh_get_surface_count` / `Parameter "m" is null` (renderer dummy). Viewport headless berukuran persegi, jadi uji ketukan layar tidak akurat. Tampilan visual TIDAK bisa diuji di sandbox (tidak ada GPU): bentuk roda, wesel, kopel, dan sambungan rel belum pernah dilihat langsung.
- WAJIB jalankan cek parse dan semua uji sebelum mendorong perubahan kode. Di dalam `_initialize()` skrip uji, `_ready()` main belum jalan; tunggu beberapa frame di `_process`.

## Riwayat bug
- v0.4: layar abu-abu (stuck loading) karena error parse di `fleet.gd` (`var x := ...` dari Variant). Pelajaran: beri tipe eksplisit pada variabel yang berasal dari Variant.
- v0.4.1: deteksi kontak memakai arah kendaraan pertama padahal yang bersentuhan kendaraan di ujung rangkaian.
- v0.5: gesekan statis satu arah dan rem parkir yang menahan gaya kopel mengunci tegangan kopel; diperbaiki.
- v0.6 (laporan pengguna: kopel tidak tersambung, kendaraan menembus gerbong, wesel dan roda kurang realistis): (1) gerbong yang terpantul menggelinding terus tanpa rem tangan, jadi kopel sulit tersambung: rangkaian tanpa lokomotif sekarang ditahan rem tangan 2%; (2) tabrakan hanya dicek per frame sehingga di frame rate rendah (10-20 fps) lokomotif menembus gerbong: sekarang `Fleet._travel_limit()` membatasi jarak tempuh per frame (tabrakan menyapu); (3) kopel dalam satu rangkaian bisa saling menembus: ditambah penyangga keras (BUFFER_K); (4) tergelincir memakai ambang tetap: diganti model roda-rel (WheelRail) dengan penjelasan penyebab.

## Arsitektur (scripts/)
- `main.gd`: scene utama, UI sentuh, mode alat (Lihat, Bangun rel, Ubah tanah, Wesel, Taruh kendaraan, Kopel), kontrol masinis (Gas -/+, Rem bertahap, Rem darurat, Batas kecepatan, Cuaca, Balik arah, Klakson), panel 3 baris (rangkaian, fisika, roda-rel), contoh awal (2 bukit, jalur utama, 1 wesel dengan cabang radius 93 m, 1 lokomotif, 2 gerbong parkir di ujung cabang).
- `terrain.gd` (Terrain): heightmap, `brush()`, `raycast()`, `flatten_edges()`, mesh warna vertex.
- `track_node.gd` (TrackNode), `track_edge.gd` (TrackEdge): graf rel. TrackEdge = kurva Bezier; rel berprofil (kepala di +-0,7525 m dari sumbu supaya jarak sisi dalam = 1.435 mm), sambungan rel 12 m dengan pelat penyambung, bantalan/balast (di zona wesel: bantalan panjang dan balast lebar di ruas utama, ruas cabang tidak menggambar duplikat), `curvature_at()`, `cant_at()`, `surface_basis()` (orientasi dengan cant), bagian wesel: lidah bergerak, jantung, rel penuntun.
- `track_network.gd` (TrackNetwork): `tap_build()`, snap node (6 m) / badan rel (3 m, ruas dipecah, sinyal `edge_split`), validasi (radius >= 20 m, cabang wesel >= 90 m, kelandaian <= 6%), `route()`, `tap_switch()` (dikunci lewat `is_occupied`), `trailing_against()`/`force_switch()`, `_refresh_turnouts()`.
- `wheel_rail.gd` (WheelRail): model roda-rel kuasi-statis (statik `wet`): `evaluate()` menghitung a_u, perpindahan beban (tinggi pusat massa per jenis x 1,2), gaya rayap jenuh (Kalker, sudut serang 1,2/R), L/V, batas Nadal (sudut flens 70 derajat), pelepasan beban roda. `adhesion()` dan `flange_friction()` bergantung cuaca.
- `vehicle.gd` (Vehicle): lokomotif/gerbong (LOCO, BOXCAR, TANKER), massa, 4 gandar (`AX_FROM_LEAD` = 0, 2.4, 10, 12.4 m), roda detail dengan tanda putaran, gandar kaku di rangka bogie (sejajar, sudut serang terlihat, geser flens), flens memerah sesuai tekanan (`set_flange_stress`), kopel knuckle (rahang, tangkai, selang, tuas pelepas), efek terguling (`derail_mode`). Keadaan fisika per kendaraan: `vel`, `ext`, `brake`, `slip`, `coupler_force`, `handbrake`, `lv`, `unload`.
- `consist.gd` (Consist): satu rangkaian. `trail` = daftar {edge, dir}, `front_u` = jarak gandar depan di ruas terakhir. Fisika: `_substep()` (4 sub-langkah), `_coupler_force()` (kelonggaran 60 mm, pegas 3 MN/m, histeresis, penyangga keras setelah 200 mm), `_traction()`, `_resist()`, `_update_brakes()`, `_check_derail()` (CLIMB_TIME, LIFT_TIME), `tick(delta, max_travel)` (batas tempuh dari tabrakan menyapu), `reverse()`, `split_at()`, `absorb()`, `remap_split()`.
- `fleet.gd` (Fleet): `spawn()`, `place_vehicle()`, `add_rear()`, `remove_last()`, `uncouple_near()` (butuh berhenti dan kopel < 20 kN), `_travel_limit()`, `_check_contacts()` (kopel kalau kecepatan tutup <= 2 m/s dan ada rahang terbuka, selain itu `_impact()`), kopel putus (> 1,1 MN), `occupies()`, `validate()`, `_extend_back()`.
- `sfx.gd` (Sfx) dan `sfx_coupling.gd` (SfxCoupling: kopel, tabrakan, desis rem; sebaiknya digabung ke Sfx): suara prosedural.
- `camera_rig.gd` (CameraRig): kamera bebas dan kamera bogie.
- `tests/`: uji headless (dikecualikan dari ekspor APK lewat `exclude_filter`).

## Aturan gameplay yang berlaku
- Penggerak: gas 0-8, rem 0/25/50/100% atau darurat, batas kecepatan (Merayap 1,5 m/s, Langsir 4, Sedang 10, Cepat 22). Gas penuh dari diam membuat roda selip.
- Kopel: dorong pelan (<= 2 m/s kecepatan tutup). Lebih cepat = benturan memantul. Tarik > 1,1 MN = kopel putus.
- Lepas kopel: berhenti, lepas rem supaya kopel kendor (< 20 kN), mode Kopel, ketuk sambungan. Gerbong lepas ditahan rem tangan.
- Tergelincir: L/V di atas batas Nadal lebih dari 0,12 detik, atau beban roda dalam hilang lebih dari 0,2 detik (guling). Tangki dan boxcar (pusat massa tinggi) lebih mudah terguling daripada lokomotif. Kereta berhenti 6 detik lalu bisa jalan lagi.
- Wesel: terkunci bila ada badan kendaraan dalam 6 m dari node. Dilewati dari ujung cabang yang ditutup lidah: lidah dipaksa pindah, tergelincir kalau > 4 m/s.
- Gandar depan rangkaian tidak bisa mundur; kendaraan lain boleh bergerak relatif ke belakang lewat kopel. Untuk mundur pakai Balik arah.
- Memecah ruas rel memetakan ulang trail; membongkar rel menghapus rangkaian di atasnya.

## Batasan yang diketahui
- Visual belum diuji dengan renderer nyata (hanya parse dan logika). Periksa tampilan lidah wesel, frog, rel penuntun, bantalan panjang di wesel, pelat penyambung, kopel, dan roda di HP.
- Model roda-rel kuasi-statis: belum ada dinamika lateral penuh (hunting, kontak flens dinamis, kerucut roda aus) dan belum ada gerak lateral roda terlihat (celah flens hanya 7,5 mm).
- Wesel standar hanya satu jenis (radius >= 90 m); belum ada persimpangan silang (diamond), wesel tiga arah, atau wesel simetris.
- Dua rel paralel sangat dekat di dekat wesel bisa memicu kontak palsu (jarak rel paralel harus >= sekitar 4,5 m).
- Terrain: warna per vertex saja. Suara masih sintetis. Undo hanya membatalkan ruas terakhir. Belum ada simpan/muat peta, sinyal, ekonomi, jadwal.
- Build APK di CI belum dikonfirmasi berhasil oleh pengguna.
- "Gap antar rel" diartikan sebagai jarak rel (kini tepat 1.435 mm sisi dalam), celah wesel dan celah sambungan yang realistis; tanyakan ke pengguna kalau maksudnya hal lain.

## TODO berikutnya (urutan saran)
1. Konfirmasi build APK dan tampilan di HP; perbaiki yang aneh secara visual (kopel, roda, wesel).
2. Simpan/muat peta (JSON: node, ruas, heightmap, rangkaian).
3. Sinyal dan blok jalur, interlocking wesel.
4. Dinamika lateral roda (hunting, keausan profil roda, kontak flens), jenis wesel lain.
5. Jadwal, ekonomi, penelitian teknologi.
6. Aset realistis: model glTF, tekstur PBR, rekaman suara asli.
7. Optimasi Android (LOD, batas draw call, jumlah AudioStreamPlayer3D, jumlah MultiMesh per ruas).
