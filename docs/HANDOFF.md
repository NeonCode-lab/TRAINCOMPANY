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
- `main.gd`: scene utama, UI sentuh, mode alat (Lihat, Bangun rel, Ubah tanah, Wesel), contoh awal (2 bukit, jalur utama, 1 wesel).
- `terrain.gd` (Terrain): heightmap, `brush()`, `raycast()`, `flatten_edges()` (galian/timbunan di bawah rel), mesh dengan warna vertex.
- `track_node.gd` (TrackNode), `track_edge.gd` (TrackEdge): graf rel. TrackEdge = kurva Bezier + MultiMesh rel/bantalan/balast. `out_a`/`out_b` = arah keluar di tiap ujung.
- `track_network.gd` (TrackNetwork): `tap_build()` (pilih awal lalu sambung), snap ke node (6 m) atau badan rel (3 m, ruas dipecah jadi node baru), `_pick_tangent()` (sambungan mulus; 3 ruas = wesel), validasi radius >= 20 m, kelandaian <= 6%, panjang >= 6 m, `route()` untuk kereta, `tap_switch()`, penanda kuning jalur wesel aktif.
- `train.gd` (Train): bogie depan menyusuri graf (`trail` = daftar {edge, dir}, `front_u` = jarak di ruas terakhir), bogie belakang lewat `_behind()`, badan dari dua posisi bogie. Suara: gemuruh, mesin, decit, ketukan sambungan per gandar, klakson.
- `sfx.gd` (Sfx): semua suara dibuat prosedural (AudioStreamWAV) dan di-cache.
- `camera_rig.gd` (CameraRig): kamera bebas (gestur sentuh, sinyal `tapped`) dan kamera bogie (orbit).

## Batasan yang diketahui
- Kereta di-reset ke ruas pertama kalau ruas yang ditempatinya dipecah/dihapus.
- Wesel bisa dialihkan saat kereta lewat (belum ada pengunci).
- Terrain: warna per vertex saja, belum ada tekstur PBR. Suara masih sintetis.
- Undo hanya membatalkan ruas terakhir; pemecahan ruas tidak ikut dibatalkan.
- Belum ada simpan/muat peta, sinyal, ekonomi, beberapa kereta.
- Kemungkinan perlu penyesuaian di CI (path Android SDK/JDK di editor settings workflow).

## TODO berikutnya (urutan saran)
1. Perbaiki error yang dilaporkan dari uji coba pertama (GDScript dan CI).
2. Simpan/muat peta (JSON: node, ruas, heightmap).
3. Sinyal dan blok jalur, pengunci wesel saat kereta lewat.
4. Beberapa kereta, jadwal, ekonomi, penelitian teknologi.
5. Aset realistis: model glTF kereta, tekstur PBR tanah dan rel, rekaman suara asli, sepoi vegetasi.
6. Optimasi Android (LOD, batas draw call, ukuran heightmap).
