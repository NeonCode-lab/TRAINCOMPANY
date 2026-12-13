# Catatan Hand Off (sementara, v0.3 sedang dikerjakan)

Dibuat sebagai cadangan kalau sesi terputus. Versi lengkap menyusul di commit berikutnya.

## Konteks
- Repo: NeonCode-lab/TRAINCOMPANY, game 3D Android (Godot 4.3, GDScript), grafis realistis, bukan low-poly.
- Pengguna berbahasa Indonesia; teks UI dan dokumen ditulis dalam bahasa Indonesia.
- Pengguna menyerahkan semua keputusan teknis ke developer (Claude).
- Token GitHub yang dipakai Claude TIDAK bisa menulis `.github/workflows`. Workflow build APK ditambahkan manual oleh pengguna lewat web GitHub (kode workflow ditampilkan di chat).
- Semua kode belum pernah dijalankan; kalau ada error dari pengguna, perbaiki dulu.

## Sudah ada (v0.2)
Editor rel satu jalur, kereta 2 bogie, kamera bebas, kamera bogie, UI sentuh, export preset Android.

## Target v0.3 (permintaan pengguna)
1. Rel bisa saling tersambung dan pemain bebas membuat jalur (jaringan graf: node + ruas).
2. Wesel (percabangan) yang bisa dialihkan pemain.
3. Alat kontur tanah: naikkan, turunkan, ratakan, haluskan di titik pilihan pemain.
4. Sound efek realistis (dibuat prosedural di runtime).

## Rencana arsitektur v0.3
- `scripts/terrain.gd`: heightmap 101x101 (200 m), brush, raycast, ratakan koridor rel.
- `scripts/track_node.gd`, `track_edge.gd`, `track_network.gd`: graf rel, Bezier per ruas, validasi radius min 20 m dan kelandaian maks 6%, pemecahan ruas untuk membuat wesel, routing kereta di wesel.
- `scripts/train.gd`: bogie depan menyusuri graf, bogie belakang mengikuti jejak (trail).
- `scripts/sfx.gd`: suara prosedural (gemuruh roda, sambungan rel, mesin, decit, klakson, wesel).
- `scripts/main.gd`: UI dan mode alat (Lihat, Bangun rel, Ubah tanah, Wesel).
- `scripts/track.gd` (lama) dihapus.
