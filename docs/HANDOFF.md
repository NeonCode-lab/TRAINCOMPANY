# Catatan Hand Off

Dipakai untuk melanjutkan pekerjaan kalau sesi terputus atau berganti. Baca file ini dulu, lalu cek commit terakhir.

## Konteks proyek
- Repo: NeonCode-lab/TRAINCOMPANY. Game 3D Android, Godot 4.3 (renderer Mobile), GDScript, grafis realistis (bukan low-poly).
- Pengguna berbahasa Indonesia; UI game dan dokumen ditulis dalam bahasa Indonesia, nama kode dalam bahasa Inggris/Indonesia campur seperti yang sudah ada.
- Pengguna menyerahkan keputusan teknis ke developer (Claude) dan ingin game ini realistis secara visual dan fisika.
- Token GitHub yang dipakai Claude TIDAK bisa menulis `.github/workflows`. Workflow `android.yml` ditambahkan manual oleh pengguna lewat web GitHub (kode workflow ditampilkan di chat, path diketik langsung di kolom nama file). Release dibuat manual oleh pengguna di web GitHub.
- Claude mendorong kode lewat tool GitHub `push_files` (menimpa seluruh isi file, jadi kirim file utuh). Hapus file lewat `delete_file`. Repo bersifat privat, jadi tidak bisa di-clone dari sandbox.

## Cara menguji (penting)
Sandbox Claude bisa menjalankan Godot tanpa layar. Unduh `https://github.com/godotengine/godot-builds/releases/download/4.3-stable/Godot_v4.3-stable_linux.x86_64.zip`, salin file proyek ke sandbox, lalu:
- Cek error parse: `godot --headless --import --path .` (harus tidak mencetak SCRIPT ERROR).
- Jalankan game: `godot --headless --path . --quit-after 300`.
- Uji simulasi: `godot --headless --fixed-fps 60 --path . --script res://tests/test_sim.gd` (harus mencetak PASS).
- Abaikan error `mesh_get_surface_count` / `Parameter "m" is null` (renderer dummy). Viewport headless berukuran persegi, jadi uji ketukan layar tidak akurat. Tampilan visual TIDAK bisa diuji di sandbox (tidak ada GPU), jadi bentuk roda, wesel, dan kopel belum pernah dilihat.
- WAJIB jalankan cek parse sebelum mendorong perubahan kode.

## Riwayat bug
- v0.4: layar abu-abu (stuck loading) karena error parse di `fleet.gd` (`var x := ...` dari loop atas array hasil `.duplicate()` bertipe Variant). Pelajaran: beri tipe eksplisit pada variabel yang berasal dari Variant.
- v0.4.1: deteksi kontak memakai arah kendaraan pertama padahal yang bersentuhan kendaraan di ujung rangkaian; gagal di rel melengkung. Diperbaiki.
- v0.5: pengujian fisika menemukan (1) gesekan satu arah membuat tekanan kopel terkunci, (2) rem parkir otomatis mengunci tegangan kopel; keduanya diperbaiki (gesekan simetris, rem tangan hanya menahan gaya berat sampai 2%).

## Arsitektur (scripts/)
- `main.gd`: scene utama, UI sentuh, mode alat (Lihat, Bangun rel, Ubah tanah, Wesel, Taruh kendaraan, Kopel), kontrol masinis (Gas -/+, Rem bertahap, Rem darurat, Batas kecepatan, Balik arah, Klakson), panel fisika, contoh awal (2 bukit, jalur utama, 1 wesel, 1 lokomotif, 2 gerbong parkir di jalur cabang).
- `terrain.gd` (Terrain): heightmap, `brush()`, `raycast()`, `flatten_edges()` (galian/timbunan di bawah rel), mesh dengan warna vertex.
- `track_node.gd` (TrackNode), `track_edge.gd` (TrackEdge): graf rel. TrackEdge = kurva Bezier; rel berprofil (kepala/badan/kaki, kepala di +-0,7525 m dari sumbu supaya jarak sisi dalam = 1.435 mm), bantalan, balast, `curvature_at()`, `cant_at()`, `surface_basis()` (orientasi dengan cant), serta bagian wesel: lidah bergerak (`blade_*`, `_update_blades()`), jantung (`frog_s`, `draws_frog`), rel penuntun.
- `track_network.gd` (TrackNetwork): `tap_build()`, snap ke node (6 m) atau badan rel (3 m, ruas dipecah dan sinyal `edge_split` dikirim), `_pick_tangent()`, validasi radius >= 20 m, kelandaian <= 6%, panjang >= 6 m, `route()` untuk kereta, `tap_switch()`, `_refresh_turnouts()` (mengatur lidah, jantung, rel penuntun, dan target bukaan lidah), penanda kuning jalur aktif.
- `vehicle.gd` (Vehicle): lokomotif/gerbong (Kind: LOCO, BOXCAR, TANKER), massa, 4 gandar (`AX_FROM_LEAD` = 0, 2.4, 10, 12.4 m dari gandar depan), roda detail dengan tanda putaran, rangka bogie (`bogies` dipakai kamera), kopel knuckle di kedua ujung (rahang animasi, tangkai menunjuk titik temu), selang udara. `apply()` menaruh gandar, rangka bogie, dan badan. Keadaan fisika per kendaraan: `vel`, `ext` (perpanjangan kopel depan), `brake`, `slip`, `coupler_force`.
- `consist.gd` (Consist): satu rangkaian. `trail` = daftar {edge, dir}, `front_u` = jarak gandar depan di ruas terakhir. Fisika (lihat docs/DESIGN.md): `_substep()`, `_coupler_force()`, `_traction()`, `_resist()`, `_update_brakes()`, `_check_derail()`. `reverse()`, `split_at()`, `absorb()`, `remap_split()`.
- `fleet.gd` (Fleet): `spawn()`, `place_vehicle()`, `add_rear()`, `remove_last()`, `uncouple_near()` (butuh berhenti dan kopel < 20 kN), `_split()`, `_check_contacts()` (benturan: kopel kalau kecepatan tutup <= 2 m/s dan ada rahang terbuka, selain itu impuls tabrakan), kopel putus (> 1,1 MN), `validate()`, `_extend_back()`.
- `sfx.gd` (Sfx) dan `sfx_coupling.gd` (SfxCoupling: kopel, tabrakan, desis rem; sebaiknya digabung ke Sfx): suara prosedural.
- `camera_rig.gd` (CameraRig): kamera bebas (gestur sentuh, sinyal `tapped`) dan kamera bogie (orbit, target = rangka bogie mana pun).
- `tests/test_sim.gd`: uji simulasi headless (dikecualikan dari ekspor APK lewat `exclude_filter`).

## Aturan gameplay yang berlaku
- Penggerak: gas 0-8, rem 0/25/50/100% atau darurat, pembatas kecepatan (Merayap 1,5 m/s, Langsir 4, Sedang 10, Cepat 22). Gas penuh di awal membuat roda selip; naikkan bertahap.
- Kopel: dorong pelan (<= 2 m/s kecepatan tutup, sebaiknya Merayap). Lebih cepat = benturan memantul. Kopel meregang melebihi 1,1 MN putus.
- Lepas kopel: kereta berhenti, rem dilepas supaya kopel kendor (< 20 kN), lalu mode Kopel dan ketuk sambungan. Rahang kedua ujung terbuka setelah dilepas.
- Tergelincir: percepatan samping tak seimbang > 2 m/s^2 pada kecepatan > 3 m/s; kereta berhenti 6 detik lalu bisa jalan lagi.
- Gandar depan rangkaian tidak bisa mundur (tidak ada jejak rel yang disimpan ke depan); kendaraan lain boleh bergerak relatif ke belakang lewat kopel. Untuk mundur pakai Balik arah.
- Memecah ruas rel memetakan ulang trail; membongkar rel menghapus rangkaian di atasnya.

## Batasan yang diketahui
- Visual belum diuji dengan renderer nyata (hanya parse dan logika). Periksa tampilan lidah wesel, frog, rel penuntun, dan kopel di HP.
- Roda selalu di tengah rel (belum ada gerak lateral/hunting roda atau kontak flens).
- Wesel bisa dialihkan saat kereta lewat (belum ada pengunci).
- Dua rel paralel sangat dekat di dekat wesel bisa memicu kontak palsu.
- Terrain: warna per vertex saja, belum ada tekstur PBR. Suara masih sintetis.
- Undo hanya membatalkan ruas terakhir. Belum ada simpan/muat peta, sinyal, ekonomi, jadwal.
- Build APK di CI belum pernah dikonfirmasi berhasil oleh pengguna.
- Permintaan "gap antar rel jangan terlalu lebar" diartikan sebagai jarak rel (sekarang tepat 1.435 mm sisi dalam), celah wesel, dan celah sambungan yang realistis; tanyakan ke pengguna kalau maksudnya hal lain.

## TODO berikutnya (urutan saran)
1. Konfirmasi build APK dan tampilan di HP; perbaiki yang aneh secara visual.
2. Simpan/muat peta (JSON: node, ruas, heightmap, rangkaian).
3. Sinyal dan blok jalur, pengunci wesel saat kereta lewat.
4. Gerak lateral roda (hunting, kontak flens), wesel dengan sudut jantung yang realistis.
5. Jadwal, ekonomi, penelitian teknologi.
6. Aset realistis: model glTF, tekstur PBR tanah dan rel, rekaman suara asli.
7. Optimasi Android (LOD, batas draw call, jumlah AudioStreamPlayer3D).
